local ns = require("spec.grouploot.helpers.load")("GroupLoot/Tally.lua", "GroupLoot/Money.lua", "GroupLoot/View.lua")
local View = ns.View

local function plain(s)
  return s and (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function roll(over)
  local r = {
    link = "|Hitem:2244|h[Krol Blade]|h",
    name = "Krol Blade",
    quality = 4,
    count = 1,
    timeLeft = 42,
    duration = 60,
    players = { "Me", "Anna", "Bertil", "Cecilia", "David" },
    game = { Anna = "need", Bertil = "greed" },
    held = {},
    offered = true,
    price = 612000,
  }
  for k, v in pairs(over or {}) do
    r[k] = v
  end
  return r
end

local function states(view)
  local out = {}
  for i, b in ipairs(view.buttons) do
    out[i] = b.label .. ":" .. b.state
  end
  return out
end

describe("View", function()
  it("formats the time left", function()
    assert.equal("0:42", View.Time(41.2))
    assert.equal("1:05", View.Time(65))
    assert.equal("0:00", View.Time(-3))
  end)

  it("offers Main spec and Off spec when everyone runs LOLA (board: A roll)", function()
    local v = View.Build(roll())
    assert.same({ "Main spec:plain", "Off spec:plain", "Greed:plain", "Pass:plain" }, states(v))
    assert.equal("Market 61g 20s", plain(v.sub))
    assert.equal("0:42", v.time)
    assert.is_false(v.compact)
    assert.is_false(v.showHeld)
    assert.same({ need = 1, held = 0, de = 0, greed = 1, pass = 0, none = 3, total = 5 }, v.counts)
    assert.is_true(math.abs(v.fraction - 0.7) < 1e-9)
  end)

  it("shows Need and a disabled Off spec that names who lacks LOLA (board: Someone lacks LOLA)", function()
    local v = View.Build(roll({ offered = false, missing = { "Bertil", "David" }, bop = true }))
    assert.same({ "Need:plain", "Off spec:off", "Greed:plain", "Pass:plain" }, states(v))
    assert.equal("Binds when picked up", v.sub)
    assert.equal("Needs everyone in the group to run LOLA.", v.buttons[2].tip[1])
    assert.same({ "Missing it: %s", { "Bertil", "David" } }, v.buttons[2].tip[2])
  end)

  it("names who runs another version", function()
    local v = View.Build(roll({ offered = false, missing = {}, mismatched = { "Anna" } }))
    assert.same({ "On a different version of LOLA: %s", { "Anna" } }, v.buttons[2].tip[2])
  end)

  it("says Off spec agrees to the binding on a bind-on-pickup item", function()
    local v = View.Build(roll({ bop = true }))
    assert.equal(2, #v.buttons[2].tip)
  end)

  it("has no price line without a price, and none on a bind-on-pickup item", function()
    assert.is_nil(View.Build(roll({ price = false })).sub)
    assert.same({ key = "disenchant", label = "DE" }, View.Build(roll({ signal = "disenchant" })).signal)
    assert.is_nil(View.Build(roll({ signal = "hold" })).signal)
    assert.equal("Binds when picked up", View.Build(roll({ bop = true })).sub)
  end)

  it("prices a stack as a whole", function()
    local v = View.Build(roll({ count = 5, price = 2100 }))
    assert.equal("Market 1g 5s for 5", plain(v.sub))
    assert.equal(5, v.count)
  end)

  it("keeps the full card while an Off spec is held (board: Off spec, held)", function()
    local v = View.Build(roll({ mine = "os", held = { Me = true, Cecilia = true }, game = { Bertil = "greed" } }))
    assert.is_false(v.compact)
    assert.is_true(v.showHeld)
    assert.equal(2, v.counts.held)
    assert.equal("Off spec held: you Need it if nobody rolls main spec", v.status)
    assert.same({ "Main spec:plain", "Off spec:picked", "Greed:plain", "Pass:plain" }, states(v))
  end)

  it("shrinks to one line once you chose (board: After you chose)", function()
    local v = View.Build(roll({ mine = "greed" }))
    assert.is_true(v.compact)
    assert.equal("You: Greed", v.mine)
    assert.is_nil(v.buttons)
  end)

  it("shrinks once a held Off spec has rolled", function()
    local v = View.Build(roll({ mine = "os", resolved = true }))
    assert.is_true(v.compact)
    assert.equal("You: Off spec", v.mine)
  end)

  it("shows who won", function()
    local v =
      View.Build(roll({ mine = "os", resolved = true, result = { winner = "Cecilia", kind = "need", roll = 87 } }))
    assert.same(
      { text = "Won by %s with %s %d", winner = "Cecilia", kind = "need", label = "Need", roll = 87 },
      v.result
    )
    assert.equal("", v.time)
    assert.equal(0, v.fraction)
  end)

  it("shows that everyone passed, also when you never chose", function()
    local v = View.Build(roll({ result = { allPassed = true } }))
    assert.is_true(v.compact)
    assert.is_nil(v.mine)
    assert.equal("Everyone passed", v.result.text)
  end)

  it("disables what the game does not allow", function()
    local v = View.Build(roll({ canNeed = false, canGreed = false }))
    assert.same({ "Main spec:off", "Off spec:off", "Greed:off", "Pass:plain" }, states(v))
  end)
end)
