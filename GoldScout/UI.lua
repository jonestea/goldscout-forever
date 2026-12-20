-- GoldScout – UI: Fenster mit Vorschlägen und 30-Tage-Preisverlauf
local _, ns = ...
local UI = { tab = "buy", offset = 0 }
ns.UI = UI

local ROWS, ROW_H = 14, 20
local ICON_COIN = "Interface\\Icons\\INV_Misc_Coin_01"
local ICON_MAP = "Interface\\Icons\\INV_Misc_Map_01"

local TABS = {
  { key = "buy",    label = "Kaufen",      head = { "Jetzt", "Normal", "Gewinn/Stk" } },
  { key = "sell",   label = "Verkaufen",   head = { "Menge", "Markt", "Wo" } },
  { key = "deals",  label = "Schnäppchen", head = { "Ab", "Menge", "Gewinn ges." } },
  { key = "trends", label = "Trends",      head = { "Markt", "Trend", "Ø Angebot" } },
  { key = "farm",   label = "Mobs",        head = { "Gold/Kill", "Kills", "Bester Drop" } },
  { key = "zones",  label = "Gebiete",     head = { "Gold/Std", "Kills/Std", "Farmzeit" } },
}

local EMPTY = {
  buy = "Noch keine Kaufvorschläge.\n\nDafür braucht es Preisdaten von mind. %d Tagen –\nöffne einfach jeden Tag einmal das Auktionshaus.",
  sell = "Nichts in deinen Taschen, das du gerade besonders gut verkaufen kannst.\n\n(Bewertet werden nur Items mit Preisverlauf.)",
  deals = "Keine Schnäppchen im letzten Scan.\n\nSchnäppchen = Angebote unter 60 %% des Medians, mind. %d Tage Daten.",
  trends = "Noch keine deutlichen Preisbewegungen erkannt.\n\nTrends brauchen ein paar Tage Preisdaten (mind. %d).",
  farm = "Noch keine Mobs mit genug Daten.\n\nEin Mob erscheint ab %d Kills. Einfach normal farmen und looten –\nGoldScout lernt die Droptables mit.",
  zones = "Noch keine Gebiete mit mind. 5 Minuten Farmzeit erfasst.",
}

---------------------------------------------------------------------------
-- Taschen lesen (nur handelbare Items)
---------------------------------------------------------------------------
function ns.BagItems()
  local out = {}
  local lastBag = NUM_BAG_SLOTS or 4
  for bag = 0, lastBag do
    local n = (C_Container and C_Container.GetContainerNumSlots) and C_Container.GetContainerNumSlots(bag)
              or (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
    for slot = 1, n do
      local id, count, bound
      if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then id, count, bound = info.itemID, info.stackCount, info.isBound end
      elseif GetContainerItemInfo then
        local _, c, _, _, _, _, link, _, _, iid = GetContainerItemInfo(bag, slot)
        id, count = iid or ns.ItemIDFromLink(link), c
      end
      if id and not bound then out[id] = (out[id] or 0) + (count or 1) end
    end
  end
  return out
end

---------------------------------------------------------------------------
-- Daten je Tab
---------------------------------------------------------------------------
function UI:BuildData(tab)
  local A, set, r, today = ns.Analysis, ns.db.settings, ns.realm, ns.Today()
  local money = ns.FormatMoney

  if tab == "buy" then
    return A.BuyList(r.prices, today, set)
  elseif tab == "sell" then
    return A.SellList(r.prices, today, set, ns.BagItems(), ns.VendorPrice)
  elseif tab == "trends" then
    return A.Movers(r.prices, today, set)
  elseif tab == "deals" then
    local out = {}
    for _, d in ipairs(r.bargains or {}) do
      out[#out + 1] = {
        itemID = d.itemID,
        cols = { money(d.price), tostring(d.qty), money(d.profit) },
        why = {
          string.format("%d Stück für Ø %s – normal %s", d.qty, money(d.avg), money(d.base)),
          "Im AH nach dem Namen suchen und selbst kaufen.",
          "Stand: letzter Scan – kann schon weg sein.",
        },
      }
    end
    return out
  elseif tab == "farm" then
    local out = {}
    for _, v in ipairs(A.MobList(ns.db.mobs, set, ns.ItemValue)) do
      local top = v.topItem and ns.ItemName(v.topItem) or "Münzen"
      out[#out + 1] = {
        label = v.name, chartItem = v.topItem,
        icon = v.topItem and ns.ItemIcon(v.topItem) or ICON_COIN,
        cols = { money(v.total), tostring(v.samples), top },
        why = {
          "Münzen: " .. money(v.coin),
          "Item-Drops: " .. money(v.items),
          "Kürschnern/Sammeln: " .. money(v.gather),
          "Bester Drop macht " .. math.floor((v.topShare or 0) * 100 + 0.5) .. " % des Werts aus",
          "Gebiet: " .. (v.zone or "?"),
          "Werte: AH-Markt nach Gebühr oder Händlerpreis (das Höhere)",
        },
      }
    end
    return out
  elseif tab == "zones" then
    local out = {}
    for _, z in ipairs(A.ZoneList(ns.db.zones, ns.db.mobs, set, ns.ItemValue)) do
      out[#out + 1] = {
        label = z.zone, icon = ICON_MAP,
        cols = { money(z.perHour), tostring(math.floor(z.killsPerHour + 0.5)), math.floor(z.time / 60) .. " Min." },
        why = {
          "Gemessen an deinen eigenen Kills in diesem Gebiet.",
          "Pausen über 2 Minuten zählen nicht als Farmzeit.",
          "Je mehr Farmzeit, desto verlässlicher der Wert.",
        },
      }
    end
    return out
  end
  return {}
end

---------------------------------------------------------------------------
-- Fenster
---------------------------------------------------------------------------
function UI:Create()
  if self.f then return end
  local f = CreateFrame("Frame", "GoldScoutFrame", UIParent, "BasicFrameTemplateWithInset")
  f:SetSize(660, 480)
  f:SetPoint("CENTER")
  f:SetFrameStrata("HIGH")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:Hide()
  tinsert(UISpecialFrames, "GoldScoutFrame")
  self.f = f

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  title:SetPoint("TOP", 0, -5)
  title:SetText("GoldScout")

  -- Tabs
  self.tabs = {}
  for i, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(102, 22)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 106, -30)
    b:SetText(t.label)
    b.key = t.key
    b:SetScript("OnClick", function() UI:SetTab(t.key) end)
    self.tabs[i] = b
  end

  -- Spaltenköpfe
  local function header(x, w, justify)
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", x, -60)
    fs:SetWidth(w)
    fs:SetJustifyH(justify)
    return fs
  end
  self.hName = header(40, 250, "LEFT")
  self.hName:SetText("Name  (Maus drüber = Begründung, Klick = Preisverlauf)")
  self.hCols = { header(300, 110, "RIGHT"), header(415, 110, "RIGHT"), header(530, 115, "RIGHT") }

  -- Zeilen
  self.rows = {}
  local xs, ws = { 286, 401, 516 }, { 110, 110, 115 }
  for i = 1, ROWS do
    local r = CreateFrame("Button", nil, f)
    r:SetSize(632, ROW_H)
    r:SetPoint("TOPLEFT", 14, -74 - (i - 1) * ROW_H)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 4, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 26, 0)
    r.name:SetWidth(258)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.cols = {}
    for c = 1, 3 do
      local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("LEFT", xs[c], 0)
      fs:SetWidth(ws[c])
      fs:SetJustifyH("RIGHT")
      fs:SetWordWrap(false)
      r.cols[c] = fs
    end
    r:SetScript("OnEnter", function(self) UI:ShowRowTooltip(self) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
      local d = self.data
      local id = d and (d.itemID or d.chartItem)
      if id then UI:SelectItem(id) end
    end)
    r:Hide()
    self.rows[i] = r
  end

  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, delta) UI:Scroll(-delta * 3) end)

  self.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  self.empty:SetPoint("TOP", f, "TOP", 0, -150)
  self.empty:SetWidth(560)
  self.empty:SetJustifyH("CENTER")

  -- Preisverlauf
  local chart = CreateFrame("Frame", nil, f)
  chart:SetPoint("BOTTOMLEFT", 14, 30)
  chart:SetSize(632, 90)
  local bg = chart:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.35)
  chart.label = chart:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  chart.label:SetPoint("TOPLEFT", 6, -4)
  chart.range = chart:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  chart.range:SetPoint("TOPRIGHT", -6, -4)
  chart.bars = {}
  for i = 1, 30 do chart.bars[i] = chart:CreateTexture(nil, "ARTWORK") end
  self.chart = chart

  self.status = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  self.status:SetPoint("BOTTOMLEFT", 16, 11)

  local scan = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  scan:SetSize(110, 20)
  scan:SetPoint("BOTTOMRIGHT", -12, 6)
  scan:SetText("AH scannen")
  scan:SetScript("OnClick", function() ns.StartScan(true) end)
end

function UI:Toggle()
  ns.Mark("GoldScout-Fenster geöffnet/geschlossen")
  if not ns.realm then
    ns.Print("Noch nicht bereit – bitte nach dem Einloggen kurz warten oder /reload.")
    return
  end
  self:Create()
  if self.f:IsShown() then
    self.f:Hide()
  else
    self.f:Show()
    self:Refresh()
  end
end

function UI:SetTab(key)
  self.tab, self.offset, self.selected = key, 0, nil
  self:Refresh()
end

function UI:Scroll(delta)
  if not self.data then return end
  self.offset = math.max(0, math.min((self.offset or 0) + delta, #self.data - ROWS))
  self:Redraw()
end

-- Daten neu berechnen und zeichnen
function UI:Refresh()
  if not (self.f and self.f:IsShown() and ns.realm) then return end
  self.data = self:BuildData(self.tab)
  self:Redraw()
end

-- Nur zeichnen (beim Scrollen)
function UI:Redraw()
  if not (self.f and self.data) then return end
  local def
  for _, t in ipairs(TABS) do if t.key == self.tab then def = t end end
  for _, b in ipairs(self.tabs) do
    if b.key == self.tab then b:LockHighlight() else b:UnlockHighlight() end
  end
  for c = 1, 3 do self.hCols[c]:SetText(def.head[c]) end

  self.offset = math.max(0, math.min(self.offset or 0, #self.data - ROWS))
  for i = 1, ROWS do
    local row, d = self.rows[i], self.data[i + self.offset]
    row.data = d
    if d then
      row.icon:SetTexture((d.itemID and ns.ItemIcon(d.itemID)) or d.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      local name = d.label or ns.ItemName(d.itemID)
      if d.warn then name = name .. " |cffff8040(!)|r" end
      row.name:SetText(name)
      for c = 1, 3 do row.cols[c]:SetText(d.cols and d.cols[c] or "") end
      row:Show()
    else
      row:Hide()
    end
  end

  local set = ns.db.settings
  if #self.data == 0 then
    self.empty:SetText(string.format(EMPTY[self.tab], self.tab == "farm" and set.minSamples or set.minDays))
    self.empty:Show()
  else
    self.empty:Hide()
  end

  local r = ns.realm
  local ago = r.lastScan > 0 and math.floor((time() - r.lastScan) / 60)
  local aimp = (ns.Auctionator and ns.Auctionator.Enabled()) and ("  ·  Auctionator: " .. (ns.Auctionator.LastImportText() or "noch nichts")) or ""
  self.status:SetText(string.format("%s  ·  Eigener Scan: %s%s  ·  %d Einträge",
    ns.realmKey, ago and ("vor " .. ago .. " Min.") or "noch nie", aimp, #self.data))

  if not self.selected then
    local first = self.data[1]
    local id = first and (first.itemID or first.chartItem)
    if id then self:SelectItem(id) else self:ClearChart() end
  else
    self:SelectItem(self.selected)
  end
end

function UI:ClearChart()
  for _, t in ipairs(self.chart.bars) do t:Hide() end
  self.chart.label:SetText("Preisverlauf: Eintrag anklicken")
  self.chart.range:SetText("")
end

function UI:SelectItem(itemID)
  self.selected = itemID
  local chart = self.chart
  local hist = ns.realm.prices[itemID]
  local today = ns.Today()
  local vals, maxV, minV = {}, 0, nil
  for i = 1, 30 do
    local _, mk = ns.Analysis.Decode(hist and hist[today - 30 + i])
    vals[i] = mk
    if mk then
      if mk > maxV then maxV = mk end
      minV = minV and math.min(minV, mk) or mk
    end
  end
  local w = (632 - 12) / 30
  for i, t in ipairs(chart.bars) do
    local v = vals[i]
    if v and maxV > 0 then
      t:ClearAllPoints()
      t:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 6 + (i - 1) * w + 2, 6)
      t:SetSize(w - 4, math.max(2, v / maxV * 60))
      if i == 30 then t:SetColorTexture(0.3, 0.9, 0.3, 0.95) else t:SetColorTexture(0.85, 0.7, 0.2, 0.9) end
      t:Show()
    else
      t:Hide()
    end
  end
  chart.label:SetText("Preisverlauf 30 Tage: " .. ns.ItemName(itemID))
  chart.range:SetText(minV and (ns.FormatMoney(minV) .. " – " .. ns.FormatMoney(maxV) .. "   (grün = heute)") or "noch keine Preisdaten")
end

function UI:ShowRowTooltip(row)
  ns.Mark("Tooltip im GoldScout-Fenster")
  local d = row.data
  if not d then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if d.itemID and GameTooltip.SetItemByID then
    GameTooltip:SetItemByID(d.itemID)
  else
    GameTooltip:SetText(d.label or "?")
  end
  if d.why then
    GameTooltip:AddLine(" ")
    for _, line in ipairs(d.why) do GameTooltip:AddLine(line, 1, 0.82, 0, true) end
  end
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Aktualisieren, wenn Itemdaten nachgeladen werden oder Taschen sich ändern
---------------------------------------------------------------------------
local refreshQueued = false
local function QueueRefresh()
  if refreshQueued or not (UI.f and UI.f:IsShown()) then return end
  refreshQueued = true
  C_Timer.After(0.5, function()
    refreshQueued = false
    UI:Refresh()
  end)
end

ns.On("GET_ITEM_INFO_RECEIVED", QueueRefresh)
ns.On("BAG_UPDATE_DELAYED", function()
  if UI.tab == "sell" then QueueRefresh() end
end)
