package sync

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/babo96/tradepost/companion/internal/addon"
	"github.com/babo96/tradepost/companion/internal/api"
	"github.com/babo96/tradepost/companion/internal/config"
	"github.com/babo96/tradepost/companion/internal/export"
	"github.com/babo96/tradepost/companion/internal/wow"
)

func TestBuildRingPayloadFullThenDelta(t *testing.T) {
	s := &Service{cfg: config.Config{RingSlots: 64}}
	first := api.Snapshot{
		Market: "eu:pve:horde", Generated: 1, Version: 3,
		Items: []api.SnapshotItem{
			{Key: "i:1", Price: 10, Quantity: 1, Listings: 1, Scanned: 1},
			{Key: "i:2", Price: 20, Quantity: 2, Listings: 2, Scanned: 1},
			{Key: "i:3", Price: 30, Quantity: 3, Listings: 3, Scanned: 1},
		},
	}
	full := s.buildRingPayload(&first, 10)
	if !full.Full || full.Base != full.Seq || len(full.Items) != 3 {
		t.Fatalf("expected full payload, got %+v", full)
	}

	second := api.Snapshot{
		Market: "eu:pve:horde", Generated: 2, Version: 4,
		Items: []api.SnapshotItem{
			{Key: "i:1", Price: 10, Quantity: 1, Listings: 1, Scanned: 2},
			{Key: "i:2", Price: 25, Quantity: 2, Listings: 2, Scanned: 2},
			{Key: "i:4", Price: 40, Quantity: 4, Listings: 4, Scanned: 2},
		},
	}
	delta := s.buildRingPayload(&second, 11)
	if delta.Full || delta.Base != full.Seq || delta.Seq <= full.Seq {
		t.Fatalf("expected delta payload, got %+v", delta)
	}
	if len(delta.Items) != 2 || len(delta.Removed) != 1 || delta.Removed[0] != "i:3" {
		t.Fatalf("unexpected delta contents: %+v", delta)
	}

	periodic := s.buildRingPayload(&second, 16)
	if !periodic.Full || periodic.Base != periodic.Seq {
		t.Fatalf("expected periodic full after six windows, got %+v", periodic)
	}
}

func TestApplyRingRequestForcesFull(t *testing.T) {
	s := &Service{cfg: config.Config{Market: "eu:pve:horde"}, ringBase: map[string]api.SnapshotItem{"i:1": {Key: "i:1"}}}
	s.applyRingRequest(&export.RingRequest{Market: "eu:pve:horde", At: 10})
	if s.ringBase != nil {
		t.Fatal("expected full resync request to clear the base")
	}
	s.ringBase = map[string]api.SnapshotItem{"i:1": {Key: "i:1"}}
	s.applyRingRequest(&export.RingRequest{Market: "eu:pve:horde", At: 10})
	if s.ringBase == nil {
		t.Fatal("duplicate request should not force another full")
	}
	s.applyRingRequest(&export.RingRequest{Market: "us:pve:alliance", At: 11})
	if s.ringBase == nil {
		t.Fatal("request for another market should not force a full")
	}
}

func TestPickSnapshotUsesActiveMarket(t *testing.T) {
	snapshots := []api.Snapshot{
		{Market: "eu:pve:horde", Items: []api.SnapshotItem{{Key: "i:1"}}},
		{Market: "eu:pvp:alliance", Items: []api.SnapshotItem{{Key: "i:2"}}},
	}
	if got := pickSnapshot(snapshots, "eu:pvp:alliance"); got == nil || got.Market != "eu:pvp:alliance" {
		t.Fatalf("active market not selected: %+v", got)
	}
	if got := pickSnapshot(snapshots, "missing"); got != nil {
		t.Fatalf("missing market should return nil: %+v", got)
	}
	if got := pickSnapshot(snapshots, ""); got != nil {
		t.Fatalf("empty market should return nil: %+v", got)
	}
}

func TestHeartbeatWritesOnlineAndOfflineStaysOffline(t *testing.T) {
	wowDir := t.TempDir()
	if err := os.MkdirAll(filepath.Join(wowDir, "_forever_", "Interface", "AddOns"), 0o755); err != nil {
		t.Fatal(err)
	}
	s := &Service{cfg: config.Config{WowDir: wowDir}, online: true}
	s.Heartbeat()
	data, err := os.ReadFile(wow.CompanionStatusPath(wowDir))
	if err != nil {
		t.Fatal(err)
	}
	content := string(data)
	if !strings.Contains(content, "online = true") ||
		!strings.Contains(content, "heartbeat =") ||
		!strings.Contains(content, "updated =") {
		t.Fatalf("heartbeat did not publish online/updated/heartbeat:\n%s", content)
	}

	s.SetOnline(false)
	data, err = os.ReadFile(wow.CompanionStatusPath(wowDir))
	if err != nil {
		t.Fatal(err)
	}
	content = string(data)
	if !strings.Contains(content, "online = false") || strings.Contains(content, "heartbeat") {
		t.Fatalf("offline status should be online=false without heartbeat:\n%s", content)
	}

	// A later heartbeat or publication must not overwrite the offline flag.
	s.Heartbeat()
	s.publishOnline()
	s.SetAddonLatest("0.5.4", "https://example.invalid")
	data, err = os.ReadFile(wow.CompanionStatusPath(wowDir))
	if err != nil {
		t.Fatal(err)
	}
	content = string(data)
	if !strings.Contains(content, "online = false") || strings.Contains(content, "heartbeat") {
		t.Fatalf("offline status was overwritten after SetOnline(false):\n%s", content)
	}
}

func TestIngestMetaFromCopiesSources(t *testing.T) {
	meta := ingestMetaFrom(export.Meta{
		ID:   2589,
		Name: "Linen Cloth",
		Sources: []export.Source{
			{Kind: "vendor", Name: "Mia", Zone: "Elwynn", Price: 1250},
			{Kind: "quest", Note: "reward"},
		},
	})
	if len(meta.Sources) != 2 {
		t.Fatalf("expected 2 sources, got %+v", meta.Sources)
	}
	if meta.Sources[0].Kind != "vendor" || meta.Sources[0].Name != "Mia" ||
		meta.Sources[0].Zone != "Elwynn" || meta.Sources[0].Price != 1250 ||
		meta.Sources[1].Kind != "quest" || meta.Sources[1].Note != "reward" ||
		meta.Sources[1].Price != 0 {
		t.Fatalf("unexpected sources: %+v", meta.Sources)
	}
}

func TestIngestMetaFromCopiesTraits(t *testing.T) {
	meta := ingestMetaFrom(export.Meta{
		ID:   2589,
		Name: "Linen Cloth",
		Traits: map[string]float64{
			"bag_slots":      16,
			"mana_restore":   600,
			"health_restore": 600,
			"duration_sec":   20,
		},
	})
	if len(meta.Traits) == 0 {
		t.Fatal("expected traits to be copied into api.IngestMeta")
	}
	payload, err := json.Marshal(meta)
	if err != nil {
		t.Fatal(err)
	}
	var decoded struct {
		Traits map[string]float64 `json:"traits"`
	}
	if err := json.Unmarshal(payload, &decoded); err != nil {
		t.Fatal(err)
	}
	if decoded.Traits["bag_slots"] != 16 || decoded.Traits["mana_restore"] != 600 ||
		decoded.Traits["health_restore"] != 600 || decoded.Traits["duration_sec"] != 20 {
		t.Fatalf("unexpected traits in ingest JSON: %s", payload)
	}

	empty := ingestMetaFrom(export.Meta{ID: 1, Name: "No Traits"})
	if len(empty.Traits) != 0 {
		t.Fatalf("expected no traits for empty map, got %s", empty.Traits)
	}
	emptyPayload, err := json.Marshal(empty)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(emptyPayload), `"traits"`) {
		t.Fatalf("expected traits to be omitted from ingest JSON: %s", emptyPayload)
	}
}

func TestHeartbeatAndShutdownWriteRingMarkers(t *testing.T) {
	wowDir := t.TempDir()
	if err := os.MkdirAll(filepath.Join(wowDir, "_forever_", "Interface", "AddOns"), 0o755); err != nil {
		t.Fatal(err)
	}
	s := &Service{
		cfg:    config.Config{WowDir: wowDir, RingSlots: 64},
		online: true,
		ringPayload: &addon.RingPayload{
			Market:    "eu:pve:horde",
			Generated: 1794947776,
			Base:      9,
			Seq:       9,
			Full:      true,
			Items:     []api.SnapshotItem{{Key: "i:1", Price: 10, Quantity: 1, Listings: 1, Scanned: 1794947776}},
		},
	}
	ringFiles := func() []string {
		files, err := filepath.Glob(filepath.Join(wow.AddonsDir(wowDir), "TradePost_Data_*", "Data.lua"))
		if err != nil {
			t.Fatal(err)
		}
		return files
	}
	readRing := func() string {
		var b strings.Builder
		for _, path := range ringFiles() {
			data, err := os.ReadFile(path)
			if err != nil {
				t.Fatal(err)
			}
			b.Write(data)
		}
		return b.String()
	}

	s.Heartbeat()
	content := readRing()
	if !strings.Contains(content, `online = true`) ||
		!strings.Contains(content, `heartbeat =`) ||
		!strings.Contains(content, `market = "eu:pve:horde"`) ||
		!strings.Contains(content, `seq = 9`) {
		t.Fatalf("heartbeat did not publish online ring marker:\n%s", content)
	}

	s.SetOnline(false)
	content = readRing()
	if strings.Contains(content, `online = true`) ||
		!strings.Contains(content, `online = false`) ||
		!strings.Contains(content, `heartbeat =`) {
		t.Fatalf("shutdown did not publish offline ring marker:\n%s", content)
	}

	// Later heartbeats must not overwrite the offline ring marker.
	s.Heartbeat()
	content = readRing()
	if strings.Contains(content, `online = true`) || !strings.Contains(content, `online = false`) {
		t.Fatalf("offline ring marker was overwritten:\n%s", content)
	}
}
