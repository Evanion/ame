-- Kitted: the addon table and the slash command. Only our own entry goes into the game's SlashCmdList.
local _, ns = ...
ns.name = "Kitted"

SLASH_KITTED1 = "/kitted"
SlashCmdList.KITTED = function()
  print("Kitted: nothing to show yet")
end
