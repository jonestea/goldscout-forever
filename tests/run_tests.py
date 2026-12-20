import sys, pathlib
from lupa import lua51

ADDON = pathlib.Path(sys.argv[1])
lua = lua51.LuaRuntime(unpack_returned_tuples=True)

# 1) Syntax aller Dateien prüfen (kompilieren, nicht ausführen)
ok = True
for f in sorted(ADDON.glob("*.lua")):
    src = f.read_text(encoding="utf-8")
    res = lua.eval("function(s, n) local f, e = loadstring(s, n); if f then return 'ok' end return e end")(src, f.name)
    fn, err = (True, None) if res == 'ok' else (None, res)
    if fn is None:
        ok = False
        print("SYNTAX FAIL", f.name, err)
    else:
        print("syntax ok  ", f.name)
if not ok:
    sys.exit(1)

# 2) Analyse-Logik mit Testdaten
test = r'''
local src = ...
local ns = { AH_CUT = 0.05 }
ns.FormatMoney = function(c) return string.format("%.0fc", c) end
ns.FormatPct = function(x) return string.format("%+.0f%%", x * 100) end
assert(loadstring(src, "Analysis.lua"))("GoldScout", ns)
local A = ns.Analysis
local results = {}
local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end results[#results+1] = "ok: " .. msg end

-- Stats: günstigste 15 % gewichtet
local mn, mk, q = A.Stats({ 100, 10, 200, 50, 5000, 1 })
check(mn == 100 and q == 61, "Stats min/menge")
-- want = ceil(61*0.15)=10 -> alle 10 zu 100
check(math.abs(mk - 100) < 0.01, "Stats markt = guenstigste 15 %")

-- Encode/Decode
check(A.Encode(1.6, 2.4, 3) == "2:2:3", "Encode rundet")
local a, b, c = A.Decode("5:6:7")
check(a == 5 and b == 6 and c == 7, "Decode")

local set = { minDiscount = 0.20, minProfit = 200, minDays = 4, minSamples = 10, dealRatio = 0.6 }
local today = 20000
local prices = {}
-- Item 1: stabil 1000c, heute 600c -> Kaufvorschlag
prices[1] = {}
for d = 1, 14 do prices[1][today - d] = A.Encode(950, 1000, 40) end
prices[1][today] = A.Encode(580, 600, 40)
-- Item 2: stabil, heute normal -> kein Vorschlag
prices[2] = {}
for d = 0, 14 do prices[2][today - d] = A.Encode(950, 1000, 40) end
-- Item 3: zu wenig Tage
prices[3] = { [today] = A.Encode(100, 100, 5), [today-1] = A.Encode(500, 500, 5) }
-- Item 4: fällt stark seit Tagen -> Vorschlag, aber mit Warnung
prices[4] = {}
for d = 3, 14 do prices[4][today - d] = A.Encode(1900, 2000, 40) end
prices[4][today - 2] = A.Encode(1100, 1200, 40)
prices[4][today - 1] = A.Encode(1000, 1100, 40)
prices[4][today] = A.Encode(900, 1000, 40)
-- Item 5: faellt, aber trotzdem noch klar unter Wiederverkaufsniveau -> Vorschlag mit Warnung
prices[5] = {}
for d = 3, 14 do prices[5][today - d] = A.Encode(1900, 2000, 40) end
prices[5][today - 2] = A.Encode(1600, 1700, 40)
prices[5][today - 1] = A.Encode(1600, 1650, 40)
prices[5][today] = A.Encode(900, 1000, 40)

local buy = A.BuyList(prices, today, set)
local ids = {}
for _, e in ipairs(buy) do ids[e.itemID] = e end
check(ids[1] ~= nil, "Kaufvorschlag fuer guenstiges Item")
check(ids[2] == nil, "kein Vorschlag bei Normalpreis")
check(ids[3] == nil, "kein Vorschlag bei zu wenig Daten")
check(ids[4] == nil, "neues Preisniveau ist kein Schnaeppchen")
check(ids[5] ~= nil and ids[5].warn, "fallendes Item markiert")
check(ids[1].score > ids[5].score, "fallendes Item niedriger bewertet")
check(math.abs(ids[1].profit - (1000*0.95 - 600)) < 0.01, "Gewinn nach Gebuehr")

-- Verkaufen
local prices2 = { [10] = {}, [11] = {} }
for d = 1, 14 do prices2[10][today - d] = A.Encode(90, 100, 30) end
prices2[10][today] = A.Encode(140, 150, 30)        -- hoch -> verkaufen
for d = 0, 14 do prices2[11][today - d] = A.Encode(9, 10, 30) end  -- AH 10c, Händler 50c
local sell = A.SellList(prices2, today, set, { [10] = 20, [11] = 5 }, function(id) return id == 11 and 50 or 0 end)
local tags = {}
for _, e in ipairs(sell) do tags[e.itemID] = e.tag end
check(tags[10] == "Jetzt im AH", "Verkaufsvorschlag bei Hochpreis")
check(tags[11] == "Händler", "Haendler-Hinweis")

-- Trends
local mv = A.Movers(prices, today, set)
local found4 = false
for _, e in ipairs(mv) do if e.itemID == 4 then found4 = true end end
check(found4, "Trend erkennt fallendes Item")

-- Schnäppchen
local agg = { [2] = { 400, 5, 1000, 20 } }
local deals = A.Bargains(agg, prices, today, set)
check(#deals == 1 and deals[1].qty == 5 and deals[1].price == 400, "Schnaeppchen gefunden")

-- Mobs
local mobs = {
  [100] = { name = "Wolf", kills = 20, loots = 20, money = 2000, items = { [1] = 4 }, gathers = 18, gather = { [10] = 18 } },
  [101] = { name = "Selten", kills = 3, loots = 3, money = 300, items = {}, gathers = 0, gather = {} },
  [102] = { name = "Duo", kills = 40, loots = 20, money = 2000, items = {}, gathers = 0, gather = {} },
}
local valueFn = function(id) return id == 1 and 1000 or 100 end
local v = A.MobValue(mobs[100], valueFn)
-- coin 100 + items 4*1000/20=200 + gather 18*100/20=90
check(math.abs(v.total - 390) < 0.01, "Gold pro Kill")
local vd = A.MobValue(mobs[102], valueFn)
check(vd.samples == 20, "Duo: Nenner = eigene Loots")
local ml = A.MobList(mobs, set, valueFn)
check(#ml == 2 and ml[1].name == "Wolf", "Mob-Ranking mit Mindest-Kills")

local zones = { ["Brachland"] = { time = 600, mobs = { [100] = 20 } }, ["Kurz"] = { time = 100, mobs = { [100] = 3 } } }
local zl = A.ZoneList(zones, mobs, set, valueFn)
check(#zl == 1 and math.abs(zl[1].perHour - 390*20/600*3600) < 0.1, "Gold pro Stunde je Gebiet")

-- Preisempfehlung
local p1 = A.SuggestPrice({ min = 950, market = 1000, base = 1000 })
check(p1 == 949, "Empfehlung: 1 Kupfer unterbieten")
local p2 = A.SuggestPrice({ min = 500, market = 520, base = 1000 })
check(p2 == 950, "Empfehlung: bei Ramsch knapp unter Median")

-- Taschenübersicht
local bag = A.BagOverview(prices2, today, set, { [10] = 20, [11] = 5, [2] = 3, [999] = 1 },
  function(id) return id == 11 and 50 or 0 end)
local byId = {}
for i, e in ipairs(bag) do byId[e.itemID] = e; e.pos = i end
check(byId[10] and byId[10].tag == "Jetzt!" and byId[10].pos == 1, "Hochpreis-Item zuerst")
check(byId[11] and byId[11].tag == "Händler", "Haendler-Tipp in Taschenuebersicht")
check(byId[999] == nil and byId[2] == nil, "Items ohne Preisdaten fehlen")

-- Taschenbewertung mit Werten aus dem Screenshot
local setB = { minDiscount = 0.20, minProfit = 200, minDays = 4, minSamples = 10, dealRatio = 0.6, minValue = 1000, vendorMargin = 0.15 }
local p4 = {
  [301] = { [today] = A.Encode(1720, 1740, 5) },                     -- Red Dragonscale: Händler 15s, AH 17s20, 1 Tag
  [302] = { [today] = A.Encode(12, 12, 20) },                        -- Waylaid Crate für 12c
  [303] = { [today] = A.Encode(9000, 10000, 20), [today-1] = A.Encode(9000, 10000, 20) }, -- 1g, erst 2 Tage
  [304] = {},                                                         -- 1g, normal, genug Verlauf
}
for d = 0, 10 do p4[304][today - d] = A.Encode(9800, 10000, 30) end
local ov = A.BagOverview(p4, today, setB, { [301] = 1, [302] = 1, [303] = 3, [304] = 2 },
  function(id) return id == 301 and 1500 or 0 end)
local t4 = {}
for _, e in ipairs(ov) do t4[e.itemID] = e end
check(t4[301].tag == "Händler", "Red Dragonscale: Händler statt knapp mehr im AH")
check(t4[302].tag == "Lohnt kaum", "Kleinstbetrag: Lohnt kaum")
check(t4[303].tag == "Noch offen" and t4[303].why[1]:find("1 von 4"), "Zu wenig Verlauf: Noch offen statt Verkaufen")
check(t4[304].tag == "Verkaufen" and t4[304].why[1]:find("Median"), "Verkaufen nur mit Median-Begründung")
check(ov[1].itemID == 304 and ov[#ov].itemID == 302, "Sortierung: belegte Tipps oben, Kleinstbeträge unten")
for _, e in ipairs(ov) do
  if e.tag == "Verkaufen" then check(e.stats.days >= 4, "kein Verkaufen-Tipp ohne Verlauf") end
end

-- Auctionator-Preise: Menge 0 = unbekannt
local prices3 = { [50] = {} }
for d = 1, 14 do prices3[50][today - d] = A.Encode(1000, 1000, 0) end
prices3[50][today] = A.Encode(600, 600, 0)
local s50 = A.ItemStats(prices3[50], today)
check(s50.avgQty == nil and not s50.qtyKnown, "Menge unbekannt bei Auctionator-Preisen")
local buy3 = A.BuyList(prices3, today, set)
check(#buy3 == 1 and buy3[1].why[3]:find("unbekannt"), "Kaufvorschlag auch ohne Mengen")

return table.concat(results, "\n")
'''
src = (ADDON / "Analysis.lua").read_text(encoding="utf-8")
print(lua.execute(test, src))
print("ALLE TESTS OK")
