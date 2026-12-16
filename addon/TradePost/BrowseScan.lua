-- Backup full scan: crawl the auction house through browse queries instead of
-- C_AuctionHouse.ReplicateItems(). This is the page-by-page technique
-- Auctioneer/Auctionator use for their incremental scan. It has its own
-- throttle, so it can run next to the replicate scan and still complete when
-- the replicate request is throttled or returns nothing.
--
-- A single browse query is capped by the client (15 pages of 500 rows), which
-- is far below a full market. The crawl therefore runs one query per item
-- class and splits a class into subclasses when it still hits the cap. Only
-- the browse aggregate is needed: one row per item key with minPrice,
-- totalQuantity and totalNumAuctions, which is exactly the local price shape.

local ADDON, TP = ...
local L = TP.L

local PAGE_PAUSE = 0.05
local WATCHDOG_SECONDS = 20
local MAX_SECONDS = 600
local MAX_RETRIES = 3
local MAX_REQUESTS = 5000
local BACKUP_THROTTLE = 15 * 60

-- The client reports "full" once this many browse rows are loaded; anything
-- at or above this is treated as a truncated partition that must be split.
local BROWSE_CAP = 7000

local CLASS_IDS = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }
local MAX_SUBCLASS = 15

-- Blizzard's browse results frame listens for these on the frame itself
-- (registered in OnLoad). Unregistering them during the crawl lets the C API
-- result list churn underneath without touching the visible Buy list or
-- Auctionator's view.
local BROWSE_UI_EVENTS = {
  "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
  "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
  "AUCTION_HOUSE_BROWSE_FAILURE",
}

TP.browse = TP.browse or {}

function TP:CanBackupScan()
  return C_AuctionHouse
    and type(C_AuctionHouse.SendBrowseQuery) == "function"
    and type(C_AuctionHouse.GetBrowseResults) == "function"
    and type(C_AuctionHouse.HasFullBrowseResults) == "function"
    and type(C_AuctionHouse.RequestMoreBrowseResults) == "function"
end

function TP:BackupScanEnabled()
  return not (self.config and self.config.backupScan == false)
end

-- TradePost key for one browse row. Suffix rows fold into the same key during
-- FinishBackupScan, exactly like the replicate scan folds g:<id>:<ilvl>.
function TP:KeyFromBrowseResult(result)
  local itemKey = result and result.itemKey
  if type(itemKey) ~= "table" or not itemKey.itemID then
    return nil
  end
  local pet = tonumber(itemKey.battlePetSpeciesID) or 0
  if pet ~= 0 then
    return "p:" .. pet
  end
  local itemID = itemKey.itemID
  local classID = self:ClassIDFor(itemID)
  if classID == 2 or classID == 4 then
    local itemLevel = tonumber(itemKey.itemLevel) or 0
    return "g:" .. itemID .. ":" .. itemLevel
  end
  return "i:" .. itemID
end

-- Browse scans necessarily populate the auction house result list. Cover that
-- list with a progress panel and restore the player's previous search when the
-- scan ends, so the page churn is not visible.
function TP:CaptureBrowseSearch()
  local ah = AuctionHouseFrame
  if not ah or not ah.GetBrowseSearchContext or not ah.activeSearches then
    return nil
  end
  local ok, saved = pcall(function()
    local context = ah:GetBrowseSearchContext()
    local entry = ah.activeSearches[context]
    if not entry then
      return nil
    end
    local copy = { entry[1], entry[2], entry[3], entry[4], {} }
    for index, filter in ipairs(entry[5] or {}) do
      copy[5][index] = filter
    end
    return copy
  end)
  if ok then
    return saved
  end
  return nil
end

function TP:RestoreBrowseSearch(saved)
  local ah = AuctionHouseFrame
  if not saved or not ah or not ah.SendBrowseQueryInternal then
    return
  end
  pcall(function()
    ah:SendBrowseQueryInternal(unpack(saved))
  end)
end

function TP:SuppressBrowseUI()
  if self.uiSuppressed then
    return
  end
  local ah = AuctionHouseFrame
  local frame = ah and ah.BrowseResultsFrame
  if not frame then
    return
  end
  local ok = pcall(function()
    for _, event in ipairs(BROWSE_UI_EVENTS) do
      frame:UnregisterEvent(event)
    end
  end)
  if ok then
    self.uiSuppressed = true
  end
end

function TP:RestoreBrowseUI()
  if not self.uiSuppressed then
    return
  end
  self.uiSuppressed = false
  local ah = AuctionHouseFrame
  local frame = ah and ah.BrowseResultsFrame
  if not frame then
    return
  end
  pcall(function()
    for _, event in ipairs(BROWSE_UI_EVENTS) do
      frame:RegisterEvent(event)
    end
  end)
end

function TP:BrowseResultsVisible()
  local ah = AuctionHouseFrame
  local frame = ah and ah.BrowseResultsFrame
  if not frame or type(frame.IsShown) ~= "function" then
    return false
  end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown == true
end

local INFO_WIDTH = 230
local INFO_HEIGHT = 50

-- Keep the panel beside the auction house instead of over its bottom
-- navigation tabs: left if there is room, then right, otherwise above.
function TP:PlaceScanInfo(info)
  local ah = AuctionHouseFrame
  if not info or not ah or not info.ClearAllPoints or not info.SetPoint then
    return
  end
  info:ClearAllPoints()

  local left = type(ah.GetLeft) == "function" and ah:GetLeft() or nil
  local right = type(ah.GetRight) == "function" and ah:GetRight() or nil
  local screenRight = nil
  if UIParent then
    if type(UIParent.GetRight) == "function" then
      screenRight = UIParent:GetRight()
    end
    if not screenRight and type(UIParent.GetWidth) == "function" then
      screenRight = UIParent:GetWidth()
    end
  end

  if left and left >= INFO_WIDTH + 20 then
    info:SetPoint("TOPRIGHT", ah, "TOPLEFT", -8, 0)
  elseif right and screenRight and (screenRight - right) >= INFO_WIDTH + 20 then
    info:SetPoint("TOPLEFT", ah, "TOPRIGHT", 8, 0)
  else
    info:SetPoint("BOTTOMLEFT", ah, "TOPLEFT", 0, 6)
  end
end

function TP:EnsureScanInfo()
  if self.scanInfo then
    return self.scanInfo
  end
  local ah = AuctionHouseFrame
  if not ah then
    return nil
  end

  local info = CreateFrame("Frame", "TradePostScanInfo", ah)
  info:SetSize(INFO_WIDTH, INFO_HEIGHT)
  info:SetFrameLevel(ah:GetFrameLevel() + 20)
  info:SetClampedToScreen(true)
  info:EnableMouse(false)
  self.scanInfo = info
  self:PlaceScanInfo(info)

  local bg = info:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.03, 0.04, 0.06, 0.92)

  local top = info:CreateTexture(nil, "BORDER")
  top:SetPoint("TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", 0, 0)
  top:SetHeight(1)
  top:SetColorTexture(0.62, 0.48, 0.16, 0.9)

  local title = info:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  title:SetPoint("TOPLEFT", 10, -7)
  info.title = title

  local label = info:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  label:SetWidth(210)
  label:SetJustifyH("LEFT")
  info.label = label

  self.scanInfo = info
  return info
end

function TP:UpdateScanInfo(state)
  if not state then
    return
  end
  local info = self:EnsureScanInfo()
  if not info then
    return
  end

  local total = state.totalUnits or 1
  local current = total - #state.queue
  if current < 1 then
    current = 1
  end
  self:PlaceScanInfo(info)
  local title = state.mode == "shard" and self:ScanShareLabel(state.share) or L["Backup scan"]
  info.title:SetText(string.format(L["TradePost background scan — %s"], title))
  info.label:SetText(string.format(L["unit %d/%d · %d keys"], current, total, state.seenCount or 0))
  info:Show()
end

function TP:ShowScanInfo(state)
  if not state then
    return
  end
  state.savedSearch = self:CaptureBrowseSearch()
  self:SuppressBrowseUI()
  self:UpdateScanInfo(state)
end

function TP:HideScanInfo(state)
  if self.scanInfo then
    self.scanInfo:Hide()
  end
  self:RestoreBrowseUI()
  if state and state.savedSearch then
    local saved = state.savedSearch
    state.savedSearch = nil
    -- Restoring uses SendBrowseQueryInternal, which switches the AH back to
    -- the Buy tab. Only do that when the player is actually looking at the
    -- Blizzard browse results; on Sell/Auctions/Auctionator leave the tab be.
    if not state.suppressRestore and self:BrowseResultsVisible() then
      self:RestoreBrowseSearch(saved)
    end
  end
end

-- Our own crawl queries must never trip the external-search pause hook. Keep
-- the internal flag scoped around the call so an error still clears it.
function TP:InternalBrowseQuery(state, query)
  if state then
    state.internalQuery = true
  end
  local ok, err = pcall(C_AuctionHouse.SendBrowseQuery, query)
  if state then
    state.internalQuery = false
  end
  return ok, err
end

-- Any external browse query means the player searched, changed category or
-- filters. Stop the crawl, keep what was already read and do not restore the
-- old search over the player's new one.
function TP:EnsureBrowseHook()
  if self.browseHookInstalled then
    return
  end
  if not hooksecurefunc then
    return
  end
  self.browseHookInstalled = true

  local function onChange()
    local state = TP.browse and TP.browse.state
    if state and state.running and not state.internalQuery then
      TP:PauseBrowseScan("auction house search")
    end
  end

  -- Any external browse query, including Auctionator's, pauses the crawl.
  if C_AuctionHouse and type(C_AuctionHouse.SendBrowseQuery) == "function" then
    pcall(hooksecurefunc, C_AuctionHouse, "SendBrowseQuery", onChange)
  end
  if AuctionHouseFrame then
    if type(AuctionHouseFrame.SendBrowseQueryInternal) == "function" then
      pcall(hooksecurefunc, AuctionHouseFrame, "SendBrowseQueryInternal", onChange)
    end
    if type(AuctionHouseFrame.SendBrowseQuery) == "function" then
      pcall(hooksecurefunc, AuctionHouseFrame, "SendBrowseQuery", onChange)
    end
  end
end

function TP:PauseBrowseScan(reason)
  local state = self.browse.state
  if not state or not state.running or state.pausing then
    return
  end
  state.pausing = true
  state.suppressRestore = true

  if state.mode == "shard" then
    self:Print(string.format(L["shard scan stopped (%s); stored the pages already read"],
      L[tostring(reason)]))
    self:FinishBackupScan()
  else
    if state.quiet then
      self:Debug("backup scan stopped: " .. tostring(reason))
    else
      self:Print(string.format(L["backup scan stopped: %s"], L[tostring(reason)]))
    end
    self:AbortBackupScan("paused by user interaction")
  end
end

function TP:StartBackupScan(attempt, reason, options)
  options = options or {}
  if not self:CanBackupScan() then
    self:Print(L["backup scan unavailable: the client has no browse API"])
    return false
  end
  if not self.atAuctionHouse then
    self:Print(L["open the auction house before starting a backup scan"])
    return false
  end

  local state = self.browse.state
  if state and (state.running or state.holding) then
    self:Print(L["backup scan is already running"])
    return false
  end

  state = {
    running = true,
    attempt = attempt or 0,
    reason = reason or "manual",
    marketKey = self:MarketKey(),
    started = debugprofilestop(),
    lastEvent = debugprofilestop(),
    rows = {},
    seen = {},
    seenCount = 0,
    queue = {},
    current = nil,
    lastCount = 0,
    requests = 0,
    retries = 0,
    restarts = 0,
    pending = false,
    incomplete = false,
    quiet = (reason ~= "manual" and options.quiet ~= false),
    mode = options.mode or "backup",
    share = options.share or 0,
    shard = options.shard or 0,
    thin = options.thin or 1,
    thinShard = options.thinShard or 0,
    bucket = options.bucket or 0,
  }
  if options.units then
    for _, unit in ipairs(options.units) do
      state.queue[#state.queue + 1] = unit
    end
  else
    for _, classID in ipairs(CLASS_IDS) do
      state.queue[#state.queue + 1] = { filters = { { classID = classID } } }
    end
  end
  self.browse.state = state
  state.totalUnits = #state.queue
  self:EnsureBrowseHook()
  self:ShowScanInfo(state)

  if TRADEPOST_DB then
    TRADEPOST_DB.lastBackupScan = time()
  end
  if state.mode == "shard" then
    self:Debug("shard scan started (partitioned browse crawl)")
  elseif state.quiet then
    self:Debug("backup scan started (partitioned browse crawl)")
  else
    self:Print(L["backup scan started (partitioned browse crawl)"])
  end

  self:StartNextPartition()
  self:BackupWatchdog()
  return true
end

function TP:StartNextPartition()
  local state = self.browse.state
  if not state or not state.running then
    return
  end

  state.current = table.remove(state.queue, 1)
  state.lastCount = 0
  state.pending = false
  state.partitionRestarts = 0
  state.lastEvent = debugprofilestop()

  if not state.current then
    self:FinishBackupScan()
    return
  end
  if state.requests >= MAX_REQUESTS then
    self:AbortBackupScan("too many queries")
    return
  end

  self:UpdateScanInfo(state)

  state.requests = state.requests + 1
  local query = {
    searchString = "",
    sorts = {},
    filters = {},
    itemClassFilters = state.current.filters,
  }
  local ok, err = self:InternalBrowseQuery(state, query)
  if not ok then
    self:Debug("backup partition failed: " .. tostring(err))
    state.incomplete = true
    C_Timer.After(1, function()
      self:StartNextPartition()
    end)
  end
end

-- A class that filled the browse cap is truncated. Split it into subclasses;
-- a subclass that still fills the cap is terminal and marks the crawl
-- incomplete, so a partial snapshot is never committed.
function TP:PartitionDone()
  local state = self.browse.state
  if not state or not state.running then
    return
  end

  local current = state.current
  if current and (state.lastCount or 0) >= BROWSE_CAP then
    local classID = current.filters and current.filters[1] and current.filters[1].classID
    local alreadySplit = current.filters and current.filters[1] and
      current.filters[1].subClassID ~= nil

    if alreadySplit or not classID then
      state.incomplete = true
      self:Debug(string.format("backup partition %d is capped and terminal", classID or -1))
    else
      local subs = {}
      for sub = 1, MAX_SUBCLASS do
        subs[#subs + 1] = {
          filters = { { classID = classID, subClassID = sub } },
        }
      end
      -- subClassID 0 is the misc bucket; terminal because it cannot be
      -- narrowed further.
      subs[#subs + 1] = {
        filters = { { classID = classID, subClassID = 0 } },
        terminal = true,
      }
      for i = #subs, 1, -1 do
        table.insert(state.queue, 1, subs[i])
      end
      self:Debug(string.format("backup class %d capped; splitting into subclasses", classID))
    end
  end

  self:StartNextPartition()
end

function TP:ConsumeBrowseResults(results)
  local state = self.browse.state
  if not state or not state.running then
    return
  end
  if type(results) ~= "table" then
    results = C_AuctionHouse.GetBrowseResults()
  end
  if type(results) ~= "table" then
    return
  end

  state.lastCount = #results
  for _, result in ipairs(results) do
    local itemKey = result and result.itemKey
    if type(itemKey) == "table" and itemKey.itemID then
      local pet = tonumber(itemKey.battlePetSpeciesID) or 0
      local identity
      if pet ~= 0 then
        identity = "p:" .. pet
      else
        identity = tostring(itemKey.itemID) .. ":" ..
          tostring(tonumber(itemKey.itemLevel) or 0) .. ":" ..
          tostring(tonumber(itemKey.itemSuffix) or 0)
      end

      local wanted = state.mode ~= "shard" or
        self:ShardItemMatches(itemKey.itemID, state)

      if wanted and not state.seen[identity] then
        state.seen[identity] = true
        state.seenCount = state.seenCount + 1

        local price = tonumber(result.minPrice) or 0
        local quantity = tonumber(result.totalQuantity) or 0
        if price > 0 and quantity > 0 then
          local key = self:KeyFromBrowseResult(result)
          if key then
            state.rows[#state.rows + 1] = {
              key = key,
              price = price,
              quantity = quantity,
              auctions = tonumber(result.totalNumAuctions) or 0,
            }
          end
        end
      end
    end
  end
end

function TP:BrowseNext()
  local state = self.browse.state
  if not state or not state.running or state.pending then
    return
  end
  state.pending = true
  C_Timer.After(PAGE_PAUSE, function()
    local current = self.browse.state
    if not current or current ~= state or not current.running then
      return
    end
    state.pending = false

    if C_AuctionHouse.HasFullBrowseResults() then
      self:PartitionDone()
      return
    end

    state.requests = state.requests + 1
    if state.requests > MAX_REQUESTS then
      self:AbortBackupScan("too many queries")
      return
    end
    local ok, err = pcall(C_AuctionHouse.RequestMoreBrowseResults)
    if not ok then
      state.incomplete = true
      self:Debug("backup page request failed: " .. tostring(err))
      self:PartitionDone()
    end
  end)
end

function TP:OnBrowseResultsAdded(results)
  local state = self.browse.state
  if not state or not state.running then
    return
  end
  state.lastEvent = debugprofilestop()
  self:ConsumeBrowseResults(results)
  self:BrowseNext()
end

function TP:OnBrowseResultsUpdated()
  local state = self.browse.state
  if not state or not state.running then
    return
  end
  state.lastEvent = debugprofilestop()

  local results = C_AuctionHouse.GetBrowseResults()
  -- A new query replaces the result set. If it is smaller than the page we
  -- already consumed, someone searched while the crawl was running. Retry this
  -- partition once, then give up so a partial market is never committed.
  if state.lastCount > 0 and type(results) == "table" and #results < state.lastCount then
    if (state.partitionRestarts or 0) < 1 then
      state.partitionRestarts = (state.partitionRestarts or 0) + 1
      state.lastCount = 0
      self:Debug("backup partition interrupted; retrying it once")
      C_Timer.After(3, function()
        local current = self.browse.state
        if current and current == state and current.running and current.current then
          current.requests = current.requests + 1
          self:InternalBrowseQuery(current, {
            searchString = "",
            sorts = {},
            filters = {},
            itemClassFilters = current.current.filters,
          })
        end
      end)
    else
      state.incomplete = true
      self:Debug("backup partition interrupted twice; skipping it")
      C_Timer.After(1, function()
        self:StartNextPartition()
      end)
    end
    return
  end

  self:ConsumeBrowseResults(results)
  self:BrowseNext()
end

function TP:OnAuctionThrottleReady()
  local state = self.browse.state
  if not state or not state.running or state.pending then
    return
  end
  if C_AuctionHouse.HasFullBrowseResults() then
    return
  end
  self:BrowseNext()
end

function TP:BackupWatchdog()
  local state = self.browse.state
  if not state or state.timer then
    return
  end
  state.timer = C_Timer.NewTicker(5, function()
    local current = self.browse.state
    if not current or not current.running then
      return
    end

    local elapsed = (debugprofilestop() - current.started) / 1000
    if elapsed > MAX_SECONDS then
      self:AbortBackupScan("timed out")
      return
    end

    local idle = (debugprofilestop() - current.lastEvent) / 1000
    if idle < WATCHDOG_SECONDS then
      return
    end

    current.lastEvent = debugprofilestop()
    if current.retries >= MAX_RETRIES then
      self:AbortBackupScan(string.format(L["no auction pages for %d s"], WATCHDOG_SECONDS))
      return
    end
    current.retries = current.retries + 1

    if C_AuctionHouse.HasFullBrowseResults() then
      self:PartitionDone()
    else
      local ok, err = pcall(C_AuctionHouse.RequestMoreBrowseResults)
      if not ok then
        current.incomplete = true
        self:PartitionDone()
      end
    end
  end)
end

function TP:AbortBackupScan(reason)
  local state = self.browse.state
  if not state or not state.running then
    return
  end
  state.running = false
  if state.timer then
    state.timer:Cancel()
    state.timer = nil
  end
  self:HideScanInfo(state)
  if state.holdTimer then
    state.holdTimer:Cancel()
    state.holdTimer = nil
  end
  state.holding = false
  if state.quiet then
    self:Debug("backup scan stopped: " .. tostring(reason))
  else
    self:Print(string.format(L["backup scan stopped: %s"], L[tostring(reason)]))
  end
end

function TP:FinishBackupScan()
  local state = self.browse.state
  if not state or not state.running then
    return
  end

  state.running = false
  if state.timer then
    state.timer:Cancel()
    state.timer = nil
  end
  self:HideScanInfo(state)

  if #state.rows == 0 then
    if state.quiet then
      self:Debug("backup scan finished without usable rows")
    else
      self:Print(L["backup scan finished without usable rows"])
    end
    return
  end

  if state.mode == "backup" and self.scan and state.attempt and
     self.scan.okAttempt == state.attempt then
    self:Debug(string.format(
      "backup scan finished (%d item keys); the regular scan already succeeded",
      state.seenCount))
    return
  end

  local acc = {}
  local auctions = 0
  for _, row in ipairs(state.rows) do
    local entry = acc[row.key]
    if not entry then
      entry = { p = row.price, q = 0, n = 0 }
      acc[row.key] = entry
    end
    if row.price < entry.p then
      entry.p = row.price
    end
    entry.q = entry.q + row.quantity
    entry.n = entry.n + (row.auctions > 0 and row.auctions or 1)
    auctions = auctions + (row.auctions > 0 and row.auctions or 1)
  end

  local unique = 0
  for _ in pairs(acc) do
    unique = unique + 1
  end

  if state.incomplete then
    if state.quiet then
      self:Debug("backup scan discarded: the browse cap truncated a partition")
    else
      self:Print(L["backup scan discarded: the browse cap truncated a partition"])
    end
    return
  end

  -- Guard against a silent early end: never overwrite a healthy local market
  -- with a small slice. A full partitioned crawl should cover most keys.
  -- A shard scan is supposed to be small, so it skips this guard.
  local prior = self:CountLocal()
  if state.mode ~= "shard" and prior >= 1000 and unique < prior * 0.5 then
    if state.quiet then
      self:Debug(string.format(
        "backup scan discarded: only %d item keys (local market has %d)", unique, prior))
    else
      self:Print(string.format(
        L["backup scan discarded: only %d item keys (local market has %d)"], unique, prior))
    end
    return
  end

  state.acc = acc
  state.auctions = auctions
  state.unique = unique

  -- The replicate request can answer late (the server sometimes needs over a
  -- minute). Do not store the browse snapshot while it is still pending: the
  -- replicate list is complete and authoritative. Hold, then commit only if
  -- the replicate never arrives.
  if state.mode == "backup" and self.scan and self.scan.waiting then
    self:HoldBackupScan(state)
    return
  end

  self:CommitBackupState(state)
end

function TP:HoldBackupScan(state)
  if state.holding then
    return
  end
  state.holding = true
  local started = debugprofilestop()
  state.holdTimer = C_Timer.NewTicker(2, function()
    if not state.holding then
      return
    end

    if self.scan and self.scan.okAttempt == state.attempt then
      state.holding = false
      state.holdTimer:Cancel()
      state.holdTimer = nil
      self:Debug("backup scan discarded: the replicate scan arrived")
      return
    end

    local elapsed = (debugprofilestop() - started) / 1000
    if (self.scan and not self.scan.waiting) or elapsed >= 180 then
      state.holding = false
      state.holdTimer:Cancel()
      state.holdTimer = nil
      self:CommitBackupState(state)
    end
  end)
end

function TP:CommitBackupState(state)
  if not state or not state.acc then
    return
  end
  local source = state.mode == "shard" and "shard" or "backup"
  self:CommitScan(state.acc, state.auctions, 0,
    debugprofilestop() - state.started, source, state.marketKey, state)
end

-- Start a crawl alongside a normal scan unless one is already running or the
-- automatic crawl throttle is active. Manual calls go straight to
-- StartBackupScan and bypass this throttle.
function TP:MaybeStartBackupScan(attempt, reason)
  if self:ScanShare() > 1 then
    return false
  end
  if not self:BackupScanEnabled() then
    return false
  end
  if not self.atAuctionHouse or not self:CanBackupScan() then
    return false
  end
  local state = self.browse.state
  if state and (state.running or state.holding) then
    return false
  end

  local last = (TRADEPOST_DB and TRADEPOST_DB.lastBackupScan) or 0
  if last > 0 and (time() - last) < BACKUP_THROTTLE then
    return false
  end

  return self:StartBackupScan(attempt, reason or "auto")
end

function TP:BackupScanStatus()
  local state = self.browse.state
  local enabled = self:BackupScanEnabled()
  local last = (TRADEPOST_DB and TRADEPOST_DB.lastBackupScan) or 0
  if state and state.running then
    local partition = state.current and state.current.filters and
      state.current.filters[1] and state.current.filters[1].classID
    return string.format(L["on, running (%d keys, %d queries, class %s)"],
      state.seenCount, state.requests, tostring(partition))
  end
  if state and state.holding then
    return string.format(L["on, waiting for the replicate scan (%d keys)"], state.unique or 0)
  end
  if last > 0 then
    return string.format(L["on, last %d min ago"], math.floor((time() - last) / 60))
  end
  return enabled and L["on, not run yet"] or L["off"]
end
