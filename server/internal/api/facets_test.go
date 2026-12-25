package api

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"reflect"
	"testing"
	"time"

	"github.com/babo96/tradepost/server/internal/store"
)

func TestFacetsOnlyListsClassesSubclassesWithItems(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)

	body := fmt.Sprintf(`{
	  "v": 1,
	  "scans": [{
	    "market": "eu:pve:horde",
	    "scanned_at": %d,
	    "items": [
	      {"k": "i:100", "p": 500, "q": 3, "n": 1},
	      {"k": "i:200", "p": 1500, "q": 1, "n": 4}
	    ]
	  }],
	  "items": [
	    {"id": 100, "name": "Plain Cloth", "quality": 1, "class_id": 7, "subclass_id": 5, "icon": 1},
	    {"id": 200, "name": "Fancy Blade", "quality": 4, "class_id": 2, "subclass_id": 7, "icon": 2},
	    {"id": 300, "name": "Quest Cloth", "quality": 1, "class_id": 4, "subclass_id": 1, "icon": 3,
	     "sources": [{"kind":"quest","name":"Vendor","zone":"Elwynn"}]},
	    {"id": 400, "name": "Obsolete Pet", "quality": 1, "class_id": 17, "subclass_id": 0, "icon": 4},
	    {"id": 500, "name": "Hidden Quiver", "quality": 1, "class_id": 11, "subclass_id": 255, "icon": 5}
	  ]
	}`, time.Now().Unix())
	rec := postIngest(t, srv, client.Token, body)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}
	processQueued(t, st)

	getRec := httptest.NewRecorder()
	srv.ServeHTTP(getRec, httptest.NewRequest(http.MethodGet,
		"/v1/facets?market=eu:pve:horde", nil))
	if getRec.Code != http.StatusOK {
		t.Fatalf("facets status %d: %s", getRec.Code, getRec.Body.String())
	}
	var facets store.Facets
	if err := json.Unmarshal(getRec.Body.Bytes(), &facets); err != nil {
		t.Fatal(err)
	}
	want := store.Facets{
		Market: "eu:pve:horde",
		Classes: []store.ClassFacet{
			{ClassID: 2, Subclasses: []int{7}},
			{ClassID: 4, Subclasses: []int{1}},
			{ClassID: 7, Subclasses: []int{5}},
		},
		Dungeons: []store.DungeonFacet{},
	}
	if !reflect.DeepEqual(facets, want) {
		t.Fatalf("unexpected facets: %+v, want %+v", facets, want)
	}

	// Public alias mirrors the endpoint and validates the market.
	pubRec := httptest.NewRecorder()
	srv.ServeHTTP(pubRec, httptest.NewRequest(http.MethodGet,
		"/v1/public/facets?market=eu:pve:horde", nil))
	if pubRec.Code != http.StatusOK {
		t.Fatalf("public facets status %d: %s", pubRec.Code, pubRec.Body.String())
	}
	badRec := httptest.NewRecorder()
	srv.ServeHTTP(badRec, httptest.NewRequest(http.MethodGet, "/v1/facets?market=bad", nil))
	if badRec.Code != http.StatusBadRequest {
		t.Fatalf("invalid market status %d: %s", badRec.Code, badRec.Body.String())
	}
}
