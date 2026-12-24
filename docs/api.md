# TradePost API

Go + Postgres API for crowd-sourced auction-house prices. Everything under
`/v1` is JSON unless noted. Market keys are `region:ruleset:house`, for example
`eu:pve:horde`.

This page documents the public read-only API, coverage, alerts and the
read-only admin endpoints. The companion upload API and website auth are
covered in [../server/README.md](../server/README.md).

## Authentication summary

| Route group | Auth |
| --- | --- |
| `/v1/public/**`, `/v1/coverage` | none |
| `/v1/items`, `/v1/item/**`, `/v1/stats`, `/v1/meta` | none (existing) |
| `/v1/alerts` (GET/PUT) | website session cookie, or bearer + `?character=` |
| `/v1/alerts/pending`, `/v1/alerts/ack` | companion bearer token |
| `/v1/admin/**` | `Authorization: Bearer $TRADEPOST_ADMIN_TOKEN` |

## Public read-only API

`/v1/public/**` mirrors the internal read endpoints and adds CORS, caching and
rate limiting. The JSON is identical to the corresponding `/v1` route.

| Method | Path | Same as |
| --- | --- | --- |
| `GET` | `/v1/public/markets` | `/v1/meta` |
| `GET` | `/v1/public/items?<search>` | `/v1/items` |
| `GET` | `/v1/public/facets?market` | class/subclass picker facets (below) |
| `GET` | `/v1/public/item/detail?market&key` | `/v1/item/detail` |
| `GET` | `/v1/public/item/history?market&key&range` | `/v1/item/history` |
| `GET` | `/v1/public/item/markets?key` | `/v1/item/markets` |
| `GET` | `/v1/public/stats?market&hours` | `/v1/stats`, `hours` 1..720 |
| `GET` | `/v1/public/coverage?market` | coverage (below) |

`/v1/public/items` accepts the same filters, sort keys, direction and paging as
the website: `quality`, `class_id`, `subclass_id`, `inventory_type`,
`min_ilvl`, `max_ilvl`, `min_req_level`, `max_req_level`, `min_price`,
`max_price`, `in_stock=1`, `on_auction=1|0` (`1`/`true` = on AH only,
`0`/`false` = not on AH only), `stats=KEY[:MIN[:MAX]],...`, `has_stats=1`,
`trait=KEY[:MIN[:MAX]],...`, `min_bag_slots`, `max_bag_slots`,
`restores=mana|health` (comma list allowed), `min_mana`, `max_mana`,
`min_health`, `max_health`, `text` (max 100 chars), `dungeon` (zone name; items
with a `kind:"loot"`, `note:"dungeon"` source in that dungeon/raid), `sort`,
`dir`, `page`, `limit` (max 200), and `locale` (WoW locale like `deDE` or
browser tag like `de-DE`; item names fall back to English per item). `q`
matches the English name and every stored localized name.

`trait` filters are numeric and ANDed across segments, with the same
`KEY`, `KEY:MIN`, `KEY::MAX`, `KEY:MIN:MAX` syntax as `stats`. Trait keys are
lowercase identifiers (`^[a-z][a-z0-9_]{0,31}$`) from the item's `traits`
object, for example `bag_slots`, `mana_restore`, `health_restore`,
`duration_sec`. The friendly aliases map to those traits:
`min_bag_slots`/`max_bag_slots` → `bag_slots`, `min_mana`/`max_mana` →
`mana_restore`, `min_health`/`max_health` → `health_restore`, and
`restores=mana` / `restores=health` require `mana_restore >= 1` /
`health_restore >= 1`. `text` matches case-insensitively against the tooltip
line text (`left`/`right` columns of `details.lines`). Invalid trait keys,
ranges or `restores` values return `400`.

Results include `on_auction` (boolean), `vendor_price` (int64 copper; vendor
sell price / what a vendor pays, optional), optional `traits` (same object as
item metadata) and optional `sources` entries
(`kind`, `name`, `zone`, `note`, optional `price` in copper — vendor buy price
for `kind:"vendor"`; loot observed inside party/raid instances sets
`note:"dungeon"`). Non-auction items that have source hints are returned
with `on_auction=false`, `price/quantity/listings/scanned = 0` and a synthetic
key `i:<id>`; they are omitted by `min_price`/`max_price` and `in_stock=1`
filters and sort after auction items for price/scanned sorts. `/v1/item/detail`
returns the same `on_auction`, `sources`, `vendor_price` and full item metadata
(stats/traits/details/etc.) for source-only items as well.

### Localized item names

Item metadata ingest carries the companion/addon's client locale (`locale`,
for example `deDE`, `frFR`, `koKR`, `zhCN`, `csCZ`) and stores that item name
under the locale key in `items.names` (matched by item ID). `items.name`
remains the English base name. Older companions that omit `locale` fall back to
the market region (`cn` → `zhCN`, `tw` → `zhTW`, `kr` → `koKR`, otherwise
English), and requests without a market default to English.

Item search, detail, history and stats accept an optional `locale` query
parameter in WoW (`deDE`) or browser (`de-DE`, `zh-CN`) form. Names are
returned in that locale, falling back to English when no translation is known
for the item. `q` substring search matches the English base name and every
stored localized name, regardless of the request locale. Website requests pass
the browser locale.

Existing data is migrated at startup: legacy CJK names are moved into
`names.zhCN`, and canonical `items.name` values that only duplicate a
non-English localization are cleared so non-English names cannot masquerade as
English.

### Fetching missing localized metadata (admin)

`GET /v1/items/missing-localized?locale=deDE&limit=20000` (companion bearer
token) returns `{locale,items:[ids],count}`: item IDs that have no name under
that locale yet, or that still lack detail metadata (`details IS NULL`).
Legacy English rows with `names = {}` and a non-empty base name count as
English. Companion `0.5.4+` fetches this list for its client locale while
writing `TradePost_Data`; the data addon carries `meta_ids`, and the addon
admin command `/tradepost meta missing [refresh]` queues those IDs for
in-game `C_Item`/tooltip collection in the admin client's locale. Uploaded
names land in `items.names[locale]`; the target list shrinks on the next
fetch. Requests without a token return `401`; invalid locales return `400`.

### Item traits

Non-equipment item metadata can carry an optional `traits` JSON object on
ingest item metadata (stored on `items.traits` and returned by search and
detail):

```json
{"traits": {"bag_slots": 16, "mana_restore": 600, "health_restore": 600, "duration_sec": 20}}
```

Keys must match `[a-z][a-z0-9_]{0,31}` and values must be non-negative finite
numbers, with at most 32 entries; `null` and `{}` are allowed. Invalid traits
are rejected with `400 {"error":"invalid item metadata traits"}`. When `traits`
is omitted and tooltip `details` are present, the server derives `bag_slots`
(e.g. `16 Slot`, `16 Plätze`), `mana_restore`/`health_restore` (numbers before
`mana`/`health`/`Mana`/`Gesundheit`, commas stripped, percentages skipped) and
`duration_sec` (`over N sec` / `über N Sek`, only together with a restore).
Existing rows without traits are backfilled the same way at startup, and
existing non-empty traits are not overwritten by later metadata without traits.

`GET /v1/facets?market=eu:pve:horde` lists the class/subclass filter options
that actually have items in that market (priced keys in `prices_latest` plus
metadata-only sourced items), so clients can hide obsolete classes and
subclasses with no items. It also lists dungeon/raid zone names that have
marked dungeon loot sources in the market:

```json
{"market":"eu:pve:horde","classes":[
  {"class_id":2,"subclasses":[0,1,7,8,15]},
  {"class_id":4,"subclasses":[1,2,4]}
],"dungeons":["Deadmines","Scarlet Monastery"]}
```

Classes and subclasses are sorted ascending; classes/subclasses without any
displayable item are omitted.

### Rate limits

Public routes allow **60 requests/minute per IP with a burst of 20**. The
bucket is keyed by the first hop of `X-Forwarded-For`, otherwise the socket
address. Every response carries:

```
X-RateLimit-Limit: 60
X-RateLimit-Remaining: 19
```

When the bucket is empty the API returns `429 Too Many Requests` with a
`Retry-After` header (seconds) and `X-RateLimit-Remaining: 0`.

### CORS, caching and ETags

Every public GET carries `Access-Control-Allow-Origin: *`, so browsers can call
the API directly. Responses include:

- `Cache-Control: public, max-age=30` for coverage, stats and markets.
- `Cache-Control: public, max-age=15` for items, item detail, history and
  item markets.
- A strong `ETag`. Send it back as `If-None-Match` to get `304 Not Modified`
  with no body.

Identical paths and query strings are served from a 30-second in-memory cache,
so repeated polls are cheap and consistent. Cache keys include the full query.

Example:

```sh
curl -sD - 'https://tradepost.b4b0.de/v1/public/stats?market=eu:pve:horde&hours=168'
# ...
# etag: "3f9c..."
# cache-control: public, max-age=30

curl -s -o /dev/null -w '%{http_code}\n' \
  -H 'If-None-Match: "3f9c..."' \
  'https://tradepost.b4b0.de/v1/public/stats?market=eu:pve:horde&hours=168'
# 304
```

## Coverage and staleness

Freshness is per price key, derived from `prices_latest.scanned_at`, not from
the market's last scan. A key is fresh when its scan is within `fresh_hours`
(default 24, accepted range 1..168).

`GET /v1/coverage?market=eu:pve:horde` (alias `/v1/public/coverage`):

```json
{
  "market": "eu:pve:horde",
  "generated_at": 1796420000,
  "fresh_hours": 24,
  "units": [
    {"class_id": 4, "subclass_id": 1, "items": 1200, "offers": 1500,
     "fresh": 1100, "stale": 400, "last_scan": 1796419000}
  ],
  "totals": {"items": 12409, "offers": 12345, "fresh": 10000, "stale": 2409},
  "metadata": {"items": 12409, "details": 7118, "with_stats": 4491,
               "missing_details": 5291, "missing_stats": 7918}
}
```

- A unit is the item class/subclass (from `items`) of the keys in
  `prices_latest` for the market. Empty subclass ids are `0`.
- `items` counts distinct item ids in the unit; `offers` counts price keys
  (equipment variants such as `g:12345:70` are separate offers of one item).
- `fresh`/`stale` count keys; `last_scan` is the newest `scanned_at` in the
  unit. Units are ordered by `class_id`, then `subclass_id`.
- `metadata` counts the item ids present in the market. `missing_details` and
  `missing_stats` are `items - details` and `items - with_stats`.
- `hours` may be passed to widen or tighten the freshness window.

Index `prices_latest (market, scanned_at)` supports the report.

## Alerts

Alerts compare the newest price for a key (across markets) with a copper
threshold. `direction` is `above` or `below`. Alerts are evaluated after each
ingest, only for the uploading client's own alerts. On a crossing the alert is
disarmed and becomes pending; when the condition stops holding it re-arms
automatically.

### Website session

`GET /v1/alerts`

```json
{"character": "Name-Realm", "alerts": [
  {"key": "i:2589", "direction": "below", "threshold": 10000,
   "armed": true, "triggered_at": 0, "price": 12000}
]}
```

`PUT /v1/alerts` replaces the character's whole set (an empty array removes
all). Each entry has `key`, `direction` and `threshold`; `price` is the current
price and `triggered_at` is 0 until the alert fires. Alerts whose direction and
threshold are unchanged keep their state; changing either re-arms the alert.

```json
{"alerts": [
  {"key": "i:2589", "direction": "below", "threshold": 10000},
  {"key": "i:3820", "direction": "above", "threshold": 500000}
]}
```

### Companion bearer

`GET /v1/alerts/pending` returns fired, unacknowledged alerts:

```json
{"alerts": [
  {"id": 1, "character": "Name-Realm", "key": "i:2589",
   "direction": "below", "threshold": 10000, "price": 9000,
   "triggered_at": 1796420000}
]}
```

`POST /v1/alerts/ack` acknowledges ids for the authenticated client:

```json
{"ids": [1, 2]}
```

```json
{"acked": 2}
```

Acknowledged alerts are not returned by `pending` again. They re-arm (and can
fire again) once the condition is false.

## Admin (read-only)

Set `TRADEPOST_ADMIN_TOKEN` in the server environment. If it is empty the admin
API is disabled. Every admin request needs `Authorization: Bearer <token>`;
anything else is `401`.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/v1/admin/coverage?market` | coverage including per-unit fresh/stale key counts |
| `GET` | `/v1/admin/metadata?market` | metadata counts plus up to 200 `missing_detail_ids` |
| `GET` | `/v1/admin/scans?market&limit` | newest audit scan rows |
| `GET` | `/v1/admin/jobs?limit` | newest ingest jobs |
| `GET` | `/v1/admin/users` | enrolled users with characters, servers, markets, scan counts and last scan |

`GET /v1/admin/metadata?market=eu:pve:horde`:

```json
{
  "items": 12409,
  "details": 7118,
  "with_stats": 4491,
  "missing_details": 5291,
  "missing_stats": 7918,
  "missing_detail_ids": [1234, 5678]
}
```

`GET /v1/admin/scans?market=eu:pve:horde&limit=2`:

```json
[
  {"market": "eu:pve:horde", "client_id": "abc", "scanned_at": 1796420000,
   "items": 12000, "client_version": "0.5.5"}
]
```

`GET /v1/admin/jobs?limit=2`:

```json
[
  {"id": 42, "market": "eu:pve:horde", "client_id": "abc", "status": "done",
   "attempts": 0, "error": "", "scanned_at": 1796420000,
   "created_at": 1796420001}
]
```

`GET /v1/admin/users` (newest scanned users first):

```json
[
  {
    "id": "abc", "status": "active",
    "characters": ["Schmoo-Camwow EU4"],
    "servers": ["Camwow EU4"],
    "markets": ["eu:pve:horde"],
    "scans": 128, "last_scan": 1797460000,
    "last_seen": 1797460100, "created_at": 1797400000
  }
]
```

`servers` are realm suffixes derived from character names (`Name-Realm`);
`markets` are the distinct markets the client has scanned. `scans` counts audit
rows in `scans` and `last_scan` is the newest `scanned_at` (0 if none).
Character names are persisted as they are seen in login codes, web sessions,
watch lists and alerts.

`limit` is clamped to 1..500 (default 50). There are no mutating admin routes
in this release.

## Errors

Errors are JSON with a message:

```json
{"error": "invalid market"}
```

`400` invalid parameters, `401` missing/invalid auth, `404` unknown item or
market, `429` rate limit, `500` internal failure.
