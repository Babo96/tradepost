package api

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func putAlerts(t *testing.T, srv *Server, token, character, body string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPut, "/v1/alerts?character="+character, bytes.NewBufferString(body))
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	return rec
}

func getAlerts(t *testing.T, srv *Server, token, character string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, "/v1/alerts?character="+character, nil)
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	return rec
}

func ingestPrice(t *testing.T, srv *Server, st *MemStore, token string, offset int64, items ...string) {
	t.Helper()
	body := fmt.Sprintf(`{"v":1,"scans":[{"market":"eu:pve:horde","scanned_at":%d,"client_version":"test","items":[%s]}]}`,
		time.Now().Unix()+offset, joinStrings(items, ","))
	req := httptest.NewRequest(http.MethodPost, "/v1/ingest", bytes.NewBufferString(body))
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}
	processQueued(t, st)
}

func joinStrings(values []string, sep string) string {
	out := ""
	for i, value := range values {
		if i > 0 {
			out += sep
		}
		out += value
	}
	return out
}

func decodeAlerts(t *testing.T, rec *httptest.ResponseRecorder) []alertView {
	t.Helper()
	var body struct {
		Character string      `json:"character"`
		Alerts    []alertView `json:"alerts"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
		t.Fatal(err)
	}
	return body.Alerts
}

func TestAlertsTriggerAckAndRearm(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	rec := putAlerts(t, srv, client.Token, "Alice-Realm",
		`{"alerts":[{"key":"i:2589","direction":"below","threshold":10000}]}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("put status %d: %s", rec.Code, rec.Body.String())
	}
	alerts := decodeAlerts(t, rec)
	if len(alerts) != 1 || !alerts[0].Armed || alerts[0].Key != "i:2589" {
		t.Fatalf("created alerts: %+v", alerts)
	}

	ingestPrice(t, srv, st, client.Token, 0, `{"k":"i:2589","p":9000,"q":5,"n":1}`)

	rec = getAlerts(t, srv, client.Token, "Alice-Realm")
	alerts = decodeAlerts(t, rec)
	if len(alerts) != 1 || alerts[0].Armed || alerts[0].TriggeredAt == 0 || alerts[0].Price != 9000 {
		t.Fatalf("triggered alerts: %+v", alerts)
	}

	pendingReq := httptest.NewRequest(http.MethodGet, "/v1/alerts/pending", nil)
	pendingReq.Header.Set("Authorization", "Bearer "+client.Token)
	pendingRec := httptest.NewRecorder()
	srv.ServeHTTP(pendingRec, pendingReq)
	if pendingRec.Code != http.StatusOK {
		t.Fatalf("pending status %d: %s", pendingRec.Code, pendingRec.Body.String())
	}
	var pending struct {
		Alerts []pendingAlertView `json:"alerts"`
	}
	if err := json.Unmarshal(pendingRec.Body.Bytes(), &pending); err != nil {
		t.Fatal(err)
	}
	if len(pending.Alerts) != 1 || pending.Alerts[0].Character != "Alice-Realm" ||
		pending.Alerts[0].Price != 9000 || pending.Alerts[0].Key != "i:2589" {
		t.Fatalf("pending alerts: %+v", pending.Alerts)
	}

	ackBody := fmt.Sprintf(`{"ids":[%d]}`, pending.Alerts[0].ID)
	ackReq := httptest.NewRequest(http.MethodPost, "/v1/alerts/ack", bytes.NewBufferString(ackBody))
	ackReq.Header.Set("Authorization", "Bearer "+client.Token)
	ackRec := httptest.NewRecorder()
	srv.ServeHTTP(ackRec, ackReq)
	if ackRec.Code != http.StatusOK {
		t.Fatalf("ack status %d: %s", ackRec.Code, ackRec.Body.String())
	}
	var acked struct {
		Acked int64 `json:"acked"`
	}
	if err := json.Unmarshal(ackRec.Body.Bytes(), &acked); err != nil {
		t.Fatal(err)
	}
	if acked.Acked != 1 {
		t.Fatalf("acked: %d", acked.Acked)
	}

	pendingRec = httptest.NewRecorder()
	pendingReq = httptest.NewRequest(http.MethodGet, "/v1/alerts/pending", nil)
	pendingReq.Header.Set("Authorization", "Bearer "+client.Token)
	srv.ServeHTTP(pendingRec, pendingReq)
	_ = json.Unmarshal(pendingRec.Body.Bytes(), &pending)
	if len(pending.Alerts) != 0 {
		t.Fatalf("pending after ack: %+v", pending.Alerts)
	}

	// A price above the threshold disarms the condition and re-arms the alert.
	ingestPrice(t, srv, st, client.Token, 1, `{"k":"i:2589","p":12000,"q":5,"n":1}`)
	rec = getAlerts(t, srv, client.Token, "Alice-Realm")
	alerts = decodeAlerts(t, rec)
	if len(alerts) != 1 || !alerts[0].Armed || alerts[0].TriggeredAt != 0 || alerts[0].Price != 12000 {
		t.Fatalf("re-armed alerts: %+v", alerts)
	}
}

func TestAlertsAboveAndReplace(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	rec := putAlerts(t, srv, client.Token, "Bob-Realm",
		`{"alerts":[{"key":"i:2589","direction":"above","threshold":5000}]}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("put status %d: %s", rec.Code, rec.Body.String())
	}
	ingestPrice(t, srv, st, client.Token, 0, `{"k":"i:2589","p":6000,"q":1,"n":1}`)

	pendingReq := httptest.NewRequest(http.MethodGet, "/v1/alerts/pending", nil)
	pendingReq.Header.Set("Authorization", "Bearer "+client.Token)
	pendingRec := httptest.NewRecorder()
	srv.ServeHTTP(pendingRec, pendingReq)
	var pending struct {
		Alerts []pendingAlertView `json:"alerts"`
	}
	if err := json.Unmarshal(pendingRec.Body.Bytes(), &pending); err != nil {
		t.Fatal(err)
	}
	if len(pending.Alerts) != 1 || pending.Alerts[0].Key != "i:2589" || pending.Alerts[0].Price != 6000 {
		t.Fatalf("above pending: %+v", pending.Alerts)
	}

	// PUT replaces the whole set.
	rec = putAlerts(t, srv, client.Token, "Bob-Realm",
		`{"alerts":[{"key":"i:3820","direction":"below","threshold":100}]}`)
	alerts := decodeAlerts(t, rec)
	if len(alerts) != 1 || alerts[0].Key != "i:3820" {
		t.Fatalf("replaced alerts: %+v", alerts)
	}

	rec = putAlerts(t, srv, client.Token, "Bob-Realm", `{"alerts":[]}`)
	if alerts := decodeAlerts(t, rec); len(alerts) != 0 {
		t.Fatalf("empty replace: %+v", alerts)
	}
	if rec := getAlerts(t, srv, client.Token, "Bob-Realm"); len(decodeAlerts(t, rec)) != 0 {
		t.Fatalf("alerts remain: %s", rec.Body.String())
	}
}

func TestAlertsAuthRequired(t *testing.T) {
	srv, _ := newTestServer(t)

	for _, tc := range []struct {
		method string
		path   string
		body   string
	}{
		{http.MethodGet, "/v1/alerts", ""},
		{http.MethodPut, "/v1/alerts", `{"alerts":[]}`},
		{http.MethodGet, "/v1/alerts/pending", ""},
		{http.MethodPost, "/v1/alerts/ack", `{"ids":[1]}`},
	} {
		req := httptest.NewRequest(tc.method, tc.path, bytes.NewBufferString(tc.body))
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, req)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("%s %s: expected 401, got %d", tc.method, tc.path, rec.Code)
		}
	}
}

func TestAlertsPutValidation(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)
	for _, body := range []string{
		`{"alerts":[{"key":"bad","direction":"below","threshold":1}]}`,
		`{"alerts":[{"key":"i:1","direction":"sideways","threshold":1}]}`,
		`{"alerts":[{"key":"i:1","direction":"below","threshold":-1}]}`,
		`{"alerts":[{"key":"i:1","direction":"below","threshold":1},{"key":"i:1","direction":"above","threshold":2}]}`,
	} {
		if rec := putAlerts(t, srv, client.Token, "Eve-Realm", body); rec.Code != http.StatusBadRequest {
			t.Fatalf("%s: expected 400, got %d", body, rec.Code)
		}
	}
}
