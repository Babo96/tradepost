local ADDON, TP = ...

-- Allowed scan-share denominators. 1 = full scan.
TP.SCAN_SHARES = { 1, 2, 5, 10, 20, 50, 100, 1000 }

local DEFAULTS = {
  tooltips = true,
  tooltipTrend = true,
  showAge = true,
  showSupply = true,
  debug = false,
  houseOverride = nil,
  ring = true,
  ringSlots = 64,
  ringWindow = 300,
  auctionatorBridge = true,
  auctionatorFavourites = true,
  -- Minimap button: shown by default, position stored as degrees around the
  -- minimap (0 = right, 90 = up). Shift-drag moves it, shift-right-click hides.
  minimap = true,
  minimapAngle = 225,
  -- Market ruleset detection. "auto" reads the realm name (with fallbacks);
  -- set pve/pvp/rp/rp-pvp/hc if a custom client hides its realm name.
  rulesetOverride = "auto",
  -- Browse-based backup full scan that runs next to the replicate scan.
  -- Opt-in: it replaces the auction house browse results while it crawls.
  backupScan = false,
  -- Scan share: 1 = full replicate scan, 2 = half, ... 1000 = 1/1000.
  -- Fractional shares use the partitioned browse crawler instead. The server
  -- suggestion is the default; moving the slider sets scanShareManual.
  scanShare = 1,
  scanShareManual = false,
  -- Advanced/admin only. Collects full item tooltip metadata. Off by default
  -- because the SavedVariables payload can be large.
  adminFullSync = false,
  -- Show a warning in the browser/chat when the companion is not detected
  -- (missing, offline or stale heartbeat).
  companionWarning = true,
  -- Browser search: match the item name and full item tooltip text (all
  -- words must match) instead of only the item name. Toggled by the Fuzzy
  -- checkbox in the auction browser.
  browserFuzzy = false,
  -- Normal Auction House Buy search: fetch the selected category/filters and
  -- filter locally by item name + TRADEPOST_ITEM_DETAILS tooltip text (all
  -- words must match). Separate from browserFuzzy; toggled by the Fuzzy
  -- checkbox next to the normal search box.
  ahFuzzy = false,
}

-- Bumped when a default must be migrated for existing SavedVariables.
--   2: backupScan became opt-in (0.2.24). 0.2.23 shipped it on, so a config
--      that still has the old default is switched off once.
local CONFIG_VERSION = 2

function TP:InitConfig()
  TRADEPOST_CONFIG = TRADEPOST_CONFIG or {}
  local version = tonumber(TRADEPOST_CONFIG.configVersion) or 1
  if version < 2 and TRADEPOST_CONFIG.backupScan == true then
    TRADEPOST_CONFIG.backupScan = false
  end

  for key, value in pairs(DEFAULTS) do
    if TRADEPOST_CONFIG[key] == nil then
      TRADEPOST_CONFIG[key] = value
    end
  end
  if TRADEPOST_CONFIG.scanId == nil or TRADEPOST_CONFIG.scanId == "" then
    -- Stable per-install id used to pick a different shard than other players.
    TRADEPOST_CONFIG.scanId = string.format("%08x%08x",
      random(0, 2147483647), time() % 2147483647)
  end
  TRADEPOST_CONFIG.configVersion = CONFIG_VERSION
  self.config = TRADEPOST_CONFIG
end

function TP:SetConfig(key, value)
  self.config[key] = value
end
