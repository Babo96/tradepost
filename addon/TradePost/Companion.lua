local ADDON, TP = ...

-- The companion installs a tiny TradePost_Companion status addon containing:
--   TRADEPOST_COMPANION = { online = true/false, updated = <unix time>,
--                           heartbeat = <unix time>, version = "0.4.0",
--                           addon_latest = "0.4.0", addon_url = "...",
--                           share = 20, active_24h = 412 }
--
-- Online semantics: online=true means the companion is running. While running
-- it rewrites `heartbeat` every 60 s and `updated` on every write; a heartbeat
-- older than HEARTBEAT_STALE_SECONDS is treated as stale (the companion likely
-- stopped without a clean shutdown). When the companion shuts down it writes
-- online=false and omits `heartbeat`. Older companions that only wrote
-- online/updated on events have no heartbeat field; they are still trusted as
-- running (legacy) so existing installs keep working.
local HEARTBEAT_STALE_SECONDS = 300

local function versionParts(value)
  local text = tostring(value or ""):gsub("^v", ""):gsub("[^%d.].*$", "")
  local major, minor, patch = text:match("^(%d+)%.?(%d*)%.?(%d*)")
  return tonumber(major) or 0, tonumber(minor) or 0, tonumber(patch) or 0
end

local function isNewer(a, b)
  local am, an, ap = versionParts(a)
  local bm, bn, bp = versionParts(b)
  if am ~= bm then
    return am > bm
  end
  if an ~= bn then
    return an > bn
  end
  return ap > bp
end

local function tr(key)
  return (TP.L and TP.L[key]) or key
end

local function isAddonLoaded(name)
  if C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function" then
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, name)
    if ok then
      return loaded == true
    end
  end
  if type(IsAddOnLoaded) == "function" then
    local ok, loaded = pcall(IsAddOnLoaded, name)
    if ok then
      return loaded == true
    end
  end
  return false
end

local function statusSignature(status)
  if type(status) ~= "table" then
    return nil
  end
  return table.concat({
    tostring(status.online),
    tostring(status.updated),
    tostring(status.heartbeat),
    tostring(status.addon_latest),
    tostring(status.addon_url),
    tostring(status.share),
    tostring(status.active_24h),
  }, "|")
end

function TP:LoadCompanion()
  local status = TRADEPOST_COMPANION
  local present = type(status) == "table"
  local signature = statusSignature(status)
  if present and self.companion and self.companionSource == status
    and self.companionSignature == signature then
    -- WoW loads the status addon once per login/reload and keeps that Lua
    -- table in memory; rewriting Data.lua on disk (the companion heartbeat)
    -- does not update this table. Evaluate freshness on the loaded snapshot
    -- and do not age the same snapshot out while the client stays logged in.
    return self.companion
  end

  local online = present and status.online == true
  local heartbeat = present and tonumber(status.heartbeat) or nil
  local updated = present and tonumber(status.updated) or nil
  local now = time()
  local heartbeatAge = (heartbeat and heartbeat > 0) and (now - heartbeat) or nil
  local updatedAge = updated and (now - updated) or nil

  local state = "missing"
  local running = false
  local legacy = false
  local stale = false
  if not present then
    state = "missing"
  elseif not online then
    state = "offline"
  elseif heartbeat and heartbeat > 0 then
    if heartbeatAge <= HEARTBEAT_STALE_SECONDS then
      state = "running"
      running = true
    else
      state = "stale"
      stale = true
    end
  else
    -- Legacy companion without heartbeat: online/updated were only written on
    -- events, so a live online flag still means running.
    state = "running"
    running = true
    legacy = true
  end

  self.companionSource = status
  self.companionSignature = signature
  self.companion = {
    present = present,
    online = online,
    running = running,
    state = state,
    legacy = legacy,
    stale = stale,
    updated = updated,
    heartbeat = heartbeat,
    heartbeatAge = heartbeatAge,
    updatedAge = updatedAge,
    version = present and status.version or nil,
    addon_latest = present and status.addon_latest or nil,
    addon_url = present and status.addon_url or nil,
    share = present and tonumber(status.share) or nil,
    active24 = present and tonumber(status.active_24h) or nil,
    addonLoaded = isAddonLoaded("TradePost_Companion"),
  }
  return self.companion
end

function TP:CheckCompanion()
  self:LoadCompanion()
  self:UpdateCompanionWarning()
  return self:CompanionReady()
end

function TP:CompanionReady()
  return self.companion ~= nil and self.companion.running == true
end

function TP:CompanionState()
  if self.companion and self.companion.state then
    return self.companion.state
  end
  return "missing"
end

function TP:ShouldShowCompanionWarning()
  if self:CompanionReady() then
    return false
  end
  if self.config and self.config.companionWarning == false then
    return false
  end
  return true
end

function TP:UpdateCompanionWarning()
  local browser = self.browser
  local frame = browser and (browser.companionWarning or
    (browser.frame and browser.frame.companionWarning))
  if not frame then
    return
  end
  if self:ShouldShowCompanionWarning() then
    if frame.Show then
      frame:Show()
    end
  else
    if frame.Hide then
      frame:Hide()
    end
  end
end

function TP:CompanionStatusLine()
  local state = self:CompanionState()
  if state == "running" then
    return tr("Companion: |cff33ff99running|r")
  elseif state == "stale" then
    return tr("Companion: |cffff5555stale heartbeat|r (local data only)")
  elseif state == "offline" then
    return tr("Companion: |cffff5555not running|r (local data only)")
  end
  return tr("Companion: |cffff5555not detected|r (local data only)")
end

function TP:CompanionDiagnostic()
  self:CheckCompanion()
  local c = self.companion or {}
  self:Print(string.format(tr("companion state: %s"), tostring(c.state or "missing")))
  if c.heartbeat then
    self:Print(string.format(tr("companion heartbeat age: %ds"),
      math.max(0, c.heartbeatAge or 0)))
  else
    self:Print(tr("companion heartbeat: none"))
  end
  if c.updated then
    self:Print(string.format(tr("companion updated age: %ds"),
      math.max(0, c.updatedAge or 0)))
  else
    self:Print(tr("companion updated: none"))
  end
  if c.legacy then
    self:Print(tr("companion: legacy status addon (no heartbeat)"))
  end
  self:Print(string.format(tr("companion status addon loaded: %s"),
    tostring(c.addonLoaded == true)))
  if c.addon_latest and c.addon_latest ~= "" then
    self:Print(string.format(tr("companion addon latest: %s"), tostring(c.addon_latest)))
  end
  if c.addon_url and c.addon_url ~= "" then
    self:Print(string.format(tr("companion addon url: %s"), tostring(c.addon_url)))
  end
  if c.share then
    self:Print(string.format(tr("companion share: %s"), tostring(c.share)))
  end
  if c.active24 then
    self:Print(string.format(tr("companion active 24h: %s"), tostring(c.active24)))
  end
end

function TP:StartCompanionWatch()
  if self.companionTimer and self.companionTimer.Cancel then
    pcall(self.companionTimer.Cancel, self.companionTimer)
  end
  self.companionTimer = nil
  if C_Timer and C_Timer.NewTicker then
    self.companionTimer = C_Timer.NewTicker(30, function()
      pcall(function()
        TP:CheckCompanion()
      end)
    end)
  end
end

-- The status addon is a regular addon loaded by the client. If it loads after
-- TradePost, refresh companion state (and start the live ring if we just came
-- online) without waiting for the next 30 s tick.
local companionLoader = CreateFrame and CreateFrame("Frame")
if companionLoader then
  if companionLoader.RegisterEvent then
    companionLoader:RegisterEvent("ADDON_LOADED")
  end
  if companionLoader.SetScript then
    companionLoader:SetScript("OnEvent", function(frame, event, addonName)
      if event ~= "ADDON_LOADED" or addonName ~= "TradePost_Companion" then
        return
      end
      local wasReady = TP:CompanionReady()
      pcall(function()
        TP:CheckCompanion()
      end)
      if frame.UnregisterEvent then
        frame:UnregisterEvent("ADDON_LOADED")
      end
      if TP.loggedIn and not wasReady and TP:CompanionReady() and TP.InitRing then
        pcall(TP.InitRing, TP)
      end
      if TP.settings and TP.settings.refresh then
        pcall(TP.settings.refresh)
      end
    end)
  end
end

function TP:AddonLatest()
  return self.companion and self.companion.addon_latest
end

function TP:AddonUpdateAvailable()
  local latest = self:AddonLatest()
  if not latest or latest == "" then
    return false
  end
  return isNewer(latest, self.version)
end
