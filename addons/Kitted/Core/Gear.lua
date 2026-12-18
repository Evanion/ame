-- Gear: a set of equipped items by the game's inventory slot, its score under a scale (set bonuses included), and
-- what an item would change if it went in. Pure: items come from Core/Items.lua, set bonuses from the caller.
--
-- Slots: 1 head, 2 neck, 3 shoulder, 5 chest, 6 waist, 7 legs, 8 feet, 9 wrist, 10 hands, 11-12 fingers,
-- 13-14 trinkets, 15 back, 16 main hand, 17 off hand, 18 ranged or relic (4 shirt and 19 tabard are not scored).
local _, ns = ...

local Gear = {}
ns.Gear = Gear

-- equip location -> the slots it can go in
Gear.SLOTS = {
  INVTYPE_HEAD = { 1 },
  INVTYPE_NECK = { 2 },
  INVTYPE_SHOULDER = { 3 },
  INVTYPE_CHEST = { 5 },
  INVTYPE_ROBE = { 5 },
  INVTYPE_WAIST = { 6 },
  INVTYPE_LEGS = { 7 },
  INVTYPE_FEET = { 8 },
  INVTYPE_WRIST = { 9 },
  INVTYPE_HAND = { 10 },
  INVTYPE_FINGER = { 11, 12 },
  INVTYPE_TRINKET = { 13, 14 },
  INVTYPE_CLOAK = { 15 },
  INVTYPE_WEAPON = { 16, 17 },
  INVTYPE_WEAPONMAINHAND = { 16 },
  INVTYPE_2HWEAPON = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 },
  INVTYPE_SHIELD = { 17 },
  INVTYPE_HOLDABLE = { 17 },
  INVTYPE_RANGED = { 18 },
  INVTYPE_RANGEDRIGHT = { 18 },
  INVTYPE_THROWN = { 18 },
  INVTYPE_RELIC = { 18 },
}

local DPS_STAT = { [16] = "mainHandDps", [17] = "offHandDps", [18] = "rangedDps" }

-- ItemScore(scale, item, slot) -> its stats under the scale (those against a creature type as often as the phase's
-- bosses are it), its weapon damage under the slot's weight, and the estimated value of its effects (Core/Procs.lua);
-- the effects part is also returned on its own
function Gear.ItemScore(scale, item, slot)
  local score = ns.Scales.Score(scale, item.stats)
  if item.against and ns.Raids then -- stats against a creature type, as often as the phase's bosses are it
    item.againstStats = item.againstStats or ns.Raids.Against(item.against, ns.Raids.Current())
    score = score + ns.Scales.Score(scale, item.againstStats)
  end
  local dpsWeight = item.dps and DPS_STAT[slot] and scale.weights[DPS_STAT[slot]]
  if dpsWeight then
    score = score + item.dps * dpsWeight
  end
  local effects = 0
  for _, effect in ipairs(item.effects or {}) do
    effects = effects + (ns.Procs.Value(scale, effect) or 0)
  end
  return score + effects, effects
end

-- SetPieces(gear) -> { [setId] = pieces worn }
function Gear.SetPieces(gear)
  local counts = {}
  for _, item in pairs(gear) do
    if item.setId then
      counts[item.setId] = (counts[item.setId] or 0) + 1
    end
  end
  return counts
end

-- SetValue(scale, gear, bonuses) -> the score of every set bonus the gear has on.
-- bonuses = { [setId] = { [pieces needed] = stats } }, as read from the set items' tooltips.
function Gear.SetValue(scale, gear, bonuses)
  local total = 0
  for setId, pieces in pairs(Gear.SetPieces(gear)) do
    for needed, stats in pairs(bonuses and bonuses[setId] or {}) do
      if pieces >= needed then
        total = total + ns.Scales.Score(scale, stats)
      end
    end
  end
  return total
end

-- Totals(caps, gear, bonuses) -> { stat = total } of the stats named (caps' keys) over the gear and its set bonuses
function Gear.Totals(caps, gear, bonuses)
  local totals = {}
  for stat in pairs(caps) do
    totals[stat] = 0
  end
  local function add(stats)
    for stat in pairs(caps) do
      totals[stat] = totals[stat] + (stats[stat] or 0)
    end
  end
  for _, item in pairs(gear) do
    add(item.stats or {})
  end
  for setId, pieces in pairs(Gear.SetPieces(gear)) do
    for needed, stats in pairs(bonuses and bonuses[setId] or {}) do
      if pieces >= needed then
        add(stats)
      end
    end
  end
  return totals
end

-- Over(scale, gear, bonuses) -> { stat = amount past the cap } for the scale's capped stats (Scales.Caps)
function Gear.Over(scale, gear, bonuses)
  local caps = ns.Scales.Caps(scale)
  if not caps then
    return {}
  end
  local totals = Gear.Totals(caps, gear, bonuses)
  local over = {}
  for stat, cap in pairs(caps) do
    if totals[stat] > cap then
      over[stat] = totals[stat] - cap
    end
  end
  return over
end

-- Score(scale, gear, bonuses) -> every item's score plus the set bonuses on, less what is past a cap
function Gear.Score(scale, gear, bonuses)
  local total = 0
  for slot, item in pairs(gear) do
    total = total + Gear.ItemScore(scale, item, slot)
  end
  local soft = ns.Scales.Soft(scale, gear)
  for stat, amount in pairs(Gear.Over(scale, gear, bonuses)) do
    local w = scale.weights[stat] or 0
    local s = soft[stat]
    local kept = s and math.min(amount, s.width) * s.share or 0 -- past the cap, still worth a share (Scales.SOFT)
    total = total - (amount - kept) * w
  end
  return total + Gear.SetValue(scale, gear, bonuses)
end

local function with(gear, changes)
  local copy = {}
  for slot, item in pairs(gear) do
    copy[slot] = item
  end
  for slot, item in pairs(changes) do
    copy[slot] = item or nil
  end
  return copy
end

local function wornElsewhere(gear, item, slot)
  for other, worn in pairs(gear) do
    if other ~= slot and worn.id == item.id then
      return true
    end
  end
  return false
end

-- The ways the item can go in: { slot, changes = { [slot] = item or false } }
local function options(gear, item, canDualWield)
  local out = {}
  local main = gear[16]
  for _, slot in ipairs(Gear.SLOTS[item.equipLoc] or {}) do
    local changes = { [slot] = item }
    local ok = true
    if item.equipLoc == "INVTYPE_2HWEAPON" then
      changes[17] = false -- a two-hander empties the off hand
    elseif slot == 17 then
      if item.equipLoc == "INVTYPE_WEAPON" and not canDualWield then
        ok = false
      elseif main and main.equipLoc == "INVTYPE_2HWEAPON" then
        changes[16] = false -- an off-hand item takes the two-hander off: a main hand goes with it (Compare)
      end
    end
    if item.unique and wornElsewhere(gear, item, slot) then
      ok = false -- a unique item already in the other ring or trinket slot
    end
    if ok then
      out[#out + 1] = { slot = slot, changes = changes }
    end
  end
  return out
end

local MAIN_HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }

-- Compare(scale, gear, item, bonuses, canDualWield, mains?) -> best, or nil when the item cannot go in.
-- best = { slot, delta, before, after, replaced = { [slot] = item }, with?, needsMain? }: the slot where it scores
-- best, against the weaker ring or trinket, a two-hander against main hand and off hand together. An off hand
-- against a two-hander goes with the best one-hand main hand of mains (what the player owns): best.with; with none
-- to pair it with, best.needsMain and no change.
function Gear.Compare(scale, gear, item, bonuses, canDualWield, mains)
  local before = Gear.Score(scale, gear, bonuses)
  local best, lonely
  for _, option in ipairs(options(gear, item, canDualWield)) do
    local tries = { { changes = option.changes } }
    if option.changes[16] == false then
      tries = {}
      for _, main in ipairs(mains or {}) do
        if MAIN_HAND[main.equipLoc] and main.id ~= item.id then
          local changes = with(option.changes, { [16] = main })
          tries[#tries + 1] = { changes = changes, with = main }
        end
      end
      if #tries == 0 then
        lonely = lonely or { slot = option.slot, replaced = { [16] = gear[16] } }
      end
    end
    for _, try in ipairs(tries) do
      local after = Gear.Score(scale, with(gear, try.changes), bonuses)
      if not best or after - before > best.delta then
        local replaced = {}
        for slot in pairs(try.changes) do
          replaced[slot] = gear[slot]
        end
        best = {
          slot = option.slot,
          delta = after - before,
          before = before,
          after = after,
          replaced = replaced,
          with = try.with,
        }
      end
    end
  end
  if not best and lonely then
    return {
      slot = lonely.slot,
      delta = 0,
      before = before,
      after = before,
      replaced = lonely.replaced,
      needsMain = true,
    }
  end
  return best
end

-- Bonuses(data) -> { [setId] = { [pieces] = stats } } from Kitted_Data.setBonuses (WoWSims' set bonus spells, the
-- stat part of each: a bonus that changes a spell or procs counts nothing; one against a creature type counts as
-- often as the phase's bosses are it), in Kitted's stat names; read once
local bonusCache
function Gear.Bonuses(data)
  if not bonusCache then
    bonusCache = {}
    for setId, rows in pairs(data and data.setBonuses or {}) do
      for pieces, row in pairs(rows) do
        if row.st then
          local stats = ns.Stats.FromData(row.st)
          if row.mob and ns.Raids then
            for stat, v in pairs(ns.Raids.Against(row.mob, ns.Raids.Share(data.raids, ns.Raids.PHASE))) do
              stats[stat] = (stats[stat] or 0) + v
            end
          end
          bonusCache[setId] = bonusCache[setId] or {}
          bonusCache[setId][pieces] = stats
        end
      end
    end
  end
  return bonusCache
end
