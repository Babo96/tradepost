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
local L = TP.L

local CLASS_IDS = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }

local function validShare(value)
  value = tonumber(value)
  if not value then
    return nil
  end
  for _, candidate in ipairs(TP.SCAN_SHARES) do
    if candidate == value then
      return candidate
    end
  end
  return nil
end

function TP:ScanShareSuggestion()
  local suggested = self.companion and validShare(self.companion.share)
  return suggested
end

function TP:ScanShareIsManual()
  return self.config and self.config.scanShareManual == true
end

function TP:ScanShare()
  if self:ScanShareIsManual() then
    return validShare(self.config and self.config.scanShare) or 1
  end
  return self:ScanShareSuggestion() or 1
end

local function hash32(text)
  local h = 5381
  for i = 1, #text do
    h = (h * 131 + string.byte(text, i)) % 2147483647
  end
  return h
end

local function keyItemID(key)
  if type(key) ~= "string" then
    return nil
  end
  return tonumber(key:match("^[ig]:(%d+)"))
end

-- Weighted work units for fractured scans, taken from the local prices and
-- the central data pack. A unit is a class (or a subclass of a large class);
-- its weight is the number of price keys it contains, which is also the number
-- of browse rows it produces. Cached for 30 minutes per market.
local function scanFocusKey(focus)
  if type(focus) ~= "table" or #focus == 0 then
    return ""
  end
  local parts = {}
  for _, entry in ipairs(focus) do
    parts[#parts + 1] = string.format("%d:%d",
      tonumber(entry.class_id) or -1, tonumber(entry.subclass_id) or 0)
  end
  return table.concat(parts, ",")
end

function TP:ScanUnits()
  local market = self:MarketKey()
  local focus = self.companion and self.companion.focus
  local focusKey = scanFocusKey(focus)
  local cache = self.scanUnitCache
  if cache and cache.market == market and cache.focusKey == focusKey
    and (time() - (cache.at or 0)) < 1800 then
    return cache.units
  end

  local counts, seen, total = {}, {}, 0

  local function add(key)
    if type(key) ~= "string" or seen[key] then
      return
    end
    local itemID = keyItemID(key)
    if not itemID then
      return
    end
    seen[key] = true

    local classID, subClassID
    if C_Item and C_Item.GetItemInfoInstant then
      local ok, _, _, _, _, _, cID, sID = pcall(C_Item.GetItemInfoInstant, itemID)
      if ok then
        classID, subClassID = cID, sID
      end
    end
    classID = tonumber(classID)
    if not classID then
      return
    end

    local info = counts[classID]
    if not info then
      info = { total = 0, subs = {} }
      counts[classID] = info
    end
    info.total = info.total + 1
    subClassID = tonumber(subClassID) or 0
    info.subs[subClassID] = (info.subs[subClassID] or 0) + 1
    total = total + 1
  end

  local db = self:LocalDB()
  for key in pairs(db.prices or {}) do
    add(key)
  end
  local central = self.central and self.central[market]
  if central and central.lookup then
    for key in pairs(central.lookup) do
      add(key)
    end
  end

  local units = {}
  if total > 0 then
    -- Classes with at least 8% of the market (and a floor) are split into
    -- subclasses so a single heavy class does not dominate one shard.
    local threshold = math.max(300, total * 0.08)
    local classIDs = {}
    for classID in pairs(counts) do
      classIDs[#classIDs + 1] = classID
    end
    table.sort(classIDs)

    for _, classID in ipairs(classIDs) do
      local info = counts[classID]
      local subs = {}
      for sub, count in pairs(info.subs) do
        if sub > 0 and count >= 20 then
          subs[#subs + 1] = { sub = sub, count = count }
        end
      end
      table.sort(subs, function(a, b)
        return a.sub < b.sub
      end)

      if info.total >= threshold and #subs >= 2 then
        for _, entry in ipairs(subs) do
          units[#units + 1] = {
            filters = { { classID = classID, subClassID = entry.sub } },
            weight = entry.count,
            key = classID * 1000 + entry.sub,
          }
        end
      else
        units[#units + 1] = {
          filters = { { classID = classID } },
          weight = info.total,
          key = classID * 1000,
        }
      end
    end
  end

  if #units == 0 then
    for _, classID in ipairs(CLASS_IDS) do
      units[#units + 1] = {
        filters = { { classID = classID } },
        weight = 1,
        key = classID * 1000,
      }
    end
  end

  -- Coverage-aware focus: when the server reports under-covered units, scan
  -- those units instead of the blind rotating slice. Units keep their local
  -- weights when known; focus-only units fall back to their stale+fresh count.
  if type(focus) == "table" and #focus > 0 then
    local byKey = {}
    for _, unit in ipairs(units) do
      if unit.key then
        byKey[unit.key] = unit
      end
    end
    local focused, focusSeen = {}, {}
    for _, entry in ipairs(focus) do
      local classID = tonumber(entry.class_id)
      local subclassID = tonumber(entry.subclass_id) or 0
      if classID and classID >= 0 and subclassID >= 0 then
        local key = classID * 1000 + subclassID
        if not focusSeen[key] then
          focusSeen[key] = true
          local unit = byKey[key]
          if not unit then
            local filters = { { classID = classID } }
            if subclassID > 0 then
              filters[1].subClassID = subclassID
            end
            unit = {
              filters = filters,
              weight = math.max((tonumber(entry.stale) or 0) + (tonumber(entry.fresh) or 0), 1),
              key = key,
            }
          end
          focused[#focused + 1] = unit
        end
      end
    end
    if #focused > 0 then
      units = focused
    end
  end

  self.scanUnitCache = {
    market = market,
    at = time(),
    units = units,
    total = total,
    focusKey = focusKey,
  }
  return units
end

-- Longest-processing-time style balance: largest unit first, always into the
-- currently lightest shard. Deterministic for a given unit list.
local function balancedShards(units, share)
  local sorted = {}
  for _, unit in ipairs(units) do
    sorted[#sorted + 1] = unit
  end
  table.sort(sorted, function(a, b)
    if a.weight == b.weight then
      return (a.key or 0) < (b.key or 0)
    end
    return a.weight > b.weight
  end)

  local shards = {}
  for index = 1, share do
    shards[index] = { units = {}, weight = 0 }
  end
  for _, unit in ipairs(sorted) do
    local target = 1
    for index = 2, share do
      if shards[index].weight < shards[target].weight then
        target = index
      end
    end
    shards[target].units[#shards[target].units + 1] = unit
    shards[target].weight = shards[target].weight + (unit.weight or 0)
  end
  return shards
end

function TP:ScanShareLabel(share)
  share = tonumber(share) or self:ScanShare()
  if share <= 1 then
    return L["Full scan (replicate)"]
  end
  return string.format(L["1/%d"], share)
end

function TP:ScanShareDetail(share)
  local plan = self:ShardPlan(share)
  local units = plan.classes or 0
  local detail
  if plan.weight and plan.weight > 0 then
    detail = string.format(L["%d unit%s, ~%d keys"], units, units == 1 and "" or "s", plan.weight)
  else
    detail = string.format(L["%d unit%s"], units, units == 1 and "" or "s")
  end
  if plan.focused then
    detail = detail .. L[" · coverage-prioritized"]
  end
  return detail
end

-- Returns { share, shard, units, thin, thinShard, bucket, classes, weight }.
-- Units are weighted by the local/central database, so each shard has roughly
-- the same number of keys.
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
    weight = 0,
    totalWeight = 0,
    focused = false,
  }

  if share <= 1 then
    for _, classID in ipairs(CLASS_IDS) do
      plan.units[#plan.units + 1] = {
        filters = { { classID = classID } },
        weight = 0,
        key = classID * 1000,
      }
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

  local units = self:ScanUnits()
  local focus = self.companion and self.companion.focus
  if type(focus) == "table" and #focus > 0 then
    plan.focused = true
  end
  local totalWeight = 0
  for _, unit in ipairs(units) do
    totalWeight = totalWeight + (unit.weight or 0)
  end
  plan.totalWeight = totalWeight

  if share <= #units then
    local shards = balancedShards(units, share)
    local chosen = shards[plan.shard + 1]
    plan.units = chosen.units
    plan.weight = chosen.weight
  else
    local sorted = {}
    for _, unit in ipairs(units) do
      sorted[#sorted + 1] = unit
    end
    table.sort(sorted, function(a, b)
      if (a.key or 0) == (b.key or 0) then
        return (a.weight or 0) > (b.weight or 0)
      end
      return (a.key or 0) < (b.key or 0)
    end)

    local unit = sorted[plan.shard % #units + 1]
    plan.units[1] = unit
    plan.thin = math.ceil(share / #units)
    plan.thinShard = math.floor(plan.shard / #units) % plan.thin
    plan.weight = math.floor((unit.weight or 0) / plan.thin)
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
    self:Print(L["fractured scans need the browse API; using a full scan from now on"])
    self:SetConfig("scanShare", 1)
    return false
  end
  if not self.atAuctionHouse then
    self:Print(L["open the auction house to run a shard scan"])
    return false
  end
  if self.browse.state and (self.browse.state.running or self.browse.state.holding) then
    self:Print(L["a scan is already running"])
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
  local extras = plan.thin > 1 and string.format(L[", 1/%d items"], plan.thin) or ""
  if plan.focused then
    extras = extras .. L[" · coverage-prioritized"]
  end
  self:Print(string.format(
    L["shard scan %s (shard %d, %d unit%s, ~%d keys%s)"],
    self:ScanShareLabel(share), plan.shard + 1, plan.classes,
    plan.classes == 1 and "" or "s", plan.weight or 0, extras))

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
