-- Backup full scan: crawl the auction house through browse queries instead of
-- C_AuctionHouse.ReplicateItems(). This is the same page-by-page technique
-- Auctioneer/Auctionator use for their incremental scan, and it has its own
-- throttle, so it can run next to the replicate scan and still complete when
-- the replicate request is throttled or returns nothing.
--
-- Only the browse aggregate is available here: one row per item key with
-- minPrice, totalQuantity and totalNumAuctions. That is exactly the shape our
-- local price database stores, so no per-auction walk is needed.

local ADDON, TP = ...

local PAGE_PAUSE = 0.05
local WATCHDOG_SECONDS = 20
local MAX_SECONDS = 300
local MAX_RETRIES = 3
local BACKUP_THROTTLE = 15 * 60
local MAX_PAGES = 5000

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
-- CommitBrowseScan, exactly like the replicate scan folds g:<id>:<ilvl>.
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

function TP:StartBackupScan(attempt, reason)
  if not self:CanBackupScan() then
    self:Print("backup scan unavailable: the client has no browse API")
    return false
  end
  if not self.atAuctionHouse then
    self:Print("open the auction house before starting a backup scan")
    return false
  end

  local state = self.browse.state
  if state and state.running then
    self:Print("backup scan is already running")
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
    lastCount = 0,
    requests = 0,
    retries = 0,
    restarts = 0,
    pending = false,
    quiet = (reason ~= "manual"),
  }
  self.browse.state = state

  local ok, err = pcall(C_AuctionHouse.SendBrowseQuery, {
    searchString = "",
    sorts = {},
    filters = {},
    itemClassFilters = {},
  })
  if not ok then
    state.running = false
    self:Print("backup scan could not start: " .. tostring(err))
    return false
  end

  if TRADEPOST_DB then
    TRADEPOST_DB.lastBackupScan = time()
  end
  if state.quiet then
    self:Debug("backup scan started (browse crawl)")
  else
    self:Print("backup scan started (browse crawl)")
  end
  self:BackupWatchdog()
  return true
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

      if not state.seen[identity] then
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
      self:FinishBackupScan()
      return
    end

    state.requests = state.requests + 1
    local ok, err = pcall(C_AuctionHouse.RequestMoreBrowseResults)
    if not ok then
      self:AbortBackupScan("page request failed: " .. tostring(err))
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
  -- already consumed, someone searched while the crawl was running; stop
  -- instead of committing a partial market.
  if state.lastCount > 0 and type(results) == "table" and #results < state.lastCount then
    -- Another addon or the player replaced the browse results. Try once more
    -- after a short pause so the competing query can finish, then give up.
    if (state.restarts or 0) < 1 then
      state.restarts = (state.restarts or 0) + 1
      state.lastCount = 0
      self:Debug("backup scan interrupted; restarting the browse crawl")
      C_Timer.After(3, function()
        local current = self.browse.state
        if current and current == state and current.running then
          pcall(C_AuctionHouse.SendBrowseQuery, {
            searchString = "", sorts = {}, filters = {}, itemClassFilters = {},
          })
        end
      end)
    else
      self:AbortBackupScan("interrupted by another browse query")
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
    if current.requests > MAX_PAGES then
      self:AbortBackupScan("too many pages")
      return
    end

    if current.retries >= MAX_RETRIES then
      self:AbortBackupScan("no auction pages for " .. WATCHDOG_SECONDS .. " s")
      return
    end
    current.retries = current.retries + 1

    if C_AuctionHouse.HasFullBrowseResults() then
      self:FinishBackupScan()
    else
      local ok, err = pcall(C_AuctionHouse.RequestMoreBrowseResults)
      if not ok then
        self:AbortBackupScan("page retry failed: " .. tostring(err))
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
  if state.quiet then
    self:Debug("backup scan stopped: " .. tostring(reason))
  else
    self:Print("backup scan stopped: " .. tostring(reason))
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

  if #state.rows == 0 then
    if state.quiet then
      self:Debug("backup scan finished without usable rows")
    else
      self:Print("backup scan finished without usable rows")
    end
    return
  end

  if self.scan and state.attempt and self.scan.okAttempt == state.attempt then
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

  -- Guard against a silent early end (for example another addon replaced the
  -- browse results): never overwrite a healthy local market with a tiny slice.
  local unique = 0
  for _ in pairs(acc) do
    unique = unique + 1
  end
  local prior = self:CountLocal()
  if prior >= 1000 and unique < prior * 0.2 then
    if state.quiet then
      self:Debug(string.format(
        "backup scan discarded: only %d item keys (local market has %d)", unique, prior))
    else
      self:Print(string.format(
        "backup scan discarded: only %d item keys (local market has %d)", unique, prior))
    end
    return
  end

  self:CommitScan(acc, auctions, 0, debugprofilestop() - state.started, "backup", state.marketKey)
end

-- Start a crawl alongside a normal scan unless one is already running or the
-- automatic crawl throttle is active. Manual calls go straight to
-- StartBackupScan and bypass this throttle.
function TP:MaybeStartBackupScan(attempt, reason)
  if not self:BackupScanEnabled() then
    return false
  end
  if not self.atAuctionHouse or not self:CanBackupScan() then
    return false
  end
  local state = self.browse.state
  if state and state.running then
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
    return string.format("on, running (%d keys, %d page requests)",
      state.seenCount, state.requests)
  end
  if last > 0 then
    return string.format("on, last %d min ago", math.floor((time() - last) / 60))
  end
  return enabled and "on, not run yet" or "off"
end
