local ns = require("spec.grouploot.helpers.load")("GroupLoot/Tally.lua")
local Tally = ns.Tally

describe("Tally", function()
  local players = { "Anna", "Bertil", "Cecilia", "David", "Erik" }

  it("counts everyone as waiting before anything happens", function()
    local counts = Tally.Count(players, {}, {})
    assert.same({ need = 0, held = 0, de = 0, greed = 0, pass = 0, none = 5, total = 5 }, counts)
  end)

  it("counts what the game reports and what LOLA was told", function()
    local counts, names = Tally.Count(players, { Anna = "need", Bertil = "greed", David = "pass" }, { Cecilia = true })
    assert.same({ need = 1, held = 1, de = 0, greed = 1, pass = 1, none = 1, total = 5 }, counts)
    assert.same({ "Cecilia" }, names.held)
    assert.same({ "Erik" }, names.none)
  end)

  it("lets the game's word win over a held Off spec", function()
    assert.equal("need", Tally.State("Cecilia", { Cecilia = "need" }, { Cecilia = true }))
    assert.equal("pass", Tally.State("Cecilia", { Cecilia = "pass" }, { Cecilia = true }))
  end)

  it("always sums to the number of eligible players", function()
    local counts = Tally.Count(players, { Anna = "need", Zed = "need", Erik = "bogus" }, { Zed = true, Bertil = true })
    assert.equal(5, counts.need + counts.held + counts.greed + counts.pass + counts.none)
    assert.equal(1, counts.need)
    assert.equal(1, counts.held)
  end)

  it("keeps names in the order given", function()
    local _, names = Tally.Count(players, { Erik = "greed", Anna = "greed" }, {})
    assert.same({ "Anna", "Erik" }, names.greed)
  end)
end)
