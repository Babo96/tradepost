# Website and API

The website is served by the same Go API at:

```
https://tradepost.b4b0.de/
```

It is embedded in the server binary (`server/internal/api/web`), so there is no
separate frontend build or static host. The interface follows the browser
language: English, German (Deutsch) and Simplified Chinese (简体中文), with
English fallback. A language selector in the header overrides the browser
locale and persists in `localStorage` (`tradepost-locale`). Item names are
requested in the selected WoW locale (all WoW locales supplied by companion
clients: English US/UK, German, French, Spanish ES/MX, Portuguese BR/PT,
Italian, Russian, Korean, Simplified/Traditional Chinese, Polish, Czech, ...)
and fall back to English per item.

The website reads the same crowd-sourced data as the in-game addon. A player's
companion uploads scans and item metadata (including vendor prices/source hints
and full metadata for non-auction items observed during play); the server
aggregates them; the site shows the shared prices, history, metadata and
non-auction items with where-to-get and vendor price hints. The website does not
need the companion itself.

## Downloads

<https://tradepost.b4b0.de/download/> links to the latest GitHub release assets:

- Windows companion (`tradepost-companion-windows-amd64.zip`),
- Linux companion (`tradepost-linux-amd64.tar.gz`),
- addon only (`TradePost-addon.zip`).

The links use stable release aliases, so they always point at the newest release.
The companion installs the addon and data pack; the addon-only zip is for
CurseForge/WoWUI or manual installs.

## What you can do

- Pick a market (for example `eu:pve:horde`, `eu:pvp:alliance`).
- Search by item name (in any locale stored for the item), item ID or exact key
  (`i:2589`, `g:12345:70`). Results show the item name in your browser locale,
  falling back to English when that translation is not available yet.
- Filter by quality, class, subclass, inventory type, item level, required
  level, price, stock, **Auction house** (`Any` / `On AH` / `Not on AH`),
  **Dungeon / raid** (pick a specific dungeon/raid seen in party/raid
  instance loot; entries use canonical instance IDs and localized names, with
  legacy name-only entries kept for older uploads),
  structured stats/resistances, and **Item properties**: bag slots, what an
  item restores (mana or health) with an amount range, and tooltip text. The
  single Class picker mirrors the in-game
  browser: hovering a class with subclasses opens a subclass flyout, and the
  selected class and subclass share one label. Only classes and subclasses
  with items in the current market are listed (from `/v1/facets`); if that
  lookup is unavailable the picker falls back to all known classes.
- Page through 50 results at a time and sort by price, name, item level,
  quality or scan time, in ascending or descending order.
- Hover or click a row for a text-only item card with the full tooltip lines,
  stats, traits (bag slots, restore amount, duration), bind, slot, item level,
  required level, vendor price, max stack and current price. No item images are
  rendered.
- Search also includes **non-auction items** discovered by players from vendors,
  quest rewards/choices, professions and loot, with their metadata (stats,
  tooltip lines, item level, bind/slot, etc.).
- Results show **AH buy** (current lowest auction house price), **Vendor sell**
  (gold you receive selling to a vendor) and **Vendor buy** (lowest NPC vendor
  price when known) columns; missing values show `—`. Non-auction rows keep a
  `Not on AH` / source hint and still show vendor prices. AH prices carry a
  confidence badge (`High confidence`, `Medium confidence`, `Low confidence`,
  `Stale price`, `No price data`) based on freshness and supporting
  listings/samples; the same signal appears in the hover card and detail pane.
- Hover cards and the detail pane use the same explicit **AH buy / Vendor sell /
  Vendor buy** labels and list all known sources with vendor prices
  (`Sold by Name — price — zone`, quests, crafted profession/recipe, loot).
  Crafted items with known reagents show a **Craft cost** block listing each
  reagent (localized name, quantity, unit/line total) and the total cost; when
  a reagent has no price the row shows `no price` and the block notes how many
  prices are missing. Craft costs are priced from the selected market.
  Price/stock filters apply only to auction items.
- Saved searches live in the browser (`localStorage`, key
  `tradepost-saved-searches`): **Save current** stores the current query,
  market, filters and sort under a name; picking it from **Saved searches**
  restores the whole view and runs the search; **Delete** removes it. Nothing
  is uploaded to the server.
- View 12-hour (1-minute), 7-day (15-minute) and all-time (hourly) history.
- Compare the latest price across markets.
- Keep a per-character watchlist, optionally logged in with a one-time code.
- See the live contributor count in the header.
- Download the addon or a companion from the [downloads page](https://tradepost.b4b0.de/download/).

The filter panel collapses on narrow screens; the pager and hover card work on
mobile.

## Stats and resistances

The filter sends the client's structured `C_Item.GetItemStats` keys. The site
accepts a comma-separated list with AND semantics:

```
stats=KEY[:MIN[:MAX]],KEY2[:MIN[:MAX]]
```

Examples:

```
stats=ITEM_MOD_STAMINA_SHORT:10
stats=ITEM_MOD_STAMINA_SHORT:10,ITEM_MOD_INTELLECT_SHORT:5
stats=RESISTANCE2_NAME::20
```

Keys exposed in the UI:

- **Primary:** `ITEM_MOD_STRENGTH_SHORT`, `ITEM_MOD_AGILITY_SHORT`,
  `ITEM_MOD_STAMINA_SHORT`, `ITEM_MOD_INTELLECT_SHORT`,
  `ITEM_MOD_SPIRIT_SHORT`
- **Combat:** `ITEM_MOD_SPELL_POWER_SHORT`, `ITEM_MOD_SPELL_HEALING_DONE_SHORT`,
  `ITEM_MOD_SPELL_DAMAGE_DONE_SHORT`, `ITEM_MOD_ATTACK_POWER_SHORT`,
  `ITEM_MOD_CRIT_RATING_SHORT`, `ITEM_MOD_HIT_RATING_SHORT`,
  `ITEM_MOD_DEFENSE_SKILL_RATING_SHORT`, `ITEM_MOD_DODGE_RATING_SHORT`,
  `ITEM_MOD_PARRY_RATING_SHORT`, `ITEM_MOD_BLOCK_RATING_SHORT`,
  `ITEM_MOD_EXPERTISE_RATING_SHORT`, `ITEM_MOD_RESILIENCE_RATING_SHORT`,
  `ITEM_MOD_MANA_REGENERATION_SHORT`, `ITEM_MOD_HEALTH_REGEN_SHORT`
- **Resistances:** `RESISTANCE0_NAME` (armor), `RESISTANCE1_NAME` (holy),
  `RESISTANCE2_NAME` (fire), `RESISTANCE3_NAME` (nature),
  `RESISTANCE4_NAME` (frost), `RESISTANCE5_NAME` (shadow),
  `RESISTANCE6_NAME` (arcane)

`has_stats=1` requires a non-empty stats object.

Stats come from item metadata collected from TradePost's own auction-house
scan; Auctionator is not required. Items whose stats were never captured are
not returned by a stat filter. Run `/tradepost meta force` in game for an
immediate full refresh after a scan.

## Item properties

Non-equipment traits captured in item metadata are exposed as friendly filters:

- `min_bag_slots`, `max_bag_slots`: bag capacity range.
- `restores=mana` or `restores=health`: items that restore mana or health.
  Combine with `min_mana` / `max_mana` or `min_health` / `max_health` for the
  restore amount range.
- `text`: case-insensitive substring match on the stored tooltip lines.

The generic `trait=KEY[:MIN[:MAX]],...` parameter on `/v1/items` accepts any
trait key (for example `trait=bag_slots:10`, `trait=mana_restore:100:500`).

Item metadata and search results include a `traits` object when known:
`{bag_slots, mana_restore, health_restore, duration_sec}`. The hover card and
detail pane show traits as chips (`Bag slots: 16`, `Restores 100 mana`,
`Duration: 20 sec`); unknown keys fall back to a humanised label.

## Data flow

1. The addon scans the auction house and the companion uploads the scan and
   item metadata.
2. The server queues the scan, aggregates 1-minute/15-minute/hourly buckets and
   stores the latest price.
3. The website reads `/v1/items`, `/v1/item/detail`, history and market
   endpoints directly. There is no second database for the site.
4. The companion writes the central `TradePost_Data` baseline (startup and
   every 30 minutes) and the 5-minute live ring deltas for the game. The
   website is independent of those local files.
5. The metadata backfill adds full tooltip text and stats for items the game
   client has cached. `GET /v1/items/missing-details` drives the next pass.

## API

```
GET /v1/meta
GET /v1/facets?market=eu:pve:horde
GET /v1/items?market=eu:pve:horde&q=linen&limit=50&page=1&locale=deDE
GET /v1/items?market=eu:pve:horde&quality=2,3&class_id=4&min_ilvl=30
GET /v1/items?market=eu:pve:horde&stats=ITEM_MOD_STAMINA_SHORT:10,ITEM_MOD_INTELLECT_SHORT:5
GET /v1/items?market=eu:pve:horde&has_stats=1&in_stock=1&sort=price&dir=asc
GET /v1/item/detail?market=eu:pve:horde&key=i:2589&locale=deDE
GET /v1/items/missing-details?market=eu:pve:horde&limit=500&force=0
GET /v1/items/missing-localized?locale=deDE&limit=20000
GET /v1/items?market=eu:pve:horde&dungeon_id=36&locale=deDE
GET /v1/items?market=eu:pve:horde&dungeon=Deadmines&locale=deDE
GET /v1/item/history?market=eu:pve:horde&key=i:2589&range=12h
GET /v1/item/markets?key=i:2589
GET /v1/live
POST /v1/auth/code
POST /v1/auth/redeem
GET /v1/auth/me
POST /v1/auth/logout
GET /v1/watch
PUT /v1/watch
```

`/v1/items` returns `{items,total,page,limit,market,query}`. Each item includes
the key, item ID, name, quality, latest price/quantity/listings/scan time,
`samples` and `confidence`, the optional metadata fields, and `has_details`. `name` is localized to the
`locale` query parameter (browser language, e.g. `locale=deDE`, `locale=fr-FR`,
`locale=koKR`) and falls back to English when that locale is missing. The
website passes the browser's locale with every item request.

`/v1/facets?market=<market>&locale=<locale>` returns the class/subclass IDs
that have at least one displayable item in that market as
`{market,classes:[{class_id,subclasses:[...]}],dungeons:[{id,name},...]}`.
`dungeons` lists canonical instance IDs with localized names from marked
dungeon/raid loot sources for that market (legacy rows use `id: 0`). The
website uses it to hide empty classes/subclasses in the Class picker and to
populate the **Dungeon / raid** picker; canonical choices send `dungeon_id`,
legacy ones send `dungeon`.

Filters:

| Parameter | Meaning |
| --- | --- |
| `q` | substring in any stored locale's item name, exact key, or item ID |
| `locale` | user locale for item names (WoW `deDE` or browser `de-DE`); defaults to English |
| `quality` | comma-separated quality IDs |
| `class_id`, `subclass_id`, `inventory_type` | numeric filters |
| `min_ilvl`, `max_ilvl`, `min_req_level`, `max_req_level` | numeric ranges |
| `min_price`, `max_price` | copper |
| `in_stock=1` | quantity > 0 |
| `dungeon_id` | canonical dungeon/raid instance ID; keeps items with a marked dungeon loot source `source_id` equal to it |
| `dungeon` | legacy dungeon/raid zone name; keeps items with a marked dungeon loot source in that zone |
| `stats` | comma-separated `KEY[:MIN[:MAX]]`, ANDed |
| `has_stats=1` | non-empty stats object |
| `min_bag_slots`, `max_bag_slots` | bag capacity range |
| `restores` | `mana` or `health` (restores > 0) |
| `min_mana`, `max_mana` | restore-mana range (with `restores=mana`) |
| `min_health`, `max_health` | restore-health range (with `restores=health`) |
| `text` | case-insensitive substring match on tooltip lines |
| `trait` | generic `KEY[:MIN[:MAX]],...` trait filter |
| `sort` | `price`, `name`, `ilvl`, `quality`, `scanned` |
| `dir` | `asc` or `desc`; omitted defaults to asc for price/name and desc for ilvl/quality/scanned |
| `page`, `limit` | 1-based page; limit max 200 |

`/v1/item/detail` returns the item metadata (`stats`, `traits`, `details`,
`details_version`) plus the latest price/quantity/listings/scanned/samples,
`confidence`, localized sources (including craft `reagents`) and `craft_costs`
priced for that market/locale. Details and traits follow the requested `locale` (stored in
`item_localizations`) with English fallback; source labels are localized via
`source_names` (for example dungeon names) and duplicate localized sources are
collapsed. Search results in `/v1/items` also include optional `traits` when
known and apply `text`/trait filters to the requested locale's details/traits
with English fallback. Item detail, history and stats endpoints accept the
same `locale` parameter and localize item `name`s with English fallback.

`/v1/items/missing-details` returns `{items:[ids],count}`; `limit` is capped at
2,000 and `force=1` returns every known item in the market.

`/v1/item/history` returns oldest-to-newest points with min/max/quantity/samples
and a `resolution` of `1m`, `15m` or `hour`.

`/v1/live` returns `{live_clients,window_seconds}`. The count is distinct
clients that requested a login code in the last 10 minutes; the companion
publishes a fresh code every 8 minutes.

The auth/watch endpoints are described in
[watchlist sync](watch.md). The server needs a companion bearer token only for
ingest and code creation; the read API is public.

## Limits

- Details and stats exist only for items the game client has cached. The
  backfill skips the "Retrieving item information" placeholder and retries
  uncached items on later runs.
- The companion writes the data addon on startup and every 30 minutes; the live
  ring carries the 5-minute updates. A new scan can take a few minutes to reach
  the in-game ring.
- The 16 metadata ack slots are progress reporting only; collection is not
  blocked by the slot budget. `/reload` resets the slots.
- A static data pack from
  `/v1/snapshot/<market>/data-addon.zip` gives static prices but no live
  updates and does not satisfy the companion check.
- The website session is per character; log in with another code to switch the
  watchlist.

See the [server README](../server/README.md) for the full API, worker and
schema details.
