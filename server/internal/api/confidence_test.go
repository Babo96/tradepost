package api

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/babo96/tradepost/server/internal/store"
)

func ingestScanAt(t *testing.T, srv *Server, token string, scannedAt time.Time, price int64, listings int) {
	t.Helper()
	body := []byte(fmt.Sprintf(`{
	  "v": 1,
	  "locale": "enUS",
	  "scans": [{
	    "market": "eu:pve:horde",
	    "scanned_at": %d,
	    "client_version": "0.6.0",
	    "items": [{"k": "i:2589", "p": %d, "q": 50, "n": %d}]
	  }],
	  "items": [{"id": 2589, "name": "Linen Cloth", "quality": 1, "class_id": 7, "subclass_id": 5}]
	}`, scannedAt.Unix(), price, listings))
	req := httptest.NewRequest(http.MethodPost, "/v1/ingest", bytes.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}
}

func searchLinen(t *testing.T, srv *Server) store.SearchResult {
	t.Helper()
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
		"/v1/items?market=eu:pve:horde&q=Linen", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("search status %d: %s", rec.Code, rec.Body.String())
	}
	var page struct {
		Items []store.SearchResult `json:"items"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &page); err != nil {
		t.Fatal(err)
	}
	if len(page.Items) != 1 {
		t.Fatalf("expected 1 item, got %+v", page.Items)
	}
	return page.Items[0]
}

func TestPriceConfidenceSignalsInSearchAndDetail(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	now := time.Now().Add(-2 * time.Second)
	ingestScanAt(t, srv, client.Token, now, 1200, 1)
	processQueued(t, st)
	got := searchLinen(t, srv)
	if got.Confidence != "medium" || got.Samples != 1 {
		t.Fatalf("first scan confidence=%q samples=%d, want medium/1", got.Confidence, got.Samples)
	}

	// Two more accepted scans raise both sample count and listings.
	ingestScanAt(t, srv, client.Token, now.Add(1*time.Second), 1300, 3)
	ingestScanAt(t, srv, client.Token, now.Add(2*time.Second), 1400, 3)
	processQueued(t, st)
	got = searchLinen(t, srv)
	if got.Confidence != "high" || got.Samples != 3 || got.Price != 1400 {
		t.Fatalf("third scan got %+v, want high/3/1400", got)
	}

	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
		"/v1/item/detail?market=eu:pve:horde&key=i:2589", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("detail status %d: %s", rec.Code, rec.Body.String())
	}
	var detail store.ItemDetail
	if err := json.Unmarshal(rec.Body.Bytes(), &detail); err != nil {
		t.Fatal(err)
	}
	if detail.Confidence != "high" || detail.Samples != 3 {
		t.Fatalf("detail confidence=%q samples=%d, want high/3", detail.Confidence, detail.Samples)
	}
}

func TestPriceConfidenceOldAndUnknown(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	ingestScanAt(t, srv, client.Token, time.Now().Add(-30*time.Hour), 900, 10)
	processQueued(t, st)
	if got := searchLinen(t, srv); got.Confidence != "low" {
		t.Fatalf("30h old scan confidence=%q, want low", got.Confidence)
	}

	// A metadata-only source row without an auction price is unknown.
	if err := st.UpsertItems(t.Context(), []store.ItemMeta{{
		ID: 5000, Name: "Boar Meat", Locale: "enUS", Quality: 1,
		Sources: []store.ItemSource{{Kind: "vendor", Name: "Butcher", Zone: "Elwynn Forest"}},
	}}); err != nil {
		t.Fatal(err)
	}
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
		"/v1/items?market=eu:pve:horde&q=Boar", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("search status %d: %s", rec.Code, rec.Body.String())
	}
	var page struct {
		Items []store.SearchResult `json:"items"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &page); err != nil {
		t.Fatal(err)
	}
	if len(page.Items) != 1 || page.Items[0].Confidence != "unknown" || page.Items[0].OnAuction {
		t.Fatalf("unexpected metadata-only result: %+v", page.Items)
	}
}
