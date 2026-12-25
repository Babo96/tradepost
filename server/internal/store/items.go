package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
)

func (p *Postgres) UpsertItems(ctx context.Context, items []ItemMeta) error {
	if len(items) == 0 {
		return nil
	}
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	batch := &pgx.Batch{}
	locBatch := &pgx.Batch{}
	locCount := 0
	for _, item := range items {
		locale := NormalizeItemLocale(item.Locale)
		if locale == "" {
			locale = LocaleEnglish
		}
		english := IsEnglishLocale(locale)
		stats := jsonParam(item.Stats)
		detailsRaw := item.Details
		if len(detailsRaw) == 0 || string(detailsRaw) == "null" {
			detailsRaw = nil
		}
		traitsRaw := item.Traits
		if !hasTraits(traitsRaw) {
			traitsRaw = nil
			if len(detailsRaw) > 0 {
				traitsRaw = DeriveTraits(detailsRaw)
			}
		}
		canonicalDetails := detailsRaw
		canonicalTraits := traitsRaw
		if !english {
			canonicalDetails = nil
			canonicalTraits = nil
		}
		var detailsText any
		if len(canonicalDetails) > 0 {
			detailsText = DeriveDetailsText(canonicalDetails)
		}
		canonicalName := ""
		if english {
			canonicalName = item.Name
		}
		namesJSON, err := json.Marshal(map[string]string{locale: item.Name})
		if err != nil {
			return err
		}
		batch.Queue(
			`INSERT INTO items (item_id, name, quality, class_id, subclass_id, icon,
			                    item_level, required_level, bind_type, inventory_type, equip_loc,
			                    armor, damage_min, damage_max, delay, vendor_price, max_stack,
			                    unique_item, set_id, stats, details, traits, details_text,
			                    details_version, details_updated, updated_at, names)
			 VALUES ($1, $2, $3, $4, $5, $6,
			         $7, $8, $9, $10, $11,
			         $12, $13, $14, $15, $16, $17,
			         $18, $19, $20::jsonb, $21::jsonb, $22::jsonb, $23,
			         CASE WHEN $21::jsonb IS NOT NULL THEN 1 ELSE 0 END,
			         CASE WHEN $21::jsonb IS NOT NULL THEN now() ELSE NULL END,
			         now(), $24::jsonb)
			 ON CONFLICT (item_id) DO UPDATE SET
			   name = CASE
			     WHEN EXCLUDED.names ?| ARRAY['enUS','enGB','en']
			       THEN EXCLUDED.name
			     ELSE items.name
			   END,
			   names = CASE
			     WHEN COALESCE(items.names, '{}'::jsonb) = '{}'::jsonb
			       THEN jsonb_build_object('enUS', items.name)
			     ELSE items.names
			   END || EXCLUDED.names,
			   quality = EXCLUDED.quality,
			   class_id = EXCLUDED.class_id,
			   subclass_id = EXCLUDED.subclass_id,
			   icon = EXCLUDED.icon,
			   item_level = COALESCE(EXCLUDED.item_level, items.item_level),
			   required_level = COALESCE(EXCLUDED.required_level, items.required_level),
			   bind_type = COALESCE(EXCLUDED.bind_type, items.bind_type),
			   inventory_type = COALESCE(EXCLUDED.inventory_type, items.inventory_type),
			   equip_loc = COALESCE(EXCLUDED.equip_loc, items.equip_loc),
			   armor = COALESCE(EXCLUDED.armor, items.armor),
			   damage_min = COALESCE(EXCLUDED.damage_min, items.damage_min),
			   damage_max = COALESCE(EXCLUDED.damage_max, items.damage_max),
			   delay = COALESCE(EXCLUDED.delay, items.delay),
			   vendor_price = COALESCE(EXCLUDED.vendor_price, items.vendor_price),
			   max_stack = COALESCE(EXCLUDED.max_stack, items.max_stack),
			   unique_item = COALESCE(EXCLUDED.unique_item, items.unique_item),
			   set_id = COALESCE(EXCLUDED.set_id, items.set_id),
			   stats = COALESCE(EXCLUDED.stats, items.stats),
			   details = COALESCE(EXCLUDED.details, items.details),
			   traits = COALESCE(EXCLUDED.traits, items.traits),
			   details_text = CASE WHEN EXCLUDED.details IS NOT NULL
			     THEN EXCLUDED.details_text ELSE items.details_text END,
			   details_version = items.details_version
			     + CASE WHEN EXCLUDED.details IS NOT NULL THEN 1 ELSE 0 END,
			   details_updated = CASE WHEN EXCLUDED.details IS NOT NULL THEN now() ELSE items.details_updated END,
			   updated_at = now()`,
			item.ID, canonicalName, item.Quality, item.ClassID, item.SubclassID, item.Icon,
			item.ItemLevel, item.RequiredLevel, item.BindType, item.InventoryType, item.EquipLoc,
			item.Armor, item.DamageMin, item.DamageMax, item.Delay, item.VendorPrice, item.MaxStack,
			item.UniqueItem, item.SetID, stats, jsonParam(canonicalDetails), jsonParam(canonicalTraits), detailsText,
			string(namesJSON),
		)
		if !english && len(detailsRaw) > 0 {
			locBatch.Queue(
				`INSERT INTO item_localizations
				   (item_id, locale, details, traits, details_text, details_version, details_updated)
				 VALUES ($1, $2, $3::jsonb, $4::jsonb, $5, 1, now())
				 ON CONFLICT (item_id, locale) DO UPDATE SET
				   details = EXCLUDED.details,
				   traits = COALESCE(EXCLUDED.traits, item_localizations.traits),
				   details_text = EXCLUDED.details_text,
				   details_version = item_localizations.details_version + 1,
				   details_updated = now()`,
				item.ID, locale, string(detailsRaw), jsonParam(traitsRaw), DeriveDetailsText(detailsRaw),
			)
			locCount++
		}
	}
	results := tx.SendBatch(ctx, batch)
	for range items {
		if _, err := results.Exec(); err != nil {
			results.Close()
			return err
		}
	}
	if err := results.Close(); err != nil {
		return err
	}
	if locCount > 0 {
		locResults := tx.SendBatch(ctx, locBatch)
		for i := 0; i < locCount; i++ {
			if _, err := locResults.Exec(); err != nil {
				locResults.Close()
				return err
			}
		}
		if err := locResults.Close(); err != nil {
			return err
		}
	}

	sourceCount := 0
	sourceBatch := &pgx.Batch{}
	nameCount := 0
	nameBatch := &pgx.Batch{}
	for _, item := range items {
		locale := NormalizeItemLocale(item.Locale)
		if locale == "" {
			locale = LocaleEnglish
		}
		for _, source := range item.Sources {
			var sourceID any
			if source.SourceID > 0 {
				sourceID = source.SourceID
			}
			var reagentsJSON any
			if len(source.Reagents) > 0 {
				raw, err := json.Marshal(source.Reagents)
				if err != nil {
					return err
				}
				reagentsJSON = string(raw)
			}
			sourceBatch.Queue(
				`INSERT INTO item_sources (item_id, kind, name, zone, note, price, source_id, reagents, updated_at)
				 VALUES ($1, $2, $3, $4, $5, $6, $7, $8::jsonb, now())
				 ON CONFLICT (item_id, kind, name, zone, note)
				 DO UPDATE SET
				   price = CASE WHEN EXCLUDED.price <> 0 THEN EXCLUDED.price ELSE item_sources.price END,
				   source_id = COALESCE(EXCLUDED.source_id, item_sources.source_id),
				   reagents = COALESCE(EXCLUDED.reagents, item_sources.reagents),
				   updated_at = now()`,
				item.ID, source.Kind, source.Name, source.Zone, source.Note, source.Price, sourceID, reagentsJSON,
			)
			sourceCount++
			if source.SourceID > 0 {
				if kind, name := sourceNameFor(source); kind != "" && name != "" {
					nameBatch.Queue(
						`INSERT INTO source_names (kind, source_id, locale, name, updated_at)
						 VALUES ($1, $2, $3, $4, now())
						 ON CONFLICT (kind, source_id, locale)
						 DO UPDATE SET name = EXCLUDED.name, updated_at = now()`,
						kind, source.SourceID, locale, name,
					)
					nameCount++
				}
			}
		}
	}
	if sourceCount > 0 {
		sourceResults := tx.SendBatch(ctx, sourceBatch)
		for i := 0; i < sourceCount; i++ {
			if _, err := sourceResults.Exec(); err != nil {
				sourceResults.Close()
				return err
			}
		}
		if err := sourceResults.Close(); err != nil {
			return err
		}
	}
	if nameCount > 0 {
		nameResults := tx.SendBatch(ctx, nameBatch)
		for i := 0; i < nameCount; i++ {
			if _, err := nameResults.Exec(); err != nil {
				nameResults.Close()
				return err
			}
		}
		if err := nameResults.Close(); err != nil {
			return err
		}
	}
	return tx.Commit(ctx)
}

func sourceNameFor(source ItemSource) (string, string) {
	kind := strings.ToLower(strings.TrimSpace(source.Kind))
	switch kind {
	case "loot":
		if strings.EqualFold(strings.TrimSpace(source.Note), "dungeon") {
			return "dungeon", strings.TrimSpace(source.Zone)
		}
		return "loot", strings.TrimSpace(source.Name)
	case "vendor":
		return "vendor", strings.TrimSpace(source.Name)
	case "quest":
		return "quest", strings.TrimSpace(source.Name)
	case "craft":
		return "craft", strings.TrimSpace(source.Note)
	default:
		return "", ""
	}
}

func jsonParam(raw json.RawMessage) any {
	if len(raw) == 0 || string(raw) == "null" {
		return nil
	}
	return string(raw)
}

func hasTraits(raw json.RawMessage) bool {
	trimmed := strings.TrimSpace(string(raw))
	return trimmed != "" && trimmed != "null" && trimmed != "{}"
}

func (p *Postgres) SearchItems(ctx context.Context, market string, q SearchQuery) (SearchPage, error) {
	if q.Page < 1 {
		q.Page = 1
	}
	if q.Limit < 1 {
		q.Limit = 50
	}
	if q.Limit > 200 {
		q.Limit = 200
	}

	where, args := searchWhere(market, q)
	cte := `WITH priced AS (
	          SELECT pl.item_key,
	                 COALESCE(NULLIF(split_part(pl.item_key, ':', 2), '')::bigint, 0) AS item_id,
	                 pl.price, pl.quantity, pl.listings, pl.samples,
	                 extract(epoch FROM pl.scanned_at)::bigint AS scanned
	          FROM prices_latest pl
	          WHERE pl.market = $1
	        ),
	        unpriced AS (
	          SELECT 'i:' || i2.item_id::text AS item_key,
	                 i2.item_id AS item_id,
	                 0::bigint AS price, 0::bigint AS quantity, 0::integer AS listings, 0::integer AS samples,
	                 0::bigint AS scanned
	          FROM items i2
	          WHERE EXISTS (SELECT 1 FROM item_sources s WHERE s.item_id = i2.item_id)
	            AND NOT EXISTS (
	              SELECT 1 FROM prices_latest pl2
	              WHERE pl2.market = $1
	                AND NULLIF(split_part(pl2.item_key, ':', 2), '')::bigint = i2.item_id
	            )
	        ),
	        candidates AS (
	          SELECT item_key, item_id, price, quantity, listings, samples, scanned, true AS on_auction FROM priced
	          UNION ALL
	          SELECT item_key, item_id, price, quantity, listings, samples, scanned, false AS on_auction FROM unpriced
	        ) `
	from := `FROM candidates p
	         LEFT JOIN items i
	           ON i.item_id = p.item_id
	         LEFT JOIN item_localizations il
	           ON il.item_id = p.item_id AND il.locale = $2`
	whereClause := ""
	if where != "" {
		whereClause = " WHERE " + where
	}

	var total int64
	if err := p.pool.QueryRow(ctx,
		cte+`SELECT count(*) `+from+whereClause, args...,
	).Scan(&total); err != nil {
		return SearchPage{}, err
	}

	order := searchOrder(q.Sort, q.Dir, q.Locale)
	offset := (q.Page - 1) * q.Limit
	args = append(args, q.Limit, offset)
	limitIdx := len(args) - 1
	offsetIdx := len(args)

	rows, err := p.pool.Query(ctx,
		fmt.Sprintf(
			cte+`SELECT p.item_key,
			        p.item_id,
			        %s,
			        COALESCE(i.quality, 1),
			        p.price, p.quantity, p.listings,
			        p.scanned, p.samples,
			        i.item_level, i.required_level, i.bind_type, i.inventory_type,
			        i.equip_loc, i.armor, i.damage_min, i.damage_max, i.delay,
			        i.vendor_price, i.max_stack, i.unique_item, i.set_id,
			        COALESCE(NULLIF(il.traits, '{}'::jsonb), i.traits),
			        (COALESCE(il.details, i.details) IS NOT NULL),
			        p.on_auction
			 %s%s ORDER BY %s LIMIT $%d OFFSET $%d`,
			displayNameSQL("i", q.Locale),
			from, whereClause, order, limitIdx, offsetIdx,
		),
		args...,
	)
	if err != nil {
		return SearchPage{}, err
	}
	defer rows.Close()

	now := time.Now()
	items := make([]SearchResult, 0, q.Limit)
	for rows.Next() {
		item, err := scanSearchResult(rows)
		if err != nil {
			return SearchPage{}, err
		}
		if item.OnAuction {
			item.Confidence = PriceConfidence(item.Scanned, int(item.Listings), item.Samples, now)
		} else {
			item.Confidence = "unknown"
		}
		items = append(items, item)
	}
	if err := rows.Err(); err != nil {
		return SearchPage{}, err
	}
	rows.Close()

	if len(items) > 0 {
		ids := make([]int64, 0, len(items))
		seen := make(map[int64]bool, len(items))
		for _, item := range items {
			if item.ItemID > 0 && !seen[item.ItemID] {
				seen[item.ItemID] = true
				ids = append(ids, item.ItemID)
			}
		}
		sources, err := p.itemSources(ctx, ids, q.Locale)
		if err != nil {
			return SearchPage{}, err
		}
		for i := range items {
			if src := sources[items[i].ItemID]; len(src) > 0 {
				items[i].Sources = src
			}
		}
	}
	return SearchPage{Items: items, Total: total}, nil
}

func sourceNamesKind(kind, note string) string {
	if strings.EqualFold(strings.TrimSpace(kind), "loot") &&
		strings.EqualFold(strings.TrimSpace(note), "dungeon") {
		return "dungeon"
	}
	return strings.ToLower(strings.TrimSpace(kind))
}

// applyLocalizedSourceName swaps a stored source label for its localized
// equivalent. Dungeon loot carries the instance name in Zone; crafts carry the
// recipe name in Note; other source kinds carry it in Name.
func applyLocalizedSourceName(source *ItemSource, localized string) {
	localized = strings.TrimSpace(localized)
	if localized == "" || source == nil {
		return
	}
	switch strings.ToLower(strings.TrimSpace(source.Kind)) {
	case "loot":
		if strings.EqualFold(strings.TrimSpace(source.Note), "dungeon") {
			source.Zone = localized
		} else {
			source.Name = localized
		}
	case "craft":
		source.Note = localized
	default:
		source.Name = localized
	}
}

func dedupeSources(list []ItemSource) []ItemSource {
	if len(list) < 2 {
		return list
	}
	type key struct{ kind, name, zone, note string }
	index := make(map[key]int, len(list))
	result := make([]ItemSource, 0, len(list))
	for _, source := range list {
		k := key{source.Kind, source.Name, source.Zone, source.Note}
		if i, ok := index[k]; ok {
			if source.Price != 0 {
				result[i].Price = source.Price
			}
			if source.SourceID > 0 {
				result[i].SourceID = source.SourceID
			}
			if len(result[i].Reagents) == 0 && len(source.Reagents) > 0 {
				result[i].Reagents = source.Reagents
			}
			continue
		}
		index[k] = len(result)
		result = append(result, source)
	}
	return result
}

func (p *Postgres) itemSources(ctx context.Context, ids []int64, locale string) (map[int64][]ItemSource, error) {
	result := map[int64][]ItemSource{}
	if len(ids) == 0 {
		return result, nil
	}
	displayLocale := NormalizeDisplayLocale(locale)
	if displayLocale == "" {
		displayLocale = LocaleEnglish
	}
	rows, err := p.pool.Query(ctx,
		`SELECT s.item_id, s.kind, s.name, s.zone, s.note, s.price, s.source_id, s.reagents,
		        COALESCE(
		          (SELECT sn.name FROM source_names sn
		           WHERE sn.kind = CASE WHEN lower(s.kind) = 'loot' AND lower(s.note) = 'dungeon'
		                                THEN 'dungeon' ELSE lower(s.kind) END
		             AND sn.source_id = s.source_id AND sn.locale = $2
		           LIMIT 1),
		          (SELECT sn.name FROM source_names sn
		           WHERE sn.kind = CASE WHEN lower(s.kind) = 'loot' AND lower(s.note) = 'dungeon'
		                                THEN 'dungeon' ELSE lower(s.kind) END
		             AND sn.source_id = s.source_id AND sn.locale IN ('enUS', 'enGB')
		           ORDER BY sn.updated_at DESC LIMIT 1),
		          (SELECT sn.name FROM source_names sn
		           WHERE sn.kind = CASE WHEN lower(s.kind) = 'loot' AND lower(s.note) = 'dungeon'
		                                THEN 'dungeon' ELSE lower(s.kind) END
		             AND sn.source_id = s.source_id
		           ORDER BY sn.updated_at DESC LIMIT 1)
		        ) AS localized_name
		 FROM item_sources s
		 WHERE s.item_id = ANY($1::bigint[])
		 ORDER BY s.item_id, s.kind, s.name, s.zone, s.note, s.source_id NULLS LAST`,
		ids, displayLocale,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var id int64
		var source ItemSource
		var sourceID sql.NullInt64
		var localizedName sql.NullString
		var reagentsRaw []byte
		if err := rows.Scan(&id, &source.Kind, &source.Name, &source.Zone, &source.Note, &source.Price, &sourceID, &reagentsRaw, &localizedName); err != nil {
			return nil, err
		}
		if sourceID.Valid {
			source.SourceID = sourceID.Int64
		}
		if len(reagentsRaw) > 0 {
			if err := json.Unmarshal(reagentsRaw, &source.Reagents); err != nil {
				return nil, err
			}
		}
		if source.SourceID > 0 && localizedName.Valid {
			applyLocalizedSourceName(&source, localizedName.String)
		}
		result[id] = append(result[id], source)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	for id, list := range result {
		result[id] = dedupeSources(list)
	}
	return result, nil
}

func searchWhere(market string, q SearchQuery) (string, []any) {
	locale := NormalizeDisplayLocale(q.Locale)
	if locale == "" {
		locale = LocaleEnglish
	}
	args := []any{market, locale}
	clauses := []string{}
	next := func(value any) string {
		args = append(args, value)
		return fmt.Sprintf("$%d", len(args))
	}

	if query := strings.TrimSpace(q.Query); query != "" {
		placeholder := next(query)
		clauses = append(clauses, fmt.Sprintf(
			`(p.item_key = %s OR %s ILIKE '%%' || %s || '%%' OR %s OR p.item_id::text = %s)`,
			placeholder,
			englishItemNameSQL("i"), placeholder,
			localizedNameSearchSQL("i", placeholder),
			placeholder,
		))
	}
	if len(q.Qualities) > 0 {
		ors := make([]string, 0, len(q.Qualities))
		for _, quality := range q.Qualities {
			ors = append(ors, "i.quality = "+next(quality))
		}
		clauses = append(clauses, "("+strings.Join(ors, " OR ")+")")
	}
	if q.ClassID != nil {
		clauses = append(clauses, "i.class_id = "+next(*q.ClassID))
	}
	if q.SubclassID != nil {
		clauses = append(clauses, "i.subclass_id = "+next(*q.SubclassID))
	}
	if q.InventoryType != nil {
		clauses = append(clauses, "i.inventory_type = "+next(*q.InventoryType))
	}
	if q.MinIlvl != nil {
		clauses = append(clauses, "i.item_level >= "+next(*q.MinIlvl))
	}
	if q.MaxIlvl != nil {
		clauses = append(clauses, "i.item_level <= "+next(*q.MaxIlvl))
	}
	if q.MinReqLevel != nil {
		clauses = append(clauses, "i.required_level >= "+next(*q.MinReqLevel))
	}
	if q.MaxReqLevel != nil {
		clauses = append(clauses, "i.required_level <= "+next(*q.MaxReqLevel))
	}
	if q.MinPrice != nil {
		clauses = append(clauses, "p.on_auction AND p.price >= "+next(*q.MinPrice))
	}
	if q.MaxPrice != nil {
		clauses = append(clauses, "p.on_auction AND p.price <= "+next(*q.MaxPrice))
	}
	if q.InStock {
		clauses = append(clauses, "p.on_auction AND p.quantity > 0")
	}
	if q.OnAuction != nil {
		if *q.OnAuction {
			clauses = append(clauses, "p.on_auction")
		} else {
			clauses = append(clauses, "NOT p.on_auction")
		}
	}
	for _, filter := range q.Stats {
		key := next(filter.Key)
		clauses = append(clauses, "i.stats ? "+key)
		clauses = append(clauses, "jsonb_typeof(i.stats->"+key+") = 'number'")
		if filter.Min != nil {
			clauses = append(clauses, "(i.stats->>"+key+")::numeric >= "+next(*filter.Min))
		}
		if filter.Max != nil {
			clauses = append(clauses, "(i.stats->>"+key+")::numeric <= "+next(*filter.Max))
		}
	}
	if q.HasStats {
		clauses = append(clauses, "jsonb_typeof(i.stats) = 'object'")
		clauses = append(clauses, "i.stats <> '{}'::jsonb")
	}
	traitsExpr := "COALESCE(NULLIF(il.traits, '{}'::jsonb), i.traits)"
	for _, filter := range q.Traits {
		key := next(filter.Key)
		clauses = append(clauses, "("+traitsExpr+") ? "+key)
		clauses = append(clauses, "jsonb_typeof(("+traitsExpr+")->"+key+") = 'number'")
		if filter.Min != nil {
			clauses = append(clauses, "(("+traitsExpr+")->>"+key+")::numeric >= "+next(*filter.Min))
		}
		if filter.Max != nil {
			clauses = append(clauses, "(("+traitsExpr+")->>"+key+")::numeric <= "+next(*filter.Max))
		}
	}
	if text := strings.TrimSpace(q.Text); text != "" {
		clauses = append(clauses, "COALESCE(NULLIF(il.details_text, ''), i.details_text) ILIKE '%' || "+next(text)+" || '%'")
	}
	if q.DungeonID != nil {
		clauses = append(clauses, "EXISTS (SELECT 1 FROM item_sources s WHERE s.item_id = p.item_id AND s.kind = 'loot' AND lower(s.note) = 'dungeon' AND s.source_id = "+next(*q.DungeonID)+")")
	}
	if dungeon := strings.TrimSpace(q.Dungeon); dungeon != "" {
		placeholder := next(dungeon)
		clauses = append(clauses, "EXISTS (SELECT 1 FROM item_sources s WHERE s.item_id = p.item_id AND s.kind = 'loot' AND lower(s.note) = 'dungeon' AND lower(btrim(s.zone)) = lower(btrim("+placeholder+")))")
	}
	return strings.Join(clauses, " AND "), args
}

func searchOrder(sortKey, dir, locale string) string {
	desc := sortDescending(sortKey, dir)
	order := "ASC"
	if desc {
		order = "DESC"
	}
	nameExpr := displayNameSQL("i", locale)
	switch sortKey {
	case "name":
		return nameExpr + " " + order + " NULLS LAST, p.item_key ASC"
	case "ilvl":
		return "i.item_level " + order + " NULLS LAST, p.item_key ASC"
	case "quality":
		return "i.quality " + order + " NULLS LAST, p.item_key ASC"
	case "scanned":
		return "p.on_auction DESC, p.scanned " + order + ", p.item_key ASC"
	default:
		return "p.on_auction DESC, p.price " + order + ", " + nameExpr + " ASC, p.item_key ASC"
	}
}

func sortDescending(sortKey, dir string) bool {
	switch dir {
	case "asc":
		return false
	case "desc":
		return true
	}
	switch sortKey {
	case "ilvl", "quality", "scanned":
		return true
	default:
		return false
	}
}

type rowScanner interface {
	Scan(dest ...any) error
}

func scanSearchResult(row rowScanner) (SearchResult, error) {
	var item SearchResult
	var itemLevel, requiredLevel, bindType, inventoryType sql.NullInt64
	var equipLoc sql.NullString
	var armor, damageMin, damageMax, delay, maxStack, setID sql.NullInt64
	var vendorPrice sql.NullInt64
	var uniqueItem sql.NullBool
	var traits []byte
	if err := row.Scan(
		&item.Key, &item.ItemID, &item.Name, &item.Quality,
		&item.Price, &item.Quantity, &item.Listings, &item.Scanned, &item.Samples,
		&itemLevel, &requiredLevel, &bindType, &inventoryType,
		&equipLoc, &armor, &damageMin, &damageMax, &delay,
		&vendorPrice, &maxStack, &uniqueItem, &setID, &traits,
		&item.HasDetails, &item.OnAuction,
	); err != nil {
		return SearchResult{}, err
	}
	if len(traits) > 0 {
		item.Traits = json.RawMessage(traits)
	}
	item.ItemLevel = nullInt(itemLevel)
	item.RequiredLevel = nullInt(requiredLevel)
	item.BindType = nullInt(bindType)
	item.InventoryType = nullInt(inventoryType)
	if equipLoc.Valid {
		item.EquipLoc = equipLoc.String
	}
	item.Armor = nullInt(armor)
	item.DamageMin = nullInt(damageMin)
	item.DamageMax = nullInt(damageMax)
	item.Delay = nullInt(delay)
	if vendorPrice.Valid {
		value := vendorPrice.Int64
		item.VendorPrice = &value
	}
	item.MaxStack = nullInt(maxStack)
	if uniqueItem.Valid {
		value := uniqueItem.Bool
		item.UniqueItem = &value
	}
	item.SetID = nullInt(setID)
	return item, nil
}

func nullInt(value sql.NullInt64) *int {
	if !value.Valid {
		return nil
	}
	result := int(value.Int64)
	return &result
}

func (p *Postgres) MissingItemDetails(ctx context.Context, market string, force bool, limit int) ([]int64, error) {
	if limit < 1 {
		limit = 500
	}
	if limit > 2000 {
		limit = 2000
	}
	query := `SELECT DISTINCT split_part(p.item_key, ':', 2)::bigint AS item_id
	          FROM prices_latest p
	          LEFT JOIN items i
	            ON i.item_id = NULLIF(split_part(p.item_key, ':', 2), '')::bigint
	          WHERE p.market = $1 AND split_part(p.item_key, ':', 2) ~ '^[0-9]+$'`
	if !force {
		query += ` AND (i.details IS NULL
		              OR i.details->'lines'->0->>'type' = '41'
		              OR i.details->'lines'->0->>'left' = 'Retrieving item information')`
	}
	query += ` ORDER BY item_id LIMIT $2`

	rows, err := p.pool.Query(ctx, query, market, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	result := []int64{}
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		result = append(result, id)
	}
	return result, rows.Err()
}

func (p *Postgres) ItemDetail(ctx context.Context, market, key, locale string) (ItemDetail, error) {
	var detail ItemDetail
	var itemLevel, requiredLevel, bindType, inventoryType sql.NullInt64
	var equipLoc sql.NullString
	var armor, damageMin, damageMax, delay, maxStack, setID sql.NullInt64
	var vendorPrice sql.NullInt64
	var uniqueItem sql.NullBool
	var stats, details, traits []byte
	var detailsUpdated sql.NullTime
	displayLocale := NormalizeDisplayLocale(locale)
	if displayLocale == "" {
		displayLocale = LocaleEnglish
	}

	err := p.pool.QueryRow(ctx,
		`SELECT i.item_id, `+displayNameSQL("i", locale)+`, i.quality, i.class_id, i.subclass_id, i.icon,
		        i.item_level, i.required_level, i.bind_type, i.inventory_type, i.equip_loc,
		        i.armor, i.damage_min, i.damage_max, i.delay, i.vendor_price, i.max_stack,
		        i.unique_item, i.set_id, i.stats,
		        COALESCE(il.details, i.details),
		        COALESCE(NULLIF(il.traits, '{}'::jsonb), i.traits),
		        COALESCE(il.details_version, i.details_version),
		        COALESCE(il.details_updated, i.details_updated)
		 FROM items i
		 LEFT JOIN item_localizations il
		   ON il.item_id = i.item_id AND il.locale = $2
		 WHERE i.item_id = $1`,
		ItemID(key), displayLocale,
	).Scan(
		&detail.ID, &detail.Name, &detail.Quality, &detail.ClassID, &detail.SubclassID, &detail.Icon,
		&itemLevel, &requiredLevel, &bindType, &inventoryType, &equipLoc,
		&armor, &damageMin, &damageMax, &delay, &vendorPrice, &maxStack,
		&uniqueItem, &setID, &stats, &details, &traits, &detail.DetailsVersion, &detailsUpdated,
	)
	if err == pgx.ErrNoRows {
		return ItemDetail{}, ErrNotFound
	}
	if err != nil {
		return ItemDetail{}, err
	}
	detail.ItemLevel = nullInt(itemLevel)
	detail.RequiredLevel = nullInt(requiredLevel)
	detail.BindType = nullInt(bindType)
	detail.InventoryType = nullInt(inventoryType)
	if equipLoc.Valid {
		detail.EquipLoc = &equipLoc.String
	}
	detail.Armor = nullInt(armor)
	detail.DamageMin = nullInt(damageMin)
	detail.DamageMax = nullInt(damageMax)
	detail.Delay = nullInt(delay)
	if vendorPrice.Valid {
		value := vendorPrice.Int64
		detail.VendorPrice = &value
	}
	detail.MaxStack = nullInt(maxStack)
	if uniqueItem.Valid {
		value := uniqueItem.Bool
		detail.UniqueItem = &value
	}
	detail.SetID = nullInt(setID)
	detail.Stats = json.RawMessage(stats)
	detail.Details = json.RawMessage(details)
	if len(traits) > 0 {
		detail.Traits = json.RawMessage(traits)
	}
	if detailsUpdated.Valid {
		detail.DetailsUpdated = detailsUpdated.Time.Unix()
	}

	sources, err := p.itemSources(ctx, []int64{detail.ID}, displayLocale)
	if err != nil {
		return ItemDetail{}, err
	}
	detail.Sources = sources[detail.ID]
	craftCosts, err := p.craftCosts(ctx, market, detail.Sources, displayLocale)
	if err != nil {
		return ItemDetail{}, err
	}
	detail.CraftCosts = craftCosts

	err = p.pool.QueryRow(ctx,
		`SELECT price, quantity, listings, samples, extract(epoch FROM scanned_at)::bigint
		 FROM prices_latest WHERE market = $1 AND item_key = $2`,
		market, key,
	).Scan(&detail.Price, &detail.Quantity, &detail.Listings, &detail.Samples, &detail.Scanned)
	if err == nil {
		detail.OnAuction = true
		detail.Confidence = PriceConfidence(detail.Scanned, int(detail.Listings), detail.Samples, time.Now())
	} else if err != pgx.ErrNoRows {
		return ItemDetail{}, err
	} else {
		detail.Confidence = "unknown"
	}
	return detail, nil
}

func (p *Postgres) ItemHistory(ctx context.Context, market, key string, limit int, locale string) (History, error) {
	return p.HistoryPoints(ctx, market, key, "hour", time.Unix(0, 0), limit, locale)
}

func (p *Postgres) HistoryPoints(ctx context.Context, market, key, resolution string, since time.Time, limit int, locale string) (History, error) {
	history := History{Market: market, Key: key, Resolution: resolution, Points: []HistoryPoint{}}
	if since.IsZero() {
		since = time.Unix(0, 0)
	}
	if limit < 1 {
		limit = 1000
	}

	itemID := ItemID(key)
	if itemID > 0 {
		_ = p.pool.QueryRow(ctx,
			`SELECT `+displayNameSQL("i", locale)+` FROM items i WHERE item_id = $1`,
			itemID,
		).Scan(&history.Name)
	}

	var query string
	switch resolution {
	case "1m":
		query = `SELECT extract(epoch FROM bucket)::bigint, min_price, max_price, quantity, 0, samples
		         FROM prices_1m
		         WHERE market = $1 AND item_key = $2 AND bucket >= $3
		         ORDER BY bucket DESC
		         LIMIT $4`
	case "15m":
		query = `SELECT extract(epoch FROM bucket)::bigint, min_price, max_price, quantity, 0, samples
		         FROM prices_15m
		         WHERE market = $1 AND item_key = $2 AND bucket >= $3
		         ORDER BY bucket DESC
		         LIMIT $4`
	default:
		query = `SELECT extract(epoch FROM bucket)::bigint, min_price, max_price, quantity, 0, samples
		         FROM prices_hourly
		         WHERE market = $1 AND item_key = $2 AND bucket >= $3
		         ORDER BY bucket DESC
		         LIMIT $4`
	}

	rows, err := p.pool.Query(ctx, query, market, key, since, limit)
	if err != nil {
		return History{}, err
	}
	defer rows.Close()

	for rows.Next() {
		var point HistoryPoint
		if err := rows.Scan(&point.Bucket, &point.Min, &point.Max, &point.Quantity, &point.Listings, &point.Samples); err != nil {
			return History{}, err
		}
		history.Points = append(history.Points, point)
	}
	if err := rows.Err(); err != nil {
		return History{}, err
	}
	for i, j := 0, len(history.Points)-1; i < j; i, j = i+1, j-1 {
		history.Points[i], history.Points[j] = history.Points[j], history.Points[i]
	}
	return history, nil
}

func (p *Postgres) CleanupHistory(ctx context.Context) error {
	if _, err := p.pool.Exec(ctx,
		`DELETE FROM prices_1m WHERE bucket < now() - interval '12 hours'`,
	); err != nil {
		return err
	}
	_, err := p.pool.Exec(ctx,
		`DELETE FROM prices_15m WHERE bucket < now() - interval '7 days'`,
	)
	return err
}

func (p *Postgres) ItemMarkets(ctx context.Context, key string) ([]MarketPrice, error) {
	rows, err := p.pool.Query(ctx,
		`SELECT market, price, quantity, listings, extract(epoch FROM scanned_at)::bigint
		 FROM prices_latest
		 WHERE item_key = $1
		 ORDER BY price ASC`,
		key,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	result := []MarketPrice{}
	for rows.Next() {
		var price MarketPrice
		if err := rows.Scan(&price.Market, &price.Price, &price.Quantity, &price.Listings, &price.Scanned); err != nil {
			return nil, err
		}
		result = append(result, price)
	}
	return result, rows.Err()
}

// MissingLocalizedIDs returns item IDs that do not yet have a name in the
// requested locale (or have no detail metadata yet). English legacy rows with
// a base name and no locale map are considered English.
func (p *Postgres) MissingLocalizedIDs(ctx context.Context, locale string, limit int) ([]int64, error) {
	if limit < 1 {
		limit = 20000
	}
	if limit > 50000 {
		limit = 50000
	}
	rows, err := p.pool.Query(ctx,
		`SELECT i.item_id
		 FROM items i
		 LEFT JOIN item_localizations il
		   ON il.item_id = i.item_id AND il.locale = $1
		 WHERE (
		   (NOT (COALESCE(i.names, '{}'::jsonb) ? $1)
		     AND NOT ($3 AND COALESCE(i.names, '{}'::jsonb) = '{}'::jsonb AND i.name <> ''))
		   OR (CASE WHEN $3 THEN i.details IS NULL ELSE il.details IS NULL END)
		 )
		 ORDER BY i.item_id
		 LIMIT $2`,
		locale, limit, IsEnglishLocale(locale),
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	result := []int64{}
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		result = append(result, id)
	}
	return result, rows.Err()
}
