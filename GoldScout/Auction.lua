-- GoldScout – Auction: AH-Vollscan und tägliche Preishistorie
-- Forever nutzt die moderne Auktionshaus-API; Vollscans sind nur alle 15 Minuten erlaubt.
local _, ns = ...

local SCAN_COOLDOWN = 15 * 60 + 5
local CHUNK = 2000
local scanning, processing = false, false
local debounce

local function SecondsUntilScan()
  return SCAN_COOLDOWN - (time() - (ns.realm.lastScan or 0))
end

function ns.StartScan(manual)
  if not ns.realm then return end
  if not ns.ahOpen then
    if manual then ns.Print("Öffne zuerst das Auktionshaus.") end
    return
  end
  if scanning or processing then
    if manual then ns.Print("Scan läuft bereits …") end
    return
  end
  local wait = SecondsUntilScan()
  if wait > 0 then
    if manual then ns.Print(string.format("Nächster Vollscan in %d Min. möglich.", math.ceil(wait / 60))) end
    return
  end
  if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then
    ns.Print("Auktionshaus-API nicht gefunden – Scan nicht möglich.")
    return
  end
  scanning = true
  ns.Mark("AH-Scan gestartet")
  ns.Print("AH-Vollscan gestartet …")
  C_AuctionHouse.ReplicateItems()
end

-- Kein automatischer Scan: nur ein Button am AH-Fenster und ein Hinweis im Chat
local ahButton

local function UpdateAHButton()
  if not ahButton then return end
  local wait = SecondsUntilScan()
  if scanning or processing then
    ahButton:SetText("Scan läuft …")
    ahButton:Disable()
  elseif wait > 0 then
    ahButton:SetText(string.format("Scan in %d Min.", math.ceil(wait / 60)))
    ahButton:Disable()
  else
    ahButton:SetText("GoldScout-Scan")
    ahButton:Enable()
  end
end
ns.UpdateAHButton = UpdateAHButton

local function CreateAHButton()
  if ahButton or not AuctionHouseFrame then return end
  ahButton = CreateFrame("Button", nil, AuctionHouseFrame, "UIPanelButtonTemplate")
  ahButton:SetSize(130, 22)
  ahButton:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -30, -1)
  ahButton:SetScript("OnClick", function() ns.StartScan(true); UpdateAHButton() end)
  ahButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("GoldScout: AH-Vollscan")
    GameTooltip:AddLine("Liest alle Angebote einmal aus (dauert einige Sekunden).", 1, 1, 1, true)
    GameTooltip:AddLine("Blizzard erlaubt das nur alle 15 Minuten.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  ahButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- Countdown aktuell halten, solange das AH offen ist
  local elapsed = 0
  ahButton:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed > 5 then elapsed = 0; UpdateAHButton() end
  end)
end

ns.On("AUCTION_HOUSE_SHOW", function()
  ns.ahOpen = true
  ns.Mark("AH geöffnet, Button angelegt")
  CreateAHButton()
  UpdateAHButton()
  local imported = ns.Auctionator and ns.Auctionator.ImportedToday()
  if SecondsUntilScan() <= 0 and ns.realm.lastScan < time() - 12 * 3600 and not imported then
    if ns.Auctionator and ns.Auctionator.Enabled() then
      ns.Print("Heute noch keine Preise – scanne mit Auctionator, GoldScout übernimmt die Preise automatisch.")
    else
      ns.Print("Heute noch kein Scan – Button „GoldScout-Scan“ oben rechts im AH oder /gs scan.")
    end
  end
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
  ns.ahOpen = false
end)

ns.On("REPLICATE_ITEM_LIST_UPDATE", function()
  if not scanning then return end
  -- Event kann mehrfach kommen: kurz warten, dann einmal auswerten
  if debounce then debounce:Cancel() end
  debounce = C_Timer.NewTimer(2, function()
    debounce = nil
    scanning = false
    ns.ProcessScan()
  end)
end)

function ns.ProcessScan()
  processing = true
  ns.Mark("AH-Scan wird ausgewertet")
  local n = C_AuctionHouse.GetNumReplicateItems() or 0
  local agg, parsed = {}, 0
  local i = 0  -- Index ist 0-basiert

  local function step()
    local last = math.min(i + CHUNK, n)
    for idx = i, last - 1 do
      local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID =
        C_AuctionHouse.GetReplicateItemInfo(idx)
      if itemID and buyout and buyout > 0 and count and count > 0 then
        local list = agg[itemID]
        if not list then list = {}; agg[itemID] = list end
        list[#list + 1] = buyout / count
        list[#list + 1] = count
        parsed = parsed + 1
      end
    end
    i = last
    if i < n then
      C_Timer.After(0, step)
    else
      ns.FinishScan(agg, n, parsed)
    end
  end
  step()
end

function ns.FinishScan(agg, total, parsed)
  local A = ns.Analysis
  local r = ns.realm
  local today = ns.Today()
  local items = 0

  if total > 0 and parsed == 0 then
    ns.Print("|cffff4040Scan lieferte " .. total .. " Einträge, aber keine lesbaren Preise. Die AH-API hat sich evtl. geändert.|r")
    processing = false
    return
  end

  -- Schnäppchen gegen den Verlauf OHNE heutigen Tag bewerten
  r.bargains = A.Bargains(agg, r.prices, today, ns.db.settings)
  if #r.bargains > 100 then
    for k = #r.bargains, 101, -1 do r.bargains[k] = nil end
  end

  for itemID, list in pairs(agg) do
    local mn, market, qty = A.Stats(list)
    if mn then
      local hist = r.prices[itemID]
      if not hist then hist = {}; r.prices[itemID] = hist end
      local oldMin, oldMarket = A.Decode(hist[today])
      if oldMin then
        -- mehrere Scans am Tag: Minimum behalten, Markt mitteln
        mn = math.min(mn, oldMin)
        market = (market + oldMarket) / 2
      end
      hist[today] = A.Encode(mn, market, qty)
      items = items + 1
    end
  end

  -- Verlauf auf HISTORY_DAYS kürzen
  local cutoff = today - ns.HISTORY_DAYS
  for itemID, hist in pairs(r.prices) do
    local any = false
    for d in pairs(hist) do
      if d < cutoff then hist[d] = nil else any = true end
    end
    if not any then r.prices[itemID] = nil end
  end

  r.lastScan = time()
  r.lastScanCount = items
  r.scanDays = r.scanDays or {}
  r.scanDays[today] = true
  for d in pairs(r.scanDays) do if d < cutoff then r.scanDays[d] = nil end end
  processing = false
  UpdateAHButton()
  ns.Print(string.format("Scan fertig: %d Angebote, %d verschiedene Items. %d Schnäppchen gefunden.",
    total, items, #r.bargains))
  if ns.UI then ns.UI:Refresh() end
  if ns.AHTabRefresh then ns.AHTabRefresh() end
end
