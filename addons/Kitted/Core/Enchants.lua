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

-- Allowed(e, who) -> whether the character may use it: out in this phase (who.phase), its class, and the
-- profession it needs (rings)
function Enchants.Allowed(e, who)
  if (e.p or 1) > (who.phase or 1) then
    return false
  end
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

-- Text(e, name) -> what the enchant gives, as "+9 Spirit, +3 Stamina"; five equal resistances as one. name(stat)
-- gives a stat's name.
local RESISTS = { "arcaneResistance", "fireResistance", "frostResistance", "natureResistance", "shadowResistance" }
function Enchants.Text(e, name)
  local stats = ns.Stats.FromData(e.st)
  local parts = {}
  local all = stats[RESISTS[1]]
  for _, r in ipairs(RESISTS) do
    all = all and stats[r] == all and all or nil
  end
  if all then
    for _, r in ipairs(RESISTS) do
      stats[r] = nil
    end
    parts[1] = ("+%d All resistances"):format(all)
  end
  local keys = {}
  for stat in pairs(stats) do
    keys[#keys + 1] = stat
  end
  table.sort(keys)
  for _, stat in ipairs(keys) do
    parts[#parts + 1] = ("+%g %s"):format(stats[stat], name(stat))
  end
  if e.wd then
    parts[#parts + 1] = ("+%d Weapon damage"):format(e.wd)
  end
  return table.concat(parts, ", ")
end

-- PctValue(scale, pct, who) -> a proc that raises a stat by a share of the character's own (e.pct: { stat, pct,
-- chance, icd, dur }, as Insight's +100% spirit): the share of who.base[stat] it gives, times how long it is up
-- (Core/Procs.lua), times the stat's weight. Without who.base, nil.
function Enchants.PctValue(scale, pct, who)
  local stat = ns.Stats.FROM_WOWSIMS[pct.stat]
  local base = stat and who and who.base and who.base[stat]
  if not base then
    return nil
  end
  local uptime = ns.Procs.Uptime({ on = "proc", chance = pct.chance, icd = pct.icd, dur = pct.dur }) or 0
  return uptime * base * pct.pct / 100 * (ns.Scales.Weight(scale, stat) or 0)
end

-- Value(scale, e, item, slot, who) -> the enchant's score on the item: its stats, weapon damage as damage per
-- second, and a proc that raises one of the character's stats by a share
local DPS_STAT = { [16] = "mainHandDps", [17] = "offHandDps", [18] = "rangedDps" }
function Enchants.Value(scale, e, item, slot, who)
  local score = ns.Scales.Score(scale, ns.Stats.FromData(e.st))
  if e.pct then
    score = score + (Enchants.PctValue(scale, e.pct, who) or 0)
  end
  local weight = e.wd and item.speed and DPS_STAT[slot] and scale.weights[DPS_STAT[slot]]
  if weight then
    score = score + e.wd / item.speed * weight
  end
  return score
end

-- List(scale, enchants, item, slot, who) -> { { id, score } } every enchant that fits the item and the character,
-- best first (ties by effect id)
function Enchants.List(scale, enchants, item, slot, who)
  local out = {}
  for id, e in pairs(enchants or {}) do
    if Enchants.Fits(e, item) and Enchants.Allowed(e, who) then
      out[#out + 1] = { id = id, score = Enchants.Value(scale, e, item, slot, who) }
    end
  end
  table.sort(out, function(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    return a.id < b.id
  end)
  return out
end

-- Best(scale, enchants, item, slot, who) -> the best enchant's effect id and its score, or nil when none adds anything
function Enchants.Best(scale, enchants, item, slot, who)
  local best = Enchants.List(scale, enchants, item, slot, who)[1]
  if best and best.score > 0 then
    return best.id, best.score
  end
  return nil
end
