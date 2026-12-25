package api

import (
	"bytes"
	"compress/gzip"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"net/http"
	"os"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"
	"unicode"

	"github.com/babo96/tradepost/server/internal/store"
)

var (
	marketRE = regexp.MustCompile(`^[a-z]{2}:[a-z0-9-]+:(alliance|horde|neutral)$`)
	itemRE   = regexp.MustCompile(`^(i|g|p):[0-9]+(:[0-9]+)*$`)
	statRE   = regexp.MustCompile(`^[A-Za-z0-9_]{1,64}$`)
	traitRE  = regexp.MustCompile(`^[a-z][a-z0-9_]{0,31}$`)
)

const (
	maxBodyBytes       = 16 << 20
	maxCraftReagents   = 12
	maxDecompressed    = 64 << 20
	maxScansPerRequest = 10
	maxItemsPerScan    = 100000
	maxItemsTotal      = 300000
	maxMetaPerRequest  = 20000
	maxQueryLength     = 100
)

type Server struct {
	store store.Store
	mux   *http.ServeMux

	statsMu    sync.Mutex
	statsCache map[string]statsCacheEntry

	adminToken string

	pubMu    sync.Mutex
	pubCache map[string]publicCacheEntry

	rateMu sync.Mutex
	rates  map[string]*rateBucket
}

type statsCacheEntry struct {
	stats   store.Stats
	expires time.Time
}

func New(st store.Store) *Server {
	s := &Server{
		store:      st,
		mux:        http.NewServeMux(),
		statsCache: map[string]statsCacheEntry{},
		adminToken: os.Getenv("TRADEPOST_ADMIN_TOKEN"),
		pubCache:   map[string]publicCacheEntry{},
		rates:      map[string]*rateBucket{},
	}
	s.mux.HandleFunc("GET /healthz", s.handleHealth)
	s.mux.HandleFunc("POST /v1/enroll", s.handleEnroll)
	s.mux.HandleFunc("POST /v1/ingest", s.handleIngest)
	s.mux.HandleFunc("GET /v1/meta", s.handleMeta)
	s.mux.HandleFunc("GET /v1/share", s.handleShare)
	s.mux.HandleFunc("GET /v1/live", s.handleLive)
	s.mux.HandleFunc("GET /v1/snapshot/{market}", s.handleSnapshot)
	s.mux.HandleFunc("GET /v1/snapshot/{market}/data-addon.zip", s.handleDataAddon)
	s.mux.HandleFunc("GET /v1/items", s.handleItems)
	s.mux.HandleFunc("GET /v1/facets", s.public(s.handleFacets, 30))
	s.mux.HandleFunc("GET /v1/items/missing-details", s.handleMissingDetails)
	s.mux.HandleFunc("GET /v1/items/missing-localized", s.handleMissingLocalized)
	s.mux.HandleFunc("GET /v1/item/detail", s.handleItemDetail)
	s.mux.HandleFunc("GET /v1/item/history", s.handleItemHistory)
	s.mux.HandleFunc("GET /v1/item/markets", s.handleItemMarkets)
	s.mux.HandleFunc("POST /v1/auth/code", s.handleAuthCode)
	s.mux.HandleFunc("POST /v1/auth/redeem", s.handleAuthRedeem)
	s.mux.HandleFunc("GET /v1/auth/me", s.handleAuthMe)
	s.mux.HandleFunc("POST /v1/auth/logout", s.handleAuthLogout)
	s.mux.HandleFunc("GET /v1/watch", s.handleWatchGet)
	s.mux.HandleFunc("PUT /v1/watch", s.handleWatchPut)
	s.mux.HandleFunc("GET /v1/stats", s.handleStats)
	s.mux.HandleFunc("GET /v1/coverage", s.public(s.handleCoverage, 30))

	s.mux.HandleFunc("GET /v1/public/markets", s.public(s.handleMeta, 30))
	s.mux.HandleFunc("GET /v1/public/items", s.public(s.handleItems, 15))
	s.mux.HandleFunc("GET /v1/public/facets", s.public(s.handleFacets, 30))
	s.mux.HandleFunc("GET /v1/public/item/detail", s.public(s.handleItemDetail, 15))
	s.mux.HandleFunc("GET /v1/public/item/history", s.public(s.handleItemHistory, 15))
	s.mux.HandleFunc("GET /v1/public/item/markets", s.public(s.handleItemMarkets, 15))
	s.mux.HandleFunc("GET /v1/public/stats", s.public(s.handleStats, 30))
	s.mux.HandleFunc("GET /v1/public/coverage", s.public(s.handleCoverage, 30))

	s.mux.HandleFunc("GET /v1/alerts", s.handleAlertsGet)
	s.mux.HandleFunc("PUT /v1/alerts", s.handleAlertsPut)
	s.mux.HandleFunc("GET /v1/alerts/pending", s.handleAlertsPending)
	s.mux.HandleFunc("POST /v1/alerts/ack", s.handleAlertsAck)

	s.mux.HandleFunc("GET /v1/admin/coverage", s.adminAuth(s.handleAdminCoverage))
	s.mux.HandleFunc("GET /v1/admin/metadata", s.adminAuth(s.handleAdminMetadata))
	s.mux.HandleFunc("GET /v1/admin/scans", s.adminAuth(s.handleAdminScans))
	s.mux.HandleFunc("GET /v1/admin/jobs", s.adminAuth(s.handleAdminJobs))
	s.mux.HandleFunc("GET /v1/admin/users", s.adminAuth(s.handleAdminUsers))

	s.mux.Handle("GET /", s.webHandler())
	return s
}

// SetAdminToken overrides the admin bearer token, primarily for tests.
func (s *Server) SetAdminToken(token string) {
	s.adminToken = token
}

func (s *Server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	s.mux.ServeHTTP(w, r)
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if err := s.store.Ping(ctx); err != nil {
		writeError(w, http.StatusServiceUnavailable, "database unavailable")
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (s *Server) handleEnroll(w http.ResponseWriter, r *http.Request) {
	id, err := randomHex(16)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "id generation failed")
		return
	}
	token, err := randomToken(32)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "token generation failed")
		return
	}
	sum := sha256.Sum256([]byte(token))
	if err := s.store.CreateClient(r.Context(), id, sum[:]); err != nil {
		writeError(w, http.StatusInternalServerError, "could not create client")
		return
	}
	writeJSON(w, http.StatusCreated, map[string]string{
		"client_id": id,
		"token":     token,
	})
}

type ingestRequest struct {
	V      int          `json:"v"`
	Market string       `json:"market"`
	Locale string       `json:"locale"`
	Scans  []ingestScan `json:"scans"`
	Items  []ingestMeta `json:"items"`
}

type ingestMeta struct {
	ID            int64              `json:"id"`
	Name          string             `json:"name"`
	Quality       int                `json:"quality"`
	ClassID       int                `json:"class_id"`
	SubclassID    int                `json:"subclass_id"`
	Icon          int64              `json:"icon"`
	ItemLevel     *int               `json:"item_level"`
	RequiredLevel *int               `json:"required_level"`
	BindType      *int               `json:"bind_type"`
	InventoryType *int               `json:"inventory_type"`
	EquipLoc      *string            `json:"equip_loc"`
	Armor         *int               `json:"armor"`
	DamageMin     *int               `json:"damage_min"`
	DamageMax     *int               `json:"damage_max"`
	Delay         *int               `json:"delay"`
	VendorPrice   *int64             `json:"vendor_price"`
	MaxStack      *int               `json:"max_stack"`
	UniqueItem    *bool              `json:"unique_item"`
	SetID         *int               `json:"set_id"`
	Stats         json.RawMessage    `json:"stats"`
	Traits        json.RawMessage    `json:"traits"`
	Details       json.RawMessage    `json:"details"`
	Sources       []store.ItemSource `json:"sources,omitempty"`
}

var sourceKinds = map[string]bool{
	"vendor": true,
	"quest":  true,
	"craft":  true,
	"loot":   true,
	"other":  true,
}

const maxSourcesPerItem = 16

func normalizeSources(raw []store.ItemSource) ([]store.ItemSource, bool) {
	if len(raw) == 0 {
		return nil, true
	}
	if len(raw) > maxSourcesPerItem {
		return nil, false
	}
	type sourceKey struct{ kind, name, zone, note string }
	seen := make(map[sourceKey]int, len(raw))
	result := make([]store.ItemSource, 0, len(raw))
	for _, source := range raw {
		kind := strings.ToLower(strings.TrimSpace(source.Kind))
		name := strings.TrimSpace(source.Name)
		zone := strings.TrimSpace(source.Zone)
		note := strings.TrimSpace(source.Note)
		if !sourceKinds[kind] || name == "" {
			return nil, false
		}
		if source.Price < 0 || source.SourceID < 0 {
			return nil, false
		}
		if len(kind) > 24 || len(name) > 120 || len(zone) > 120 || len(note) > 160 {
			return nil, false
		}
		if hasControl(kind) || hasControl(name) || hasControl(zone) || hasControl(note) {
			return nil, false
		}
		if len(source.Reagents) > maxCraftReagents {
			return nil, false
		}
		reagents := make([]store.CraftReagent, 0, len(source.Reagents))
		seenReagents := make(map[int64]int, len(source.Reagents))
		for _, reagent := range source.Reagents {
			if reagent.ItemID <= 0 || reagent.Quantity <= 0 || reagent.Quantity > 10000 {
				return nil, false
			}
			if idx, ok := seenReagents[reagent.ItemID]; ok {
				total := reagents[idx].Quantity + reagent.Quantity
				if total > 10000 {
					return nil, false
				}
				reagents[idx].Quantity = total
				continue
			}
			seenReagents[reagent.ItemID] = len(reagents)
			reagents = append(reagents, store.CraftReagent{ItemID: reagent.ItemID, Quantity: reagent.Quantity})
		}
		key := sourceKey{kind, name, zone, note}
		if idx, ok := seen[key]; ok {
			if source.Price != 0 {
				result[idx].Price = source.Price
			}
			if result[idx].SourceID == 0 && source.SourceID > 0 {
				result[idx].SourceID = source.SourceID
			}
			if len(result[idx].Reagents) == 0 && len(reagents) > 0 {
				result[idx].Reagents = reagents
			}
			continue
		}
		seen[key] = len(result)
		result = append(result, store.ItemSource{
			Kind:     kind,
			Name:     name,
			Zone:     zone,
			Note:     note,
			Price:    source.Price,
			SourceID: source.SourceID,
			Reagents: reagents,
		})
	}
	return result, true
}

func hasControl(value string) bool {
	for _, r := range value {
		if r < 0x20 || r == 0x7f || unicode.IsControl(r) {
			return true
		}
	}
	return false
}

type ingestScan struct {
	Market        string       `json:"market"`
	ScannedAt     int64        `json:"scanned_at"`
	ClientVersion string       `json:"client_version"`
	Items         []ingestItem `json:"items"`
}

type ingestItem struct {
	K string `json:"k"`
	P int64  `json:"p"`
	Q int64  `json:"q"`
	N int32  `json:"n"`
}

type ingestResponse struct {
	Queued   int `json:"queued"`
	Rejected int `json:"rejected"`
	Meta     int `json:"meta"`
}

func (s *Server) handleIngest(w http.ResponseWriter, r *http.Request) {
	client, err := s.authenticate(r)
	if err != nil {
		writeError(w, http.StatusUnauthorized, "invalid token")
		return
	}

	body, err := readBody(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}

	var req ingestRequest
	if err := json.Unmarshal(body, &req); err != nil {
		writeError(w, http.StatusBadRequest, "invalid json")
		return
	}
	if req.V != 1 {
		writeError(w, http.StatusBadRequest, "unsupported payload version")
		return
	}
	if len(req.Scans) > maxScansPerRequest {
		writeError(w, http.StatusBadRequest, "invalid scan count")
		return
	}
	if len(req.Scans) == 0 && len(req.Items) == 0 {
		writeError(w, http.StatusBadRequest, "empty payload")
		return
	}
	if len(req.Items) > maxMetaPerRequest {
		writeError(w, http.StatusRequestEntityTooLarge, "too many item metadata entries")
		return
	}

	metaMarket := strings.TrimSpace(req.Market)
	if metaMarket != "" && !marketRE.MatchString(metaMarket) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	if metaMarket == "" && len(req.Scans) > 0 {
		metaMarket = req.Scans[0].Market
	}
	// Store item names under the actual client locale sent by the companion.
	// Older companions do not send it; fall back to the market region.
	locale := store.LocaleForMarket(metaMarket)
	if raw := strings.TrimSpace(req.Locale); raw != "" {
		normalized := store.NormalizeItemLocale(raw)
		if normalized == "" {
			normalized = store.NormalizeDisplayLocale(raw)
		}
		if normalized == "" {
			writeError(w, http.StatusBadRequest, "invalid locale")
			return
		}
		locale = normalized
	}

	meta := make([]store.ItemMeta, 0, len(req.Items))
	for _, item := range req.Items {
		if item.ID <= 0 || item.Name == "" || len(item.Name) > 200 {
			writeError(w, http.StatusBadRequest, "invalid item metadata")
			return
		}
		if item.Quality < 0 || item.Quality > 10 || item.ClassID < 0 || item.SubclassID < 0 || item.Icon < 0 {
			writeError(w, http.StatusBadRequest, "invalid item metadata values")
			return
		}
		if !validOptionalInts(item.ItemLevel, item.RequiredLevel, item.BindType, item.InventoryType,
			item.Armor, item.DamageMin, item.DamageMax, item.Delay, item.MaxStack, item.SetID) ||
			(item.VendorPrice != nil && *item.VendorPrice < 0) {
			writeError(w, http.StatusBadRequest, "invalid item metadata values")
			return
		}
		if !validJSON(item.Stats) || !validJSON(item.Details) {
			writeError(w, http.StatusBadRequest, "invalid item metadata json")
			return
		}
		traits, ok := normalizeTraits(item.Traits)
		if !ok {
			writeError(w, http.StatusBadRequest, "invalid item metadata traits")
			return
		}
		sources, ok := normalizeSources(item.Sources)
		if !ok {
			writeError(w, http.StatusBadRequest, "invalid item metadata sources")
			return
		}
		meta = append(meta, store.ItemMeta{
			ID:            item.ID,
			Name:          item.Name,
			Locale:        locale,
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
			Stats:         normalizeJSON(item.Stats),
			Traits:        traits,
			Details:       normalizeJSON(item.Details),
			Sources:       sources,
		})
	}

	now := time.Now()
	totalItems := 0
	parsed := make([]store.Scan, 0, len(req.Scans))
	for _, scan := range req.Scans {
		if !marketRE.MatchString(scan.Market) {
			writeError(w, http.StatusBadRequest, "invalid market")
			return
		}
		scannedAt := time.Unix(scan.ScannedAt, 0)
		if scannedAt.Before(now.Add(-7*24*time.Hour)) || scannedAt.After(now.Add(5*time.Minute)) {
			writeError(w, http.StatusBadRequest, "scanned_at out of range")
			return
		}
		if len(scan.Items) == 0 || len(scan.Items) > maxItemsPerScan {
			writeError(w, http.StatusBadRequest, "invalid item count")
			return
		}
		totalItems += len(scan.Items)
		if totalItems > maxItemsTotal {
			writeError(w, http.StatusRequestEntityTooLarge, "too many items")
			return
		}

		items := make([]store.Item, 0, len(scan.Items))
		for _, item := range scan.Items {
			if !itemRE.MatchString(item.K) {
				writeError(w, http.StatusBadRequest, "invalid item key")
				return
			}
			if item.P <= 0 || item.Q < 0 || item.N < 0 {
				writeError(w, http.StatusBadRequest, "invalid item values")
				return
			}
			items = append(items, store.Item{
				Key:      item.K,
				Price:    item.P,
				Quantity: item.Q,
				Listings: item.N,
			})
		}

		sort.Slice(items, func(i, j int) bool { return items[i].Key < items[j].Key })
		for i := 1; i < len(items); i++ {
			if items[i].Key == items[i-1].Key {
				writeError(w, http.StatusBadRequest, "duplicate item key")
				return
			}
		}

		parsed = append(parsed, store.Scan{
			Market:        scan.Market,
			ScannedAt:     scannedAt,
			ClientVersion: scan.ClientVersion,
			Checksum:      checksum(scan.Market, scan.ScannedAt, items),
			Items:         items,
		})
	}

	if err := s.store.UpsertItems(r.Context(), meta); err != nil {
		writeError(w, http.StatusInternalServerError, "metadata ingest failed")
		return
	}

	result := ingestResponse{Meta: len(meta)}
	for _, scan := range parsed {
		payload, err := encodePayload(scan)
		if err != nil {
			writeError(w, http.StatusInternalServerError, "ingest failed")
			return
		}
		queued, err := s.store.EnqueueIngest(r.Context(), client.ID, store.IngestJob{
			Market:    scan.Market,
			ScannedAt: scan.ScannedAt,
			Checksum:  scan.Checksum,
			Payload:   payload,
		})
		if err != nil {
			writeError(w, http.StatusInternalServerError, "ingest failed")
			return
		}
		if queued {
			result.Queued++
		} else {
			result.Rejected++
		}
	}
	writeJSON(w, http.StatusAccepted, result)
}

func encodePayload(scan store.Scan) ([]byte, error) {
	body, err := json.Marshal(store.ScanPayload{
		Market:        scan.Market,
		ScannedAt:     scan.ScannedAt.Unix(),
		ClientVersion: scan.ClientVersion,
		Items:         scan.Items,
	})
	if err != nil {
		return nil, err
	}
	var buf bytes.Buffer
	gz := gzip.NewWriter(&buf)
	if _, err := gz.Write(body); err != nil {
		gz.Close()
		return nil, err
	}
	if err := gz.Close(); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

func validOptionalInts(values ...*int) bool {
	for _, value := range values {
		if value != nil && *value < 0 {
			return false
		}
	}
	return true
}

func validJSON(raw json.RawMessage) bool {
	return len(raw) == 0 || json.Valid(raw)
}

// normalizeTraits validates the optional non-equipment traits object. Null and
// empty objects are stored as absent; values must be non-negative finite
// numbers and keys must match traitRE.
func normalizeTraits(raw json.RawMessage) (json.RawMessage, bool) {
	trimmed := bytes.TrimSpace(raw)
	if len(trimmed) == 0 || string(trimmed) == "null" {
		return nil, true
	}
	if trimmed[0] != '{' || !json.Valid(trimmed) {
		return nil, false
	}
	dec := json.NewDecoder(bytes.NewReader(trimmed))
	dec.UseNumber()
	var object map[string]any
	if err := dec.Decode(&object); err != nil {
		return nil, false
	}
	if len(object) > 32 {
		return nil, false
	}
	if len(object) == 0 {
		return nil, true
	}
	for key, value := range object {
		if !traitRE.MatchString(key) {
			return nil, false
		}
		number, ok := value.(json.Number)
		if !ok {
			return nil, false
		}
		parsed, err := strconv.ParseFloat(number.String(), 64)
		if err != nil || math.IsNaN(parsed) || math.IsInf(parsed, 0) || parsed < 0 {
			return nil, false
		}
	}
	return trimmed, true
}

func normalizeJSON(raw json.RawMessage) json.RawMessage {
	if len(raw) == 0 || string(raw) == "null" {
		return nil
	}
	return raw
}

const liveWindow = 10 * time.Minute

// handleLive reports how many companions requested a login code recently.
// The companion refreshes a code every 8 minutes, so this is a cheap heartbeat.
func (s *Server) handleLive(w http.ResponseWriter, r *http.Request) {
	count, err := s.store.CountLiveClients(r.Context(), time.Now().Add(-liveWindow))
	if err != nil {
		writeError(w, http.StatusInternalServerError, "live count failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"live_clients":   count,
		"window_seconds": int(liveWindow.Seconds()),
	})
}

func (s *Server) handleMeta(w http.ResponseWriter, r *http.Request) {
	meta, err := s.store.Meta(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "meta failed")
		return
	}
	if meta == nil {
		meta = []store.MarketMeta{}
	}
	writeJSON(w, http.StatusOK, meta)
}

// Share suggestions scale the fractured scan with the number of players who
// actually scanned this market recently: active/20, snapped up to the nearest
// UI step. With one player the suggestion is a full scan.
var shareSteps = []int{1, 2, 5, 10, 20, 50, 100, 1000}

const shareDivisor = 20

type shareResponse struct {
	Market      string               `json:"market"`
	Share       int                  `json:"share"`
	Active24h   int                  `json:"active_24h"`
	Divisor     int                  `json:"divisor"`
	GeneratedAt int64                `json:"generated_at"`
	FreshHours  int                  `json:"fresh_hours"`
	Totals      store.CoverageTotals `json:"totals"`
	Focus       []store.CoverageUnit `json:"focus"`
}

func suggestShare(active int) int {
	if active < 0 {
		active = 0
	}
	raw := (active + shareDivisor - 1) / shareDivisor
	for _, step := range shareSteps {
		if step >= raw {
			return step
		}
	}
	return shareSteps[len(shareSteps)-1]
}

const shareFocusLimit = 64

// shareFocusUnits picks the under-covered units a fractured scan should
// prioritize: units with stale keys, most stale first, then least fresh.
func shareFocusUnits(units []store.CoverageUnit) []store.CoverageUnit {
	focus := make([]store.CoverageUnit, 0, len(units))
	for _, unit := range units {
		if unit.Stale > 0 {
			focus = append(focus, unit)
		}
	}
	sort.Slice(focus, func(i, j int) bool {
		if focus[i].Stale != focus[j].Stale {
			return focus[i].Stale > focus[j].Stale
		}
		if focus[i].Fresh != focus[j].Fresh {
			return focus[i].Fresh < focus[j].Fresh
		}
		if focus[i].ClassID != focus[j].ClassID {
			return focus[i].ClassID < focus[j].ClassID
		}
		return focus[i].SubclassID < focus[j].SubclassID
	})
	if len(focus) > shareFocusLimit {
		focus = focus[:shareFocusLimit]
	}
	return focus
}

func (s *Server) handleShare(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	market := query.Get("market")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	hours := 24
	if raw := query.Get("hours"); raw != "" {
		value, err := strconv.Atoi(raw)
		if err != nil {
			writeError(w, http.StatusBadRequest, "invalid hours")
			return
		}
		hours = value
	}
	if hours < 1 {
		hours = 1
	} else if hours > 168 {
		hours = 168
	}
	active, err := s.store.ActiveScanners(r.Context(), market, time.Now().Add(-24*time.Hour))
	if err != nil {
		writeError(w, http.StatusInternalServerError, "share failed")
		return
	}
	coverage, err := s.store.Coverage(r.Context(), market, hours)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "share failed")
		return
	}
	writeJSON(w, http.StatusOK, shareResponse{
		Market:      market,
		Share:       suggestShare(active),
		Active24h:   active,
		Divisor:     shareDivisor,
		GeneratedAt: time.Now().Unix(),
		FreshHours:  hours,
		Totals:      coverage.Totals,
		Focus:       shareFocusUnits(coverage.Units),
	})
}

func (s *Server) handleSnapshot(w http.ResponseWriter, r *http.Request) {
	market := r.PathValue("market")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}

	snapshot, err := s.store.Snapshot(r.Context(), market)
	if errors.Is(err, store.ErrNotFound) {
		writeError(w, http.StatusNotFound, "market not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "snapshot failed")
		return
	}

	etag := fmt.Sprintf(`"m%s-v%d"`, market, snapshot.Version)
	if r.Header.Get("If-None-Match") == etag {
		w.WriteHeader(http.StatusNotModified)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Content-Encoding", "gzip")
	w.Header().Set("Cache-Control", "public, max-age=60")
	w.Header().Set("ETag", etag)

	gz := gzip.NewWriter(w)
	defer gz.Close()
	_ = json.NewEncoder(gz).Encode(snapshot)
}

// requestLocale returns the normalized user display locale from ?locale=.
// Empty/invalid values fall back to English (the base item name).
func requestLocale(r *http.Request) string {
	return store.NormalizeDisplayLocale(r.URL.Query().Get("locale"))
}

func (s *Server) handleItems(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	market := query.Get("market")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	search := strings.TrimSpace(query.Get("q"))
	if len(search) > maxQueryLength {
		writeError(w, http.StatusBadRequest, "query too long")
		return
	}

	stats, ok := parseStatFilters(query.Get("stats"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid stat filter")
		return
	}
	direction := strings.ToLower(strings.TrimSpace(query.Get("dir")))
	if direction != "" && direction != "asc" && direction != "desc" {
		writeError(w, http.StatusBadRequest, "invalid sort direction")
		return
	}
	statKey := strings.TrimSpace(query.Get("stat"))
	if statKey != "" && !statRE.MatchString(statKey) {
		writeError(w, http.StatusBadRequest, "invalid stat")
		return
	}
	minStat, ok := parseFloatPtr(query.Get("min_stat"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid stat range")
		return
	}
	maxStat, ok := parseFloatPtr(query.Get("max_stat"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid stat range")
		return
	}
	if statKey != "" {
		stats = append(stats, store.StatFilter{Key: statKey, Min: minStat, Max: maxStat})
	}

	traits, ok := parseTraitFilters(query.Get("trait"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid trait filter")
		return
	}
	minBag, ok := parseFloatPtr(query.Get("min_bag_slots"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid bag slot range")
		return
	}
	maxBag, ok := parseFloatPtr(query.Get("max_bag_slots"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid bag slot range")
		return
	}
	if minBag != nil || maxBag != nil {
		traits = append(traits, store.StatFilter{Key: "bag_slots", Min: minBag, Max: maxBag})
	}
	minMana, ok := parseFloatPtr(query.Get("min_mana"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid trait range")
		return
	}
	maxMana, ok := parseFloatPtr(query.Get("max_mana"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid trait range")
		return
	}
	if minMana != nil || maxMana != nil {
		traits = append(traits, store.StatFilter{Key: "mana_restore", Min: minMana, Max: maxMana})
	}
	minHealth, ok := parseFloatPtr(query.Get("min_health"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid trait range")
		return
	}
	maxHealth, ok := parseFloatPtr(query.Get("max_health"))
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid trait range")
		return
	}
	if minHealth != nil || maxHealth != nil {
		traits = append(traits, store.StatFilter{Key: "health_restore", Min: minHealth, Max: maxHealth})
	}
	if raw := strings.TrimSpace(query.Get("restores")); raw != "" {
		one := 1.0
		for _, part := range strings.Split(raw, ",") {
			switch strings.ToLower(strings.TrimSpace(part)) {
			case "mana":
				min := one
				traits = append(traits, store.StatFilter{Key: "mana_restore", Min: &min})
			case "health":
				min := one
				traits = append(traits, store.StatFilter{Key: "health_restore", Min: &min})
			default:
				writeError(w, http.StatusBadRequest, "invalid restores")
				return
			}
		}
	}
	text := strings.TrimSpace(query.Get("text"))
	if len(text) > maxQueryLength {
		writeError(w, http.StatusBadRequest, "text too long")
		return
	}
	dungeon := strings.TrimSpace(query.Get("dungeon"))
	if len(dungeon) > 120 || hasControl(dungeon) {
		writeError(w, http.StatusBadRequest, "invalid dungeon")
		return
	}
	var dungeonID *int64
	if raw := strings.TrimSpace(query.Get("dungeon_id")); raw != "" {
		value, err := strconv.ParseInt(raw, 10, 64)
		if err != nil || value <= 0 {
			writeError(w, http.StatusBadRequest, "invalid dungeon id")
			return
		}
		dungeonID = &value
	}

	var onAuction *bool
	if raw := strings.ToLower(strings.TrimSpace(query.Get("on_auction"))); raw != "" {
		switch raw {
		case "1", "true":
			v := true
			onAuction = &v
		case "0", "false":
			v := false
			onAuction = &v
		default:
			writeError(w, http.StatusBadRequest, "invalid on_auction filter")
			return
		}
	}

	filters := store.SearchQuery{
		Query:         search,
		Locale:        requestLocale(r),
		Qualities:     parseCSVInts(query.Get("quality")),
		ClassID:       parseIntPtr(query.Get("class_id")),
		SubclassID:    parseIntPtr(query.Get("subclass_id")),
		InventoryType: parseIntPtr(query.Get("inventory_type")),
		MinIlvl:       parseIntPtr(query.Get("min_ilvl")),
		MaxIlvl:       parseIntPtr(query.Get("max_ilvl")),
		MinReqLevel:   parseIntPtr(query.Get("min_req_level")),
		MaxReqLevel:   parseIntPtr(query.Get("max_req_level")),
		MinPrice:      parseInt64Ptr(query.Get("min_price")),
		MaxPrice:      parseInt64Ptr(query.Get("max_price")),
		InStock:       query.Get("in_stock") == "1",
		OnAuction:     onAuction,
		Stats:         stats,
		Traits:        traits,
		HasStats:      query.Get("has_stats") == "1",
		Text:          text,
		Dungeon:       dungeon,
		DungeonID:     dungeonID,
		Sort:          query.Get("sort"),
		Dir:           direction,
		Page:          parsePositive(query.Get("page"), 1),
		Limit:         parseLimit(query.Get("limit"), 50, 200),
	}

	page, err := s.store.SearchItems(r.Context(), market, filters)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "search failed")
		return
	}
	items := page.Items
	if items == nil {
		items = []store.SearchResult{}
	}
	w.Header().Set("Cache-Control", "public, max-age=30")
	writeJSON(w, http.StatusOK, map[string]any{
		"market": market,
		"query":  search,
		"items":  items,
		"total":  page.Total,
		"page":   filters.Page,
		"limit":  filters.Limit,
	})
}

func (s *Server) handleFacets(w http.ResponseWriter, r *http.Request) {
	market := r.URL.Query().Get("market")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	facets, err := s.store.Facets(r.Context(), market, requestLocale(r))
	if err != nil {
		writeError(w, http.StatusInternalServerError, "facets failed")
		return
	}
	if facets.Classes == nil {
		facets.Classes = []store.ClassFacet{}
	}
	writeJSON(w, http.StatusOK, facets)
}

func (s *Server) handleStats(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	market := query.Get("market")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	hours := 24
	if raw := query.Get("hours"); raw != "" {
		value, err := strconv.Atoi(raw)
		if err != nil {
			writeError(w, http.StatusBadRequest, "invalid hours")
			return
		}
		hours = value
	}
	if hours < 1 {
		hours = 1
	} else if hours > 720 {
		hours = 720
	}

	locale := requestLocale(r)
	key := market + "|" + strconv.Itoa(hours) + "|" + locale
	now := time.Now()
	s.statsMu.Lock()
	if entry, ok := s.statsCache[key]; ok && now.Before(entry.expires) {
		s.statsMu.Unlock()
		w.Header().Set("Cache-Control", "public, max-age=60")
		writeJSON(w, http.StatusOK, entry.stats)
		return
	}
	s.statsMu.Unlock()

	stats, err := s.store.Stats(r.Context(), market, hours, locale)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "stats failed")
		return
	}

	s.statsMu.Lock()
	if s.statsCache == nil {
		s.statsCache = map[string]statsCacheEntry{}
	}
	s.statsCache[key] = statsCacheEntry{stats: stats, expires: now.Add(time.Minute)}
	s.statsMu.Unlock()

	w.Header().Set("Cache-Control", "public, max-age=60")
	writeJSON(w, http.StatusOK, stats)
}

func (s *Server) handleMissingDetails(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	market := query.Get("market")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	limit := parseLimit(query.Get("limit"), 500, 2000)
	force := query.Get("force") == "1"
	ids, err := s.store.MissingItemDetails(r.Context(), market, force, limit)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "missing details failed")
		return
	}
	if ids == nil {
		ids = []int64{}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"items": ids,
		"count": len(ids),
	})
}

// handleMissingLocalized returns item IDs that lack a name in the requested
// locale (or have no metadata details yet) so an admin client in that locale
// can fetch them from its game client. Requires the companion bearer token.
func (s *Server) handleMissingLocalized(w http.ResponseWriter, r *http.Request) {
	if _, err := s.authenticate(r); err != nil {
		writeError(w, http.StatusUnauthorized, "invalid token")
		return
	}
	raw := strings.TrimSpace(r.URL.Query().Get("locale"))
	locale := store.NormalizeItemLocale(raw)
	if locale == "" {
		locale = store.NormalizeDisplayLocale(raw)
	}
	if locale == "" {
		writeError(w, http.StatusBadRequest, "invalid locale")
		return
	}
	limit := parseLimit(r.URL.Query().Get("limit"), 20000, 50000)
	ids, err := s.store.MissingLocalizedIDs(r.Context(), locale, limit)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "missing localized failed")
		return
	}
	if ids == nil {
		ids = []int64{}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"locale": locale,
		"items":  ids,
		"count":  len(ids),
	})
}

func (s *Server) handleItemDetail(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	market := query.Get("market")
	key := query.Get("key")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	if !itemRE.MatchString(key) {
		writeError(w, http.StatusBadRequest, "invalid item key")
		return
	}
	detail, err := s.store.ItemDetail(r.Context(), market, key, requestLocale(r))
	if errors.Is(err, store.ErrNotFound) {
		writeError(w, http.StatusNotFound, "item not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "item detail failed")
		return
	}
	w.Header().Set("Cache-Control", "public, max-age=30")
	writeJSON(w, http.StatusOK, detail)
}

func (s *Server) handleItemHistory(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	market := query.Get("market")
	key := query.Get("key")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	if !itemRE.MatchString(key) {
		writeError(w, http.StatusBadRequest, "invalid item key")
		return
	}
	rangeKey := query.Get("range")
	if rangeKey == "" {
		rangeKey = "all"
	}
	var resolution string
	var since time.Time
	var limit int
	switch rangeKey {
	case "12h":
		resolution = "1m"
		since = time.Now().Add(-12 * time.Hour)
		limit = parseLimit(query.Get("limit"), 1000, 5000)
	case "7d":
		resolution = "15m"
		since = time.Now().Add(-7 * 24 * time.Hour)
		limit = parseLimit(query.Get("limit"), 2000, 10000)
	case "all":
		resolution = "hour"
		limit = parseLimit(query.Get("limit"), 5000, 20000)
	default:
		writeError(w, http.StatusBadRequest, "invalid range")
		return
	}
	history, err := s.store.HistoryPoints(r.Context(), market, key, resolution, since, limit, requestLocale(r))
	if err != nil {
		writeError(w, http.StatusInternalServerError, "history failed")
		return
	}
	history.Range = rangeKey
	w.Header().Set("Cache-Control", "public, max-age=60")
	writeJSON(w, http.StatusOK, history)
}

func (s *Server) handleItemMarkets(w http.ResponseWriter, r *http.Request) {
	key := r.URL.Query().Get("key")
	if !itemRE.MatchString(key) {
		writeError(w, http.StatusBadRequest, "invalid item key")
		return
	}
	prices, err := s.store.ItemMarkets(r.Context(), key)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "markets failed")
		return
	}
	w.Header().Set("Cache-Control", "public, max-age=30")
	writeJSON(w, http.StatusOK, map[string]any{
		"key":     key,
		"markets": prices,
	})
}

func parseLimit(raw string, fallback, max int) int {
	if raw == "" {
		return fallback
	}
	value, err := strconv.Atoi(raw)
	if err != nil || value < 1 {
		return fallback
	}
	if value > max {
		return max
	}
	return value
}

func parsePositive(raw string, fallback int) int {
	value, err := strconv.Atoi(raw)
	if err != nil || value < 1 {
		return fallback
	}
	return value
}

func parseIntPtr(raw string) *int {
	if raw == "" {
		return nil
	}
	value, err := strconv.Atoi(raw)
	if err != nil || value < 0 {
		return nil
	}
	return &value
}

func parseInt64Ptr(raw string) *int64 {
	if raw == "" {
		return nil
	}
	value, err := strconv.ParseInt(raw, 10, 64)
	if err != nil || value < 0 {
		return nil
	}
	return &value
}

func parseFloatPtr(raw string) (*float64, bool) {
	if strings.TrimSpace(raw) == "" {
		return nil, true
	}
	value, err := strconv.ParseFloat(raw, 64)
	if err != nil {
		return nil, false
	}
	return &value, true
}

// parseStatFilters parses a comma-separated list of stat filter segments of
// the form KEY, KEY:MIN, KEY::MAX, or KEY:MIN:MAX.
func parseStatFilters(raw string) ([]store.StatFilter, bool) {
	return parseFilterList(raw, statRE)
}

// parseTraitFilters parses the same segment syntax as parseStatFilters, but
// validates trait keys.
func parseTraitFilters(raw string) ([]store.StatFilter, bool) {
	return parseFilterList(raw, traitRE)
}

func parseFilterList(raw string, keyRE *regexp.Regexp) ([]store.StatFilter, bool) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return nil, true
	}
	segments := strings.Split(raw, ",")
	filters := make([]store.StatFilter, 0, len(segments))
	for _, segment := range segments {
		parts := strings.Split(strings.TrimSpace(segment), ":")
		if len(parts) == 0 || len(parts) > 3 {
			return nil, false
		}
		key := strings.TrimSpace(parts[0])
		if !keyRE.MatchString(key) {
			return nil, false
		}
		filter := store.StatFilter{Key: key}
		if len(parts) >= 2 {
			min, ok := parseFloatPtr(parts[1])
			if !ok {
				return nil, false
			}
			filter.Min = min
		}
		if len(parts) == 3 {
			max, ok := parseFloatPtr(parts[2])
			if !ok {
				return nil, false
			}
			filter.Max = max
		}
		filters = append(filters, filter)
	}
	return filters, true
}

func parseCSVInts(raw string) []int {
	if strings.TrimSpace(raw) == "" {
		return nil
	}
	var result []int
	for _, part := range strings.Split(raw, ",") {
		value, err := strconv.Atoi(strings.TrimSpace(part))
		if err == nil && value >= 0 {
			result = append(result, value)
		}
	}
	return result
}

func (s *Server) authenticate(r *http.Request) (store.Client, error) {
	header := r.Header.Get("Authorization")
	if !strings.HasPrefix(header, "Bearer ") {
		return store.Client{}, errors.New("missing bearer token")
	}
	token := strings.TrimSpace(strings.TrimPrefix(header, "Bearer "))
	if token == "" {
		return store.Client{}, errors.New("empty token")
	}
	sum := sha256.Sum256([]byte(token))
	client, err := s.store.ClientByTokenHash(r.Context(), sum[:])
	if err != nil {
		return store.Client{}, err
	}
	if client.Status != "active" {
		return store.Client{}, errors.New("client disabled")
	}
	return client, nil
}

func readBody(r *http.Request) ([]byte, error) {
	body := io.LimitReader(r.Body, maxBodyBytes)
	var reader io.Reader = body
	if strings.EqualFold(r.Header.Get("Content-Encoding"), "gzip") {
		gz, err := gzip.NewReader(body)
		if err != nil {
			return nil, errors.New("invalid gzip body")
		}
		defer gz.Close()
		reader = io.LimitReader(gz, maxDecompressed)
	}
	data, err := io.ReadAll(reader)
	if err != nil {
		return nil, errors.New("could not read body")
	}
	return data, nil
}

func checksum(market string, scannedAt int64, items []store.Item) []byte {
	h := sha256.New()
	fmt.Fprintf(h, "%s|%d|", market, scannedAt)
	for _, item := range items {
		fmt.Fprintf(h, "%s,%d,%d,%d;", item.Key, item.Price, item.Quantity, item.Listings)
	}
	return h.Sum(nil)
}

func randomHex(n int) (string, error) {
	buf := make([]byte, n)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

func randomToken(n int) (string, error) {
	buf := make([]byte, n)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return base64.RawURLEncoding.EncodeToString(buf), nil
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(value)
}

func writeError(w http.ResponseWriter, status int, message string) {
	writeJSON(w, status, map[string]string{"error": message})
}
