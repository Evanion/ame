-- Legacy: the Professions Legacy Tree perks read through a fake C_Traits (shaped as LegacyManager reads WoW Forever's),
-- and what they change: Master Chef's extra cooking results, Bartering's vendor prices, Working Overtime's skill-ups.
local addon = require("spec.helpers.addon")

describe("Legacy", function()
  local ns, Legacy

  before_each(function()
    ns = addon.load({ "Core/Init.lua", "Core/Crafting.lua", "Core/Leveling.lua", "Core/Legacy.lua" })
    Legacy = ns.Legacy
  end)

  -- the tree: Master Chef 3/5, Bartering 2/2, Working Overtime unspent, and a perk AME doesn't use
  local function traits()
    local nodes = {
      [1] = { activeRank = 3, activeEntry = { entryID = 11 }, entryIDs = { 11 } },
      [2] = { activeRank = 2, activeEntry = { entryID = 12 }, entryIDs = { 12 } },
      [3] = { activeRank = 0, entryIDs = { 13 } }, -- unspent: no active entry
      [4] = { activeRank = 1, activeEntry = { entryID = 14 }, entryIDs = { 14 } },
      [5] = { activeRank = 2, maxRanks = 3, activeEntry = { entryID = 15 }, entryIDs = { 15 } }, -- Performance Bonus
    }
    local spells = { [11] = 1225457, [12] = 1225459, [13] = 1225451, [14] = 99, [15] = 1225456 }
    return {
      GetConfigIDByTreeID = function(tree)
        return tree == 1187 and 7 or nil
      end,
      GetTreeNodes = function()
        return { 1, 2, 3, 4, 5 }
      end,
      GetNodeInfo = function(config, id)
        assert.equals(7, config)
        return nodes[id]
      end,
      GetEntryInfo = function(_, entryID)
        return { definitionID = entryID + 100 }
      end,
      GetDefinitionInfo = function(def)
        return { spellID = spells[def - 100] }
      end,
    }
  end

  it("reads the perks specced in the Professions tree, by their spells", function()
    assert.same({ chef = 3, overtime = 0, bartering = 2, favor = 2, favorMax = 3 }, Legacy.Read(traits(), 1187))
    assert.is_nil(Legacy.Read(traits(), 1188)) -- no such tree here
    assert.is_nil(Legacy.Read({}, 1187)) -- a flavour without C_Traits' calls
  end)

  -- Kke (on) knows the cooking recipe with Master Chef 1; Zakzu knows it at 4; Bella cooks nothing
  local function chars()
    local cooking = { learned = { [50] = true } }
    return {
      ["R:Kke"] = { professions = { [185] = cooking }, legacy = { chef = 1, bartering = 2, overtime = 5 } },
      ["R:Zakzu"] = { professions = { [185] = cooking }, legacy = { chef = 4 } },
      ["R:Bella"] = { legacy = { chef = 2 } },
    }
  end
  local stew = { id = 50, profession = 185, made = 1 }

  it("Master Chef: a cooking recipe makes 10% more a rank, at the rank of whoever cooks it", function()
    assert.equals(1.1, Legacy.Made(stew, chars(), "R:Kke")) -- the character you're on knows it
    assert.equals(1.4, Legacy.Made(stew, chars(), "R:Bella")) -- the best of the ones who do
    assert.equals(1.2, Legacy.Made({ id = 51, profession = 185, made = 1 }, chars(), "R:Bella")) -- nobody yet: you
    assert.equals(2, Legacy.Made({ id = 60, profession = 171, made = 2 }, chars(), "R:Zakzu")) -- not cooking
  end)

  it("Bartering: 5% off vendor prices a rank, for the character you're on", function()
    assert.equals(90, Legacy.VendorPrice(100, chars(), "R:Kke"))
    assert.equals(100, Legacy.VendorPrice(100, chars(), "R:Zakzu"))
    assert.is_nil(Legacy.VendorPrice(nil, chars(), "R:Kke"))
  end)

  it("Working Overtime: 4 points of skill-up chance a rank, from yellow to grey", function()
    local bonus = Legacy.ChanceBonus("R:Kke", chars())
    assert.equals(0.2, bonus)
    assert.equals(0, Legacy.ChanceBonus("R:Zakzu", chars()))
    local L = ns.Leveling
    assert.equals(1, L.Chance(20, 30, 60, bonus)) -- orange: always
    assert.near(0.7, L.Chance(45, 30, 60, bonus), 1e-9) -- 0.5 + 0.2
    assert.equals(1, L.Chance(32, 30, 60, bonus)) -- never more than always
    assert.equals(0, L.Chance(60, 30, 60, bonus)) -- grey: never
  end)

  it("the crafting math counts the extra results a craft makes", function()
    local craft = ns.Crafting.New({
      market = function(id)
        return ({ [1] = { market = 100, avg30 = 100 }, [2] = { market = 300, avg30 = 300 } })[id]
      end,
      cut = 0,
      made = function(recipe)
        return Legacy.Made(recipe, chars(), "R:Zakzu")
      end,
    })
    local e = craft:Evaluate({ id = 50, profession = 185, product = 2, made = 1, reagents = { { 1, 1 } } })
    assert.equals(1.4, e.made)
    assert.near(300 * 1.4 - 100, e.profit, 1e-6)
  end)
end)
