-- In a capital: one line on screen and in chat with what is low, once per visit (settings.warnCapital).
--
-- The client has no "is a capital" call; the player's map is compared with the six capitals' map IDs. Orgrimmar
-- (1454) was read in game on 2026-12-08 (build 1.60.1: the Classic map IDs); the other five are the Classic IDs
-- beside it. Entering fires ZONE_CHANGED_NEW_AREA with the new map already in place; a login or reload inside one
-- counts as entering.
local _, ns = ...
local L = ns.L

local Capital = { inside = false }
ns.Capital = Capital

Capital.MAPS = {
  [1453] = true, -- Stormwind City
  [1454] = true, -- Orgrimmar
  [1455] = true, -- Ironforge
  [1456] = true, -- Thunder Bluff
  [1457] = true, -- Darnassus
  [1458] = true, -- Undercity
}

function Capital.Here()
  local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  return id ~= nil and Capital.MAPS[id] == true
end

-- pure: whether this zone change should warn. state.inside is kept between calls.
function Capital.Entered(state, here)
  local entered = here and not state.inside
  state.inside = here and true or false
  return entered
end

function Capital.Notify()
  local low = ns.Stock.Low(ns.List.Items(), ns.Bags.Count())
  if #low == 0 then
    return false
  end
  ns.Print(ns.Report.Low(low) .. L[". A vendor or your bank can fill them."])
  local text = L["Restock:"] .. " " .. ns.Report.Low(low, true)
  if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] then
    RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
  elseif UIErrorsFrame and UIErrorsFrame.AddMessage then
    UIErrorsFrame:AddMessage(text, 1, 0.8, 0.2)
  end
  return true
end

local function check()
  if not ns.db then
    return
  end
  if Capital.Entered(Capital, Capital.Here()) and ns.db.settings.warnCapital then
    -- names for the links: asked for first, the line a moment later
    for _, e in ipairs(ns.List.Items()) do
      ns.Items.Info(e.id)
    end
    ns.After(1.5, Capital.Notify)
  end
end

ns.On("ZONE_CHANGED_NEW_AREA", check)
ns.On("PLAYER_ENTERING_WORLD", function()
  ns.After(2, check) -- the map and the bags are not in yet at login
end)
