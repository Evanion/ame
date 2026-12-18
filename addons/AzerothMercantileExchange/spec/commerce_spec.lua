-- Commerce: what a Waylaid Crate's Merchant's Favor and a Craftsman's Writ's reputation cost, on a small made-up
-- market (prices in copper) and the shipped crate and writ lists.
local addon = require("spec.helpers.addon")

describe("Commerce", function()
  local ns, Commerce

  -- Flowering Artisan Herbs, 20 favor: 20 Dreamfoil | 20 Mountain Silversage | 20 Plaguebloom | 20 Icecap
  local CRATE = 248696
  local DREAMFOIL, SILVERSAGE, PLAGUEBLOOM, ICECAP = 13463, 13465, 13466, 13467
  local WRIT = 264122 -- Limited Invulnerability Potion, Artisan
  local POTION

  local function env(over)
    over = over or {}
    local market = {
      [DREAMFOIL] = { market = 150, avg30 = 150 },
      [PLAGUEBLOOM] = { market = 120, avg30 = 120 },
      [ICECAP] = { market = 100, avg30 = 100 },
      [POTION] = { market = 14000, avg30 = 14000 },
    }
    for id, price in pairs(over.prices or {}) do
      market[id] = price and { market = price, avg30 = price } or nil
    end
    local craft = ns.Crafting.New({
      market = function(id)
        return market[id]
      end,
      cut = 0.05,
      factor = 4,
      producers = over.producers,
    })
    local have = over.have or {}
    return {
      craft = craft,
      held = function(id)
        return have[id]
      end,
      bonus = over.bonus,
    }
  end

  before_each(function()
    ns = addon.load({
      "Core/Init.lua",
      "Core/Quote.lua",
      "Core/Crafting.lua",
      "Core/CommerceData.lua",
      "Core/Commerce.lua",
    })
    Commerce = ns.Commerce
    POTION = ns.CommerceData.WRITS[WRIT][2]
  end)

  it("ships every crate with its bundles and every writ with its quest, item and tier", function()
    local crates, writs = 0, 0
    for _, c in pairs(ns.CommerceData.CRATES) do
      crates = crates + 1
      assert.is_true(c[1] > 0 and #c[3] >= 4 and #c[3] % 2 == 0)
    end
    for _, w in pairs(ns.CommerceData.WRITS) do
      writs = writs + 1
      assert.is_true(w[1] > 0 and w[2] > 0 and Commerce.REP[w[3]] ~= nil)
    end
    assert.equals(30, crates)
    assert.equals(150, writs)
    assert.equals("crate", Commerce.Kind(CRATE))
    assert.equals("writ", Commerce.Kind(WRIT))
    assert.is_nil(Commerce.Kind(ICECAP))
  end)

  it("a crate you hold: the cheapest bundle over the favor it pays; a bundle nobody sells comes last", function()
    local c = Commerce.Crate(CRATE, env({ have = { [CRATE] = 1 } }))
    assert.equals(20, c.favor)
    assert.equals(35, c.level)
    assert.same({ ICECAP, PLAGUEBLOOM, DREAMFOIL, SILVERSAGE }, {
      c.bundles[1].item,
      c.bundles[2].item,
      c.bundles[3].item,
      c.bundles[4].item,
    })
    assert.equals(2000, c.fill)
    assert.equals(100, c.bundles[1].each)
    assert.is_nil(c.bundles[4].cost)
    assert.equals(0, c.crate)
    assert.equals(100, c.perFavor)
    assert.is_nil(c.perAverage) -- no Performance Bonus
  end)

  it("what you hold of a bundle counts at what selling it would net, the rest is bought", function()
    local c = Commerce.Crate(CRATE, env({ have = { [CRATE] = 1, [DREAMFOIL] = 8 } }))
    local dreamfoil
    for _, b in ipairs(c.bundles) do
      dreamfoil = b.item == DREAMFOIL and b or dreamfoil
    end
    assert.equals(8, dreamfoil.have)
    assert.is_true(dreamfoil.cost < 20 * 150 and dreamfoil.cost > 12 * 150)
    -- all of it held: nothing to buy, so a bundle with no price for sale still fills the crate
    c = Commerce.Crate(CRATE, env({ have = { [CRATE] = 1, [SILVERSAGE] = 20 } }))
    assert.equals(SILVERSAGE, c.best.item)
    assert.equals(0, c.fill)
  end)

  it("a crate you don't hold adds its price; with none for sale there is no figure", function()
    local c = Commerce.Crate(CRATE, env({ prices = { [CRATE] = 500 } }))
    assert.equals(500, c.crate)
    assert.equals(125, c.perFavor)
    c = Commerce.Crate(CRATE, env())
    assert.is_nil(c.crate)
    assert.is_nil(c.perFavor)
    assert.equals(2000, c.fill) -- its tooltip still says what filling it costs
  end)

  it("Performance Bonus: the average favor rises by its chance of paying double", function()
    local c = Commerce.Crate(CRATE, env({ have = { [CRATE] = 1 }, bonus = 0.15 }))
    assert.equals(23, c.average)
    assert.is_true(math.abs(c.perAverage - 2000 / 23) < 1e-9)
    assert.equals(0.15, Commerce.Bonus({ favor = 3, favorMax = 3 }))
    assert.is_true(math.abs(Commerce.Bonus({ favor = 1, favorMax = 3 }) - 0.05) < 1e-9)
    assert.equals(0, Commerce.Bonus({ favor = 0, favorMax = 3 }))
    assert.equals(0, Commerce.Bonus(nil))
  end)

  it("a writ: its item bought or made, whichever is cheaper, over the reputation its tier pays", function()
    local w = Commerce.Writ(WRIT, env({ prices = { [WRIT] = 9000 } }))
    assert.equals(200, w.rep)
    assert.same({ 14000, "buy" }, { w.cost, w.source })
    assert.equals(70, w.each)
    assert.equals(115, w.perRep)
    -- one of your characters makes it for less
    local brew = { id = 7, product = POTION, made = 1, reagents = { { ICECAP, 2 } } }
    w = Commerce.Writ(
      WRIT,
      env({
        have = { [WRIT] = 1 },
        producers = function(id)
          return id == POTION and { brew } or {}
        end,
      })
    )
    assert.same({ 200, "craft", brew }, { w.cost, w.source, w.via })
    assert.equals(1, w.perRep)
    -- nobody sells the item and nobody makes it
    w = Commerce.Writ(WRIT, env({ have = { [WRIT] = 1 }, prices = { [POTION] = false } }))
    assert.is_nil(w.cost)
    assert.is_nil(w.perRep)
    -- Crafted Solid Shot: the writ asks for the 200 one craft makes
    local SHOT_WRIT, SHOT = 264037, 8069
    w = Commerce.Writ(SHOT_WRIT, env({ have = { [SHOT_WRIT] = 1 }, prices = { [SHOT] = 3 } }))
    assert.same({ 200, 600, 0 }, { w.n, w.cost, w.haveItem })
    assert.equals(8, w.perRep) -- 600 over a Journeyman writ's 75
    assert.equals(1, Commerce.Writ(WRIT, env()).n)
  end)

  it("lists what you hold or could buy, the cheapest first and the ones without a figure last", function()
    local OTHER = 248683 -- Apprentice Ore: nothing priced here
    local e = env({ have = { [CRATE] = 1, [OTHER] = 2 }, prices = { [248697] = 50, [10620] = 10 } })
    local ids = {}
    for i, c in ipairs(Commerce.List("crate", e)) do
      ids[i] = c.id
    end
    -- Artisan Ore (20 Thorium Ore at 10, the crate at 50: 12.5 a favor), then the herbs (100), then the unpriced one
    assert.same({ 248697, CRATE, OTHER }, ids)
    assert.same({}, Commerce.List("writ", e))
    local writs = Commerce.List("writ", env({ have = { [WRIT] = 1 } }))
    assert.equals(1, #writs)
    assert.equals(70, writs[1].per)
  end)
end)
