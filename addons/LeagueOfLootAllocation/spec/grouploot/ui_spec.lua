local wow = require("spec.grouploot.helpers.wow")
local load = require("spec.grouploot.helpers.load")

local FILES = {
  "GroupLoot/Log.lua",
  "GroupLoot/Tally.lua",
  "GroupLoot/Money.lua",
  "GroupLoot/Price.lua",
  "GroupLoot/View.lua",
  "GroupLoot/UI/Tokens.lua",
  "GroupLoot/UI/Card.lua",
  "GroupLoot/UI/Frame.lua",
}

local function roll(over)
  local r = {
    link = "|Hitem:2244|h[Krol Blade]|h",
    name = "Krol Blade",
    quality = 4,
    timeLeft = 42,
    duration = 60,
    players = { "Me", "Anna", "Bertil" },
    game = { Anna = "need" },
    held = {},
    offered = true,
  }
  for k, v in pairs(over or {}) do
    r[k] = v
  end
  return r
end

describe("the roll frame", function()
  local ns
  before_each(function()
    wow.install()
    ns = load(unpack(FILES))
    wow.fire("PLAYER_LOGIN")
  end)

  it("is hidden with no rolls", function()
    assert.is_false(_G.LOLAFrame:IsShown())
  end)

  it("draws every shape of card at its board's height", function()
    ns.Frame:Show({
      ns.View.Build(roll()),
      ns.View.Build(roll({ mine = "os", held = { Me = true } })),
      ns.View.Build(roll({ mine = "greed" })),
      ns.View.Build(roll({ mine = "pass", result = { winner = "Anna", kind = "need", roll = 87 } })),
      ns.View.Build(roll({ result = { allPassed = true } })),
    })
    assert.is_true(_G.LOLAFrame:IsShown())
    local heights = {}
    for i, card in ipairs(ns.Frame.cards) do
      heights[i] = card.frame:GetHeight()
    end
    assert.same({ 105, 127, 57, 57, 57 }, heights)
    assert.equal("Won by Anna with |cff4dd973Need|r 87", ns.Frame.cards[4].result:GetText())
    assert.equal("Everyone passed", ns.Frame.cards[5].result:GetText())
  end)

  it("hides the cards of rolls that ended", function()
    ns.Frame:Show({ ns.View.Build(roll()), ns.View.Build(roll()) })
    ns.Frame:Show({ ns.View.Build(roll()) })
    assert.is_true(ns.Frame.cards[1].frame:IsShown())
    assert.is_false(ns.Frame.cards[2].frame:IsShown())
  end)

  it("reports a button's click with the card's place in the stack", function()
    local got
    ns.Frame:Show({ ns.View.Build(roll()), ns.View.Build(roll()) }, function(index, key)
      got = index .. ":" .. key
    end)
    local button = ns.Frame.cards[2].buttons[2]
    button.scripts.OnClick(button)
    assert.equal("2:os", got)
  end)

  it("ignores a click on a disabled button", function()
    local got
    ns.Frame:Show({ ns.View.Build(roll({ offered = false, missing = { "Anna" } })) }, function(_, key)
      got = key
    end)
    local button = ns.Frame.cards[1].buttons[2]
    button.scripts.OnEnter(button)
    button.scripts.OnClick(button)
    assert.is_nil(got)
  end)

  it("lists the names behind the counts on hover", function()
    ns.Frame:Show({ ns.View.Build(roll()) })
    local tally = ns.Frame.cards[1].tally
    assert.has_no.errors(function()
      tally.scripts.OnEnter(tally)
      tally.scripts.OnLeave(tally)
    end)
  end)

  it("shows three sample cards while Edit Mode is open", function()
    ns.Frame.editing = true
    ns.Frame:Render()
    assert.is_true(_G.LOLAFrame:IsShown())
    assert.is_true(ns.Frame.cards[3].frame:IsShown())
    ns.Frame.editing = false
    ns.Frame:Render()
    assert.is_false(_G.LOLAFrame:IsShown())
  end)

  it("keeps a place per Edit Mode layout", function()
    ns.Frame.layout = "Raid"
    ns.Frame:Place()
    assert.same({ point = "BOTTOM", x = 0, y = 260, up = true }, _G.LOLA_DB.groupLoot.layouts.Raid)
  end)
end)

describe("AME's price", function()
  local ns
  before_each(function()
    wow.install()
    ns = load("GroupLoot/Price.lua")
  end)

  local function ame(ready, price)
    _G.AzerothMercantileExchange = {
      API = {
        v1 = {
          IsReady = function()
            return ready
          end,
          GetMarketPrice = function()
            return price
          end,
        },
      },
    }
  end

  it("is nothing without AME", function()
    assert.is_nil(ns.Price("item:1"))
  end)

  it("is nothing until AME is ready, or for an item it has not seen", function()
    ame(false, 500)
    assert.is_nil(ns.Price("item:1"))
    ame(true, nil)
    assert.is_nil(ns.Price("item:1"))
  end)

  it("is AME's market price", function()
    ame(true, 612000)
    assert.equal(612000, ns.Price("item:1"))
  end)

  it("passes on AME's vendor and disenchant signals, and Sell when listing beats a vendor", function()
    local signal, where = "disenchant", "ah"
    _G.AzerothMercantileExchange = {
      API = {
        v1 = {
          IsReady = function()
            return true
          end,
          GetSignal = function()
            return signal
          end,
          GetWorth = function()
            return 500, where
          end,
        },
      },
    }
    assert.equal("disenchant", ns.Signal("item:1", true))
    signal = "hold"
    assert.equal("sell", ns.Signal("item:1", false))
    assert.is_nil(ns.Signal("item:1", true)) -- it binds: there is nothing to list
    where = "vendor"
    assert.is_nil(ns.Signal("item:1", false))
  end)

  it("survives an AME that raises", function()
    _G.AzerothMercantileExchange = {
      API = {
        v1 = {
          IsReady = function()
            error("boom")
          end,
          GetMarketPrice = function() end,
        },
      },
    }
    assert.is_nil(ns.Price("item:1"))
  end)
end)
