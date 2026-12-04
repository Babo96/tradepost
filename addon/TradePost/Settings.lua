local ADDON, TP = ...

local PANEL_WIDTH = 620
local PANEL_HEIGHT = 500
local HOUSE_LABELS = {
  auto = "Auto",
  alliance = "Alliance",
  horde = "Horde",
  neutral = "Neutral",
}

local function ageText(timestamp)
  if not timestamp or timestamp <= 0 then
    return "never"
  end
  local seconds = math.max(0, time() - timestamp)
  if seconds < 60 then
    return string.format("%ds ago", seconds)
  elseif seconds < 3600 then
    return string.format("%dm ago", math.floor(seconds / 60))
  elseif seconds < 86400 then
    return string.format("%dh ago", math.floor(seconds / 3600))
  end
  return string.format("%dd ago", math.floor(seconds / 86400))
end

local function addTooltip(frame, title, text, command)
  frame:SetScript("OnEnter", function(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title or "", 1, 1, 1)
    if text then
      GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true)
    end
    if command then
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine("|cff33ff99Command:|r " .. command, 0.7, 0.9, 0.8, true)
    end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

local function createCheckbox(parent, x, y, label, key, tooltip, onChange, command)
  local checkbox = CreateFrame("CheckButton", nil, parent, "InterfaceOptionsCheckButtonTemplate")
  checkbox:SetPoint("TOPLEFT", x, y)
  checkbox.Text:SetText(label)
  if tooltip then
    addTooltip(checkbox, label, tooltip, command)
  end
  checkbox:SetScript("OnClick", function(button)
    local value = button:GetChecked() and true or false
    TP:SetConfig(key, value)
    if onChange then
      onChange(value)
    end
    if TP.settings then
      TP.settings.refresh()
    end
  end)
  return checkbox
end

local function createButton(parent, x, y, width, label, tooltip, onClick, command)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width, 24)
  button:SetPoint("TOPLEFT", x, y)
  button:SetText(label)
  button:SetScript("OnClick", onClick)
  if tooltip then
    addTooltip(button, label, tooltip, command)
  end
  return button
end

-- Admin checkbox: enabling is destructive/large enough that it must be
-- confirmed first. Unchecking turns the backfill off immediately.
local function createAdminCheckbox(parent, x, y, label, tooltip, onEnable, command)
  local checkbox = CreateFrame("CheckButton", nil, parent, "InterfaceOptionsCheckButtonTemplate")
  checkbox:SetPoint("TOPLEFT", x, y)
  checkbox.Text:SetText(label)
  if tooltip then
    addTooltip(checkbox, label, tooltip, command)
  end
  checkbox:SetScript("OnClick", function(button)
    local value = button:GetChecked() and true or false
    if value then
      if TP.config and TP.config.adminFullSync then
        if onEnable then
          onEnable()
        end
      else
        button:SetChecked(false)
        if StaticPopup_Show then
          StaticPopup_Show("TRADEPOST_CONFIRM_ADMIN")
        else
          TP:Print("admin full sync must be enabled from the settings panel")
        end
      end
    else
      TP:SetConfig("adminFullSync", false)
      if TP.MetaStop then
        TP:MetaStop()
      end
    end
    if TP.settings then
      TP.settings.refresh()
    end
  end)
  return checkbox
end

local function addSliderTrack(slider)
  local track = slider:CreateTexture(nil, "BACKGROUND")
  track:SetColorTexture(0.04, 0.05, 0.07, 0.95)
  track:SetPoint("LEFT", slider, "LEFT", 2, 0)
  track:SetPoint("RIGHT", slider, "RIGHT", -2, 0)
  track:SetHeight(10)

  local top = slider:CreateTexture(nil, "BORDER")
  top:SetColorTexture(0.28, 0.31, 0.37, 1)
  top:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 1)
  top:SetPoint("TOPRIGHT", track, "TOPRIGHT", 0, 1)
  top:SetHeight(1)

  local bottom = slider:CreateTexture(nil, "BORDER")
  bottom:SetColorTexture(0.28, 0.31, 0.37, 1)
  bottom:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 0, -1)
  bottom:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", 0, -1)
  bottom:SetHeight(1)

  local thumb = slider:GetThumbTexture()
  local thumbWidth = (thumb and thumb:GetWidth()) or 0
  if thumbWidth <= 0 then
    thumbWidth = 16
  end

  local fill = slider:CreateTexture(nil, "ARTWORK")
  fill:SetColorTexture(0.62, 0.48, 0.16, 0.35)
  fill:SetPoint("LEFT", track, "LEFT", thumbWidth / 2, 0)
  fill:SetHeight(10)
  fill:SetWidth(0)

  local function update()
    local min, max = slider:GetMinMaxValues()
    local value = slider:GetValue() or min or 0
    local width = track:GetWidth() or 0
    local fraction = 0
    if min and max and max > min then
      fraction = (value - min) / (max - min)
    end
    if fraction < 0 then
      fraction = 0
    elseif fraction > 1 then
      fraction = 1
    end
    -- The thumb centre travels over (width - thumbWidth); the fill must end
    -- exactly at that centre instead of running to the track edge.
    local usable = math.max(0, width - thumbWidth)
    fill:SetWidth(math.max(0, usable * fraction))
  end

  slider:HookScript("OnValueChanged", update)
  slider:HookScript("OnShow", update)
  slider:HookScript("OnSizeChanged", update)
  update()
end

local function createPanel()
  local panel = CreateFrame("Frame", "TradePostSettingsPanel", UIParent)
  panel.name = "TradePost"
  panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)

  local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -6)
  scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -26, 6)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(PANEL_WIDTH - 34, 720)
  scroll:SetScrollChild(content)

  local settings = {
    panel = panel,
    scroll = scroll,
    content = content,
    controls = {},
    houseButtons = {},
    crowdButtons = {},
    refreshing = false,
  }

  local refresh -- forward declaration

  local y = -16
  settings.controls.tooltips = createCheckbox(content, 20, y, "Price tooltips", "tooltips",
    "Show TradePost prices in item tooltips.", nil, "/tradepost tooltips on|off")
  settings.controls.showAge = createCheckbox(content, 320, y, "Show price age", "showAge",
    "Append how old the price data is.", nil, "/tradepost age on|off")

  y = y - 28
  settings.controls.showSupply = createCheckbox(content, 20, y, "Show supply", "showSupply",
    "Append the total quantity listed on the auction house.", nil, "/tradepost supply on|off")
  settings.controls.debug = createCheckbox(content, 320, y, "Debug output", "debug",
    "Print extra diagnostics to the chat frame.", nil, "/tradepost debug (toggles)")

  y = y - 28
  settings.controls.tooltipTrend = createCheckbox(content, 20, y, "Tooltip trend", "tooltipTrend",
    "Append the 24h price change to item tooltips when a previous day's price is known.",
    nil, "/tradepost trend on|off")

  y = y - 28
  settings.controls.ring = createCheckbox(content, 20, y, "Live data ring", "ring",
    "Load crowd-sourced live price snapshots from the TradePost_Data slots. Requires the companion.",
    function(value)
      if value then
        TP:InitRing()
      end
    end, "/tradepost ring on|off")
  settings.controls.auctionatorBridge = createCheckbox(content, 320, y, "Auctionator bridge", "auctionatorBridge",
    "Replace Auctionator's displayed prices with TradePost prices.",
    function(value)
      if value then
        TP:InitBridge()
      elseif TP.bridge then
        TP:BridgeOff()
      end
    end, "/tradepost bridge on|off")

  y = y - 28
  settings.controls.auctionatorFavourites = createCheckbox(content, 20, y, "Auctionator favourites sync",
    "auctionatorFavourites",
    "Mirror Auctionator favourites into the TradePost watchlist.",
    function(value)
      if value then
        TP:SyncAuctionatorFavourites(true)
      end
    end, "/tradepost favourites on|off")
  settings.controls.minimap = createCheckbox(content, 320, y, "Minimap button", "minimap",
    "Show the TradePost button on the minimap. Shift-drag moves it; shift-right-click hides it.",
    function(value)
      TP:SetMinimapVisible(value)
    end, "/tradepost minimap on|off")

  settings.controls.backupScan = createCheckbox(content, 470, y, "Backup scan", "backupScan",
    "Opt-in: crawl browse pages in parallel with a full scan. Only stored when the full scan fails.",
    nil, "/tradepost backup on|off")

  -- Two compact rows: ring slots and scan share side by side, so the panel
  -- stays inside the options window.
  y = y - 34
  local sliderLabel = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  sliderLabel:SetPoint("TOPLEFT", 20, y)
  sliderLabel:SetText("Ring slots")
  settings.sliderLabel = sliderLabel

  local shareLabel = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  shareLabel:SetPoint("TOPLEFT", 320, y)
  shareLabel:SetText("Scan share: " .. TP:ScanShareLabel(TP:ScanShare()))
  settings.shareLabel = shareLabel

  y = y - 22
  local slider = CreateFrame("Slider", nil, content)
  slider:SetOrientation("HORIZONTAL")
  slider:SetPoint("TOPLEFT", 20, y)
  slider:SetSize(260, 16)
  slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  slider:SetMinMaxValues(8, 128)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  slider:SetScript("OnValueChanged", function(_, value)
    value = math.floor(value + 0.5)
    if settings.refreshing or settings.updatingSlider then
      return
    end
    TP:SetConfig("ringSlots", value)
    sliderLabel:SetText("Ring slots: " .. value)
    if TP.ring then
      TP.ring.lastWindow = nil
      TP.ring.lastSeq = 0
    end
  end)
  addTooltip(slider, "Ring slots",
    "Number of TradePost_Data ring slots. Changing it requires a /reload to reset loaded slots.",
    "/tradepost ring count N")
  settings.slider = slider
  addSliderTrack(slider)

  local shareSlider = CreateFrame("Slider", nil, content)
  shareSlider:SetOrientation("HORIZONTAL")
  shareSlider:SetPoint("TOPLEFT", 320, y)
  shareSlider:SetSize(260, 16)
  shareSlider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  -- Right end is the full scan, left end 1/1000 (the user-facing "biggest"
  -- selection on the right). The config always stores the denominator.
  local sliderShares = { 1000, 100, 50, 20, 10, 5, 2, 1 }
  settings.sliderShares = sliderShares
  shareSlider:SetMinMaxValues(1, #sliderShares)
  shareSlider:SetValueStep(1)
  shareSlider:SetObeyStepOnDrag(true)
  shareSlider:SetScript("OnValueChanged", function(_, value)
    if settings.refreshing then
      return
    end
    local index = math.floor(value + 0.5)
    if index < 1 then
      index = 1
    elseif index > #sliderShares then
      index = #sliderShares
    end
    local share = sliderShares[index]
    TP:SetConfig("scanShare", share)
    TP:SetConfig("scanShareManual", true)
    shareLabel:SetText("Scan share: " .. TP:ScanShareLabel(share) .. " (manual)")
  end)
  addTooltip(shareSlider, "Scan share",
    "Right end: full scan through C_AuctionHouse.ReplicateItems. Moving left reads a weighted " ..
    "browse slice: units come from the local/central item counts, large classes are split into " ..
    "subclasses, and every shard covers roughly the same number of keys. The server suggests a " ..
    "share from the active players; moving the slider overrides it. Use /tradepost share auto " ..
    "to follow the server again.",
    "/tradepost share N|auto")
  settings.shareSlider = shareSlider
  addSliderTrack(shareSlider)

  local suggestionLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  suggestionLabel:SetPoint("TOPLEFT", 320, y - 26)
  settings.suggestionLabel = suggestionLabel

  y = y - 64
  local houseLabel = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  houseLabel:SetPoint("TOPLEFT", 20, y)
  houseLabel:SetText("Auction house override")
  settings.houseLabel = houseLabel

  y = y - 24
  local houseOrder = { "auto", "alliance", "horde", "neutral" }
  for index, value in ipairs(houseOrder) do
    local button = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    button:SetSize(96, 22)
    button:SetPoint("TOPLEFT", 20 + (index - 1) * 104, y)
    button:SetText(HOUSE_LABELS[value])
    button.houseValue = value
    button:SetScript("OnClick", function(clicked)
      local override
      if clicked.houseValue ~= "auto" then
        override = clicked.houseValue
      end
      TP:SetConfig("houseOverride", override)
      TP:UpdateMarket()
      if settings.refresh then
        settings.refresh()
      end
    end)
    addTooltip(button, HOUSE_LABELS[value],
      "Force this auction house market instead of detecting it from your faction and zone.",
      "/tradepost house " .. value)
    settings.houseButtons[value] = button
  end

  y = y - 38
  local statusHeading = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  statusHeading:SetPoint("TOPLEFT", 20, y)
  statusHeading:SetText("Status")

  y = y - 20
  local status = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", 20, y)
  status:SetWidth(PANEL_WIDTH - 40)
  status:SetHeight(80)
  status:SetJustifyH("LEFT")
  status:SetJustifyV("TOP")
  settings.status = status

  y = y - 84
  local actionHeading = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  actionHeading:SetPoint("TOPLEFT", 20, y)
  actionHeading:SetText("Actions")

  y = y - 26
  createButton(content, 20, y, 182, "Scan now", "Request an auction house scan now (the client throttle still applies).",
    function()
      TP:TryScan(true)
    end, "/tradepost scan")
  createButton(content, 212, y, 182, "Browse", "Open the auction data browser.",
    function()
      TP:ToggleBrowser()
    end, "/tradepost browse")
  createButton(content, 404, y, 182, "Auctionator list sync", "Rebuild the Auctionator shopping/wish list from the TradePost watchlist.",
    function()
      TP:SyncAuctionatorWatchList(true)
    end, "/tradepost watch sync")

  y = y - 30
  createButton(content, 20, y, 182, "AH favorites sync", "Push the TradePost watchlist into the default Auction House favorites (requires the AH).",
    function()
      TP:SyncBlizzardFavorites(true)
    end, "/tradepost favorites sync")
  settings.crowdButtons.login = createButton(content, 212, y, 182, "Login code",
    "Request a short login code for the TradePost companion site. Requires the companion.",
    function()
      TP:RequestLogin()
    end, "/tradepost login")
  createButton(content, 404, y, 182, "Export save", "Flush the export buffer to SavedVariables so the companion can pick it up.",
    function()
      if TP:SaveExport() then
        TP:Print("export saved to disk")
      end
    end, "/tradepost export save")

  y = y - 30
  createButton(content, 20, y, 182, "Clear local data", "Delete all locally scanned prices for the current market.",
    function()
      if not StaticPopupDialogs or not StaticPopup_Show then
        TP:ClearLocal()
        if settings.refresh then
          settings.refresh()
        end
        return
      end
      StaticPopup_Show("TRADEPOST_CONFIRM_CLEAR", TP:MarketKey())
    end, "/tradepost clear")

  -- Advanced / Admin -------------------------------------------------------
  y = y - 44
  local adminHeading = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  adminHeading:SetPoint("TOPLEFT", 20, y)
  adminHeading:SetText("|cffff5555Advanced / Admin|r")

  y = y - 22
  local adminWarning = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  adminWarning:SetPoint("TOPLEFT", 20, y)
  adminWarning:SetWidth(PANEL_WIDTH - 40)
  adminWarning:SetHeight(42)
  adminWarning:SetJustifyH("LEFT")
  adminWarning:SetJustifyV("TOP")
  adminWarning:SetText("|cffff5555WARNING:|r Full metadata sync collects complete item " ..
    "tooltips (all lines and stats). This can make SavedVariables and uploads very " ..
    "large, and the client will load the companion acknowledgement addons while it runs.")

  y = y - 50
  settings.controls.adminFullSync = createAdminCheckbox(content, 20, y,
    "|cffff5555Enable full metadata sync|r", "Advanced/admin: backfill complete item " ..
    "tooltip details for every known item. Off by default because the payload is large. Requires the companion.",
    function()
      TP:MetaStart(false)
    end, "/tradepost meta enable|disable")

  y = y - 28
  settings.adminStatus = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  settings.adminStatus:SetPoint("TOPLEFT", 20, y)
  settings.adminStatus:SetWidth(PANEL_WIDTH - 40)
  settings.adminStatus:SetJustifyH("LEFT")
  settings.adminStatus:SetText("Admin full sync: off")

  y = y - 24
  settings.crowdButtons.metaStart = createButton(content, 20, y, 130, "Meta start",
    "Start the metadata backfill now, even if it already ran today. Requires the companion.",
    function()
      TP:MetaStart(false, true)
    end, "/tradepost meta start")
  settings.crowdButtons.metaStop = createButton(content, 158, y, 130, "Meta stop",
    "Stop the metadata backfill. The pending batch and queue are kept. Requires the companion.",
    function()
      TP:MetaStop()
    end, "/tradepost meta stop")
  settings.crowdButtons.metaForce = createButton(content, 296, y, 160, "Force refresh all",
    "Discard the pending batch and requeue every known item for a full refresh. Requires the companion.",
    function()
      if not (TP.config and TP.config.adminFullSync) then
        TP:Print("enable full metadata sync first")
        return
      end
      if StaticPopup_Show then
        StaticPopup_Show("TRADEPOST_CONFIRM_ADMIN_FORCE")
      else
        TP:MetaStart(true)
      end
    end, "/tradepost meta force")

  refresh = function()
    if not panel:IsShown() then
      return
    end
    settings.refreshing = true
    TP:UpdateMarket()

    local config = TP.config or {}
    local ready = TP:CompanionReady()
    for key, checkbox in pairs(settings.controls) do
      local value = config[key] and true or false
      if not ready and (key == "ring" or key == "adminFullSync") then
        value = false
      end
      checkbox:SetChecked(value)
      if key == "ring" or key == "adminFullSync" then
        if ready then
          checkbox:Enable()
        else
          checkbox:Disable()
        end
      end
    end
    if ready then
      settings.slider:EnableMouse(true)
      settings.slider:SetAlpha(1)
    else
      settings.slider:EnableMouse(false)
      settings.slider:SetAlpha(0.5)
    end
    for _, button in pairs(settings.crowdButtons or {}) do
      if ready then
        button:Enable()
        button:SetAlpha(1)
      else
        button:Disable()
        button:SetAlpha(0.5)
      end
    end

    local slots = tonumber(config.ringSlots) or 64
    slots = math.max(8, math.min(128, math.floor(slots + 0.5)))
    settings.slider:SetValue(slots)
    settings.sliderLabel:SetText("Ring slots: " .. slots)

    local share = TP:ScanShare()
    local shareIndex = #TP.SCAN_SHARES
    for index, value in ipairs(settings.sliderShares or TP.SCAN_SHARES) do
      if value == share then
        shareIndex = index
      end
    end
    if settings.shareSlider then
      settings.shareSlider:SetValue(shareIndex)
    end
    if settings.shareLabel then
      local shareText = TP:ScanShareLabel(share)
      if share > 1 then
        shareText = shareText .. " · " .. TP:ScanShareDetail(share)
      end
      if share > 1 then
        if TP:ScanShareIsManual() then
          shareText = shareText .. " (manual)"
        elseif TP:ScanShareSuggestion() then
          shareText = shareText .. " (server)"
        end
      end
      settings.shareLabel:SetText("Scan share: " .. shareText)
    end
    if settings.suggestionLabel then
      local suggested = TP:ScanShareSuggestion()
      if suggested then
        local active = TP.companion and TP.companion.active24
        local suggestedText = suggested <= 1 and "Full scan" or TP:ScanShareLabel(suggested)
        settings.suggestionLabel:SetText("Server suggests: " .. suggestedText ..
          (active and (" (" .. active .. " active)") or ""))
      else
        settings.suggestionLabel:SetText("")
      end
    end
    if settings.controls.backupScan then
      if share > 1 then
        settings.controls.backupScan:Disable()
        settings.controls.backupScan:SetAlpha(0.5)
      else
        settings.controls.backupScan:Enable()
        settings.controls.backupScan:SetAlpha(1)
      end
    end

    for value, button in pairs(settings.houseButtons) do
      local selected = value == "auto" and not config.houseOverride
        or config.houseOverride == value
      if selected then
        button:SetText("|cff33ff99" .. HOUSE_LABELS[value] .. "|r")
      else
        button:SetText(HOUSE_LABELS[value])
      end
    end

    local db = TP:LocalDB()
    local live = TP.live and TP.live[TP:MarketKey()]
    local liveCount = 0
    if live then
      for _ in pairs(live.lookup or {}) do
        liveCount = liveCount + 1
      end
    end

    local addonState = "Addon: v" .. tostring(TP.version)
    if TP.interfaceOutdated then
      addonState = addonState .. " |cffff5555(outdated for client)|r"
    end
    if TP:AddonUpdateAvailable() then
      addonState = addonState .. " |cff33ff99(v" ..
        tostring(TP:AddonLatest()) .. " available)|r"
    end
    settings.status:SetText(table.concat({
      ready and "Companion: |cff33ff99running|r" or "Companion: |cffff5555not detected|r (local data only)",
      addonState,
      "Market: " .. TP:MarketLabel() .. "  [" .. TP:MarketKey() .. "]",
      "Local: " .. TP:CountLocal() .. " items, last scan " .. ageText(db.lastScan),
      "Central: " .. TP:CentralLabel(),
      "Live ring: seq " .. tostring(live and live.seq or 0) .. " (" .. liveCount .. " items)",
    }, "\n"))

    if settings.adminStatus then
      local adminText
      if not ready then
        adminText = "|cffff5555Admin full sync: companion not detected|r"
      elseif TP.MetaStatusText then
        adminText = TP:MetaStatusText()
      else
        adminText = "Admin full sync: off"
      end
      settings.adminStatus:SetText(adminText)
    end

    settings.refreshing = false
  end
  settings.refresh = refresh

  panel:SetScript("OnShow", function()
    refresh()
  end)

  local elapsed = 0
  panel:SetScript("OnUpdate", function(_, delta)
    if settings.refreshing then
      return
    end
    elapsed = elapsed + delta
    if elapsed < 1 then
      return
    end
    elapsed = 0
    refresh()
  end)

  return settings
end

function TP:OpenSettings()
  local settings = self.settings
  if not settings then
    return
  end

  if settings.category and Settings and Settings.OpenToCategory then
    local ok = pcall(Settings.OpenToCategory, settings.category:GetID())
    if ok then
      return
    end
  end

  if InterfaceOptionsFrame_OpenToCategory then
    pcall(InterfaceOptionsFrame_OpenToCategory, settings.panel)
    pcall(InterfaceOptionsFrame_OpenToCategory, settings.panel)
  end
end

if StaticPopupDialogs then
  StaticPopupDialogs["TRADEPOST_CONFIRM_CLEAR"] = {
    text = "Clear all locally scanned TradePost prices for %s?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      TP:ClearLocal()
      if TP.settings and TP.settings.refresh then
        TP.settings.refresh()
      end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }

  StaticPopupDialogs["TRADEPOST_CONFIRM_ADMIN"] = {
    text = "|cffff5555WARNING:|r Full metadata sync collects complete item tooltip " ..
      "text for every known item. This can make SavedVariables and uploads very " ..
      "large. Enable the advanced/admin backfill?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      TP:SetConfig("adminFullSync", true)
      if TP.MetaStart then
        TP:MetaStart(false)
      end
      if TP.settings and TP.settings.refresh then
        TP.settings.refresh()
      end
    end,
    OnCancel = function()
      TP:SetConfig("adminFullSync", false)
      if TP.settings then
        if TP.settings.controls and TP.settings.controls.adminFullSync then
          TP.settings.controls.adminFullSync:SetChecked(false)
        end
        if TP.settings.refresh then
          TP.settings.refresh()
        end
      end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }

  StaticPopupDialogs["TRADEPOST_CONFIRM_ADMIN_FORCE"] = {
    text = "Force a full metadata refresh? The pending batch is discarded and every " ..
      "known item is queued again.",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      TP:SetConfig("adminFullSync", true)
      if TP.MetaStart then
        TP:MetaStart(true)
      end
      if TP.settings and TP.settings.refresh then
        TP.settings.refresh()
      end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
end

local settings = createPanel()
TP.settings = settings

if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
  local category = Settings.RegisterCanvasLayoutCategory(settings.panel, "TradePost")
  Settings.RegisterAddOnCategory(category)
  settings.category = category
elseif InterfaceOptions_AddCategory then
  InterfaceOptions_AddCategory(settings.panel)
end
