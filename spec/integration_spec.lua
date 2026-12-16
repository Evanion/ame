-- Loads the real addon (TOC file list) in a stubbed WoW client and drives the M1 flows end to end.
local wow = require("spec.helpers.wow")

local f = io.open("Libs/LibDeflate/LibDeflate.lua", "r")
local haveLibs = f ~= nil
if f then
  f:close()
end

describe("addon in a stubbed client", function()
  if not haveLibs then
    pending("Libs missing; run scripts/fetch-libs.sh")
    return
  end

  local env, ns

  local function boot(opts)
    env = wow.install(opts)
    ns = wow.loadAddon("AzerothMercantileExchange.toc", "AzerothMercantileExchange")
    if opts and opts.pre then
      opts.pre(ns)
    end
    env:fire("ADDON_LOADED", "AzerothMercantileExchange")
    env:fire("PLAYER_LOGIN")
  end

  local function drainJobs()
    for _ = 1, 5000 do
      if not ns.AME.jobs:Busy() then
        return
      end
      env:update(1)
    end
    error("jobs did not finish")
  end

  local function fullScan(rows)
    env.ah.rows = rows
    C_AuctionHouse.ReplicateItems() -- hooked by the addon, like Auctionator's call
    for _ = 1, 30 do
      env:fire("REPLICATE_ITEM_LIST_UPDATE")
    end
    drainJobs()
  end

  -- an error AME caught and reported in chat (a view that failed to build, a background pass) fails the test too: it
  -- would otherwise only show as a chat line, with the rest of the test passing on what did get built
  local allowedErrors = {}
  after_each(function()
    local reported = ns and ns.AME and ns.AME.reported or {}
    local lastError = AME_DB and AME_DB.stats and AME_DB.stats.lastError
    local unexpected = {}
    for context in pairs(reported) do
      if not allowedErrors[context] then
        unexpected[#unexpected + 1] = context
      end
    end
    allowedErrors = {}
    if env then
      env:restore()
    end
    if ns and ns.AME then
      ns.AME.reported = {}
    end
    assert(
      #unexpected == 0,
      "AME reported an error: " .. table.concat(unexpected, ", ") .. " - " .. tostring(lastError and lastError.error)
    )
  end)

  it("records a full scan into the open auction house's shard and answers /ame item", function()
    boot()
    env.npcFaction = nil -- goblin auctioneer
    env:fire("AUCTION_HOUSE_SHOW")
    fullScan({ { 2589, 1000, 10 }, { 2589, 1500, 10 }, { 4306, 5000, 5 } })

    assert.is_true(env:chatContains("recorded full scan: 2 items from 3 listings %(TestRealm · Goblin AH%)"))
    local shard = AME_HistoryDB.shards["TestRealm|Neutral"]
    assert.are.equal(1, #shard.raw)

    env:slash("AZEROTHMERCANTILEEXCHANGE", "item 2589")
    assert.is_true(env:chatContains("latest"))
    assert.is_true(env:chatContains("day %d%d%d%d%-%d%d%-%d%d: min 100c"))
  end)

  it("records sell-tab rechecks as partial scans", function()
    boot()
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    env.ah.commodities[2589] = { { 90, 20 } }
    env:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
    env:advance(2)
    drainJobs()
    local shard = AME_HistoryDB.shards["TestRealm|Horde"]
    assert.are.equal("partial", shard.raw[1].k)
    assert.are.equal(1, AME_DB.stats.partials)
  end)

  it("imports Auctionator history once on AH open", function()
    local DAY = 86400
    boot({
      auctionator = {
        Constants = { SCAN_DAY_0 = 20000 * DAY },
        Database = { db = { ["2589"] = { l = { ["5"] = 80 }, h = { ["5"] = 120 }, a = { ["5"] = 3 }, m = 100 } } },
      },
    })
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    drainJobs()
    assert.is_true(env:chatContains("imported 1 days of price history from Auctionator"))
    local series = ns.AME:Store():Series(2589)
    assert.are.equal(20005, series[1].day)
    env:fire("AUCTION_HOUSE_SHOW")
    drainJobs()
    assert.are.equal(1, #ns.AME:Store():Series(2589))
  end)

  -- Real data spends the frame budget, so jobs really yield in game. Force a yield at every checkpoint here:
  -- Lua 5.1 can't yield across pcall, which the cheap test clock otherwise hides.
  it("background jobs survive yielding at every checkpoint", function()
    local DAY = 86400
    boot({
      pre = function(n)
        n.AME.jobs.budgetMs = -1
      end,
      auctionator = {
        Constants = { SCAN_DAY_0 = 20000 * DAY },
        Database = {
          db = {
            ["2589"] = { l = { ["5"] = 80 }, h = { ["5"] = 120, ["6"] = 110 }, a = { ["5"] = 3 }, m = 100 },
            ["4306"] = { h = { ["5"] = 500 }, m = 500 },
          },
        },
      },
    })
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    drainJobs()
    assert.is_true(env:chatContains("imported 2 days of price history from Auctionator"))
    fullScan({ { 2589, 1000, 10 }, { 4306, 5000, 5 } })
    assert.is_true(env:chatContains("recorded full scan"))
    drainJobs()
    assert.is_false(env:chatContains("failed"))
    assert.is_not_nil(ns.AME.index)
  end)

  it("records a full scan on a day that Auctionator history already covers", function()
    local DAY = 86400
    local today = math.floor(1794825000 / DAY)
    boot({
      auctionator = {
        Constants = { SCAN_DAY_0 = (today - 5) * DAY },
        Database = {
          db = {
            ["2589"] = { l = { ["5"] = 80 }, h = { ["5"] = 120, ["4"] = 110 }, a = { ["5"] = 3 }, m = 100 },
            ["4306"] = { h = { ["5"] = 500 }, m = 500 },
          },
        },
      },
    })
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    drainJobs()
    fullScan({ { 2589, 1000, 10 }, { 4306, 5000, 5 }, { 774, 300, 1 } })
    assert.is_false(env:chatContains("failed"))
    assert.is_true(env:chatContains("recorded full scan"))
    assert.is_not_nil(AME_DB.stats.lastFull)
  end)

  it("records Auctionator's default browse summary scan", function()
    boot()
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    env.ah.browse = { { 2589, 120, 40 }, { 4306, 900, 12 } }
    C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
    env:fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    drainJobs()
    assert.is_true(env:chatContains("reading full scan %(2 listings%)"))
    assert.is_true(env:chatContains("recorded full scan: 2 items"))
    assert.are.equal(1, AME_DB.stats.scan.browseRequests)
  end)

  it("fast full scans (Settings, Data): AME pages the browse list to the end, any time, no 15-minute wait", function()
    boot()
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    ns.Settings:Set("scanMode", "fast")
    local pages = 0
    env.ah.browseFull = false
    env.ah.browse = { { 2589, 120, 40 } }
    env.ah.RequestMoreBrowseResults = function()
      pages = pages + 1
      env.ah.browse[#env.ah.browse + 1] = { 4306, 900, 12 }
      env.ah.browseFull = true
    end
    local ok = ns.ScanButton:Start()
    assert.is_true(ok)
    assert.are.equal("scanning", ns.ScanButton:State())
    env:fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") -- the first page: ask for the next
    env:advance(1)
    assert.are.equal(1, pages)
    env:fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED") -- the last page: recorded as a full scan
    env:advance(1)
    drainJobs()
    assert.is_true(env:chatContains("recorded full scan: 2 items"))
    assert.are.equal("ready", ns.ScanButton:State()) -- and another can go right away
    ns.Settings:Set("scanMode", "detailed")
  end)

  it("a summary scan's market sits at the item's usual spread above its cheapest, not at the cheapest", function()
    boot()
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    -- a scan that sees every listing: cheapest 1s, market 1s 17c (10 at 1s, 10 at 1s 10c, 80 at 1s 20c)
    fullScan({ { 2589, 1000, 10 }, { 2589, 1100, 10 }, { 2589, 9600, 80 } })
    local shard = "TestRealm|Horde"
    assert.are.equal(109, AME_DB.spread[shard][2589]) -- halfway from 1.00 to 1.17, kept as x100
    -- Auctionator's quick full scan: only the cheapest (1s) - the market is 1s 9c, the cheapest stays 1s
    env:advance(1000)
    env.ah.browse = { { 2589, 100, 40 } }
    C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
    env:fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    drainJobs()
    local raw = AME_HistoryDB.shards[shard].raw
    local last = raw[#raw]
    local snap = ns.Codec.DecodeSnapshot(ns.Codec.Unpack(last.s, ns.AME.compressor))
    assert.are.equal(100, snap.min[1])
    assert.are.equal(109, snap.market[1])
  end)

  it("records a legacy getAll full scan (classic AH)", function()
    boot()
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    env.legacyRows = { { 2589, 1000, 10 }, { 4306, 5000, 5 } }
    QueryAuctionItems("", nil, nil, 0, nil, nil, true, false, nil)
    env:advance(1)
    env:advance(1)
    drainJobs()
    assert.is_true(env:chatContains("reading full scan %(2 listings%)"))
    assert.is_true(env:chatContains("recorded full scan: 2 items"))
    assert.are.equal(1, AME_DB.stats.scan.getAllRequests)
    assert.are.equal(2, AME_DB.stats.lastFull.items)
  end)

  it("an ordinary legacy search is no full scan", function()
    boot()
    env:fire("AUCTION_HOUSE_SHOW")
    env.legacyRows = { { 2589, 1000, 10 } }
    QueryAuctionItems("Linen", nil, nil, 0, nil, nil, false, false, nil)
    env:advance(3)
    drainJobs()
    assert.is_false(env:chatContains("recorded full scan"))
  end)

  -- Auctionator's shopping and selling searches on Forever (its legacy AH code), and the classic browse window
  it("records a legacy search's pages as one partial scan once the last page is in", function()
    boot()
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    local function listings(n, itemID, price)
      local rows = {}
      for i = 1, n do
        rows[i] = { itemID, price, 1 }
      end
      return rows
    end
    env.legacyTotal = 60
    QueryAuctionItems("Linen", nil, nil, 0, nil, nil, false, false, nil)
    env.legacyRows = listings(50, 2589, 100)
    env:fire("AUCTION_ITEM_LIST_UPDATE")
    QueryAuctionItems("Linen", nil, nil, 1, nil, nil, false, false, nil)
    env.legacyRows = { { 2589, 300, 5 }, { 2589, 0, 5 }, { 4306, 9000, 3 }, { 4306, 6000, 2 } } -- one bid only
    env:fire("AUCTION_ITEM_LIST_UPDATE")
    env:advance(1)
    drainJobs()
    local raw = AME_HistoryDB.shards["TestRealm|Horde"].raw
    assert.are.equal(1, #raw)
    assert.are.equal("partial", raw[1].k)
    assert.are.equal(1, AME_DB.stats.partials)
    assert.is_false(env:chatContains("recorded full scan"))
    local snap = ns.Codec.DecodeSnapshot(ns.Codec.Unpack(raw[1].s, ns.AME.compressor))
    assert.are.same({ 2589, 4306 }, snap.ids)
    assert.are.equal(60, snap.min[1])
    assert.are.equal(55, snap.qty[1])
    assert.are.equal(3000, snap.min[2])
    assert.are.equal(5, snap.qty[2])
  end)

  it("records nothing for a legacy search abandoned before its last page", function()
    boot()
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    env.legacyTotal = 75
    QueryAuctionItems("Linen", nil, nil, 0, nil, nil, false, false, nil)
    env.legacyRows = {}
    for i = 1, 50 do
      env.legacyRows[i] = { 2589, 100, 1 }
    end
    env:fire("AUCTION_ITEM_LIST_UPDATE")
    QueryAuctionItems("Wool", nil, nil, 1, nil, nil, false, false, nil) -- another search's second page
    env.legacyRows = { { 2592, 200, 1 } }
    env:fire("AUCTION_ITEM_LIST_UPDATE")
    env:advance(3)
    drainJobs()
    local shard = AME_HistoryDB.shards["TestRealm|Horde"]
    assert.are.equal(0, shard and #shard.raw or 0)
    assert.is_nil(AME_DB.stats.partials)
  end)

  it("a getAll scan after a legacy search's first page is still recorded as a full scan", function()
    boot()
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    env.legacyTotal = 80
    QueryAuctionItems("Linen", nil, nil, 0, nil, nil, false, false, nil)
    env.legacyRows = {}
    for i = 1, 50 do
      env.legacyRows[i] = { 2589, 100, 1 }
    end
    env:fire("AUCTION_ITEM_LIST_UPDATE")
    env.legacyTotal = nil
    env.legacyRows = { { 2589, 1000, 10 }, { 4306, 5000, 5 } }
    QueryAuctionItems("", nil, nil, 0, nil, nil, true, false, nil)
    env:fire("AUCTION_ITEM_LIST_UPDATE")
    env:advance(1)
    env:advance(1)
    drainJobs()
    assert.is_true(env:chatContains("recorded full scan: 2 items"))
    local raw = AME_HistoryDB.shards["TestRealm|Horde"].raw
    assert.are.equal(1, #raw)
    assert.are.equal("full", raw[1].k)
  end)

  it("uses the ruleset as the market on Forever and migrates old realm-named history", function()
    boot({
      realm = "CAMWOWEU5Realm6PvP",
      pre = function()
        _G.AME_HistoryDB =
          { v = 1, shards = { ["CAMWOWEU5Realm6PvP|Horde"] = { raw = {}, seen = {}, days = {}, weeks = {} } } }
        _G.AME_DB = { v = 1, stats = {}, backfilled = { ["CAMWOWEU5Realm6PvP|Horde"] = 123 } }
      end,
    })
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    assert.are.equal("PvP|Horde", ns.AME:CurrentShard())
    assert.is_not_nil(AME_HistoryDB.shards["PvP|Horde"])
    assert.is_nil(AME_HistoryDB.shards["CAMWOWEU5Realm6PvP|Horde"])
    assert.are.equal(123, AME_DB.backfilled["PvP|Horde"])
    fullScan({ { 2589, 1000, 10 } })
    assert.is_true(env:chatContains("recorded full scan: 1 items from 1 listings %(PvP · Horde AH%)"))
  end)

  it("reads the Forever market from the game's rules (like Auctionator), Hardcore included", function()
    boot({ realm = "CAMWOWEU9Realm1" })
    _G.RegionalUniqueNamesEnabled = function()
      return true
    end
    _G.C_GameRules = {
      IsGameRuleActive = function(rule)
        return rule == "hc"
      end,
    }
    local savedEnum = _G.Enum
    _G.Enum = setmetatable({ GameRule = { PvPRuleset = "pvp", RPRuleset = "rp", HardcoreRuleset = "hc" } }, {
      __index = savedEnum,
    })
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    assert.are.equal("HC|Horde", ns.AME:CurrentShard())
    _G.RegionalUniqueNamesEnabled, _G.C_GameRules, _G.Enum = nil, nil, savedEnum
  end)

  it("imports Auctionator history only at the faction auction house", function()
    local DAY = 86400
    boot({
      auctionator = {
        Constants = { SCAN_DAY_0 = 20000 * DAY },
        Database = { db = { ["2589"] = { h = { ["5"] = 120 }, m = 100 } } },
      },
    })
    env.npcFaction = nil -- goblin auctioneer
    env:fire("AUCTION_HOUSE_SHOW")
    drainJobs()
    assert.is_false(env:chatContains("imported"))
    assert.is_nil(AME_DB.backfilled["TestRealm|Neutral"])
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    drainJobs()
    assert.is_true(env:chatContains("imported 1 days"))
  end)

  it("survives a client that lacks some events", function()
    boot({ unknownEvents = { COMMODITY_SEARCH_RESULTS_UPDATED = true } })
    env:fire("AUCTION_HOUSE_SHOW")
    fullScan({ { 1, 100, 1 } })
    assert.is_true(env:chatContains("recorded full scan"))
  end)

  it("/ame selftest runs every check and offers a reload button", function()
    boot()
    env.npcFaction = "Horde"
    env:fire("AUCTION_HOUSE_SHOW")
    fullScan({ { 2589, 1000, 10 }, { 4306, 5000, 5 } })
    env:slash("AZEROTHMERCANTILEEXCHANGE", "selftest")
    assert.is_true(env:chatContains("selftest: %d+ passed, %d+ warnings, 0 failed"))
    assert.are.equal(0, env.reloads) -- ReloadUI is protected outside hardware events
    local popup = StaticPopupDialogs.AME_SELFTEST_RELOAD
    assert.are.equal("AME_SELFTEST_RELOAD", env.popup)
    popup.OnAccept()
    assert.are.equal(1, env.reloads)
    assert.are.equal("PASS", AME_DB.selftest.results[1].status)
  end)

  describe("UI", function()
    local function seeded(pre)
      boot({ pre = pre })
      env.npcFaction = "Horde"
      env:fire("AUCTION_HOUSE_SHOW")
      for d = 0, 9 do
        env.now = env.now + 86400
        fullScan({ { 2589, 1000 + d * 10, 10 }, { 4306, 5000 - d * 100, 5 } })
      end
      env:advance(4) -- login timer: load history + build index
      drainJobs()
      ns.App:Hide() -- (the auction house opened AME's window: these start with it closed)
    end

    it("the redesigned window's Home gathers from the real modules and draws", function()
      seeded()
      local facts = ns.Home.Gather(true)
      assert.same({}, ns.Home.errors)
      assert.is_true(facts.hasPrices)
      assert.is_table(facts.listed)
      assert.is_number(facts.itemsValue)
      SlashCmdList.AZEROTHMERCANTILEEXCHANGE("")
      assert.is_true(ns.App.frame:IsShown())
      assert.equals("home", ns.App:Current())
      assert.same({}, ns.Layout.Validate(ns.App:Tree()))
      assert.is_not_nil(ns.App.renderer:Frame("home.kpi1"))
    end)

    it("commands open the window's screens", function()
      seeded()
      SlashCmdList.AZEROTHMERCANTILEEXCHANGE("config")
      assert.equals("settings", ns.App:Current())
      SlashCmdList.AZEROTHMERCANTILEEXCHANGE("sync")
      assert.equals("sharing", ns.App:Current())
      SlashCmdList.AZEROTHMERCANTILEEXCHANGE("who Linen Bandage")
      assert.equals("guild", ns.App:Current())
      assert.equals("Linen Bandage", ns.App.state.params.search)
      ns.App:Hide()
      SlashCmdList.AZEROTHMERCANTILEEXCHANGE("|cffffffff|Hitem:2589::::|h[Linen Cloth]|h|r")
      assert.is_true(ns.App.frame:IsShown())
      assert.equals("item", ns.App:Current())
      assert.equals(2589, ns.App.state.params.item)
    end)

    it("the redesigned window idles: Home and Market are built again only when what they show changes", function()
      seeded()
      SlashCmdList.AZEROTHMERCANTILEEXCHANGE("")
      env:advance(1)
      local trees, gathers, seen = 0, 0, ns.Home.errors
      local tree = ns.App.Tree
      ns.App.Tree = function(...)
        trees = trees + 1
        return tree(...)
      end
      local money = _G.GetMoney
      finally(function()
        ns.App.Tree, _G.GetMoney = tree, money
      end)
      _G.GetMoney = function()
        return 500000
      end
      env:fire("PLAYER_MONEY")
      env:advance(1)
      local function idle(seconds)
        for _ = 1, seconds do
          env:advance(1)
          env:update(2)
          env:fire("BAG_UPDATE_DELAYED") -- nothing in the bags changed
          env:fire("PLAYER_MONEY") -- nor your gold
          if ns.Home.errors ~= seen then -- (a gather starts a new errors table)
            gathers, seen = gathers + 1, ns.Home.errors
          end
        end
      end
      trees, gathers, seen = 0, 0, ns.Home.errors
      idle(120)
      assert.are.equal(0, trees)
      assert.are.equal(0, gathers)
      -- your gold changes: Home is gathered and drawn again, once
      _G.GetMoney = function()
        return 750000
      end
      env:fire("PLAYER_MONEY")
      env:advance(0)
      assert.are.equal(1, trees)
      idle(1)
      assert.are.equal(1, gathers)
      -- Market: the same, until a new scan makes a new market index
      ns.App:Go("market")
      trees = 0
      idle(60)
      assert.are.equal(0, trees)
      env.now = env.now + 86400
      fullScan({ { 2589, 1200, 10 }, { 4306, 4000, 5 } })
      env:advance(0)
      assert.truthy(trees >= 1)
    end)

    it("Home's carry routes name the other auction house alone, not the realm you're on", function()
      seeded()
      local AME, find = ns.AME, ns.Arbitrage.Find
      local cached = AME.CachedIndex
      finally(function()
        AME.CachedIndex, ns.Arbitrage.Find = cached, find
      end)
      AME.CachedIndex = function(self, shard)
        return select(2, ns.SplitShard(shard)) == "Neutral" and {} or cached(self, shard)
      end
      ns.Arbitrage.Find = function()
        return { { itemID = 2589, profit = 50000, buy = 1 } }
      end
      ns.Home.Forget()
      local facts = ns.Home.Gather(true)
      assert.are.equal("Goblin AH", facts.carries[1].to)
    end)

    it("Home's craft rows skip a recipe on a cooldown for everyone who knows it, until it's ready", function()
      seeded()
      local build, refines, chars = ns.CraftModel.Build, ns.Home.Refines, ns.Professions.Characters
      finally(function()
        ns.CraftModel.Build, ns.Home.Refines, ns.Professions.Characters = build, refines, chars
      end)
      local function entry(id, profit)
        return {
          recipe = { id = id, product = id + 1 },
          crafters = { "R:Tyken" },
          profession = "Alchemy",
          eval = { profit = profit, sellRate = 100 },
        }
      end
      ns.CraftModel.Build = function()
        return {
          craft = {
            TopEarners = function()
              return { entry(17187, 280000), entry(11111, 650) }
            end,
            RecipesToBuy = function()
              return {}
            end,
          },
          entries = {},
          chars = {},
        }
      end
      ns.Home.Refines = function()
        return {}
      end
      local readyAt = env.now + 3600
      ns.Professions.Characters = function()
        return { ["R:Tyken"] = { professions = { Alchemy = { cooldowns = { [17187] = readyAt } } } } }
      end
      ns.Home.Forget()
      local facts = ns.Home.Gather(true)
      assert.are.equal(11111, facts.crafts[1].recipe) -- the transmute used today isn't suggested
      assert.are.equal(1, #facts.crafts)
      assert.truthy(facts["until"] <= readyAt) -- Home looks again when it's ready
      env.now = readyAt
      facts = ns.Home.Gather()
      assert.are.equal(17187, facts.crafts[1].recipe)
    end)

    it("Home gathers again only the pieces that read what changed: gold reruns none of the costly ones", function()
      seeded()
      local money = _G.GetMoney
      finally(function()
        _G.GetMoney = money
      end)
      local Home = ns.Home
      Home.Forget()
      Home.Gather()
      local costly = { "marketStats", "gatherCarry", "resolveLedger", "gatherCrafting" }
      local function runs()
        local out = {}
        for _, name in ipairs(costly) do
          out[name] = Home.runs[name] or 0
        end
        return out
      end
      local before = runs()
      assert.truthy(before.gatherCrafting > 0 and before.resolveLedger > 0 and before.gatherCarry > 0)
      -- your gold changes: the facts are gathered again (gold shows the new amount), the costly pieces are kept
      _G.GetMoney = function()
        return 987654
      end
      env:fire("PLAYER_MONEY")
      env:advance(1)
      local facts = Home.Gather()
      assert.are.equal(987654, facts.myGold)
      assert.are.same(before, runs())
      -- your bags change: crafting (reagents you hold) and the ledger's names run again; the market's pieces don't
      local key = next(AME_DB.holdings)
      local bags = {}
      for id, n in pairs(AME_DB.holdings[key].bags or {}) do
        bags[id] = n
      end
      bags[2589] = (bags[2589] or 0) + 7
      AME_DB.holdings[key].bags = bags
      Home.Gather()
      local after = runs()
      assert.are.equal(before.gatherCrafting + 1, after.gatherCrafting)
      assert.are.equal(before.resolveLedger + 1, after.resolveLedger)
      assert.are.equal(before.gatherCarry, after.gatherCarry)
      assert.are.equal(before.marketStats, after.marketStats)
      -- a new scan: everything that reads the market runs again
      env.now = env.now + 86400
      fullScan({ { 2589, 1200, 10 }, { 4306, 4000, 5 } })
      env:advance(0)
      Home.Gather()
      local scanned = runs()
      assert.are.equal(after.gatherCrafting + 1, scanned.gatherCrafting)
      assert.are.equal(after.gatherCarry + 1, scanned.gatherCarry)
    end)

    it("answers other addons through the public API, and plugs into Baganator", function()
      local corners, refreshed = {}, 0
      _G.Baganator = {
        API = {
          RegisterCornerWidget = function(label, id, onUpdate, onInit, defaultPosition)
            corners[id] = { label = label, onUpdate = onUpdate, onInit = onInit, at = defaultPosition }
            corners[#corners + 1] = id
          end,
          RegisterJunkPlugin = function()
            error("AME leaves junk to Baganator and other addons")
          end,
          RequestItemButtonsRefresh = function()
            refreshed = refreshed + 1
          end,
          RegisterContainerSort = function(label, id, callback)
            corners["sort:" .. id] = { label = label, callback = callback }
          end,
        },
      }
      seeded(function()
        env.sellPrices[4306] = 100000 -- a vendor pays more than a listing nets: VENDOR
      end)
      local api = AzerothMercantileExchange.API.v1
      assert.are.equal(2, (api.GetVersion()))
      assert.is_true(api.IsReady())
      local index = ns.AME:FactionIndex()
      local q = ns.Quote.For(ns.AME:FactionShard(), index, { fresh = false })
      -- the same numbers AME shows: an item ID, a link and an item string are the same item
      assert.are.equal(index.items[2589].market, api.GetMarketPrice(2589))
      assert.are.equal(index.items[2589].market, api.GetMarketPrice("|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r"))
      assert.are.equal(index.items[2589].market, api.GetMarketPrice("item:2589"))
      local net, where = api.GetWorth(2589)
      assert.are.equal(q:Worth(2589), net)
      assert.are.equal("ah", where)
      assert.are.same({ 100000, "vendor" }, { api.GetWorth(4306) })
      assert.are.equal("vendor", api.GetSignal(4306))
      local info = api.GetItemInfo(2589)
      assert.are.equal(index.items[2589].market, info.market)
      assert.are.equal(q:SoldPerDay(2589), info.soldPerDay)
      assert.are.equal("ah", info.worthWhere)
      assert.is_nil(api.GetItemInfo(999999)) -- never seen
      assert.is_nil(api.GetMarketPrice(999999))
      assert.is_nil(api.GetWorth(999999))
      local post = api.GetPostingPrice(2589, 1)
      assert.truthy(post and post.normal and post.normal.price > 0)
      local updates = 0
      api.RegisterForUpdates("spec", function()
        updates = updates + 1
      end)

      -- Baganator: three corners and a sort, registered at login (no junk rule: that's Baganator's own)
      assert.truthy(corners.ame_signal and corners.ame_value and corners.ame_tip)
      -- suggested the first time: the signal top left, the value top right (clear of the stack count); the tip is
      -- the player's to add
      assert.is_nil(corners.ame_tip.at)
      assert.are.equal("top_left", corners.ame_signal.at.corner)
      assert.are.equal("top_right", corners.ame_value.at.corner)
      local button = CreateFrame("Button")
      local text = corners.ame_value.onInit(button)
      assert.is_true(corners.ame_value.onUpdate(text, { itemLink = "item:2589", itemCount = 20 }))
      assert.are.equal(ns.Baganator.SlotMoney(q:Worth(2589) * 20), text:GetText())
      assert.is_false(corners.ame_value.onUpdate(text, { itemLink = "item:999999", itemCount = 1 }))
      local icon = corners.ame_signal.onInit(button)
      assert.is_true(corners.ame_signal.onUpdate(icon, { itemLink = "item:4306" }))
      -- HOLD and WAIT (nothing to do yet) only when asked for: they were on most of a bag
      local getSignal = api.GetSignal
      api.GetSignal = function(item)
        return item == "item:2589:hold" and "hold" or getSignal(item)
      end
      assert.is_false(corners.ame_signal.onUpdate(icon, { itemLink = "item:2589:hold" }))
      ns.Settings:Set("baganatorAllSignals", true)
      assert.is_true(corners.ame_signal.onUpdate(icon, { itemLink = "item:2589:hold" }))
      ns.Settings:Set("baganatorAllSignals", false)
      api.GetSignal = getSignal
      -- the value corner's setting: one item instead of the stack (every value shows, however small)
      ns.Settings:Set("baganatorValue", "each")
      assert.is_true(corners.ame_value.onUpdate(text, { itemLink = "item:2589", itemCount = 20 }))
      assert.are.equal(ns.Baganator.SlotMoney(q:Worth(2589)), text:GetText())
      ns.Settings:Set("baganatorValue", "stack")

      -- an item the game hasn't sent the details of yet: no answer now (nil: Baganator asks again), nothing kept
      local cached = ns.ItemCache.info[3575]
      ns.ItemCache.info[3575] = {}
      local getInfo = _G.C_Item.GetItemInfo
      _G.C_Item.GetItemInfo = function(id)
        if id == 3575 then
          return nil
        end
        return getInfo(id)
      end
      assert.is_nil(corners.ame_value.onUpdate(text, { itemLink = "item:3575", itemCount = 1 }))
      assert.is_nil(ns.Baganator.values["item:3575"])
      _G.C_Item.GetItemInfo = getInfo
      ns.ItemCache.info[3575] = cached

      -- the tip corner: what to do with it, as the Selling tab says (it moves nothing); Sell only when asked for
      local tipText = corners.ame_tip.onInit(button)
      assert.is_false(corners.ame_tip.onUpdate(tipText, { itemLink = "item:2589" }))
      ns.Settings:Set("baganatorSellTip", true)
      assert.is_true(corners.ame_tip.onUpdate(tipText, { itemLink = "item:2589" }))
      assert.truthy(tipText:GetText():find("Sell", 1, true))
      assert.is_true(corners.ame_tip.onUpdate(tipText, { itemLink = "item:4306" }))
      assert.truthy(tipText:GetText():find("Vend", 1, true))
      assert.is_false(corners.ame_tip.onUpdate(tipText, { itemLink = "item:999999" }))

      -- the worth sort: the most valuable stack first, a swap at a time as the slots unlock
      local sort = corners["sort:ame_worth"]
      assert.is_not_nil(sort)
      local bag = {
        [1] = { hyperlink = "|Hitem:2589::::::::|h", stackCount = 1 }, -- one Linen: little
        [2] = false,
        [3] = { hyperlink = "|Hitem:4306::::::::|h", stackCount = 5 }, -- five at 10g each (a vendor's)
      }
      local picks = {}
      local container = _G.C_Container
      _G.C_Container = {
        GetContainerNumSlots = function(b)
          return b == 0 and 3 or 0
        end,
        GetContainerNumFreeSlots = function()
          return 1, 0
        end,
        GetContainerItemInfo = function(b, s)
          return b == 0 and bag[s] or nil
        end,
        PickupContainerItem = function(_, s)
          picks[#picks + 1] = s
          if #picks % 2 == 0 then -- the second click swaps the two slots
            local x, y = picks[#picks - 1], s
            bag[x], bag[y] = bag[y], bag[x]
          end
        end,
      }
      finally(function()
        _G.C_Container = container
      end)
      sort.callback(false, "backpack")
      env:update(3) -- (a swap a frame, as the slots unlock)
      assert.are.same({ 3, 1, 3, 2 }, picks) -- the 10g stack first, then the Linen next to it (the gap closed)
      assert.truthy(bag[1].hyperlink:find("item:4306", 1, true))
      assert.is_nil(ns.Baganator.sorting) -- done
      -- the bank: only while it's open (said in chat), then sorted the same way, the bank's own slots
      local bankBag = {
        [1] = { hyperlink = "|Hitem:2589::::::::|h", stackCount = 1 },
        [2] = { hyperlink = "|Hitem:4306::::::::|h", stackCount = 5 },
      }
      ns.Trading.bankOpen = false
      sort.callback(false, "character_bank")
      env:update(3)
      assert.are.equal(4, #picks)
      ns.Trading.bankOpen = true
      _G.C_Container.GetContainerNumSlots = function(b)
        return (b == 0 and 3) or (b == -1 and 2) or 0
      end
      _G.C_Container.GetContainerItemInfo = function(b, s)
        return (b == 0 and bag[s]) or (b == -1 and bankBag[s]) or nil
      end
      local bankPicks = {}
      _G.C_Container.PickupContainerItem = function(b, s)
        assert.are.equal(-1, b) -- the bags aren't touched
        bankPicks[#bankPicks + 1] = s
        if #bankPicks % 2 == 0 then
          local x, y = bankPicks[#bankPicks - 1], s
          bankBag[x], bankBag[y] = bankBag[y], bankBag[x]
        end
      end
      sort.callback(false, "character_bank")
      env:update(3)
      assert.are.same({ 2, 1 }, bankPicks)
      assert.truthy(bankBag[1].hyperlink:find("item:4306", 1, true))
      assert.is_nil(ns.Baganator.sorting)
      ns.Trading.bankOpen = nil
      sort.callback(false, "warband_bank") -- not a bank AME sorts (said in chat)
      assert.are.equal(2, #bankPicks)

      -- the corners' entries are worked out ahead, in the background, for what's in the bags: drawing a slot then
      -- looks nothing up (the corners are registered as fast)
      local worth, calls = api.GetWorth, 0
      api.GetWorth = function(...)
        calls = calls + 1
        return worth(...)
      end
      ns.Baganator.values = {}
      ns.Baganator:Prime(true)
      drainJobs()
      assert.truthy(calls > 0)
      calls = 0
      local link = bag[1].hyperlink
      assert.is_true(corners.ame_value.onUpdate(text, { itemLink = link, itemCount = 5 }))
      corners.ame_signal.onUpdate(icon, { itemLink = link })
      corners.ame_tip.onUpdate(tipText, { itemLink = link })
      assert.are.equal(0, calls)
      api.GetWorth = worth

      -- the setting (General, Other addons): off, nothing shows and the sort does nothing; Baganator redraws
      local refreshes = refreshed
      ns.Settings:Set("baganator", false)
      ns.Baganator:SettingChanged(false)
      assert.is_false(corners.ame_value.onUpdate(text, { itemLink = "item:2589", itemCount = 20 }))
      assert.is_false(corners.ame_signal.onUpdate(icon, { itemLink = "item:4306" }))
      assert.is_false(corners.ame_tip.onUpdate(tipText, { itemLink = "item:4306" }))
      assert.truthy(refreshed > refreshes)
      ns.Settings:Set("baganator", true)
      ns.Baganator:SettingChanged(true)
      assert.is_true(corners.ame_tip.onUpdate(tipText, { itemLink = "item:4306" }))

      -- new prices: API listeners and Baganator's slots hear of it
      local before = refreshed
      env.now = env.now + 86400
      fullScan({ { 2589, 1200, 10 }, { 4306, 4000, 5 } })
      env:advance(4)
      drainJobs()
      assert.truthy(updates > 0)
      assert.truthy(refreshed > before)
      api.UnregisterForUpdates("spec")
      _G.Baganator = nil
    end)

    it("lets other addons fill shopping lists through the public API, and opens AME at one", function()
      seeded()
      local api = AzerothMercantileExchange.API.v1
      local shop = ns.AME.shopping
      local function find(name)
        for i, l in ipairs(shop:Lists()) do
          if l.name == name then
            return i, l
          end
        end
      end
      -- a new list, from a list of entries: need defaults to 1, a link and an item string are the same item
      assert.is_true(api.SetShoppingList("Kitted: Raid BiS", {
        { item = 2589 },
        { item = "|cffffffff|Hitem:4306::::::::|h[Silk Cloth]|h|r", need = 3 },
        { item = "item:2589" },
      }))
      assert.are.same({ [2589] = 2, [4306] = 3 }, api.GetShoppingList("kitted: raid bis")) -- case ignored
      -- again, as a map: it replaces what the list held, and it's still one list
      local before = #shop:Lists()
      assert.is_true(api.SetShoppingList("Kitted: Raid BiS", { [4306] = 1, [3575] = 2 }))
      assert.are.equal(before, #shop:Lists())
      assert.are.same({ [4306] = 1, [3575] = 2 }, api.GetShoppingList("Kitted: Raid BiS"))
      -- a bad entry changes nothing
      local ok, why = api.SetShoppingList("Kitted: Raid BiS", { { item = "nonsense" } })
      assert.is_nil(ok)
      assert.truthy(why)
      assert.are.same({ [4306] = 1, [3575] = 2 }, api.GetShoppingList("Kitted: Raid BiS"))
      -- adding: more of an item, and a list that wasn't there is made
      assert.is_true(api.AddToShoppingList("Kitted: Raid BiS", 4306, 2))
      assert.are.equal(3, api.GetShoppingList("Kitted: Raid BiS")[4306])
      assert.is_true(api.AddToShoppingList("Kitted: Alts", "item:2589"))
      assert.are.same({ [2589] = 1 }, api.GetShoppingList("Kitted: Alts"))
      assert.is_nil(api.AddToShoppingList("Kitted: Alts", 2589, 0))
      assert.is_nil(api.GetShoppingList("Nothing like it"))
      -- opening it: the Market tab's Lists, at that list
      local i = find("Kitted: Raid BiS")
      assert.is_true(api.OpenShoppingList("Kitted: Raid BiS"))
      assert.are.equal("lists", ns.App.state.params.mode)
      assert.are.equal("shop:" .. i, ns.App.state.params.list)
      assert.is_nil(api.OpenShoppingList("Nothing like it"))
      -- removing
      assert.is_true(api.RemoveShoppingList("Kitted: Alts"))
      assert.is_nil(find("Kitted: Alts"))
      assert.is_nil(api.RemoveShoppingList("Kitted: Alts"))
    end)

    it("after login, item facts for the market index load in the background", function()
      seeded()
      for _ = 1, 40 do -- the login timer starts it
        env:advance(0.5)
      end
      drainJobs()
      assert.is_not_nil(rawget(ns.ItemCache.info, 2589))
    end)

    it("logging in during combat: history and the packed tables wait until it's over", function()
      seeded()
      env:fire("PLAYER_LOGOUT")
      local db, combat = AME_DB, true
      boot({
        pre = function()
          _G.AME_DB = db
          _G.InCombatLockdown = function()
            return combat
          end
        end,
      })
      for _ = 1, 100 do
        env:advance(0.1)
      end
      assert.is_false(ns.AME:HistoryLoaded())
      assert.is_true(ns.Packed.Pending("pricing"))
      combat = false
      for _ = 1, 60 do
        env:advance(0.1)
      end
      assert.is_true(ns.AME:HistoryLoaded())
      assert.is_false(ns.Packed.Pending("pricing"))
      _G.InCombatLockdown = nil
    end)

    it("logging in in a dungeon: prices you have load (in combat too); new work waits until you're out", function()
      seeded()
      local shard = ns.AME:FactionShard()
      env:fire("PLAYER_LOGOUT")
      local db, combat = AME_DB, false
      boot({
        pre = function()
          _G.AME_DB = db
          _G.IsInInstance = function()
            return true, "party"
          end
          _G.InCombatLockdown = function()
            return combat
          end
        end,
      })
      finally(function()
        _G.IsInInstance, _G.InCombatLockdown = nil, nil
      end)
      env:advance(4) -- the login timer: the history loads in the dungeon
      assert.is_true(ns.AME:HistoryLoaded())
      combat = true -- last session's market data is read in combat too, a little each frame
      local stored = false
      ns.AME.jobs:Add("store-test", function()
        stored = true
      end)
      env:update(200)
      assert.is_not_nil(ns.AME:FactionIndex())
      assert.is_not_nil(ns.Tooltip and ns.AME:CachedIndex(shard))
      assert.is_false(stored) -- new work waits
      assert.are.equal(ns.AME.COMBAT_JOB_BUDGET, ns.AME.jobs.budgetMs)
      combat = false
      _G.IsInInstance = function()
        return false, "none"
      end
      env:update(1)
      assert.is_true(stored)
    end)

    it("a market with no saved data, opened in a dungeon: its first build runs; a newer one waits", function()
      seeded()
      local shard = ns.AME:FactionShard()
      ns.AME.indexes[shard], ns.AME.index = nil, nil
      _G.IsInInstance = function()
        return true, "raid"
      end
      finally(function()
        _G.IsInInstance = nil
      end)
      ns.AME:FactionIndex() -- the tooltip asks
      env:update(500)
      assert.is_not_nil(ns.AME:CachedIndex(shard))
      ns.AME:RefreshIndex(shard) -- e.g. new data arrived
      env:update(50)
      assert.is_true(ns.AME:IndexBusy())
    end)

    it("saves the big tables packed at logout, and unpacks them in the background after the next login", function()
      seeded()
      local shard = ns.AME:CurrentShard()
      local variant = ns.ItemKey(2589, 7)
      ns.ItemCache.setName(variant, "Linen Cloth of the Monkey")
      ns.itemStrings[variant] = "item:2589::::::7"
      assert.is_not_nil(AME_DB.pricing[shard][2589])
      local model = AME_DB.pricing[shard][2589]
      env:fire("PLAYER_LOGOUT")
      assert.is_nil(AME_DB.pricing)
      assert.are.equal("string", type(AME_DB.pricingPacked[shard]))
      assert.is_nil(AME_DB.variants)
      assert.truthy(AME_DB.variantsPacked:find("Linen Cloth of the Monkey", 1, true))
      assert.truthy(AME_DB.variantStringsPacked:find("item:2589::::::7", 1, true))

      -- the next login: nothing unpacked during loading, all of it shortly after
      local db = AME_DB
      boot({
        pre = function()
          _G.AME_DB = db
        end,
      })
      assert.is_true(ns.Packed.Pending("pricing"))
      assert.is_true(ns.Packed.Pending("variants"))
      assert.is_nil(ns.ItemCache.variants[variant])
      for _ = 1, 60 do
        env:advance(0.1)
      end
      assert.is_false(ns.Packed.Pending("pricing"))
      assert.is_false(ns.Packed.Pending("variants"))
      assert.are.equal(model, AME_DB.pricing[shard][2589])
      assert.are.equal("Linen Cloth of the Monkey", ns.ItemCache.variants[variant])
      assert.are.equal(variant, ns.ItemCache.KeyByName("Linen Cloth of the Monkey"))
      assert.are.equal("item:2589::::::7", ns.itemStrings[variant])

      -- needed before the background is done: unpacked on the spot
      env:fire("PLAYER_LOGOUT")
      db = AME_DB
      boot({
        pre = function()
          _G.AME_DB = db
        end,
      })
      assert.is_true(ns.Packed.Pending("pricing"))
      assert.truthy(ns.Pricing.Samples(AME_DB.pricingPacked == nil and ns.Posting.Pricing()[shard][2589]) >= 1)
      assert.is_false(ns.Packed.Pending("pricing"))
      assert.are.equal(variant, ns.ItemCache.KeyByName("Linen Cloth of the Monkey"))
    end)

    it("logout saves each market index from text made before it: restored, or encoded in the background", function()
      seeded()
      local AME, shard = ns.AME, ns.AME:CurrentShard()
      local encode, encodes = ns.MarketIndex.Encode, 0
      ns.MarketIndex.Encode = function(...)
        encodes = encodes + 1
        return encode(...)
      end
      finally(function()
        ns.MarketIndex.Encode = encode
      end)
      -- built and settled: its text was made by a background job
      drainJobs()
      local built = AME:CachedIndex(shard)
      assert.is_string(built.savedText)
      encodes = 0
      AME:SaveIndexes()
      assert.are.equal(0, encodes)
      assert.are.equal(built.savedText, AME_DB.indexCache[shard].s)
      -- restored at the next login: saved again as it came, nothing encoded
      AME.indexes, AME.index, AME.indexShard = {}, nil, nil
      AME:RestoreIndexes()
      drainJobs()
      local restored = AME:CachedIndex(shard)
      assert.are.equal(built.savedText, restored.savedText)
      encodes = 0
      AME:SaveIndexes()
      assert.are.equal(0, encodes)
      -- a logout before the background job got to a new index: encoded then, the same text
      fullScan({ { 2589, 2000, 10 } })
      drainJobs()
      local fresh = AME:CachedIndex(shard)
      local text = fresh.savedText
      fresh.savedText = nil
      AME.jobs:Cancel("save-index-" .. shard)
      encodes = 0
      AME:SaveIndexes()
      assert.are.equal(1, encodes)
      assert.are.equal(text, AME_DB.indexCache[shard].s)
    end)

    it("saves market indexes at logout and uses them at the next login, rebuilding only what changed", function()
      seeded()
      local shard = ns.AME:CurrentShard()
      local built = ns.AME:CachedIndex(shard)
      assert.is_not_nil(built)
      env:fire("PLAYER_LOGOUT")
      assert.truthy(AME_DB.indexCache[shard].s:find("|"))

      -- next session, nothing new since: the saved index is used as is, no rebuild
      local AME = ns.AME
      AME.indexes, AME.index, AME.indexShard = {}, nil, nil
      AME:RestoreIndexes()
      drainJobs()
      local restored = AME:CachedIndex(shard)
      assert.are.equal(built.count, restored.count)
      assert.are.equal(built.items[2589].market, restored.items[2589].market)
      assert.is_false(AME:IndexBusy())

      -- saved by an older version (no vendor prices yet): shown, then rebuilt once
      AME:SaveIndexes()
      AME_DB.indexCache[shard].v = nil
      AME.indexes, AME.index, AME.indexShard = {}, nil, nil
      AME:RestoreIndexes()
      for _ = 1, 50 do
        if AME:IndexBusy() then
          break
        end
        env:update(1)
      end
      assert.is_true(AME:IndexBusy())
      drainJobs()
      assert.is_false(AME:IndexBusy())

      -- the history changed since it was saved: shown right away (stale), rebuilt in the background
      AME:SaveIndexes()
      fullScan({ { 2589, 2000, 10 } })
      drainJobs()
      AME.indexes, AME.index, AME.indexShard = {}, nil, nil
      AME:RestoreIndexes()
      local steps = 0
      while not AME:CachedIndex(shard) and steps < 50 do -- the restore job runs first
        env:update(1)
        steps = steps + 1
      end
      assert.is_not_nil(AME:CachedIndex(shard))
      assert.is_true(AME:IndexBusy()) -- the rebuild is under way
      ns.App:Toggle()
      for _ = 1, 40 do
        env:update(1)
        if not AME:IndexBusy() then
          break
        end
        env:advance(0.6) -- the footer checks twice a second
      end
      drainJobs()
      assert.is_false(AME:IndexBusy())
      assert.are_not.equal(restored, AME:CachedIndex(shard)) -- swapped for the fresh one
    end)

    it(
      "/amedev lag: measures each fight per addon with the game's addon profiler, and says who held frames up",
      function()
        seeded()
        local names = { "AzerothMercantileExchange", "SlowAddon", "QuickAddon" }
        local cost = { AzerothMercantileExchange = 0.2, SlowAddon = 6, QuickAddon = 0.5 } -- ms a frame
        local over5 = { SlowAddon = 0 }
        rawset(C_AddOns, "GetNumAddOns", function()
          return #names
        end)
        local info = C_AddOns.GetAddOnInfo
        rawset(C_AddOns, "GetAddOnInfo", function(i)
          if type(i) == "number" then
            return names[i]
          end
          return info(i)
        end)
        rawset(C_AddOns, "IsAddOnLoaded", function()
          return true
        end)
        rawset(Enum, "AddOnProfilerMetric", { LastTime = 1, CountTimeOver5Ms = 2, CountTimeOver50Ms = 3 })
        _G.C_AddOnProfiler = {
          IsEnabled = function()
            return true
          end,
          GetAddOnMetric = function(name, m)
            if m == 1 then
              over5[name] = (over5[name] or 0) + ((cost[name] or 0) > 5 and 1 or 0)
              return cost[name]
            end
            return m == 2 and over5[name] or 0
          end,
        }
        finally(function()
          _G.C_AddOnProfiler = nil
        end)
        -- off until asked: nothing measured, nothing kept
        env:slash("AMEDEV", "lag")
        assert.is_nil(AME_DB.dev and AME_DB.dev.lag)
        env:fire("PLAYER_REGEN_DISABLED")
        env:update(60)
        env:fire("PLAYER_REGEN_ENABLED")
        assert.is_nil(AME_DB.dev and AME_DB.dev.lag)
        env:slash("AMEDEV", "on") -- on: every fight is measured
        assert.is_true(AME_DB.dev.lag.armed)
        env:fire("PLAYER_REGEN_DISABLED")
        env:update(60)
        env:fire("PLAYER_REGEN_ENABLED")
        local report = AME_DB.dev.lag.reports[1]
        assert.are.equal("fight", report.label)
        assert.are.equal(60, report.frames)
        assert.are.equal("SlowAddon", report.top[1].name)
        assert.are.equal(360, report.top[1].ms)
        assert.are.equal(60, report.top[1].over5)
        -- a fight too short to say anything: no report
        env:fire("PLAYER_REGEN_DISABLED")
        env:update(3)
        env:fire("PLAYER_REGEN_ENABLED")
        assert.are.equal(1, #AME_DB.dev.lag.reports)
        -- disarmed: fights aren't measured
        env:slash("AMEDEV", "lag")
        env:fire("PLAYER_REGEN_DISABLED")
        env:update(60)
        env:fire("PLAYER_REGEN_ENABLED")
        assert.are.equal(1, #AME_DB.dev.lag.reports)
      end
    )

    it("/amedev send: a tester whispers their profiler report; /amedev receive keeps it", function()
      seeded()
      env:slash("AMEDEV", "on")
      env:slash("AMEDEV", "hud")
      env:update(70)
      local sent = {}
      _G.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() end,
        SendAddonMessage = function(prefix, msg, channel, target)
          sent[#sent + 1] = { prefix = prefix, msg = msg, channel = channel, target = target }
        end,
      }
      finally(function()
        _G.C_ChatInfo = nil
      end)
      env:slash("AMEDEV", "send Developer")
      for _ = 1, 600 do
        env:advance(1.1)
      end
      assert.is_true(#sent >= 1)
      assert.are.equal("Developer", sent[1].target)
      for _, m in ipairs(sent) do
        assert.is_true(#m.msg <= 255)
      end
      -- not taking reports: ignored
      env:fire("CHAT_MSG_ADDON", sent[1].prefix, sent[1].msg, "WHISPER", "Tester")
      assert.is_nil(AME_DB.dev.received)
      env:slash("AMEDEV", "receive") -- on until /amedev receive again
      env:advance(3600)
      for i = #sent, 1, -1 do -- in any order
        env:fire("CHAT_MSG_ADDON", sent[i].prefix, sent[i].msg, "WHISPER", "Tester")
      end
      local got = AME_DB.dev.received.Tester.report
      assert.are.equal(ns.VERSION, got.ame)
      assert.is_true(#got.minutes >= 1)
      assert.is_table(got.jobs)
      assert.truthy(table.concat(ns.Dev.Hud.Lines({}), " "):find("receiving", 1, true))
      env:slash("AMEDEV", "receive")
      assert.is_nil(AME_DB.dev.receiving)
      assert.truthy(table.concat(ns.Dev.Hud.Lines({}), " "):find("not receiving", 1, true))
      -- no name: the developer
      sent = {}
      env:slash("AMEDEV", "send")
      assert.are.equal("Tyken Evanion", sent[1].target)
      -- off: measuring stops, the hud goes away, what was kept stays
      env:slash("AMEDEV", "off")
      assert.is_nil(AME_DB.dev.on)
      assert.is_nil(AME_DB.dev.lag.armed)
      assert.is_nil(AME_DB.dev.hud.on)
      local runs = AME_DB.dev.frames.n
      ns.AME.jobs:Add("after-off", function() end)
      env:update(30)
      assert.are.equal(runs, AME_DB.dev.frames.n)
    end)

    it("/amedev hud: a box on screen with what AME is doing", function()
      seeded()
      env:slash("AMEDEV", "hud")
      assert.is_nil(AME_DB.dev and AME_DB.dev.hud) -- the profiler's off
      env:slash("AMEDEV", "on")
      env:slash("AMEDEV", "hud")
      assert.is_true(AME_DB.dev.hud.on)
      ns.AME.jobs:Add("index-test", function()
        for _ = 1, 3 do
          coroutine.yield()
        end
      end)
      local text = table.concat(ns.Dev.Hud.Lines({}), "\n")
      assert.truthy(text:find("jobs: index-test", 1, true), text)
      assert.truthy(text:find("Lua memory", 1, true), text)
      -- sync kept / turned down, since the box came on
      local state = {}
      ns.Dev.Hud.Lines(state)
      ns.SyncService.stats.syncReceived = (ns.SyncService.stats.syncReceived or 0) + 2
      ns.SyncService.stats.syncRejected = (ns.SyncService.stats.syncRejected or 0) + 1
      ns.SyncService:CountRejection("undecodable")
      text = table.concat(ns.Dev.Hud.Lines(state), "\n")
      assert.truthy(text:find("accepted |cff66dd772|r", 1, true), text)
      assert.truthy(text:find("1|r (undecodable 1)", 1, true), text)
      env:update(70) -- a little over a second of frames: one line logged
      assert.is_true(#AME_DB.dev.hudLog.seconds >= 1)
      env:slash("AMEDEV", "hud")
      assert.is_false(AME_DB.dev.hud.on)
    end)

    it("background work waits out combat, unless AME's window is open (then on a smaller budget)", function()
      seeded()
      local fighting = true
      _G.InCombatLockdown = function()
        return fighting
      end
      finally(function()
        _G.InCombatLockdown = nil
      end)
      local ran = 0
      ns.AME.jobs:Add("test", function()
        ran = ran + 1
      end)
      env:update(5)
      assert.are.equal(0, ran)
      ns.App:Toggle() -- the window open: you asked for something
      env:update(1)
      assert.are.equal(1, ran)
      assert.are.equal(ns.AME.COMBAT_JOB_BUDGET, ns.AME.jobs.budgetMs)
      fighting = false
      ns.AME.jobs:Add("test", function()
        ran = ran + 1
      end)
      env:update(1)
      assert.are.equal(2, ran)
      assert.are.equal(ns.AME.JOB_BUDGET, ns.AME.jobs.budgetMs)
    end)

    it("in a dungeon, raid, battleground or arena, background work waits", function()
      seeded()
      local kind = "pvp"
      _G.IsInInstance = function()
        return kind ~= "none", kind
      end
      finally(function()
        _G.IsInInstance = nil
      end)
      local ran = 0
      ns.AME.jobs:Add("test", function()
        ran = ran + 1
      end)
      env:update(5)
      assert.are.equal(0, ran)
      assert.is_true((ns.Quiet()))
      ns.App:Toggle() -- the window open: you asked for something, at the full budget (not in combat)
      env:update(1)
      assert.are.equal(1, ran)
      assert.are.equal(ns.AME.JOB_BUDGET, ns.AME.jobs.budgetMs)
      ns.App:Toggle()
      kind = "none" -- the open world
      assert.is_false((ns.Quiet()))
      ns.AME.jobs:Add("test", function()
        ran = ran + 1
      end)
      env:update(1)
      assert.are.equal(2, ran)
    end)

    it("at the auction house AME's window opens; it stays open after it only if it was open before", function()
      seeded()
      env:fire("AUCTION_HOUSE_CLOSED")
      assert.is_false(ns.App.frame:IsShown())
      env:fire("AUCTION_HOUSE_SHOW")
      env:advance(0.1)
      assert.is_true(ns.App.frame:IsShown())
      env:fire("AUCTION_HOUSE_CLOSED")
      assert.is_false(ns.App.frame:IsShown()) -- the AH opened it: it closes with it
      -- "Use the game's AH": the game's window, AME's beside it only when asked for
      ns.Settings:Set("ahMode", "game")
      env:fire("AUCTION_HOUSE_SHOW")
      env:advance(0.1)
      assert.is_false(ns.App.frame:IsShown())
      env:fire("AUCTION_HOUSE_CLOSED")
      ns.Settings:Set("openWithAH", true)
      env:fire("AUCTION_HOUSE_SHOW")
      env:advance(0.1)
      assert.is_true(ns.App.frame:IsShown())
      env:fire("AUCTION_HOUSE_CLOSED")
      assert.is_false(ns.App.frame:IsShown())
      -- open before the auction house: stays open
      ns.App:Show()
      env:fire("AUCTION_HOUSE_SHOW")
      env:advance(0.1)
      env:fire("AUCTION_HOUSE_CLOSED")
      assert.is_true(ns.App.frame:IsShown())
    end)

    it("with the game's auction house window, AME sits against it and its Item page follows it", function()
      seeded()
      local T = ns.AHTakeover
      local ah = CreateFrame("Frame", nil, UIParent)
      ah:SetSize(800, 500)
      ah:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
      ah.GetRight = function()
        return 800
      end
      ah.CloseButton = CreateFrame("Button", nil, ah)
      ah.ItemSellFrame = { SetItem = function() end }
      _G.AuctionHouseFrame = ah
      local uiRight = UIParent.GetRight
      rawset(UIParent, "GetRight", function()
        return 2560
      end)
      finally(function()
        _G.AuctionHouseFrame = nil
        rawset(UIParent, "GetRight", uiRight)
        T.docked = nil
      end)
      env:fire("AUCTION_HOUSE_CLOSED")
      ns.Settings:Set("ahMode", "game")
      ns.Settings:Set("openWithAH", true)
      env:fire("AUCTION_HOUSE_SHOW")
      env:advance(0.1)
      local w = ns.App.frame
      assert.is_true(w:IsShown())
      assert.is_true(T.docked)
      local point, to, rel, x = unpack(w.points[#w.points])
      assert.equals("TOPLEFT", point)
      assert.equals(ah, to)
      assert.equals("TOPRIGHT", rel)
      assert.equals(6, x)
      -- a size you pick there is kept, the dock's place isn't
      AME_DB.app.x, AME_DB.app.y = 111, 222
      ns.App:SavePlace()
      assert.equals(111, AME_DB.app.x)

      -- the Item page follows a search in the game's window, and the sell slot; other pages stay put
      ns.App:Go("item", { item = 2589 })
      env:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
      env:advance(0.3)
      assert.equals(2592, select(2, ns.App:Current()).item)
      env:fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 2589 })
      env:advance(0.3)
      assert.equals(2589, select(2, ns.App:Current()).item)
      ns.App:Go("market", { mode = "screener" })
      env:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
      env:advance(0.3)
      assert.equals("market", (ns.App:Current()))

      -- off in Settings: back to its own place; on again docks; so does leaving the auction house
      ns.SettingsScreen.Apply("dockBesideAH", false)
      assert.is_nil(T.docked)
      local _
      _, to, rel, x = unpack(w.points[#w.points])
      assert.equals(UIParent, to)
      assert.equals("BOTTOMLEFT", rel)
      assert.equals(111, x)
      ns.SettingsScreen.Apply("dockBesideAH", true)
      assert.is_true(T.docked)
      env:fire("AUCTION_HOUSE_CLOSED")
      assert.is_nil(T.docked)

      -- AME's own window as the auction house: neither
      ns.Settings:Set("ahMode", "ame")
      env:fire("AUCTION_HOUSE_SHOW")
      env:advance(0.1)
      assert.is_nil(T.docked)
      ns.App:Go("item", { item = 2589 })
      env:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
      env:advance(0.3)
      assert.equals(2589, select(2, ns.App:Current()).item)
      env:fire("AUCTION_HOUSE_CLOSED")
    end)

    it("Crafting with its data addon installed but not loaded yet (load on demand): offered in Settings", function()
      -- the client says a load-on-demand addon that isn't loaded "isn't loadable", reason DEMAND_LOADED
      boot({
        pre = function()
          env.addons = { AzerothMercantileExchange_Crafting = "DEMAND_LOADED" }
        end,
      })
      _G.AME_CraftingData = nil
      ns.CraftingData.data = nil
      assert.is_true(ns.CraftingData:Installed())
      -- switched off in the addon list: not installed
      env.addons.AzerothMercantileExchange_Crafting = "DISABLED"
      assert.is_false(ns.CraftingData:Installed())
      env.addons = nil
    end)
    it("scroll panes measure their content and scroll only as far as it goes", function()
      boot()
      local parent = CreateFrame("Frame")
      local pane = ns.Widgets.ScrollPane(parent)
      pane:SetSize(300, 200)
      local child = CreateFrame("Frame", nil, pane.content)
      child.GetBottom = function()
        return -488 -- content top is at 1 in the stub: 489 tall + 12 margin
      end
      pane.content.GetChildren = function()
        return child
      end
      pane:Measure()
      assert.are.equal(501, pane.content:GetHeight())
      assert.are.equal(301, pane:Range())
      pane.scripts.OnMouseWheel(pane, -1)
      assert.are.equal(40, pane:GetVerticalScroll())
      pane:SetScroll(9999)
      assert.are.equal(301, pane:GetVerticalScroll())
      child:Hide()
      pane:Measure() -- nothing shown below the top: no scrolling
      assert.are.equal(0, pane:GetVerticalScroll())
    end)

    it("builds the market index after scans and feeds the screener", function()
      seeded()
      assert.is_not_nil(ns.AME.index)
      assert.are.equal(2, ns.AME.index.count)
    end)

    it("the colour-blind palette; how fresh each auction house's data is", function()
      seeded()
      -- colour-blind palette: gains and BUY turn blue, losses and SELL orange (text and chart colours)
      local green = ns.HEX.good
      ns.SettingsScreen.Apply("colorBlind", true)
      assert.is_true(ns.Settings:Get("colorBlind"))
      assert.are.equal("56b4e9", ns.HEX.good)
      assert.truthy(ns.Widgets.Signal("buy"):find("56b4e9"))
      assert.are.equal(0.9, ns.Widgets.COLORS.down[1])
      ns.SettingsScreen.Apply("colorBlind", false)
      assert.are.equal(green, ns.HEX.good)
      -- sharing: the newest full scan of each auction house, your own faction's first
      local fresh = ns.UI:Freshness()
      assert.are.equal("Horde", fresh[1].house)
      assert.is_number(fresh[1].t)
      assert.are.equal(UnitName("player"), fresh[1].src)
      assert.are.equal(2, fresh[1].items)
      assert.are.equal("Neutral", fresh[2].house)
      assert.is_nil(fresh[3].t)
    end)

    it("guides: a scan's progress in the status text, and one-time hints", function()
      seeded()
      -- a full scan being read shows its real progress in the status row
      ns.AME.ingest.reading, ns.AME.ingest.progress = true, { done = 12345, total = 60000 }
      assert.truthy(ns.UI:FooterRight():find("12,345 / 60,000", 1, true))
      ns.AME.ingest.reading = false
      assert.is_nil(ns.UI:FooterRight():find("Reading scan", 1, true))
      -- one-time hints: shown until "Got it"
      local anchor = CreateFrame("Frame")
      local hint = ns.Widgets.Hint(anchor, "test", "Hello")
      assert.is_not_nil(hint)
      hint.ok.scripts.OnClick(hint.ok)
      assert.is_true(AME_DB.settings.hintsSeen.test)
      assert.is_nil(ns.Widgets.Hint(anchor, "test", "Hello"))
    end)

    it("the redesigned Market: watching an item from its menu stars its row at once", function()
      seeded()
      env:fire("AUCTION_HOUSE_CLOSED")
      SlashCmdList.AZEROTHMERCANTILEEXCHANGE("")
      ns.App:Go("market", { mode = "screener" })
      drainJobs()
      env:advance(1)
      local dt = ns.App.renderer:Frame("market.table").dt
      local row = dt.rows[1]
      local id = row.itemID
      assert.truthy(id)
      assert.is_falsy(row.star.watched)
      -- the item menu's Add to watchlist (one list): the list changes, then the windows are told
      ns.AME.watch:Toggle(1, id)
      ns.UI:WatchChanged()
      env:advance(1)
      row = ns.App.renderer:Frame("market.table").dt.rows[1]
      assert.are.equal(id, row.itemID)
      assert.is_true(row.star.watched)
    end)

    it("watches an item, and an alert on it fires after a scan: chat, the notifications, the info-bar feed", function()
      seeded()
      local id = 2589
      ns.UI:StarClicked(nil, id)
      assert.is_true(ns.AME.watch:Has(1, id))
      -- an alert: below a price far above the current market
      ns.AME.watch:SetAlert(id, { below = 1000 * 10000 + 5000 })
      assert.are.equal(1000 * 10000 + 5000, ns.AME.watch:Alert(id).below)
      fullScan({ { 2589, 900, 10 }, { 4306, 4000, 5 } })
      drainJobs()
      assert.is_true(env:chatContains("Alert:"))
      assert.is_true(env:chatContains("dropped to"))
      -- the notifications keep it
      local list = ns.AME.notices:List()
      assert.truthy(list[1].text:find("dropped to"), list[1].text)
      -- and info bars (Titan Panel and the like) read it from the LibDataBroker feed
      local feed = LibStub("LibDataBroker-1.1"):GetDataObjectByName(ns.Launcher.FEED)
      assert.are.equal("data source", feed.type)
      assert.truthy(feed.text:find("1 new"), feed.text)
      local tip = wow.newObject("GameTooltip")
      local said = {}
      tip.AddDoubleLine = function(_, left)
        said[#said + 1] = left
      end
      feed.OnTooltipShow(tip)
      assert.truthy(said[1] and said[1]:find("dropped to"), tostring(said[1]))
    end)

    it("ignores an outrageous one-day price in the index and on the item page", function()
      boot()
      env.npcFaction = "Horde"
      env:fire("AUCTION_HOUSE_SHOW")
      for d = 0, 9 do
        env.now = env.now + 86400
        local price = d == 5 and 10000 or 1000 -- one day with a single 10x listing
        fullScan({ { 2589, price, 1 } })
      end
      env:advance(4)
      drainJobs()
      local s = ns.AME.index.items[2589]
      assert.are.equal(1, s.outliers)
      assert.is_true(s.avg30 < 1500)
    end)

    it("a recipe's tooltip shows what it makes at market, and what a craft earns after reagents", function()
      seeded()
      ns.CraftingData:Use({
        recipes = { [7001] = { 197, 4306, 1, 50, 75, 2589, 2 } }, -- 2 Linen -> 1 Silk, say
        items = { [99001] = { 197, 50, 7001 } }, -- the pattern teaching it
      })
      finally(function()
        ns.CraftingData:Use(nil)
      end)
      local rows = ns.Tooltip.RecipeLines(99001)
      assert.truthy(rows[1][1]:find("Makes", 1, true), rows[1][1])
      assert.truthy(rows[1][2]:find("[sgc]"), rows[1][2]) -- a price
      assert.truthy(rows[2][1]:find("Per craft", 1, true))
      assert.is_nil(ns.Tooltip.RecipeLines(2589)) -- not a recipe
      -- the Crafting tab's prices: a recipe you know makes the linen for less than it costs, so the craft earns more
      local before = ns.CraftModel.Craft():Evaluate(ns.CraftingData:Recipe(7001)).profit
      ns.CraftingData.data.vendor = { [2320] = 1 } -- a vendor's thread, a copper each
      AME_DB.crafting = {
        catalog = { [197] = { at = 1, recipes = { [7002] = { out = 2589, min = 1, max = 1, r = { { 2320, 1 } } } } } },
        chars = { [ns.Trading.CharKey()] = { professions = { [197] = { at = 1, learned = { [7002] = true } } } } },
      }
      local after = ns.CraftModel.Craft():Evaluate(ns.CraftingData:Recipe(7001)).profit
      assert.is_true(after > before, after .. " vs " .. before)
      assert.are.equal(ns.Tooltip.RecipeLines(99001)[2][2], ns.Widgets.SignedMoney(after, { full = true }))
    end)

    it("tooltips use your faction's auction house even right after visiting the goblin AH", function()
      boot()
      env.npcFaction = "Horde"
      env:fire("AUCTION_HOUSE_SHOW")
      fullScan({ { 2589, 1000, 10 } }) -- 1s each at the Horde AH
      env:fire("AUCTION_HOUSE_CLOSED")
      env.npcFaction = nil
      env:fire("AUCTION_HOUSE_SHOW")
      fullScan({ { 2589, 5000, 10 } }) -- 5s each at the goblin AH
      env:advance(4)
      drainJobs()
      assert.are.equal("Neutral", ns.AME:CurrentHouse())
      local s = ns.Tooltip.Summary(2589)
      assert.are.equal(100, s.market)
      -- the goblin AH pays far more, even after its cut: the tooltip says so, and Shift compares both
      local _, opts = ns.Tooltip.Gather(2589, true)
      assert.are.equal("Horde AH", opts.house)
      assert.truthy(opts.better and opts.better > 3, tostring(opts.better)) -- 4.25s vs 0.95s
      assert.are.equal(2, #opts.houses)
      assert.is_true(opts.houses[1].mine)
    end)

    it("Record reads the professions not recorded yet, one a click, and follows the spellbook", function()
      -- the game: Cooking 120 and First Aid 40 in the spellbook, each lists one recipe while its window is open
      local book = { { "Cooking", nil, 120, 150, nil, nil, 185 }, { "First Aid", nil, 40, 75, nil, nil, 129 } }
      local open, opened, closed, frame = nil, {}, 0, nil
      local function client()
        frame = CreateFrame("Frame")
        frame:Hide()
        rawset(_G, "ProfessionsFrame", frame)
        rawset(_G, "GetProfessions", function()
          return nil, nil, nil, book[2] and 2 or nil, book[1] and 1 or nil
        end)
        rawset(_G, "GetProfessionInfo", function(i)
          return unpack(book[i])
        end)
        rawset(_G, "C_TradeSkillUI", {
          IsTradeSkillReady = function()
            return open ~= nil
          end,
          GetBaseProfessionInfo = function()
            local names = { [185] = "Cooking", [129] = "First Aid", [171] = "Alchemy" }
            return open and { professionID = open, professionName = names[open], skillLevel = 1, maxSkillLevel = 75 }
              or { professionID = 0 }
          end,
          GetAllRecipeIDs = function()
            return open and { open * 10 } or {}
          end,
          GetRecipeSchematic = function(id)
            return { outputItemID = id + 1, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = {} }
          end,
          GetRecipeInfo = function(id)
            return { recipeID = id, learned = true }
          end,
          OpenTradeSkill = function(line)
            open = line
            opened[#opened + 1] = line
            frame:Show()
            env:fire("TRADE_SKILL_SHOW")
            env:fire("TRADE_SKILL_LIST_UPDATE")
          end,
          CloseTradeSkill = function()
            open = nil
            closed = closed + 1
            frame:Hide()
            env:fire("TRADE_SKILL_CLOSE")
          end,
        })
      end
      finally(function()
        for _, k in ipairs({ "C_TradeSkillUI", "ProfessionsFrame", "GetProfessions", "GetProfessionInfo" }) do
          rawset(_G, k, nil)
        end
      end)
      boot({ pre = client })
      local function wait() -- a second at a time: each step's timers start the next
        for _ = 1, 12 do
          env:advance(1)
        end
      end
      wait()
      local P = ns.Professions
      local me = AME_DB.crafting.chars[ns.Trading.CharKey()]
      -- nothing opens by itself (the game opens a profession for an addon only on a click)
      assert.are.same({}, opened)
      assert.are.same({ 129, 185 }, P:Unread()) -- in the spellbook's order
      -- each click reads one: opened, recorded, closed
      assert.is_true(P:RecordNext())
      assert.is_false(P:RecordNext()) -- one at a time
      wait()
      assert.are.same({ 129 }, opened)
      assert.are.equal(1, closed)
      assert.is_nil(open)
      assert.is_true(me.professions[129].learned[1290])
      assert.are.same({ 185 }, P:Unread())
      assert.is_true(P:RecordNext())
      wait()
      assert.is_true(me.professions[185].learned[1850])
      assert.are.same({}, P:Unread())
      assert.is_false(P:RecordNext())
      -- a profession learned (a new character's first): Record counts it
      book[2] = { "Alchemy", nil, 1, 75, nil, nil, 171 }
      env:fire("SKILL_LINES_CHANGED")
      assert.are.same({ 171 }, P:Unread())
      -- skill gained with no window open: the record follows the spellbook
      book[1][3] = 125
      env:fire("SKILL_LINES_CHANGED")
      assert.are.equal(125, me.professions[185].skill)
      -- a window you opened yourself is left alone
      frame:Show()
      assert.is_false(P:RecordNext())
      frame:Hide()
      -- and the next one learned
      assert.is_true(P:RecordNext())
      wait()
      assert.is_true(me.professions[171].learned[1710])
      assert.are.equal(3, #opened)
    end)

    it("the profession window: profit on each recipe, the bar for the picked one, and the craft queue", function()
      boot()
      env.npcFaction = "Horde"
      env:fire("AUCTION_HOUSE_SHOW")
      -- bars 1s 20c, cloth 45c, gauntlets 20s at the Horde AH
      fullScan({ { 3860, 6000, 50 }, { 4338, 3600, 80 }, { 7919, 10000, 5 } }) -- buyouts for the whole stack
      env:fire("AUCTION_HOUSE_CLOSED")
      env:advance(4)
      drainJobs()
      local crafted = {}
      rawset(_G, "C_TradeSkillUI", {
        IsTradeSkillReady = function()
          return true
        end,
        GetBaseProfessionInfo = function()
          return { professionID = 164, professionName = "Blacksmithing", skillLevel = 230, maxSkillLevel = 300 }
        end,
        GetAllRecipeIDs = function()
          return { 100 }
        end,
        GetRecipeSchematic = function(id)
          if id == 100 then
            return {
              outputItemID = 7919,
              quantityMin = 1,
              quantityMax = 1,
              reagentSlotSchematics = {
                { reagentType = 1, quantityRequired = 6, reagents = { { itemID = 3860 } } },
                { reagentType = 1, quantityRequired = 4, reagents = { { itemID = 4338 } } },
                { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 2880 } } }, -- a vendor's flux
              },
            }
          end
        end,
        GetRecipeInfo = function(id)
          return id == 100 and { recipeID = 100, learned = true, numAvailable = 1 } or nil
        end,
        CraftRecipe = function(id, n)
          crafted[#crafted + 1] = { id, n }
        end,
      })
      local page = { SelectRecipe = function() end, SchematicForm = { Init = function() end } }
      local frame = CreateFrame("Frame")
      rawset(frame, "CraftingPage", page)
      rawset(_G, "ProfessionsFrame", frame)
      rawset(_G, "ProfessionsRecipeListRecipeMixin", { Init = function() end })
      finally(function()
        rawset(_G, "C_TradeSkillUI", nil)
        rawset(_G, "ProfessionsFrame", nil)
        rawset(_G, "ProfessionsRecipeListRecipeMixin", nil)
      end)
      AME_DB.holdings[ns.Trading.CharKey()] = { bags = { [3860] = 4, [4338] = 20 } }
      ns.CraftingData.data = { vendor = { [2880] = 100 }, recipes = {}, items = {} } -- a vendor sells flux for 1s
      env:fire("ADDON_LOADED", "Blizzard_Professions")
      local PB = ns.ProfessionBar
      assert.is_true(PB.attached)
      assert.is_nil(PB.bar) -- nothing of its own under the window: the frame beside it shows the numbers
      ns.Professions:Record() -- the window is recorded: who knows what
      -- picking a recipe: cost (6 bars + 4 cloth + 2 flux = 11s), sells for 19s after the 5% cut, profit 8s
      page:SelectRecipe({ recipeID = 100 })
      assert.are.equal(100, PB.selected)
      local craft, quote = ns.CraftModel.Craft()
      local sum = PB.Summary(PB:SelectedRecipe(), craft, 1, PB.Unclaimed(), quote)
      assert.are.equal(1100, sum.cost)
      assert.are.equal(1900, sum.sells)
      assert.are.equal(800, sum.profit)
      assert.are.equal(240, sum.toBuy) -- 2 bars short
      -- a row in the recipe list gets its profit
      local rowFrame = CreateFrame("Frame")
      rawget(_G, "ProfessionsRecipeListRecipeMixin").Init(rowFrame, {
        GetData = function()
          return { recipeInfo = { recipeID = 100 } }
        end,
      })
      local fs = rawget(rowFrame, "ameProfit")
      assert.truthy(fs:GetText():find("8s"), fs:GetText())
      -- queue it: the plan buys the 2 missing bars, then crafts
      PB.Queue():Add(100, 1)
      assert.are.same({ { recipe = 100, count = 1 } }, AME_DB.craftQueue.items)
      local plan = PB.Plan()
      assert.are.equal(1, #plan.steps)
      assert.is_true(plan.steps[1].mine)
      assert.are.equal(240, plan.toBuy)
      PB:QueueToShopping()
      local list
      for _, l in ipairs(ns.AME.shopping:Lists()) do
        if l.name == "Craft queue" then
          list = l
        end
      end
      assert.are.equal(6, list.items[3860].need) -- the whole need: the list counts down from what you hold
      -- ... from the same places the queue drew from, so it asks for what the queue buys and no more
      local progress = ns.Shopping.Progress(list.items, ns.Holdings.Of("usable"), nil)
      for _, r in ipairs(progress) do
        if r.itemID == 3860 then
          assert.are.equal(2, r.missing)
        end
      end
      assert.are.equal(2, list.items[2880].need) -- a vendor's reagent too: the vendor panel buys it
      -- the list follows the queue: emptied, it asks for nothing; queued again, for the same again
      local saved = AME_DB.craftQueue.items
      PB.Queue():Clear()
      env:advance(1)
      assert.is_nil(next(list.items))
      PB.Queue():Add(saved[1].recipe, saved[1].count)
      env:advance(1)
      assert.are.equal(6, list.items[3860].need)
      -- craft next, and the finished craft counts off the queue
      PB:CraftNext()
      assert.are.same({ { 100, 1 } }, crafted)
      env:fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 100)
      assert.are.equal(0, #AME_DB.craftQueue.items)
    end)

    it(
      "the AME shopping tab on the auction house: search each item in turn, then buy with the game's purchase",
      function()
        boot()
        local ahFrame = CreateFrame("Frame")
        ahFrame.CloseButton = CreateFrame("Button", nil, ahFrame)
        local firstTab = CreateFrame("Button")
        rawset(ahFrame, "Tabs", { firstTab })
        rawset(ahFrame, "tabsForDisplayMode", {})
        rawset(ahFrame, "SetDisplayMode", function(self, mode)
          for _, n in ipairs(mode) do
            rawget(self, n):Show()
          end
        end)
        rawset(_G, "AuctionHouseFrame", ahFrame)
        rawset(_G, "AuctionHouseFrameDisplayMode", {})
        -- the game's tab template puts the tab in its parent's Tabs itself (parentArray)
        local create = _G.CreateFrame
        _G.CreateFrame = function(kind, name, parent, template, ...)
          local made = create(kind, name, parent, template, ...)
          if template == "AuctionHouseFrameDisplayModeTabTemplate" then
            table.insert(rawget(parent, "Tabs"), made)
          end
          return made
        end
        local sent, bought = {}, {}
        local ah = env.ah
        ah.MakeItemKey = function(id, level, suffix)
          return { itemID = id, itemLevel = level, itemSuffix = suffix }
        end
        ah.IsThrottledMessageSystemReady = function()
          return true
        end
        ah.SendSearchQuery = function(itemKey)
          sent[#sent + 1] = itemKey.itemID
        end
        ah.StartCommoditiesPurchase = function(id, n)
          bought[#bought + 1] = { "start", id, n }
        end
        ah.ConfirmCommoditiesPurchase = function(id, n)
          bought[#bought + 1] = { "confirm", id, n }
        end
        finally(function()
          _G.CreateFrame = create
          rawset(_G, "AuctionHouseFrame", nil)
          rawset(_G, "AuctionHouseFrameDisplayMode", nil)
        end)
        env.npcFaction = "Horde"
        env:fire("AUCTION_HOUSE_SHOW")
        env:advance(1)
        env:fire("AUCTION_HOUSE_SHOW")
        local T = ns.AHShopping
        assert.is_not_nil(T.tab) -- no Auctionator: AME's tab is on the window
        assert.are.equal(3, #ahFrame.Tabs) -- Shopping and Selling, once, however often the auction house opens
        assert.are.equal(2, ahFrame.tabsForDisplayMode[T.displayMode])
        assert.are.equal(3, ahFrame.tabsForDisplayMode[ns.AHSelling.displayMode])
        local i = ns.AME.shopping:AddList("Raid")
        ns.AME.shopping:SetItem(i, 2589, 30)
        T:Open()
        assert.is_true(T.panel:IsShown())
        T.panel.searchAll.scripts.OnClick(T.panel.searchAll)
        assert.are.same({ 2589 }, sent)
        ah.commodities[2589] = { { 90, 10 }, { 100, 50 } }
        env:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
        local rows, totals =
          T.Rows(ns.AME.shopping:Lists()[i].items, ns.Holdings.Of("usable"), nil, ns.AHSearch.results)
        assert.are.equal(90, rows[1].cheapest)
        assert.are.equal(10 * 90 + 20 * 100, totals.left) -- the 30 climb the listings
        -- an item a vendor sells is marked, left out of what's left to buy and of Search all
        local vrows, vtotals = T.Rows(
          ns.AME.shopping:Lists()[i].items,
          ns.Holdings.Of("usable"),
          nil,
          ns.AHSearch.results,
          function(id)
            return id == 2589 and 50 or nil
          end
        )
        assert.are.equal(50, vrows[1].vendor)
        assert.are.equal(0, vtotals.left)
        -- buy: the game prices the 30, then a second click buys them
        T.selected = 2589
        T:Render()
        -- the Buy box can be emptied while you type in it (to write 4 over 1); left empty, it gets the count back
        local box = T.panel.qty
        box.HasFocus = function()
          return true
        end
        box:SetText("")
        T:RenderDetail()
        assert.are.equal("", box:GetText())
        box.HasFocus = function()
          return false
        end
        box.scripts.OnEditFocusLost(box)
        assert.are.equal("30", box:GetText())
        T.panel.qty:SetText("30")
        T.panel.buy.scripts.OnClick(T.panel.buy)
        assert.are.same({ "start", 2589, 30 }, bought[1])
        env:fire("COMMODITY_PRICE_UPDATED", 97, 2900)
        assert.are.equal(2900, ns.AHSearch.pending.total)
        T.panel.buy.scripts.OnClick(T.panel.buy)
        assert.are.same({ "confirm", 2589, 30 }, bought[2])
        env:fire("COMMODITY_PURCHASE_SUCCEEDED")
        assert.is_true(ns.AHSearch.last.ok)
        assert.are.equal(2589, sent[2]) -- searched again: what's left of it now
        -- bought (it goes to the mailbox): counted there at once, and the list counts the mailbox (data core step 10),
        -- so it's covered - nothing to rebuy - and a "you won" message for it isn't counted twice
        assert.are.equal(30, AME_DB.holdings[ns.Trading.CharKey()].mail[2589])
        assert.are.equal(0, T.Rows(ns.AME.shopping:Lists()[i].items, ns.Holdings.Of("usable"), nil, {})[1].missing)
        assert.is_nil(T.selected)
        ns.Trading:OnSystemMessage("You won an auction for Item 2589 (x30)")
        assert.are.equal(30, AME_DB.holdings[ns.Trading.CharKey()].mail[2589])

        -- a purchase priced, then another item picked: dropped, never confirmed from the other item's detail; Cancel
        -- backs out of one too
        T:Select(2589)
        T.panel.qty:SetText("5")
        T.panel.buy.scripts.OnClick(T.panel.buy)
        assert.are.equal(2589, ns.AHSearch.pending.key)
        assert.is_true(T.panel.cancel:IsShown())
        T:Select(2592)
        assert.is_nil(ns.AHSearch.pending)
        T:Select(2589)
        T.panel.buy.scripts.OnClick(T.panel.buy)
        assert.is_not_nil(ns.AHSearch.pending)
        T.panel.cancel.scripts.OnClick(T.panel.cancel)
        assert.is_nil(ns.AHSearch.pending)
        -- an item searched while a run goes on goes first, and the run carries on after it
        local S = ns.AHSearch
        S.current, S.queue = 111, { 222, 333 }
        S:Push(333)
        assert.are.same({ 333, 222 }, S.queue)
        S:Stop()

        -- search by name and filters: the game's browse query, rows with AME's view, filtered by price here
        local queries = {}
        ah.SendBrowseQuery = function(q)
          queries[#queries + 1] = q
        end
        ah.browse = { { 2589, 95, 300 }, { 2592, 500, 10 } }
        T.panel.search:SetText("cloth")
        T.filters = { maxPrice = 100, minLevel = 10 }
        T:Search()
        env:fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        assert.are.equal("cloth", queries[1].searchString)
        assert.are.equal(10, queries[1].minLevel)
        local found = T:TableRows()
        assert.are.equal(1, #found) -- the 5s one is over the price filter
        assert.are.equal(2589, found[1].itemID)
        assert.are.equal("cloth", AME_DB.recentSearches[1].text)
        T:Search() -- the same search again: still one recent entry
        assert.are.equal(1, #AME_DB.recentSearches)
        -- Search the AH from AME's pages goes to this tab (not the game's Buy tab), and shows the item's listings
        assert.is_true(ns.AME:SearchAuctionHouse(2592))
        assert.are.equal(2592, T.selected)
        assert.are.equal(ns.ItemCache.Name(2592), T.panel.search:GetText())
        -- a Shift-clicked item while the tab is up: searched too
        T.panel:Show()
        assert.is_true(T:OnItemLink("|cffffffff|Hitem:2589::::::::1:::::::|h[Linen Cloth]|h|r"))
        assert.are.equal(2589, T.selected)

        -- the Selling tab: what in your bags can be listed, worth first; post with the game's own posting
        rawset(_G, "ItemLocation", {
          CreateFromBagAndSlot = function(_, bag, slot)
            return { bag = bag, slot = slot }
          end,
        })
        _G.C_Container = {
          GetContainerNumSlots = function(bag)
            return bag == 0 and 3 or 0
          end,
          GetContainerItemInfo = function(bag, slot)
            if bag == 0 and slot <= 2 then
              return { itemID = 2589, stackCount = 20 }
            elseif bag == 0 and slot == 3 then
              return { itemID = 6948, stackCount = 1 } -- can't be sold
            end
          end,
        }
        ah.IsSellItemValid = function(loc)
          return loc.slot <= 2
        end
        ah.GetItemCommodityStatus = function()
          return 2
        end
        rawset(Enum, "ItemCommodityStatus", { Item = 1, Commodity = 2 })
        local posts = {}
        ah.PostCommodity = function(loc, duration, qty, price)
          posts[#posts + 1] = { loc.slot, duration, qty, price }
        end
        finally(function() -- one finally per test (busted keeps the last): everything this test changed
          rawset(_G, "ItemLocation", nil)
          _G.C_Container = nil
          _G.CreateFrame = create
          rawset(_G, "AuctionHouseFrame", nil)
          rawset(_G, "AuctionHouseFrameDisplayMode", nil)
        end)
        local Sel = ns.AHSelling
        Sel:Refresh()
        assert.are.equal(1, #Sel.items)
        -- right after login the market index isn't loaded yet: no verdicts (not a vendor's price for everything),
        -- and the list is valued again once it's ready
        local where = Sel.items[1].where
        local shard = ns.AME:FactionShard()
        local index = ns.AME.indexes[shard]
        ns.AME.indexes[shard] = nil
        if ns.AME.indexShard == shard then
          ns.AME.index = nil
        end
        Sel:Refresh()
        assert.is_nil(Sel.items[1].where)
        Sel.panel:Show()
        if index then
          ns.AME:SetIndex(shard, index)
          assert.are.equal(where, Sel.items[1].where)
        end
        -- hidden (the item menu's Hide): out of the list; shown again: back
        ns.AME.watch:SetHidden(2589, true)
        Sel:Refresh()
        assert.are.equal(0, #Sel.items)
        ns.AME.watch:SetHidden(2589, false)
        Sel:Refresh()
        assert.are.equal(1, #Sel.items)
        assert.are.equal(40, Sel.items[1].qty)
        Sel:Select(Sel.items[1])
        assert.are.equal(40, Sel.qty) -- a stackable: all of it
        ns.AHSearch.results[2589] = { commodity = true, rows = { { price = 90, qty = 10 } } }
        Sel:RenderListings() -- listings in: no "searching..." left over them
        local msg = Sel.panel.listings.message
        assert.is_true(msg == nil or not msg:IsShown())
        -- a fourth price: the item's market price, as the sell bar has it
        local marketPick
        for _, b in ipairs(Sel.panel.picks) do
          if b.key == "market" then
            marketPick = b
          end
        end
        assert.is_not_nil(marketPick)
        -- (this test has no market data for it: prices as Posting:Suggest gives them)
        Sel.advice = { normal = { price = 100, hours = 2, chance = 0.9 }, market = { price = 95 } }
        Sel:RenderForm()
        do
          assert.is_true(marketPick:IsShown())
          marketPick.scripts.OnClick(marketPick)
          assert.are.equal(95, Sel.price)
          assert.are.equal("market", Sel.picked)
          assert.truthy(marketPick.label:GetText():find("the market price", 1, true))
        end
        Sel:Undercut({ price = 90 })
        assert.are.equal(89, Sel.price)
        assert.is_true(Sel:Post())
        assert.are.same({ 1, Sel.duration, 40, 89 }, posts[1])
      end
    )

    it(
      "at a vendor: a panel with what your lists need from it, bought in its stacks; none when nothing is needed",
      function()
        boot()
        local merchant = CreateFrame("Frame")
        merchant:Show()
        local bought = {}
        local stubs = {
          MerchantFrame = merchant,
          GetMerchantNumItems = function()
            return 2
          end,
          GetMerchantItemID = function(i)
            return ({ 3371, 2320 })[i]
          end,
          GetMerchantItemInfo = function(i)
            if i == 1 then
              return "Empty Vial", 134400, 18, 5, -1, true, nil, false
            end
            return "Coarse Thread", 134400, 9, 1, 3, true, nil, false -- only 3 in stock
          end,
          GetMerchantItemMaxStack = function()
            return 100
          end,
          BuyMerchantItem = function(i, n)
            bought[#bought + 1] = { i, n }
          end,
          GetMoney = function()
            return 100000
          end,
        }
        for k, v in pairs(stubs) do
          rawset(_G, k, v)
        end
        finally(function()
          for k in pairs(stubs) do
            rawset(_G, k, nil)
          end
        end)
        local V = ns.VendorPanel
        env:fire("MERCHANT_SHOW")
        assert.is_true(V.frame == nil or not V.frame:IsShown()) -- no list needs anything here: no panel
        local i = ns.AME.shopping:AddList("Potions")
        ns.AME.shopping:SetItem(i, 3371, 23)
        env:fire("MERCHANT_SHOW")
        assert.is_true(V.frame:IsShown())
        assert.are.equal(1, #V.rows)
        assert.are.equal(25, V.rows[1].buys)
        V:Buy(V.rows[1])
        assert.are.same({ { 1, 25 } }, bought) -- 5 stacks of 5, in one purchase
        env:fire("MERCHANT_CLOSED")
        assert.is_false(V.frame:IsShown())
        -- remembered as vendor items: the vials (no end of them), not the thread (3 in stock: the AH covers the rest)
        assert.are.equal(4, V.PriceOf(3371)) -- 18c for 5, rounded
        assert.is_nil(V.PriceOf(2320))
      end
    )

    it("counts the guild bank (every tab, as last seen) with what your characters hold, for the tooltip", function()
      boot()
      local slots = { [1] = { [3] = { 2589, 20 } }, [2] = { [1] = { 2589, 5 }, [2] = { 2592, 1 } } }
      local saved = {}
      local stubs = {
        GetGuildInfo = function()
          return "Iron Ledger"
        end,
        GetNumGuildBankTabs = function()
          return 2
        end,
        GetCurrentGuildBankTab = function()
          return 1
        end,
        QueryGuildBankTab = function() end,
        GetGuildBankItemLink = function(tab, slot)
          local e = slots[tab] and slots[tab][slot]
          return e and ("|cffffffff|Hitem:" .. e[1] .. "::::::::60:::::|h[x]|h|r") or nil
        end,
        GetGuildBankItemInfo = function(tab, slot)
          local e = slots[tab] and slots[tab][slot]
          return e and 134400, e and e[2]
        end,
      }
      for k, fn in pairs(stubs) do
        saved[k] = rawget(_G, k) or false
        rawset(_G, k, fn)
      end
      finally(function()
        for k, v in pairs(saved) do
          rawset(_G, k, v or nil)
        end
      end)
      env:fire("GUILDBANKFRAME_OPENED")
      local key = ns.AME:MarketRealmName() .. ":Iron Ledger"
      assert.are.equal(20, AME_DB.guildBanks[key].tabs[1][2589])
      assert.are.equal(5, AME_DB.guildBanks[key].tabs[2][2589])
      -- a tab that isn't loaded yet looks empty: what it held before stays
      slots[2] = nil
      env:fire("GUILDBANKBAGSLOTS_CHANGED")
      env:advance(1)
      assert.are.equal(5, AME_DB.guildBanks[key].tabs[2][2589])
      AME_DB.holdings[ns.Trading.CharKey()] = { bags = { [2589] = 3 }, bank = { [2589] = 2 } }
      local held = ns.Trading.Held(2589)
      assert.are.equal(30, held.total)
      assert.are.equal(25, held.guildBank)
      assert.are.same({ name = "Iron Ledger", qty = 25 }, held.guilds[1])
      assert.is_true(held.chars[1].me)
    end)

    it("keeps what the bank held when the game says its slots changed away from the bank (it does at login)", function()
      boot()
      AME_DB.holdings[ns.Trading.CharKey()] = { bags = {}, bank = { [2589] = 40 } }
      env:fire("PLAYERBANKSLOTS_CHANGED") -- not at the bank: the bank reads empty
      assert.are.equal(40, AME_DB.holdings[ns.Trading.CharKey()].bank[2589])
      env:fire("BANKFRAME_OPENED") -- at the bank: what's really there
      assert.is_nil(AME_DB.holdings[ns.Trading.CharKey()].bank[2589])
      env:fire("BANKFRAME_CLOSED")
    end)

    it("searches the buy auction house from an arbitrage row, via Auctionator or the default AH", function()
      local searched = {}
      boot({
        auctionator = {
          API = {
            v1 = {
              MultiSearchExact = function(caller, terms)
                searched[#searched + 1] = { caller = caller, term = terms[1] }
              end,
            },
          },
        },
      })
      env.npcFaction = nil
      env:fire("AUCTION_HOUSE_SHOW")
      fullScan({ { 2589, 3000, 10 } }) -- goblin AH: dear
      env:fire("AUCTION_HOUSE_CLOSED")
      env.npcFaction = "Horde"
      env:fire("AUCTION_HOUSE_SHOW")
      fullScan({ { 2589, 1000, 10 } }) -- Horde AH: cheap - and we're standing here
      env:advance(4)
      drainJobs()
      assert.is_true(ns.AME:SearchAuctionHouse(2589))
      assert.are.same({ caller = "AzerothMercantileExchange", term = "Item 2589" }, searched[1])
      -- a random-suffix item: its full name, suffix included, searched exactly
      local variant = 2589 + 5 * ns.SUFFIX_STEP
      ns.ItemCache.setName(variant, "Item 2589 of Defense") -- learned from a link it saw
      assert.are.equal("Item 2589 of Defense", ns.ItemCache.Name(variant))
      assert.is_true(ns.AME:SearchAuctionHouse(variant))
      assert.are.same({ caller = "AzerothMercantileExchange", term = "Item 2589 of Defense" }, searched[2])
      -- a suffix whose full name AME hasn't seen yet: its base name, loosely (every suffix of it)
      _G.Auctionator.API.v1.MultiSearch = function(caller, terms)
        searched[#searched + 1] = { caller = caller, term = terms[1], loose = true }
      end
      local unseen = 2589 + 7 * ns.SUFFIX_STEP
      assert.is_true(ns.AME:SearchAuctionHouse(unseen))
      assert.are.same({ caller = "AzerothMercantileExchange", term = "Item 2589", loose = true }, searched[3])
      -- with the advanced API: one search, each term exact or not
      _G.Auctionator.API.v1.MultiSearchAdvanced = function(caller, terms)
        searched[#searched + 1] = { caller = caller, terms = terms }
      end
      assert.is_true(ns.AME:AuctionatorSearch({ 2589, variant, unseen }))
      assert.are.same({
        { searchString = "Item 2589", isExact = true },
        { searchString = "Item 2589 of Defense", isExact = true },
        { searchString = "Item 2589", isExact = false },
      }, searched[4].terms)
      -- without Auctionator: the default auction house window's search box
      _G.Auctionator = nil
      local text, started
      _G.AuctionHouseFrame = {
        IsShown = function()
          return true
        end,
        SearchBar = {
          SetSearchText = function(_, t)
            text = t
          end,
          StartSearch = function()
            started = true
          end,
        },
      }
      assert.is_true(ns.AME:SearchAuctionHouse(2589))
      assert.are.equal("Item 2589", text)
      assert.is_true(started)
      _G.AuctionHouseFrame = nil
    end)

    it("estimates how fast items sell from supply draining between full scans", function()
      boot()
      env.npcFaction = "Horde"
      env:fire("AUCTION_HOUSE_SHOW")
      env.now = env.now - env.now % 86400 + 3600
      fullScan({ { 2589, 1000, 100 } })
      env.now = env.now + 6 * 3600
      fullScan({ { 2589, 1000, 70 } }) -- 30 gone in 6 hours
      env:advance(4)
      drainJobs()
      local s = ns.AME.index.items[2589]
      -- 30 per 6 h = 120 a day leave the AH; with no outcomes for it, the market's share of those sold (40% to
      -- start with: SellThrough.DEFAULT_SHARE)
      assert.are.equal(120, s.churnRate)
      assert.are.equal(0.4, s.stPrior)
      assert.are.equal(48, s.sellRate)
    end)

    it("counts real auction outcomes: an item that leaves the AH every day but never sells isn't selling", function()
      boot()
      env.npcFaction = "Horde"
      env:fire("AUCTION_HOUSE_SHOW")
      env.now = env.now - env.now % 86400 + 3600
      fullScan({ { 2589, 1000, 100 } })
      env.now = env.now + 6 * 3600
      fullScan({ { 2589, 1000, 70 } }) -- 30 gone in 6 hours: 120 a day leave the AH (sold? expired? reposted?)
      env:advance(4)
      drainJobs()
      assert.are.equal(120, ns.AME.index.items[2589].churnRate)
      local shard = ns.AME:CurrentShard()
      -- you list it four times, 10 each for 24 hours
      for _ = 1, 4 do
        C_AuctionHouse.PostCommodity({ itemID = 2589 }, 3, 10, 1000)
      end
      -- you cancel one
      env.ah.owned = { { auctionID = 7, itemKey = { itemID = 2589 }, quantity = 10, buyoutAmount = 1000, status = 0 } }
      C_AuctionHouse.CancelAuction(7)
      -- a day later: one expires while you're online...
      env.now = env.now + 24 * 3600
      env:fire("CHAT_MSG_SYSTEM", "Your auction of Item 2589 has expired.")
      -- ...two while you were away: their items come back by mail, read twice (each counts once)
      local mails = { { days = 30 }, { days = 30 } }
      _G.GetInboxNumItems = function()
        return #mails
      end
      _G.GetInboxInvoiceInfo = function() end
      _G.GetInboxHeaderInfo = function(i)
        return nil, nil, "Auction House", "Auction expired: Item 2589", 0, 0, mails[i].days
      end
      _G.GetInboxItem = function(_, slot)
        if slot == 1 then
          return "Item 2589", 2589, 134400, 10
        end
      end
      env:fire("MAIL_INBOX_UPDATE")
      env.now = env.now + 600
      for _, m in ipairs(mails) do
        m.days = m.days - 600 / 86400
      end
      env:fire("MAIL_INBOX_UPDATE")
      _G.GetInboxNumItems, _G.GetInboxInvoiceInfo, _G.GetInboxHeaderInfo, _G.GetInboxItem = nil, nil, nil, nil
      assert.are.equal(0, #AME_DB.listings)
      local r = ns.SellThrough.Decode(AME_DB.sellThrough[shard][2589])
      assert.are.equal(0, r.s)
      assert.are.equal(30, math.floor(r.e + 0.5))
      assert.are.equal(10, math.floor(r.c + 0.5))
      assert.are.equal(4, math.floor(r.n + 0.5))
      -- the index takes it in: of what left the AH, about none sold
      env:advance(6)
      drainJobs()
      local s = ns.AME.index.items[2589]
      assert.are.equal(0, s.sellThrough)
      assert.are.equal(120, s.churnRate)
      assert.truthy(s.sellRate < 60, s.sellRate) -- four outcomes outweigh the scans' guess
      assert.truthy(s.value < 1000 * 0.5) -- worth the vendor's price (none here) as often as it doesn't sell
      local rows = ns.Tooltip.Lines(s)
      local found
      for _, row in ipairs(rows) do
        if row[1]:find("sell%-through") then
          found = row[1]
        end
      end
      assert.truthy(found and found:find("0%% sell%-through"), found)
      -- saved with the index and read back
      local back = ns.MarketIndex.Decode(ns.MarketIndex.Encode(ns.AME.index)).items[2589]
      assert.are.equal(0, back.sellThrough)
      assert.are.equal(40, math.floor(back.stEnded + 0.5)) -- the cancel a day earlier has faded a little
    end)

    it("posting prices follow a price that jumped today, and cheap items get room above a wall", function()
      seeded()
      local shard = ns.AME:CurrentShard()
      local s = ns.AME.index.items[2589]
      assert.is_not_nil(s)
      -- the newest scan says the market jumped well over the index's (whole-day) market
      local jumped = math.floor((s.avg7 or s.market) * 1.8)
      ns.Posting:NoteMarket(shard, 2589, jumped, GetServerTime())
      local advice = ns.Posting:Suggest(shard, 2589, 5, 24)
      assert.are.equal(jumped, advice.market.price) -- the sell bar's Market is the page's market
      -- the ceiling: from the highest of usual, market and the cheapest listing; twice that under 1g
      assert.are.equal(400, ns.Posting.Ceiling(143, 129, 200, 200)) -- 2s wall, 1s 43c average: up to 4s
      assert.are.equal(30000, ns.Posting.Ceiling(15000, 20000, nil, 12000)) -- 2g: half again
      assert.is_nil(ns.Posting.Ceiling(nil, 500))
      -- an old or wild print doesn't count
      ns.Posting.fresh[shard][2589] = { market = jumped, t = GetServerTime() - 3 * 86400 }
      assert.are.equal(math.floor(s.market + 0.5), ns.Posting:Suggest(shard, 2589, 5, 24).market.price)
      ns.Posting:NoteMarket(shard, 2589, (s.avg7 or s.market) * 50, GetServerTime())
      assert.are.equal(math.floor(s.market + 0.5), ns.Posting:Suggest(shard, 2589, 5, 24).market.price)
    end)

    it("prices from the listings a search here just found, before they're stored", function()
      seeded()
      env:fire("AUCTION_HOUSE_SHOW")
      local shard = ns.AME:CurrentShard()
      local before = ns.Posting:Suggest(shard, 2589, 60, 24)
      -- what the Selling tab shows: the search's listings (two at one price merge into one tier)
      ns.AHSearch.results[2589] = {
        at = GetServerTime(),
        rows = {
          { price = 90, qty = 100 },
          { price = 90, qty = 54 },
          { price = 95, qty = 100 },
          { price = 9900, qty = 29 },
        },
      }
      finally(function()
        ns.AHSearch.results[2589] = nil
      end)
      local book = ns.Posting.LiveBook(shard, 2589)
      assert.are.same({ 90, 95, 9900 }, book.prices)
      assert.are.same({ 154, 100, 29 }, book.qtys)
      local advice = ns.Posting:Suggest(shard, 2589, 60, 24)
      assert.are.same(book.prices, advice.book.prices)
      assert.are_not.same(before.book.prices, advice.book.prices)
      -- not at the auction house (or a stale search): the stored history again
      env:fire("AUCTION_HOUSE_CLOSED")
      assert.is_nil(ns.Posting.LiveBook(shard, 2589))
    end)

    it("learns each item's market from scans, suggests posting prices, and learns from your posts", function()
      seeded()
      local shard = ns.AME:CurrentShard()
      local profile = ns.Posting:Profile(shard, 2589)
      assert.truthy(profile.n >= 1) -- consecutive daily scans
      assert.truthy(AME_DB.pricing[shard][2589]:find(";")) -- saved compactly
      local advice = ns.Posting:Suggest(shard, 2589, 5, 24)
      assert.is_not_nil(advice)
      assert.truthy(advice.quick.price <= advice.normal.price and advice.normal.price <= advice.patient.price)
      assert.truthy(advice.deposit >= 1) -- 1 copper minimum per post
      -- you post 5 at the suggested price: recorded with the model's chance
      C_AuctionHouse.PostCommodity({ itemID = 2589 }, 3, 5, advice.normal.price)
      assert.are.equal(1, #AME_DB.listings)
      assert.are.equal(24, AME_DB.listings[1].hours)
      assert.is_number(AME_DB.listings[1].chance)
      local expect = AME_DB.listings[1].expect
      assert.is_number(expect) -- the hours it should take, as predicted when posted
      -- it sold right away: the outcome calibrates the item, and the speed learns it sells faster than predicted
      env.now = env.now + 60
      env:fire("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Item 2589.")
      local learned = ns.Posting:Profile(shard, 2589)
      assert.are.equal(1, learned.no)
      assert.are.equal(1, learned.sn)
      assert.truthy(learned.speed > 0)
      -- how many sold comes with the invoice: the listing waits for it, then counts for the item's sell-through
      assert.are.equal("sold", AME_DB.listings[1].heard)
      assert.is_not_nil(ns.Posting:OnOutcome("Item 2589", true, env.now + 3600, 5))
      assert.are.equal(0, #AME_DB.listings)
      assert.are.equal(1, learned.no) -- learned from once
      assert.are.equal(5, ns.SellThrough.Decode(AME_DB.sellThrough[shard][2589]).s)
      -- a sale found only in the auction mail (you were offline): it sold some time before the mail
      C_AuctionHouse.PostCommodity({ itemID = 2589 }, 3, 5, advice.normal.price)
      assert.is_not_nil(ns.Posting:OnOutcome("Item 2589", true, env.now + 3600))
      assert.are.equal(0, #AME_DB.listings)
      assert.are.equal(2, learned.no)

      -- the auction house's sell window: a bar under it fills in the price you pick (you still click Post)
      local filled
      local sell = CreateFrame("Frame")
      sell.GetItem = function()
        return { itemID = 2589 }
      end
      sell.GetQuantity = function()
        return 5
      end
      sell.GetDuration = function()
        return 3
      end
      sell.PriceInput = {
        SetAmount = function(_, v)
          filled = v
        end,
        GetAmount = function()
          return filled
        end,
      }
      local ahFrame = CreateFrame("Frame")
      ahFrame.CommoditiesSellFrame = sell
      _G.AuctionHouseFrame = ahFrame
      finally(function()
        _G.AuctionHouseFrame = nil
      end)
      env:fire("AUCTION_HOUSE_SHOW")
      env:update(40)
      local bar = ns.SellAssist.bar
      assert.truthy(bar:IsShown())
      -- the auction house's tabs hang below its frame: the bar sits under them, not over them
      local tab = CreateFrame("Button")
      tab.GetBottom = function()
        return -30
      end
      _G.AuctionFrameTab1 = tab
      ns.SellAssist.Place(bar)
      assert.are.same({ "TOPLEFT", ahFrame, "BOTTOMLEFT", 0, -34 }, bar.points[1])
      _G.AuctionFrameTab1 = nil
      advice = ns.SellAssist.advice
      assert.truthy(bar.title.text:find("Post at"))
      assert.are.equal("per unit", bar.unit.text) -- small, after the large price
      assert.is_nil(rawget(bar, "tag")) -- no name tag: the bar sits under the game's frame
      assert.is_true(bar.confHover:IsShown()) -- the confidence, by the buttons
      assert.truthy(bar.info.text:find("% cut", 1, true))
      assert.truthy(bar.info.text:find("^Just under") or bar.info.text:find("listing"), bar.info.text)
      assert.truthy(bar.conf.text:find("WHITE8x8", 1, true)) -- just the confidence bars
      -- Normal and Patient are always there, Quick when it's cheaper than Normal; the one in the price box is lit
      assert.is_true(bar.reset:IsShown() and bar.patient:IsShown())
      assert.are.equal(not advice.quickSame, bar.quick:IsShown())
      assert.truthy(bar.fill.label.text:find("^Market")) -- the fourth choice: the item's market price
      bar.reset.scripts.OnClick(bar.reset)
      assert.are.equal(advice.normal.price, filled)
      assert.is_true(bar.reset.selected)
      -- one button lit even when two choices share a price (Normal = Patient here)
      advice.patient.price = advice.normal.price
      ns.SellAssist:Draw()
      assert.is_true(bar.reset.selected)
      assert.is_false(bar.patient.selected)
      bar.patient.scripts.OnClick(bar.patient) -- the one you click is the one lit
      assert.is_true(bar.patient.selected)
      assert.is_false(bar.reset.selected)
      bar.quick.scripts.OnClick(bar.quick)
      assert.are.equal(advice.quick.price, filled)
      -- nothing disappears (Quick stays as it was: there when it's a real option)
      assert.is_true(bar.reset:IsShown() and bar.patient:IsShown())
      assert.are.equal(not advice.quickSame, bar.quick:IsShown())
      -- clicking a listing in the sell window puts its price in the box: the bar re-targets just under it
      local listing -- a listing whose price isn't what's in the box now (else the box doesn't change)
      for _, price in ipairs(advice.book.prices) do
        listing = listing or (price ~= ns.SellAssist.filled and price) or nil
      end
      filled = listing
      env:update(40)
      assert.truthy(bar.title.text:find("Under that listing"), bar.title.text)
      assert.are.equal(listing - 1, ns.SellAssist.shown)
      assert.is_true(bar.reset:IsShown())
      bar.fill.scripts.OnClick(bar.fill) -- Market: fills the item's market price
      assert.are.equal(advice.market.price, filled)
      assert.is_true(bar.fill.selected)
      filled = listing + 7 -- a price you type: judged as yours
      env:update(40)
      assert.truthy(bar.title.text:find("Your price"))
      bar.reset.scripts.OnClick(bar.reset) -- back to the suggestion
      assert.are.equal(advice.normal.price, filled)
      env:update(40)
      assert.truthy(bar.title.text:find("Post at"))
      -- a vendor pays more than the auction house nets: say so
      ns.ItemCache.Get(2589).sellPrice = 10 ^ 7
      ns.SellAssist:Invalidate()
      env:update(40)
      assert.truthy(bar.title.text:find("Vendor it"))
      assert.truthy(bar.fill.label.text:find("^Post anyway at"))
      assert.are.equal(ns.Widgets.RGB("vendor")[1], bar.edge._color[1]) -- the top line in the vendor tone
      assert.is_false(bar.quick:IsShown()) -- one button in the vendor case
      assert.truthy(bar.info.text:find("a vendor pays"))
      ns.ItemCache.Get(2589).sellPrice = nil
      sell.GetItem = function() end -- slot emptied: the bar goes away
      env:update(40)
      assert.is_false(bar:IsShown())
      -- Auctionator's selling tab: the bar reads its item and fills its unit price box
      local unit
      local sale = CreateFrame("Frame")
      sale.itemInfo = { itemLink = "|cffffffff|Hitem:2589::::::::|h[Item 2589]|h|r", count = 20 }
      sale.GetStackSize = function()
        return 5
      end
      sale.Duration = {
        GetValue = function()
          return 48
        end,
      }
      sale.UnitPrice = {
        SetAmount = function(_, v)
          unit = v
        end,
        GetAmount = function()
          return unit
        end,
      }
      _G.AuctionatorSellingFrame = { SaleItemFrame = sale }
      ns.SellAssist:Invalidate()
      env:update(40)
      assert.truthy(bar:IsShown())
      assert.are.equal(5, ns.SellAssist.advice.qty)
      bar.reset.scripts.OnClick(bar.reset)
      assert.are.equal(ns.SellAssist.advice.normal.price, unit)
      _G.AuctionatorSellingFrame = nil
      _G.AuctionHouseFrame = nil
    end)

    it("builds the portfolio from bags and auction mail, with a ledger and realized profit", function()
      seeded()
      -- the item API resolves "Item <id>" names (invoices name items, they don't link them)
      local instant = C_Item.GetItemInfoInstant
      _G.C_Item.GetItemInfoInstant = function(x)
        if type(x) == "string" then
          return tonumber(x:match("Item (%d+)"))
        end
        return instant(x)
      end
      -- bags: two stacks of 20 Linen (2589), and one soulbound copy that isn't stock (can't be sold)
      _G.C_Container = {
        GetContainerNumSlots = function(bag)
          return bag == 0 and 3 or 0
        end,
        GetContainerItemInfo = function(bag, slot)
          if bag == 0 and slot <= 2 then
            return { itemID = 2589, stackCount = 20, isBound = false }
          elseif bag == 0 and slot == 3 then
            return { itemID = 2589, stackCount = 1, isBound = true }
          end
        end,
      }
      -- mailbox: bought 5 Linen for 5000 earlier, sold 10 for 30000 (1500 AH cut) just now
      local mails = {
        { "buyer", "Item 2589", "Seller", 5000, 0, 0, 0, 0, 0, 0, 5, days = 29 },
        { "seller", "Item 2589", "Buyer", 30000, 0, 100, 1500, 0, 0, 0, 10, days = 29.9 },
      }
      _G.GetInboxNumItems = function()
        return #mails
      end
      _G.GetInboxInvoiceInfo = function(i)
        return unpack(mails[i])
      end
      _G.GetInboxHeaderInfo = function(i)
        return nil, nil, "Auction House", "subject", 0, 0, mails[i].days
      end
      env:fire("MAIL_INBOX_UPDATE")
      -- ten minutes later the same mails are opened again: their days left have shrunk; still recorded once
      env.now = env.now + 600
      for _, m in ipairs(mails) do
        m.days = m.days - 600 / 86400
      end
      env:fire("MAIL_INBOX_UPDATE")
      env:fire("BAG_UPDATE_DELAYED")
      -- the soulbound copy isn't stock, but it is yours (a tool counts it): kept apart
      local held = ns.Trading.BoundHeld(2589)
      assert.are.equal(1, held.total)
      -- at the Horde AH: 2 auctions of Linen, 5 at 2s each and 1 at 3s
      local owned = {
        { itemKey = { itemID = 2589 }, quantity = 5, buyoutAmount = 200, status = 0 },
        { itemKey = { itemID = 2589 }, quantity = 1, buyoutAmount = 300, status = 0 },
        { itemKey = { itemID = 2589 }, quantity = 4, buyoutAmount = 200, status = 1 }, -- sold: waits for its mail
      }
      env.ah.GetNumOwnedAuctions = function()
        return #owned
      end
      env.ah.GetOwnedAuctionInfo = function(i)
        return owned[i]
      end
      env:fire("OWNED_AUCTIONS_UPDATED")
      local ledger = ns.AME.ledger
      -- the two invoices, and the sold auction as a pending sale (its mail not here yet), however often it's read
      assert.are.equal(3, #ledger.db.entries)
      assert.are.equal(1, #ledger:Pending())
      env:fire("OWNED_AUCTIONS_UPDATED")
      assert.are.equal(1, #ledger:Pending())
      local h = AME_DB.holdings[ns.AME:MarketRealmName() .. ":" .. UnitName("player")]
      assert.are.equal(1, #h.soldList)
      assert.are.equal(env.now + ns.Trading.MAIL_DELAY, h.soldList[1].mailAt) -- an hour from when AME saw it
      -- a sold auction's amount is the whole sale: 4 for 200, so 50 each (not 200 each)
      assert.are.equal(200, h.soldList[1].total)
      assert.are.equal(50, h.soldList[1].unit)
      assert.are.equal(200, ledger:Pending()[1].amount)
      local week = ledger:Summary(env.now - 7 * 86400)
      assert.are.equal(30000 - 1500, week.income)
      -- the sale used up the 5 bought units (1000 each) and 5 never bought on the AH
      assert.are.equal(30000 - 1500 - 5000, week.profit)

      -- the game says one sold: that's the pending sale AME read from the list already, not a second one (the
      -- game's own message is the notification)
      env:fire("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Item 2589.")
      assert.are.equal(1, #ledger:Pending())
      -- another sells: a second pending sale
      env:fire("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Item 2589.")
      assert.are.equal(2, #ledger:Pending())
      table.remove(ledger.db.entries, #ledger.db.entries) -- (the rest of the test has the one)
      assert.are.equal("Item 2589", ledger:Pending()[1].name)
      env:fire("CHAT_MSG_SYSTEM", "Your auction of Item 2589 has expired.")
      assert.are.equal(1, #ledger:Pending()) -- expiries aren't sales
      env:fire("CHAT_MSG_SYSTEM", "Something else entirely.")
      assert.are.equal(1, #ledger:Pending())
      _G.C_Container, _G.GetInboxNumItems, _G.GetInboxInvoiceInfo, _G.GetInboxHeaderInfo = nil, nil, nil, nil
      _G.C_Item.GetItemInfoInstant = instant
    end)

    it("the 7-day average on the scan-by-scan ranges rolls hour by hour: one odd scan barely moves it", function()
      seeded()
      local H = 3600
      local base = math.floor(env.now / H) * H
      local xs, values, byDay = {}, {}, {}
      for d = -10, 0 do
        byDay[math.floor(base / 86400) + d] = 100
      end
      for h = 48, 0, -1 do
        xs[#xs + 1], values[#values + 1] = base - h * H, 100
      end
      values[30] = 1000 -- one wild scan
      local ys = ns.ItemPage.RollingAverage(xs, values, byDay)
      assert.are.equal(100, ys[1])
      assert.is_true(ys[30] < 100 + 900 / 168 + 0.001, tostring(ys[30]))
      assert.is_true(ys[30] > 100)
      -- and every step stays that small
      for i = 2, #ys do
        assert.is_true(math.abs(ys[i] - ys[i - 1]) <= 900 / 168 + 0.001)
      end
    end)

    it("Full scan over the auction house window, without a scanning addon: one every 15 minutes", function()
      seeded()
      _G.AuctionHouseFrame = CreateFrame("Frame")
      local asked = 0
      hooksecurefunc(C_AuctionHouse, "ReplicateItems", function()
        asked = asked + 1
      end)
      ns.AME:ScanDiag().lastReplicateAt = nil -- seeded's scans were long enough ago
      env:fire("AUCTION_HOUSE_SHOW")
      local b = ns.ScanButton.button
      assert.is_not_nil(b)
      assert.is_true(b:IsShown())
      assert.are.equal("Full scan", b.label.text)
      b.scripts.OnClick(b)
      assert.are.equal(1, asked)
      assert.are.equal("Scanning...", b.label.text)
      -- beside it, what the scan is doing
      local status = ns.ScanButton.status
      assert.truthy(status.text:find("Waiting for the server", 1, true), status.text)
      local ingest = ns.AME.ingest
      ingest.reading, ingest.progress = true, { done = 2500, total = 10000 }
      ns.ScanButton:Refresh()
      assert.are.equal("Reading auctions 25%", status.text)
      ingest.reading, ingest.requested = false, false
      ns.AME:ScanDiag().readDoneAt, ns.AME:ScanDiag().readItems = GetServerTime(), 6812
      ns.ScanButton:Refresh()
      assert.are.equal("Full scan recorded", status.text)
      -- the scan is read: then the 15 minutes count down
      ns.AME:ScanDiag().readDoneAt = GetServerTime() + 30
      env.now = env.now + 60
      ns.ScanButton:Refresh()
      assert.truthy(b.label.text:find("Rescan in 14:", 1, true), b.label.text)
      -- AME's own title bar says the same, greyed, and its tooltip that the last scan is in
      local tb = ns.App.ScanButtonState()
      assert.truthy(tb.label:find("Rescan in 14:", 1, true), tb.label)
      assert.is_true(tb.off)
      assert.truthy(tb.tip:find("Your last full scan is recorded", 1, true), tb.tip)
      b.scripts.OnClick(b)
      assert.are.equal(1, asked)
      assert.is_true(env:chatContains("one full scan every 15 minutes"))
      env:slash("AZEROTHMERCANTILEEXCHANGE", "scan")
      assert.are.equal(1, asked)
      env.now = env.now + 15 * 60
      env:slash("AZEROTHMERCANTILEEXCHANGE", "scan")
      assert.are.equal(2, asked)
      assert.is_true(env:chatContains("full scan started"))
      -- with a scanning addon loaded, it stays out of the way
      _G.Auctionator = {}
      ns.ScanButton:Refresh()
      assert.is_false(b:IsShown())
      _G.Auctionator, _G.AuctionHouseFrame = nil, nil
    end)

    it(
      "the AH closed mid-scan: the scan is over (the 15 minutes count down), and a fast scan can go next visit",
      function()
        seeded()
        _G.AuctionHouseFrame = CreateFrame("Frame")
        ns.AME:ScanDiag().lastReplicateAt = nil
        env:fire("AUCTION_HOUSE_SHOW")
        assert.is_true(ns.ScanButton:Start())
        local ingest = ns.AME.ingest
        ingest.reading, ingest.progress = true, { done = 2500, total = 10000 }
        env:fire("AUCTION_HOUSE_CLOSED")
        ingest.reading = false
        assert.is_true(env:chatContains("it wasn't recorded"))
        env.now = env.now + 5
        env:fire("AUCTION_HOUSE_SHOW")
        local state, left = ns.ScanButton:State()
        assert.are.equal("wait", state) -- not "Scanning..." until the 2-minute timeout
        assert.is_true(left > 14 * 60)
        ns.ScanButton:Refresh()
        assert.truthy(ns.ScanButton.button.label.text:find("Rescan in 14:", 1, true))
        -- a fast scan left paging when the AH closed doesn't block the next
        ns.Settings:Set("scanMode", "fast")
        assert.is_true(ns.ScanButton:Start())
        env:fire("AUCTION_HOUSE_CLOSED")
        env:fire("AUCTION_HOUSE_SHOW")
        assert.are.equal("ready", ns.ScanButton:State())
        assert.is_true(ns.ScanButton:Start())
        ns.Settings:Set("scanMode", "detailed")
        _G.AuctionHouseFrame = nil
      end
    )

    it(
      "AME's window as the auction house: the game's, put out of sight, is back to normal however it closes",
      function()
        seeded()
        local ah = CreateFrame("Frame")
        ah.CloseButton = CreateFrame("Button", nil, ah)
        _G.AuctionHouseFrame = ah
        env:fire("AUCTION_HOUSE_SHOW")
        env:advance(0.1)
        assert.are.equal(0.001, ah:GetScale()) -- tucked away
        -- a scan running meanwhile: its button on the game's window keeps its width (text measured at a speck's
        -- scale comes out thousands of pixels wide, and the game couldn't draw its border on the next visit)
        local b = ns.ScanButton.button
        assert.is_false(ns.Widgets.Measurable(b))
        local w = b:GetWidth()
        b.label:SetText("Scanning... and a much longer label than before")
        ns.ScanButton:Refresh()
        assert.are.equal(w, b:GetWidth())
        ah.scripts.OnHide(ah) -- closed by the game (or anything else) without AUCTION_HOUSE_CLOSED first
        assert.are.equal(1, ah:GetScale())
        assert.are.equal(1, ah:GetAlpha())
        assert.is_true(ns.Widgets.Measurable(b)) -- back to normal: fitted to its label again
        assert.are.equal(math.ceil(b.label:GetStringWidth()) + 20, b:GetWidth())
        env:fire("AUCTION_HOUSE_CLOSED")
        assert.are.equal(1, ah:GetScale())
        _G.AuctionHouseFrame = nil
      end
    )

    it("Settings, Data: what AME holds per market, the one you're on first", function()
      seeded()
      local text = ns.SettingsScreen.GatherEnv().summary
      assert.truthy(text:find("(this market)", 1, true), text)
      assert.truthy(text:find("history from", 1, true), text)
      assert.truthy(text:find("hourly prices for %d+ of the last 168 hours"), text)
      assert.truthy(text:find("full scans and", 1, true), text)
      assert.truthy(text:find("All markets:", 1, true), text)
      assert.truthy(text:find("Ledger:", 1, true), text)
    end)

    it("Full scan finds the old auction house window too, even when it loads after the event", function()
      seeded()
      env:fire("AUCTION_HOUSE_SHOW") -- no window yet
      assert.is_nil(ns.ScanButton.button)
      _G.AuctionFrame = CreateFrame("Frame")
      env:fire("ADDON_LOADED", "Blizzard_AuctionUI")
      local b = ns.ScanButton.button
      assert.is_not_nil(b)
      assert.is_true(b:IsShown())
      _G.AuctionFrame = nil
    end)
  end)

  describe("guild sync", function()
    local sent, deliver, handlers

    -- protocol: 2 for sync v2 (the default); these tests are v1's unless they say so
    local function bootSync(protocol)
      sent, handlers = {}, {}
      boot({
        pre = function(n)
          n.AME.syncTransport = {
            Register = function(_, prefix, handler)
              handlers[prefix] = handler
              if prefix == "AME1" then
                deliver = handler
              end
            end,
            Send = function(_, prefix, msg, distribution, target)
              sent[#sent + 1] = { prefix = prefix, msg = msg, distribution = distribution, target = target }
            end,
          }
        end,
      })
      if protocol ~= 2 then
        ns.Settings:Set("syncProtocol", 1)
        ns.SyncService:InitV2()
      end
      env.inGuild = true
      env.npcFaction = "Horde"
      env:fire("AUCTION_HOUSE_SHOW")
    end

    -- a guildmate's packed full scan
    local function peerScan(prices)
      local acc = ns.Stats.NewAccumulator()
      for id, p in pairs(prices) do
        acc:Add(id, p, 1)
      end
      return {
        t = env.now - 600,
        src = "Guild Mate",
        k = "full",
        s = ns.Codec.Pack(ns.Codec.EncodeSnapshot(acc:Finish()), ns.AME.compressor),
      }
    end

    it("shares auction outcomes with the guild; guildmates' count in sell-through and posting advice", function()
      bootSync()
      env.now = env.now - env.now % 86400 + 3600
      fullScan({ { 2589, 1000, 100 } })
      env.now = env.now + 6 * 3600
      fullScan({ { 2589, 1000, 70 } }) -- 120 a day leave the AH
      env:advance(4)
      drainJobs()
      local shard = ns.AME:CurrentShard()
      -- a guildmate listed it 10 times: all 100 units expired, and their posting model learned it sells slower
      local items = ns.SellThrough.EncodeItems({ { 2589, { s = 0, e = 100, c = 0, n = 10 }, -0.5, 10, -1, 10 } })
      deliver(ns.Sync.EncodeOutcomes(shard, env.now, items), "GUILD", "Guild Mate")
      env:advance(61) -- guildmates' numbers are taken in once they have been quiet a minute
      drainJobs()
      local s = ns.AME.index.items[2589]
      assert.are.equal(0, s.sellThrough)
      assert.are.equal(1, s.stPeers)
      assert.truthy(s.sellRate < 30, s.sellRate)
      -- what their listings taught their posting model counts in yours
      local merged =
        ns.SellThrough.MergeProfile(ns.Posting:Profile(shard, 2589), ns.Posting:SharedOutcomes(shard, 2589))
      assert.are.equal(-1, merged.speed)
      assert.are.equal(-0.5, merged.calib)
      -- you share yours: a listing of yours expired
      C_AuctionHouse.PostCommodity({ itemID = 2589 }, 3, 10, 1000)
      env.now = env.now + 24 * 3600
      env:fire("CHAT_MSG_SYSTEM", "Your auction of Item 2589 has expired.")
      local before = #sent
      ns.SyncService:Announce()
      local shared
      for i = before + 1, #sent do
        local m = ns.Sync.Decode(sent[i].msg)
        if m and m.type == "outcomes" then
          shared = m
          assert.are.equal("GUILD", sent[i].distribution)
        end
      end
      assert.is_not_nil(shared)
      assert.are.equal(10, ns.SellThrough.DecodeItems(shared.items)[2589].r.e)
      -- nothing new: not sent again until an hour has passed
      before = #sent
      ns.SyncService:Announce()
      for i = before + 1, #sent do
        assert.are_not.equal("outcomes", (ns.Sync.Decode(sent[i].msg) or {}).type)
      end
      -- a blocked player's numbers don't count
      assert.are.equal(1, ns.Posting:SellThroughTotals(shard)[2589].peers)
      ns.SyncService:Block("Guild Mate")
      assert.are.equal(0, ns.Posting:SellThroughTotals(shard)[2589].peers)
    end)

    it("Sync now: announces ours and asks the guild to announce theirs; queries are answered once", function()
      bootSync()
      fullScan({ { 2589, 1000, 10 } })
      local function kinds(from)
        local out = {}
        for i = from + 1, #sent do
          local m = ns.Sync.Decode(sent[i].msg)
          out[#out + 1] = m and m.type .. ":" .. sent[i].distribution
        end
        return table.concat(out, " ")
      end
      -- Sync now
      local before = #sent
      assert.is_true((ns.SyncService:SyncNow()))
      assert.truthy(kinds(before):find("query:GUILD", 1, true))
      assert.truthy(kinds(before):find("announce:GUILD", 1, true))
      -- again right away: not yet
      local ok, why = ns.SyncService:SyncNow()
      assert.is_nil(ok)
      assert.truthy(why:find("try again"))
      -- a guildmate pressed it: we announce, once for several askers
      local shard = ns.AME:CurrentShard()
      env.now = env.now + 60
      before = #sent
      deliver(ns.Sync.EncodeQuery(shard), "GUILD", "Guild Mate")
      deliver(ns.Sync.EncodeQuery(shard), "GUILD", "Other Mate")
      assert.are.equal("announce:GUILD", kinds(before))
      -- with sync off, the button says so
      ns.Settings:Set("syncGuild", false)
      ns.Settings:Set("syncTrusted", false)
      env.now = env.now + 60
      local off, said = ns.SyncService:SyncNow()
      assert.is_nil(off)
      assert.truthy(said:find("Sync is off"))
    end)

    it("relays other players' scans for every auction house, and backfills a day of scans quickly", function()
      bootSync()
      -- we (player 2) received player 1's goblin-AH scan earlier and hold our own Horde scan
      fullScan({ { 2589, 1000, 10 } })
      local relayed = peerScan({ [2589] = 1500 })
      relayed.src = "Player One"
      local entry = relayed
      deliver(ns.Sync.EncodeAnnounce("TestRealm|Neutral", { { t = entry.t, src = entry.src } }), "GUILD", "Player One")
      local req = ns.Sync.Decode(sent[#sent].msg)
      assert.are.equal("request", req.type) -- standing at the Horde AH, the goblin AH's scan is still wanted
      assert.are.equal("TestRealm|Neutral", req.shard)
      deliver(ns.Sync.EncodeScan("TestRealm|Neutral", entry), "WHISPER", "Player One")
      drainJobs()
      assert.are.equal("Player One", AME_HistoryDB.shards["TestRealm|Neutral"].raw[1].src)
      -- player 1 logs off; our next announcement carries their scan (for player 3), for both houses
      local before = #sent
      ns.SyncService:Announce()
      local shards, srcs = {}, {}
      for i = before + 1, #sent do
        local m = ns.Sync.Decode(sent[i].msg)
        shards[m.shard] = true
        for _, s in ipairs(m.scans) do
          srcs[s.src] = true
        end
      end
      assert.is_true(shards["TestRealm|Horde"] and shards["TestRealm|Neutral"])
      assert.is_true(srcs["Player One"])
      -- a day of 6 scans from a guild mate: 4 requested from one announcement
      local scans = {}
      for i = 1, 6 do
        scans[i] = { t = env.now - i * 3600, src = "Busy Scanner" }
      end
      before = #sent
      deliver(ns.Sync.EncodeAnnounce("TestRealm|Horde", scans), "GUILD", "Busy Scanner")
      assert.are.equal(4, #sent - before)
    end)

    it("announces our full scan to the guild after recording it", function()
      bootSync()
      fullScan({ { 2589, 1000, 10 } })
      local last = sent[#sent]
      assert.are.equal("GUILD", last.distribution)
      assert.are.equal("announce", ns.Sync.Decode(last.msg).type)
    end)

    it("requests a scan it lacks and merges the reply", function()
      bootSync()
      local entry = peerScan({ [2589] = 120, [4306] = 900 })
      deliver(ns.Sync.EncodeAnnounce("TestRealm|Horde", { { t = entry.t, src = entry.src } }), "GUILD", "Guild Mate")
      local req = ns.Sync.Decode(sent[#sent].msg)
      assert.are.equal("request", req.type)
      assert.are.equal("Guild Mate", sent[#sent].target)

      deliver(ns.Sync.EncodeScan("TestRealm|Horde", entry), "WHISPER", "Guild Mate")
      drainJobs()
      local raw = AME_HistoryDB.shards["TestRealm|Horde"].raw
      assert.are.equal("Guild Mate", raw[#raw].src)
      assert.is_true(env:chatContains("received a full scan from Guild Mate"))
      assert.are.equal(1, AME_DB.stats.syncReceived)

      -- the same announcement again: nothing more to request
      local before = #sent
      deliver(ns.Sync.EncodeAnnounce("TestRealm|Horde", { { t = entry.t, src = entry.src } }), "GUILD", "Guild Mate")
      assert.are.equal(before, #sent)
    end)

    describe("v2", function()
      local SHARD = "TestRealm|Horde"

      -- A v2 guildmate: their own engine, on the guild channel with us. have: { [objKey] = { payload, t, src, key } }
      local function v2Peer(name)
        local V2 = ns.SyncV2
        local peer = { name = name, have = {}, got = {}, read = #sent }
        local function hours0()
          return math.floor(env.now / 3600), math.floor(env.now / 86400) - 1
        end
        peer.host = {
          Allowed = function()
            return true
          end,
          Shards = function()
            return { SHARD }
          end,
          Manifest = function()
            local hour0, day0 = hours0()
            local m = { scanT = 0, hour0 = hour0, hours = {}, day0 = day0, days = {} }
            for k in pairs(peer.have) do
              local kind, ref = k:match("#(%a)#(%d+)$")
              ref = tonumber(ref)
              if kind == "h" then
                m.hours[ref] = true
              elseif kind == "d" then
                m.days[ref] = true
              else
                m.scanT = math.max(m.scanT, ref)
              end
            end
            return m
          end,
          Has = function(_, shard, kind, ref)
            return peer.have[V2.ObjKey(shard, kind, ref)] ~= nil
          end,
          Wanted = function(_, shard, kind, ref)
            return peer.have[V2.ObjKey(shard, kind, ref)] == nil
          end,
          Wants = function(_, shard, m)
            local out = {}
            if m.scanT > 0 and not peer.have[V2.ObjKey(shard, "s", m.scanT)] then
              out[#out + 1] = { kind = "s", ref = m.scanT }
            end
            for hour in pairs(m.hours) do
              if not peer.have[V2.ObjKey(shard, "h", hour)] then
                out[#out + 1] = { kind = "h", ref = hour }
              end
            end
            return out
          end,
          Object = function(_, shard, kind, ref, done)
            local o = peer.have[V2.ObjKey(shard, kind, ref)]
            done(o and { kind = kind, ref = ref, payload = o[1], t = o[2], src = o[3], key = o[4] })
          end,
          Accept = function(_, shard, obj)
            peer.got[V2.ObjKey(shard, obj.kind, obj.ref)] = obj
          end,
        }
        peer.engine = V2.New({
          name = name,
          send = function(msg)
            handlers.AME2(msg, "GUILD", name)
          end,
          now = GetTime,
          after = function(seconds, fn)
            C_Timer.After(seconds, fn)
          end,
          random = math.random,
          host = peer.host,
        })
        -- what we sent on the v2 prefix reaches them
        function peer:pump()
          for i = self.read + 1, #sent do
            if sent[i].prefix == "AME2" then
              self.engine:OnMessage(sent[i].msg, "Tyken")
            end
          end
          self.read = #sent
        end
        return peer
      end

      -- time passes for us and the guildmate
      local function run(peer, seconds)
        for _ = 1, seconds * 2 do
          env:advance(0.5)
          drainJobs()
          peer:pump()
        end
      end

      -- the guildmate's own history (a store of their own), with a full scan at t
      local function peerHistory(t, prices)
        local data = {}
        local store = ns.Store.New(data, {
          compressor = ns.AME.compressor,
          now = function()
            return env.now
          end,
        })
        local acc = ns.Stats.NewAccumulator()
        for id, p in pairs(prices) do
          acc:Add(id, p, 5)
        end
        store:AddScan(acc:Finish(), t, "Guild Mate")
        return data, store
      end

      local function v2Sent(from)
        local out = {}
        for i = from + 1, #sent do
          if sent[i].prefix == "AME2" then
            out[#out + 1] = sent[i]
          end
        end
        return out
      end

      it("our full scan goes to the guild once, paced, and arrives whole", function()
        bootSync(2)
        local peer = v2Peer("Guild Mate")
        local before = #sent
        fullScan({ { 2589, 1000, 10 }, { 4306, 900, 4 } })
        run(peer, 60)
        local mine = AME_HistoryDB.shards[SHARD].raw[1]
        local got = peer.got[ns.SyncV2.ObjKey(SHARD, "s", mine.t)]
        assert.is_not_nil(got)
        assert.are.equal(mine.s, ns.AME.compressor:Unwire(got.payload))
        assert.are.equal("Tyken", got.src)
        -- over v2 only: no v1 announcement to the guild (nobody's on v1)
        local v1Guild = 0
        for i = before + 1, #sent do
          local s = sent[i]
          if s.prefix == "AME1" and s.distribution == "GUILD" and ns.Sync.Decode(s.msg).type == "announce" then
            v1Guild = v1Guild + 1
          end
        end
        assert.are.equal(0, v1Guild)
        for _, s in ipairs(v2Sent(before)) do
          assert.are.equal("GUILD", s.distribution)
          assert.truthy(#s.msg <= 255, #s.msg)
        end
      end)

      it("asks for hours it lacks, merges them into the chart and the day, and serves them on", function()
        bootSync(2)
        fullScan({ { 2589, 1000, 10 } })
        local peer = v2Peer("Guild Mate")
        local t = env.now - 5 * 3600
        local pdata = peerHistory(t, { [2589] = 1100, [4306] = 900 })
        local hour = math.floor(t / 3600)
        local e = pdata.hours[hour]
        peer.have[ns.SyncV2.ObjKey(SHARD, "h", hour)] = { ns.AME.compressor:Wire(e.s), e.t, e.src, e.key }
        peer.engine:Announce()
        run(peer, 60)
        local data = AME_HistoryDB.shards[SHARD]
        assert.is_not_nil(data.hours[hour])
        assert.are.equal(e.s, data.hours[hour].s)
        assert.are.equal("Guild Mate", data.hours[hour].src)
        assert.is_true(data.seen[math.floor(t / 86400)][e.key]) -- in the day's numbers, once
        assert.is_true(AME_DB.stats.syncReceived >= 1)
        -- the item chart's 7D range plots it
        local pts
        ns.AME:WithStore("t", SHARD, function(store)
          return store:Intraday(4306, env.now - 7 * 86400)
        end, function(_, p)
          pts = p
        end)
        drainJobs()
        assert.are.equal(1, #pts)
        assert.are.equal("hour", pts[1].kind)
        -- another guildmate without it gets it from us
        local other = v2Peer("Other Mate")
        ns.SyncService:Announce()
        run(other, 120)
        assert.is_not_nil(other.got[ns.SyncV2.ObjKey(SHARD, "h", hour)])
      end)

      it("takes a whole day it has nothing of", function()
        bootSync(2)
        fullScan({ { 2589, 1000, 10 } })
        local peer = v2Peer("Guild Mate")
        local day = math.floor(env.now / 86400) - 2
        local _, pstore = peerHistory(day * 86400 + 3600, { [2589] = 1100 })
        peer.have[ns.SyncV2.ObjKey(SHARD, "d", day)] = { ns.AME.compressor:Wire(pstore:ExportDay(day)), day * 86400 }
        -- this guildmate's manifest lists the day; we ask for it (days aren't in the test peer's Wants: it's us asking)
        peer.engine:Announce()
        run(peer, 60)
        local data = AME_HistoryDB.shards[SHARD]
        assert.is_not_nil(data.days[day])
        assert.are.same(pstore.data.days[day], data.days[day])
        assert.are.same(pstore.data.seen[day], data.seen[day]) -- with the scans it holds, so none comes twice
        assert.are.equal(
          1,
          #ns.Store.New(data, { compressor = ns.AME.compressor, now = GetServerTime }):Series(2589, day, day)
        )
      end)

      it("a blocked guildmate's objects aren't taken", function()
        bootSync(2)
        fullScan({ { 2589, 1000, 10 } })
        ns.SyncService:Block("Guild Mate")
        local peer = v2Peer("Guild Mate")
        local t = env.now - 5 * 3600
        local pdata = peerHistory(t, { [2589] = 1100 })
        local hour = math.floor(t / 3600)
        local e = pdata.hours[hour]
        peer.have[ns.SyncV2.ObjKey(SHARD, "h", hour)] = { ns.AME.compressor:Wire(e.s), e.t, e.src, e.key }
        peer.engine:Push(SHARD, "h", hour)
        run(peer, 60)
        assert.is_nil(AME_HistoryDB.shards[SHARD].hours[hour])
      end)

      it("serves v1 players alongside: announces over v1 while one is around, and takes their scans", function()
        bootSync(2)
        fullScan({ { 2589, 1000, 10 } })
        local function v1Announces(from)
          local n = 0
          for i = from + 1, #sent do
            local s = sent[i]
            if s.prefix == "AME1" and s.distribution == "GUILD" and ns.Sync.Decode(s.msg).type == "announce" then
              n = n + 1
            end
          end
          return n
        end
        local before = #sent
        ns.SyncService:Announce()
        assert.are.equal(0, v1Announces(before))
        -- a v1 player announces: we request their scan over v1, and announce over v1 from now on
        local entry = peerScan({ [2589] = 1200 })
        entry.src = "Old Timer"
        deliver(ns.Sync.EncodeAnnounce(SHARD, { { t = entry.t, src = entry.src } }), "GUILD", "Old Timer")
        assert.are.equal("request", ns.Sync.Decode(sent[#sent].msg).type)
        assert.are.equal("Old Timer", sent[#sent].target)
        before = #sent
        ns.SyncService:Announce()
        assert.are.equal(1, v1Announces(before))
        -- a v2 player's v1 announcement (sent because of the v1 player) isn't asked for over v1
        handlers.AME2(
          ns.SyncV2.EncodeManifest(SHARD, { hour0 = 1, hours = {}, day0 = 1, days = {} }),
          "GUILD",
          "New Mate"
        )
        before = #sent
        deliver(ns.Sync.EncodeAnnounce(SHARD, { { t = entry.t + 60, src = "New Mate" } }), "GUILD", "New Mate")
        assert.are.equal(before, #sent)
        -- on v1 (the setting), no v2 at all
        ns.Settings:Set("syncProtocol", 1)
        ns.SyncService:InitV2()
        assert.is_nil(ns.SyncService.v2)
        before = #sent
        ns.SyncService:Announce()
        assert.are.equal(0, #v2Sent(before))
        assert.are.equal(1, v1Announces(before))
      end)

      it("Sharing: the week's hours here, a catch-up as one progress row, and the protocol switch", function()
        bootSync(2)
        fullScan({ { 2589, 1000, 10 } })
        assert.are.equal(1, ns.SyncService:V2Status().hours)
        -- a catch-up: a dozen objects queued from one guildmate read as one progress row, with the time left
        local incoming = ns.SyncService.v2.incoming
        for i = 1, 12 do
          incoming["Guild Mate#" .. i] = {
            shard = SHARD,
            kind = "h",
            ref = i,
            got = i == 1 and 50 or 0,
            n = 100,
            sender = "Guild Mate",
            blockAt = i == 1 and GetTime() or nil, -- the first one's blocks are coming in
            k = ns.SyncV2.ObjKey(SHARD, "h", i),
            oid = "o" .. i,
            lastAt = GetTime(),
            at = GetTime(),
          }
        end
        local function moving() -- what's coming in (our own fresh scan may be going out too)
          local out = {}
          for _, m in ipairs(ns.UI:SyncActivityData().moving) do
            if not m.mine then
              out[#out + 1] = m
            end
          end
          return out
        end
        local rows = moving()
        assert.are.equal(1, #rows)
        assert.are.equal("From Guild Mate", rows[1].who)
        assert.truthy(rows[1].what:find("12 hours", 1, true), rows[1].what)
        assert.are.equal("~21 min left", rows[1].left)
        assert.truthy(math.abs(rows[1].frac - 50 / 1200) < 1e-9)
        assert.is_nil(rows[1].why)
        -- nothing for a while, and the guildmate quiet: stalled, with why; Cancel drops what was queued from them
        env:advance(ns.SyncV2.STALL + 1)
        local stalled = moving()[1]
        assert.are.equal("Guild Mate", stalled.from)
        assert.truthy(stalled.left:find("stalled", 1, true), stalled.left)
        assert.truthy(stalled.why:find("Nothing from Guild Mate", 1, true), stalled.why)
        assert.are.equal(12, ns.SyncService:V2Cancel("Guild Mate"))
        assert.is_nil(next(incoming))
        -- the protocol switch: v1 and back
        ns.Settings:Set("syncProtocol", 1)
        ns.SyncService:InitV2()
        assert.is_nil(ns.SyncService.v2)
        ns.Settings:Set("syncProtocol", 2)
        ns.SyncService:InitV2()
        assert.is_not_nil(ns.SyncService.v2)
      end)

      it("asks for every hour before any whole day, and not for a day whose hours are coming", function()
        bootSync(2)
        fullScan({ { 2589, 1000, 10 } })
        local host = ns.SyncService:V2Host()
        local today = math.floor(env.now / 86400)
        local recent = math.floor(env.now / 3600) - 3
        local inDay = (today - 3) * 24 + 12 -- noon, three days ago
        local wants = host:Wants(SHARD, {
          scanT = 0,
          hours = { [recent] = true, [inDay] = true },
          days = { [today - 3] = true, [today - 5] = true },
        })
        local got = {}
        for _, w in ipairs(wants) do
          got[#got + 1] = w.kind .. ":" .. w.ref
        end
        assert.are.same({ "h:" .. recent, "h:" .. inDay, "d:" .. (today - 5) }, got)
      end)

      it("Sharing, Missing here: what a guildmate announced that we don't hold, its size and time", function()
        bootSync(2)
        fullScan({ { 2589, 1000, 10 } })
        local V2 = ns.SyncV2
        local sizes = ns.SyncService.v2.sizes
        for k in pairs(sizes) do -- (our own scan went out to the guild: its size was learned)
          sizes[k] = nil
        end
        local hour0, today = math.floor(env.now / 3600), math.floor(env.now / 86400)
        local newer = env.now + 30 -- a full scan newer than ours
        handlers.AME2(
          V2.EncodeManifest(SHARD, {
            scanT = newer,
            hour0 = hour0,
            hours = { [hour0 - 5] = true, [hour0 - 6] = true },
            day0 = today - 1,
            days = {},
          }),
          "GUILD",
          "Guild Mate"
        )
        local rows, total = ns.SyncService:V2Missing()
        assert.are.equal(1, #rows)
        local r = rows[1]
        assert.are.equal("Guild Mate", r.from)
        assert.are.equal(newer, r.scan)
        -- Their scan says when it was taken, not how much newer: a duration there read as a wait
        assert.are.equal("20 min ago", ns.UI.SyncMissingCells(r, newer + 1200)[3])
        assert.are.equal(2, r.hours)
        assert.are.equal(0, r.bytes) -- no sizes learned yet
        assert.are.equal(3, r.unknown)
        assert.are.equal(1, total.scans)
        -- sizes learned from offers: estimates in bytes and seconds
        ns.SyncService.v2:LearnSize(SHARD, "s", 23000)
        ns.SyncService.v2:LearnSize(SHARD, "h", 2300)
        rows, total = ns.SyncService:V2Missing()
        assert.are.equal(23000 + 2 * 2300, rows[1].bytes)
        assert.are.equal(math.ceil((100 + 2 * 10) * V2.PACE), rows[1].seconds)
        assert.are.equal(rows[1].seconds, total.seconds)
        assert.are.same(AME_DB.sync.v2Sizes, ns.SyncService.v2.sizes) -- kept for the next session
        -- what the Sharing screen's activity card shows
        local data = ns.UI:SyncActivityData()
        local cells = data.rows[1]
        assert.are.equal("Guild Mate", cells[1])
        assert.are.equal("Horde AH", cells[2])
        assert.truthy(data.total:find("full scan, 2 hours", 1, true), data.total)
        -- once asked (the hearers ask after a moment), the row says so
        env:advance(3)
        rows = ns.SyncService:V2Missing()
        assert.are.equal("asked", rows[1].state)
        -- a blocked player's announcement doesn't count
        ns.SyncService.trust:Block("Guild Mate")
        assert.are.equal(0, #ns.SyncService:V2Missing())
      end)

      it("in combat, blocks still arrive, but checking and storing them waits until it ends", function()
        bootSync(2)
        fullScan({ { 2589, 1000, 10 } })
        local peer = v2Peer("Guild Mate")
        local t = env.now - 5 * 3600
        local pdata = peerHistory(t, { [2589] = 1100, [4306] = 900 })
        local hour = math.floor(t / 3600)
        local e = pdata.hours[hour]
        env:advance(0.1) -- the auction house opens AME's window, and with it open background work goes on in combat
        ns.App:Hide()
        peer.have[ns.SyncV2.ObjKey(SHARD, "h", hour)] = { ns.AME.compressor:Wire(e.s), e.t, e.src, e.key }
        local fighting = true
        _G.InCombatLockdown = function()
          return fighting
        end
        finally(function()
          _G.InCombatLockdown = nil
        end)
        peer.engine:Announce()
        for _ = 1, 120 do
          env:advance(0.5)
          env:update(1)
          peer:pump()
        end
        local data = AME_HistoryDB.shards[SHARD]
        assert.are.equal(1, ns.SyncService.v2.stats.objectsReceived) -- all its blocks are here
        assert.is_nil(data.hours[hour]) -- not checked or stored yet
        assert.is_true(ns.AME.jobs:Busy())
        fighting = false
        run(peer, 10)
        assert.are.equal(e.s, data.hours[hour].s)
      end)

      it("keeps a transfer that's under way for a /reload", function()
        bootSync(2)
        fullScan({ { 2589, 1000, 10 } })
        local peer = v2Peer("Guild Mate")
        local t = env.now - 5 * 3600
        local many = {}
        for id = 1000, 1400 do
          many[id] = 1000 + (id * 7919) % 50000
        end
        local pdata = peerHistory(t, many)
        local hour = math.floor(t / 3600)
        local e = pdata.hours[hour]
        local payload = ns.AME.compressor:Wire(e.s)
        assert.truthy(#payload > 2 * ns.SyncV2.BLOCK, #payload) -- several blocks
        peer.have[ns.SyncV2.ObjKey(SHARD, "h", hour)] = { payload, e.t, e.src, e.key }
        peer.engine:Push(SHARD, "h", hour)
        env:advance(0.1) -- the offer
        env:advance(1.1) -- the first block
        ns.SyncService:SaveV2()
        local saved = AME_DB.sync.v2Partial
        assert.is_not_nil(saved)
        assert.are.equal(1, #saved.items)
        assert.are.equal("Guild Mate", saved.items[1].sender)
        local got = ns.SyncService.v2:Status().receiving[1].got
        assert.truthy(got >= 1)
        for _, b in pairs(saved.items[1].blocks) do
          assert.is_nil(b:find("[^%w%(%)]")) -- print-safe in the saved file (EncodeForPrint's alphabet)
        end
        -- after the /reload: picked up where it was, and the rest arrives
        ns.SyncService:InitV2()
        assert.are.equal(got, ns.SyncService.v2:Status().receiving[1].got)
        run(peer, 120)
        assert.are.equal(e.s, AME_HistoryDB.shards[SHARD].hours[hour].s)
      end)
    end)

    it("serves our scans to guildmates who ask", function()
      bootSync()
      fullScan({ { 2589, 1000, 10 } })
      local mine = AME_HistoryDB.shards["TestRealm|Horde"].raw[1]
      deliver(ns.Sync.EncodeRequest("TestRealm|Horde", mine.t, mine.src), "WHISPER", "Guild Mate")
      local reply = ns.Sync.Decode(sent[#sent].msg)
      assert.are.equal("scan", reply.type)
      assert.are.equal("Guild Mate", sent[#sent].target)
      assert.are.equal(mine.s, reply.packed)
    end)

    it("stops whispering a player who logged off mid-transfer, and hides the bounce", function()
      bootSync()
      fullScan({ { 2589, 1000, 10 } })
      local mine = AME_HistoryDB.shards["TestRealm|Horde"].raw[1]
      deliver(ns.Sync.EncodeRequest("TestRealm|Horde", mine.t, mine.src), "WHISPER", "Guild Mate")
      assert.are.equal("Guild Mate", sent[#sent].target)
      -- the rest of the scan still queued in ChatThrottleLib, to them and to the guild
      local function send() end
      local toThem = { "AME1", "chunk", "WHISPER", "Guild Mate", f = send, nSize = 255, n = 4 }
      local toGuild = { "AME1", "announce", "GUILD", f = send, nSize = 100, n = 3 }
      _G.ChatThrottleLib = { Prio = { BULK = { ByName = { AME1 = { toThem, toGuild } } } } }
      -- they log off: the game says so for the next chunk
      local bounce = "No player named 'Guild Mate' is currently playing."
      assert.is_true(ns.SyncService:ChatFilter(bounce)) -- hidden from chat
      assert.is_false(ns.SyncService:ChatFilter("No player named 'Someone Else' is currently playing."))
      assert.is_true(ns.SyncService:OnSystemMessage(bounce))
      assert.are_not.equal(send, toThem.f) -- their chunk drains without being sent
      assert.are.equal(send, toGuild.f) -- the guild's traffic goes on
      -- no more whispers to them for a while
      local before = #sent
      deliver(ns.Sync.EncodeRequest("TestRealm|Horde", mine.t, mine.src), "WHISPER", "Other Mate")
      assert.are.equal(before + 1, #sent)
      ns.SyncService.transport:Send("AME1", "x", "WHISPER", "Guild Mate")
      assert.are.equal(before + 1, #sent)
      -- heard from again: back online
      deliver(ns.Sync.EncodeRequest("TestRealm|Horde", mine.t, mine.src), "WHISPER", "Guild Mate")
      assert.are.equal("Guild Mate", sent[#sent].target)
      _G.ChatThrottleLib = nil
    end)

    it("rejects a poisoned scan that disagrees wildly with our prices", function()
      bootSync()
      local rows = {}
      for id = 1, 10 do
        rows[#rows + 1] = { id, 1000, 1 }
      end
      fullScan(rows)
      env:advance(4)
      drainJobs()
      local prices = {}
      for id = 1, 10 do
        prices[id] = 1000000 -- 1000x our market
      end
      local entry = peerScan(prices)
      deliver(ns.Sync.EncodeAnnounce("TestRealm|Horde", { { t = entry.t, src = entry.src } }), "GUILD", "Guild Mate")
      deliver(ns.Sync.EncodeScan("TestRealm|Horde", entry), "WHISPER", "Guild Mate")
      drainJobs()
      assert.are.equal(1, AME_DB.stats.syncRejected)
      assert.are.equal(1, #AME_HistoryDB.shards["TestRealm|Horde"].raw)
    end)

    it("ignores scans nobody asked for from players it doesn't trust", function()
      bootSync()
      deliver(ns.Sync.EncodeScan("TestRealm|Horde", peerScan({ [2589] = 1000 })), "WHISPER", "Random Stranger")
      drainJobs()
      assert.is_nil(AME_HistoryDB.shards["TestRealm|Horde"])
    end)

    it("pairs trusted players with a hello / approve handshake and syncs over whispers", function()
      bootSync()
      local svc = ns.SyncService
      -- a stranger asks to share: becomes a pending request with a chat notice
      deliver(ns.Sync.EncodeHello("TestRealm|Horde"), "WHISPER", "Ada Lovelace")
      assert.are.equal(1, #svc.trust:PendingList())
      assert.is_true(env:chatContains("wants to share auction prices"))
      -- approving replies with an accept and trusts them both ways
      svc:Approve("Ada Lovelace")
      local last = sent[#sent]
      assert.are.equal("accept", ns.Sync.Decode(last.msg).type)
      assert.are.equal("Ada Lovelace", last.target)
      assert.is_true(svc.trust.db.trusted["ada lovelace"].mutual)
      -- their whispered announcements are now accepted and answered with requests
      local entry = peerScan({ [2589] = 1000 })
      deliver(
        ns.Sync.EncodeAnnounce("TestRealm|Horde", { { t = entry.t, src = entry.src } }),
        "WHISPER",
        "Ada Lovelace"
      )
      assert.are.equal("request", ns.Sync.Decode(sent[#sent].msg).type)
      deliver(ns.Sync.EncodeScan("TestRealm|Horde", entry), "WHISPER", "Ada Lovelace")
      drainJobs()
      assert.are.equal(1, AME_DB.stats.syncReceived)
      assert.are.equal(1, svc.trust.db.peers["ada lovelace"].received)
      -- adding someone sends them a hello; their accept makes it mutual
      svc:AddTrusted("Bob Builder")
      assert.are.equal("hello", ns.Sync.Decode(sent[#sent].msg).type)
      assert.is_false(svc.trust.db.trusted["bob builder"].mutual)
      deliver(ns.Sync.EncodeAccept("TestRealm|Horde"), "WHISPER", "Bob Builder")
      assert.is_true(svc.trust.db.trusted["bob builder"].mutual)
      -- announcements go to trusted players heard from recently (Ada, Bob), on top of the guild
      local before = #sent
      svc:Announce()
      local whispered = {}
      for i = before + 1, #sent do
        if sent[i].distribution == "WHISPER" then
          whispered[#whispered + 1] = sent[i].target
        end
      end
      table.sort(whispered)
      assert.are.same({ "Ada Lovelace", "Bob Builder" }, whispered)
    end)

    it("drops data from players blocked by the guild officers or by me, including relayed scans", function()
      bootSync()
      _G.GetGuildInfoText = function()
        return "Be nice.\nAME block: Price Fixer"
      end
      local svc = ns.SyncService
      -- roster updates fire whenever anyone logs on or off: the guild info is re-read at most once a minute
      env:fire("GUILD_ROSTER_UPDATE")
      env:advance(svc.GUILD_INFO_EVERY)
      assert.are.equal("guild", svc.trust:IsBlocked("Price Fixer"))
      -- in combat the game blocks reading it: it waits until combat ends
      _G.GetGuildInfoText = function()
        return "AME block: Price Fixer, Second Fixer"
      end
      _G.InCombatLockdown = function()
        return true
      end
      env:advance(svc.GUILD_INFO_EVERY)
      env:fire("GUILD_ROSTER_UPDATE")
      assert.is_falsy(svc.trust:IsBlocked("Second Fixer"))
      _G.InCombatLockdown = function()
        return false
      end
      env:fire("PLAYER_REGEN_ENABLED")
      assert.are.equal("guild", svc.trust:IsBlocked("Second Fixer"))
      _G.InCombatLockdown = nil
      -- an announce from the blocked player is ignored: no request goes out
      local entry = peerScan({ [2589] = 1000 })
      local before = #sent
      deliver(ns.Sync.EncodeAnnounce("TestRealm|Horde", { { t = entry.t, src = entry.src } }), "GUILD", "Price Fixer")
      assert.are.equal(before, #sent)
      -- a guild mate relaying a scan made by the blocked player is ignored too
      local relayed = peerScan({ [2589] = 1000 })
      relayed.src = "Price Fixer"
      deliver(
        ns.Sync.EncodeAnnounce("TestRealm|Horde", { { t = relayed.t, src = relayed.src } }),
        "GUILD",
        "Guild Mate"
      )
      assert.are.equal(before, #sent)
      assert.is_true(AME_DB.stats.syncBlocked >= 2)
      -- personal block from the Sync tab's peer list
      deliver(ns.Sync.EncodeHello("TestRealm|Horde"), "WHISPER", "Spam Bot")
      svc:Block("Spam Bot")
      assert.are.equal("me", svc.trust:IsBlocked("Spam Bot"))
      assert.are.equal(0, #svc.trust:PendingList())
      _G.GetGuildInfoText = nil
    end)

    it("an item to vendor: says when making something of it first pays more (a recipe you know)", function()
      bootSync()
      local me = ns.Trading.CharKey()
      -- First Aid: a bandage from one cloth; the cloth vendors for 1s 50c, the bandage for 3s; neither sells on the AH
      AME_DB.crafting = {
        chars = { [me] = { professions = { [129] = { skill = 150, learned = { [7928] = true } } } } },
        catalog = {
          [129] = {
            name = "First Aid",
            recipes = {
              [7928] = {
                out = 6450,
                min = 1,
                r = { { 4306, 1 } },
                tools = { "Bandage Kit" },
                toolIDs = { ["Bandage Kit"] = 2592 },
                at = { "Campfire" },
              },
            },
          },
        },
      }
      ns.ItemCache.Get(4306).sellPrice = 150
      ns.ItemCache.Get(6450).sellPrice = 300
      local saved = ns.AME.FactionIndex
      finally(function()
        ns.AME.FactionIndex = saved
      end)
      ns.AME.FactionIndex = function()
        return { items = { [4306] = { market = 100, avg30 = 100 } } }
      end
      local c = ns.CraftModel.Instead(4306)
      assert.are.equal(6450, c.product)
      assert.are.equal("vendor", c.where)
      assert.are.equal(300, c.each)
      assert.are.equal(150, c.raw)
      -- without the recipe: nothing to suggest
      AME_DB.crafting.chars[me].professions[129].learned = {}
      assert.is_nil(ns.CraftModel.Instead(4306))
    end)

    it("bag corners share one 'craft it instead' setup per round, and pause inside it (many recipes)", function()
      bootSync()
      -- three characters with 700 recipes each; each recipe makes something of one of 50 vendor items
      local chars, catalog = {}, { name = "Tailoring", recipes = {} }
      for c = 1, 3 do
        local learned = {}
        for i = 1, 700 do
          local id = 100000 + c * 1000 + i
          learned[id] = true
          catalog.recipes[id] = { out = 20000 + i, min = 1, r = { { 10000 + i % 50, 2 } } }
        end
        chars["TestRealm:Crafter" .. c] = { professions = { [197] = { skill = 300, learned = learned } } }
      end
      AME_DB.crafting = { chars = chars, catalog = { [197] = catalog } }
      local items, bag = {}, {}
      for i = 0, 49 do
        items[10000 + i] = { market = 100, avg30 = 100, signal = "vendor" }
        env.sellPrices[10000 + i] = 150
        bag[#bag + 1] = { hyperlink = "|Hitem:" .. (10000 + i) .. "::::::::|h", stackCount = 5 }
      end
      for i = 1, 700 do
        env.sellPrices[20000 + i] = 1000 -- every product vendors for more than its two reagents
      end
      local index = { items = items }
      local savedIndex, container, jobs = ns.AME.FactionIndex, _G.C_Container, ns.AME.jobs
      local get = ns.Recipes.Get
      finally(function()
        ns.AME.FactionIndex, _G.C_Container, ns.AME.jobs, ns.Recipes.Get = savedIndex, container, jobs, get
      end)
      ns.AME.FactionIndex = function()
        return index
      end
      _G.C_Container = {
        GetContainerNumSlots = function(b)
          return b == 0 and #bag or 0
        end,
        GetContainerItemInfo = function(b, s)
          return b == 0 and bag[s] or nil
        end,
      }
      -- the clock counts work: a recipe looked up, or an item priced
      local work = 0
      ns.Recipes.Get = function(...)
        work = work + 1
        return get(...)
      end
      local api = ns.API.v1
      local worth = api.GetWorth
      api.GetWorth = function(...)
        work = work + 1
        return worth(...)
      end
      finally(function()
        api.GetWorth = worth
      end)
      ns.AME.jobs = ns.Jobs.New({
        budgetMs = 20,
        clock = function()
          return work
        end,
      })
      ns.Baganator.values = {}
      ns.Baganator:Prime(true)
      local longest, ticks = 0, 0
      while ns.AME.jobs:Busy() do
        local before = work
        ns.AME.jobs:Tick()
        longest = math.max(longest, work - before)
        ticks = ticks + 1
        assert.truthy(ticks < 1000, "the job never finished")
      end
      -- the recipes were looked up once for the whole bag, not once per item
      assert.truthy(work < 2 * 2100 + 100, "work: " .. work) -- the setup and the products' recipes, once each
      -- and no step ran far past the budget: it paused inside the setup, not only between items
      assert.truthy(longest <= 21, "longest step: " .. longest)
      -- every item got its tip: make something of it
      for i = 0, 49 do
        local e = ns.Baganator.values[bag[i + 1].hyperlink]
        assert.are.equal("craft", e and e.tip)
      end
    end)

    it(
      "who can make it: your characters' recipes go out with sync, guildmates' come in, and the finder searches them",
      function()
        bootSync()
        local svc = ns.SyncService
        local me = ns.Trading.CharKey()
        AME_DB.crafting = {
          chars = { [me] = { professions = { [164] = { skill = 230, learned = { [100] = true, [101] = true } } } } },
        }
        ns.Professions.changed = true
        svc:ShareRecipes()
        local m = ns.Sync.Decode(sent[#sent].msg)
        assert.are.equal("recipes", m.type)
        assert.are.equal("GUILD", sent[#sent].distribution)
        assert.are.same({ [164] = { skill = 230, ids = { [100] = true, [101] = true } } }, ns.Crafters.Decode(m.body))
        -- unchanged: not again within the hour
        local before = #sent
        svc:ShareRecipes()
        assert.are.equal(before, #sent)
        -- a guildmate's crafter arrives; a whisper from someone untrusted is ignored
        local body = ns.Crafters.Encode({ [164] = { skill = 300, ids = { [100] = true } } })
        deliver(ns.Sync.EncodeRecipes("TestRealm|Horde", env.now, "Brakka", body), "GUILD", "Guild Mate")
        deliver(ns.Sync.EncodeRecipes("TestRealm|Horde", env.now, "Faker", body), "WHISPER", "Stranger")
        local who = ns.Crafters.Shared():WhoKnows(100)
        assert.are.equal(2, #who)
        assert.is_true(who[1].mine) -- yours first
        assert.are.equal("Brakka", who[2].name)
        assert.is_nil(AME_DB.crafters.Faker)
        -- the finder: by name (the recipe's spell name)
        rawset(_G, "GetSpellInfo", function(id)
          return ({ [100] = "Heavy Mithril Gauntlet", [101] = "Mithril Coif" })[id]
        end)
        finally(function()
          rawset(_G, "GetSpellInfo", nil)
        end)
        local results = ns.Crafters.Shared():Search("gauntlet")
        assert.are.equal(1, #results)
        assert.are.equal(2, #results[1].who)
      end
    )

    it(
      "asking for recipes: a guildmate's Ask shows the popup, Send whispers ours, theirs come back by whisper",
      function()
        bootSync()
        local me = ns.Trading.CharKey()
        AME_DB.crafting = {
          chars = { [me] = { professions = { [164] = { skill = 230, learned = { [100] = true } } } } },
        }
        rawset(_G, "GetNumGuildMembers", function()
          return 1
        end)
        rawset(_G, "GetGuildRosterInfo", function()
          return "Sela-TestRealm", "", 0, 60, "", "", "", "", true
        end)
        finally(function()
          rawset(_G, "GetNumGuildMembers", nil)
          rawset(_G, "GetGuildRosterInfo", nil)
        end)
        local shown
        ns.Widgets.Confirm = function(_, _, _, onAccept)
          shown = onAccept
        end
        deliver(ns.Sync.EncodeAskRecipes("TestRealm|Horde"), "WHISPER", "Sela")
        assert.truthy(shown)
        local before = #sent
        shown()
        local m = ns.Sync.Decode(sent[before + 1].msg)
        assert.are.equal("recipes", m.type)
        assert.are.equal("WHISPER", sent[before + 1].distribution)
        assert.are.equal("Sela", sent[before + 1].target)
        -- asking them: a whisper; their recipes, whispered back, are taken (a stranger's are not)
        ns.RecipeAsk.Ask("Sela")
        assert.are.equal("askRecipes", ns.Sync.Decode(sent[#sent].msg).type)
        local body = ns.Crafters.Encode({ [333] = { skill = 300, ids = { [7] = true } } })
        deliver(ns.Sync.EncodeRecipes("TestRealm|Horde", env.now, "Sela", body), "WHISPER", "Sela")
        deliver(ns.Sync.EncodeRecipes("TestRealm|Horde", env.now, "Faker", body), "WHISPER", "Stranger")
        assert.truthy(AME_DB.crafters.Sela)
        assert.is_nil(AME_DB.crafters.Faker)
      end
    )

    it("recipe sources: a merchant's patterns are recorded, shown on the recipe's tooltip and shared", function()
      bootSync()
      local RS = ns.RecipeSources
      RS.IsRecipe = function(id)
        return id == 7978
      end
      local stubs = {
        GetMerchantNumItems = function()
          return 2
        end,
        GetMerchantItemLink = function(i)
          return ({
            "|cffffffff|Hitem:7978::::::::60:::::|h[Plans: Thick Bronze Darts]|h|r",
            "|cffffffff|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|r",
          })[i]
        end,
        GetMerchantItemInfo = function(i)
          return "x", 0, i == 1 and 1200 or 10
        end,
        GetRealZoneText = function()
          return "Stonetalon Mountains"
        end,
      }
      for k, fn in pairs(stubs) do
        rawset(_G, k, fn)
      end
      local unitName = _G.UnitName
      rawset(_G, "UnitName", function(u)
        return u == "npc" and "Kulwia" or unitName(u)
      end)
      finally(function()
        for k in pairs(stubs) do
          rawset(_G, k, nil)
        end
        rawset(_G, "UnitName", unitName)
      end)
      env:fire("MERCHANT_SHOW")
      env:advance(1)
      local list = AME_DB.recipeSources[7978]
      assert.are.equal(1, #list)
      assert.are.same(
        { "vendor", "Kulwia", "Stonetalon Mountains", 1200 },
        { list[1].kind, list[1].npc, list[1].zone, list[1].price }
      )
      assert.is_nil(AME_DB.recipeSources[2589]) -- not a recipe
      local lines = RS.TooltipLines(7978)
      assert.truthy(lines[1]:find("Sold by Kulwia, Stonetalon Mountains", 1, true), lines[1])
      -- shared with the guild; a guildmate's drop arrives
      ns.SyncService:ShareSources()
      local m = ns.Sync.Decode(sent[#sent].msg)
      assert.are.equal("sources", m.type)
      local body = RS.Encode({
        [7978] = { { kind = "drop", npc = "Venture Co. Enforcer", zone = "Stonetalon Mountains", t = 1 } },
      })
      deliver(ns.Sync.EncodeSources("TestRealm|Horde", env.now, body), "GUILD", "Guild Mate")
      assert.are.equal(2, #AME_DB.recipeSources[7978])
      assert.are.equal("drop", AME_DB.recipeSources[7978][2].kind)
    end)

    it("shares watchlists with the guild, and takes guild members' lists", function()
      bootSync()
      local watch = ns.AME.watch
      watch:Toggle(1, 2589)
      -- Share with guild
      watch:SetShared(1, true)
      ns.SyncService:QueueShare()
      assert.is_true(watch:Lists()[1].shared)
      env:advance(3)
      local m = ns.Sync.Decode(sent[#sent].msg)
      assert.are.equal("watchlist", m.type)
      assert.are.equal("GUILD", sent[#sent].distribution)
      assert.are.same({ 2589 }, m.ids)
      -- a guild member shares theirs; whispered or blocked lists are ignored
      deliver(ns.Sync.EncodeWatchlist("TestRealm|Horde", "Herbs", env.now, { 2589, 4306 }), "GUILD", "Guild Mate")
      deliver(ns.Sync.EncodeWatchlist("TestRealm|Horde", "Spam", env.now, { 1 }), "WHISPER", "Guild Mate")
      assert.are.equal(1, #watch:GuildLists())
      -- copy it
      watch:CopyGuildList("Guild Mate/Herbs")
      assert.are.equal("Herbs (Guild Mate)", watch:Lists()[2].name)
      -- unsharing tells the guild to drop it
      watch:SetShared(1, false)
      ns.SyncService:QueueShare({ "Watchlist" })
      env:advance(3)
      local gone = ns.Sync.Decode(sent[#sent].msg)
      assert.are.equal("Watchlist", gone.name)
      assert.are.same({}, gone.ids)
    end)

    it("trust: approve a request, ask a player by name; never yourself or your other characters", function()
      bootSync()
      local svc = ns.SyncService
      deliver(ns.Sync.EncodeHello("TestRealm|Horde"), "WHISPER", "Ada Lovelace")
      assert.are.equal("Ada Lovelace", svc.trust:PendingList()[1].name)
      svc:Approve("Ada Lovelace")
      assert.is_true(svc.trust.db.trusted["ada lovelace"].mutual)
      assert.are.equal("Ada Lovelace", svc.trust:TrustedList()[1].name)
      -- add a player by name
      local asked = svc:AddTrusted("Bob Builder")
      assert.are.equal("Bob Builder", asked.name)
      assert.are.equal("hello", ns.Sync.Decode(sent[#sent].msg).type)
      -- never yourself: WoW Forever names senders "Name Suffix", and alts on this account share AME's data
      AME_DB.holdings["TestRealm:Altchar"] = { bags = {} }
      deliver(ns.Sync.EncodeHello("TestRealm|Horde"), "GUILD", "Tyken Evanion")
      deliver(ns.Sync.EncodeHello("TestRealm|Horde"), "GUILD", "Tyken-OtherRealm")
      assert.is_nil(svc.trust.db.peers["tyken evanion"])
      assert.is_nil(svc:Block("Tyken Evanion"))
      assert.is_nil(svc:Block("Altchar"))
      local added, why = svc:AddTrusted("Altchar")
      assert.is_nil(added)
      assert.truthy(why:find("one of your characters"))
    end)

    it("/amedev sync says why sharing does or doesn't work, and /amedev send carries it", function()
      bootSync()
      fullScan({ { 2589, 1000, 10 } })
      -- a guildmate whose AME names the market differently: turned down, and the log says why
      deliver(ns.Sync.EncodeQuery("OtherRealm|Horde"), "GUILD", "Guild Mate")
      deliver(ns.Sync.EncodeQuery("TestRealm|Horde"), "GUILD", "Other Mate")
      deliver("1|?|garbage", "GUILD", "Third Mate")
      local trace = ns.SyncService.trace
      local why = {}
      for _, e in ipairs(trace) do
        if e.dir == "in" then
          why[e.who] = e.why or "taken"
        end
      end
      assert.truthy(
        why["Guild Mate"]:find("another market: OtherRealm|Horde (mine: TestRealm)", 1, true),
        why["Guild Mate"]
      )
      assert.are.equal("taken", why["Other Mate"])
      assert.truthy(why["Third Mate"]:find("not readable", 1, true))
      -- what we sent is logged too
      local out = 0
      for _, e in ipairs(trace) do
        out = out + (e.dir == "out" and 1 or 0)
      end
      assert.truthy(out > 0)
      -- in chat
      local printed = {}
      local realPrint = _G.print
      _G.print = function(text)
        printed[#printed + 1] = text
      end
      env:slash("AMEDEV", "sync")
      _G.print = realPrint
      local all = table.concat(printed, "\n")
      assert.truthy(all:find("market TestRealm", 1, true), all)
      assert.truthy(all:find("another market", 1, true), all)
      -- in the report
      local report = ns.Dev.Report.Build()
      assert.are.equal("TestRealm", report.syncDiag.market)
      assert.are.equal("TestRealm|Horde", report.syncDiag.shard)
      assert.is_true(report.syncDiag.guildActive)
      assert.truthy(#report.syncDiag.trace > 0)
      local back = ns.Dev.Report.Deserialize(ns.Dev.Report.Serialize(report))
      assert.are.equal("TestRealm", back.syncDiag.market) -- it travels
    end)

    it(
      "/amedev sync says what recipes you have to share, whether they went out, and which characters don't count",
      function()
        bootSync()
        local function lines()
          return table.concat(ns.SyncService:DiagnosticLines(), "\n")
        end
        assert.truthy(lines():find("no professions recorded on this market", 1, true), lines())
        local me = ns.Trading.CharKey()
        AME_DB.crafting = {
          chars = {
            [me] = { professions = { [129] = { skill = 150, learned = { [7928] = true, [7929] = true } } } },
            ["OtherRealm:Alt"] = { professions = { [171] = { skill = 300, learned = { [10] = true } } } },
          },
        }
        local all = lines()
        assert.truthy(all:find("recipes: sharing yes · not sent since you logged in", 1, true), all)
        assert.truthy(all:find(": 1 professions, 2 recipes, ", 1, true), all)
        assert.truthy(all:find("recorded under another market, not shared: OtherRealm:Alt", 1, true), all)
        ns.Professions.changed = true
        ns.SyncService:ShareRecipes()
        all = lines()
        assert.truthy(all:find("last sent 0 s ago (1 characters, to the guild)", 1, true), all)
        -- and it travels in the report
        local back = ns.Dev.Report.Deserialize(ns.Dev.Report.Serialize(ns.Dev.Report.Build()))
        assert.are.equal(2, back.syncDiag.recipes.chars[1].ids)
      end
    )

    it("tells everyone its version, and says once when someone has a newer one", function()
      local saved = ns.VERSION
      finally(function()
        ns.VERSION = saved
      end)
      bootSync()
      ns.VERSION = "0.4.1-beta.12"
      fullScan({ { 2589, 1000, 10 } })
      local shard = ns.AME:CurrentShard()
      -- ours goes out with each announcement
      local before = #sent
      ns.SyncService:Announce()
      local ours
      for i = before + 1, #sent do
        local m = ns.Sync.Decode(sent[i].msg)
        if m and m.type == "version" and sent[i].distribution == "GUILD" then
          ours = m.version
        end
      end
      assert.are.equal("0.4.1-beta.12", ours)
      -- an older one: noted, nothing said
      deliver(ns.Sync.EncodeVersion(shard, "0.4.0"), "GUILD", "Old Mate")
      assert.are.equal("0.4.0", ns.SyncService:VersionOf("Old Mate"))
      assert.is_nil(ns.SyncService:NewerVersion())
      -- a newer one: chat, the notification center and the footer
      deliver(ns.Sync.EncodeVersion(shard, "0.4.1"), "GUILD", "Guild Mate")
      assert.is_true(env:chatContains("Guild Mate has a newer version %(0%.4%.1; you have 0%.4%.1%-beta%.12%)"))
      local list = ns.AME.notices:List()
      assert.are.equal("update", list[1].kind)
      assert.are.equal("0.4.1", list[1].text)
      assert.truthy(ns.UI:FooterRight():find("Update available: 0.4.1", 1, true))
      -- the same version again: said once
      local lines = #env.chat
      env.now = env.now + 60
      deliver(ns.Sync.EncodeVersion(shard, "0.4.1"), "GUILD", "Other Mate")
      assert.are.equal(lines, #env.chat)
      -- the player list shows it
      assert.truthy(ns.UI.SyncVersionText("Guild Mate"):find("0.4.1 (newer)", 1, true))
      assert.are.equal("0.4.0  ·  ", ns.UI.SyncVersionText("Old Mate"))
      -- versions compare as releases: a release after its betas; a development build compares with nothing
      assert.are.equal(1, ns.Sync.CompareVersions("0.4.1", "0.4.1-beta.12"))
      assert.are.equal(-1, ns.Sync.CompareVersions("0.4.1-beta.9", "0.4.1-beta.12"))
      assert.are.equal(1, ns.Sync.CompareVersions("v0.5.0-alpha.1", "0.4.9"))
      assert.are.equal(0, ns.Sync.CompareVersions("0.4.1", "v0.4.1"))
      assert.is_nil(ns.Sync.CompareVersions("dev", "0.4.1"))
    end)

    it("ignores other realms, its own messages and garbage", function()
      bootSync()
      deliver(ns.Sync.EncodeAnnounce("OtherRealm|Horde", { { t = env.now, src = "X" } }), "GUILD", "Guild Mate")
      deliver(ns.Sync.EncodeAnnounce("TestRealm|Horde", { { t = env.now, src = "X" } }), "GUILD", "Tyken")
      deliver("garbage", "GUILD", "Guild Mate")
      assert.are.equal(0, #sent)
    end)
  end)

  it("/ame status works before any scan", function()
    boot()
    env:slash("AZEROTHMERCANTILEEXCHANGE", "status")
    assert.is_true(env:chatContains("no full scan recorded yet"))
  end)
end)
