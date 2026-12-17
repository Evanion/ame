-- Kitted's three loadouts, built from a scale and the item data:
--   raid: the best of everything in the current phase
--   preRaid: no raid drops
--   lowEffort: quests, dungeon drops, vendors (Booty Bay badges among them) and crafting
-- Only items the character can use (Core/Usable.lua). A crafted item that binds on pickup counts only when the
-- character has its profession. PvP items only when asked. A set's pieces go in when their bonuses make up for
-- what they replace (opts.bonuses, Gear.Bonuses). Pure.
local _, ns = ...

local Recommend = {}
ns.Recommend = Recommend

Recommend.STAGES = { "raid", "preRaid", "lowEffort" }

local DUNGEON, RAID = 1, 2 -- WoWSims' drop difficulty

-- Source(src, stage, opts, item) -> whether this one source puts the item in the stage
local function source(src, stage, opts, item)
  local kind = src[1]
  local side = (kind == "q" or kind == "v" or kind == "r") and src[4] ~= 0 and src[4] or nil
  if side and opts.faction and side ~= opts.faction then
    return false -- the other faction's quest or vendor
  end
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
  if item.gone or item.phase > (opts.phase or 1) or (item.raid and stage ~= "raid") then
    return false
  end
  if opts.exists and not opts.exists(item.id) then
    return false -- in WoWSims' data, not in this game client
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

-- Candidates(scale, items, stage, opts) -> what the stage allows, scored and grouped by where it goes:
-- { slots = { [slot] = { entry } }, pairs = { [equipLoc] = { entry } }, mains, offs, twos, learn = { [item] = type } }
-- entry = { item, score }. opts: { class, level, phase, professions = { [WoWSims profession] = true },
-- isBoP = function(id), knows = function(weaponType, twoHanded), pvp, bonuses = Gear.Bonuses' answer }.
function Recommend.Candidates(scale, items, stage, opts)
  local who = { class = opts.class, faction = opts.faction, level = opts.level, knows = opts.knows }
  local c = { slots = {}, pairs = {}, mains = {}, offs = {}, twos = {}, learn = {} }
  local dual = ns.Usable.CanDualWield(opts.class, opts.level)
  for _, item in ipairs(items) do
    local ok, learn = ns.Usable.Check(item, who)
    if ok and Recommend.Allowed(item, stage, opts) then
      c.learn[item] = learn
      local loc = item.equipLoc
      local slots = ns.Gear.SLOTS[loc]
      if PAIRS[loc] then
        c.pairs[loc] = c.pairs[loc] or {}
        table.insert(c.pairs[loc], { item = item, score = ns.Gear.ItemScore(scale, item, PAIRS[loc][1]) })
      elseif loc == "INVTYPE_2HWEAPON" then
        c.twos[#c.twos + 1] = { item = item, score = ns.Gear.ItemScore(scale, item, 16) }
      elseif MAIN[loc] or OFF[loc] then
        if MAIN[loc] then
          c.mains[#c.mains + 1] = { item = item, score = ns.Gear.ItemScore(scale, item, 16) }
        end
        if OFF[loc] or (loc == "INVTYPE_WEAPON" and dual) then
          c.offs[#c.offs + 1] = { item = item, score = ns.Gear.ItemScore(scale, item, 17) }
        end
      elseif slots then
        local slot = slots[1]
        c.slots[slot] = c.slots[slot] or {}
        table.insert(c.slots[slot], { item = item, score = ns.Gear.ItemScore(scale, item, slot) })
      end
    end
  end
  return c
end

local LOC_OF = { [11] = "INVTYPE_FINGER", [12] = "INVTYPE_FINGER", [13] = "INVTYPE_TRINKET", [14] = "INVTYPE_TRINKET" }

-- Choices(c, slot, n, around?) -> the n best for a slot, best first:
-- { items = { item, ... }, score, learn = { type, ... } }.
-- The weapon slots (16, 17) rank what fills both hands: each two-hander against main hand + off hand pairs.
-- around = { gear, scale, bonuses }: each score also counts what the choice does to that gear's set bonuses, so a
-- tier piece in a loadout with the rest of its set ranks with its share of the bonus.
function Recommend.Choices(c, slot, n, around)
  n = n or 30
  local out = {}
  -- what the choice does to the set bonuses of the gear around it: a tier piece keeps (or brings) its bonus
  local function setChange(items)
    if not (around and around.bonuses) then
      return 0
    end
    local gear = {}
    for s, it in pairs(around.gear) do
      gear[s] = it
    end
    local slots = (slot == 16 or slot == 17) and { 16, 17 } or { slot }
    for _, s in ipairs(slots) do
      gear[s] = nil
    end
    local without = ns.Gear.SetValue(around.scale, gear, around.bonuses)
    for i, it in ipairs(items) do
      gear[slots[i]] = it
    end
    return ns.Gear.SetValue(around.scale, gear, around.bonuses) - without
  end
  local function add(score, ...)
    local row = { items = { ... }, learn = {} }
    row.score = score + setChange(row.items)
    for _, item in ipairs(row.items) do
      row.learn[#row.learn + 1] = c.learn[item]
    end
    out[#out + 1] = row
  end
  if slot == 16 or slot == 17 then
    for _, e in ipairs(top(c.twos, n)) do
      add(e.score, e.item)
    end
    local mains, offs = top(c.mains, n), top(c.offs, n + 1)
    for _, m in ipairs(mains) do
      for _, o in ipairs(offs) do
        if o.item.id ~= m.item.id then
          add(m.score + o.score, m.item, o.item)
        end
      end
      if #offs == 0 then
        add(m.score, m.item)
      end
    end
  else
    for _, e in ipairs(top(c.pairs[LOC_OF[slot]] or c.slots[slot] or {}, n)) do
      add(e.score, e.item)
    end
  end
  table.sort(out, function(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    return a.items[1].id < b.items[1].id
  end)
  for i = #out, n + 1, -1 do
    out[i] = nil
  end
  return out
end

-- Build(scale, items, stage, opts) -> gear, score, learn
-- gear: { [slot] = item }; learn: { [slot] = weapon type to train } for weapons the character has not trained yet.
-- c: Candidates' answer, when the caller has it already.
function Recommend.Build(scale, items, stage, opts, c)
  c = c or Recommend.Candidates(scale, items, stage, opts)
  local bySlot, pairsOf, mains, offs, twos, learnOf = c.slots, c.pairs, c.mains, c.offs, c.twos, c.learn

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

  if opts.bonuses then
    gear = Recommend.WithSets(scale, gear, bySlot, opts.bonuses)
  end
  if opts.bonuses or ns.Scales.Caps(scale) then
    gear = Recommend.UnderCaps(scale, gear, bySlot, opts.bonuses)
  end
  gear = Recommend.Limits(scale, gear, c)
  total = ns.Gear.Score(scale, gear, opts.bonuses)

  local learn = {}
  for slot, item in pairs(gear) do
    learn[slot] = learnOf[item]
  end
  return gear, total, learn
end

local function limited(item, category)
  return item.limit ~= nil and item.limit[1] == category
end

-- Limits(scale, gear, c) -> gear within each limit category (Unique-Equipped: one Watchers' signet, two crafted
-- tier 1 pieces): while one is over, the piece whose swap costs least goes, for its slot's best piece outside the
-- category that is not worn already
function Recommend.Limits(scale, gear, c)
  local function count(category)
    local n = 0
    for _, it in pairs(gear) do
      n = n + (limited(it, category) and 1 or 0)
    end
    return n
  end
  local function choices(slot)
    if slot == 11 or slot == 12 then
      return c.pairs.INVTYPE_FINGER
    elseif slot == 13 or slot == 14 then
      return c.pairs.INVTYPE_TRINKET
    elseif slot == 16 then
      return c.mains
    elseif slot == 17 then
      return c.offs
    end
    return c.slots[slot]
  end
  local function worn(id, but)
    for slot, it in pairs(gear) do
      if slot ~= but and it.id == id then
        return true
      end
    end
    return false
  end
  for _ = 1, 20 do
    local over
    for _, it in pairs(gear) do
      if it.limit and count(it.limit[1]) > it.limit[2] then
        over = it.limit[1]
      end
    end
    if not over then
      break
    end
    local swap, loss
    for slot, it in pairs(gear) do
      if limited(it, over) then
        local now = ns.Gear.ItemScore(scale, it, slot)
        local here, cost = nil, now -- nothing better to put there: the slot stays empty
        for _, e in ipairs(choices(slot) or {}) do
          local ok = not limited(e.item, over) and not worn(e.item.id, slot)
          ok = ok and not (e.item.limit and count(e.item.limit[1]) >= e.item.limit[2])
          local c2 = now - ns.Gear.ItemScore(scale, e.item, slot)
          if ok and c2 < cost then
            here, cost = e.item, c2
          end
        end
        if not loss or cost < loss then
          swap, loss = { slot = slot, item = here }, cost
        end
      end
    end
    gear[swap.slot] = swap.item
  end
  return gear
end

-- UnderCaps(scale, gear, bySlot, bonuses) -> gear with a piece swapped for one of the next best in its slot
-- while that scores better: a stat past its cap counts nothing, so the slot's second best may win
function Recommend.UnderCaps(scale, gear, bySlot, bonuses)
  local over = ns.Gear.Over(scale, gear, bonuses)
  if next(over) == nil then
    return gear
  end
  local best = ns.Gear.Score(scale, gear, bonuses)
  for _, slot in ipairs(SINGLE) do
    local now = gear[slot]
    for _, entry in ipairs(top(bySlot[slot] or {}, 6)) do
      if entry.item ~= now then
        gear[slot] = entry.item
        local score = ns.Gear.Score(scale, gear, bonuses)
        if score > best + 0.05 then
          best, now = score, entry.item
        end
      end
    end
    gear[slot] = now
  end
  return gear
end

-- WithSets(scale, gear, bySlot, bonuses) -> gear with set pieces in where their bonuses make up for the loss: for
-- each set with bonuses, its best piece per armour slot, the cheapest swaps first, as many as score best
function Recommend.WithSets(scale, gear, bySlot, bonuses)
  local best = ns.Gear.Score(scale, gear, bonuses)
  local ids = {}
  for setId in pairs(bonuses) do
    ids[#ids + 1] = setId
  end
  table.sort(ids) -- the same answer every time
  for _, setId in ipairs(ids) do
    local swaps = {}
    for _, slot in ipairs(SINGLE) do
      local piece
      for _, entry in ipairs(bySlot[slot] or {}) do
        if entry.item.setId == setId and (not piece or entry.score > piece.score) then
          piece = entry
        end
      end
      local now = gear[slot]
      if piece and (not now or now.setId ~= setId) then
        local loss = (now and ns.Gear.ItemScore(scale, now, slot) or 0) - piece.score
        swaps[#swaps + 1] = { slot = slot, item = piece.item, loss = loss }
      end
    end
    if #swaps > 0 then
      table.sort(swaps, function(a, b)
        if a.loss ~= b.loss then
          return a.loss < b.loss
        end
        return a.slot < b.slot
      end)
      local try, keep = {}, nil
      for slot, item in pairs(gear) do
        try[slot] = item
      end
      for _, swap in ipairs(swaps) do
        try[swap.slot] = swap.item
        local score = ns.Gear.Score(scale, try, bonuses)
        if score > best + 0.05 then
          best, keep = score, {}
          for slot, item in pairs(try) do
            keep[slot] = item
          end
        end
      end
      gear = keep or gear
    end
  end
  return gear
end
