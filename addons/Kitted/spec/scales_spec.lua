local load = require("spec.helpers.load")

describe("Pawn strings", function()
  local ns = load({ "Core/Stats.lua", "Core/Pawn.lua", "Core/Scales.lua" })
  local RESTO = '( Pawn: v1: "Resto Druid Forever P1": Healing=1, Spirit=1.4, SpellCritRating=12, '
    .. "SpellHasteRating=10, HasteRating=10, Mp5=0.9, Intellect=0.45, Stamina=0.2 )"

  it("reads a scale: its name and each weight, under Kitted's stat names", function()
    local scale, unknown = ns.Pawn.Parse(RESTO)
    assert.equals("Resto Druid Forever P1", scale.name)
    local w = scale.weights
    assert.same({ 1, 1.4, 0.9, 0.45, 0.2 }, { w.healing, w.spirit, w.mp5, w.intellect, w.stamina })
    -- crit and haste are per 1% in Pawn, per rating point in Kitted: 14 crit rating and 10 haste rating are 1%
    assert.near(12 / 14, w.crit, 1e-9)
    assert.near(1, w.haste, 1e-9)
    assert.same({}, unknown)
  end)

  it("counts melee-only crit for attack power scales, not for healers", function()
    local resto = ns.Pawn.Parse(RESTO)
    local cat = ns.Pawn.Parse('( Pawn: v1: "Cat": Ap=1, CritRating=28 )')
    assert.equals(0, ns.Scales.Score(resto, { meleeCrit = 14 }))
    assert.near(28, ns.Scales.Score(cat, { meleeCrit = 14 }), 1e-9)
  end)

  it("weighs an item's 2% crit (28 rating) as 2 times the Pawn weight", function()
    local scale = ns.Pawn.Parse(RESTO)
    assert.near(24, ns.Scales.Score(scale, { crit = 28 }), 1e-9)
  end)

  it("lists what it cannot read, and keeps the rest", function()
    local scale, unknown = ns.Pawn.Parse('( Pawn: v1: "Bear": Class=Druid, Stamina=1, IsSword=X, Sockets=3 )')
    assert.equals("Druid", scale.class)
    assert.same({ stamina = 1 }, scale.weights)
    assert.same({ "IsSword=X", "Sockets=3" }, unknown)
  end)

  it("refuses text that is not a scale string", function()
    assert.is_nil((ns.Pawn.Parse("Healing=1")))
    assert.is_nil((ns.Pawn.Parse(nil)))
  end)

  it("writes a scale that reads back the same", function()
    local scale = ns.Pawn.Parse(RESTO)
    local text = ns.Pawn.Format(scale)
    assert.equals(
      '( Pawn: v1: "Resto Druid Forever P1": CritRating=12, HasteRating=10, Spirit=1.4, Healing=1, Mp5=0.9, '
        .. "Intellect=0.45, Stamina=0.2 )",
      text
    )
    assert.same(scale.weights, ns.Pawn.Parse(text).weights)
  end)
end)

describe("Scales", function()
  local ns = load({ "Core/Stats.lua", "Core/Pawn.lua", "Core/Scales.lua" })

  it("ships the Restoration druid default", function()
    local scale = ns.Scales.Default(4)
    assert.equals("Resto Druid Forever P1", scale.name)
    assert.equals(4, scale.specId)
    assert.equals(1.4, scale.weights.spirit)
    scale.weights.spirit = 2 -- a copy: editing it leaves the default alone
    assert.equals(1.4, ns.Scales.Default(4).weights.spirit)
  end)

  it("scores an item's data stats", function()
    local scale = ns.Scales.Default(4)
    -- WoWSims numbers: 3 intellect, 4 healing, 13 spirit
    local stats = ns.Stats.FromData({ [3] = 10, [4] = 22, [13] = 8 })
    assert.near(10 * 0.45 + 22 * 1 + 8 * 1.4, ns.Scales.Score(scale, stats), 1e-9)
  end)

  it("has a name and class for every spec a loadout can name", function()
    for _, spec in pairs(ns.Scales.SPECS) do
      assert.is_string(spec.class)
      assert.is_string(spec.name)
    end
  end)
end)

describe("Talents", function()
  local ns = load({ "Core/Init.lua", "Core/Stats.lua", "Core/Scales.lua", "Core/Procs.lua", "Core/Talents.lua" })
  local T = ns.Talents
  local scale = { name = "Resto", weights = { healing = 1, spirit = 1.4 } }

  it("add nothing without a talent that weighs", function()
    assert.equals(scale, T.Apply(scale, {}))
  end)

  it("make spirit worth healing with Bloom, less with Nature's Splendor's longer HoTs", function()
    local bloom = T.Apply(scale, { [T.BLOOM] = 1 })
    local both = T.Apply(scale, { [T.BLOOM] = 1, [T.SPLENDOR] = 1 })
    assert.near(1.4 + 0.952, bloom.weights.spirit, 0.01)
    assert.near(1.4 + 0.759, both.weights.spirit, 0.01)
    assert.equals(1.4, scale.weights.spirit) -- the scale itself stays as it is
    assert.equals(
      "Your Secondary talents and race: Spirit +0.76 (Bloom, with Nature's Splendor's longer HoTs). "
        .. "The weights above are without them.",
      T.Text(both.talents, "Secondary", function()
        return "Spirit"
      end)
    )
  end)

  it("multiply a stat whose total they raise, after the stats it adds from", function()
    local druid = { specId = 4, weights = { healing = 1, intellect = 0.45, spirit = 1.4 } }
    local s = T.Apply(druid, { [17003] = 5, [1223242] = 2, [1309631] = 3 }, "Human")
    -- Natural Instinct: 25% of intellect as healing, then Heart of the Wild's +10% intellect
    assert.near((0.45 + 0.25) * 1.1, s.weights.intellect, 0.001)
    -- Living Spirit 15% and the Human Spirit 10%
    assert.near(1.4 * 1.15 * 1.1, s.weights.spirit, 0.001)
    assert.equals(0.45, druid.weights.intellect)
  end)

  it("count a talent's ranks and a spec-only effect", function()
    local s = T.Apply({ specId = 4, weights = { intellect = 1, stamina = 1 } }, { [17003] = 2 })
    assert.near(1.04, s.weights.intellect, 0.001)
    assert.equals(1, s.weights.stamina) -- bear form's stamina is not a resto druid's
    local bear = T.Apply({ specId = 3, weights = { stamina = 1 } }, { [17003] = true })
    assert.near(1.2, bear.weights.stamina, 0.001)
  end)

  it("lower the hit cap by talents and race, and add attack power from intellect", function()
    local hunter = { specId = 5, weights = { rangedAttackPower = 1, intellect = 0 } }
    local s = T.Apply(hunter, { [1223984] = 5 }, "Dwarf")
    assert.near(1, s.weights.intellect, 0.001)
    assert.equals(70, ns.Scales.Caps(s).hit)
    local mage = T.Apply({ specId = 6, weights = { spellDamage = 1 } }, { [29438] = 3 })
    assert.equals(110, ns.Scales.Caps(mage).hit)
    assert.equals(170, ns.Scales.CAPS[6].hit) -- the spec's own caps stay as they are
    assert.truthy(T.Text(mage.talents, "Primary", function(stat)
      return stat
    end):find("hit cap \226\136\1466%% %(Precision%)"))
  end)
end)
