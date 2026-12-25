local ADDON, TP = ...
local L = TP.L

TRADEPOST_ITEMS = TRADEPOST_ITEMS or {}

local ROW_HEIGHT = 26
local VISIBLE_ROWS = 16
local BROWSER_WIDTH = 640
local BROWSER_HEIGHT = 640
local LIST_WIDTH = 528
local DEFAULT_ICON = 134400 -- inv_misc_questionmark

-- Auction House tab full-panel design defaults (standard AH content panel).
local AH_TAB_DEFAULT_WIDTH = 792
local AH_TAB_DEFAULT_HEIGHT = 510
local AH_TAB_MARGIN = 12
local AH_TAB_LIST_TOP = 110
local AH_TAB_LIST_BOTTOM = 62
local AH_TAB_FOOTER_RULE = 28
local AH_TAB_WARNING_BOTTOM = 30
local AH_TAB_STATUS_BOTTOM = 6

local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8X8"

-- Category / subclass dropdown menu metrics.
local MENU_ROW_HEIGHT = 20
local NORMAL_MENU_ROW_HEIGHT = 24
local MENU_PAD = 1
local CLASS_MENU_WIDTH = 180
local NORMAL_CLASS_MENU_WIDTH = 190
local QUALITY_MENU_WIDTH = 180
local NORMAL_QUALITY_MENU_WIDTH = 190
local SUBCLASS_MENU_WIDTH = 190
local NORMAL_SUBCLASS_MENU_WIDTH = 230
local MENU_TRANSPARENT = { 0, 0, 0, 0 }
local SUBMENU_HIDE_DELAY = 0.5

-- Browser typography modes. "normal" matches the text size of the normal
-- Auction House window for the standalone browser and the TradePost Auction
-- House tab. "compact" keeps the original compact OneForAll plugin page look.
local TYPOGRAPHY = {
  normal = {
    title = "GameFontNormalLarge",
    close = "GameFontNormalLarge",
    button = "GameFontNormalLarge",
    edit = "GameFontNormalLarge",
    placeholder = "GameFontHighlightLarge",
    checkbox = "GameFontHighlightLarge",
    menu = "GameFontHighlightLarge",
    filterLabel = "GameFontHighlightLarge",
    header = "GameFontHighlightLarge",
    rowName = "GameFontHighlightLarge",
    rowPrice = "GameFontHighlightLarge",
    rowMeta = "GameFontHighlightLarge",
    rowStar = "GameFontHighlightLarge",
    status = "GameFontHighlightLarge",
    warning = "GameFontHighlightLarge",
    warningClose = "GameFontHighlightLarge",
  },
  compact = {
    title = "GameFontNormalLarge",
    close = "GameFontNormalLarge",
    button = "GameFontNormal",
    edit = "GameFontNormal",
    placeholder = "GameFontDisableSmall",
    checkbox = "GameFontNormalSmall",
    menu = "GameFontNormalSmall",
    filterLabel = "GameFontNormalSmall",
    header = "GameFontNormalSmall",
    rowName = "GameFontHighlight",
    rowPrice = "GameFontHighlight",
    rowMeta = "GameFontHighlightSmall",
    rowStar = "GameFontHighlight",
    status = "GameFontDisableSmall",
    warning = "GameFontNormalSmall",
    warningClose = "GameFontNormalSmall",
  },
}

local function normalizeBrowserMode(mode)
  if mode == "compact" or mode == "ahtab" then
    return mode
  end
  return "normal"
end

local function panelDimensions(panel)
  local width = panel and panel.GetWidth and panel:GetWidth() or 0
  local height = panel and panel.GetHeight and panel:GetHeight() or 0
  if type(width) ~= "number" or width <= 0 then
    width = 0
  end
  if type(height) ~= "number" or height <= 0 then
    height = 0
  end
  return width, height
end

local function setSingleLine(fontString, singleLine)
  if not fontString or not fontString.SetWordWrap then
    return
  end
  fontString:SetWordWrap(not singleLine)
end

local BROWSER_BACKDROP = {
  bgFile = WHITE_TEXTURE,
  edgeFile = WHITE_TEXTURE,
  tile = true,
  tileSize = 8,
  edgeSize = 1,
  insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

-- Warm dark + muted gold palette matching OneForAll's "Gold Modern" look.
local STYLE = {
  windowBg = { 0.055, 0.047, 0.040, 0.98 },
  cardBg = { 0.045, 0.040, 0.035, 0.55 },
  sunkenBg = { 0.045, 0.040, 0.035, 0.98 },
  gold = { 0.72, 0.50, 0.16, 0.85 },
  goldDim = { 0.45, 0.36, 0.20, 0.55 },
  goldBright = { 0.95, 0.82, 0.50, 1 },
  goldAccent = { 0.95, 0.75, 0.30, 1 },
  goldHot = { 1.00, 0.93, 0.66, 1 },
  goldText = { 0.95, 0.78, 0.34, 1 },
  headerGold = { 0.78, 0.60, 0.30, 1 },
  hover = { 0.78, 0.55, 0.18, 0.18 },
  rowHover = { 0.78, 0.55, 0.18, 0.12 },
  selected = { 0.22, 0.155, 0.055, 0.98 },
  cream = { 0.92, 0.84, 0.66, 1 },
  rowMeta = { 0.70, 0.65, 0.56, 1 },
  placeholder = { 0.62, 0.55, 0.45, 0.85 },
  buttonBg = { 0.075, 0.065, 0.050, 0.98 },
  buttonPressed = { 0.11, 0.085, 0.050, 1.0 },
  status = { 0.66, 0.59, 0.45, 1 },
  starOff = { 0.48, 0.42, 0.34, 1 },
  track = { 0.055, 0.047, 0.040, 1 },
  thumb = { 0.78, 0.58, 0.22, 1 },
  warningBg = { 0.16, 0.065, 0.050, 0.94 },
  warningBorder = { 0.72, 0.34, 0.22, 0.88 },
  warningAccent = { 0.95, 0.45, 0.32, 1 },
  warningText = { 0.96, 0.88, 0.72, 1 },
}

local function setColor(region, color)
  if region.SetColorTexture then
    region:SetColorTexture(color[1], color[2], color[3], color[4])
  else
    region:SetTextColor(color[1], color[2], color[3], color[4])
  end
end

-- Watchlist toggle glyph. Use the Auction House favorite atlas when the client
-- provides it; otherwise fall back to an ASCII "*" (the Unicode star glyph is
-- missing from some WoW Forever fonts and renders as a replacement box).
local function applyWatchIcon(star, watched)
  if not star then
    return
  end
  local icon = star.icon
  local atlas = watched and "auctionhouse-icon-favorite" or "auctionhouse-icon-favorite-off"
  local atlasOK = false
  if icon then
    if type(icon.SetAtlas) == "function" then
      local ok, result = pcall(icon.SetAtlas, icon, atlas)
      atlasOK = ok and result ~= false
    end
    if atlasOK then
      icon:Show()
      if watched then
        icon:SetVertexColor(STYLE.goldAccent[1], STYLE.goldAccent[2], STYLE.goldAccent[3])
      else
        icon:SetVertexColor(STYLE.starOff[1], STYLE.starOff[2], STYLE.starOff[3])
      end
    else
      icon:Hide()
    end
  end
  if star.text then
    if atlasOK then
      star.text:Hide()
    else
      star.text:SetText("*")
      if watched then
        star.text:SetTextColor(STYLE.goldAccent[1], STYLE.goldAccent[2], STYLE.goldAccent[3])
      else
        star.text:SetTextColor(STYLE.starOff[1], STYLE.starOff[2], STYLE.starOff[3])
      end
      star.text:Show()
    end
  end
end

local function applyStandaloneBackdrop(frame)
  frame:SetBackdrop(BROWSER_BACKDROP)
  if frame.SetBackdropColor then
    frame:SetBackdropColor(STYLE.windowBg[1], STYLE.windowBg[2], STYLE.windowBg[3], STYLE.windowBg[4])
  end
  if frame.SetBackdropBorderColor then
    frame:SetBackdropBorderColor(STYLE.gold[1], STYLE.gold[2], STYLE.gold[3], STYLE.gold[4])
  end
end

-- Flat dark button with a 1px gold border, gold label and subtle gold hover
-- highlight. Mirrors the button look of OneForAll's plugin pages.
local function createGoldButton(parent, width, height, text)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)

  local edge = button:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  setColor(edge, STYLE.gold)

  local fill = button:CreateTexture(nil, "BORDER")
  fill:SetPoint("TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMRIGHT", -1, 1)
  setColor(fill, STYLE.buttonBg)

  local highlight = button:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetPoint("TOPLEFT", 1, -1)
  highlight:SetPoint("BOTTOMRIGHT", -1, 1)
  setColor(highlight, STYLE.hover)
  button:SetHighlightTexture(highlight)

  local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("CENTER", 0, 0)
  label:SetTextColor(STYLE.goldBright[1], STYLE.goldBright[2], STYLE.goldBright[3])
  label:SetText(text or "")
  button._text = text or ""
  button.text = text or ""
  button.edge = edge
  button.fill = fill
  button.label = label
  if button.SetFontString then
    button:SetFontString(label)
  end

  local active = false
  local pressed = false
  local function paint()
    local fillColor = STYLE.buttonBg
    if pressed then
      fillColor = STYLE.buttonPressed
    elseif active then
      fillColor = STYLE.selected
    end
    setColor(fill, fillColor)
    setColor(edge, active and STYLE.goldAccent or STYLE.gold)
    setColor(label, active and STYLE.goldHot or STYLE.goldBright)
  end
  paint()

  button.SetText = function(self, value)
    value = value or ""
    self._text = value
    self.text = value
    label:SetText(value)
  end
  button.GetText = function(self)
    return self._text or ""
  end
  button.GetFontString = function()
    return label
  end
  function button:SetActiveStyle(isActive)
    active = isActive and true or false
    paint()
  end

  button:SetScript("OnMouseDown", function(self)
    if type(self.IsEnabled) ~= "function" or self:IsEnabled() then
      pressed = true
      paint()
    end
  end)
  button:SetScript("OnMouseUp", function()
    pressed = false
    paint()
  end)
  return button
end

-- Small built-in dropdown arrow on the right side of a gold button. The label
-- is nudged left so it never collides with the arrow.
local function addDropdownChevron(button)
  local label = button:GetFontString()
  if label then
    label:ClearAllPoints()
    label:SetPoint("CENTER", button, "CENTER", -8, 0)
  end
  local arrow = button:CreateTexture(nil, "OVERLAY")
  arrow:SetSize(8, 8)
  arrow:SetPoint("RIGHT", button, "RIGHT", -6, 0)
  arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
  arrow:SetVertexColor(
    STYLE.goldBright[1], STYLE.goldBright[2], STYLE.goldBright[3], STYLE.goldBright[4])
  button.arrow = arrow
  return arrow
end

-- Flat dark menu card with the same 1px gold border as the gold buttons.
local function createMenuCard(parent, width, level)
  local menu = CreateFrame("Frame", nil, parent)
  menu:SetSize(width, MENU_PAD * 2)
  menu:EnableMouse(true)
  if level then
    menu:SetFrameLevel(level)
  end

  local edge = menu:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  setColor(edge, STYLE.gold)

  local fill = menu:CreateTexture(nil, "BORDER")
  fill:SetPoint("TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMRIGHT", -1, 1)
  setColor(fill, STYLE.sunkenBg)

  menu.edge = edge
  menu.fill = fill
  menu.rows = {}
  menu.width = width
  menu.rowHeight = MENU_ROW_HEIGHT
  menu:Hide()
  return menu
end

local function createMenuRow(menu, index)
  local row = CreateFrame("Button", nil, menu)
  local rowHeight = menu.rowHeight or MENU_ROW_HEIGHT
  row:SetSize(menu.width - 2, rowHeight)
  row:SetPoint("TOPLEFT", menu, "TOPLEFT", 1, -(MENU_PAD + (index - 1) * rowHeight))
  row.index = index

  local fill = row:CreateTexture(nil, "BACKGROUND")
  fill:SetAllPoints()
  setColor(fill, MENU_TRANSPARENT)

  local menuFont = menu.fontObject or "GameFontNormalSmall"
  local text = row:CreateFontString(nil, "OVERLAY", menuFont)
  if text.SetFontObject then
    text:SetFontObject(menuFont)
  end
  text:SetPoint("LEFT", row, "LEFT", 8, 0)
  text:SetPoint("RIGHT", row, "RIGHT", -18, 0)
  text:SetJustifyH("LEFT")
  text:SetTextColor(STYLE.cream[1], STYLE.cream[2], STYLE.cream[3])

  local arrow = row:CreateFontString(nil, "OVERLAY", menuFont)
  if arrow.SetFontObject then
    arrow:SetFontObject(menuFont)
  end
  arrow:SetPoint("RIGHT", row, "RIGHT", -6, 0)
  arrow:SetText(">")
  arrow:SetTextColor(STYLE.gold[1], STYLE.gold[2], STYLE.gold[3])
  arrow:Hide()

  row.menu = menu
  row.fill = fill
  row.text = text
  row.arrow = arrow
  row.hovered = false
  row.selected = false
  row.disabled = false

  function row:Paint()
    if self.disabled then
      setColor(self.fill, MENU_TRANSPARENT)
      setColor(self.text, STYLE.rowMeta)
      return
    end
    local fillColor = MENU_TRANSPARENT
    if self.selected then
      fillColor = STYLE.selected
    elseif self.hovered then
      fillColor = STYLE.hover
    end
    setColor(self.fill, fillColor)
    if self.selected or self.hovered then
      setColor(self.text, STYLE.goldHot)
      setColor(self.arrow, STYLE.goldAccent)
    else
      setColor(self.text, STYLE.cream)
      setColor(self.arrow, STYLE.gold)
    end
  end
  function row:SetSelected(value)
    self.selected = value and true or false
    self:Paint()
  end
  function row:SetHovered(value)
    self.hovered = value and true or false
    self:Paint()
  end
  return row
end

-- Fill a menu with item descriptors:
-- { value = number, label = string, selected = bool, disabled = bool,
--   hasSubmenu = bool }.
local function configureMenuRows(menu, items, handlers)
  local count = #items
  local rowHeight = menu.rowHeight or MENU_ROW_HEIGHT
  for index = #menu.rows + 1, count do
    menu.rows[index] = createMenuRow(menu, index)
  end
  for index = 1, #menu.rows do
    local row = menu.rows[index]
    row:SetSize(menu.width - 2, rowHeight)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", menu, "TOPLEFT", 1, -(MENU_PAD + (index - 1) * rowHeight))
    if index <= count then
      row:Show()
    else
      row:Hide()
      row.item = nil
      row.value = nil
      row:SetScript("OnEnter", nil)
      row:SetScript("OnLeave", nil)
      row:SetScript("OnClick", nil)
    end
  end
  for index = 1, count do
    local item = items[index]
    local row = menu.rows[index]
    row.item = item
    row.value = item.value
    row.disabled = item.disabled and true or false
    row.text:SetText(item.label or "")
    if item.hasSubmenu then
      row.arrow:Show()
    else
      row.arrow:Hide()
    end
    row.selected = item.selected and true or false
    row.hovered = false
    row:SetScript("OnEnter", function(selfRow)
      if handlers and handlers.onEnter then
        handlers.onEnter(selfRow, item)
      end
    end)
    row:SetScript("OnLeave", function(selfRow)
      if handlers and handlers.onLeave then
        handlers.onLeave(selfRow, item)
      end
    end)
    row:SetScript("OnClick", function(selfRow)
      if handlers and handlers.onClick then
        handlers.onClick(selfRow, item)
      end
    end)
    row:Paint()
  end
  menu:SetHeight(MENU_PAD * 2 + count * rowHeight)
  menu.items = items
  return menu.rows
end

-- Plain dark/gold EditBox (no classic input template chrome).
local function createGoldEdit(parent, width, height, inset)
  local edit = CreateFrame("EditBox", nil, parent)
  edit:SetSize(width, height)
  edit:SetAutoFocus(false)

  local edge = edit:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  setColor(edge, STYLE.gold)

  local fill = edit:CreateTexture(nil, "BORDER")
  fill:SetPoint("TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMRIGHT", -1, 1)
  setColor(fill, STYLE.sunkenBg)

  if edit.SetFontObject then
    edit:SetFontObject("GameFontNormal")
  end
  if edit.SetTextColor then
    edit:SetTextColor(STYLE.cream[1], STYLE.cream[2], STYLE.cream[3], STYLE.cream[4])
  end
  if edit.SetTextInsets then
    local pad = inset or 8
    edit:SetTextInsets(pad, pad, 0, 0)
  end
  edit:SetScript("OnEditFocusGained", function()
    setColor(edge, STYLE.goldAccent)
  end)
  edit:SetScript("OnEditFocusLost", function()
    setColor(edge, STYLE.gold)
  end)
  return edit
end

-- Compact dark checkbox with a thin gold border and a gold check mark.
local function createGoldCheck(parent)
  local checkbox = CreateFrame("CheckButton", nil, parent)
  checkbox:SetSize(18, 18)

  local edge = checkbox:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  setColor(edge, STYLE.gold)

  local fill = checkbox:CreateTexture(nil, "BORDER")
  fill:SetPoint("TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMRIGHT", -1, 1)
  setColor(fill, STYLE.sunkenBg)

  local check = checkbox:CreateTexture(nil, "ARTWORK")
  check:SetPoint("TOPLEFT", 3, -3)
  check:SetPoint("BOTTOMRIGHT", -3, 3)
  check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  check:SetVertexColor(STYLE.goldAccent[1], STYLE.goldAccent[2], STYLE.goldAccent[3])
  check:Hide()

  local label = checkbox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("LEFT", checkbox, "RIGHT", 6, 0)
  label:SetTextColor(STYLE.cream[1], STYLE.cream[2], STYLE.cream[3])
  checkbox.Text = label
  checkbox.check = check

  local function paint()
    local checked = checkbox:GetChecked() and true or false
    if checked then
      check:Show()
      setColor(edge, STYLE.goldAccent)
      setColor(fill, STYLE.selected)
      setColor(label, STYLE.goldHot)
    else
      check:Hide()
      setColor(edge, STYLE.gold)
      setColor(fill, STYLE.sunkenBg)
      setColor(label, STYLE.cream)
    end
  end
  checkbox:SetScript("PostClick", paint)
  checkbox.Refresh = paint
  if checkbox.SetChecked then
    checkbox:SetChecked(false)
  end
  paint()
  return checkbox
end

local function setUISpecialFrame(name, enabled)
  if type(UISpecialFrames) ~= "table" then
    return
  end
  local found = false
  for index = #UISpecialFrames, 1, -1 do
    if UISpecialFrames[index] == name then
      if enabled then
        found = true
      else
        table.remove(UISpecialFrames, index)
      end
    end
  end
  if enabled and not found then
    table.insert(UISpecialFrames, name)
  end
end

local queue = {}
local queued = {}
local queueIndex = 0
local queueTicker
local refreshTimer

function TP:CacheItemMeta(itemID, name, quality, icon, link, vendorPrice)
  if not itemID or not name or name == "" then
    return nil
  end
  local sellPrice = tonumber(vendorPrice)
  if sellPrice == nil and C_Item and type(C_Item.GetItemInfo) == "function" then
    local results = { pcall(C_Item.GetItemInfo, link or itemID) }
    if results[1] and type(results[12]) == "number" then
      sellPrice = results[12]
    end
  end
  if not sellPrice or sellPrice ~= sellPrice or sellPrice < 0 then
    sellPrice = 0
  end
  sellPrice = math.floor(sellPrice)

  local existing = self.DecodeItem(TRADEPOST_ITEMS[itemID])
  if existing and existing.n and existing.n ~= "" then
    if (not existing.v or existing.v == 0) and sellPrice > 0 then
      existing.v = sellPrice
      TRADEPOST_ITEMS[itemID] = self.EncodeItem(existing)
      return existing
    end
    return existing
  end
  local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(link or itemID)
  local q = tonumber(quality)
  if not q or q < 0 then
    q = 1
  end
  if not icon or icon == 0 then
    icon = DEFAULT_ICON
  end
  local meta = {
    n = name,
    i = icon,
    q = q,
    c = classID,
    s = subClassID,
    v = sellPrice,
  }
  TRADEPOST_ITEMS[itemID] = self.EncodeItem(meta)
  return meta
end

local function cacheItem(itemID)
  local existing = TP.DecodeItem(TRADEPOST_ITEMS[itemID])
  if existing and existing.n and existing.n ~= "" then
    if not existing.v or existing.v == 0 then
      return TP:CacheItemMeta(itemID, existing.n, existing.q, existing.i, nil, nil)
    end
    return existing
  end
  local name, _, quality, _, _, _, _, _, _, icon, sellPrice = C_Item.GetItemInfo(itemID)
  if not name or name == "" then
    return nil
  end
  return TP:CacheItemMeta(itemID, name, quality, icon, nil, sellPrice)
end

local function finishQueue()
  queueTicker:Cancel()
  queueTicker = nil
  queue = {}
  queued = {}
  queueIndex = 0
  if TP.WatchKeys and #TP:WatchKeys() > 0 then
    TP:SyncAuctionatorWatchList(false)
  end
  if TP.browser and TP.browser.frame and TP.browser.frame:IsShown() then
    TP:FilterBrowser()
  end
end

local function processQueue()
  local processed = 0
  while queueIndex < #queue and processed < 120 do
    queueIndex = queueIndex + 1
    local id = queue[queueIndex]
    if C_Item.GetItemInfo(id) then
      cacheItem(id)
      queued[id] = nil
    else
      C_Item.RequestLoadItemDataByID(id)
      -- Keep it flagged; ITEM_DATA_LOAD_RESULT caches it when it arrives.
    end
    processed = processed + 1
  end
  if queueIndex >= #queue then
    finishQueue()
  end
end

function TP:QueueItemMeta(itemID)
  local existing = TP.DecodeItem(TRADEPOST_ITEMS[itemID])
  if (existing and existing.n and existing.n ~= "") or queued[itemID] then
    return
  end
  queued[itemID] = true
  queue[#queue + 1] = itemID
  if not queueTicker then
    queueTicker = C_Timer.NewTicker(0.2, processQueue)
  end
end

function TP:GetItemMeta(itemID, request)
  local meta = cacheItem(itemID)
  if not meta and request then
    self:QueueItemMeta(itemID)
  end
  return meta
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ITEM_DATA_LOAD_RESULT")
loader:SetScript("OnEvent", function(_, _, itemID)
  if not itemID then
    return
  end
  queued[itemID] = nil
  local meta = cacheItem(itemID)
  if meta and TP.browser and TP.browser.frame and TP.browser.frame:IsShown() then
    if not refreshTimer then
      refreshTimer = C_Timer.NewTimer(0.5, function()
        refreshTimer = nil
        local browser = TP.browser
        if browser and browser.frame and browser.frame:IsShown() then
          if browser.query and browser.query ~= "" then
            TP:FilterBrowser()
          else
            TP:RefreshBrowser()
          end
        end
      end)
    end
  end
end)

local function itemInfoFromKey(key)
  local itemID, itemLevel = key:match("^i:(%d+)$")
  if itemID then
    return tonumber(itemID), 0
  end
  itemID, itemLevel = key:match("^g:(%d+):(%d+)$")
  if itemID then
    return tonumber(itemID), tonumber(itemLevel) or 0
  end
  return nil, nil
end

local function sourceRank(source)
  if source == "live" then
    return 3
  elseif source == "central" then
    return 2
  end
  return 1
end

local function itemClassInfo(classID)
  if C_Item and type(C_Item.GetItemClassInfo) == "function" then
    local ok, name = pcall(C_Item.GetItemClassInfo, classID)
    if ok then
      return name
    end
  end
  if type(GetItemClassInfo) == "function" then
    local ok, name = pcall(GetItemClassInfo, classID)
    if ok then
      return name
    end
  end
  return nil
end

local function itemSubclassInfo(classID, subclassID)
  if C_Item and type(C_Item.GetItemSubClassInfo) == "function" then
    local ok, name = pcall(C_Item.GetItemSubClassInfo, classID, subclassID)
    if ok then
      return name
    end
  end
  if type(GetItemSubClassInfo) == "function" then
    local ok, name = pcall(GetItemSubClassInfo, classID, subclassID)
    if ok then
      return name
    end
  end
  return nil
end

local QUALITY_VALUES = { -1, 0, 1, 2, 3, 4, 5, 6, 7 }

local function qualityName(value)
  local desc = _G["ITEM_QUALITY" .. tostring(value) .. "_DESC"]
  if type(desc) == "string" and desc ~= "" then
    return desc
  end
  return tostring(value)
end

local function qualityLabel(value)
  if not value or value < 0 then
    return L["Quality: any"]
  end
  return string.format(L["Quality: %s"], qualityName(value))
end

-- Build the available class/subclass choices from the currently loaded items.
-- Obsolete class or subclass IDs that have no matching items (or no client
-- name) are intentionally omitted from the pickers.
local function availableTaxonomy(items)
  local classSeen = {}
  local classList = {}
  local subclassSets = {}
  for _, item in ipairs(items or {}) do
    local classID = tonumber(item.classID)
    if classID then
      local className = itemClassInfo(classID)
      if type(className) == "string" and className ~= "" then
        if not classSeen[classID] then
          classSeen[classID] = true
          classList[#classList + 1] = classID
          subclassSets[classID] = {}
        end
        local subclassID = tonumber(item.subclassID)
        if subclassID then
          local subclassName = itemSubclassInfo(classID, subclassID)
          if type(subclassName) == "string" and subclassName ~= "" then
            subclassSets[classID][subclassID] = true
          end
        end
      end
    end
  end
  table.sort(classList)
  local subclassLists = {}
  for _, classID in ipairs(classList) do
    local list = {}
    for subclassID in pairs(subclassSets[classID]) do
      list[#list + 1] = subclassID
    end
    table.sort(list)
    subclassLists[classID] = list
  end
  return classList, subclassLists
end

local function availableSubclassesFor(items, classID)
  local seen = {}
  local list = {}
  classID = tonumber(classID)
  if not classID or classID < 0 then
    return list
  end
  local className = itemClassInfo(classID)
  if type(className) ~= "string" or className == "" then
    return list
  end
  for _, item in ipairs(items or {}) do
    if tonumber(item.classID) == classID then
      local subclassID = tonumber(item.subclassID)
      if subclassID then
        local name = itemSubclassInfo(classID, subclassID)
        if type(name) == "string" and name ~= "" and not seen[subclassID] then
          seen[subclassID] = true
          list[#list + 1] = subclassID
        end
      end
    end
  end
  table.sort(list)
  return list
end

-- A row "has stats" when the client reports numeric item stats. Fall back to
-- the optional metadata table when the client cannot resolve the item yet.
local function itemHasStats(item)
  if item.hasStats ~= nil then
    return item.hasStats
  end
  local link
  if C_Item and type(C_Item.GetItemInfo) == "function" then
    local ok, _, itemLink = pcall(C_Item.GetItemInfo, item.itemID)
    if ok then
      link = itemLink
    end
  end
  link = link or ("item:" .. tostring(item.itemID))
  local result = false
  if C_Item and type(C_Item.GetItemStats) == "function" then
    local ok, stats = pcall(C_Item.GetItemStats, link)
    if ok and type(stats) == "table" then
      for _, value in pairs(stats) do
        if type(value) == "number" then
          result = true
          break
        end
      end
    end
  end
  if not result then
    local detail = TRADEPOST_ITEM_DETAILS and TRADEPOST_ITEM_DETAILS[item.itemID]
    if detail and type(detail.stats) == "table" and next(detail.stats) then
      result = true
    end
  end
  item.hasStats = result
  return result
end

local function matchesFilters(item, browser)
  if browser.quality and browser.quality >= 0
    and (item.quality or 1) ~= browser.quality then
    return false
  end
  if browser.classID and browser.classID >= 0
    and tonumber(item.classID) ~= browser.classID then
    return false
  end
  if browser.subclassID and browser.subclassID >= 0
    and tonumber(item.subclassID) ~= browser.subclassID then
    return false
  end
  if browser.minIlvl or browser.maxIlvl then
    local ilvl = tonumber(item.ilvl)
    if not ilvl or ilvl <= 0 then
      return false
    end
    if browser.minIlvl and ilvl < browser.minIlvl then
      return false
    end
    if browser.maxIlvl and ilvl > browser.maxIlvl then
      return false
    end
  end
  local price = item.entry and item.entry.p or 0
  if browser.minPrice and price < browser.minPrice then
    return false
  end
  if browser.maxPrice and price > browser.maxPrice then
    return false
  end
  if browser.inStock and (item.entry.q or 0) <= 0 then
    return false
  end
  if browser.hasStats and not itemHasStats(item) then
    return false
  end
  return true
end

function TP:BuildBrowserData()
  local marketKey = self:MarketKey()
  local merged = {}

  local function add(entries, source)
    for key, raw in pairs(entries or {}) do
      local entry = TP.DecodePrice(raw) or raw
      if entry and entry.p then
        local current = merged[key]
        if not current
          or (entry.t or 0) > (current.entry.t or 0)
          or ((entry.t or 0) == (current.entry.t or 0) and sourceRank(source) > sourceRank(current.source))
        then
          merged[key] = { key = key, entry = entry, source = source }
        end
      end
    end
  end

  add(self:LocalDB().prices, "local")
  local live = self.live and self.live[marketKey]
  if live then
    add(live.lookup, "live")
  end
  local central = self.central[marketKey]
  if central then
    add(central.lookup, "central")
  end

  local items = {}
  for _, record in pairs(merged) do
    local itemID, itemLevel = itemInfoFromKey(record.key)
    if itemID then
      record.itemID = itemID
      record.ilvl = itemLevel or 0
      local meta = self:GetItemMeta(itemID, true)
      record.name = meta and meta.n or string.format(L["Item #%s"], itemID)
      record.icon = meta and meta.i or DEFAULT_ICON
      record.quality = meta and meta.q or 1
      record.classID = meta and tonumber(meta.c) or nil
      record.subclassID = meta and tonumber(meta.s) or nil
      items[#items + 1] = record
    end
  end
  self.browser.all = items
  self:FilterBrowser()
end

local function browserSort(a, b, mode, direction)
  local left, right
  if mode == "price" then
    left, right = a.entry.p or 0, b.entry.p or 0
  elseif mode == "age" then
    left, right = a.entry.t or 0, b.entry.t or 0
  elseif mode == "quality" then
    left, right = a.quality or 1, b.quality or 1
  elseif mode == "ilvl" then
    left, right = a.ilvl or 0, b.ilvl or 0
  else
    left = (a.name or ""):lower()
    right = (b.name or ""):lower()
  end
  if left == right then
    return (a.name or ""):lower() < (b.name or ""):lower()
  end
  if direction == "desc" then
    return left > right
  end
  return left < right
end

-- Plain text of one tooltip line. Meta.lua stores { left = ..., right = ... };
-- tolerate bare strings from other metadata shapes.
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

-- Lowercased searchable text: item name plus full tooltip text from
-- TRADEPOST_ITEM_DETAILS. Supports detail.details.lines and detail.lines,
-- with an optional description.
local function buildSearchText(item, detail)
  local parts = {}
  local count = 0
  if type(item.name) == "string" and item.name ~= "" then
    count = count + 1
    parts[count] = item.name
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
  return table.concat(parts, "\n"):lower()
end

-- Cached per item in browser.textCache[itemID]. The detail reference check
-- picks up details that arrive later (admin backfill, source metadata) without
-- explicit invalidation.
local function itemSearchText(item, textCache)
  local details = TRADEPOST_ITEM_DETAILS
  local itemID = item.itemID
  local detail = details and itemID and details[itemID] or nil
  local cached = itemID and textCache[itemID] or nil
  if cached and cached.detail == detail and cached.name == item.name then
    return cached.text
  end
  local text = buildSearchText(item, detail)
  if itemID then
    textCache[itemID] = { detail = detail, name = item.name, text = text }
  end
  return text
end

function TP:FilterBrowser()
  local browser = self.browser
  if not browser or not browser.all then
    return
  end
  local query = (browser.query or ""):lower()
  local numeric = tonumber(query)
  local fuzzy = browser.fuzzy and true or false
  local fuzzyQuery
  local fuzzyNumeric
  local fuzzyTerms
  local fuzzyTermCount = 0
  local textCache
  if fuzzy then
    fuzzyQuery = query:match("^%s*(.-)%s*$")
    if fuzzyQuery ~= "" then
      fuzzyTerms = {}
      for term in fuzzyQuery:gmatch("%S+") do
        fuzzyTerms[#fuzzyTerms + 1] = term
      end
      fuzzyTermCount = #fuzzyTerms
      fuzzyNumeric = tonumber(fuzzyQuery)
      if fuzzyTermCount > 0 then
        textCache = browser.textCache
        if not textCache then
          textCache = {}
          browser.textCache = textCache
        end
      end
    end
  end
  local filtered = {}

  for _, item in ipairs(browser.all) do
    -- Apply the cheap category/price filters first so the text search only
    -- runs on candidates.
    if matchesFilters(item, browser) then
      local matches = false
      if fuzzy then
        if fuzzyQuery == "" then
          matches = true
        elseif fuzzyNumeric
          and (item.itemID == fuzzyNumeric
            or (item.key and item.key:find(fuzzyQuery, 1, true) ~= nil)) then
          matches = true
        else
          local text = itemSearchText(item, textCache)
          matches = true
          for index = 1, fuzzyTermCount do
            if not text:find(fuzzyTerms[index], 1, true) then
              matches = false
              break
            end
          end
        end
      elseif query == "" then
        matches = true
      elseif numeric then
        matches = item.itemID == numeric or item.key:find(query, 1, true) ~= nil
      else
        matches = item.name and item.name:lower():find(query, 1, true) ~= nil
      end
      if matches then
        filtered[#filtered + 1] = item
      end
    end
  end

  table.sort(filtered, function(a, b)
    return browserSort(a, b, browser.sort, browser.sortDir)
  end)
  browser.filtered = filtered
  browser.offset = 0
  if browser.slider then
    browser.slider:SetValue(0)
  end
  self:RefreshBrowser()
end

local function qualityColor(quality)
  local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
  if color and color.r then
    return color.r, color.g, color.b
  end
  return 1, 1, 1
end

local function itemLink(itemID)
  local _, link = C_Item.GetItemInfo(itemID)
  return link or ("item:" .. itemID)
end

local SORT_ARROW_ATLAS = "auctionhouse-ui-sortarrow"

-- Use the client's own sort-arrow atlas; fall back to a flat colored texture
-- when the atlas is unavailable.
local function styleSortArrow(texture, ascending)
  local textured = false
  if type(texture.SetAtlas) == "function" then
    local ok, result = pcall(texture.SetAtlas, texture, SORT_ARROW_ATLAS)
    textured = ok and result ~= false
  end
  if not textured then
    texture:SetColorTexture(1, 1, 1, 1)
  end
  if ascending then
    texture:SetTexCoord(0, 1, 1, 0)
  else
    texture:SetTexCoord(0, 1, 0, 1)
  end
end

local function sortLabel(mode)
  if mode == "price" then
    return L["Sort: price"]
  elseif mode == "age" then
    return L["Sort: age"]
  elseif mode == "quality" then
    return L["Sort: quality"]
  elseif mode == "ilvl" then
    return L["Sort: ilvl"]
  end
  return L["Sort: name"]
end

function TP:RefreshBrowser()
  local browser = self.browser
  if not browser or not browser.frame or not browser.frame:IsShown() then
    return
  end
  local filtered = browser.filtered or {}
  local visibleRows = browser.visibleRows or VISIBLE_ROWS
  local maxOffset = math.max(0, #filtered - visibleRows)
  if browser.offset > maxOffset then
    browser.offset = maxOffset
  end

  if browser.slider then
    browser.updatingSlider = true
    if maxOffset > 0 then
      browser.slider:SetMinMaxValues(0, maxOffset)
      browser.slider:SetValue(browser.offset)
      browser.slider:Show()
    else
      browser.slider:SetMinMaxValues(0, 1)
      browser.slider:SetValue(0)
      browser.slider:Hide()
    end
    browser.updatingSlider = false
  end

  local offset = browser.offset or 0
  for index = 1, #(browser.rows or {}) do
    local row = browser.rows[index]
    local item = index <= visibleRows and filtered[offset + index] or nil
    if item then
      local entry = item.entry
      local age = math.max(0, time() - (entry.t or 0))
      row.icon:SetTexture(item.icon or DEFAULT_ICON)
      row.name:SetText(item.name or string.format(L["Item #%s"], tostring(item.itemID)))
      row.name:SetTextColor(qualityColor(item.quality or 1))
      row.price:SetText(self:MoneyText(entry.p))
      row.meta:SetText(string.format(
        "%s  |cffa99c84%d|r%s",
        self:AgeString(age),
        entry.q or 0,
        self:SourceLabel(item.source) and ("  |cffc9a45c" .. self:SourceLabel(item.source) .. "|r") or ""
      ))
      row.itemID = item.itemID
      row.itemLevel = item.ilvl
      row.itemKey = item.key
      local alert = self.GetAlert and self:GetAlert(item.key) or nil
      if alert then
        styleSortArrow(row.alert, alert.dir == "above")
        if alert.triggered then
          row.alert:SetVertexColor(1, 0.3, 0.3)
        else
          row.alert:SetVertexColor(1, 0.82, 0.25)
        end
        row.alert:Show()
      else
        row.alert:Hide()
      end
      local watched = self:IsWatched(item.key)
      applyWatchIcon(row.star, watched)
      row:Show()
    else
      row.itemID = nil
      row.itemKey = nil
      row:Hide()
    end
  end

  browser.status:SetText(string.format(
    L["%d / %d items  ·  %s  ·  %s"],
    #filtered, #(browser.all or {}), self:MarketKey(), self:CentralLabel()
  ))

  if self.CheckCompanion then
    self:CheckCompanion()
  elseif self.UpdateCompanionWarning then
    self:UpdateCompanionWarning()
  end
end

local function scrollRows(browser, delta)
  local maxOffset = math.max(0, #(browser.filtered or {}) - (browser.visibleRows or VISIBLE_ROWS))
  local offset = math.max(0, math.min(maxOffset, (browser.offset or 0) + delta))
  if offset == browser.offset then
    return
  end
  browser.offset = offset
  if browser.slider then
    browser.updatingSlider = true
    browser.slider:SetValue(offset)
    browser.updatingSlider = false
  end
  TP:RefreshBrowser()
end

function TP:CreateBrowser()
  if self.browser and self.browser.frame then
    return self.browser.frame
  end

  local browser = {
    all = {},
    filtered = {},
    query = "",
    fuzzy = (self.config and self.config.browserFuzzy) or false,
    textCache = {},
    offset = 0,
    quality = -1,
    classID = -1,
    subclassID = -1,
    inStock = false,
    hasStats = false,
    sort = (self.config and self.config.browserSort) or "name",
    sortDir = (self.config and self.config.browserSortDir == "desc") and "desc" or "asc",
    typographyMode = "normal",
    visibleRows = VISIBLE_ROWS,
    layoutWidth = BROWSER_WIDTH,
    layoutHeight = BROWSER_HEIGHT,
  }
  self.browser = browser

  local frame = CreateFrame("Frame", "TradePostBrowser", UIParent, "BackdropTemplate")
  frame:SetSize(BROWSER_WIDTH, BROWSER_HEIGHT)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  applyStandaloneBackdrop(frame)
  self.browser.frame = frame

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 20, -18)
  title:SetText(L["TradePost — Auction Data"])
  title:SetTextColor(STYLE.goldText[1], STYLE.goldText[2], STYLE.goldText[3])
  frame.title = title

  local topRule = frame:CreateTexture(nil, "ARTWORK")
  topRule:SetPoint("TOPLEFT", 20, -40)
  topRule:SetPoint("TOPRIGHT", -20, -40)
  topRule:SetHeight(1)
  setColor(topRule, STYLE.goldDim)

  local close = createGoldButton(frame, 24, 24, "X")
  close:SetPoint("TOPRIGHT", -10, -10)
  local closeLabel = close:GetFontString()
  if closeLabel and closeLabel.SetFontObject then
    closeLabel:SetFontObject("GameFontNormalLarge")
  end
  close:SetScript("OnClick", function()
    frame:Hide()
  end)
  frame.close = close

  local search = createGoldEdit(frame, 300, 26, 8)
  search:SetPoint("TOPLEFT", 20, -48)
  local placeholder = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  placeholder:SetPoint("LEFT", search, "LEFT", 9, 0)
  placeholder:SetText(L["Search"])
  placeholder:SetTextColor(
    STYLE.placeholder[1], STYLE.placeholder[2], STYLE.placeholder[3], STYLE.placeholder[4])
  local function updateSearchPlaceholder(edit)
    local text = edit:GetText() or ""
    if text == "" then
      placeholder:Show()
    else
      placeholder:Hide()
    end
  end
  updateSearchPlaceholder(search)
  search:SetScript("OnTextChanged", function(edit)
    self.browser.query = edit:GetText() or ""
    updateSearchPlaceholder(edit)
    self:FilterBrowser()
  end)
  local syncElapsed = 0
  search:SetScript("OnUpdate", function(edit, elapsed)
    syncElapsed = syncElapsed + elapsed
    if syncElapsed < 0.2 then
      return
    end
    syncElapsed = 0
    local text = edit:GetText() or ""
    if text ~= self.browser.query then
      self.browser.query = text
      updateSearchPlaceholder(edit)
      self:FilterBrowser()
    end
  end)
  search:SetScript("OnEscapePressed", function(edit)
    edit:ClearFocus()
  end)
  search:SetScript("OnEnterPressed", function(edit)
    edit:ClearFocus()
  end)
  search.placeholder = placeholder
  frame.search = search

  local fuzzyCheck = createGoldCheck(frame)
  fuzzyCheck:SetPoint("TOPLEFT", 330, -52)
  fuzzyCheck.Text:SetText(L["Fuzzy"])
  fuzzyCheck:SetScript("OnClick", function(button)
    local checked = button:GetChecked() and true or false
    self.browser.fuzzy = checked
    self:SetConfig("browserFuzzy", checked)
    self:FilterBrowser()
  end)
  fuzzyCheck:SetScript("OnEnter", function(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["Fuzzy search"])
    GameTooltip:AddLine(
      L["Search item names and full item tooltip text (all words must match)."],
      0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  fuzzyCheck:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  if fuzzyCheck.SetChecked then
    fuzzyCheck:SetChecked(self.browser.fuzzy)
  end
  if fuzzyCheck.Refresh then
    fuzzyCheck:Refresh()
  end
  frame.fuzzyCheck = fuzzyCheck
  self.browser.fuzzyCheck = fuzzyCheck

  local sortButton = createGoldButton(frame, 104, 24, sortLabel(self.browser.sort))
  sortButton:SetPoint("TOPRIGHT", -78, -49)

  local dirButton = createGoldButton(frame, 52, 24)
  dirButton:SetPoint("TOPRIGHT", -20, -49)

  local dirArrow = dirButton:CreateTexture(nil, "OVERLAY")
  dirArrow:SetSize(9, 9)
  dirArrow:SetPoint("LEFT", dirButton, "LEFT", 9, 0)

  local dirText = dirButton:GetFontString()
  if dirText then
    dirText:ClearAllPoints()
    dirText:SetPoint("CENTER", dirButton, "CENTER", 5, 0)
  end

  local function refreshSortLabels()
    sortButton:SetText(sortLabel(self.browser.sort))
    local desc = self.browser.sortDir == "desc"
    dirButton:SetText(desc and L["desc"] or L["asc"])
    styleSortArrow(dirArrow, not desc)
  end
  refreshSortLabels()

  sortButton:SetScript("OnClick", function()
    local order = { "name", "price", "age", "quality", "ilvl" }
    local nextSort = "name"
    for index, value in ipairs(order) do
      if value == self.browser.sort then
        nextSort = order[index % #order + 1]
        break
      end
    end
    self.browser.sort = nextSort
    self:SetConfig("browserSort", nextSort)
    refreshSortLabels()
    self:FilterBrowser()
  end)
  sortButton:SetScript("OnEnter", function(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["Sort key"])
    GameTooltip:AddLine(L["Click to cycle name, price, age, quality and item level."], 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  sortButton:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  dirButton:SetScript("OnClick", function()
    self.browser.sortDir = self.browser.sortDir == "desc" and "asc" or "desc"
    self:SetConfig("browserSortDir", self.browser.sortDir)
    refreshSortLabels()
    self:FilterBrowser()
  end)
  dirButton:SetScript("OnEnter", function(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["Sort direction"])
    GameTooltip:AddLine(L["Click to switch between ascending and descending."], 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  dirButton:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  frame.sortButton = sortButton
  frame.dirButton = dirButton
  frame.dirArrow = dirArrow

  -- Filter panel ---------------------------------------------------------
  local qualityButton = createGoldButton(frame, 140, 22, qualityLabel(self.browser.quality))
  qualityButton:SetPoint("TOPLEFT", 20, -80)
  addDropdownChevron(qualityButton)

  local classButton = createGoldButton(frame, 150, 22, L["Class: any"])
  classButton:SetPoint("TOPLEFT", 166, -80)
  addDropdownChevron(classButton)

  local function classLabel(classID, subclassID)
    if not classID or classID < 0 then
      return L["Class: any"]
    end
    local className = itemClassInfo(classID) or tostring(classID)
    if subclassID and subclassID >= 0 then
      local subclassName = itemSubclassInfo(classID, subclassID) or tostring(subclassID)
      return string.format(L["Class: %s — %s"], className, subclassName)
    end
    return string.format(L["Class: %s"], className)
  end

  -- Quality / class dropdowns -------------------------------------------
  local baseLevel = (frame.GetFrameLevel and frame:GetFrameLevel()) or 0

  local overlay = CreateFrame("Frame", nil, frame)
  overlay:SetAllPoints(frame)
  overlay:SetFrameLevel(baseLevel + 10)
  overlay:EnableMouse(true)
  overlay:Hide()

  local qualityMenu = createMenuCard(frame, QUALITY_MENU_WIDTH, baseLevel + 30)
  qualityMenu:SetPoint("TOPLEFT", qualityButton, "BOTTOMLEFT", 0, -2)

  local classMenu = createMenuCard(frame, CLASS_MENU_WIDTH, baseLevel + 30)
  classMenu:SetPoint("TOPLEFT", classButton, "BOTTOMLEFT", 0, -2)

  local classSubmenu = createMenuCard(frame, SUBCLASS_MENU_WIDTH, baseLevel + 40)
  classSubmenu:SetPoint("TOPLEFT", classMenu, "TOPRIGHT", 0, 0)

  local hideTimer
  local pendingHideToken
  local submenuGeneration = 0
  local hoveredClassRow
  local hoveredSubmenuRow
  local hoveredQualityRow

  local closeMenus, hideSubmenu, scheduleHideSubmenu, showSubmenuFor
  local selectClass, selectSubclass, showClassMenu, showQualityMenu

  local function cancelHideTimer()
    pendingHideToken = nil
    if hideTimer then
      if hideTimer.Cancel then
        hideTimer:Cancel()
      end
      hideTimer = nil
    end
  end

  local function menusOpen()
    return (classMenu and classMenu:IsShown())
      or (qualityMenu and qualityMenu:IsShown())
      or (classSubmenu and classSubmenu:IsShown())
  end

  -- Menus are children of the browser frame. Recompute their levels against
  -- the frame's current level each time they open so they stay above the
  -- browser content after the frame is reparented into an embedded panel.
  local function updateMenuLevels()
    local level = (frame.GetFrameLevel and frame:GetFrameLevel()) or 0
    overlay:SetFrameLevel(level + 10)
    qualityMenu:SetFrameLevel(level + 30)
    classMenu:SetFrameLevel(level + 30)
    classSubmenu:SetFrameLevel(level + 40)
  end

  hideSubmenu = function()
    cancelHideTimer()
    submenuGeneration = submenuGeneration + 1
    hoveredSubmenuRow = nil
    if classSubmenu then
      classSubmenu:Hide()
    end
  end

  closeMenus = function()
    cancelHideTimer()
    submenuGeneration = submenuGeneration + 1
    hoveredClassRow = nil
    hoveredSubmenuRow = nil
    hoveredQualityRow = nil
    if classSubmenu then
      classSubmenu:Hide()
    end
    if classMenu then
      classMenu:Hide()
    end
    if qualityMenu then
      qualityMenu:Hide()
    end
    if overlay then
      overlay:Hide()
    end
  end

  scheduleHideSubmenu = function()
    cancelHideTimer()
    if not classSubmenu or not classSubmenu:IsShown() then
      return
    end
    if not (C_Timer and type(C_Timer.NewTimer) == "function") then
      local overMenu = type(classMenu.IsMouseOver) == "function" and classMenu:IsMouseOver()
      local overSubmenu = type(classSubmenu.IsMouseOver) == "function"
        and classSubmenu:IsMouseOver()
      if not overMenu and not overSubmenu then
        hideSubmenu()
      end
      return
    end
    local generation = submenuGeneration
    local token = {}
    pendingHideToken = token
    local ok, timer = pcall(C_Timer.NewTimer, SUBMENU_HIDE_DELAY, function()
      if pendingHideToken ~= token then
        return
      end
      pendingHideToken = nil
      hideTimer = nil
      if generation ~= submenuGeneration then
        return
      end
      if not frame:IsShown() then
        hideSubmenu()
        return
      end
      local overMenu = type(classMenu.IsMouseOver) == "function" and classMenu:IsMouseOver()
      local overSubmenu = type(classSubmenu.IsMouseOver) == "function"
        and classSubmenu:IsMouseOver()
      if overMenu or overSubmenu then
        scheduleHideSubmenu()
        return
      end
      hideSubmenu()
    end)
    if ok and timer then
      hideTimer = timer
    end
  end

  selectSubclass = function(classID, subclassID)
    if not classID or classID < 0 then
      return
    end
    self.browser.classID = classID
    self.browser.subclassID = subclassID
    classButton:SetText(classLabel(classID, subclassID))
    classButton:SetActiveStyle(classID >= 0)
    closeMenus()
    self:FilterBrowser()
  end

  selectClass = function(classID)
    self.browser.classID = classID
    self.browser.subclassID = -1
    classButton:SetText(classLabel(classID, -1))
    classButton:SetActiveStyle((classID or -1) >= 0)
    hoveredSubmenuRow = nil
    closeMenus()
    self:FilterBrowser()
  end

  showSubmenuFor = function(classID, anchorRow)
    updateMenuLevels()
    cancelHideTimer()
    submenuGeneration = submenuGeneration + 1
    hoveredSubmenuRow = nil
    local subclassIDs = availableSubclassesFor(self.browser.all, classID)
    if #subclassIDs == 0 then
      hideSubmenu()
      return
    end
    local items = {}
    items[1] = {
      value = -1,
      label = L["Any subclass"],
      selected = (self.browser.classID == classID) and ((self.browser.subclassID or -1) < 0),
    }
    for _, subclassID in ipairs(subclassIDs) do
      local name = itemSubclassInfo(classID, subclassID) or tostring(subclassID)
      items[#items + 1] = {
        value = subclassID,
        label = name,
        selected = (self.browser.classID == classID)
          and (self.browser.subclassID == subclassID),
      }
    end
    configureMenuRows(classSubmenu, items, {
      onEnter = function(row)
        cancelHideTimer()
        if hoveredSubmenuRow and hoveredSubmenuRow ~= row then
          hoveredSubmenuRow:SetHovered(false)
        end
        hoveredSubmenuRow = row
        row:SetHovered(true)
      end,
      onLeave = function(row)
        if hoveredSubmenuRow == row then
          hoveredSubmenuRow = nil
        end
        row:SetHovered(false)
        scheduleHideSubmenu()
      end,
      onClick = function(_, item)
        selectSubclass(classID, item.value)
      end,
    })
    classSubmenu.classID = classID
    -- Keep the flyout clipped to the browser footprint: align its top with
    -- the category menu, shifting it up only if a tall list would overflow
    -- and nudging it left when the active panel is narrower than standalone.
    local rowHeight = classSubmenu.rowHeight or MENU_ROW_HEIGHT
    local height = MENU_PAD * 2 + #items * rowHeight
    local menuTopY = browser.menuTopY or -104
    local viewHeight = browser.layoutHeight or BROWSER_HEIGHT
    local minBottom = -(viewHeight - 8)
    local offsetY = 0
    -- Align the flyout with the hovered class row so moving right into it
    -- does not require crossing empty space above the submenu.
    if anchorRow and classMenu.GetTop and anchorRow.GetTop then
      local menuTop = classMenu:GetTop()
      local rowTop = anchorRow:GetTop()
      if type(menuTop) == "number" and type(rowTop) == "number" then
        offsetY = rowTop - menuTop
      end
    end
    if menuTopY + offsetY - height < minBottom then
      offsetY = offsetY + (minBottom - (menuTopY + offsetY - height))
    end
    local viewWidth = browser.layoutWidth or BROWSER_WIDTH
    local classMenuX = browser.classButtonX or 166
    local classMenuWidth = classMenu.width or CLASS_MENU_WIDTH
    local submenuWidth = classSubmenu.width or SUBCLASS_MENU_WIDTH
    local overflowX = classMenuX + classMenuWidth + submenuWidth - viewWidth
    local offsetX = 0
    if overflowX > 0 then
      offsetX = -overflowX
    end
    classSubmenu:ClearAllPoints()
    classSubmenu:SetPoint("TOPLEFT", classMenu, "TOPRIGHT", offsetX, offsetY)
    classSubmenu:Show()
  end

  showClassMenu = function()
    closeMenus()
    updateMenuLevels()
    local availableClasses, availableSubclasses = availableTaxonomy(self.browser.all)
    local items = {}
    items[1] = {
      value = -1,
      label = L["Any class"],
      hasSubmenu = false,
      selected = (self.browser.classID or -1) < 0,
    }
    for _, classID in ipairs(availableClasses) do
      items[#items + 1] = {
        value = classID,
        label = itemClassInfo(classID) or tostring(classID),
        hasSubmenu = #(availableSubclasses[classID] or {}) > 0,
        selected = self.browser.classID == classID,
      }
    end
    configureMenuRows(classMenu, items, {
      onEnter = function(row, item)
        cancelHideTimer()
        if hoveredClassRow and hoveredClassRow ~= row then
          hoveredClassRow:SetHovered(false)
        end
        hoveredClassRow = row
        row:SetHovered(true)
        if item.hasSubmenu then
          showSubmenuFor(item.value, row)
        else
          hideSubmenu()
        end
      end,
      onLeave = function(row)
        if hoveredClassRow == row then
          hoveredClassRow = nil
        end
        row:SetHovered(false)
        if classSubmenu:IsShown() then
          scheduleHideSubmenu()
        end
      end,
      onClick = function(_, item)
        selectClass(item.value)
      end,
    })
    classMenu:Show()
    overlay:Show()
  end

  showQualityMenu = function()
    closeMenus()
    updateMenuLevels()
    local items = {}
    for _, value in ipairs(QUALITY_VALUES) do
      items[#items + 1] = {
        value = value,
        label = value < 0 and L["Any quality"] or qualityName(value),
        selected = (self.browser.quality or -1) == value,
      }
    end
    configureMenuRows(qualityMenu, items, {
      onEnter = function(row)
        if hoveredQualityRow and hoveredQualityRow ~= row then
          hoveredQualityRow:SetHovered(false)
        end
        hoveredQualityRow = row
        row:SetHovered(true)
      end,
      onLeave = function(row)
        if hoveredQualityRow == row then
          hoveredQualityRow = nil
        end
        row:SetHovered(false)
      end,
      onClick = function(_, item)
        self.browser.quality = item.value
        qualityButton:SetText(qualityLabel(item.value))
        qualityButton:SetActiveStyle((item.value or -1) >= 0)
        closeMenus()
        self:FilterBrowser()
      end,
    })
    qualityMenu:Show()
    overlay:Show()
  end

  overlay:SetScript("OnMouseDown", function()
    closeMenus()
  end)
  overlay:SetScript("OnMouseWheel", function()
    closeMenus()
  end)

  qualityMenu:SetScript("OnEnter", function()
    cancelHideTimer()
  end)
  qualityMenu:SetScript("OnLeave", function()
    cancelHideTimer()
  end)

  classMenu:SetScript("OnEnter", function()
    cancelHideTimer()
  end)
  classMenu:SetScript("OnLeave", function()
    if classSubmenu:IsShown() then
      scheduleHideSubmenu()
    end
  end)
  classSubmenu:SetScript("OnEnter", function()
    cancelHideTimer()
  end)
  classSubmenu:SetScript("OnLeave", function()
    scheduleHideSubmenu()
  end)

  qualityButton:SetScript("OnClick", function()
    if qualityMenu:IsShown() then
      closeMenus()
    else
      showQualityMenu()
    end
  end)

  classButton:SetText(classLabel(self.browser.classID, self.browser.subclassID))
  classButton:SetScript("OnClick", function()
    if classMenu:IsShown() then
      closeMenus()
    else
      showClassMenu()
    end
  end)

  qualityButton:SetActiveStyle((self.browser.quality or -1) >= 0)
  classButton:SetActiveStyle((self.browser.classID or -1) >= 0)

  frame.classButton = classButton
  frame.classMenu = classMenu
  frame.classSubmenu = classSubmenu
  frame.qualityMenu = qualityMenu
  frame.menuOverlay = overlay
  frame.hideMenus = closeMenus
  self.browser.classButton = classButton
  self.browser.classMenu = classMenu
  self.browser.classSubmenu = classSubmenu
  self.browser.qualityMenu = qualityMenu
  self.browser.menuOverlay = overlay
  self.browser.hideMenus = closeMenus

  frame:HookScript("OnHide", function()
    closeMenus()
  end)

  if type(frame.EnableKeyboard) == "function" then
    frame:EnableKeyboard(true)
  end
  if type(frame.SetPropagateKeyboardInput) == "function" then
    frame:SetPropagateKeyboardInput(true)
  end
  frame:SetScript("OnKeyDown", function(_, key)
    if key == "ESCAPE" and menusOpen() then
      closeMenus()
      if type(frame.SetPropagateKeyboardInput) == "function" then
        frame:SetPropagateKeyboardInput(false)
      end
    end
  end)
  frame:SetScript("OnKeyUp", function()
    if type(frame.SetPropagateKeyboardInput) == "function" then
      frame:SetPropagateKeyboardInput(true)
    end
  end)

  local function createFilterCheck(x, y, label, key)
    local checkbox = createGoldCheck(frame)
    checkbox:SetPoint("TOPLEFT", x, y)
    checkbox.Text:SetText(label)
    checkbox:SetScript("OnClick", function(button)
      self.browser[key] = button:GetChecked() and true or false
      self:FilterBrowser()
    end)
    return checkbox
  end

  local hasStatsCheck = createFilterCheck(492, -78, L["Has stats"], "hasStats")

  local function copperFromGold(text)
    if text == nil or text == "" then
      return nil
    end
    local value = tonumber(text)
    if not value or value < 0 then
      return nil
    end
    return math.floor(value * 10000 + 0.5)
  end

  local function numberFrom(text)
    if text == nil or text == "" then
      return nil
    end
    local value = tonumber(text)
    if not value or value < 0 then
      return nil
    end
    return math.floor(value)
  end

  local filterEdits = {}
  local function createFilterEdit(x, y, width, onChange)
    local edit = createGoldEdit(frame, width, 20, 6)
    edit:SetPoint("TOPLEFT", x, y)
    edit:SetMaxLetters(12)
    edit:SetScript("OnEscapePressed", function(box)
      box:ClearFocus()
    end)
    edit:SetScript("OnEnterPressed", function(box)
      box:ClearFocus()
    end)
    edit:SetScript("OnTextChanged", function(box)
      onChange(box:GetText())
    end)
    filterEdits[#filterEdits + 1] = edit
    return edit
  end

  createFilterEdit(52, -110, 48, function(text)
    self.browser.minIlvl = numberFrom(text)
    self:FilterBrowser()
  end)
  createFilterEdit(118, -110, 48, function(text)
    self.browser.maxIlvl = numberFrom(text)
    self:FilterBrowser()
  end)
  createFilterEdit(236, -110, 66, function(text)
    self.browser.minPrice = copperFromGold(text)
    self:FilterBrowser()
  end)
  createFilterEdit(320, -110, 66, function(text)
    self.browser.maxPrice = copperFromGold(text)
    self:FilterBrowser()
  end)

  local function styleFilterLabel(label)
    label:SetTextColor(STYLE.cream[1], STYLE.cream[2], STYLE.cream[3])
  end
  local function styleColumnHeader(label)
    label:SetTextColor(STYLE.headerGold[1], STYLE.headerGold[2], STYLE.headerGold[3])
  end

  local ilvlLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  ilvlLabel:SetPoint("TOPLEFT", 20, -113)
  ilvlLabel:SetText(L["ilvl"])
  styleFilterLabel(ilvlLabel)
  local ilvlTo = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  ilvlTo:SetPoint("TOPLEFT", 105, -113)
  ilvlTo:SetText("–")
  styleFilterLabel(ilvlTo)
  local priceLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  priceLabel:SetPoint("TOPLEFT", 176, -113)
  priceLabel:SetText(L["price (g)"])
  styleFilterLabel(priceLabel)
  local priceTo = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  priceTo:SetPoint("TOPLEFT", 306, -113)
  priceTo:SetText("–")
  styleFilterLabel(priceTo)

  local inStockCheck = createFilterCheck(398, -108, L["In stock"], "inStock")
  frame.filterInStock = inStockCheck
  frame.filterHasStats = hasStatsCheck

  local headerName = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  headerName:SetPoint("TOPLEFT", 52, -136)
  headerName:SetText(L["ITEM"])
  styleColumnHeader(headerName)
  local headerPrice = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  headerPrice:SetPoint("TOPRIGHT", -256, -136)
  headerPrice:SetText(L["PRICE"])
  styleColumnHeader(headerPrice)
  local headerMeta = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  headerMeta:SetPoint("TOPRIGHT", -114, -136)
  headerMeta:SetText(L["AGE / QTY"])
  styleColumnHeader(headerMeta)

  local listEdge = frame:CreateTexture(nil, "BACKGROUND")
  listEdge:SetPoint("TOPLEFT", 16, -148)
  listEdge:SetPoint("BOTTOMRIGHT", -48, 64)
  setColor(listEdge, STYLE.goldDim)
  local listCard = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
  listCard:SetPoint("TOPLEFT", 17, -149)
  listCard:SetPoint("BOTTOMRIGHT", -49, 65)
  setColor(listCard, STYLE.cardBg)

  local list = CreateFrame("Frame", nil, frame)
  list:SetPoint("TOPLEFT", 24, -152)
  list:SetSize(LIST_WIDTH, VISIBLE_ROWS * ROW_HEIGHT)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    scrollRows(self.browser, -delta * 3)
  end)
  self.browser.list = list

  local slider = CreateFrame("Slider", nil, frame)
  slider:SetOrientation("VERTICAL")
  slider:SetPoint("TOPLEFT", list, "TOPRIGHT", 10, 0)
  slider:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 10, 0)
  slider:SetWidth(16)
  local trackEdge = slider:CreateTexture(nil, "BACKGROUND")
  trackEdge:SetPoint("TOP", slider, "TOP", 0, 0)
  trackEdge:SetPoint("BOTTOM", slider, "BOTTOM", 0, 0)
  trackEdge:SetWidth(6)
  setColor(trackEdge, STYLE.goldDim)
  local track = slider:CreateTexture(nil, "BACKGROUND", nil, 1)
  track:SetPoint("TOP", slider, "TOP", 0, 0)
  track:SetPoint("BOTTOM", slider, "BOTTOM", 0, 0)
  track:SetWidth(4)
  setColor(track, STYLE.track)
  slider:SetThumbTexture(WHITE_TEXTURE)
  if type(slider.GetThumbTexture) == "function" then
    local thumb = slider:GetThumbTexture()
    if thumb then
      if thumb.SetSize then
        thumb:SetSize(10, 18)
      end
      thumb:SetVertexColor(STYLE.thumb[1], STYLE.thumb[2], STYLE.thumb[3], STYLE.thumb[4])
    end
  end
  slider:SetMinMaxValues(0, 1)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  slider:SetScript("OnValueChanged", function(_, value)
    if self.browser.updatingSlider then
      return
    end
    scrollRows(self.browser, math.floor(value + 0.5) - (self.browser.offset or 0))
  end)
  slider:Hide()
  self.browser.slider = slider

  local rows = {}
  local function createBrowserRow(index)
    local row = CreateFrame("Button", nil, list)
    row:SetSize(LIST_WIDTH, ROW_HEIGHT - 2)
    row:SetPoint("TOPLEFT", 0, -((index - 1) * ROW_HEIGHT))
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta)
      scrollRows(self.browser, -delta * 3)
    end)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetWidth(250)
    row.name:SetJustifyH("LEFT")
    row.name:SetTextColor(STYLE.cream[1], STYLE.cream[2], STYLE.cream[3])

    row.price = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.price:SetPoint("RIGHT", row, "RIGHT", -168, 0)
    row.price:SetJustifyH("RIGHT")
    row.price:SetTextColor(STYLE.goldBright[1], STYLE.goldBright[2], STYLE.goldBright[3])

    row.meta = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.meta:SetPoint("RIGHT", row, "RIGHT", -26, 0)
    row.meta:SetJustifyH("RIGHT")
    row.meta:SetTextColor(STYLE.rowMeta[1], STYLE.rowMeta[2], STYLE.rowMeta[3])

    row.alert = row:CreateTexture(nil, "OVERLAY")
    row.alert:SetSize(10, 10)
    row.alert:SetPoint("RIGHT", row, "RIGHT", -112, 0)
    row.alert:Hide()

    row.star = CreateFrame("Button", nil, row)
    row.star:SetSize(18, 18)
    row.star:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.star.icon = row.star:CreateTexture(nil, "ARTWORK")
    row.star.icon:SetSize(16, 16)
    row.star.icon:SetPoint("CENTER")
    row.star.text = row.star:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.star.text:SetPoint("CENTER")
    row.star.text:SetText("*")
    row.star.text:SetTextColor(STYLE.starOff[1], STYLE.starOff[2], STYLE.starOff[3])
    applyWatchIcon(row.star, false)
    row.star:SetScript("OnClick", function(button)
      local parent = button:GetParent()
      if parent.itemKey then
        local watched = TP:ToggleWatch(parent.itemKey)
        if watched ~= nil then
          applyWatchIcon(button, watched)
        end
      end
    end)
    row.star:SetScript("OnEnter", function(button)
      GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
      GameTooltip:AddLine(button:GetParent().itemKey and L["Toggle watchlist"] or L["Watchlist"])
      GameTooltip:AddLine(L["Click to watch or unwatch this item"], 0.8, 0.8, 0.8)
      GameTooltip:Show()
    end)
    row.star:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)

    local rowHover = row:CreateTexture(nil, "HIGHLIGHT")
    rowHover:SetPoint("TOPLEFT", 0, 0)
    rowHover:SetPoint("BOTTOMRIGHT", 0, 0)
    setColor(rowHover, STYLE.rowHover)
    row:SetHighlightTexture(rowHover)
    row:SetScript("OnEnter", function(button)
      if not button.itemID then
        return
      end
      GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(itemLink(button.itemID))
      local alert = TP.GetAlert and TP:GetAlert(button.itemKey)
      if alert then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(L["Alert: %s %s"], L[alert.dir],
          TP:MoneyText(alert.threshold)), 1, 0.82, 0.25)
        if alert.triggered then
          GameTooltip:AddLine(L["Triggered"], 1, 0.4, 0.4)
        end
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(button)
      if not button.itemID or not IsShiftKeyDown() then
        return
      end
      if ChatEdit_InsertLink then
        ChatEdit_InsertLink(itemLink(button.itemID))
      end
    end)
    rows[index] = row
    return row
  end
  for index = 1, VISIBLE_ROWS do
    createBrowserRow(index)
  end
  self.browser.rows = rows

  local bottomRule = frame:CreateTexture(nil, "ARTWORK")
  bottomRule:SetPoint("BOTTOMLEFT", 20, 38)
  bottomRule:SetPoint("BOTTOMRIGHT", -20, 38)
  bottomRule:SetHeight(1)
  setColor(bottomRule, STYLE.goldDim)

  local status = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  status:SetPoint("BOTTOMLEFT", 22, 16)
  status:SetPoint("BOTTOMRIGHT", -22, 16)
  status:SetJustifyH("LEFT")
  status:SetTextColor(STYLE.status[1], STYLE.status[2], STYLE.status[3])
  self.browser.status = status

  -- Companion warning banner ---------------------------------------------
  -- Sits in the footer strip between the list card (64 from bottom) and the
  -- bottom rule (38 from bottom), so none of the existing controls move.
  local warning = CreateFrame("Frame", nil, frame)
  warning:SetPoint("BOTTOMLEFT", 20, 40)
  warning:SetPoint("BOTTOMRIGHT", -20, 40)
  warning:SetHeight(22)
  warning:EnableMouse(true)

  local warningEdge = warning:CreateTexture(nil, "BACKGROUND")
  warningEdge:SetAllPoints()
  setColor(warningEdge, STYLE.warningBorder)
  local warningFill = warning:CreateTexture(nil, "BORDER")
  warningFill:SetPoint("TOPLEFT", 1, -1)
  warningFill:SetPoint("BOTTOMRIGHT", -1, 1)
  setColor(warningFill, STYLE.warningBg)

  local warningAccent = warning:CreateTexture(nil, "ARTWORK")
  warningAccent:SetSize(2, 12)
  warningAccent:SetPoint("LEFT", 6, 0)
  setColor(warningAccent, STYLE.warningAccent)

  local warningIcon = warning:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  warningIcon:SetPoint("LEFT", 13, 0)
  warningIcon:SetText("!")
  warningIcon:SetTextColor(STYLE.warningAccent[1], STYLE.warningAccent[2], STYLE.warningAccent[3])

  local warningText = warning:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  warningText:SetPoint("LEFT", 24, 0)
  warningText:SetWidth(530)
  warningText:SetJustifyH("LEFT")
  warningText:SetText(L["Companion not detected — live data, web login and sync disabled."])
  warningText:SetTextColor(STYLE.warningText[1], STYLE.warningText[2], STYLE.warningText[3])

  local warningClose = createGoldButton(warning, 18, 18, "X")
  warningClose:SetPoint("RIGHT", warning, "RIGHT", -3, 0)
  local warningCloseLabel = warningClose:GetFontString()
  if warningCloseLabel and warningCloseLabel.SetFontObject then
    warningCloseLabel:SetFontObject("GameFontNormalSmall")
  end
  warningClose:SetScript("OnClick", function()
    self:SetConfig("companionWarning", false)
    if self.UpdateCompanionWarning then
      self:UpdateCompanionWarning()
    end
    warning:Hide()
    if self.settings and self.settings.refresh then
      self.settings.refresh()
    end
  end)
  warningClose:SetScript("OnEnter", function(button)
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:AddLine(L["Disable companion warnings. Re-enable with /tradepost warning on or in Settings."], 0.85, 0.8, 0.65, true)
    GameTooltip:Show()
  end)
  warningClose:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  warning:SetScript("OnEnter", function(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine(L["Install and run the TradePost companion for live prices, web login, watchlist sync and metadata. /tradepost warning off disables this warning."], 0.85, 0.8, 0.65, true)
    GameTooltip:Show()
  end)
  warning:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  warning.text = warningText
  warning.icon = warningIcon
  warning.button = warningClose
  warning.close = warningClose
  warning:Hide()
  self.browser.companionWarning = warning
  frame.companionWarning = warning

  -- Typography / metrics ------------------------------------------------
  -- Expose the controls used by the typography mode tests and switch between
  -- normal (Auction House-sized) and compact (OneForAll plugin page) modes.
  frame.qualityButton = qualityButton
  frame.filterEdits = filterEdits
  frame.filterLabels = { ilvlLabel, ilvlTo, priceLabel, priceTo }
  frame.headers = { name = headerName, price = headerPrice, meta = headerMeta }
  frame.status = status
  frame.topRule = topRule
  frame.listEdge = listEdge
  frame.listCard = listCard
  frame.list = list
  frame.bottomRule = bottomRule
  frame.checkboxes = {
    fuzzy = fuzzyCheck,
    inStock = inStockCheck,
    hasStats = hasStatsCheck,
  }

  local function setFontObject(target, fontObject)
    if target and target.SetFontObject then
      -- Reapply the FontString's current color after changing the font object
      -- so state-specific colors (muted status, cream rows, gold labels) stay
      -- intact when switching between normal and compact typography.
      local r, g, b, a
      if target.GetTextColor then
        r, g, b, a = target:GetTextColor()
      end
      target:SetFontObject(fontObject)
      if r and target.SetTextColor then
        target:SetTextColor(r, g, b, a or 1)
      end
    end
  end

  local ui = {
    title = title,
    topRule = topRule,
    closeLabel = closeLabel,
    search = search,
    placeholder = placeholder,
    fuzzyCheck = fuzzyCheck,
    sortButton = sortButton,
    dirButton = dirButton,
    dirArrow = dirArrow,
    dirText = dirText,
    qualityButton = qualityButton,
    classButton = classButton,
    classMenu = classMenu,
    classSubmenu = classSubmenu,
    qualityMenu = qualityMenu,
    filterEdits = filterEdits,
    inStockCheck = inStockCheck,
    hasStatsCheck = hasStatsCheck,
    headerName = headerName,
    headerPrice = headerPrice,
    headerMeta = headerMeta,
    listEdge = listEdge,
    listCard = listCard,
    list = list,
    rows = rows,
    bottomRule = bottomRule,
    status = status,
    warning = warning,
    warningAccent = warningAccent,
    warningIcon = warningIcon,
    warningText = warningText,
    warningClose = warningClose,
    warningCloseLabel = warningCloseLabel,
    createBrowserRow = createBrowserRow,
  }

  local function applyTypography(mode, width, height)
    mode = normalizeBrowserMode(mode)
    -- Pull the control references from the single ui upvalue so this function
    -- stays under Lua 5.1's 60-upvalue limit.
    local title = ui.title
    local topRule = ui.topRule
    local closeLabel = ui.closeLabel
    local search = ui.search
    local placeholder = ui.placeholder
    local fuzzyCheck = ui.fuzzyCheck
    local sortButton = ui.sortButton
    local dirButton = ui.dirButton
    local dirArrow = ui.dirArrow
    local dirText = ui.dirText
    local qualityButton = ui.qualityButton
    local classButton = ui.classButton
    local classMenu = ui.classMenu
    local classSubmenu = ui.classSubmenu
    local qualityMenu = ui.qualityMenu
    local filterEdits = ui.filterEdits
    local inStockCheck = ui.inStockCheck
    local hasStatsCheck = ui.hasStatsCheck
    local headerName = ui.headerName
    local headerPrice = ui.headerPrice
    local headerMeta = ui.headerMeta
    local listEdge = ui.listEdge
    local listCard = ui.listCard
    local list = ui.list
    local rows = ui.rows
    local bottomRule = ui.bottomRule
    local status = ui.status
    local warning = ui.warning
    local warningAccent = ui.warningAccent
    local warningIcon = ui.warningIcon
    local warningText = ui.warningText
    local warningClose = ui.warningClose
    local warningCloseLabel = ui.warningCloseLabel
    local createBrowserRow = ui.createBrowserRow
    local fonts = TYPOGRAPHY[mode] or TYPOGRAPHY.normal
    local compact = mode == "compact"
    local ahtab = mode == "ahtab"

    local ahWidth, ahHeight, ahVisibleRows, ahListWidth
    if ahtab then
      local pw, ph = panelDimensions(browser.embeddedPanel)
      if not width or width <= 0 then
        width = pw > 0 and pw or browser.ahWidth or AH_TAB_DEFAULT_WIDTH
      end
      if not height or height <= 0 then
        height = ph > 0 and ph or browser.ahHeight or AH_TAB_DEFAULT_HEIGHT
      end
      ahWidth, ahHeight = width, height
      browser.ahWidth, browser.ahHeight = ahWidth, ahHeight
      local listArea = math.max(ROW_HEIGHT,
        ahHeight - AH_TAB_LIST_TOP - AH_TAB_LIST_BOTTOM)
      ahVisibleRows = math.max(1, math.floor(listArea / ROW_HEIGHT))
      ahListWidth = math.max(160, ahWidth - 64)
      while #rows < ahVisibleRows do
        createBrowserRow(#rows + 1)
      end
      browser.visibleRows = ahVisibleRows
      browser.layoutWidth = ahWidth
      browser.layoutHeight = ahHeight
    else
      browser.visibleRows = VISIBLE_ROWS
      browser.layoutWidth = BROWSER_WIDTH
      browser.layoutHeight = BROWSER_HEIGHT
    end

    setFontObject(title, fonts.title)
    setFontObject(closeLabel, fonts.close)
    setFontObject(search, fonts.edit)
    setFontObject(placeholder, fonts.placeholder)
    for _, checkbox in ipairs({ fuzzyCheck, hasStatsCheck, inStockCheck }) do
      setFontObject(checkbox.Text, fonts.checkbox)
    end
    setFontObject(sortButton:GetFontString(), fonts.button)
    setFontObject(dirButton:GetFontString(), fonts.button)
    setFontObject(qualityButton:GetFontString(), fonts.button)
    setFontObject(classButton:GetFontString(), fonts.button)
    for _, edit in ipairs(filterEdits) do
      setFontObject(edit, fonts.edit)
    end
    for _, label in ipairs(frame.filterLabels) do
      setFontObject(label, fonts.filterLabel)
    end
    for _, label in ipairs({ headerName, headerPrice, headerMeta }) do
      setFontObject(label, fonts.header)
    end
    local menuRowHeight = compact and MENU_ROW_HEIGHT or NORMAL_MENU_ROW_HEIGHT
    local menuSpecs = {
      { menu = qualityMenu, width = compact and QUALITY_MENU_WIDTH or NORMAL_QUALITY_MENU_WIDTH },
      { menu = classMenu, width = compact and CLASS_MENU_WIDTH or NORMAL_CLASS_MENU_WIDTH },
      { menu = classSubmenu, width = compact and SUBCLASS_MENU_WIDTH or NORMAL_SUBCLASS_MENU_WIDTH },
    }
    for _, spec in ipairs(menuSpecs) do
      local menu = spec.menu
      menu.fontObject = fonts.menu
      menu.width = spec.width
      menu.rowHeight = menuRowHeight
      menu:SetWidth(spec.width)
      for index, row in ipairs(menu.rows or {}) do
        row:SetSize(spec.width - 2, menuRowHeight)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", 1,
          -(MENU_PAD + (index - 1) * menuRowHeight))
        setFontObject(row.text, fonts.menu)
        setFontObject(row.arrow, fonts.menu)
      end
      local count = menu.items and #menu.items or 0
      menu:SetHeight(MENU_PAD * 2 + count * menuRowHeight)
    end
    for index, row in ipairs(rows) do
      setFontObject(row.name, fonts.rowName)
      setFontObject(row.price, fonts.rowPrice)
      setFontObject(row.meta, fonts.rowMeta)
      setSingleLine(row.name, not compact)
      setSingleLine(row.price, not compact)
      setSingleLine(row.meta, not compact)
      if row.star then
        setFontObject(row.star.text, fonts.rowStar)
        if row.star.SetSize then
          local starSize = compact and 18 or 20
          row.star:SetSize(starSize, starSize)
        end
      end
      if row.alert then
        row.alert:ClearAllPoints()
        row.alert:SetPoint("RIGHT", row, "RIGHT", compact and -112 or -140, 0)
      end
      if ahtab then
        if row.name and row.name.SetWidth then
          row.name:SetWidth(math.max(160, ahListWidth - 346))
        end
        if index > ahVisibleRows then
          row:Hide()
          row.itemID = nil
          row.itemKey = nil
        end
      else
        if row.name and row.name.SetWidth then
          row.name:SetWidth(compact and 250 or 220)
        end
        if index > VISIBLE_ROWS then
          row:Hide()
          row.itemID = nil
          row.itemKey = nil
        end
      end
    end
    setFontObject(status, fonts.status)
    setFontObject(warningIcon, fonts.warning)
    setFontObject(warningText, fonts.warning)
    setFontObject(warningCloseLabel, fonts.warningClose)
    setSingleLine(status, not compact)
    setSingleLine(warningText, not compact)

    local menuTopY = -104
    local classButtonX

    if not ahtab then
      -- Standalone (normal) and OneForAll (compact) 640x640 geometry.
      title:Show()
      topRule:Show()
      local headerY = compact and -136 or -130

      search:ClearAllPoints()
      search:SetPoint("TOPLEFT", 20, -48)
      search:SetSize(300, 26)
      fuzzyCheck:ClearAllPoints()
      fuzzyCheck:SetPoint("TOPLEFT", 330, -52)

      sortButton:ClearAllPoints()
      sortButton:SetPoint("TOPRIGHT", compact and -78 or -88, -49)
      sortButton:SetSize(compact and 104 or 150, 24)

      dirButton:ClearAllPoints()
      dirButton:SetPoint("TOPRIGHT", -20, -49)
      dirButton:SetSize(compact and 52 or 62, 24)

      if dirArrow then
        dirArrow:ClearAllPoints()
        dirArrow:SetPoint("LEFT", dirButton, "LEFT", compact and 9 or 8, 0)
      end
      if dirText then
        dirText:ClearAllPoints()
        dirText:SetPoint("CENTER", dirButton, "CENTER", compact and 5 or 6, 0)
      end

      qualityButton:ClearAllPoints()
      qualityButton:SetPoint("TOPLEFT", 20, -80)
      qualityButton:SetSize(compact and 140 or 190, 22)

      classButtonX = compact and 166 or 218
      classButton:ClearAllPoints()
      classButton:SetPoint("TOPLEFT", classButtonX, -80)
      classButton:SetSize(compact and 318 or 402, 22)

      local editLayout = compact and {
        { 52, -110, 48, 20 },
        { 118, -110, 48, 20 },
        { 236, -110, 66, 20 },
        { 320, -110, 66, 20 },
      } or {
        { 50, -106, 44, 22 },
        { 112, -106, 44, 22 },
        { 236, -106, 60, 22 },
        { 314, -106, 60, 22 },
      }
      for index, edit in ipairs(filterEdits) do
        local layout = editLayout[index]
        if layout then
          edit:ClearAllPoints()
          edit:SetPoint("TOPLEFT", layout[1], layout[2])
          edit:SetSize(layout[3], layout[4])
        end
      end

      local labelLayout = compact and {
        { 20, -113 },
        { 105, -113 },
        { 176, -113 },
        { 306, -113 },
      } or {
        { 20, -108 },
        { 98, -108 },
        { 164, -108 },
        { 300, -108 },
      }
      for index, label in ipairs(frame.filterLabels) do
        local layout = labelLayout[index]
        if layout then
          label:ClearAllPoints()
          label:SetPoint("TOPLEFT", layout[1], layout[2])
        end
      end

      headerName:ClearAllPoints()
      headerName:SetPoint("TOPLEFT", 52, headerY)
      headerPrice:ClearAllPoints()
      headerPrice:SetPoint("TOPRIGHT", -256, headerY)
      headerMeta:ClearAllPoints()
      headerMeta:SetPoint("TOPRIGHT", -114, headerY)

      inStockCheck:ClearAllPoints()
      inStockCheck:SetPoint("TOPLEFT", compact and 398 or 392, -108)
      hasStatsCheck:ClearAllPoints()
      hasStatsCheck:SetPoint("TOPLEFT", compact and 492 or 505, compact and -78 or -108)

      listEdge:ClearAllPoints()
      listEdge:SetPoint("TOPLEFT", 16, -148)
      listEdge:SetPoint("BOTTOMRIGHT", -48, 64)
      listCard:ClearAllPoints()
      listCard:SetPoint("TOPLEFT", 17, -149)
      listCard:SetPoint("BOTTOMRIGHT", -49, 65)
      list:ClearAllPoints()
      list:SetPoint("TOPLEFT", 24, -152)
      list:SetSize(LIST_WIDTH, VISIBLE_ROWS * ROW_HEIGHT)
      for index, row in ipairs(rows) do
        row:SetSize(LIST_WIDTH, ROW_HEIGHT - 2)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -((index - 1) * ROW_HEIGHT))
      end

      bottomRule:ClearAllPoints()
      bottomRule:SetPoint("BOTTOMLEFT", 20, 38)
      bottomRule:SetPoint("BOTTOMRIGHT", -20, 38)

      status:ClearAllPoints()
      status:SetPoint("BOTTOMLEFT", 22, 16)
      status:SetPoint("BOTTOMRIGHT", -22, 16)

      warning:ClearAllPoints()
      warning:SetPoint("BOTTOMLEFT", 20, 40)
      warning:SetPoint("BOTTOMRIGHT", -20, 40)
      warning:SetHeight(compact and 22 or 24)
      warningText:SetWidth(530)
      if warningAccent and warningAccent.SetHeight then
        warningAccent:SetHeight(compact and 12 or 14)
      end
      warningClose:SetSize(compact and 18 or 20, compact and 18 or 20)
    else
      -- TradePost Auction House tab: full-panel responsive layout.
      title:Hide()
      topRule:Hide()
      local margin = AH_TAB_MARGIN
      local rightGroupWidth = 170 + 6 + 62
      local searchW = math.max(160,
        math.min(360, ahWidth - margin * 2 - rightGroupWidth - 10 - 96))

      search:ClearAllPoints()
      search:SetPoint("TOPLEFT", margin, -8)
      search:SetSize(searchW, 26)
      fuzzyCheck:ClearAllPoints()
      fuzzyCheck:SetPoint("TOPLEFT", margin + searchW + 10, -14)

      sortButton:ClearAllPoints()
      sortButton:SetPoint("TOPRIGHT", -(margin + 62 + 6), -9)
      sortButton:SetSize(170, 24)
      dirButton:ClearAllPoints()
      dirButton:SetPoint("TOPRIGHT", -margin, -9)
      dirButton:SetSize(62, 24)
      if dirArrow then
        dirArrow:ClearAllPoints()
        dirArrow:SetPoint("LEFT", dirButton, "LEFT", 8, 0)
      end
      if dirText then
        dirText:ClearAllPoints()
        dirText:SetPoint("CENTER", dirButton, "CENTER", 6, 0)
      end

      local buttonRowW = ahWidth - margin * 2
      local qualityW = math.max(160, math.min(260, math.floor(buttonRowW * 0.28)))
      local classW = math.max(180, buttonRowW - qualityW - 8)
      qualityButton:ClearAllPoints()
      qualityButton:SetPoint("TOPLEFT", margin, -38)
      qualityButton:SetSize(qualityW, 22)
      classButtonX = margin + qualityW + 8
      classButton:ClearAllPoints()
      classButton:SetPoint("TOPLEFT", classButtonX, -38)
      classButton:SetSize(classW, 22)

      local editLayout = {
        { margin + 30, -64, 44, 22 },
        { margin + 92, -64, 44, 22 },
        { margin + 216, -64, 60, 22 },
        { margin + 294, -64, 60, 22 },
      }
      for index, edit in ipairs(filterEdits) do
        local layout = editLayout[index]
        if layout then
          edit:ClearAllPoints()
          edit:SetPoint("TOPLEFT", layout[1], layout[2])
          edit:SetSize(layout[3], layout[4])
        end
      end
      local labelLayout = {
        { margin, -66 },
        { margin + 78, -66 },
        { margin + 144, -66 },
        { margin + 280, -66 },
      }
      for index, label in ipairs(frame.filterLabels) do
        local layout = labelLayout[index]
        if layout then
          label:ClearAllPoints()
          label:SetPoint("TOPLEFT", layout[1], layout[2])
        end
      end
      local inStockX = math.max(margin + 372, ahWidth - margin - 112 - 116)
      local hasStatsX = inStockX + 116
      inStockCheck:ClearAllPoints()
      inStockCheck:SetPoint("TOPLEFT", inStockX, -66)
      hasStatsCheck:ClearAllPoints()
      hasStatsCheck:SetPoint("TOPLEFT", hasStatsX, -66)

      local headerY = -88
      headerName:ClearAllPoints()
      headerName:SetPoint("TOPLEFT", 42, headerY)
      headerPrice:ClearAllPoints()
      headerPrice:SetPoint("TOPRIGHT", -216, headerY)
      headerMeta:ClearAllPoints()
      headerMeta:SetPoint("TOPRIGHT", -74, headerY)

      local listLeft = 16
      local listTop = AH_TAB_LIST_TOP
      local listArea = math.max(ROW_HEIGHT, ahHeight - listTop - AH_TAB_LIST_BOTTOM)
      listEdge:ClearAllPoints()
      listEdge:SetPoint("TOPLEFT", 8, -(listTop - 4))
      listEdge:SetPoint("BOTTOMRIGHT", -8, AH_TAB_LIST_BOTTOM - 8)
      listCard:ClearAllPoints()
      listCard:SetPoint("TOPLEFT", 9, -(listTop - 3))
      listCard:SetPoint("BOTTOMRIGHT", -9, AH_TAB_LIST_BOTTOM - 7)
      list:ClearAllPoints()
      list:SetPoint("TOPLEFT", listLeft, -listTop)
      list:SetSize(ahListWidth, listArea)
      for index, row in ipairs(rows) do
        row:SetSize(ahListWidth, ROW_HEIGHT - 2)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -((index - 1) * ROW_HEIGHT))
      end

      bottomRule:ClearAllPoints()
      bottomRule:SetPoint("BOTTOMLEFT", margin, AH_TAB_FOOTER_RULE)
      bottomRule:SetPoint("BOTTOMRIGHT", -margin, AH_TAB_FOOTER_RULE)

      status:ClearAllPoints()
      status:SetPoint("BOTTOMLEFT", margin + 2, AH_TAB_STATUS_BOTTOM)
      status:SetPoint("BOTTOMRIGHT", -(margin + 2), AH_TAB_STATUS_BOTTOM)

      warning:ClearAllPoints()
      warning:SetPoint("BOTTOMLEFT", margin, AH_TAB_WARNING_BOTTOM)
      warning:SetPoint("BOTTOMRIGHT", -margin, AH_TAB_WARNING_BOTTOM)
      warning:SetHeight(24)
      warningText:SetWidth(math.max(200, ahWidth - margin * 2 - 55))
      if warningAccent and warningAccent.SetHeight then
        warningAccent:SetHeight(14)
      end
      warningClose:SetSize(20, 20)

      menuTopY = -62 -- classButton y -38, height 22, 2 px gap
    end

    browser.classButtonX = classButtonX
    browser.menuTopY = menuTopY
    browser.typographyMode = mode
    frame.typographyMode = mode
  end
  browser.applyTypography = applyTypography
  self:SetBrowserTypography("normal")

  setUISpecialFrame("TradePostBrowser", true)
  self.browser.frame:Hide()
  if self.CheckCompanion then
    self:CheckCompanion()
  elseif self.UpdateCompanionWarning then
    self:UpdateCompanionWarning()
  end
  return frame
end

-- Switch the browser between normal standalone typography, the full-panel
-- Auction House tab layout, and the compact OneForAll plugin page look.
function TP:SetBrowserTypography(mode, width, height)
  local browser = self.browser
  if not browser or not browser.frame then
    return nil
  end
  mode = normalizeBrowserMode(mode)
  if browser.applyTypography then
    browser.applyTypography(mode, width, height)
  else
    browser.typographyMode = mode
    browser.frame.typographyMode = mode
  end
  return mode
end

-- Layout the browser inside a host panel. The Auction House tab fills the
-- panel at scale 1; OneForAll and the generic embedded path keep the 640x640
-- design scaled down to fit.
function TP:LayoutEmbeddedBrowser(panel)
  local browser = self.browser
  local frame = browser and browser.frame
  if not frame or not panel or browser.embeddedPanel ~= panel then
    return
  end
  local width, height = panelDimensions(panel)
  if browser.typographyMode == "ahtab" then
    if width <= 0 then
      width = browser.ahWidth or AH_TAB_DEFAULT_WIDTH
    end
    if height <= 0 then
      height = browser.ahHeight or AH_TAB_DEFAULT_HEIGHT
    end
    frame:SetParent(panel)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    frame:SetSize(width, height)
    frame:SetScale(1)
    if browser.applyTypography then
      browser.applyTypography("ahtab", width, height)
    end
    if frame:IsShown() and self.RefreshBrowser then
      self:RefreshBrowser()
    end
    return
  end
  local scale = 1
  if width and width > 0 then
    scale = math.min(scale, width / BROWSER_WIDTH)
  end
  if height and height > 0 then
    scale = math.min(scale, height / BROWSER_HEIGHT)
  end
  if scale <= 0 then
    scale = 1
  end
  frame:SetParent(panel)
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", panel, "CENTER", 0, 0)
  frame:SetSize(BROWSER_WIDTH, BROWSER_HEIGHT)
  frame:SetScale(scale)
end

function TP:EmbedBrowser(panel, mode)
  local browser = self.browser
  local frame = browser and browser.frame
  if not frame or not panel then
    return frame
  end
  mode = normalizeBrowserMode(mode)
  browser.embeddedPanel = panel
  local width, height = panelDimensions(panel)
  self:SetBrowserTypography(mode, width, height)
  if browser.hideMenus then
    browser.hideMenus()
  end
  frame:SetParent(panel)
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", panel, "CENTER", 0, 0)
  frame:SetSize(BROWSER_WIDTH, BROWSER_HEIGHT)
  frame:SetBackdrop(nil)
  if frame.close then
    frame.close:Hide()
  end
  frame:SetMovable(false)
  frame:SetScript("OnDragStart", nil)
  frame:SetScript("OnDragStop", nil)
  if type(frame.RegisterForDrag) == "function" then
    frame:RegisterForDrag()
  end
  frame:EnableMouse(false)
  frame:SetClampedToScreen(false)
  setUISpecialFrame("TradePostBrowser", false)
  self:LayoutEmbeddedBrowser(panel)
  frame:Show()
  return frame
end

function TP:UnembedBrowser()
  local browser = self.browser
  local frame = browser and browser.frame
  if not frame then
    return frame
  end
  browser.embeddedPanel = nil
  self:SetBrowserTypography("normal")
  if browser.hideMenus then
    browser.hideMenus()
  end
  frame:SetParent(UIParent)
  frame:ClearAllPoints()
  frame:SetPoint("CENTER")
  frame:SetSize(BROWSER_WIDTH, BROWSER_HEIGHT)
  frame:SetScale(1)
  applyStandaloneBackdrop(frame)
  if frame.close then
    frame.close:Show()
  end
  frame:SetMovable(true)
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  if type(frame.RegisterForDrag) == "function" then
    frame:RegisterForDrag("LeftButton")
  end
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  setUISpecialFrame("TradePostBrowser", true)
  return frame
end

function TP:CreateOneForAllBrowser(panel)
  local frame = self:CreateBrowser()
  if not panel then
    return frame
  end
  self.browser.oneForAllPanel = panel

  local function refresh()
    self:UpdateMarket()
    self:BuildBrowserData()
    self:EmbedBrowser(panel, "compact")
    self:RefreshBrowser()
  end

  panel:SetScript("OnShow", function()
    refresh()
  end)
  panel:SetScript("OnSizeChanged", function()
    self:LayoutEmbeddedBrowser(panel)
  end)
  panel:SetScript("OnHide", function()
    if self.browser and self.browser.embeddedPanel == panel and self.browser.frame then
      self.browser.frame:Hide()
    end
  end)
  if type(panel.IsShown) == "function" and panel:IsShown() then
    refresh()
  end
  return frame
end

function TP:ToggleBrowser()
  local frame = self:CreateBrowser()
  if self.browser.embeddedPanel then
    self:UnembedBrowser()
    self:UpdateMarket()
    frame:Show()
    self:BuildBrowserData()
    self:RefreshBrowser()
    return
  end
  if frame:IsShown() then
    frame:Hide()
    return
  end
  self:UpdateMarket()
  frame:Show()
  self:BuildBrowserData()
  self:RefreshBrowser()
end

local MINIMAP_DEFAULT_ANGLE = 225

-- Cursor angle around the minimap centre. Only the angle is used, so the
-- result is safe across minimap/UI scale differences.
local function minimapAngleFromCursor()
  if not Minimap or not Minimap.GetCenter then
    return nil
  end
  local mx, my = Minimap:GetCenter()
  local scale = Minimap:GetEffectiveScale()
  if not mx or not my or not scale or scale == 0 then
    return nil
  end
  local x, y = GetCursorPosition()
  if not x or not y then
    return nil
  end
  x, y = x / scale, y / scale
  local atan2 = math.atan2
  if not atan2 then
    atan2 = function(py, px)
      if px > 0 then
        return math.atan(py / px)
      elseif px < 0 and py >= 0 then
        return math.atan(py / px) + math.pi
      elseif px < 0 then
        return math.atan(py / px) - math.pi
      elseif py > 0 then
        return math.pi / 2
      elseif py < 0 then
        return -math.pi / 2
      end
      return 0
    end
  end
  return math.deg(atan2(y - my, x - mx))
end

function TP:MinimapRadius()
  local width = Minimap and Minimap.GetWidth and Minimap:GetWidth() or 140
  return width / 2 + 10
end

function TP:PlaceMinimapButton(angle)
  local button = self.minimapButton
  if not button or not Minimap then
    return
  end
  if angle == nil then
    angle = tonumber(self.config and self.config.minimapAngle) or MINIMAP_DEFAULT_ANGLE
  end
  local radians = math.rad(angle)
  local radius = self:MinimapRadius()
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER",
    math.cos(radians) * radius, math.sin(radians) * radius)
end

function TP:SetMinimapVisible(show)
  show = show and true or false
  self:SetConfig("minimap", show)
  local button = self.minimapButton
  if button then
    if show then
      self:PlaceMinimapButton()
      button:Show()
    else
      button:Hide()
      if GameTooltip then
        GameTooltip:Hide()
      end
    end
  end
  if self.settings and self.settings.refresh then
    self.settings.refresh()
  end
end

function TP:ToggleMinimap()
  local show = not (self.config and self.config.minimap)
  self:SetMinimapVisible(show)
  if show then
    self:Print(L["minimap button shown"])
  else
    self:Print(L["minimap button hidden; /tradepost minimap shows it again"])
  end
end

function TP:CreateMinimapButton()
  if self.minimapButton or not Minimap then
    return
  end
  local button = CreateFrame("Button", "TradePostMinimapButton", Minimap)
  button:SetSize(28, 28)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(Minimap:GetFrameLevel() + 5)
  button:SetNormalTexture("Interface\\AddOns\\TradePost\\Media\\icon")
  button:SetHighlightTexture("Interface\\AddOns\\TradePost\\Media\\highlight", "ADD")
  local icon = button:GetNormalTexture()
  if icon then
    icon:SetTexCoord(0, 1, 0, 1)
  end

  self.minimapButton = button
  self:PlaceMinimapButton()

  local dragging = false
  local suppressUntil = 0

  local function updateDrag()
    local angle = minimapAngleFromCursor()
    if angle ~= nil then
      TP:PlaceMinimapButton(angle)
    end
  end

  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")

  button:SetScript("OnDragStart", function()
    if not IsShiftKeyDown() then
      return
    end
    dragging = true
    -- A drag ends with a button release; swallow the click that follows it.
    suppressUntil = GetTime() + 0.25
    if GameTooltip then
      GameTooltip:Hide()
    end
    button:SetScript("OnUpdate", updateDrag)
    updateDrag()
  end)

  button:SetScript("OnDragStop", function()
    if not dragging then
      return
    end
    dragging = false
    button:SetScript("OnUpdate", nil)
    local angle = minimapAngleFromCursor()
    if angle ~= nil then
      angle = angle % 360
      TP:SetConfig("minimapAngle", math.floor(angle * 10 + 0.5) / 10)
    end
    TP:PlaceMinimapButton()
  end)

  button:SetScript("OnClick", function(_, mouseButton)
    if GetTime() < suppressUntil then
      suppressUntil = 0
      return
    end
    if IsShiftKeyDown() then
      if mouseButton == "RightButton" then
        TP:SetMinimapVisible(false)
        TP:Print(L["minimap button hidden; /tradepost minimap or the addon settings bring it back"])
      end
      return
    end
    if mouseButton == "RightButton" then
      TP:OpenSettings()
    else
      TP:ToggleBrowser()
    end
  end)

  button:SetScript("OnEnter", function(btn)
    GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
    GameTooltip:AddLine("TradePost")
    GameTooltip:AddLine(L["Left click: browse auction prices"], 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L["Right click: open settings"], 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L["Shift + drag: move around the minimap"], 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L["Shift + right click: hide the button"], 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  if TP.config and TP.config.minimap == false then
    button:Hide()
  end
end

local init = CreateFrame("Frame")
init:RegisterEvent("PLAYER_LOGIN")
init:SetScript("OnEvent", function()
  TP:CreateMinimapButton()
end)
