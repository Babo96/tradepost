# TradePost (addon)

Auction house prices and tooltips for **WoW Forever**, with market-aware
filters, history, a watchlist, and a text-only item card.

## Companion required for full functionality

TradePost uses a small local companion (Linux/Windows) to fetch crowd-sourced
prices, keep the live price ring fresh, sync the watchlist, issue web login
codes, and run the optional metadata backfill.

Download and run it from:

https://github.com/Babo96/tradepost

The companion installs the generated `TradePost_Data` addon, the ring/auth
slots, and a tiny `TradePost_Companion` status addon with `online`, `updated`
and `heartbeat` fields plus the latest addon release
(`addon_latest`/`addon_url`). The companion refreshes the heartbeat every 60
seconds while running and also writes `online`/`heartbeat` into the current and
next live ring slots (plus an offline marker on a clean stop), independent of
server sync. WoW keeps the loaded status table in memory, so the addon uses
newly loaded `TradePost_Data_XX` ring slots for in-session detection: a fresh
ring heartbeat keeps the companion running, an absent heartbeat becomes stale
after 5 minutes, and a stale/offline login snapshot can be replaced by a fresh
ring marker. If rings are disabled or the ring payload has no heartbeat fields
(older companion), the loaded status snapshot is trusted for the session.
After the ring wraps (`/reload`), live prices and ring heartbeat updates stop
until reload; the last detected state is kept without a false stale warning.
Older companion builds without a heartbeat are still accepted while
`online = true`.
The addon warns in chat and Settings when a newer release is reported, or when
its TOC `## Interface` is older than the client.

If the companion is missing, offline or stale, the addon:

- shows a warning banner in the auction browser (embedded in OneForAll or
  standalone) and prints a chat warning at login; both can be disabled with the
  **Companion warning** checkbox in Settings or `/tradepost warning off`,
- disables the live ring, web login and metadata options in Settings,
- keeps local scans, the browser, the watchlist, the Auctionator bridge and
  tooltips from any installed central data pack working.

`/tradepost companion` prints companion detection diagnostics (state, effective
heartbeat age, whether the status addon is loaded).

The configured market is only a fallback: the active character's region,
ruleset and faction choose the live market automatically. The ruleset comes
from `C_GameRules.IsGameRuleActive` (`PvPRuleset`/`RPRuleset`/`HardcoreRuleset`),
with the realm-name suffix (`PvE`/`PvP`/`RP`/`RP-PvP`/`Hardcore`) and
`/tradepost ruleset` as fallbacks. Horde/Alliance and PvP/PvE alts are
supported.

## Commands

```
/tradepost            open settings
/tradepost browse     open the item browser
/tradepost oneforall  open the browser in OneForAll's plugin page
/tradepost scan       scan the auction house
/tradepost backup     backup scan (on|off|scan)
/tradepost trend      tooltip 24h change (on|off)
/tradepost alert ...  local price alerts (above|below, clear)
/tradepost alerts     list local price alerts
/tradepost login      request a website login code (companion)
/tradepost watch ...  local watchlist
/tradepost meta ...   metadata backfill (companion, admin)
/tradepost warning    companion warning (on|off)
/tradepost companion  companion detection diagnostics
/tradepost help
```

## OneForAll plugin

When [OneForAll](https://www.curseforge.com/wow/addons/oneforall) is installed
and enabled, TradePost registers a page named **TradePost** in OneForAll's
**3rd party plugins** tab (the jigsaw tab at the right end of its tab bar). The
auction browser is embedded directly in the OneForAll window page body and
scaled to fit while keeping its 640x640 layout and compact typography.
`/tradepost oneforall` opens that page; the minimap button and `/tradepost
browse` open the browser standalone (or detach it from the OneForAll page if
it is currently embedded). The standalone browser uses normal Auction
House-sized text in its 640x640 window; the Auction House tab has a separate
full-panel layout described below. The OneForAll plugin page keeps the compact
look and 640x640 layout. Detaching from OneForAll restores the standalone
window.

Without OneForAll, or while OneForAll is disabled, TradePost behaves exactly as
before and the standalone browser keeps working. OneForAll plugins cannot add
their own tab or an Auction House tab; the page lives in the plugin tab that
OneForAll provides.

The integration only calls OneForAll's public `OneForAll_API` (version 1).
No OneForAll code is copied or modified, and its private tables, frames and
saved variables are never touched. `OneForAll` is listed in `## OptionalDeps`
so it loads first when enabled.

## Languages

The addon ships with English (enUS), German (deDE) and Simplified Chinese
(zhCN) strings. Every other locale falls back to English. Technical
identifiers, item keys, slash commands, addon names and source markers stay
untranslated. Type `/tradepost help` to see all commands in your client
language.

Item names in the game come from the client's own item cache and are therefore
in the client language. The companion uploads that locale (`TRADEPOST_EXPORT.locale`)
with its item metadata, so the website can show localized item names for all
WoW locales in the visitor's browser locale, falling back to English. The
website UI itself is available in English, German and Simplified Chinese.

## Scanning

The primary scan uses the client's full replicate list
(`C_AuctionHouse.ReplicateItems`). The client allows one full scan per 15
minutes for all addons together, and a request made during that cooldown is
dropped without an error. TradePost therefore retries every minute for up to
15 minutes while the auction house is open, and harvests any late answer even
when another addon's request produced it. `/tradepost status` shows which
source produced the last scan.

An optional browse-based backup scan can run in parallel. It is **off by
default**; enable it with `/tradepost backup on` or run one with
`/tradepost backup scan`. It pages through the AH with
`C_AuctionHouse.SendBrowseQuery` + `RequestMoreBrowseResults` (the
Auctioneer/Auctionator incremental technique), aggregates
`minPrice`/`totalQuantity`/`totalNumAuctions` per item key, and commits only if
the replicate scan did not succeed. A single browse query only returns 15 pages
(7,500 rows), so the crawler queries every item class separately and splits a
capped class into subclasses; a partition that is still capped aborts the
commit instead of storing a partial market. While it crawls it unregisters the
Blizzard browse-result events on `BrowseResultsFrame` so the Buy list does not
churn; a small non-blocking progress panel sits below the auction house and no
overlay is shown.

## Scan share

Full scans use the client's replicate list and can wait for the shared
15-minute throttle. With many contributors that is wasteful, so **Scan share**
in Settings (or `/tradepost share N`) can switch to a fractured scan:

- `1` (default, right end of the slider): full `C_AuctionHouse.ReplicateItems` scan.
- `2` ... `1000`: browse-page crawl of a weighted slice.

The unit list is built from the local prices and the central data pack, not
from a fixed class list: each unit's weight is its number of item keys, and
classes with at least 8% of the market are split into subclasses. Shards use a
longest-processing-time style balance, so every player's shard covers roughly
the same number of keys. The slice comes from the install id, market and
current hour, so different players read different units and the slice rotates
hourly. Below the number of units, only a hash-selected subset of a unit's
items is kept.

The server suggests a share from the number of players who scanned the market
in the last 24 hours (`active / 20`, snapped to the slider steps) and the addon
follows it while `scanShareManual` is false. Moving the slider stores a manual
override; `/tradepost share auto` clears it.

A browse row is the complete aggregate for one item key, so a sliced scan
stores correct prices and quantities for the items it covers. Fractional
shares never request a full replicate, so they do not consume the shared
15-minute throttle.

Segmented (browse) scans are invisible in the Auction House: while crawling
they suppress the Blizzard browse-results events, so the Buy/Auctions/Sell
tabs and the Auctionator tabs stay usable and keep showing their current list.
Searching or changing category/filters (including an Auctionator browse
query) pauses the crawl, keeps the pages already read, and leaves the player's
new results untouched. On normal completion the suppressed events are
re-registered and the original search is restored only when the Blizzard browse
results frame is visible; otherwise the current tab stays as-is.

## Tooltip trend

Every local price write keeps a tiny daily snapshot per market/key in
`TRADEPOST_DB.trend`. When the day rolls over, the previous price becomes the
comparison and item tooltips append `24h: +5.2%` in green, red or neutral.
The setting is on by default; disable it with **Tooltip trend** in Settings or
`/tradepost trend off`. Entries older than two days are pruned, so the table
stays small.

## Browser filters

The browser reads the same local/central/live sources and adds filters on top
of the search: quality, class/category, subclass, item level range, price range
(gold), in stock and has stats. Every sort key (name, price, age, quality, item
level) supports ascending and descending order through the sort-direction
button. The virtual row list is unchanged, so filtering stays responsive
without a server dependency.

**Quality and class dropdowns:** Quality opens a warm dark/gold dropdown menu
with **Any quality** plus the quality names instead of cycling on click. The
Class control is a single cascading picker (there is no separate Subclass
button or menu): the class menu lists **Any class** plus every available class,
hovering a class with available subclasses opens its flyout on the right (with
**Any subclass** at the top), and selecting a subclass sets both filters at
once. The class button label shows the full selection, e.g.
`Class: Weapon — One-Handed Axes`. Clicking a class selects it with any
subclass; clicking **Any class** clears both. Classes and subclasses are
derived from the items currently in the browser: obsolete/unknown IDs and
classes/subclasses without items are hidden (if no items resolve to a class,
only **Any class** is shown). Menus close on selection, clicking outside,
Escape, browser hide, and embedding changes; the Quality and Class menus are
mutually exclusive.

Item level filters require a known positive item level whenever a min or max
bound is active, so generic `:0` item keys no longer leak high-level items into
a max-level filter.

**Fuzzy** (checkbox next to the search box, persisted as `browserFuzzy`): when
checked, the search matches the item name **and the full item text** (tooltip
and description lines from `TRADEPOST_ITEM_DETAILS`). All whitespace-separated
terms must occur in the text (any order, case-insensitive). For example,
filter **Class: Consumable — Food & Drink**, check **Fuzzy** and
search `mana` to find all drinks whose tooltip text restores mana. Unchecked
search keeps the original name/ID/key matching. For speed it applies the
category/quality/price filters first, caches the lowercased searchable text per
item ID, rebuilds only when the item details change, and skips indexing for
empty queries or when Fuzzy is off.

## Auction House tab

A native **TradePost** tab is added to the Auction House screen next to the
Blizzard tabs (and OneForAll's fallback tab). Selecting it embeds the same
auction browser in a full-panel layout that fills the window's dark/gold
content panel at scale 1: the redundant inner title/close chrome is hidden,
the search and filter rows span the panel width, the item list and columns use
the full panel width, and the footer status/warning banner sit along the
bottom. The layout recalculates when the content panel is resized, and
dropdown menus/submenus stay inside the panel bounds. Text uses normal Auction
House sizing, and the dark/gold palette is kept. Clicking a Blizzard or other
addon tab switches away and hides the TradePost content; closing and reopening
the AH reuses the same page/tab. When `LibAHTab-1-0` is loaded
(Auctionator/TSM-style tab management) it registers through that public API;
otherwise it uses Blizzard's own `AuctionHouseFrameDisplayModeTabTemplate`.
The Fuzzy search checkbox is available in the standalone browser, OneForAll
plugin page and the new Auction House tab.

### Fuzzy in the normal Auction House search

A compact **Fuzzy** checkbox also sits next to Blizzard's normal Auction House
search box (Buy tab, persisted as `ahFuzzy`). When checked, a non-empty search
rewrites the Blizzard browse query to an empty search string (keeping the
selected category, level and filter selection) so the client returns the whole
category, then filters the rows locally by item name + tooltip/description text
with the same cached text index. Matching terms are all required, in any order,
case-insensitive; numeric item IDs still match. The filtered rows feed
Blizzard's own result list, so hover/click listings and buying work normally.
More browse pages are requested automatically until the category result set is
complete (client cap ~7000 rows / 15 pages; narrow the category if All Items is
truncated). Unchecking re-runs the normal server-side name search. Without the
checkbox or with an empty query, all Blizzard search calls pass through
untouched.

## Price alerts

Local alerts live in `TRADEPOST_ALERTS` per market/key and never call the
website API:

```
/tradepost alert 2589 below 10       # i:2589 at or below 10 gold
/tradepost alert g:1234:45 above 2.5 # by exact key, decimal gold allowed
/tradepost alert clear 2589
/tradepost alerts                    # list with current local price/state
```

After each scan commit the current local price is compared. The condition
triggers once when it becomes true (chat message plus a sound when available)
and resets when it becomes false, so it does not spam. Rows with an alert show
a ▲/▼ marker in the browser and the item tooltip lists the threshold.

Browse queries populate the auction house result list by design. While a
fractured or backup crawl runs, TradePost shows a small, mouse-transparent
status panel below the auction house window (`unit 3/8 · 1,240 keys`). It never
covers or blocks the auction house. Searching, changing category or filters
**stops the crawl**: the pages already read are stored, the panel disappears,
and the previous search is not restored over your new one. A **Full** scan
uses `ReplicateItems` and is silent already.

## Metadata and non-auction item sources

Normal users always sync **basic item metadata** (name, quality, class,
subclass, icon, and vendor sell price) for items they have seen. In addition,
the addon passively records **where non-auction items come from** while you
play: merchant stock (vendor + zone + gold **vendor buy price**), quest
reward/choice items (quest title), profession recipe outputs (profession +
recipe), and looted items (target/zone), stored compactly in
`TRADEPOST_ITEM_SOURCES` (7 fields incl. price, an optional canonical source
ID: instance ID for dungeon/raid loot, NPC ID for vendors, quest ID, or recipe
ID, and optional craft reagents `itemID:qty,...`; max 8 hints and 12 reagents
per item). Observed
non-auction items also get full metadata (item level, bind/slot, stats, tooltip
lines, vendor sell price) cached in `TRADEPOST_ITEM_DETAILS` through an
asynchronous batched queue. These hints and metadata are uploaded by the
companion with item metadata and shown on the website search with **AH buy**,
**Vendor sell**, **Vendor buy** prices, metadata, and a **Where to get it**
hint. No extra configuration is required; source collection never writes prices
or auction rows.

Bulk tooltip/stat metadata for **all** AH items remains opt-in under
**Advanced / Admin** (`TRADEPOST_META_BATCH`/admin queue); acknowledged batch
details are pruned from SavedVariables. When admin full sync is enabled,
observed non-auction items are already collected and skipped by the backfill
queue.

### Fetching missing localized names/metadata (admin)

Items uploaded by players in one client language can lack names and metadata
for other languages. On an admin client in the target language:

1. `/tradepost meta missing refresh` asks the companion for the server's
   missing-item list for this client locale; wait a few seconds.
2. `/reload`, then `/tradepost meta missing`. The addon queues the IDs from
   `TRADEPOST_DATA.meta_ids` and fetches names, tooltips, stats and traits via
   `C_Item`/`C_TooltipInfo` in the client's language; the companion uploads
   them and the server stores the name under `items.names[<locale>]`.
3. Run `/reload` again and repeat with `/tradepost meta missing refresh` for
   the next batch (or the same command after the data addon refreshes).

The feature requires **Advanced / Admin → full metadata sync** and a connected
companion. Existing `meta_ids` can be queued directly with `/tradepost meta
missing` after `/reload`.

Loot observed inside a party/raid dungeon or raid instance is recorded with
`note = "dungeon"`, the instance name as zone and its canonical instance ID,
enabling the website's localized **Dungeon / raid** picker (canonical
instance-ID filter, with legacy name-only entries kept for older uploads).
Recipe reagents are collected from `C_TradeSkillUI.GetRecipeSchematic` /
`GetRecipeInfo` (or legacy `GetTradeSkillReagent*` / `GetCraftReagent*`) and
uploaded with craft sources so the website can show a craft cost. Tooltip
details are uploaded in the client's locale alongside `TRADEPOST_EXPORT.locale`;
the server keeps localized details per locale while English stays the canonical
fallback.

When the server reports stale coverage units, the companion writes compact
`focus` entries into `TRADEPOST_COMPANION`; fractured scans prioritize those
class/subclass units instead of the blind rotating slice (`/tradepost` shows
`coverage-prioritized`).

## Data addon

`TradePost_Data` is generated by the companion (all known markets). A static
data pack can also be downloaded from the server, but live updates require the
companion.

## Branding

The TradePost mark is an original asset, not a Blizzard texture. The vector
source and 512px export live in `assets/`; the game uses the 32×32
`Media/icon.tga` through the TOC `## IconTexture` and the minimap button.

## License

MIT.
