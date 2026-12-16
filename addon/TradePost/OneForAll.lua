-- Optional OneForAll integration.
--
-- TradePost only uses OneForAll's public API (OneForAll_API). No OneForAll
-- code is copied or modified, and private OneForAll tables/frames are never
-- touched. Without OneForAll (absent or disabled) this file is a no-op and
-- the standalone browser keeps working.
local ADDON, TP = ...
local L = TP.L

local PANEL_KEY = "tradepost_browser"
local PANEL_ICON = "Interface\\AddOns\\TradePost\\Media\\icon"

local function getApi()
  local api = rawget(_G, "OneForAll_API")
  if type(api) ~= "table" then
    return nil
  end
  if type(api.RegisterPanel) ~= "function" then
    return nil
  end
  if (tonumber(api.version) or 0) < 1 then
    return nil
  end
  return api
end

local function registerPanel()
  if TP.oneForAllRegistered then
    return true
  end
  local api = getApi()
  if not api then
    return false
  end
  local spec = {
    addon = "TradePost",
    key = PANEL_KEY,
    label = L["TradePost"],
    desc = L["Auction prices, filters, watchlist and alerts."],
    icon = PANEL_ICON,
    create = function(panel)
      TP.oneForAllPanel = panel
      TP:CreateOneForAllBrowser(panel)
    end,
  }
  local ok, err = api.RegisterPanel(spec)
  if not ok then
    if not TP.oneForAllError then
      TP.oneForAllError = tostring(err or L["unknown error"])
      TP:Print(string.format(L["OneForAll panel registration failed: %s"], TP.oneForAllError))
    end
    return false
  end
  TP.oneForAllApi = api
  TP.oneForAllSpec = spec
  TP.oneForAllRegistered = true
  return true
end

if not registerPanel() then
  -- OptionalDeps normally loads OneForAll first; if it still loads later
  -- (or is enabled after us) register once it is available.
  local loader = CreateFrame("Frame")
  loader:RegisterEvent("ADDON_LOADED")
  loader:SetScript("OnEvent", function(self, _, addonName)
    if addonName == "OneForAll" then
      self:UnregisterEvent("ADDON_LOADED")
      registerPanel()
    end
  end)
end

function TP:OpenOneForAllBrowser()
  if not self.oneForAllRegistered then
    registerPanel()
  end
  local api = self.oneForAllApi or getApi()
  if not self.oneForAllRegistered or not api or type(api.OpenPanel) ~= "function" then
    return false
  end
  local ok = api.OpenPanel(PANEL_KEY)
  return ok ~= false
end
