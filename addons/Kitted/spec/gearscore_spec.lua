-- GearScore: GearScoreLite's formula, fixed colours
local load = require("spec.helpers.load")

describe("GearScore", function()
  local GS
  setup(function()
    GS = load({ "Core/GearScore.lua" }).GearScore
  end)

  it("scores an item from its level, quality and slot", function()
    assert.equals(62, GS.Item(61, 3, "INVTYPE_HEAD")) -- a level 61 rare helm
    assert.equals(75, GS.Item(66, 4, "INVTYPE_CHEST")) -- a Molten Core epic chest
    assert.equals(42, GS.Item(66, 4, "INVTYPE_NECK"))
    assert.equals(0, GS.Item(60, 1, "INVTYPE_BODY")) -- a shirt
    assert.equals(0, GS.Item(60, 4, "INVTYPE_BAG"))
    assert.equals(0, GS.Item(60, 1, "INVTYPE_HEAD")) -- white: next to nothing
  end)

  local FULL = {
    "INVTYPE_HEAD",
    "INVTYPE_NECK",
    "INVTYPE_SHOULDER",
    nil,
    "INVTYPE_CHEST",
    "INVTYPE_WAIST",
    "INVTYPE_LEGS",
    "INVTYPE_FEET",
    "INVTYPE_WRIST",
    "INVTYPE_HAND",
    "INVTYPE_FINGER",
    "INVTYPE_FINGER",
    "INVTYPE_TRINKET",
    "INVTYPE_TRINKET",
    "INVTYPE_CLOAK",
    "INVTYPE_2HWEAPON",
    nil,
    "INVTYPE_RELIC",
  }
  local function full(level, quality)
    local items = {}
    for slot = 1, 18 do
      if FULL[slot] then
        items[slot] = { level = level, quality = quality, equipLoc = FULL[slot] }
      end
    end
    return items
  end

  it("adds a character's items up: blues are blue, the first raids' epics purple, Naxxramas orange", function()
    local blues, ilvl = GS.Total(full(61, 3))
    assert.equals(61, ilvl)
    assert.equals("blue", select(4, GS.Color(blues)))
    assert.equals("purple", select(4, GS.Color((GS.Total(full(66, 4))))))
    assert.equals("orange", select(4, GS.Color((GS.Total(full(88, 4))))))
  end)

  it("leaves the shirt out, weighs a hunter's ranged weapon up, halves two two-handers", function()
    local items = full(66, 4)
    local base = GS.Total(items)
    items[4] = { level = 66, quality = 4, equipLoc = "INVTYPE_CHEST" }
    assert.equals(base, (GS.Total(items)))
    items[4] = nil
    local bow = { [18] = { level = 66, quality = 4, equipLoc = "INVTYPE_RANGED" } }
    assert.is_true(GS.Total(bow, true) > GS.Total(bow) * 5)
    local staff = { [16] = { level = 66, quality = 4, equipLoc = "INVTYPE_2HWEAPON" } }
    assert.is_true(GS.Total(staff, true) < GS.Total(staff) / 3)
    local one = { [16] = { level = 66, quality = 4, equipLoc = "INVTYPE_2HWEAPON" } }
    local two = { [16] = one[16], [17] = one[16] }
    assert.equals(GS.Total(one), GS.Total(two))
  end)

  it("has fixed colours, purple from 900", function()
    assert.equals("grey", select(4, GS.Color(0)))
    assert.equals("green", select(4, GS.Color(599)))
    assert.equals("blue", select(4, GS.Color(600)))
    assert.equals("blue", select(4, GS.Color(899)))
    assert.equals("purple", select(4, GS.Color(900)))
    assert.equals("orange", select(4, GS.Color(1100)))
    assert.equals("orange", select(4, GS.Color(2600)))
    assert.equals("0070de", GS.Hex(776))
  end)
end)
