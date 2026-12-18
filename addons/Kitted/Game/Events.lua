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

local pending, rebuild, bankOpen = false, false, false
local function clearSoon()
  if pending then
    return
  end
  pending = true
  C_Timer.After(0.2, function()
    pending = false
    if bankOpen then
      ns.State.ScanBank() -- something moved while the bank is open
    end
    ns.State.Clear()
    if rebuild then
      ns.Window.Clear() -- the loadouts again: an item they held is gone, or the character changed
      rebuild = false
    end
    ns.Bags.Refresh()
    ns.Arrows.Refresh()
    ns.Window:Refresh()
    ns.CharCaps.Refresh()
    if ns.LootWindow then
      ns.LootWindow.Refresh() -- an item a raider's report names has come: its link instead of "item:<id>"
    end
  end)
end

-- Rebuild(): the loadouts again, soon (an item they held turned out not to be in the game)
function ns.Rebuild()
  rebuild = true
  clearSoon()
end

frame:SetScript("OnEvent", function(_, event, arg, success)
  if event == "ADDON_LOADED" and arg == addonName then
    frame:UnregisterEvent("ADDON_LOADED")
    ns.Start()
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    if success == false and arg then
      ns.ItemInfo.missing[arg] = true -- the server has no such item: loadouts leave it out
      rebuild = true
    elseif arg and ns.ItemInfo.binding[arg] then
      ns.ItemInfo.binding[arg] = nil -- a craft's bind type came: it may belong in the loadouts after all
      rebuild = true
    end
    clearSoon()
  elseif event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
    bankOpen = true
    clearSoon()
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = false
  elseif CLEARS[event] then
    rebuild = true
    clearSoon()
  end
end)

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
for _, event in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED" }) do
  frame:RegisterEvent(event)
end
for event in pairs(CLEARS) do
  frame:RegisterEvent(event)
end
