local ADDON, TP = ...
local L = TP.L

local MAX_AGE = 21 * 24 * 60 * 60
local TREND_MAX_DAYS = 2

function TP:LocalDBFor(marketKey)
  TRADEPOST_DB = TRADEPOST_DB or {}
  TRADEPOST_DB.markets = TRADEPOST_DB.markets or {}
  local db = TRADEPOST_DB.markets[marketKey]
  if not db then
    db = { prices = {}, lastScan = 0, lastScanMarket = nil }
    TRADEPOST_DB.markets[marketKey] = db
  end
  db.prices = db.prices or {}
  return db
end

function TP:LocalDB()
  return self:LocalDBFor(self:MarketKey())
end

function TP:SetLocalPriceFor(marketKey, key, price, quantity, listings, timestamp)
  local db = self:LocalDBFor(marketKey)
  db.prices[key] = self.EncodePrice({
    p = price,
    q = quantity,
    n = listings,
    t = timestamp,
  })
  self:RecordTrend(marketKey, key, price, timestamp)
end

function TP:SetLocalPrice(key, price, quantity, listings, timestamp)
  self:SetLocalPriceFor(self:MarketKey(), key, price, quantity, listings, timestamp)
end

function TP:GetLocalPrice(keys)
  local db = self:LocalDB()
  for _, key in ipairs(keys) do
    local entry = self.DecodePrice(db.prices[key])
    if entry then
      return entry, key
    end
  end
  return nil
end

-- Daily price snapshot per market/key. One small entry per key:
--   trend[market][key] = { d = day, p = today, v = previous close }
-- The previous close is only replaced when the day rolls over, so repeated
-- scans during the same day keep the same 24h comparison.
function TP:TrendDBFor(marketKey)
  TRADEPOST_DB = TRADEPOST_DB or {}
  TRADEPOST_DB.trend = TRADEPOST_DB.trend or {}
  local trend = TRADEPOST_DB.trend[marketKey]
  if not trend then
    trend = {}
    TRADEPOST_DB.trend[marketKey] = trend
  end
  return trend
end

function TP:RecordTrend(marketKey, key, price, timestamp)
  price = tonumber(price)
  if not price or price <= 0 or not key then
    return
  end
  local trend = self:TrendDBFor(marketKey)
  local day = math.floor((tonumber(timestamp) or time()) / 86400)
  local entry = trend[key]
  if type(entry) ~= "table" or not entry.p then
    trend[key] = { d = day, p = price }
    return
  end
  if (tonumber(entry.d) or 0) < day then
    entry.v = entry.p
    entry.d = day
    entry.p = price
  else
    -- Same day: update the current price but keep the previous close.
    entry.p = price
    entry.d = tonumber(entry.d) or day
  end
end

function TP:GetTrend(keys, marketKey)
  local trend = TRADEPOST_DB and TRADEPOST_DB.trend
    and TRADEPOST_DB.trend[marketKey or self:MarketKey()]
  if not trend then
    return nil
  end
  local today = math.floor(time() / 86400)
  for _, key in ipairs(keys or {}) do
    local entry = trend[key]
    if type(entry) == "table" and entry.p and entry.v and entry.v > 0
      and entry.d and (today - entry.d) <= 1 then
      return (entry.p - entry.v) / entry.v * 100, entry
    end
  end
  return nil
end

function TP:ClearTrend(marketKey)
  if TRADEPOST_DB and TRADEPOST_DB.trend then
    TRADEPOST_DB.trend[marketKey or self:MarketKey()] = {}
  end
end

function TP:PruneTrend(marketKey)
  local trend = TRADEPOST_DB and TRADEPOST_DB.trend
    and TRADEPOST_DB.trend[marketKey]
  if not trend then
    return
  end
  local today = math.floor(time() / 86400)
  for key, entry in pairs(trend) do
    local day = type(entry) == "table" and tonumber(entry.d) or nil
    if not day or (today - day) > TREND_MAX_DAYS then
      trend[key] = nil
    end
  end
end

function TP:ClearLocal()
  local db = self:LocalDB()
  db.prices = {}
  db.lastScan = 0
  self:ClearTrend()
  self:Print(string.format(L["local prices cleared for %s"], self:MarketKey()))
end

function TP:PruneLocal()
  if not TRADEPOST_DB or not TRADEPOST_DB.markets then
    return
  end
  local now = time()
  for _, db in pairs(TRADEPOST_DB.markets) do
    for key, raw in pairs(db.prices or {}) do
      local entry = self.DecodePrice(raw)
      if not entry or not entry.t or (now - entry.t) > MAX_AGE then
        db.prices[key] = nil
      end
    end
  end
  -- Keep the trend table tiny: one entry per active key, two days max.
  for marketKey in pairs(TRADEPOST_DB.trend or {}) do
    self:PruneTrend(marketKey)
  end
end
