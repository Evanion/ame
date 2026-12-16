-- Kitted: the addon table, the slash command, and start-up. Only our own entry goes into the game's SlashCmdList.
local _, ns = ...
ns.name = "Kitted"

SLASH_KITTED1 = "/kitted"
SlashCmdList.KITTED = function()
  ns.Window:Toggle()
end

-- the addon compartment's button (the TOC names it)
function _G.Kitted_OnAddonCompartmentClick()
  ns.Window:Toggle()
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
end
