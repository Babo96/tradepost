package store

import "time"

// PriceConfidence classifies how trustworthy the latest price snapshot is.
// It combines age, listing count and the number of accepted scan updates.
func PriceConfidence(scannedAt int64, listings, samples int, now time.Time) string {
	if scannedAt <= 0 {
		return "unknown"
	}
	age := now.Unix() - scannedAt
	if age < 0 {
		age = 0
	}
	if age > 7*24*3600 {
		return "stale"
	}
	if age > 24*3600 {
		return "low"
	}
	if listings >= 3 || samples >= 3 {
		return "high"
	}
	if listings >= 1 || samples >= 1 {
		return "medium"
	}
	return "low"
}
