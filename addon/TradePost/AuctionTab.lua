-- Blizzard Auction House tab that embeds the TradePost browser.
--
-- Standalone: if LibAHTab-1-0 is available (Auctionator/TSM/OneForAll style tab
-- integration), the tab is registered through its public API. Otherwise a
-- fallback tab button using Blizzard's own display-mode tab template is added
-- next to the existing Auction House tabs. No other addon's files or private
-- tables are touched.

local ADDON, TP = ...

local TAB_ID = "TradePost"
local TAB_LABEL = "TradePost"
local TAB_FRAME_NAME = "TradePostAHTab"
local CONTENT_FRAME_NAME = "TradePostAHTabContent"

local state = nil

local function getAuctionHouseFrame()
  local ah = rawget(_G, "AuctionHouseFrame")
  if type(ah) ~= "table" then
    return nil
  end
  return ah
end

local function getLib()
  local libStub = rawget(_G, "LibStub")
  if libStub == nil then
    return nil
  end
  local ok, lib = pcall(libStub, "LibAHTab-1-0", true)
  if not ok or type(lib) ~= "table" then
    return nil
  end
  if type(lib.CreateTab) ~= "function"
    or type(lib.DoesIDExist) ~= "function"
    or type(lib.GetButton) ~= "function" then
    return nil
  end
  return lib
end

-- Old non-mainline/non-camelot clients need the tab tucked slightly tighter
-- next to the last Blizzard tab.
local function getTabOffset()
  local project = rawget(_G, "WOW_PROJECT_ID")
  if project ~= nil then
    local mainline = rawget(_G, "WOW_PROJECT_MAINLINE")
    local camelot = rawget(_G, "WOW_PROJECT_CAMELOT")
    if project ~= mainline and project ~= camelot then
      return -14
    end
  end
  return 3
end

local function deselectTab(tab)
  if type(tab) ~= "table" then
    return
  end
  if type(PanelTemplates_DeselectTab) == "function" then
    pcall(PanelTemplates_DeselectTab, tab)
  end
  if type(tab.SetSelected) == "function" then
    pcall(tab.SetSelected, tab, false)
  end
end

local function deselectAllTabs(ah)
  if type(ah) ~= "table" or type(ah.Tabs) ~= "table" then
    return
  end
  for _, tab in ipairs(ah.Tabs) do
    deselectTab(tab)
  end
end

-- Refresh the embedded browser: market snapshot, filtered data, embed and
-- redraw. Matches TP:CreateOneForAllBrowser(panel).
local function activate(content)
  if not content then
    return
  end
  if type(TP.CreateBrowser) == "function" and not (TP.browser and TP.browser.frame) then
    pcall(TP.CreateBrowser, TP)
  end
  if type(TP.UpdateMarket) == "function" then
    pcall(TP.UpdateMarket, TP)
  end
  if type(TP.BuildBrowserData) == "function" then
    pcall(TP.BuildBrowserData, TP)
  end
  if type(TP.EmbedBrowser) == "function" then
    -- The TradePost Auction House tab fills the AH content panel like the
    -- normal Auction House page.
    pcall(TP.EmbedBrowser, TP, content, "ahtab")
  end
  if type(TP.RefreshBrowser) == "function" then
    pcall(TP.RefreshBrowser, TP)
  end
end

local function hideOwn()
  if state and state.content then
    pcall(state.content.Hide, state.content)
  end
  if state and state.tab then
    deselectTab(state.tab)
  end
end

local function hookOtherTabs()
  if not state or state.mode ~= "fallback" or not state.tab then
    return
  end
  local ah = state.ah
  if type(ah) ~= "table" or type(ah.Tabs) ~= "table" then
    return
  end
  state.hookedTabs = state.hookedTabs or {}
  for _, other in ipairs(ah.Tabs) do
    if other ~= state.tab and not state.hookedTabs[other] then
      state.hookedTabs[other] = true
      if type(other.HookScript) == "function" then
        pcall(other.HookScript, other, "OnClick", function()
          hideOwn()
        end)
      end
    end
  end
end

local function createContent(ah)
  local ok, content = pcall(CreateFrame, "Frame", CONTENT_FRAME_NAME, ah)
  if not ok or not content then
    return nil
  end
  pcall(content.Hide, content)
  pcall(content.SetPoint, content, "TOPLEFT", ah, "TOPLEFT", 4, -24)
  pcall(content.SetPoint, content, "BOTTOMRIGHT", ah, "BOTTOMRIGHT", -4, 4)

  local level = 1
  if type(ah.GetFrameLevel) == "function" then
    local lok, l = pcall(ah.GetFrameLevel, ah)
    if lok and type(l) == "number" then
      level = l
    end
  end
  pcall(content.SetFrameLevel, content, level + 30)
  if type(content.EnableMouse) == "function" then
    pcall(content.EnableMouse, content, true)
  end

  -- Subtle warm dark fill plus a thin 1px gold border so the embedded browser
  -- sits naturally inside the Auction House frame.
  pcall(function()
    local bg = content:CreateTexture(nil, "BACKGROUND")
    if bg then
      bg:SetAllPoints(content)
      bg:SetColorTexture(0.055, 0.047, 0.040, 0.98)
    end
  end)
  local function makeEdge()
    local eok, tex = pcall(content.CreateTexture, content, nil, "BORDER")
    if not eok or not tex then
      return nil
    end
    pcall(tex.SetColorTexture, tex, 0.72, 0.50, 0.16, 0.85)
    return tex
  end
  pcall(function()
    local top = makeEdge()
    if top then
      top:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
      top:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)
      top:SetHeight(1)
    end
    local bottom = makeEdge()
    if bottom then
      bottom:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 0, 0)
      bottom:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0)
      bottom:SetHeight(1)
    end
    local left = makeEdge()
    if left then
      left:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
      left:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 0, 0)
      left:SetWidth(1)
    end
    local right = makeEdge()
    if right then
      right:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)
      right:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0)
      right:SetWidth(1)
    end
  end)

  if type(content.SetScript) == "function" then
    pcall(content.SetScript, content, "OnShow", function()
      pcall(activate, content)
    end)
    pcall(content.SetScript, content, "OnSizeChanged", function()
      if type(TP.LayoutEmbeddedBrowser) == "function" then
        pcall(TP.LayoutEmbeddedBrowser, TP, content)
      end
    end)
    pcall(content.SetScript, content, "OnHide", function()
      local browser = TP.browser
      if browser and browser.embeddedPanel == content and browser.frame then
        pcall(browser.frame.Hide, browser.frame)
      end
    end)
  end
  return content
end

local function repositionTab()
  if not state or state.mode ~= "fallback" or not state.tab or not state.ah then
    return
  end
  local ah = state.ah
  local tab = state.tab
  local last
  if type(ah.Tabs) == "table" then
    for _, other in ipairs(ah.Tabs) do
      if other ~= tab then
        last = other
      end
    end
  end
  pcall(tab.ClearAllPoints, tab)
  if last then
    pcall(tab.SetPoint, tab, "TOPLEFT", last, "TOPRIGHT", getTabOffset(), 0)
  else
    pcall(tab.SetPoint, tab, "TOPLEFT", ah, "BOTTOMLEFT", 20, 2)
  end
end

local function fitTab()
  if not state or state.mode ~= "fallback" or not state.tab then
    return
  end
  repositionTab()
  hookOtherTabs()
  local ah = state.ah
  local scale = 1
  if type(ah) == "table" and type(ah.GetScale) == "function" then
    local ok, s = pcall(ah.GetScale, ah)
    if ok and type(s) == "number" then
      scale = s
    end
  end
  if scale >= 0.5 and type(PanelTemplates_TabResize) == "function" then
    pcall(PanelTemplates_TabResize, state.tab, 20, nil, 90)
  end
end

local function onTabClick()
  if not state or state.mode ~= "fallback" then
    return
  end
  local ah = state.ah
  local tab = state.tab
  local content = state.content
  if type(ah) ~= "table" or not tab or not content then
    return
  end
  -- Empty display mode hides all Blizzard pages (Buy/Sell) and clears
  -- displayMode. The hooked SetDisplayMode ignores empty tables, so this does
  -- not immediately hide our own content.
  if type(ah.SetDisplayMode) == "function" then
    pcall(ah.SetDisplayMode, ah, {})
  end
  deselectAllTabs(ah)
  if type(PanelTemplates_SelectTab) == "function" then
    pcall(PanelTemplates_SelectTab, tab)
  elseif type(tab.SetSelected) == "function" then
    pcall(tab.SetSelected, tab, true)
  end
  if type(ah.SetTitle) == "function" then
    pcall(ah.SetTitle, ah, TAB_LABEL)
  end

  local wasShown = false
  if type(content.IsShown) == "function" then
    local ok, shown = pcall(content.IsShown, content)
    wasShown = ok and shown and true or false
  end
  hookOtherTabs()
  pcall(content.Show, content)
  -- If it was already shown, OnShow does not fire; refresh explicitly so a
  -- browser detached via /tradepost browse gets re-embedded.
  if wasShown then
    activate(content)
  end
end

local function installDisplayModeHook(ah)
  if state.modeHooked or type(hooksecurefunc) ~= "function" then
    return
  end
  state.modeHooked = true
  pcall(hooksecurefunc, ah, "SetDisplayMode", function(_, mode)
    if type(mode) == "table" and #mode > 0 then
      hideOwn()
    end
  end)
end

local function installFallbackHooks(ah, tab)
  if type(tab.HookScript) == "function" then
    pcall(tab.HookScript, tab, "OnShow", fitTab)
  end
  if type(ah.HookScript) == "function" then
    pcall(ah.HookScript, ah, "OnShow", fitTab)
  end
  if type(hooksecurefunc) == "function" then
    pcall(hooksecurefunc, ah, "SetScale", fitTab)
  end
  hookOtherTabs()
end

local function ensureTab(ah)
  ah = ah or (state and state.ah)
  if type(ah) ~= "table" or not state or not state.content then
    return
  end
  if state.tab then
    return
  end
  local content = state.content

  local lib = state.lib or getLib()
  if lib then
    if not state.lib then
      local okExist, exists = pcall(lib.DoesIDExist, lib, TAB_ID)
      if okExist then
        if not exists then
          local okCreate = pcall(lib.CreateTab, lib, TAB_ID, content, TAB_LABEL, TAB_LABEL)
          if not okCreate then
            return
          end
        end
        state.lib = lib
      else
        lib = nil
      end
    end
    if lib then
      state.mode = "lib"
      local okBtn, button = pcall(lib.GetButton, lib, TAB_ID)
      if okBtn and button ~= nil then
        state.tab = button
      end
      return
    end
  end

  local okFrame, tab = pcall(CreateFrame, "Button", TAB_FRAME_NAME, ah, "AuctionHouseFrameDisplayModeTabTemplate")
  if not okFrame or not tab then
    return
  end
  state.tab = tab
  state.mode = "fallback"
  if type(tab.SetText) == "function" then
    pcall(tab.SetText, tab, TAB_LABEL)
  end
  deselectTab(tab)
  if type(tab.SetScript) == "function" then
    pcall(tab.SetScript, tab, "OnClick", function()
      pcall(onTabClick)
    end)
  end
  installFallbackHooks(ah, tab)
  installDisplayModeHook(ah)
  fitTab()
end

local function scheduleEnsureTab(ah)
  local function run()
    pcall(ensureTab, ah)
  end
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    local ok = pcall(C_Timer.After, 0, run)
    if ok then
      return
    end
  end
  run()
end

local function onAuctionHouseShow()
  local ah = getAuctionHouseFrame()
  if not ah then
    return
  end
  if not state or not state.content then
    state = {
      content = nil,
      tab = nil,
      lib = nil,
      mode = nil,
      ah = ah,
    }
    TP.auctionTab = state
    local content = createContent(ah)
    state.content = content
    if not content then
      return
    end
  elseif not state.ah then
    state.ah = ah
  end
  -- Blizzard defaults to the Buy tab on open: keep our content hidden and
  -- reuse the existing tab/content frames.
  if state.content then
    pcall(state.content.Hide, state.content)
  end
  if state.tab and type(state.tab.Show) == "function" then
    pcall(state.tab.Show, state.tab)
  end
  scheduleEnsureTab(ah)
end

local function onAuctionHouseClosed()
  if state and state.content then
    pcall(state.content.Hide, state.content)
  end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")
eventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
eventFrame:SetScript("OnEvent", function(_, event)
  if event == "AUCTION_HOUSE_SHOW" then
    pcall(onAuctionHouseShow)
  elseif event == "AUCTION_HOUSE_CLOSED" then
    pcall(onAuctionHouseClosed)
  end
end)
