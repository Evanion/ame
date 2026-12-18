local Stock = dofile("Core/Stock.lua")

local function entry(id, keep, low, buy, bank)
  return Stock.Clean({ id = id, keep = keep, low = low, buy = buy, bank = bank })
end

describe("Stock: entries", function()
  it("starts low at a quarter of keep, rounded up", function()
    assert.equal(5, Stock.Entry(1, 20).low)
    assert.equal(2, Stock.Entry(1, 5).low)
    assert.equal(1, Stock.Entry(1, 1).low)
  end)

  it("keeps numbers whole and sane", function()
    local e = Stock.Clean({ id = 1, keep = "12.4", low = 40 })
    assert.equal(12, e.keep)
    assert.equal(12, e.low) -- never over keep
    assert.equal(1, Stock.Clean({ id = 1, keep = 0 }).keep)
    assert.equal(0, Stock.Clean({ id = 1, keep = 5, low = -3 }).low)
    assert.is_true(e.buy and e.bank)
    assert.is_false(Stock.Clean({ id = 1, keep = 1, buy = false }).buy)
  end)

  it("counts what is short and what is low from the bags", function()
    local e = entry(1, 20, 5)
    assert.equal(17, Stock.Short(e, { [1] = 3 }))
    assert.equal(0, Stock.Short(e, { [1] = 25 }))
    assert.equal(20, Stock.Short(e, {}))
    assert.is_true(Stock.IsLow(e, { [1] = 4 }))
    assert.is_false(Stock.IsLow(e, { [1] = 5 }))
    assert.is_false(Stock.IsLow(entry(2, 5, 0), {})) -- low 0 never warns
  end)

  it("lists what is low, the emptiest first", function()
    local list = { entry(1, 20, 5), entry(2, 5, 2), entry(3, 10, 3), entry(4, 10, 3) }
    local low = Stock.Low(list, { [1] = 3, [2] = 0, [3] = 9, [4] = 1 })
    assert.same({ 2, 4, 1 }, { low[1].entry.id, low[2].entry.id, low[3].entry.id })
    assert.equal(3, low[3].have)
  end)
end)

describe("Stock.Purchases", function()
  local function offer(index, id, price, stack, available, maxStack)
    return {
      index = index,
      id = id,
      price = price,
      stack = stack or 1,
      available = available or -1,
      maxStack = maxStack,
    }
  end

  it("buys up to keep what the vendor sells", function()
    local rows, total = Stock.Purchases(
      { entry(1, 20, 5), entry(2, 5, 2), entry(3, 9, 1) },
      { [1] = 3 },
      { offer(4, 1, 100, 1, -1, 20), offer(7, 2, 2000, 1, -1, 10) },
      1e9
    )
    assert.equal(2, #rows)
    assert.same({ 1, 4, 17, 1700 }, { rows[1].id, rows[1].index, rows[1].units, rows[1].cost })
    assert.same({ 17 }, rows[1].calls)
    assert.equal(5, rows[2].units)
    assert.equal(11700, total)
  end)

  it("skips full items, items with buy off and goods that cost no gold", function()
    local rows = Stock.Purchases(
      { entry(1, 20, 5), entry(2, 5, 2, false), entry(3, 5, 1) },
      { [1] = 20 },
      { offer(1, 1, 100), offer(2, 2, 100), offer(3, 3, 0) },
      1e9
    )
    assert.same({}, rows)
  end)

  it("buys the fewest bundles that reach keep", function()
    local rows = Stock.Purchases({ entry(1, 23, 5) }, {}, { offer(1, 1, 50, 5, -1, 20) }, 1e9)
    assert.equal(25, rows[1].units)
    assert.equal(5, rows[1].bundles)
    assert.equal(250, rows[1].cost)
    assert.same({ 20, 5 }, rows[1].calls)
  end)

  it("splits a purchase into calls of at most the vendor's stack", function()
    local rows = Stock.Purchases({ entry(1, 45, 5) }, {}, { offer(1, 1, 10, 1, -1, 20) }, 1e9)
    assert.same({ 20, 20, 5 }, rows[1].calls)
    rows = Stock.Purchases({ entry(1, 3, 1) }, {}, { offer(1, 1, 10, 1, -1, 1) }, 1e9)
    assert.same({ 1, 1, 1 }, rows[1].calls)
  end)

  it("stops at a limited stock", function()
    local rows = Stock.Purchases({ entry(1, 10, 2) }, {}, { offer(1, 1, 10, 1, 3, 20) }, 1e9)
    assert.equal(3, rows[1].units)
    assert.equal("stock", rows[1].partial)
  end)

  it("buys as far as the gold goes, in list order", function()
    local rows, total = Stock.Purchases(
      { entry(1, 5, 1), entry(2, 5, 1), entry(3, 5, 1) },
      {},
      { offer(1, 1, 100), offer(2, 2, 100), offer(3, 3, 100) },
      750
    )
    assert.equal(5, rows[1].units)
    assert.is_nil(rows[1].partial)
    assert.equal(2, rows[2].units)
    assert.equal("gold", rows[2].partial)
    assert.equal(0, rows[3].units)
    assert.equal("gold", rows[3].partial)
    assert.equal(700, total)
  end)
end)

describe("Stock.Withdrawals", function()
  local function slot(id, bag, s, count)
    return { id = id, bag = bag, slot = s, count = count }
  end

  it("takes what is short, the smallest stacks first, splitting the last", function()
    local moves, rows = Stock.Withdrawals(
      { entry(1, 20, 5) },
      { [1] = 8 },
      { slot(1, 6, 1, 20), slot(1, 6, 2, 4), slot(1, 7, 1, 5) },
      { free = 5, max = { [1] = 20 } }
    )
    assert.same({ 4, 5, 3 }, { moves[1].count, moves[2].count, moves[3].count })
    assert.same({ true, true, false }, { moves[1].whole, moves[2].whole, moves[3].whole })
    assert.same({ 6, 1 }, { moves[3].bag, moves[3].slot })
    assert.same({ id = 1, want = 12, units = 12 }, rows[1])
  end)

  it("takes all the bank has when that is less than what is short", function()
    local moves, rows = Stock.Withdrawals({ entry(1, 20, 5) }, {}, { slot(1, 6, 1, 7) }, { free = 1 })
    assert.equal(7, moves[1].count)
    assert.is_true(moves[1].whole)
    assert.equal(7, rows[1].units)
    assert.is_nil(rows[1].partial)
  end)

  it("leaves alone what is full, has bank off, or is not in the bank", function()
    local moves = Stock.Withdrawals(
      { entry(1, 5, 1), entry(2, 5, 1, true, false), entry(3, 5, 1) },
      { [1] = 5 },
      { slot(1, 6, 1, 5), slot(2, 6, 2, 5) },
      { free = 9 }
    )
    assert.same({}, moves)
  end)

  it("fills started stacks first and stops when the bags are full", function()
    local moves, rows = Stock.Withdrawals(
      { entry(1, 40, 5) },
      { [1] = 15 },
      { slot(1, 6, 1, 20), slot(1, 6, 2, 20) },
      { free = 1, room = { [1] = 5 }, max = { [1] = 20 } }
    )
    -- 5 fit on the started stack, one empty slot takes 20 more: 25 in all, the first stack whole
    assert.same({ 20, 5 }, { moves[1].count, moves[2].count })
    assert.same({ true, false }, { moves[1].whole, moves[2].whole })
    assert.equal(25, rows[1].units)
    assert.is_nil(rows[1].partial)

    moves, rows = Stock.Withdrawals({ entry(1, 40, 5) }, {}, { slot(1, 6, 1, 20), slot(1, 6, 2, 20) }, {
      free = 1,
      max = { [1] = 20 },
    })
    assert.equal(1, #moves)
    assert.equal(20, rows[1].units)
    assert.equal("bags", rows[1].partial)

    moves, rows = Stock.Withdrawals({ entry(1, 40, 5) }, {}, { slot(1, 6, 1, 20) }, { free = 0 })
    assert.same({}, moves)
    assert.equal("bags", rows[1].partial)
  end)
end)

describe("Stock.Cost", function()
  it("adds up what a vendor may fill, at the prices seen", function()
    local list = { entry(1, 20, 5), entry(2, 5, 1), entry(3, 5, 1, false), entry(4, 5, 1) }
    local total, known = Stock.Cost(list, { [1] = 3 }, { [1] = 100, [2] = 2000, [3] = 50 })
    assert.equal(17 * 100 + 5 * 2000, total)
    assert.equal(2, known)
    assert.equal(4, Stock.ShortCount(list, { [1] = 3 }))
  end)
end)
