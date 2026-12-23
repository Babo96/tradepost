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

func localizedIngest(t *testing.T, srv *Server, token, market, name string) {
	t.Helper()
	body, err := json.Marshal(map[string]any{
		"v":      1,
		"market": market,
		"scans": []map[string]any{{
			"market":     market,
			"scanned_at": time.Now().Unix(),
			"items": []map[string]any{{
				"k": "i:2589", "p": 1234, "q": 50, "n": 2,
			}},
		}},
		"items": []map[string]any{{
			"id": 2589, "name": name, "quality": 1, "class_id": 7, "subclass_id": 5,
			"icon": 132889,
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
		t.Fatalf("ingest %s status %d: %s", market, rec.Code, rec.Body.String())
	}
}

func TestLocalizedItemNamesOnlyForCN(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	localizedIngest(t, srv, client.Token, "eu:pve:horde", "Linen Cloth")
	localizedIngest(t, srv, client.Token, "cn:unknown:alliance", "亚麻布")
	processQueued(t, st)

	type searchResponse struct {
		Items []store.SearchResult `json:"items"`
		Total int64                `json:"total"`
	}
	search := func(market, query string) searchResponse {
		t.Helper()
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
			"/v1/items?market="+market+"&q="+query, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("search %s %q status %d: %s", market, query, rec.Code, rec.Body.String())
		}
		var result searchResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &result); err != nil {
			t.Fatal(err)
		}
		return result
	}

	// EU shows the English name only and cannot match the Chinese name.
	eu := search("eu:pve:horde", "Linen")
	if eu.Total != 1 || eu.Items[0].Name != "Linen Cloth" || eu.Items[0].LocalizedName != "" {
		t.Fatalf("unexpected EU result: %+v", eu)
	}
	if got := search("eu:pve:horde", "亚麻布"); got.Total != 0 {
		t.Fatalf("EU search matched Chinese name: %+v", got)
	}

	// CN returns the English base name plus the localized Chinese name and can
	// search both. The localized name is present on the CN market only.
	cn := search("cn:unknown:alliance", "亚麻布")
	if cn.Total != 1 || cn.Items[0].Name != "Linen Cloth" || cn.Items[0].LocalizedName != "亚麻布" {
		t.Fatalf("unexpected CN localized result: %+v", cn)
	}
	if got := search("cn:unknown:alliance", "Linen"); got.Total != 1 || got.Items[0].LocalizedName != "亚麻布" {
		t.Fatalf("CN English search failed: %+v", got)
	}

	type detailResponse struct {
		Name          string `json:"name"`
		LocalizedName string `json:"localized_name"`
	}
	detail := func(market string) detailResponse {
		t.Helper()
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
			"/v1/item/detail?market="+market+"&key=i:2589", nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("detail %s status %d: %s", market, rec.Code, rec.Body.String())
		}
		var result detailResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &result); err != nil {
			t.Fatal(err)
		}
		return result
	}
	if got := detail("eu:pve:horde"); got.Name != "Linen Cloth" || got.LocalizedName != "" {
		t.Fatalf("unexpected EU detail: %+v", got)
	}
	if got := detail("cn:unknown:alliance"); got.Name != "Linen Cloth" || got.LocalizedName != "亚麻布" {
		t.Fatalf("unexpected CN detail: %+v", got)
	}
}

func TestIngestRejectsInvalidMarket(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)
	body := []byte(`{"v":1,"market":"not-a-market","scans":[],"items":[{"id":1,"name":"X","quality":1,"class_id":0,"subclass_id":0,"icon":1}]}`)
	req := httptest.NewRequest(http.MethodPost, "/v1/ingest", bytes.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+client.Token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("invalid market status %d: %s", rec.Code, rec.Body.String())
	}
}
