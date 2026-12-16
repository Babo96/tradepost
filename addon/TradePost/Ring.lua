local ADDON, TP = ...
local L = TP.L

local WINDOW = 300
local DEFAULT_SLOTS = 64
local SYNC_SLOTS = 8

local function slotName(index)
  return string.format("TradePost_Data_%02d", index)
end

local function isAddOnLoaded(name)
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local loading, loaded = C_AddOns.IsAddOnLoaded(name)
    return loading or loaded
  end
  return IsAddOnLoaded and IsAddOnLoaded(name) or false
end

function TP:LiveFor(marketKey)
  self.live = self.live or {}
  local live = self.live[marketKey]
  if not live then
    live = { seq = 0, generated = 0, window = nil, lookup = {}, pins = {} }
    self.live[marketKey] = live
  end
  return live
end

function TP:GetLivePrice(keys)
  local live = self.live and self.live[self:MarketKey()]
  if not live then
    return nil
  end
  for _, key in ipairs(keys) do
    local entry = live.lookup[key]
    if entry then
      return entry, key, live
    end
  end
  return nil
end

function TP:ApplyRing(data, targetWindow)
  if type(data) ~= "table" or data.schema ~= 1 then
    return false
  end
  if data.market ~= self:MarketKey() then
    return false
  end
  if data.window ~= targetWindow then
    return false
  end
  if not data.seq or data.seq <= 0 then
    return false
  end

  local live = self:LiveFor(data.market)
  -- Login codes can arrive in a tiny auth-only ring payload. Store it before
  -- the sequence check so a future slot with no new price data still works.
  if data.auth then
    live.auth = data.auth
  end
  -- Watch pins must apply even when the price snapshot did not change. A new
  -- 5-minute slot normally carries the same seq, which used to reject the
  -- whole payload before pins were read.
  if data.pins then
    live.pins = data.pins
    if data.pins_updated then
      self:ApplyRemoteWatch(data.pins, data.pins_updated)
    end
  end
  -- Full payloads replace the lookup; deltas are cumulative changes since the
  -- full snapshot identified by base. A missed window still recovers because
  -- the next delta carries every change since that base.
  local isFull = data.full
  if isFull == nil then
    isFull = true
  end
  if isFull then
    if data.seq <= live.seq and live.base == data.base then
      return false
    end
    live.lookup = {}
    live.base = data.base
    live.needsFull = false
    if TRADEPOST_EXPORT then
      TRADEPOST_EXPORT.ringRequest = nil
    end
  else
    if not live.base or data.base ~= live.base then
      if not live.needsFull then
        live.needsFull = true
        self:Print(L["live price data is out of sync; requesting a full snapshot."])
        self:RequestRingResync()
      end
      return false
    end
    if data.seq <= live.seq then
      return false
    end
    live.needsFull = false
  end

  live.seq = data.seq
  live.generated = data.generated or time()
  live.window = data.window

  for _, item in ipairs(data.items or {}) do
    if item.k and item.p then
      live.lookup[item.k] = {
        p = item.p,
        q = item.q,
        n = item.n,
        t = item.t or live.generated,
      }
    end
  end

  for _, key in ipairs(data.removed or {}) do
    live.lookup[key] = nil
  end


  self:Debug(string.format(
    "ring applied window=%s seq=%s full=%s items=%d",
    tostring(data.window), tostring(data.seq), tostring(isFull), #(data.items or {})
  ))
  return true
end

function TP:RequestRingResync()
  if self.ringResyncAt and (time() - self.ringResyncAt) < 300 then
    return
  end
  self.ringResyncAt = time()
  TRADEPOST_EXPORT = TRADEPOST_EXPORT or {}
  TRADEPOST_EXPORT.ringRequest = {
    market = self:MarketKey(),
    at = time(),
  }
  if self.SaveExport then
    self:SaveExport()
  end
  if self.ScheduleExportRetry then
    self:ScheduleExportRetry()
  end
end

function TP:LoadRingWindow(window, force)
  -- The ring is also the in-session companion heartbeat transport, so a slot
  -- may be loaded before CompanionReady() becomes true.
  if not self.config.ring then
    return false
  end

  self.ring = self.ring or {
    lastWindow = nil,
    lastSeq = 0,
    wrapWarned = false,
    loadedWindows = {},
  }
  self.ring.loadedWindows = self.ring.loadedWindows or {}

  local count = tonumber(self.config.ringSlots) or DEFAULT_SLOTS
  if count < 1 then
    return false
  end

  local priceSlots = count - SYNC_SLOTS
  if priceSlots < 1 then
    priceSlots = count
  end
  local index = window % priceSlots
  local name = slotName(index)

  if isAddOnLoaded(name) then
    if not self.ring.loadedWindows[window] and self.ring.lastWindow ~= window then
      if self.ring.hasData then
        self.ring.wrapped = true
        self:RingWarnWrap()
      end
    elseif force and self.ring.lastWindow and window > self.ring.lastWindow + 1 then
      self:RingWarnWrap()
    end
    return false
  end

  local loader = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  if not loader then
    return false
  end

  TRADEPOST_RING = nil
  local ok, loaded, reason = pcall(loader, name)
  local data = TRADEPOST_RING
  TRADEPOST_RING = nil

  if not ok then
    self:ReportError("ring-load", loaded)
    return false
  end
  if not loaded then
    if reason and reason ~= "MISSING" and reason ~= "DISABLED" then
      self:Debug("ring slot " .. name .. ": " .. tostring(reason))
    end
    return false
  end

  self.ring.lastWindow = window
  self.ring.loadedWindows[window] = true

  if type(data) ~= "table" then
    self:Debug("ring slot " .. name .. " has no payload")
    return false
  end
  if data.window ~= window then
    if self.ring.staleWindow ~= window then
      self.ring.staleWindow = window
      self:Debug(string.format(
        "ring slot %s stale window %s (wanted %s)",
        name, tostring(data.window), tostring(window)
      ))
    end
    return false
  end
  self.ring.hasData = true

  -- Heartbeat/online marker is independent of price data and of the market:
  -- it only proves whether the companion is running. Accept it from any valid
  -- payload written for this window.
  if data.schema == 1 and self.ApplyRingCompanion then
    self:ApplyRingCompanion(data, window)
  end
  if data.online == false then
    return false
  end
  if not self:CompanionReady() then
    return false
  end

  local applied = self:ApplyRing(data, window)
  if applied then
    self.ring.lastSeq = data.seq
  end
  return applied
end

-- Load one reserved sync slot. These slots are never used by the 5-minute
-- price ring, so they can carry login codes (and future sync payloads) even
-- when the normal ring has wrapped.
function TP:LoadSyncSlot(index)
  local name = slotName(index)
  if isAddOnLoaded(name) then
    return nil
  end
  local loader = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  if not loader then
    return nil
  end
  TRADEPOST_RING = nil
  local ok, loaded = pcall(loader, name)
  local data = TRADEPOST_RING
  TRADEPOST_RING = nil
  if not ok or not loaded or type(data) ~= "table" then
    return nil
  end
  return data
end

function TP:RingWarnWrap()
  if self.ring.wrapWarned then
    return
  end
  self.ring.wrapWarned = true
  self:Print(L["live data ring wrapped; /reload to continue live updates"])
end

function TP:CancelRingTimer()
  if self.ring and self.ring.timer then
    if self.ring.timer.Cancel then
      pcall(self.ring.timer.Cancel, self.ring.timer)
    end
    self.ring.timer = nil
  end
end

function TP:RingTick()
  if not self.config.ring then
    return
  end

  local period = tonumber(self.config.ringWindow) or WINDOW
  local now = time()
  local target = math.floor(now / period)
  self:LoadRingWindow(target, false)

  local delay = period - (now % period) + 1
  self.ring.timer = C_Timer.NewTimer(delay, function()
    self:RingTick()
  end)
end

function TP:StartRingTimer()
  self.ring = self.ring or {
    lastWindow = nil,
    lastSeq = 0,
    wrapWarned = false,
    loadedWindows = {},
  }
  self.ring.loadedWindows = self.ring.loadedWindows or {}
  self:CancelRingTimer()

  local period = tonumber(self.config.ringWindow) or WINDOW
  local now = time()
  local target = math.floor(now / period)
  self:LoadRingWindow(target, false)

  local delay = period - (now % period) + 1
  self.ring.timer = C_Timer.NewTimer(delay, function()
    self:RingTick()
  end)
end

-- Lightweight watcher started at login even when the companion is not detected
-- yet: loading each new 5-minute ring slot can discover a companion started
-- after login (and also feeds the live price ring once ready).
function TP:StartRingHeartbeatWatch()
  if not self.config.ring then
    return
  end
  self:StartRingTimer()
end

function TP:InitRing()
  self.ring = self.ring or {
    lastWindow = nil,
    lastSeq = 0,
    wrapWarned = false,
    loadedWindows = {},
  }
  self.ring.loadedWindows = self.ring.loadedWindows or {}
  if not self.config.ring then
    return
  end
  if not self:CompanionReady() then
    if not self.ringCompanionWarned then
      self.ringCompanionWarned = true
      self:Print(L["live data ring needs the TradePost companion (not detected)."])
    end
    self:StartRingHeartbeatWatch()
    return
  end
  self:StartRingTimer()
end

function TP:RingNow(window)
  window = tonumber(window)
  if not window then
    window = math.floor(time() / (tonumber(self.config.ringWindow) or WINDOW))
  end

  local live = self.live and self.live[self:MarketKey()]
  if live and live.window == window then
    self:Print(string.format(L["ring window %d already applied (seq %s)"], window, tostring(live.seq)))
    return
  end

  local applied = self:LoadRingWindow(window, true)
  if applied then
    self:Print(string.format(L["ring loaded window %d"], window))
  elseif self.ring and self.ring.lastWindow == window then
    self:Print(string.format(L["ring window %d already loaded"], window))
  else
    self:Print(string.format(L["ring window %d not applied (missing, stale, or disabled)"], window))
  end
end

function TP:RingStatus()
  local live = self.live and self.live[self:MarketKey()]
  local count = 0
  if live then
    for _ in pairs(live.lookup) do
      count = count + 1
    end
  end
  self:Print(string.format(L["ring: %s  slots=%s  window=%s  lastWindow=%s"],
    (self.config.ring and L["on"] or L["off"]),
    tostring(self.config.ringSlots),
    tostring(self.config.ringWindow),
    tostring(self.ring and self.ring.lastWindow)))
  if live then
    self:Print(string.format(L["live: seq=%s  items=%d  generated=%s"],
      tostring(live.seq), count, tostring(live.generated)))
  end
end

function TP:RingSetCount(count)
  count = tonumber(count)
  if not count or count < 1 then
    self:Print(L["usage: /tradepost ring count <n>"])
    return
  end
  self:SetConfig("ringSlots", count)
  self.ring.lastWindow = nil
  self.ring.lastSeq = 0
  self:Print(string.format(L["ring slots set to %d (reload to reset loaded slots)"], count))
end
