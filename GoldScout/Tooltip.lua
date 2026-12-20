-- GoldScout – Tooltips: Marktpreis/Trend an Items, Gold pro Kill an Mobs
local _, ns = ...

local function AddItemLines(tt, itemID)
  ns.Mark("Item-Tooltip")
  if not (ns.realm and itemID and tt.AddLine) then return end
  local hist = ns.realm.prices[itemID]
  if not hist and ns.Auctionator and ns.Auctionator.Enabled() then
    -- neues Item entdeckt: Preis direkt aus Auctionator holen
    if ns.Auctionator.ImportItem(itemID, ns.Today()) then hist = ns.realm.prices[itemID] end
  end
  if not hist then return end
  local s = ns.Analysis.ItemStats(hist, ns.Today())
  if not s then
    local _, market = ns.Analysis.Latest(hist, ns.Today(), ns.HISTORY_DAYS)
    if market then tt:AddLine("|cffffd200GoldScout:|r zuletzt " .. ns.FormatMoney(market), 1, 1, 1) end
    return
  end
  local line = "|cffffd200GoldScout:|r Markt " .. ns.FormatMoney(s.market)
  if s.base then line = line .. "  ·  Median " .. ns.FormatMoney(s.base) end
  if s.trend then
    local color = s.trend >= 0 and "|cff40ff40" or "|cffff6060"
    line = line .. "  ·  " .. color .. ns.FormatPct(s.trend) .. "|r"
  end
  tt:AddLine(line, 1, 1, 1)
end

local function AddUnitLines(tt, guid)
  ns.Mark("Mob-Tooltip")
  if not (ns.db and guid and tt.AddLine) then return end
  local ok, npcID = pcall(ns.NpcIDFromGUID, guid)
  local m = ok and npcID and ns.db.mobs[npcID]
  if not m then return end
  if not m.name and tt.GetUnit then
    local name = tt:GetUnit()
    if name then m.name = name end
  end
  local v = ns.Analysis.MobValue(m, ns.ItemValue)
  if not v then return end
  local txt = string.format("|cffffd200GoldScout:|r ~%s pro Kill (%d Kills)", ns.FormatMoney(v.total), v.samples)
  tt:AddLine(txt, 1, 1, 1)
  if v.gather > 0 then
    tt:AddLine("   davon Kürschnern/Sammeln: " .. ns.FormatMoney(v.gather), 0.8, 0.8, 0.8)
  end
end

ns.OnInit(function()
  if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
      if data and data.id then pcall(AddItemLines, tt, data.id) end
    end)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt, data)
      local guid = data and data.guid
      if not guid and tt.GetUnit then
        local _, unit = tt:GetUnit()
        guid = unit and UnitGUID(unit)
      end
      pcall(AddUnitLines, tt, guid)
    end)
  else
    GameTooltip:HookScript("OnTooltipSetItem", function(tt)
      local _, link = tt:GetItem()
      AddItemLines(tt, ns.ItemIDFromLink(link))
    end)
    GameTooltip:HookScript("OnTooltipSetUnit", function(tt)
      local _, unit = tt:GetUnit()
      AddUnitLines(tt, unit and UnitGUID(unit))
    end)
  end
end)
