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

func ingestCraftFixture(t *testing.T, srv *Server, st *MemStore, token string) {
	t.Helper()
	now := time.Now().Unix()
	body, err := json.Marshal(map[string]any{
		"v":      1,
		"locale": "enUS",
		"scans": []map[string]any{{
			"market":     "eu:pve:horde",
			"scanned_at": now,
			"items": []map[string]any{
				{"k": "i:2589", "p": 1200, "q": 50, "n": 4},
				{"k": "i:2996", "p": 5000, "q": 10, "n": 2},
			},
		}},
		"items": []map[string]any{
			{"id": 2589, "name": "Linen Cloth", "quality": 1, "class_id": 7, "subclass_id": 5},
			{"id": 2996, "name": "Bolt of Linen", "quality": 1, "class_id": 7, "subclass_id": 5},
			{
				"id": 5000, "name": "Linen Robe", "quality": 2, "class_id": 4, "subclass_id": 1,
				"sources": []map[string]any{{
					"kind": "craft", "name": "Tailoring", "note": "Linen Robe", "source_id": 321,
					"reagents": []map[string]any{
						{"item_id": 2589, "quantity": 3},
						{"item_id": 2996, "quantity": 1},
						{"item_id": 9999, "quantity": 2},
					},
				}},
			},
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	req := httptest.NewRequest(http.MethodPost, "/v1/ingest", bytes.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusAccepted {
		t.Fatalf("ingest status %d: %s", rec.Code, rec.Body.String())
	}
	processQueued(t, st)
}

func TestItemDetailCraftCosts(t *testing.T) {
	srv, st := newTestServer(t)
	client := enroll(t, srv)
	ingestCraftFixture(t, srv, st, client.Token)

	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet,
		"/v1/item/detail?market=eu:pve:horde&key=i:5000&locale=enUS", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("detail status %d: %s", rec.Code, rec.Body.String())
	}
	var detail store.ItemDetail
	if err := json.Unmarshal(rec.Body.Bytes(), &detail); err != nil {
		t.Fatal(err)
	}
	if len(detail.CraftCosts) != 1 {
		t.Fatalf("craft costs: %+v", detail.CraftCosts)
	}
	cost := detail.CraftCosts[0]
	if cost.RecipeID != 321 || cost.Profession != "Tailoring" || cost.RecipeName != "Linen Robe" {
		t.Fatalf("unexpected recipe: %+v", cost)
	}
	if cost.Complete || cost.Missing != 1 || cost.Total != 3*1200+5000 || len(cost.Reagents) != 3 {
		t.Fatalf("unexpected cost totals: %+v", cost)
	}
	if cost.Reagents[0].ItemID != 2589 || cost.Reagents[0].Name != "Linen Cloth" ||
		cost.Reagents[0].Quantity != 3 || cost.Reagents[0].UnitPrice != 1200 ||
		cost.Reagents[0].Total != 3600 || cost.Reagents[0].Confidence != "high" ||
		!cost.Reagents[0].PriceKnown {
		t.Fatalf("unexpected first reagent: %+v", cost.Reagents[0])
	}
	if cost.Reagents[2].ItemID != 9999 || cost.Reagents[2].Name != "Item #9999" ||
		cost.Reagents[2].PriceKnown || cost.Reagents[2].Confidence != "unknown" {
		t.Fatalf("unexpected missing-price reagent: %+v", cost.Reagents[2])
	}

	// Localized reagent names follow the requested detail locale.
	ingestLocalizedDetails(t, srv, client.Token, "eu:pve:horde", "deDE", "Leinenstoff", "Stoff")
	processQueued(t, st)
	deRec := httptest.NewRecorder()
	srv.ServeHTTP(deRec, httptest.NewRequest(http.MethodGet,
		"/v1/item/detail?market=eu:pve:horde&key=i:5000&locale=deDE", nil))
	if deRec.Code != http.StatusOK {
		t.Fatalf("de detail status %d: %s", deRec.Code, deRec.Body.String())
	}
	var de store.ItemDetail
	if err := json.Unmarshal(deRec.Body.Bytes(), &de); err != nil {
		t.Fatal(err)
	}
	if len(de.CraftCosts) != 1 || de.CraftCosts[0].Reagents[0].Name != "Leinenstoff" {
		t.Fatalf("expected localized reagent name, got %+v", de.CraftCosts)
	}
}

func TestCraftReagentValidation(t *testing.T) {
	srv, _ := newTestServer(t)
	client := enroll(t, srv)
	body := []byte(fmt.Sprintf(`{
	  "v": 1, "locale": "enUS",
	  "items": [{
	    "id": 5000, "name": "Bad Recipe", "quality": 1,
	    "sources": [{"kind":"craft","name":"Tailoring","reagents":[{"item_id":2589,"quantity":0}]}]
	  }]
	}`))
	req := httptest.NewRequest(http.MethodPost, "/v1/ingest", bytes.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+client.Token)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400, got %d: %s", rec.Code, rec.Body.String())
	}
}
