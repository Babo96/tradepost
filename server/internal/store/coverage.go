package store

import (
	"context"
	"time"
)

const detailMissingSQL = `(i.details IS NULL
	OR (i.details->'lines'->0->>'type') = '41'
	OR COALESCE(i.details->'lines'->0->>'left', '') LIKE 'Retrieving item information%')`

// Coverage aggregates prices_latest for one market by item class/subclass and
// reports per-key staleness relative to freshHours.
func (p *Postgres) Coverage(ctx context.Context, market string, freshHours int) (Coverage, error) {
	if freshHours < 1 {
		freshHours = 1
	}
	cutoff := time.Now().Add(-time.Duration(freshHours) * time.Hour)

	rows, err := p.pool.Query(ctx,
		`WITH keys AS (
		   SELECT item_key, scanned_at, split_part(item_key, ':', 2)::bigint AS item_id
		   FROM prices_latest
		   WHERE market = $1
		 )
		 SELECT COALESCE(i.class_id, 0)::int, COALESCE(i.subclass_id, 0)::int,
		        count(DISTINCT k.item_id)::int,
		        count(*)::int,
		        count(*) FILTER (WHERE k.scanned_at >= $2)::int,
		        count(*) FILTER (WHERE k.scanned_at < $2)::int,
		        COALESCE(max(extract(epoch FROM k.scanned_at))::bigint, 0)
		 FROM keys k
		 LEFT JOIN items i ON i.item_id = k.item_id
		 GROUP BY 1, 2
		 ORDER BY 1, 2`,
		market, cutoff,
	)
	if err != nil {
		return Coverage{}, err
	}
	defer rows.Close()

	coverage := Coverage{
		Market:      market,
		GeneratedAt: time.Now().Unix(),
		FreshHours:  freshHours,
		Units:       []CoverageUnit{},
	}
	for rows.Next() {
		var unit CoverageUnit
		if err := rows.Scan(&unit.ClassID, &unit.SubclassID, &unit.Items, &unit.Offers,
			&unit.Fresh, &unit.Stale, &unit.LastScan); err != nil {
			return Coverage{}, err
		}
		coverage.Units = append(coverage.Units, unit)
		coverage.Totals.Items += unit.Items
		coverage.Totals.Offers += unit.Offers
		coverage.Totals.Fresh += unit.Fresh
		coverage.Totals.Stale += unit.Stale
	}
	if err := rows.Err(); err != nil {
		return Coverage{}, err
	}

	metadata, err := p.MetadataCounts(ctx, market, 0)
	if err != nil {
		return Coverage{}, err
	}
	coverage.Metadata = metadata
	return coverage, nil
}

// MetadataCounts reports tooltip and stat coverage for the item ids present in
// a market. A positive limit caps MissingDetailIDs and skips work otherwise.
func (p *Postgres) MetadataCounts(ctx context.Context, market string, limit int) (MetadataCounts, error) {
	var counts MetadataCounts
	err := p.pool.QueryRow(ctx,
		`WITH ids AS (
		   SELECT DISTINCT split_part(item_key, ':', 2)::bigint AS item_id
		   FROM prices_latest
		   WHERE market = $1
		 )
		 SELECT count(*)::int,
		        count(*) FILTER (WHERE NOT `+detailMissingSQL+`)::int,
		        count(*) FILTER (WHERE i.stats IS NOT NULL AND i.stats <> '{}'::jsonb)::int
		 FROM ids
		 LEFT JOIN items i ON i.item_id = ids.item_id`,
		market,
	).Scan(&counts.Items, &counts.Details, &counts.WithStats)
	if err != nil {
		return MetadataCounts{}, err
	}
	counts.MissingDetails = counts.Items - counts.Details
	counts.MissingStats = counts.Items - counts.WithStats

	if limit > 0 {
		if limit > 200 {
			limit = 200
		}
		rows, err := p.pool.Query(ctx,
			`WITH ids AS (
			   SELECT DISTINCT split_part(item_key, ':', 2)::bigint AS item_id
			   FROM prices_latest
			   WHERE market = $1
			 )
			 SELECT ids.item_id
			 FROM ids
			 LEFT JOIN items i ON i.item_id = ids.item_id
			 WHERE `+detailMissingSQL+`
			 ORDER BY ids.item_id
			 LIMIT $2`,
			market, limit,
		)
		if err != nil {
			return MetadataCounts{}, err
		}
		defer rows.Close()
		for rows.Next() {
			var id int64
			if err := rows.Scan(&id); err != nil {
				return MetadataCounts{}, err
			}
			counts.MissingDetailIDs = append(counts.MissingDetailIDs, id)
		}
		if err := rows.Err(); err != nil {
			return MetadataCounts{}, err
		}
	}
	return counts, nil
}

// RecentScans lists the newest audit rows, optionally for one market.
func (p *Postgres) RecentScans(ctx context.Context, market string, limit int) ([]ScanRecord, error) {
	if limit < 1 {
		limit = 50
	}
	if limit > 500 {
		limit = 500
	}
	rows, err := p.pool.Query(ctx,
		`SELECT market, client_id, extract(epoch FROM scanned_at)::bigint,
		        item_count, COALESCE(client_version, '')
		 FROM scans
		 WHERE ($1 = '' OR market = $1)
		 ORDER BY scanned_at DESC, id DESC
		 LIMIT $2`,
		market, limit,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	result := []ScanRecord{}
	for rows.Next() {
		var scan ScanRecord
		if err := rows.Scan(&scan.Market, &scan.ClientID, &scan.ScannedAt,
			&scan.Items, &scan.ClientVersion); err != nil {
			return nil, err
		}
		result = append(result, scan)
	}
	return result, rows.Err()
}

// RecentJobs lists the newest ingest jobs for the admin view.
func (p *Postgres) RecentJobs(ctx context.Context, limit int) ([]AdminJob, error) {
	if limit < 1 {
		limit = 50
	}
	if limit > 500 {
		limit = 500
	}
	rows, err := p.pool.Query(ctx,
		`SELECT id, market, client_id, status, attempts, COALESCE(error, ''),
		        extract(epoch FROM scanned_at)::bigint,
		        extract(epoch FROM created_at)::bigint
		 FROM ingest_jobs
		 ORDER BY id DESC
		 LIMIT $1`,
		limit,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	result := []AdminJob{}
	for rows.Next() {
		var job AdminJob
		if err := rows.Scan(&job.ID, &job.Market, &job.ClientID, &job.Status,
			&job.Attempts, &job.Error, &job.ScannedAt, &job.CreatedAt); err != nil {
			return nil, err
		}
		result = append(result, job)
	}
	return result, rows.Err()
}
