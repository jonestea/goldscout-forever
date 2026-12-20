-- GoldScout – Auktionshaus-Ansicht
-- Zwei Modi (/gs ahmodus tab|panel):
--   tab   = eigener Reiter in Blizzards AH-Reiterleiste (wie Auctionator & Co.), Inhalt im AH-Fenster
--   panel = Seitenpanel rechts am AH-Fenster (Ausweichlösung, greift nicht in Blizzards Reiter ein)
-- Inhalt:
--   Taschen:   Klick legt das Item direkt in Blizzards Verkaufsfenster
--   Einkaufen: Klick schreibt den Namen in die AH-Suche (dann Enter drücken)
local _, ns = ...
local P = { mode = "bags" }
ns.AHTab = P

local ROW_H = 21
local TAB_MODE = { "GoldScoutTabFrame" }   -- Anzeigemodus für Blizzards SetDisplayMode

-- Spalten je Ansicht. "wide" = nur im Reiter-Modus (genug Platz).
local COLUMNS = {
  bags = {
    { key = "count",  head = "Menge",      width = 55, wide = true },
    { key = "price",  head = "Preis/Stk",  width = 85 },
    { key = "base",   head = "Median",     width = 85, wide = true },
    { key = "trend",  head = "Trend",      width = 60, wide = true },
    { key = "tag",    head = "Tipp",       width = 80 },
  },
  buy = {
    { key = "qty",    head = "Angebot",    width = 60, wide = true },
    { key = "price",  head = "Preis/Stk",  width = 85 },
    { key = "base",   head = "Median",     width = 85, wide = true },
    { key = "profit", head = "Gewinn/Stk", width = 85, wide = true },
    { key = "tag",    head = "Art",        width = 80 },
  },
}

local EMPTY = {
  bags = "Keine handelbaren Items mit Preisdaten in deinen Taschen.\n\nErst einmal scannen (GoldScout oder Auctionator).",
  buy = "Gerade keine Kaufempfehlungen.\n\nDafür braucht es ein paar Tage Preisverlauf.",
}

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------
local function FindInBags(itemID)
  if not (C_Container and ItemLocation) then return end
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID and not info.isBound then
        local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
        local valid = true
        if C_AuctionHouse and C_AuctionHouse.IsSellItemValid then
          valid = C_AuctionHouse.IsSellItemValid(loc, false)
        end
        if valid then return loc end
      end
    end
  end
end

local function PutIntoSellFrame(entry)
  local loc = FindInBags(entry.itemID)
  if not loc then
    ns.Print("Item ist nicht (mehr) in deinen Taschen oder kann nicht versteigert werden.")
    return
  end
  if not (AuctionHouseFrame and AuctionHouseFrame.SetPostItem) then
    ns.Print("Blizzards Verkaufsfenster wurde nicht gefunden.")
    return
  end
  ns.Mark("Item ins Verkaufsfenster gelegt")
  local ok, err = pcall(AuctionHouseFrame.SetPostItem, AuctionHouseFrame, loc)
  if not ok then
    ns.Print("Konnte das Item nicht ins Verkaufsfenster legen: " .. tostring(err))
  elseif entry.price then
    local hint = (entry.tag == "Händler") and " – Tipp war allerdings: lieber zum Händler." or ""
    ns.Print(string.format("%s: empfohlen %s pro Stück%s", ns.ItemName(entry.itemID), ns.FormatMoney(entry.price), hint))
  end
end

local function SearchFor(entry)
  local name = ns.GetItemInfo(entry.itemID)
  if not name then
    ns.Print("Itemname noch nicht geladen – gleich nochmal klicken.")
    return
  end
  local bar = AuctionHouseFrame and AuctionHouseFrame.SearchBar
  local box = bar and bar.SearchBox
  if box and box:IsVisible() then
    ns.Mark("Name in AH-Suche geschrieben")
    box:SetText(name)
    box:SetFocus()
    ns.Print(name .. " steht in der Suche – Enter drücken. Bis ca. " .. ns.FormatMoney(entry.maxPrice or entry.price) .. " pro Stück lohnt es sich.")
  else
    ns.Print("Wechsle auf den Reiter „Kaufen“ und klick nochmal – oder such nach: " .. name)
  end
end

---------------------------------------------------------------------------
-- Daten
---------------------------------------------------------------------------
local function TrendText(t)
  if not t then return "–" end
  local color = t >= 0 and "|cff40ff40" or "|cffff6060"
  return color .. ns.FormatPct(t) .. "|r"
end

function P:BuildData()
  local A, set, r, today = ns.Analysis, ns.db.settings, ns.realm, ns.Today()
  local money = ns.FormatMoney
  if self.mode == "bags" then
    local list = A.BagOverview(r.prices, today, set, ns.BagItems(), ns.VendorPrice)
    for _, e in ipairs(list) do
      e.cells = {
        count = tostring(e.count), price = money(e.price),
        base = e.base and money(e.base) or "–", trend = TrendText(e.trend), tag = e.tag,
      }
      e.hint = "Klick: ins Verkaufsfenster legen"
    end
    return list
  end

  local out, seen = {}, {}
  for _, d in ipairs(r.bargains or {}) do
    if not seen[d.itemID] then
      seen[d.itemID] = true
      out[#out + 1] = {
        itemID = d.itemID, price = d.price, maxPrice = d.base * set.dealRatio, tag = "Schnäppchen", prio = 1,
        cells = { qty = tostring(d.qty), price = money(d.price), base = money(d.base),
                  profit = money(d.base * (1 - ns.AH_CUT) - d.avg), tag = "Schnäppchen" },
        why = { string.format("%d Stück unter %s im letzten Scan, normal %s", d.qty, money(d.base * set.dealRatio), money(d.base)),
                string.format("Gewinn beim Weiterverkauf insgesamt ≈ %s", money(d.profit)) },
        hint = "Klick: Name in die AH-Suche",
      }
    end
  end
  for _, e in ipairs(A.BuyList(r.prices, today, set)) do
    if not seen[e.itemID] then
      seen[e.itemID] = true
      e.price = e.stats.market
      e.maxPrice = e.stats.market * 1.05
      e.tag = "Kaufen"
      e.cells = { qty = e.stats.avgQty and tostring(math.floor(e.stats.avgQty + 0.5)) or "?",
                  price = money(e.price), base = money(e.stats.base), profit = money(e.profit), tag = "Kaufen" }
      e.hint = "Klick: Name in die AH-Suche"
      out[#out + 1] = e
    end
  end
  return out
end

-- An wie vielen der letzten 14 Tage gab es Preise (eigener Scan oder Auctionator)?
local function DataDays()
  local r, today, n = ns.realm, ns.Today(), 0
  for d = today - 13, today do
    if r.scanDays and r.scanDays[d] then n = n + 1 end
  end
  return n
end

---------------------------------------------------------------------------
-- Oberfläche (eine Inhaltsfläche, Breite je Modus)
---------------------------------------------------------------------------
local function TagColor(e, text)
  if e.prio == 1 then return "|cff40ff40" .. text .. "|r" end
  if e.tag == "Halten" or e.tag == "Bald" then return "|cffff8040" .. text .. "|r" end
  if e.tag == "Noch offen" or e.tag == "Lohnt kaum" or e.tag == "Alt" then return "|cff999999" .. text .. "|r" end
  if e.tag == "Händler" then return "|cffffd200" .. text .. "|r" end
  return text
end

local function BuildContent(f, wide)
  f.wide = wide
  local top = wide and -36 or -56

  -- Modus-Buttons und Scan
  f.modeButtons = {}
  local x = 10
  for _, key in ipairs({ "bags", "buy" }) do
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(100, 22)
    b:SetPoint("TOPLEFT", x, wide and -6 or -28)
    b:SetText(key == "bags" and "Taschen" or "Einkaufen")
    b.key = key
    b:SetScript("OnClick", function() P.mode = key; P.offset = 0; P:Refresh() end)
    f.modeButtons[#f.modeButtons + 1] = b
    x = x + 104
  end
  local scan = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  scan:SetSize(110, 22)
  scan:SetPoint("TOPRIGHT", -10, wide and -6 or -28)
  scan:SetText("Scannen")
  scan:SetScript("OnClick", function() ns.StartScan(true) end)

  -- Hinweis zum Datenstand (im schmalen Panel unter der Liste)
  f.dataHint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if wide then
    f.dataHint:SetPoint("LEFT", f.modeButtons[2], "RIGHT", 12, 0)
    f.dataHint:SetPoint("RIGHT", scan, "LEFT", -12, 0)
  else
    f.dataHint:SetPoint("BOTTOMLEFT", 14, 26)
    f.dataHint:SetPoint("BOTTOMRIGHT", -14, 26)
  end
  f.dataHint:SetJustifyH("LEFT")

  f.hName = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.hName:SetPoint("TOPLEFT", 36, top)
  f.hName:SetText("Item")
  f.hCols = {}
  for c = 1, 5 do
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetJustifyH("RIGHT")
    f.hCols[c] = fs
  end

  -- Zeilen
  f.rowCount = wide and 17 or 18
  f.rows = {}
  for i = 1, f.rowCount do
    local r = CreateFrame("Button", nil, f)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 10, top - 14 - (i - 1) * ROW_H)
    r:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 4, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 26, 0)
    r.name:SetWidth(wide and 300 or 140)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.cols = {}
    for c = 1, 5 do
      local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetJustifyH("RIGHT")
      fs:SetWordWrap(false)
      r.cols[c] = fs
    end
    r:SetScript("OnClick", function(self)
      local d = self.data
      if not d then return end
      if P.mode == "bags" then PutIntoSellFrame(d) else SearchFor(d) end
    end)
    r:SetScript("OnEnter", function(self)
      local d = self.data
      if not d then return end
      ns.Mark("Tooltip in der AH-Ansicht")
      GameTooltip:SetOwner(self, wide and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
      if GameTooltip.SetItemByID then GameTooltip:SetItemByID(d.itemID) else GameTooltip:SetText(ns.ItemName(d.itemID)) end
      GameTooltip:AddLine(" ")
      for _, line in ipairs(d.why or {}) do GameTooltip:AddLine(line, 1, 0.82, 0, true) end
      if d.hint then GameTooltip:AddLine(d.hint, 0.4, 1, 0.4) end
      GameTooltip:Show()
      if f.detail then f.detail:SetText((d.why and d.why[1]) or "") end
    end)
    r:SetScript("OnLeave", function()
      GameTooltip:Hide()
      if f.detail then f.detail:SetText("") end
    end)
    r:Hide()
    f.rows[i] = r
  end

  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, delta)
    if not P.data then return end
    P.offset = math.max(0, math.min((P.offset or 0) - delta * 3, #P.data - f.rowCount))
    P:Redraw()
  end)

  f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  f.empty:SetPoint("TOP", 0, -120)
  f.empty:SetWidth(wide and 500 or 300)

  if wide then
    -- Begründung der Zeile unter der Maus direkt sichtbar
    f.detail = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.detail:SetPoint("BOTTOMLEFT", 14, 26)
    f.detail:SetPoint("BOTTOMRIGHT", -14, 26)
    f.detail:SetJustifyH("LEFT")
    f.detail:SetWordWrap(false)
  end
  f.footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.footer:SetPoint("BOTTOMLEFT", 14, 9)
  f.footer:SetPoint("BOTTOMRIGHT", -14, 9)
  f.footer:SetJustifyH("LEFT")
end

-- Spalten rechtsbündig anordnen; schmale Ansicht zeigt nur die Pflichtspalten
local function LayoutColumns(f, cols)
  local shown = {}
  for _, c in ipairs(cols) do
    if f.wide or not c.wide then shown[#shown + 1] = c end
  end
  f.shownCols = shown
  local offsets, x = {}, -10
  for idx = #shown, 1, -1 do
    offsets[idx] = x
    x = x - shown[idx].width - 6
  end
  local top = f.wide and -36 or -56
  for idx = 1, 5 do
    local c, h = shown[idx], f.hCols[idx]
    h:ClearAllPoints()
    if c then
      h:SetWidth(c.width)
      h:SetText(c.head)
      h:SetPoint("TOPRIGHT", f, "TOPRIGHT", offsets[idx], top)
      h:Show()
    else
      h:Hide()
    end
    for _, row in ipairs(f.rows) do
      local fs = row.cols[idx]
      fs:ClearAllPoints()
      if c then
        fs:SetWidth(c.width)
        fs:SetPoint("RIGHT", row, "RIGHT", offsets[idx] + 10, 0)
        fs:Show()
      else
        fs:Hide()
      end
    end
  end
end

---------------------------------------------------------------------------
-- Reiter-Modus
---------------------------------------------------------------------------
local function CreateTabMode()
  local ah = AuctionHouseFrame
  if not (ah and ah.SetDisplayMode and type(ah.Tabs) == "table") then return false end

  local f = CreateFrame("Frame", "GoldScoutTabFrame", ah)
  f:SetPoint("TOPLEFT", ah, "TOPLEFT", 4, -60)
  f:SetPoint("BOTTOMRIGHT", ah, "BOTTOMRIGHT", -4, 4)
  f:Hide()
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.25)
  BuildContent(f, true)
  ah.GoldScoutTabFrame = f       -- SetDisplayMode findet die Frames eines Modus über ihren Schlüssel
  f:SetScript("OnShow", function() P:Refresh() end)

  -- Reiter-Button hinten an die Leiste (hinter Blizzard- und andere Addon-Reiter).
  -- WICHTIG: Den bisher letzten Reiter VOR CreateFrame merken – Blizzards Reiter-Vorlage trägt
  -- den neuen Reiter beim Erzeugen selbst in ah.Tabs ein. Sonst würde er an sich selbst verankert
  -- und alle nachfolgenden Reiter (z. B. Auctionator) verschwinden mit.
  local prev = ah.Tabs[#ah.Tabs]
  if not prev then return false end
  local tab
  for _, template in ipairs({ "AuctionHouseFrameDisplayModeTabTemplate", "AuctionHouseFrameTabTemplate", "PanelTabButtonTemplate" }) do
    local ok, t = pcall(CreateFrame, "Button", "GoldScoutAHTab", ah, template)
    if ok and t then tab = t; tab.gsTemplate = template; break end
  end
  if not tab then return false end

  local ok, err = pcall(function()
    local id
    for i, t in ipairs(ah.Tabs) do if t == tab then id = i end end
    if not id then
      table.insert(ah.Tabs, tab)
      id = #ah.Tabs
    end
    tab.gsID = id
    tab:SetID(id)
    tab:SetText("GoldScout")
    tab.displayMode = TAB_MODE
    tab:ClearAllPoints()
    tab:SetPoint("LEFT", prev, "RIGHT", -15, 0)
    if tab.gsTemplate ~= "AuctionHouseFrameDisplayModeTabTemplate" then
      tab:SetScript("OnClick", function()
        ns.Mark("GoldScout-Reiter angeklickt")
        ah:SetDisplayMode(TAB_MODE)
      end)
    end
    if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 15) end
    if PanelTemplates_SetNumTabs then PanelTemplates_SetNumTabs(ah, #ah.Tabs) end
    tab:Show()
  end)
  if not ok then
    -- Aufräumen, damit kein kaputter Reiter in Blizzards Liste bleibt
    for i = #ah.Tabs, 1, -1 do if ah.Tabs[i] == tab then table.remove(ah.Tabs, i) end end
    if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, ah, #ah.Tabs) end
    tab:Hide()
    error(err, 0)
  end
  local id = tab.gsID

  -- Wechselt Blizzard (oder ein anderes Addon) den Reiter, unseren Inhalt aus- bzw. einblenden
  hooksecurefunc(ah, "SetDisplayMode", function(_, mode)
    if mode == TAB_MODE then
      ns.Mark("GoldScout-Reiter geöffnet")
      if PanelTemplates_SetTab then PanelTemplates_SetTab(ah, id) end
      f:Show()
    else
      f:Hide()
    end
  end)

  P.content, P.tabButton = f, tab
  return true
end

---------------------------------------------------------------------------
-- Seitenpanel-Modus
---------------------------------------------------------------------------
local function CreatePanelMode()
  local ah = AuctionHouseFrame
  local f = CreateFrame("Frame", "GoldScoutAHPanel", ah, "BasicFrameTemplateWithInset")
  f:SetWidth(340)
  f:SetPoint("TOPLEFT", ah, "TOPRIGHT", 2, 0)
  f:SetPoint("BOTTOMLEFT", ah, "BOTTOMRIGHT", 2, 0)
  f:Hide()
  if type(f.CloseButton) == "table" and f.CloseButton.HookScript then
    f.CloseButton:HookScript("OnClick", function() ns.db.settings.ahPanelOpen = false end)
  end
  local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  title:SetPoint("TOP", 0, -5)
  title:SetText("GoldScout")
  BuildContent(f, false)

  local b = CreateFrame("Button", "GoldScoutAHTabButton", ah, "UIPanelButtonTemplate")
  b:SetSize(96, 24)
  local last = type(ah.Tabs) == "table" and ah.Tabs[#ah.Tabs]
  if last then b:SetPoint("LEFT", last, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", 320, 2) end
  b:SetText("GoldScout")
  b:SetScript("OnClick", function() P:Toggle() end)
  P.content, P.tabButton = f, b
end

function P:Toggle()
  if not self.content or self.isTab then return end
  local show = not self.content:IsShown()
  ns.db.settings.ahPanelOpen = show
  if show then self.content:Show(); self:Refresh() else self.content:Hide() end
end

---------------------------------------------------------------------------
-- Zeichnen
---------------------------------------------------------------------------
function P:Refresh()
  if not (self.content and self.content:IsShown() and ns.realm) then return end
  self.data = self:BuildData()
  self:Redraw()
end

function P:Redraw()
  local f = self.content
  if not (f and self.data) then return end
  for _, b in ipairs(f.modeButtons) do
    if b.key == self.mode then b:LockHighlight() else b:UnlockHighlight() end
  end
  LayoutColumns(f, COLUMNS[self.mode])

  self.offset = math.max(0, math.min(self.offset or 0, #self.data - f.rowCount))
  for i = 1, f.rowCount do
    local row, d = f.rows[i], self.data[i + self.offset]
    row.data = d
    if d then
      row.icon:SetTexture(ns.ItemIcon(d.itemID) or "Interface\\Icons\\INV_Misc_QuestionMark")
      local name = ns.ItemName(d.itemID)
      if not f.wide and d.count and d.count > 1 then name = name .. " |cffaaaaaax" .. d.count .. "|r" end
      row.name:SetText(name)
      for idx, c in ipairs(f.shownCols) do
        local text = (d.cells and d.cells[c.key]) or ""
        if c.key == "tag" then text = TagColor(d, text) end
        row.cols[idx]:SetText(text)
      end
      row:Show()
    else
      row:Hide()
    end
  end
  if #self.data == 0 then f.empty:SetText(EMPTY[self.mode]); f.empty:Show() else f.empty:Hide() end

  local days, need = DataDays(), ns.db.settings.minDays
  if days < need then
    f.dataHint:SetText(string.format("|cffff8040Preisverlauf: Tag %d von %d – volle Empfehlungen ab Tag %d|r", days, need, need))
  else
    f.dataHint:SetText(string.format("Preisverlauf: %d der letzten 14 Tage", days))
  end

  local r = ns.realm
  local ago = r.lastScan > 0 and math.floor((time() - r.lastScan) / 60)
  local src = "Eigener Scan: " .. (ago and ("vor " .. ago .. " Min.") or "noch nie")
  if ns.Auctionator and ns.Auctionator.Enabled() then
    src = src .. " · Auctionator: " .. (ns.Auctionator.LastImportText() or "noch nichts")
  end
  f.footer:SetText((self.mode == "bags" and "Klick = ins Verkaufsfenster · " or "Klick = in die Suche · ") .. src)
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
ns.On("AUCTION_HOUSE_SHOW", function()
  if not (ns.db and AuctionHouseFrame) then return end
  if not P.content then
    local useTab = ns.db.settings.ahMode ~= "panel"
    if useTab then
      local ok, created = pcall(CreateTabMode)
      if not (ok and created) then
        ns.Print("AH-Reiter konnte nicht angelegt werden – nutze das Seitenpanel. " .. (ok and "" or tostring(created)))
        useTab = false
      end
    end
    if not useTab then CreatePanelMode() end
    P.isTab = useTab
  end
  if not P.isTab and ns.db.settings.ahPanelOpen ~= false then
    P.content:Show()
    P:Refresh()
  end
end)

local queued = false
local function QueueRefresh()
  if queued or not (P.content and P.content:IsShown()) then return end
  queued = true
  C_Timer.After(0.3, function() queued = false; P:Refresh() end)
end
ns.On("BAG_UPDATE_DELAYED", QueueRefresh)
ns.On("GET_ITEM_INFO_RECEIVED", QueueRefresh)
ns.AHTabRefresh = QueueRefresh
