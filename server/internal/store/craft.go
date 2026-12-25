package store

import (
	"context"
	"database/sql"
	"fmt"
	"strings"
	"time"
)

// craftCosts prices the reagents of every craft source that carries reagent
// data on the requested market. Reagent names follow the display locale with
// English fallback; missing prices keep the reagent in the list but mark the
// cost incomplete.
func (p *Postgres) craftCosts(ctx context.Context, market string, sources []ItemSource, locale string) ([]CraftCost, error) {
	var ids []int64
	seen := map[int64]bool{}
	for _, source := range sources {
		if !strings.EqualFold(source.Kind, "craft") || len(source.Reagents) == 0 {
			continue
		}
		for _, reagent := range source.Reagents {
			if reagent.ItemID > 0 && !seen[reagent.ItemID] {
				seen[reagent.ItemID] = true
				ids = append(ids, reagent.ItemID)
			}
		}
	}
	if len(ids) == 0 {
		return nil, nil
	}

	type reagentInfo struct {
		name     string
		price    int64
		scanned  int64
		listings int
		samples  int
	}
	info := make(map[int64]reagentInfo, len(ids))
	rows, err := p.pool.Query(ctx,
		`SELECT r.item_id, `+displayNameSQL("i", locale)+`,
		        COALESCE(pl.price, 0),
		        COALESCE(extract(epoch FROM pl.scanned_at)::bigint, 0),
		        COALESCE(pl.listings, 0),
		        COALESCE(pl.samples, 0)
		 FROM unnest($1::bigint[]) AS r(item_id)
		 LEFT JOIN items i ON i.item_id = r.item_id
		 LEFT JOIN LATERAL (
		   SELECT price, scanned_at, listings, samples
		   FROM prices_latest pl
		   WHERE pl.market = $2
		     AND split_part(pl.item_key, ':', 2)::bigint = r.item_id
		   ORDER BY (CASE WHEN pl.item_key LIKE 'i:%' THEN 0 ELSE 1 END), pl.price ASC
		   LIMIT 1
		 ) pl ON true`,
		ids, market,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var id int64
		var name sql.NullString
		var entry reagentInfo
		if err := rows.Scan(&id, &name, &entry.price, &entry.scanned, &entry.listings, &entry.samples); err != nil {
			return nil, err
		}
		entry.name = strings.TrimSpace(name.String)
		info[id] = entry
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}

	now := time.Now()
	costs := []CraftCost{}
	for _, source := range sources {
		if !strings.EqualFold(source.Kind, "craft") || len(source.Reagents) == 0 {
			continue
		}
		cost := CraftCost{
			RecipeID:   source.SourceID,
			Profession: source.Name,
			RecipeName: source.Note,
			Reagents:   make([]CraftReagentCost, 0, len(source.Reagents)),
		}
		for _, reagent := range source.Reagents {
			entry := info[reagent.ItemID]
			row := CraftReagentCost{
				ItemID:   reagent.ItemID,
				Name:     entry.name,
				Quantity: reagent.Quantity,
			}
			if row.Name == "" {
				row.Name = fmt.Sprintf("Item #%d", reagent.ItemID)
			}
			if entry.price > 0 {
				row.PriceKnown = true
				row.UnitPrice = entry.price
				row.Total = entry.price * int64(reagent.Quantity)
				row.Scanned = entry.scanned
				row.Confidence = PriceConfidence(entry.scanned, entry.listings, entry.samples, now)
				cost.Total += row.Total
			} else {
				row.Confidence = "unknown"
				cost.Missing++
			}
			cost.Reagents = append(cost.Reagents, row)
		}
		cost.Complete = cost.Missing == 0
		costs = append(costs, cost)
	}
	if len(costs) == 0 {
		return nil, nil
	}
	return costs, nil
}
