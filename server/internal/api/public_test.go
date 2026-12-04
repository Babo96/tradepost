package api

import (
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestPublicETagAndCORS(t *testing.T) {
	srv, _ := newTestServer(t)

	req := httptest.NewRequest(http.MethodGet, "/v1/public/markets", nil)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("status %d: %s", rec.Code, rec.Body.String())
	}
	if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "*" {
		t.Fatalf("CORS header: %q", got)
	}
	if got := rec.Header().Get("Cache-Control"); got != "public, max-age=30" {
		t.Fatalf("cache control: %q", got)
	}
	etag := rec.Header().Get("ETag")
	if etag == "" {
		t.Fatal("missing ETag")
	}

	req = httptest.NewRequest(http.MethodGet, "/v1/public/markets", nil)
	req.Header.Set("If-None-Match", etag)
	rec = httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusNotModified {
		t.Fatalf("expected 304, got %d: %s", rec.Code, rec.Body.String())
	}
	if rec.Body.Len() != 0 {
		t.Fatalf("304 body should be empty: %q", rec.Body.String())
	}
}

func TestPublicAliasMatchesInternal(t *testing.T) {
	srv, st := newTestServer(t)
	seedCoverage(t, st)

	for _, pair := range [][2]string{
		{"/v1/meta", "/v1/public/markets"},
		{"/v1/items?market=eu:pve:horde", "/v1/public/items?market=eu:pve:horde"},
		{"/v1/item/detail?market=eu:pve:horde&key=i:2589", "/v1/public/item/detail?market=eu:pve:horde&key=i:2589"},
		{"/v1/item/history?market=eu:pve:horde&key=i:2589&range=all", "/v1/public/item/history?market=eu:pve:horde&key=i:2589&range=all"},
		{"/v1/item/markets?key=i:2589", "/v1/public/item/markets?key=i:2589"},
	} {
		internal := httptest.NewRecorder()
		srv.ServeHTTP(internal, httptest.NewRequest(http.MethodGet, pair[0], nil))
		public := httptest.NewRecorder()
		srv.ServeHTTP(public, httptest.NewRequest(http.MethodGet, pair[1], nil))
		if internal.Code != public.Code {
			t.Fatalf("%s: status %d vs %d", pair[0], internal.Code, public.Code)
		}
		if internal.Body.String() != public.Body.String() {
			t.Fatalf("%s: bodies differ\n%s\n%s", pair[0], internal.Body.String(), public.Body.String())
		}
	}
}

func TestPublicRateLimit(t *testing.T) {
	srv, _ := newTestServer(t)

	var last *httptest.ResponseRecorder
	for i := 0; i < 21; i++ {
		rec := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodGet, "/v1/public/markets", nil)
		req.RemoteAddr = "192.0.2.1:1234"
		srv.ServeHTTP(rec, req)
		last = rec
		if i < 20 && rec.Code != http.StatusOK {
			t.Fatalf("request %d: expected 200, got %d", i+1, rec.Code)
		}
	}
	if last.Code != http.StatusTooManyRequests {
		t.Fatalf("expected 429, got %d: %s", last.Code, last.Body.String())
	}
	if last.Header().Get("Retry-After") == "" {
		t.Fatal("missing Retry-After")
	}
	if got := last.Header().Get("X-RateLimit-Limit"); got != "60" {
		t.Fatalf("limit header: %q", got)
	}
	if got := last.Header().Get("X-RateLimit-Remaining"); got != "0" {
		t.Fatalf("remaining header: %q", got)
	}

	// A different first X-Forwarded-For hop has its own bucket.
	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/v1/public/markets", nil)
	req.Header.Set("X-Forwarded-For", "198.51.100.7, 10.0.0.1")
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("forwarded IP fresh bucket: %d", rec.Code)
	}
}
