package store

import (
	"context"

	"github.com/jackc/pgx/v5"
)

const latestAlertPricesSQL = `WITH latest AS (
	SELECT DISTINCT ON (item_key) item_key, price
	FROM prices_latest
	WHERE item_key IN (SELECT item_key FROM alerts WHERE client_id = $1)
	ORDER BY item_key, scanned_at DESC
)`

// Alerts returns one character's alerts with the newest visible price for each
// key (across markets). Trigger state is preserved.
func (p *Postgres) Alerts(ctx context.Context, clientID, character string) ([]Alert, error) {
	rows, err := p.pool.Query(ctx,
		`SELECT a.id, a.client_id, a.character, a.item_key, a.direction, a.threshold,
		        a.armed,
		        COALESCE(extract(epoch FROM a.triggered_at)::bigint, 0),
		        COALESCE(a.price, 0),
		        COALESCE(extract(epoch FROM a.acked_at)::bigint, 0),
		        extract(epoch FROM a.created_at)::bigint,
		        COALESCE((SELECT p.price FROM prices_latest p
		                  WHERE p.item_key = a.item_key
		                  ORDER BY p.scanned_at DESC LIMIT 1), 0)
		 FROM alerts a
		 WHERE a.client_id = $1 AND a.character = $2
		 ORDER BY a.item_key`,
		clientID, character,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanAlerts(rows)
}

func scanAlerts(rows pgx.Rows) ([]Alert, error) {
	result := []Alert{}
	for rows.Next() {
		var alert Alert
		if err := rows.Scan(&alert.ID, &alert.ClientID, &alert.Character, &alert.Key,
			&alert.Direction, &alert.Threshold, &alert.Armed, &alert.TriggeredAt,
			&alert.Price, &alert.AckedAt, &alert.CreatedAt); err != nil {
			return nil, err
		}
		result = append(result, alert)
	}
	return result, rows.Err()
}

// SetAlerts replaces a character's alert set. Alerts whose direction and
// threshold are unchanged keep their armed/triggered state.
func (p *Postgres) SetAlerts(ctx context.Context, clientID, character string, alerts []Alert) ([]Alert, error) {
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback(ctx)

	keys := make([]string, 0, len(alerts))
	for _, alert := range alerts {
		keys = append(keys, alert.Key)
	}
	if _, err := tx.Exec(ctx,
		`DELETE FROM alerts
		 WHERE client_id = $1 AND character = $2 AND NOT (item_key = ANY($3))`,
		clientID, character, keys,
	); err != nil {
		return nil, err
	}

	for _, alert := range alerts {
		if _, err := tx.Exec(ctx,
			`INSERT INTO alerts (client_id, character, item_key, direction, threshold, armed)
			 VALUES ($1, $2, $3, $4, $5, true)
			 ON CONFLICT (client_id, character, item_key) DO UPDATE SET
			   direction = EXCLUDED.direction,
			   threshold = EXCLUDED.threshold,
			   armed = CASE WHEN alerts.direction = EXCLUDED.direction
			                  AND alerts.threshold = EXCLUDED.threshold
			             THEN alerts.armed ELSE true END,
			   triggered_at = CASE WHEN alerts.direction = EXCLUDED.direction
			                         AND alerts.threshold = EXCLUDED.threshold
			                    THEN alerts.triggered_at ELSE NULL END,
			   price = CASE WHEN alerts.direction = EXCLUDED.direction
			                     AND alerts.threshold = EXCLUDED.threshold
			                THEN alerts.price ELSE NULL END,
			   acked_at = CASE WHEN alerts.direction = EXCLUDED.direction
			                       AND alerts.threshold = EXCLUDED.threshold
			                  THEN alerts.acked_at ELSE NULL END`,
			clientID, character, alert.Key, alert.Direction, alert.Threshold,
		); err != nil {
			return nil, err
		}
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	if err := p.trackCharacter(ctx, clientID, character); err != nil {
		return nil, err
	}
	return p.Alerts(ctx, clientID, character)
}

// PendingAlerts returns triggered, unacknowledged alerts for a client.
func (p *Postgres) PendingAlerts(ctx context.Context, clientID string) ([]Alert, error) {
	rows, err := p.pool.Query(ctx,
		`SELECT id, client_id, character, item_key, direction, threshold, armed,
		        extract(epoch FROM triggered_at)::bigint,
		        COALESCE(price, 0),
		        COALESCE(extract(epoch FROM acked_at)::bigint, 0),
		        extract(epoch FROM created_at)::bigint
		 FROM alerts
		 WHERE client_id = $1 AND triggered_at IS NOT NULL AND acked_at IS NULL
		 ORDER BY triggered_at, id`,
		clientID,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanAlerts(rows)
}

// AckAlerts marks triggered alerts as seen. It returns the number of rows
// changed and ignores ids that belong to another client.
func (p *Postgres) AckAlerts(ctx context.Context, clientID string, ids []int64) (int64, error) {
	if len(ids) == 0 {
		return 0, nil
	}
	tag, err := p.pool.Exec(ctx,
		`UPDATE alerts SET acked_at = now()
		 WHERE client_id = $1 AND id = ANY($2) AND acked_at IS NULL`,
		clientID, ids,
	)
	if err != nil {
		return 0, err
	}
	return tag.RowsAffected(), nil
}

// evaluateAlerts applies the crossing rules for one client after a price
// update. It only reads that client's alert keys.
func evaluateAlerts(ctx context.Context, tx pgx.Tx, clientID string) error {
	if _, err := tx.Exec(ctx, latestAlertPricesSQL+`
		UPDATE alerts a
		SET armed = false, triggered_at = now(), price = p.price
		FROM latest p
		WHERE a.client_id = $1 AND a.item_key = p.item_key AND a.armed
		  AND ((a.direction = 'below' AND p.price <= a.threshold)
		    OR (a.direction = 'above' AND p.price >= a.threshold))`,
		clientID,
	); err != nil {
		return err
	}

	_, err := tx.Exec(ctx, latestAlertPricesSQL+`
		UPDATE alerts a
		SET armed = true, triggered_at = NULL, price = NULL, acked_at = NULL
		FROM latest p
		WHERE a.client_id = $1 AND a.item_key = p.item_key AND NOT a.armed
		  AND NOT ((a.direction = 'below' AND p.price <= a.threshold)
		        OR (a.direction = 'above' AND p.price >= a.threshold))`,
		clientID,
	)
	return err
}
