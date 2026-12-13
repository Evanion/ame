-- Small features from the design's artboards, each in the real addon in a stubbed client: the Arbitrage column
-- chooser, the Shopping tab's Time left, the Overview's largest items, and the next announce on the Sharing status.
local wow = require("spec.helpers.wow")

local f = io.open("Libs/LibDeflate/LibDeflate.lua", "r")
local haveLibs = f ~= nil
if f then
  f:close()
end

describe("artboard features", function()
  if not haveLibs then
    pending("Libs missing; run scripts/fetch-libs.sh")
    return
  end

  local env, ns

  local function boot()
    env = wow.install()
    ns = wow.loadAddon("AzerothMercantileExchange.toc", "AzerothMercantileExchange")
    ns.AME.syncTransport = { Register = function() end, Send = function() end } -- sync on, sending nowhere
    env:fire("ADDON_LOADED", "AzerothMercantileExchange")
    env:fire("PLAYER_LOGIN")
  end
  after_each(function()
    if env then
      env:restore()
    end
  end)

  it("Shopping: each listing's time left, from what the game says about it", function()
    boot()
    local S = ns.AHSearch
    -- the game's search results: commodities give seconds, gear a band
    local api = {
      GetNumCommoditySearchResults = function(id)
        return id == 2589 and 2 or 0
      end,
      GetCommoditySearchResultInfo = function(_, i)
        return ({
          { unitPrice = 100, quantity = 5, timeLeftSeconds = 23 * 3600 + 120 },
          { unitPrice = 120, quantity = 3 }, -- the client said nothing
        })[i]
      end,
      MakeItemKey = function(id)
        return { itemID = id }
      end,
      GetNumItemSearchResults = function(key)
        return key.itemID == 4306 and 1 or 0
      end,
      GetItemSearchResultInfo = function()
        return { buyoutAmount = 5000, quantity = 1, auctionID = 7, timeLeft = 2 }
      end,
    }
    local book = S.Book(api, 2589)
    book.at = 1000
    assert.are.equal(23 * 3600 + 120, book.rows[1].timeLeft)
    -- counted from the search: an hour later, an hour less
    assert.are.equal(22 * 3600 + 120, (S.TimeLeft(book, book.rows[1], 1000 + 3600)))
    assert.is_nil(S.TimeLeft(book, book.rows[1], 1000 + 24 * 3600)) -- run out: sold or expired, not known
    local left, band = S.TimeLeft(book, book.rows[2], 1000)
    assert.is_nil(left)
    assert.is_nil(band)
    local gear = S.Book(api, 4306)
    -- a row's buyout is the price of one (Forever): 5 listed at 50s each is 50s each, not 10s
    api.GetItemSearchResultInfo = function()
      return { buyoutAmount = 5000, quantity = 5, auctionID = 8 }
    end
    local five = S.Book(api, 4306)
    assert.are.equal(5000, five.rows[1].price)
    assert.are.equal(5, five.rows[1].qty)
    assert.are.equal(5000, five.rows[1].total) -- one buy takes one of them
    left, band = S.TimeLeft(gear, gear.rows[1], 1000)
    assert.is_nil(left)
    assert.are.equal(2, band)
    -- drawn as the design has it: "23 h", minutes under an hour, the band's range, nothing when not known
    local T = ns.AHShopping
    assert.are.equal("23 h", T.TimeLeftText(23 * 3600 + 120))
    assert.are.equal("40 min", T.TimeLeftText(40 * 60 + 5))
    assert.are.equal("2-12 h", T.TimeLeftText(nil, 2))
    assert.are.equal("under 30 min", T.TimeLeftText(nil, 0))
    assert.are.equal("", T.TimeLeftText(nil, nil))
  end)

  it("Sharing: the Sync activity card says when the next announce is due", function()
    boot()
    env.inGuild = true
    ns.Settings:Set("syncGuild", true)
    local svc = ns.SyncService
    assert.is_true(svc.enabled and true or false)
    -- the first one goes out 30 s after login, then every 10 minutes
    assert.are.equal(30, svc:NextAnnounceIn())
    env:advance(31)
    assert.are.equal(600, svc:NextAnnounceIn())
    env:advance(120)
    assert.are.equal(480, svc:NextAnnounceIn())
    -- what the Sharing screen's activity card shows
    local function data()
      return ns.UI:SyncActivityData()
    end
    local function nextText()
      return ns.Widgets.Plain(data().next)
    end
    assert.truthy(nextText():find("Next announce in 8 min", 1, true), nextText())
    assert.truthy(math.abs(data().nextFrac - 120 / 600) < 1e-9) -- the countdown bar
    env:advance(60)
    assert.truthy(nextText():find("Next announce in 7 min", 1, true), nextText())
    -- sharing off: nothing is due
    ns.Settings:Set("syncGuild", false)
    ns.Settings:Set("syncTrusted", false)
    assert.is_nil(svc:NextAnnounceIn())
    assert.is_nil(nextText():find("Next announce", 1, true))
  end)
end)
