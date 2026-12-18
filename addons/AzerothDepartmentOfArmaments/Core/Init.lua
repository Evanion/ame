-- ADA: the addon table, the slash command, and start-up. Only our own entry goes into the game's SlashCmdList.
local _, ns = ...
ns.name = "ADA"

SLASH_ADA1 = "/ada"
SlashCmdList.ADA = function(msg)
  local cmd = strtrim(msg or ""):lower()
  if cmd == "gs" then
    ns.GearScoreLive.Print() -- your GearScore and your group's, in chat
  elseif cmd == "loot" then
    ns.LootWindow.Toggle() -- the loot council: offers, votes, prices, the EP/GP log
  elseif cmd == "names" then
    ns.Loot.PrintNames() -- how the game names you and your group (Forever's two-word names)
  else
    ns.Window:Toggle()
  end
end

-- key bindings (Bindings.xml): Options, Keybindings, AddOns
_G.BINDING_HEADER_ADA = "ADA"
_G.BINDING_NAME_ADA_COMPARE = "Compare the item under the mouse"
_G.BINDING_NAME_ADA_TOGGLE = "Open or close ADA"

function _G.ADA_Toggle()
  ns.Window:Toggle()
end

function _G.ADA_CompareHovered()
  local _, link = GameTooltip:GetItem()
  if link then
    ns.Window:CompareItem(link)
  end
end

-- the addon compartment's button (the TOC names it)
function _G.ADA_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    ns.Window:ShowTab("settings")
  else
    ns.Window:Toggle()
  end
end

-- hovering the entry lists your GearScore and your group's
function _G.ADA_OnAddonCompartmentEnter(_, button)
  GameTooltip:SetOwner(button, "ANCHOR_LEFT")
  ns.GearScoreLive.GroupTip(GameTooltip)
  GameTooltip:Show()
end

function _G.ADA_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end

-- Start(): saved variables, the data addon, the hooks. Game/*.lua are loaded by then.
function ns.Start()
  ADA_DB = ADA_DB or {}
  ADA_DB.version = ADA_DB.version or 1
  if not ADA_Data and C_AddOns and C_AddOns.LoadAddOn then
    C_AddOns.LoadAddOn("AzerothDepartmentOfArmaments_Data")
  end
  ns.Tooltip.Install()
  ns.Bags.Install()
  ns.Arrows.Install()
  ns.GearScoreLive.Install()
  ns.CharCaps.Install()
  ns.Nameplates.Install()
  ns.Launcher.Install()
  ns.Loot.Install()
end
