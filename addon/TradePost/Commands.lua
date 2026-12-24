local ADDON, TP = ...
local L = TP.L

local function ageText(timestamp)
  if not timestamp or timestamp <= 0 then
    return L["never"]
  end
  local seconds = math.max(0, time() - timestamp)
  if seconds < 60 then
    return string.format(L["%ds ago"], seconds)
  elseif seconds < 3600 then
    return string.format(L["%dm ago"], math.floor(seconds / 60))
  elseif seconds < 86400 then
    return string.format(L["%dh ago"], math.floor(seconds / 3600))
  end
  return string.format(L["%dd ago"], math.floor(seconds / 86400))
end

function TP:PrintStatus()
  self:UpdateMarket()
  local db = self:LocalDB()
  local localCount = self:CountLocal()

  self:Print(string.format(L["market: %s  [%s]"], self:MarketLabel(), self:MarketKey()))
  self:Print(string.format(L["local prices: %d items, last scan %s"], localCount, ageText(db.lastScan)))
  if db.lastAuctions then
    self:Print(string.format(
      L["last scan: %d auctions, %d items, %d missing info, %d ms (%s)"],
      db.lastAuctions, db.lastUnique or 0, db.lastMissing or 0, db.lastDuration or 0,
      db.lastScanSource or "replicate"
    ))
  end
  self:Print(string.format(L["central data: %s"], self:CentralLabel()))
  self:RingStatus()
  self:BridgeStatus()
  self:Print(string.format(L["next client replicate: %d min"], math.ceil(self:NextReplicateSeconds() / 60)))
  self:Print(string.format(L["backup scan: %s"], self:BackupScanStatus()))
  local share = self:ScanShare()
  local shareText = self:ScanShareLabel(share)
  if share > 1 then
    shareText = shareText .. " · " .. self:ScanShareDetail(share)
  end
  if share > 1 then
    if self:ScanShareIsManual() then
      shareText = shareText .. L[" (manual)"]
    elseif self:ScanShareSuggestion() then
      shareText = shareText .. L[" (server)"]
    else
      shareText = shareText .. L[" (default)"]
    end
  end
  self:Print(string.format(L["scan share: %s"], shareText))
  if self:ScanShare() > 1 then
    local plan = self:ShardPlan()
    self:Print(string.format(L["scan shard: %d of %d, %d unit(s), ~%d keys this hour"],
      plan.shard + 1, plan.share, plan.classes, plan.weight or 0))
  end
end

function TP:PrintMarket()
  self:UpdateMarket()
  local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
  self:Print(string.format(L["realm: '%s'"], tostring(self.market.realm)))
  self:Print(string.format(L["region: %s (%s)"], tostring(self.market.region), tostring(self.market.regionNumber)))
  self:Print(string.format(L["ruleset: %s"], tostring(self.market.ruleset)) ..
    (self.market.rulesetSource and string.format(L[" (%s)"], L[tostring(self.market.rulesetSource)]) or ""))
  if self.market.ruleset == "unknown" then
    local names = self.market.realmCandidates or {}
    self:Print(string.format(L["realm sources: %s"], (#names > 0 and table.concat(names, " | ") or L["none"])))
    self:Print(L["set it manually: /tradepost ruleset pve"])
  end
  self:Print(string.format(L["faction: %s"], tostring(self.market.faction)))
  self:Print(string.format(L["house: %s"], tostring(self.market.house)))
  self:Print(string.format(L["key: %s"], tostring(self.market.key)))
  self:Print(string.format(L["zone: %s / %s (map %s)"],
    tostring(GetZoneText and GetZoneText() or "?"),
    tostring(GetSubZoneText and GetSubZoneText() or "?"),
    tostring(mapID)))
end

function TP:PrintHelp()
  self:Print(L["commands:"])
  self:Print(L["  /tradepost                  open the settings panel"])
  self:Print(L["  /tradepost scan [force]     scan the auction house"])
  self:Print(L["  /tradepost status           local data and throttle state"])
  self:Print(L["  /tradepost market           market detection details"])
  self:Print(L["  /tradepost house auto/alliance/horde/neutral"])
  self:Print(L["  /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc"])
  self:Print(L["  /tradepost tooltips on/off  price tooltips"])
  self:Print(L["  /tradepost trend on/off     show the 24h price change in tooltips"])
  self:Print(L["  /tradepost age on/off       show price age"])
  self:Print(L["  /tradepost supply on/off    show total supply"])
  self:Print(L["  /tradepost ring [now/on/off/count N]  live data ring"])
  self:Print(L["  /tradepost backup [on/off/scan]  browse-based backup full scan"])
  self:Print(L["  /tradepost share [N|auto]   fractured scan share (auto = server suggestion)"])
  self:Print(L["  /tradepost browse           open the auction data browser"])
  self:Print(L["  /tradepost oneforall        open the browser in OneForAll"])
  self:Print(L["  /tradepost minimap [on/off] show or hide the minimap button"])
  self:Print(L["  /tradepost watch [id/key]   toggle a watched item / list the watchlist"])
  self:Print(L["  /tradepost watch sync       rebuild the Auctionator watchlist"])
  self:Print(L["  /tradepost alert <id|key> above|below <gold>  set a local price alert"])
  self:Print(L["  /tradepost alert clear <id|key>  remove a local price alert"])
  self:Print(L["  /tradepost alerts           list local price alerts"])
  self:Print(L["  /tradepost favourites on/off mirror Auctionator favourites into the watchlist"])
  self:Print(L["  /tradepost favorites sync   push the watchlist into the default AH stars"])
  self:Print(L["  /tradepost login            get a short web login code"])
  self:Print(L["  /tradepost bridge [on/off]  Auctionator display bridge"])
  self:Print(L["  /tradepost bridgetest [id]  original vs current Auctionator price"])
  self:Print(L["  /tradepost export [clear/save/local] buffer status / flush / local test"])
  self:Print(L["  /tradepost meta status|start|stop|force|enable|disable  full item metadata backfill (admin)"])
  self:Print(L["  /tradepost meta missing [refresh]  fetch metadata/names missing for this client locale (admin)"])
  self:Print(L["  /tradepost clear            clear local prices for this market"])
  self:Print(L["  /tradepost debug            toggle debug output"])
  self:Print(L["  /tradepost lasterror        show the last caught error"])
  self:Print(L["  /tradepost companion        companion detection diagnostics"])
  self:Print(L["  /tradepost warning on/off   show or hide the companion warning"])
end

SLASH_TRADEPOST1 = "/tradepost"
SlashCmdList["TRADEPOST"] = function(msg)
  local command, rest = string.match(msg or "", "^(%S*)%s*(.*)$")
  command = string.lower(command or "")
  rest = string.lower(rest or "")

  if command == "scan" then
    TP:TryScan(rest == "force")
  elseif command == "status" then
    TP:PrintStatus()
  elseif command == "warning" then
    if rest == "on" then
      TP:SetConfig("companionWarning", true)
      if TP.CheckCompanion then
        TP:CheckCompanion()
      end
      if TP.UpdateCompanionWarning then
        TP:UpdateCompanionWarning()
      end
      if TP.settings and TP.settings.refresh then
        TP.settings.refresh()
      end
      TP:Print(L["companion warning on"])
    elseif rest == "off" then
      TP:SetConfig("companionWarning", false)
      if TP.UpdateCompanionWarning then
        TP:UpdateCompanionWarning()
      end
      if TP.settings and TP.settings.refresh then
        TP.settings.refresh()
      end
      TP:Print(L["companion warning off"])
    else
      if TP.CheckCompanion then
        TP:CheckCompanion()
      end
      if TP.UpdateCompanionWarning then
        TP:UpdateCompanionWarning()
      end
      TP:Print(string.format(L["companion warning: %s"],
        TP.config.companionWarning ~= false and L["on"] or L["off"]))
    end
  elseif command == "companion" then
    if TP.CheckCompanion then
      TP:CheckCompanion()
    end
    TP:CompanionDiagnostic()
  elseif command == "market" then
    TP:PrintMarket()
  elseif command == "house" then
    if rest == "auto" then
      TP:SetConfig("houseOverride", nil)
    elseif rest == "alliance" or rest == "horde" or rest == "neutral" then
      TP:SetConfig("houseOverride", rest)
    else
      TP:Print(L["usage: /tradepost house auto/alliance/horde/neutral"])
      return
    end
    TP:UpdateMarket()
    TP:Print(string.format(L["house override: %s -> %s"],
      tostring(TP.config.houseOverride or "auto"), TP:MarketKey()))
  elseif command == "share" then
    if rest == "" then
      local share = TP:ScanShare()
      local text = TP:ScanShareLabel(share)
      if share > 1 then
        text = text .. " · " .. TP:ScanShareDetail(share)
      end
      if TP:ScanShareIsManual() then
        text = text .. L[" (manual)"]
      elseif TP:ScanShareSuggestion() then
        text = text .. L[" (server)"]
      else
        text = text .. L[" (default)"]
      end
      TP:Print(string.format(L["scan share: %s"], text))
      local suggested = TP:ScanShareSuggestion()
      if suggested then
        local active = TP.companion and TP.companion.active24
        TP:Print(string.format(L["server suggests: %s"], TP:ScanShareLabel(suggested)) ..
          (active and string.format(L[" based on %s active in 24 h"], active) or ""))
      end
      TP:Print(L["usage: /tradepost share N|auto"])
      return
    end
    if rest == "auto" then
      TP:SetConfig("scanShareManual", false)
      local share = TP:ScanShare()
      TP:Print(string.format(L["scan share: %s"], TP:ScanShareLabel(share) ..
        (TP:ScanShareSuggestion() and L[" (server suggestion)"] or L[" (default)"])))
      if TP.settings and TP.settings.refresh then
        TP.settings.refresh()
      end
      return
    end
    local value = tonumber(rest)
    local valid = false
    for _, candidate in ipairs(TP.SCAN_SHARES) do
      if candidate == value then
        valid = true
      end
    end
    if not valid then
      TP:Print(L["usage: /tradepost share 1|2|5|10|20|50|100|1000|auto"])
      return
    end
    TP:SetConfig("scanShare", value)
    TP:SetConfig("scanShareManual", true)
    local text = TP:ScanShareLabel(value)
    if value > 1 then
      text = text .. " · " .. TP:ScanShareDetail(value)
    end
    TP:Print(string.format(L["scan share: %s"], text .. L[" (manual)"]))
    if TP.settings and TP.settings.refresh then
      TP.settings.refresh()
    end
  elseif command == "backup" then
    if rest == "on" then
      TP:SetConfig("backupScan", true)
      TP:Print(L["backup scan on"])
    elseif rest == "off" then
      TP:SetConfig("backupScan", false)
      TP:Print(L["backup scan off"])
    elseif rest == "scan" or rest == "now" then
      if not TP:StartBackupScan(TP.scan.attemptId or 0, "manual") then
        TP:Print(L["backup scan did not start"])
      end
    else
      TP:Print(string.format(L["backup scan: %s"], TP:BackupScanStatus()))
      TP:Print(L["usage: /tradepost backup on|off|scan"])
    end
  elseif command == "ruleset" then
    local value = rest ~= "" and rest or "auto"
    if not TP:SetRulesetOverride(value) then
      TP:Print(L["usage: /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc"])
      return
    end
    TP:Print(string.format(L["ruleset: %s (%s)"], TP:MarketKey(),
      tostring(TP.config.rulesetOverride)))
  elseif command == "tooltips" then
    TP:SetConfig("tooltips", rest ~= "off")
    TP:Print(string.format(L["tooltips: %s"], tostring(TP.config.tooltips)))
  elseif command == "trend" then
    TP:SetConfig("tooltipTrend", rest ~= "off")
    TP:Print(string.format(L["tooltip trend: %s"], tostring(TP.config.tooltipTrend)))
  elseif command == "age" then
    TP:SetConfig("showAge", rest ~= "off")
    TP:Print(string.format(L["show age: %s"], tostring(TP.config.showAge)))
  elseif command == "supply" then
    TP:SetConfig("showSupply", rest ~= "off")
    TP:Print(string.format(L["show supply: %s"], tostring(TP.config.showSupply)))
  elseif command == "clear" then
    TP:ClearLocal()
  elseif command == "ring" then
    local sub, arg = string.match(rest or "", "^(%S*)%s*(.*)$")
    if sub == "now" then
      TP:RingNow(arg ~= "" and arg or nil)
    elseif sub == "on" then
      TP:SetConfig("ring", true)
      TP:InitRing()
      TP:RingStatus()
    elseif sub == "off" then
      TP:SetConfig("ring", false)
      TP:Print(L["ring off"])
    elseif sub == "count" then
      TP:RingSetCount(arg)
    else
      TP:RingStatus()
    end
  elseif command == "bridge" then
    if rest == "on" then
      TP:SetConfig("auctionatorBridge", true)
      TP:InitBridge()
      TP:BridgeStatus()
    elseif rest == "off" then
      TP:BridgeOff()
    else
      TP:BridgeStatus()
    end
  elseif command == "bridgetest" then
    TP:BridgeTest(rest)
  elseif command == "settings" or command == "options" then
    TP:OpenSettings()
  elseif command == "browse" or command == "browser" then
    TP:ToggleBrowser()
  elseif command == "oneforall" then
    if not TP:OpenOneForAllBrowser() then
      TP:Print(L["OneForAll is not available or disabled."])
    end
  elseif command == "minimap" then
    if rest == "on" then
      TP:SetMinimapVisible(true)
      TP:Print(L["minimap button shown"])
    elseif rest == "off" then
      TP:SetMinimapVisible(false)
      TP:Print(L["minimap button hidden"])
    else
      TP:ToggleMinimap()
    end
  elseif command == "watch" then
    if rest == "sync" or rest == "auctionator" then
      TP:SyncAuctionatorWatchList(true)
    elseif rest == "" or rest == "list" then
      local keys = TP:WatchKeys()
      if #keys == 0 then
        TP:Print(L["watchlist is empty. Use /tradepost watch <itemID> or right-click a browser row."])
      else
        TP:Print(string.format(L["watchlist (%d):"], #keys))
        for _, key in ipairs(keys) do
          local itemID = tonumber(key:match("^[igp]:(%d+)"))
          local meta = itemID and TP:GetItemMeta(itemID, false) or nil
          TP:Print("  " .. key .. (meta and ("  " .. meta.n) or ""))
        end
      end
    else
      local key = rest
      local id = tonumber(rest)
      if id then
        key = "i:" .. id
      elseif not key:match("^[igp]:") then
        TP:Print(L["usage: /tradepost watch <itemID / i:id / g:id:ilvl>"])
        return
      end
      local watched = TP:ToggleWatch(key)
      TP:Print(string.format(watched and L["watching %s"] or L["unwatched %s"], key))
    end
  elseif command == "alert" then
    local sub = string.match(rest or "", "^(%S*)")
    if sub == "clear" then
      local arg = string.match(rest or "", "^%S+%s*(.*)$")
      local key = TP:AlertKeyFromInput(arg)
      if not key then
        TP:Print(L["usage: /tradepost alert clear <id|key>"])
        return
      end
      if TP:ClearAlert(key) then
        TP:Print(string.format(L["alert cleared for %s"], key))
      else
        TP:Print(string.format(L["no alert for %s"], key))
      end
    else
      local target, dir, gold = string.match(rest or "", "^(%S+)%s+(%S+)%s+(%S+)$")
      local key = target and TP:AlertKeyFromInput(target) or nil
      local amount = gold and tonumber(gold) or nil
      if not key or (dir ~= "above" and dir ~= "below") or not amount or amount <= 0 then
        TP:Print(L["usage: /tradepost alert <id|key> above|below <gold>"])
        return
      end
      local alert = TP:SetAlert(key, dir, math.floor(amount * 10000 + 0.5))
      TP:Print(string.format(L["alert set: %s %s %s"],
        key, L[dir], TP:MoneyText(alert.threshold)))
    end
  elseif command == "alerts" then
    TP:PrintAlerts()
  elseif command == "favourites" or command == "favorites" then
    if rest == "sync" then
      TP:SyncBlizzardFavorites(true)
    elseif rest == "on" then
      TP:SetConfig("auctionatorFavourites", true)
      TP:SyncAuctionatorFavourites(true)
    elseif rest == "off" then
      TP:SetConfig("auctionatorFavourites", false)
      TP:Print(L["Auctionator favourites sync off"])
    else
      TP:Print(string.format(L["Auctionator favourites sync: %s"],
        tostring(TP.config.auctionatorFavourites ~= false)))
      TP:SyncAuctionatorFavourites(true)
    end
  elseif command == "login" then
    TP:RequestLogin()
  elseif command == "export" then
    if rest == "clear" then
      TP:ClearExport()
    elseif rest == "save" then
      if TP:SaveExport() then
        TP:Print(L["export saved to disk"])
      end
    elseif rest == "local" then
      TP:ExportLocal()
    else
      TP:ExportStatus()
    end
  elseif command == "meta" then
    local sub = string.match(rest or "", "^(%S*)")
    if sub == "start" then
      TP:MetaStart(false, true)
    elseif sub == "enable" then
      TP:SetConfig("adminFullSync", true)
      TP:MetaStart(false)
    elseif sub == "disable" then
      TP:SetConfig("adminFullSync", false)
      TP:MetaStop()
    elseif sub == "stop" then
      TP:MetaStop()
    elseif sub == "force" then
      TP:MetaStart(true)
    elseif sub == "missing" then
      local arg = string.match(rest or "", "^%S+%s*(%S*)")
      TP:MetaStartMissing(arg == "refresh")
    else
      TP:MetaStatus()
    end
  elseif command == "debug" then
    TP:SetConfig("debug", not TP.config.debug)
    TP:Print(string.format(L["debug: %s"], tostring(TP.config.debug)))
  elseif command == "lasterror" then
    local lastError = TRADEPOST_DB and TRADEPOST_DB.lastError
    if lastError then
      TP:Print(string.format(L["%s: %s (%s)"],
        tostring(lastError.area), tostring(lastError.err), date("%H:%M:%S", lastError.at)))
    else
      TP:Print(L["no error recorded"])
    end
  elseif command == "help" then
    TP:PrintHelp()
  elseif command == "" then
    TP:OpenSettings()
  else
    TP:PrintHelp()
  end
end
