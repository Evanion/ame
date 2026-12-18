-- The minimap button and data broker source (board "Minimap button and tooltip"): LibDataBroker and LibDBIcon, as
-- Azeroth Mercantile Exchange's launcher does it. Left-click: the window. Right-click: "buy without asking" on or
-- off. The tooltip lists what is low; the button carries their count.
local ADDON, ns = ...
local L = ns.L
local Kit = ns.Kit

local Launcher = { ICON = "Interface\\AddOns\\ReagentOrderingAndSupplyExchange\\media\\Icon" }
ns.Launcher = Launcher

function Launcher.Click(button)
  if button == "RightButton" then
    local on = not ns.db.settings.autoBuy
    ns.List.Setting("autoBuy", on)
    ns.Print(on and L["buying at vendors without asking."] or L["a box asks before buying at vendors."])
  else
    ns.Window:Toggle()
  end
end

function Launcher.Low()
  return ns.Stock.Low(ns.List.Items(), ns.Bags.Count())
end

function Launcher.FillTooltip(tt)
  tt:AddLine(Kit.Color("heading", "ROSE"))
  local low = Launcher.Low()
  if #low > 0 then
    tt:AddLine(Kit.Color("dim", L["Low"]))
    for _, l in ipairs(low) do
      local info = ns.Items.Info(l.entry.id)
      local icon = info.icon and ("|T%s:12:12:0:0:64:64:5:59:5:59|t "):format(info.icon) or ""
      tt:AddDoubleLine(
        icon .. ns.Items.Name(l.entry.id),
        Kit.Color("bad", l.have) .. Kit.Color("dim", " / " .. l.entry.keep)
      )
    end
  elseif #ns.List.Items() > 0 then
    tt:AddLine(Kit.Color("dim", L["Nothing is low"]))
  end
  tt:AddLine(" ")
  tt:AddLine(Kit.Color("dim", L["Left-click: the window"]))
  tt:AddLine(Kit.Color("dim", L["Right-click: buying asks first, on or off"]))
end

-- the count of low items on the minimap button: a round red badge
local function badge(button)
  local b = CreateFrame("Frame", nil, button)
  b:SetSize(13, 13)
  b:SetPoint("TOPRIGHT", 2, 1)
  b:SetFrameLevel(button:GetFrameLevel() + 5)
  b.bg = b:CreateTexture(nil, "ARTWORK")
  b.bg:SetAllPoints()
  Kit.Fill(b.bg, "badge")
  if b.CreateMaskTexture then
    local mask = b:CreateMaskTexture()
    mask:SetAllPoints()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    b.bg:AddMaskTexture(mask)
  end
  b.text = Kit.Text(b, { size = 9, bold = true, color = "white", justify = "CENTER" })
  b.text:SetPoint("CENTER", 0, 0)
  return b
end

function Launcher:Update()
  if not (self.object and ns.db) then
    return
  end
  local low = #Launcher.Low()
  self.object.text = low > 0 and ("ROSE " .. Kit.Color("bad", low)) or "ROSE"
  local icon = LibStub("LibDBIcon-1.0", true)
  if not icon then
    return
  end
  if ns.db.settings.minimap.hide then
    icon:Hide(ADDON)
  else
    icon:Show(ADDON)
  end
  local button = icon.GetMinimapButton and icon:GetMinimapButton(ADDON)
  if button then
    self.badge = self.badge or badge(button)
    self.badge:SetShown(low > 0)
    self.badge.text:SetText(low > 9 and "9+" or tostring(low))
  end
end

function Launcher:Init()
  local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
  if not LDB then
    return
  end
  self.object = LDB:NewDataObject(ADDON, {
    type = "data source",
    text = "ROSE",
    label = "ROSE",
    icon = Launcher.ICON,
    OnClick = function(_, button)
      Launcher.Click(button)
    end,
    OnTooltipShow = Launcher.FillTooltip,
  })
  local icon = LibStub("LibDBIcon-1.0", true)
  if icon and self.object then
    icon:Register(ADDON, self.object, ns.db.settings.minimap)
  end
  self:Update()
end

ns.On("ROSE_READY", function()
  Launcher:Init()
end)
ns.On("ROSE_CHANGED", function()
  Launcher:Update()
end)
