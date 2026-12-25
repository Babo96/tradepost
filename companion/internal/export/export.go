package export

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"math"
	"os"
	"sort"
	"strconv"
	"strings"

	lua "github.com/yuin/gopher-lua"
)

type Item struct {
	Key      string
	Price    int64
	Quantity int64
	Listings int32
}

type Scan struct {
	Market    string
	ScannedAt int64
	Items     []Item
	Hash      string
}

// Reagent is one required craft material (item ID and quantity).
type Reagent struct {
	ItemID   int64 `json:"item_id"`
	Quantity int   `json:"quantity"`
}

// Source is one compact "where to get it" hint discovered during normal play.
type Source struct {
	Kind     string    `json:"kind"`
	Name     string    `json:"name,omitempty"`
	Zone     string    `json:"zone,omitempty"`
	Note     string    `json:"note,omitempty"`
	Price    int64     `json:"price,omitempty"`
	SourceID int64     `json:"source_id,omitempty"`
	Reagents []Reagent `json:"reagents,omitempty"`
}

// Meta is the client-side item cache uploaded separately from price scans.
// Optional fields are populated by the advanced/admin full metadata backfill.
type Meta struct {
	ID            int64
	Name          string
	Quality       int
	ClassID       int
	SubclassID    int
	Icon          int64
	ItemLevel     *int
	RequiredLevel *int
	BindType      *int
	InventoryType *int
	EquipLoc      *string
	Armor         *int
	DamageMin     *int
	DamageMax     *int
	Delay         *int
	VendorPrice   *int64
	MaxStack      *int
	UniqueItem    *bool
	SetID         *int
	Stats         map[string]float64
	Traits        map[string]float64
	Details       *Details
	Sources       []Source `json:"sources,omitempty"`
}

// Details is the compact rendered-tooltip representation stored by Meta.lua.
type Details struct {
	Lines []DetailLine `json:"lines"`
}

// DetailLine is one tooltip line. Textures and colors are intentionally absent.
type DetailLine struct {
	Left  string `json:"left,omitempty"`
	Right string `json:"right,omitempty"`
	Type  int    `json:"type"`
}

// MetaBatch is one acknowledged upload batch from TRADEPOST_META_BATCH.
type MetaBatch struct {
	Seq   int64
	Count int
	Items []Meta
}

func (m Meta) Hash() string {
	// json.Marshal sorts map keys, so the hash is stable across runs and
	// includes every optional metadata field plus stats/details. Version 2
	// invalidates state files written before locale-aware metadata storage so
	// every companion re-uploads its local names once.
	payload, err := json.Marshal(struct {
		Version int  `json:"v"`
		Meta    Meta `json:"meta"`
	}{3, m})
	if err != nil {
		payload = []byte(fmt.Sprintf("v3|%d|%s", m.ID, m.Name))
	}
	sum := sha256.Sum256(payload)
	return hex.EncodeToString(sum[:8])
}

type AuthRequest struct {
	Seq       int64
	Action    string
	Character string
	Market    string
	At        int64
}

type WatchSet struct {
	Updated int64
	Items   []string
}

type RingRequest struct {
	Market string
	At     int64
}

// MetaRequest asks the companion to refresh the data addon's missing item ID
// list for the addon's current client locale.
type MetaRequest struct {
	Locale string
	At     int64
}

type Data struct {
	Scans            []Scan
	Items            []Meta
	Details          []Meta
	MetaBatch        *MetaBatch
	Auth             *AuthRequest
	RingRequest      *RingRequest
	MetaRequest      *MetaRequest
	Watch            map[string]WatchSet
	Active           string
	ActiveMarket     string
	Locale           string
	CompanionRequest int64
}

func Load(path string) ([]Scan, error) {
	data, err := LoadData(path)
	if err != nil {
		return nil, err
	}
	return data.Scans, nil
}

func LoadData(path string) (Data, error) {
	if _, err := os.Stat(path); err != nil {
		if os.IsNotExist(err) {
			return Data{}, nil
		}
		return Data{}, err
	}

	L := lua.NewState()
	defer L.Close()
	if err := L.DoFile(path); err != nil {
		return Data{}, fmt.Errorf("parse SavedVariables: %w", err)
	}

	sources := loadSources(L)
	data := Data{
		Scans:            loadScans(L),
		Items:            loadItems(L),
		Details:          loadDetails(L),
		MetaBatch:        loadMetaBatch(L),
		Auth:             loadAuth(L),
		RingRequest:      loadRingRequest(L),
		MetaRequest:      loadMetaRequest(L),
		Watch:            loadWatch(L),
		Active:           loadActive(L),
		ActiveMarket:     loadActiveMarket(L),
		Locale:           loadLocale(L),
		CompanionRequest: loadCompanionRequest(L),
	}
	attachSources(data.Items, sources)
	attachSources(data.Details, sources)
	if data.MetaBatch != nil {
		attachSources(data.MetaBatch.Items, sources)
	}
	sort.Slice(data.Items, func(i, j int) bool { return data.Items[i].ID < data.Items[j].ID })
	sort.Slice(data.Details, func(i, j int) bool { return data.Details[i].ID < data.Details[j].ID })
	return data, nil
}

func attachSources(items []Meta, sources map[int64][]Source) {
	if len(sources) == 0 {
		return
	}
	for i := range items {
		list := sources[items[i].ID]
		if len(list) == 0 {
			continue
		}
		items[i].Sources = append([]Source(nil), list...)
	}
}

func sameSource(a, b Source) bool {
	if a.Kind != b.Kind || a.Name != b.Name || a.Zone != b.Zone ||
		a.Note != b.Note || a.Price != b.Price || a.SourceID != b.SourceID ||
		len(a.Reagents) != len(b.Reagents) {
		return false
	}
	for i := range a.Reagents {
		if a.Reagents[i] != b.Reagents[i] {
			return false
		}
	}
	return true
}

func loadSources(L *lua.LState) map[int64][]Source {
	table, ok := L.GetGlobal("TRADEPOST_ITEM_SOURCES").(*lua.LTable)
	if !ok {
		return nil
	}
	result := map[int64][]Source{}
	table.ForEach(func(key, value lua.LValue) {
		id := int64(lua.LVAsNumber(key))
		if id <= 0 {
			return
		}
		var records []string
		switch v := value.(type) {
		case lua.LString:
			records = append(records, string(v))
		case *lua.LTable:
			v.ForEach(func(_, entry lua.LValue) {
				if text, ok := entry.(lua.LString); ok {
					records = append(records, string(text))
				}
			})
		}
		var sources []Source
		for _, record := range records {
			source, ok := parseSource(record)
			if !ok {
				continue
			}
			sources = append(sources, source)
		}
		if len(sources) == 0 {
			return
		}
		sort.Slice(sources, func(i, j int) bool {
			a, b := sources[i], sources[j]
			if a.Kind != b.Kind {
				return a.Kind < b.Kind
			}
			if a.Name != b.Name {
				return a.Name < b.Name
			}
			if a.Zone != b.Zone {
				return a.Zone < b.Zone
			}
			if a.Note != b.Note {
				return a.Note < b.Note
			}
			if a.Price != b.Price {
				return a.Price < b.Price
			}
			return a.SourceID < b.SourceID
		})
		deduped := sources[:0]
		for _, source := range sources {
			if len(deduped) > 0 && sameSource(deduped[len(deduped)-1], source) {
				continue
			}
			deduped = append(deduped, source)
		}
		result[id] = deduped
	})
	if len(result) == 0 {
		return nil
	}
	return result
}

func parseReagents(raw string) []Reagent {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return nil
	}
	var result []Reagent
	seen := map[int64]int{}
	for _, part := range strings.Split(raw, ",") {
		pair := strings.SplitN(strings.TrimSpace(part), ":", 2)
		if len(pair) != 2 {
			continue
		}
		itemID, err := strconv.ParseInt(strings.TrimSpace(pair[0]), 10, 64)
		if err != nil || itemID <= 0 {
			continue
		}
		quantity, err := strconv.Atoi(strings.TrimSpace(pair[1]))
		if err != nil || quantity <= 0 || quantity > 10000 {
			continue
		}
		if idx, ok := seen[itemID]; ok {
			result[idx].Quantity = min(10000, result[idx].Quantity+quantity)
			continue
		}
		if len(result) >= 12 {
			break
		}
		seen[itemID] = len(result)
		result = append(result, Reagent{ItemID: itemID, Quantity: quantity})
	}
	return result
}

func parseSource(record string) (Source, bool) {
	parts := strings.SplitN(record, "\t", 7)
	kind := strings.ToLower(strings.TrimSpace(parts[0]))
	switch kind {
	case "vendor", "quest", "craft", "loot", "other":
	default:
		return Source{}, false
	}
	source := Source{Kind: kind}
	if len(parts) > 1 {
		source.Name = strings.TrimSpace(parts[1])
	}
	if len(parts) > 2 {
		source.Zone = strings.TrimSpace(parts[2])
	}
	if len(parts) > 3 {
		source.Note = strings.TrimSpace(parts[3])
	}
	if len(parts) > 4 {
		if price, err := strconv.ParseInt(strings.TrimSpace(parts[4]), 10, 64); err == nil && price > 0 {
			source.Price = price
		}
	}
	if len(parts) > 5 {
		if sourceID, err := strconv.ParseInt(strings.TrimSpace(parts[5]), 10, 64); err == nil && sourceID > 0 {
			source.SourceID = sourceID
		}
	}
	if len(parts) > 6 {
		source.Reagents = parseReagents(parts[6])
	}
	return source, true
}

func loadScans(L *lua.LState) []Scan {
	value := L.GetGlobal("TRADEPOST_EXPORT")
	table, ok := value.(*lua.LTable)
	if !ok {
		return nil
	}

	scansValue := table.RawGetString("scans")
	scansTable, ok := scansValue.(*lua.LTable)
	if !ok {
		return nil
	}

	var result []Scan
	scansTable.ForEach(func(_, value lua.LValue) {
		record, ok := value.(lua.LString)
		if !ok {
			return
		}
		scan, err := parseRecord(string(record))
		if err == nil && len(scan.Items) > 0 {
			result = append(result, scan)
		}
	})
	return result
}

func loadItems(L *lua.LState) []Meta {
	value := L.GetGlobal("TRADEPOST_ITEMS")
	table, ok := value.(*lua.LTable)
	if !ok {
		return nil
	}
	var result []Meta
	table.ForEach(func(key, value lua.LValue) {
		id := int64(lua.LVAsNumber(key))
		if id <= 0 {
			return
		}
		switch fields := value.(type) {
		case *lua.LTable:
			name := lua.LVAsString(fields.RawGetString("n"))
			if name == "" {
				return
			}
			meta := Meta{
				ID:         id,
				Name:       name,
				Quality:    int(lua.LVAsNumber(fields.RawGetString("q"))),
				ClassID:    int(lua.LVAsNumber(fields.RawGetString("c"))),
				SubclassID: int(lua.LVAsNumber(fields.RawGetString("s"))),
				Icon:       int64(lua.LVAsNumber(fields.RawGetString("i"))),
			}
			if vendor := optionalInt64(fields.RawGetString("v")); vendor != nil && *vendor > 0 {
				meta.VendorPrice = vendor
			}
			result = append(result, meta)
		case lua.LString:
			// Compact cache written by Compact.lua:
			// "name	icon	class	subclass	quality" (old)
			// "name	icon	class	subclass	quality	vendor_sell" (new)
			parts := strings.Split(string(fields), "\t")
			if (len(parts) != 5 && len(parts) != 6) || parts[0] == "" {
				return
			}
			icon, err1 := strconv.ParseInt(parts[1], 10, 64)
			classID, err2 := strconv.Atoi(parts[2])
			subclassID, err3 := strconv.Atoi(parts[3])
			quality, err4 := strconv.Atoi(parts[4])
			if err1 != nil || err2 != nil || err3 != nil || err4 != nil {
				return
			}
			meta := Meta{
				ID:         id,
				Name:       parts[0],
				Quality:    quality,
				ClassID:    classID,
				SubclassID: subclassID,
				Icon:       icon,
			}
			if len(parts) == 6 {
				if vendor, err := strconv.ParseInt(strings.TrimSpace(parts[5]), 10, 64); err == nil && vendor > 0 {
					meta.VendorPrice = &vendor
				}
			}
			result = append(result, meta)
		}
	})
	return result
}

func loadDetails(L *lua.LState) []Meta {
	table, ok := L.GetGlobal("TRADEPOST_ITEM_DETAILS").(*lua.LTable)
	if !ok {
		return nil
	}
	var result []Meta
	table.ForEach(func(key, value lua.LValue) {
		fields, ok := value.(*lua.LTable)
		if !ok {
			return
		}
		meta, ok := readDetailMeta(fields)
		if !ok {
			return
		}
		if meta.ID <= 0 {
			meta.ID = int64(lua.LVAsNumber(key))
		}
		if meta.ID > 0 {
			result = append(result, meta)
		}
	})
	return result
}

func loadMetaBatch(L *lua.LState) *MetaBatch {
	table, ok := L.GetGlobal("TRADEPOST_META_BATCH").(*lua.LTable)
	if !ok {
		return nil
	}
	seq := int64(lua.LVAsNumber(table.RawGetString("seq")))
	if seq <= 0 {
		return nil
	}
	batch := &MetaBatch{Seq: seq, Count: int(lua.LVAsNumber(table.RawGetString("count")))}
	items, ok := table.RawGetString("items").(*lua.LTable)
	if !ok {
		return batch
	}
	items.ForEach(func(_, value lua.LValue) {
		fields, ok := value.(*lua.LTable)
		if !ok {
			return
		}
		meta, ok := readDetailMeta(fields)
		if ok && meta.ID > 0 && meta.Name != "" {
			batch.Items = append(batch.Items, meta)
		}
	})
	if batch.Count == 0 {
		batch.Count = len(batch.Items)
	}
	return batch
}

func readDetailMeta(fields *lua.LTable) (Meta, bool) {
	meta := Meta{
		ID:            int64(lua.LVAsNumber(fields.RawGetString("id"))),
		Name:          lua.LVAsString(fields.RawGetString("name")),
		Quality:       int(lua.LVAsNumber(fields.RawGetString("quality"))),
		ClassID:       int(lua.LVAsNumber(fields.RawGetString("class_id"))),
		SubclassID:    int(lua.LVAsNumber(fields.RawGetString("subclass_id"))),
		Icon:          int64(lua.LVAsNumber(fields.RawGetString("icon"))),
		ItemLevel:     optionalInt(fields.RawGetString("item_level")),
		RequiredLevel: optionalInt(fields.RawGetString("required_level")),
		BindType:      optionalInt(fields.RawGetString("bind_type")),
		InventoryType: optionalInt(fields.RawGetString("inventory_type")),
		Armor:         optionalInt(fields.RawGetString("armor")),
		DamageMin:     optionalInt(fields.RawGetString("damage_min")),
		DamageMax:     optionalInt(fields.RawGetString("damage_max")),
		Delay:         optionalInt(fields.RawGetString("delay")),
		MaxStack:      optionalInt(fields.RawGetString("max_stack")),
		SetID:         optionalInt(fields.RawGetString("set_id")),
		VendorPrice:   optionalInt64(fields.RawGetString("vendor_price")),
		UniqueItem:    optionalBool(fields.RawGetString("unique_item")),
		Stats:         readStats(fields.RawGetString("stats")),
		Traits:        readTraits(fields.RawGetString("traits")),
		Details:       readDetails(fields.RawGetString("details")),
	}
	if value := fields.RawGetString("equip_loc"); value.Type() == lua.LTString && value.String() != "" {
		equipLoc := value.String()
		meta.EquipLoc = &equipLoc
	}
	if meta.Name == "" {
		return Meta{}, false
	}
	// An uncached item renders as a single "Retrieving item information"
	// line; do not upload that as tooltip data.
	if detailsIsPlaceholder(meta.Details) {
		meta.Details = nil
	}
	return meta, true
}

func detailsIsPlaceholder(d *Details) bool {
	if d == nil || len(d.Lines) == 0 {
		return true
	}
	if len(d.Lines) != 1 {
		return false
	}
	line := d.Lines[0]
	if line.Type == 41 {
		return true
	}
	text := strings.ToLower(strings.TrimSpace(line.Left))
	if text == "" {
		text = strings.ToLower(strings.TrimSpace(line.Right))
	}
	return strings.Contains(text, "retrieving item information")
}

func readStats(value lua.LValue) map[string]float64 {
	table, ok := value.(*lua.LTable)
	if !ok {
		return nil
	}
	stats := map[string]float64{}
	table.ForEach(func(key, value lua.LValue) {
		if key.Type() != lua.LTString || value.Type() != lua.LTNumber {
			return
		}
		stats[key.String()] = float64(value.(lua.LNumber))
	})
	if len(stats) == 0 {
		return nil
	}
	return stats
}

func readTraits(value lua.LValue) map[string]float64 {
	table, ok := value.(*lua.LTable)
	if !ok {
		return nil
	}
	traits := map[string]float64{}
	table.ForEach(func(key, value lua.LValue) {
		if key.Type() != lua.LTString || value.Type() != lua.LTNumber {
			return
		}
		number := float64(value.(lua.LNumber))
		if math.IsNaN(number) || math.IsInf(number, 0) || number < 0 {
			return
		}
		traits[key.String()] = number
	})
	if len(traits) == 0 {
		return nil
	}
	return traits
}

func readDetails(value lua.LValue) *Details {
	table, ok := value.(*lua.LTable)
	if !ok {
		return nil
	}
	details := &Details{Lines: []DetailLine{}}
	lines, ok := table.RawGetString("lines").(*lua.LTable)
	if !ok {
		return details
	}
	lines.ForEach(func(_, value lua.LValue) {
		line, ok := value.(*lua.LTable)
		if !ok {
			return
		}
		details.Lines = append(details.Lines, DetailLine{
			Left:  lua.LVAsString(line.RawGetString("left")),
			Right: lua.LVAsString(line.RawGetString("right")),
			Type:  int(lua.LVAsNumber(line.RawGetString("type"))),
		})
	})
	return details
}

func optionalInt(value lua.LValue) *int {
	if value.Type() != lua.LTNumber {
		return nil
	}
	result := int(float64(value.(lua.LNumber)))
	return &result
}

func optionalInt64(value lua.LValue) *int64 {
	if value.Type() != lua.LTNumber {
		return nil
	}
	result := int64(float64(value.(lua.LNumber)))
	return &result
}

func optionalBool(value lua.LValue) *bool {
	if value.Type() != lua.LTBool {
		return nil
	}
	result := lua.LVAsBool(value)
	return &result
}

func loadAuth(L *lua.LState) *AuthRequest {
	table, ok := L.GetGlobal("TRADEPOST_AUTH").(*lua.LTable)
	if !ok {
		return nil
	}
	request, ok := table.RawGetString("request").(*lua.LTable)
	if !ok {
		return nil
	}
	seq := int64(lua.LVAsNumber(table.RawGetString("seq")))
	if seq <= 0 {
		return nil
	}
	action := lua.LVAsString(request.RawGetString("action"))
	character := lua.LVAsString(request.RawGetString("character"))
	if action == "" || character == "" {
		return nil
	}
	return &AuthRequest{
		Seq:       seq,
		Action:    action,
		Character: character,
		Market:    lua.LVAsString(request.RawGetString("market")),
		At:        int64(lua.LVAsNumber(request.RawGetString("at"))),
	}
}

func loadWatch(L *lua.LState) map[string]WatchSet {
	table, ok := L.GetGlobal("TRADEPOST_WATCH").(*lua.LTable)
	if !ok {
		return nil
	}
	result := map[string]WatchSet{}
	table.ForEach(func(key, value lua.LValue) {
		character := lua.LVAsString(key)
		entry, ok := value.(*lua.LTable)
		if character == "" || !ok {
			return
		}
		itemsTable, _ := entry.RawGetString("items").(*lua.LTable)
		items := []string{}
		if itemsTable != nil {
			itemsTable.ForEach(func(itemKey, enabled lua.LValue) {
				if lua.LVAsBool(enabled) {
					items = append(items, lua.LVAsString(itemKey))
				}
			})
		}
		sort.Strings(items)
		result[character] = WatchSet{
			Updated: int64(lua.LVAsNumber(entry.RawGetString("updated"))),
			Items:   items,
		}
	})
	return result
}

func loadRingRequest(L *lua.LState) *RingRequest {
	exports, ok := L.GetGlobal("TRADEPOST_EXPORT").(*lua.LTable)
	if !ok {
		return nil
	}
	table, ok := exports.RawGetString("ringRequest").(*lua.LTable)
	if !ok {
		return nil
	}
	request := &RingRequest{
		Market: lua.LVAsString(table.RawGetString("market")),
		At:     int64(lua.LVAsNumber(table.RawGetString("at"))),
	}
	if request.At <= 0 {
		return nil
	}
	return request
}

func loadMetaRequest(L *lua.LState) *MetaRequest {
	exports, ok := L.GetGlobal("TRADEPOST_EXPORT").(*lua.LTable)
	if !ok {
		return nil
	}
	table, ok := exports.RawGetString("metaRequest").(*lua.LTable)
	if !ok {
		return nil
	}
	request := &MetaRequest{
		Locale: strings.TrimSpace(lua.LVAsString(table.RawGetString("locale"))),
		At:     int64(lua.LVAsNumber(table.RawGetString("at"))),
	}
	if request.At <= 0 {
		return nil
	}
	return request
}

func loadCompanionRequest(L *lua.LState) int64 {
	exports, ok := L.GetGlobal("TRADEPOST_EXPORT").(*lua.LTable)
	if !ok {
		return 0
	}
	return int64(lua.LVAsNumber(exports.RawGetString("companionRequest")))
}

func loadLocale(L *lua.LState) string {
	table, ok := L.GetGlobal("TRADEPOST_EXPORT").(*lua.LTable)
	if !ok {
		return ""
	}
	return strings.TrimSpace(lua.LVAsString(table.RawGetString("locale")))
}

func loadActive(L *lua.LState) string {
	table, ok := L.GetGlobal("TRADEPOST_ACTIVE").(*lua.LTable)
	if !ok {
		return ""
	}
	return lua.LVAsString(table.RawGetString("character"))
}

func loadActiveMarket(L *lua.LState) string {
	table, ok := L.GetGlobal("TRADEPOST_ACTIVE").(*lua.LTable)
	if !ok {
		return ""
	}
	return lua.LVAsString(table.RawGetString("market"))
}

func parseRecord(record string) (Scan, error) {
	parts := strings.SplitN(record, "|", 3)
	if len(parts) != 3 {
		return Scan{}, fmt.Errorf("invalid scan header")
	}
	scannedAt, err := strconv.ParseInt(parts[1], 10, 64)
	if err != nil {
		return Scan{}, fmt.Errorf("invalid scan time: %w", err)
	}
	sum := sha256.Sum256([]byte(record))
	scan := Scan{Market: parts[0], ScannedAt: scannedAt, Hash: hex.EncodeToString(sum[:])}

	for _, chunk := range strings.Split(parts[2], ";") {
		chunk = strings.TrimSpace(chunk)
		if chunk == "" {
			continue
		}
		fields := strings.Split(chunk, ",")
		if len(fields) != 4 {
			return Scan{}, fmt.Errorf("invalid item record: %q", chunk)
		}
		price, err := strconv.ParseInt(fields[1], 10, 64)
		if err != nil {
			return Scan{}, err
		}
		quantity, err := strconv.ParseInt(fields[2], 10, 64)
		if err != nil {
			return Scan{}, err
		}
		listings, err := strconv.ParseInt(fields[3], 10, 32)
		if err != nil {
			return Scan{}, err
		}
		scan.Items = append(scan.Items, Item{
			Key:      fields[0],
			Price:    price,
			Quantity: quantity,
			Listings: int32(listings),
		})
	}
	return scan, nil
}
