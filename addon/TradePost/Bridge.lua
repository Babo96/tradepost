local ADDON, TP = ...
local L = TP.L

local function mapKey(dbKey)
  if type(dbKey) ~= "string" then
    return nil
  end
  if dbKey:sub(1, 2) == "g:" or dbKey:sub(1, 2) == "p:" then
    return dbKey
  end
  return "i:" .. dbKey
end

local function keysFor(dbKey)
  local key = mapKey(dbKey)
  if not key then
    return {}
  end

  local keys = { key }
  if key:sub(1, 2) == "g:" then
    local itemID = key:match("^g:(%d+):")
    if itemID then
      keys[#keys + 1] = "g:" .. itemID .. ":0"
      keys[#keys + 1] = "i:" .. itemID
    end
  end
  return keys
end

local function ourEntry(dbKey)
  local keys = keysFor(dbKey)
  if #keys == 0 then
    return nil
  end
  local entry, source = TP:GetPrice(keys)
  if entry and entry.p then
    if TP.bridge then
      TP.bridge.lastSource = source
    end
    return entry, source
  end
  return nil
end

function TP:InitBridge()
  if not self.config or not self.config.auctionatorBridge then
    return
  end
  if self.bridge and self.bridge.active then
    self:SetConfig("tooltips", false)
    return
  end

  if not (Auctionator and Auctionator.Database) then
    if not self.bridgeRetry then
      self.bridgeRetry = true
      C_Timer.After(2, function()
        self:InitBridge()
      end)
    end
    return
  end

  local db = Auctionator.Database
  local originals = {
    GetPrice = db.GetPrice,
    GetFirstPrice = db.GetFirstPrice,
    GetPriceAge = db.GetPriceAge,
  }
  if not originals.GetPrice or not originals.GetFirstPrice then
    self:Print(L["Auctionator bridge: unsupported Database layout"])
    return
  end

  self.bridge = {
    active = true,
    originals = originals,
  }

  db.GetPrice = function(_, dbKey)
    local entry = ourEntry(dbKey)
    if entry then
      return entry.p
    end
    if TP.bridge then
      TP.bridge.lastSource = "auctionator"
    end
    return originals.GetPrice(db, dbKey)
  end

  db.GetFirstPrice = function(_, dbKeys)
    for _, key in ipairs(dbKeys or {}) do
      local entry = ourEntry(key)
      if entry then
        return entry.p
      end
    end
    if TP.bridge then
      TP.bridge.lastSource = "auctionator"
    end
    return originals.GetFirstPrice(db, dbKeys)
  end

  db.GetPriceAge = function(_, dbKey)
    local entry = ourEntry(dbKey)
    if entry and entry.t then
      return math.max(0, (time() - entry.t) / 86400)
    end
    if TP.bridge then
      TP.bridge.lastSource = "auctionator"
    end
    if originals.GetPriceAge then
      return originals.GetPriceAge(db, dbKey)
    end
    return nil
  end

  -- Auctionator formats age in whole days. Fractional days (our data) would
  -- show as "0 days", so format minutes/hours for the first day.
  if Auctionator.Tooltip and Auctionator.Tooltip.AddAuctionAgeTip then
    local originalAgeTip = Auctionator.Tooltip.AddAuctionAgeTip
    self.bridge.originals.AddAuctionAgeTip = originalAgeTip
    Auctionator.Tooltip.AddAuctionAgeTip = function(frame, auctionAge, auctionPrice, showUnknown)
      if type(auctionAge) == "number" and auctionAge > 0 and auctionAge < 1 then
        local seconds = auctionAge * 86400
        local text
        if seconds < 3600 then
          text = string.format("%dm", math.max(1, math.floor(seconds / 60)))
        elseif seconds < 86400 then
          text = string.format("%dh", math.floor(seconds / 3600))
        else
          text = string.format("%dd", math.floor(seconds / 86400))
        end
        local label = AUCTIONATOR_L_AUCTION_AGE or "Age"
        local source = TP.bridge and TP.bridge.lastSource
        local marker = nil
        if source == "live" then
          marker = "|cff60a5faR|r"
        elseif source == "central" then
          marker = "|cff60a5faC|r"
        elseif source == "local" then
          marker = "|cff33ff99L|r"
        end
        if marker then
          label = label .. " " .. marker
        end
        local white = WHITE_FONT_COLOR and WHITE_FONT_COLOR:WrapTextInColorCode(text) or text
        frame:AddDoubleLine(label, white)
        return
      end
      return originalAgeTip(frame, auctionAge, auctionPrice, showUnknown)
    end
  end

  self:SetConfig("tooltips", false)
  self:Print(L["Auctionator display bridge active (our prices replace Auctionator's)"])
end

function TP:BridgeOff()
  if not self.bridge or not self.bridge.active then
    self:Print(L["Auctionator bridge is not active"])
    return
  end

  local db = Auctionator and Auctionator.Database
  if db then
    if self.bridge.originals.GetPrice then
      db.GetPrice = self.bridge.originals.GetPrice
    end
    if self.bridge.originals.GetFirstPrice then
      db.GetFirstPrice = self.bridge.originals.GetFirstPrice
    end
    if self.bridge.originals.GetPriceAge then
      db.GetPriceAge = self.bridge.originals.GetPriceAge
    else
      db.GetPriceAge = nil
    end
  end

  if Auctionator and Auctionator.Tooltip and self.bridge.originals.AddAuctionAgeTip then
    Auctionator.Tooltip.AddAuctionAgeTip = self.bridge.originals.AddAuctionAgeTip
  end

  self.bridge = nil
  self:SetConfig("auctionatorBridge", false)
  self:SetConfig("tooltips", true)
  self:Print(L["Auctionator display bridge off; TP tooltips re-enabled"])
end

function TP:BridgeStatus()
  local active = self.bridge and self.bridge.active
  self:Print(string.format(L["Auctionator bridge: %s  (config=%s, TP tooltips=%s)"],
    (active and L["on"] or L["off"]),
    tostring(self.config.auctionatorBridge),
    tostring(self.config.tooltips)))
end

function TP:BridgeTest(itemID)
  itemID = tonumber(itemID) or 2318
  local db = Auctionator and Auctionator.Database
  if not db then
    self:Print(L["Auctionator is not loaded"])
    return
  end

  local dbKey = tostring(itemID)
  local keys = keysFor(dbKey)
  local our, ourSource = ourEntry(dbKey)
  local originals = self.bridge and self.bridge.originals
  local originalPrice = originals and originals.GetPrice and originals.GetPrice(db, dbKey) or nil
  local originalAge = originals and originals.GetPriceAge and originals.GetPriceAge(db, dbKey) or nil
  local currentPrice = db.GetPrice and db.GetPrice(db, dbKey) or nil
  local currentAge = db.GetPriceAge and db.GetPriceAge(db, dbKey) or nil

  self:Print(string.format(L["bridgetest item=%s keys=%s"], itemID, table.concat(keys, ",")))
  self:Print(string.format(L["  our=%s  source=%s  ageSec=%s"],
    tostring(our and our.p), tostring(ourSource), tostring(our and our.t and (time() - our.t))))
  self:Print(string.format(L["  original=%s  ageDays=%s"],
    tostring(originalPrice), tostring(originalAge)))
  self:Print(string.format(L["  current=%s  ageDays=%s"],
    tostring(currentPrice), tostring(currentAge)))
  self:Print(string.format(L["  bridge=%s  tooltips=%s"],
    tostring(self.bridge and self.bridge.active), tostring(self.config.tooltips)))
end
