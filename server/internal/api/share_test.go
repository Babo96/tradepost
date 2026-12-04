package api

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/babo96/tradepost/server/internal/store"
)

func TestSuggestShare(t *testing.T) {
	cases := []struct {
		active int
		want   int
	}{
		{0, 1},
		{1, 1},
		{19, 1},
		{20, 1},
		{21, 2},
		{39, 2},
		{40, 2},
		{41, 5},
		{99, 5},
		{100, 5},
		{101, 10},
		{200, 10},
		{201, 20},
		{400, 20},
		{401, 50},
		{1000, 50},
		{1001, 100},
		{2000, 100},
		{2001, 1000},
		{20000, 1000},
		{20001, 1000},
		{1000000, 1000},
	}
	for _, tc := range cases {
		if got := suggestShare(tc.active); got != tc.want {
			t.Errorf("suggestShare(%d) = %d, want %d", tc.active, got, tc.want)
		}
	}
}

func TestShareEndpoint(t *testing.T) {
	srv, st := newTestServer(t)

	bad := httptest.NewRequest(http.MethodGet, "/v1/share?market=nope", nil)
	badRec := httptest.NewRecorder()
	srv.ServeHTTP(badRec, bad)
	if badRec.Code != http.StatusBadRequest {
		t.Fatalf("invalid market status %d", badRec.Code)
	}

	read := func() shareResponse {
		req := httptest.NewRequest(http.MethodGet, "/v1/share?market=eu:pve:horde", nil)
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("share status %d: %s", rec.Code, rec.Body.String())
		}
		var body shareResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
			t.Fatal(err)
		}
		return body
	}

	empty := read()
	if empty.Share != 1 || empty.Active24h != 0 || empty.Divisor != shareDivisor {
		t.Fatalf("empty market = %+v", empty)
	}

	now := time.Now()
	// 40 distinct active scanners, one duplicate and one outside the window.
	for i := 0; i < 40; i++ {
		st.jobs[int64(i+1)] = store.IngestJob{
			ClientID:  fmt.Sprintf("client-%d", i),
			Market:    "eu:pve:horde",
			ScannedAt: now.Add(-time.Hour),
			Status:    "done",
		}
	}
	st.jobs[100] = store.IngestJob{
		ClientID:  "client-0",
		Market:    "eu:pve:horde",
		ScannedAt: now.Add(-30 * time.Minute),
		Status:    "done",
	}
	st.jobs[101] = store.IngestJob{
		ClientID:  "old-client",
		Market:    "eu:pve:horde",
		ScannedAt: now.Add(-48 * time.Hour),
		Status:    "done",
	}
	st.jobs[102] = store.IngestJob{
		ClientID:  "other-market",
		Market:    "eu:pve:neutral",
		ScannedAt: now.Add(-time.Hour),
		Status:    "done",
	}
	st.jobs[103] = store.IngestJob{
		ClientID:  "failed-client",
		Market:    "eu:pve:horde",
		ScannedAt: now.Add(-time.Hour),
		Status:    "failed",
	}

	body := read()
	if body.Active24h != 40 {
		t.Fatalf("active = %d, want 40", body.Active24h)
	}
	if body.Share != 2 {
		t.Fatalf("share = %d, want 2", body.Share)
	}
}
