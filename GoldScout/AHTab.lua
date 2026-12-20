-- GoldScout – Panel im Auktionshaus
-- Taint-sicher: kein Eingriff in Blizzards Reiter-System. Ein eigener Button neben den
-- AH-Reitern öffnet ein Panel rechts am AH-Fenster.
--   Taschen:   Klick legt das Item direkt in Blizzards Verkaufsfenster
--   Einkaufen: Klick schreibt den Namen in die AH-Suche (dann Enter drücken)
local _, ns = ...
local P = { mode = "bags" }
ns.AHTab = P

local ROWS, ROW_H = 19, 21
local WIDTH = 340

local MODES = {
  bags = { label = "Taschen", head = { "Preis/Stk", "Tipp" },
           empty = "Keine handelbaren Items mit Preisdaten in deinen Taschen.\n\nErst einmal scannen (Button oben)." },
  buy = { label = "Einkaufen", head = { "Preis/Stk", "Art" },
          empty = "Gerade keine Kaufempfehlungen.\n\nDafür braucht es ein paar Tage Preisdaten." },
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
    ns.Print(string.format("%s: empfohlen %s pro Stück – Preis im Verkaufsfenster eintragen.",
      ns.ItemName(entry.itemID), ns.FormatMoney(entry.price)))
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
function P:BuildData()
  local A, set, r, today = ns.Analysis, ns.db.settings, ns.realm, ns.Today()
  if self.mode == "bags" then
    local list = A.BagOverview(r.prices, today, set, ns.BagItems(), ns.VendorPrice)
    for _, e in ipairs(list) do
      e.cols = { ns.FormatMoney(e.price), e.tag }
      e.warn = (e.tag == "Halten")
      e.hint = "Klick: ins Verkaufsfenster legen"
    end
    return list
  end

  local out, seen = {}, {}
  for _, d in ipairs(r.bargains or {}) do
    if not seen[d.itemID] then
      seen[d.itemID] = true
      out[#out + 1] = {
        itemID = d.itemID, price = d.price, maxPrice = d.base * set.dealRatio,
        cols = { ns.FormatMoney(d.price), "Schnäppchen" },
        why = { string.format("%d Stück unter %s im letzten Scan, normal %s", d.qty, ns.FormatMoney(d.base * set.dealRatio), ns.FormatMoney(d.base)),
                string.format("Gewinn beim Weiterverkauf ≈ %s", ns.FormatMoney(d.profit)) },
        hint = "Klick: Name in die AH-Suche",
      }
    end
  end
  for _, e in ipairs(A.BuyList(r.prices, today, set)) do
    if not seen[e.itemID] then
      seen[e.itemID] = true
      e.price = e.stats.market
      e.maxPrice = e.stats.market * 1.05
      e.cols = { ns.FormatMoney(e.price), "Kaufen" }
      e.hint = "Klick: Name in die AH-Suche"
      out[#out + 1] = e
    end
  end
  return out
end

---------------------------------------------------------------------------
-- Oberfläche
---------------------------------------------------------------------------
local function CreatePanel()
  local ah = AuctionHouseFrame
  local f = CreateFrame("Frame", "GoldScoutAHPanel", ah, "BasicFrameTemplateWithInset")
  f:SetWidth(WIDTH)
  f:SetPoint("TOPLEFT", ah, "TOPRIGHT", 2, 0)
  f:SetPoint("BOTTOMLEFT", ah, "BOTTOMRIGHT", 2, 0)
  f:Hide()
  if type(f.CloseButton) == "table" and f.CloseButton.HookScript then
    f.CloseButton:HookScript("OnClick", function() ns.db.settings.ahPanelOpen = false end)
  end

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  title:SetPoint("TOP", 0, -5)
  title:SetText("GoldScout")

  -- Modus-Buttons und Scan
  f.modeButtons = {}
  local x = 10
  for _, key in ipairs({ "bags", "buy" }) do
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(95, 22)
    b:SetPoint("TOPLEFT", x, -28)
    b:SetText(MODES[key].label)
    b.key = key
    b:SetScript("OnClick", function() P.mode = key; P.offset = 0; P:Refresh() end)
    f.modeButtons[#f.modeButtons + 1] = b
    x = x + 99
  end
  local scan = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  scan:SetSize(120, 22)
  scan:SetPoint("TOPRIGHT", -10, -28)
  scan:SetText("Scannen")
  scan:SetScript("OnClick", function() ns.StartScan(true) end)

  -- Spaltenköpfe
  f.hName = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.hName:SetPoint("TOPLEFT", 36, -56)
  f.hName:SetText("Item")
  f.hCols = {}
  local xs, ws = { 180, 262 }, { 78, 66 }
  for c = 1, 2 do
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", xs[c], -56)
    fs:SetWidth(ws[c])
    fs:SetJustifyH("RIGHT")
    f.hCols[c] = fs
  end

  -- Zeilen
  f.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Button", nil, f)
    r:SetSize(WIDTH - 20, ROW_H)
    r:SetPoint("TOPLEFT", 10, -70 - (i - 1) * ROW_H)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 4, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 26, 0)
    r.name:SetWidth(140)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.cols = {}
    local cx = { 170, 252 }
    for c = 1, 2 do
      local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("LEFT", cx[c], 0)
      fs:SetWidth(ws[c])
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
      ns.Mark("Tooltip im AH-Panel")
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      if GameTooltip.SetItemByID then GameTooltip:SetItemByID(d.itemID) else GameTooltip:SetText(ns.ItemName(d.itemID)) end
      GameTooltip:AddLine(" ")
      for _, line in ipairs(d.why or {}) do GameTooltip:AddLine(line, 1, 0.82, 0, true) end
      if d.hint then GameTooltip:AddLine(d.hint, 0.4, 1, 0.4) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:Hide()
    f.rows[i] = r
  end

  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, delta)
    if not P.data then return end
    P.offset = math.max(0, math.min((P.offset or 0) - delta * 3, #P.data - ROWS))
    P:Redraw()
  end)

  f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  f.empty:SetPoint("TOP", 0, -120)
  f.empty:SetWidth(WIDTH - 40)

  f.footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.footer:SetPoint("BOTTOMLEFT", 12, 10)
  f.footer:SetWidth(WIDTH - 24)
  f.footer:SetJustifyH("LEFT")

  P.panel = f
end

local function CreateTabButton()
  local ah = AuctionHouseFrame
  local b = CreateFrame("Button", "GoldScoutAHTabButton", ah, "UIPanelButtonTemplate")
  b:SetSize(96, 24)
  local last = ah.Tabs and ah.Tabs[#ah.Tabs]
  if last then
    b:SetPoint("LEFT", last, "RIGHT", 6, 0)
  else
    b:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", 320, 2)
  end
  b:SetText("GoldScout")
  b:SetScript("OnClick", function() P:Toggle() end)
  P.tabButton = b
end

function P:Toggle()
  if not self.panel then return end
  local show = not self.panel:IsShown()
  ns.db.settings.ahPanelOpen = show
  if show then
    self.panel:Show()
    self:Refresh()
  else
    self.panel:Hide()
  end
end

function P:Refresh()
  if not (self.panel and self.panel:IsShown() and ns.realm) then return end
  self.data = self:BuildData()
  self:Redraw()
end

function P:Redraw()
  local f = self.panel
  if not (f and self.data) then return end
  local def = MODES[self.mode]
  for _, b in ipairs(f.modeButtons) do
    if b.key == self.mode then b:LockHighlight() else b:UnlockHighlight() end
  end
  for c = 1, 2 do f.hCols[c]:SetText(def.head[c]) end

  self.offset = math.max(0, math.min(self.offset or 0, #self.data - ROWS))
  for i = 1, ROWS do
    local row, d = f.rows[i], self.data[i + self.offset]
    row.data = d
    if d then
      row.icon:SetTexture(ns.ItemIcon(d.itemID) or "Interface\\Icons\\INV_Misc_QuestionMark")
      local name = ns.ItemName(d.itemID)
      if d.count and d.count > 1 then name = name .. " |cffaaaaaax" .. d.count .. "|r" end
      row.name:SetText(name)
      local tag = d.cols[2] or ""
      if d.warn then tag = "|cffff8040" .. tag .. "|r" elseif d.prio == 1 then tag = "|cff40ff40" .. tag .. "|r" end
      row.cols[1]:SetText(d.cols[1] or "")
      row.cols[2]:SetText(tag)
      row:Show()
    else
      row:Hide()
    end
  end
  if #self.data == 0 then f.empty:SetText(def.empty); f.empty:Show() else f.empty:Hide() end

  local r = ns.realm
  local ago = r.lastScan > 0 and math.floor((time() - r.lastScan) / 60)
  local src = "Scan: " .. (ago and ("vor " .. ago .. " Min.") or "noch nie")
  if ns.Auctionator and ns.Auctionator.Enabled() then
    src = src .. " · Auctionator: " .. (ns.Auctionator.LastImportText() or "noch nichts")
  end
  f.footer:SetText((self.mode == "bags" and "Klick = ins Verkaufsfenster · " or "Klick = in die Suche · ") .. src)
end

ns.On("AUCTION_HOUSE_SHOW", function()
  if not (ns.db and AuctionHouseFrame) then return end
  if not P.panel then
    CreatePanel()
    CreateTabButton()
  end
  if ns.db.settings.ahPanelOpen ~= false then
    P.panel:Show()
    P:Refresh()
  end
end)

local queued = false
local function QueueRefresh()
  if queued or not (P.panel and P.panel:IsShown()) then return end
  queued = true
  C_Timer.After(0.3, function() queued = false; P:Refresh() end)
end
ns.On("BAG_UPDATE_DELAYED", QueueRefresh)
ns.On("GET_ITEM_INFO_RECEIVED", QueueRefresh)
ns.AHTabRefresh = QueueRefresh
