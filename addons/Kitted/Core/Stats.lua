-- The stats Kitted scores, by name, and how the other sources spell them: WoWSims' Stat enum (Kitted_Data keeps
-- item stats under those numbers) and Pawn scale strings. Pure: no game API.
local _, ns = ...

local Stats = {}
ns.Stats = Stats

-- WoWSims' Stat enum (proto/common.proto), index -> Kitted's name
Stats.FROM_WOWSIMS = {
  [0] = "strength",
  [1] = "agility",
  [2] = "stamina",
  [3] = "intellect",
  [4] = "healing",
  [5] = "spellDamage",
  [6] = "arcaneDamage",
  [7] = "fireDamage",
  [8] = "frostDamage",
  [9] = "holyDamage",
  [10] = "natureDamage",
  [11] = "shadowDamage",
  [12] = "spellPenetration",
  [13] = "spirit",
  [14] = "attackPower",
  [15] = "rangedAttackPower",
  [16] = "feralAttackPower",
  [17] = "hit",
  [18] = "crit",
  [19] = "haste",
  [20] = "armorPenetration",
  [21] = "expertise",
  [22] = "defense",
  [23] = "block",
  [24] = "blockValue",
  [25] = "dodge",
  [26] = "parry",
  [27] = "armor",
  [28] = "bonusArmor",
  [29] = "health",
  [30] = "mana",
  [31] = "mp5",
  [32] = "arcaneResistance",
  [33] = "fireResistance",
  [34] = "frostResistance",
  [35] = "natureResistance",
  [36] = "shadowResistance",
  [39] = "hp5",
  -- not WoWSims': Kitted's number for crit with melee and ranged attacks only (old items such as Blackhand's
  -- Breadth say so; Forever's own items give crit for everything), set in scripts/data-overrides.json
  [118] = "meleeCrit",
}

-- every name Kitted knows, for checks
Stats.KNOWN = {}
for _, name in pairs(Stats.FROM_WOWSIMS) do
  Stats.KNOWN[name] = true
end
for _, name in ipairs({ "mainHandDps", "offHandDps", "rangedDps", "weaponSpeed" }) do
  Stats.KNOWN[name] = true
end

-- Pawn's stat names (its scale string format), lower-cased -> Kitted's name. The game has one rating each for
-- hit, crit and haste on this client, so Pawn's melee and spell variants fold into one stat.
Stats.FROM_PAWN = {
  strength = "strength",
  agility = "agility",
  stamina = "stamina",
  intellect = "intellect",
  spirit = "spirit",
  healing = "healing",
  spelldamage = "spellDamage",
  arcanespelldamage = "arcaneDamage",
  firespelldamage = "fireDamage",
  frostspelldamage = "frostDamage",
  holyspelldamage = "holyDamage",
  naturespelldamage = "natureDamage",
  shadowspelldamage = "shadowDamage",
  spellpenetration = "spellPenetration",
  ap = "attackPower",
  rap = "rangedAttackPower",
  feralap = "feralAttackPower",
  hitrating = "hit",
  spellhitrating = "hit",
  critrating = "crit",
  spellcritrating = "crit",
  hasterating = "haste",
  spellhasterating = "haste",
  armorpenetration = "armorPenetration",
  expertiserating = "expertise",
  defenserating = "defense",
  blockrating = "block",
  blockvalue = "blockValue",
  dodgerating = "dodge",
  parryrating = "parry",
  armor = "armor",
  bonusarmor = "bonusArmor",
  mp5 = "mp5",
  hp5 = "hp5",
  arcaneresist = "arcaneResistance",
  fireresist = "fireResistance",
  frostresist = "frostResistance",
  natureresist = "natureResistance",
  shadowresist = "shadowResistance",
  meleedps = "mainHandDps",
  dps = "mainHandDps",
  offhanddps = "offHandDps",
  rangeddps = "rangedDps",
  speed = "weaponSpeed",
}

-- Kitted's name -> the Pawn name it exports as (the first, plainest spelling)
Stats.TO_PAWN = {
  strength = "Strength",
  agility = "Agility",
  stamina = "Stamina",
  intellect = "Intellect",
  spirit = "Spirit",
  healing = "Healing",
  spellDamage = "SpellDamage",
  arcaneDamage = "ArcaneSpellDamage",
  fireDamage = "FireSpellDamage",
  frostDamage = "FrostSpellDamage",
  holyDamage = "HolySpellDamage",
  natureDamage = "NatureSpellDamage",
  shadowDamage = "ShadowSpellDamage",
  spellPenetration = "SpellPenetration",
  attackPower = "Ap",
  rangedAttackPower = "Rap",
  feralAttackPower = "FeralAp",
  hit = "HitRating",
  crit = "CritRating",
  haste = "HasteRating",
  armorPenetration = "ArmorPenetration",
  expertise = "ExpertiseRating",
  defense = "DefenseRating",
  block = "BlockRating",
  blockValue = "BlockValue",
  dodge = "DodgeRating",
  parry = "ParryRating",
  armor = "Armor",
  bonusArmor = "BonusArmor",
  mp5 = "Mp5",
  hp5 = "Hp5",
  arcaneResistance = "ArcaneResist",
  fireResistance = "FireResist",
  frostResistance = "FrostResist",
  natureResistance = "NatureResist",
  shadowResistance = "ShadowResist",
  mainHandDps = "MeleeDps",
  offHandDps = "OffHandDps",
  rangedDps = "RangedDps",
  weaponSpeed = "Speed",
}

-- The game's GetItemStats keys -> Kitted's names, for items Kitted_Data does not have (or random suffixes)
Stats.FROM_GAME = {
  ITEM_MOD_STRENGTH_SHORT = "strength",
  ITEM_MOD_AGILITY_SHORT = "agility",
  ITEM_MOD_STAMINA_SHORT = "stamina",
  ITEM_MOD_INTELLECT_SHORT = "intellect",
  ITEM_MOD_SPIRIT_SHORT = "spirit",
  ITEM_MOD_SPELL_HEALING_DONE_SHORT = "healing",
  ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "spellDamage",
  ITEM_MOD_SPELL_PENETRATION_SHORT = "spellPenetration",
  ITEM_MOD_ATTACK_POWER_SHORT = "attackPower",
  ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rangedAttackPower",
  ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "feralAttackPower",
  ITEM_MOD_HIT_RATING_SHORT = "hit",
  ITEM_MOD_HIT_SPELL_RATING_SHORT = "hit",
  ITEM_MOD_CRIT_RATING_SHORT = "crit",
  ITEM_MOD_CRIT_SPELL_RATING_SHORT = "crit",
  ITEM_MOD_HASTE_RATING_SHORT = "haste",
  ITEM_MOD_EXPERTISE_RATING_SHORT = "expertise",
  ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = "armorPenetration",
  ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defense",
  ITEM_MOD_DODGE_RATING_SHORT = "dodge",
  ITEM_MOD_PARRY_RATING_SHORT = "parry",
  ITEM_MOD_BLOCK_RATING_SHORT = "block",
  ITEM_MOD_BLOCK_VALUE_SHORT = "blockValue",
  ITEM_MOD_MANA_REGENERATION_SHORT = "mp5",
  ITEM_MOD_HEALTH_REGEN_SHORT = "hp5",
  RESISTANCE0_NAME = "armor",
  RESISTANCE2_NAME = "fireResistance",
  RESISTANCE3_NAME = "natureResistance",
  RESISTANCE4_NAME = "frostResistance",
  RESISTANCE5_NAME = "shadowResistance",
  RESISTANCE6_NAME = "arcaneResistance",
}

-- FromGame(stats) -> GetItemStats' table under Kitted's names; unknown keys are left out
-- Rating per 1% at level 60 (docs/research/stat-caps.md). Kitted's data counts these stats in rating; Forever's
-- tooltips and Pawn count them in percent, so a Pawn weight is per 1% and Kitted's own is per rating point.
Stats.PER_PCT = { hit = 10, crit = 14, meleeCrit = 14, haste = 10, expertise = 10 }

-- PawnWeight(stat, w) -> the weight per 1% (as Pawn and the Scales tab show it) for Kitted's weight per rating point
function Stats.PawnWeight(stat, w)
  return w * (Stats.PER_PCT[stat] or 1)
end

-- RatingWeight(stat, w) -> Kitted's weight per rating point for a weight per 1%
function Stats.RatingWeight(stat, w)
  return w / (Stats.PER_PCT[stat] or 1)
end

function Stats.FromGame(stats)
  local out = {}
  for key, value in pairs(stats or {}) do
    local name = Stats.FROM_GAME[key]
    if name then
      out[name] = (out[name] or 0) + value
    end
  end
  return out
end

-- An item's stats from Kitted_Data (WoWSims numbers) as Kitted's names. Unknown numbers are left out.
function Stats.FromData(st)
  local out = {}
  for index, value in pairs(st or {}) do
    local name = Stats.FROM_WOWSIMS[index]
    if name then
      out[name] = (out[name] or 0) + value
    end
  end
  return out
end
