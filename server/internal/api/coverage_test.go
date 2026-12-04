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

func seedCoverage(t *testing.T, st *MemStore) {
	t.Helper()
	ctx := context.Background()
	if err := st.UpsertItems(ctx, []store.ItemMeta{
		{ID: 2589, Name: "Linen Cloth", ClassID: 4, SubclassID: 1, Details: json.RawMessage(`{"lines":[]}`)},
		{ID: 3820, Name: "Mithril Ore", ClassID: 4, SubclassID: 2, Stats: json.RawMessage(`{"STA":5}`)},
	}); err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	st.applyScanLocked("eu:pve:horde", now.Add(-2*time.Hour), []store.Item{
		{Key: "i:2589", Price: 100, Quantity: 5, Listings: 1},
		{Key: "g:2589:70", Price: 200, Quantity: 1, Listings: 1},
	})
	st.applyScanLocked("eu:pve:horde", now.Add(-48*time.Hour), []store.Item{
		{Key: "i:3820", Price: 300, Quantity: 2, Listings: 1},
	})
}

func getCoverage(t *testing.T, srv *Server, path string) *httptest.ResponseRecorder {
	t.Helper()
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, path, nil))
	return rec
}

func TestCoverage(t *testing.T) {
	srv, st := newTestServer(t)
	seedCoverage(t, st)

	rec := getCoverage(t, srv, "/v1/coverage?market=eu:pve:horde")
	if rec.Code != http.StatusOK {
		t.Fatalf("coverage status %d: %s", rec.Code, rec.Body.String())
	}
	var coverage store.Coverage
	if err := json.Unmarshal(rec.Body.Bytes(), &coverage); err != nil {
		t.Fatal(err)
	}
	if coverage.Market != "eu:pve:horde" || coverage.FreshHours != 24 {
		t.Fatalf("unexpected header: %+v", coverage)
	}
	if len(coverage.Units) != 2 {
		t.Fatalf("units: %+v", coverage.Units)
	}
	first := coverage.Units[0]
	if first.ClassID != 4 || first.SubclassID != 1 || first.Items != 1 || first.Offers != 2 ||
		first.Fresh != 2 || first.Stale != 0 {
		t.Fatalf("first unit: %+v", first)
	}
	second := coverage.Units[1]
	if second.SubclassID != 2 || second.Items != 1 || second.Offers != 1 ||
		second.Fresh != 0 || second.Stale != 1 {
		t.Fatalf("second unit: %+v", second)
	}
	if coverage.Totals.Items != 2 || coverage.Totals.Offers != 3 ||
		coverage.Totals.Fresh != 2 || coverage.Totals.Stale != 1 {
		t.Fatalf("totals: %+v", coverage.Totals)
	}
	if coverage.Metadata.Items != 2 || coverage.Metadata.Details != 1 ||
		coverage.Metadata.WithStats != 1 || coverage.Metadata.MissingDetails != 1 ||
		coverage.Metadata.MissingStats != 1 {
		t.Fatalf("metadata: %+v", coverage.Metadata)
	}
}

func TestCoverageHoursAndPublicAlias(t *testing.T) {
	srv, st := newTestServer(t)
	seedCoverage(t, st)

	// A 1h window makes both keys stale (the fresh scan is now).
	rec := getCoverage(t, srv, "/v1/public/coverage?market=eu:pve:horde&hours=1")
	if rec.Code != http.StatusOK {
		t.Fatalf("public coverage status %d: %s", rec.Code, rec.Body.String())
	}
	var coverage store.Coverage
	if err := json.Unmarshal(rec.Body.Bytes(), &coverage); err != nil {
		t.Fatal(err)
	}
	if coverage.FreshHours != 1 || coverage.Totals.Stale != 3 || coverage.Totals.Fresh != 0 {
		t.Fatalf("unexpected freshness: %+v", coverage.Totals)
	}
}

func TestCoverageInvalidMarket(t *testing.T) {
	srv, _ := newTestServer(t)
	for _, path := range []string{
		"/v1/coverage",
		"/v1/coverage?market=bad",
		"/v1/coverage?market=eu:pve:horde&hours=nope",
	} {
		if rec := getCoverage(t, srv, path); rec.Code != http.StatusBadRequest {
			t.Fatalf("%s: expected 400, got %d", path, rec.Code)
		}
	}
}
