package api

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"testing"
	"time"

	"github.com/babo96/tradepost/server/internal/store"
)

func localizedIngest(t *testing.T, srv *Server, token, market, locale, name string) {
	t.Helper()
	body, err := json.Marshal(map[string]any{
		"v":      1,
		"market": market,
		"locale": locale,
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
		t.Fatalf("ingest %s/%s status %d: %s", market, locale, rec.Code, rec.Body.String())
	}
}

func TestLocalizedItemNamesAllLocales(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	localizedIngest(t, srv, client.Token, "eu:pve:horde", "enUS", "Linen Cloth")
	localizedIngest(t, srv, client.Token, "eu:pve:horde", "deDE", "Leinenstoff")
	localizedIngest(t, srv, client.Token, "eu:pve:horde", "koKR", "리넨 천")
	localizedIngest(t, srv, client.Token, "ko:pve:horde", "csCZ", "Lněné plátno")
	localizedIngest(t, srv, client.Token, "cn:unknown:alliance", "zhCN", "亚麻布")
	processQueued(t, st)

	type searchResponse struct {
		Items []store.SearchResult `json:"items"`
		Total int64                `json:"total"`
	}
	search := func(market, locale, query string) searchResponse {
		t.Helper()
		target := "/v1/items?market=" + market + "&locale=" + locale
		if query != "" {
			target += "&q=" + url.QueryEscape(query)
		}
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, target, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("search %s %q status %d: %s", market, locale, rec.Code, rec.Body.String())
		}
		var result searchResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &result); err != nil {
			t.Fatal(err)
		}
		return result
	}

	cases := []struct {
		market string
		locale string
		want   string
	}{
		{"eu:pve:horde", "enUS", "Linen Cloth"},
		{"eu:pve:horde", "deDE", "Leinenstoff"},
		{"eu:pve:horde", "de-DE", "Leinenstoff"},
		{"eu:pve:horde", "koKR", "리넨 천"},
		{"eu:pve:horde", "frFR", "Linen Cloth"}, // missing locale -> English fallback
		{"ko:pve:horde", "cs-CZ", "Lněné plátno"},
		{"cn:unknown:alliance", "zhCN", "亚麻布"},
		{"cn:unknown:alliance", "enUS", "Linen Cloth"},
		{"cn:unknown:alliance", "zh-TW", "亚麻布"}, // same-language fallback
	}
	for _, tc := range cases {
		got := search(tc.market, tc.locale, "")
		if got.Total != 1 || len(got.Items) != 1 || got.Items[0].Name != tc.want {
			t.Fatalf("search %s %s = %+v, want %q", tc.market, tc.locale, got, tc.want)
		}
	}

	// Search matches any stored localization and returns the requested locale's name.
	if got := search("eu:pve:horde", "enUS", "Leinenstoff"); got.Total != 1 {
		t.Fatalf("German search in English UI failed: %+v", got)
	}
	if got := search("eu:pve:horde", "deDE", "Linen Cloth"); got.Total != 1 || got.Items[0].Name != "Leinenstoff" {
		t.Fatalf("English search in German UI failed: %+v", got)
	}
	if got := search("eu:pve:horde", "enUS", "리넨"); got.Total != 1 {
		t.Fatalf("Korean search failed: %+v", got)
	}

	type detailResponse struct {
		Name string `json:"name"`
	}
	detail := func(market, locale, key string) detailResponse {
		t.Helper()
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
			"/v1/item/detail?market="+market+"&key="+key+"&locale="+locale, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("detail %s %s status %d: %s", market, locale, rec.Code, rec.Body.String())
		}
		var result detailResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &result); err != nil {
			t.Fatal(err)
		}
		return result
	}
	if got := detail("eu:pve:horde", "deDE", "i:2589"); got.Name != "Leinenstoff" {
		t.Fatalf("DE detail = %+v", got)
	}
	if got := detail("eu:pve:horde", "frFR", "i:2589"); got.Name != "Linen Cloth" {
		t.Fatalf("FR fallback detail = %+v", got)
	}
	if got := detail("cn:unknown:alliance", "zhCN", "i:2589"); got.Name != "亚麻布" {
		t.Fatalf("CN detail = %+v", got)
	}
}

func TestIngestRejectsInvalidMarketAndLocale(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)
	for _, body := range []string{
		`{"v":1,"market":"not-a-market","items":[{"id":1,"name":"X","quality":1,"class_id":0,"subclass_id":0,"icon":1}]}`,
		`{"v":1,"market":"eu:pve:horde","locale":"zh-??","items":[{"id":1,"name":"X","quality":1,"class_id":0,"subclass_id":0,"icon":1}]}`,
	} {
		req := httptest.NewRequest(http.MethodPost, "/v1/ingest", bytes.NewReader([]byte(body)))
		req.Header.Set("Authorization", "Bearer "+client.Token)
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, req)
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("invalid ingest status %d: %s", rec.Code, rec.Body.String())
		}
	}
}
