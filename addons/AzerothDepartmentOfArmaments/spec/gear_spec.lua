local load = require("spec.helpers.load")

local CORE = {
  "Core/Stats.lua",
  "Core/Raids.lua",
  "Core/Pawn.lua",
  "Core/Scales.lua",
  "Core/Items.lua",
  "Core/Procs.lua",
  "Core/Talents.lua",
  "Core/Gear.lua",
  "Core/Caps.lua",
}

local function item(id, equipLoc, stats, extra)
  local out = { id = id, equipLoc = equipLoc, stats = stats or {} }
  for k, v in pairs(extra or {}) do
    out[k] = v
  end
  return out
end

describe("Gear.Compare", function()
  local ns = load(CORE)
  local scale = { name = "test", weights = { strength = 1, mainHandDps = 2, offHandDps = 1 } }

  it("weighs a ring against the weaker of the two", function()
    local gear =
      { [11] = item(1, "INVTYPE_FINGER", { strength = 10 }), [12] = item(2, "INVTYPE_FINGER", { strength = 4 }) }
    local best = ns.Gear.Compare(scale, gear, item(3, "INVTYPE_FINGER", { strength = 7 }))
    assert.equals(12, best.slot)
    assert.equals(3, best.delta)
  end)

  it("weighs a two-hander against main hand and off hand together", function()
    local gear = {
      [16] = item(1, "INVTYPE_WEAPON", { strength = 5 }, { dps = 40 }),
      [17] = item(2, "INVTYPE_SHIELD", { strength = 5 }),
    }
    -- before: 5 + 40*2 + 5 = 90; after: 20 + 50*2 = 120
    local best = ns.Gear.Compare(scale, gear, item(3, "INVTYPE_2HWEAPON", { strength = 20 }, { dps = 50 }))
    assert.equals(16, best.slot)
    assert.equals(30, best.delta)
    assert.equals(2, best.replaced[17].id)
  end)

  it("takes the two-hander off for an off-hand item and an owned main hand, or says it needs one", function()
    local gear = { [16] = item(1, "INVTYPE_2HWEAPON", { strength = 20 }, { dps = 50 }) }
    local off = item(2, "INVTYPE_HOLDABLE", { strength = 5 })
    local best = ns.Gear.Compare(scale, gear, off, nil, nil, { item(3, "INVTYPE_WEAPON", {}, { dps = 40 }) })
    assert.equals(17, best.slot)
    assert.equals(5 + 40 * 2 - 120, best.delta)
    assert.equals(1, best.replaced[16].id)
    assert.equals(3, best.with.id)
    local alone = ns.Gear.Compare(scale, gear, off)
    assert.is_true(alone.needsMain)
    assert.equals(0, alone.delta)
  end)

  it("puts a one-hander in the off hand only for a class that dual wields", function()
    local gear = {
      [16] = item(1, "INVTYPE_WEAPON", {}, { dps = 40 }),
      [17] = item(2, "INVTYPE_WEAPON", {}, { dps = 10 }),
    }
    local weapon = item(3, "INVTYPE_WEAPON", {}, { dps = 30 })
    assert.equals(16, ns.Gear.Compare(scale, gear, weapon, nil, false).slot)
    local best = ns.Gear.Compare(scale, gear, weapon, nil, true)
    assert.equals(17, best.slot)
    assert.equals(20, best.delta)
  end)

  it("keeps a unique item out of the second slot", function()
    local gear = { [13] = item(5, "INVTYPE_TRINKET", { strength = 1 }), [14] = item(6, "INVTYPE_TRINKET") }
    local best = ns.Gear.Compare(scale, gear, item(5, "INVTYPE_TRINKET", { strength = 1 }, { unique = true }))
    assert.equals(13, best.slot)
    assert.equals(0, best.delta)
  end)

  it("counts a set bonus the item completes, and one it breaks", function()
    local bonuses = { [100] = { [2] = { strength = 50 } } }
    local gear = {
      [1] = item(1, "INVTYPE_HEAD", { strength = 5 }, { setId = 100 }),
      [3] = item(2, "INVTYPE_SHOULDER", { strength = 5 }),
    }
    local piece = item(3, "INVTYPE_SHOULDER", { strength = 4 }, { setId = 100 })
    assert.equals(-1 + 50, ns.Gear.Compare(scale, gear, piece, bonuses).delta)
    gear[3] = piece
    assert.equals(
      10 - 4 - 50,
      ns.Gear.Compare(scale, gear, item(4, "INVTYPE_SHOULDER", { strength = 10 }), bonuses).delta
    )
  end)

  it("values a tier piece by the bonus it unlocks: the 4th the 4-piece, the 5th the 5-piece, the 6th none", function()
    local bonuses = { [200] = { [2] = { strength = 10 }, [4] = { strength = 30 }, [5] = { strength = 80 } } }
    local slots =
      { "INVTYPE_HEAD", "INVTYPE_SHOULDER", "INVTYPE_CHEST", "INVTYPE_HAND", "INVTYPE_LEGS", "INVTYPE_FEET" }
    local slotIds = { 1, 3, 5, 10, 7, 8 }
    local function wearing(n)
      local gear = {}
      for i = 1, 6 do
        gear[slotIds[i]] = item(10 + i, slots[i], { strength = 5 }, i <= n and { setId = 200 } or nil)
      end
      return gear
    end
    local function adding(n) -- the (n+1)th piece, in place of a piece that is not of the set
      return ns.Gear.Compare(scale, wearing(n), item(20 + n, slots[n + 1], { strength = 5 }, { setId = 200 }), bonuses)
    end
    assert.equals(30, adding(3).delta)
    assert.equals(80, adding(4).delta)
    assert.equals(0, adding(5).delta)
  end)

  it("counts stats against a creature type as often as the phase's bosses are it", function()
    local raids = { a = { p = 1, b = { { 6 }, { 6 }, { 6, 1 }, { 3 } } }, later = { p = 2, b = { { 8 } } } }
    local share = ns.Raids.Share(raids, 1)
    assert.near(2.5 / 4, share[6], 1e-9)
    assert.near(0.5 / 4, share[1], 1e-9)
    assert.is_nil(share[8])
    local against = ns.Raids.Against({ [6] = { [0] = 40 }, [8] = { [0] = 100 } }, share)
    assert.near(25, against.strength, 1e-9)
    local bonuses = ns.Gear.Bonuses({
      raids = raids,
      setBonuses = { [300] = { [4] = { st = { [0] = 10 }, mob = { [6] = { [0] = 8 } } } } },
    })
    assert.near(15, bonuses[300][4].strength, 1e-9)
  end)

  it("refuses an item that has no slot", function()
    assert.is_nil(ns.Gear.Compare(scale, {}, item(1, "INVTYPE_BAG")))
  end)
end)

describe("Procs", function()
  local ns = load(CORE)
  local scale = { weights = { strength = 1 } }

  it("values an on-use effect by its length over its cooldown", function()
    assert.near(20 / 120 * 100, ns.Procs.Value(scale, { on = "use", dur = 20, cd = 120, st = { [0] = 100 } }), 1e-9)
  end)

  it("values a per-minute proc by the chance it is up", function()
    local uptime = ns.Procs.Uptime({ on = "proc", ppm = 1, dur = 12 })
    assert.near(1 - math.exp(-12 / 60), uptime, 1e-9)
  end)

  it("lets an internal cooldown longer than the effect space the procs", function()
    local uptime = ns.Procs.Uptime({ on = "proc", chance = 0.1, icd = 45, dur = 10 })
    assert.near(10 / (45 + 1 / (0.1 * ns.Procs.ROLLS_PER_SECOND)), uptime, 1e-9)
  end)

  it("counts an always-on equip bonus in full", function()
    assert.equals(14, ns.Procs.Value(scale, { on = "equip", st = { [0] = 14 } }))
  end)

  it("does not score an effect that gives no stats", function()
    assert.is_nil(ns.Procs.Value(scale, { on = "proc", chance = 0.03, icd = 2 }))
  end)
end)

describe("Items and scales from AzerothDepartmentOfArmaments_Data", function()
  local ns = load(CORE)
  _G.ADA_Data = nil
  local toc = assert(io.open("AzerothDepartmentOfArmaments_Data/AzerothDepartmentOfArmaments_Data.toc")):read("*a")
  for file in toc:gmatch("\n([%w_\\]+%.lua)") do
    assert(loadfile("AzerothDepartmentOfArmaments_Data/" .. file:gsub("\\", "/")))()
  end
  local D = _G.ADA_Data

  it("knows where items go", function()
    assert.equals("INVTYPE_TRINKET", ns.Items.FromData(11815, D.items[11815]).equipLoc) -- Hand of Justice
    assert.equals("INVTYPE_2HWEAPON", ns.Items.FromData(647, D.items[647]).equipLoc) -- Destiny
    assert.equals("INVTYPE_RELIC", ns.Items.FromData(23198, D.items[23198]).equipLoc) -- Idol of Brutality
  end)

  it("gives a weapon its damage per second", function()
    local destiny = ns.Items.FromData(647, D.items[647])
    assert.near((155 + 233) / 2 / 3.6, destiny.dps, 1e-9)
  end)

  it("reads WoWSims' Bear weights under ADA's names", function()
    local bear = ns.Scales.FromData(D.scales["druid/feralbear/Bear"])
    assert.equals(3, bear.specId)
    assert.is_true(bear.weights.stamina > 1)
    assert.is_true(bear.weights.mainHandDps > 2)
  end)

  it("scores a WoWSims loadout under its spec's scale", function()
    local bear = ns.Scales.FromData(D.scales["druid/feralbear/Bear"])
    local loadout = D.loadouts["druid/feralbear/bear"]
    local gear = {}
    local SLOT = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 } -- WoWSims' ItemSlot order
    for index, spec in pairs(loadout.slots) do
      gear[SLOT[index]] = ns.Items.FromData(spec.id, D.items[spec.id])
    end
    assert.is_true(ns.Gear.Score(bear, gear) > 100)
  end)
end)

describe("Gear.Score past a cap", function()
  local ns = load(CORE)
  local scale = { name = "test", specId = 16, weights = { hit = 1 } }
  local function score(gear)
    return ns.Gear.Score(scale, gear)
  end

  it("counts hit past the cap at nothing with one weapon", function()
    local gear = { [16] = item(1, "INVTYPE_2HWEAPON", { hit = 100 }, { dps = 50 }) }
    assert.near(80, score(gear), 0.001)
  end)

  it("counts hit past the cap at a share with two weapons, up to the dual-wield cap", function()
    local gear = {
      [16] = item(1, "INVTYPE_WEAPON", { hit = 100 }, { dps = 50 }),
      [17] = item(2, "INVTYPE_WEAPON", {}, { dps = 40 }),
    }
    assert.near(80 + 20 * 0.35, score(gear), 0.001)
    gear[16].stats.hit = 400
    assert.near(80 + 190 * 0.35, score(gear), 0.001)
  end)
end)

describe("Caps", function()
  local ns = load(CORE)

  it("says what is reached and what is short, in % and rating, defense in skill", function()
    local scale = { name = "bear", specId = 3, weights = {} }
    local gear = {
      [1] = item(1, "INVTYPE_HEAD", { hit = 61, expertise = 72, defense = 132 }),
    }
    local rows = ns.Caps.Status(scale, gear)
    assert.equals(3, #rows)
    assert.same({ "hit", "expertise", "defense" }, { rows[1].stat, rows[2].stat, rows[3].stat })
    assert.equals("6.1% of 8%", rows[1].haveText)
    assert.equals("19 short", rows[1].note)
    assert.is_false(rows[1].ok)
    assert.equals("reached", rows[2].note)
    assert.equals("432 of 440", rows[3].haveText)
    assert.equals("8 short", rows[3].note)
  end)

  it("follows a cap the talents lowered", function()
    local scale = { name = "fury", specId = 16, weights = {}, caps = { hit = 50, expertise = 65 } }
    local rows = ns.Caps.Status(scale, { [1] = item(1, "INVTYPE_HEAD", { hit = 50 }) })
    assert.equals("5% of 5%", rows[1].haveText)
    assert.is_true(rows[1].ok)
  end)

  it("has none for a healer", function()
    assert.same({}, ns.Caps.Status({ name = "resto", specId = 4, weights = {} }, {}))
  end)

  it("counts a shield tank's crushing blows from miss, dodge, parry and block", function()
    local row = ns.Caps.Crushing(440, 20, 25, 50)
    assert.near(5 + 5.6 + 95, row.have, 0.001)
    assert.is_true(row.ok)
    assert.equals("3.4% short", ns.Caps.Crushing(400, 20, 25, 45).note)
  end)
end)
