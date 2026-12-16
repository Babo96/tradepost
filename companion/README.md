# tradepost — TradePost Companion

Go companion for Linux and Windows. No CGO, no runtime dependencies.

## Build

```sh
make companion-build           # dist/tradepost (host platform)
make companion-build-windows   # dist/tradepost.exe (windows/amd64)
make release-windows           # dist/tradepost-companion-<version>-windows-amd64.zip
```

The Windows zip contains `tradepost.exe`, `setup.cmd`, and the addon sources in the
`addon/` and `data-addon/` layout expected by `tradepost install`.

## Companion presence

The companion installs a tiny `TradePost_Companion` status addon. It writes
`online = true` and a `heartbeat` timestamp when the companion starts, refreshes
the heartbeat every 60 seconds while running, writes `online = false` (without a
heartbeat) when it stops, and writes it once more when the addon asks for a
refresh via `TRADEPOST_EXPORT.companionRequest` on login/reload. Because WoW
only reloads that status table at login/reload, the same 60-second heartbeat
also stamps `online`/`heartbeat` into the current and next live ring slots
(`TradePost_Data_XX`), independent of server sync; a clean stop writes an
offline marker to those slots. The addon reads the marker as each new 5-minute
ring window loads, so it can detect a stale snapshot, a companion started after
login, or a stopped companion in-session. A heartbeat older than 5 minutes is
stale. If rings are disabled, the ring payload has no heartbeat fields, or the
ring has wrapped (reload), the loaded status snapshot is trusted for the
session. Older companions without a heartbeat field are still recognized while
`online = true`. The price data addon refreshes on startup and every 30
minutes; the live ring carries the 5-minute updates and the in-session
heartbeat.

## Non-auction item sources

The addon passively collects source hints for non-auction items (vendors,
quests, professions, loot) including optional vendor buy prices into
`TRADEPOST_ITEM_SOURCES`, and full metadata for observed non-auction items into
`TRADEPOST_ITEM_DETAILS`. The companion parses them and attaches `sources` and
metadata to the item uploads via `/v1/ingest`; `TRADEPOST_ITEMS` cache entries
are uploaded in both table and compact string form (5 or 6 fields, including
the vendor sell price). Bulk tooltip details for all AH items remain the
optional admin backfill.

## Multiple characters and markets

The addon publishes the active character's market (`region:ruleset:faction`) in
`TRADEPOST_ACTIVE.market`. The companion follows that market for the live price
ring; the configured `market` is only the fallback until a character is
detected. Scans, local prices, watchlists and login codes are per character and
market. The website, server, and central data addon keep every market snapshot,
so Horde/Alliance and PvP/PvE alts all have data; switching characters switches
the live ring after the next SavedVariables flush (up to a few minutes).

## Commands

```sh
tradepost enroll  --server https://tradepost.b4b0.de --market eu:pve:horde --count 64
tradepost install --count 64
tradepost sync
tradepost run [--no-browser]
tradepost status
tradepost update [--check] [--force] [--yes] [--config PATH]
tradepost version
```

`tradepost run` starts the local dashboard at `http://127.0.0.1:8787`. If the
config is missing or incomplete (no token, no game folder, or an invalid game
folder), it enters first-run setup mode, opens the wizard at `/setup` in the
browser, and keeps the dashboard running instead of exiting. Use `--no-browser`
to suppress the automatic browser launch. Completing the wizard enrolls the
machine, installs the addon and slots, saves the config atomically, and starts
the sync service without a restart.

The dashboard has:

- `/` — status, “Sync now”, login code, companion update card, raw JSON
- `/setup` — three-step setup wizard (game folder, server/default market, install)
- `/settings` — change the game folder, server, default market, ring slots, interval,
  and re-run the addon install

The dashboard always binds `127.0.0.1`. POST endpoints require a per-process
token embedded in the served page, so another website cannot trigger setup or
settings changes.

`enroll` and `install` auto-detect the game root and save the resolved path to
the config, so later `sync`/`run` calls do not depend on the working directory.
Use `--wow DIR` or `WOW_DIR` to override detection.

`install` defaults `--source` to the current directory when it contains
`addon/TradePost`, otherwise to the directory containing `tradepost`. A packaged
Windows build therefore works from a shortcut or any working directory.

Config:

- Linux: `~/.config/tradepost/config.json`
- Windows: `%AppData%\tradepost\config.json`

Upload state lives next to it as `state.json` (per server/client ID).

## Updates

The companion checks the public GitHub releases for `Babo96/tradepost` once at
startup and then every 24 hours. The check runs in the background and network
errors only show up as a status message; they never block syncing or setup.
Automatic checks do not install anything.

To update, use the status page's “Companion update” card (“Check now”, then
“Install vX”), or the CLI:

```sh
tradepost update --check   # print current/latest/available and exit
tradepost update           # download, verify, install; asks for confirmation
tradepost update --yes     # no confirmation prompt
tradepost update --force   # reinstall even if versions are equal
```

The download is verified against the release SHA-256 digest (when GitHub
provides one), extracted safely, and swapped into place. On Linux the new
executable is renamed over the running one. On Windows the running
`tradepost.exe` is renamed to `tradepost.exe.old` before the new file is moved
in; if that swap fails, the new binary is left as `tradepost.exe.new` and the
error says so. The running process keeps using the old code, so **restart the
companion** after an install.

If a config with a valid game folder exists, the same release's addon sources
are installed too. The game needs `/reload` (or a restart) before the updated
addon files are used. Set up the addon first if there is no config; `update`
then only replaces the companion binary.

## Windows quick start

1. Extract the release zip to a permanent folder, for example `C:\TradePost`.
2. Close World of Warcraft.
3. Double-click `tradepost.exe` (or run `tradepost.exe run`) and complete the
   setup wizard, or run `setup.cmd` for the command-line flow.
4. Start the game, `/reload`, then hover items and use `/tradepost browse`.
5. Keep `tradepost run` open for uploads and live data; dashboard:
   `http://127.0.0.1:8787`.

If auto-detection fails, pass the install root explicitly:

```bat
tradepost.exe enroll --wow "C:\Program Files (x86)\World of Warcraft" ...
tradepost.exe install --source . --wow "C:\Program Files (x86)\World of Warcraft" --count 64
```

The same `--wow` value is accepted when it points at `_forever_` instead of the
root.

See [`../docs/windows.md`](../docs/windows.md) for the full checklist.

## What `run` does

Every 60 seconds:

1. Reads `WTF/Account/<id>/SavedVariables/TradePost.lua`
2. Parses `TRADEPOST_EXPORT` scans (ASCII records, no Lua interpreter in the addon)
3. Uploads new scans to `/v1/ingest` (gzip, bearer)
4. Fetches `/v1/meta` and each market snapshot
5. Rewrites `Interface/AddOns/TradePost_Data/Data.lua` (base snapshot)
6. Writes the current 5-minute ring slot `TradePost_Data_XX/Data.lua`
7. Updates the dashboard and status

Already-uploaded scans are tracked by SHA-256 in `state.json`, so `/tradepost reload`
does not re-upload them.

## Dashboard

`http://127.0.0.1:8787`

- server, market, snapshot version/items
- last upload/download/sync
- error state
- “Sync now” button
- raw status JSON

## Discovery

Explicit first, then environment, then platform defaults:

1. `--wow DIR`
2. `WOW_DIR`
3. Linux: `/games/World of Warcraft`
4. Windows: `%ProgramFiles(x86)%`, `%ProgramFiles%`, `%LOCALAPPDATA%` +
   `\World of Warcraft`, then `C:\World of Warcraft` and
   `C:\Games\World of Warcraft`

A path ending in `_forever_` is accepted and resolved to its parent.

## Files

Reads:

- `_forever_/WTF/Account/<id>/SavedVariables/TradePost.lua`

Writes:

- `_forever_/Interface/AddOns/TradePost_Data/Data.lua`
- `_forever_/Interface/AddOns/TradePost_Data_XX/Data.lua`

All writes are atomic (temp + rename). The companion never touches Auctionator.
