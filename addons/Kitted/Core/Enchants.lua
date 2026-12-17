-- The best enchant for an item under a scale, from Kitted_Data's enchants (WoWSims' data): the one whose stats score
-- highest, among those that fit the item and that the character may use. Pure.
local _, ns = ...

local Enchants = {}
ns.Enchants = Enchants

-- the game's equip location -> WoWSims' ItemType, the type an enchant names
local TYPE = {
  INVTYPE_HEAD = 1,
  INVTYPE_NECK = 2,
  INVTYPE_SHOULDER = 3,
  INVTYPE_CLOAK = 4,
  INVTYPE_CHEST = 5,
  INVTYPE_ROBE = 5,
  INVTYPE_WRIST = 6,
  INVTYPE_HAND = 7,
  INVTYPE_WAIST = 8,
  INVTYPE_LEGS = 9,
  INVTYPE_FEET = 10,
  INVTYPE_FINGER = 11,
  INVTYPE_TRINKET = 12,
  INVTYPE_WEAPON = 13,
  INVTYPE_WEAPONMAINHAND = 13,
  INVTYPE_WEAPONOFFHAND = 13,
  INVTYPE_2HWEAPON = 13,
  INVTYPE_SHIELD = 13,
  INVTYPE_HOLDABLE = 13,
  INVTYPE_RANGED = 14,
  INVTYPE_RANGEDRIGHT = 14,
}
-- WoWSims' EnchantType: 1 two-hand, 2 shield, 4 staff, 5 off hand (held); 0 or none: any weapon of the type
local TWO_HAND, SHIELD, STAFF, OFF_HAND = 1, 2, 4, 5
local STAFF_WEAPON = 8 -- WoWSims' WeaponType

-- Fits(e, item) -> whether enchant row e goes on the item
function Enchants.Fits(e, item)
  local t = TYPE[item.equipLoc]
  if not t then
    return false
  end
  local typed = e.t == t
  for _, extra in ipairs(e.tt or {}) do
    typed = typed or extra == t
  end
  if not typed then
    return false
  end
  if t ~= 13 then
    return true
  end
  local loc, kind = item.equipLoc, e.et
  if kind == SHIELD then
    return loc == "INVTYPE_SHIELD"
  elseif kind == OFF_HAND then
    return loc == "INVTYPE_HOLDABLE"
  elseif kind == TWO_HAND then
    return loc == "INVTYPE_2HWEAPON"
  elseif kind == STAFF then
    return item.weaponType == STAFF_WEAPON
  end
  return loc ~= "INVTYPE_SHIELD" and loc ~= "INVTYPE_HOLDABLE"
end

-- Allowed(e, who) -> whether the character may use it: its class, and the profession it needs (rings)
function Enchants.Allowed(e, who)
  if e.cls then
    local ok = false
    for _, c in ipairs(e.cls) do
      ok = ok or ns.Usable.CLASS[c] == who.class
    end
    if not ok then
      return false
    end
  end
  return not e.prof or (who.professions or {})[e.prof] == true
end

-- Value(scale, e, item, slot) -> the enchant's score on the item: its stats, and weapon damage as damage per second
local DPS_STAT = { [16] = "mainHandDps", [17] = "offHandDps", [18] = "rangedDps" }
function Enchants.Value(scale, e, item, slot)
  local score = ns.Scales.Score(scale, ns.Stats.FromData(e.st))
  local weight = e.wd and item.speed and DPS_STAT[slot] and scale.weights[DPS_STAT[slot]]
  if weight then
    score = score + e.wd / item.speed * weight
  end
  return score
end

-- Best(scale, enchants, item, slot, who) -> the best enchant's effect id and its score, or nil when none adds anything
function Enchants.Best(scale, enchants, item, slot, who)
  local best, bestScore
  for id, e in pairs(enchants or {}) do
    if Enchants.Fits(e, item) and Enchants.Allowed(e, who) then
      local score = Enchants.Value(scale, e, item, slot)
      if score > 0 and (not bestScore or score > bestScore or (score == bestScore and id < best)) then
        best, bestScore = id, score
      end
    end
  end
  return best, bestScore
end
