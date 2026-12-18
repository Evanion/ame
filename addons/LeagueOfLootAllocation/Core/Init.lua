-- LOLA: the addon table, the slash command, and start-up. Only our own entry goes into the game's SlashCmdList.
local _, ns = ...
ns.name = "LOLA"

SLASH_LOLA1 = "/lola"
SlashCmdList.LOLA = function(msg)
  local cmd = strtrim(msg or ""):lower()
  -- on their own: an error in the cards does not take the rest of /lola with it
  local command = ns.GroupLoot and ns.GroupLoot.Command
  local ok, handled = true, false
  if command then
    ok, handled = pcall(command, cmd)
  end
  if not ok then
    print("|cff4fb477LOLA|r: the roll cards could not do that. " .. tostring(handled))
  elseif handled then
    ns.Window:Refresh() -- the roll cards' command (on, off, status, de, de list): the Settings tab shows their switch
  elseif cmd == "gs" then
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
_G.BINDING_HEADER_LOLA = "LOLA"
_G.BINDING_NAME_LOLA_COMPARE = "Compare the item under the mouse"
_G.BINDING_NAME_LOLA_TOGGLE = "Open or close LOLA"

function _G.LOLA_Toggle()
  ns.Window:Toggle()
end

function _G.LOLA_CompareHovered()
  local _, link = GameTooltip:GetItem()
  if link then
    ns.Window:CompareItem(link)
  end
end

-- the addon compartment's button (the TOC names it)
function _G.LOLA_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    ns.Window:ShowTab("settings")
  else
    ns.Window:Toggle()
  end
end

-- hovering the entry lists your GearScore and your group's
function _G.LOLA_OnAddonCompartmentEnter(_, button)
  GameTooltip:SetOwner(button, "ANCHOR_LEFT")
  ns.GearScoreLive.GroupTip(GameTooltip)
  GameTooltip:Show()
end

function _G.LOLA_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end

-- Start(): saved variables, the data addon, the hooks. Game/*.lua are loaded by then.
function ns.Start()
  LOLA_DB = LOLA_DB or {}
  LOLA_DB.version = LOLA_DB.version or 1
  if not LOLA_Data and C_AddOns and C_AddOns.LoadAddOn then
    C_AddOns.LoadAddOn("LeagueOfLootAllocation_Data")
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
