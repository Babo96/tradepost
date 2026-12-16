-- Fuzzy full-text search for Blizzard's normal Auction House Buy browse.
--
-- When the "Fuzzy" checkbox next to the normal search box is enabled, a
-- non-empty search fetches the whole current category/filter selection (the
-- outgoing search string is rewritten to "") and filters the browse results
-- locally using the item name plus TRADEPOST_ITEM_DETAILS tooltip text.
-- Results are still fetched server-side per category/filter, so narrowing the
-- category keeps complete results; the client browse query result cap applies.
--
-- Everything is a per-frame wrapper on the AuctionHouseFrame instance; no
-- Blizzard, Auctionator or OneForAll files are modified, and without the
-- config option + a non-empty query all calls pass through untouched.

local ADDON, TP = ...
local L = TP.L

local MAX_FETCH = 20
local FETCH_DELAY = 0.05
local TOOLTIP_KEY =
  "Normal Auction House search: matches item names and full item tooltip text. Loads all items in the selected category and filters them locally; narrow the category for complete results."

local state = {
  ah = nil,
  checkbox = nil,
  active = false,
  query = nil,
  queryLower = nil,
  numeric = nil,
  terms = nil,
  filtered = {},
  fetchCount = 0,
  fetchPending = false,
  maxFetch = MAX_FETCH,
  textCache = {},
  generation = 0,
  skipInternal = false,
  hookedFrames = {},
  providerList = nil,
  providerFrame = nil,
  origProvider = nil,
  wrappedAH = nil,
  origSendBrowseQuery = nil,
  origSendBrowseQueryInternal = nil,
}
TP.AHFuzzy = state

local unpack = unpack or table.unpack

local function pack(...)
  return { n = select("#", ...), ... }
end

local function trim(value)
  if type(value) ~= "string" then
    return ""
  end
  return value:match("^%s*(.-)%s*$") or ""
end

local function getAuctionHouseFrame()
  local ah = rawget(_G, "AuctionHouseFrame")
  if type(ah) ~= "table" then
    return nil
  end
  return ah
end

local function configEnabled()
  local config = TP.config
  return type(config) == "table" and config.ahFuzzy == true
end

local function frameInterceptable(ah)
  if not ah or state.ah ~= ah then
    return false
  end
  if not ah.SearchBar then
    return false
  end
  if type(ah.IsShown) == "function" then
    local ok, shown = pcall(ah.IsShown, ah)
    if ok and not shown then
      return false
    end
  end
  return true
end

local function hasFullBrowseResults()
  local api = rawget(_G, "C_AuctionHouse")
  if type(api) ~= "table" or type(api.HasFullBrowseResults) ~= "function" then
    return true
  end
  local ok, full = pcall(api.HasFullBrowseResults)
  if not ok then
    return true
  end
  return full and true or false
end

local function refreshItemList(bf, reset)
  local list = bf and bf.ItemList
  if not list then
    return
  end
  if reset and type(list.Reset) == "function" then
    local ok = pcall(list.Reset, list)
    if ok then
      return
    end
  end
  if type(list.DirtyScrollFrame) == "function" then
    pcall(list.DirtyScrollFrame, list)
  end
end

-- Tooltip text helpers (same shapes as the browser fuzzy search).

local function appendLineText(parts, count, line)
  if type(line) == "string" then
    if line ~= "" then
      count = count + 1
      parts[count] = line
    end
  elseif type(line) == "table" then
    local left = line.left
    if type(left) == "string" and left ~= "" then
      count = count + 1
      parts[count] = left
    end
    local right = line.right
    if type(right) == "string" and right ~= "" then
      count = count + 1
      parts[count] = right
    end
  end
  return count
end

local function buildSearchText(name, detail)
  local parts = {}
  local count = 0
  if type(name) == "string" and name ~= "" then
    count = count + 1
    parts[count] = name
  end
  if type(detail) == "table" then
    local nested = type(detail.details) == "table" and detail.details or nil
    local lines = (nested and type(nested.lines) == "table" and nested.lines)
      or (type(detail.lines) == "table" and detail.lines)
    if lines then
      for index = 1, #lines do
        count = appendLineText(parts, count, lines[index])
      end
    end
    local description = nested and nested.description or detail.description
    if type(description) == "string" and description ~= "" then
      count = count + 1
      parts[count] = description
    end
  end
  if count == 0 then
    return ""
  end
  return table.concat(parts, "\n"):lower()
end

local function resolveItemName(itemID, rawMeta, result, cached)
  if cached and cached.rawMeta == rawMeta and cached.name ~= nil
    and (rawMeta ~= nil or cached.name ~= "") then
    return cached.name
  end
  local name
  if rawMeta ~= nil then
    local meta = rawMeta
    if type(meta) ~= "table" then
      local decode = TP.DecodeItem
      if type(decode) == "function" then
        local ok, decoded = pcall(decode, rawMeta)
        if ok then
          meta = decoded
        else
          meta = nil
        end
      else
        meta = nil
      end
    end
    if type(meta) == "table" and type(meta.n) == "string" and meta.n ~= "" then
      name = meta.n
    end
  end
  if not name or name == "" then
    local api = rawget(_G, "C_Item")
    if type(api) == "table" and type(api.GetItemInfo) == "function" then
      local ok, clientName = pcall(api.GetItemInfo, itemID)
      if ok and type(clientName) == "string" and clientName ~= "" then
        name = clientName
      end
    end
  end
  if not name or name == "" then
    if type(result) == "table" and type(result.name) == "string"
      and result.name ~= "" then
      name = result.name
    end
  end
  return name or ""
end

local function itemSearchText(itemID, result, textCache)
  local details = rawget(_G, "TRADEPOST_ITEM_DETAILS")
  local detail = type(details) == "table" and details[itemID] or nil
  local rawMeta = rawget(_G, "TRADEPOST_ITEMS")
  rawMeta = type(rawMeta) == "table" and rawMeta[itemID] or nil
  local cached = textCache[itemID]
  local name = resolveItemName(itemID, rawMeta, result, cached)
  if cached and cached.detail == detail and cached.name == name then
    if cached.rawMeta ~= rawMeta then
      cached.rawMeta = rawMeta
    end
    return cached.text
  end
  local text = buildSearchText(name, detail)
  textCache[itemID] = {
    detail = detail,
    name = name,
    rawMeta = rawMeta,
    text = text,
  }
  return text
end

local function resultItemID(result)
  if type(result) ~= "table" then
    return nil
  end
  local itemKey = result.itemKey
  local itemID = type(itemKey) == "table" and itemKey.itemID or result.itemID
  itemID = tonumber(itemID) or itemID
  return itemID
end

local function recomputeFiltered(bf)
  local results = bf and bf.browseResults
  local out = {}
  local terms = state.terms
  local termCount = type(terms) == "table" and #terms or 0
  if type(results) == "table" and termCount > 0 then
    local textCache = state.textCache
    if type(textCache) ~= "table" then
      textCache = {}
      state.textCache = textCache
    end
    local numeric = state.numeric
    local query = state.query
    local queryLower = state.queryLower or (type(query) == "string" and query:lower() or "")
    local function matches(result)
      local itemID = resultItemID(result)
      if itemID == nil then
        return false
      end
      if numeric ~= nil then
        local idString = tostring(itemID)
        if itemID == numeric or idString == query or idString == queryLower then
          return true
        end
        local key = type(result) == "table" and result.key or nil
        if type(key) == "string" and (key == query or key == queryLower) then
          return true
        end
      end
      local text = itemSearchText(itemID, result, textCache)
      for index = 1, termCount do
        if not text:find(terms[index], 1, true) then
          return false
        end
      end
      return true
    end
    for index = 1, #results do
      local result = results[index]
      if result ~= nil and matches(result) then
        out[#out + 1] = result
      end
    end
  end
  state.filtered = out
end

local function scheduleMoreResults()
  if not state.active then
    return
  end
  if state.fetchPending then
    return
  end
  local maxFetch = state.maxFetch or MAX_FETCH
  if (state.fetchCount or 0) >= maxFetch then
    return
  end
  if hasFullBrowseResults() then
    return
  end
  local api = rawget(_G, "C_AuctionHouse")
  if type(api) ~= "table" or type(api.RequestMoreBrowseResults) ~= "function" then
    return
  end
  local timer = rawget(_G, "C_Timer")
  if type(timer) ~= "table" or type(timer.After) ~= "function" then
    return
  end
  local gen = state.generation
  state.fetchPending = true
  local ok = pcall(timer.After, FETCH_DELAY, function()
    if state.generation ~= gen or not state.active then
      return
    end
    state.fetchPending = false
    if (state.fetchCount or 0) >= (state.maxFetch or MAX_FETCH) then
      return
    end
    if hasFullBrowseResults() then
      return
    end
    state.fetchCount = (state.fetchCount or 0) + 1
    local reqApi = rawget(_G, "C_AuctionHouse")
    if type(reqApi) == "table"
      and type(reqApi.RequestMoreBrowseResults) == "function" then
      pcall(reqApi.RequestMoreBrowseResults)
    end
  end)
  if not ok then
    state.fetchPending = false
  end
end

local function installProvider(ah)
  local bf = ah and ah.BrowseResultsFrame
  local list = bf and bf.ItemList
  if not list then
    return false
  end
  if state.providerList == list and list.getEntry == state.wrappedGetEntry then
    return true
  end
  local origEntry = list.getEntry
  local origNum = list.getNumEntries
  local origSearch = list.searchStartedFunc
  local origFull = list.hasFullResultsFunc
  state.origProvider = {
    getEntry = origEntry,
    getNumEntries = origNum,
    searchStarted = origSearch,
    hasFull = origFull,
  }
  local function wrappedSearchStarted()
    local fn = state.origProvider and state.origProvider.searchStarted
    if type(fn) == "function" then
      return fn()
    end
    return bf.searchStarted
  end
  local function wrappedHasFull()
    local fn = state.origProvider and state.origProvider.hasFull
    if type(fn) == "function" then
      return fn()
    end
    return hasFullBrowseResults()
  end
  local function wrappedGetEntry(index)
    if state.active then
      return state.filtered[index]
    end
    local fn = state.origProvider and state.origProvider.getEntry
    if type(fn) == "function" then
      return fn(index)
    end
    local results = bf.browseResults
    return results and results[index]
  end
  local function wrappedGetNumEntries()
    if state.active then
      return #state.filtered
    end
    local fn = state.origProvider and state.origProvider.getNumEntries
    if type(fn) == "function" then
      return fn()
    end
    local results = bf.browseResults
    return results and #results or 0
  end
  state.providerList = list
  state.providerFrame = bf
  state.wrappedGetEntry = wrappedGetEntry
  state.wrappedGetNumEntries = wrappedGetNumEntries
  if type(list.SetDataProvider) == "function" then
    local ok = pcall(list.SetDataProvider, list, wrappedSearchStarted,
      wrappedGetEntry, wrappedGetNumEntries, wrappedHasFull)
    if not ok then
      list.searchStartedFunc = wrappedSearchStarted
      list.getEntry = wrappedGetEntry
      list.getNumEntries = wrappedGetNumEntries
      list.hasFullResultsFunc = wrappedHasFull
      if list.tableBuilder and type(list.tableBuilder.SetDataProvider) == "function" then
        pcall(list.tableBuilder.SetDataProvider, list.tableBuilder, wrappedGetEntry)
      end
    end
  else
    list.searchStartedFunc = wrappedSearchStarted
    list.getEntry = wrappedGetEntry
    list.getNumEntries = wrappedGetNumEntries
    list.hasFullResultsFunc = wrappedHasFull
    if list.tableBuilder and type(list.tableBuilder.SetDataProvider) == "function" then
      pcall(list.tableBuilder.SetDataProvider, list.tableBuilder, wrappedGetEntry)
    end
  end
  return true
end

local function onUpdateBrowseResults(bf)
  if not state.active then
    return
  end
  if not state.ah or state.ah.BrowseResultsFrame ~= bf then
    return
  end
  if state.providerList ~= bf.ItemList then
    installProvider(state.ah)
  end
  recomputeFiltered(bf)
  refreshItemList(bf, false)
  scheduleMoreResults()
end

local function onBrowseSearchStarted(bf)
  if not state.active then
    return
  end
  if not state.ah or state.ah.BrowseResultsFrame ~= bf then
    return
  end
  if state.providerList ~= bf.ItemList then
    installProvider(state.ah)
  end
  state.filtered = {}
  refreshItemList(bf, false)
end

local function installPostHook(target, key, callback)
  if type(target) ~= "table" then
    return false
  end
  local function safeCallback(...)
    local ok, err = pcall(callback, ...)
    if not ok and type(TP.Debug) == "function" then
      pcall(TP.Debug, TP, "AH fuzzy hook error: " .. tostring(err))
    end
  end
  if type(hooksecurefunc) == "function" then
    local ok = pcall(hooksecurefunc, target, key, safeCallback)
    if ok then
      return true
    end
  end
  local orig = target[key]
  if type(orig) ~= "function" then
    return false
  end
  target[key] = function(...)
    local packed = pack(pcall(orig, ...))
    if not packed[1] then
      error(packed[2], 0)
    end
    safeCallback(...)
    return unpack(packed, 2, packed.n)
  end
  return true
end

local function installHooks(ah)
  local bf = ah and ah.BrowseResultsFrame
  if type(bf) ~= "table" then
    return
  end
  local record = state.hookedFrames[bf]
  if not record then
    record = {}
    state.hookedFrames[bf] = record
  end
  if not record.update then
    if installPostHook(bf, "UpdateBrowseResults", onUpdateBrowseResults) then
      record.update = true
    end
  end
  if not record.started then
    if installPostHook(bf, "OnBrowseSearchStarted", onBrowseSearchStarted) then
      record.started = true
    end
  end
end

local function beginFuzzy(ah, query)
  state.generation = (state.generation or 0) + 1
  state.active = true
  state.query = query
  state.queryLower = query:lower()
  state.numeric = tonumber(query)
  local terms = {}
  for term in query:lower():gmatch("%S+") do
    terms[#terms + 1] = term
  end
  state.terms = terms
  state.filtered = {}
  state.fetchCount = 0
  state.fetchPending = false
  if ah then
    local ok, installed = pcall(installProvider, ah)
    if ok and installed then
      refreshItemList(ah.BrowseResultsFrame, false)
    end
  end
end

local function clearFuzzy(ah, refresh)
  state.generation = (state.generation or 0) + 1
  local wasActive = state.active
  state.active = false
  state.query = nil
  state.queryLower = nil
  state.numeric = nil
  state.terms = nil
  state.filtered = {}
  state.fetchCount = 0
  state.fetchPending = false
  if refresh and ah and ah.BrowseResultsFrame then
    refreshItemList(ah.BrowseResultsFrame, true)
  end
  return wasActive
end

local function installWrappers(ah)
  if type(ah.SendBrowseQuery) ~= "function"
    or type(ah.SendBrowseQueryInternal) ~= "function" then
    return false
  end
  if state.wrappedAH == ah then
    return true
  end
  local origSend = ah.SendBrowseQuery
  local origInternal = ah.SendBrowseQueryInternal
  state.origSendBrowseQuery = origSend
  state.origSendBrowseQueryInternal = origInternal
  state.wrappedAH = ah

  ah.SendBrowseQuery = function(self, searchString, minLevel, maxLevel, filtersArray)
    if self ~= ah then
      return origSend(self, searchString, minLevel, maxLevel, filtersArray)
    end
    local outSearch = searchString
    local enabled = configEnabled()
    if enabled and frameInterceptable(ah) then
      local query = trim(searchString)
      if query ~= "" then
        beginFuzzy(ah, query)
        outSearch = ""
      elseif state.active then
        clearFuzzy(ah, true)
      end
    elseif state.active and not enabled then
      clearFuzzy(ah, true)
    end
    local previousSkip = state.skipInternal
    state.skipInternal = true
    local packed = pack(pcall(origSend, self, outSearch, minLevel, maxLevel, filtersArray))
    state.skipInternal = previousSkip
    if not packed[1] then
      error(packed[2], 0)
    end
    return unpack(packed, 2, packed.n)
  end

  ah.SendBrowseQueryInternal = function(self, browseSearchContext, searchString, minLevel, maxLevel, filtersArray)
    if self ~= ah or state.skipInternal then
      return origInternal(self, browseSearchContext, searchString, minLevel, maxLevel, filtersArray)
    end
    local outSearch = searchString
    if configEnabled() and frameInterceptable(ah) then
      local query = trim(searchString)
      if query ~= "" then
        beginFuzzy(ah, query)
        outSearch = ""
      end
      -- Empty direct internal queries are sort/category refreshes of the saved
      -- (already rewritten) active search; keep active fuzzy state and terms.
    elseif state.active and not configEnabled() then
      clearFuzzy(ah, true)
    end
    return origInternal(self, browseSearchContext, outSearch, minLevel, maxLevel, filtersArray)
  end
  return true
end

local function applyConfigCheckbox(button, checked)
  if type(button.SetChecked) == "function" then
    pcall(button.SetChecked, button, checked)
  end
  if type(button.Refresh) == "function" then
    pcall(button.Refresh, button)
  end
end

local function showTooltip(button)
  local tooltip = rawget(_G, "GameTooltip")
  if type(tooltip) ~= "table" then
    return
  end
  if type(tooltip.SetOwner) == "function" then
    pcall(tooltip.SetOwner, tooltip, button, "ANCHOR_RIGHT")
  end
  if type(tooltip.ClearLines) == "function" then
    pcall(tooltip.ClearLines, tooltip)
  end
  if type(tooltip.AddLine) == "function" then
    pcall(tooltip.AddLine, tooltip, L["Fuzzy search"], 1, 1, 1)
    pcall(tooltip.AddLine, tooltip, L[TOOLTIP_KEY], 0.8, 0.8, 0.8, true)
  end
  if type(tooltip.Show) == "function" then
    pcall(tooltip.Show, tooltip)
  end
end

local function hideTooltip()
  local tooltip = rawget(_G, "GameTooltip")
  if type(tooltip) == "table" and type(tooltip.Hide) == "function" then
    pcall(tooltip.Hide, tooltip)
  end
end

local function getSearchBoxText(ah)
  local searchBar = ah and ah.SearchBar
  local box = searchBar and searchBar.SearchBox
  if box then
    if type(box.GetSearchString) == "function" then
      local ok, text = pcall(box.GetSearchString, box)
      if ok and type(text) == "string" then
        return text
      end
    end
    if type(box.GetText) == "function" then
      local ok, text = pcall(box.GetText, box)
      if ok and type(text) == "string" then
        return text
      end
    end
  end
  return ""
end

local function setConfigChecked(checked)
  local ok = false
  if type(TP.SetConfig) == "function" then
    ok = pcall(TP.SetConfig, TP, "ahFuzzy", checked)
  end
  if not ok and type(TP.config) == "table" then
    TP.config.ahFuzzy = checked
  end
end

local function onCheckboxClick(button)
  local checked = false
  if type(button.GetChecked) == "function" then
    local ok, value = pcall(button.GetChecked, button)
    if ok then
      checked = value and true or false
    end
  end
  setConfigChecked(checked)
  local ah = state.ah
  if not ah then
    return
  end
  local wasActive = state.active
  if not checked then
    clearFuzzy(ah, true)
  end
  local text = getSearchBoxText(ah)
  local hasText = trim(text) ~= ""
  if (hasText or wasActive) and ah.SearchBar
    and type(ah.SearchBar.StartSearch) == "function" then
    pcall(ah.SearchBar.StartSearch, ah.SearchBar)
  end
end

local function ensureCheckbox(ah)
  local searchBar = ah and ah.SearchBar
  if not searchBar then
    return nil
  end
  local button = searchBar.TradePostAHFuzzyCheck
  if not button and type(_G) == "table" then
    button = rawget(_G, "TradePostAHFuzzyCheck")
  end
  if not (button and type(button.GetChecked) == "function") then
    button = nil
  end
  local isNew = false
  if not button then
    if type(CreateFrame) ~= "function" then
      return nil
    end
    local ok, created = pcall(CreateFrame, "CheckButton", "TradePostAHFuzzyCheck",
      searchBar, "InterfaceOptionsCheckButtonTemplate")
    if not ok or not created then
      ok, created = pcall(CreateFrame, "CheckButton", "TradePostAHFuzzyCheck", searchBar)
    end
    if not ok or not created then
      return nil
    end
    button = created
    isNew = true
  end

  if type(button.ClearAllPoints) == "function" then
    pcall(button.ClearAllPoints, button)
  end
  if type(button.SetPoint) == "function" then
    local anchor = searchBar.SearchBox or searchBar
    local relativePoint = searchBar.SearchBox and "RIGHT" or "LEFT"
    pcall(button.SetPoint, button, "LEFT", anchor, relativePoint, 8, 0)
  end
  if isNew and type(button.SetSize) == "function" then
    pcall(button.SetSize, button, 20, 20)
  end
  if isNew and type(button.SetScale) == "function" then
    pcall(button.SetScale, button, 0.9)
  end

  local label = button.Text
  if not label or type(label.SetText) ~= "function" then
    if type(button.CreateFontString) == "function" then
      local ok, fs = pcall(button.CreateFontString, button, nil, "OVERLAY", "GameFontNormalSmall")
      if ok and fs then
        label = fs
        button.Text = fs
        if type(fs.SetPoint) == "function" then
          pcall(fs.SetPoint, fs, "LEFT", button, "RIGHT", 4, 0)
        end
      end
    end
  end
  if label and type(label.SetText) == "function" then
    pcall(label.SetText, label, L["Fuzzy"])
  end

  local function setScript(event, fn)
    if type(button.SetScript) == "function" then
      pcall(button.SetScript, button, event, fn)
    end
  end
  setScript("OnClick", function(clickedButton)
    pcall(onCheckboxClick, clickedButton or button)
  end)
  setScript("OnEnter", function(enterButton)
    pcall(showTooltip, enterButton or button)
  end)
  setScript("OnLeave", function()
    pcall(hideTooltip)
  end)

  searchBar.TradePostAHFuzzyCheck = button
  state.checkbox = button
  applyConfigCheckbox(button, configEnabled())
  return button
end

local function ensureAH()
  local ah = getAuctionHouseFrame()
  if not ah then
    return nil
  end
  if state.ah ~= ah then
    if state.ah then
      clearFuzzy(state.ah, false)
    end
    state.ah = ah
    state.checkbox = nil
    state.providerList = nil
    state.providerFrame = nil
    state.origProvider = nil
    state.wrappedAH = nil
    state.origSendBrowseQuery = nil
    state.origSendBrowseQueryInternal = nil
  end
  installWrappers(ah)
  if ah.SearchBar then
    ensureCheckbox(ah)
  end
  if ah.BrowseResultsFrame and ah.BrowseResultsFrame.ItemList then
    installProvider(ah)
    installHooks(ah)
  end
  return ah
end

local function onAuctionHouseShow()
  local ah = ensureAH()
  if ah and state.checkbox then
    applyConfigCheckbox(state.checkbox, configEnabled())
  end
end

local function onAuctionHouseClosed()
  local ah = state.ah
  clearFuzzy(ah, false)
  hideTooltip()
end

if type(CreateFrame) == "function" then
  local eventFrame = CreateFrame("Frame")
  if eventFrame then
    if type(eventFrame.RegisterEvent) == "function" then
      pcall(eventFrame.RegisterEvent, eventFrame, "AUCTION_HOUSE_SHOW")
      pcall(eventFrame.RegisterEvent, eventFrame, "AUCTION_HOUSE_CLOSED")
    end
    if type(eventFrame.SetScript) == "function" then
      eventFrame:SetScript("OnEvent", function(_, event)
        if event == "AUCTION_HOUSE_SHOW" then
          pcall(onAuctionHouseShow)
        elseif event == "AUCTION_HOUSE_CLOSED" then
          pcall(onAuctionHouseClosed)
        end
      end)
    end
  end
end

pcall(ensureAH)
