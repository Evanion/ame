-- A character's spec, as WoWSims numbers it (Scales.SPECS): for an equipment set from its name (Forever's
-- Equipment Manager cannot give a set a spec), for a talent group from the tree with the most points. The player's
-- pick for a set or talent group wins over both. Pure.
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

-- words in a set's name -> spec, per class, checked in order (the first match wins). Forever's Equipment Manager
-- offers no way to give a set a spec, so the name is the best guess until the player picks.
Specs.WORDS = {
  DRUID = {
    { 3, { "bear", "tank", "prot" } },
    { 2, { "cat", "feral", "dps", "kitty" } },
    { 4, { "resto", "heal", "tree" } },
    { 1, { "balance", "boomkin", "moonkin", "owl", "caster" } },
  },
  PALADIN = { { 8, { "prot", "tank" } }, { 7, { "holy", "heal" } }, { 9, { "ret", "dps" } } },
  PRIEST = { { 10, { "shadow", "dps" } }, { 18, { "holy", "disc", "heal" } } },
  SHAMAN = { { 14, { "resto", "heal" } }, { 13, { "enh", "melee" } }, { 12, { "elem", "caster" } } },
  WARRIOR = { { 17, { "prot", "tank" } }, { 16, { "fury", "arms", "dps" } } },
}

local function byName(class, name)
  local lower = name:lower()
  for _, rule in ipairs(Specs.WORDS[class] or {}) do
    for _, word in ipairs(rule[2]) do
      if lower:find(word, 1, true) then
        return rule[1]
      end
    end
  end
  return nil
end

-- single-spec classes: every set is that spec
local ONLY = { HUNTER = 5, MAGE = 6, ROGUE = 11, WARLOCK = 15 }

-- For(class, tree, name, picked) -> spec. A set: the player's pick, else its name, else the tree the game assigned
-- it. A talent group (no name): the pick, else the tree with the most points (Feral as cat).
function Specs.For(class, tree, name, picked)
  if picked then
    return picked
  end
  if name then
    local spec = byName(class, name) or ONLY[class]
    if spec then
      return spec
    end
  end
  local trees = Specs.TREES[class]
  return trees and trees[tree or 0]
end

-- Name(spec) -> "Restoration", "Feral (cat)", ...
function Specs.Name(spec)
  local info = ns.Scales.SPECS[spec]
  return info and info.name or "?"
end

-- the talent trees' names, in the game's order (a raid spec is a tree: Shadow, Holy ...)
Specs.TREE_NAMES = {
  DRUID = { "Balance", "Feral", "Restoration" },
  HUNTER = { "Beast Mastery", "Marksmanship", "Survival" },
  MAGE = { "Arcane", "Fire", "Frost" },
  PALADIN = { "Holy", "Protection", "Retribution" },
  PRIEST = { "Discipline", "Holy", "Shadow" },
  ROGUE = { "Assassination", "Combat", "Subtlety" },
  SHAMAN = { "Elemental", "Enhancement", "Restoration" },
  WARLOCK = { "Affliction", "Demonology", "Destruction" },
  WARRIOR = { "Arms", "Fury", "Protection" },
}

-- TreeName(class, tree) -> the tree's name, or "?"
function Specs.TreeName(class, tree)
  local names = Specs.TREE_NAMES[class or ""]
  return names and names[tree or 0] or "?"
end
