package api

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/babo96/tradepost/server/internal/store"
)

func ingestLocalizedDetails(t *testing.T, srv *Server, token, market, locale, name, detail string) {
	t.Helper()
	body, err := json.Marshal(map[string]any{
		"v":      1,
		"market": market,
		"locale": locale,
		"scans": []map[string]any{{
			"market":     market,
			"scanned_at": time.Now().Unix(),
			"items":      []map[string]any{{"k": "i:2589", "p": 1234, "q": 50, "n": 2}},
		}},
		"items": []map[string]any{{
			"id": 2589, "name": name, "quality": 1, "class_id": 7, "subclass_id": 5,
			"icon": 132889,
			"details": map[string]any{"lines": []map[string]any{
				{"left": detail, "type": 0},
			}},
		}},
	})
	if err != nil {
		t.Fatal(err)
	}
	req := httptest.NewRequest(http.MethodPost, "/v1/ingest", bytes.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest %s/%s status %d: %s", market, locale, rec.Code, rec.Body.String())
	}
}

func TestLocalizedItemDetailsAndTraits(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)
	ingestLocalizedDetails(t, srv, client.Token, "eu:pve:horde", "enUS", "Linen Cloth", "16 Slot")
	ingestLocalizedDetails(t, srv, client.Token, "eu:pve:horde", "deDE", "Leinenstoff", "16 Plätze")
	processQueued(t, st)

	type detailResult struct {
		Name    string          `json:"name"`
		Details json.RawMessage `json:"details"`
		Traits  json.RawMessage `json:"traits"`
	}
	detail := func(locale string) detailResult {
		t.Helper()
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
			"/v1/item/detail?market=eu:pve:horde&key=i:2589&locale="+locale, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("detail %s status %d: %s", locale, rec.Code, rec.Body.String())
		}
		var d detailResult
		if err := json.Unmarshal(rec.Body.Bytes(), &d); err != nil {
			t.Fatal(err)
		}
		return d
	}

	en := detail("enUS")
	if !bytes.Contains(en.Details, []byte("16 Slot")) || en.Name != "Linen Cloth" {
		t.Fatalf("unexpected en details: %+v", en)
	}
	de := detail("deDE")
	if !bytes.Contains(de.Details, []byte("16 Plätze")) || de.Name != "Leinenstoff" {
		t.Fatalf("unexpected de details: %+v", de)
	}
	fr := detail("frFR")
	if !bytes.Contains(fr.Details, []byte("16 Slot")) || fr.Name != "Linen Cloth" {
		t.Fatalf("unexpected fr fallback details: %+v", fr)
	}

	// Search text/trait filters use the requested locale and fall back to English.
	search := func(locale, extra string) struct {
		Total int                  `json:"total"`
		Items []store.SearchResult `json:"items"`
	} {
		t.Helper()
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
			"/v1/items?market=eu:pve:horde&locale="+locale+"&"+extra, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("search %s %s status %d: %s", locale, extra, rec.Code, rec.Body.String())
		}
		var page struct {
			Total int                  `json:"total"`
			Items []store.SearchResult `json:"items"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &page); err != nil {
			t.Fatal(err)
		}
		return page
	}
	if got := search("deDE", "text=Plätze"); got.Total != 1 {
		t.Fatalf("German text search failed: %+v", got)
	}
	if got := search("deDE", "text=Slot"); got.Total != 0 {
		t.Fatalf("German text search leaked English details: %+v", got)
	}
	if got := search("frFR", "text=Slot"); got.Total != 1 {
		t.Fatalf("French fallback text search failed: %+v", got)
	}
	if got := search("deDE", "trait=bag_slots:16"); got.Total != 1 || !got.Items[0].HasDetails {
		t.Fatalf("German trait search failed: %+v", got)
	}
}

func TestFacetsLocalizedDungeonNames(t *testing.T) {
	srv, st := newTestServer(t)
	now := time.Now()
	en := []store.ItemMeta{{
		ID: 10, Name: "Dungeon Drop", Locale: "enUS", Quality: 1,
		Sources: []store.ItemSource{{Kind: "loot", Name: "Boss", Zone: "Deadmines", Note: "dungeon", SourceID: 36}},
	}}
	de := []store.ItemMeta{{
		ID: 10, Name: "Dungeon-Beute", Locale: "deDE", Quality: 1,
		Sources: []store.ItemSource{{Kind: "loot", Name: "Boss", Zone: "Todesminen", Note: "dungeon", SourceID: 36}},
	}}
	if err := st.UpsertItems(t.Context(), en); err != nil {
		t.Fatal(err)
	}
	if err := st.UpsertItems(t.Context(), de); err != nil {
		t.Fatal(err)
	}
	st.applyScanLocked("eu:pve:horde", now, []store.Item{{Key: "i:10", Price: 100, Quantity: 1, Listings: 1}})

	facets := func(locale string) []store.DungeonFacet {
		t.Helper()
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
			"/v1/facets?market=eu:pve:horde&locale="+locale, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("facets status %d: %s", rec.Code, rec.Body.String())
		}
		var f store.Facets
		if err := json.Unmarshal(rec.Body.Bytes(), &f); err != nil {
			t.Fatal(err)
		}
		return f.Dungeons
	}
	if got := facets("enUS"); len(got) != 1 || got[0].ID != 36 || got[0].Name != "Deadmines" {
		t.Fatalf("unexpected enUS dungeons: %+v", got)
	}
	if got := facets("deDE"); len(got) != 1 || got[0].ID != 36 || got[0].Name != "Todesminen" {
		t.Fatalf("unexpected deDE dungeons: %+v", got)
	}
	if got := facets("frFR"); len(got) != 1 || got[0].Name != "Deadmines" {
		t.Fatalf("expected enUS fallback dungeon name, got %+v", got)
	}

	detail := func(locale string) store.ItemDetail {
		t.Helper()
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
			"/v1/item/detail?market=eu:pve:horde&key=i:10&locale="+locale, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("detail %s status %d: %s", locale, rec.Code, rec.Body.String())
		}
		var d store.ItemDetail
		if err := json.Unmarshal(rec.Body.Bytes(), &d); err != nil {
			t.Fatal(err)
		}
		return d
	}
	for _, tc := range []struct{ locale, zone string }{
		{"enUS", "Deadmines"},
		{"deDE", "Todesminen"},
		{"frFR", "Deadmines"},
	} {
		got := detail(tc.locale)
		if len(got.Sources) != 1 || got.Sources[0].Zone != tc.zone || got.Sources[0].SourceID != 36 {
			t.Fatalf("detail %s sources = %+v, want one %s source", tc.locale, got.Sources, tc.zone)
		}
	}
}
