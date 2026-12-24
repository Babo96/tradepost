package api

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestAlertsPendingParsesAndSendsBearer(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet || r.URL.Path != "/v1/alerts/pending" {
			t.Errorf("unexpected request %s %s", r.Method, r.URL.Path)
		}
		if got := r.Header.Get("Authorization"); got != "Bearer secret" {
			t.Errorf("authorization = %q", got)
		}
		_, _ = w.Write([]byte(`{"alerts":[{"id":1,"character":"Name-Realm","key":"i:2589","direction":"below","threshold":10000,"price":9000,"triggered_at":1796420000}]}`))
	}))
	defer server.Close()

	client := New(server.URL, "secret")
	result, err := client.AlertsPending(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if len(result.Alerts) != 1 {
		t.Fatalf("alerts = %+v", result.Alerts)
	}
	alert := result.Alerts[0]
	if alert.ID != 1 || alert.Character != "Name-Realm" || alert.Key != "i:2589" ||
		alert.Direction != "below" || alert.Threshold != 10000 || alert.Price != 9000 ||
		alert.TriggeredAt != 1796420000 {
		t.Fatalf("unexpected alert: %+v", alert)
	}
}

func TestAlertsPendingError(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Error(w, "unauthorized", http.StatusUnauthorized)
	}))
	defer server.Close()

	client := New(server.URL, "bad")
	if _, err := client.AlertsPending(context.Background()); err == nil {
		t.Fatal("expected an error for 401")
	}
}

func TestAlertsAckSendsIDs(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost || r.URL.Path != "/v1/alerts/ack" {
			t.Errorf("unexpected request %s %s", r.Method, r.URL.Path)
		}
		if got := r.Header.Get("Authorization"); got != "Bearer secret" {
			t.Errorf("authorization = %q", got)
		}
		var body struct {
			IDs []int64 `json:"ids"`
		}
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			t.Errorf("decode body: %v", err)
		}
		if len(body.IDs) != 2 || body.IDs[0] != 1 || body.IDs[1] != 2 {
			t.Errorf("ids = %v", body.IDs)
		}
		_, _ = w.Write([]byte(`{"acked":2}`))
	}))
	defer server.Close()

	client := New(server.URL, "secret")
	result, err := client.AlertsAck(context.Background(), []int64{1, 2})
	if err != nil {
		t.Fatal(err)
	}
	if result.Acked != 2 {
		t.Fatalf("acked = %d", result.Acked)
	}
}

func TestCoverageParses(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if got := r.URL.Query().Get("market"); got != "eu:pve:horde" {
			t.Errorf("market = %q", got)
		}
		_, _ = w.Write([]byte(`{"market":"eu:pve:horde","generated_at":1796420000,"fresh_hours":24,
			"units":[{"class_id":4,"subclass_id":1,"items":1200,"offers":1500,"fresh":1100,"stale":400,"last_scan":1796419000}],
			"totals":{"items":12409,"offers":12345,"fresh":10000,"stale":2409},
			"metadata":{"items":12409,"details":7118,"with_stats":4491,"missing_details":126,"missing_stats":174}}`))
	}))
	defer server.Close()

	client := New(server.URL, "")
	result, err := client.Coverage(context.Background(), "eu:pve:horde")
	if err != nil {
		t.Fatal(err)
	}
	if result.Market != "eu:pve:horde" || result.FreshHours != 24 || result.Totals.Items != 12409 {
		t.Fatalf("unexpected coverage: %+v", result)
	}
	if len(result.Units) != 1 || result.Units[0].ClassID != 4 || result.Units[0].LastScan != 1796419000 {
		t.Fatalf("unexpected units: %+v", result.Units)
	}
	if result.Metadata.WithStats != 4491 || result.Metadata.MissingStats != 174 {
		t.Fatalf("unexpected metadata: %+v", result.Metadata)
	}
}

func TestMissingLocalizedParsesIDs(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet || r.URL.Path != "/v1/items/missing-localized" {
			t.Errorf("unexpected request %s %s", r.Method, r.URL.Path)
		}
		if got := r.URL.Query().Get("locale"); got != "deDE" {
			t.Errorf("locale = %q", got)
		}
		if got := r.URL.Query().Get("limit"); got != "50000" {
			t.Errorf("limit = %q", got)
		}
		if got := r.Header.Get("Authorization"); got != "Bearer secret" {
			t.Errorf("authorization = %q", got)
		}
		_, _ = w.Write([]byte(`{"locale":"deDE","items":[2589,12345],"count":2}`))
	}))
	defer server.Close()

	client := New(server.URL, "secret")
	ids, err := client.MissingLocalized(context.Background(), "deDE", 50000)
	if err != nil {
		t.Fatal(err)
	}
	if len(ids) != 2 || ids[0] != 2589 || ids[1] != 12345 {
		t.Fatalf("ids = %v", ids)
	}
}
