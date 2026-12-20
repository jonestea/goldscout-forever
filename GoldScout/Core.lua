-- GoldScout – Core: Namespace, Datenbank, Hilfsfunktionen, Events, Slash-Befehle
local ADDON, ns = ...

ns.VERSION = "0.1.7"
ns.AH_CUT = 0.05          -- Auktionshausgebühr beim Verkauf
ns.HISTORY_DAYS = 30      -- so viele Tage Preisverlauf werden behalten

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
ns.GetItemInfo = GetItemInfo

---------------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------------
function ns.Print(...)
  print("|cffffd200GoldScout:|r", ...)
end

-- Tagesnummer (UTC). Alle Preise eines Tages landen unter diesem Schlüssel.
function ns.Today()
  return math.floor(time() / 86400)
end

function ns.FormatMoney(c)
  if not c then return "-" end
  c = math.floor(c + 0.5)
  local neg = c < 0
  if neg then c = -c end
  local g = math.floor(c / 10000)
  local s = math.floor((c % 10000) / 100)
  local cu = c % 100
  local out
  if g > 0 then
    out = string.format("%dg %02ds", g, s)
  elseif s > 0 then
    out = string.format("%ds %02dc", s, cu)
  else
    out = string.format("%dc", cu)
  end
  return (neg and "-" or "") .. out
end

function ns.FormatPct(x)
  if not x then return "-" end
  local p = math.floor(x * 100 + (x >= 0 and 0.5 or -0.5))
  return (p > 0 and "+" or "") .. p .. " %"
end

function ns.NpcIDFromGUID(guid)
  if not guid then return end
  local unitType, _, _, _, _, npcID = strsplit("-", guid)
  if unitType == "Creature" or unitType == "Vehicle" then
    return tonumber(npcID)
  end
end

function ns.ItemIDFromLink(link)
  if link then return tonumber(link:match("item:(%d+)")) end
end

function ns.ItemName(itemID)
  local name, _, quality = GetItemInfo(itemID)
  if name then
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    return (color and color.hex or "|cffffffff") .. name .. "|r", true
  end
  if C_Item and C_Item.RequestLoadItemDataByID then
    C_Item.RequestLoadItemDataByID(itemID)
  end
  return "Item #" .. itemID, false
end

function ns.ItemIcon(itemID)
  if C_Item and C_Item.GetItemIconByID then
    return C_Item.GetItemIconByID(itemID)
  end
  return GetItemIcon and GetItemIcon(itemID)
end

function ns.VendorPrice(itemID)
  local sell = select(11, GetItemInfo(itemID))
  return sell or 0
end

-- Wert eines Items für dich: max(AH-Marktpreis nach Gebühr, Händlerpreis)
function ns.ItemValue(itemID)
  local ah = 0
  local hist = ns.realm and ns.realm.prices[itemID]
  if hist then
    local _, market = ns.Analysis.Latest(hist, ns.Today(), ns.HISTORY_DAYS)
    if market then ah = market * (1 - ns.AH_CUT) end
  end
  local vendor = ns.VendorPrice(itemID)
  if ah >= vendor then return ah, "AH" end
  return vendor, "Händler"
end

---------------------------------------------------------------------------
-- Datenbank
---------------------------------------------------------------------------
local DEFAULT_SETTINGS = {
  minDiscount = 0.20,   -- Kaufvorschlag ab 20 % unter Median
  minProfit   = 200,    -- mind. 2 Silber Gewinn pro Stück nach Gebühr
  minDays     = 4,      -- mind. 4 Tage Preisdaten
  minSamples  = 10,     -- mind. 10 Kills, bevor ein Mob im Ranking auftaucht
  dealRatio   = 0.60,   -- Schnäppchen: Angebot ≤ 60 % des Medians
  minValue    = 1000,   -- Stapel unter 10 Silber Gesamtwert: "Lohnt kaum"
  vendorMargin = 0.15,  -- AH muss nach Gebühr ≥ 15 % mehr bringen als der Händler
  ahMode      = "tab",  -- "tab" = Reiter im AH, "panel" = Seitenpanel
}

local function InitDB()
  GoldScoutDB = GoldScoutDB or {}
  local db = GoldScoutDB
  db.version = 1
  db.realms = db.realms or {}
  db.mobs = db.mobs or {}     -- Droptables sind überall gleich -> nicht pro Markt
  db.zones = db.zones or {}
  db.settings = db.settings or {}
  for k, v in pairs(DEFAULT_SETTINGS) do
    if db.settings[k] == nil then db.settings[k] = v end
  end

  -- Märkte sind pro Regelwerk/Fraktion getrennt
  local key = (GetRealmName() or "?") .. " - " .. (UnitFactionGroup("player") or "?")
  db.realms[key] = db.realms[key] or {}
  local r = db.realms[key]
  r.prices = r.prices or {}     -- [itemID] = { [tag] = "min:markt:menge" }
  r.bargains = r.bargains or {}
  r.lastScan = r.lastScan or 0
  r.lastScanCount = r.lastScanCount or 0
  -- Tage mit Preisdaten; für ältere Daten aus dem Verlauf rekonstruieren
  if not r.scanDays then
    r.scanDays = {}
    for _, hist in pairs(r.prices) do
      for d in pairs(hist) do r.scanDays[d] = true end
    end
  end

  ns.db, ns.realm, ns.realmKey = db, r, key
end

---------------------------------------------------------------------------
-- Event-Verteilung
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
ns.frame = frame
ns.handlers = {}
ns.initFns = {}

function ns.On(event, fn)
  if not ns.handlers[event] then
    ns.handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(ns.handlers[event], fn)
end

function ns.OnInit(fn)
  table.insert(ns.initFns, fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
  local list = ns.handlers[event]
  if not list then return end
  for _, fn in ipairs(list) do
    local ok, err = pcall(fn, ...)
    if not ok then ns.Print("|cffff4040Fehler (" .. event .. "):|r " .. tostring(err)) end
  end
end)

---------------------------------------------------------------------------
-- Diagnose: welche Blizzard-Funktion wurde blockiert, und was tat GoldScout gerade?
---------------------------------------------------------------------------
ns.lastAction = "nichts"
function ns.Mark(action) ns.lastAction = action end

local function OnBlocked(kind, addon, func)
  if addon ~= ADDON then return end
  local entry = string.format("%s  %s: %s  (zuletzt: %s, Kampf: %s)", date("%d.%m. %H:%M:%S"), kind,
    tostring(func), ns.lastAction, (InCombatLockdown and InCombatLockdown()) and "ja" or "nein")
  if ns.db then
    ns.db.blocked = ns.db.blocked or {}
    table.insert(ns.db.blocked, 1, entry)
    for i = #ns.db.blocked, 21, -1 do ns.db.blocked[i] = nil end
  end
  ns.Print("|cffff8040Blockiert:|r " .. tostring(func) .. " (zuletzt: " .. ns.lastAction .. ") – mit /gs fehler anzeigen")
end
ns.On("ADDON_ACTION_BLOCKED", function(addon, func) OnBlocked("BLOCKED", addon, func) end)
ns.On("ADDON_ACTION_FORBIDDEN", function(addon, func) OnBlocked("FORBIDDEN", addon, func) end)

ns.On("PLAYER_LOGIN", function()
  InitDB()
  for _, fn in ipairs(ns.initFns) do fn() end
  ns.Print("v" .. ns.VERSION .. " geladen – Markt: " .. ns.realmKey .. ". Öffnen mit /gs oder Minimap-Button")
end)

---------------------------------------------------------------------------
-- Slash-Befehle
---------------------------------------------------------------------------
SLASH_GOLDSCOUT1 = "/gs"
SLASH_GOLDSCOUT2 = "/goldscout"
SlashCmdList.GOLDSCOUT = function(msg)
  msg = (msg or ""):lower()
  local cmd, arg = msg:match("^(%S*)%s*(.-)$")
  local s = ns.db and ns.db.settings
  if cmd == "" then
    ns.UI:Toggle()
  elseif cmd == "scan" then
    ns.StartScan(true)
  elseif cmd == "rabatt" and tonumber(arg) then
    s.minDiscount = tonumber(arg) / 100
    ns.Print("Kaufvorschläge ab " .. arg .. " % unter Median.")
  elseif cmd == "gewinn" and tonumber(arg) then
    s.minProfit = math.floor(tonumber(arg) * 100)
    ns.Print("Mindestgewinn pro Stück: " .. ns.FormatMoney(s.minProfit))
  elseif cmd == "minwert" and tonumber(arg) then
    s.minValue = math.floor(tonumber(arg) * 100)
    ns.Print("Stapel unter " .. ns.FormatMoney(s.minValue) .. " gelten als „Lohnt kaum“.")
  elseif cmd == "ahmodus" and (arg == "tab" or arg == "panel") then
    s.ahMode = arg
    ns.Print("AH-Ansicht: " .. (arg == "tab" and "Reiter" or "Seitenpanel") .. " – wird beim nächsten Öffnen des AH bzw. nach /reload aktiv.")
  elseif cmd == "kills" and tonumber(arg) then
    s.minSamples = tonumber(arg)
    ns.Print("Mobs erscheinen ab " .. arg .. " Kills im Ranking.")
  elseif cmd == "status" then
    local items = 0
    for _ in pairs(ns.realm.prices) do items = items + 1 end
    local mobs = 0
    for _ in pairs(ns.db.mobs) do mobs = mobs + 1 end
    ns.Print(string.format("Markt %s: %d Items mit Preisverlauf, %d Mobs erfasst. Letzter eigener Scan: %s",
      ns.realmKey, items, mobs, ns.realm.lastScan > 0 and date("%d.%m. %H:%M", ns.realm.lastScan) or "nie"))
    if ns.Auctionator and ns.Auctionator.Enabled() then
      ns.Print("Auctionator: an, letzte Übernahme " .. (ns.Auctionator.LastImportText() or "noch nie")
        .. " (" .. (ns.realm.lastImportCount or 0) .. " Preise)")
    end
  elseif cmd == "auctionator" then
    if not (Auctionator and Auctionator.API) then
      ns.Print("Auctionator ist nicht geladen.")
    else
      s.useAuctionator = not s.useAuctionator
      ns.Print("Preise aus Auctionator: " .. (s.useAuctionator and "an" or "aus"))
      if s.useAuctionator then ns.Auctionator.ImportAll("manual") end
    end
  elseif cmd == "import" then
    if ns.Auctionator and ns.Auctionator.Enabled() then ns.Auctionator.ImportAll("manual") else ns.Print("Auctionator nicht aktiv.") end
  elseif cmd == "minimap" then
    ns.SetMinimapButtonShown(ns.db.settings.minimapHide)
    ns.Print("Minimap-Button " .. (ns.db.settings.minimapHide and "ausgeblendet." or "eingeblendet."))
  elseif cmd == "fehler" then
    local list = ns.db.blocked or {}
    if #list == 0 then ns.Print("Keine blockierten Aktionen aufgezeichnet.") end
    for _, l in ipairs(list) do print("  " .. l) end
  elseif cmd == "resetloot" then
    wipe(ns.db.mobs); wipe(ns.db.zones)
    ns.Print("Loot- und Gebietsdaten gelöscht.")
  else
    ns.Print("Befehle:")
    print("  /gs – Fenster öffnen")
    print("  /gs minimap – Minimap-Button ein-/ausblenden")
    print("  /gs auctionator – Preise aus Auctionator an/aus")
    print("  /gs import – Auctionator-Preise jetzt übernehmen")
    print("  /gs scan – AH-Vollscan (Auktionshaus muss offen sein, max. alle 15 Min.)")
    print("  /gs rabatt 25 – Kaufvorschläge ab 25 % unter Median")
    print("  /gs gewinn 5 – Mindestgewinn 5 Silber pro Stück")
    print("  /gs minwert 10 – Stapel unter 10 Silber als „Lohnt kaum“ markieren")
    print("  /gs ahmodus tab|panel – GoldScout als AH-Reiter oder Seitenpanel")
    print("  /gs kills 10 – Mindest-Kills für das Farm-Ranking")
    print("  /gs status – Datenbestand anzeigen")
    print("  /gs fehler – von Blizzard blockierte Aktionen anzeigen")
    print("  /gs resetloot – Loot-Daten löschen")
  end
end
