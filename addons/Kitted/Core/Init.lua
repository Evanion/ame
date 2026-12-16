-- Kitted: the addon table, the slash command, and start-up. Only our own entry goes into the game's SlashCmdList.
local _, ns = ...
ns.name = "Kitted"

SLASH_KITTED1 = "/kitted"
SlashCmdList.KITTED = function(msg)
  if strtrim(msg or ""):lower() == "gs" then
    ns.GearScoreLive.Print() -- your GearScore and your group's, in chat
  else
    ns.Window:Toggle()
  end
end

-- the addon compartment's button (the TOC names it)
function _G.Kitted_OnAddonCompartmentClick()
  ns.Window:Toggle()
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
end
