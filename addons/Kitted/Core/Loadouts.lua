-- The loadouts a set can show (board "Loadouts"): Kitted's three, built from the set's scale; WoWSims' for the spec;
-- the player's own (later). A loadout is { key, name, by = "kitted" | "wowsims" | "yours", slots = { [slot] =
-- { id, e } } } with the game's inventory slots. Pure: the caller hands in the item list and the data.
local _, ns = ...

local Loadouts = {}
ns.Loadouts = Loadouts

Loadouts.NAMES = { raid = "Raid BiS", preRaid = "Pre-raid BiS", lowEffort = "Low effort" }

-- WoWSims' ItemSlot order -> the game's inventory slots
Loadouts.FROM_WOWSIMS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

-- Kitted(scale, items, stage, opts) -> a loadout, its candidates (for the slot lists), and what to learn
function Loadouts.Kitted(scale, items, stage, opts)
  local c = ns.Recommend.Candidates(scale, items, stage, opts)
  local gear, _, learn = ns.Recommend.Build(scale, items, stage, opts, c)
  local slots = {}
  for slot, item in pairs(gear) do
    slots[slot] = { id = item.id }
  end
  local name = Loadouts.NAMES[stage]
  if stage == "raid" then
    name = name .. " \194\183 phase " .. (opts.phase or 1)
  end
  return { key = "kitted:" .. stage, name = name, by = "kitted", stage = stage, slots = slots, learn = learn }, c
end

-- WoWSims(spec, data) -> WoWSims' loadouts for the spec, by name
function Loadouts.WoWSims(spec, data)
  local out = {}
  for key, row in pairs(data.loadouts or {}) do
    if row.spec == spec then
      local slots = {}
      for i, s in pairs(row.slots) do
        local slot = Loadouts.FROM_WOWSIMS[i]
        if slot then
          slots[slot] = { id = s.id, e = s.e }
        end
      end
      out[#out + 1] = { key = "wowsims:" .. key, name = row.name, by = "wowsims", slots = slots }
    end
  end
  table.sort(out, function(a, b)
    return a.name < b.name
  end)
  return out
end

-- Gear(loadout, item) -> { [slot] = item } for scoring; item(id) gives the item, or nil when it is not known
function Loadouts.Gear(loadout, item)
  local gear = {}
  for slot, s in pairs(loadout.slots) do
    gear[slot] = item(s.id) or nil
  end
  return gear
end
