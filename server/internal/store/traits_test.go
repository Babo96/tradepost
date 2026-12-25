package store

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestDeriveTraitsEnglishAndGerman(t *testing.T) {
	cases := []struct {
		name    string
		details string
		want    map[string]any
	}{
		{
			name:    "english mana over duration",
			details: `{"lines":[{"left":"Use: Restores 600 mana over 20 sec.","right":""}]}`,
			want:    map[string]any{"mana_restore": float64(600), "duration_sec": float64(20)},
		},
		{
			name:    "english health with comma",
			details: `{"lines":[{"left":"Restores 1,250 Health","right":""}]}`,
			want:    map[string]any{"health_restore": float64(1250)},
		},
		{
			name:    "german bag slots and restore",
			details: `{"lines":[{"left":"20 Plätze","right":""},{"left":"Stellt 400 Gesundheit über 15 Sek. wieder her.","right":""}]}`,
			want:    map[string]any{"bag_slots": float64(20), "health_restore": float64(400), "duration_sec": float64(15)},
		},
		{
			name:    "slot bag",
			details: `{"lines":[{"left":"16 Slot Bag","right":""}]}`,
			want:    map[string]any{"bag_slots": float64(16)},
		},
		{
			name:    "percent skipped",
			details: `{"lines":[{"left":"Restores 5% mana","right":""}]}`,
			want:    nil,
		},
		{
			name:    "duration only ignored",
			details: `{"lines":[{"left":"Lasts over 20 sec","right":""}]}`,
			want:    nil,
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			raw := DeriveTraits(json.RawMessage(tc.details))
			if tc.want == nil {
				if len(raw) != 0 && string(raw) != "null" {
					t.Fatalf("expected no traits, got %s", raw)
				}
				return
			}
			var got map[string]float64
			if err := json.Unmarshal(raw, &got); err != nil {
				t.Fatalf("unmarshal traits %s: %v", raw, err)
			}
			for key, want := range tc.want {
				if got[key] != want {
					t.Fatalf("trait %s = %v, want %v (all: %v)", key, got[key], want, got)
				}
			}
			if len(got) != len(tc.want) {
				t.Fatalf("unexpected traits %v, want %v", got, tc.want)
			}
		})
	}
}

func TestDeriveDetailsText(t *testing.T) {
	raw := json.RawMessage(`{"lines":[{"left":"Use: Restores 600 mana","right":"20 sec"},{"left":"16 Slot Bag","right":""}]}`)
	text := DeriveDetailsText(raw)
	for _, want := range []string{"Restores 600 mana", "20 sec", "16 Slot Bag"} {
		if !strings.Contains(text, want) {
			t.Fatalf("details text %q missing %q", text, want)
		}
	}
}

func TestSearchWhereTraitsAndText(t *testing.T) {
	min := 600.0
	q := SearchQuery{
		Traits: []StatFilter{{Key: "mana_restore", Min: &min}},
		Text:   "mana",
	}
	where, args := searchWhere("eu:pve:horde", q)
	for _, want := range []string{
		"i.traits)) ? $3",
		"i.traits))->$3) = 'number'",
		"i.traits))->>$3)::numeric >= $4",
		"COALESCE(NULLIF(il.details_text, ''), i.details_text) ILIKE '%' || $5 || '%'",
	} {
		if !strings.Contains(where, want) {
			t.Fatalf("where %q missing %q", where, want)
		}
	}
	if len(args) != 5 || args[2] != "mana_restore" || args[3] != 600.0 || args[4] != "mana" {
		t.Fatalf("unexpected args: %#v", args)
	}
}
