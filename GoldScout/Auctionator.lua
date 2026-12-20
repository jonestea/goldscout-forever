-- GoldScout – Auctionator-Anbindung
-- Übernimmt Preise aus Auctionators Scans über dessen offizielle API (Auctionator.API.v1),
-- damit du nicht doppelt scannen musst.
--
-- Was die API liefert: den zuletzt gesehenen Tiefstpreis pro Item und (in neueren Versionen)
-- wie viele Tage dieser Preis alt ist. Was sie NICHT liefert: Angebotsmengen, einzelne Angebote
-- und eine Liste aller gescannten Items. Darum:
--   * übernommen wird nur, was Auctionator HEUTE gesehen hat
--   * geprüft werden alle Items, die GoldScout kennt (Preisverlauf, Taschen, Mob-Drops, Tooltips)
--   * ein eigener GoldScout-Scan von heute hat Vorrang (er kennt Mengen und Schnäppchen)
local ADDON, ns = ...
local AI = {}
ns.Auctionator = AI

local API
local function Available()
  API = type(Auctionator) == "table" and type(Auctionator.API) == "table" and Auctionator.API.v1 or nil
  return type(API) == "table" and type(API.GetAuctionPriceByItemID) == "function"
end

function AI.Enabled()
  return ns.db and ns.db.settings.useAuctionator ~= false and Available()
end

-- Preis von heute oder nil
local function PriceToday(itemID)
  local ok, price = pcall(API.GetAuctionPriceByItemID, ADDON, itemID)
  if not ok or type(price) ~= "number" or price <= 0 then return end
  if type(API.GetAuctionAgeByItemID) == "function" then
    local ok2, age = pcall(API.GetAuctionAgeByItemID, ADDON, itemID)
    if ok2 and type(age) == "number" and age > 0 then return end
  end
  return price
end

-- Ein Item übernehmen. Rückgabe: true, wenn ein Preis gespeichert wurde.
function AI.ImportItem(itemID, today)
  if not AI.Enabled() then return false end
  local price = PriceToday(itemID)
  if not price then return false end
  local r = ns.realm
  local hist = r.prices[itemID]
  if hist then
    local _, _, qty = ns.Analysis.Decode(hist[today])
    if qty and qty > 0 then return false end   -- eigener Scan von heute hat Vorrang
  else
    hist = {}
    r.prices[itemID] = hist
  end
  -- Menge 0 = "unbekannt" (Quelle Auctionator)
  hist[today] = ns.Analysis.Encode(price, price, 0)
  return true
end

local function Candidates()
  local set = {}
  for id in pairs(ns.realm.prices) do set[id] = true end
  for id in pairs(ns.BagItems()) do set[id] = true end
  for _, m in pairs(ns.db.mobs) do
    for id in pairs(m.items or {}) do set[id] = true end
    for id in pairs(m.gather or {}) do set[id] = true end
  end
  local list = {}
  for id in pairs(set) do list[#list + 1] = id end
  return list
end

local importing = false
function AI.ImportAll(reason)
  if importing or not (ns.realm and AI.Enabled()) then return end
  importing = true
  ns.Mark("Auctionator-Preise übernehmen")
  local list, today = Candidates(), ns.Today()
  local i, n = 1, 0
  local function step()
    local last = math.min(i + 499, #list)
    for k = i, last do
      if AI.ImportItem(list[k], today) then n = n + 1 end
    end
    i = last + 1
    if i <= #list then
      C_Timer.After(0, step)
      return
    end
    importing = false
    local r = ns.realm
    r.lastImport = time()
    r.lastImportCount = n
    if n > 0 then
      r.scanDays = r.scanDays or {}
      r.scanDays[today] = true
    end
    if n >= 20 or reason == "manual" then
      ns.Print(string.format("%d Preise aus Auctionator übernommen (von %d geprüften Items).", n, #list))
    end
    if ns.UI then ns.UI:Refresh() end
    if ns.AHTabRefresh then ns.AHTabRefresh() end
  end
  step()
end

-- Auctionator meldet neue Daten (Vollscan fertig oder Suche verarbeitet) – kurz bündeln
local timer
local function OnDBUpdate()
  if timer then timer:Cancel() end
  timer = C_Timer.NewTimer(3, function()
    timer = nil
    AI.ImportAll("update")
  end)
end

function AI.LastImportText()
  local r = ns.realm
  if not (r and r.lastImport and r.lastImport > 0) then return nil end
  return "vor " .. math.floor((time() - r.lastImport) / 60) .. " Min."
end

function AI.ImportedToday()
  local r = ns.realm
  return r and r.lastImport and math.floor(r.lastImport / 86400) == ns.Today() and (r.lastImportCount or 0) > 0
end

ns.OnInit(function()
  if ns.db.settings.useAuctionator == nil then ns.db.settings.useAuctionator = true end
  if not Available() then return end
  if type(API.RegisterForDBUpdate) == "function" then
    local ok = pcall(API.RegisterForDBUpdate, ADDON, OnDBUpdate)
    if not ok then ns.Print("Auctionator gefunden, aber Update-Meldungen ließen sich nicht abonnieren.") end
  end
  if ns.db.settings.useAuctionator then
    ns.Print("Auctionator erkannt – GoldScout übernimmt dessen Scan-Preise. (/gs auctionator zum Abschalten)")
    -- Falls Auctionator heute schon gescannt hat
    C_Timer.After(5, function() AI.ImportAll("login") end)
  end
end)
