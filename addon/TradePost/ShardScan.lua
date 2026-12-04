-- Fractured scans.
--
-- A full C_AuctionHouse.ReplicateItems() scan downloads the entire market and
-- is throttled for 15 minutes across all addons. When many players contribute,
-- that is wasteful: one player does not need to read everything.
--
-- Fractional shares switch to the browse crawler and read only a slice of the
-- item classes. The slice is derived from a stable install id, the market and
-- the current hour, so different players read different classes and the slice
-- rotates over time. Below one class (share > 18) the player still reads one
-- class but keeps only a hash-selected subset of its items, so the upload and
-- the covered share shrink further.
--
-- Correctness: a browse row is the complete aggregate of one item key, so a
-- sliced scan produces correct prices/quantities for the items it covers. It
-- never splits auctions of the same item across players.

local ADDON, TP = ...

local CLASS_IDS = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }
local UNIT_COUNT = #CLASS_IDS

function TP:ScanShare()
  local share = tonumber(self.config and self.config.scanShare) or 1
  for _, value in ipairs(TP.SCAN_SHARES) do
    if value == share then
      return value
    end
  end
  return 1
end

local function hash32(text)
  local h = 5381
  for i = 1, #text do
    h = (h * 131 + string.byte(text, i)) % 2147483647
  end
  return h
end

function TP:ScanShareLabel(share)
  share = tonumber(share) or self:ScanShare()
  if share <= 1 then
    return "Full scan (replicate)"
  end
  if share <= UNIT_COUNT then
    local count = math.ceil(UNIT_COUNT / share)
    return string.format("1/%d · %d of %d classes", share, count, UNIT_COUNT)
  end
  return string.format("1/%d · 1 class, thinned", share)
end

-- Returns { share, shard, units, thin, thinShard, bucket, classes }.
--   units     itemClassFilters arrays to crawl, in order
--   thin      1, or the item-hash divisor inside the single class
--   thinShard slice index for the item hash
function TP:ShardPlan(share, forcedShard)
  share = tonumber(share) or self:ScanShare()
  local plan = {
    share = share,
    shard = 0,
    units = {},
    thin = 1,
    thinShard = 0,
    bucket = 0,
    classes = 0,
  }

  if share <= 1 then
    for _, classID in ipairs(CLASS_IDS) do
      plan.units[#plan.units + 1] = { filters = { { classID = classID } } }
    end
    plan.classes = #plan.units
    return plan
  end

  plan.bucket = math.floor(time() / 3600)
  local seed = tostring(self.config and self.config.scanId or "?") .. "|" ..
    self:MarketKey() .. "|" .. tostring(plan.bucket)
  if forcedShard ~= nil then
    plan.shard = forcedShard % share
  else
    plan.shard = hash32(seed) % share
  end

  if share <= UNIT_COUNT then
    local first = math.floor(UNIT_COUNT * plan.shard / share) + 1
    local last = math.floor(UNIT_COUNT * (plan.shard + 1) / share)
    if last < first then
      last = first
    end
    if first > UNIT_COUNT then
      first = UNIT_COUNT
      last = UNIT_COUNT
    end
    for index = first, last do
      plan.units[#plan.units + 1] = { filters = { { classID = CLASS_IDS[index] } } }
    end
  else
    local unit = plan.shard % UNIT_COUNT + 1
    plan.thin = math.ceil(share / UNIT_COUNT)
    plan.thinShard = math.floor(plan.shard / UNIT_COUNT) % plan.thin
    plan.units[1] = { filters = { { classID = CLASS_IDS[unit] } } }
  end

  plan.classes = #plan.units
  return plan
end

function TP:ShardItemMatches(itemID, plan)
  if not plan or (plan.thin or 1) <= 1 then
    return true
  end
  local seed = tostring(itemID) .. "|" .. tostring(plan.bucket or 0)
  return hash32(seed) % plan.thin == plan.thinShard
end

function TP:StartShardScan(attempt, force)
  local share = self:ScanShare()
  if share <= 1 then
    return false
  end
  if not self:CanBackupScan() then
    self:Print("fractured scans need the browse API; using a full scan from now on")
    self:SetConfig("scanShare", 1)
    return false
  end
  if not self.atAuctionHouse then
    self:Print("open the auction house to run a shard scan")
    return false
  end
  if self.browse.state and (self.browse.state.running or self.browse.state.holding) then
    self:Print("a scan is already running")
    return false
  end

  local now = time()
  if not force and TRADEPOST_DB and TRADEPOST_DB.lastShardScan and
     (now - TRADEPOST_DB.lastShardScan) < 120 then
    self:Debug("shard scan ran recently; skipping")
    return false
  end
  if TRADEPOST_DB then
    TRADEPOST_DB.lastShardScan = now
  end

  local plan = self:ShardPlan(share)
  self.scan.attemptId = attempt
  self:Print(string.format(
    "shard scan %s (shard %d, %d class%s%s)",
    self:ScanShareLabel(share), plan.shard + 1, plan.classes,
    plan.classes == 1 and "" or "es",
    plan.thin > 1 and (", 1/" .. plan.thin .. " items") or ""))

  return self:StartBackupScan(attempt, "shard", {
    mode = "shard",
    units = plan.units,
    share = plan.share,
    shard = plan.shard,
    thin = plan.thin,
    thinShard = plan.thinShard,
    bucket = plan.bucket,
  })
end
