package store

import (
	"context"
	"strings"
)

// trackCharacter persists a character name seen for a client so the admin
// user overview can list all names even after login codes/sessions expire.
func (p *Postgres) trackCharacter(ctx context.Context, clientID, character string) error {
	character = strings.TrimSpace(character)
	if clientID == "" || character == "" {
		return nil
	}
	_, err := p.pool.Exec(ctx,
		`INSERT INTO client_characters (client_id, character)
		 VALUES ($1, $2)
		 ON CONFLICT (client_id, character) DO UPDATE SET last_seen = now()`,
		clientID, character,
	)
	return err
}

// AdminUsers returns every enrolled client with its known characters, scanned
// markets, scan count and newest scan time.
func (p *Postgres) AdminUsers(ctx context.Context) ([]AdminUser, error) {
	rows, err := p.pool.Query(ctx,
		`SELECT c.id, c.status,
		        extract(epoch FROM c.created_at)::bigint,
		        COALESCE(extract(epoch FROM c.last_seen)::bigint, 0),
		        COALESCE(s.scans, 0),
		        COALESCE(extract(epoch FROM s.last_scan)::bigint, 0)
		 FROM clients c
		 LEFT JOIN (
		   SELECT client_id, count(*)::bigint AS scans, max(scanned_at) AS last_scan
		   FROM scans
		   GROUP BY client_id
		 ) s ON s.client_id = c.id
		 ORDER BY COALESCE(extract(epoch FROM s.last_scan), 0) DESC, c.id`,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	users := []AdminUser{}
	index := map[string]int{}
	for rows.Next() {
		var user AdminUser
		if err := rows.Scan(&user.ID, &user.Status, &user.CreatedAt, &user.LastSeen,
			&user.Scans, &user.LastScan); err != nil {
			return nil, err
		}
		user.Characters = []string{}
		user.Markets = []string{}
		index[user.ID] = len(users)
		users = append(users, user)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}

	charRows, err := p.pool.Query(ctx,
		`SELECT client_id, character FROM (
		   SELECT client_id, character FROM client_characters
		   UNION
		   SELECT client_id, character FROM login_codes
		   UNION
		   SELECT client_id, character FROM web_sessions
		   UNION
		   SELECT client_id, character FROM watch_lists
		   UNION
		   SELECT client_id, character FROM alerts
		 ) seen
		 WHERE character <> ''
		 ORDER BY client_id, character`,
	)
	if err != nil {
		return nil, err
	}
	for charRows.Next() {
		var clientID, character string
		if err := charRows.Scan(&clientID, &character); err != nil {
			charRows.Close()
			return nil, err
		}
		if i, ok := index[clientID]; ok {
			users[i].Characters = append(users[i].Characters, character)
		}
	}
	if err := charRows.Err(); err != nil {
		charRows.Close()
		return nil, err
	}
	charRows.Close()

	marketRows, err := p.pool.Query(ctx,
		`SELECT DISTINCT client_id, market FROM scans ORDER BY client_id, market`,
	)
	if err != nil {
		return nil, err
	}
	for marketRows.Next() {
		var clientID, market string
		if err := marketRows.Scan(&clientID, &market); err != nil {
			marketRows.Close()
			return nil, err
		}
		if i, ok := index[clientID]; ok {
			users[i].Markets = append(users[i].Markets, market)
		}
	}
	if err := marketRows.Err(); err != nil {
		marketRows.Close()
		return nil, err
	}
	marketRows.Close()
	return users, nil
}
