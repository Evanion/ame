-- Who can use an item: level, class limits, armour and the weapon types a class can learn. Pure; the game layer
-- says which weapon skills the character has trained.
local _, ns = ...

local Usable = {}
ns.Usable = Usable

-- WoWSims' Class numbers -> the game's class tokens
Usable.CLASS = {
  [1] = "WARRIOR",
  [2] = "PALADIN",
  [3] = "HUNTER",
  [4] = "ROGUE",
  [5] = "PRIEST",
  [7] = "SHAMAN",
  [8] = "MAGE",
  [9] = "WARLOCK",
  [11] = "DRUID",
}

-- the heaviest armour a class wears: { before level 40, from level 40 }
local ARMOR = {
  WARRIOR = { 3, 4 },
  PALADIN = { 3, 4 },
  HUNTER = { 2, 3 },
  SHAMAN = { 2, 3 },
  ROGUE = { 2, 2 },
  DRUID = { 2, 2 },
  PRIEST = { 1, 1 },
  MAGE = { 1, 1 },
  WARLOCK = { 1, 1 },
}

-- WoWSims' WeaponType -> what the class can learn: 1 one-handed, 2 two-handed, 3 both
local AXE, DAGGER, FIST, MACE, OFFHAND, POLEARM, SHIELD, STAFF, SWORD = 1, 2, 3, 4, 5, 6, 7, 8, 9
local WEAPONS = {
  WARRIOR = { [AXE] = 3, [DAGGER] = 1, [FIST] = 1, [MACE] = 3, [POLEARM] = 2, [STAFF] = 2, [SWORD] = 3, [SHIELD] = 1 },
  PALADIN = { [AXE] = 3, [MACE] = 3, [POLEARM] = 2, [SWORD] = 3, [SHIELD] = 1 },
  HUNTER = { [AXE] = 3, [DAGGER] = 1, [FIST] = 1, [POLEARM] = 2, [STAFF] = 2, [SWORD] = 3 },
  ROGUE = { [DAGGER] = 1, [FIST] = 1, [MACE] = 1, [SWORD] = 1 },
  PRIEST = { [DAGGER] = 1, [MACE] = 1, [STAFF] = 2 },
  SHAMAN = { [AXE] = 3, [DAGGER] = 1, [FIST] = 1, [MACE] = 3, [STAFF] = 2, [SHIELD] = 1 },
  MAGE = { [DAGGER] = 1, [SWORD] = 1, [STAFF] = 2 },
  WARLOCK = { [DAGGER] = 1, [SWORD] = 1, [STAFF] = 2 },
  DRUID = { [DAGGER] = 1, [FIST] = 1, [MACE] = 3, [STAFF] = 2 },
}
for _, types in pairs(WEAPONS) do
  types[OFFHAND] = 1 -- every class can hold an off-hand item
end

-- WoWSims' RangedWeaponType -> classes: bow, crossbow, gun, thrown, wand, idol, libram, totem
local RANGED = {
  [1] = { WARRIOR = true, HUNTER = true, ROGUE = true },
  [2] = { WARRIOR = true, HUNTER = true, ROGUE = true },
  [3] = { WARRIOR = true, HUNTER = true, ROGUE = true },
  [4] = { WARRIOR = true, HUNTER = true, ROGUE = true },
  [5] = { PRIEST = true, MAGE = true, WARLOCK = true },
  [6] = { DRUID = true },
  [7] = { PALADIN = true },
  [8] = { SHAMAN = true },
}

-- the levels a class learns to wield a second weapon
Usable.DUAL_WIELD = { WARRIOR = 20, HUNTER = 20, ROGUE = 10 }

function Usable.CanDualWield(class, level)
  local from = Usable.DUAL_WIELD[class]
  return from ~= nil and level >= from
end

-- the game's item subclasses -> WoWSims' weapon and ranged types
local GAME_WEAPON = {
  [0] = AXE,
  [1] = AXE,
  [4] = MACE,
  [5] = MACE,
  [6] = POLEARM,
  [7] = SWORD,
  [8] = SWORD,
  [10] = STAFF,
  [13] = FIST,
  [15] = DAGGER,
}
local GAME_RANGED = { [2] = 1, [18] = 2, [3] = 3, [16] = 4, [19] = 5 }
local GAME_RELIC = { [8] = 6, [7] = 7, [9] = 8 }

-- FromGame(equipLoc, classID, subclassID) -> an item for Check from what the game says of its type, for when LOLA Data
-- does not have it (its level and class limits are not known here)
function Usable.FromGame(equipLoc, classID, subclassID)
  local item = { reqLevel = 0, equipLoc = equipLoc }
  if classID == 2 then
    item.weaponType, item.rangedType = GAME_WEAPON[subclassID], GAME_RANGED[subclassID]
  elseif classID == 4 then
    if subclassID == 6 then
      item.weaponType = SHIELD
    elseif subclassID >= 1 and subclassID <= 4 then
      item.armorType = subclassID
    end
    item.rangedType = GAME_RELIC[subclassID]
  end
  return item
end

-- Check(item, who) -> ok, learn
-- who = { class = "DRUID", level = 60, knows = function(weaponType, twoHanded) -> bool }
-- ok: the character can use it, now or after training a weapon skill; learn: the weapon type to train first
function Usable.Check(item, who)
  if item.reqLevel > who.level then
    return false
  end
  if item.faction and who.faction and item.faction ~= who.faction then
    return false -- the other faction's
  end
  if item.classes then
    local allowed = false
    for _, c in ipairs(item.classes) do
      if Usable.CLASS[c] == who.class then
        allowed = true
      end
    end
    if not allowed then
      return false
    end
  end
  if item.armorType and item.armorType > 0 and item.equipLoc ~= "INVTYPE_CLOAK" then
    local heaviest = ARMOR[who.class][who.level >= 40 and 2 or 1]
    if item.armorType > heaviest then
      return false
    end
  end
  if item.rangedType and item.rangedType > 0 then
    local classes = RANGED[item.rangedType]
    return classes ~= nil and classes[who.class] == true
  end
  if item.weaponType and item.weaponType > 0 then
    local twoHanded = item.equipLoc == "INVTYPE_2HWEAPON"
    local can = WEAPONS[who.class][item.weaponType]
    if not can or (twoHanded and can == 1) or (not twoHanded and can == 2) then
      return false
    end
    if
      who.knows
      and item.weaponType ~= OFFHAND
      and item.weaponType ~= SHIELD
      and not who.knows(item.weaponType, twoHanded)
    then
      return true, item.weaponType
    end
  end
  return true
end
