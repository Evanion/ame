-- An item as Kitted compares it: where it goes, its stats under Kitted's names, its weapon damage per second, its
-- set and effects. Built from Kitted_Data here; from the game's item info later. Pure.
local _, ns = ...

local Items = {}
ns.Items = Items

-- WoWSims' ItemType, HandType and RangedWeaponType numbers -> the game's equip location
local BY_TYPE = {
  [1] = "INVTYPE_HEAD",
  [2] = "INVTYPE_NECK",
  [3] = "INVTYPE_SHOULDER",
  [4] = "INVTYPE_CLOAK",
  [5] = "INVTYPE_CHEST",
  [6] = "INVTYPE_WRIST",
  [7] = "INVTYPE_HAND",
  [8] = "INVTYPE_WAIST",
  [9] = "INVTYPE_LEGS",
  [10] = "INVTYPE_FEET",
  [11] = "INVTYPE_FINGER",
  [12] = "INVTYPE_TRINKET",
}
local BY_HAND = {
  [1] = "INVTYPE_WEAPONMAINHAND",
  [2] = "INVTYPE_WEAPON",
  [3] = "INVTYPE_WEAPONOFFHAND",
  [4] = "INVTYPE_2HWEAPON",
}
local SHIELD, HELD_IN_OFF_HAND = 7, 5 -- WoWSims' WeaponType
local RELICS = { [6] = true, [7] = true, [8] = true, [9] = true } -- idol, libram, totem, sigil

local function equipLoc(row)
  if row.t == 13 then
    if row.w == SHIELD then
      return "INVTYPE_SHIELD"
    elseif row.w == HELD_IN_OFF_HAND then
      return "INVTYPE_HOLDABLE"
    end
    return BY_HAND[row.h] or "INVTYPE_WEAPON"
  elseif row.t == 14 then
    return RELICS[row.g] and "INVTYPE_RELIC" or "INVTYPE_RANGED"
  end
  return BY_TYPE[row.t]
end

-- FromData(id, row) -> item, or nil for a row with no slot
function Items.FromData(id, row)
  local loc = equipLoc(row)
  if not loc then
    return nil
  end
  local item = {
    id = id,
    equipLoc = loc,
    quality = row.q,
    level = row.l,
    stats = ns.Stats.FromData(row.st),
    against = row.mob, -- { [creature type] = stats } that count only against that type (Core/Raids.lua)
    setId = row.set,
    unique = row.u or false,
    effects = row.fx,
    reqLevel = row.r or 0,
    phase = row.p or 1,
    armorType = row.a, -- WoWSims' ArmorType: 1 cloth, 2 leather, 3 mail, 4 plate
    weaponType = row.w, -- WoWSims' WeaponType (1 axe ... 9 sword)
    rangedType = row.g, -- WoWSims' RangedWeaponType (1 bow ... 9 sigil)
    classes = row.cls, -- WoWSims' Class numbers that may use it, or nil for all
    sources = row.src or {},
    faction = row.fac, -- 1 Alliance or 2 Horde only, or nil for both
    limit = row.lc, -- { category, how many may be worn } (Unique-Equipped), or nil
    raid = row.raid, -- a reward that needs a raid, whatever its source says (scripts/data-overrides.json)
    gone = row.gone, -- not to be had in Forever (no recipe makes it): scored when owned, never recommended
  }
  if row.dmg and row.spd then
    item.speed = row.spd
    item.dps = (row.dmg[1] + row.dmg[2]) / 2 / row.spd
  end
  return item
end
