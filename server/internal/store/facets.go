package store

import (
	"context"
	"sort"
	"strings"
)

// ClassFacet lists the subclasses that currently have at least one displayable
// item in a market.
type ClassFacet struct {
	ClassID    int   `json:"class_id"`
	Subclasses []int `json:"subclasses"`
}

// DungeonFacet is one dungeon/raid instance with canonical loot sources.
// ID 0 represents legacy sources captured before canonical instance IDs.
type DungeonFacet struct {
	ID   int64  `json:"id"`
	Name string `json:"name"`
}

// Facets describes the class/subclass, dungeon/raid and source picker options
// for one market.
type Facets struct {
	Market   string         `json:"market"`
	Classes  []ClassFacet   `json:"classes"`
	Dungeons []DungeonFacet `json:"dungeons"`
}

const facetCandidateCTE = `WITH priced AS (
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
	 ) `

// Facets returns the classes/subclasses with at least one item in the market
// (priced items from prices_latest plus metadata-only sourced items) and the
// dungeon/raid zones observed in marked dungeon loot for that market.
func (p *Postgres) Facets(ctx context.Context, market, locale string) (Facets, error) {
	rows, err := p.pool.Query(ctx,
		facetCandidateCTE+`SELECT i.class_id, i.subclass_id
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
	result := Facets{Market: market, Classes: []ClassFacet{}, Dungeons: []DungeonFacet{}}
	index := map[int]int{}
	for rows.Next() {
		var classID, subclassID int
		if err := rows.Scan(&classID, &subclassID); err != nil {
			rows.Close()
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
		rows.Close()
		return Facets{}, err
	}
	rows.Close()

	displayLocale := NormalizeDisplayLocale(locale)
	if displayLocale == "" {
		displayLocale = LocaleEnglish
	}
	dungeonRows, err := p.pool.Query(ctx,
		facetCandidateCTE+`SELECT s.source_id,
		        COALESCE(
		          (SELECT sn.name FROM source_names sn
		           WHERE sn.kind = 'dungeon' AND sn.source_id = s.source_id AND sn.locale = $2
		           LIMIT 1),
		          (SELECT sn.name FROM source_names sn
		           WHERE sn.kind = 'dungeon' AND sn.source_id = s.source_id
		             AND sn.locale IN ('enUS', 'enGB')
		           ORDER BY sn.updated_at DESC LIMIT 1),
		          (SELECT sn.name FROM source_names sn
		           WHERE sn.kind = 'dungeon' AND sn.source_id = s.source_id
		           ORDER BY sn.updated_at DESC LIMIT 1),
		          max(s.zone)
		        ) AS name
		 FROM candidates c
		 JOIN item_sources s ON s.item_id = c.item_id
		 WHERE s.kind = 'loot' AND lower(s.note) = 'dungeon'
		   AND s.source_id IS NOT NULL AND btrim(s.zone) <> ''
		 GROUP BY s.source_id
		 ORDER BY name`,
		market, displayLocale,
	)
	if err != nil {
		return Facets{}, err
	}
	for dungeonRows.Next() {
		var facet DungeonFacet
		if err := dungeonRows.Scan(&facet.ID, &facet.Name); err != nil {
			dungeonRows.Close()
			return Facets{}, err
		}
		facet.Name = strings.TrimSpace(facet.Name)
		if facet.Name != "" {
			result.Dungeons = append(result.Dungeons, facet)
		}
	}
	if err := dungeonRows.Err(); err != nil {
		dungeonRows.Close()
		return Facets{}, err
	}
	dungeonRows.Close()

	legacyRows, err := p.pool.Query(ctx,
		facetCandidateCTE+`SELECT DISTINCT btrim(s.zone) AS name
		 FROM candidates c
		 JOIN item_sources s ON s.item_id = c.item_id
		 WHERE s.kind = 'loot' AND lower(s.note) = 'dungeon'
		   AND s.source_id IS NULL AND btrim(s.zone) <> ''
		 ORDER BY name`,
		market,
	)
	if err != nil {
		return Facets{}, err
	}
	for legacyRows.Next() {
		var name string
		if err := legacyRows.Scan(&name); err != nil {
			legacyRows.Close()
			return Facets{}, err
		}
		name = strings.TrimSpace(name)
		if name != "" {
			result.Dungeons = append(result.Dungeons, DungeonFacet{ID: 0, Name: name})
		}
	}
	if err := legacyRows.Err(); err != nil {
		legacyRows.Close()
		return Facets{}, err
	}
	legacyRows.Close()
	sort.Slice(result.Dungeons, func(i, j int) bool {
		ni, nj := strings.ToLower(result.Dungeons[i].Name), strings.ToLower(result.Dungeons[j].Name)
		if ni == nj {
			return result.Dungeons[i].ID < result.Dungeons[j].ID
		}
		return ni < nj
	})
	return result, nil
}
