local ADDON, TP = ...

-- Passive discovery of non-auction item sources during normal play.
--
-- Every source hint is stored compactly as one tab-separated record per item:
--   TRADEPOST_ITEM_SOURCES[itemID] = { "kind\tname\tzone\tnote\tprice\tsource_id\treagents", ... }
-- (max 8 records per item; price = vendor buy price in copper; optional
-- source_id = canonical instance/NPC/quest/recipe ID; optional reagents =
-- "itemID:qty,itemID:qty" for craft sources; old 4/5-field records are read as
-- price 0 / no ID). Basic item metadata is cached in TRADEPOST_ITEMS
-- via TP:CacheItemMeta so the companion can upload the item together with its
-- "where to get it" sources. Observed non-auction items also get full metadata
-- collected in TRADEPOST_ITEM_DETAILS. Nothing here scans auctions or inventory.

local MAX_SOURCES = 8
local MAX_META = 500
local META_BATCH_SIZE = 4
local META_BATCH_DELAY = 0.05
local MAX_MERCHANT_ITEMS = 500
local MAX_QUEST_ITEMS = 100
local MAX_CRAFT_LEGACY = 500
local MAX_LOOT_ITEMS = 100
local MAX_RECIPE_BATCH = 300
local MAX_REAGENTS = 12
local FLUSH_DELAY = 5
local QUEST_REQUEST_COOLDOWN = 300

TRADEPOST_ITEM_SOURCES = TRADEPOST_ITEM_SOURCES or {}
TRADEPOST_ITEMS = TRADEPOST_ITEMS or {}
TRADEPOST_ITEM_DETAILS = TRADEPOST_ITEM_DETAILS or {}

local ALLOWED_KINDS = {
  vendor = true,
  quest = true,
  craft = true,
  loot = true,
  other = true,
}

local seen = {}
local dirty = false
local flushTimer
local pendingMeta = {}
local requestedMeta = {}
local questTitles = {}
local questRequested = {}
local questDataQueue = {}
local debounces = {}
local metaQueue = {}
local metaQueued = {}
local metaIndex = 1
local metaBatchTimer

local function cleanPrice(value)
  local n = tonumber(value)
  if not n or n ~= n or n < 0 then
    n = 0
  end
  n = math.floor(n)
  if n < 0 then
    n = 0
  end
  return n
end

local function priceString(value)
  local n = cleanPrice(value)
  if type(TP.IntString) == "function" then
    local ok, text = pcall(TP.IntString, n)
    if ok and type(text) == "string" then
      return text
    end
  end
  if n > 2147483647 then
    return string.format("%.0f", n)
  end
  return string.format("%d", n)
end

-- Canonical dedupe key: old 4-field records are treated as price 0, so a
-- re-observed source with price 0 does not duplicate a persisted old record.
local function splitRecord(encoded)
  local fields = {}
  local start = 1
  while true do
    local pos = encoded:find("\t", start, true)
    if not pos then
      break
    end
    fields[#fields + 1] = encoded:sub(start, pos - 1)
    start = pos + 1
  end
  fields[#fields + 1] = encoded:sub(start)
  return fields
end

local function sourceKey(encoded)
  if type(encoded) ~= "string" then
    return nil
  end
  local fields = splitRecord(encoded)
  if #fields < 4 then
    return encoded
  end
  local price = #fields >= 5 and fields[5] or "0"
  return table.concat({
    fields[1], fields[2], fields[3], fields[4], priceString(price),
  }, "\t")
end

-- Richer records (canonical source ID / craft reagents) upgrade the same
-- source key in place instead of creating a duplicate hint.
local function recordRichness(fields)
  local score = #fields
  if fields[6] and fields[6] ~= "" then
    score = score + 10
  end
  if fields[7] and fields[7] ~= "" then
    score = score + 10
  end
  return score
end

local function clean(value, maxLen)
  if value == nil then
    return ""
  end
  local text = tostring(value)
  text = text:gsub("[%c]+", " ")
  text = text:gsub("%s+", " ")
  text = text:gsub("^%s+", "")
  text = text:gsub("%s+$", "")
  if maxLen and #text > maxLen then
    text = text:sub(1, maxLen)
    text = text:gsub("%s+$", "")
  end
  return text
end

local function validID(value)
  local id = tonumber(value)
  return id and id > 0 and id == math.floor(id) and id or nil
end

local function itemIDFromLink(value)
  if type(value) ~= "string" then
    return nil
  end
  local id = value:match("item:(%d+)")
  if id then
    return validID(id)
  end
  if value:match("^%d+$") then
    return validID(value)
  end
  return nil
end

local function resolveItemID(target)
  if type(target) == "number" then
    return validID(target)
  end
  if type(target) ~= "string" or target == "" then
    return nil
  end
  local id = itemIDFromLink(target)
  if id then
    return id
  end
  if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
    local ok, value = pcall(C_Item.GetItemInfoInstant, target)
    if ok then
      return validID(value)
    end
  end
  return nil
end

-- Load already persisted records into the dedupe map.
do
  for id, list in pairs(TRADEPOST_ITEM_SOURCES) do
    local itemID = validID(id)
    if itemID and type(list) == "table" then
      local map = {}
      for index, encoded in ipairs(list) do
        if type(encoded) == "string" then
          map[sourceKey(encoded)] = index
        end
      end
      seen[itemID] = map
    end
  end
end

local function cancelTimer(timer)
  if timer and type(timer.Cancel) == "function" then
    pcall(timer.Cancel, timer)
  end
end

local function report(area, err)
  if TP and type(TP.ReportError) == "function" then
    pcall(TP.ReportError, TP, area, err)
  end
end

local function safeAfter(delay, fn)
  if C_Timer and type(C_Timer.NewTimer) == "function" then
    local ok, timer = pcall(C_Timer.NewTimer, delay, fn)
    if ok and timer then
      return timer
    end
  end
  if C_Timer and type(C_Timer.After) == "function" then
    local ok = pcall(C_Timer.After, delay, fn)
    if ok then
      return true
    end
  end
  local ok, err = pcall(fn)
  if not ok then
    report("sources-timer", err)
  end
  return nil
end

-- Debounce related events so frames/client tables can populate first.
local function debounce(key, delay, fn)
  local prev = debounces[key]
  if prev then
    prev.active = false
    cancelTimer(prev.timer)
  end
  local entry = { active = true }
  debounces[key] = entry
  local function run()
    if not entry.active then
      return
    end
    entry.active = false
    if debounces[key] == entry then
      debounces[key] = nil
    end
    local ok, err = pcall(fn)
    if not ok then
      report("sources-" .. tostring(key), err)
    end
  end
  if C_Timer and type(C_Timer.NewTimer) == "function" then
    local ok, timer = pcall(C_Timer.NewTimer, delay, run)
    if ok and timer then
      entry.timer = timer
      return
    end
  end
  if C_Timer and type(C_Timer.After) == "function" then
    local ok = pcall(C_Timer.After, delay, run)
    if ok then
      return
    end
  end
  run()
end

local function flush()
  if not dirty then
    return true
  end
  dirty = false
  local saved = false
  if type(TP.SaveExport) == "function" then
    local ok, result = pcall(TP.SaveExport, TP)
    saved = ok and result ~= false
  end
  if not saved and type(TP.ScheduleExportRetry) == "function" then
    pcall(TP.ScheduleExportRetry, TP)
  end
  return saved
end

local function scheduleFlush()
  if flushTimer then
    cancelTimer(flushTimer)
    flushTimer = nil
  end
  local timer
  timer = safeAfter(FLUSH_DELAY, function()
    if flushTimer == timer then
      flushTimer = nil
    end
    flush()
  end)
  if timer ~= nil then
    flushTimer = timer
  end
end

local function markDirty()
  dirty = true
  scheduleFlush()
end

local function getItemInfo(value)
  if not (C_Item and type(C_Item.GetItemInfo) == "function") then
    return nil
  end
  local ok, name, link, quality, _, _, _, _, _, _, icon, sellPrice =
    pcall(C_Item.GetItemInfo, value)
  if not ok then
    return nil
  end
  if type(name) ~= "string" or name == "" then
    name = nil
  end
  return {
    name = name,
    link = type(link) == "string" and link or nil,
    quality = tonumber(quality),
    icon = tonumber(icon),
    sellPrice = tonumber(sellPrice),
  }
end

local function getItemNameByID(itemID)
  if C_Item and type(C_Item.GetItemNameByID) == "function" then
    local ok, name = pcall(C_Item.GetItemNameByID, itemID)
    if ok and type(name) == "string" and name ~= "" then
      return name
    end
  end
  return nil
end

local function getItemQualityByID(itemID)
  if C_Item and type(C_Item.GetItemQualityByID) == "function" then
    local ok, quality = pcall(C_Item.GetItemQualityByID, itemID)
    if ok then
      return tonumber(quality)
    end
  end
  return nil
end

local function getItemInstant(itemID, linkOrID)
  if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
    local ok, _, _, _, _, icon, classID, subclassID =
      pcall(C_Item.GetItemInfoInstant, linkOrID or itemID)
    if ok then
      return tonumber(icon), tonumber(classID), tonumber(subclassID)
    end
  end
  return nil
end

local function existingMeta(itemID)
  if type(TP.DecodeItem) ~= "function" then
    return nil
  end
  local ok, meta = pcall(TP.DecodeItem, TRADEPOST_ITEMS[itemID])
  if ok and meta and meta.n and meta.n ~= "" then
    return meta
  end
  return nil
end

local function ensureMeta(itemID, linkOrID)
  local existing = existingMeta(itemID)
  if existing then
    if not existing.v or existing.v == 0 then
      local info = getItemInfo(linkOrID or itemID)
      local sellPrice = info and info.sellPrice
      if sellPrice and sellPrice > 0 and type(TP.CacheItemMeta) == "function" then
        local ok, meta = pcall(TP.CacheItemMeta, TP, itemID, existing.n,
          existing.q, existing.i, linkOrID or itemID, sellPrice)
        if ok and meta and (meta.v or 0) > 0 then
          markDirty()
        end
      end
    end
    pendingMeta[itemID] = nil
    return true
  end

  local info = getItemInfo(linkOrID or itemID)
  local name = info and info.name or getItemNameByID(itemID)
  local quality = info and info.quality or getItemQualityByID(itemID)
  local instantIcon, classID, subclassID = getItemInstant(itemID, linkOrID)
  local icon = (info and info.icon) or instantIcon
  local link = (info and info.link) or (type(linkOrID) == "string" and linkOrID ~= "" and linkOrID or nil)
  local sellPrice = info and info.sellPrice or 0

  if name and name ~= "" then
    if type(TP.CacheItemMeta) == "function" then
      local ok, meta = pcall(TP.CacheItemMeta, TP, itemID, name, quality, icon,
        link or linkOrID or itemID, sellPrice)
      if ok and meta then
        pendingMeta[itemID] = nil
        return true
      end
    end
    -- CacheItemMeta may be unavailable/failed; keep the record compact anyway.
    if type(TP.EncodeItem) == "function" then
      local ok = pcall(function()
        local q = tonumber(quality)
        if not q or q < 0 then
          q = 1
        end
        TRADEPOST_ITEMS[itemID] = TP.EncodeItem({
          n = name,
          i = icon or 0,
          q = q,
          c = classID or 0,
          s = subclassID or 0,
          v = sellPrice or 0,
        })
      end)
      if ok then
        pendingMeta[itemID] = nil
        return true
      end
    end
  end

  if not pendingMeta[itemID] then
    pendingMeta[itemID] = linkOrID or true
  end
  if not requestedMeta[itemID] then
    requestedMeta[itemID] = true
    if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
      pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
  end
  return false
end

local function hasMetaTimer()
  return C_Timer and (type(C_Timer.NewTimer) == "function"
    or type(C_Timer.After) == "function")
end

local scheduleMetaBatch

local function processMetaBatch()
  metaBatchTimer = nil
  repeat
    local processed = 0
    while metaIndex <= #metaQueue and processed < META_BATCH_SIZE do
      local id = metaQueue[metaIndex]
      metaIndex = metaIndex + 1
      processed = processed + 1
      metaQueued[id] = nil
      if TRADEPOST_ITEM_DETAILS[id] == nil and type(TP.MetaCollect) == "function" then
        local ok, detail = pcall(TP.MetaCollect, TP, id)
        if ok and type(detail) == "table" and type(detail.name) == "string"
          and detail.name ~= "" then
          TRADEPOST_ITEM_DETAILS[id] = detail
          pendingMeta[id] = nil
          requestedMeta[id] = nil
          markDirty()
        else
          -- Item data/tooltip not ready yet: request load and retry on the
          -- item-loaded event via pendingMeta instead of spinning here.
          if not pendingMeta[id] then
            pendingMeta[id] = id
          end
          if not requestedMeta[id] then
            requestedMeta[id] = true
            if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
              pcall(C_Item.RequestLoadItemDataByID, id)
            end
          end
        end
      end
    end
    if metaIndex <= #metaQueue then
      if hasMetaTimer() then
        scheduleMetaBatch()
        return
      end
    end
  until metaIndex > #metaQueue
  metaQueue = {}
  metaQueued = {}
  metaIndex = 1
end

scheduleMetaBatch = function()
  if metaBatchTimer then
    return
  end
  local entry = { active = true }
  metaBatchTimer = entry
  local function run()
    if not entry.active then
      return
    end
    entry.active = false
    if metaBatchTimer == entry then
      metaBatchTimer = nil
    end
    local ok, err = pcall(processMetaBatch)
    if not ok then
      report("sources-meta", err)
    end
  end
  if C_Timer and type(C_Timer.NewTimer) == "function" then
    local ok, timer = pcall(C_Timer.NewTimer, META_BATCH_DELAY, run)
    if ok and timer then
      entry.timer = timer
      return
    end
  end
  if C_Timer and type(C_Timer.After) == "function" then
    local ok = pcall(C_Timer.After, META_BATCH_DELAY, run)
    if ok then
      return
    end
  end
  run()
end

local function queueMetaDetail(itemID)
  if type(TP.MetaCollect) ~= "function" then
    return
  end
  if TRADEPOST_ITEM_DETAILS[itemID] ~= nil then
    return
  end
  if metaQueued[itemID] then
    return
  end
  if (#metaQueue - metaIndex + 1) >= MAX_META then
    return
  end
  metaQueued[itemID] = true
  metaQueue[#metaQueue + 1] = itemID
  scheduleMetaBatch()
end

local function positiveID(value)
  local id = tonumber(value)
  if id and id > 0 and id == math.floor(id) then
    return id
  end
  return nil
end

local function unitNPCID(unit)
  if type(UnitGUID) ~= "function" then
    return nil
  end
  local ok, guid = pcall(UnitGUID, unit)
  if not ok or type(guid) ~= "string" then
    return nil
  end
  local id = guid:match("^Creature%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
  return positiveID(id)
end

local function currentInstanceID()
  if type(GetInstanceInfo) ~= "function" then
    return nil
  end
  local ok, id = pcall(function()
    return select(8, GetInstanceInfo())
  end)
  if ok then
    return positiveID(id)
  end
  return nil
end

local function observe(target, kind, name, zone, note, price, sourceID, reagents)
  local itemID = resolveItemID(target)
  if not itemID then
    return false
  end

  local rawKind = clean(kind, 24):lower()
  if not ALLOWED_KINDS[rawKind] then
    rawKind = "other"
  end
  local fields = {
    rawKind,
    clean(name, 120),
    clean(zone, 120),
    clean(note, 160),
    priceString(price),
  }
  local sid = positiveID(sourceID)
  local reagentText = ""
  if type(reagents) == "string" then
    reagentText = reagents:gsub("[^%d:,]", "")
    if #reagentText > 240 then
      reagentText = reagentText:sub(1, 240)
    end
    reagentText = reagentText:gsub("^[%s,]+", ""):gsub("[%s,]+$", "")
  end
  if sid or reagentText ~= "" then
    fields[#fields + 1] = sid and tostring(sid) or ""
    if reagentText ~= "" then
      fields[#fields + 1] = reagentText
    end
  end
  local encoded = table.concat(fields, "\t")
  local key = sourceKey(encoded)

  local list = TRADEPOST_ITEM_SOURCES[itemID]
  if type(list) ~= "table" then
    list = {}
    TRADEPOST_ITEM_SOURCES[itemID] = list
  end
  local itemSeen = seen[itemID]
  if not itemSeen then
    itemSeen = {}
    for index, existing in ipairs(list) do
      if type(existing) == "string" then
        itemSeen[sourceKey(existing)] = index
      end
    end
    seen[itemID] = itemSeen
  end

  local changed = false
  local existingIndex = itemSeen[key]
  if existingIndex then
    local existing = list[existingIndex]
    if type(existing) == "string" and existing ~= encoded
      and recordRichness(splitRecord(encoded)) > recordRichness(splitRecord(existing)) then
      list[existingIndex] = encoded
      changed = true
    end
  elseif #list < MAX_SOURCES then
    list[#list + 1] = encoded
    itemSeen[key] = #list
    changed = true
  end

  local hadMeta = existingMeta(itemID) ~= nil
  local hasMeta = ensureMeta(itemID, target)
  if changed or (hasMeta and not hadMeta) then
    markDirty()
  end
  if hasMeta and TRADEPOST_ITEM_DETAILS[itemID] == nil
    and not pendingMeta[itemID] then
    queueMetaDetail(itemID)
  end
  return true
end

local function unitName(unit)
  if type(UnitName) == "function" then
    local ok, name = pcall(UnitName, unit)
    if ok and type(name) == "string" and name ~= "" then
      return clean(name, 120)
    end
  end
  return nil
end

local function currentZone()
  if type(GetRealZoneText) == "function" then
    local ok, value = pcall(GetRealZoneText)
    if ok and type(value) == "string" and value ~= "" then
      return clean(value, 120)
    end
  end
  if type(GetZoneText) == "function" then
    local ok, value = pcall(GetZoneText)
    if ok and type(value) == "string" and value ~= "" then
      return clean(value, 120)
    end
  end
  if type(GetSubZoneText) == "function" then
    local ok, value = pcall(GetSubZoneText)
    if ok and type(value) == "string" and value ~= "" then
      return clean(value, 120)
    end
  end
  return ""
end

local function instanceName()
  if type(IsInInstance) == "function" and type(GetInstanceInfo) == "function" then
    local ok, inside = pcall(IsInInstance)
    if ok and inside then
      local ok2, name = pcall(GetInstanceInfo)
      if ok2 and type(name) == "string" and name ~= "" then
        return clean(name, 120)
      end
    end
  end
  return nil
end

local function merchantBuyPrice(index)
  if C_MerchantFrame and type(C_MerchantFrame.GetItemInfo) == "function" then
    local ok, info = pcall(C_MerchantFrame.GetItemInfo, index)
    if ok and type(info) == "table" then
      -- Extended cost / currency purchases have no money buy price.
      if info.hasExtendedCost or (tonumber(info.currencyID) or 0) ~= 0 then
        return 0
      end
      local price = cleanPrice(info.price)
      if price > 0 then
        return price
      end
      return 0
    end
  end
  if type(GetMerchantItemInfo) == "function" then
    -- Legacy: name, texture, price, stackCount, ...
    local ok, _, _, price = pcall(GetMerchantItemInfo, index)
    if ok then
      price = cleanPrice(price)
      if price > 0 then
        return price
      end
    end
  end
  return 0
end

local function scanMerchant()
  local count
  if type(GetMerchantNumItems) == "function" then
    local ok, value = pcall(GetMerchantNumItems)
    if ok then
      count = tonumber(value)
    end
  end
  if not count and C_MerchantFrame and type(C_MerchantFrame.GetNumItems) == "function" then
    local ok, value = pcall(C_MerchantFrame.GetNumItems)
    if ok then
      count = tonumber(value)
    end
  end
  if not count or count <= 0 then
    return
  end
  if count > MAX_MERCHANT_ITEMS then
    count = MAX_MERCHANT_ITEMS
  end
  local vendor = unitName("npc") or "Vendor"
  local zone = currentZone()
  for i = 1, count do
    local target
    if type(GetMerchantItemID) == "function" then
      local ok, id = pcall(GetMerchantItemID, i)
      if ok then
        target = validID(id)
      end
    end
    if not target and type(GetMerchantItemLink) == "function" then
      local ok, link = pcall(GetMerchantItemLink, i)
      if ok and type(link) == "string" and link ~= "" then
        target = link
      end
    end
    if target then
      observe(target, "vendor", vendor, zone, "", merchantBuyPrice(i), unitNPCID("npc"))
    end
  end
end

local function scanQuestFrame()
  local title = "Quest"
  local questID
  if type(GetQuestID) == "function" then
    local ok, value = pcall(GetQuestID)
    if ok then
      questID = positiveID(value)
    end
  end
  if type(GetTitleText) == "function" then
    local ok, value = pcall(GetTitleText)
    if ok and type(value) == "string" and value ~= "" then
      title = clean(value, 120)
    end
  end

  if type(GetNumQuestRewards) == "function" and type(GetQuestItemLink) == "function" then
    local ok, count = pcall(GetNumQuestRewards)
    count = ok and tonumber(count) or 0
    if count > MAX_QUEST_ITEMS then
      count = MAX_QUEST_ITEMS
    end
    for i = 1, count do
      local okLink, link = pcall(GetQuestItemLink, "reward", i)
      if okLink and type(link) == "string" and link ~= "" then
        observe(link, "quest", title, "", "reward", nil, questID)
      end
    end
  end

  if type(GetNumQuestChoices) == "function" and type(GetQuestItemLink) == "function" then
    local ok, count = pcall(GetNumQuestChoices)
    count = ok and tonumber(count) or 0
    if count > MAX_QUEST_ITEMS then
      count = MAX_QUEST_ITEMS
    end
    for i = 1, count do
      local okLink, link = pcall(GetQuestItemLink, "choice", i)
      if okLink and type(link) == "string" and link ~= "" then
        observe(link, "quest", title, "", "choice", nil, questID)
      end
    end
  end
end

local function requestQuest(questID)
  local now = time and time() or 0
  local last = questRequested[questID]
  if last and now - last < QUEST_REQUEST_COOLDOWN then
    return
  end
  questRequested[questID] = now
  if C_QuestLog and type(C_QuestLog.RequestLoadQuestByID) == "function" then
    pcall(C_QuestLog.RequestLoadQuestByID, questID)
  end
end

local function scanQuestLog()
  local found = {}
  if C_QuestLog and type(C_QuestLog.GetNumQuestLogEntries) == "function"
    and type(C_QuestLog.GetInfo) == "function" then
    local ok, count = pcall(C_QuestLog.GetNumQuestLogEntries)
    count = ok and tonumber(count) or 0
    if count > MAX_QUEST_ITEMS then
      count = MAX_QUEST_ITEMS
    end
    for i = 1, count do
      local okInfo, info = pcall(C_QuestLog.GetInfo, i)
      if okInfo and type(info) == "table" and not info.isHeader then
        local questID = validID(info.questID)
        if questID then
          if type(info.title) == "string" and info.title ~= "" then
            questTitles[questID] = clean(info.title, 120)
          end
          found[questID] = true
        end
      end
    end
  elseif type(GetNumQuestLogEntries) == "function" and type(GetQuestLogTitle) == "function" then
    local ok, count = pcall(GetNumQuestLogEntries)
    count = ok and tonumber(count) or 0
    if count > MAX_QUEST_ITEMS then
      count = MAX_QUEST_ITEMS
    end
    for i = 1, count do
      local results = { pcall(GetQuestLogTitle, i) }
      if results[1] then
        local title = results[2]
        local isHeader = false
        local questID
        if type(results[5]) == "boolean" then
          -- title, level, suggestedGroup, isHeader, isCollapsed, isComplete,
          -- frequency, questID
          isHeader = results[5]
          questID = results[9]
        elseif type(results[6]) == "boolean" then
          -- title, level, questTag, suggestedGroup, isHeader, isCollapsed,
          -- isComplete, frequency, questID
          isHeader = results[6]
          questID = results[10]
        else
          isHeader = results[4] == true or results[5] == true
          questID = results[10] or results[9] or results[8]
        end
        if not isHeader then
          local id = validID(questID)
          if id then
            if type(title) == "string" and title ~= "" then
              questTitles[id] = clean(title, 120)
            end
            found[id] = true
          end
        end
      end
    end
  end

  for questID in pairs(found) do
    requestQuest(questID)
  end
end

local function numericID(value)
  if type(value) == "number" then
    return validID(value)
  end
  if type(value) == "string" then
    return itemIDFromLink(value)
  end
  return nil
end

local function questInfoItemID(...)
  local args = { ... }
  -- Modern APIs return name, texture, numItems, quality, isUsable, itemID.
  local id = numericID(args[6])
  if id then
    return id
  end
  for i = 2, #args do
    local value = args[i]
    if type(value) == "string" then
      local linkID = value:match("item:(%d+)")
      if linkID then
        id = validID(linkID)
        if id then
          return id
        end
      end
    end
  end
  return nil
end

local function questTitle(questID)
  if C_QuestLog and type(C_QuestLog.GetTitleForQuestID) == "function" then
    local ok, title = pcall(C_QuestLog.GetTitleForQuestID, questID)
    if ok and type(title) == "string" and title ~= "" then
      local cleanTitle = clean(title, 120)
      questTitles[questID] = cleanTitle
      return cleanTitle
    end
  end
  return questTitles[questID] or "Quest"
end

local function scanQuestData(questID)
  local id = validID(questID)
  if not id then
    return
  end
  local title = questTitle(id)

  if type(GetNumQuestLogRewards) == "function" then
    local ok, count = pcall(GetNumQuestLogRewards, id)
    if not ok then
      ok, count = pcall(GetNumQuestLogRewards)
    end
    count = ok and tonumber(count) or 0
    if count > MAX_QUEST_ITEMS then
      count = MAX_QUEST_ITEMS
    end
    if type(GetQuestLogRewardInfo) == "function" then
      for i = 1, count do
        local okInfo, a, b, c, d, e, f = pcall(GetQuestLogRewardInfo, i, id)
        if not okInfo then
          okInfo, a, b, c, d, e, f = pcall(GetQuestLogRewardInfo, i)
        end
        if okInfo then
          local itemID = questInfoItemID(a, b, c, d, e, f)
          if itemID then
            observe(itemID, "quest", title, "", "reward", nil, id)
          end
        end
      end
    end
  end

  if type(GetNumQuestLogChoices) == "function" then
    local ok, count = pcall(GetNumQuestLogChoices, id)
    if not ok then
      ok, count = pcall(GetNumQuestLogChoices)
    end
    count = ok and tonumber(count) or 0
    if count > MAX_QUEST_ITEMS then
      count = MAX_QUEST_ITEMS
    end
    if type(GetQuestLogChoiceInfo) == "function" then
      for i = 1, count do
        local okInfo, a, b, c, d, e, f = pcall(GetQuestLogChoiceInfo, i, id)
        if not okInfo then
          okInfo, a, b, c, d, e, f = pcall(GetQuestLogChoiceInfo, i)
        end
        if okInfo then
          local itemID = questInfoItemID(a, b, c, d, e, f)
          if itemID then
            observe(itemID, "quest", title, "", "choice", nil, id)
          end
        end
      end
    end
  end
end

local function processQuestDataQueue()
  local queue = questDataQueue
  questDataQueue = {}
  for _, entry in ipairs(queue) do
    if entry.success ~= false then
      local ok, err = pcall(scanQuestData, entry.questID)
      if not ok then
        report("sources-quest-data", err)
      end
    end
  end
end

local function professionName()
  if C_TradeSkillUI and type(C_TradeSkillUI.GetBaseProfessionInfo) == "function" then
    local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
    if ok and type(info) == "table" and type(info.professionName) == "string"
      and info.professionName ~= "" then
      return clean(info.professionName, 120)
    end
  end
  if type(GetTradeSkillLine) == "function" then
    local ok, name = pcall(GetTradeSkillLine)
    if ok and type(name) == "string" and name ~= "" then
      return clean(name, 120)
    end
  end
  if type(GetCraftDisplaySkillLine) == "function" then
    local ok, name = pcall(GetCraftDisplaySkillLine)
    if ok and type(name) == "string" and name ~= "" then
      return clean(name, 120)
    end
  end
  return "Crafting"
end

local function recipeIDFromValue(value, fields, depth)
  if type(value) == "number" then
    return validID(value)
  end
  if type(value) == "string" then
    return itemIDFromLink(value)
  end
  if type(value) ~= "table" or (depth or 0) > 3 then
    return nil
  end
  if fields then
    for _, field in ipairs(fields) do
      local id = recipeIDFromValue(value[field], nil, (depth or 0) + 1)
      if id then
        return id
      end
    end
  end
  return nil
end

local function outputIDFromOutputTable(info, depth)
  if type(info) ~= "table" or (depth or 0) > 3 then
    return nil
  end
  local id = recipeIDFromValue(info, {
    "itemID", "itemId", "itemid", "id",
    "hyperlink", "itemLink", "link",
  }, depth)
  if id then
    return id
  end
  local output = info.outputItem or info.output
  if output then
    id = recipeIDFromValue(output, {
      "itemID", "itemId", "id", "hyperlink", "itemLink", "link",
    }, (depth or 0) + 1)
    if id then
      return id
    end
  end
  return nil
end

local function recipeInfoFields(info, depth)
  if type(info) ~= "table" or (depth or 0) > 3 then
    return nil, nil
  end
  local id = recipeIDFromValue(info, {
    "craftedItemID", "craftedItemId",
    "itemID", "itemId", "itemid",
    "outputItemID", "outputItemId",
    "resultItemID", "resultItemId",
    "hyperlink", "itemLink", "link",
  }, depth)
  local name = info.name or info.recipeName
  if type(name) ~= "string" or name == "" then
    name = nil
  end
  if not id then
    local output = info.outputItem or info.output
    if type(output) == "table" then
      id = outputIDFromOutputTable(output, (depth or 0) + 1)
    end
  end
  return id, name
end

local function schematicFields(info, depth)
  if type(info) ~= "table" or (depth or 0) > 3 then
    return nil, nil
  end
  local id = recipeIDFromValue(info, {
    "outputItemID", "outputItemId",
    "itemID", "itemId", "itemid",
    "craftedItemID", "craftedItemId",
    "resultItemID", "resultItemId",
  }, depth)
  local name = info.name or info.recipeName
  if type(name) ~= "string" or name == "" then
    name = nil
  end
  local outputItems = info.outputItems
  if not id and type(outputItems) == "table" then
    for i = 1, math.min(#outputItems, 4) do
      local entry = outputItems[i]
      if type(entry) == "table" then
        id = outputIDFromOutputTable(entry, (depth or 0) + 1)
      else
        id = recipeIDFromValue(entry, nil, (depth or 0) + 1)
      end
      if id then
        break
      end
    end
  end
  return id, name
end

local function oneForAllRecipeMap(profName)
  local api = rawget(_G, "OneForAll_API")
  if type(api) ~= "table" then
    return nil
  end
  if type(api.GetRecipes) ~= "function" or (tonumber(api.version) or 0) < 1 then
    return nil
  end
  local ok, recipes = pcall(api.GetRecipes, profName)
  if not ok or type(recipes) ~= "table" then
    return nil
  end
  local map = {}
  for key, value in pairs(recipes) do
    local recipeID = validID(key)
    if recipeID then
      local id
      if type(value) == "table" then
        id = recipeIDFromValue(value, {
          "itemID", "itemId", "item_id",
          "id", "outputItemID", "outputItemId",
          "resultItemID", "craftedItemID",
        })
      else
        id = recipeIDFromValue(value)
      end
      if id then
        map[recipeID] = id
      end
    elseif type(value) == "table" then
      local rid = validID(value.spellID or value.spellId or value.recipeID or value.recipeId or value.id)
      local id = recipeIDFromValue(value, {
        "itemID", "itemId", "item_id", "item_id", "id",
        "outputItemID", "outputItemId",
        "resultItemID", "craftedItemID",
      })
      if rid and id then
        map[rid] = id
      end
    end
  end
  if next(map) == nil then
    return nil
  end
  return map
end

local function resolveRecipe(recipeID, fallbackMap)
  local itemID, recipeName
  local ui = C_TradeSkillUI

  if ui and type(ui.GetRecipeOutputItemData) == "function" then
    local ok, a, b, c, d = pcall(ui.GetRecipeOutputItemData, recipeID)
    for _, value in ipairs({ a, b, c, d }) do
      if type(value) == "table" then
        itemID = outputIDFromOutputTable(value)
        if itemID then
          break
        end
      elseif type(value) == "string" then
        local linkID = value:match("item:(%d+)")
        if linkID then
          itemID = validID(linkID)
          break
        end
      elseif type(value) == "number" then
        itemID = validID(value)
        if itemID then
          break
        end
      end
    end
    if not itemID then
      ok, a, b, c, d = pcall(ui.GetRecipeOutputItemData, recipeID, {}, {}, 0)
      for _, value in ipairs({ a, b, c, d }) do
        if type(value) == "table" then
          itemID = outputIDFromOutputTable(value)
          if itemID then
            break
          end
        elseif type(value) == "string" then
          local linkID = value:match("item:(%d+)")
          if linkID then
            itemID = validID(linkID)
            break
          end
        elseif type(value) == "number" then
          itemID = validID(value)
          if itemID then
            break
          end
        end
      end
    end
  end

  if ui and type(ui.GetRecipeInfo) == "function" then
    local ok, a, b, c = pcall(ui.GetRecipeInfo, recipeID)
    if ok then
      for _, value in ipairs({ a, b, c }) do
        if type(value) == "table" then
          local id, name = recipeInfoFields(value)
          if id and not itemID then
            itemID = id
          end
          if name and not recipeName then
            recipeName = name
          end
        elseif type(value) == "string" then
          if not recipeName and not value:match("item:") and not value:match("^%d+$") then
            recipeName = value
          end
        end
      end
    end
  end

  if not itemID and ui and type(ui.GetRecipeSchematic) == "function" then
    local ok, a = pcall(ui.GetRecipeSchematic, recipeID, false)
    if ok and type(a) == "table" then
      local id, name = schematicFields(a)
      itemID = id
      recipeName = recipeName or name
    end
  end

  if not itemID then
    local linkFns = {
      ui and ui.GetRecipeLink,
      ui and ui.GetRecipeItemLink,
      rawget(_G, "GetRecipeLink"),
      rawget(_G, "GetRecipeItemLink"),
    }
    for _, fn in ipairs(linkFns) do
      if type(fn) == "function" then
        local ok, link = pcall(fn, recipeID)
        if ok then
          itemID = itemIDFromLink(link)
          if itemID then
            break
          end
        end
      end
    end
  end

  if not itemID and fallbackMap then
    itemID = fallbackMap[recipeID]
  end

  return itemID, recipeName
end

local function reagentBag()
  return { map = {}, order = {} }
end

local function addReagent(bag, itemID, quantity)
  itemID = positiveID(itemID)
  quantity = math.floor(tonumber(quantity) or 0)
  if not itemID or quantity <= 0 or quantity > 10000 then
    return false
  end
  if bag.map[itemID] then
    bag.map[itemID] = math.min(10000, bag.map[itemID] + quantity)
    return true
  end
  if #bag.order >= MAX_REAGENTS then
    return false
  end
  bag.map[itemID] = quantity
  bag.order[#bag.order + 1] = itemID
  return true
end

local function reagentString(bag)
  if type(bag) ~= "table" or #bag.order == 0 then
    return nil
  end
  local parts = {}
  for _, itemID in ipairs(bag.order) do
    parts[#parts + 1] = tostring(itemID) .. ":" .. tostring(bag.map[itemID])
  end
  return table.concat(parts, ",")
end

local function reagentEntryID(entry)
  if type(entry) == "table" then
    local direct = recipeIDFromValue(entry, {
      "itemID", "itemId", "itemid", "item_id", "id",
      "hyperlink", "itemLink", "link",
    }, 0)
    if direct then
      return direct
    end
    for _, nested in ipairs({ entry.reagent, entry.item, entry.reagentInfo }) do
      if type(nested) == "table" then
        local id = recipeIDFromValue(nested, {
          "itemID", "itemId", "itemid", "item_id", "id",
          "hyperlink", "itemLink", "link",
        }, 0)
        if id then
          return id
        end
      end
    end
  end
  return nil
end

local function reagentEntryQuantity(entry)
  if type(entry) ~= "table" then
    return 1
  end
  local quantity = entry.quantityRequired or entry.quantity or entry.minQuantity
    or entry.reagentCount or entry.count or entry.amount
  if type(quantity) == "table" then
    quantity = quantity.min or quantity.max
  end
  if type(entry.reagent) == "table" then
    quantity = quantity or entry.reagent.quantityRequired or entry.reagent.quantity
  end
  quantity = tonumber(quantity)
  if not quantity or quantity <= 0 then
    quantity = 1
  end
  return quantity
end

local function addReagentEntries(bag, list)
  if type(list) ~= "table" then
    return
  end
  for _, entry in ipairs(list) do
    local id = reagentEntryID(entry)
    if id then
      addReagent(bag, id, reagentEntryQuantity(entry))
    end
  end
end

-- Recipe reagents from the modern profession API (reagentSlotSchematics).
local function schematicReagents(recipeID)
  local ui = C_TradeSkillUI
  if not ui or type(ui.GetRecipeSchematic) ~= "function" then
    return nil
  end
  local ok, first, second = pcall(ui.GetRecipeSchematic, recipeID, false)
  if not ok then
    return nil
  end
  local bag = reagentBag()
  for _, schematic in ipairs({ first, second }) do
    if type(schematic) == "table" then
      addReagentEntries(bag, schematic.reagentSlotSchematics)
      addReagentEntries(bag, schematic.reagents)
    end
  end
  return reagentString(bag)
end

local function recipeInfoReagents(recipeID)
  local ui = C_TradeSkillUI
  if not ui or type(ui.GetRecipeInfo) ~= "function" then
    return nil
  end
  local ok, info = pcall(ui.GetRecipeInfo, recipeID)
  if not ok or type(info) ~= "table" then
    return nil
  end
  local bag = reagentBag()
  addReagentEntries(bag, info.reagents or info.reagentsRequired)
  return reagentString(bag)
end

local function legacyReagents(index, numFn, linkFn, infoFn)
  if type(numFn) ~= "function" or type(linkFn) ~= "function" then
    return nil
  end
  local okCount, count = pcall(numFn, index)
  count = okCount and tonumber(count) or 0
  if count <= 0 then
    return nil
  end
  local bag = reagentBag()
  for r = 1, math.min(count, MAX_REAGENTS) do
    local okLink, link = pcall(linkFn, index, r)
    local itemID = okLink and itemIDFromLink(link) or nil
    if itemID then
      local quantity = 1
      if type(infoFn) == "function" then
        local okInfo, _, _, required = pcall(infoFn, index, r)
        if okInfo and tonumber(required) and tonumber(required) > 0 then
          quantity = tonumber(required)
        end
      end
      addReagent(bag, itemID, quantity)
    end
  end
  return reagentString(bag)
end

local function processRecipeBatch(list, startIndex, profName, fallbackMap)
  local last = math.min(#list, startIndex + MAX_RECIPE_BATCH - 1)
  for i = startIndex, last do
    local recipeID = list[i]
    local itemID, recipeName = resolveRecipe(recipeID, fallbackMap)
    if itemID then
      local reagents = schematicReagents(recipeID) or recipeInfoReagents(recipeID)
      observe(itemID, "craft", profName, "", recipeName or "", nil, recipeID, reagents)
    end
  end
  if last < #list then
    safeAfter(0.05, function()
      local ok, err = pcall(processRecipeBatch, list, last + 1, profName, fallbackMap)
      if not ok then
        report("sources-craft-batch", err)
      end
    end)
  end
end

local function scanCraft()
  local profName = professionName()

  -- Legacy profession window.
  if type(GetNumTradeSkills) == "function" then
    local ok, count = pcall(GetNumTradeSkills)
    count = ok and tonumber(count) or 0
    if count > MAX_CRAFT_LEGACY then
      count = MAX_CRAFT_LEGACY
    end
    for i = 1, count do
      local okInfo, skillName, skillType = pcall(GetTradeSkillInfo, i)
      if okInfo and skillType ~= "header" and skillType ~= "subheader"
        and type(skillName) == "string" and skillName ~= "" then
        if type(GetTradeSkillItemLink) == "function" then
          local okLink, link = pcall(GetTradeSkillItemLink, i)
          if okLink and type(link) == "string" and link ~= "" then
            observe(link, "craft", profName, "", skillName, nil, nil,
              legacyReagents(i, GetTradeSkillNumReagents, GetTradeSkillReagentItemLink, GetTradeSkillReagentInfo))
          end
        end
      end
    end
  end

  if type(GetNumCrafts) == "function" and type(GetCraftItemLink) == "function" then
    local ok, count = pcall(GetNumCrafts)
    count = ok and tonumber(count) or 0
    if count > MAX_CRAFT_LEGACY then
      count = MAX_CRAFT_LEGACY
    end
    for i = 1, count do
      local okLink, link = pcall(GetCraftItemLink, i)
      if okLink and type(link) == "string" and link ~= "" then
        local recipeName = ""
        if type(GetCraftInfo) == "function" then
          local okInfo, name = pcall(GetCraftInfo, i)
          if okInfo and type(name) == "string" then
            recipeName = name
          end
        end
        observe(link, "craft", profName, "", recipeName, nil, nil,
          legacyReagents(i, GetCraftNumReagents, GetCraftReagentItemLink, GetCraftReagentInfo))
      end
    end
  end

  -- Modern recipe list.
  if C_TradeSkillUI and type(C_TradeSkillUI.GetAllRecipeIDs) == "function" then
    local ok, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if ok and type(ids) == "table" then
      local list = {}
      for _, value in ipairs(ids) do
        local id = validID(value)
        if id then
          list[#list + 1] = id
        end
      end
      if #list > 0 then
        local fallbackMap = oneForAllRecipeMap(profName)
        processRecipeBatch(list, 1, profName, fallbackMap)
      end
    end
  end
end

local function scanLoot()
  if type(GetNumLootItems) ~= "function" then
    return
  end
  local ok, count = pcall(GetNumLootItems)
  count = ok and tonumber(count) or 0
  if count <= 0 then
    return
  end
  if count > MAX_LOOT_ITEMS then
    count = MAX_LOOT_ITEMS
  end
  if type(GetLootSlotLink) ~= "function" then
    return
  end

  local zone = instanceName() or currentZone()
  local target = unitName("target")
  local source = target or instanceName() or zone
  local note = ""
  local inside = false
  if type(IsInInstance) == "function" then
    local ok, value = pcall(IsInInstance)
    inside = ok and value and true or false
  end
  local sourceID
  if type(GetInstanceInfo) == "function" then
    local ok, name, instanceType, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
    if ok and type(name) == "string" and name ~= "" then
      if instanceType == "party" or instanceType == "raid"
        or (inside and (instanceType == nil or instanceType == "")) then
        zone = clean(name, 120) or zone
        note = "dungeon"
        sourceID = positiveID(instanceID)
      end
    end
  end
  if not source or source == "" then
    source = "Loot"
  end
  if not sourceID then
    sourceID = unitNPCID("target") or currentInstanceID()
  end

  for i = 1, count do
    local okLink, link = pcall(GetLootSlotLink, i)
    if okLink and type(link) == "string" and link ~= "" then
      observe(link, "loot", source, zone, note, nil, sourceID)
    end
  end
end

local function retryPending(itemID, success)
  if not itemID then
    return
  end
  local id = resolveItemID(itemID)
  if not id then
    return
  end
  if not pendingMeta[id] then
    return
  end
  local hadMeta = existingMeta(id) ~= nil
  local requested = pendingMeta[id]
  requestedMeta[id] = nil
  local hasMeta = ensureMeta(id, requested)
  if hasMeta and not hadMeta then
    markDirty()
  end
  if hasMeta and TRADEPOST_ITEM_DETAILS[id] == nil then
    if not pendingMeta[id] or pendingMeta[id] == id then
      pendingMeta[id] = nil
      queueMetaDetail(id)
    end
  end
end

local function scheduleQuestData(questID, success)
  questDataQueue[#questDataQueue + 1] = { questID = questID, success = success }
  debounce("questdata", 0.05, processQuestDataQueue)
end

local function dispatch(event, ...)
  if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
    debounce("merchant", 0.1, scanMerchant)
  elseif event == "QUEST_DETAIL" or event == "QUEST_COMPLETE"
    or event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN"
    or event == "GOSSIP_SHOW" or event == "QUEST_GREETING"
    or event == "QUEST_LOG_UPDATE" or event == "QUEST_DATA_LOAD_RESULT"
    or event == "PLAYER_ENTERING_WORLD" then
    debounce("quest", 0.1, scanQuestFrame)
    if event == "QUEST_LOG_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
      debounce("questlog", 0.1, scanQuestLog)
    end
    if event == "QUEST_DATA_LOAD_RESULT" then
      local questID, success = ...
      scheduleQuestData(questID, success)
    end
  elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE"
    or event == "TRADE_SKILL_LIST_UPDATE" or event == "CRAFT_SHOW"
    or event == "CRAFT_UPDATE" or event == "NEW_RECIPE_LEARNED"
    or event == "LEARNED_SPELL_IN_TAB" then
    debounce("craft", 0.15, scanCraft)
  elseif event == "LOOT_OPENED" or event == "LOOT_READY" then
    debounce("loot", 0.1, scanLoot)
  elseif event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
    local itemID, success = ...
    retryPending(itemID, success)
  end
end

local frame = CreateFrame("Frame")
local events = {
  "MERCHANT_SHOW", "MERCHANT_UPDATE",
  "QUEST_DETAIL", "QUEST_COMPLETE", "QUEST_ACCEPTED", "QUEST_TURNED_IN",
  "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_LOG_UPDATE",
  "QUEST_DATA_LOAD_RESULT", "PLAYER_ENTERING_WORLD",
  "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE",
  "CRAFT_SHOW", "CRAFT_UPDATE", "NEW_RECIPE_LEARNED",
  "LEARNED_SPELL_IN_TAB",
  "LOOT_OPENED", "LOOT_READY",
  "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED",
}
for _, event in ipairs(events) do
  pcall(function()
    frame:RegisterEvent(event)
  end)
end
frame:SetScript("OnEvent", function(_, event, ...)
  local ok, err = pcall(dispatch, event, ...)
  if not ok then
    report("sources-" .. tostring(event), err)
  end
end)

-- Test hook for the Lua harness; not used by gameplay code.
TP._sources = {
  observe = observe,
  flush = flush,
  scheduleFlush = scheduleFlush,
  dispatch = dispatch,
  scanMerchant = scanMerchant,
  scanQuestFrame = scanQuestFrame,
  scanQuestLog = scanQuestLog,
  scanQuestData = scanQuestData,
  scanCraft = scanCraft,
  scanLoot = scanLoot,
  retryPending = retryPending,
  resolveRecipe = resolveRecipe,
  queueMetaDetail = queueMetaDetail,
  processMetaBatch = processMetaBatch,
  pendingMeta = pendingMeta,
  metaQueue = metaQueue,
  frame = frame,
}
