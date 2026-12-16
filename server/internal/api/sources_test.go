package api

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/babo96/tradepost/server/internal/store"
)

func postIngest(t *testing.T, srv *Server, token, body string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, "/v1/ingest", strings.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	return rec
}

func searchJSON(t *testing.T, srv *Server, query string) ([]store.SearchResult, int64) {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, "/v1/items?"+query, nil)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("search status %d: %s", rec.Code, rec.Body.String())
	}
	var page struct {
		Items []store.SearchResult `json:"items"`
		Total int64                `json:"total"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &page); err != nil {
		t.Fatal(err)
	}
	return page.Items, page.Total
}

func detailJSON(t *testing.T, srv *Server, market, key string) store.ItemDetail {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, "/v1/item/detail?market="+market+"&key="+key, nil)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("detail status %d: %s", rec.Code, rec.Body.String())
	}
	var detail store.ItemDetail
	if err := json.Unmarshal(rec.Body.Bytes(), &detail); err != nil {
		t.Fatal(err)
	}
	return detail
}

const testMarket = "eu:pve:horde"

func TestMetadataOnlySourceItemSearchAndFilters(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)

	body := `{"v":1,"scans":[],"items":[{
	  "id": 2589, "name": "Linen Cloth", "quality": 1,
	  "class_id": 7, "subclass_id": 5, "icon": 132889,
	  "item_level": 5,
	  "sources": [
	    {"kind":" Vendor ","name":" Vendor ","zone":" Elwynn Forest ","note":" Cheap "},
	    {"kind":"vendor","name":"Vendor","zone":"Elwynn Forest","note":"Cheap"},
	    {"kind":"quest","name":"Quest Giver","zone":"Westfall"}
	  ]
	}]}`
	rec := postIngest(t, srv, client.Token, body)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}

	items, total := searchJSON(t, srv, "market="+testMarket+"&q=linen")
	if total != 1 || len(items) != 1 {
		t.Fatalf("unexpected search result total=%d items=%+v", total, items)
	}
	item := items[0]
	if item.Key != "i:2589" || item.Price != 0 || item.OnAuction {
		t.Fatalf("unexpected non-auction result: %+v", item)
	}
	if len(item.Sources) != 2 {
		t.Fatalf("expected 2 deduped sources, got %+v", item.Sources)
	}
	byKind := map[string]store.ItemSource{}
	for _, source := range item.Sources {
		byKind[source.Kind] = source
	}
	vendor, ok := byKind["vendor"]
	if !ok || vendor.Name != "Vendor" || vendor.Zone != "Elwynn Forest" || vendor.Note != "Cheap" {
		t.Fatalf("unexpected vendor source: %+v", item.Sources)
	}
	quest, ok := byKind["quest"]
	if !ok || quest.Name != "Quest Giver" || quest.Zone != "Westfall" || quest.Note != "" {
		t.Fatalf("unexpected quest source: %+v", item.Sources)
	}

	// Metadata filters still apply to metadata-only items.
	cases := []struct {
		query string
		want  int64
	}{
		{"market=" + testMarket + "&q=linen&quality=1", 1},
		{"market=" + testMarket + "&q=linen&quality=2", 0},
		{"market=" + testMarket + "&class_id=7", 1},
		{"market=" + testMarket + "&class_id=4", 0},
		{"market=" + testMarket + "&subclass_id=5", 1},
		{"market=" + testMarket + "&q=2589", 1},
		{"market=" + testMarket + "&q=i%3A2589", 1},
		{"market=" + testMarket + "&q=missing-name", 0},
		{"market=" + testMarket + "&min_price=1", 0},
		{"market=" + testMarket + "&max_price=999999", 0},
		{"market=" + testMarket + "&in_stock=1", 0},
	}
	for _, tc := range cases {
		_, gotTotal := searchJSON(t, srv, tc.query)
		if gotTotal != tc.want {
			t.Fatalf("query %q total=%d, want %d", tc.query, gotTotal, tc.want)
		}
	}
}

func TestMetadataOnlyItemWithoutSourcesIsHidden(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)

	body := `{"v":1,"scans":[],"items":[{"id":999,"name":"Hidden Item","quality":1,"class_id":7,"subclass_id":5,"icon":1}]}`
	rec := postIngest(t, srv, client.Token, body)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}

	items, total := searchJSON(t, srv, "market="+testMarket+"&q=hidden")
	if total != 0 || len(items) != 0 {
		t.Fatalf("expected hidden item, got total=%d items=%+v", total, items)
	}
}

func TestPricedItemWithSourcesAndNonAuctionOrdering(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	body := fmt.Sprintf(`{"v":1,"scans":[{
	  "market": "eu:pve:horde", "scanned_at": %d, "client_version": "0.5.0",
	  "items": [{"k": "i:2589", "p": 1234, "q": 50, "n": 2}]
	}],"items":[
	  {"id": 2589, "name": "Linen Cloth", "quality": 1, "class_id": 7, "subclass_id": 5, "icon": 1,
	   "sources": [{"kind":"vendor","name":"Vendor","zone":"Elwynn Forest"}]},
	  {"id": 2590, "name": "Aardvark Cloth", "quality": 1, "class_id": 7, "subclass_id": 5, "icon": 2,
	   "sources": [{"kind":"quest","name":"Quest Giver"}]}
	]}`, time.Now().Unix())
	rec := postIngest(t, srv, client.Token, body)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}
	processQueued(t, st)

	items, total := searchJSON(t, srv, "market="+testMarket+"&q=cloth")
	if total != 2 || len(items) != 2 {
		t.Fatalf("unexpected search result total=%d items=%+v", total, items)
	}
	if items[0].Key != "i:2589" || !items[0].OnAuction || items[0].Price != 1234 || len(items[0].Sources) != 1 {
		t.Fatalf("expected auction item first, got %+v", items[0])
	}
	if items[1].Key != "i:2590" || items[1].OnAuction || items[1].Price != 0 || len(items[1].Sources) != 1 {
		t.Fatalf("expected non-auction item second, got %+v", items[1])
	}

	items, total = searchJSON(t, srv, "market="+testMarket+"&q=linen&max_price=2000")
	if total != 1 || len(items) != 1 || items[0].Key != "i:2589" {
		t.Fatalf("price filter should include priced item, got %+v total=%d", items, total)
	}
	_, total = searchJSON(t, srv, "market="+testMarket+"&q=linen&max_price=1")
	if total != 0 {
		t.Fatalf("price filter should exclude item above max, total=%d", total)
	}

	detail := detailJSON(t, srv, testMarket, "i:2589")
	if detail.Price != 1234 || !detail.OnAuction || len(detail.Sources) != 1 || detail.Sources[0].Kind != "vendor" {
		t.Fatalf("unexpected detail: %+v", detail)
	}
}

func TestOnAuctionFilter(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	body := fmt.Sprintf(`{"v":1,"scans":[{
	  "market": "eu:pve:horde", "scanned_at": %d, "client_version": "0.5.0",
	  "items": [{"k": "i:2589", "p": 1234, "q": 50, "n": 2}]
	}],"items":[
	  {"id": 2589, "name": "Linen Cloth", "quality": 1, "class_id": 7, "subclass_id": 5, "icon": 1,
	   "sources": [{"kind":"vendor","name":"Vendor","zone":"Elwynn Forest"}]},
	  {"id": 2590, "name": "Aardvark Cloth", "quality": 2, "class_id": 7, "subclass_id": 5, "icon": 2,
	   "sources": [{"kind":"quest","name":"Quest Giver"}]}
	]}`, time.Now().Unix())
	rec := postIngest(t, srv, client.Token, body)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}
	processQueued(t, st)

	items, total := searchJSON(t, srv, "market="+testMarket+"&q=cloth")
	if total != 2 || len(items) != 2 {
		t.Fatalf("default search total=%d items=%+v", total, items)
	}
	if items[0].Key != "i:2589" || !items[0].OnAuction || items[1].Key != "i:2590" || items[1].OnAuction {
		t.Fatalf("expected auction item first, then source-only: %+v", items)
	}

	cases := []struct {
		name  string
		query string
		want  int64
		key   string
	}{
		{"on_auction=1", "market=" + testMarket + "&q=cloth&on_auction=1", 1, "i:2589"},
		{"on_auction=0", "market=" + testMarket + "&q=cloth&on_auction=0", 1, "i:2590"},
		{"on_auction=true", "market=" + testMarket + "&q=cloth&on_auction=TRUE", 1, "i:2589"},
		{"on_auction=false", "market=" + testMarket + "&q=cloth&on_auction=%20False%20", 1, "i:2590"},
		{"combined quality match", "market=" + testMarket + "&on_auction=0&quality=2", 1, "i:2590"},
		{"combined quality miss", "market=" + testMarket + "&on_auction=0&quality=1", 0, ""},
		{"combined q represents AH only", "market=" + testMarket + "&on_auction=1&q=aardvark", 0, ""},
		{"combined q represents source only", "market=" + testMarket + "&on_auction=0&q=linen", 0, ""},
		{"price filter still excludes source-only", "market=" + testMarket + "&on_auction=0&max_price=999999", 0, ""},
		{"stock filter still excludes source-only", "market=" + testMarket + "&on_auction=0&in_stock=1", 0, ""},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			items, total := searchJSON(t, srv, tc.query)
			if total != tc.want || int64(len(items)) != tc.want {
				t.Fatalf("query %q total=%d items=%+v, want %d", tc.query, total, items, tc.want)
			}
			if tc.key != "" && items[0].Key != tc.key {
				t.Fatalf("query %q key=%s, want %s", tc.query, items[0].Key, tc.key)
			}
		})
	}

	req := httptest.NewRequest(http.MethodGet, "/v1/items?market="+testMarket+"&on_auction=maybe", nil)
	rec = httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "invalid on_auction filter") {
		t.Fatalf("invalid on_auction status=%d body=%s", rec.Code, rec.Body.String())
	}

	pubReq := httptest.NewRequest(http.MethodGet, "/v1/public/items?market="+testMarket+"&q=cloth&on_auction=0", nil)
	pubReq.Header.Set("X-Forwarded-For", "203.0.113.7")
	pubRec := httptest.NewRecorder()
	srv.ServeHTTP(pubRec, pubReq)
	if pubRec.Code != http.StatusOK {
		t.Fatalf("public search status %d: %s", pubRec.Code, pubRec.Body.String())
	}
	var pubPage struct {
		Items []store.SearchResult `json:"items"`
		Total int64                `json:"total"`
	}
	if err := json.Unmarshal(pubRec.Body.Bytes(), &pubPage); err != nil {
		t.Fatal(err)
	}
	if pubPage.Total != 1 || len(pubPage.Items) != 1 || pubPage.Items[0].Key != "i:2590" || pubPage.Items[0].OnAuction {
		t.Fatalf("unexpected public on_auction=0 result: %+v", pubPage)
	}
}

func TestMetadataOnlyItemDetail(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)

	body := `{"v":1,"scans":[],"items":[{"id":2589,"name":"Linen Cloth","quality":1,"class_id":7,"subclass_id":5,"icon":1,
	  "sources":[{"kind":"craft","name":"Tailoring","zone":"","note":"Level 10"}]}]}`
	rec := postIngest(t, srv, client.Token, body)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}

	detail := detailJSON(t, srv, testMarket, "i:2589")
	if detail.ID != 2589 || detail.Name != "Linen Cloth" || detail.Price != 0 || detail.OnAuction {
		t.Fatalf("unexpected detail: %+v", detail)
	}
	want := []store.ItemSource{{Kind: "craft", Name: "Tailoring", Note: "Level 10"}}
	if !reflect.DeepEqual(detail.Sources, want) {
		t.Fatalf("sources = %+v, want %+v", detail.Sources, want)
	}
}

func TestSourcesAreAdditive(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)

	first := `{"v":1,"scans":[],"items":[{"id":2589,"name":"Linen Cloth","quality":1,"class_id":7,"subclass_id":5,"icon":1,
	  "sources":[{"kind":"vendor","name":"Vendor"}]}]}`
	second := `{"v":1,"scans":[],"items":[{"id":2589,"name":"Linen Cloth","quality":1,"class_id":7,"subclass_id":5,"icon":1,
	  "sources":[{"kind":"quest","name":"Quest Giver"}]}]}`
	for _, body := range []string{first, second} {
		rec := postIngest(t, srv, client.Token, body)
		if rec.Code != http.StatusAccepted {
			t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
		}
	}
	items, total := searchJSON(t, srv, "market="+testMarket+"&q=linen")
	if total != 1 || len(items) != 1 || len(items[0].Sources) != 2 {
		t.Fatalf("sources should accumulate, got total=%d items=%+v", total, items)
	}
}

func TestSourceVendorPrice(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)

	body := `{"v":1,"scans":[],"items":[{"id":2589,"name":"Linen Cloth","quality":1,"class_id":7,"subclass_id":5,"icon":1,
	  "sources":[{"kind":"vendor","name":"Vendor","zone":"Elwynn Forest","price":5000}]}]}`
	rec := postIngest(t, srv, client.Token, body)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}

	items, total := searchJSON(t, srv, "market="+testMarket+"&q=linen")
	if total != 1 || len(items) != 1 || len(items[0].Sources) != 1 {
		t.Fatalf("unexpected search result total=%d items=%+v", total, items)
	}
	if got := items[0].Sources[0]; got.Price != 5000 || got.Kind != "vendor" || got.Zone != "Elwynn Forest" {
		t.Fatalf("search source = %+v, want price 5000", got)
	}

	detail := detailJSON(t, srv, testMarket, "i:2589")
	if len(detail.Sources) != 1 || detail.Sources[0].Price != 5000 {
		t.Fatalf("detail sources = %+v, want price 5000", detail.Sources)
	}

	neg := `{"v":1,"scans":[],"items":[{"id":2589,"name":"Linen Cloth","quality":1,"class_id":7,"subclass_id":5,"icon":1,
	  "sources":[{"kind":"vendor","name":"Vendor","zone":"Elwynn Forest","price":-5}]}]}`
	rec = postIngest(t, srv, client.Token, neg)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("negative price status = %d, want 400 (%s)", rec.Code, rec.Body.String())
	}
}

func TestSourceVendorPriceAdditiveUpdate(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)

	ingest := func(price int) {
		t.Helper()
		body := fmt.Sprintf(`{"v":1,"scans":[],"items":[{"id":2589,"name":"Linen Cloth","quality":1,"class_id":7,"subclass_id":5,"icon":1,
		  "sources":[{"kind":"vendor","name":"Vendor","zone":"Elwynn Forest","price":%d}]}]}`, price)
		rec := postIngest(t, srv, client.Token, body)
		if rec.Code != http.StatusAccepted {
			t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
		}
	}
	assertPrice := func(want int64) {
		t.Helper()
		items, total := searchJSON(t, srv, "market="+testMarket+"&q=linen")
		if total != 1 || len(items) != 1 || len(items[0].Sources) != 1 {
			t.Fatalf("unexpected search result total=%d items=%+v", total, items)
		}
		if got := items[0].Sources[0].Price; got != want {
			t.Fatalf("search source price = %d, want %d", got, want)
		}
		detail := detailJSON(t, srv, testMarket, "i:2589")
		if len(detail.Sources) != 1 || detail.Sources[0].Price != want {
			t.Fatalf("detail sources = %+v, want price %d", detail.Sources, want)
		}
	}

	ingest(5000)
	assertPrice(5000)
	ingest(0)
	assertPrice(5000)
	ingest(6000)
	assertPrice(6000)
}

func TestNormalizeSourcesDedupePrice(t *testing.T) {
	got, ok := normalizeSources([]store.ItemSource{
		{Kind: "vendor", Name: "Vendor", Price: 5000},
		{Kind: "vendor", Name: "Vendor", Price: 0},
		{Kind: "vendor", Name: "Vendor", Price: 6000},
		{Kind: "vendor", Name: "Vendor", Price: 0},
	})
	if !ok || len(got) != 1 || got[0].Price != 6000 {
		t.Fatalf("normalizeSources = %+v ok=%v, want single source price 6000", got, ok)
	}
	if _, ok := normalizeSources([]store.ItemSource{{Kind: "vendor", Name: "Vendor", Price: -1}}); ok {
		t.Fatal("normalizeSources accepted negative price")
	}
}

func TestSourceIngestValidation(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)

	many := make([]string, 0, 17)
	for i := 0; i < 17; i++ {
		many = append(many, fmt.Sprintf(`{"kind":"vendor","name":"Vendor %d"}`, i))
	}
	cases := []struct {
		name string
		item string
	}{
		{"invalid kind", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":"auction","name":"AH"}]}`},
		{"empty kind", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":" ","name":"AH"}]}`},
		{"empty name", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":"vendor","name":"   "}]}`},
		{"too many", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[` + strings.Join(many, ",") + `]}`},
		{"overlong kind", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":"` + strings.Repeat("k", 25) + `","name":"Vendor"}]}`},
		{"overlong name", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":"vendor","name":"` + strings.Repeat("n", 121) + `"}]}`},
		{"overlong zone", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":"vendor","name":"Vendor","zone":"` + strings.Repeat("z", 121) + `"}]}`},
		{"overlong note", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":"vendor","name":"Vendor","note":"` + strings.Repeat("x", 161) + `"}]}`},
		{"control in name", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":"vendor","name":"Ven\u0001dor"}]}`},
		{"control in note", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":"vendor","name":"Vendor","note":"a\u007fb"}]}`},
		{"negative price", `{"id":1,"name":"Item","quality":1,"class_id":1,"subclass_id":1,"icon":1,"sources":[{"kind":"vendor","name":"Vendor","price":-1}]}`},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			body := `{"v":1,"scans":[],"items":[` + tc.item + `]}`
			rec := postIngest(t, srv, client.Token, body)
			if rec.Code != http.StatusBadRequest {
				t.Fatalf("status = %d, want 400 (%s)", rec.Code, rec.Body.String())
			}
			raw, _ := io.ReadAll(bytes.NewReader(rec.Body.Bytes()))
			if !strings.Contains(string(raw), "invalid item metadata sources") {
				t.Fatalf("unexpected error body: %s", raw)
			}
		})
	}
}
