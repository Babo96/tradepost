local ADDON, TP = ...
local L = TP.L

TP.central = TP.central or {}

function TP:LoadCentral()
  self.central = {}
  if type(TRADEPOST_DATA) ~= "table" or TRADEPOST_DATA.schema ~= 1 then
    return
  end

  for marketKey, market in pairs(TRADEPOST_DATA.markets or {}) do
    local lookup = {}
    for _, item in ipairs(market.items or {}) do
      if item.k and item.p then
        lookup[item.k] = {
          p = item.p,
          q = item.q,
          n = item.n,
          t = item.t,
        }
      end
    end
    self.central[marketKey] = {
      generated = market.generated,
      version = market.version,
      lookup = lookup,
    }
  end
end

function TP:GetCentralPrice(keys)
  local market = self.central[self:MarketKey()]
  if not market then
    return nil
  end
  for _, key in ipairs(keys) do
    local entry = market.lookup[key]
    if entry then
      return entry, key, market
    end
  end
  return nil
end

function TP:CentralLabel()
  local market = self.central[self:MarketKey()]
  local base = market and string.format(L["base v%s"], tostring(market.version)) or L["base none"]
  local live = self.live and self.live[self:MarketKey()]
  if live and live.seq > 0 then
    return string.format(L["live seq %s + %s"], tostring(live.seq), base)
  end
  return base
end
