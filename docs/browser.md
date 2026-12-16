# In-game price browser design notes

> The browser is implemented in `addon/TradePost/Browser.lua`; this page keeps
the original design notes and virtual-list rationale. Current features are in
[`addon/TradePost/README.md`](../addon/TradePost/README.md).

A minimal icon, similar in spirit to the Dungeon Journal button, opens a
searchable auction-data window fed by the same local/live/central sources as
the tooltips.

## Current additions

- **Auction House tab:** `AuctionTab.lua` adds a native **TradePost** tab in the
  Auction House frame beside the Blizzard tabs (and OneForAll's fallback tab)
  that embeds the same browser in a full-panel `ahtab` mode. It hides the inner
  standalone title/close chrome, fills the AH content panel at scale 1, and
  reflows the search/filter rows, full-width list, scrollbar, columns, menus
  and footer to the panel size (recalculated on resize). It uses
  `LibAHTab-1-0` when available and otherwise Blizzard's
  `AuctionHouseFrameDisplayModeTabTemplate`; selecting another tab hides it,
  closing/reopening the AH reuses it.
- **Fuzzy full-text search:** a persisted **Fuzzy** checkbox next to the search
  box matches item names plus all tooltip/description lines from
  `TRADEPOST_ITEM_DETAILS` (all whitespace terms in any order). Category and
  other filters are applied first, and lowercased searchable text is cached per
  item ID and only rebuilt when item details change, keeping typing responsive.
  Unchecked search remains the original name/item-ID/key search.
- **Normal AH search fuzzy:** `AHFuzzy.lua` adds a **Fuzzy** checkbox next to
  Blizzard's Buy-tab search box (`ahFuzzy`). A checked non-empty search sends an
  empty browse query for the current category/filters, filters
  `BrowseResultsFrame` rows locally with the same cached item-text index, and
  auto-requests remaining browse pages (client cap ~7000 rows). Raw Blizzard
  results remain intact; disabling the box or searching empty passes through
  untouched and unchecking re-runs the normal search.
- **Typography and layout modes:** the standalone browser (`/tradepost`,
  minimap button) keeps its 640x640 window with normal Auction House-sized WoW
  font objects, single-line row names and a single-line footer status. The
  TradePost Auction House tab uses a distinct full-panel `ahtab` layout that
  fills the AH content panel at scale 1 with AH-sized text and responsive
  columns/rows. The OneForAll plugin page keeps the compact original
  typography and 640x640 layout unchanged. Detaching from the Auction House
  tab or OneForAll restores the standalone window metrics.
- **Quality and class dropdowns:** Quality is a dark/gold dropdown menu with
  **Any quality** plus the client quality names instead of a click-cycle button.
  The Class control is a single cascading picker: its menu lists **Any class**
  plus only classes that currently have items in the browser data and a client
  class name; hovering a class with available item subclasses opens the flyout
  with **Any subclass** plus only subclasses that have items and a client
  subclass name. Selecting a subclass sets class + subclass and shows both in
  the button label (`Class: Weapon — One-Handed Axes`); clicking a class clears
  the subclass. There is no separate Subclass button/menu. Obsolete classes or
  subclasses without items are hidden; if no items resolve to a class, only the
  **Any class** row is shown. Menus are child frames of the browser
  (scaled/moved when embedded), close on outside click/Escape/hide/embed
  changes, and the Quality and Class menus are mutually exclusive.
- **Item level bounds:** min/max item level filtering ignores items whose item
  level is unknown/zero whenever either bound is active, so generic `:0` keys
  cannot leak level-60 items into a max-level filter.

## Original implementation (0.1.0)

- Minimap TradePost button; left click toggles the window, `/tradepost browse` also works.
- Search by item name or item ID, live filtering while typing.
- Columns: item (quality colored), price, age, quantity, and source marker
  (`R` live ring, `C` central snapshot, `L` local scan).
- Sort cycle: name → price → age. The choice is stored as `browserSort`.
- Mouse wheel and scrollbar over a fixed pool of 16 rows.
- Hover shows the normal item tooltip (including the TP price line); shift
  click inserts the item link into chat.
- Market is the current character market (`eu:<ruleset>:<house>`), refreshed
  whenever the window opens.
- Item names/icons/quality come from the client item cache and are persisted
  in `TRADEPOST_ITEMS`; uncached items show `Item #<id>` and are resolved in
  the background. No extra server round trip or data-addon size is needed.

Known limits:

- Rows are merged from local/live/central at open time; a scan while the window
  is open is visible after closing and reopening (or `/reload`).
- Gear rows show the item ID and price of the specific `g:<id>:<ilvl>` key, but
  the tooltip uses the base item link, not the exact bonus/ilvl variant.
- No market switch button yet; the window follows the character's market.

## Entry point

Two options, in order of preference:

1. **Addon compartment icon** (`AddonCompartmentFunc`): the official small icon
   next to the minimap. No custom minimap math; the icon can use
   `Interface\AddOns\TradePost\Media\icon` (a custom 32×32 TGA).
2. **Minimap button** with a saved position, for clients/addon managers where
   the compartment is not available. Left click toggles the browser, right
   click opens settings. **Shift-drag** moves it around the minimap and stores
   the angle in `minimapAngle`; **shift-right-click** hides it and sets
   `minimap = false`. Restore it with `/tradepost minimap` or the "Minimap
   button" checkbox in Options → AddOns → TradePost.

The icon opens `TradePostBrowser`; a second click or Escape closes it.

## Window

Minimal, not a full AH replacement:

- title + market selector (`eu:pve:horde`, `eu:pve:alliance`,
  `eu:pve:neutral`)
- search box (item name or item ID)
- list: icon, name, item level for gear, unit price, age, supply, source marker
- sort by price/name/age; filter equipment/commodities
- click a row to show the normal item tooltip with the TP/Auctionator price
- optional “watch” button (pins, phase 2 web UI)
- status line: snapshot version, live seq, last update

## Data needs

The addon can already iterate the local/live/central price keys. To search by
**name**, it needs item metadata:

- during a scan, collect `itemID`, `name`, `icon`, `classID`, `subClassID`,
  `quality` for each unique item
- upload metadata once (new `items` batch in the ingest payload or a separate
  `/v1/items` endpoint)
- server stores `items` and includes metadata in the base snapshot (or the
  companion writes a compact `TradePost_Data/Items.lua`)
- addon builds a search index on login from the snapshot; unknown items fall
  back to `C_Item.GetItemInfo` + `RequestLoadItemDataByID`

For 9–10k keys, a plain Lua array of `{id, name, icon, class, quality}` is
~500 KB; acceptable for the data addon. Lazy name loading is the fallback if the
snapshot grows.

## Virtual list

Do not create one row per item. Build a simple virtual list:

- keep a filtered array of keys
- render ~20 visible rows in a scroll frame
- update rows on scroll/search

This keeps the window cheap with 10k+ entries.

## Phases

1. Addon-side browser over local + central/live data, icon + search by item ID.
2. Item metadata in the snapshot → search by name.
3. Pins/watchlist from the web UI.
4. Price history sparkline (daily snapshots).
