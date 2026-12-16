package store

import (
	"context"
	"encoding/json"
	"math"
	"regexp"
	"strconv"
	"strings"
)

var (
	bagSlotEN  = regexp.MustCompile(`(?i)(\d+)\s*slots?\b`)
	bagSlotDE  = regexp.MustCompile(`(?i)(\d+)[\s-]*(?:Platz|Plätze)\b`)
	restoreRE  = regexp.MustCompile(`(?i)(\d[\d,]*)(\s*%?\s*)(mana|health|gesundheit)\b`)
	durationEN = regexp.MustCompile(`(?i)\bover\s+(\d+(?:\.\d+)?)\s*sec`)
	durationDE = regexp.MustCompile(`(?i)(?:^|\s)über\s+(\d+(?:\.\d+)?)\s*Sek`)
)

type detailLines struct {
	Lines []struct {
		Type  int    `json:"type"`
		Left  string `json:"left"`
		Right string `json:"right"`
	} `json:"lines"`
}

func parseDetailLines(raw json.RawMessage) detailLines {
	var details detailLines
	if len(raw) > 0 {
		_ = json.Unmarshal(raw, &details)
	}
	return details
}

// DeriveDetailsText flattens the tooltip lines (left and right columns) into
// one searchable string.
func DeriveDetailsText(raw json.RawMessage) string {
	details := parseDetailLines(raw)
	parts := make([]string, 0, len(details.Lines)*2)
	for _, line := range details.Lines {
		if left := strings.TrimSpace(line.Left); left != "" {
			parts = append(parts, left)
		}
		if right := strings.TrimSpace(line.Right); right != "" {
			parts = append(parts, right)
		}
	}
	return strings.Join(parts, " ")
}

// DeriveTraits extracts non-equipment metadata (bag slots, restore amounts and
// restore duration) from English or German tooltip lines. It returns nil when
// no trait is found.
func DeriveTraits(raw json.RawMessage) json.RawMessage {
	if len(raw) == 0 {
		return nil
	}
	details := parseDetailLines(raw)
	if len(details.Lines) == 0 {
		return nil
	}
	traits := map[string]any{}

	for _, line := range details.Lines {
		text := strings.TrimSpace(line.Left + " " + line.Right)
		if text == "" {
			continue
		}
		for _, re := range []*regexp.Regexp{bagSlotEN, bagSlotDE} {
			if match := re.FindStringSubmatch(text); len(match) >= 2 {
				if value, err := strconv.ParseFloat(match[1], 64); err == nil {
					setTraitNumber(traits, "bag_slots", value)
				}
			}
		}
		for _, match := range restoreRE.FindAllStringSubmatch(text, -1) {
			if len(match) < 4 || strings.Contains(match[2], "%") {
				continue
			}
			number := strings.ReplaceAll(match[1], ",", "")
			value, err := strconv.ParseFloat(number, 64)
			if err != nil || value < 0 || math.IsNaN(value) || math.IsInf(value, 0) {
				continue
			}
			switch strings.ToLower(match[3]) {
			case "mana":
				setTraitNumber(traits, "mana_restore", value)
			case "health", "gesundheit":
				setTraitNumber(traits, "health_restore", value)
			}
		}
	}

	_, hasMana := traits["mana_restore"]
	_, hasHealth := traits["health_restore"]
	if hasMana || hasHealth {
		for _, line := range details.Lines {
			text := strings.TrimSpace(line.Left + " " + line.Right)
			if text == "" {
				continue
			}
			for _, re := range []*regexp.Regexp{durationEN, durationDE} {
				if match := re.FindStringSubmatch(text); len(match) >= 2 {
					if value, err := strconv.ParseFloat(match[1], 64); err == nil {
						setTraitNumber(traits, "duration_sec", value)
					}
				}
			}
		}
	}

	if len(traits) == 0 {
		return nil
	}
	encoded, err := json.Marshal(traits)
	if err != nil {
		return nil
	}
	return encoded
}

func setTraitNumber(traits map[string]any, key string, value float64) {
	existing, ok := traits[key].(float64)
	if ok && existing >= value {
		return
	}
	if value == math.Trunc(value) && value >= math.MinInt64 && value <= math.MaxInt64 {
		traits[key] = int64(value)
		return
	}
	traits[key] = value
}

// backfillTraits derives traits for rows that do not have them yet. It is
// idempotent and safe to run on every startup.
func (p *Postgres) backfillTraits(ctx context.Context) error {
	rows, err := p.pool.Query(ctx,
		`SELECT item_id, details FROM items WHERE traits IS NULL AND details IS NOT NULL`,
	)
	if err != nil {
		return err
	}
	ids := []int64{}
	values := []json.RawMessage{}
	for rows.Next() {
		var id int64
		var details []byte
		if err := rows.Scan(&id, &details); err != nil {
			rows.Close()
			return err
		}
		derived := DeriveTraits(json.RawMessage(details))
		if len(derived) == 0 {
			continue
		}
		ids = append(ids, id)
		values = append(values, derived)
	}
	if err := rows.Err(); err != nil {
		rows.Close()
		return err
	}
	rows.Close()
	if len(ids) == 0 {
		return nil
	}

	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	for i := range ids {
		if _, err := tx.Exec(ctx,
			`UPDATE items SET traits = $2::jsonb WHERE item_id = $1 AND traits IS NULL`,
			ids[i], string(values[i]),
		); err != nil {
			return err
		}
	}
	return tx.Commit(ctx)
}
