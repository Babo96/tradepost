# server — TradePost API

Go + Postgres API for the crowd-sourced TradePost data. It accepts companion
uploads, aggregates prices, stores item metadata, serves the website, and
publishes per-market snapshots and data addons.

## Local development

```sh
make db-up          # Postgres 18 on localhost:5432 (tradepost/tradepost)
make server-run     # API on :8080
make server-test
```

Environment:

```
TRADEPOST_DATABASE_URL   postgres://tradepost:tradepost@localhost:5432/tradepost?sslmode=disable
TRADEPOST_ADDR           :8080
TRADEPOST_WORKER         optional; set 0 to disable the in-process worker
TRADEPOST_ADMIN_TOKEN    optional; bearer token for the read-only /v1/admin API
```

Migrations are embedded and run at startup. The website is embedded in the
binary from `internal/api/web`; there is no separate frontend build.

## API

All `/v1` JSON; the companion uses a bearer token, the website uses an HttpOnly
session cookie.

| Method | Path | Purpose |
| --- | --- | --- |
| `POST` | `/v1/enroll` | create a client ID + bearer token |
| `POST` | `/v1/ingest` | gzip scan/metadata upload (bearer), returns `202` |
| `GET` | `/v1/meta` | markets, versions, item counts, last scan |
| `GET` | `/v1/share` | suggested scan share plus stale-coverage focus units |
| `GET` | `/v1/snapshot/{market}` | compact market snapshot |
| `GET` | `/v1/snapshot/{market}/data-addon.zip` | full `TradePost_Data` zip |
| `GET` | `/v1/items` | filtered, paged item search |
| `GET` | `/v1/items/missing-details` | item IDs that still need tooltip metadata |
| `GET` | `/v1/items/missing-localized` | item IDs missing a name/details for a locale (companion bearer) |
| `GET` | `/v1/item/detail` | metadata + latest price for one item key |
| `GET` | `/v1/item/history` | 12 h 1-minute, 7 d 15-minute, or hourly history |
| `GET` | `/v1/item/markets` | latest price per market for a key |
| `GET` | `/v1/stats` | market index, movers, stock and composition (`market`, optional `hours` 1-720) |
| `GET` | `/v1/coverage` | per class/subclass freshness and metadata gaps (`market`, optional `hours` 1-168) |
| `GET` | `/v1/public/*` | CORS + rate-limited public aliases of markets/items/detail/history/item markets/stats/coverage |
| `GET/PUT` | `/v1/alerts` | per-character price threshold alerts (session or bearer) |
| `GET` | `/v1/alerts/pending` | triggered, unacknowledged alerts (bearer) |
| `POST` | `/v1/alerts/ack` | acknowledge triggered alerts (bearer) |
| `GET` | `/v1/admin/coverage` | read-only coverage (`TRADEPOST_ADMIN_TOKEN`) |
| `GET` | `/v1/admin/metadata` | metadata counts and missing detail ids (admin) |
| `GET` | `/v1/admin/scans` | newest audit scan rows (admin) |
| `GET` | `/v1/admin/jobs` | newest ingest jobs (admin) |
| `GET` | `/v1/live` | live contributor count |
| `POST` | `/v1/auth/code` | one-time website login code (bearer) |
| `POST` | `/v1/auth/redeem` | exchange a code for a session cookie |
| `GET` | `/v1/auth/me` | current website character |
| `POST` | `/v1/auth/logout` | clear the session |
| `GET/PUT` | `/v1/watch` | per-character watchlist |
| `GET` | `/` | website |
| `GET` | `/download/` | downloads page |
| `GET` | `/stats/` | market statistics page |
| `GET` | `/healthz` | liveness |

Market keys are `region:ruleset:house`, e.g. `eu:pve:horde`.
`GET /v1/items` accepts `quality`, `class_id`, `subclass_id`,
`inventory_type`, `min_ilvl`, `max_ilvl`, `min_req_level`, `max_req_level`,
`min_price`, `max_price`, `in_stock=1`, `stats=KEY[:MIN[:MAX]],...`,
`has_stats=1`, `sort`, `dir` (`asc`/`desc`), `page` and `limit` (max 200).
Sort keys are `price`, `name`, `ilvl`, `quality` and `scanned`; the default
direction is ascending for price/name and descending for the others.

`/v1/live` counts distinct clients that requested a login code in the last 10
minutes. It is the website's "live contributors" badge, not a per-addon
heartbeat.

## Ingest and the worker

`POST /v1/ingest` validates the payload and returns immediately:

```json
{"queued": 1, "rejected": 0, "meta": 120}
```

- Scans are gzip JSON, max 10 scans, 100k items per scan, 300k items total.
- A scan is stored in `ingest_jobs` with the client, market, timestamp,
  checksum and payload. Duplicate `(client, checksum)` pairs are rejected.
- A worker claims jobs with `FOR UPDATE SKIP LOCKED` (safe with multiple
  replicas), retries transient failures up to 5 times, and processes one job in
  one transaction:
  - audit row in `scans`;
  - bulk copy into a staging table;
  - upsert `prices_1m`, `prices_15m`, `prices_hourly` and `prices_latest`;
  - bump the market version and the client's `last_seen`.
- Item metadata (`items` array) is upserted synchronously. `details` is the
  rendered tooltip JSON; `stats` is the structured `C_Item.GetItemStats` map.
  `details_version` increments when new details arrive. The top-level
  `locale` (actual client locale, e.g. `deDE`, `koKR`, `zhCN`) stores the name
  under `items.names`; older companions without it fall back to the market
  region. `items.name` remains the English base name, and `locale` on read
  endpoints selects the display locale with English fallback.

`TRADEPOST_WORKER=0` disables the in-process worker if you run it separately.

## History and cleanup

| Range | Resolution | Retention |
| --- | --- | --- |
| `12h` | 1 minute (`prices_1m`) | 12 hours |
| `7d` | 15 minutes (`prices_15m`) | 7 days |
| `all` | 1 hour (`prices_hourly`) | forever |

`prices_latest` keeps the newest price per market/item. A newer `scanned_at`
wins; older scans do not overwrite it. Cleanup runs periodically.

## Item metadata and search

`items` stores name, the per-locale `names` JSON map, quality, class, subclass,
icon, item level, required level, bind type, inventory type, equip location,
armor, damage, delay, vendor price, max stack, unique flag, set id, JSON
`stats`, JSON `details`, and `details_version`/`details_updated`. Non-English
uploads keep tooltip details/traits in `item_localizations` (English stays
canonical in `items`), and canonical source labels are stored per locale in
`source_names`. Read endpoints accept `locale` and display item names, tooltip
details/traits and source labels in that locale, falling back to English per
item; `q` search matches all stored localized names, and `text`/trait filters
use the requested locale's details/traits with English fallback. Search and
detail responses include `samples` and `confidence` (`high|medium|low|stale|unknown`)
derived from price freshness and listings/samples. `item_sources` stores source
hints (`kind`, `name`, `zone`, `note`, price, canonical `source_id`, and JSONB
`reagents` `[{item_id, quantity}]` for crafts; validation requires positive
reagent IDs, quantities 1–10000, max 12, duplicates summed).

- `GET /v1/items` joins the latest prices to metadata and supports all filters
  above.
- `GET /v1/item/detail` returns metadata plus latest price/quantity/listings,
  samples/confidence, localized sources, and `craft_costs` for craft sources
  that carry reagents (priced on the requested market).
- `GET /v1/items/missing-localized?locale=deDE&limit=20000` requires the
  companion bearer token and returns item IDs without a name in that locale or
  without detail metadata; the companion embeds this list in
  `TradePost_Data.meta_ids` for admin in-game backfill.
- `dungeon_id=<id>` on `/v1/items` keeps items with a `loot` source marked
  `note:"dungeon"` whose canonical `source_id` matches; `dungeon=<zone>` keeps
  the legacy name-based filter. `/v1/facets` lists canonical `{id,name}` entries
  under `dungeons` (localized via `source_names`, `id:0` for legacy rows) for
  the website picker.
- `GET /v1/items/missing-details?market=...&limit=500&force=0` returns item IDs
  that still need details, including rows that only contain the client's
  "Retrieving item information" placeholder; `force=1` returns every known item
  ID in the market. The metadata backfill uses this endpoint.
- The data addon endpoint builds the full `TradePost_Data` zip for one market;
  the companion also writes its own all-market baseline.

## Auth and watchlist

- `POST /v1/auth/code` (bearer) creates a short, one-use code for a character.
- `POST /v1/auth/redeem` exchanges the code for a 30-day HttpOnly session
  cookie; no password.
- `GET/PUT /v1/watch` stores a per-character list of item keys. The companion
  can also use its bearer token with `?character=...`.
- The website session character scopes the watchlist; logging in as another
  character gives that character's list.

## Schema

`clients`, `markets`, `scans`, `items`, `prices_latest`, `prices_1m`,
`prices_15m`, `prices_hourly`, `ingest_jobs`, `login_codes`, `web_sessions`,
`watch_lists`, `alerts`. Required extensions: none beyond Postgres core.

`prices_latest` has indexes on `(market, scanned_at)` for coverage freshness and
`(item_key, scanned_at)` for cross-market alert evaluation. Alerts are keyed by
`(client_id, character, item_key)` with an `id` for acknowledgement, and index
by client and item key.

## Public API, coverage and alerts

- `/v1/public/**` mirrors the read endpoints with CORS, a 60/min per-IP token
  bucket (burst 20), ETags/304 and a 30-second body cache. See
  [../docs/api.md](../docs/api.md).
- `/v1/coverage` reports per-key freshness (`prices_latest.scanned_at`) and
  metadata gaps by item class/subclass.
- Alerts are evaluated after `prices_latest` is updated in the ingest worker,
  only for the uploading client. Fired alerts are served to the companion via
  `/v1/alerts/pending` and acknowledged with `/v1/alerts/ack`.
- The admin API is read-only and requires `Authorization: Bearer` with
  `TRADEPOST_ADMIN_TOKEN`. An empty token disables it.

See [../deploy/backup.md](../deploy/backup.md) for database backup/restore.

## Tests

```sh
cd server
go test ./...
go vet ./...
gofmt -l .
```

The API tests use an in-memory store and cover ingest/worker processing,
history resolutions, metadata/detail/missing-details, localized details/source
names, price confidence, craft costs, facets/dungeon IDs, filters/paging/stats,
login, sessions and watchlists.

## Deployment

Production is `https://tradepost.b4b0.de`:

- GitHub Actions builds `ghcr.io/babo96/tradepost-server` (`sha-<short>` tags;
  `develop` on `main`).
- Argo CD app `tradepost` runs the API Deployment, a Postgres 18 StatefulSet,
  a Traefik Ingress and cert-manager. The manifests live in the external
  `homelab-argo` repository under `tradepost/`.
- Local Compose: `server/docker-compose.yml`.

See [../deploy/README.md](../deploy/README.md).
