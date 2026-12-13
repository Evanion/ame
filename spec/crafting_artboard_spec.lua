-- The pure parts behind the Crafting pages: professions not recorded yet, the leveling path as a queue, and what
-- making a part saves in the craft queue's plan.

describe("crafting artboard: pure parts", function()
  local ns

  before_each(function()
    ns = { Events = { On = function() end, Fire = function() end } }
    _G.AME_DB = _G.AME_DB or {}
    local load = function(path)
      assert(loadfile(path))("AzerothMercantileExchange", ns)
    end
    load("Core/Professions.lua")
    load("Core/Leveling.lua")
    load("Core/CraftQueue.lua")
  end)

  it("Professions.Unrecorded: spellbook professions not opened yet, and characters with nothing recorded", function()
    local chars = {
      ["R:Tyken"] = {
        professions = { [171] = { name = "Alchemy", skill = 300, max = 300 } },
        spellbook = {
          { name = "Alchemy", skillLine = 171, skill = 300, max = 300 },
          { name = "Herbalism", skillLine = 182, skill = 300, max = 300 },
          { name = "Tailoring", skillLine = 197, skill = 120, max = 150 },
        },
      },
    }
    local out = ns.Professions.Unrecorded(chars, { "R:Tyken", "R:Evanion" }, { [182] = true })
    assert.are.equal(3, #out)
    assert.are.same({ "R:Evanion", true }, { out[1].key, out[1].none })
    assert.are.equal("Herbalism", out[2].name)
    assert.is_true(out[2].noWindow) -- nothing to open: its skill is all there is
    assert.are.equal("Tailoring", out[3].name)
    assert.is_false(out[3].noWindow)
    assert.are.equal(120, out[3].skill)
  end)

  it("Leveling.QueueList: the path's crafts in order, a recipe two steps use once", function()
    local a, b = { recipe = { id = 10 } }, { recipe = { id = 20 } }
    local plan = {
      steps = {
        { entry = a, crafts = 5 },
        { train = "Expert" },
        { entry = b, crafts = 3 },
        { entry = a, crafts = 2 },
        { entry = b, crafts = 0 },
      },
    }
    assert.are.same({ { recipe = 10, count = 7 }, { recipe = 20, count = 3 } }, ns.Leveling.QueueList(plan))
    assert.are.same({}, ns.Leveling.QueueList(nil))
  end)

  it("CraftQueue.Plan: a part made rather than bought says what making all of it saves", function()
    local recipes = {
      [1] = { id = 1, product = 100, made = 1, reagents = { { 200, 2 } } }, -- the gauntlet from 2 bars
      [2] = { id = 2, product = 200, made = 1, reagents = { { 300, 1 } } }, -- a bar from 1 ore
    }
    local craft = {
      Price = function(_, id)
        return ({ [100] = 5000, [200] = 300, [300] = 100 })[id]
      end,
      CraftCost = function(_, r)
        return r.id == 2 and 100 or 600
      end,
      Evaluate = function()
        return { profit = 1000 }
      end,
    }
    local plan = ns.CraftQueue.Plan({ items = { { recipe = 1, count = 2 } } }, {
      recipe = function(id)
        return recipes[id]
      end,
      producers = function(id)
        return id == 200 and { { recipe = 2, crafters = { "R:Me" } } } or {}
      end,
      me = "R:Me",
      craft = craft,
    })
    local part
    for _, s in ipairs(plan.steps) do
      part = part or (s.part and s)
    end
    assert.is_not_nil(part)
    assert.are.equal(4, part.made)
    assert.are.equal(200, part.saves) -- a bar: 300 bought, 100 made
    assert.are.equal(800, part.saved)
  end)
end)
