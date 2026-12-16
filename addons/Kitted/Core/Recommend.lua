-- Kitted's three loadouts, built from a scale and the item data:
--   raid: the best of everything in the current phase
--   preRaid: no raid drops
--   lowEffort: quests, dungeon drops, vendors (Booty Bay badges among them) and crafting
-- Only items the character can use (Core/Usable.lua). A crafted item that binds on pickup counts only when the
-- character has its profession. PvP items only when asked. Set bonuses are not weighed here. Pure.
local _, ns = ...

local Recommend = {}
ns.Recommend = Recommend

Recommend.STAGES = { "raid", "preRaid", "lowEffort" }

local DUNGEON, RAID = 1, 2 -- WoWSims' drop difficulty

-- Source(src, stage, opts, item) -> whether this one source puts the item in the stage
local function source(src, stage, opts, item)
  local kind = src[1]
  if kind == "q" or kind == "v" then
    return true
  elseif kind == "d" then
    if src[4] == RAID then
      return stage == "raid"
    elseif src[4] == DUNGEON then
      return true
    end
    return stage ~= "lowEffort" -- world drops: luck, not effort
  elseif kind == "c" then
    local bop = opts.isBoP and opts.isBoP(item.id)
    return not bop or (opts.professions or {})[src[2]] == true
  elseif kind == "r" then
    return stage ~= "lowEffort"
  end
  return false -- "p": PvP, handled by the caller
end

-- Allowed(item, stage, opts) -> whether the item belongs to the stage
function Recommend.Allowed(item, stage, opts)
  if item.phase > (opts.phase or 1) or (item.raid and stage ~= "raid") then
    return false
  end
  if #item.sources == 0 then
    return stage == "raid" -- no known source: nearly always raid loot (the last bosses, tier tokens)
  end
  for _, src in ipairs(item.sources) do
    if src[1] == "p" and not opts.pvp then
      return false -- a PvP reward, whatever else sells it
    elseif src[1] == "r" and stage == "lowEffort" then
      return false -- a reputation reward: its vendor sells it only after the grind
    end
  end
  for _, src in ipairs(item.sources) do
    if source(src, stage, opts, item) or (src[1] == "p" and opts.pvp) then
      return true
    end
  end
  return false
end

local SINGLE = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 15, 18 }
local PAIRS = { INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 } }
local MAIN = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }
local OFF = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }

local function top(list, n)
  table.sort(list, function(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    return a.item.id < b.item.id
  end)
  local out = {}
  for _, entry in ipairs(list) do
    if #out == n then
      break
    end
    local dup = false
    for _, kept in ipairs(out) do
      dup = dup or kept.item.id == entry.item.id
    end
    if not dup then
      out[#out + 1] = entry
    end
  end
  return out
end

-- Build(scale, items, stage, opts) -> gear, score, learn
-- items: a list from Items.FromData; opts: { class, level, phase, professions = { [WoWSims profession] = true },
-- isBoP = function(id), knows = function(weaponType, twoHanded), pvp }.
-- gear: { [slot] = item }; learn: { [slot] = weapon type to train } for weapons the character has not trained yet.
function Recommend.Build(scale, items, stage, opts)
  local who = { class = opts.class, level = opts.level, knows = opts.knows }
  local bySlot, pairsOf, mains, offs, twos, learnOf = {}, {}, {}, {}, {}, {}
  local dual = ns.Usable.CanDualWield(opts.class, opts.level)
  for _, item in ipairs(items) do
    local ok, learn = ns.Usable.Check(item, who)
    if ok and Recommend.Allowed(item, stage, opts) then
      learnOf[item] = learn
      local loc = item.equipLoc
      local slots = ns.Gear.SLOTS[loc]
      if PAIRS[loc] then
        pairsOf[loc] = pairsOf[loc] or {}
        table.insert(pairsOf[loc], { item = item, score = ns.Gear.ItemScore(scale, item, PAIRS[loc][1]) })
      elseif loc == "INVTYPE_2HWEAPON" then
        twos[#twos + 1] = { item = item, score = ns.Gear.ItemScore(scale, item, 16) }
      elseif MAIN[loc] or OFF[loc] then
        if MAIN[loc] then
          mains[#mains + 1] = { item = item, score = ns.Gear.ItemScore(scale, item, 16) }
        end
        if OFF[loc] or (loc == "INVTYPE_WEAPON" and dual) then
          offs[#offs + 1] = { item = item, score = ns.Gear.ItemScore(scale, item, 17) }
        end
      elseif slots then
        local slot = slots[1]
        local entry = { item = item, score = ns.Gear.ItemScore(scale, item, slot) }
        bySlot[slot] = bySlot[slot] or {}
        table.insert(bySlot[slot], entry)
      end
    end
  end

  local gear, total = {}, 0
  local function put(slot, entry)
    gear[slot] = entry.item
    total = total + entry.score
  end
  for _, slot in ipairs(SINGLE) do
    local best = top(bySlot[slot] or {}, 1)[1]
    if best then
      put(slot, best)
    end
  end
  for loc, slots in pairs(PAIRS) do
    for i, entry in ipairs(top(pairsOf[loc] or {}, 2)) do
      put(slots[i], entry)
    end
  end

  -- both hands: the best two-hander against the best main hand + off hand pair (two different items)
  local two = top(twos, 1)[1]
  local main = top(mains, 1)[1]
  local off
  for _, entry in ipairs(top(offs, 2)) do
    if not off and (not main or entry.item.id ~= main.item.id) then
      off = entry
    end
  end
  local pairScore = (main and main.score or 0) + (off and off.score or 0)
  if two and (two.score >= pairScore or not main) then
    put(16, two)
  else
    if main then
      put(16, main)
    end
    if off then
      put(17, off)
    end
  end

  local learn = {}
  for slot, item in pairs(gear) do
    learn[slot] = learnOf[item]
  end
  return gear, total, learn
end
