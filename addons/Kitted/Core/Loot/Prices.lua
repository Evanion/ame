-- Loot prices (board "Prices"): GP per item type, and items with their own price. Officers change them; each
-- officer's Kitted keeps the newest copy and sends it to the others and with every offer. Pure.
--
-- prices = { v = time saved, by = officer, types = { [type] = GP }, items = { [item id] = GP }, council = the
--            lowest guild rank (index, 0 the Guild Master) that sits on the loot council }
local _, ns = ...

local Prices = {}
ns.Prices = Prices

-- the types, in the board's order, each with the game's equip locations it covers and its default GP
Prices.TYPES = {
  { key = "twohand", label = "Two-handed weapon", gp = 100, locs = { "INVTYPE_2HWEAPON" } },
  { key = "mainhand", label = "One-handed, main hand", gp = 60, locs = { "INVTYPE_WEAPON", "INVTYPE_WEAPONMAINHAND" } },
  {
    key = "body",
    label = "Head, chest, legs",
    gp = 50,
    locs = { "INVTYPE_HEAD", "INVTYPE_CHEST", "INVTYPE_ROBE", "INVTYPE_LEGS" },
  },
  { key = "trinket", label = "Trinket", gp = 50, locs = { "INVTYPE_TRINKET" } },
  {
    key = "limbs",
    label = "Shoulders, hands, feet, waist",
    gp = 40,
    locs = { "INVTYPE_SHOULDER", "INVTYPE_HAND", "INVTYPE_FEET", "INVTYPE_WAIST" },
  },
  {
    key = "small",
    label = "Wrist, neck, back, ring",
    gp = 30,
    locs = { "INVTYPE_WRIST", "INVTYPE_NECK", "INVTYPE_CLOAK", "INVTYPE_FINGER" },
  },
  {
    key = "offhand",
    label = "Off hand, shield, ranged, relic",
    gp = 30,
    locs = {
      "INVTYPE_WEAPONOFFHAND",
      "INVTYPE_HOLDABLE",
      "INVTYPE_SHIELD",
      "INVTYPE_RANGED",
      "INVTYPE_RANGEDRIGHT",
      "INVTYPE_THROWN",
      "INVTYPE_RELIC",
    },
  },
  { key = "token", label = "Tier tokens, other items", gp = 50, locs = {} },
}

local BY_LOC = {}
for _, t in ipairs(Prices.TYPES) do
  for _, loc in ipairs(t.locs) do
    BY_LOC[loc] = t.key
  end
end

Prices.COUNCIL_RANK = 1 -- the Guild Master and the rank below, until officers pick

-- Default() -> the prices before any officer saved them
Prices.ANSWER, Prices.COUNTDOWN = 90, 10 -- seconds to answer an offer; the countdown at its end

function Prices.Default()
  local types = {}
  for _, t in ipairs(Prices.TYPES) do
    types[t.key] = t.gp
  end
  return {
    v = 0,
    by = "",
    types = types,
    items = {},
    council = Prices.COUNCIL_RANK,
    answer = Prices.ANSWER,
    countdown = Prices.COUNTDOWN,
  }
end

-- TypeOf(equipLoc) -> the type's key; anything that is not worn (a tier token) is "token"
function Prices.TypeOf(equipLoc)
  return BY_LOC[equipLoc or ""] or "token"
end

-- For(prices, id, equipLoc) -> GP, the item's own price or its type's, and whether it is its own
function Prices.For(prices, id, equipLoc)
  local own = prices.items and prices.items[id]
  if own then
    return own, true
  end
  local key = Prices.TypeOf(equipLoc)
  local gp = prices.types and prices.types[key]
  if gp == nil then
    for _, t in ipairs(Prices.TYPES) do
      if t.key == key then
        gp = t.gp
      end
    end
  end
  return gp, false
end

-- Newer(a, b) -> whether a replaces b: saved later, or at the same second by the name that sorts first
function Prices.Newer(a, b)
  if not b then
    return a ~= nil
  end
  if not a then
    return false
  end
  if a.v ~= b.v then
    return a.v > b.v
  end
  return (a.by or "") < (b.by or "")
end

-- Valid(p) -> whether a prices table from someone else is well formed
function Prices.Valid(p)
  if type(p) ~= "table" or type(p.v) ~= "number" or type(p.types) ~= "table" or type(p.items) ~= "table" then
    return false
  end
  for k, v in pairs(p.types) do
    if type(k) ~= "string" or type(v) ~= "number" or v < 0 then
      return false
    end
  end
  for k, v in pairs(p.items) do
    if type(k) ~= "number" or type(v) ~= "number" or v < 0 then
      return false
    end
  end
  for _, k in ipairs({ "council", "base", "answer", "countdown" }) do
    if p[k] ~= nil and (type(p[k]) ~= "number" or p[k] < 0) then
      return false
    end
  end
  return true
end
