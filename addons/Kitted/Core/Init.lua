-- Kitted: the addon table, the slash command, and start-up. Only our own entry goes into the game's SlashCmdList.
local _, ns = ...
ns.name = "Kitted"

SLASH_KITTED1 = "/kitted"
SlashCmdList.KITTED = function()
  print("Kitted: the window is not built yet; item tooltips and bag arrows are on")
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
