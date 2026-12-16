-- Start-up, and clearing what Kitted read when the game says it changed.
local addonName, ns = ...

local frame = CreateFrame("Frame")

local CLEARS = {
  PLAYER_EQUIPMENT_CHANGED = true,
  EQUIPMENT_SETS_CHANGED = true,
  SKILL_LINES_CHANGED = true,
  PLAYER_LEVEL_UP = true,
  ACTIVE_TALENT_GROUP_CHANGED = true,
  PLAYER_TALENT_UPDATE = true,
  BAG_UPDATE_DELAYED = true,
}

local pending = false
local function clearSoon()
  if pending then
    return
  end
  pending = true
  C_Timer.After(0.2, function()
    pending = false
    ns.State.Clear()
    ns.Window.Clear()
    ns.Bags.Refresh()
    ns.Window:Refresh()
  end)
end

frame:SetScript("OnEvent", function(_, event, arg)
  if event == "ADDON_LOADED" and arg == addonName then
    frame:UnregisterEvent("ADDON_LOADED")
    ns.Start()
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    clearSoon()
  elseif CLEARS[event] then
    clearSoon()
  end
end)

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
for event in pairs(CLEARS) do
  frame:RegisterEvent(event)
end
