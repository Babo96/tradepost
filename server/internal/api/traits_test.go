package api

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func traitsIngestBody(itemsJSON string, scansJSON string) string {
	if scansJSON == "" {
		scansJSON = "[]"
	}
	return fmt.Sprintf(`{"v":1,"scans":%s,"items":[%s]}`, scansJSON, itemsJSON)
}

func traitSearch(t *testing.T, srv *Server, query string) ([]map[string]any, int) {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, "/v1/items?"+query, nil)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		return nil, rec.Code
	}
	var page struct {
		Items []map[string]any `json:"items"`
		Total int64            `json:"total"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &page); err != nil {
		t.Fatal(err)
	}
	return page.Items, rec.Code
}

func TestIngestTraitsValidationAndDetail(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	scannedAt := time.Now().Unix()
	body := traitsIngestBody(
		`{"id":100,"name":"Mana Potion","quality":1,"class_id":0,"subclass_id":0,"icon":1,
		  "traits":{"bag_slots":16,"mana_restore":600,"health_restore":600,"duration_sec":20},
		  "details":{"lines":[{"left":"Use: Restores 600 mana","right":""}]}}`,
		fmt.Sprintf(`[{"market":"eu:pve:horde","scanned_at":%d,"items":[{"k":"i:100","p":500,"q":3,"n":1}]}]`, scannedAt),
	)
	rec := postIngest(t, srv, client.Token, body)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}
	processQueued(t, st)

	detail := detailJSON(t, srv, testMarket, "i:100")
	var detailTraits map[string]float64
	if err := json.Unmarshal(detail.Traits, &detailTraits); err != nil {
		t.Fatalf("detail traits %s: %v", detail.Traits, err)
	}
	if detailTraits["bag_slots"] != 16 || detailTraits["mana_restore"] != 600 ||
		detailTraits["health_restore"] != 600 || detailTraits["duration_sec"] != 20 {
		t.Fatalf("unexpected detail traits: %v", detailTraits)
	}

	items, code := traitSearch(t, srv, "market="+testMarket)
	if code != http.StatusOK || len(items) != 1 {
		t.Fatalf("search status %d items %v", code, items)
	}
	if items[0]["traits"] == nil {
		t.Fatalf("search result missing traits: %v", items[0])
	}

	// Null and empty traits are allowed.
	okBody := traitsIngestBody(`{"id":101,"name":"Null Traits","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":null},
		{"id":102,"name":"Empty Traits","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{}}`, "")
	if rec := postIngest(t, srv, client.Token, okBody); rec.Code != http.StatusAccepted {
		t.Fatalf("null/empty traits status %d: %s", rec.Code, rec.Body.String())
	}

	many := make([]string, 0, 33)
	for i := 0; i < 33; i++ {
		many = append(many, fmt.Sprintf(`"k%d":1`, i))
	}
	invalid := []string{
		`{"id":103,"name":"Neg","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"bag_slots":-1}}`,
		`{"id":104,"name":"Str","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"bag_slots":"16"}}`,
		`{"id":105,"name":"Upper","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"Bag_Slots":16}}`,
		`{"id":106,"name":"Arr","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":[1,2]}`,
		`{"id":107,"name":"NullVal","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"bag_slots":null}}`,
		`{"id":108,"name":"TooMany","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{` + strings.Join(many, ",") + `}}`,
	}
	for i, item := range invalid {
		rec := postIngest(t, srv, client.Token, traitsIngestBody(item, ""))
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("invalid case %d status %d: %s", i, rec.Code, rec.Body.String())
		}
		if !strings.Contains(rec.Body.String(), "invalid item metadata traits") {
			t.Fatalf("invalid case %d message: %s", i, rec.Body.String())
		}
	}
}

func TestTraitFiltersAndAliases(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	scannedAt := time.Now().Unix()
	body := traitsIngestBody(`
		{"id":1,"name":"Small Bag","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"bag_slots":16},
		 "details":{"lines":[{"left":"16 Slot Bag","right":""}]}},
		{"id":2,"name":"Big Bag","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"bag_slots":20},
		 "details":{"lines":[{"left":"20 Slot Bag","right":""}]}},
		{"id":3,"name":"Mana Potion","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"mana_restore":600,"duration_sec":20}},
		{"id":4,"name":"Health Potion","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"health_restore":600}},
		{"id":5,"name":"Derived Mana","quality":1,"class_id":0,"subclass_id":0,"icon":1,
		 "details":{"lines":[{"left":"Use: Restores 1,200 mana over 10 sec.","right":""}]}},
		{"id":6,"name":"Derived German","quality":1,"class_id":0,"subclass_id":0,"icon":1,
		 "details":{"lines":[{"left":"Stellt 400 Gesundheit über 15 Sek. wieder her.","right":""}]}},
		{"id":7,"name":"Source Bag","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"bag_slots":16},
		 "sources":[{"kind":"quest","name":"Quest Giver"}]},
		{"id":8,"name":"Both Potion","quality":1,"class_id":0,"subclass_id":0,"icon":1,"traits":{"mana_restore":100,"health_restore":100}}
	`, fmt.Sprintf(`[{"market":"eu:pve:horde","scanned_at":%d,"items":[
		{"k":"i:1","p":100,"q":1,"n":1},{"k":"i:2","p":200,"q":1,"n":1},
		{"k":"i:3","p":300,"q":1,"n":1},{"k":"i:4","p":400,"q":1,"n":1},
		{"k":"i:5","p":500,"q":1,"n":1},{"k":"i:6","p":600,"q":1,"n":1},
		{"k":"i:8","p":800,"q":1,"n":1}]}]`, scannedAt))
	rec := postIngest(t, srv, client.Token, body)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}
	processQueued(t, st)

	ids := func(query string) map[string]bool {
		t.Helper()
		items, code := traitSearch(t, srv, "market="+testMarket+"&limit=200&"+query)
		if code != http.StatusOK {
			t.Fatalf("query %q status %d", query, code)
		}
		result := map[string]bool{}
		for _, item := range items {
			result[item["key"].(string)] = true
		}
		return result
	}
	assertKeys := func(query string, want ...string) {
		t.Helper()
		got := ids(query)
		if len(got) != len(want) {
			t.Fatalf("query %q got %v, want %v", query, got, want)
		}
		for _, key := range want {
			if !got[key] {
				t.Fatalf("query %q missing %s in %v", query, key, got)
			}
		}
	}

	assertKeys("trait=bag_slots:16:16", "i:1", "i:7")
	assertKeys("trait=bag_slots:20", "i:2")
	assertKeys("trait=bag_slots:17:20", "i:2")
	assertKeys("trait=bag_slots:15:17", "i:1", "i:7")
	assertKeys("min_bag_slots=17", "i:2")
	assertKeys("max_bag_slots=16", "i:1", "i:7")
	assertKeys("min_bag_slots=16&max_bag_slots=16", "i:1", "i:7")
	assertKeys("restores=mana", "i:3", "i:5", "i:8")
	assertKeys("restores=health", "i:4", "i:6", "i:8")
	assertKeys("restores=mana,health", "i:8")
	assertKeys("min_mana=700", "i:5")
	assertKeys("max_mana=600", "i:3", "i:8")
	assertKeys("min_health=401", "i:4")
	assertKeys("min_mana=700&trait=bag_slots:16")

	for _, bad := range []string{"restores=stamina", "trait=Bad", "trait=bag_slots:x", "min_bag_slots=abc"} {
		_, code := traitSearch(t, srv, "market="+testMarket+"&"+bad)
		if code != http.StatusBadRequest {
			t.Fatalf("query %q status %d, want 400", bad, code)
		}
	}
}

func TestTextSearchAndTraitMerge(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	scannedAt := time.Now().Unix()
	body := traitsIngestBody(`
		{"id":10,"name":"Mana Blade","quality":2,"class_id":2,"subclass_id":7,"icon":1,
		 "traits":{"bag_slots":16},
		 "details":{"lines":[{"left":"Equip: Restores 600 mana over 20 sec.","right":""}]}},
		{"id":11,"name":"Mana Cloth","quality":1,"class_id":4,"subclass_id":1,"icon":1,
		 "details":{"lines":[{"left":"Restores 300 mana","right":""}]}},
		{"id":12,"name":"Source Mana","quality":1,"class_id":2,"subclass_id":7,"icon":1,
		 "sources":[{"kind":"vendor","name":"Vendor"}],
		 "details":{"lines":[{"left":"Restores 200 MANA","right":""}]}}
	`, fmt.Sprintf(`[{"market":"eu:pve:horde","scanned_at":%d,"items":[
		{"k":"i:10","p":1000,"q":1,"n":1},{"k":"i:11","p":2000,"q":1,"n":1}]}]`, scannedAt))
	if rec := postIngest(t, srv, client.Token, body); rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}
	processQueued(t, st)

	items, code := traitSearch(t, srv, "market="+testMarket+"&text=mana")
	if code != http.StatusOK {
		t.Fatalf("text search status %d", code)
	}
	if len(items) != 3 {
		t.Fatalf("text=mana got %d items: %v", len(items), items)
	}
	var derived map[string]float64
	for _, item := range items {
		if item["key"] == "i:11" {
			raw, _ := json.Marshal(item["traits"])
			_ = json.Unmarshal(raw, &derived)
		}
	}
	if derived["mana_restore"] != 300 {
		t.Fatalf("derived traits for i:11: %v", derived)
	}

	items, code = traitSearch(t, srv, "market="+testMarket+"&text=mana&class_id=2&subclass_id=7")
	if code != http.StatusOK || len(items) != 2 {
		t.Fatalf("combined filter status %d items %v", code, items)
	}

	items, code = traitSearch(t, srv, "market="+testMarket+"&text=mana&on_auction=0")
	if code != http.StatusOK || len(items) != 1 || items[0]["key"] != "i:12" {
		t.Fatalf("source item text search status %d items %v", code, items)
	}

	// Explicit traits are preserved; a later metadata-only update keeps them.
	update := traitsIngestBody(`{"id":10,"name":"Mana Blade","quality":2,"class_id":2,"subclass_id":7,"icon":1}`, "")
	if rec := postIngest(t, srv, client.Token, update); rec.Code != http.StatusAccepted {
		t.Fatalf("update status %d: %s", rec.Code, rec.Body.String())
	}
	detail := detailJSON(t, srv, testMarket, "i:10")
	var traits map[string]float64
	if err := json.Unmarshal(detail.Traits, &traits); err != nil {
		t.Fatalf("detail traits after update: %s: %v", detail.Traits, err)
	}
	if traits["bag_slots"] != 16 || len(traits) != 1 {
		t.Fatalf("traits changed after metadata update: %v", traits)
	}

	if _, code := traitSearch(t, srv, "market="+testMarket+"&text="+strings.Repeat("a", 101)); code != http.StatusBadRequest {
		t.Fatalf("long text status %d, want 400", code)
	}
}
