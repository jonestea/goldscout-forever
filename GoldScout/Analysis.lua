-- GoldScout – Analysis: reine Rechenlogik (keine WoW-API), damit sie testbar bleibt
local _, ns = ...
local A = {}
ns.Analysis = A

---------------------------------------------------------------------------
-- Speicherformat eines Tages: "min:markt:menge" (Kupfer, Kupfer, Stück)
---------------------------------------------------------------------------
function A.Encode(minPrice, market, qty)
  return string.format("%d:%d:%d", math.floor(minPrice + 0.5), math.floor(market + 0.5), qty)
end

function A.Decode(s)
  if type(s) ~= "string" then return end
  local a, b, c = s:match("^(%d+):(%d+):(%d+)$")
  if a then return tonumber(a), tonumber(b), tonumber(c) end
end

---------------------------------------------------------------------------
-- Statistik
---------------------------------------------------------------------------
-- list: flach { stückpreis1, anzahl1, stückpreis2, anzahl2, ... }
-- Markt = gewichteter Schnitt der günstigsten 15 % aller Einheiten
-- (robust gegen einzelne Mondpreise und einzelne Lockangebote)
function A.Stats(list)
  if #list < 2 then return end
  local entries, total = {}, 0
  for i = 1, #list - 1, 2 do
    entries[#entries + 1] = { list[i], list[i + 1] }
    total = total + list[i + 1]
  end
  table.sort(entries, function(x, y) return x[1] < y[1] end)
  local want = math.max(1, math.ceil(total * 0.15))
  local got, sum = 0, 0
  for _, e in ipairs(entries) do
    local take = math.min(e[2], want - got)
    sum = sum + take * e[1]
    got = got + take
    if got >= want then break end
  end
  return entries[1][1], sum / got, total
end

function A.Median(t)
  local n = #t
  if n == 0 then return end
  local c = {}
  for i = 1, n do c[i] = t[i] end
  table.sort(c)
  if n % 2 == 1 then return c[(n + 1) / 2] end
  return (c[n / 2] + c[n / 2 + 1]) / 2
end

function A.Mean(t)
  if #t == 0 then return end
  local s = 0
  for i = 1, #t do s = s + t[i] end
  return s / #t
end

-- Werte aus dem Verlauf von (heute - toAgo) bis (heute - fromAgo)
-- field: 1 = Minimum, 2 = Markt, 3 = Menge
function A.Window(hist, today, fromAgo, toAgo, field)
  local out = {}
  for d = today - toAgo, today - fromAgo do
    local mn, mk, q = A.Decode(hist[d])
    if mk then
      out[#out + 1] = (field == 1 and mn) or (field == 3 and q) or mk
    end
  end
  return out
end

-- Jüngster Tageswert, höchstens maxAge Tage alt
function A.Latest(hist, today, maxAge)
  for d = today, today - (maxAge or 1), -1 do
    local mn, mk, q = A.Decode(hist[d])
    if mk then return mn, mk, q, d end
  end
end

function A.ItemStats(hist, today)
  local mn, mk, q = A.Latest(hist, today, 1)
  if not mk then return end
  local baseVals = A.Window(hist, today, 1, 14, 2)
  local s = { min = mn, market = mk, qty = q, days = #baseVals }
  s.base = A.Median(baseVals)
  local recent = A.Window(hist, today, 0, 2, 2)
  local older = A.Window(hist, today, 3, 14, 2)
  if #recent >= 1 and #older >= 2 then
    s.trend = A.Mean(recent) / A.Mean(older) - 1
  end
  -- Menge 0 = unbekannt (Preis stammt aus Auctionator) -> nicht mitteln
  local qs = {}
  for _, v in ipairs(A.Window(hist, today, 0, 14, 3)) do if v > 0 then qs[#qs + 1] = v end end
  s.avgQty = A.Mean(qs)
  s.qtyKnown = s.avgQty ~= nil
  return s
end

---------------------------------------------------------------------------
-- Vorschläge
---------------------------------------------------------------------------
local function cut() return ns.AH_CUT or 0.05 end
local function money(c) return ns.FormatMoney and ns.FormatMoney(c) or tostring(c) end
local function pct(x) return ns.FormatPct and ns.FormatPct(x) or tostring(x) end

-- Kaufen: aktuell deutlich unter dem 14-Tage-Median, genug Angebot,
-- Gewinn nach AH-Gebühr über Schwelle. Fallende Preise werden abgewertet.
function A.BuyList(prices, today, set)
  local out = {}
  for itemID, hist in pairs(prices) do
    local s = A.ItemStats(hist, today)
    if s and s.base and s.days >= set.minDays and s.market > 0 then
      local discount = 1 - s.market / s.base
      local falling = s.trend ~= nil and s.trend < -0.15
      -- Fällt der Preis, ist der alte Median kein realistischer Wiederverkaufspreis:
      -- dann konservativ mit dem Schnitt der letzten 3 Tage rechnen.
      local resale = s.base
      if falling then
        resale = math.min(s.base, A.Mean(A.Window(hist, today, 0, 2, 2)) or s.base)
      end
      local profit = resale * (1 - cut()) - s.market
      if discount >= set.minDiscount and profit >= set.minProfit then
        local presence = math.min(1, s.days / 14)
        local liquidity = math.sqrt(math.min(s.avgQty or 10, 100))
        local score = profit * liquidity * presence * (falling and 0.4 or 1)
        local why = {
          string.format("Jetzt %s, sonst %s (%s)", money(s.market), money(s.base), pct(-discount)),
          string.format("Gewinn nach Gebühr: ~%s pro Stück", money(profit)),
          s.avgQty and string.format("Ø %d Stück im AH, %d Tage Daten", math.floor(s.avgQty + 0.5), s.days)
                   or string.format("Angebotsmenge unbekannt (Preise aus Auctionator), %d Tage Daten", s.days),
        }
        if falling then
          why[#why + 1] = "|cffff8040Achtung: Preis fällt seit Tagen (" .. pct(s.trend) .. ") – evtl. neues Preisniveau.|r"
        end
        out[#out + 1] = {
          itemID = itemID, score = score, stats = s, profit = profit, discount = discount,
          cols = { money(s.market), money(s.base), money(profit) }, why = why, warn = falling,
        }
      end
    end
  end
  table.sort(out, function(a, b) return a.score > b.score end)
  return out
end

-- Verkaufen: was in deinen Taschen gerade teuer ist, ins Rutschen kommt
-- oder beim Händler mehr bringt als im AH
function A.SellList(prices, today, set, bagItems, vendorFn)
  local out = {}
  for itemID, count in pairs(bagItems) do
    local hist = prices[itemID]
    local s = hist and A.ItemStats(hist, today)
    local vendor = vendorFn and vendorFn(itemID) or 0
    local entry
    if s and s.base and s.days >= set.minDays and s.market >= s.base * 1.15 then
      local gain = (s.market - s.base) * count
      entry = { score = gain, tag = "Jetzt im AH",
        why = { string.format("Preis %s über Median (%s statt %s)", pct(s.market / s.base - 1), money(s.market), money(s.base)),
                string.format("Mehrerlös ggü. normal: ~%s für %d Stück", money(gain), count) } }
    elseif s and vendor > 0 and s.market * (1 - cut()) < vendor * (1 + (set.vendorMargin or 0.15)) then
      local net = s.market * (1 - cut())
      local gain = math.max(vendor - net, vendor * 0.05) * count
      entry = { score = gain, tag = "Händler",
        why = { string.format("Händler zahlt %s sicher, AH bringt nach Gebühr ~%s", money(vendor), money(net)),
                "Ein Aufpreis unter 15 % lohnt Gebühr und Risiko nicht." } }
    elseif s and s.trend and s.trend < -0.15 and s.base then
      entry = { score = s.market * count * 0.1, tag = "Bald verkaufen",
        why = { string.format("Preis fällt (%s in den letzten Tagen) – besser jetzt als später", pct(s.trend)) } }
    end
    if entry then
      entry.itemID = itemID
      entry.stats = s
      entry.cols = { tostring(count) .. "x", s and money(s.market) or "-", entry.tag }
      out[#out + 1] = entry
    end
  end
  table.sort(out, function(a, b) return a.score > b.score end)
  return out
end

-- Trends: größte Bewegungen (letzte 3 Tage vs. Tage 3–14)
function A.Movers(prices, today, set)
  local out = {}
  for itemID, hist in pairs(prices) do
    local s = A.ItemStats(hist, today)
    if s and s.trend and s.days >= set.minDays and math.abs(s.trend) >= 0.10 and (s.avgQty or 10) >= 3 then
      local hint
      if s.trend > 0.25 then
        hint = "Steigt stark – Bestände jetzt verkaufen, nicht mehr einkaufen."
      elseif s.trend > 0 then
        hint = "Steigt – wenn du es farmst, lohnt sich gerade das Einstellen."
      elseif s.trend < -0.25 then
        hint = "Fällt stark – Finger weg beim Einkaufen, bis es sich fängt."
      else
        hint = "Fällt leicht – evtl. bald günstiger Einstiegspunkt."
      end
      out[#out + 1] = {
        itemID = itemID, score = math.abs(s.trend) * math.sqrt(math.min(s.avgQty or 10, 100)), stats = s,
        cols = { money(s.market), pct(s.trend), s.avgQty and string.format("%d Stk.", math.floor(s.avgQty + 0.5)) or "?" },
        why = { hint }, warn = s.trend < 0,
      }
    end
  end
  table.sort(out, function(a, b) return a.score > b.score end)
  return out
end

-- Schnäppchen aus dem aktuellen Scan: einzelne Angebote weit unter Median
-- agg[itemID] = flache Liste {stückpreis, anzahl, ...}
function A.Bargains(agg, prices, today, set)
  local out = {}
  for itemID, list in pairs(agg) do
    local hist = prices[itemID]
    local base = hist and A.Median(A.Window(hist, today, 1, 14, 2))
    local days = hist and #A.Window(hist, today, 1, 14, 2) or 0
    if base and days >= set.minDays then
      local limit = base * set.dealRatio
      local qty, cheapest, cost = 0, nil, 0
      for i = 1, #list - 1, 2 do
        if list[i] <= limit then
          qty = qty + list[i + 1]
          cost = cost + list[i] * list[i + 1]
          if not cheapest or list[i] < cheapest then cheapest = list[i] end
        end
      end
      if qty > 0 then
        local avg = cost / qty
        local profit = (base * (1 - cut()) - avg) * qty
        if profit >= set.minProfit then
          out[#out + 1] = { itemID = itemID, qty = qty, price = cheapest, avg = avg, base = base, profit = profit }
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.profit > b.profit end)
  return out
end

---------------------------------------------------------------------------
-- Farmen: Gold pro Kill pro Mob und Gold pro Stunde pro Gebiet
---------------------------------------------------------------------------
-- Nenner: Kills. Seit 0.1.3 ist ein Kill = eine selbst gelootete Leiche (Kampflog ist gesperrt).
-- Ältere Daten mit mehr Kills als Loots (Duo/Reihum-Loot) werden über die Loots korrigiert.
function A.MobValue(m, valueFn)
  local denom = m.kills or 0
  if (m.loots or 0) > 0 and (denom == 0 or m.loots < 0.7 * denom) then denom = m.loots end
  if denom == 0 then return end
  local items, gather = 0, 0
  local top, topVal = nil, 0
  for id, q in pairs(m.items or {}) do
    local v = q * valueFn(id)
    items = items + v
    if v > topVal then top, topVal = id, v end
  end
  for id, q in pairs(m.gather or {}) do
    local v = q * valueFn(id)
    gather = gather + v
    if v > topVal then top, topVal = id, v end
  end
  local coin = (m.money or 0) / denom
  items, gather = items / denom, gather / denom
  return { total = coin + items + gather, coin = coin, items = items, gather = gather,
           samples = denom, topItem = top, topShare = (topVal / denom) / math.max(coin + items + gather, 1) }
end

function A.MobList(mobs, set, valueFn)
  local out = {}
  for npcID, m in pairs(mobs) do
    local v = A.MobValue(m, valueFn)
    if v and v.samples >= set.minSamples then
      v.npcID, v.name, v.zone = npcID, m.name or ("NPC " .. npcID), m.zone
      out[#out + 1] = v
    end
  end
  table.sort(out, function(a, b) return a.total > b.total end)
  return out
end

function A.ZoneList(zones, mobs, set, valueFn)
  local out = {}
  local cache = {}
  for name, z in pairs(zones) do
    if (z.time or 0) >= 300 then
      local value, kills = 0, 0
      for npcID, n in pairs(z.mobs or {}) do
        local m = mobs[npcID]
        if m then
          if cache[npcID] == nil then cache[npcID] = A.MobValue(m, valueFn) or false end
          local v = cache[npcID]
          if v then value = value + v.total * n end
        end
        kills = kills + n
      end
      out[#out + 1] = { zone = name, perHour = value / z.time * 3600, kills = kills,
                        killsPerHour = kills / z.time * 3600, time = z.time }
    end
  end
  table.sort(out, function(a, b) return a.perHour > b.perHour end)
  return out
end

---------------------------------------------------------------------------
-- Auktionshaus-Panel: Preisempfehlung und Taschenübersicht
---------------------------------------------------------------------------
-- Empfohlener Einstellpreis pro Stück:
-- liegt das günstigste Angebot im normalen Rahmen, um 1 Kupfer unterbieten;
-- wird gerade verramscht, nicht mitziehen, sondern knapp unter Median einstellen.
function A.SuggestPrice(s)
  if not s then return end
  local ref = s.base or s.market
  if not ref or ref <= 0 then return end
  if s.min and s.min >= ref * 0.85 then
    return math.max(1, s.min - 1), "1 Kupfer unter dem günstigsten Angebot"
  end
  return math.floor(ref * 0.95), "knapp unter Median (aktuell wird verramscht)"
end

-- Alle handelbaren Items aus den Taschen mit Preisdaten und einem Tipp, was zu tun ist.
-- Grundsatz: Nur behaupten, was die Daten hergeben.
--   prio 1 Jetzt!      Preis deutlich über Median (braucht Verlauf)
--   prio 2 Verkaufen   Preis nachweislich im normalen Rahmen (braucht Verlauf)
--   prio 3 Händler     Händler zahlt fast so viel oder mehr – sicher statt Risiko (kein Verlauf nötig)
--   prio 4 Bald        Preis fällt
--   prio 5 Halten      gerade wird verramscht
--   prio 6 Noch offen  zu wenig Preisverlauf für eine Bewertung
--   prio 7 Alt         kein Preis von heute
--   prio 8 Lohnt kaum  Stapelwert unter Mindestwert
function A.BagOverview(prices, today, set, bagItems, vendorFn)
  local out = {}
  local vendorMargin = set.vendorMargin or 0.15
  local minValue = set.minValue or 1000
  for itemID, count in pairs(bagItems) do
    local hist = prices[itemID]
    if hist then
      local s = A.ItemStats(hist, today)
      local vendor = vendorFn and vendorFn(itemID) or 0
      local e = { itemID = itemID, count = count, stats = s, vendor = vendor }
      if not s then
        local _, mk, _, day = A.Latest(hist, today, 30)
        if mk then
          e.price, e.tag, e.prio = mk, "Alt", 7
          e.why = { string.format("Kein Preis von heute (letzter vor %d Tagen: %s).", today - day, money(mk)),
                    "Erst scannen, dann entscheiden." }
        end
      else
        local price, how = A.SuggestPrice(s)
        price = price or s.market
        e.price, e.base, e.trend = price, s.base, s.trend
        local net = price * (1 - cut())
        local enough = s.base ~= nil and s.days >= set.minDays
        if vendor > 0 and net < vendor * (1 + vendorMargin) then
          e.tag, e.prio = "Händler", 3
          if net < vendor then
            e.why = { string.format("Händler zahlt %s, das AH nach Gebühr nur ~%s.", money(vendor), money(net)) }
          else
            e.why = { string.format("Händler zahlt %s sicher, das AH nach Gebühr ~%s (nur %s mehr).",
                        money(vendor), money(net), pct(net / vendor - 1)),
                      "Der kleine Aufpreis lohnt Einstellgebühr, Wartezeit und Unterbiet-Risiko nicht." }
          end
        elseif net * count < minValue then
          e.tag, e.prio = "Lohnt kaum", 8
          e.why = { string.format("Ganzer Stapel nur ~%s wert – Einstellgebühr und Aufwand fressen den Erlös.", money(net * count)) }
        elseif not enough then
          e.tag, e.prio = "Noch offen", 6
          e.why = { string.format("Erst %d von %d nötigen Tagen Preisverlauf – noch keine Bewertung möglich.",
                      s.days, set.minDays),
                    "Günstigstes Angebot heute: " .. money(s.min) }
        elseif s.market >= s.base * 1.15 then
          e.tag, e.prio = "Jetzt!", 1
          e.why = { string.format("Aktuell %s, Median %s (%s) – guter Moment zum Verkaufen.",
                      money(s.market), money(s.base), pct(s.market / s.base - 1)) }
        elseif s.min < s.base * 0.85 then
          e.tag, e.prio = "Halten", 5
          e.why = { string.format("Gerade verramscht: ab %s, normal %s – lieber später verkaufen.", money(s.min), money(s.base)) }
        elseif s.trend and s.trend < -0.15 then
          e.tag, e.prio = "Bald", 4
          e.why = { string.format("Preis fällt (%s in den letzten Tagen) – nicht zu lange warten.", pct(s.trend)) }
        else
          e.tag, e.prio = "Verkaufen", 2
          e.why = { string.format("Aktuell %s, Median %s (%s) – normaler Preis.",
                      money(s.market), money(s.base), pct(s.market / s.base - 1)) }
        end
        if how and e.prio ~= 3 and e.prio ~= 8 then
          e.why[#e.why + 1] = "Empfohlen: " .. money(price) .. " pro Stück (" .. how .. ")"
        end
      end
      if e.price then
        e.value = e.price * count * (1 - cut())
        if e.prio == 3 then e.value = math.max(e.value, (e.vendor or 0) * count) end
        e.why[#e.why + 1] = string.format("%d Stück ≈ %s", count, money(e.value))
        out[#out + 1] = e
      end
    end
  end
  table.sort(out, function(a, b)
    if a.prio ~= b.prio then return a.prio < b.prio end
    return a.value > b.value
  end)
  return out
end
