package store

import (
	"testing"
	"time"
)

func TestPriceConfidence(t *testing.T) {
	now := time.Unix(1_800_000_000, 0)
	cases := []struct {
		name     string
		scanned  int64
		listings int
		samples  int
		want     string
	}{
		{"no price", 0, 0, 0, "unknown"},
		{"fresh sparse", now.Unix(), 0, 0, "low"},
		{"fresh single listing", now.Unix(), 1, 1, "medium"},
		{"fresh many listings", now.Unix(), 3, 1, "high"},
		{"fresh many samples", now.Unix(), 1, 3, "high"},
		{"old low", now.Add(-25 * time.Hour).Unix(), 5, 4, "low"},
		{"stale", now.Add(-8 * 24 * time.Hour).Unix(), 10, 10, "stale"},
		{"future clock skew", now.Add(time.Hour).Unix(), 3, 1, "high"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := PriceConfidence(tc.scanned, tc.listings, tc.samples, now); got != tc.want {
				t.Fatalf("PriceConfidence = %q, want %q", got, tc.want)
			}
		})
	}
}
