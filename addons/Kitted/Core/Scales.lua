-- Scales: stat weights, and an item's score under one. The defaults ship as Pawn strings, so each reads the same
-- in the code as in Pawn and in Kitted's Export. Pure.
local _, ns = ...

local Scales = {}
ns.Scales = Scales

-- WoWSims' Spec enum numbers, as Kitted_Data's loadouts use them
Scales.SPECS = {
  [1] = { class = "DRUID", name = "Balance" },
  [2] = { class = "DRUID", name = "Feral (cat)" },
  [3] = { class = "DRUID", name = "Feral (bear)" },
  [4] = { class = "DRUID", name = "Restoration" },
  [5] = { class = "HUNTER", name = "Hunter" },
  [6] = { class = "MAGE", name = "Mage" },
  [7] = { class = "PALADIN", name = "Holy" },
  [8] = { class = "PALADIN", name = "Protection" },
  [9] = { class = "PALADIN", name = "Retribution" },
  [10] = { class = "PRIEST", name = "Shadow" },
  [18] = { class = "PRIEST", name = "Healer" },
  [11] = { class = "ROGUE", name = "Rogue" },
  [12] = { class = "SHAMAN", name = "Elemental" },
  [13] = { class = "SHAMAN", name = "Enhancement" },
  [14] = { class = "SHAMAN", name = "Restoration" },
  [15] = { class = "WARLOCK", name = "Warlock" },
  [16] = { class = "WARRIOR", name = "Fury and Arms" },
  [17] = { class = "WARRIOR", name = "Protection" },
}

-- The scale a spec gets by the character's talents, where its trees want different stats: spec -> talent tree (the
-- one with the most points, in the game's order) -> scale reference
Scales.BY_TREE = {
  [5] = { "wowsims:hunter/dps/Turret", "wowsims:hunter/dps/Turret", "wowsims:hunter/dps/Melee" }, -- Survival: melee
  [6] = { "kitted:6:arcane", "kitted:6:fire", "kitted:6:frost" },
  [11] = { "wowsims:rogue/dps/Assassination", "wowsims:rogue/dps/Combat Sinister", "wowsims:rogue/dps/Subtlety" },
  [16] = { "wowsims:warrior/dps/Pre-BiS - Arms", "wowsims:warrior/dps/Pre-BiS - Fury" },
  [18] = { "wowsims:priest/healer/Disc Raid Healing", "wowsims:priest/healer/Holy Raid Healing" },
}

-- WoWSims' scale a spec gets when its tree is not known, where WoWSims has several; others take the first by name
Scales.PREFERRED = {
  [5] = "hunter/dps/Turret", -- ranged
  [11] = "rogue/dps/Subtlety",
  [16] = "warrior/dps/Pre-BiS - Arms",
  [18] = "priest/healer/Holy Raid Healing",
}

-- DefaultRef(spec, tree, scales) -> the reference of the scale a spec gets by default: by the talent tree where its
-- trees differ, else Kitted's, else WoWSims' (scales = Kitted_Data.scales)
function Scales.DefaultRef(spec, tree, scales)
  local byTree = tree and Scales.BY_TREE[spec] and Scales.BY_TREE[spec][tree]
  if byTree then
    local kind, rest = byTree:match("^(%w+):(.+)$")
    if (kind == "kitted" and Scales.DEFAULTS[rest]) or (kind == "wowsims" and scales and scales[rest]) then
      return byTree
    end
  end
  if Scales.DEFAULTS[spec] then
    return "kitted:" .. spec
  end
  local preferred = Scales.PREFERRED[spec]
  if preferred and scales and scales[preferred] then
    return "wowsims:" .. preferred
  end
  local keys = {}
  for key, row in pairs(scales or {}) do
    if row.spec == spec then
      keys[#keys + 1] = key
    end
  end
  table.sort(keys)
  return keys[1] and "wowsims:" .. keys[1] or nil
end

-- Kitted's own default weights (Pawn strings: hit, crit, haste and expertise per 1%), for specs WoWSims has none
-- for; Kitted_Data.scales has WoWSims' for the rest.
Scales.DEFAULTS = {
  -- Kitted's Feral cat scale for Forever phase 1, in attack power: 1% crit (14 rating) ~ 28, 1% hit (10) ~ 25,
  -- 1% expertise ~ 22, 1% haste ~ 12, 1 weapon DPS ~ 14 (WoWSims' AP per DPS), Agility = Strength (as guides rank
  -- them). Its caps are in Scales.CAPS.
  [2] = '( Pawn: v1: "Kitted Feral Cat": Ap=1, FeralAp=1, Strength=2.2, Agility=2.2, CritRating=28, '
    .. "HitRating=25, ExpertiseRating=22, HasteRating=12, MeleeDps=14, Stamina=0.1, Intellect=0.1, Spirit=0.05 )",
  -- Kitted's Bear scale, survival first, in stamina: what keeps a bear up (stamina, armor, which bear form multiplies
  -- 4.6 times, agility for dodge and armor, defense up to the cap), then threat (expertise and hit, up to their caps).
  -- WoWSims' Bear scale, weighted for threat, is the other choice.
  [3] = '( Pawn: v1: "Kitted Bear (survival)": Stamina=1, Agility=0.8, Armor=0.12, BonusArmor=0.05, '
    .. "DefenseRating=1.2, DodgeRating=0.6, ExpertiseRating=5, HitRating=4, Strength=0.25, Ap=0.1, FeralAp=0.1, "
    .. "CritRating=1.4, HasteRating=1 )",
  -- Kitted's estimates for the specs WoWSims has no weights for, Forever phase 1, in the spec's main stat; hit, crit
  -- and haste per 1% in the range WoWSims gives the other casters and healers (hit about 11, crit 6 to 7, haste 10).
  [6] = '( Pawn: v1: "Kitted Mage": SpellDamage=1, FireSpellDamage=0.4, FrostSpellDamage=0.4, '
    .. "ArcaneSpellDamage=0.3, SpellHitRating=11.5, SpellCritRating=7, SpellHasteRating=10, Intellect=0.25, "
    .. "Spirit=0.05, Mp5=0.1, Stamina=0.05 )",
  -- per tree: its school's spell damage counts in full; Arcane keeps more of its mana (intellect, spirit), Fire's
  -- crits feed Ignite and Critical Mass
  ["6:arcane"] = '( Pawn: v1: "Kitted Mage (Arcane)": SpellDamage=1, ArcaneSpellDamage=1, FireSpellDamage=0.05, '
    .. "FrostSpellDamage=0.05, SpellHitRating=11.5, SpellCritRating=6, SpellHasteRating=10, Intellect=0.35, "
    .. "Spirit=0.2, Mp5=0.3, Stamina=0.05 )",
  ["6:fire"] = '( Pawn: v1: "Kitted Mage (Fire)": SpellDamage=1, FireSpellDamage=1, FrostSpellDamage=0.05, '
    .. "ArcaneSpellDamage=0.05, SpellHitRating=11.5, SpellCritRating=9, SpellHasteRating=9, Intellect=0.25, "
    .. "Spirit=0.05, Mp5=0.1, Stamina=0.05 )",
  ["6:frost"] = '( Pawn: v1: "Kitted Mage (Frost)": SpellDamage=1, FrostSpellDamage=1, FireSpellDamage=0.05, '
    .. "ArcaneSpellDamage=0.05, SpellHitRating=11.5, SpellCritRating=7, SpellHasteRating=10, Intellect=0.25, "
    .. "Spirit=0.05, Mp5=0.1, Stamina=0.05 )",
  -- Holy paladin: intellect and crit feed Illumination's mana back
  [7] = '( Pawn: v1: "Kitted Holy Paladin": Healing=1, Intellect=0.6, SpellCritRating=10, SpellHasteRating=8, '
    .. "Mp5=0.9, Spirit=0.15, Stamina=0.1 )",
  -- Protection paladin, survival first, in stamina, as Kitted's Bear; then threat (spell damage, Holy, hit)
  [8] = '( Pawn: v1: "Kitted Protection Paladin": Stamina=1, Agility=0.4, Strength=0.3, Armor=0.1, '
    .. "BonusArmor=0.1, DefenseRating=1.2, DodgeRating=0.8, ParryRating=0.7, BlockRating=0.4, BlockValue=0.3, "
    .. "SpellDamage=0.4, HolySpellDamage=0.4, ExpertiseRating=4, HitRating=4, Intellect=0.1 )",
  [14] = '( Pawn: v1: "Kitted Restoration Shaman": Healing=1, Intellect=0.4, Mp5=1, SpellCritRating=7, '
    .. "SpellHasteRating=9, Spirit=0.25, Stamina=0.1 )",
  [15] = '( Pawn: v1: "Kitted Warlock": SpellDamage=1, ShadowSpellDamage=0.8, FireSpellDamage=0.2, '
    .. "SpellHitRating=11.5, SpellCritRating=6, SpellHasteRating=10, Intellect=0.2, Stamina=0.1, Spirit=0.02, "
    .. "Mp5=0.05 )",
  -- the developer's Restoration druid scale for Forever phase 1
  [4] = '( Pawn: v1: "Resto Druid Forever P1": Healing=1, Spirit=1.4, SpellCritRating=12, SpellHasteRating=10, '
    .. "HasteRating=10, Mp5=0.9, Intellect=0.45, Stamina=0.2 )",
}

-- Caps per spec, in rating (Forever: 10 hit or expertise rating = 1%; defense in skill points), against a raid
-- boss, before talents and race (Core/Talents.lua lowers them), past which the stat counts nothing
-- (docs/research/stat-caps.md). Melee hit: 8% (special attacks). Spell hit: 17%. Expertise: 6.5% (dodge).
-- Bear: 140 defense over the base 300 makes a boss's crits impossible. Healers have none.
local MELEE = { hit = 80, expertise = 65 }
local CASTER = { hit = 170 }
Scales.CAPS = {
  [1] = CASTER,
  [2] = MELEE,
  [3] = { hit = 80, expertise = 65, defense = 140 },
  [5] = { hit = 80 },
  [6] = CASTER,
  [8] = { hit = 80, expertise = 65, defense = 140 },
  [9] = MELEE,
  [10] = CASTER,
  [11] = MELEE,
  [12] = CASTER,
  [13] = MELEE,
  [15] = CASTER,
  [16] = MELEE,
  [17] = { hit = 80, expertise = 65, defense = 140 },
}

-- Caps(scale) -> { stat = cap } for the scale's spec, or nil
function Scales.Caps(scale)
  return scale.caps or (scale.specId and Scales.CAPS[scale.specId])
end

-- Default(key) -> a fresh scale (a copy the player may edit), or nil when Kitted has none; key = a spec, or
-- "<spec>:<tree>" (DEFAULTS)
function Scales.Default(key)
  local text = Scales.DEFAULTS[key] or Scales.DEFAULTS[tonumber(key) or false]
  if not text then
    return nil
  end
  local scale = assert(ns.Pawn.Parse(text))
  scale.specId = tonumber(tostring(key):match("^%d+"))
  scale.source = "default"
  return scale
end

-- WoWSims' PseudoStat numbers Kitted scores
local PSEUDO = { [0] = "mainHandDps", [1] = "offHandDps", [2] = "rangedDps" }

-- FromData(row) -> a scale from a Kitted_Data.scales row (WoWSims' stat weights for a spec)
function Scales.FromData(row)
  local weights = ns.Stats.FromData(row.w)
  for index, value in pairs(row.pw or {}) do
    if PSEUDO[index] then
      weights[PSEUDO[index]] = value
    end
  end
  return { name = row.name, specId = row.spec, weights = weights, source = "wowsims" }
end

local PHYSICAL = { "attackPower", "feralAttackPower", "rangedAttackPower", "mainHandDps", "rangedDps" }

-- Weight(scale, stat) -> the stat's weight. Melee crit (melee and ranged attacks only) weighs as crit for a scale
-- that values attack power or weapon damage, and nothing for casters and healers, unless the scale weighs it itself.
-- A resistance's weight, a point, when the scale gives it none: a little, so +5 to all beats +5 to one. Armor's
-- likewise, less. The Guide says so.
Scales.RESISTANCE = 0.1
Scales.ARMOR = 0.02
local RESISTANCES = {
  arcaneResistance = true,
  fireResistance = true,
  frostResistance = true,
  natureResistance = true,
  shadowResistance = true,
}

function Scales.Weight(scale, stat)
  local w = scale.weights[stat]
  if w == nil and RESISTANCES[stat] then
    return Scales.RESISTANCE
  end
  if w == nil and (stat == "armor" or stat == "bonusArmor") then
    return scale.weights.armor or Scales.ARMOR -- an armor kit's armor is armor
  end
  if w or stat ~= "meleeCrit" then
    return w
  end
  for _, s in ipairs(PHYSICAL) do
    if (scale.weights[s] or 0) > 0 then
      return scale.weights.crit
    end
  end
  return nil
end

-- Score(scale, stats) -> the sum of each stat times its weight; stats are Kitted's names (Stats.FromData)
function Scales.Score(scale, stats)
  local total = 0
  for stat, value in pairs(stats) do
    local w = Scales.Weight(scale, stat)
    if w then
      total = total + w * value
    end
  end
  return total
end
