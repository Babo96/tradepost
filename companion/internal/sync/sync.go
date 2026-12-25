package sync

import (
	"context"
	"encoding/json"
	"fmt"
	"log"
	"os"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/babo96/tradepost/companion/internal/addon"
	"github.com/babo96/tradepost/companion/internal/api"
	"github.com/babo96/tradepost/companion/internal/config"
	"github.com/babo96/tradepost/companion/internal/export"
	"github.com/babo96/tradepost/companion/internal/notify"
	"github.com/babo96/tradepost/companion/internal/wow"
)

const clientVersion = "0.1.0"

// Matches the server-side limit in server/internal/api/api.go.
const maxMetaPerRequest = 20000

// Ring full snapshots every N 5-minute windows, or earlier when the diff is
// large. Between fulls each slot carries the cumulative change since the base,
// so a missed window still recovers when the next delta arrives.
const (
	ringFullEveryWindows = 6
	ringFullChangedLimit = 4000
)

type Status struct {
	Running        bool               `json:"running"`
	LastSync       int64              `json:"last_sync"`
	LastUpload     int64              `json:"last_upload"`
	LastDownload   int64              `json:"last_download"`
	Market         string             `json:"market"`
	Version        int64              `json:"version"`
	Items          int                `json:"items"`
	Accepted       int                `json:"accepted"`
	Rejected       int                `json:"rejected"`
	Meta           int                `json:"meta"`
	Watch          int                `json:"watch"`
	LoginCode      string             `json:"login_code,omitempty"`
	LoginCharacter string             `json:"login_character,omitempty"`
	LoginExpires   int64              `json:"login_expires,omitempty"`
	Character      string             `json:"character,omitempty"`
	RingSlot       string             `json:"ring_slot"`
	Error          string             `json:"error"`
	Account        string             `json:"account"`
	SavedVariables string             `json:"saved_variables"`
	Share          int                `json:"share"`
	Active24       int                `json:"active_24h"`
	ShareFocus     []api.CoverageUnit `json:"share_focus,omitempty"`
	LocalItems     int                `json:"local_items"`
	LocalLastScan  int64              `json:"local_last_scan"`
	RecentScans    []ScanRecord       `json:"recent_scans"`
	Alerts         []api.Alert        `json:"alerts"`
	Coverage       *api.Coverage      `json:"coverage,omitempty"`
}

type Service struct {
	mu                sync.Mutex
	syncMu            sync.Mutex
	ringMu            sync.Mutex
	ringPayload       *addon.RingPayload
	cfg               config.Config
	client            *api.Client
	account           string
	uploaded          map[string]bool
	meta              map[string]string
	authSeq           int64
	activeCharacter   string
	activeMarket      string
	lastLoginCodeAt   time.Time
	ringBase          map[string]api.SnapshotItem
	ringBaseSeq       int64
	ringFullWindow    int64
	ringSeq           int64
	ringMarket        string
	lastRingRequestAt int64
	lastCompanionReq  int64
	addonLatest       string
	addonURL          string
	share             int
	active24          int
	shareFocus        []api.CoverageUnit
	online            bool
	dataAddonAt       time.Time
	lastMetaRequestAt int64
	watch             []string
	watchAt           int64
	lastUploadError   string
	status            Status
}

func New(cfg config.Config) (*Service, error) {
	if err := wow.EnsureAuthSlots(cfg.WowDir); err != nil {
		return nil, fmt.Errorf("auth slots: %w", err)
	}
	if err := wow.EnsureMetaAckSlots(cfg.WowDir); err != nil {
		return nil, fmt.Errorf("meta ack slots: %w", err)
	}
	if err := wow.EnsureCompanionStatus(cfg.WowDir); err != nil {
		return nil, fmt.Errorf("companion status: %w", err)
	}
	if err := wow.WriteCompanionStatus(cfg.WowDir, true, "", "", 0, 0); err != nil {
		return nil, fmt.Errorf("companion status: %w", err)
	}
	accounts, err := wow.AccountDirs(cfg.WowDir)
	if err != nil {
		return nil, err
	}
	account := accounts[0]
	// Prefer an account that already has TradePost data.
	for _, candidate := range accounts {
		if fileExists(wow.SavedVariablesFile(cfg.WowDir, candidate)) {
			account = candidate
			break
		}
	}
	if account == "" {
		return nil, fmt.Errorf("no WoW account found")
	}

	loginCode, loginCharacter, loginExpires := loadLogin(cfg.Server, cfg.ClientID)
	service := &Service{
		cfg:      cfg,
		client:   api.New(cfg.Server, cfg.Token),
		account:  account,
		online:   true,
		uploaded: loadUploaded(cfg.Server, cfg.ClientID),
		meta:     loadMeta(cfg.Server, cfg.ClientID),
		authSeq:  loadAuthSeq(cfg.Server, cfg.ClientID),
		status: Status{
			Account:        account,
			Market:         cfg.Market,
			LastUpload:     loadLastUpload(cfg.Server, cfg.ClientID),
			LoginCode:      loginCode,
			LoginCharacter: loginCharacter,
			LoginExpires:   loginExpires,
			SavedVariables: wow.SavedVariablesFile(cfg.WowDir, account),
			RecentScans:    loadRecentScans(cfg.Server, cfg.ClientID),
			Alerts:         []api.Alert{},
		},
	}
	return service, nil
}

func fileExists(path string) bool {
	_, err := os.Stat(path)
	return err == nil
}

func (s *Service) Status() Status {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.status
}

func (s *Service) Sync(ctx context.Context) error {
	s.syncMu.Lock()
	defer s.syncMu.Unlock()

	s.mu.Lock()
	s.status.Running = true
	s.mu.Unlock()

	err := s.sync(ctx)

	s.mu.Lock()
	s.status.Running = false
	s.status.LastSync = time.Now().Unix()
	if err != nil {
		s.status.Error = err.Error()
	} else {
		s.status.Error = ""
	}
	s.mu.Unlock()
	return err
}

func localeForMarket(market string) string {
	switch {
	case strings.HasPrefix(market, "cn:"):
		return "zhCN"
	case strings.HasPrefix(market, "tw:"):
		return "zhTW"
	case strings.HasPrefix(market, "kr:"):
		return "koKR"
	default:
		return "enUS"
	}
}

func (s *Service) sync(ctx context.Context) error {
	if s.cfg.Token == "" {
		return fmt.Errorf("no token; run tradepost enroll first")
	}

	data, err := export.LoadData(s.status.SavedVariables)
	if err != nil {
		return err
	}
	if data.Active != "" {
		s.mu.Lock()
		s.activeCharacter = data.Active
		s.status.Character = data.Active
		s.mu.Unlock()
	}
	if data.ActiveMarket != "" {
		s.mu.Lock()
		s.activeMarket = data.ActiveMarket
		s.mu.Unlock()
	}
	if latest := latestScan(data.Scans); latest != nil {
		s.mu.Lock()
		s.status.LocalItems = len(latest.Items)
		s.status.LocalLastScan = latest.ScannedAt
		s.mu.Unlock()
	}
	shareMarket := s.activeMarket
	if shareMarket == "" {
		shareMarket = s.cfg.Market
	}
	if shareMarket != "" {
		if suggestion, err := s.client.Share(ctx, shareMarket); err != nil {
			log.Printf("share suggestion: %v", err)
		} else {
			focus := append([]api.CoverageUnit(nil), suggestion.Focus...)
			s.mu.Lock()
			changed := suggestion.Share != s.share || suggestion.Active24h != s.active24 ||
				!sameCoverageUnits(focus, s.shareFocus)
			s.share = suggestion.Share
			s.active24 = suggestion.Active24h
			s.shareFocus = focus
			s.status.Share = suggestion.Share
			s.status.Active24 = suggestion.Active24h
			s.status.ShareFocus = append([]api.CoverageUnit(nil), focus...)
			s.mu.Unlock()
			if changed {
				s.publishOnline()
			}
		}
		if coverage, err := s.client.Coverage(ctx, shareMarket); err == nil {
			s.mu.Lock()
			s.status.Coverage = &coverage
			s.mu.Unlock()
		}
	}
	if data.CompanionRequest > s.lastCompanionReq {
		s.lastCompanionReq = data.CompanionRequest
		s.publishOnline()
	}
	s.applyRingRequest(data.RingRequest)
	s.syncAuth(ctx, data)
	s.syncWatch(ctx, data)
	s.syncAlerts(ctx)
	newScans := make([]export.Scan, 0, len(data.Scans))
	for _, scan := range data.Scans {
		if !s.uploaded[scan.Hash] {
			newScans = append(newScans, scan)
		}
	}
	// Merge basic cache entries, full details, and the pending backfill batch.
	// Later sources win: details override the icon/name cache, and an
	// unacknowledged batch is always re-sent so it can be acknowledged.
	merged := map[int64]export.Meta{}
	for _, item := range data.Items {
		merged[item.ID] = item
	}
	for _, item := range data.Details {
		merged[item.ID] = item
	}
	batch := data.MetaBatch
	batchIDs := map[int64]bool{}
	if batch != nil {
		for _, item := range batch.Items {
			merged[item.ID] = item
			batchIDs[item.ID] = true
		}
	}

	mergedIDs := make([]int64, 0, len(merged))
	for id := range merged {
		mergedIDs = append(mergedIDs, id)
	}
	sort.Slice(mergedIDs, func(i, j int) bool { return mergedIDs[i] < mergedIDs[j] })

	var batchUpload []metaUpload
	var otherUpload []metaUpload
	for _, itemID := range mergedIDs {
		item := merged[itemID]
		id := strconv.FormatInt(item.ID, 10)
		hash := item.Hash()
		if s.meta[id] == hash && !batchIDs[item.ID] {
			continue
		}
		upload := metaUpload{id: id, hash: hash, meta: ingestMetaFrom(item)}
		if batchIDs[item.ID] {
			batchUpload = append(batchUpload, upload)
		} else {
			otherUpload = append(otherUpload, upload)
		}
	}
	// Keep the request under the server's metadata cap. The pending batch is
	// always uploaded in full; other changed entries wait for a later sync.
	uploads := append([]metaUpload{}, batchUpload...)
	if remaining := maxMetaPerRequest - len(uploads); remaining > 0 {
		if len(otherUpload) > remaining {
			otherUpload = otherUpload[:remaining]
		}
		uploads = append(uploads, otherUpload...)
	}
	newMeta := make([]api.IngestMeta, 0, len(uploads))
	updatedMeta := map[string]string{}
	for _, upload := range uploads {
		newMeta = append(newMeta, upload.meta)
		updatedMeta[upload.id] = upload.hash
	}

	if batch != nil && len(batch.Items) == 0 {
		if err := wow.WriteMetaAck(s.cfg.WowDir, batch.Seq); err != nil {
			return fmt.Errorf("meta ack: %w", err)
		}
	}

	if len(newScans) > 0 || len(newMeta) > 0 {
		payload := make([]api.IngestScan, 0, len(newScans))
		for _, scan := range newScans {
			items := make([]api.IngestItem, 0, len(scan.Items))
			for _, item := range scan.Items {
				items = append(items, api.IngestItem{
					Key:      item.Key,
					Price:    item.Price,
					Quantity: item.Quantity,
					Listings: item.Listings,
				})
			}
			payload = append(payload, api.IngestScan{
				Market:        scan.Market,
				ScannedAt:     scan.ScannedAt,
				ClientVersion: clientVersion,
				Items:         items,
			})
		}
		metaMarket := data.ActiveMarket
		if metaMarket == "" {
			metaMarket = s.cfg.Market
		}
		result, err := s.client.Ingest(ctx, payload, newMeta, metaMarket, data.Locale)
		if err != nil {
			s.notifyUploadError(err)
			errs := map[string]string{}
			for _, scan := range newScans {
				errs[scan.Hash] = err.Error()
			}
			s.recordRecentScans(data.Scans, errs)
			return fmt.Errorf("upload: %w", err)
		}
		s.lastUploadError = ""
		if batch != nil {
			// The server accepted the batch; let the addon advance. If this
			// write fails, the batch stays pending and will be re-sent.
			if err := wow.WriteMetaAck(s.cfg.WowDir, batch.Seq); err != nil {
				return fmt.Errorf("meta ack: %w", err)
			}
		}
		for _, scan := range newScans {
			s.uploaded[scan.Hash] = true
		}
		for id, hash := range updatedMeta {
			s.meta[id] = hash
		}
		if err := saveUploaded(s.cfg.Server, s.cfg.ClientID, s.uploaded); err != nil {
			return fmt.Errorf("save upload state: %w", err)
		}
		if err := saveMeta(s.cfg.Server, s.cfg.ClientID, s.meta); err != nil {
			return fmt.Errorf("save metadata state: %w", err)
		}
		now := time.Now().Unix()
		if err := saveLastUpload(s.cfg.Server, s.cfg.ClientID, now); err != nil {
			return fmt.Errorf("save upload time: %w", err)
		}
		s.mu.Lock()
		s.status.LastUpload = now
		s.status.Accepted = result.Queued
		s.status.Rejected = result.Rejected
		s.status.Meta = result.Meta
		s.mu.Unlock()
	}

	s.recordRecentScans(data.Scans, nil)

	meta, err := s.client.Meta(ctx)
	if err != nil {
		return fmt.Errorf("meta: %w", err)
	}
	if len(meta) == 0 {
		return nil
	}

	snapshots := make([]api.Snapshot, 0, len(meta))
	for _, market := range meta {
		snapshot, err := s.client.Snapshot(ctx, market.Market)
		if err != nil {
			return fmt.Errorf("snapshot %s: %w", market.Market, err)
		}
		snapshots = append(snapshots, snapshot)
	}
	// The data addon is a login-time baseline; the live ring carries updates.
	// Refresh it on startup, every 30 minutes, or when a reload request asks
	// for it, instead of rewriting ~700 KB every sync.
	needDataAddon := s.dataAddonAt.IsZero() || time.Since(s.dataAddonAt) >= 30*time.Minute
	requestedLocale := ""
	if data.MetaRequest != nil && data.MetaRequest.At > s.lastMetaRequestAt {
		s.lastMetaRequestAt = data.MetaRequest.At
		needDataAddon = true
		requestedLocale = data.MetaRequest.Locale
	}
	if needDataAddon {
		metaLocale := strings.TrimSpace(requestedLocale)
		if metaLocale == "" {
			metaLocale = strings.TrimSpace(data.Locale)
		}
		if metaLocale == "" {
			metaLocale = localeForMarket(data.ActiveMarket)
			if data.ActiveMarket == "" {
				metaLocale = localeForMarket(s.cfg.Market)
			}
		}
		missingIDs := []int64{}
		if metaLocale != "" {
			ids, err := s.client.MissingLocalized(ctx, metaLocale, 50000)
			if err != nil {
				log.Printf("missing localized list: %v", err)
			} else {
				missingIDs = ids
			}
		}
		if err := addon.WriteDataAddon(s.cfg.WowDir, snapshots, missingIDs); err != nil {
			return fmt.Errorf("write data addon: %w", err)
		}
		s.dataAddonAt = time.Now()
	}

	s.mu.Lock()
	activeMarket := s.activeMarket
	s.mu.Unlock()
	selected := pickSnapshot(snapshots, activeMarket)
	if selected == nil {
		selected = pickSnapshot(snapshots, s.cfg.Market)
	}
	if selected == nil && len(snapshots) > 0 {
		selected = &snapshots[0]
	}

	s.mu.Lock()
	s.status.LastDownload = time.Now().Unix()
	s.status.Market = selected.Market
	s.status.Version = selected.Version
	s.status.Items = len(selected.Items)
	s.mu.Unlock()

	if selected != nil {
		// Publish this window and the next one. The addon asks for the new
		// window immediately at the boundary, before the next sync has run.
		window := time.Now().Unix() / 300
		payload := s.buildRingPayload(selected, window)
		payload.Pins = s.watch
		payload.PinsUpdated = s.watchAt
		s.ringMu.Lock()
		currentPath, err := s.writeRingSlotsLocked(payload, window, false)
		if err == nil {
			cached := payload
			s.ringPayload = &cached
		}
		s.ringMu.Unlock()
		if err != nil {
			return fmt.Errorf("write ring slot: %w", err)
		}
		s.mu.Lock()
		s.status.RingSlot = currentPath
		s.mu.Unlock()
	}
	return nil
}

// writeRingSlotsLocked publishes the current and next 5-minute window slots.
// It also stamps the companion heartbeat/online marker so a running client can
// observe liveness through newly loaded ring slots. Callers must hold ringMu.
func (s *Service) writeRingSlotsLocked(payload addon.RingPayload, window int64, offline bool) (string, error) {
	now := time.Now().Unix()
	if !offline {
		s.mu.Lock()
		online := s.online
		s.mu.Unlock()
		if !online {
			offline = true
		}
	}
	var currentPath string
	for offset := int64(0); offset < 2; offset++ {
		p := payload
		p.Window = window + offset
		p.Heartbeat = now
		p.Offline = offline
		path, err := addon.WriteRingPayload(s.cfg.WowDir, s.cfg.RingSlots, p)
		if err != nil {
			return "", err
		}
		if offset == 0 {
			currentPath = path
		}
	}
	return currentPath, nil
}

// publishRingHeartbeat refreshes the ring slots with the cached price payload
// and a fresh heartbeat. It is separate from Sync so a server outage does not
// stop in-game companion detection.
func (s *Service) publishRingHeartbeat(offline bool) {
	if s.cfg.WowDir == "" {
		return
	}
	window := time.Now().Unix() / 300
	s.ringMu.Lock()
	defer s.ringMu.Unlock()
	if s.ringPayload == nil {
		return
	}
	if _, err := s.writeRingSlotsLocked(*s.ringPayload, window, offline); err != nil {
		log.Printf("ring heartbeat: %v", err)
	}
}

// buildRingPayload returns a full snapshot when there is no base, the market
// changed, the base is old, or the diff is large. Otherwise it returns the
// cumulative delta since the last full base.
func (s *Service) buildRingPayload(snapshot *api.Snapshot, window int64) addon.RingPayload {
	full := s.ringBase == nil ||
		s.ringMarket != snapshot.Market ||
		window-s.ringFullWindow >= ringFullEveryWindows
	var changed []api.SnapshotItem
	var removed []string
	if !full {
		changed, removed = addon.RingDiff(s.ringBase, snapshot.Items)
		if len(changed) > ringFullChangedLimit || len(changed)+len(removed) > ringFullChangedLimit+1000 {
			full = true
		}
	}
	if full {
		seq := time.Now().UnixMilli()
		if seq <= s.ringSeq {
			seq = s.ringSeq + 1
		}
		base := make(map[string]api.SnapshotItem, len(snapshot.Items))
		for _, item := range snapshot.Items {
			base[item.Key] = item
		}
		s.ringBase = base
		s.ringBaseSeq = seq
		s.ringFullWindow = window
		s.ringSeq = seq
		s.ringMarket = snapshot.Market
		return addon.RingPayload{
			Market: snapshot.Market, Window: window, Generated: snapshot.Generated,
			Base: seq, Seq: seq, Full: true, Items: snapshot.Items,
		}
	}
	seq := time.Now().UnixMilli()
	if seq <= s.ringSeq {
		seq = s.ringSeq + 1
	}
	s.ringSeq = seq
	return addon.RingPayload{
		Market: snapshot.Market, Window: window, Generated: snapshot.Generated,
		Base: s.ringBaseSeq, Seq: seq, Full: false, Items: changed, Removed: removed,
	}
}

func sameCoverageUnits(a, b []api.CoverageUnit) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i].ClassID != b[i].ClassID || a[i].SubclassID != b[i].SubclassID ||
			a[i].Stale != b[i].Stale || a[i].Fresh != b[i].Fresh ||
			a[i].Offers != b[i].Offers || a[i].Items != b[i].Items {
			return false
		}
	}
	return true
}

func focusForStatus(units []api.CoverageUnit) []wow.FocusUnit {
	if len(units) == 0 {
		return nil
	}
	focus := make([]wow.FocusUnit, 0, len(units))
	for _, unit := range units {
		focus = append(focus, wow.FocusUnit{
			ClassID:    unit.ClassID,
			SubclassID: unit.SubclassID,
			Stale:      unit.Stale,
			Fresh:      unit.Fresh,
		})
	}
	return focus
}

// applyRingRequest forces a full ring snapshot when the addon reports that it
// missed a base (for example after a fresh login). The request travels through
// SavedVariables, so it can take one flush to arrive.
// SetOnline publishes the companion presence flag. Going offline always
// writes online=false; the online guard in publishOnline then prevents later
// heartbeats or publication calls from overwriting it with online=true.
func (s *Service) SetOnline(online bool) {
	if s.cfg.WowDir == "" {
		return
	}
	s.mu.Lock()
	s.online = online
	latest, addonURL := s.addonLatest, s.addonURL
	share, active := s.share, s.active24
	focus := focusForStatus(s.shareFocus)
	s.mu.Unlock()
	if err := wow.WriteCompanionStatus(s.cfg.WowDir, online, latest, addonURL, share, active, focus...); err != nil {
		log.Printf("companion status: %v", err)
	}
	s.publishRingHeartbeat(!online)
}

// publishOnline writes the current companion metadata with online=true and a
// fresh heartbeat unless the service is offline. Callers must not hold s.mu.
func (s *Service) publishOnline() {
	if s.cfg.WowDir == "" {
		return
	}
	s.mu.Lock()
	if !s.online {
		s.mu.Unlock()
		return
	}
	latest, addonURL := s.addonLatest, s.addonURL
	share, active := s.share, s.active24
	focus := focusForStatus(s.shareFocus)
	s.mu.Unlock()
	if err := wow.WriteCompanionStatus(s.cfg.WowDir, true, latest, addonURL, share, active, focus...); err != nil {
		log.Printf("companion status: %v", err)
	}
}

// Heartbeat refreshes the status addon's online flag and heartbeat timestamp.
// It is a no-op after SetOnline(false).
func (s *Service) Heartbeat() {
	if s.cfg.WowDir == "" {
		return
	}
	s.mu.Lock()
	online := s.online
	s.mu.Unlock()
	if !online {
		return
	}
	s.publishOnline()
	s.publishRingHeartbeat(false)
}

// SetAddonLatest publishes the newest known addon release to the status
// addon so the game can show an update notice. It is written only when the
// update check discovers a new version (or on the next start/request).
func (s *Service) SetAddonLatest(latest, addonURL string) {
	if s.cfg.WowDir == "" || strings.TrimSpace(latest) == "" {
		return
	}
	s.mu.Lock()
	s.addonLatest = latest
	s.addonURL = addonURL
	s.mu.Unlock()
	s.publishOnline()
}

func (s *Service) applyRingRequest(request *export.RingRequest) {
	if request == nil || request.At <= s.lastRingRequestAt {
		return
	}
	s.lastRingRequestAt = request.At
	s.mu.Lock()
	activeMarket := s.activeMarket
	s.mu.Unlock()
	if request.Market == "" ||
		request.Market == s.cfg.Market ||
		request.Market == activeMarket ||
		request.Market == s.ringMarket {
		s.ringBase = nil
		s.ringMarket = ""
	}
}

func pickSnapshot(snapshots []api.Snapshot, market string) *api.Snapshot {
	if market == "" {
		return nil
	}
	for i := range snapshots {
		if snapshots[i].Market == market {
			return &snapshots[i]
		}
	}
	return nil
}

func (s *Service) syncAuth(ctx context.Context, data export.Data) {
	request := data.Auth
	if request == nil || request.Seq <= s.authSeq {
		return
	}
	if request.Action != "login" {
		s.authSeq = request.Seq
		if err := saveAuthSeq(s.cfg.Server, s.cfg.ClientID, s.authSeq); err != nil {
			log.Printf("auth state: %v", err)
		}
		return
	}
	response, err := s.client.LoginCode(ctx, request.Character)
	if err != nil {
		log.Printf("auth code: %v", err)
		return
	}
	if err := wow.WriteAuthReply(s.cfg.WowDir, request.Seq, response.Code, response.Character, response.ExpiresAt); err != nil {
		log.Printf("auth reply: %v", err)
		return
	}
	market := request.Market
	if market == "" {
		s.mu.Lock()
		market = s.activeMarket
		s.mu.Unlock()
	}
	if market == "" {
		market = s.cfg.Market
	}
	if err := addon.WriteAuthRingSlots(s.cfg.WowDir, market, request.Seq, response.Code, response.Character, response.ExpiresAt, s.cfg.RingSlots); err != nil {
		log.Printf("auth ring reply: %v", err)
	}
	s.authSeq = request.Seq
	if err := saveAuthSeq(s.cfg.Server, s.cfg.ClientID, s.authSeq); err != nil {
		log.Printf("auth state: %v", err)
	}
	if err := saveLogin(s.cfg.Server, s.cfg.ClientID, response.Code, response.Character, response.ExpiresAt); err != nil {
		log.Printf("login state: %v", err)
	}
	log.Printf("login code for %s: %s (expires %d)", response.Character, response.Code, response.ExpiresAt)
	s.mu.Lock()
	s.status.LoginCode = response.Code
	s.status.LoginCharacter = response.Character
	s.status.LoginExpires = response.ExpiresAt
	s.mu.Unlock()
}

func (s *Service) syncWatch(ctx context.Context, data export.Data) {
	character := data.Active
	if character == "" {
		return
	}
	local := data.Watch[character]
	remote, err := s.client.Watch(ctx, character)
	if err != nil {
		log.Printf("watch: %v", err)
		return
	}
	if local.Updated > remote.UpdatedAt+2 {
		updated, err := s.client.SetWatch(ctx, character, local.Items)
		if err != nil {
			log.Printf("watch upload: %v", err)
			return
		}
		remote = updated
	}
	s.watch = remote.Items
	s.watchAt = remote.UpdatedAt
	s.mu.Lock()
	s.status.Watch = len(remote.Items)
	s.mu.Unlock()
}

func (s *Service) syncAlerts(ctx context.Context) {
	pending, err := s.client.AlertsPending(ctx)
	if err != nil {
		log.Printf("alerts: %v", err)
		return
	}
	s.mu.Lock()
	s.status.Alerts = pending.Alerts
	s.mu.Unlock()
	if len(pending.Alerts) == 0 || !s.cfg.Notifications {
		return
	}
	ids := make([]int64, 0, len(pending.Alerts))
	for _, alert := range pending.Alerts {
		notify.Notify("TradePost alert", alertBody(alert))
		ids = append(ids, alert.ID)
	}
	if len(ids) == 0 {
		return
	}
	if _, err := s.client.AlertsAck(ctx, ids); err != nil {
		log.Printf("alerts ack: %v", err)
	}
}

func alertBody(alert api.Alert) string {
	direction := alert.Direction
	if direction == "" {
		direction = "near"
	}
	return fmt.Sprintf("%s: %s is %s the %.2fg threshold (now %.2fg)",
		alert.Character, alert.Key, direction, float64(alert.Threshold)/10000, float64(alert.Price)/10000)
}

func (s *Service) notifyUploadError(err error) {
	message := err.Error()
	if message == s.lastUploadError {
		return
	}
	s.lastUploadError = message
	notify.Notify("TradePost upload failed", message)
}

func latestScan(scans []export.Scan) *export.Scan {
	var latest *export.Scan
	for i := range scans {
		if latest == nil || scans[i].ScannedAt >= latest.ScannedAt {
			latest = &scans[i]
		}
	}
	return latest
}

// recordRecentScans rebuilds the dashboard history from the export and keeps
// upload outcomes. Empty exports leave the previous persisted history intact.
func (s *Service) recordRecentScans(scans []export.Scan, errs map[string]string) {
	if len(scans) == 0 {
		return
	}
	s.mu.Lock()
	previous := make(map[string]ScanRecord, len(s.status.RecentScans))
	for _, record := range s.status.RecentScans {
		previous[record.Hash] = record
	}
	s.mu.Unlock()

	records := make([]ScanRecord, 0, len(scans))
	for _, scan := range scans {
		record := ScanRecord{
			Market:    scan.Market,
			ScannedAt: scan.ScannedAt,
			Items:     len(scan.Items),
			Hash:      scan.Hash,
		}
		switch {
		case s.uploaded[scan.Hash]:
			record.Uploaded = "ok"
		case errs[scan.Hash] != "":
			record.Uploaded = "error"
			record.Error = errs[scan.Hash]
		case previous[scan.Hash].Uploaded != "":
			record.Uploaded = previous[scan.Hash].Uploaded
			record.Error = previous[scan.Hash].Error
		}
		records = append(records, record)
	}
	sort.Slice(records, func(i, j int) bool {
		if records[i].ScannedAt != records[j].ScannedAt {
			return records[i].ScannedAt < records[j].ScannedAt
		}
		return records[i].Hash < records[j].Hash
	})
	if len(records) > maxRecentScans {
		records = records[len(records)-maxRecentScans:]
	}
	// Persist and expose newest first for the dashboard.
	for i, j := 0, len(records)-1; i < j; i, j = i+1, j-1 {
		records[i], records[j] = records[j], records[i]
	}
	if err := saveRecentScans(s.cfg.Server, s.cfg.ClientID, records); err != nil {
		log.Printf("recent scans: %v", err)
	}
	s.mu.Lock()
	s.status.RecentScans = records
	s.mu.Unlock()
}

type metaUpload struct {
	id   string
	hash string
	meta api.IngestMeta
}

func ingestMetaFrom(item export.Meta) api.IngestMeta {
	meta := api.IngestMeta{
		ID:            item.ID,
		Name:          item.Name,
		Quality:       item.Quality,
		ClassID:       item.ClassID,
		SubclassID:    item.SubclassID,
		Icon:          item.Icon,
		ItemLevel:     item.ItemLevel,
		RequiredLevel: item.RequiredLevel,
		BindType:      item.BindType,
		InventoryType: item.InventoryType,
		EquipLoc:      item.EquipLoc,
		Armor:         item.Armor,
		DamageMin:     item.DamageMin,
		DamageMax:     item.DamageMax,
		Delay:         item.Delay,
		VendorPrice:   item.VendorPrice,
		MaxStack:      item.MaxStack,
		UniqueItem:    item.UniqueItem,
		SetID:         item.SetID,
	}
	if len(item.Stats) > 0 {
		if data, err := json.Marshal(item.Stats); err == nil {
			meta.Stats = data
		}
	}
	if len(item.Traits) > 0 {
		if data, err := json.Marshal(item.Traits); err == nil {
			meta.Traits = data
		}
	}
	if item.Details != nil {
		if data, err := json.Marshal(item.Details); err == nil {
			meta.Details = data
		}
	}
	if len(item.Sources) > 0 {
		meta.Sources = make([]api.ItemSource, 0, len(item.Sources))
		for _, source := range item.Sources {
			apiSource := api.ItemSource{
				Kind:     source.Kind,
				Name:     source.Name,
				Zone:     source.Zone,
				Note:     source.Note,
				Price:    source.Price,
				SourceID: source.SourceID,
			}
			for _, reagent := range source.Reagents {
				apiSource.Reagents = append(apiSource.Reagents, api.CraftReagent{
					ItemID:   reagent.ItemID,
					Quantity: reagent.Quantity,
				})
			}
			meta.Sources = append(meta.Sources, apiSource)
		}
	}
	return meta
}

func (s *Service) Run(ctx context.Context, interval time.Duration) {
	if interval < 5*time.Second {
		interval = 60 * time.Second
	}
	// Keep the status and ring heartbeats fresh even while a large
	// SavedVariables parse or a slow server sync is blocking the main loop.
	go s.heartbeatLoop(ctx)

	_ = s.Sync(ctx)

	// The addon calls C_AddOns.SaveAddOns() after a scan, so watching the
	// SavedVariables mtime gives near-live uploads without /reload.
	ticker := time.NewTicker(5 * time.Second)
	defer ticker.Stop()

	lastMod := time.Time{}
	if info, err := os.Stat(s.savedVariablesPath()); err == nil {
		lastMod = info.ModTime()
	}
	lastFull := time.Now()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if ctx.Err() != nil {
				return
			}
			s.maybeRefreshLoginCode(ctx)
			info, err := os.Stat(s.savedVariablesPath())
			changed := err == nil && !info.ModTime().Equal(lastMod)
			if changed || time.Since(lastFull) >= interval {
				// Keep lastMod unchanged on failure so a partially written or
				// temporarily unreadable SavedVariables file is retried.
				if syncErr := s.Sync(ctx); syncErr == nil {
					if changed {
						lastMod = info.ModTime()
					}
					lastFull = time.Now()
				}
			}
		}
	}
}

func (s *Service) heartbeatLoop(ctx context.Context) {
	ticker := time.NewTicker(5 * time.Second)
	defer ticker.Stop()
	lastHeartbeat := time.Now()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if ctx.Err() != nil {
				return
			}
			if time.Since(lastHeartbeat) >= time.Minute {
				s.Heartbeat()
				lastHeartbeat = time.Now()
			}
		}
	}
}

// maybeRefreshLoginCode publishes a fresh login code every 8 minutes. The
// addon can then read it from an auth/ring slot immediately instead of waiting
// for the throttled SavedVariables flush after /tradepost login.
func (s *Service) maybeRefreshLoginCode(ctx context.Context) {
	s.mu.Lock()
	character := s.activeCharacter
	last := s.lastLoginCodeAt
	s.mu.Unlock()
	if character == "" || time.Since(last) < 8*time.Minute {
		return
	}
	response, err := s.client.LoginCode(ctx, character)
	if err != nil {
		log.Printf("login code refresh: %v", err)
		return
	}
	if err := wow.WriteAuthReply(s.cfg.WowDir, 0, response.Code, response.Character, response.ExpiresAt); err != nil {
		log.Printf("login code slot: %v", err)
		return
	}
	s.mu.Lock()
	market := s.activeMarket
	s.mu.Unlock()
	if market == "" {
		market = s.cfg.Market
	}
	if market == "" {
		market = "eu:pve:horde"
	}
	if err := addon.WriteAuthRingSlots(s.cfg.WowDir, market, 0, response.Code, response.Character, response.ExpiresAt, s.cfg.RingSlots); err != nil {
		log.Printf("login code ring: %v", err)
	}
	s.mu.Lock()
	s.lastLoginCodeAt = time.Now()
	s.status.LoginCode = response.Code
	s.status.LoginCharacter = response.Character
	s.status.LoginExpires = response.ExpiresAt
	s.mu.Unlock()
	if err := saveLogin(s.cfg.Server, s.cfg.ClientID, response.Code, response.Character, response.ExpiresAt); err != nil {
		log.Printf("login state: %v", err)
	}
	log.Printf("fresh login code for %s: %s", response.Character, response.Code)
}

func (s *Service) savedVariablesPath() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.status.SavedVariables
}
