local ADDON, TP = ...

-- Compact SavedVariables encoding for the local price DB and item cache.
-- The tables keep their keys, but each value is a string:
--   prices[key] = "price,qty,listings,scanned"
--   TRADEPOST_ITEMS[id] = "name\ticon\tclass\tsubclass\tquality\tvendor_sell"
-- This removes the per-entry table syntax that dominates the file size.
-- Decoders accept both strings and legacy tables, old 5-field item strings
-- (without vendor sell price), and CompactMigrate converts old tables once at load.

-- "%d" raises "integer overflow" once a value leaves 32-bit signed range.
-- Max-gold auctions exceed it (9,999,999g 99s 99c = 99,999,999,999 copper),
-- so encode large values with "%.0f" (no exponent) instead.
local INT_MIN, INT_MAX = -2147483648, 2147483647

function TP.IntString(value)
  local n = tonumber(value)
  if not n or n ~= n then
    n = 0
  end
  n = math.floor(n)
  if n >= INT_MIN and n <= INT_MAX then
    return string.format("%d", n)
  end
  return string.format("%.0f", n)
end

function TP.EncodePrice(entry)
  if type(entry) ~= "table" then
    return entry
  end
  local price = tonumber(entry.p) or 0
  local quantity = tonumber(entry.q) or 0
  local listings = tonumber(entry.n) or 0
  local scanned = tonumber(entry.t) or 0
  return string.format("%s,%s,%s,%s",
    TP.IntString(math.floor(price + 0.5)),
    TP.IntString(quantity),
    TP.IntString(listings),
    TP.IntString(scanned))
end

function TP.DecodePrice(value)
  if type(value) == "table" then
    return value
  end
  if type(value) ~= "string" then
    return nil
  end
  local p, q, n, t = value:match("^(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+)$")
  if not p then
    return nil
  end
  return {
    p = tonumber(p),
    q = tonumber(q),
    n = tonumber(n),
    t = tonumber(t),
  }
end

function TP.EncodeItem(meta)
  if type(meta) ~= "table" then
    return meta
  end
  local name = tostring(meta.n or ""):gsub("[\t\r\n]+", " ")
  return string.format("%s\t%d\t%d\t%d\t%d\t%s",
    name,
    tonumber(meta.i) or 0,
    tonumber(meta.c) or 0,
    tonumber(meta.s) or 0,
    tonumber(meta.q) or 1,
    TP.IntString(tonumber(meta.v) or 0))
end

function TP.DecodeItem(value)
  if type(value) == "table" then
    return value
  end
  if type(value) ~= "string" then
    return nil
  end
  local name, icon, classID, subclassID, quality, vendor =
    value:match("^([^\t]*)\t(%-?%d+)\t(%-?%d+)\t(%-?%d+)\t(%-?%d+)\t?(%-?%d*)$")
  if not name then
    return nil
  end
  return {
    n = name,
    i = tonumber(icon),
    c = tonumber(classID),
    s = tonumber(subclassID),
    q = tonumber(quality),
    v = tonumber(vendor) or 0,
  }
end

-- One-time conversion of legacy table entries. Safe to call on every load.
function TP:CompactMigrate()
  if TRADEPOST_DB and TRADEPOST_DB.markets then
    for _, db in pairs(TRADEPOST_DB.markets) do
      for key, entry in pairs(db.prices or {}) do
        if type(entry) == "table" then
          db.prices[key] = self.EncodePrice(entry)
        end
      end
    end
  end
  for id, meta in pairs(TRADEPOST_ITEMS or {}) do
    local decoded = self.DecodeItem(meta)
    if not decoded or not decoded.n or decoded.n == "" then
      -- Empty names came from old scans where the client had no item data.
      -- Drop them so the browser requests a real item cache entry.
      TRADEPOST_ITEMS[id] = nil
    elseif type(meta) == "table" then
      TRADEPOST_ITEMS[id] = self.EncodeItem(decoded)
    end
  end
end
