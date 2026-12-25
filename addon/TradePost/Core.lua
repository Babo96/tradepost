local ADDON, TP = ...
-- Locale.lua loads after Core; its table exists by the time these run.
local function tr(key)
  return (TP.L and TP.L[key]) or key
end
TP.name = ADDON
TP.version = "0.6.1"
TP.atAuctionHouse = false

function TP:Print(...)
  print("|cff33ff99TradePost|r", ...)
end

function TP:Debug(...)
  if self.config and self.config.debug then
    self:Print(...)
  end
end

function TP:ReportError(area, err)
  local message = tostring(err)
  if self.lastError == message then
    return
  end
  self.lastError = message
  if TRADEPOST_DB then
    TRADEPOST_DB.lastError = {
      area = area,
      err = message,
      at = time(),
    }
  end
  self:Print("|cffff5555" .. string.format(tr("%s error:"), tostring(area)) .. "|r " .. message)
end

function TP:OnLoad()
  self:InitConfig()

  TRADEPOST_DB = TRADEPOST_DB or {}
  TRADEPOST_DB.version = 1
  TRADEPOST_ITEMS = TRADEPOST_ITEMS or {}
  if self.ExportDB then
    pcall(self.ExportDB, self)
  end
  TRADEPOST_DB.markets = TRADEPOST_DB.markets or {}
  if self.CompactMigrate then
    pcall(self.CompactMigrate, self)
  end

  self:UpdateMarket()
  self:PruneLocal()
  self.companion = self.companion or { present = false, running = false, generated = 0 }
  self:LoadCentral()
end

function TP:OnLogin()
  self:UpdateMarket()
  self:LoadCentral()
  self.loggedIn = true
  self:CheckCompanion()
  if self.StartCompanionWatch then
    self:StartCompanionWatch()
  end
  self:MarkActive()
  self:PruneLocal()
  if self:CompanionReady() then
    self:InitRing()
  elseif self.config and self.config.ring and self.StartRingHeartbeatWatch then
    -- Keep loading ring windows even before the companion is detected so a
    -- later companion start (or a status addon snapshot left offline at login)
    -- can be observed through the ring heartbeat marker.
    self:StartRingHeartbeatWatch()
  end
  self:InitBridge()
  self:InitBlizzardFavorites()
  C_Timer.After(3, function()
    pcall(function()
      TP:SaveExport()
    end)
  end)
  C_Timer.After(6, function()
    pcall(function()
      TP:SyncAuctionatorFavourites(false)
      TP:SyncAuctionatorWatchList(false)
    end)
  end)
  if self.MetaResume then
    pcall(self.MetaResume, self)
  end
  if not self.favouritesTimer then
    self.favouritesTimer = C_Timer.NewTicker(60, function()
      pcall(function()
        TP:SyncAuctionatorFavourites(false)
      end)
    end)
  end
  if not self:CompanionReady() then
    -- One small SavedVariables request per reload; the companion answers by
    -- setting the status addon's online flag and heartbeat.
    TRADEPOST_EXPORT = TRADEPOST_EXPORT or {}
    TRADEPOST_EXPORT.companionRequest = time()
    self:WarnNoCompanion()
  end
  self:CheckAddonVersion()
  self:Print(string.format(tr("v%s ready. Market: %s. /tradepost help"),
    self.version, self:MarketKey()))
end

function TP:CheckAddonVersion()
  local getMetadata
  if C_AddOns and type(C_AddOns.GetAddOnMetadata) == "function" then
    getMetadata = function(field)
      return C_AddOns.GetAddOnMetadata(ADDON, field)
    end
  elseif type(GetAddOnMetadata) == "function" then
    getMetadata = function(field)
      return GetAddOnMetadata(ADDON, field)
    end
  end
  local tocInterface = getMetadata and tonumber(getMetadata("Interface")) or 0
  local _, _, _, clientInterface = GetBuildInfo()
  self.interfaceOutdated = tocInterface > 0 and clientInterface ~= nil
    and tocInterface < clientInterface
  if self.interfaceOutdated then
    self:Print("|cffff5555" .. tr("out of date for this client") .. "|r (" ..
      string.format(tr("addon interface %s, client %s"), tostring(tocInterface), tostring(clientInterface)) ..
      "). " .. string.format(tr("Update: %s"), "https://github.com/Babo96/tradepost/releases"))
  end
  if self:AddonUpdateAvailable() then
    local url = self.companion and self.companion.addon_url
      or "https://github.com/Babo96/tradepost/releases"
    self:Print("|cff33ff99" .. string.format(tr("v%s is available"), tostring(self:AddonLatest())) ..
      "|r (" .. string.format(tr("installed %s"), tostring(self.version)) ..
      "). " .. string.format(tr("Update via the companion or %s"), tostring(url)))
  end
end

function TP:WarnNoCompanion()
  if self.companionWarned then
    return
  end
  if self.config and self.config.companionWarning == false then
    return
  end
  self.companionWarned = true
  self:Print("|cffff5555" .. tr("companion not detected.") .. "|r" ..
    tr(" Live prices, web login, watch sync and full metadata are disabled; local data still works."))
  self:Print(string.format(tr("Install/run the companion for full functionality: %s"),
    "https://github.com/Babo96/tradepost"))
  self:Print(tr("Disable this warning with /tradepost warning off."))
end

function TP:OnAuctionHouseShow()
  self.atAuctionHouse = true
  self:UpdateMarket()
  self:InitBlizzardFavorites()
  self:Debug("AH opened. Market: " .. self:MarketKey())
  C_Timer.After(2, function()
    pcall(function()
      TP:SyncBlizzardFavorites(false)
    end)
    -- Let the Blizzard AH frames initialize before asking for a full snapshot.
    if TP.atAuctionHouse then
      TP:TryScan(false)
    end
  end)
end

function TP:OnAuctionHouseFailure()
  if self.scan then
    self.scan.waiting = false
    self.scan.suppressUntil = time() + 60
    self:CancelScanRetry()
  end
  if self.browse and self.browse.state and self.browse.state.running then
    self:AbortBackupScan("auction house error")
  end
  local now = time()
  if not self.lastAhError or now - self.lastAhError >= 60 then
    self.lastAhError = now
    self:Print(tr("Auction House returned an internal error; TradePost will retry its scan in 60 s."))
  end
end

function TP:OnAuctionHouseClosed()
  self.atAuctionHouse = false
  self:UpdateMarket()
  if self.scan then
    self.scan.waiting = false
    self:CancelScanRetry()
  end
  if self.browse and self.browse.state and self.browse.state.running then
    self:AbortBackupScan("auction house closed")
  end
end

function TP:OnReplicateUpdate()
  -- A fractional share must not harvest a full list pushed by another addon.
  if self.ScanShare and self:ScanShare() > 1 then
    return
  end
  -- GetReplicateItemInfo() calls during our own scan also fire this event.
  if self.scan and self.scan.running then
    return
  end

  local count = C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems() or 0
  if not count or count <= 0 then
    return
  end

  local waiting = self.scan and self.scan.waiting
  -- A late answer answers our own request even if a backup scan already
  -- stored something in the meantime. Only the exact same list is ignored.
  if not waiting and self.scan and self.scan.lastEventCount == count then
    return
  end

  local db = self:LocalDB()
  local marketKey = self:MarketKey()
  if db.lastScanMarket and db.lastScanMarket ~= marketKey then
    return
  end

  if TRADEPOST_DB then
    TRADEPOST_DB.lastReplicate = time()
  end
  if self.scan then
    self.scan.waiting = false
    self.scan.lastEventCount = count
    self.scan.suppressUntil = nil
    self:CancelScanRetry()
  end
  self:ScheduleQuietCheck(count)
end

function TP:CountLocal()
  local db = self:LocalDB()
  local count = 0
  for _ in pairs(db.prices or {}) do
    count = count + 1
  end
  return count
end

function TP:DispatchEvent(event, ...)
  local arg1 = ...
  if event == "ADDON_LOADED" then
    if arg1 == ADDON then
      TP:OnLoad()
    elseif arg1 == "TradePost_Data" then
      TP:LoadCentral()
    end
  elseif event == "PLAYER_LOGIN" then
    TP:OnLogin()
  elseif event == "AUCTION_HOUSE_SHOW" then
    TP:OnAuctionHouseShow()
  elseif event == "AUCTION_HOUSE_CLOSED" then
    TP:OnAuctionHouseClosed()
  elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
    TP:OnAuctionHouseFailure()
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
    TP:OnBrowseResultsAdded(arg1)
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
    TP:OnBrowseResultsUpdated()
  elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
    TP:OnAuctionThrottleReady()
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
    TP:OnReplicateUpdate()
  end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("AUCTION_HOUSE_SHOW")
frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
frame:RegisterEvent("AUCTION_HOUSE_BROWSE_FAILURE")
frame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
frame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
frame:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
frame:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
frame:SetScript("OnEvent", function(_, event, ...)
  local ok, err = pcall(TP.DispatchEvent, TP, event, ...)
  if not ok then
    TP:ReportError(event, err)
  end
end)
