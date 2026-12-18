-- Core/CraftingPage.lua and the Crafting screens: the rows (ready, missing, sections, the sidebar), the right column,
-- the queue page, To learn, Your professions, Leveling's rows, and every screen's tree in each of its states, the
-- frame beside the game's window too. Create runs the game's craft from the click.
local wow = require("spec.helpers.wow")
local addon = require("spec.helpers.addon")

describe("Crafting", function()
  local env, ns, CP

  local recipes, facts

  local function makeFacts()
    recipes = {
      [101] = { id = 101, product = 1001, made = 1, reagents = { { 2001, 2 }, { 2002, 1 } }, yellow = 100, grey = 140 },
      [102] = {
        id = 102,
        product = 1002,
        made = 1,
        reagents = { { 2003, 5 } },
        tools = { "Salt Shaker" },
        toolIDs = { ["Salt Shaker"] = 3001 },
      },
      [103] = { id = 103, product = 1003, made = 1, reagents = { { 2001, 1 } } },
      [104] = { id = 104, product = nil, made = 1, reagents = { { 2001, 3 } } }, -- an enchant
    }
    local craft = {
      Price = function()
        return 100
      end,
      SalesPerDay = function()
        return 2
      end,
      SellOrRefine = function(_, _item, qty)
        return {
          raw = qty * 50,
          options = {
            {
              sold = { n = qty, copper = qty * 80 },
              net = qty * 80,
              gain = qty * 30,
              others = {},
              left = { n = 0, copper = 0 },
            },
          },
        }
      end,
    }
    local plan = {
      steps = {
        { recipe = 103, count = 4, item = 2002, made = 4, crafter = "R:Zakzu", mine = false, part = true, saved = 400 },
        { recipe = 101, count = 2, item = 1001, made = 2, crafter = "R:Kke", mine = true, profit = 1000 },
      },
      materials = {
        { item = 2001, need = 4, sources = { { kind = "carried", qty = 4 } } },
        {
          item = 2002,
          need = 2,
          sources = { { kind = "alt", qty = 1, char = "Zakzu" }, { kind = "ah", qty = 1, cost = 100 } },
        },
        { item = 1003, need = 4, sources = { { kind = "made", qty = 4 } }, part = 103, choice = "make" },
      },
      todo = {
        { kind = "buy", item = 2002, qty = 1, cost = 100 },
        { kind = "alt", item = 2002, qty = 1, char = "Zakzu" },
        { kind = "craft", item = 1003, qty = 4, char = "R:Zakzu" },
        { kind = "craft", item = 1001, qty = 2, char = "R:Kke" },
      },
      toBuy = 100,
      profit = 1000,
    }
    plan.materials[3].sources[1].step = plan.steps[1]
    facts = {
      me = "R:Kke",
      chars = {
        ["R:Kke"] = {
          professions = {
            [171] = { name = "Alchemy", skill = 110, max = 150, learned = { [101] = true, [102] = true, [104] = true } },
          },
        },
        ["R:Zakzu"] = {
          professions = {
            [164] = {
              name = "Blacksmithing",
              skill = 200,
              max = 225,
              learned = { [103] = true },
              cooldowns = { [103] = 1 },
            },
            [171] = { name = "Alchemy", skill = 50, max = 75, learned = {} },
            [182] = { name = "Herbalism", skill = 300, max = 300, learned = {} },
          },
        },
      },
      entries = {
        {
          recipe = recipes[101],
          crafters = { "R:Kke" },
          profession = 171,
          eval = { profit = 500, cost = 100, revenue = 600, perDay = 900 },
        },
        {
          recipe = recipes[102],
          crafters = { "R:Kke" },
          profession = 171,
          eval = { profit = 9000, cost = 500, revenue = 9500 },
        },
        {
          recipe = recipes[103],
          crafters = { "R:Zakzu" },
          profession = 164,
          eval = { profit = -100, cost = 200, revenue = 100 },
        },
        { recipe = recipes[104], crafters = { "R:Kke" }, profession = 171, eval = { why = "enchant" } },
      },
      held = { [2001] = 10, [2002] = 0, [2003] = 5 },
      craft = craft,
      queue = { items = { { recipe = 101, count = 2 } }, choice = {} },
      plan = plan,
      live = {
        skillLine = 171,
        recipes = {
          [101] = { learned = true, available = 0, diff = "orange", cat = 11 },
          [102] = { learned = true, available = 1, cat = 12, fav = true },
          [104] = { learned = true, available = 3, diff = "green", cat = 12 },
        },
        categories = {
          [10] = { name = "Potions", order = 1 },
          [11] = { name = "Healing", order = 1, parent = 10 },
          [12] = { name = "Reagents", order = 2 },
        },
      },
      learnRows = {
        {
          item = 4001,
          price = 50000,
          spell = 105,
          rank = 100,
          recipe = { id = 105, product = 1005 },
          eval = { profit = 2000, perDay = 1000, sellRate = 3 },
          learners = { { char = "R:Kke", skill = 110, ready = true } },
          ready = true,
          payback = 0.5,
          via = "ah",
          teaches = { profession = 171 },
        },
        {
          item = 4002,
          price = 2000,
          spell = 106,
          rank = 200,
          recipe = { id = 106, product = 1006 },
          eval = { profit = 300 },
          learners = { { char = "R:Zakzu", skill = 200, ready = false } },
          ready = false,
          via = "vendor",
          where = "Qia, Winterspring",
          teaches = { profession = 164 },
        },
      },
      itemName = function(id)
        return "Item" .. id
      end,
      recipeName = function(id)
        return "Recipe" .. id
      end,
      recipe = function(id)
        return recipes[id]
      end,
      profName = function(skillLine)
        return ({ [171] = "Alchemy", [164] = "Blacksmithing" })[skillLine] or "?"
      end,
      heldOf = function(id)
        return ({ [3001] = 0 })[id] or 0
      end,
      toolWays = function()
        return { line = "Made by Engineering (250) · on the auction house", price = 450000 }
      end,
      usual = function()
        return 80000
      end,
      guildCrafters = function()
        return 0
      end,
    }
    return facts
  end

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
      "Core/CraftQueue.lua",
      "Core/Leveling.lua",
      "Core/CraftingPage.lua",
    })
    _G.AME_DB = { settings = {} }
    CP = ns.CraftingPage
    makeFacts()
  end)

  after_each(function()
    env:restore()
  end)

  describe("the rows", function()
    it("counts what you hold into crafts, and says what's short", function()
      local n, missing = CP.Ready(recipes[101], { [2001] = 10, [2002] = 0 })
      assert.equals(0, n)
      assert.same({ { item = 2002, short = 1, have = 0 } }, missing)
      assert.equals(5, (CP.Ready(recipes[103], { [2001] = 5 })))
    end)

    it("skill colours from the shipped data: orange, yellow, green, none at grey", function()
      assert.equals("orange", CP.Difficulty(90, 100, 140))
      assert.equals("yellow", CP.Difficulty(110, 100, 140))
      assert.equals("green", CP.Difficulty(125, 100, 140))
      assert.is_nil(CP.Difficulty(140, 100, 140))
    end)

    it("each recipe: ready count, the Ready words, a tool nobody holds, queued, the live window's skill-up", function()
      local rows = CP.Rows(facts)
      local by = {}
      for _, r in ipairs(rows) do
        by[r.id] = r
      end
      assert.equals(102, rows[1].id) -- by profit
      assert.equals(
        "missing 1 Item 2002",
        (by[101].ready.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H[^|]*|h", ""):gsub("|h", ""))
      ) -- amber count, the item in its colour
      assert.equals(2, by[101].queued)
      assert.equals("orange", by[101].diff)
      assert.equals("missing a tool: Salt Shaker", by[102].ready.text)
      assert.equals("ready ×10 · loses money", by[103].ready.text)
      assert.equals("dim", by[103].ready.color)
      assert.equals("Zakzu", by[103].crafter)
      assert.equals("Recipe104", by[104].name)
    end)

    it("filters: ready now, one thing short, a profession, search", function()
      local rows = CP.Rows(facts)
      local function ids(list)
        local out = {}
        for i, r in ipairs(list) do
          out[i] = r.id
        end
        return out
      end
      assert.same({ 103, 104 }, ids(CP.Filter(rows, "ready")))
      assert.same({ 102, 101 }, ids(CP.Filter(rows, "missing")))
      assert.same({ 102, 101, 104 }, ids(CP.Filter(rows, "all", { profession = 171 })))
      assert.same({ 103 }, ids(CP.Filter(rows, "all", { search = "item1003", itemName = facts.itemName })))
      assert.same({ 102 }, ids(CP.Filter(rows, "all", { profession = 171, fav = true })))
    end)

    it("sections in the game's order, folded ones closed", function()
      local rows = CP.Filter(CP.Rows(facts), "all", { profession = 171 })
      local out, n = CP.Sectioned(rows, facts.live.categories, { ["sec:171:12"] = true }, 171)
      assert.equals(2, n)
      assert.is_true(out[1].header)
      assert.equals("Healing", out[1].label)
      assert.equals(101, out[2].id)
      assert.equals("Reagents", out[3].label)
      assert.is_true(out[3].folded)
      assert.equals(2, out[3].count)
      assert.equals(3, #out)
      local flat = CP.Sectioned(rows, nil, {}, 171)
      assert.equals(rows, flat)
    end)

    it("keeps the sections a window showed", function()
      local state = {}
      assert.is_true(CP.RecordSections(state, facts.live))
      assert.equals(11, state.sections[171].recipes[101])
      assert.equals("Potions", state.sections[171].cats[10].name)
    end)

    it("the sidebar: All professions, each profession once under the character with the higher skill", function()
      local e = CP.Sidebar(facts, 171)
      assert.equals("all", e[1].key)
      assert.equals("Kke", e[2].label)
      assert.is_true(e[2].heading)
      assert.equals("prof:171", e[3].key)
      assert.is_true(e[3].selected)
      assert.equals("Zakzu", e[4].label)
      assert.equals("Blacksmithing", e[5].label)
      assert.equals("book", e[#e].key) -- the game's profession book, always (unlearning a profession)
      assert.equals("refine", e[#e - 1].key) -- Materials: Sell or refine
      assert.is_false(e[#e - 1].selected)
      assert.equals(8, #e) -- no Herbalism: it has no recipes here
    end)

    it("an alt with more skill: the logged-in character's profession, skill and skill-up colours still", function()
      facts.chars["R:Zakzu"].professions[171] = { name = "Alchemy", skill = 140, max = 150, learned = { [101] = true } }
      facts.entries[1].crafters = { "R:Zakzu", "R:Kke" }
      facts.live = nil
      local list = CP.Professions(facts.chars, facts.me)
      assert.equals("R:Kke", list[1].char)
      assert.equals(110, list[1].list[1].skill)
      local e = CP.Sidebar(facts, 171, true)
      assert.equals("110 / 150", e[3].count)
      local row
      for _, r in ipairs(CP.Rows(facts)) do
        row = r.id == 101 and r or row
      end
      assert.equals("yellow", row.diff) -- Kke's 110, not Zakzu's 140 (grey)
      assert.equals("Kke", row.crafter)
      -- another character logged in: the best of yours
      assert.equals("R:Zakzu", CP.Professions(facts.chars, "R:Other")[1].char)
    end)
  end)

  describe("the right column", function()
    it("the picked recipe: its card, reagents for the count, Selling it, the tool and where it comes from", function()
      local rows = CP.Rows(facts)
      local d = CP.Detail(facts, rows[1], 2)
      assert.equals(1002, d.item)
      assert.equals("Alchemy · Kke · makes 1 · missing a tool · favourite", d.subtitle)
      assert.same({ key = "need:2003", item = 2003, need = 10, have = 5, toBuy = 500 }, d.needs[1])
      assert.equals(9000, d.sell[3].copper)
      assert.equals(3001, d.tools[1].item)
      assert.equals("none of yours has one", d.tools[1].have)
      assert.equals(450000, d.tools[1].price)
    end)

    it("a recipe on cooldown for everyone who knows it: Ready says how long, Ready now leaves it out", function()
      facts.now = 1000
      facts.chars["R:Zakzu"].professions[164].cooldowns[103] = 1000 + 40 * 3600 -- 1 d 16 h
      local rows = CP.Rows(facts)
      local r
      for _, row in ipairs(rows) do
        if row.id == 103 then
          r = row
        end
      end
      assert.equals(40 * 3600, r.cooldown)
      assert.same({ text = "on cooldown · 1 d 16 h", color = "warn" }, r.ready)
      for _, row in ipairs(CP.Filter(rows, "ready")) do
        assert.is_not.equals(103, row.id)
      end
      local d = CP.Detail(facts, r, 1)
      assert.same({ label = "Cooldown", text = "ready in 1 d 16 h", tone = "warn" }, d.sell[#d.sell])
      assert.is_nil(d.subtitle:find("ready ×", 1, true))

      -- once it's over: Ready as any other, and the card says it's ready
      facts.now = 1000 + 41 * 3600
      r = nil
      for _, row in ipairs(CP.Rows(facts)) do
        if row.id == 103 then
          r = row
        end
      end
      assert.is_nil(r.cooldown)
      assert.equals("ready ×10 · loses money", r.ready.text)
      d = CP.Detail(facts, r, 1)
      assert.same({ label = "Cooldown", text = "ready", tone = "good" }, d.sell[#d.sell])
    end)

    it("cooldown waits in days and hours", function()
      assert.equals("1 d 16 h", CP.Wait(40 * 3600))
      assert.equals("2 d", CP.Wait(48 * 3600 + 60))
      assert.equals("5 h", CP.Wait(5 * 3600))
      assert.equals("20 min", CP.Wait(20 * 60))
    end)

    it("raw or refined: the reagent you hold most of, sold as it is or made into this", function()
      local d = CP.Detail(facts, CP.Rows(facts)[3], 1) -- recipe 103, from 2001 (10 held)
      assert.equals(2001, d.raw.item)
      assert.equals(500, d.raw.raw)
      assert.equals(300, d.raw.gain)
    end)

    it("a place is the game's word, with whether you are near one", function()
      local t = CP.ToolLine(facts, { name = "Forge", kind = "place", met = false })
      assert.same({ place = "Forge", name = "Forge", have = "not nearby", tone = "warn" }, t)
      assert.equals(
        "no Loom here · you hold one",
        CP.ReadyText({ n = 0, needs = { { name = "Loom", kind = "place", id = 5, held = 1, met = false } } }).text
      )
    end)

    it("UI.CraftTools' ways in one short line", function()
      local w = CP.WaysLine({
        ways = { { kind = "make", profession = "Engineering", skill = 250 }, { kind = "ah", price = 450000 } },
      })
      assert.equals("Made by Engineering (250) · on the auction house", w.line)
      assert.equals(450000, w.price)
    end)
  end)

  describe("the queue", function()
    it("steps, parts first, with who and what making saves; to do in words; materials' sources", function()
      local q = CP.Queue(facts)
      assert.equals(2, #q.steps)
      assert.equals("Zakzu · a part for step 2", q.steps[1].who.text)
      assert.equals("Buy", q.steps[1].act)
      assert.equals("✕", q.steps[2].act)
      assert.equals(2, q.crafts)
      assert.equals(2, q.chars)
      assert.equals("good", q.mats[1].need.color) -- your bags cover it
      assert.truthy(q.mats[2].source.text:find("1 · Zakzu's bags or bank, 1 · AH", 1, true))
      assert.equals("ah", q.mats[2].source.kind)
      assert.equals("made", q.mats[3].source.kind)
      assert.equals("4 · made in step 1", q.mats[3].source.text)
      assert.equals(4, #q.todo)
      assert.equals("1. ", q.todo[1][1].text)
      assert.same({ item = 1003 }, q.todo[3][3])
      assert.equals("On Zakzu: craft 4 ", q.todo[3][2])
    end)

    it("the strip: what's lined up, what it still costs, Buy missing at the AH", function()
      local s = CP.Strip(facts, true)
      assert.same({ item = 1001, count = 2, label = nil }, { item = s.items[1].item, count = s.items[1].count })
      assert.equals(100, s.toBuy)
      assert.equals("Buy missing", s.button)
      assert.equals("Missing to a list", CP.Strip(facts, false).button)
      assert.is_nil(s.ready)
    end)

    it("the strip with nothing missing: nothing to buy, no button", function()
      local plan = facts.plan
      facts.plan =
        { toBuy = 0, steps = plan.steps, materials = { { item = 1, sources = { { kind = "bags", qty = 3 } } } } }
      local s = CP.Strip(facts, true)
      facts.plan = plan
      assert.is_true(s.ready)
      assert.is_nil(s.button)
      assert.is_nil(s.toBuy)
    end)
  end)

  describe("to learn, your professions, leveling", function()
    it("To learn: where from, pays back, for whom; a profession narrows it", function()
      local rows = CP.Learn(facts)
      assert.equals(2, #rows)
      assert.equals("Kke", rows[1].who.text)
      assert.equals("link", rows[1].where.color)
      assert.equals("Buy", rows[1].buy)
      assert.equals("vendor", rows[2].where.color)
      assert.equals("List", rows[2].buy)
      assert.is_true(rows[2].faded)
      assert.equals(1, #CP.Learn(facts, { profession = 164 }))
      local d = CP.LearnDetail(facts, rows[1])
      assert.equals(4001, d.item)
      assert.equals("Teaches Recipe105 · Alchemy 100 · for Kke", d.subtitle)
      assert.equals("nobody", d.rows[#d.rows].text)
    end)

    it("To learn's own filters: one character, only what nobody has, usable only", function()
      -- one character: only what that one could learn
      local rows = CP.Learn(facts, { char = "R:Zakzu" })
      assert.equals(1, #rows)
      assert.equals("Zakzu", rows[1].who.text)
      assert.equals(0, #CP.Learn(facts, { char = "R:Nobody" }))
      -- usable only: the character you're on, skill high enough
      facts.me = "R:Kke"
      rows = CP.Learn(facts, { usable = true })
      assert.equals(1, #rows)
      assert.equals("Kke", rows[1].who.text)
      facts.me = "R:Zakzu" -- could learn it, but not yet
      assert.equals(0, #CP.Learn(facts, { usable = true }))
      -- only what nobody has: no guild crafter makes it
      local first = CP.Learn(facts)[1].r.spell
      facts.guildCrafters = function(spell)
        return spell == first and 2 or 0
      end
      rows = CP.Learn(facts, { gaps = true })
      assert.equals(1, #rows)
      assert.are_not.equal(first, rows[1].r.spell)
      -- the picker: every character with a crafting profession
      local chars = CP.LearnChars(facts)
      assert.same({ "all", "All characters" }, chars[1])
      assert.is_true(#chars >= 3)
    end)

    it("Sell or refine: what you hold, its best use, the sums; most gained first", function()
      local ore, bar, cloth = 5001, 5002, 5003
      local smelt = { id = 900, product = bar, reagents = { { ore, 2 } } }
      local craft = {
        SellOrRefine = function(_, id, n, list)
          if id == ore then
            local o = {
              recipe = list[1],
              crafts = 5,
              net = 900,
              gain = 400,
              days = 2.2,
              sold = { n = 5, copper = 900 },
              others = { { item = 5009, n = 5, copper = 50 } },
              left = { n = 1, copper = 50 },
            }
            return { item = id, qty = n, raw = 500, options = { o }, best = o }
          end
          return { item = id, qty = n, raw = 300, options = {} }
        end,
      }
      local f = {
        m = {
          held = { [ore] = 11, [cloth] = 20, [5999] = 3 },
          uses = { [ore] = { smelt }, [cloth] = {} },
          craft = craft,
        },
        recipeName = function(id)
          return "Recipe" .. id
        end,
        itemName = function(id)
          return id == bar and "Thorium Bar" or id == ore and "Thorium Ore" or "Runecloth"
        end,
      }
      local rows = CP.RefineRows(f)
      assert.equals(2, #rows) -- what no recipe uses isn't listed
      assert.equals("mat:" .. ore, rows[1].key)
      assert.equals(bar, rows[1].useItem)
      assert.equals(400, rows[1].gain)
      assert.equals("2 days", rows[1].takes)
      assert.equals("Sell it raw", rows[2].use.text)
      assert.is_nil(rows[2].gain)
      assert.equals(300, rows[2].net)
      assert.equals(1, #CP.RefineRows(f, { search = "bar" })) -- by the product's name too
      local d = CP.RefineDetail(f, rows[1])
      assert.equals("Recipe900", d.title)
      assert.same({ recipe = 900, count = 5 }, d.queue)
      assert.equals(-50, d.rows[2].copper) -- the other reagent, at what getting it costs
      assert.equals("left over, sold raw", d.rows[3].label)
      assert.equals(900, d.rows[4].copper)
      local raw = CP.RefineDetail(f, rows[2])
      assert.equals("Sell it raw", raw.title)
      assert.is_nil(raw.queue)
      assert.matches("^2 materials · 1 worth more refined", CP.RefineStatus(rows))
      -- the sidebar's entry
      local side = CP.Sidebar({ chars = {}, m = f.m, refineRows = rows }, nil, true)
      assert.equals("refine", side[#side - 1].key)
      assert.is_true(side[#side - 1].selected)
      assert.is_false(side[1].selected)
    end)

    it("Your professions: one row per character and profession, cooldowns, what isn't recorded faded", function()
      local rows = CP.ProfessionRows(facts.chars, CP.Rows(facts), 1000, { { key = "R:Bella", none = true } })
      assert.equals("Kke", rows[1].char)
      assert.equals(3, rows[1].known)
      local bs
      for _, r in ipairs(rows) do
        if r.profession == "Blacksmithing" then
          bs = r
        end
      end
      assert.equals("ready", bs.cooldown.text)
      assert.is_true(rows[#rows].unrecorded)
    end)

    it("Leveling: steps with a learn line before a bought recipe, and a train line", function()
      local entry = {
        recipe = { id = 101, product = 1001, reagents = { { 2001, 2 } } },
        known = false,
        recipeItem = 4001,
        learnAt = 100,
        yellow = 100,
        grey = 140,
      }
      local plan = {
        steps = {
          {
            from = 100,
            to = 120,
            entry = entry,
            crafts = 22,
            net = -500,
            learn = 8400,
            results = { sell = 12, vendor = 10 },
          },
          { train = "Expert", from = 150 },
        },
      }
      local rows = CP.LevelingRows(plan)
      assert.equals("lv:learn:1", rows[1].key)
      assert.equals(4001, rows[1].item)
      assert.equals("100–120", rows[2].skill)
      assert.truthy(rows[2].results:find("sell 12", 1, true)) -- each result in its own colour
      assert.truthy(rows[2].results:find("vendor 10", 1, true))
      assert.equals("lv:train:2", rows[3].key)
      local d = CP.LevelingDetail(plan.steps[1])
      assert.equals(120, d.bar.green)
      assert.is_nil(d.bar.at)
      local mine = CP.LevelingDetail(plan.steps[1], 95) -- your skill: marked, and inside the bar
      assert.equals(95, mine.bar.at)
      assert.is_true(mine.bar.lo <= 95)
      assert.equals(44, d.mats[1].count)
    end)

    it("status lines", function()
      assert.equals(
        "2 crafts queued in 2 steps on 2 characters · the queue is kept per account",
        CP.Status(facts, "queued")
      )
      assert.equals(
        "Alchemy · Kke · 110 · 3 recipes in 2 sections · 1 ready now · 1 queued",
        CP.Status(facts, "all", 171, { total = 3, sections = 2, ready = 1, queued = 1 })
      )
    end)
  end)

  describe("the screens", function()
    local App, Screen

    before_each(function()
      addon.load({
        "Core/UI/Help.lua",
        "Core/UI/DataTable.lua",
        "Core/UI/Parts/Primitives.lua",
        "Core/UI/Parts/Chrome.lua",
        "Core/UI/Parts/Table.lua",
        "Core/UI/Parts/Composites.lua",
        "Core/UI/App.lua",
        "Core/UI/Parts/Crafting.lua",
        "Core/Portfolio.lua",
        "Core/PortfolioPage.lua",
        "Core/UI/Parts/Portfolio.lua",
        "Core/UI/Screens/Crafting.lua",
        "Core/UI/Screens/CraftingLeveling.lua",
        "Core/CommerceData.lua",
        "Core/Commerce.lua",
        "Core/UI/Screens/CraftingCommerce.lua",
        "Core/UI/Screens/CraftingProfessions.lua",
        "Core/UI/Screens/CraftingSidecar.lua",
      }, ns)
      App, Screen = ns.App, ns.CraftingScreen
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
      CP.Gather = function()
        return facts
      end
      Screen.Dirty()
    end)

    local function valid(id, params)
      App:Show()
      App:Go(id, params)
      local problems = ns.Layout.Validate(App:Tree())
      assert.same({}, problems)
      return App:Tree()
    end

    local cases = {
      { "All professions", { filter = "all" } },
      { "one profession, in its sections", { filter = "all", profession = 171 } },
      { "Ready now", { filter = "ready" } },
      { "Missing something", { filter = "missing" } },
      { "Queued", { filter = "queued" } },
      { "To learn", { filter = "learn" } },
      { "Sell or refine", { page = "refine" } },
      { "To learn in one profession", { filter = "learn", profession = 164 } },
    }
    for _, case in ipairs(cases) do
      it("draws a valid tree: " .. case[1], function()
        valid("crafting", case[2])
        assert.is_not_nil(App.renderer:Frame("craft.side"))
        assert.is_not_nil(App.renderer:Frame("craft.filters"))
      end)
    end

    it(
      "Sell or refine is picked in the sidebar; a filter or a profession leaves it; To learn keeps its filters",
      function()
        App:Show()
        App:Go("crafting", {})
        App.ctx:Dispatch("side", { key = "refine" })
        assert.equals("refine", select(2, App:Current()).page)
        local tree = App:Tree()
        assert.is_not_nil(ns.Layout.Find(tree, "craft.refine"))
        assert.is_nil(ns.Layout.Find(tree, "craft.filter").props.selected)
        assert.equals("disabled", ns.Layout.Find(tree, "craft.r.queue").props.variant) -- nothing held here
        App.ctx:Dispatch("filter", { key = "learn" })
        assert.is_falsy(select(2, App:Current()).page)
        App.ctx:Dispatch("side", { key = "refine" })
        App.ctx:Dispatch("side", { key = "prof:171" })
        assert.is_falsy(select(2, App:Current()).page)
        -- To learn's filters are kept in the saved state
        App:Go("crafting", { filter = "learn" })
        App.ctx:Dispatch("learnCheck", { payload = "learnGaps", checked = true })
        App.ctx:Dispatch("learnChar", { key = "R:Kke" })
        local state = CP.State()
        assert.is_true(state.learnGaps)
        assert.equals("R:Kke", state.learnChar)
        tree = App:Tree()
        assert.equals("Kke", ns.Layout.Find(tree, "craft.learn.char").props.label)
        assert.is_true(ns.Layout.Find(tree, "craft.learn.gaps").props.checked)
        App.ctx:Dispatch("learnChar", { key = "all" })
        App.ctx:Dispatch("learnCheck", { payload = "learnGaps" })
        assert.is_nil(state.learnChar)
        assert.is_nil(state.learnGaps)
      end
    )

    it("the frame beside the game's window is as tall as its content needs", function()
      local Side = ns.CraftingSidecar
      local kids = { { h = 22 }, { h = 24 }, { h = 300 }, { h = 28 } }
      -- 10 padding top and bottom, four children, three gaps of 6
      assert.equals(20 + 374 + 18, Side.Needed(kids, { gap = 6, pad = 10 }))
      assert.equals(0, Side.Needed({}, {}))
    end)

    it("draws a valid tree at the auction house, narrow, and before any prices", function()
      ns.AME.ahOpen = true
      App.compact = true
      valid("crafting", { filter = "ready" })
      CP.Gather = function()
        return { loading = true, chars = {}, entries = {}, held = {}, queue = { items = {} }, itemName = facts.itemName }
      end
      Screen.Dirty()
      valid("crafting", { filter = "all" })
      valid("crafting", { filter = "learn" })
      valid("crafting", { filter = "queued" })
    end)

    it("a profession picked: the sections, Collapse all and the game's Filter menu", function()
      local tree = valid("crafting", { filter = "all", profession = 171 })
      assert.is_not_nil(ns.Layout.Find(tree, "craft.collapse"))
      assert.is_not_nil(ns.Layout.Find(tree, "craft.filtermenu"))
      local rows = App.ctx.sources["craft.rows"]
      assert.is_true(rows[1].header)
      assert.equals("r:101", rows[2].key)
      -- a click on a header folds it, and the fold is remembered
      App.ctx:Dispatch("row", { key = rows[1].key, header = true })
      assert.is_true(CP.State().folds[rows[1].key])
      assert.equals(2, #App.ctx.sources["craft.rows"] - 2) -- Healing folded: its recipe left out
    end)

    it("the Skill column sorts by the skill-up colour, orange first, not by the arrows' text", function()
      local tree = valid("crafting", { filter = "all", profession = 171 })
      local skill
      for _, c in ipairs(ns.Layout.Find(tree, "craft.table").props.columns) do
        skill = c.key == "skill" and c or skill
      end
      assert.equals("skillRank", skill.sortKey)
      local diffs = {}
      for _, r in ipairs(CP.Rows(Screen.Facts())) do
        diffs["r:" .. tostring(r.recipe)] = r.diff
        diffs[r.key] = r.diff
      end
      local rank = { orange = 4, yellow = 3, green = 2, grey = 1 }
      local seen = 0
      for _, r in ipairs(App.ctx.sources["craft.rows"]) do
        if not r.header then
          assert.equals(rank[diffs[r.key]], r.skillRank)
          seen = seen + (r.skillRank and 1 or 0)
        end
      end
      assert.is_true(seen > 0)
    end)

    it("Create crafts from the click, through the game's own call", function()
      local crafted
      _G.C_TradeSkillUI = {
        GetRecipeInfo = function()
          return { learned = true, numAvailable = 3 }
        end,
        CraftRecipe = function(id, n)
          crafted = { id, n }
        end,
      }
      valid("crafting", { filter = "all", profession = 171, selected = "r:101", count = 2 })
      local bar = App.renderer:Frame("craft.d.make")
      local create = bar.buttons[1]
      create:GetScript("OnClick")(create)
      assert.same({ 101, 2 }, crafted)
      local all = bar.buttons[2]
      all:GetScript("OnClick")(all)
      assert.same({ 101, 3 }, crafted)
      -- where the game gives no count of its own, Create all makes what the recipe's row says is ready
      _G.C_TradeSkillUI.GetRecipeInfo = function()
        return { learned = true, numAvailable = 0 }
      end
      crafted = nil
      bar.props.all = 7
      all:GetScript("OnClick")(all)
      assert.same({ 101, 7 }, crafted)
      crafted = nil
      bar.props.all = 0
      all:GetScript("OnClick")(all)
      assert.is_nil(crafted) -- nothing ready: nothing asked of the game
      _G.C_TradeSkillUI = nil
    end)

    it("with the game's profession window taken over, the toolbar has the way back to it", function()
      local side = ns.CraftingSidecar
      local used
      ns.CraftingSidecar = setmetatable({
        TookOver = function()
          return true
        end,
        UseGameWindow = function()
          used = true
        end,
      }, { __index = side })
      local tree = valid("crafting", { filter = "all", profession = 171 })
      local b = ns.Layout.Find(tree, "craft.gamewindow")
      ns.CraftingSidecar = side
      assert.is_not_nil(b)
      assert.equals("Use the game's window", b.props.label)
      ns.CraftingSidecar = setmetatable({
        UseGameWindow = function()
          used = true
        end,
      }, { __index = side })
      App.ctx:Dispatch(b.props.action)
      ns.CraftingSidecar = side
      assert.is_true(used)
    end)

    it(
      "All professions: Create and Create all on a recipe you know open its profession when the window is closed",
      function()
        local opened, crafted
        _G.C_TradeSkillUI = {
          GetRecipeInfo = function()
            return nil -- its window is closed
          end,
          OpenTradeSkill = function(line)
            opened = line
          end,
          CraftRecipe = function(id, n)
            crafted = { id, n }
          end,
        }
        AME_DB.crafting = AME_DB.crafting or {}
        local catalog = AME_DB.crafting.catalog
        AME_DB.crafting.catalog = { [171] = { name = "Alchemy", recipes = { [101] = true } } }
        local pb = ns.ProfessionBar
        ns.ProfessionBar = {
          KnowsHere = function(line, id)
            return line == 171 and id == 101
          end,
        }
        local trading = ns.Trading
        ns.Trading = {
          CharKey = function()
            return facts.me
          end,
        }
        valid("crafting", { filter = "all", selected = "r:101", count = 2 })
        local bar = App.renderer:Frame("craft.d.make")
        local create = bar.buttons[1]
        assert.equals("Create", create.def.label)
        assert.equals("primary", create.def.variant)
        create:GetScript("OnClick")(create)
        assert.equals(171, opened)
        assert.is_nil(crafted)
        -- Create all does the same: the game can't count what you can make until the window is open
        opened = nil
        local all = bar.buttons[2]
        assert.equals("Create all", all.def.label)
        all.variant = nil
        all:GetScript("OnClick")(all)
        assert.equals(171, opened)
        assert.is_nil(crafted)
        -- the game says a recipe is learned with no window open (as WoW Forever does): still opened, not crafted
        local open = 0
        _G.C_TradeSkillUI.GetRecipeInfo = function()
          return { learned = true, craftable = true }
        end
        _G.C_TradeSkillUI.GetBaseProfessionInfo = function()
          return { professionID = open }
        end
        opened = nil
        create:GetScript("OnClick")(create)
        assert.equals(171, opened)
        assert.is_nil(crafted)
        open = 129 -- another profession's window: the same
        opened = nil
        create:GetScript("OnClick")(create)
        assert.equals(171, opened)
        assert.is_nil(crafted)
        open = 171 -- its own: crafted
        create:GetScript("OnClick")(create)
        assert.same({ 101, 2 }, crafted)
        _G.C_TradeSkillUI, ns.ProfessionBar, ns.Trading = nil, pb, trading
        AME_DB.crafting.catalog = catalog
      end
    )

    it("on cooldown on the character you are on: no Create, the line says when; Queue still works", function()
      _G.C_TradeSkillUI = {
        GetRecipeInfo = function()
          return { learned = true, numAvailable = 3 }
        end,
      }
      local trading = ns.Trading
      ns.Trading = {
        CharKey = function()
          return facts.me
        end,
      }
      facts.now = 1000
      facts.chars["R:Kke"].professions[171].cooldowns = { [101] = 1000 + 5 * 3600 }
      valid("crafting", { filter = "all", profession = 171, selected = "r:101", count = 1 })
      local bar = App.renderer:Frame("craft.d.make")
      assert.equals("disabled", bar.buttons[1].def.variant)
      assert.equals("disabled", bar.buttons[2].def.variant)
      assert.equals("Queue", bar.buttons[3].def.label)
      assert.equals(
        "Kke can make it again in 5 h; Queue lines it up for later.",
        ns.Layout.Find(App:Tree(), "craft.d.hint").props.text
      )
      _G.C_TradeSkillUI, ns.Trading = nil, trading
    end)

    it("Queue adds to the queue; the filters and search are remembered", function()
      valid("crafting", { filter = "ready" })
      App.ctx:Dispatch("make", { key = "queue", recipe = 103, count = 3 })
      assert.equals(3, AME_DB.craftQueue.items[1].count)
      App.ctx:Dispatch("filter", { key = "missing" })
      App.ctx:Dispatch("search", { text = "item" })
      assert.equals("missing", CP.State().filter)
      assert.equals("item", CP.State().search)
      local _, params = App:Current()
      assert.equals("missing", params.filter)
    end)

    it("Leveling draws, with and without a plan", function()
      valid("leveling", {})
      assert.equals("R:Kke", ns.CraftingLevelingScreen.choice.key)
      facts.me = "R:Zakzu" -- the logged-in character's profession, at its skill
      valid("leveling", {})
      assert.equals("R:Zakzu", ns.CraftingLevelingScreen.choice.key)
      facts.me = "R:Kke"
      facts.m = {}
      local entry =
        { recipe = { id = 101, product = 1001, reagents = { { 2001, 2 } } }, known = true, yellow = 100, grey = 140 }
      local plan = {
        steps = { { from = 110, to = 130, entry = entry, crafts = 20, net = -100, results = { sell = 20 } } },
        cost = 100,
        back = 0,
        net = -100,
        crafts = 20,
      }
      CP.LevelingPlans = function()
        return { cheapest = plan, recovery = plan, fewest = plan, materials = plan }
      end
      ns.CraftingLevelingScreen.cache = nil
      local tree = valid("leveling", { who = "R:Kke", profession = 171 })
      assert.is_not_nil(ns.Layout.Find(tree, "lv.d.bar"))
      App.ctx:Dispatch("queueSteps", {})
      assert.equals(20, AME_DB.craftQueue.items[1].count)
    end)

    it("Leveling at the auction house buys what the path needs, less what you hold, vendor items left off", function()
      addon.load({ "Core/Shopping.lua", "Core/Market.lua", "Core/UI/Parts/Market.lua" }, ns)
      local Lv = ns.CraftingLevelingScreen
      local entry = { recipe = { id = 101, product = 1001, reagents = { { 2001, 2 }, { 3001, 1 } } }, known = true }
      local plan = { steps = { { from = 110, to = 130, entry = entry, crafts = 20, results = { sell = 20 } } } }
      local rows, fromVendor = Lv.BuyRows(plan, { [2001] = { qty = 15 } }, function(id)
        return id == 3001 and 10 or nil
      end)
      assert.equals(1, #rows)
      assert.same({ 2001, 40, 25 }, { rows[1].itemID, rows[1].need, rows[1].missing })
      assert.equals(1, fromVendor)
      facts.m = {}
      CP.LevelingPlans = function()
        return { cheapest = plan, recovery = plan, fewest = plan, materials = plan }
      end
      Lv.cache = nil
      ns.AME.ahOpen = true
      local tree = valid("leveling", { who = "R:Kke", profession = 171 })
      assert.is_not_nil(ns.Layout.Find(tree, "lv.buybar"))
      assert.is_not_nil(ns.Layout.Find(tree, "lv.search"))
    end)

    it("Crates and writs: the crates you hold or could buy, the picked one's bundles, then the writs", function()
      local Cm, Commerce = ns.CraftingCommerceScreen, ns.Commerce
      local HERBS, ORE, WRIT = 248696, 248697, 264122
      local potion = ns.CommerceData.WRITS[WRIT][2]
      local prices = { [13467] = 100, [13463] = 150, [ORE] = 50, [10620] = 10, [potion] = 14000, [WRIT] = 9000 }
      local have = { [HERBS] = 1 }
      Commerce.Env = function()
        return {
          craft = {
            Price = function(_, id)
              return prices[id]
            end,
            InputCost = function(_, id)
              if prices[id] then
                return prices[id], "buy"
              end
            end,
          },
          held = function(id)
            return have[id]
          end,
          bonus = 0.15,
        }
      end
      Commerce.available = true
      facts.m = facts.m or {}
      local tree = valid("commerce", {})
      assert.is_not_nil(ns.Layout.Find(tree, "craft.commerce")) -- the toolbar's way here
      assert.same({ ORE, HERBS }, { Cm.list[1].id, Cm.list[2].id }) -- 12.5 a favor, then 100
      assert.equals(ORE, Cm.picked.id)
      local rows = Cm.Rows(Cm.list, "crate")
      assert.same({ "Buy", 50, 13, 10620 }, { rows[1].go, rows[1].own, rows[1].per, rows[1].bundle })
      assert.same({ "List", 1, 2000, 100 }, { rows[2].go, rows[2].have, rows[2].fill, rows[2].per })
      assert.same({ [10620] = 20, [ORE] = 1 }, Cm.Needs(Cm.list[1], "crate"))
      App.ctx:Dispatch("row", { key = "crate:" .. HERBS })
      tree = App:Tree()
      assert.same({}, ns.Layout.Validate(tree))
      assert.equals(HERBS, Cm.picked.id)
      assert.is_not_nil(ns.Layout.Find(tree, "cm.d.bundles"))
      assert.is_not_nil(ns.Layout.Find(tree, "cm.d.bonus")) -- Performance Bonus: the average favor
      -- the writs: one for sale, its item bought
      App.ctx:Dispatch("kind", { key = "writ" })
      tree = App:Tree()
      assert.same({}, ns.Layout.Validate(tree))
      assert.equals(WRIT, Cm.picked.id)
      assert.is_not_nil(ns.Layout.Find(tree, "cm.d.ways"))
      rows = Cm.Rows(Cm.list, "writ")
      assert.same({ "Buy", 200, "AH", 14000, 9000, 115 }, {
        rows[1].go,
        rows[1].pays,
        rows[1].from,
        rows[1].fill,
        rows[1].own,
        rows[1].per,
      })
      assert.same({ [potion] = 1, [WRIT] = 1 }, Cm.Needs(Cm.list[1], "writ"))
      -- at the auction house its Buy looks the writ up in this window's own search (the game's is behind AME)
      local ame, screen, sought = ns.AME, ns.MarketScreen, nil
      ns.AME = setmetatable({ ahOpen = true }, { __index = ame })
      ns.MarketScreen = {
        SearchFor = function(_, item)
          sought = item
          return true
        end,
      }
      App.ctx:Dispatch("rowGo", { key = "writ:" .. WRIT })
      ns.AME, ns.MarketScreen = ame, screen
      assert.equals(WRIT, sought)
      -- one of yours makes the item and you hold the writ: Queue; both in your bags: nothing left to do
      assert.equals("queue", Cm.Step({ per = 1, have = 1, source = "craft" }, "writ"))
      assert.is_nil(Cm.Step({ per = 1, have = 1, source = "held" }, "writ"))
      assert.is_nil(Cm.Step({ have = 1 }, "crate")) -- no bundle for sale
      -- the toolbar's filters lead back to the recipe list
      App.ctx:Dispatch("filter", { key = "ready" })
      assert.equals("crafting", (App:Current()))
      -- nothing held, nothing for sale: the page says so
      prices, have = {}, {}
      tree = valid("commerce", {})
      assert.equals(0, #Cm.list)
      assert.is_not_nil(ns.Layout.Find(tree, "cm.d.none"))
    end)

    it("Your professions draws", function()
      local tree = valid("professions", {})
      assert.is_not_nil(ns.Layout.Find(tree, "prof.d.cooldown"))
      assert.equals("crafting", App.screens.professions.tab)
      assert.is_nil(ns.Layout.Find(tree, "prof.record")) -- everything read
    end)

    it("Your professions: Record while the character you're on has professions not read, each click one", function()
      local clicks = 0
      ns.Professions = {
        Unread = function()
          return { 185, 129 }
        end,
        RecordNext = function()
          clicks = clicks + 1
          return true
        end,
      }
      local tree = valid("professions", {})
      local b = ns.Layout.Find(tree, "prof.record")
      assert.equals("Record 2 professions", b.props.label)
      App.ctx:Dispatch("record", {})
      assert.equals(1, clicks)
    end)

    it("the frame beside the game's window: a valid tree, with a recipe picked and the queue", function()
      ns.Recipes = {
        Get = function(id)
          return recipes[id]
        end,
      }
      ns.ProfessionBar = {
        selected = 101,
        Summary = function()
          return { cost = 100, sells = 600, profit = 500, sellRate = 0.8, signal = "none", toBuy = 0 }
        end,
        RateText = function()
          return "0.8"
        end,
        NextStep = function()
          return facts.plan.steps[1]
        end,
      }
      local Side = ns.CraftingSidecar
      Side.Create()
      assert.same({}, ns.Layout.Validate(Side.Tree()))
      Side.frame:Show()
      Side:Render()
      assert.is_not_nil(Side.renderer:Frame("side.next"))
      facts.plan, facts.queue = nil, { items = {} }
      ns.ProfessionBar.selected = nil
      assert.same({}, ns.Layout.Validate(Side.Tree()))
    end)

    it("opening a profession: takeover opens Crafting on it; the setting picks the frame instead", function()
      local Side = ns.CraftingSidecar
      _G.C_TradeSkillUI = {
        GetBaseProfessionInfo = function()
          return { professionID = 171 }
        end,
      }
      _G.ProfessionsFrame = CreateFrame("Frame")
      Side.Opened()
      local id, params = App:Current()
      assert.equals("crafting", id)
      assert.equals(171, params.profession)
      assert.is_true(Side.TookOver())
      assert.equals(0, _G.ProfessionsFrame.alpha or 0)
      Side.UseGameWindow()
      assert.equals("game", AME_DB.settings.professionMode)
      assert.is_false(Side.TookOver())
      _G.C_TradeSkillUI, _G.ProfessionsFrame = nil, nil
    end)

    it("a profession opened from the queue (Craft next) keeps you on the queue", function()
      local Side = ns.CraftingSidecar
      _G.C_TradeSkillUI = {
        GetBaseProfessionInfo = function()
          return { professionID = 129 }
        end,
      }
      _G.ProfessionsFrame = CreateFrame("Frame")
      valid("crafting", { filter = "queued" })
      Side.Opened()
      local id, params = App:Current()
      assert.equals("crafting", id)
      assert.equals("queued", params.filter)
      assert.is_true(Side.TookOver())
      Side.UseGameWindow()
      _G.C_TradeSkillUI, _G.ProfessionsFrame = nil, nil
    end)

    it("someone else's recipes (a profession link) stay in the game's window", function()
      local Side = ns.CraftingSidecar
      local linked = true
      _G.C_TradeSkillUI = {
        GetBaseProfessionInfo = function()
          return { professionID = 171 }
        end,
        IsTradeSkillLinked = function()
          return linked
        end,
      }
      _G.ProfessionsFrame = CreateFrame("Frame")
      App:Go("home")
      Side.Opened()
      assert.is_false(Side.TookOver())
      assert.equals("home", (App:Current()))
      assert.is_nil(Side.hidden) -- the game's window is in sight
      -- your own: AME takes it; a link clicked then gives the game's window back
      linked = false
      Side.Opened()
      assert.is_true(Side.TookOver())
      assert.is_truthy(Side.hidden)
      linked = true
      Side.Opened()
      assert.is_false(Side.TookOver())
      assert.is_nil(Side.hidden)
      _G.C_TradeSkillUI, _G.ProfessionsFrame = nil, nil
    end)

    it("someone else's recipes come in front of AME's window while it is open, and go back after", function()
      local Side = ns.CraftingSidecar
      _G.C_TradeSkillUI = {
        GetBaseProfessionInfo = function()
          return { professionID = 171 }
        end,
        IsTradeSkillLinked = function()
          return true
        end,
      }
      local pf = CreateFrame("Frame")
      local strata, raised = "MEDIUM", 0
      pf.GetFrameStrata = function()
        return strata
      end
      pf.SetFrameStrata = function(_, s)
        strata = s
      end
      pf.Raise = function()
        raised = raised + 1
      end
      _G.ProfessionsFrame = pf
      App:Go("home")
      local win = App:Create()
      win.GetFrameStrata = function()
        return "HIGH"
      end
      win:Show()
      Side.Opened()
      assert.equals("HIGH", strata)
      assert.equals(1, raised)
      Side.Closed()
      assert.equals("MEDIUM", strata)
      -- AME's window closed: the game's window is left where the game draws it
      win:Hide()
      Side.Opened()
      assert.equals("MEDIUM", strata)
      win.GetFrameStrata = nil
      _G.C_TradeSkillUI, _G.ProfessionsFrame = nil, nil
    end)

    it("a profession opened in combat leaves the game's window alone, and takes over once combat ends", function()
      local Side = ns.CraftingSidecar
      _G.C_TradeSkillUI = {
        GetBaseProfessionInfo = function()
          return { professionID = 171 }
        end,
      }
      local fighting = true
      _G.InCombatLockdown = function()
        return fighting
      end
      local pf = CreateFrame("Frame")
      local moved = 0
      pf.ClearAllPoints = function()
        moved = moved + 1
      end
      pf.IsShown = function()
        return true
      end
      _G.ProfessionsFrame = pf
      App:Go("home")
      Side.Opened()
      assert.equals(0, moved) -- protected in combat: not touched
      assert.is_false(Side.TookOver())
      fighting = false
      Side.CombatOver()
      assert.is_true(Side.TookOver())
      assert.equals(1, moved)
      assert.equals("crafting", (App:Current()))
      Side.UseGameWindow()
      _G.C_TradeSkillUI, _G.ProfessionsFrame, _G.InCombatLockdown = nil, nil, nil
    end)
  end)
end)
