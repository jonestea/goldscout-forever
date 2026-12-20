-- GoldScout – Loot: baut deine eigenen Forever-Droptables auf
-- Erfasst pro Mob-ID: gelootete Leichen, Münzen, Items und Kürschner-/Sammelausbeute.
-- Hinweis: Das Kampflog (COMBAT_LOG_EVENT_UNFILTERED) ist in WoW Forever für Addons gesperrt.
-- Ein "Kill" ist deshalb eine Leiche, die du selbst lootest.
local _, ns = ...

local SLOT_ITEM = (Enum and Enum.LootSlotType and Enum.LootSlotType.Item) or 1
local SLOT_MONEY = (Enum and Enum.LootSlotType and Enum.LootSlotType.Money) or 2

local looted = {}       -- GUID -> Zeitpunkt (zweiter Loot derselben Leiche = Kürschnern)
local pending = {}      -- GUIDs der aktuell offenen Loot-Session
local inLoot = false
local moneyStart, moneyNpc
local lastKill, lastZone

function ns.GetMob(npcID, name)
  local m = ns.db.mobs[npcID]
  if not m then
    m = { kills = 0, loots = 0, money = 0, items = {}, gathers = 0, gather = {} }
    ns.db.mobs[npcID] = m
  end
  if name and name ~= "" then m.name = name end
  return m
end

local function ZoneKill(npcID)
  local zone = GetRealZoneText() or "?"
  local z = ns.db.zones[zone]
  if not z then
    z = { time = 0, mobs = {} }
    ns.db.zones[zone] = z
  end
  local now = GetTime()
  -- Farmzeit = Abstände zwischen gelooteten Kills, solange < 2 Minuten (Pausen zählen nicht)
  if lastKill and lastZone == zone and now - lastKill < 120 then
    z.time = z.time + (now - lastKill)
  end
  lastKill, lastZone = now, zone
  z.mobs[npcID] = (z.mobs[npcID] or 0) + 1
  return zone
end

-- Namen eines Mobs finden, falls er gerade Ziel oder unter der Maus ist
local function NameForGUID(guid)
  for _, unit in ipairs({ "target", "mouseover", "focus" }) do
    local ok, same = pcall(function() return UnitGUID(unit) == guid end)
    if ok and same then return UnitName(unit) end
  end
end

ns.On("LOOT_READY", function()
  if inLoot or not ns.db then return end
  inLoot = true
  ns.Mark("Loot-Fenster")
  if IsFishingLoot and IsFishingLoot() then return end

  local seen = {}
  local moneyGUID
  for slot = 1, GetNumLootItems() do
    local slotType = GetLootSlotType(slot)
    local src = { GetLootSourceInfo(slot) }
    for i = 1, #src, 2 do
      local guid, qty = src[i], src[i + 1] or 1
      local npcID = ns.NpcIDFromGUID(guid)
      if npcID then
        local isGather = looted[guid] ~= nil
        local m = ns.GetMob(npcID, not isGather and NameForGUID(guid) or nil)
        if not seen[guid] then
          seen[guid] = true
          if isGather then
            m.gathers = m.gathers + 1
          else
            m.loots = m.loots + 1
            m.kills = m.kills + 1
            m.zone = ZoneKill(npcID)
          end
        end
        if slotType == SLOT_ITEM then
          local itemID = ns.ItemIDFromLink(GetLootSlotLink(slot))
          if itemID then
            local t = isGather and m.gather or m.items
            t[itemID] = (t[itemID] or 0) + qty
          end
        elseif slotType == SLOT_MONEY and not isGather then
          moneyGUID = moneyGUID or guid
        end
      end
    end
  end
  for guid in pairs(seen) do pending[guid] = true end
  if moneyGUID then
    moneyStart, moneyNpc = GetMoney(), ns.NpcIDFromGUID(moneyGUID)
  end
end)

ns.On("LOOT_CLOSED", function()
  inLoot = false
  local now = GetTime()
  for guid in pairs(pending) do looted[guid] = now end
  wipe(pending)
  if moneyStart and moneyNpc then
    local start, npc = moneyStart, moneyNpc
    C_Timer.After(0.5, function()
      local diff = GetMoney() - start
      if diff > 0 and diff < 10000000 then
        local m = ns.GetMob(npc)
        m.money = m.money + diff
      end
    end)
  end
  moneyStart, moneyNpc = nil, nil
end)

-- Alte Einträge regelmäßig aufräumen
ns.OnInit(function()
  C_Timer.NewTicker(300, function()
    local now = GetTime()
    for guid, t in pairs(looted) do if now - t > 900 then looted[guid] = nil end end
  end)
end)
