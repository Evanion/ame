-- Kitted: the addon table, the slash command, and start-up. Only our own entry goes into the game's SlashCmdList.
local _, ns = ...
ns.name = "Kitted"

SLASH_KITTED1 = "/kitted"
SlashCmdList.KITTED = function(msg)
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
_G.BINDING_HEADER_KITTED = "Kitted"
_G.BINDING_NAME_KITTED_COMPARE = "Compare the item under the mouse"
_G.BINDING_NAME_KITTED_TOGGLE = "Open or close Kitted"

function _G.Kitted_Toggle()
  ns.Window:Toggle()
end

function _G.Kitted_CompareHovered()
  local _, link = GameTooltip:GetItem()
  if link then
    ns.Window:CompareItem(link)
  end
end

-- the addon compartment's button (the TOC names it)
function _G.Kitted_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    ns.Window:ShowTab("settings")
  else
    ns.Window:Toggle()
  end
end

-- hovering the entry lists your GearScore and your group's
function _G.Kitted_OnAddonCompartmentEnter(_, button)
  GameTooltip:SetOwner(button, "ANCHOR_LEFT")
  ns.GearScoreLive.GroupTip(GameTooltip)
  GameTooltip:Show()
end

function _G.Kitted_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end

-- Start(): saved variables, the data addon, the hooks. Game/*.lua are loaded by then.
function ns.Start()
  KittedDB = KittedDB or {}
  KittedDB.version = KittedDB.version or 1
  if not KittedData and C_AddOns and C_AddOns.LoadAddOn then
    C_AddOns.LoadAddOn("Kitted_Data")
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
