-- GearScore (G14): GearScoreLite's formula, so the numbers match what other GearScore addons show. An item's score
-- comes from its item level, quality and slot only. Colours are fixed: the game's quality colours, the
-- same for every player. Pure.
local _, ns = ...

local GearScore = {}
ns.GearScore = GearScore

-- each slot's share of a full item
GearScore.SLOT = {
  INVTYPE_RELIC = 0.3164,
  INVTYPE_TRINKET = 0.5625,
  INVTYPE_2HWEAPON = 2,
  INVTYPE_WEAPONMAINHAND = 1,
  INVTYPE_WEAPONOFFHAND = 1,
  INVTYPE_RANGED = 0.3164,
  INVTYPE_THROWN = 0.3164,
  INVTYPE_RANGEDRIGHT = 0.3164,
  INVTYPE_SHIELD = 1,
  INVTYPE_WEAPON = 1,
  INVTYPE_HOLDABLE = 1,
  INVTYPE_HEAD = 1,
  INVTYPE_NECK = 0.5625,
  INVTYPE_SHOULDER = 0.75,
  INVTYPE_CHEST = 1,
  INVTYPE_ROBE = 1,
  INVTYPE_WAIST = 0.75,
  INVTYPE_LEGS = 1,
  INVTYPE_FEET = 0.75,
  INVTYPE_WRIST = 0.5625,
  INVTYPE_HAND = 0.75,
  INVTYPE_FINGER = 0.5625,
  INVTYPE_CLOAK = 0.5625,
  INVTYPE_BODY = 0,
}

-- { offset, divisor } by quality: score = (level - offset) / divisor * 1.8618 * slot share
local HIGH = { [4] = { 91.45, 0.65 }, [3] = { 81.375, 0.8125 }, [2] = { 73, 1 } }
local LOW = { [4] = { 26, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8, 2 }, [1] = { 0, 2.25 } }
local EPIC_60 = { 0.25, 1.6275 } -- epics below item level 100: all of level 60's raids

-- the fixed colours: { from, r, g, b, name }
GearScore.BANDS = {
  { 0, 0.62, 0.62, 0.62, "grey" },
  { 200, 1, 1, 1, "white" },
  { 400, 0.12, 1, 0, "green" },
  { 600, 0, 0.44, 0.87, "blue" },
  { 900, 0.64, 0.21, 0.93, "purple" }, -- mostly raid epics: full pre-raid blues stay blue (about 780)
  { 1100, 1, 0.5, 0, "orange" },
}

-- Color(score) -> r, g, b, name
function GearScore.Color(score)
  local band = GearScore.BANDS[1]
  for _, b in ipairs(GearScore.BANDS) do
    if (score or 0) >= b[1] then
      band = b
    end
  end
  return band[2], band[3], band[4], band[5]
end

-- Hex(score) -> "rrggbb"
function GearScore.Hex(score)
  local r, g, b = GearScore.Color(score)
  return ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- Item(level, quality, equipLoc) -> the item's score, or 0 for a slot that does not count
function GearScore.Item(level, quality, equipLoc)
  local share = GearScore.SLOT[equipLoc]
  if not share or not level or not quality then
    return 0
  end
  local scale = 1
  if quality == 5 or quality == 6 then -- legendary, artifact: scored as an epic, a third more
    scale, quality = 1.3, 4
  elseif quality == 7 then -- heirloom: as a rare
    quality = 3
  elseif quality <= 1 then -- poor, common: next to nothing
    scale, quality = 0.005, 2
  end
  local f
  if quality == 4 and level < 100 then
    f = EPIC_60
  elseif
    (quality == 4 and level < 168)
    or (quality == 3 and level < 148)
    or (quality == 2 and level < 138)
    or level <= 120
  then
    f = LOW[quality]
  else
    f = HIGH[quality] or LOW[quality]
  end
  if not f then
    return 0
  end
  return math.max(0, math.floor((level - f[1]) / f[2] * 1.8618 * share * scale))
end

-- Total(items, hunter) -> score, average item level. items = { [slot] = { level, quality, equipLoc } }, slots 1-18;
-- the shirt (4) does not count. A hunter's ranged weapon counts more, its melee weapons less; two two-handers
-- (Titan's Grip) count half each.
function GearScore.Total(items, hunter)
  local mh, oh = items[16], items[17]
  local half = mh and oh and (mh.equipLoc == "INVTYPE_2HWEAPON" or oh.equipLoc == "INVTYPE_2HWEAPON")
  local total, levels, count = 0, 0, 0
  for slot = 1, 18 do
    local it = items[slot]
    if it and slot ~= 4 then
      local score = GearScore.Item(it.level, it.quality, it.equipLoc)
      if hunter and (slot == 16 or slot == 17) then
        score = score * 0.3164
      elseif hunter and slot == 18 then
        score = score * 5.3224
      end
      if half and (slot == 16 or slot == 17) then
        score = score * 0.5
      end
      total, levels, count = total + score, levels + it.level, count + 1
    end
  end
  return math.floor(total), count > 0 and math.floor(levels / count) or 0
end

return GearScore
