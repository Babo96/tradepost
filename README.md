<p align="center"><img src="assets/tradepost-icon.svg" width="96" height="96" alt="TradePost icon"></p>

# TradePost

**Crowd-sourced auction house prices for World of Warcraft: Forever.**

TradePost shows live market prices in your item tooltips, adds a searchable
in-game auction browser with watchlists and filters, and keeps a public price
history on the website. It works because everyone's auction house scans are
pooled together.

> **The more people use it, the better it gets.** A single client can only ask
> the auction house for a fresh full scan about every 15 minutes. TradePost
> merges scans from all players on the server, so prices refresh continuously
> instead of once per player.

[Website](https://tradepost.b4b0.de/) ·
[Downloads](https://tradepost.b4b0.de/download/) ·
[Latest release](https://github.com/Babo96/tradepost/releases/latest) ·
[Windows](#windows) · [Linux](#linux) · [Troubleshooting](#troubleshooting) ·
[Documentation](docs/README.md)

## Screenshots

| In-game browser | Auction House tab |
| --- | --- |
| ![TradePost standalone browser](assets/screenshots/browser.png) | ![TradePost Auction House tab](assets/screenshots/ah-tab.png) |
| **Tooltip prices** | **Class and quality pickers** |
| ![TradePost item tooltip](assets/screenshots/tooltip.png) | ![TradePost class picker](assets/screenshots/picker.png) |
| **Website search** | **Website item details** |
| ![TradePost website search](assets/screenshots/website.png) | ![TradePost item details](assets/screenshots/website-item.png) |

![TradePost companion dashboard](assets/screenshots/companion.png)

## What you get

**In game**

- **Live prices in item tooltips** — lowest price, quantity available, age and
  optional 24-hour trend.
- **A searchable auction browser** — open it with `/tradepost browse` or the
  minimap button. Search by item name or ID, use **Fuzzy** to search tooltip
  text, filter by quality, class/subclass, item level, price, stock and stats,
  and sort results.
- **A TradePost tab in the Auction House** — the same browser, laid out to fill
  the Auction House window like the normal Auctions page.
- **Fuzzy search in the normal Auction House** — optionally search item names
  and tooltip text on Blizzard's Buy tab.
- **Watchlist** — star items in the browser and keep them synced with your
  website watchlist.
- **Price alerts** — get a chat/sound alert when an item crosses a price you
  choose.
- **Non-auction item info** — vendor buy/sell prices and “where to get it”
  hints for items found from vendors, quests, professions and loot.
- **OneForAll plugin page** — optionally embed the browser in OneForAll's
  plugin tab.
- **Multi-character support** — Horde/Alliance, PvE/PvP/RP and alts are
  detected automatically.
- **English, German and Simplified Chinese** interface with English fallback.
- **Localized item names, tooltips and sources** — the website shows item
  names, tooltips and dungeon/source labels in your browser's language across
  WoW locales (contributed by players' clients), falling back to English; a
  header selector overrides the browser language. The site UI speaks English,
  German and Simplified Chinese, and can filter for loot in a specific
  dungeon or raid using canonical instance IDs.

**On the website** ([tradepost.b4b0.de](https://tradepost.b4b0.de/))

- Search auction and non-auction items with class, quality, level, price,
  stock, stat and **item property** filters (bag slots, food/drink that
  restores mana or health, tooltip text).
- See **AH buy**, **Vendor sell** and **Vendor buy** prices, plus full item
  tooltips, stats, vendor and source hints. AH prices carry confidence badges
  (`High` / `Medium` / `Low` / `Stale` / `No price data`) based on freshness,
  listings and accepted scans.
- Crafted items with known reagents show a **Craft cost** breakdown priced on
  the selected market.
- Save searches in your browser (query, market, filters and sort) and restore
  them from the **Saved searches** picker.
- Price history, market comparison, watchlist sync and live contributor count.
- A read-only admin console for operators.

## How it works

```
Your WoW client + TradePost addon
        │  local data files
        ▼
TradePost companion  ──HTTPS──►  https://tradepost.b4b0.de  ──►  website
        ▲                                      │
        └──── price data + 5-minute live updates
```

1. **You play normally.** When you open the auction house, the addon reads the
   auctions your client has (or asks for a scan, subject to the client's
   ~15-minute throttle) and stores them locally.
2. **The companion uploads the scan.** Prices, quantities, listings and item
   metadata are sent to the server. No TradePost account or email is needed;
   uploads contain no passwords, Battle.net account data or precise player
   location. Your active character name is used for website login and
   watchlist sync.
3. **The server pools everyone's scans** per market (region, ruleset and
   faction, e.g. `eu:pve:horde`) and builds price history.
4. **The companion sends fresh data back** into the game so tooltips, the
   browser and the website stay up to date.

### Do I need the companion?

Yes for the full experience. The companion runs quietly in the background
(Windows tray icon or Linux background process), talks to the server and keeps
live prices updated. The addon alone can be installed from CurseForge/WoWUI,
but without the companion it:

- shows a chat warning and a browser warning banner (both can be disabled with
  **Companion warning** in Settings or `/tradepost warning off`),
- disables live prices, website login and full metadata sync,
- keeps local scans, the browser, the watchlist, tooltips from a central data
  pack and the Auctionator bridge working.

TradePost does not modify Auctionator's database; the optional bridge only uses
its public display API.

## Windows

1. Download **`tradepost-companion-<version>-windows-amd64.zip`** from the
   [downloads page](https://tradepost.b4b0.de/download/) or the
   [latest release](https://github.com/Babo96/tradepost/releases/latest).
2. Extract it somewhere permanent, for example `C:\TradePost`.
3. Close World of Warcraft.
4. Run `tradepost.exe` (or `setup.cmd`). It starts in the notification area;
   left-click the tray icon for the dashboard (usually
   `http://127.0.0.1:8787`).
5. In the setup wizard, choose the folder that contains `_forever_` (for
   example `C:\World of Warcraft`), keep the default server, optionally change
   the fallback market and ring slots, then click **Install**.
6. Start WoW. **Restart the client once** after the first install so the new
   addon folders are found. Later addon updates only need `/reload`.
7. In game, open `/tradepost` for settings, or use the minimap button: left
   click opens the browser, right click opens settings, shift-drag moves it,
   and shift-right-click hides it (`/tradepost minimap` brings it back). Open
   the auction house once to make your first scan.

Keep the companion running while you play. The dashboard shows the last sync,
active market, login code and available updates. Logs are written to
`%AppData%\tradepost\companion.log`. For more detail, see the
[Windows guide](docs/windows.md).

> **Windows SmartScreen:** the binary is unsigned. Choose **More info → Run
> anyway** if you trust the source.

## Linux

1. Download **`tradepost-<version>-linux-amd64.tar.gz`** from the
   [downloads page](https://tradepost.b4b0.de/download/) or the
   [latest release](https://github.com/Babo96/tradepost/releases/latest).
2. Extract it somewhere permanent, for example `~/TradePost`:
   ```sh
   mkdir -p ~/TradePost
   tar -xzf tradepost-<version>-linux-amd64.tar.gz -C ~/TradePost
   ```
3. Close World of Warcraft.
4. Start the companion:
   ```sh
   cd ~/TradePost
   ./tradepost
   ```
   The setup wizard opens at `http://127.0.0.1:8787/setup` (or use
   `--no-browser` and open it yourself).
5. Pick the folder that contains `_forever_` (for example
   `/games/World of Warcraft`), keep the default server, optionally change the
   fallback market/ring slots, then click **Install**.
6. Start WoW; restart the client once after the first install. Later addon
   updates only need `/reload`.
7. Keep `./tradepost` running while you play. The dashboard is
   `http://127.0.0.1:8787`.

The binary is a static x86_64 build with no extra runtime dependencies. Your
user needs write access to the game's `_forever_/Interface/AddOns` folder; no
root access is required. Config and state live in `~/.config/tradepost/`. See
the [Linux guide](docs/linux.md) for Proton notes and a systemd user service.

## Addon only (CurseForge / WoWUI)

The release also contains **`TradePost-<version>.zip`**, the standalone addon
package. Install it like any other addon. Without the companion it shows the
warning and disables live-only options. Install the companion for live prices,
website login, watchlist sync and full metadata.

The central price pack (`TradePost_Data`) is normally written by the companion.
A static pack can also be downloaded from the server
(`https://tradepost.b4b0.de/v1/snapshot/<market>/data-addon.zip`), but it gives
static prices only.

## Troubleshooting

**“Companion not detected” in game.**
Start the companion and open its dashboard first, then run `/reload` in game.
Make sure `TradePost_Companion` is present and enabled; after the first install
restart the WoW client. `/tradepost companion` shows diagnostics. If the
companion was stopped or crashed, the warning appears once the heartbeat is
more than 5 minutes old; `/reload` refreshes the status.

**Addon or ring slots are missing.**
Restart the game client, not just `/reload`, after the first install: new
addon folders are only discovered at client startup.

**No live prices yet.**
Open the auction house once so the addon can scan. The companion uploads the
scan, the server processes it, and the next live update (5 minutes) or data
refresh (30 minutes) delivers it. The website shows your market right after
the upload.

**Scans fail or take a long time.**
WoW limits full scans to about one every 15 minutes for all addons combined,
so TradePost retries in the background. For faster scans, change the **Scan
share** slider in Options → AddOns → TradePost or use `/tradepost share N`.
The addon README explains scan options and backup scans.

**The market shows `unknown`.**
On Forever the ruleset normally comes from `C_GameRules` (`PvPRuleset` /
`RPRuleset` / `HardcoreRuleset`). If an older client/build lacks that API and
the realm name has no PvE/PvP suffix, set the ruleset once with
`/tradepost ruleset pve` (or `pvp`, `rp`, `rp-pvp`, `hc`, `auto`), then
`/reload`. `/tradepost market` prints what was detected and its source.

**`/tradepost login` does not show a code.**
Keep the companion running; it publishes a fresh login code every 8 minutes.
If no code appears, run `/reload` or restart the client to reset the one-shot
code slots.

**The browser watchlist star is missing or empty.**
Update to the latest addon and run `/reload`; the star now uses the client's
Auction House favorite icon with a text fallback.

**How do I update?**
The companion checks GitHub once a day and shows an update card on its
dashboard. Use **Install update**, or run `tradepost update` (Windows:
`tradepost.exe update`), then restart the companion and `/reload` in game. The
addon also warns in chat and Settings when a newer release is available.

**Windows flags the download.**
The binary is unsigned. Use **More info → Run anyway** if you trust the
source, or build it yourself using the [companion README](companion/README.md).

**Linux cannot write the addon folder / game folder rejected.**
Make sure your user owns the game folder and choose the folder that contains
`_forever_`, not the `_forever_` folder itself. The companion never needs root.

## More resources

| I want to… | Read |
| --- | --- |
| Download TradePost | <https://tradepost.b4b0.de/download/> |
| Use the website | <https://tradepost.b4b0.de/> |
| Read all documentation | [Documentation index](docs/README.md) |
| Install on Windows in detail | [Windows guide](docs/windows.md) |
| Install on Linux in detail | [Linux guide](docs/linux.md) |
| Use the website search and API | [Website and API](docs/web.md) |
| Understand the watchlist and login | [Watchlist sync](docs/watch.md) |
| In-game addon features and commands | [Addon README](addon/TradePost/README.md) |
| Companion details | [Companion README](companion/README.md) |
| Server/API and deployment | [Server README](server/README.md) · [Deployment](deploy/README.md) |
| Report a bug | <https://github.com/Babo96/tradepost/issues> |

The companion and server are MIT-licensed. World of Warcraft and Blizzard
Entertainment are trademarks of Blizzard Entertainment, Inc. TradePost is an
unofficial fan project and is not affiliated with Blizzard.
