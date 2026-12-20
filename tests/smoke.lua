-- Minimaler WoW-API-Nachbau für einen Rauchtest aller Module
local ADDON_DIR = ...
local now, clock = 1766000000, 100

-- generisches "macht alles"-Objekt für Frames, Texturen, FontStrings
local function Widget()
  local w = { scripts = {}, shown = false, text = "" }
  return setmetatable(w, { __index = function(t, k)
    if k == "SetScript" then return function(self, n, f) self.scripts[n] = f end end
    if k == "HookScript" then return function(self, n, f) self.scripts[n] = f end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "IsShown" then return function(self) return self.shown end end
    if k == "SetText" then return function(self, s) self.text = s end end
    if k == "GetWidth" then return function() return 632 end end
    if k:match("^Create") then return function() return Widget() end end
    return function() end
  end })
end

local events = {}
_G.CreateFrame = function(_, name, parent, template)
  local f = Widget()
  f.RegisterEvent = function(self, e) events[e] = self end
  f.SetPoint = function(self, point, rel)
    if rel == self then error("Action[SetPoint] failed because[Cannot anchor to itself]") end
    self.anchor = rel
  end
  -- Blizzards Reiter-Vorlage trägt sich beim Erzeugen selbst in die Reiterliste ein
  if template == "AuctionHouseFrameDisplayModeTabTemplate" and parent and type(parent.Tabs) == "table" then
    table.insert(parent.Tabs, f)
  end
  return f
end
UIParent = Widget(); GameTooltip = Widget(); Minimap = Widget();
AuctionHouseFrame = Widget(); AuctionHouseFrame.Tabs = { Widget(), Widget() }
local posted
AuctionHouseFrame.SetPostItem = function(self, loc) posted = loc end
AuctionHouseFrame.SearchBar = { SearchBox = Widget() }
AuctionHouseFrame.SetDisplayMode = function(self, mode) self.displayMode = mode end
function hooksecurefunc(t, name, post)
  local orig = t[name]
  t[name] = function(...) local r = { orig(...) }; post(...); return unpack(r) end
end
local selectedTab
function PanelTemplates_SetNumTabs(f, n) f.numTabs = n end
function PanelTemplates_SetTab(f, id) selectedTab = id end
function PanelTemplates_TabResize() end
ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s } end } UISpecialFrames = {}; NUM_BAG_SLOTS = 4
function time() return now end
function GetTime() return clock end
function date(...) return os.date(...) end
function GetRealmName() return "Forever-Normal" end
function UnitFactionGroup() return "Horde" end
function GetRealZoneText() return "Brachland" end
local currentTarget
function UnitGUID(u) return u == "target" and currentTarget or nil end
function UnitName(u) return u == "target" and "Ebenenschreiter" or nil end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function tinsert(t, v) table.insert(t, v) end
function strsplit(sep, s) local out = {} for p in (s .. sep):gmatch("(.-)" .. sep:gsub("%-", "%%-")) do out[#out+1] = p end return unpack(out) end
bit = { band = function(a, b) local r, bitv = 0, 1 while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + bitv end a, b, bitv = math.floor(a/2), math.floor(b/2), bitv*2 end return r end }
local printed = {}
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end printed[#printed+1] = table.concat(t, " ") end
SlashCmdList = {}
local timers = {}
C_Timer = {
  After = function(_, f) timers[#timers+1] = f end,
  NewTimer = function(_, f) timers[#timers+1] = f; return { Cancel = function() end } end,
  NewTicker = function() return { Cancel = function() end } end,
}
local function runTimers() local guard = 0 while #timers > 0 and guard < 10000 do local f = table.remove(timers, 1) f() guard = guard + 1 end end
local money = 50000
function GetMoney() return money end
C_Item = {
  GetItemInfo = function(id) return "Item" .. id, "link", 2, 1, 1, "Tradegoods", "", 20, "", 1, 25 end,
  GetItemIconByID = function() return 134400 end,
  RequestLoadItemDataByID = function() end,
}
ITEM_QUALITY_COLORS = { [2] = { hex = "|cff1eff00" } }
C_Container = {
  GetContainerNumSlots = function(bag) return bag == 0 and 2 or 0 end,
  GetContainerItemInfo = function(bag, slot) return { itemID = (slot == 1) and 2318 or 9999, stackCount = 10, isBound = false } end,
}
TooltipDataProcessor = { AddTooltipPostCall = function() end }
Enum = { TooltipDataType = { Item = 0, Unit = 2 }, LootSlotType = { Item = 1, Money = 2 } }

-- Combat log / Loot
local cle
function CombatLogGetCurrentEventInfo() return unpack(cle) end
local loot = {}
function GetNumLootItems() return #loot end
function GetLootSlotType(i) return loot[i].type end
function GetLootSlotLink(i) return loot[i].link end
function GetLootSourceInfo(i) return loot[i].guid, loot[i].qty end
function IsFishingLoot() return false end

-- AH
local auctions = {}
C_AuctionHouse = {
  ReplicateItems = function() end,
  IsSellItemValid = function() return true end,
  GetNumReplicateItems = function() return #auctions end,
  GetReplicateItemInfo = function(idx)
    local a = auctions[idx + 1]
    return "n", 1, a.count, 1, true, 1, 0, 0, 0, a.buyout, 0, false, nil, "x", "x", 0, a.item, true
  end,
}

-- Auctionator-API nachbauen
local atrCallback
Auctionator = { API = { v1 = {
  GetAuctionPriceByItemID = function(caller, id) assert(caller == "GoldScout"); if id == 9999 then return 4200 elseif id == 2318 then return 1 end end,
  GetAuctionAgeByItemID = function(_, id) return 0 end,
  RegisterForDBUpdate = function(caller, cb) atrCallback = cb end,
} } }

-- Addon laden
local ns = {}
for _, f in ipairs({ "Core.lua", "Analysis.lua", "Loot.lua", "Auction.lua", "Auctionator.lua", "Tooltip.lua", "UI.lua", "AHTab.lua", "Minimap.lua" }) do
  assert(loadfile(ADDON_DIR .. "/" .. f))("GoldScout", ns)
end
local function fire(e, ...) local fr = events[e]; assert(fr, "Event nicht registriert: " .. e); fr.scripts.OnEvent(fr, e, ...) end

fire("PLAYER_LOGIN")
assert(GoldScoutDB and ns.realm, "DB init")

-- 12 Tage AH-Scans simulieren
for day = 1, 12 do
  wipe(auctions)
  local price = (day == 12) and 60 or 100  -- heute billig
  for i = 1, 30 do auctions[#auctions+1] = { item = 2318, count = 5, buyout = price * 5 * 100 } end
  auctions[#auctions+1] = { item = 4306, count = 20, buyout = 20 * 1500 }
  fire("AUCTION_HOUSE_SHOW")
  runTimers()
  assert(#auctions > 0)
  ns.StartScan(true)
  fire("REPLICATE_ITEM_LIST_UPDATE")
  runTimers()
  now = now + 86400
end
now = now - 86400
assert(ns.realm.prices[2318], "Preise gespeichert")

-- Kills + Loot + Kürschnern
for k = 1, 12 do
  local guid = "Creature-0-1-2-3-3035-" .. k
  clock = clock + 30
  currentTarget = guid
  loot = { { type = 1, link = "|Hitem:2318::|h", guid = guid, qty = 2 }, { type = 2, guid = guid, qty = 1 } }
  fire("LOOT_READY")
  money = money + 150
  fire("LOOT_CLOSED"); runTimers()
  loot = { { type = 1, link = "|Hitem:4306::|h", guid = guid, qty = 1 } }
  fire("LOOT_READY"); fire("LOOT_CLOSED"); runTimers()
end
assert(events["COMBAT_LOG_EVENT_UNFILTERED"] == nil, "Kampflog ist in Forever gesperrt und darf nicht abonniert werden")
local m = GoldScoutDB.mobs[3035]
assert(m.kills == 12 and m.loots == 12 and m.gathers == 12 and m.money == 1800, "Loot-Daten")
assert(m.name == "Ebenenschreiter", "Mob-Name aus Ziel")

-- Auctionator: Update-Rückruf -> Preise übernehmen
assert(atrCallback, "RegisterForDBUpdate aufgerufen")
atrCallback(); runTimers()
local today = math.floor(now / 86400)
local _, mk9, q9 = ns.Analysis.Decode(ns.realm.prices[9999] and ns.realm.prices[9999][today])
assert(mk9 == 4200 and q9 == 0, "Auctionator-Preis übernommen (Menge unbekannt)")
local _, mk2318, q2318 = ns.Analysis.Decode(ns.realm.prices[2318][today])
assert(q2318 > 0 and mk2318 ~= 1, "Eigener Scan von heute hat Vorrang")
io.write("Auctionator-Import: ok, ", tostring(ns.realm.lastImportCount), " Preis(e)\n")
SlashCmdList.GOLDSCOUT("auctionator"); assert(GoldScoutDB.settings.useAuctionator == false)
SlashCmdList.GOLDSCOUT("auctionator"); runTimers(); assert(GoldScoutDB.settings.useAuctionator == true)

-- AH-Reiter (Standard): Reiter hinten an der Leiste, Inhalt per SetDisplayMode
fire("AUCTION_HOUSE_SHOW"); runTimers()
for _, l in ipairs(printed) do if l:find("Fehler") or l:find("Reiter konnte") then io.write(l, "\n") end end
local P = ns.AHTab
assert(P.isTab and P.content and P.tabButton, "AH-Reiter angelegt")
assert(#AuctionHouseFrame.Tabs == 3 and AuctionHouseFrame.numTabs == 3, "Reiter genau einmal in Blizzards Leiste")
assert(AuctionHouseFrame.Tabs[3] == P.tabButton, "GoldScout ist der letzte Reiter")
assert(P.tabButton.anchor == AuctionHouseFrame.Tabs[2], "an den vorherigen Reiter verankert, nicht an sich selbst")
assert(not P.content:IsShown(), "Inhalt erst nach Klick sichtbar")
AuctionHouseFrame:SetDisplayMode(P.tabButton.displayMode)
assert(P.content:IsShown() and selectedTab == 3, "Reiter öffnet GoldScout-Inhalt")
P.mode = "bags"; P:Refresh()
assert(#P.data >= 1, "Taschen-Eintrag erwartet")
io.write("AH-Reiter Taschen: ", #P.data, " Einträge, erster: ", tostring(P.data[1].tag), " ", ns.FormatMoney(P.data[1].price), "\n")
assert(#P.content.shownCols == 5, "Reiter zeigt alle 5 Spalten")
P.content.rows[1].scripts.OnClick(P.content.rows[1])
assert(posted and posted.bag == 0, "Item ins Verkaufsfenster gelegt")
P.mode = "buy"; P:Refresh()
io.write("AH-Reiter Einkaufen: ", #P.data, " Einträge\n")
if P.data[1] then P.content.rows[1].scripts.OnClick(P.content.rows[1]) end
AuctionHouseFrame:SetDisplayMode({ "SearchBar" })
assert(not P.content:IsShown(), "Blizzard-Reiter blendet GoldScout aus")

-- Ausweichmodus Seitenpanel
P.content, P.tabButton, P.isTab = nil, nil, nil
GoldScoutDB.settings.ahMode = "panel"
fire("AUCTION_HOUSE_SHOW"); runTimers()
assert(not P.isTab and P.content:IsShown(), "Seitenpanel offen")
P:Refresh()
assert(#P.content.shownCols == 2, "Seitenpanel zeigt nur Pflichtspalten")
P:Toggle(); assert(GoldScoutDB.settings.ahPanelOpen == false, "Panel schließen merkt sich Zustand")
GoldScoutDB.settings.ahMode = "tab"

-- Fenster öffnen, alle Tabs
SlashCmdList.GOLDSCOUT("")
for _, tab in ipairs({ "buy", "sell", "deals", "trends", "farm", "zones" }) do
  ns.UI:SetTab(tab)
  io.write(string.format("Tab %-7s %d Einträge\n", tab, #ns.UI.data))
end
ns.UI:SetTab("buy")
assert(#ns.UI.data >= 1, "Kaufvorschlag nach Preisrutsch erwartet")
fire("ADDON_ACTION_BLOCKED", "GoldScout", "TestFunktion()")
fire("ADDON_ACTION_BLOCKED", "AnderesAddon", "Egal()")
assert(#GoldScoutDB.blocked == 1 and GoldScoutDB.blocked[1]:find("TestFunktion"), "Blockiert-Protokoll")
SlashCmdList.GOLDSCOUT("fehler")
SlashCmdList.GOLDSCOUT("minimap")
assert(GoldScoutDB.settings.minimapHide == true, "Minimap ausblenden")
SlashCmdList.GOLDSCOUT("minimap")
assert(GoldScoutDB.settings.minimapHide == false, "Minimap einblenden")
GoldScout_OnAddonCompartmentClick("GoldScout", "LeftButton")
SlashCmdList.GOLDSCOUT("status")
SlashCmdList.GOLDSCOUT("help")
for _, l in ipairs(printed) do io.write("  > ", l, "\n") end
io.write("SMOKE OK\n")
for _, l in ipairs(printed) do assert(not l:find("Fehler"), "Laufzeitfehler: " .. l) end
