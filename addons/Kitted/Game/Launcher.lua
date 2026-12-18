-- The minimap button (LibDBIcon, on the broker feed from Game/GearScore.lua) and Kitted's page in the game's
-- Options, AddOns: a line on what Kitted does and a button to its Settings tab, where every setting lives (board
-- "Options"). Settings changes are applied here.
local _, ns = ...

local Launcher = {}
ns.Launcher = Launcher

local NAME = "Kitted"

local function icon()
  return LibStub and LibStub("LibDBIcon-1.0", true)
end

-- the minimap button: shown with the setting on
function Launcher.Minimap()
  local lib, broker = icon(), ns.GearScoreLive.broker
  if not lib or not broker then
    return
  end
  KittedDB.minimapIcon = KittedDB.minimapIcon or {}
  KittedDB.minimapIcon.hide = not ns.Settings.Get("minimap")
  if not lib:IsRegistered(NAME) then
    lib:Register(NAME, broker, KittedDB.minimapIcon)
  end
  if KittedDB.minimapIcon.hide then
    lib:Hide(NAME)
  else
    lib:Show(NAME)
  end
end

local function optionsPage()
  local Blizzard = _G.Settings -- the game's options API
  if not (Blizzard and Blizzard.RegisterCanvasLayoutCategory and Blizzard.RegisterAddOnCategory) then
    return
  end
  local page = CreateFrame("Frame")
  local title = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText(NAME)
  local intro = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
  intro:SetWidth(560)
  intro:SetJustifyH("LEFT")
  intro:SetText(
    "Gear scores, upgrade arrows and best-in-slot lists with where each item drops.\n\n"
      .. "All of Kitted's settings are in its own window: |cff4fb477/kitted|r, Settings tab."
  )
  local open = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  open:SetSize(200, 24)
  open:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -16)
  open:SetText("Open Kitted settings")
  open:SetScript("OnClick", function()
    if _G.SettingsPanel and _G.SettingsPanel:IsShown() then
      pcall(_G.HideUIPanel, _G.SettingsPanel)
    end
    ns.Window:ShowTab("settings")
  end)
  Blizzard.RegisterAddOnCategory(Blizzard.RegisterCanvasLayoutCategory(page, NAME))
end

-- a setting changed: what shows it now
local APPLY = {
  itemTips = function() end, -- the next tooltip
  playerTips = function() end,
  bagArrows = function()
    ns.Bags.Refresh()
  end,
  shopArrows = function()
    ns.Arrows.Refresh()
  end,
  gsLines = function()
    ns.GearScoreLive.Lines()
  end,
  plates = function()
    ns.Nameplates.Refresh()
  end,
  capsSheet = function()
    ns.CharCaps.Refresh()
  end,
  inspect = function() end, -- the next read
  minimap = Launcher.Minimap,
}

function Launcher.Install()
  optionsPage()
  Launcher.Minimap()
  ns.Settings.OnChange(function(key)
    if APPLY[key] then
      APPLY[key]()
    end
  end)
end
