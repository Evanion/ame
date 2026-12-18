-- What the bags and the open bank hold. On this client (probed 2026-12-08, build 1.60.1): the bags are containers
-- 0-4 and the reagent bag 5; the bank is the character bank tabs, Enum.BagIndex.CharacterBankTab_1... (6-11), and
-- can only be read while it is open. Bank container list from Azeroth Mercantile Exchange (Trading.BankBags).
--
--   Bags.Count() -> { [itemID] = units in the bags }
--   Bags.Space(ids) -> { free = empty slots in plain bags, room = { [id] = units that fit on started stacks },
--                        max = { [id] = stack size } }       for Stock.Withdrawals
--   Bags.BankSlots() -> { { id, bag, slot, count } }
--   Bags.Target(id, units, claimed) -> bag, slot     where units of id can be put down: a started stack with the
--                                       room, else an empty slot (claimed: slots already promised this run)
--   Bags.Consumables(skip) -> { { id, count } }     reagents, consumables and ammunition in the bags, by name
local _, ns = ...

local Bags = {}
ns.Bags = Bags

local function container()
  return C_Container or {}
end

local function lastBag()
  return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

local function each(first, last, fn)
  local C = container()
  if not (C.GetContainerNumSlots and C.GetContainerItemInfo) then
    return
  end
  for bag = first, last do
    for slot = 1, C.GetContainerNumSlots(bag) or 0 do
      fn(bag, slot, C.GetContainerItemInfo(bag, slot))
    end
  end
end

function Bags.Count()
  local have = {}
  each(0, lastBag(), function(_, _, info)
    if info and info.itemID then
      have[info.itemID] = (have[info.itemID] or 0) + (info.stackCount or 1)
    end
  end)
  return have
end

-- a bag that takes anything (not a quiver, a soul bag or the reagent bag)
local function plain(bag)
  if bag > (NUM_BAG_SLOTS or 4) then
    return false
  end
  local C = container()
  if C.GetContainerNumFreeSlots then
    local _, family = C.GetContainerNumFreeSlots(bag)
    return family == nil or family == 0
  end
  return true
end

function Bags.Space(ids)
  local space = { free = 0, room = {}, max = {} }
  for id in pairs(ids or {}) do
    space.max[id] = ns.Items.Info(id).maxStack or 1
  end
  each(0, lastBag(), function(bag, _, info)
    if not (info and info.itemID) then
      if plain(bag) then
        space.free = space.free + 1
      end
    elseif space.max[info.itemID] then
      local left = space.max[info.itemID] - (info.stackCount or 1)
      if left > 0 then
        space.room[info.itemID] = (space.room[info.itemID] or 0) + left
      end
    end
  end)
  return space
end

function Bags.BankBags()
  local B = (Enum and Enum.BagIndex) or {}
  local list = {}
  for i = 1, 12 do
    if B["CharacterBankTab_" .. i] then
      list[#list + 1] = B["CharacterBankTab_" .. i]
    end
  end
  return list
end

function Bags.BankSlots()
  local out = {}
  for _, bag in ipairs(Bags.BankBags()) do
    each(bag, bag, function(_, slot, info)
      if info and info.itemID then
        out[#out + 1] = { id = info.itemID, bag = bag, slot = slot, count = info.stackCount or 1 }
      end
    end)
  end
  return out
end

function Bags.Target(id, units, claimed)
  claimed = claimed or {}
  local max = ns.Items.Info(id).maxStack or 1
  local stackBag, stackSlot, emptyBag, emptySlot
  each(0, lastBag(), function(bag, slot, info)
    local key = bag .. ":" .. slot
    if info and info.itemID == id and not info.isLocked and not stackBag then
      if max - (info.stackCount or 1) - (claimed[key] or 0) >= units then
        stackBag, stackSlot = bag, slot
      end
    elseif not info and not emptyBag and not claimed[key] and plain(bag) then
      emptyBag, emptySlot = bag, slot
    end
  end)
  if stackBag then
    return stackBag, stackSlot, false
  end
  return emptyBag, emptySlot, true
end

-- item classes worth offering: consumables (0), reagents (5), ammunition (6), and miscellaneous reagents (15 / 1)
local function offered(info)
  local class, sub = info.classID, info.subclassID
  return class == 0 or class == 5 or class == 6 or (class == 15 and sub == 1)
end

function Bags.Consumables(skip)
  local out = {}
  for id, count in pairs(Bags.Count()) do
    if not (skip and skip[id]) then
      local info = ns.Items.Info(id)
      if offered(info) then
        out[#out + 1] = { id = id, count = count, name = info.name or "" }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.name ~= b.name then
      return a.name < b.name
    end
    return a.id < b.id
  end)
  return out
end
