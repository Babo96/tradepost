# Architecture

TradePost is a crowd-sourced price service for **World of Warcraft: Forever**.
Every player contributes the auction house scans their client can already
produce; the server pools them per market and returns the result to every
client and to the website. The addon alone only has local/static data — the
companion is the bridge.

## Components

| Component | What it does |
| --- | --- |
| **Addon** (`addon/TradePost`) | Scans the auction house, keeps a local per-market database, renders tooltips, the in-game browser, watchlist, Auctionator bridge and settings. Applies the live ring deltas and the central data addon. |
| **Data addon** (`TradePost_Data`) | Full price baseline for every known market. Written by the companion on startup and every 30 minutes; loaded by the game at login/reload. |
| **Ring slots** (`TradePost_Data_XX`) | Load-on-demand addons that carry the 5-minute live price deltas for the active character's market plus the companion heartbeat/online marker. |
| **Status addon** (`TradePost_Companion`) | A tiny addon with `TRADEPOST_COMPANION.online`, `updated`, `heartbeat`, `addon_latest` and `addon_url`. While running the companion refreshes `heartbeat` every 60 s; it writes online=false on stop, on a reload request, and when the update check finds a new addon release. Older companions without a heartbeat are accepted while online. |
| **Companion** (`companion/`) | Go service on the player's machine. Setup wizard, local dashboard, SavedVariables parsing, uploads, snapshot/data-addon/ring writing, login codes, watchlist, metadata backfill and self-update. |
| **Server** (`server/`) | Go + Postgres API. Async ingest queue, price aggregation, item metadata, search/filters, history, auth, watchlist, snapshots and the embedded website. |
| **Website** (`https://tradepost.b4b0.de/`) | The same API's web UI: search, filters, stats, history, hover cards, market selector, watchlist and live contributor count. |

The companion and the server are MIT-licensed. The addon has no external Lua
libraries.

## The crowd loop

```
scan (addon) ──► SavedVariables ──► companion ──HTTPS 202──► server queue
                                                              │
                                                              ▼
                                                    worker: aggregate
                                                              │
          addon ◄── ring deltas / data addon ◄── companion ◄── snapshots
                                                              │
                                                              ▼
                                                           website
```

1. **Scan.** The addon harvests the client's auction house data
   (`C_AuctionHouse.ReplicateItems`) when the AH opens or when the user asks.
   The client applies an account-wide ~15-minute throttle to full scans, and a
   request made during that window is dropped silently, so TradePost retries
   every minute while the AH is open; a late answer is harvested. Fractional
   **scan shares** skip the replicate API entirely and crawl only a weighted
   browse slice. Units come from the local/central price keys, large classes
   are split into subclasses, and shards are balanced by key count; the slice
   is chosen from the install id, market and current hour so that players
   cover different parts over time. `GET /v1/share` suggests a share from the
   distinct active scanners in the last 24 hours (about one shard per 20
   players); the addon follows that suggestion until the player overrides it. An optional (off by
   default) backup crawler pages through `C_AuctionHouse.SendBrowseQuery` +
   `RequestMoreBrowseResults` (the same technique Auctioneer/Auctionator use
   for incremental scans). A single browse query is capped at 15 pages (7,500
   rows), so the crawler runs one query per item class and splits a capped
   class into subclasses. It has a separate throttle, so it still completes
   when the replicate does not. The replicate request is given two minutes; a
   late answer is still harvested, and the backup only commits if the
   replicate never arrives.
2. **Local database.** Results are aggregated per item key (`i:<id>` or
   `g:<id>:<ilvl>`) and per market. Tooltips use the local data immediately.
3. **Upload.** A completed scan is written to `TRADEPOST_EXPORT`. The companion
   reads the SavedVariables file, hashes each scan, and `POST`s it to
   `/v1/ingest` with the client token. Item metadata (names, quality, icons,
   tooltips, stats) travels with the same request.
4. **Aggregate.** The API returns `202 Accepted`, stores the scan in
   `ingest_jobs`, and a worker claims jobs with `FOR UPDATE SKIP LOCKED`. The
   worker writes 1-minute, 15-minute and hourly aggregates plus the latest row.
5. **Distribute.** The companion downloads market snapshots and writes:
   - the **data addon** baseline (all markets, on startup/30 min),
   - the **ring deltas** for the active character's market (5-minute windows),
   - the **status addon** online flag (only on lifecycle changes),
   - login-code and watchlist payloads.
6. **Consume.** The addon applies the data at login/reload and the ring deltas
   while playing. The website reads the same API. Prices improve for everyone
   as more scans arrive.

## Markets

The auction house is split by:

```
region × ruleset × house
```

- **region** — `eu`, `us`, `kr`, `tw`, `cn` (EU at launch).
- **ruleset** — read from `C_GameRules.IsGameRuleActive` for
  `Enum.GameRule.PvPRuleset`, `RPRuleset` and `HardcoreRuleset` (PvP+RP is
  `rp-pvp`, none is `pve`). Older clients without that API fall back to the
  `GetRealmName()` suffix (`PvE`, `PvP`, `RP`, `RP-PvP`, `Hardcore`) and then
  to a manually set `/tradepost ruleset`. The realm number is **not** part of
  the key because the auction house is shared per ruleset.
- **house** — `alliance`, `horde`, or `neutral` (Blackwater auction houses:
  Gadgetzan, Booty Bay, Everlook).

Examples: `eu:pve:horde`, `eu:pvp:alliance`, `eu:pve:neutral`.

The addon computes the active market from the current character. The companion
follows the active character's market for the live ring; its configured
`market` is only a fallback until a character is detected. The website has a
market selector and keeps every market.

## Storage and history

| Table / range | Resolution | Retention |
| --- | --- | --- |
| `prices_latest` | newest scan per market/item | forever |
| `prices_1m` | 1-minute min/max/quantity/samples | 12 hours |
| `prices_15m` | 15-minute buckets | 7 days |
| `prices_hourly` | hourly buckets | forever |

A cleanup loop removes expired buckets. A newer `scanned_at` replaces
`prices_latest`; older scans do not overwrite a newer price. Duplicate
`(client, checksum)` scans are rejected.

`items` holds optional metadata: name, the per-locale `names` map, quality,
class, subclass, icon, item level, required level, bind type, inventory type,
equip location, armor, damage, delay, vendor price, max stack, unique flag, set
id, JSON `stats`, and JSON `details` (the rendered tooltip lines, canonical
English). `details_version` and `details_updated` track the metadata backfill.
`item_localizations` stores per-locale tooltips/traits (non-English uploads),
and `source_names` stores localized labels for canonical source IDs.
`item_sources` stores additive "where to get it" hints per item (`kind`,
`name`, `zone`, `note`, optional canonical `source_id`, optional `reagents`
JSONB for crafts; kinds `vendor`, `quest`, `craft`, `loot`, `other`). Search
and detail expose price `samples` and `confidence`
(`high|medium|low|stale|unknown`) based on freshness and listings/samples;
item detail also computes `craft_costs` from stored craft reagents and current
market prices. `/v1/share` includes stale-coverage focus units so fractured
scans prioritize under-covered classes/subclasses.

The client-side price DB and item cache are stored as compact per-entry strings
(`prices[key] = "p,q,n,t"`, `items[id] = "name\ticon\tclass\tsubclass\tquality"`).
Legacy table entries are migrated on load; the tables keep their keys, so
lookups and iteration remain the same.

## Companion ↔ game transport

The game sandbox offers no file, socket or HTTP API to Lua. The game does write
and read SavedVariables and can load a pre-created LoadOnDemand addon at most
once per UI session. TradePost uses those two facts:

- **Outbound (game → companion):** SavedVariables (`TRADEPOST_EXPORT`,
  `TRADEPOST_ITEMS`, `TRADEPOST_ITEM_SOURCES`, `TRADEPOST_ITEM_DETAILS`,
  `TRADEPOST_META_BATCH`, `TRADEPOST_AUTH`, `TRADEPOST_WATCH`,
  `TRADEPOST_ACTIVE` and the `companionRequest` flag). The client throttles
  `SaveAddOns`; the addon retries the flush.
- **Inbound (companion → game):** a full **data addon** at login, small
  **live ring deltas**, the tiny **status addon**, and one-shot
  auth/metadata-ack slot addons.

The live ring is cumulative: each slot carries the changes since a full base,
so a missed window does not lose data. A new full is written on companion
startup, every 6 windows (30 minutes), on a market change, or when more than
4,000 items changed. Full snapshots are ~700 KB per market; normal deltas are a
few hundred bytes to a few tens of kilobytes. The default is 64 slots: 56 price windows (about 4 h 40 min) plus 8
reserved for login codes; the slider allows up to 128.

The **status addon** is the presence check and carries a heartbeat. The
companion writes `online = true` with a fresh `heartbeat` when it starts and
refreshes the heartbeat every 60 seconds while the service is alive, writes
`online = false` (without a heartbeat) when it stops, responds once when the
addon writes `TRADEPOST_EXPORT.companionRequest` after a reload, and writes when
its update check finds a new addon release (`addon_latest` + `addon_url`). WoW
keeps the loaded status Lua table in memory and does not reload it when the
companion rewrites Data.lua, so in-session detection also rides the **ring**:
the same 60-second heartbeat stamps `online`/`heartbeat` into the current and
next `TradePost_Data_XX` slots (independent of server sync), and a clean stop
writes an offline marker there. The addon evaluates the status snapshot at
login/reload (or when it loads later) and consumes the marker as each new
5-minute ring slot loads; a heartbeat older than 5 minutes is stale and the
companion is treated as not detected. A fresh ring marker can replace an older
offline/stale status snapshot and even detect a companion started after login.
If rings are disabled or the ring payload lacks heartbeat fields, the loaded
status snapshot is trusted for the session; after the ring wraps the last state
is kept until `/reload` (which resets the ring). Older companions that never
wrote a heartbeat are still accepted while `online = true`. It compares
`TP.version` to `addon_latest` and its TOC `## Interface` to `GetBuildInfo()`,
and shows a chat/Settings update notice. Without the companion it shows a browser warning banner and a chat
warning (both can be disabled with the **Companion warning** setting or
`/tradepost warning off`) and disables live-only options; local scans, central
data, the browser, watchlist and Auctionator bridge still work. `/tradepost
companion` prints detection diagnostics.

The data addon is a login-time baseline and is refreshed on startup, every 30
minutes. The 5-minute live data rides the ring.

See [protocol.md](protocol.md) for the payloads and slot rules.

## Metadata backfill

The optional Advanced/Admin backfill is off by default; normal installs do not
carry item details. When enabled, it collects full tooltip text and
`C_Item.GetItemStats` for every known item in 500-item batches. It runs at most
once per day when enabled (manual start/force overrides), skips the client's
"Retrieving item information" placeholder, uses item links captured by
TradePost's own auction-house scan (`GetReplicateItemLink`), requests uncached
item data by ID, and retries equipment whose stats are not cached yet.
`ITEM_DATA_LOAD_RESULT` is queued and drained by the metadata ticker, so a
loaded item is collected immediately without blocking the event handler or
waiting for the next retry pass. The
Auctionator bridge is display-only and is not part of metadata collection. The
companion uploads changed details and acknowledges batches through the 16
`TradePost_Ack_XX` slots. The website renders the text lines and stats in the
hover card; `GET /v1/items/missing-details` drives the next pass.

## Non-auction item sources

The addon passively observes obtainable items during normal play without extra
scanning or requests:

- **Merchants:** `MERCHANT_SHOW`/`MERCHANT_UPDATE` records vendor stock with the
  vendor NPC name, zone and gold **vendor buy price** (`kind = vendor`, source
  `price` in copper; extended-cost/currency purchases omit the money price).
  Basic item metadata now also includes `vendor_price` (the gold a vendor pays
  the player when selling the item), encoded as the 6th field of the compact
  `TRADEPOST_ITEMS` entry (old 5-field entries still decode).
- **Quests:** quest detail/complete/reward frames and loaded quest-log entries
  record reward and choice items with the quest title (`kind = quest`, note
  `reward`/`choice`).
- **Professions:** legacy/manual trade-skill windows, `C_TradeSkillUI` recipe
  lists and (when installed) read-only `OneForAll_API` recipe data record crafted
  outputs with the profession and recipe name (`kind = craft`).
- **Loot:** loot window items record the target/instrument/zone (`kind = loot`).

Observed items are cached in `TRADEPOST_ITEMS` for basic metadata (including
vendor sell price) and their source hints in compact `TRADEPOST_ITEM_SOURCES`
records (7 fields including price, optional canonical source ID and craft
reagents; max 8 per item). Observed non-auction items
also get full metadata automatically: a small asynchronous queue calls the
existing `MetaCollect` parser and stores results in `TRADEPOST_ITEM_DETAILS`
(batched max 4 items per tick, pending retries on item-load events), so their
tooltip lines, stats, item level, bind/slot/armor/damage etc. upload like AH
metadata without enabling the bulk admin backfill. The companion attaches
sources to items/details/batches; the server stores sources additively in
`item_sources` (up to 16 validated hints per item, non-zero price updates win)
and metadata in `items`. No price key or market row is created for a
source-only item. Search includes metadata-only items that have at least one
source hint (synthetic key `i:<id>`, `on_auction = false`, price/stock zero),
while price/stock filters still apply only to auction items. The website shows
**AH buy**, **Vendor sell** and **Vendor buy** prices plus full metadata and a
"Where to get it" block (vendor lines include prices) for these items; items
that also trade on the AH show both. Admin full metadata sync can still enrich
all known items because its queue walks `TRADEPOST_ITEMS` IDs.

## Website and API

The website is embedded in the server binary; there is no separate frontend
build.

- Search by name, item ID or exact key, including non-auction items with source
  hints; filters for quality, class, subclass, inventory type, item level,
  required level, price, stock, and structured stats/resistances; page size 50;
  sort by price/name/ilvl/quality/scanned in either direction.
- Text-only hover cards with the full tooltip, stats, bind, slot, vendor price,
  max stack and current price. No item images are rendered.
- History: 12 h at 1-minute, 7 days at 15-minute, all time hourly.
- Market comparison, per-character watchlist, one-time login code, and the live
  contributor count.
- Public API under `/v1/`; see [web.md](web.md) and [server/README.md](../server/README.md).

## Multi-character support

- Scans, local data, the central data addon, watchlists and login codes are
  per character and market.
- The addon publishes the active character's market in
  `TRADEPOST_ACTIVE.market`; the companion selects that market's snapshot for
  the live ring. Switching characters switches the live market after the next
  SavedVariables flush (normally under a minute, at most a few minutes).
- The website keeps all markets and lets you switch; the watchlist is per
  character.

## Security and privacy

- The companion receives a random client ID and bearer token at enrollment.
  Ingest is authenticated, rate-limited and deduplicated by scan checksum.
- A separate `/v1/auth/code` one-time code links a character to a website
  session for the watchlist; the session is an HttpOnly cookie. No password is
  ever used.
- Uploads contain auction prices, quantities, listings, timestamps and item
  metadata. They do not contain character names, account names or Battle.net
  identifiers. The character name is stored only if you log into the website.
- The dashboard binds to `127.0.0.1` and is not exposed to the network.
- No automation, no Auctionator database writes, no monetization.

## Deployment

The production service is `https://tradepost.b4b0.de`:

- Image: `ghcr.io/babo96/tradepost-server` (GitHub Actions, `sha-<short>` tags,
  `develop` on `main`).
- Runtime: Argo CD app `tradepost` with a Postgres 18 StatefulSet, an API
  Deployment, a Traefik Ingress and cert-manager.
- Manifests live in the external `homelab-argo` repository under `tradepost/`.

See [deploy/README.md](../deploy/README.md) and
[server/README.md](../server/README.md) for local development and self-hosting.
