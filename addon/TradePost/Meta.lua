local ADDON, TP = ...
local L = TP.L

-- Advanced/admin item metadata backfill.
--
-- This module walks every item id the addon already knows about and stores a
-- compact copy of its full tooltip in TRADEPOST_ITEM_DETAILS. Items are handed
-- to the companion in batches of BATCH_SIZE through TRADEPOST_META_BATCH. The
-- companion acknowledges each batch by loading one of the TradePost_Ack_XX
-- LoadOnDemand addons, which sets TRADEPOST_META_ACK. We never advance to the
-- next batch without that acknowledgement, so a slow/flaky companion cannot
-- silently drop tooltip data.

local BATCH_SIZE = 500
local TICK_INTERVAL = 0.1 -- seconds
local PER_TICK = 2        -- 20 items/sec
local ACK_POLL_SECONDS = 20
local ACK_TIMEOUT_SECONDS = 300
local ACK_SLOTS = 16
local DEFAULT_ICON = 134400 -- inv_misc_questionmark

TP.itemLinks = TP.itemLinks or {}
TRADEPOST_ITEM_DETAILS = TRADEPOST_ITEM_DETAILS or {}
TRADEPOST_META_QUEUE = TRADEPOST_META_QUEUE or {
  ids = {},
  index = 1,
  total = 0,
  nextSeq = 1,
  synced = 0,
}
TRADEPOST_META_QUEUE.ids = TRADEPOST_META_QUEUE.ids or {}
TRADEPOST_META_QUEUE.index = TRADEPOST_META_QUEUE.index or 1
TRADEPOST_META_QUEUE.total = TRADEPOST_META_QUEUE.total or #TRADEPOST_META_QUEUE.ids
TRADEPOST_META_QUEUE.nextSeq = TRADEPOST_META_QUEUE.nextSeq or 1
TRADEPOST_META_QUEUE.synced = TRADEPOST_META_QUEUE.synced or 0
TRADEPOST_META_BATCH = TRADEPOST_META_BATCH or nil

TP.meta = TP.meta or {
  running = false,
  waitingAck = false,
  paused = false,
}

local function validID(id)
  return type(id) == "number" and id > 0 and id == math.floor(id)
end

local function keyID(key)
  if type(key) ~= "string" then
    return nil
  end
  local id = key:match("^i:(%d+)$")
  if not id then
    id = key:match("^g:(%d+):%d+$")
  end
  if not id then
    id = key:match("^p:(%d+)")
  end
  local number = tonumber(id)
  if validID(number) then
    return number
  end
  return nil
end

-- Build the id queue from the item cache and every locally scanned market.
-- Sorted so a reload/resume processes the same order.
local function collectIDs()
  local seen = {}
  for id in pairs(TRADEPOST_ITEMS or {}) do
    local number = tonumber(id)
    if validID(number) then
      seen[number] = true
    end
  end
  if TRADEPOST_DB and TRADEPOST_DB.markets then
    for _, db in pairs(TRADEPOST_DB.markets) do
      for key in pairs(db.prices or {}) do
        local number = keyID(key)
        if number then
          seen[number] = true
        end
      end
    end
  end
  local ids = {}
  for id in pairs(seen) do
    ids[#ids + 1] = id
  end
  table.sort(ids)
  return ids
end

local function numberOrNil(value)
  if type(value) == "number" then
    return value
  end
  return nil
end

local function stringOrNil(value)
  if type(value) == "string" and value ~= "" then
    return value
  end
  return nil
end

local function boolOrNil(value)
  if type(value) == "boolean" then
    return value
  end
  return nil
end

local function readStats(link)
  local stats = {}
  if not link or not C_Item or type(C_Item.GetItemStats) ~= "function" then
    return stats
  end
  local ok, result = pcall(C_Item.GetItemStats, link)
  if not ok or type(result) ~= "table" then
    return stats
  end
  for key, value in pairs(result) do
    -- Tooltip stat tables contain numbers; drop the occasional boolean flag.
    if type(key) == "string" and type(value) == "number" then
      stats[key] = value
    end
  end
  return stats
end

local function requestLoad(id)
  if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
    pcall(C_Item.RequestLoadItemDataByID, id)
  end
end

-- Equipment should always expose at least armor or a primary stat. If the
-- client has not cached it yet, GetItemStats returns an empty table; defer
-- instead of storing a permanent "no stats" record.
local function needsStats(classID, equipLoc)
  if classID ~= 2 and classID ~= 4 then
    return false
  end
  if equipLoc == "INVTYPE_NON_EQUIP_IGNORE" or equipLoc == "INVTYPE_BODY"
    or equipLoc == "INVTYPE_TABARD" or equipLoc == "INVTYPE_BAG" then
    return false
  end
  return true
end

-- C_TooltipInfo is the only reliable source for the full rendered tooltip.
-- Keep plain text only: no textures, fonts, colors or raw tooltip objects.
local function readDetailLines(id, link)
  local lines = {}
  if not C_TooltipInfo then
    return { lines = lines }
  end
  local ok, data
  if link and type(C_TooltipInfo.GetHyperlink) == "function" then
    ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
  end
  if not ok or type(data) ~= "table" then
    local fn = C_TooltipInfo.GetItemByID
    if type(fn) ~= "function" then
      return { lines = lines }
    end
    ok, data = pcall(fn, id)
    if not ok or type(data) ~= "table" then
      ok, data = pcall(fn, { itemID = id })
    end
  end
  if not ok or type(data) ~= "table" then
    return { lines = lines }
  end
  for _, line in ipairs(data.lines or {}) do
    local left = stringOrNil(line.leftText)
    local right = stringOrNil(line.rightText)
    local lineType = tonumber(line.type)
    if left or right then
      lines[#lines + 1] = {
        left = left,
        right = right,
        type = lineType,
      }
    end
  end
  return { lines = lines }
end

-- The client renders this while an item is not cached yet. Such a line is not
-- real tooltip data; defer the item and retry after the client loads it.
local function isPlaceholderLines(lines)
  if #lines == 0 then
    return true
  end
  if #lines == 1 then
    local line = lines[1]
    if line.type == 41 then
      return true
    end
    local text = line.left or line.right or ""
    local localized = _G.ITEM_RETRIEVING_INFO or "Retrieving item information"
    if text == localized or text:find("Retrieving item information", 1, true) then
      return true
    end
  end
  return false
end

local function readSetID(id, link)
  if not C_Item then
    return nil
  end
  local fn = C_Item.GetItemSetInfo or C_Item.GetItemSetID
  if type(fn) ~= "function" then
    return nil
  end
  local ok, result = pcall(fn, link or id)
  if not ok then
    return nil
  end
  if type(result) == "number" and result > 0 then
    return result
  end
  if type(result) == "table" then
    local setID = tonumber(result.setID or result.id or result[1])
    if setID and setID > 0 then
      return setID
    end
  end
  return nil
end

local function readInventoryType(id)
  if not C_Item then
    return nil
  end
  local fn = C_Item.GetItemInventoryType
  if type(fn) ~= "function" then
    return nil
  end
  local ok, result = pcall(fn, id)
  if ok then
    return numberOrNil(result)
  end
  return nil
end

local function hasUniqueLine(lines)
  local uniqueText = _G.ITEM_UNIQUE or "Unique"
  local uniqueEquipped = _G.ITEM_UNIQUE_EQUIPPABLE or "Unique-Equipped"
  for _, line in ipairs(lines or {}) do
    local left = line.left
    if left then
      if uniqueText and (left == uniqueText or left:find(uniqueText, 1, true)) then
        return true
      end
      if uniqueEquipped and left == uniqueEquipped then
        return true
      end
    end
  end
  return nil
end

-- Structured non-equipment traits parsed from plain tooltip text.
--
-- These values are additive to the metadata record (the companion ignores
-- unknown fields). When the same trait appears on several lines we keep the
-- largest positive value, which is the most useful if a tooltip lists multiple
-- ranks/charges.

local function parsePositiveInt(raw)
  if type(raw) ~= "string" and type(raw) ~= "number" then
    return nil
  end
  local cleaned = tostring(raw):gsub(",", "")
  local value = tonumber(cleaned)
  if not value then
    return nil
  end
  value = math.floor(value)
  if value > 0 then
    return value
  end
  return nil
end

local function keepMax(current, value)
  if value and value > 0 and (not current or value > current) then
    return value
  end
  return current
end

local function detailLineText(line)
  if type(line) == "string" then
    return line
  end
  if type(line) ~= "table" then
    return nil
  end
  local left = line.left or line.leftText
  local right = line.right or line.rightText
  if type(left) ~= "string" then
    left = nil
  end
  if type(right) ~= "string" then
    right = nil
  end
  if left and right and left ~= "" and right ~= "" then
    return left .. " " .. right
  end
  if left and left ~= "" then
    return left
  end
  if right and right ~= "" then
    return right
  end
  if type(line.text) == "string" and line.text ~= "" then
    return line.text
  end
  return nil
end

-- Match "<number> <keyword>" where the number is directly adjacent to the
-- localized keyword (optional whitespace/commas only). This intentionally
-- ignores percentages like "Restores 2% of your mana" because "%" sits between
-- the number and the keyword. Returns the largest positive integer found.
local function matchNumberBefore(text, keywords)
  local best
  for _, keyword in ipairs(keywords) do
    local init = 1
    while true do
      local startPos, endPos, raw = text:find("([%d][%d,]*)%s*" .. keyword, init)
      if not startPos then
        break
      end
      local prev = startPos > 1 and text:sub(startPos - 1, startPos - 1) or ""
      local nextChar = text:sub(endPos + 1, endPos + 1)
      local valid = not prev:match("[%d%.,]")
        and not nextChar:match("[%a]")
      if valid then
        best = keepMax(best, parsePositiveInt(raw))
      end
      init = startPos + 1
    end
  end
  return best
end

local function matchBagSlots(text)
  local best
  local keywords = { "slot", "platz", "plätz", "plÄtz" }
  for _, keyword in ipairs(keywords) do
    local init = 1
    while true do
      local startPos, _, raw = text:find(
        "([%d][%d,]*)%s*%-?%s*" .. keyword, init)
      if not startPos then
        break
      end
      local prev = startPos > 1 and text:sub(startPos - 1, startPos - 1) or ""
      if not prev:match("[%d%.,]") then
        best = keepMax(best, parsePositiveInt(raw))
      end
      init = startPos + 1
    end
  end
  return best
end

local function matchDuration(text)
  local best
  local patterns = {
    "over%s+(%d[%d,]*)%s*sec",
    "über%s+(%d[%d,]*)%s*sek",
    "Über%s+(%d[%d,]*)%s*sek",
  }
  for _, pattern in ipairs(patterns) do
    local init = 1
    while true do
      local startPos, _, raw = text:find(pattern, init)
      if not startPos then
        break
      end
      best = keepMax(best, parsePositiveInt(raw))
      init = startPos + 1
    end
  end
  return best
end

local function parseTraits(lines)
  local traits = {}
  local mana, health, bagSlots, duration
  for _, line in ipairs(lines or {}) do
    local text = detailLineText(line)
    if text then
      local lower = text:lower()
      local lineMana = matchNumberBefore(lower, { "mana" })
      local lineHealth = matchNumberBefore(lower, { "health", "gesundheit" })
      if lineMana then
        mana = keepMax(mana, lineMana)
      end
      if lineHealth then
        health = keepMax(health, lineHealth)
      end
      local lineBag = matchBagSlots(lower)
      if lineBag then
        bagSlots = keepMax(bagSlots, lineBag)
      end
      if lineMana or lineHealth then
        local lineDuration = matchDuration(lower)
        if lineDuration then
          duration = keepMax(duration, lineDuration)
        end
      end
    end
  end
  if bagSlots then
    traits.bag_slots = bagSlots
  end
  if mana then
    traits.mana_restore = mana
  end
  if health then
    traits.health_restore = health
  end
  if (mana or health) and duration then
    traits.duration_sec = duration
  end
  if next(traits) == nil then
    return nil
  end
  return traits
end

TP._parseTraits = parseTraits

-- Build one compact detail record for an item id. Returns nil for ids the
-- client cannot resolve (they are excluded from the batch rather than uploaded
-- with an empty name, which the server rejects).
function TP:MetaCollect(id)
  local cached = self.DecodeItem(TRADEPOST_ITEMS and TRADEPOST_ITEMS[id])
  local name, link, quality, itemLevel, requiredLevel, classID, subclassID
  local maxStack, equipLoc, icon, vendorPrice, bindType
  local ahLink = TP.itemLinks and TP.itemLinks[id]

  -- The browser already asks the client to load auction items by ID. The
  -- backfill must do the same; GetItemInfo alone only sees the current cache.
  requestLoad(id)

  if C_Item and type(C_Item.GetItemInfo) == "function" then
    -- GetItemInfo: name, link, quality, itemLevel, itemMinLevel, itemType,
    -- itemSubType, stackCount, equipLoc, icon, sellPrice, classID,
    -- subclassID, bindType. Positions 6/7 are localized strings, not the
    -- numeric class/subclass ids.
    local ok
    ok, name, link, quality, itemLevel, requiredLevel, _, _,
      maxStack, equipLoc, icon, vendorPrice, classID, subclassID, bindType =
      pcall(C_Item.GetItemInfo, id)
    if not ok then
      name = nil
    end
  end
  if not link then
    link = ahLink
  end
  if not link and C_Item and type(C_Item.GetItemLink) == "function" then
    local ok, value = pcall(C_Item.GetItemLink, id)
    if ok then
      link = stringOrNil(value)
    end
  end

  if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
    -- GetItemInfoInstant: itemID, itemType, itemSubType, itemEquipLoc,
    -- icon, classID, subclassID.
    local ok, instantID, instantType, instantSubType, instantEquipLoc,
      instantIcon, instantClass, instantSubclass =
      pcall(C_Item.GetItemInfoInstant, id)
    if ok then
      if not equipLoc then
        equipLoc = stringOrNil(instantEquipLoc)
      end
      if not icon and type(instantIcon) == "number" then
        icon = instantIcon
      end
      if not classID and type(instantClass) == "number" then
        classID = instantClass
      end
      if not subclassID and type(instantSubclass) == "number" then
        subclassID = instantSubclass
      end
    end
  end

  if not name then
    name = cached and cached.n
  end
  if not name then
    return nil
  end

  if not quality and cached then
    quality = cached.q
  end
  if not icon and cached then
    icon = cached.i
  end
  if not classID and cached then
    classID = cached.c
  end
  if not subclassID and cached then
    subclassID = cached.s
  end

  local detailLines = readDetailLines(id, link)
  if isPlaceholderLines(detailLines.lines) then
    -- Ask the client to load the item and retry it in a later pass. Keep any
    -- real details already stored from a previous run.
    if C_Item and type(C_Item.GetItemInfo) == "function" then
      pcall(C_Item.GetItemInfo, id)
    end
    requestLoad(id)
    self:MetaDefer(id)
    return nil
  end
  local stats = readStats(link)
  if next(stats) == nil and needsStats(classID, equipLoc) then
    requestLoad(id)
    self:MetaDefer(id)
    return nil
  end

  local armor = numberOrNil(stats["ITEM_MOD_ARMOR"])
    or numberOrNil(stats["ITEM_MOD_ARMOR_SHORT"])
  local traits = parseTraits(detailLines.lines)

  return {
    id = id,
    name = name,
    quality = numberOrNil(quality) or 1,
    class_id = numberOrNil(classID),
    subclass_id = numberOrNil(subclassID),
    icon = numberOrNil(icon) or DEFAULT_ICON,
    item_level = numberOrNil(itemLevel),
    required_level = numberOrNil(requiredLevel),
    bind_type = bindType,
    inventory_type = readInventoryType(id),
    equip_loc = stringOrNil(equipLoc),
    armor = armor,
    vendor_price = numberOrNil(vendorPrice),
    max_stack = numberOrNil(maxStack),
    unique_item = hasUniqueLine(detailLines.lines),
    set_id = readSetID(id, link),
    stats = stats,
    traits = traits,
    details = detailLines,
  }
end

-- Rebuild TRADEPOST_META_QUEUE. Force mode starts a fresh pass over every id.
-- explicitIDs optionally restricts the queue (admin missing-translation fetch).
function TP:MetaQueueBuild(force, explicitIDs)
  local queue = TRADEPOST_META_QUEUE
  local ids
  if type(explicitIDs) == "table" and #explicitIDs > 0 then
    ids = {}
    local seen = {}
    for _, value in ipairs(explicitIDs) do
      local id = tonumber(value)
      if validID(id) and not seen[id] then
        seen[id] = true
        ids[#ids + 1] = id
      end
    end
    table.sort(ids)
  else
    ids = collectIDs()
  end
  queue.ids = ids
  queue.idsSet = {}
  for _, id in ipairs(ids) do
    queue.idsSet[id] = true
  end
  queue.index = 1
  queue.total = #ids
  queue.completed = false
  queue.force = force and true or false
  queue.deferred = {}
  queue.deferPass = 0
  queue.nextSeq = queue.nextSeq or 1
  if force then
    queue.synced = 0
  end
  self.meta.pending = nil
  return #ids
end

function TP:MetaStopProcessTicker()
  if self.meta.processTicker then
    self.meta.processTicker:Cancel()
    self.meta.processTicker = nil
  end
end

function TP:MetaStopAckTicker()
  if self.meta.ackTicker then
    self.meta.ackTicker:Cancel()
    self.meta.ackTicker = nil
  end
end

function TP:MetaEnsureProcessTicker()
  if self.meta.processTicker or not C_Timer then
    return
  end
  self.meta.processTicker = C_Timer.NewTicker(TICK_INTERVAL, function()
    local ok, err = pcall(TP.MetaProcessTick, TP)
    if not ok then
      TP:ReportError("meta-process", err)
    end
  end)
end

function TP:MetaEnsureAckTicker()
  if self.meta.ackTicker or not C_Timer then
    return
  end
  self.meta.ackTicker = C_Timer.NewTicker(1, function()
    local ok, err = pcall(TP.MetaAckTick, TP)
    if not ok then
      TP:ReportError("meta-ack", err)
    end
  end)
end

function TP:MetaFinalizeBatch()
  local pending = self.meta.pending or {}
  self.meta.pending = nil
  if #pending == 0 then
    return false
  end
  local queue = TRADEPOST_META_QUEUE
  local seq = tonumber(queue.nextSeq) or 1
  queue.nextSeq = seq + 1
  TRADEPOST_META_BATCH = {
    seq = seq,
    count = #pending,
    items = pending,
  }
  self.meta.batchSeq = seq
  self.meta.batchCount = #pending
  -- Batch markers are for companion progress/ack only; collection keeps
  -- running. The Forever client flushes SavedVariables on a ~5 minute timer,
  -- so waiting per batch would stall and exhaust the one-shot ack slots.
  self.meta.waitingAck = false
  self.meta.ackStarted = nil
  self.meta.ackTimedOut = false
  self.meta.paused = false
  self.meta.lastAckPoll = self.meta.lastAckPoll or time()
  self.meta.ackIndex = 0
  self.meta.ackTried = {}
  TRADEPOST_META_QUEUE.ackTried = 0
  self:SaveExport()
  -- Retry the throttled flush so the companion sees details as soon as the
  -- client permits a write; a manual /reload also flushes.
  if self.ScheduleExportRetry then
    self:ScheduleExportRetry()
  end
  self:MetaEnsureAckTicker()
  self:Debug("metadata batch " .. seq .. " ready (" .. #pending .. " items)")
  return true
end
function TP:MetaFinish(reason)
  self:MetaStopProcessTicker()
  self:MetaStopAckTicker()
  self.meta.running = false
  self.meta.waitingAck = false
  self.meta.paused = false
  self.meta.pending = nil
  self.meta.batchSeq = nil
  self.meta.batchCount = nil
  self.meta.ackStarted = nil
  self.meta.ackTimedOut = false
  self.meta.lastAckPoll = nil
  local queue = TRADEPOST_META_QUEUE
  queue.lastRunDay = queue.lastRunDay or date("%Y-%m-%d")
  if (queue.index or 1) > (queue.total or 0) then
    queue.completed = true
  end
  self:SaveExport()
  if self.ScheduleExportRetry then
    self:ScheduleExportRetry()
  end
  self:Print(string.format(L["metadata sync %s (%s synced)"],
    L[reason or "finished"], tostring(queue.synced or 0)))
  if self.settings and self.settings.refresh then
    self.settings.refresh()
  end
end

function TP:MetaAckReceived(seq, count)
  local queue = TRADEPOST_META_QUEUE
  seq = tonumber(seq) or tonumber(self.meta.batchSeq) or 0
  count = tonumber(count) or tonumber(self.meta.batchCount)
    or (TRADEPOST_META_BATCH and TRADEPOST_META_BATCH.count) or BATCH_SIZE
  if seq > (queue.lastAckSeq or 0) then
    queue.lastAckSeq = seq
    queue.synced = (queue.synced or 0) + count
  end
  local batch = TRADEPOST_META_BATCH
  if batch and tonumber(batch.seq) == seq then
    -- The companion has ingested this batch. Drop its detail payload so the
    -- outbound SavedVariables file does not keep growing with already-sent
    -- tooltips. Unsent details and other batches stay in the table.
    local details = TRADEPOST_ITEM_DETAILS
    if details and type(batch.items) == "table" then
      for _, item in ipairs(batch.items) do
        local id = tonumber(item and item.id)
        if id then
          details[id] = nil
        end
      end
    end
    TRADEPOST_META_BATCH = nil
  end
  self:SaveExport()
  self:Debug("metadata batch " .. seq .. " acknowledged (" .. count ..
    " items, " .. tostring(queue.synced or 0) .. " synced)")
  if self.settings and self.settings.refresh then
    self.settings.refresh()
  end
end
local function isAddonLoaded(name)
  if C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function" then
    return C_AddOns.IsAddOnLoaded(name) and true or false
  end
  if type(IsAddOnLoaded) == "function" then
    local result = IsAddOnLoaded(name)
    if type(result) == "boolean" then
      return result
    end
    return result ~= nil and result ~= false
  end
  return false
end

local function loadAddon(name)
  if C_AddOns then
    -- A slot installed after the client's addon list was saved can still be
    -- disabled for this character; enable it before asking to load it.
    if type(C_AddOns.EnableAddOn) == "function" then
      pcall(C_AddOns.EnableAddOn, name)
    end
    if type(C_AddOns.LoadAddOn) == "function" then
      return C_AddOns.LoadAddOn(name)
    end
  end
  if type(LoadAddOn) == "function" then
    return LoadAddOn(name)
  end
  return false
end

-- Pick one ack slot to load for this batch. The Forever client's
-- IsAddOnLoaded is ambiguous (Ring.lua reads it as loading,loaded), so we do
-- not trust it here: each slot is attempted at most once per batch. Loading an
-- already-loaded slot is a harmless no-op; the next poll moves on.
function TP:MetaNextAckSlot()
  local meta = self.meta
  meta.ackTried = meta.ackTried or {}
  local preferred = meta.batchSeq and (meta.batchSeq % ACK_SLOTS) or nil
  local order = {}
  if preferred then
    order[#order + 1] = preferred
  end
  for offset = 0, ACK_SLOTS - 1 do
    local index = ((meta.ackIndex or 0) + offset) % ACK_SLOTS
    if index ~= preferred then
      order[#order + 1] = index
    end
  end
  for _, index in ipairs(order) do
    if not meta.ackTried[index] then
      meta.ackTried[index] = true
      meta.ackIndex = (index + 1) % ACK_SLOTS
      local tried = 0
      for _ in pairs(meta.ackTried) do
        tried = tried + 1
      end
      TRADEPOST_META_QUEUE.ackTried = tried
      return string.format("TradePost_Ack_%02d", index)
    end
  end
  return nil
end

function TP:MetaAckTick()
  local meta = self.meta
  if not meta.running then
    return
  end
  -- Never touch ack slots unless the admin mode is still enabled.
  if not (self.config and self.config.adminFullSync) then
    self:MetaStop()
    return
  end

  local now = time()
  if not meta.lastAckPoll or (now - meta.lastAckPoll) >= ACK_POLL_SECONDS then
    meta.lastAckPoll = now
    local name = self:MetaNextAckSlot()
    if name then
      local ok, result = pcall(loadAddon, name)
      if not ok then
        self:Debug("ack slot " .. name .. ": " .. tostring(result))
      else
        self:Debug("ack poll: loaded " .. name .. " -> " .. tostring(result))
      end
    else
      self:Debug("ack poll: no untried slots left")
    end
  end

  local ack = TRADEPOST_META_ACK
  if type(ack) == "table" and ack.ok ~= false then
    local seq = tonumber(ack.batch)
    if seq and seq > (TRADEPOST_META_QUEUE.lastAckSeq or 0) then
      self:MetaAckReceived(seq, ack.count)
    end
  end
end
-- ITEM_DATA_LOAD_RESULT only enqueues here; the ticker does the tooltip work
-- so the client event handler never blocks a frame.
function TP:MetaItemLoaded(itemID)
  local meta = self.meta
  if not meta or not meta.running or meta.paused then
    return
  end
  local queue = TRADEPOST_META_QUEUE
  local deferred = queue.deferred
  local inQueue = queue.idsSet and queue.idsSet[itemID]
  if not inQueue and not (deferred and deferred[itemID]) then
    return
  end
  if deferred then
    deferred[itemID] = nil
  end
  meta.ready = meta.ready or {}
  meta.readySet = meta.readySet or {}
  if meta.readySet[itemID] then
    return
  end
  meta.readySet[itemID] = true
  meta.ready[#meta.ready + 1] = itemID
  -- A deferred pass stops the ticker while it waits 60 seconds. Resume it so
  -- the loaded item is handled now instead of after that wait.
  self:MetaEnsureProcessTicker()
end

function TP:MetaProcessTick()
  local meta = self.meta
  if not meta.running or meta.paused then
    return
  end
  local queue = TRADEPOST_META_QUEUE
  local ids = queue.ids or {}
  local pending = meta.pending or {}
  local processed = 0

  -- Drain items whose load result arrived since the last tick. This is the
  -- fast path that replaces waiting for the next 60-second retry pass.
  local ready = meta.ready or {}
  local readyIndex = meta.readyIndex or 1
  while readyIndex <= #ready and processed < PER_TICK do
    local id = ready[readyIndex]
    readyIndex = readyIndex + 1
    processed = processed + 1
    if id then
      meta.readySet[id] = nil
      if validID(id) and not TRADEPOST_ITEM_DETAILS[id] then
        local detail = self:MetaCollect(id)
        if detail then
          TRADEPOST_ITEM_DETAILS[id] = detail
          pending[#pending + 1] = detail
        end
      end
    end
  end
  if readyIndex > #ready then
    meta.ready = {}
    meta.readyIndex = 1
  else
    meta.readyIndex = readyIndex
  end

  while (queue.index or 1) <= #ids and processed < PER_TICK do
    local id = ids[queue.index]
    queue.index = (queue.index or 1) + 1
    if queue.idsSet then
      queue.idsSet[id] = nil
    end
    processed = processed + 1
    if validID(id) and not (meta.readySet and meta.readySet[id])
      and not TRADEPOST_ITEM_DETAILS[id] then
      local detail = self:MetaCollect(id)
      if detail then
        TRADEPOST_ITEM_DETAILS[id] = detail
        pending[#pending + 1] = detail
      end
    end
  end
  meta.pending = pending

  if #pending >= BATCH_SIZE then
    self:MetaFinalizeBatch()
  elseif (queue.index or 1) > #ids then
    if #pending > 0 then
      self:MetaFinalizeBatch()
    end
    if #(meta.ready or {}) >= (meta.readyIndex or 1) then
      return -- drain the loaded queue on the next tick
    end
    self:MetaDeferredPass()
  end
end

function TP:MetaDefer(id)
  local queue = TRADEPOST_META_QUEUE
  queue.deferred = queue.deferred or {}
  queue.deferred[id] = true
end

-- Items whose tooltip was still "Retrieving item information", or equipment
-- whose stats are not cached yet, get up to five retry passes one minute
-- apart so RequestLoadItemDataByID can populate the client cache.
function TP:MetaDeferredPass()
  local queue = TRADEPOST_META_QUEUE
  local deferred = queue.deferred or {}
  local ids = {}
  for id in pairs(deferred) do
    local number = tonumber(id)
    if validID(number) then
      ids[#ids + 1] = number
    end
  end
  table.sort(ids)
  queue.deferred = {}
  local pass = tonumber(queue.deferPass) or 0
  if #ids == 0 or pass >= 5 then
    self:MetaFinish("complete")
    return
  end
  queue.deferPass = pass + 1
  queue.ids = ids
  queue.idsSet = {}
  for _, id in ipairs(ids) do
    queue.idsSet[id] = true
  end
  queue.index = 1
  queue.total = #ids
  queue.completed = false
  queue.lastRunDay = queue.lastRunDay or date("%Y-%m-%d")
  self.meta.pending = self.meta.pending or {}
  self:MetaStopProcessTicker()
  self:Print(string.format(L["metadata: %d item(s) not cached yet; retry pass %d in 60s"],
    #ids, queue.deferPass))
  if C_Timer then
    C_Timer.After(60, function()
      if self.meta.running and self.config and self.config.adminFullSync then
        self:MetaEnsureProcessTicker()
      end
    end)
  else
    self:MetaFinish("complete")
  end
end

-- Start/resume the backfill. Force starts a fresh pass over every known item;
-- explicitIDs restricts a forced pass to those item IDs.
function TP:MetaStart(force, manual, explicitIDs)
  if not self:CompanionReady() then
    self:Print(L["metadata sync needs the TradePost companion (not detected)."])
    return
  end
  if not (self.config and self.config.adminFullSync) then
    self:Print(L["admin full metadata sync is disabled. Enable it in /tradepost settings under Advanced / Admin first."])
    return
  end

  local meta = self.meta
  local queue = TRADEPOST_META_QUEUE
  local today = date("%Y-%m-%d")
  if queue.ids and not queue.idsSet then
    queue.idsSet = {}
    for _, id in ipairs(queue.ids) do
      if validID(id) then
        queue.idsSet[id] = true
      end
    end
  end
  local inProgress = queue.ids and #queue.ids > 0
    and (queue.index or 1) <= (queue.total or #queue.ids)
  -- Enabled admin sync runs at most once per day. Manual start/force always
  -- run, and an interrupted pass resumes on the next login.
  if not force and not manual and queue.lastRunDay == today and not inProgress then
    self:Print(string.format(L["metadata sync already ran today (%s); use /tradepost meta force to refresh now"], today))
    return
  end
  if force then
    -- Explicit admin action: discard the pending batch and start over.
    TRADEPOST_META_BATCH = nil
    TRADEPOST_ITEM_DETAILS = {}
    self:MetaQueueBuild(true, explicitIDs)
  elseif not (TRADEPOST_META_QUEUE.ids and #TRADEPOST_META_QUEUE.ids > 0)
    or (TRADEPOST_META_QUEUE.index or 1) > (TRADEPOST_META_QUEUE.total or 0) then
    if TRADEPOST_META_BATCH and TRADEPOST_META_BATCH.seq then
      -- Collection is already done; just make sure the last batch reaches the
      -- companion on the next (or a manual) SavedVariables flush.
      self:SaveExport()
      if self.ScheduleExportRetry then
        self:ScheduleExportRetry()
      end
      self:Print(L["metadata collection complete; waiting for the next SavedVariables flush"])
      return
    end
    local count = self:MetaQueueBuild(false)
    if count == 0 then
      self:Print(L["no known items to sync yet; scan the auction house first."])
      return
    end
  end

  meta.running = true
  meta.waitingAck = false
  meta.paused = false
  meta.ackTimedOut = false
  meta.batchSeq = nil
  meta.batchCount = nil
  meta.ackStarted = nil
  meta.lastAckPoll = nil
  meta.pending = meta.pending or {}
  meta.ready = {}
  meta.readyIndex = 1
  meta.readySet = {}
  queue.completed = false
  queue.nextSeq = queue.nextSeq or 1
  queue.lastRunDay = today
  self:MetaEnsureProcessTicker()
  self:Print(string.format(L["metadata sync started: %s queued, batch size %d"],
    tostring(TRADEPOST_META_QUEUE.total or 0), BATCH_SIZE))
  if self.settings and self.settings.refresh then
    self.settings.refresh()
  end
end

function TP:MetaStop()
  local meta = self.meta
  if meta.pending and #meta.pending > 0 then
    self:MetaFinalizeBatch()
  elseif TRADEPOST_META_BATCH and TRADEPOST_META_BATCH.seq then
    self:SaveExport()
  end
  self:MetaStopProcessTicker()
  self:MetaStopAckTicker()
  meta.running = false
  meta.waitingAck = false
  meta.paused = true
  meta.ready = {}
  meta.readyIndex = 1
  meta.readySet = {}
  self:SaveExport()
  self:Print(L["metadata sync stopped. Pending batch/queue data is kept."])
  if self.settings and self.settings.refresh then
    self.settings.refresh()
  end
end

-- Called on login. Resumes automatically when admin mode was left enabled.
function TP:MetaResume()
  if not self:CompanionReady() then
    return
  end
  if not (self.config and self.config.adminFullSync) then
    return
  end
  local batch = TRADEPOST_META_BATCH
  if batch and batch.seq then
    self:MetaStart(false, true)
    return
  end
  local queue = TRADEPOST_META_QUEUE
  local today = date("%Y-%m-%d")
  if queue.lastRunDay ~= today then
    -- Start the once-per-day pass. If yesterday's queue is incomplete,
    -- MetaStart resumes it; otherwise it rebuilds the full id queue.
    self:MetaStart(false)
    return
  end
  if queue and queue.ids and #queue.ids > 0 and not queue.completed
    and (queue.index or 1) <= (queue.total or #queue.ids) then
    self:MetaStart(false)
  end
end

function TP:MetaDetailCount()
  local count = 0
  for _ in pairs(TRADEPOST_ITEM_DETAILS or {}) do
    count = count + 1
  end
  return count
end

-- Ask the companion to refresh TRADEPOST_DATA.meta_ids for this client
-- locale. The data addon is only re-read on /reload.
function TP:MetaRequestMissingList()
  if not self:CompanionReady() then
    self:Print(L["metadata sync needs the TradePost companion (not detected)."])
    return false
  end
  TRADEPOST_EXPORT = TRADEPOST_EXPORT or {}
  TRADEPOST_EXPORT.metaRequest = {
    locale = (GetLocale and GetLocale()) or "enUS",
    at = time(),
  }
  self:SaveExport()
  if self.ScheduleExportRetry then
    self:ScheduleExportRetry()
  end
  self:Print(L["requested missing item list from companion; wait a few seconds, then /reload and run /tradepost meta missing again"])
  return true
end

-- Admin fetch for items the server has no name/detail metadata for in this
-- client's locale. IDs arrive through TRADEPOST_DATA.meta_ids (data addon).
function TP:MetaStartMissing(refresh)
  if not self:CompanionReady() then
    self:Print(L["metadata sync needs the TradePost companion (not detected)."])
    return
  end
  if not (self.config and self.config.adminFullSync) then
    self:Print(L["admin full metadata sync is disabled. Enable it in /tradepost settings under Advanced / Admin first."])
    return
  end
  if refresh then
    self:MetaRequestMissingList()
    return
  end
  local data = rawget(_G, "TRADEPOST_DATA")
  local ids = {}
  local seen = {}
  for _, value in ipairs((data and data.meta_ids) or {}) do
    local id = tonumber(value)
    if validID(id) and not seen[id] then
      seen[id] = true
      ids[#ids + 1] = id
    end
  end
  if #ids == 0 then
    self:Print(L["no missing items returned by the companion; refreshing the list; wait a few seconds, then /reload and run /tradepost meta missing again"])
    self:MetaRequestMissingList()
    return
  end
  self:Print(string.format(L["queued %d missing item(s) for this locale"], #ids))
  self:MetaStart(true, true, ids)
end

function TP:MetaStatusText()
  local meta = self.meta or {}
  local queue = TRADEPOST_META_QUEUE or {}
  local batch = TRADEPOST_META_BATCH
  local total = queue.total or #(queue.ids or {})
  local done = math.max(0, (queue.index or 1) - 1)
  if done > total then
    done = total
  end

  local state = L["off"]
  if self.config and self.config.adminFullSync then
    if meta.waitingAck then
      state = meta.ackTimedOut and L["waiting for ack (timed out)"] or L["waiting for ack"]
    elseif meta.paused then
      state = L["paused"]
    elseif meta.running then
      state = L["running"]
    else
      state = L["enabled (idle)"]
    end
  end

  local text = string.format(L["Admin full sync: %s   Queued %d/%d   Synced %d   Details %d"],
    state, done, total, queue.synced or 0, self:MetaDetailCount())
  if queue.lastRunDay then
    text = text .. string.format(L["   Last run %s"], tostring(queue.lastRunDay))
  end
  if batch and batch.seq then
    text = text .. string.format(L["   Batch %d (%d items)"],
      batch.seq, batch.count or #(batch.items or {}))
  elseif meta.batchSeq then
    text = text .. string.format(L["   Batch %d"], meta.batchSeq)
  end
  return text
end

function TP:MetaStatus()
  self:Print(self:MetaStatusText())
  local queue = TRADEPOST_META_QUEUE
  self:Print(L["queue persists in TRADEPOST_META_QUEUE; details in TRADEPOST_ITEM_DETAILS"])
  self:Print(L["batches require a companion ack via TradePost_Ack_00..15; newly installed ack addons are only discovered after a client restart"])
  if queue and queue.completed then
    self:Print(L["last full pass completed; use /tradepost meta force to requeue every item"])
  end
end

function TP:MetaInit()
  TRADEPOST_ITEM_DETAILS = TRADEPOST_ITEM_DETAILS or {}
  TRADEPOST_META_QUEUE = TRADEPOST_META_QUEUE or {}
  TRADEPOST_META_QUEUE.ids = TRADEPOST_META_QUEUE.ids or {}
  TRADEPOST_META_QUEUE.index = TRADEPOST_META_QUEUE.index or 1
  TRADEPOST_META_QUEUE.total = TRADEPOST_META_QUEUE.total
    or #TRADEPOST_META_QUEUE.ids
  TRADEPOST_META_QUEUE.nextSeq = TRADEPOST_META_QUEUE.nextSeq or 1
  TRADEPOST_META_QUEUE.synced = TRADEPOST_META_QUEUE.synced or 0
  self.meta = self.meta or {}
end

TP:MetaInit()

-- Non-blocking item-load signal. The browser has its own listener for names;
-- this one only feeds the metadata ready queue.
local metaLoader = CreateFrame("Frame")
metaLoader:RegisterEvent("ITEM_DATA_LOAD_RESULT")
metaLoader:SetScript("OnEvent", function(_, _, itemID, success)
  if not itemID or success == false then
    return
  end
  TP:MetaItemLoaded(itemID)
end)
