-- The Scales tab's suggestions: picks that no longer fit the talents, and copies of a scale Kitted has changed.
local load = require("spec.helpers.load")

describe("Suggest", function()
  local ns = load({ "Core/Suggest.lua" })
  local Suggest = ns.Suggest
  local NAMES = { [1] = "Balance", [2] = "Feral (cat)", [3] = "Feral (bear)", [6] = "Mage" }
  local function name(spec)
    return NAMES[spec] or "?"
  end
  local function u(fields)
    local t = { key = "group:1", who = "Primary", points = { 9, 32, 10 }, treeName = "Feral" }
    for k, v in pairs(fields) do
      t[k] = v
    end
    return t
  end

  it("suggests the talents' spec over a pick that no longer fits", function()
    local s = Suggest.Spec(u({ spec = 1, pickedSpec = 1, guess = 2 }), name)
    assert.are.equal("Primary is mostly Feral (9/32/10), but it is scored as Balance.", s.text)
    assert.are.same({ key = "group:1", spec = 2 }, s.apply)
    assert.is_nil(Suggest.Spec(u({ pickedSpec = 3, guess = 2 }), name)) -- cat and bear share a tree
    assert.is_nil(Suggest.Spec(u({ guess = 2 }), name)) -- nothing picked: Kitted follows the talents already
  end)

  it("suggests the tree's scale over another tree's, or another spec's", function()
    local byTree = { "kitted:6:arcane", "kitted:6:fire", "kitted:6:frost" }
    local fire = u({ spec = 6, pickedScale = "kitted:6:fire", treeName = "Frost", points = { 10, 0, 41 } })
    local s = Suggest.Tree(fire, "kitted:6:frost", "Frost", "Fire", 6, byTree)
    assert.are.same({ key = "group:1", scale = "kitted:6:frost" }, s.apply)
    assert.are.equal("Use Frost", s.label)
    assert.is_nil(Suggest.Tree(u({ spec = 6, pickedScale = "own:Mine" }), "kitted:6:frost", "Frost", "Mine", 6, byTree))
    assert.is_nil(Suggest.Tree(u({ spec = 6, pickedScale = "wowsims:mage/x" }), "kitted:6:frost", "F", "X", 6, byTree))
    assert.truthy(Suggest.Tree(u({ spec = 6, pickedScale = "wowsims:war" }), "kitted:6:frost", "F", "W", 16, byTree))
  end)

  it("suggests an update to a copy whose scale changed, keeping the player's own changes", function()
    local own = { weights = { hit = 2, crit = 1.5 }, base = { hit = 1, crit = 1 } }
    local default = { name = "Kitted Fury", weights = { hit = 3, crit = 1 } }
    local s = Suggest.Update("Fury, my weights", own, default, function(stat, w, valueOnly)
      return valueOnly and tostring(w) or (stat .. " " .. w)
    end)
    assert.are.equal(
      "Fury, my weights: Kitted Fury changed since you copied it (hit 1 \226\134\146 3). Your own changes stay.",
      s.text
    )
    assert.are.same({ hit = 4, crit = 1.5 }, Suggest.Merge(own.weights, own.base, default.weights))
    own.base = { hit = 3, crit = 1 }
    assert.is_nil(Suggest.Update("Fury, my weights", own, default, tostring))
  end)
end)
