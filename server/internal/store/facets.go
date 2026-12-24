package store

import "context"

// ClassFacet lists the subclasses that currently have at least one displayable
// item in a market.
type ClassFacet struct {
	ClassID    int   `json:"class_id"`
	Subclasses []int `json:"subclasses"`
}

// Facets describes the class/subclass picker options for one market.
type Facets struct {
	Market   string       `json:"market"`
	Classes  []ClassFacet `json:"classes"`
	Dungeons []string     `json:"dungeons"`
}

// Facets returns the classes and subclasses that have at least one item in the
// market (priced items from prices_latest plus metadata-only sourced items).
func (p *Postgres) Facets(ctx context.Context, market string) (Facets, error) {
	rows, err := p.pool.Query(ctx,
		`WITH priced AS (
		   SELECT DISTINCT COALESCE(NULLIF(split_part(pl.item_key, ':', 2), '')::bigint, 0) AS item_id
		   FROM prices_latest pl
		   WHERE pl.market = $1
		 ),
		 sourced AS (
		   SELECT i2.item_id
		   FROM items i2
		   WHERE EXISTS (SELECT 1 FROM item_sources s WHERE s.item_id = i2.item_id)
		     AND NOT EXISTS (
		       SELECT 1 FROM prices_latest pl2
		       WHERE pl2.market = $1
		         AND NULLIF(split_part(pl2.item_key, ':', 2), '')::bigint = i2.item_id
		     )
		 ),
		 candidates AS (
		   SELECT item_id FROM priced
		   UNION
		   SELECT item_id FROM sourced
		 )
		 SELECT i.class_id, i.subclass_id
		 FROM candidates c
		 JOIN items i ON i.item_id = c.item_id
		 WHERE i.class_id >= 0 AND i.subclass_id >= 0
		 GROUP BY i.class_id, i.subclass_id
		 ORDER BY i.class_id, i.subclass_id`,
		market,
	)
	if err != nil {
		return Facets{}, err
	}
	defer rows.Close()

	result := Facets{Market: market, Classes: []ClassFacet{}, Dungeons: []string{}}
	index := map[int]int{}
	for rows.Next() {
		var classID, subclassID int
		if err := rows.Scan(&classID, &subclassID); err != nil {
			return Facets{}, err
		}
		i, ok := index[classID]
		if !ok {
			i = len(result.Classes)
			index[classID] = i
			result.Classes = append(result.Classes, ClassFacet{ClassID: classID, Subclasses: []int{}})
		}
		result.Classes[i].Subclasses = append(result.Classes[i].Subclasses, subclassID)
	}
	if err := rows.Err(); err != nil {
		return Facets{}, err
	}
	rows.Close()

	dungeonRows, err := p.pool.Query(ctx,
		`WITH priced AS (
		   SELECT DISTINCT COALESCE(NULLIF(split_part(pl.item_key, ':', 2), '')::bigint, 0) AS item_id
		   FROM prices_latest pl
		   WHERE pl.market = $1
		 ),
		 sourced AS (
		   SELECT i2.item_id
		   FROM items i2
		   WHERE EXISTS (SELECT 1 FROM item_sources s WHERE s.item_id = i2.item_id)
		     AND NOT EXISTS (
		       SELECT 1 FROM prices_latest pl2
		       WHERE pl2.market = $1
		         AND NULLIF(split_part(pl2.item_key, ':', 2), '')::bigint = i2.item_id
		     )
		 ),
		 candidates AS (
		   SELECT item_id FROM priced
		   UNION
		   SELECT item_id FROM sourced
		 )
		 SELECT DISTINCT s.zone
		 FROM candidates c
		 JOIN item_sources s ON s.item_id = c.item_id
		 WHERE s.kind = 'loot' AND lower(s.note) = 'dungeon' AND btrim(s.zone) <> ''
		 ORDER BY s.zone`,
		market,
	)
	if err != nil {
		return Facets{}, err
	}
	defer dungeonRows.Close()
	for dungeonRows.Next() {
		var zone string
		if err := dungeonRows.Scan(&zone); err != nil {
			return Facets{}, err
		}
		result.Dungeons = append(result.Dungeons, zone)
	}
	if err := dungeonRows.Err(); err != nil {
		return Facets{}, err
	}
	return result, nil
}
