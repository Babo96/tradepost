package api

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/babo96/tradepost/server/internal/store"
)

func TestMissingLocalizedEndpoint(t *testing.T) {
	srv, st := newTestServer(t)
	ctx := context.Background()
	client := enroll(t, srv)
	if err := st.UpsertItems(ctx, []store.ItemMeta{
		{ID: 1, Name: "Linen Cloth", Locale: "enUS", Quality: 1, Details: json.RawMessage(`{"lines":[]}`)},
		{ID: 2, Name: "亚麻布", Locale: "zhCN", Quality: 1},
		{ID: 3, Name: "Leinenstoff", Locale: "deDE", Quality: 1, Details: json.RawMessage(`{"lines":[]}`)},
	}); err != nil {
		t.Fatal(err)
	}

	get := func(locale, token string) *httptest.ResponseRecorder {
		t.Helper()
		req := httptest.NewRequest(http.MethodGet, "/v1/items/missing-localized?locale="+locale+"&limit=100", nil)
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, req)
		return rec
	}

	rec := get("enUS", client.Token)
	if rec.Code != http.StatusOK {
		t.Fatalf("status %d: %s", rec.Code, rec.Body.String())
	}
	var result struct {
		Locale string  `json:"locale"`
		Items  []int64 `json:"items"`
		Count  int     `json:"count"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &result); err != nil {
		t.Fatal(err)
	}
	if result.Locale != "enUS" || result.Count != 2 || len(result.Items) != 2 || result.Items[0] != 2 || result.Items[1] != 3 {
		t.Fatalf("unexpected enUS missing: %+v", result)
	}

	rec = get("de-DE", client.Token)
	if rec.Code != http.StatusOK {
		t.Fatalf("de status %d: %s", rec.Code, rec.Body.String())
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &result); err != nil {
		t.Fatal(err)
	}
	if result.Locale != "deDE" || len(result.Items) != 2 || result.Items[0] != 1 || result.Items[1] != 2 {
		t.Fatalf("unexpected deDE missing: %+v", result)
	}

	if rec := get("enUS", ""); rec.Code != http.StatusUnauthorized {
		t.Fatalf("missing auth status %d", rec.Code)
	}
	if rec := get("bad-??", client.Token); rec.Code != http.StatusBadRequest {
		t.Fatalf("invalid locale status %d", rec.Code)
	}
}

func TestDungeonLootFilter(t *testing.T) {
	srv, st := newTestServer(t)
	ctx := context.Background()
	if err := st.UpsertItems(ctx, []store.ItemMeta{
		{ID: 10, Name: "Dungeon Drop", Locale: "enUS", Quality: 1, Sources: []store.ItemSource{
			{Kind: "loot", Name: "Boss", Zone: "Deadmines", Note: "dungeon", SourceID: 36},
		}},
		{ID: 11, Name: "World Drop", Locale: "enUS", Quality: 1, Sources: []store.ItemSource{
			{Kind: "loot", Name: "Wolf", Zone: "Elwynn Forest"},
		}},
		{ID: 12, Name: "Dungeon Drop Unmarked", Locale: "enUS", Quality: 1, Sources: []store.ItemSource{
			{Kind: "loot", Name: "Boss", Zone: "Deadmines", Note: ""},
		}},
	}); err != nil {
		t.Fatal(err)
	}
	st.applyScanLocked("eu:pve:horde", time.Now(), []store.Item{
		{Key: "i:10", Price: 100, Quantity: 1, Listings: 1},
		{Key: "i:11", Price: 200, Quantity: 1, Listings: 1},
		{Key: "i:12", Price: 300, Quantity: 1, Listings: 1},
	})

	get := func(query string) []store.SearchResult {
		t.Helper()
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
			"/v1/items?market=eu:pve:horde&locale=enUS&"+query, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("search %q status %d: %s", query, rec.Code, rec.Body.String())
		}
		var page struct {
			Items []store.SearchResult `json:"items"`
			Total int64                `json:"total"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &page); err != nil {
			t.Fatal(err)
		}
		if page.Total != int64(len(page.Items)) {
			t.Fatalf("total mismatch: %+v", page)
		}
		return page.Items
	}

	items := get("dungeon_id=36")
	if len(items) != 1 || items[0].ItemID != 10 {
		t.Fatalf("dungeon_id=36 = %+v", items)
	}
	if legacy := get("dungeon=Deadmines"); len(legacy) != 1 {
		t.Fatalf("dungeon=Deadmines = %+v", legacy)
	}
	if none := get("dungeon_id=999"); len(none) != 0 {
		t.Fatalf("unexpected dungeon match: %+v", none)
	}
	if all := get(""); len(all) != 3 {
		t.Fatalf("unfiltered = %+v", all)
	}
	// Facets expose the dungeon/raid zones available for the picker.
	facetsRec := httptest.NewRecorder()
	srv.ServeHTTP(facetsRec, httptest.NewRequest(http.MethodGet,
		"/v1/facets?market=eu:pve:horde", nil))
	if facetsRec.Code != http.StatusOK {
		t.Fatalf("facets status %d: %s", facetsRec.Code, facetsRec.Body.String())
	}
	var facets store.Facets
	if err := json.Unmarshal(facetsRec.Body.Bytes(), &facets); err != nil {
		t.Fatal(err)
	}
	if len(facets.Dungeons) != 1 || facets.Dungeons[0].ID != 36 || facets.Dungeons[0].Name != "Deadmines" {
		t.Fatalf("unexpected dungeon facets: %+v", facets.Dungeons)
	}
}
