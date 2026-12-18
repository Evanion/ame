local ns = require("spec.grouploot.helpers.load")("GroupLoot/Decide.lua")
local Decide = ns.Decide

describe("Decide.Held", function()
  it("passes at once when anyone rolled main spec", function()
    assert.equal("pass", Decide.Held({ "none", "need", "none" }, 50))
    assert.equal("pass", Decide.Held({ "need" }, 1))
  end)

  it("rolls Need when everyone else has chosen and nobody needs it", function()
    assert.equal("need", Decide.Held({ "greed", "pass", "held" }, 50))
  end)

  it("does not wait for someone who is offline", function()
    assert.equal("need", Decide.Held({ "greed", "offline" }, 50))
  end)

  it("waits while someone is undecided and there is time", function()
    assert.equal("wait", Decide.Held({ "greed", "none", "held" }, 2.1))
  end)

  it("rolls Need at the deadline when nobody took it for main spec", function()
    assert.equal("need", Decide.Held({ "greed", "none" }, 2))
    assert.equal("need", Decide.Held({ "none" }, 0.3))
  end)

  it("takes a longer deadline", function()
    assert.equal("need", Decide.Held({ "none" }, 9, 10))
    assert.equal("wait", Decide.Held({ "none" }, 11, 10))
  end)

  it("rolls Need when alone on the roll", function()
    assert.equal("need", Decide.Held({}, 50))
  end)
end)

describe("Decide.Offered", function()
  local eligible = { "Me", "Anna", "Bertil" }

  it("offers Off spec when every other player is a peer on our protocol", function()
    assert.is_true((Decide.Offered(eligible, "Me", { Anna = 1, Bertil = 1 }, 1)))
  end)

  it("does not need a hello from myself", function()
    assert.is_true((Decide.Offered({ "Me" }, "Me", {}, 1)))
  end)

  it("names who lacks LOLA", function()
    local ok, missing, mismatched = Decide.Offered(eligible, "Me", { Anna = 1 }, 1)
    assert.is_false(ok)
    assert.same({ "Bertil" }, missing)
    assert.same({}, mismatched)
  end)

  it("names who runs another protocol", function()
    local ok, missing, mismatched = Decide.Offered(eligible, "Me", { Anna = 2, Bertil = 1 }, 1)
    assert.is_false(ok)
    assert.same({}, missing)
    assert.same({ "Anna" }, mismatched)
  end)

  it("ignores peers who are not eligible for the roll", function()
    assert.is_true((Decide.Offered({ "Me", "Anna" }, "Me", { Anna = 1, Zed = 7 }, 1)))
  end)
end)
