-- GoldScout – Minimap-Button und Eintrag im Addon-Menü der Minimap
local _, ns = ...

local ICON = "Interface\\Icons\\INV_Misc_Coin_02"
local button

local function UpdatePosition()
  if not button then return end
  local angle = math.rad(ns.db.settings.minimapAngle or 215)
  local radius = (Minimap:GetWidth() / 2) + 5
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function ShowTooltip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  GameTooltip:SetText("GoldScout")
  GameTooltip:AddLine("Linksklick: Fenster öffnen/schließen", 1, 1, 1)
  GameTooltip:AddLine("Rechtsklick: AH-Scan (Auktionshaus muss offen sein)", 1, 1, 1)
  GameTooltip:AddLine("Ziehen: Button verschieben", 0.7, 0.7, 0.7)
  if ns.realm and ns.realm.lastScan > 0 then
    GameTooltip:AddLine("Letzter Scan: " .. date("%d.%m. %H:%M", ns.realm.lastScan), 0.7, 0.7, 0.7)
  end
  GameTooltip:Show()
end

local function OnClick(mouseButton)
  if mouseButton == "RightButton" then
    ns.StartScan(true)
  else
    ns.UI:Toggle()
  end
end

local function CreateButton()
  if button or not Minimap then return end
  button = CreateFrame("Button", "GoldScoutMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local bg = button:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetPoint("TOPLEFT", 7, -5)

  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture(ICON)
  icon:SetPoint("TOPLEFT", 7, -6)

  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT")

  button:SetScript("OnClick", function(_, mouseButton) OnClick(mouseButton) end)
  button:SetScript("OnEnter", ShowTooltip)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  button:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      if mx and cx then
        ns.db.settings.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
        UpdatePosition()
      end
    end)
  end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  UpdatePosition()
end

function ns.SetMinimapButtonShown(show)
  ns.db.settings.minimapHide = not show
  if show then
    CreateButton()
    if button then button:Show() end
  elseif button then
    button:Hide()
  end
end

ns.OnInit(function()
  if not ns.db.settings.minimapHide then CreateButton() end
end)

-- Eintrag im Addon-Menü der Minimap (moderner Client), siehe AddonCompartmentFunc in der .toc
function GoldScout_OnAddonCompartmentClick(_, mouseButton)
  OnClick(mouseButton)
end
