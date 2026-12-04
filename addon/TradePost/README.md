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
slots, and a tiny `TradePost_Companion` status addon with an `online` flag and
the latest addon release (`addon_latest`/`addon_url`). The addon warns in chat
and Settings when a newer release is reported, or when its TOC `## Interface`
is older than the client. If the companion is not detected at login/reload,
the addon:

- prints a chat warning that not all functionality is available,
- disables the live ring, web login and metadata options in Settings,
- keeps local scans, the browser, the watchlist, the Auctionator bridge and
  tooltips from any installed central data pack working.

The configured market is only a fallback: the active character's region,
ruleset (PvE/PvP/RP/etc.) and faction choose the live market automatically.
Horde/Alliance and PvP/PvE alts are supported.

## Commands

```
/tradepost            open settings
/tradepost browse     open the item browser
/tradepost scan       scan the auction house
/tradepost backup     backup scan (on|off|scan)
/tradepost login      request a website login code (companion)
/tradepost watch ...  local watchlist
/tradepost meta ...   metadata backfill (companion, admin)
/tradepost help
```

## Scanning

The primary scan uses the client's full replicate list
(`C_AuctionHouse.ReplicateItems`). The client allows one full scan per 15
minutes for all addons together, and a request made during that cooldown is
dropped without an error. TradePost therefore retries every minute for up to
15 minutes while the auction house is open, and harvests any late answer even
when another addon's request produced it. `/tradepost status` shows which
source produced the last scan.

An optional browse-based backup scan can run in parallel. It is **off by
default** (it replaces the auction house browse list while it crawls); enable
it with `/tradepost backup on` or run one with `/tradepost backup scan`. It
pages through the AH with `C_AuctionHouse.SendBrowseQuery` +
`RequestMoreBrowseResults` (the Auctioneer/Auctionator incremental technique),
aggregates `minPrice`/`totalQuantity`/`totalNumAuctions` per item key, and
commits only if the replicate scan did not succeed. A single browse query only
returns 15 pages (7,500 rows), so the crawler queries every item class
separately and splits a capped class into subclasses; a partition that is
still capped aborts the commit instead of storing a partial market.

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

Browse queries populate the auction house result list by design. While a
fractured or backup crawl runs, TradePost shows a small, mouse-transparent
status panel below the auction house window (`unit 3/8 · 1,240 keys`). It never
covers or blocks the auction house. Searching, changing category or filters
**stops the crawl**: the pages already read are stored, the panel disappears,
and the previous search is not restored over your new one. A **Full** scan
uses `ReplicateItems` and is silent already.

## Metadata

Full tooltip/stat metadata is opt-in under **Advanced / Admin**. Normal users
do not collect it: `TRADEPOST_ITEM_DETAILS`, `TRADEPOST_META_BATCH` and the
metadata queue stay empty. Acknowledged details are pruned from SavedVariables.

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
