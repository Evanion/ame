-- The loot master's own roll window (board "RollForOwn"): when it opens, what it says, when it goes; and which items
-- a character can use without LOLA Data.
local ME, WREN = "Me Myself", "Wren Alder"

describe("The loot master's own roll", function()
  local ns, handlers, popup, sent, at, usable, saved, gargul, passes

  local function set(name, value)
    saved[name] = saved[name] or { _G[name] }
    _G[name] = value
  end

  before_each(function()
    saved, handlers, popup, sent, at, usable, gargul, passes = {}, {}, nil, {}, 1000, true, false, 0
    local db = {}
    set("GetServerTime", function()
      return at
    end)
    set("C_Timer", { After = function() end })
    set("C_Item", { GetItemInfo = function() end })
    set("CreateFrame", function()
      return { SetScript = function() end, RegisterEvent = function() end }
    end)
    ns = require("spec.helpers.load")({ "Core/Loot/SoftRes.lua", "Core/Loot/Rolls.lua" })
    ns.Comm = {
      On = function(kind, fn)
        handlers[kind] = fn
      end,
      Send = function(kind, v, channel, to)
        sent[#sent + 1] = { kind, v, channel, to }
      end,
      Name = function(name)
        return name
      end,
    }
    ns.Loot = {
      Me = function()
        return ME
      end,
      DB = function()
        return db
      end,
      Usable = function()
        return usable
      end,
      Held = function()
        return { { key = "a", id = 11, boss = "Anara" }, { key = "b", id = 12 } }
      end,
      Raid = function()
        return { ME, WREN }
      end,
      Say = function() end,
      Tell = function() end,
      HandOver = function() end,
    }
    ns.Countdown = { Start = function() end, Stop = function() end }
    ns.GargulBridge = {
      Ready = function()
        return not gargul
      end,
      Loaded = function()
        return gargul
      end,
      Start = function() end,
      Stop = function() end,
    }
    ns.LootWindow = {
      Refresh = function() end,
      RollFor = function(r)
        popup = r
      end,
      RollForEnded = function(key)
        if popup and popup.own and (not key or popup.key == key) then
          popup = nil
        end
      end,
    }
    assert(loadfile("Game/Rolls.lua"))("LOLA", ns)
    local pass = ns.Rolls.Pass
    ns.Rolls.Pass = function(...)
      passes = passes + 1
      return pass(...)
    end
  end)

  after_each(function()
    for name, old in pairs(saved) do
      _G[name] = old[1]
    end
  end)

  it("opens with the roll, and again with Roll again", function()
    ns.LootRolls.Start("a")
    assert.same(
      { "a", 11, "Anara", ME, true, false, false },
      { popup.key, popup.id, popup.boss, popup.from, popup.own, popup.reserved, popup.tie }
    )
    assert.equal(1000 + ns.LootRolls.DB().rollTime, popup.closes)
    popup = nil
    ns.LootRolls.Start("a")
    assert.equal("a", popup.key)
  end)

  it("stays shut for an item you cannot use, and ends the roll before it", function()
    ns.LootRolls.Start("a")
    usable = false
    ns.LootRolls.Start("b")
    assert.is_nil(popup)
    assert.equal(2, #sent) -- the raid gets both
  end)

  it("still opens for a raider whatever the item, and says nothing of your own message", function()
    usable = false
    handlers.R({ k = "x", id = 5, s = 20 }, WREN)
    assert.same({ 5, WREN, false }, { popup.id, popup.from, popup.own })
    popup = nil
    handlers.R({ k = "x", id = 5, s = 20 }, ME)
    assert.is_nil(popup)
  end)

  it("says who reserved it, until it is open to all", function()
    ns.LootRolls.DB().sr = ns.SoftRes.FromBy({ [WREN] = { [11] = 1 } }, "x")
    local r = ns.LootRolls.Start("a")
    assert.same({ WREN }, r.reserved)
    assert.is_true(popup.others)
    ns.LootRolls.OpenToAll("a")
    assert.is_false(popup.others)
    ns.LootRolls.Start("a")
    assert.is_false(popup.others)
    assert.is_nil(sent[#sent][2].r)
  end)

  it("does not open again at Open to all once you have rolled or passed", function()
    ns.LootRolls.Start("a")
    ns.LootRolls.SendPass("a", ME)
    popup = nil
    ns.LootRolls.OpenToAll("a")
    assert.is_nil(popup)
  end)

  it("opens for a roll-off only when you are one of the tied", function()
    for _, case in ipairs({ { ME, true }, { "Selka Dunn", false } }) do
      local r = ns.LootRolls.Start("a")
      ns.Rolls.Add(r, WREN, 64, 1, 100)
      ns.Rolls.Add(r, case[1], 64, 1, 100)
      at = r.closes + 2
      popup = nil
      ns.LootRolls.RollOffTie("a")
      assert.equal(case[2], popup ~= nil and popup.tie)
      at = at + 100
    end
  end)

  it("takes your pass at once, and whispers a raider's to the loot master", function()
    local r = ns.LootRolls.Start("a")
    ns.LootRolls.SendPass("a", ME)
    assert.is_true(r.rolls[ME].pass)
    assert.equal(1, #sent)
    ns.LootRolls.SendPass("x", WREN)
    assert.same({ "X", { k = "x" }, "WHISPER", WREN }, sent[2])
    handlers.X({ k = "a" }, WREN)
    assert.is_true(r.rolls[WREN].pass)
    assert.equal(2, passes)
  end)

  it("goes at Close now and at the award", function()
    ns.LootRolls.Start("a")
    ns.LootRolls.CloseNow()
    assert.is_nil(popup)
    ns.LootRolls.Start("a")
    ns.LootRolls.Award("a", WREN)
    assert.is_nil(popup)
  end)

  it("is the one window with Gargul on here: LOLA does not open Gargul's then", function()
    gargul = true
    ns.LootRolls.Start("a")
    assert.is_true(popup.own)
    assert.is_nil(sent[1][2].g)
  end)
end)

describe("What a character can use, from the game's item types", function()
  local ns = require("spec.helpers.load")({ "Core/Usable.lua" })
  local function can(class, equipLoc, classID, subclassID)
    local item = ns.Usable.FromGame(equipLoc, classID, subclassID)
    return (ns.Usable.Check(item, { class = class, level = 60 }))
  end

  it("knows armour, weapons, ranged weapons and relics", function()
    assert.is_true(can("DRUID", "INVTYPE_CHEST", 4, 2))
    assert.is_false(can("DRUID", "INVTYPE_CHEST", 4, 4))
    assert.is_true(can("MAGE", "INVTYPE_NECK", 4, 0))
    assert.is_true(can("WARRIOR", "INVTYPE_CLOAK", 4, 1))
    assert.is_false(can("DRUID", "INVTYPE_SHIELD", 4, 6))
    assert.is_true(can("DRUID", "INVTYPE_2HWEAPON", 2, 5))
    assert.is_false(can("ROGUE", "INVTYPE_2HWEAPON", 2, 5))
    assert.is_false(can("PRIEST", "INVTYPE_WEAPON", 2, 7))
    assert.is_true(can("PRIEST", "INVTYPE_RANGEDRIGHT", 2, 19))
    assert.is_false(can("PRIEST", "INVTYPE_RANGED", 2, 2))
    assert.is_true(can("DRUID", "INVTYPE_RELIC", 4, 8))
    assert.is_false(can("SHAMAN", "INVTYPE_RELIC", 4, 8))
  end)
end)
