package export

import (
	"os"
	"path/filepath"
	"testing"
)

func TestLoad(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_DB = {}
TRADEPOST_EXPORT = {
  version = 1,
  scans = {
    "eu:pve:horde|1794947776|i:2589,1234,50,2;i:2318,4567,100,3",
    "eu:pve:horde|1794947777|g:12345:70,4200,1,1",
  },
}
`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}

	scans, err := Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if len(scans) != 2 {
		t.Fatalf("expected 2 scans, got %d", len(scans))
	}
	if scans[0].Market != "eu:pve:horde" || scans[0].ScannedAt != 1794947776 {
		t.Fatalf("unexpected scan: %+v", scans[0])
	}
	if len(scans[0].Items) != 2 || scans[0].Items[0].Key != "i:2589" {
		t.Fatalf("unexpected items: %+v", scans[0].Items)
	}
	if scans[0].Items[0].Price != 1234 || scans[0].Items[1].Listings != 3 {
		t.Fatalf("unexpected item values: %+v", scans[0].Items)
	}
}

func TestLoadMissing(t *testing.T) {
	scans, err := Load(filepath.Join(t.TempDir(), "missing.lua"))
	if err != nil {
		t.Fatal(err)
	}
	if len(scans) != 0 {
		t.Fatalf("expected no scans, got %d", len(scans))
	}
}

func TestParseMalformed(t *testing.T) {
	if _, err := parseRecord("broken"); err == nil {
		t.Fatal("expected error")
	}
	if _, err := parseRecord("eu:pve:horde|notatime|i:1,1,1,1"); err == nil {
		t.Fatal("expected time error")
	}
	if _, err := parseRecord("eu:pve:horde|1|i:1,1"); err == nil {
		t.Fatal("expected item error")
	}
}

func TestLoadDataItems(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_EXPORT = {
  version = 1,
  scans = {
    "eu:pve:horde|1794947776|i:2589,1234,50,2",
  },
}
TRADEPOST_ITEMS = {
  [2589] = { n = "Linen Cloth", q = 1, c = 7, s = 5, i = 132889 },
  [12345] = { n = "Test Blade", q = 3, c = 2, s = 7, i = 135274 },
}
`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if len(loaded.Scans) != 1 {
		t.Fatalf("expected 1 scan, got %d", len(loaded.Scans))
	}
	if len(loaded.Items) != 2 {
		t.Fatalf("expected 2 metadata entries, got %d", len(loaded.Items))
	}
	if loaded.Items[0].Name != "Linen Cloth" || loaded.Items[0].ID != 2589 {
		t.Fatalf("unexpected metadata: %+v", loaded.Items[0])
	}
	if loaded.Items[1].Icon != 135274 || loaded.Items[1].Quality != 3 {
		t.Fatalf("unexpected metadata: %+v", loaded.Items[1])
	}
	if loaded.Items[0].Hash() == loaded.Items[1].Hash() {
		t.Fatal("expected different metadata hashes")
	}
}

func TestLoadMetaBatchAndDetails(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_ITEM_DETAILS = {
  [2589] = {
    id = 2589, name = "Linen Cloth", quality = 1,
    class_id = 7, subclass_id = 5, icon = 132889,
    item_level = 5, required_level = 1, bind_type = 0,
    inventory_type = 0, equip_loc = "", vendor_price = 12,
    max_stack = 20, unique_item = false, set_id = 0,
    stats = { ITEM_MOD_STAMINA = 5, ITEM_MOD_ARMOR = 12 },
    traits = { bag_slots = 16, mana_restore = 600, health_restore = 600, duration_sec = 20 },
    details = {
      lines = {
        { left = "Linen Cloth", right = "", type = 0 },
        { left = "5 Armor", right = "", type = 1 },
      },
    },
  },
}
TRADEPOST_META_BATCH = {
  seq = 7,
  count = 1,
  items = {
    {
      id = 12345, name = "Test Blade", quality = 3,
      class_id = 2, subclass_id = 7, icon = 135274,
      item_level = 70, required_level = 60, bind_type = 1,
      inventory_type = 13, equip_loc = "MAINHAND", armor = 0,
      damage_min = 10, damage_max = 20, delay = 2000,
      vendor_price = 999, max_stack = 1, unique_item = true, set_id = 42,
      stats = { ITEM_MOD_AGILITY = 7 },
      traits = { bag_slots = 20, duration_sec = 0 },
      details = { lines = { { left = "Test Blade", right = "", type = 0 } } },
    },
  },
}
`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if len(loaded.Details) != 1 {
		t.Fatalf("expected 1 detail entry, got %d", len(loaded.Details))
	}
	detail := loaded.Details[0]
	if detail.ID != 2589 || detail.Stats["ITEM_MOD_STAMINA"] != 5 {
		t.Fatalf("unexpected detail: %+v", detail)
	}
	if detail.Details == nil || len(detail.Details.Lines) != 2 || detail.Details.Lines[1].Left != "5 Armor" {
		t.Fatalf("unexpected detail lines: %+v", detail.Details)
	}
	if detail.Traits["bag_slots"] != 16 || detail.Traits["mana_restore"] != 600 ||
		detail.Traits["health_restore"] != 600 || detail.Traits["duration_sec"] != 20 {
		t.Fatalf("unexpected detail traits: %+v", detail.Traits)
	}
	if detail.ItemLevel == nil || *detail.ItemLevel != 5 || detail.RequiredLevel == nil || *detail.RequiredLevel != 1 {
		t.Fatalf("unexpected optional levels: %+v", detail)
	}

	if loaded.MetaBatch == nil || loaded.MetaBatch.Seq != 7 {
		t.Fatalf("unexpected batch: %+v", loaded.MetaBatch)
	}
	if len(loaded.MetaBatch.Items) != 1 {
		t.Fatalf("expected 1 batch item, got %d", len(loaded.MetaBatch.Items))
	}
	item := loaded.MetaBatch.Items[0]
	if item.ID != 12345 || item.EquipLoc == nil || *item.EquipLoc != "MAINHAND" {
		t.Fatalf("unexpected batch item: %+v", item)
	}
	if item.SetID == nil || *item.SetID != 42 || item.UniqueItem == nil || !*item.UniqueItem {
		t.Fatalf("unexpected batch optional fields: %+v", item)
	}
	if item.Stats["ITEM_MOD_AGILITY"] != 7 || item.Details == nil || len(item.Details.Lines) != 1 {
		t.Fatalf("unexpected batch stats/details: %+v", item)
	}
	if item.Traits["bag_slots"] != 20 || item.Traits["duration_sec"] != 0 {
		t.Fatalf("unexpected batch traits: %+v", item.Traits)
	}

	// Two otherwise identical records with different details must hash apart.
	other := item
	other.Details = &Details{Lines: []DetailLine{{Left: "Different", Type: 1}}}
	if item.Hash() == other.Hash() {
		t.Fatal("expected details to affect metadata hash")
	}

	// Changing traits must change the metadata hash.
	traitOther := item
	traitOther.Traits = map[string]float64{"bag_slots": 18}
	if item.Hash() == traitOther.Hash() {
		t.Fatal("expected traits to affect metadata hash")
	}
}

func TestLoadTraitsValidation(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_ITEM_DETAILS = {
  [100] = {
    id = 100, name = "Zero Traits",
    traits = { bag_slots = 0, mana_restore = 600 },
  },
  [101] = {
    id = 101, name = "Empty Traits",
    traits = {},
  },
  [102] = {
    id = 102, name = "Invalid Traits",
    traits = { bag_slots = -5, health_restore = "bad", [1] = 10 },
  },
}
`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	byID := map[int64]Meta{}
	for _, meta := range loaded.Details {
		byID[meta.ID] = meta
	}
	if got := byID[100].Traits; len(got) != 2 || got["bag_slots"] != 0 || got["mana_restore"] != 600 {
		t.Fatalf("unexpected traits for zero-value entry: %+v", got)
	}
	if got := byID[101].Traits; got != nil {
		t.Fatalf("expected empty traits map to be nil, got %+v", got)
	}
	if got := byID[102].Traits; got != nil {
		t.Fatalf("expected invalid traits to be omitted, got %+v", got)
	}
}

func TestLoadDataLocale(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_EXPORT = { version = 1, locale = "deDE", scans = {} }`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if loaded.Locale != "deDE" {
		t.Fatalf("locale = %q, want deDE", loaded.Locale)
	}
}

func TestLoadDataMetaRequest(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_EXPORT = { metaRequest = { locale = "deDE", at = 1794947776 } }`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if loaded.MetaRequest == nil || loaded.MetaRequest.Locale != "deDE" || loaded.MetaRequest.At != 1794947776 {
		t.Fatalf("unexpected meta request: %+v", loaded.MetaRequest)
	}
}

func TestLoadDataAuthWatch(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_AUTH = {
  seq = 3,
  request = {
    action = "login",
    character = "Schmoo-Boo",
    market = "eu:pve:horde",
    at = 1794947776,
  },
}
TRADEPOST_WATCH = {
  ["Schmoo-Boo"] = {
    updated = 1794947800,
    items = {
      ["i:1251"] = true,
      ["i:2589"] = true,
    },
  },
}
TRADEPOST_ACTIVE = { character = "Schmoo-Boo", seen = 1794947801 }
`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if loaded.Auth == nil || loaded.Auth.Seq != 3 || loaded.Auth.Character != "Schmoo-Boo" {
		t.Fatalf("unexpected auth: %+v", loaded.Auth)
	}
	if loaded.Active != "Schmoo-Boo" {
		t.Fatalf("unexpected active character: %q", loaded.Active)
	}
	watch := loaded.Watch["Schmoo-Boo"]
	if watch.Updated != 1794947800 || len(watch.Items) != 2 || watch.Items[0] != "i:1251" {
		t.Fatalf("unexpected watch: %+v", watch)
	}
}

func TestLoadRingRequest(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_EXPORT = { ringRequest = { market = "eu:pve:horde", at = 1794947776 } }`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	parsed, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if parsed.RingRequest == nil || parsed.RingRequest.Market != "eu:pve:horde" || parsed.RingRequest.At != 1794947776 {
		t.Fatalf("unexpected ring request: %+v", parsed.RingRequest)
	}
}

func TestLoadActiveMarket(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_ACTIVE = { character = "Schmoo-Boo", market = "eu:pvp:alliance", seen = 1794947776 }`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	parsed, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if parsed.Active != "Schmoo-Boo" || parsed.ActiveMarket != "eu:pvp:alliance" {
		t.Fatalf("unexpected active character/market: %q / %q", parsed.Active, parsed.ActiveMarket)
	}
}

func TestLoadCompanionRequest(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_EXPORT = { companionRequest = 1794947776 }`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	parsed, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if parsed.CompanionRequest != 1794947776 {
		t.Fatalf("unexpected companion request: %d", parsed.CompanionRequest)
	}
}

func TestLoadItemSources(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_ITEMS = {
  [2589] = { n = "Linen Cloth", q = 1, c = 7, s = 5, i = 132889 },
  [12345] = { n = "Test Blade", q = 3, c = 2, s = 7, i = 135274 },
}
TRADEPOST_ITEM_DETAILS = {
  [2589] = {
    id = 2589, name = "Linen Cloth", quality = 1,
    class_id = 7, subclass_id = 5, icon = 132889,
    details = { lines = { { left = "Linen Cloth", right = "", type = 0 } } },
  },
  [777] = {
    id = 777, name = "Detail Only", quality = 2,
    class_id = 7, subclass_id = 5, icon = 132889,
    details = { lines = { { left = "Detail Only", right = "", type = 0 } } },
  },
}
TRADEPOST_META_BATCH = {
  seq = 9,
  count = 1,
  items = {
    {
      id = 12345, name = "Test Blade", quality = 3,
      class_id = 2, subclass_id = 7, icon = 135274,
      details = { lines = { { left = "Test Blade", right = "", type = 0 } } },
    },
  },
}
TRADEPOST_ITEM_SOURCES = {
  [2589] = {
    "vendor\tMia Greymane\tElwynn Forest\t\t1250",
    "quest\tQuest Giver\t\tchoice",
    "quest\tQuest Giver\t\tchoice",
    "loot\tWolves\tElwynn Forest\t",
    "bogus\tIgnored\t\t",
  },
  [12345] = "craft\tBlacksmith\tStormwind City\trecipe",
  [777] = { "loot\tChest\t\t" },
  [999] = { "vendor\tNobody\t\t" },
  bad = { "vendor\tBad\t\t" },
}
`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if len(loaded.Items) != 2 {
		t.Fatalf("expected 2 items, got %d", len(loaded.Items))
	}
	var cloth Meta
	for _, item := range loaded.Items {
		if item.ID == 2589 {
			cloth = item
		}
	}
	if len(cloth.Sources) != 3 {
		t.Fatalf("expected 3 deduped/sorted sources, got %+v", cloth.Sources)
	}
	want := []Source{
		{Kind: "loot", Name: "Wolves", Zone: "Elwynn Forest"},
		{Kind: "quest", Name: "Quest Giver", Note: "choice"},
		{Kind: "vendor", Name: "Mia Greymane", Zone: "Elwynn Forest", Price: 1250},
	}
	for i := range want {
		if !sameSource(cloth.Sources[i], want[i]) {
			t.Fatalf("source %d = %+v, want %+v", i, cloth.Sources[i], want[i])
		}
	}

	// Details receive sources by ID, including IDs absent from TRADEPOST_ITEMS.
	if len(loaded.Details) != 2 {
		t.Fatalf("expected 2 details, got %d", len(loaded.Details))
	}
	for _, detail := range loaded.Details {
		switch detail.ID {
		case 2589:
			if len(detail.Sources) != 3 {
				t.Fatalf("detail 2589 sources: %+v", detail.Sources)
			}
		case 777:
			if len(detail.Sources) != 1 || detail.Sources[0].Kind != "loot" {
				t.Fatalf("detail 777 sources: %+v", detail.Sources)
			}
		}
	}

	// Batch items receive sources from either list or single-string entries.
	if loaded.MetaBatch == nil || len(loaded.MetaBatch.Items) != 1 {
		t.Fatalf("unexpected batch: %+v", loaded.MetaBatch)
	}
	batchItem := loaded.MetaBatch.Items[0]
	if len(batchItem.Sources) != 1 || batchItem.Sources[0].Kind != "craft" ||
		batchItem.Sources[0].Name != "Blacksmith" || batchItem.Sources[0].Note != "recipe" {
		t.Fatalf("batch sources: %+v", batchItem.Sources)
	}

	without := cloth
	without.Sources = nil
	if cloth.Hash() == without.Hash() {
		t.Fatal("expected sources to affect metadata hash")
	}
	withoutPrice := cloth
	withoutPrice.Sources = append([]Source(nil), cloth.Sources...)
	for i := range withoutPrice.Sources {
		withoutPrice.Sources[i].Price = 0
	}
	if cloth.Hash() == withoutPrice.Hash() {
		t.Fatal("expected source price to affect metadata hash")
	}
	first := cloth.Hash()
	again := cloth
	again.Sources = append([]Source(nil), cloth.Sources...)
	if first != again.Hash() {
		t.Fatal("expected stable metadata hash with sources")
	}
}

func TestLoadItemSourcesMalformed(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_ITEMS = {
  [2589] = { n = "Linen Cloth", q = 1, c = 7, s = 5, i = 132889 },
}
TRADEPOST_ITEM_SOURCES = {
  [2589] = { "", "invalid\tName\t\t", "\t\t\t", 12, { "vendor\tNested\t\t" } },
}
`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if len(loaded.Items) != 1 || len(loaded.Items[0].Sources) != 0 {
		t.Fatalf("expected malformed entries ignored, got %+v", loaded.Items)
	}
}

func TestLoadDataItemsCompactStrings(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_ITEMS = {
  ["2589"] = "Linen Cloth\t132889\t7\t5\t1",
  ["12345"] = "Test Blade\t135274\t2\t7\t3\t420",
  ["456"] = "Bad Vendor\t10\t2\t3\t4\tnope",
  ["bad"] = "not enough fields",
}
TRADEPOST_ITEM_SOURCES = {
  [2589] = { "vendor\tMia\tElwynn\t" },
}
`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if len(loaded.Items) != 3 {
		t.Fatalf("expected 3 compact items, got %+v", loaded.Items)
	}
	byID := map[int64]Meta{}
	for _, item := range loaded.Items {
		byID[item.ID] = item
	}
	cloth, ok := byID[2589]
	if !ok || cloth.Name != "Linen Cloth" || cloth.Icon != 132889 ||
		cloth.Quality != 1 || cloth.VendorPrice != nil ||
		len(cloth.Sources) != 1 || cloth.Sources[0].Kind != "vendor" {
		t.Fatalf("unexpected old 5-field compact item: %+v", cloth)
	}
	blade, ok := byID[12345]
	if !ok || blade.Name != "Test Blade" || blade.Icon != 135274 ||
		blade.Quality != 3 || blade.VendorPrice == nil || *blade.VendorPrice != 420 {
		t.Fatalf("unexpected 6-field compact item: %+v", blade)
	}
	badVendor, ok := byID[456]
	if !ok || badVendor.Name != "Bad Vendor" || badVendor.VendorPrice != nil {
		t.Fatalf("malformed vendor price should be ignored: %+v", badVendor)
	}
}

func TestSourcePriceParsingAndDedupe(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "TradePost.lua")
	data := `TRADEPOST_ITEMS = {
  [2589] = { n = "Linen Cloth", q = 1, c = 7, s = 5, i = 132889 },
}
TRADEPOST_ITEM_SOURCES = {
  [2589] = {
    "vendor\tV\tZ\t\t1250",
    "vendor\tV\tZ\t\t1250",
    "vendor\tV\tZ\t\t999",
    "vendor\tV\tZ\t\tnotanumber",
    "vendor\tOld\tZ\t",
  },
}
`
	if err := os.WriteFile(path, []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadData(path)
	if err != nil {
		t.Fatal(err)
	}
	if len(loaded.Items) != 1 {
		t.Fatalf("expected 1 item, got %+v", loaded.Items)
	}
	sources := loaded.Items[0].Sources
	if len(sources) != 4 {
		t.Fatalf("expected 4 deduped sources, got %+v", sources)
	}
	want := []Source{
		{Kind: "vendor", Name: "Old", Zone: "Z"},
		{Kind: "vendor", Name: "V", Zone: "Z"},
		{Kind: "vendor", Name: "V", Zone: "Z", Price: 999},
		{Kind: "vendor", Name: "V", Zone: "Z", Price: 1250},
	}
	for i := range want {
		if !sameSource(sources[i], want[i]) {
			t.Fatalf("source %d = %+v, want %+v", i, sources[i], want[i])
		}
	}
}

func TestCraftSourceReagentsParsing(t *testing.T) {
	source, ok := parseSource("craft\tTailoring\t\tBolts of Linen\t0\t321\t2589:2,2996:1,2589:1,bad:1,0:2")
	if !ok {
		t.Fatal("parseSource rejected craft record")
	}
	if source.SourceID != 321 || len(source.Reagents) != 2 ||
		source.Reagents[0] != (Reagent{ItemID: 2589, Quantity: 3}) ||
		source.Reagents[1] != (Reagent{ItemID: 2996, Quantity: 1}) {
		t.Fatalf("unexpected craft source: %+v", source)
	}
	legacy, ok := parseSource("vendor\tMia\tElwynn\t\t1250")
	if !ok || legacy.SourceID != 0 || len(legacy.Reagents) != 0 || legacy.Price != 1250 {
		t.Fatalf("unexpected legacy source: %+v", legacy)
	}
}
