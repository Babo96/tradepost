local ADDON, TP = ...
local L = TP.L

-- The local DB keeps every price; this table is only the upload buffer. One
-- unacknowledged scan is enough because the companion polls the file every
-- few seconds. A new scan replaces the previous one.
local MAX_SCANS = 1

function TP:ExportDB()
  TRADEPOST_EXPORT = TRADEPOST_EXPORT or {}
  TRADEPOST_EXPORT.version = 1
  -- Actual client locale: item names in the local cache are in this language.
  TRADEPOST_EXPORT.locale = (GetLocale and GetLocale()) or "enUS"
  TRADEPOST_EXPORT.scans = TRADEPOST_EXPORT.scans or {}
  while #TRADEPOST_EXPORT.scans > MAX_SCANS do
    table.remove(TRADEPOST_EXPORT.scans, 1)
  end
  return TRADEPOST_EXPORT
end

function TP:SaveExport()
  TRADEPOST_EXPORT = TRADEPOST_EXPORT or {}
  TRADEPOST_EXPORT.locale = (GetLocale and GetLocale()) or "enUS"
  local saver = (C_AddOns and C_AddOns.SaveAddOns) or SaveAddOns
  if type(saver) ~= "function" then
    self:Print(L["SaveAddOns is not available; export will be written on /reload"])
    return false
  end
  local ok, err = pcall(saver)
  if not ok then
    self:ReportError("export-save", err)
    return false
  end
  self.lastSave = time()
  return true
end

-- One ASCII record per scan:
--   market|scanned_at|key,price,quantity,listings;key,price,...
-- The companion parses this without needing a Lua interpreter.
function TP:RecordExport(marketKey, timestamp, accumulator)
  local parts = {}
  for key, raw in pairs(accumulator) do
    local entry = self.DecodePrice(raw)
    if entry and entry.p and entry.q and entry.n then
      parts[#parts + 1] = string.format(
        "%s,%s,%s,%s",
        key,
        self.IntString(math.floor(entry.p + 0.5)),
        self.IntString(entry.q),
        self.IntString(entry.n)
      )
    end
  end

  local payload = table.concat({
    marketKey,
    tostring(timestamp),
    table.concat(parts, ";"),
  }, "|")

  local db = self:ExportDB()
  table.insert(db.scans, payload)
  while #db.scans > MAX_SCANS do
    table.remove(db.scans, 1)
  end
  db.lastRecord = timestamp
  db.lastSize = #payload
  self:SaveExport()
end

-- The Forever client throttles/defers SavedVariables writes. Retry the flush
-- for several minutes so a completed scan reaches the companion as soon as the
-- client permits a write, without any manual /tradepost export save.
function TP:ScheduleExportRetry()
  if self.exportRetry then
    self.exportRetry:Cancel()
    self.exportRetry = nil
  end
  local attempts = 0
  self.exportRetry = C_Timer.NewTicker(60, function()
    attempts = attempts + 1
    self:SaveExport()
    if attempts >= 6 then
      self.exportRetry:Cancel()
      self.exportRetry = nil
    end
  end)
end

function TP:ClearExport()
  local db = self:ExportDB()
  db.scans = {}
  db.lastRecord = nil
  db.lastSize = nil
  self:Print(L["export buffer cleared"])
end

-- Testing helper: turn the current local DB into an export record without
-- scanning again. The record keeps the last scan timestamp, so it does not
-- pretend the data is newer than it is.
function TP:ExportLocal()
  local db = self:LocalDB()
  local count = 0
  for _ in pairs(db.prices or {}) do
    count = count + 1
  end
  if count == 0 then
    self:Print(L["local DB is empty; run /tradepost scan after the client throttle"])
    return
  end
  local timestamp = db.lastScan or time()
  self:RecordExport(self:MarketKey(), timestamp, db.prices)
  self:Print(string.format(L["exported %d local prices for %s (scan %s)"],
    count, self:MarketKey(), date("%H:%M", timestamp)))
end

function TP:ExportStatus()
  local db = self:ExportDB()
  self:Print(string.format(L["export: %d scan(s), last %s"], #db.scans,
    (db.lastRecord and date("%Y-%m-%d %H:%M", db.lastRecord) or L["never"])) ..
    (db.lastSize and string.format(L[" (%d bytes)"], db.lastSize) or ""))
  self:Print(string.format(L["live flush: %s (C_AddOns.SaveAddOns)"],
    (self.lastSave and string.format(L["last %s"], date("%H:%M:%S", self.lastSave)) or L["not yet"])))
  self:Print(L["SavedVariables: TRADEPOST_EXPORT (also written on /reload or logout)"])
end
