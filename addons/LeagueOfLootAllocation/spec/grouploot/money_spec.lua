local ns = require("spec.grouploot.helpers.load")("GroupLoot/Money.lua")

local function plain(s)
  return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

describe("Money", function()
  it("leaves zero units out", function()
    assert.equal("61g 20s", plain(ns.Money(612000)))
    assert.equal("12g", plain(ns.Money(120000)))
    assert.equal("85s", plain(ns.Money(8500)))
    assert.equal("2s 10c", plain(ns.Money(210)))
    assert.equal("5c", plain(ns.Money(5)))
    assert.equal("0c", plain(ns.Money(0)))
  end)

  it("drops silver from 1,000 gold up", function()
    assert.equal("1,235g", plain(ns.Money(12345678)))
  end)

  it("colours each unit as its coin", function()
    assert.equal("|cffffd1001g|r |cffc7c7cf5s|r", ns.Money(10500))
  end)

  it("has nothing to say about no price", function()
    assert.is_nil(ns.Money(nil))
  end)
end)
