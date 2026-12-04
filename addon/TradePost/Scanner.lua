local ADDON, TP = ...

local THROTTLE = 15 * 60
local REPLICATE_WAIT = 120
local REPLICATE_RETRY = 60
local SCAN_RETRY_TICK = 30
local QUIET_SECONDS = 3
local CHUNK = 2000

TP.scan = TP.scan or {
  running = false,
  waiting = false,
}

local function remaining(seconds)
  if seconds <= 0 then
    return "now"
  end
  local minutes = math.ceil(seconds / 60)
  return string.format("%d min", minutes)
end

function TP:NextReplicateSeconds()
  local last = (TRADEPOST_DB and TRADEPOST_DB.lastReplicate) or 0
  return math.max(0, THROTTLE - (time() - last))
end

-- The client allows one full scan per 15 minutes for all addons together. A
-- request made while another addon's scan is still cooling down is dropped
-- without an error, which is why the addon used to look dead until somebody
-- else scanned. Retry while the AH is open so the first request after the
-- cooldown is ours.
function TP:CancelScanRetry()
  if self.scan.retryTimer then
    self.scan.retryTimer:Cancel()
    self.scan.retryTimer = nil
  end
end

function TP:StartScanRetry(attempt)
  self:CancelScanRetry()
  self.scan.waitStarted = time()
  self.scan.lastRequestAt = time()
  self.scan.retryNotified = false
  self.scan.retryTimer = C_Timer.NewTicker(SCAN_RETRY_TICK, function()
    local ok, err = pcall(self.ScanRetryTick, self, attempt)
    if not ok then
      self:CancelScanRetry()
      self:ReportError("scan-retry", err)
    end
  end)
end

function TP:ScanRetryTick(attempt)
  if self.scan.attemptId ~= attempt then
    self:CancelScanRetry()
    return
  end
  if not self.atAuctionHouse or not self.scan.waiting then
    self.scan.waiting = false
    self:CancelScanRetry()
    return
  end
  if self.scan.running then
    self:CancelScanRetry()
    return
  end

  local now = time()
  local waited = now - (self.scan.waitStarted or now)

  if waited >= THROTTLE then
    self.scan.waiting = false
    self:CancelScanRetry()
    self:Print("no auction data after 15 min; another addon may hold the scan. " ..
      "Try again later or /tradepost backup scan.")
    return
  end

  if not self.scan.retryNotified and waited >= REPLICATE_WAIT then
    self.scan.retryNotified = true
    self:Print("still waiting for auction data; retrying the full scan request...")
  end

  if now - (self.scan.lastRequestAt or 0) >= REPLICATE_RETRY then
    self.scan.lastRequestAt = now
    if TRADEPOST_DB then
      TRADEPOST_DB.lastReplicate = now
    end
    local ok, err = pcall(C_AuctionHouse.ReplicateItems)
    if not ok then
      self:Debug("replicate retry failed: " .. tostring(err))
    else
      self:Debug("replicate retry after " .. waited .. " s")
    end
  end
end

function TP:TryScan(force)
  if self.scan.running then
    self:Print("a scan is already running")
    return
  end
  if self.scan.waiting and not force then
    self:Print("already waiting for auction data; /tradepost scan force reprocesses a cached list")
    return
  end
  if force and self.scan.waiting then
    self.scan.waiting = false
    self:CancelScanRetry()
  end
  if self.scan.suppressUntil and time() < self.scan.suppressUntil then
    self:Print("Auction House error; scan retry in " ..
      remaining(self.scan.suppressUntil - time()))
    return
  end

  -- One id per scan attempt. A parallel backup crawl only commits if this
  -- attempt did not already complete successfully.
  local attempt = (self.scan.attemptId or 0) + 1
  self.scan.attemptId = attempt

  -- Fractional shares do not touch the replicate API at all: they read a
  -- browse slice that is different for every player and rotates hourly.
  if self:ScanShare() > 1 then
    self.scan.waiting = false
    self:CancelScanRetry()
    self:StartShardScan(attempt, force)
    return
  end

  local count = (C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems()) or 0
  local now = time()
  local db = self:LocalDB()
  local marketKey = self:MarketKey()
  local sameMarket = db.lastScanMarket == marketKey
  if db.lastScanMarket == nil and (TRADEPOST_DB.lastReplicate or 0) > 0 then
    -- First run: a populated list just arrived; assume it belongs to the AH we
    -- are standing at and harvest it. Later scans record the exact market.
    sameMarket = true
  end
  local lastReplicate = (TRADEPOST_DB and TRADEPOST_DB.lastReplicate) or 0
  local replicateAge = now - lastReplicate
  local lastScanAge = (db.lastScan and db.lastScan > 0) and (now - db.lastScan) or math.huge
  local recentScan = lastScanAge < 60

  -- /tradepost scan force: reprocess the list already in the client. This does not
  -- hit the 15-minute replicate throttle and is the way to force a fresh
  -- export for the companion.
  if force and count and count > 0 and sameMarket then
    self:Print("reprocessing cached list (" .. count .. " auctions)")
    self:StartProcessing(count)
    return
  end

  if force and (not count or count == 0) and replicateAge < THROTTLE then
    self:Print("cached list is empty after restart; client throttle: " ..
      remaining(THROTTLE - replicateAge))
    self:MaybeStartBackupScan(attempt, "replicate throttled")
    return
  end

  -- Harvest a fresh list for this market that we have not processed yet (first
  -- run, or another addon refreshed it). Do not reprocess our own recent scan.
  if not force and count and count > 0 and sameMarket and replicateAge < THROTTLE then
    if recentScan then
      self:Print("recent scan; next scan in " .. remaining(THROTTLE - lastScanAge) ..
        " (/tradepost status)")
      return
    end
    self:StartProcessing(count)
    return
  end

  -- The list is stale or from another market. Do not store it under this
  -- market; request a fresh replicate if the throttle allows.
  if not force and replicateAge < THROTTLE then
    if count and count > 0 and not sameMarket then
      self:Print("cached auction list is from another market; client throttle: " ..
        remaining(THROTTLE - replicateAge))
    elseif count and count > 0 then
      self:Print("cached auction list is stale; client throttle: " ..
        remaining(THROTTLE - replicateAge))
    else
      self:Print("client throttle active; next replicate in " ..
        remaining(THROTTLE - replicateAge))
    end
    self:MaybeStartBackupScan(attempt, "replicate throttled")
    return
  end

  self.scan.lastEventCount = nil
  self.scan.suppressUntil = nil
  -- Record the request, not only a successful list update. A failed or
  -- throttled request must not make us hammer the AH on every open.
  if TRADEPOST_DB then
    TRADEPOST_DB.lastReplicate = now
  end
  local ok, err = pcall(C_AuctionHouse.ReplicateItems)
  if not ok then
    self:Print("could not request a scan: " .. tostring(err))
    self:MaybeStartBackupScan(attempt, "replicate request failed")
    return
  end

  self.scan.waiting = true
  self:Print("scan requested; waiting for auction data...")

  -- Run the browse crawl next to the replicate request, but give the replicate
  -- request a minute first: browse queries share the AH message system and can
  -- delay its answer. The crawl has its own throttle, so it still completes
  -- when the replicate list never arrives.
  C_Timer.After(60, function()
    if TP.scan.attemptId == attempt then
      TP:MaybeStartBackupScan(attempt, "parallel")
    end
  end)

  self:StartScanRetry(attempt)

  -- The server can take well over 30 s on some days (right after login, or
  -- when another addon's request is queued). Keep waiting and let the late
  -- REPLICATE_ITEM_LIST_UPDATE be harvested; the retry ticker keeps asking.
  C_Timer.After(30, function()
    if self.scan.waiting and TP.scan.attemptId == attempt then
      self:Print("still waiting for auction data; the server can take a minute or two...")
    end
  end)
end

-- Diagnostic: can the auction house API be queried while the AH window is
-- closed? Does not store anything and pauses normal harvesting while it runs.
function TP:ProbeAuctionAPI()
  if not C_AuctionHouse or not C_AuctionHouse.ReplicateItems then
    self:Print("AH probe: C_AuctionHouse is not available")
    return
  end
  if self.scan.running or (self.browse and self.browse.state and self.browse.state.running) then
    self:Print("AH probe: a scan is running; try again when it is idle")
    return
  end

  local frameShown = AuctionHouseFrame and AuctionHouseFrame:IsShown()
  local start = C_AuctionHouse.GetNumReplicateItems() or 0
  self:Print(string.format("AH probe: atAuctionHouse=%s ahFrame=%s cachedReplicateItems=%d",
    tostring(self.atAuctionHouse), tostring(frameShown), start))
  self:Print("AH probe: calling ReplicateItems (uses the 15 min throttle, stores nothing)")

  self.probeActive = true
  local frame = CreateFrame("Frame")
  local finished = false

  local function stop()
    finished = true
    self.probeActive = false
    frame:UnregisterAllEvents()
  end

  frame:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
  frame:SetScript("OnEvent", function()
    local count = C_AuctionHouse.GetNumReplicateItems() or 0
    if count > start or start == 0 then
      self:Print("AH probe: list arrived, " .. count .. " items")
      stop()
    end
  end)

  if TRADEPOST_DB then
    TRADEPOST_DB.lastReplicate = time()
  end
  local ok, err = pcall(C_AuctionHouse.ReplicateItems)
  if not ok then
    self:Print("AH probe: ReplicateItems failed: " .. tostring(err))
    stop()
    return
  end

  C_Timer.After(30, function()
    if finished then
      return
    end
    local count = C_AuctionHouse.GetNumReplicateItems() or 0
    self:Print("AH probe: no list after 30 s (cachedReplicateItems=" .. count .. ")")
    stop()
  end)
end

function TP:ScheduleQuietCheck(count)
  if self.scan.running then
    return
  end
  self.scan.quietCount = count

  if self.scan.quietTimer then
    return
  end

  self.scan.quietTimer = C_Timer.NewTimer(QUIET_SECONDS, function()
    self.scan.quietTimer = nil
    local current = (C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems()) or 0
    if current > (self.scan.quietCount or 0) then
      self:ScheduleQuietCheck(current)
    else
      local ok, err = pcall(self.StartProcessing, self, current)
      if not ok then
        self:ReportError("scan-start", err)
      end
    end
  end)
end

function TP:StartProcessing(total)
  if self.scan.running or not total or total <= 0 then
    return
  end

  self.scan.running = true
  self.scan.waiting = false
  self:CancelScanRetry()
  self.scan.index = 0
  self.scan.total = total
  self.scan.acc = {}
  self.scan.metaSeen = {}
  self.scan.links = {}
  TP.itemLinks = TP.itemLinks or {}
  self.scan.auctions = 0
  self.scan.missing = 0
  self.scan.started = debugprofilestop()
  self.scan.marketKey = self:MarketKey()
  self.scan.lastEventCount = total
  self.scan.suppressUntil = nil

  self:Print("scanning " .. total .. " auctions...")

  self.scan.ticker = C_Timer.NewTicker(0, function()
    local index = self.scan.index
    local stop = math.min(index + CHUNK, total)

    local ok, err = pcall(function()
      for i = index, stop - 1 do
        local info = { C_AuctionHouse.GetReplicateItemInfo(i) }
        local quantity = info[3]
        local buyout = info[10]
        local itemID = info[17]
        local allInfo = info[18]

        if not allInfo then
          self.scan.missing = self.scan.missing + 1
        end

        if itemID and not self.scan.metaSeen[itemID] then
          self.scan.metaSeen[itemID] = true
          -- The AH link is available while the replicate list is loaded and
          -- lets the metadata pass read stats even when the item is not in the
          -- general item cache. This is TradePost's own scan; Auctionator is
          -- not involved.
          local link = C_AuctionHouse.GetReplicateItemLink(i)
          if link then
            self.scan.links[itemID] = link
            TP.itemLinks[itemID] = link
          end
          local name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(link or itemID)
          if not name or name == "" then
            name = type(info[1]) == "string" and info[1] or nil
            quality = quality or (type(info[4]) == "number" and info[4] or nil)
            icon = icon or info[2]
          end
          if name and name ~= "" then
            self:CacheItemMeta(itemID, name, quality, icon, link)
          end
        end

        if itemID and quantity and quantity > 0 and buyout and buyout > 0 then
          local key = self:KeyFromAuction(i, info)
          if key then
            local unitPrice = buyout / quantity
            local entry = self.scan.acc[key]
            if not entry then
              entry = { p = unitPrice, q = 0, n = 0 }
              self.scan.acc[key] = entry
            end
            if unitPrice < entry.p then
              entry.p = unitPrice
            end
            entry.q = entry.q + quantity
            entry.n = entry.n + 1
            self.scan.auctions = self.scan.auctions + 1
          end
        end
      end
    end)

    if not ok then
      if self.scan.ticker then
        self.scan.ticker:Cancel()
      end
      self.scan.running = false
      self.scan.acc = nil
      self:ReportError("scan", err)
      return
    end

    self.scan.index = stop
    if index > 0 and index % 50000 == 0 then
      self:Debug("scan progress " .. index .. "/" .. total)
    end

    if stop >= total then
      self.scan.ticker:Cancel()
      local ok, err = pcall(self.FinishScan, self)
      if not ok then
        self.scan.running = false
        self.scan.acc = nil
        self:ReportError("scan-finish", err)
      end
    end
  end)
end

function TP:FinishScan()
  local elapsed = debugprofilestop() - self.scan.started
  local acc = self.scan.acc
  local auctions = self.scan.auctions
  local missing = self.scan.missing
  local marketKey = self.scan.marketKey or self:MarketKey()

  self.scan.running = false
  self.scan.acc = nil
  self:CancelScanRetry()
  self.scan.lastEventCount = (C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems()) or self.scan.total
  if self.scan.attemptId then
    self.scan.okAttempt = self.scan.attemptId
  end

  -- The replicate scan is authoritative and fresher when it works; stop a
  -- still-running backup crawl instead of storing a second snapshot.
  local browse = self.browse and self.browse.state
  if browse and (browse.running or browse.holding) and
     browse.attempt == self.scan.attemptId then
    self:AbortBackupScan("regular scan succeeded")
  end

  self:CommitScan(acc, auctions, missing, elapsed, "replicate", marketKey)
end

-- Shared writer for the replicate scan and the browse backup. Both produce the
-- same key -> {p,q,n} accumulator, so storage, export and companion handling
-- stay identical.
function TP:CommitScan(acc, auctions, missing, elapsed, source, marketKey, detail)
  local timestamp = time()
  marketKey = marketKey or self:MarketKey()
  local db = self:LocalDBFor(marketKey)

  local unique = 0
  for key, entry in pairs(acc or {}) do
    self:SetLocalPriceFor(marketKey, key, math.floor(entry.p + 0.5), entry.q, entry.n, timestamp)
    unique = unique + 1
  end

  pcall(function()
    TP:DiscoverBlizzardFavorites(acc)
  end)
  self:RecordExport(marketKey, timestamp, acc)
  pcall(function()
    TP:SyncAuctionatorFavourites(false)
    TP:SyncAuctionatorWatchList(false)
  end)
  C_Timer.After(2, function()
    pcall(function()
      TP:SaveExport()
    end)
  end)
  pcall(function()
    TP:ScheduleExportRetry()
  end)

  db.lastScan = timestamp
  db.lastScanMarket = marketKey
  db.lastAuctions = auctions
  db.lastUnique = unique
  db.lastMissing = missing or 0
  db.lastDuration = math.floor((elapsed or 0) / 1000)
  db.lastScanSource = source or "replicate"

  self.scan.suppressUntil = time() + 60

  if source == "shard" then
    self:Print(string.format(
      "shard scan 1/%d (shard %d) stored %d auctions, %d items in %.1f s",
      detail and detail.share or 0, (detail and detail.shard or 0) + 1,
      auctions or 0, unique, (elapsed or 0) / 1000))
  elseif source == "backup" then
    self:Print(string.format(
      "backup scan stored %d auctions, %d items in %.1f s (browse crawl)",
      auctions or 0, unique, (elapsed or 0) / 1000))
  else
    self:Print(string.format(
      "scanned %d auctions, %d items in %.1f s (%d missing item info)",
      auctions or 0, unique, (elapsed or 0) / 1000, missing or 0))
  end
  return unique
end
