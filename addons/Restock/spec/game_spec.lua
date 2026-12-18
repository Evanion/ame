local game = require("spec.helpers.game")

local ARCANE, RUNE, FEATHER, POTION = 17020, 17032, 17056, 13444

local function list(ns, ...)
  for _, e in ipairs({ ... }) do
    table.insert(ns.char.items, ns.Stock.Clean(e))
  end
end

describe("at a vendor", function()
  local ns
  before_each(function()
    game.setup({ money = 100000, stack = { [RUNE] = 10 }, bags = { [0] = { size = 16, { id = ARCANE, count = 3 } } } })
    ns = game.load()
    list(ns, { id = ARCANE, keep = 20 }, { id = RUNE, keep = 15 }, { id = POTION, keep = 5 })
    game.merchant = { { id = 1, price = 5 }, { id = ARCANE, price = 100 }, { id = RUNE, price = 2000 } }
  end)

  it("buys what is short up to keep and says what it cost", function()
    game.fire("MERCHANT_SHOW")
    game.advance(10)
    assert.equal(20, game.count(ARCANE))
    assert.equal(15, game.count(RUNE))
    assert.equal(0, game.count(POTION))
    assert.same({ { id = ARCANE, units = 17 }, { id = RUNE, units = 10 }, { id = RUNE, units = 5 } }, game.bought)
    assert.same({ "Restock: bought 17 × [Item 17020], 15 × [Item 17032] for 3g 17s." }, game.said())
    assert.equal(100, ns.db.prices[ARCANE])
  end)

  it("buys nothing when everything is stocked, and nothing twice", function()
    game.give(ARCANE, 17)
    game.give(RUNE, 15)
    game.fire("MERCHANT_SHOW")
    game.advance(10)
    game.fire("MERCHANT_CLOSED")
    assert.same({}, game.bought)
    assert.same({}, game.chat)
  end)

  it("buys once when the bags change for another reason before the purchase arrives", function()
    game.lag = 0.6
    game.fire("MERCHANT_SHOW")
    game.fire("BAG_UPDATE_DELAYED") -- something else moved in the bags
    game.advance(0.3)
    game.fire("BAG_UPDATE_DELAYED")
    game.advance(20)
    assert.equal(20, game.count(ARCANE))
    assert.equal(15, game.count(RUNE))
    assert.equal(3, #game.bought)
    assert.same({ "Restock: bought 17 × [Item 17020], 15 × [Item 17032] for 3g 17s." }, game.said())
  end)

  it("never sends an order twice: what the vendor refused is reported, not bought again", function()
    game.busy = 1
    game.fire("MERCHANT_SHOW")
    game.advance(30)
    assert.equal(3, game.count(ARCANE))
    assert.equal(15, game.count(RUNE))
    assert.equal(3, #game.bought)
    assert.same({
      "Restock: bought 15 × [Item 17032] for 3g: the vendor did not sell the rest. Open it again for what is missing.",
    }, game.said())
  end)

  it("waits for the vendor's item data before it buys", function()
    game.names[RUNE] = false -- not loaded: the max stack reads 1
    game.fire("MERCHANT_SHOW")
    game.advance(10)
    assert.same({ id = RUNE, units = 10 }, game.bought[2])
    assert.equal(15, game.count(RUNE))
  end)

  it("buys as far as the gold goes and says so", function()
    game.money = 1700 + 4500
    game.fire("MERCHANT_SHOW")
    game.advance(10)
    assert.equal(20, game.count(ARCANE))
    assert.equal(2, game.count(RUNE))
    assert.same(
      { "Restock: bought 17 × [Item 17020], 2 of 15 × [Item 17032] for 57s: not enough gold for the rest." },
      game.said()
    )
  end)

  it("stops when the vendor closes", function()
    game.fire("MERCHANT_SHOW")
    game.fire("MERCHANT_CLOSED")
    game.advance(10)
    assert.equal(1, #game.bought) -- the call already sent
    assert.equal(0, game.count(RUNE))
  end)

  it("asks first when buying without asking is off", function()
    ns.db.settings.autoBuy = false
    game.fire("MERCHANT_SHOW")
    game.advance(5)
    assert.same({}, game.bought)
    assert.is_true(ns.BuyBox.frame:IsShown())
    ns.BuyBox.renderer.ctx:Dispatch("buy")
    game.advance(10)
    assert.equal(20, game.count(ARCANE))
    assert.is_false(ns.BuyBox.frame:IsShown())
  end)
end)

describe("at the bank", function()
  local ns
  local function setup(bags, bank)
    game.setup({ stack = { [POTION] = 5 }, bags = { [0] = bags, [6] = bank } })
    ns = game.load()
    list(ns, { id = FEATHER, keep = 20 }, { id = POTION, keep = 10 }, { id = ARCANE, keep = 20, bank = false })
  end

  it("takes what is short, splitting a stack when part of it is enough", function()
    setup({ size = 16, { id = FEATHER, count = 14 }, { id = POTION, count = 2 } }, {
      size = 48,
      { id = FEATHER, count = 20 },
      { id = POTION, count = 5 },
      { id = POTION, count = 5 },
      { id = ARCANE, count = 20 },
    })
    game.fire("BANKFRAME_OPENED")
    game.advance(10)
    assert.equal(20, game.count(FEATHER))
    assert.equal(14, game.count(FEATHER, 6, 6))
    assert.equal(10, game.count(POTION))
    assert.equal(2, game.count(POTION, 6, 6))
    assert.equal(0, game.count(ARCANE))
    assert.same({ "Restock: took 6 × [Item 17056], 8 × [Item 13444] from the bank." }, game.said())
    assert.is_nil(game.cursor)
  end)

  it("stops when the bags are full and says so", function()
    setup({ size = 2, { id = 1, count = 1 } }, { size = 48, { id = FEATHER, count = 20 }, { id = POTION, count = 5 } })
    game.fire("BANKFRAME_OPENED")
    game.advance(10)
    assert.equal(20, game.count(FEATHER))
    assert.equal(0, game.count(POTION))
    assert.same({ "Restock: took 20 × [Item 17056] from the bank: your bags are full." }, game.said())
  end)

  it("leaves the bank alone when the setting is off", function()
    setup({ size = 16 }, { size = 48, { id = FEATHER, count = 20 } })
    ns.db.settings.autoBank = false
    game.fire("BANKFRAME_OPENED")
    game.advance(10)
    assert.equal(0, game.count(FEATHER))
  end)
end)

describe("in a capital", function()
  local ns
  before_each(function()
    game.setup({ bags = { [0] = { size = 16, { id = ARCANE, count = 3 } } } })
    ns = game.load()
    list(
      ns,
      { id = ARCANE, keep = 20, low = 5 },
      { id = RUNE, keep = 5, low = 2 },
      { id = FEATHER, keep = 20, low = 0 }
    )
  end)

  it("says what is low once per visit", function()
    game.map = 1454
    game.fire("ZONE_CHANGED_NEW_AREA")
    game.advance(5)
    assert.same(
      { "Restock: low on [Item 17032] 0/5, [Item 17020] 3/20. A vendor or your bank can fill them." },
      game.said()
    )
    assert.equal(1, #game.notices)
    game.fire("ZONE_CHANGED_NEW_AREA") -- still inside
    game.advance(5)
    assert.equal(1, #game.chat)
    game.map = 1411
    game.fire("ZONE_CHANGED_NEW_AREA")
    game.map = 1454
    game.fire("ZONE_CHANGED_NEW_AREA")
    game.advance(5)
    assert.equal(2, #game.chat)
  end)

  it("is quiet outside capitals, with nothing low, or with the setting off", function()
    game.fire("ZONE_CHANGED_NEW_AREA")
    game.advance(5)
    assert.same({}, game.chat)
    ns.db.settings.warnCapital = false
    game.map = 1454
    game.fire("ZONE_CHANGED_NEW_AREA")
    game.advance(5)
    assert.same({}, game.chat)
  end)

  it("counts a login inside a capital as entering", function()
    game.map = 1453
    game.fire("PLAYER_ENTERING_WORLD")
    game.advance(5)
    assert.equal(1, #game.chat)
  end)
end)

describe("the layouts", function()
  local ns
  before_each(function()
    game.setup({ bags = { [0] = { size = 16, { id = ARCANE, count = 3 }, { id = POTION, count = 4 } } } })
    ns = game.load()
    list(ns, { id = ARCANE, keep = 20, low = 5 }, { id = RUNE, keep = 5, low = 2, buy = false })
    ns.db.prices[ARCANE] = 100
  end)

  it("are valid trees", function()
    assert.same({}, ns.Layout.Validate(ns.Window.Tree(ns.Window.State())))
    ns.char.items = {}
    assert.same({}, ns.Layout.Validate(ns.Window.Tree(ns.Window.State())))
    local rows, total = ns.Stock.Purchases(
      { ns.Stock.Entry(ARCANE, 20), ns.Stock.Entry(RUNE, 23) },
      {},
      { { index = 1, id = ARCANE, price = 100, stack = 1 }, { index = 2, id = RUNE, price = 50, stack = 5 } },
      1e9
    )
    assert.same({}, ns.Layout.Validate(ns.BuyBox.Tree(rows, total)))
    assert.same({}, ns.Layout.Validate(ns.Picker.Tree(ns.Picker:Items(), 0)))
    assert.same({}, ns.Layout.Validate(ns.Picker.Tree({}, 0)))
  end)

  it("the window shows what is carried, what is low and what filling up costs", function()
    local state = ns.Window.State()
    assert.equal(2, state.total)
    assert.truthy(state.rows[1].haveText:find("3|r"))
    assert.truthy(state.left:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find("2 low · 2 short of Keep", 1, true))
    assert.truthy(state.right:find("17", 1, true)) -- 17 x 1s; the rune has buy off
    ns.Window:Show()
    assert.equal(ns.Window.Height(2), ns.Window.frame:GetHeight())
  end)

  it("the window scrolls a long list and keeps the offset in range", function()
    local items = {}
    for i = 1, 20 do
      items[i] = ns.Stock.Entry(i, 5)
    end
    local state = ns.Window.Build(items, {}, ns.db.settings, {}, 99)
    assert.equal(8, state.offset)
    assert.equal(12, #state.rows)
    assert.equal(9, state.rows[1].id)
    assert.equal(0, ns.Window.Build(items, {}, ns.db.settings, {}, -3).offset)
  end)

  it("the list changes through the window's actions", function()
    ns.Window:Show()
    local ctx = ns.Window.ctx
    ctx:Dispatch("add", { item = POTION })
    assert.equal(4, ns.Stock.Find(ns.char.items, POTION).keep) -- what the bags hold
    ctx:Dispatch("add", { item = POTION })
    assert.equal(3, #ns.char.items)
    assert.truthy(game.said()[1]:find("is on your list already", 1, true))
    ctx:Dispatch("keep", { payload = POTION, text = "12" })
    assert.same({ 12, 3 }, { ns.char.items[3].keep, ns.char.items[3].low }) -- low follows keep until it is set
    ctx:Dispatch("low", { payload = POTION, text = "6" })
    ctx:Dispatch("keep", { payload = POTION, text = "20" })
    assert.same({ 20, 6 }, { ns.char.items[3].keep, ns.char.items[3].low })
    ctx:Dispatch("buy", { payload = POTION, checked = false })
    assert.is_false(ns.char.items[3].buy)
    ctx:Dispatch("setting", { payload = "minimap", checked = false })
    assert.is_true(ns.db.settings.minimap.hide)
    ctx:Dispatch("remove", POTION)
    assert.equal(2, #ns.char.items)
  end)
end)

describe("saved data", function()
  it("gets its defaults, and drops entries that are broken or doubled", function()
    game.setup()
    _G.RestockDB = { probe = { 1 }, settings = { autoBuy = false } }
    _G.RestockCharDB = { items = { { id = 5, keep = 3 }, "junk", { keep = 2 }, { id = 5, keep = 9 } } }
    local ns = game.load()
    assert.is_nil(ns.db.probe)
    assert.is_false(ns.db.settings.autoBuy)
    assert.is_true(ns.db.settings.autoBank)
    assert.same({ { id = 5, keep = 3, low = 1, buy = true, bank = true } }, ns.char.items)
  end)
end)
