-- A character's spec, as WoWSims numbers it (Scales.SPECS), from the talent tree the game gives (1-3), and for an
-- equipment set from the tree the game assigns it. Feral druids are cat unless the set is named for a bear or a
-- tank, or the player picked; the player can pick for any set. Pure.
local _, ns = ...

local Specs = {}
ns.Specs = Specs

-- class -> talent tree index -> WoWSims spec
Specs.TREES = {
  DRUID = { 1, 2, 4 },
  HUNTER = { 5, 5, 5 },
  MAGE = { 6, 6, 6 },
  PALADIN = { 7, 8, 9 },
  PRIEST = { 18, 18, 10 },
  ROGUE = { 11, 11, 11 },
  SHAMAN = { 12, 13, 14 },
  WARLOCK = { 15, 15, 15 },
  WARRIOR = { 16, 16, 17 },
}

local CAT, BEAR = 2, 3
local TANK_WORDS = { "bear", "tank" }

-- For(class, tree, name, picked) -> spec; picked (the player's choice for this set) wins
function Specs.For(class, tree, name, picked)
  if picked then
    return picked
  end
  local trees = Specs.TREES[class]
  local spec = trees and trees[tree or 0]
  if spec == CAT and name then
    local lower = name:lower()
    for _, word in ipairs(TANK_WORDS) do
      if lower:find(word, 1, true) then
        return BEAR
      end
    end
  end
  return spec
end

-- Name(spec) -> "Restoration", "Feral (cat)", ...
function Specs.Name(spec)
  local info = ns.Scales.SPECS[spec]
  return info and info.name or "?"
end
