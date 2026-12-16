package api

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"
)

func adminGet(t *testing.T, srv *Server, path, token string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, path, nil)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	return rec
}

func TestAdminAuth(t *testing.T) {
	srv, st := newTestServer(t)
	srv.SetAdminToken("secret")
	seedCoverage(t, st)

	for _, path := range []string{
		"/v1/admin/coverage?market=eu:pve:horde",
		"/v1/admin/metadata?market=eu:pve:horde",
		"/v1/admin/scans",
		"/v1/admin/jobs",
		"/v1/admin/users",
	} {
		if rec := adminGet(t, srv, path, ""); rec.Code != http.StatusUnauthorized {
			t.Fatalf("%s no token: expected 401, got %d", path, rec.Code)
		}
		if rec := adminGet(t, srv, path, "wrong"); rec.Code != http.StatusUnauthorized {
			t.Fatalf("%s wrong token: expected 401, got %d", path, rec.Code)
		}
		if rec := adminGet(t, srv, path, "secret"); rec.Code != http.StatusOK {
			t.Fatalf("%s: expected 200, got %d: %s", path, rec.Code, rec.Body.String())
		}
	}
}

func TestAdminCoverageAndMetadata(t *testing.T) {
	srv, st := newTestServer(t)
	srv.SetAdminToken("secret")
	seedCoverage(t, st)

	rec := adminGet(t, srv, "/v1/admin/coverage?market=eu:pve:horde", "secret")
	var coverage struct {
		Market string `json:"market"`
		Units  []struct {
			Fresh int `json:"fresh"`
			Stale int `json:"stale"`
		} `json:"units"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &coverage); err != nil {
		t.Fatal(err)
	}
	if coverage.Market != "eu:pve:horde" || len(coverage.Units) != 2 {
		t.Fatalf("admin coverage: %+v", coverage)
	}

	rec = adminGet(t, srv, "/v1/admin/metadata?market=eu:pve:horde", "secret")
	var metadata struct {
		Items            int     `json:"items"`
		Details          int     `json:"details"`
		WithStats        int     `json:"with_stats"`
		MissingDetails   int     `json:"missing_details"`
		MissingStats     int     `json:"missing_stats"`
		MissingDetailIDs []int64 `json:"missing_detail_ids"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &metadata); err != nil {
		t.Fatal(err)
	}
	if metadata.Items != 2 || metadata.Details != 1 || metadata.WithStats != 1 ||
		metadata.MissingDetails != 1 || metadata.MissingStats != 1 {
		t.Fatalf("admin metadata: %+v", metadata)
	}
	if len(metadata.MissingDetailIDs) != 1 || metadata.MissingDetailIDs[0] != 3820 {
		t.Fatalf("missing ids: %+v", metadata.MissingDetailIDs)
	}
}

func TestAdminScansAndJobs(t *testing.T) {
	srv, st := newTestServer(t)
	srv.SetAdminToken("secret")
	client := enroll(t, srv)
	ingestPrice(t, srv, st, client.Token, 0, `{"k":"i:2589","p":9000,"q":1,"n":1}`)

	rec := adminGet(t, srv, "/v1/admin/scans?limit=10", "secret")
	if rec.Code != http.StatusOK {
		t.Fatalf("scans status %d: %s", rec.Code, rec.Body.String())
	}
	var scans []struct {
		Market        string `json:"market"`
		ClientID      string `json:"client_id"`
		ScannedAt     int64  `json:"scanned_at"`
		Items         int    `json:"items"`
		ClientVersion string `json:"client_version"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &scans); err != nil {
		t.Fatal(err)
	}
	if len(scans) != 1 || scans[0].Market != "eu:pve:horde" || scans[0].ClientID != client.ID ||
		scans[0].Items != 1 || scans[0].ScannedAt == 0 || scans[0].ClientVersion != "test" {
		t.Fatalf("scans: %+v", scans)
	}

	rec = adminGet(t, srv, "/v1/admin/jobs?limit=10", "secret")
	if rec.Code != http.StatusOK {
		t.Fatalf("jobs status %d: %s", rec.Code, rec.Body.String())
	}
	var jobs []struct {
		ID        int64  `json:"id"`
		Market    string `json:"market"`
		ClientID  string `json:"client_id"`
		Status    string `json:"status"`
		Attempts  int    `json:"attempts"`
		Error     string `json:"error"`
		ScannedAt int64  `json:"scanned_at"`
		CreatedAt int64  `json:"created_at"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &jobs); err != nil {
		t.Fatal(err)
	}
	if len(jobs) != 1 || jobs[0].Status != "done" || jobs[0].ClientID != client.ID ||
		jobs[0].Market != "eu:pve:horde" || jobs[0].ScannedAt == 0 || jobs[0].CreatedAt == 0 {
		t.Fatalf("jobs: %+v", jobs)
	}
}

func TestAdminDisabled(t *testing.T) {
	srv, _ := newTestServer(t)
	srv.SetAdminToken("")
	if rec := adminGet(t, srv, "/v1/admin/jobs", ""); rec.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 with admin disabled, got %d", rec.Code)
	}
}

func TestAdminUsersOverview(t *testing.T) {
	srv, st := newTestServer(t)
	srv.SetAdminToken("secret")
	first := enroll(t, srv)
	second := enroll(t, srv)

	ingestPrice(t, srv, st, first.Token, -2, `{"k":"i:2589","p":9000,"q":1,"n":1}`)
	ingestPrice(t, srv, st, first.Token, -1, `{"k":"i:2590","p":9500,"q":2,"n":1}`)

	// Track two character names for the first client via different paths.
	req := httptest.NewRequest(http.MethodPost, "/v1/auth/code",
		strings.NewReader(`{"character":"Schmoo-Camwow EU4"}`))
	req.Header.Set("Authorization", "Bearer "+first.Token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusCreated {
		t.Fatalf("auth code status %d: %s", rec.Code, rec.Body.String())
	}
	if _, err := st.SetWatchList(context.Background(), first.ID, "Alt-OtherRealm", nil); err != nil {
		t.Fatal(err)
	}

	rec = adminGet(t, srv, "/v1/admin/users", "secret")
	if rec.Code != http.StatusOK {
		t.Fatalf("users status %d: %s", rec.Code, rec.Body.String())
	}
	var users []struct {
		ID         string   `json:"id"`
		Status     string   `json:"status"`
		Characters []string `json:"characters"`
		Servers    []string `json:"servers"`
		Markets    []string `json:"markets"`
		Scans      int64    `json:"scans"`
		LastScan   int64    `json:"last_scan"`
		LastSeen   int64    `json:"last_seen"`
		CreatedAt  int64    `json:"created_at"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &users); err != nil {
		t.Fatal(err)
	}
	if len(users) != 2 {
		t.Fatalf("users count = %d: %+v", len(users), users)
	}
	got := users[0]
	if got.ID != first.ID || got.Status != "active" || got.Scans != 2 ||
		got.LastScan == 0 || got.LastSeen == 0 || got.CreatedAt == 0 {
		t.Fatalf("first user summary: %+v", got)
	}
	if !reflect.DeepEqual(got.Characters, []string{"Alt-OtherRealm", "Schmoo-Camwow EU4"}) ||
		!reflect.DeepEqual(got.Servers, []string{"Camwow EU4", "OtherRealm"}) ||
		!reflect.DeepEqual(got.Markets, []string{"eu:pve:horde"}) {
		t.Fatalf("first user details: %+v", got)
	}
	other := users[1]
	if other.ID != second.ID || other.Scans != 0 || other.LastScan != 0 ||
		len(other.Characters) != 0 || len(other.Servers) != 0 || len(other.Markets) != 0 {
		t.Fatalf("second user summary: %+v", other)
	}
}
