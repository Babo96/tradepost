package api

import (
	"bytes"
	"compress/gzip"
	"context"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"math"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/babo96/tradepost/server/internal/store"
)

// MemStore is an in-memory Store for handler tests and local smoke tests.
type MemStore struct {
	mu               sync.Mutex
	clients          map[string]store.Client
	clientCharacters map[string]map[string]bool
	lastSeen         map[string]int64
	tokens           map[string]string
	seen             map[string]bool
	processed        map[string]bool
	jobs             map[int64]store.IngestJob
	jobSeq           int64
	markets          map[string]map[string]store.SnapshotItem
	samples          map[string]map[string]int
	versions         map[string]int64
	items            map[int64]store.ItemMeta
	sources          map[int64][]store.ItemSource
	sourceNames      map[string]string
	history          map[string]map[string]map[int64]store.HistoryPoint
	quarter          map[string]map[string]map[int64]store.HistoryPoint
	minute           map[string]map[string]map[int64]store.HistoryPoint
	codes            map[string]store.LoginGrant
	codeSeen         map[string]time.Time
	used             map[string]bool
	sessions         map[string]store.WebSession
	watches          map[string]store.WatchList
	alertRows        map[int64]store.Alert
	alertSeq         int64
	scanLog          []store.ScanRecord
}

func NewMemStore() *MemStore {
	return &MemStore{
		clients:          map[string]store.Client{},
		clientCharacters: map[string]map[string]bool{},
		lastSeen:         map[string]int64{},
		tokens:           map[string]string{},
		seen:             map[string]bool{},
		processed:        map[string]bool{},
		jobs:             map[int64]store.IngestJob{},
		markets:          map[string]map[string]store.SnapshotItem{},
		samples:          map[string]map[string]int{},
		versions:         map[string]int64{},
		items:            map[int64]store.ItemMeta{},
		sources:          map[int64][]store.ItemSource{},
		sourceNames:      map[string]string{},
		history:          map[string]map[string]map[int64]store.HistoryPoint{},
		quarter:          map[string]map[string]map[int64]store.HistoryPoint{},
		minute:           map[string]map[string]map[int64]store.HistoryPoint{},
		codes:            map[string]store.LoginGrant{},
		codeSeen:         map[string]time.Time{},
		used:             map[string]bool{},
		sessions:         map[string]store.WebSession{},
		watches:          map[string]store.WatchList{},
		alertRows:        map[int64]store.Alert{},
	}
}

func (m *MemStore) Ping(context.Context) error { return nil }

func (m *MemStore) CreateClient(_ context.Context, id string, tokenHash []byte) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.clients[id] = store.Client{ID: id, Status: "active", CreatedAt: time.Now()}
	m.tokens[hex.EncodeToString(tokenHash)] = id
	return nil
}

func (m *MemStore) ClientByTokenHash(_ context.Context, tokenHash []byte) (store.Client, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	id, ok := m.tokens[hex.EncodeToString(tokenHash)]
	if !ok {
		return store.Client{}, store.ErrNotFound
	}
	client, ok := m.clients[id]
	if !ok {
		return store.Client{}, store.ErrNotFound
	}
	return client, nil
}

func (m *MemStore) trackCharacterLocked(clientID, character string) {
	character = strings.TrimSpace(character)
	if clientID == "" || character == "" {
		return
	}
	set := m.clientCharacters[clientID]
	if set == nil {
		set = map[string]bool{}
		m.clientCharacters[clientID] = set
	}
	set[character] = true
}

func (m *MemStore) EnqueueIngest(_ context.Context, clientID string, job store.IngestJob) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	key := clientID + ":" + hex.EncodeToString(job.Checksum)
	if m.seen[key] {
		return false, nil
	}
	m.seen[key] = true
	m.jobSeq++
	job.ID = m.jobSeq
	job.ClientID = clientID
	job.Status = "queued"
	job.Attempts = 0
	job.CreatedAt = time.Now()
	job.UpdatedAt = job.CreatedAt
	m.jobs[job.ID] = job
	return true, nil
}

func (m *MemStore) ClaimIngestJobs(_ context.Context, limit int) ([]store.IngestJob, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if limit < 1 {
		limit = 1
	}
	ids := make([]int64, 0, len(m.jobs))
	for id, job := range m.jobs {
		if job.Status == "queued" {
			ids = append(ids, id)
		}
	}
	sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
	if len(ids) > limit {
		ids = ids[:limit]
	}
	jobs := make([]store.IngestJob, 0, len(ids))
	for _, id := range ids {
		job := m.jobs[id]
		job.Status = "processing"
		job.UpdatedAt = time.Now()
		m.jobs[id] = job
		jobs = append(jobs, job)
	}
	return jobs, nil
}

func (m *MemStore) ProcessIngestJob(_ context.Context, job store.IngestJob) error {
	payload, err := decodeMemPayload(job.Payload)
	if err != nil {
		return err
	}
	if payload.Market == "" {
		payload.Market = job.Market
	}
	scannedAt := job.ScannedAt
	if payload.ScannedAt != 0 {
		scannedAt = time.Unix(payload.ScannedAt, 0)
	}

	m.mu.Lock()
	defer m.mu.Unlock()

	key := job.ClientID + ":" + hex.EncodeToString(job.Checksum)
	if m.processed[key] {
		job.Status = "done"
		m.jobs[job.ID] = job
		return nil
	}
	m.processed[key] = true

	m.applyScanLocked(payload.Market, scannedAt, payload.Items)
	m.scanLog = append(m.scanLog, store.ScanRecord{
		Market:        payload.Market,
		ClientID:      job.ClientID,
		ScannedAt:     scannedAt.Unix(),
		Items:         len(payload.Items),
		ClientVersion: payload.ClientVersion,
	})
	m.lastSeen[job.ClientID] = time.Now().Unix()
	m.evaluateAlertsLocked(job.ClientID)
	job.Status = "done"
	job.Error = ""
	job.UpdatedAt = time.Now()
	m.jobs[job.ID] = job
	return nil
}

func decodeMemPayload(payload []byte) (store.ScanPayload, error) {
	var scan store.ScanPayload
	gz, err := gzip.NewReader(bytes.NewReader(payload))
	if err != nil {
		return scan, err
	}
	defer gz.Close()
	data, err := io.ReadAll(io.LimitReader(gz, 64<<20))
	if err != nil {
		return scan, err
	}
	if err := json.Unmarshal(data, &scan); err != nil {
		return scan, err
	}
	return scan, nil
}

func (m *MemStore) applyScanLocked(market string, scannedAt time.Time, items []store.Item) {
	if m.markets[market] == nil {
		m.markets[market] = map[string]store.SnapshotItem{}
	}
	if m.samples[market] == nil {
		m.samples[market] = map[string]int{}
	}
	latest := m.markets[market]
	samples := m.samples[market]
	for _, item := range items {
		existing, ok := latest[item.Key]
		if ok && existing.Scanned >= scannedAt.Unix() {
			continue
		}
		count := 1
		if ok {
			count = samples[item.Key] + 1
		}
		samples[item.Key] = count
		latest[item.Key] = store.SnapshotItem{
			Key:      item.Key,
			Price:    item.Price,
			Quantity: item.Quantity,
			Listings: item.Listings,
			Scanned:  scannedAt.Unix(),
		}
	}

	m.aggregateLocked(m.minute, market, scannedAt.Truncate(time.Minute), items)
	m.aggregateLocked(m.quarter, market, scannedAt.Truncate(15*time.Minute), items)
	m.aggregateLocked(m.history, market, scannedAt.Truncate(time.Hour), items)
	m.versions[market]++
}

func (m *MemStore) aggregateLocked(target map[string]map[string]map[int64]store.HistoryPoint, market string, bucket time.Time, items []store.Item) {
	if target[market] == nil {
		target[market] = map[string]map[int64]store.HistoryPoint{}
	}
	for _, item := range items {
		byKey := target[market][item.Key]
		if byKey == nil {
			byKey = map[int64]store.HistoryPoint{}
			target[market][item.Key] = byKey
		}
		key := bucket.Unix()
		point, ok := byKey[key]
		if !ok {
			point = store.HistoryPoint{Bucket: key, Min: item.Price, Max: item.Price}
		}
		if item.Price < point.Min {
			point.Min = item.Price
		}
		if item.Price > point.Max {
			point.Max = item.Price
		}
		if item.Quantity > point.Quantity {
			point.Quantity = item.Quantity
		}
		point.Samples++
		byKey[key] = point
	}
}

func (m *MemStore) CompleteIngestJob(_ context.Context, id int64) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	job, ok := m.jobs[id]
	if !ok {
		return store.ErrNotFound
	}
	job.Status = "done"
	job.UpdatedAt = time.Now()
	m.jobs[id] = job
	return nil
}

func (m *MemStore) FailIngestJob(_ context.Context, id int64, attempts int, errMsg string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	job, ok := m.jobs[id]
	if !ok {
		return store.ErrNotFound
	}
	job.Attempts = attempts
	job.Error = errMsg
	if attempts >= 5 {
		job.Status = "failed"
	} else {
		job.Status = "queued"
	}
	job.UpdatedAt = time.Now()
	m.jobs[id] = job
	return nil
}

func (m *MemStore) Meta(context.Context) ([]store.MarketMeta, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	var result []store.MarketMeta
	for market, items := range m.markets {
		var last int64
		for _, item := range items {
			if item.Scanned > last {
				last = item.Scanned
			}
		}
		result = append(result, store.MarketMeta{
			Market:    market,
			Version:   m.versions[market],
			Items:     int64(len(items)),
			LastScan:  last,
			UpdatedAt: last,
		})
	}
	sort.Slice(result, func(i, j int) bool { return result[i].Market < result[j].Market })
	return result, nil
}

func (m *MemStore) Snapshot(_ context.Context, market string) (store.Snapshot, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	items, ok := m.markets[market]
	if !ok {
		return store.Snapshot{}, store.ErrNotFound
	}
	snapshot := store.Snapshot{
		Market:    market,
		Version:   m.versions[market],
		Generated: time.Now().Unix(),
		Items:     make([]store.SnapshotItem, 0, len(items)),
	}
	for _, item := range items {
		snapshot.Items = append(snapshot.Items, item)
	}
	sort.Slice(snapshot.Items, func(i, j int) bool { return snapshot.Items[i].Key < snapshot.Items[j].Key })
	return snapshot, nil
}

func (m *MemStore) UpsertItems(_ context.Context, items []store.ItemMeta) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	now := time.Now().Unix()
	for _, item := range items {
		locale := store.NormalizeItemLocale(item.Locale)
		if locale == "" {
			locale = store.LocaleEnglish
		}
		english := store.IsEnglishLocale(locale)
		if len(item.Sources) > 0 {
			m.mergeSourcesLocked(item.ID, item.Sources, locale)
		}
		item.Sources = nil
		incomingDetails := item.Details
		if len(incomingDetails) == 0 || string(incomingDetails) == "null" {
			incomingDetails = nil
		}
		if noTraits(item.Traits) && len(incomingDetails) > 0 {
			item.Traits = store.DeriveTraits(incomingDetails)
		}
		incomingTraits := item.Traits
		if len(incomingTraits) > 0 && string(incomingTraits) == "null" {
			incomingTraits = nil
		}
		incomingNames := map[string]string{locale: item.Name}
		canonicalName := ""
		if english {
			canonicalName = item.Name
		}
		existing, ok := m.items[item.ID]
		names := map[string]string{}
		locations := map[string]store.ItemLocalization{}
		if ok {
			for key, value := range existing.Names {
				names[key] = value
			}
			for key, value := range existing.Localized {
				locations[key] = value
			}
		}
		if len(names) == 0 && ok && existing.Name != "" {
			names[store.LocaleEnglish] = existing.Name
		}
		for key, value := range incomingNames {
			names[key] = value
		}
		// Non-English uploads keep the canonical English details and store
		// their tooltip/traits in the per-locale map instead.
		if !english {
			item.Details = nil
			item.Traits = nil
		}
		if ok {
			item = mergeItemMeta(existing, item)
			item.Name = existing.Name
			if english {
				item.Name = canonicalName
			}
		} else {
			item.Name = canonicalName
		}
		item.Names = names
		if english {
			if len(incomingDetails) > 0 {
				item.DetailsVersion = existing.DetailsVersion + 1
				item.DetailsUpdated = now
			} else if ok {
				item.DetailsVersion = existing.DetailsVersion
				item.DetailsUpdated = existing.DetailsUpdated
			}
		} else if len(incomingDetails) > 0 {
			prev := locations[locale]
			locations[locale] = store.ItemLocalization{
				Details:        append(json.RawMessage(nil), incomingDetails...),
				Traits:         append(json.RawMessage(nil), incomingTraits...),
				DetailsVersion: prev.DetailsVersion + 1,
				DetailsUpdated: now,
			}
			if ok {
				item.DetailsVersion = existing.DetailsVersion
				item.DetailsUpdated = existing.DetailsUpdated
			}
		}
		if len(locations) > 0 {
			item.Localized = locations
		} else {
			item.Localized = nil
		}
		m.items[item.ID] = item
	}
	return nil
}

func localSourceName(source store.ItemSource) (string, string) {
	kind := strings.ToLower(strings.TrimSpace(source.Kind))
	switch kind {
	case "loot":
		if strings.EqualFold(strings.TrimSpace(source.Note), "dungeon") {
			return "dungeon", strings.TrimSpace(source.Zone)
		}
		return "loot", strings.TrimSpace(source.Name)
	case "vendor":
		return "vendor", strings.TrimSpace(source.Name)
	case "quest":
		return "quest", strings.TrimSpace(source.Name)
	case "craft":
		return "craft", strings.TrimSpace(source.Note)
	default:
		return "", ""
	}
}

func (m *MemStore) mergeSourcesLocked(id int64, incoming []store.ItemSource, locale string) {
	type sourceKey struct{ kind, name, zone, note string }
	seen := map[sourceKey]int{}
	merged := make([]store.ItemSource, 0, len(m.sources[id])+len(incoming))
	for _, source := range append(append([]store.ItemSource{}, m.sources[id]...), incoming...) {
		key := sourceKey{source.Kind, source.Name, source.Zone, source.Note}
		if idx, ok := seen[key]; ok {
			if source.Price != 0 {
				merged[idx].Price = source.Price
			}
			if source.SourceID > 0 {
				merged[idx].SourceID = source.SourceID
			}
			if len(merged[idx].Reagents) == 0 && len(source.Reagents) > 0 {
				merged[idx].Reagents = source.Reagents
			}
			continue
		}
		seen[key] = len(merged)
		merged = append(merged, source)
	}
	for _, source := range incoming {
		if source.SourceID <= 0 {
			continue
		}
		kind, name := localSourceName(source)
		if kind == "" || name == "" {
			continue
		}
		m.sourceNames[fmt.Sprintf("%s|%d|%s", kind, source.SourceID, locale)] = name
	}
	sort.Slice(merged, func(i, j int) bool {
		a, b := merged[i], merged[j]
		if a.Kind != b.Kind {
			return a.Kind < b.Kind
		}
		if a.Name != b.Name {
			return a.Name < b.Name
		}
		if a.Zone != b.Zone {
			return a.Zone < b.Zone
		}
		return a.Note < b.Note
	})
	m.sources[id] = merged
}

func (m *MemStore) localizedSourceNameLocked(kind string, sourceID int64, locale string) string {
	if kind == "" || sourceID <= 0 {
		return ""
	}
	if name := strings.TrimSpace(m.sourceNames[fmt.Sprintf("%s|%d|%s", kind, sourceID, locale)]); name != "" {
		return name
	}
	for _, fallback := range []string{store.LocaleEnglish, "enGB"} {
		if name := strings.TrimSpace(m.sourceNames[fmt.Sprintf("%s|%d|%s", kind, sourceID, fallback)]); name != "" {
			return name
		}
	}
	prefix := fmt.Sprintf("%s|%d|", kind, sourceID)
	for key, value := range m.sourceNames {
		if strings.HasPrefix(key, prefix) && strings.TrimSpace(value) != "" {
			return value
		}
	}
	return ""
}

func sourceDisplayKey(source store.ItemSource) string {
	return strings.Join([]string{source.Kind, source.Name, source.Zone, source.Note}, "\x00")
}

func applyMemLocalizedSourceName(source *store.ItemSource, localized string) {
	localized = strings.TrimSpace(localized)
	if localized == "" || source == nil {
		return
	}
	switch strings.ToLower(strings.TrimSpace(source.Kind)) {
	case "loot":
		if strings.EqualFold(strings.TrimSpace(source.Note), "dungeon") {
			source.Zone = localized
		} else {
			source.Name = localized
		}
	case "craft":
		source.Note = localized
	default:
		source.Name = localized
	}
}

func (m *MemStore) sourcesForLocked(id int64, locale string) []store.ItemSource {
	list := m.sources[id]
	if len(list) == 0 {
		return nil
	}
	displayLocale := store.NormalizeDisplayLocale(locale)
	if displayLocale == "" {
		displayLocale = store.LocaleEnglish
	}
	result := make([]store.ItemSource, 0, len(list))
	index := map[string]int{}
	for _, source := range list {
		if source.SourceID > 0 {
			if kind, _ := localSourceName(source); kind != "" {
				applyMemLocalizedSourceName(&source, m.localizedSourceNameLocked(kind, source.SourceID, displayLocale))
			}
		}
		key := sourceDisplayKey(source)
		if i, ok := index[key]; ok {
			if source.Price != 0 {
				result[i].Price = source.Price
			}
			if source.SourceID > 0 {
				result[i].SourceID = source.SourceID
			}
			if len(result[i].Reagents) == 0 && len(source.Reagents) > 0 {
				result[i].Reagents = source.Reagents
			}
			continue
		}
		index[key] = len(result)
		result = append(result, source)
	}
	return result
}

func noTraits(raw json.RawMessage) bool {
	trimmed := strings.TrimSpace(string(raw))
	return trimmed == "" || trimmed == "null" || trimmed == "{}"
}

func mergeItemMeta(existing, incoming store.ItemMeta) store.ItemMeta {
	if incoming.ItemLevel == nil {
		incoming.ItemLevel = existing.ItemLevel
	}
	if incoming.RequiredLevel == nil {
		incoming.RequiredLevel = existing.RequiredLevel
	}
	if incoming.BindType == nil {
		incoming.BindType = existing.BindType
	}
	if incoming.InventoryType == nil {
		incoming.InventoryType = existing.InventoryType
	}
	if incoming.EquipLoc == nil {
		incoming.EquipLoc = existing.EquipLoc
	}
	if incoming.Armor == nil {
		incoming.Armor = existing.Armor
	}
	if incoming.DamageMin == nil {
		incoming.DamageMin = existing.DamageMin
	}
	if incoming.DamageMax == nil {
		incoming.DamageMax = existing.DamageMax
	}
	if incoming.Delay == nil {
		incoming.Delay = existing.Delay
	}
	if incoming.VendorPrice == nil {
		incoming.VendorPrice = existing.VendorPrice
	}
	if incoming.MaxStack == nil {
		incoming.MaxStack = existing.MaxStack
	}
	if incoming.UniqueItem == nil {
		incoming.UniqueItem = existing.UniqueItem
	}
	if incoming.SetID == nil {
		incoming.SetID = existing.SetID
	}
	if len(incoming.Stats) == 0 {
		incoming.Stats = existing.Stats
	}
	if noTraits(incoming.Traits) {
		incoming.Traits = existing.Traits
	}
	if len(incoming.Details) == 0 {
		incoming.Details = existing.Details
		incoming.DetailsVersion = existing.DetailsVersion
		incoming.DetailsUpdated = existing.DetailsUpdated
	}
	return incoming
}

func (m *MemStore) SearchItems(_ context.Context, market string, query store.SearchQuery) (store.SearchPage, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	if query.Page < 1 {
		query.Page = 1
	}
	if query.Limit < 1 {
		query.Limit = 50
	}
	if query.Limit > 200 {
		query.Limit = 200
	}
	search := strings.ToLower(strings.TrimSpace(query.Query))
	matchesName := func(key string, id int64, meta store.ItemMeta, displayName string) bool {
		if search == "" {
			return true
		}
		if strings.Contains(strings.ToLower(displayName), search) ||
			strings.Contains(strings.ToLower(key), search) ||
			key == search || formatItemID(id) == search {
			return true
		}
		for _, value := range meta.Names {
			if strings.Contains(strings.ToLower(value), search) {
				return true
			}
		}
		return false
	}

	result := []store.SearchResult{}
	now := time.Now()
	pricedIDs := map[int64]bool{}
	for key, item := range m.markets[market] {
		id := store.ItemID(key)
		pricedIDs[id] = true
		if query.OnAuction != nil && !*query.OnAuction {
			continue
		}
		stored := m.items[id]
		displayName := store.DisplayItemName(stored.Name, stored.Names, query.Locale)
		if !matchesName(key, id, stored, displayName) {
			continue
		}
		meta := localizedMemMeta(stored, query.Locale)
		if !matchesFilters(meta, item, query) {
			continue
		}
		if (query.Dungeon != "" || query.DungeonID != nil) && !hasDungeonLoot(m.sources[id], query.Dungeon, query.DungeonID) {
			continue
		}
		sources := m.sourcesForLocked(id, query.Locale)
		sampleCount := m.samples[market][key]
		result = append(result, store.SearchResult{
			Key:           key,
			ItemID:        id,
			Name:          displayName,
			Quality:       meta.Quality,
			Price:         item.Price,
			Quantity:      item.Quantity,
			Listings:      item.Listings,
			Scanned:       item.Scanned,
			Samples:       sampleCount,
			Confidence:    store.PriceConfidence(item.Scanned, int(item.Listings), sampleCount, now),
			ItemLevel:     meta.ItemLevel,
			RequiredLevel: meta.RequiredLevel,
			BindType:      meta.BindType,
			InventoryType: meta.InventoryType,
			EquipLoc:      derefString(meta.EquipLoc),
			Armor:         meta.Armor,
			DamageMin:     meta.DamageMin,
			DamageMax:     meta.DamageMax,
			Delay:         meta.Delay,
			VendorPrice:   meta.VendorPrice,
			MaxStack:      meta.MaxStack,
			UniqueItem:    meta.UniqueItem,
			SetID:         meta.SetID,
			Traits:        meta.Traits,
			HasDetails:    len(meta.Details) > 0,
			OnAuction:     true,
			Sources:       sources,
		})
	}

	priceFilter := query.MinPrice != nil || query.MaxPrice != nil
	for id := range m.items {
		if pricedIDs[id] || len(m.sources[id]) == 0 {
			continue
		}
		if priceFilter || query.InStock {
			continue
		}
		if query.OnAuction != nil && *query.OnAuction {
			continue
		}
		key := "i:" + strconv.FormatInt(id, 10)
		stored := m.items[id]
		displayName := store.DisplayItemName(stored.Name, stored.Names, query.Locale)
		if !matchesName(key, id, stored, displayName) {
			continue
		}
		meta := localizedMemMeta(stored, query.Locale)
		if !matchesFilters(meta, store.SnapshotItem{}, query) {
			continue
		}
		if (query.Dungeon != "" || query.DungeonID != nil) && !hasDungeonLoot(m.sources[id], query.Dungeon, query.DungeonID) {
			continue
		}
		sources := m.sourcesForLocked(id, query.Locale)
		result = append(result, store.SearchResult{
			Key:           key,
			ItemID:        id,
			Name:          displayName,
			Quality:       meta.Quality,
			Price:         0,
			Quantity:      0,
			Listings:      0,
			Scanned:       0,
			Confidence:    "unknown",
			ItemLevel:     meta.ItemLevel,
			RequiredLevel: meta.RequiredLevel,
			BindType:      meta.BindType,
			InventoryType: meta.InventoryType,
			EquipLoc:      derefString(meta.EquipLoc),
			Armor:         meta.Armor,
			DamageMin:     meta.DamageMin,
			DamageMax:     meta.DamageMax,
			Delay:         meta.Delay,
			VendorPrice:   meta.VendorPrice,
			MaxStack:      meta.MaxStack,
			UniqueItem:    meta.UniqueItem,
			SetID:         meta.SetID,
			Traits:        meta.Traits,
			HasDetails:    len(meta.Details) > 0,
			OnAuction:     false,
			Sources:       sources,
		})
	}

	sortSearchResults(result, query.Sort, query.Dir)
	total := int64(len(result))
	start := (query.Page - 1) * query.Limit
	if start > len(result) {
		start = len(result)
	}
	end := start + query.Limit
	if end > len(result) {
		end = len(result)
	}
	return store.SearchPage{Items: result[start:end], Total: total}, nil
}

func localizedMemMeta(meta store.ItemMeta, locale string) store.ItemMeta {
	normalized := store.NormalizeDisplayLocale(locale)
	if normalized == "" || store.IsEnglishLocale(normalized) {
		return meta
	}
	loc, ok := meta.Localized[normalized]
	if !ok || len(loc.Details) == 0 {
		return meta
	}
	meta.Details = loc.Details
	if len(loc.Traits) > 0 {
		meta.Traits = loc.Traits
	}
	meta.DetailsVersion = loc.DetailsVersion
	meta.DetailsUpdated = loc.DetailsUpdated
	return meta
}

func hasDungeonLoot(sources []store.ItemSource, dungeon string, dungeonID *int64) bool {
	dungeon = strings.TrimSpace(dungeon)
	if dungeon == "" && dungeonID == nil {
		return true
	}
	for _, source := range sources {
		if !strings.EqualFold(source.Kind, "loot") ||
			!strings.EqualFold(source.Note, "dungeon") {
			continue
		}
		if dungeonID != nil && *dungeonID > 0 {
			if source.SourceID == *dungeonID {
				return true
			}
			continue
		}
		if dungeon != "" && strings.EqualFold(strings.TrimSpace(source.Zone), dungeon) {
			return true
		}
	}
	return false
}

func matchesFilters(meta store.ItemMeta, item store.SnapshotItem, query store.SearchQuery) bool {
	if len(query.Qualities) > 0 {
		found := false
		for _, quality := range query.Qualities {
			if meta.Quality == quality {
				found = true
				break
			}
		}
		if !found {
			return false
		}
	}
	if query.ClassID != nil && meta.ClassID != *query.ClassID {
		return false
	}
	if query.SubclassID != nil && meta.SubclassID != *query.SubclassID {
		return false
	}
	if query.InventoryType != nil && (meta.InventoryType == nil || *meta.InventoryType != *query.InventoryType) {
		return false
	}
	if query.MinIlvl != nil && (meta.ItemLevel == nil || *meta.ItemLevel < *query.MinIlvl) {
		return false
	}
	if query.MaxIlvl != nil && (meta.ItemLevel == nil || *meta.ItemLevel > *query.MaxIlvl) {
		return false
	}
	if query.MinReqLevel != nil && (meta.RequiredLevel == nil || *meta.RequiredLevel < *query.MinReqLevel) {
		return false
	}
	if query.MaxReqLevel != nil && (meta.RequiredLevel == nil || *meta.RequiredLevel > *query.MaxReqLevel) {
		return false
	}
	if query.MinPrice != nil && item.Price < *query.MinPrice {
		return false
	}
	if query.MaxPrice != nil && item.Price > *query.MaxPrice {
		return false
	}
	if query.InStock && item.Quantity <= 0 {
		return false
	}
	if !matchesStats(meta, query) {
		return false
	}
	if !matchesTraits(meta, query) {
		return false
	}
	if text := strings.TrimSpace(query.Text); text != "" {
		if !strings.Contains(strings.ToLower(store.DeriveDetailsText(meta.Details)), strings.ToLower(text)) {
			return false
		}
	}
	return true
}

func matchesTraits(meta store.ItemMeta, query store.SearchQuery) bool {
	if len(query.Traits) == 0 {
		return true
	}
	var traits map[string]any
	if len(meta.Traits) > 0 {
		_ = json.Unmarshal(meta.Traits, &traits)
	}
	for _, filter := range query.Traits {
		value, ok := traits[filter.Key]
		if !ok {
			return false
		}
		number, ok := value.(float64)
		if !ok {
			return false
		}
		if filter.Min != nil && number < *filter.Min {
			return false
		}
		if filter.Max != nil && number > *filter.Max {
			return false
		}
	}
	return true
}

func matchesStats(meta store.ItemMeta, query store.SearchQuery) bool {
	if len(query.Stats) == 0 && !query.HasStats {
		return true
	}
	var stats map[string]any
	if len(meta.Stats) > 0 {
		_ = json.Unmarshal(meta.Stats, &stats)
	}
	if query.HasStats && len(stats) == 0 {
		return false
	}
	for _, filter := range query.Stats {
		value, ok := stats[filter.Key]
		if !ok {
			return false
		}
		number, ok := value.(float64)
		if !ok {
			return false
		}
		if filter.Min != nil && number < *filter.Min {
			return false
		}
		if filter.Max != nil && number > *filter.Max {
			return false
		}
	}
	return true
}

func sortSearchResults(items []store.SearchResult, sortKey, dir string) {
	desc := sortDescending(sortKey, dir)
	sort.SliceStable(items, func(i, j int) bool {
		a, b := items[i], items[j]
		if sortKey != "name" && sortKey != "ilvl" && sortKey != "quality" && a.OnAuction != b.OnAuction {
			return a.OnAuction
		}
		cmp := 0
		switch sortKey {
		case "name":
			cmp = strings.Compare(a.Name, b.Name)
		case "ilvl":
			cmp = compareInts(intValue(a.ItemLevel), intValue(b.ItemLevel))
		case "quality":
			cmp = compareInts(a.Quality, b.Quality)
		case "scanned":
			cmp = compareInt64s(a.Scanned, b.Scanned)
		default:
			cmp = compareInt64s(a.Price, b.Price)
			if cmp == 0 {
				cmp = strings.Compare(a.Name, b.Name)
			}
		}
		if cmp == 0 {
			cmp = strings.Compare(a.Key, b.Key)
		}
		if desc {
			return cmp > 0
		}
		return cmp < 0
	})
}

func sortDescending(sortKey, dir string) bool {
	switch dir {
	case "asc":
		return false
	case "desc":
		return true
	}
	switch sortKey {
	case "ilvl", "quality", "scanned":
		return true
	default:
		return false
	}
}

func compareInts(a, b int) int {
	switch {
	case a < b:
		return -1
	case a > b:
		return 1
	default:
		return 0
	}
}

func compareInt64s(a, b int64) int {
	switch {
	case a < b:
		return -1
	case a > b:
		return 1
	default:
		return 0
	}
}

func intValue(value *int) int {
	if value == nil {
		return -1
	}
	return *value
}

func derefString(value *string) string {
	if value == nil {
		return ""
	}
	return *value
}

func formatItemID(id int64) string {
	return strconv.FormatInt(id, 10)
}

func placeholderDetails(raw json.RawMessage) bool {
	var details struct {
		Lines []struct {
			Type int    `json:"type"`
			Left string `json:"left"`
		} `json:"lines"`
	}
	if json.Unmarshal(raw, &details) != nil {
		return false
	}
	if len(details.Lines) != 1 {
		return false
	}
	line := details.Lines[0]
	return line.Type == 41 || strings.Contains(line.Left, "Retrieving item information")
}

// Facets returns the classes/subclasses with at least one displayable item in
// the market (priced keys plus metadata-only sourced items).
func (m *MemStore) Facets(_ context.Context, market, locale string) (store.Facets, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	displayLocale := store.NormalizeDisplayLocale(locale)
	if displayLocale == "" {
		displayLocale = store.LocaleEnglish
	}
	result := store.Facets{Market: market, Classes: []store.ClassFacet{}, Dungeons: []store.DungeonFacet{}}
	byClass := map[int]map[int]bool{}
	candidateIDs := map[int64]bool{}
	add := func(id int64) {
		meta, ok := m.items[id]
		if !ok || meta.ClassID < 0 || meta.SubclassID < 0 {
			return
		}
		subs := byClass[meta.ClassID]
		if subs == nil {
			subs = map[int]bool{}
			byClass[meta.ClassID] = subs
		}
		subs[meta.SubclassID] = true
	}
	priced := map[int64]bool{}
	for key := range m.markets[market] {
		id := store.ItemID(key)
		priced[id] = true
		candidateIDs[id] = true
		add(id)
	}
	for id := range m.sources {
		if priced[id] || len(m.sources[id]) == 0 {
			continue
		}
		candidateIDs[id] = true
		add(id)
	}
	type dungeonKey struct {
		id   int64
		name string
	}
	dungeonSet := map[dungeonKey]bool{}
	for id := range candidateIDs {
		for _, source := range m.sources[id] {
			if !strings.EqualFold(source.Kind, "loot") || !strings.EqualFold(source.Note, "dungeon") {
				continue
			}
			name := strings.TrimSpace(source.Zone)
			if source.SourceID > 0 {
				key := fmt.Sprintf("dungeon|%d|%s", source.SourceID, displayLocale)
				if localized := strings.TrimSpace(m.sourceNames[key]); localized != "" {
					name = localized
				} else if localized := strings.TrimSpace(m.sourceNames[fmt.Sprintf("dungeon|%d|enUS", source.SourceID)]); localized != "" {
					name = localized
				}
				if name != "" {
					dungeonSet[dungeonKey{id: source.SourceID, name: name}] = true
				}
			} else if name != "" {
				dungeonSet[dungeonKey{id: 0, name: name}] = true
			}
		}
	}
	for entry := range dungeonSet {
		result.Dungeons = append(result.Dungeons, store.DungeonFacet{ID: entry.id, Name: entry.name})
	}
	sort.Slice(result.Dungeons, func(i, j int) bool {
		ni, nj := strings.ToLower(result.Dungeons[i].Name), strings.ToLower(result.Dungeons[j].Name)
		if ni == nj {
			return result.Dungeons[i].ID < result.Dungeons[j].ID
		}
		return ni < nj
	})
	classes := make([]int, 0, len(byClass))
	for classID := range byClass {
		classes = append(classes, classID)
	}
	sort.Ints(classes)
	for _, classID := range classes {
		subs := make([]int, 0, len(byClass[classID]))
		for subclassID := range byClass[classID] {
			subs = append(subs, subclassID)
		}
		sort.Ints(subs)
		result.Classes = append(result.Classes, store.ClassFacet{
			ClassID:    classID,
			Subclasses: subs,
		})
	}
	return result, nil
}

func (m *MemStore) MissingItemDetails(_ context.Context, market string, force bool, limit int) ([]int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if limit < 1 {
		limit = 500
	}
	if limit > 2000 {
		limit = 2000
	}
	seen := map[int64]bool{}
	result := []int64{}
	for key := range m.markets[market] {
		id := store.ItemID(key)
		if id <= 0 || seen[id] {
			continue
		}
		seen[id] = true
		meta := m.items[id]
		if !force && len(meta.Details) > 0 && !placeholderDetails(meta.Details) {
			continue
		}
		result = append(result, id)
	}
	sort.Slice(result, func(i, j int) bool { return result[i] < result[j] })
	if len(result) > limit {
		result = result[:limit]
	}
	return result, nil
}

func (m *MemStore) ActiveScanners(_ context.Context, market string, since time.Time) (int, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	seen := map[string]bool{}
	for _, job := range m.jobs {
		if job.Market == market && job.Status == "done" && job.ScannedAt.After(since) {
			seen[job.ClientID] = true
		}
	}
	return len(seen), nil
}

func (m *MemStore) Stats(_ context.Context, market string, hours int, locale string) (store.Stats, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	if hours < 1 {
		hours = 1
	}
	if hours > 720 {
		hours = 720
	}
	now := time.Now()
	hist := m.history[market]

	freshness := memFreshness(m.markets[market], hist, now)

	bucketSet := map[int64]bool{}
	for _, points := range hist {
		for bucket := range points {
			bucketSet[bucket] = true
		}
	}
	buckets := make([]int64, 0, len(bucketSet))
	for bucket := range bucketSet {
		buckets = append(buckets, bucket)
	}
	sort.Slice(buckets, func(i, j int) bool { return buckets[i] < buckets[j] })

	if len(buckets) == 0 {
		return store.BuildStats(store.StatsBuildInput{
			Market:    market,
			Now:       now,
			Hours:     hours,
			Freshness: freshness,
		}), nil
	}

	firstBucket := buckets[0]
	currentBucket := buckets[len(buckets)-1]
	cutoff := now.Add(-time.Duration(hours) * time.Hour).Unix()
	refBucket := int64(0)
	for _, bucket := range buckets {
		if bucket <= cutoff {
			refBucket = bucket
		}
	}
	if refBucket == 0 {
		refBucket = firstBucket
	}

	current := memBucketItems(hist, currentBucket)
	reference := memBucketItems(hist, refBucket)

	meta := make(map[int64]store.StatsItemMetaInfo, len(m.items))
	for id, item := range m.items {
		meta[id] = store.StatsItemMetaInfo{
			Name:    store.DisplayItemName(item.Name, item.Names, locale),
			Quality: item.Quality,
			ClassID: item.ClassID,
		}
	}

	points := []store.StatsPoint{}
	matched := 0
	for _, bucket := range buckets {
		if bucket < refBucket {
			continue
		}
		items := memBucketItems(hist, bucket)
		ratios := make([]float64, 0, len(items))
		for id, item := range items {
			base, ok := reference[id]
			if !ok || base.Price < 10000 || item.Price <= 0 {
				continue
			}
			ratios = append(ratios, float64(item.Price)/float64(base.Price))
		}
		if len(ratios) == 0 {
			continue
		}
		sort.Float64s(ratios)
		var median float64
		mid := len(ratios) / 2
		if len(ratios)%2 == 1 {
			median = ratios[mid]
		} else {
			median = (ratios[mid-1] + ratios[mid]) / 2
		}
		points = append(points, store.StatsPoint{T: bucket, Value: memRound1(median * 100)})
		if bucket == currentBucket {
			matched = len(ratios)
		}
	}

	since := now.Add(-time.Duration(hours) * time.Hour).Unix()
	newCount := 0
	newItems := []store.StatsItem{}
	for key, pointsByBucket := range hist {
		if len(pointsByBucket) == 0 {
			continue
		}
		min := int64(0)
		for bucket := range pointsByBucket {
			if min == 0 || bucket < min {
				min = bucket
			}
		}
		if min < since {
			continue
		}
		newCount++
		id := store.ItemID(key)
		itemMeta := m.items[id]
		item := store.StatsItem{
			ItemID:  id,
			Key:     key,
			Name:    store.DisplayItemName(itemMeta.Name, itemMeta.Names, locale),
			Quality: itemMeta.Quality,
		}
		if latest, ok := m.markets[market][key]; ok {
			item.Price = latest.Price
			item.Quantity = latest.Quantity
		} else if point, ok := pointsByBucket[min]; ok {
			item.Price = point.Min
			item.Quantity = point.Quantity
		}
		newItems = append(newItems, item)
	}
	sort.Slice(newItems, func(i, j int) bool {
		vi := newItems[i].Price * newItems[i].Quantity
		vj := newItems[j].Price * newItems[j].Quantity
		if vi == vj {
			return newItems[i].ItemID < newItems[j].ItemID
		}
		return vi > vj
	})
	if len(newItems) > 8 {
		newItems = newItems[:8]
	}

	refKeys := memKeysAt(hist, refBucket)
	curKeys := memKeysAt(hist, currentBucket)
	delisted := int64(0)
	for key := range refKeys {
		if !curKeys[key] {
			delisted++
		}
	}

	return store.BuildStats(store.StatsBuildInput{
		Market:          market,
		Now:             now,
		Hours:           hours,
		CurrentBucket:   currentBucket,
		ReferenceBucket: refBucket,
		FirstBucket:     firstBucket,
		Current:         current,
		Reference:       reference,
		Meta:            meta,
		IndexPoints:     points,
		IndexMatched:    matched,
		NewItems:        newItems,
		NewItemsCount:   newCount,
		Delisted:        delisted,
		Freshness:       freshness,
	}), nil
}

func memBucketItems(hist map[string]map[int64]store.HistoryPoint, bucket int64) map[int64]store.StatsItemAtBucket {
	result := map[int64]store.StatsItemAtBucket{}
	for key, points := range hist {
		point, ok := points[bucket]
		if !ok {
			continue
		}
		id := store.ItemID(key)
		if id == 0 {
			continue
		}
		item, exists := result[id]
		if !exists {
			item = store.StatsItemAtBucket{Price: point.Min}
		} else if point.Min < item.Price {
			item.Price = point.Min
		}
		item.Quantity += point.Quantity
		item.Offers++
		result[id] = item
	}
	return result
}

func memKeysAt(hist map[string]map[int64]store.HistoryPoint, bucket int64) map[string]bool {
	keys := map[string]bool{}
	for key, points := range hist {
		if _, ok := points[bucket]; ok {
			keys[key] = true
		}
	}
	return keys
}

func memFreshness(latest map[string]store.SnapshotItem, hist map[string]map[int64]store.HistoryPoint, now time.Time) store.StatsFreshness {
	var fresh store.StatsFreshness
	for _, item := range latest {
		if item.Scanned > fresh.LastScan {
			fresh.LastScan = item.Scanned
		}
	}
	if fresh.LastScan > 0 {
		fresh.LastScanAgeMin = memRound1(now.Sub(time.Unix(fresh.LastScan, 0)).Minutes())
	}
	seen := map[int64]bool{}
	cutoff := now.Add(-24 * time.Hour).Unix()
	for _, points := range hist {
		for bucket := range points {
			if bucket >= cutoff {
				seen[bucket] = true
			}
		}
	}
	fresh.Scans24h = len(seen)
	return fresh
}

func memRound1(value float64) float64 {
	return math.Round(value*10) / 10
}

func (m *MemStore) MissingLocalizedIDs(_ context.Context, locale string, limit int) ([]int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if limit < 1 {
		limit = 20000
	}
	if limit > 50000 {
		limit = 50000
	}
	english := store.IsEnglishLocale(locale)
	ids := []int64{}
	for id, meta := range m.items {
		hasName := strings.TrimSpace(meta.Names[locale]) != ""
		if !hasName && english && len(meta.Names) == 0 && strings.TrimSpace(meta.Name) != "" {
			hasName = true
		}
		hasDetails := len(meta.Details) > 0
		if !english {
			loc := meta.Localized[locale]
			hasDetails = len(loc.Details) > 0
		}
		if hasName && hasDetails {
			continue
		}
		ids = append(ids, id)
	}
	sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
	if len(ids) > limit {
		ids = ids[:limit]
	}
	return ids, nil
}

func (m *MemStore) memCraftCostsLocked(market string, sources []store.ItemSource, locale string) []store.CraftCost {
	var costs []store.CraftCost
	now := time.Now()
	for _, source := range sources {
		if !strings.EqualFold(source.Kind, "craft") || len(source.Reagents) == 0 {
			continue
		}
		cost := store.CraftCost{
			RecipeID:   source.SourceID,
			Profession: source.Name,
			RecipeName: source.Note,
			Reagents:   make([]store.CraftReagentCost, 0, len(source.Reagents)),
		}
		for _, reagent := range source.Reagents {
			meta, ok := m.items[reagent.ItemID]
			name := ""
			if ok {
				name = store.DisplayItemName(meta.Name, meta.Names, locale)
			}
			if name == "" {
				name = fmt.Sprintf("Item #%d", reagent.ItemID)
			}
			row := store.CraftReagentCost{
				ItemID:   reagent.ItemID,
				Name:     name,
				Quantity: reagent.Quantity,
			}
			// Prefer the plain item key, then any variant key, at the lowest price.
			var price int64
			var scanned int64
			var listings int
			var samples int
			plainKey := "i:" + strconv.FormatInt(reagent.ItemID, 10)
			if item, exists := m.markets[market][plainKey]; exists && item.Price > 0 {
				price = item.Price
				scanned = item.Scanned
				listings = int(item.Listings)
				samples = m.samples[market][plainKey]
			} else {
				for priceKey, item := range m.markets[market] {
					if item.Price <= 0 || store.ItemID(priceKey) != reagent.ItemID {
						continue
					}
					if price == 0 || item.Price < price {
						price = item.Price
						scanned = item.Scanned
						listings = int(item.Listings)
						samples = m.samples[market][priceKey]
					}
				}
			}
			if price > 0 {
				row.PriceKnown = true
				row.UnitPrice = price
				row.Total = price * int64(reagent.Quantity)
				row.Scanned = scanned
				row.Confidence = store.PriceConfidence(scanned, listings, samples, now)
				cost.Total += row.Total
			} else {
				row.Confidence = "unknown"
				cost.Missing++
			}
			cost.Reagents = append(cost.Reagents, row)
		}
		cost.Complete = cost.Missing == 0
		costs = append(costs, cost)
	}
	return costs
}

func (m *MemStore) ItemDetail(_ context.Context, market, key, locale string) (store.ItemDetail, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	meta, ok := m.items[store.ItemID(key)]
	if !ok {
		return store.ItemDetail{}, store.ErrNotFound
	}
	meta = localizedMemMeta(meta, locale)
	detail := store.ItemDetail{ItemMeta: meta}
	detail.Name = store.DisplayItemName(meta.Name, meta.Names, locale)
	detail.Sources = m.sourcesForLocked(meta.ID, locale)
	detail.CraftCosts = m.memCraftCostsLocked(market, detail.Sources, locale)
	if item, ok := m.markets[market][key]; ok {
		detail.Price = item.Price
		detail.Quantity = item.Quantity
		detail.Listings = item.Listings
		detail.Scanned = item.Scanned
		detail.Samples = m.samples[market][key]
		detail.Confidence = store.PriceConfidence(detail.Scanned, int(detail.Listings), detail.Samples, time.Now())
		detail.OnAuction = true
	} else {
		detail.Confidence = "unknown"
	}
	return detail, nil
}

func (m *MemStore) ItemHistory(ctx context.Context, market, key string, limit int, locale string) (store.History, error) {
	return m.HistoryPoints(ctx, market, key, "hour", time.Unix(0, 0), limit, locale)
}

func (m *MemStore) HistoryPoints(_ context.Context, market, key, resolution string, since time.Time, limit int, locale string) (store.History, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	history := store.History{Market: market, Key: key, Resolution: resolution, Points: []store.HistoryPoint{}}
	meta := m.items[store.ItemID(key)]
	history.Name = store.DisplayItemName(meta.Name, meta.Names, locale)
	if since.IsZero() {
		since = time.Unix(0, 0)
	}

	var source map[string]map[int64]store.HistoryPoint
	switch resolution {
	case "1m", "raw":
		source = m.minute[market]
	case "15m":
		source = m.quarter[market]
	default:
		source = m.history[market]
	}
	for bucket, point := range source[key] {
		if bucket >= since.Unix() {
			point.Bucket = bucket
			history.Points = append(history.Points, point)
		}
	}

	sort.Slice(history.Points, func(i, j int) bool {
		return history.Points[i].Bucket < history.Points[j].Bucket
	})
	if limit > 0 && len(history.Points) > limit {
		history.Points = history.Points[len(history.Points)-limit:]
	}
	return history, nil
}

func (m *MemStore) CleanupHistory(context.Context) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	minuteCutoff := time.Now().Add(-12 * time.Hour).Unix()
	quarterCutoff := time.Now().Add(-7 * 24 * time.Hour).Unix()
	cleanupBuckets(m.minute, minuteCutoff)
	cleanupBuckets(m.quarter, quarterCutoff)
	return nil
}

func cleanupBuckets(target map[string]map[string]map[int64]store.HistoryPoint, cutoff int64) {
	for market, byKey := range target {
		for key, points := range byKey {
			for bucket := range points {
				if bucket < cutoff {
					delete(points, bucket)
				}
			}
			if len(points) == 0 {
				delete(byKey, key)
			}
		}
		if len(byKey) == 0 {
			delete(target, market)
		}
	}
}

func (m *MemStore) ItemMarkets(_ context.Context, key string) ([]store.MarketPrice, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	result := []store.MarketPrice{}
	for market, items := range m.markets {
		item, ok := items[key]
		if !ok {
			continue
		}
		result = append(result, store.MarketPrice{
			Market:   market,
			Price:    item.Price,
			Quantity: item.Quantity,
			Listings: item.Listings,
			Scanned:  item.Scanned,
		})
	}
	sort.Slice(result, func(i, j int) bool {
		if result[i].Price != result[j].Price {
			return result[i].Price < result[j].Price
		}
		return result[i].Market < result[j].Market
	})
	return result, nil
}

func (m *MemStore) CreateLoginCode(_ context.Context, codeHash []byte, clientID, character string, expires time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.codes[hex.EncodeToString(codeHash)] = store.LoginGrant{
		ClientID: clientID, Character: character, ExpiresAt: expires,
	}
	m.codeSeen[clientID] = time.Now()
	m.trackCharacterLocked(clientID, character)
	return nil
}

func (m *MemStore) CountLiveClients(_ context.Context, since time.Time) (int, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	seen := map[string]bool{}
	for clientID, at := range m.codeSeen {
		if !at.Before(since) {
			seen[clientID] = true
		}
	}
	return len(seen), nil
}

func (m *MemStore) RedeemLoginCode(_ context.Context, codeHash []byte, now time.Time) (store.LoginGrant, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	key := hex.EncodeToString(codeHash)
	grant, ok := m.codes[key]
	if !ok || m.used[key] || !grant.ExpiresAt.After(now) {
		return store.LoginGrant{}, store.ErrNotFound
	}
	m.used[key] = true
	return grant, nil
}

func (m *MemStore) CreateWebSession(_ context.Context, tokenHash []byte, clientID, character string, expires time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.sessions[hex.EncodeToString(tokenHash)] = store.WebSession{
		ClientID: clientID, Character: character, ExpiresAt: expires,
	}
	m.trackCharacterLocked(clientID, character)
	return nil
}

func (m *MemStore) WebSession(_ context.Context, tokenHash []byte, now time.Time) (store.WebSession, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	session, ok := m.sessions[hex.EncodeToString(tokenHash)]
	if !ok || !session.ExpiresAt.After(now) {
		return store.WebSession{}, store.ErrNotFound
	}
	return session, nil
}

func (m *MemStore) DeleteWebSession(_ context.Context, tokenHash []byte) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	delete(m.sessions, hex.EncodeToString(tokenHash))
	return nil
}

func watchKey(clientID, character string) string {
	return clientID + "\x00" + character
}

func (m *MemStore) WatchList(_ context.Context, clientID, character string) (store.WatchList, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	list, ok := m.watches[watchKey(clientID, character)]
	if !ok {
		return store.WatchList{Character: character, Items: []string{}}, nil
	}
	list.Items = append([]string{}, list.Items...)
	return list, nil
}

func (m *MemStore) SetWatchList(_ context.Context, clientID, character string, items []string) (store.WatchList, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if items == nil {
		items = []string{}
	}
	list := store.WatchList{
		Character: character,
		Items:     append([]string{}, items...),
		UpdatedAt: time.Now().Unix(),
	}
	m.watches[watchKey(clientID, character)] = list
	m.trackCharacterLocked(clientID, character)
	return list, nil
}

func (m *MemStore) Markets(context.Context) ([]string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var markets []string
	for market := range m.markets {
		markets = append(markets, market)
	}
	sort.Strings(markets)
	return markets, nil
}

func (m *MemStore) AdminUsers(_ context.Context) ([]store.AdminUser, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	users := make([]store.AdminUser, 0, len(m.clients))
	index := map[string]int{}
	for id, client := range m.clients {
		user := store.AdminUser{
			ID:         id,
			Status:     client.Status,
			CreatedAt:  client.CreatedAt.Unix(),
			LastSeen:   m.lastSeen[id],
			Characters: []string{},
			Markets:    []string{},
		}
		if chars := m.clientCharacters[id]; len(chars) > 0 {
			for char := range chars {
				user.Characters = append(user.Characters, char)
			}
			sort.Strings(user.Characters)
		}
		index[id] = len(users)
		users = append(users, user)
	}
	marketSets := map[string]map[string]bool{}
	for _, scan := range m.scanLog {
		i, ok := index[scan.ClientID]
		if !ok {
			continue
		}
		users[i].Scans++
		if scan.ScannedAt > users[i].LastScan {
			users[i].LastScan = scan.ScannedAt
		}
		if marketSets[scan.ClientID] == nil {
			marketSets[scan.ClientID] = map[string]bool{}
		}
		marketSets[scan.ClientID][scan.Market] = true
	}
	for id, set := range marketSets {
		i, ok := index[id]
		if !ok {
			continue
		}
		for market := range set {
			users[i].Markets = append(users[i].Markets, market)
		}
		sort.Strings(users[i].Markets)
	}
	sort.Slice(users, func(i, j int) bool {
		if users[i].LastScan != users[j].LastScan {
			return users[i].LastScan > users[j].LastScan
		}
		return users[i].ID < users[j].ID
	})
	return users, nil
}

func (m *MemStore) Coverage(_ context.Context, market string, freshHours int) (store.Coverage, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if freshHours < 1 {
		freshHours = 1
	}
	cutoff := time.Now().Add(-time.Duration(freshHours) * time.Hour).Unix()

	type unitAgg struct {
		items  map[int64]bool
		offers int
		fresh  int
		stale  int
		last   int64
	}
	byUnit := map[[2]int]*unitAgg{}
	for key, item := range m.markets[market] {
		id := store.ItemID(key)
		meta := m.items[id]
		unit := [2]int{meta.ClassID, meta.SubclassID}
		agg := byUnit[unit]
		if agg == nil {
			agg = &unitAgg{items: map[int64]bool{}}
			byUnit[unit] = agg
		}
		agg.items[id] = true
		agg.offers++
		if item.Scanned >= cutoff {
			agg.fresh++
		} else {
			agg.stale++
		}
		if item.Scanned > agg.last {
			agg.last = item.Scanned
		}
	}

	units := make([][2]int, 0, len(byUnit))
	for unit := range byUnit {
		units = append(units, unit)
	}
	sort.Slice(units, func(i, j int) bool {
		if units[i][0] != units[j][0] {
			return units[i][0] < units[j][0]
		}
		return units[i][1] < units[j][1]
	})

	coverage := store.Coverage{
		Market:      market,
		GeneratedAt: time.Now().Unix(),
		FreshHours:  freshHours,
		Units:       []store.CoverageUnit{},
		Metadata:    m.metadataCountsLocked(market, 0),
	}
	for _, unit := range units {
		agg := byUnit[unit]
		row := store.CoverageUnit{
			ClassID:    unit[0],
			SubclassID: unit[1],
			Items:      len(agg.items),
			Offers:     agg.offers,
			Fresh:      agg.fresh,
			Stale:      agg.stale,
			LastScan:   agg.last,
		}
		coverage.Units = append(coverage.Units, row)
		coverage.Totals.Items += row.Items
		coverage.Totals.Offers += row.Offers
		coverage.Totals.Fresh += row.Fresh
		coverage.Totals.Stale += row.Stale
	}
	return coverage, nil
}

func (m *MemStore) MetadataCounts(_ context.Context, market string, limit int) (store.MetadataCounts, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.metadataCountsLocked(market, limit), nil
}

func (m *MemStore) metadataCountsLocked(market string, limit int) store.MetadataCounts {
	ids := map[int64]bool{}
	for key := range m.markets[market] {
		id := store.ItemID(key)
		if id > 0 {
			ids[id] = true
		}
	}
	counts := store.MetadataCounts{Items: len(ids)}
	missing := []int64{}
	for id := range ids {
		meta, ok := m.items[id]
		hasDetails := ok && len(meta.Details) > 0 && !placeholderDetails(meta.Details)
		if hasDetails {
			counts.Details++
		} else {
			missing = append(missing, id)
		}
		if ok && len(meta.Stats) > 0 {
			counts.WithStats++
		}
	}
	counts.MissingDetails = counts.Items - counts.Details
	counts.MissingStats = counts.Items - counts.WithStats
	sort.Slice(missing, func(i, j int) bool { return missing[i] < missing[j] })
	if limit > 0 {
		if limit > 200 {
			limit = 200
		}
		if len(missing) > limit {
			missing = missing[:limit]
		}
		counts.MissingDetailIDs = missing
	}
	return counts
}

func (m *MemStore) RecentScans(_ context.Context, market string, limit int) ([]store.ScanRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if limit < 1 {
		limit = 50
	}
	result := []store.ScanRecord{}
	for i := len(m.scanLog) - 1; i >= 0 && len(result) < limit; i-- {
		scan := m.scanLog[i]
		if market != "" && scan.Market != market {
			continue
		}
		result = append(result, scan)
	}
	return result, nil
}

func (m *MemStore) RecentJobs(_ context.Context, limit int) ([]store.AdminJob, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if limit < 1 {
		limit = 50
	}
	ids := make([]int64, 0, len(m.jobs))
	for id := range m.jobs {
		ids = append(ids, id)
	}
	sort.Slice(ids, func(i, j int) bool { return ids[i] > ids[j] })
	result := []store.AdminJob{}
	for _, id := range ids {
		if len(result) >= limit {
			break
		}
		job := m.jobs[id]
		result = append(result, store.AdminJob{
			ID:        job.ID,
			Market:    job.Market,
			ClientID:  job.ClientID,
			Status:    job.Status,
			Attempts:  job.Attempts,
			Error:     job.Error,
			ScannedAt: job.ScannedAt.Unix(),
			CreatedAt: job.CreatedAt.Unix(),
		})
	}
	return result, nil
}

func (m *MemStore) latestPriceLocked(key string) (int64, bool) {
	best := int64(0)
	var price int64
	found := false
	for _, items := range m.markets {
		item, ok := items[key]
		if !ok {
			continue
		}
		if !found || item.Scanned > best {
			best = item.Scanned
			price = item.Price
			found = true
		}
	}
	return price, found
}

func (m *MemStore) Alerts(_ context.Context, clientID, character string) ([]store.Alert, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.trackCharacterLocked(clientID, character)
	return m.alertsLocked(clientID, character), nil
}

func (m *MemStore) alertsLocked(clientID, character string) []store.Alert {
	result := []store.Alert{}
	for _, alert := range m.alertRows {
		if alert.ClientID != clientID || alert.Character != character {
			continue
		}
		if price, ok := m.latestPriceLocked(alert.Key); ok {
			alert.Price = price
		}
		result = append(result, alert)
	}
	sort.Slice(result, func(i, j int) bool { return result[i].Key < result[j].Key })
	return result
}

func (m *MemStore) SetAlerts(_ context.Context, clientID, character string, alerts []store.Alert) ([]store.Alert, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	keep := map[string]store.Alert{}
	for _, alert := range alerts {
		keep[alert.Key] = alert
	}
	for id, existing := range m.alertRows {
		if existing.ClientID == clientID && existing.Character == character && keep[existing.Key].Key == "" {
			delete(m.alertRows, id)
		}
	}
	now := time.Now().Unix()
	for _, alert := range alerts {
		var existing *store.Alert
		for _, row := range m.alertRows {
			if row.ClientID == clientID && row.Character == character && row.Key == alert.Key {
				copy := row
				existing = &copy
				break
			}
		}
		if existing != nil {
			updated := *existing
			if updated.Direction != alert.Direction || updated.Threshold != alert.Threshold {
				updated.Armed = true
				updated.TriggeredAt = 0
				updated.Price = 0
				updated.AckedAt = 0
			}
			updated.Direction = alert.Direction
			updated.Threshold = alert.Threshold
			m.alertRows[updated.ID] = updated
			continue
		}
		m.alertSeq++
		m.alertRows[m.alertSeq] = store.Alert{
			ID:        m.alertSeq,
			ClientID:  clientID,
			Character: character,
			Key:       alert.Key,
			Direction: alert.Direction,
			Threshold: alert.Threshold,
			Armed:     true,
			CreatedAt: now,
		}
	}
	return m.alertsLocked(clientID, character), nil
}

func (m *MemStore) PendingAlerts(_ context.Context, clientID string) ([]store.Alert, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	result := []store.Alert{}
	for _, alert := range m.alertRows {
		if alert.ClientID == clientID && alert.TriggeredAt > 0 && alert.AckedAt == 0 {
			result = append(result, alert)
		}
	}
	sort.Slice(result, func(i, j int) bool {
		if result[i].TriggeredAt != result[j].TriggeredAt {
			return result[i].TriggeredAt < result[j].TriggeredAt
		}
		return result[i].ID < result[j].ID
	})
	return result, nil
}

func (m *MemStore) AckAlerts(_ context.Context, clientID string, ids []int64) (int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	now := time.Now().Unix()
	var acked int64
	for _, id := range ids {
		alert, ok := m.alertRows[id]
		if !ok || alert.ClientID != clientID || alert.AckedAt != 0 {
			continue
		}
		alert.AckedAt = now
		m.alertRows[id] = alert
		acked++
	}
	return acked, nil
}

// evaluateAlertsLocked applies crossing logic for one client after an ingest.
func (m *MemStore) evaluateAlertsLocked(clientID string) {
	now := time.Now().Unix()
	for id, alert := range m.alertRows {
		if alert.ClientID != clientID {
			continue
		}
		price, ok := m.latestPriceLocked(alert.Key)
		if !ok {
			continue
		}
		triggered := (alert.Direction == "below" && price <= alert.Threshold) ||
			(alert.Direction == "above" && price >= alert.Threshold)
		switch {
		case alert.Armed && triggered:
			alert.Armed = false
			alert.TriggeredAt = now
			alert.Price = price
			m.alertRows[id] = alert
		case !alert.Armed && !triggered:
			alert.Armed = true
			alert.TriggeredAt = 0
			alert.Price = 0
			alert.AckedAt = 0
			m.alertRows[id] = alert
		}
	}
}
