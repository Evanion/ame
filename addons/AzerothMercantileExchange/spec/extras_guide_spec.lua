-- The Guide screen (Core/UI/Screens/Guide.lua): the articles in the board's order, search, the open buttons and See
-- also, and a valid tree for an article, the auction house article, a glossary term and a search.
local wow = require("spec.helpers.wow")
local addon = require("spec.helpers.addon")

describe("Guide screen", function()
  local env, ns, Guide, App

  before_each(function()
    env = wow.install()
    ns = addon.load({
      "Core/Init.lua",
      "Core/Settings.lua",
      "Core/ItemCache.lua",
      "Core/UI/Tokens.lua",
      "Core/UI/Kit.lua",
      "Core/UI/Layout.lua",
      "Core/UI/Widgets.lua",
      "Core/UI/Help.lua",
      "Core/UI/DataTable.lua",
      "Core/UI/Parts/Primitives.lua",
      "Core/UI/Parts/Chrome.lua",
      "Core/UI/Parts/Composites.lua",
      "Core/UI/Parts/Settings.lua",
      "Core/UI/App.lua",
      "Core/UI/Screens/Guide.lua",
    })
    _G.AME_DB = { settings = {} }
    Guide, App = ns.GuideScreen, ns.App
    ns.AME = {
      ahOpen = false,
      CurrentHouse = function()
        return "Horde"
      end,
      MarketRealmName = function()
        return "Forever"
      end,
      HasData = function()
        return true
      end,
    }
    ns.ShardKey = ns.ShardKey or function(r, h)
      return r .. "|" .. h
    end
  end)

  after_each(function()
    env:restore()
  end)

  it("orders the articles as the board does, with the auction house article and the glossary last", function()
    local groups = Guide.Groups()
    assert.equals("start", groups[1].articles[1].key)
    assert.equals("Tabs", groups[2].title)
    local keys = {}
    for _, a in ipairs(groups[2].articles) do
      keys[#keys + 1] = a.key
    end
    assert.equals("tabHome", keys[1]) -- the board: Home, Market, ...
    assert.equals("tabMarket", keys[2])
    local ah
    for i, k in ipairs(keys) do
      if k == "ah" then
        ah = i
      end
    end
    assert.is_not_nil(ah)
    assert.equals("tabItem", keys[ah - 1])
    assert.equals("glossary", groups[#groups].articles[1].key)
    assert.is_true(#groups[#groups].terms > 20)
  end)

  it("the sidebar picks the shown article; a term lights the glossary; a search narrows it", function()
    local groups = Guide.Groups()
    local entries = Guide.Entries(groups, "tabItem")
    local picked
    for _, e in ipairs(entries) do
      if e.selected then
        picked = e.key
      end
    end
    assert.equals("tabItem", picked)
    assert.matches("Glossary · %d+ terms", entries[#entries - 1].label)
    picked = nil
    for _, e in ipairs(Guide.Entries(groups, "candles")) do
      if e.selected then
        picked = e.key
      end
    end
    assert.equals("glossary", picked)
    local found = Guide.Entries(groups, nil, "candles")
    local keys = {}
    for _, e in ipairs(found) do
      if e.key then
        keys[e.key] = true
      end
    end
    assert.is_true(keys.candles) -- the term itself, while searching
    assert.is_true(keys.tabItem)
    assert.is_nil(keys.commands)
    assert.equals("No articles match", Guide.Entries(groups, nil, "zzqqxx")[1].label)
  end)

  it("an article opens its screen and links the ones to read next", function()
    local groups = Guide.Groups()
    local byKey = Guide.Index(groups)
    local blocks = Guide.Blocks(byKey.tabItem, byKey)
    assert.equals("Open the Item tab", blocks[1].buttons[1].label)
    assert.equals("item", blocks[1].buttons[1].payload.screen)
    local last = blocks[#blocks]
    assert.equals("ah", last.links[1].key)
    assert.equals("See also", blocks[#blocks - 1].h)
    local ex = false
    for _, b in ipairs(blocks) do
      ex = ex or b.example == "candleAnatomy"
    end
    assert.is_true(ex)
  end)

  it("a list is drawn entry by entry, a leading term apart from its text, and is searched", function()
    local a = {
      key = "x",
      title = "X",
      body = { "Intro", { list = { { "Buy", "searches the auction house" }, "a plain entry" } }, "After" },
    }
    local blocks = Guide.Blocks(a, {})
    assert.equals("Intro", blocks[1].p)
    assert.equals("Buy", blocks[2].term)
    assert.equals("searches the auction house", blocks[2].li)
    assert.equals("a plain entry", blocks[3].li)
    assert.is_nil(blocks[3].term)
    assert.equals("After", blocks[4].p)
    assert.is_true(Guide.Matches(a, "plain entry"))
    assert.is_true(Guide.Matches(a, "buy searches"))
  end)

  it("every article is in the sidebar, and every button and link leads somewhere", function()
    local groups = Guide.Groups()
    local byKey = Guide.Index(groups)
    for _, g in ipairs(ns.Help.Articles()) do
      if g[1] ~= "Glossary" then
        for _, a in ipairs(g[2]) do
          assert.is_not_nil(byKey[a.key], a.key .. " is not in Guide.ORDER")
        end
      end
    end
    for _, spec in ipairs(Guide.ORDER) do
      for _, key in ipairs(spec.keys) do
        assert.is_not_nil(byKey[key], key .. " has no article")
      end
    end
    -- the screens of the window (this spec loads only the Guide's)
    local screens = {}
    for id in
      ("home market item crafting professions leveling commerce guild requests offers sharing portfolio settings notifications"):gmatch(
        "%S+"
      )
    do
      screens[id] = true
    end
    for key, open in pairs(Guide.OPEN) do
      assert.is_not_nil(byKey[key], key)
      for _, o in ipairs(open) do
        assert.is_true(screens[o[2]] or false, o[2] .. " is not a screen")
      end
    end
    for key, see in pairs(Guide.SEE) do
      assert.is_not_nil(byKey[key], key)
      for _, other in ipairs(see) do
        assert.is_not_nil(byKey[other], other)
      end
    end
  end)

  -- the Guide is for scanning: no wall of text. A paragraph or a list entry stays short, and an article breaks its
  -- text up with lists or drawn examples.
  it("no article is a wall of text", function()
    local LIMIT = 330
    for _, g in ipairs(Guide.Groups()) do
      for _, a in ipairs(g.terms or g.articles) do
        local broken, long = 0, 0
        for _, b in ipairs(a.body) do
          if type(b) == "string" then
            assert.is_true(#b <= LIMIT, a.key .. ": a paragraph of " .. #b .. " characters: " .. b:sub(1, 60))
            long = long + (#b > 200 and 1 or 0)
          elseif b.list then
            broken = broken + 1
            for _, item in ipairs(b.list) do
              local text = type(item) == "table" and item[2] or item
              assert.is_true(
                #text <= LIMIT,
                a.key .. ": a list entry of " .. #text .. " characters: " .. text:sub(1, 60)
              )
            end
          elseif b.example then
            broken = broken + 1
          end
        end
        -- more than one long paragraph needs something to break them up
        assert.is_true(long <= 1 or broken > 0, a.key .. " is prose only")
      end
    end
  end)

  it("explains crates and writs, the craft queue and craft requests", function()
    local byKey = Guide.Index(Guide.Groups())
    assert.is_true(Guide.Matches(byKey.crates, "Merchant's Favor"))
    assert.is_true(Guide.Matches(byKey.craftQueue, "Craft next"))
    assert.is_true(Guide.Matches(byKey.requests, "Accept as asked"))
    assert.is_true(Guide.Matches(byKey.vendor, "Sell to this vendor"))
    assert.is_true(Guide.Matches(byKey.session, "/ame session"))
  end)

  it("a long glossary term has its text, then lists; a tooltip reads them as one text", function()
    local Help = ns.Help
    local signal = Help.TERMS.signal
    local body = Help.TermBody(signal)
    assert.equals(signal[2], body[1])
    assert.is_not_nil(body[2].list)
    local text = Help.TermText(signal)
    assert.is_truthy(text:find(signal[2], 1, true))
    assert.is_truthy(text:find("BUY: today's price is unusually low", 1, true))
    assert.equals(Help.TERMS.min[2], Help.TermText(Help.TERMS.min)) -- a short term is its text
  end)

  it("commands in the text are links, the tester's command whole", function()
    local Help = ns.Help
    assert.equals(Help.CommandLink("/ame scan") .. " now", Help.LinkCommands("/ame scan now"))
    assert.equals(Help.CommandLink("/ame") .. " <item link>", Help.LinkCommands("/ame <item link>"))
    assert.equals(Help.CommandLink("/ame session"), Help.LinkCommands("/ame session"))
    assert.equals(Help.CommandLink("/amedev on") .. " starts", Help.LinkCommands("/amedev on starts"))
    assert.equals(Help.CommandLink("/amedev") .. " lists", Help.LinkCommands("/amedev lists"))
  end)

  describe("the screen", function()
    for _, case in ipairs({
      { "an article", { article = "tabItem" } },
      { "an article with lists", { article = "crafting" } },
      { "crates and writs", { article = "crates" } },
      { "craft requests", { article = "requests" } },
      { "commands", { article = "commands" } },
      { "the auction house", { article = "ah" } },
      { "a glossary term", { article = "candles" } },
      { "a search", { search = "scan" } },
      { "nothing picked", {} },
    }) do
      it("draws a valid tree for " .. case[1], function()
        App:Show()
        App:Go("guide", case[2])
        assert.same({}, ns.Layout.Validate(App:Tree()))
        assert.is_not_nil(App.renderer:Frame("guide.article"))
        assert.matches("^Created by ", ns.Layout.Find(App:Tree(), "guide.credit").props.text) -- under the list
      end)
    end

    it("an article link is a step in the history; the search keeps to what matches", function()
      App:Show()
      App:Go("guide", { article = "tabItem" })
      App.ctx:Dispatch("article", { key = "ah" })
      local id, params = App:Current()
      assert.equals("guide", id)
      assert.equals("ah", params.article)
      App.ctx:Dispatch("guideSearch", { text = "candles" })
      params = select(2, App:Current())
      assert.equals("candles", params.search)
      assert.is_true(Guide.Matches(Guide.Index(Guide.Groups())[params.article], "candles"))
      App.ctx:Dispatch("openScreen", { screen = "item" })
      assert.equals("item", (App:Current()))
    end)
  end)
end)
