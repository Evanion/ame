-- Commerce (WoW Forever): Waylaid Crates and Craftsman's Writs, and what each costs to hand in.
--
-- A crate takes any one of its bundles (20 Dreamfoil, or 20 Icecap...) and pays Merchant's Favor; a writ starts a
-- quest that takes the writ and the item it names (one, or as many as one craft makes: 200 Crafted Solid Shot), and
-- pays reputation with your side's trade faction. Which
-- bundles, which item and how much they pay ships with AME (Core/CommerceData.lua): the game gives the bundles only
-- as tooltip text and the rewards not at all.
--
-- Pure: every game fact comes in through `env`:
--   env.craft        a Crafting instance (Core/Crafting.lua): Price, InputCost (bought, from a vendor, or made by one
--                    of your characters, whichever is cheapest; what you hold at what selling it would net)
--   env.held(item)   how many of an item your characters hold (bags, bank), nil / 0 for none
--   env.bonus        the chance (0 - 0.15) that a crate pays double favor: the Legacy perk Performance Bonus
--
--   Commerce.Kind(item)       -> "crate" | "writ" | nil
--   Commerce.Crate(id, env)   -> { id, favor, level, have, price, bundles = { { item, n, have, cost, each } ... },
--                                (cheapest first, unpriced last) best, fill, crate, perFavor, average, perAverage }
--   Commerce.Writ(id, env)    -> { id, quest, item, n, tier, rep, have, price, haveItem, cost, source, via, each, writ,
--                                perRep }
--   Commerce.List(kind, env)  -> the crates or writs you hold or that are for sale, cheapest favor / reputation first
--
-- Costs are copper. `fill` / `cost` is the cheapest bundle or the item; `crate` / `writ` is what the crate or writ
-- itself adds: nothing when you hold one, its market price when you don't (nil: none for sale). `perFavor` / `perRep`
-- count both. `each` leaves the crate or writ out (its tooltip: you are looking at one).
local _, ns = ...

local Commerce = {}
ns.Commerce = Commerce

Commerce.REP = { [2] = 75, [3] = 125, [4] = 200 } -- by tier: Journeyman, Expert, Artisan
Commerce.BONUS_MAX = 0.15 -- Performance Bonus fully specced: this chance of double favor
Commerce.FAVOR = 3402 -- the Merchant's Favor currency
Commerce.FACTIONS = { Horde = 2587, Alliance = 2586 } -- Durotar Supply and Logistics, Azeroth Commerce Authority

local function data()
  return ns.CommerceData or { CRATES = {}, WRITS = {} }
end

function Commerce.Kind(item)
  local d = data()
  return d.CRATES[item] and "crate" or d.WRITS[item] and "writ" or nil
end

local function held(env, item)
  return env.held and env.held(item) or 0
end

-- n of an item: what you hold of it at what selling it would net, the rest by the cheapest way to get it
-- -> cost (nil: some must be bought and there is no way to), how many of yours it uses, source, via (a recipe)
local function costOf(env, item, n)
  local have = math.min(n, held(env, item))
  local short = n - have
  local buy, source, via
  if short > 0 then
    buy, source, via = env.craft:InputCost(item)
    if not buy then
      return nil, have
    end
  end
  local keep = have > 0 and env.craft:InputCost(item, true) or 0
  return have * keep + short * (buy or 0), have, short > 0 and source or "held", via
end

-- what the crate or writ itself adds: -> have, its market price, what it adds (nil: not held and none for sale)
local function itself(env, id)
  local have = held(env, id)
  local price = env.craft:Price(id)
  if have > 0 then
    return have, price, 0
  end
  return have, price, price
end

function Commerce.Crate(id, env)
  local c = data().CRATES[id]
  if not c then
    return nil
  end
  local out = { id = id, favor = c[1], level = c[2], bundles = {} }
  out.have, out.price, out.crate = itself(env, id)
  local list = c[3]
  for i = 1, #list, 2 do
    local cost, have = costOf(env, list[i], list[i + 1])
    out.bundles[#out.bundles + 1] =
      { item = list[i], n = list[i + 1], have = have, cost = cost, each = cost and cost / out.favor }
  end
  table.sort(out.bundles, function(a, b)
    if (a.cost ~= nil) ~= (b.cost ~= nil) then
      return a.cost ~= nil
    end
    if a.cost ~= b.cost then
      return a.cost < b.cost
    end
    return a.item < b.item
  end)
  local best = out.bundles[1]
  out.best = best and best.cost and best or nil
  out.fill = out.best and out.best.cost
  local chance = math.max(0, math.min(Commerce.BONUS_MAX, env.bonus or 0))
  out.average = out.favor * (1 + chance)
  if out.fill and out.crate then
    out.perFavor = (out.fill + out.crate) / out.favor
    out.perAverage = chance > 0 and (out.fill + out.crate) / out.average or nil
  end
  return out
end

function Commerce.Writ(id, env)
  local w = data().WRITS[id]
  if not w then
    return nil
  end
  local out = { id = id, quest = w[1], item = w[2], n = w[4] or 1, tier = w[3], rep = Commerce.REP[w[3]] or 0 }
  out.have, out.price, out.writ = itself(env, id)
  out.cost, out.haveItem, out.source, out.via = costOf(env, out.item, out.n)
  if out.cost and out.rep > 0 then
    out.each = out.cost / out.rep
    out.perRep = out.writ and (out.cost + out.writ) / out.rep or nil
  end
  return out
end

-- The ones worth a row: you hold one, or one is for sale. Cheapest per favor / reputation first; the ones with no
-- way to fill them (or no crate / writ price) last.
function Commerce.List(kind, env)
  local crates = kind == "crate"
  local out = {}
  for id in pairs(crates and data().CRATES or data().WRITS) do
    local e = crates and Commerce.Crate(id, env) or Commerce.Writ(id, env)
    if e.have > 0 or e.price then
      e.per = crates and e.perFavor or e.perRep
      out[#out + 1] = e
    end
  end
  table.sort(out, function(a, b)
    if (a.per ~= nil) ~= (b.per ~= nil) then
      return a.per ~= nil
    end
    if a.per ~= b.per then
      return a.per < b.per
    end
    return a.id < b.id
  end)
  return out
end

-- The chance of double favor for a character: Performance Bonus's rank out of its ranks (Core/Legacy.lua reads both)
function Commerce.Bonus(legacy)
  local rank, max = legacy and legacy.favor or 0, legacy and legacy.favorMax or 0
  if rank <= 0 or max <= 0 then
    return 0
  end
  return Commerce.BONUS_MAX * math.min(1, rank / max)
end

-- The env for the character you're on: the Crafting tab's prices and what your characters hold. Kept a few seconds
-- (a tooltip asks on every hover). nil before there's a market index.
Commerce.ENV_SECONDS = 5
local cached
function Commerce.Env()
  local now = _G.GetTime and _G.GetTime() or 0
  if cached and now - cached.at < Commerce.ENV_SECONDS then
    return cached.env
  end
  local craft = ns.CraftModel and ns.CraftModel.Craft()
  if not craft then
    return nil
  end
  local have = {}
  for id, e in pairs(ns.Holdings.Of("usable", "market")) do
    have[id] = e.qty
  end
  local me = ns.Trading and ns.Trading.CharKey and ns.Trading.CharKey()
  local c = me and ns.Professions and ns.Professions:Characters()[me]
  local env = {
    craft = craft,
    held = function(item)
      return have[item]
    end,
    bonus = Commerce.Bonus(c and c.legacy),
  }
  cached = { at = now, env = env }
  return env
end

function Commerce.Dirty()
  cached = nil
end

-- Your side's trade faction and where you stand with it: { id, name, label ("Friendly"), value, max } (value / max
-- within the standing), or nil on a client without the factions.
function Commerce.Faction()
  local side = _G.UnitFactionGroup and _G.UnitFactionGroup("player")
  local id = side and Commerce.FACTIONS[side]
  if not id then
    return nil
  end
  local out = { id = id }
  local rep = _G.C_Reputation
  local d = rep and rep.GetFactionDataByID and rep.GetFactionDataByID(id)
  local standing, lo, hi, value
  if type(d) == "table" then
    out.name = d.name
    standing, lo, hi, value = d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding
  elseif _G.GetFactionInfoByID then
    local name
    name, _, standing, lo, hi, value = _G.GetFactionInfoByID(id)
    out.name = name
  end
  if not out.name then
    return nil
  end
  out.label = standing and _G["FACTION_STANDING_LABEL" .. standing] or nil
  if type(value) == "number" and type(lo) == "number" and type(hi) == "number" and hi > lo then
    out.value, out.max = value - lo, hi - lo
  end
  return out
end

-- Does this client have crates and writs at all (WoW Forever)? It knows the first crate's item.
function Commerce.Available()
  if Commerce.available == nil then
    local instant = (_G.C_Item and _G.C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
    local ok, id = pcall(instant or error, 248682)
    Commerce.available = ok and id ~= nil or false
  end
  return Commerce.available
end
