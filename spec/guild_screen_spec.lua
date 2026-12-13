-- The Guild tab (Core/GuildPage.lua and Core/UI/Screens/Guild*.lua): the nav, Crafters, Requests, Your crafts, Guild
-- lists and Sharing prices, each tree validated in its states; and the request frames (Core/UI/Requests.lua).
local wow = require("spec.helpers.wow")
local addon = require("spec.helpers.addon")

describe("Guild", function()
  local env, ns, GuildPage, R

  before_each(function()
    env = wow.install()
    ns = addon.load({
      "Core/Init.lua",
      "Core/Codec.lua",
      "Core/Settings.lua",
      "Core/ItemCache.lua",
      "Core/Sync.lua",
      "Core/Watch.lua",
      "Core/Shopping.lua",
      "Core/Crafters.lua",
      "Core/CraftRequests.lua",
      "Core/UI/Tokens.lua",
      "Core/UI/Kit.lua",
      "Core/UI/Layout.lua",
      "Core/UI/Widgets.lua",
      "Core/GuildPage.lua",
    })
    _G.AME_DB = { settings = {}, crafters = {}, crafting = { chars = {} } }
    GuildPage, R = ns.GuildPage, ns.CraftRequests
  end)

  after_each(function()
    env:restore()
  end)

  local function req(over)
    local r = R.New({
      id = over.id or "Zakzu-1-1",
      asker = "Zakzu",
      crafter = "Kke",
      recipe = 17580,
      item = 13444,
      count = 5,
      reagents = { { item = 13463, need = 15, bring = 15 }, { item = 18256, need = 5, bring = 0 } },
      offer = 4500,
      tip = 50000,
      message = "Could you make these?",
    }, 100)
    for k, v in pairs(over) do
      r[k] = v
    end
    return r
  end

  describe("the model", function()
    it("names the gathering professions too, with nothing recorded for them", function()
      assert.equals("Skinning", GuildPage.ProfessionName(393))
      assert.equals("Herbalism", GuildPage.ProfessionName(182))
      assert.equals("Fishing", GuildPage.ProfessionName(356))
    end)

    it("the nav lists the pages, the requests waiting on you counted", function()
      local e = GuildPage.Nav("requests", { requests = 2, lists = 0 })
      assert.is_true(e[1].heading)
      assert.equals("guild", e[2].key)
      assert.equals("guildmates", e[3].key)
      assert.equals(2, e[4].count)
      assert.is_true(e[4].selected)
      assert.is_nil(e[7].count)
      assert.equals("sharing", e[8].key)
    end)

    it("on Crafters the nav opens into the professions shared, A-Z, the one picked lit", function()
      local profs =
        { { skillLine = 333, name = "Enchanting", crafters = 8 }, { skillLine = 171, name = "Alchemy", crafters = 9 } }
      local e = GuildPage.Nav("guild", {}, profs)
      assert.is_true(e[2].selected)
      assert.equals("prof:171", e[3].key)
      assert.equals("   Alchemy", e[3].label)
      assert.equals(9, e[3].count)
      assert.equals("dim", e[3].tone)
      assert.equals("prof:333", e[4].key)
      assert.equals("guildmates", e[5].key)
      e = GuildPage.Nav("guild", {}, profs, 333)
      assert.is_false(e[2].selected)
      assert.is_true(e[4].selected)
      assert.is_nil(e[4].tone)
      e = GuildPage.Nav("requests", {}, profs) -- elsewhere, Crafters stays closed
      assert.equals("guildmates", e[3].key)
    end)

    it("the shared recipes by profession and by character", function()
      local c = ns.Crafters.New({
        Sela = { owner = "sela", t = 200, profs = { [333] = { skill = 300, ids = { [1] = true, [2] = true } } } },
        Roach = {
          owner = "roach",
          t = 100,
          profs = {
            [333] = { skill = 275, ids = { [2] = true, [3] = true } },
            [197] = { skill = 250, ids = { [9] = true } },
          },
        },
      })
      local mine =
        { Kke = { profs = { [185] = { skill = 300, ids = { [5] = true } }, [333] = { skill = 100, ids = {} } } } }
      local p = c:Professions(mine)
      assert.same({ skillLine = 333, crafters = 2, recipes = 3, best = 300 }, p[1])
      assert.equals(3, #p) -- an empty profession of yours doesn't count
      local rows = c:Characters(mine, function(name)
        return name == "Roach"
      end)
      assert.same({ "Kke", "Roach", "Sela" }, { rows[1].name, rows[2].name, rows[3].name })
      assert.is_true(rows[1].mine)
      assert.equals(3, rows[2].recipes)
      assert.same({ skillLine = 333, skill = 275 }, rows[2].profs[1]) -- best skill first
    end)

    it("guildmates: yours without Ask, the online with it until asked, AME users without recipes too", function()
      local chars = {
        { name = "Kke", mine = true, online = true, profs = { { skillLine = 185, skill = 300 } }, recipes = 5 },
        {
          name = "Sela",
          owner = "sela",
          online = true,
          t = 90,
          profs = { { skillLine = 333, skill = 300 } },
          recipes = 2,
        },
        { name = "Gromm", owner = "gromm", online = false, t = 50, profs = {}, recipes = 1 },
      }
      local asked = {}
      local opts = {
        name = function(line)
          return ({ [185] = "Cooking", [333] = "Enchanting" })[line]
        end,
        online = function(name)
          return name == "Brakka"
        end,
        asked = function(name)
          return asked[name]
        end,
      }
      -- "Kke Evanion": WoW Forever's sender name for Kke, whose recipes are already listed
      local peers =
        { { name = "Sela", at = 90 }, { name = "Brakka-Forever", at = 80 }, { name = "Kke Evanion", at = 70 } }
      local rows = GuildPage.GuildmateRows(chars, peers, 100, opts)
      assert.equals(4, #rows)
      assert.equals("● Kke (yours)", rows[1].who.text)
      assert.is_false(rows[1].ask)
      assert.equals("Cooking 300", rows[1].profs)
      assert.equals("Ask", rows[2].ask)
      assert.equals("Brakka-Forever", rows[3].key) -- online, no recipes yet
      assert.equals("● Brakka", rows[3].who.text)
      assert.equals("Ask", rows[3].ask)
      assert.is_false(rows[4].ask) -- Gromm is offline
      asked["Brakka-Forever"] = 95
      rows = GuildPage.GuildmateRows(chars, peers, 100, opts)
      assert.is_false(rows[3].ask)
    end)

    it("cooldowns travel with the recipes: those still running, and an older AME's message reads as before", function()
      local C = ns.Crafters
      local profs = {
        [171] = { skill = 300, ids = { [10] = true, [11] = true }, cooldowns = { [10] = 4999.26, [11] = 900 } },
        [333] = { skill = 250, ids = { [20] = true } },
      }
      assert.is_nil(C.Encode(profs):find("!", 1, true)) -- without a time: recipes only
      local body = C.Encode(profs, 1000)
      local back, cds = C.Decode(body)
      assert.same({ [171] = { skill = 300, ids = { [10] = true, [11] = true } }, [333] = profs[333] }, back)
      assert.same({ [10] = 5000 }, cds) -- 11's has ended
      -- nothing running: the part is there, empty, so "ready" is known
      local _, none = C.Decode(C.Encode({ [333] = profs[333] }, 1000))
      assert.same({}, none)
      -- an older AME's message: no cooldowns known
      local old, unknown = C.Decode(C.Encode(profs))
      assert.same(back, old)
      assert.is_nil(unknown)
      assert.equals("", C.Encode({}, 1000))
    end)

    it("who knows a recipe says when each can make it again; rows word it", function()
      local c = ns.Crafters.New({})
      c:Set("sela", "Sela", 100, { [171] = { skill = 300, ids = { [10] = true } } }, { [10] = 5000 })
      c:Set("gromm", "Gromm", 100, { [171] = { skill = 300, ids = { [10] = true } } }, {})
      c:Set("roach", "Roach", 100, { [171] = { skill = 290, ids = { [10] = true } } })
      local who = c:Who(10, { Kke = { skill = 300, readyAt = 0 } })
      local at = {}
      for _, w in ipairs(who) do
        at[w.name] = w.readyAt or "?"
      end
      assert.same({ Kke = 0, Sela = 5000, Gromm = 0, Roach = "?" }, at)
      ns.CraftingPage = {
        Wait = function(s)
          return s .. " s"
        end,
      }
      local rows = {}
      for _, r in ipairs(GuildPage.CrafterRows(who, { now = 1400 })) do
        rows[r.key] = r.cooldown
      end
      assert.same({ text = "3600 s", color = "warn" }, rows.Sela)
      assert.same({ text = "ready", color = "good" }, rows.Gromm)
      assert.same({ text = "ready", color = "good" }, rows.Kke)
      assert.equals("", rows.Roach) -- an older AME: nothing known
    end)

    it("crafter rows: yours without Ask, trusted marked, online in green", function()
      local rows = GuildPage.CrafterRows({
        { name = "Tyken", mine = true, online = true, skill = 300 },
        { name = "Mistwalker", owner = "mist", online = true, skill = 285 },
        { name = "Gromm", online = false, skill = 300 },
      }, {
        trusted = function(owner)
          return owner == "mist"
        end,
      })
      assert.is_false(rows[1].ask)
      assert.equals("Ask", rows[2].ask)
      assert.equals("● Mistwalker (trusted)", rows[2].crafter.text)
      assert.equals("good", rows[2].crafter.color)
      assert.equals("dim", rows[3].crafter.color)
    end)

    it("a request reads per side: what it waits for, who brings the mats", function()
      local r = req({ side = "crafter" })
      local row = GuildPage.RequestRow(r, 100 + 720, {})
      assert.equals("new", row.state.text)
      assert.equals("warn", row.state.color)
      assert.equals("brings most", row.mats)
      r.side = "asker"
      assert.equals("sent · waiting for Kke", (GuildPage.StateText(r)))
      assert.equals("you bring most", GuildPage.MatsText(r))
      R.Answer(r, "crafter", { offer = 6000 }, nil, 200)
      assert.equals("answered · yours to approve", (GuildPage.StateText(r)))
      local acts = GuildPage.Actions(r)
      assert.equals("answer", acts.buttons[1].action)
      assert.equals("Accept", acts.buttons[2].label)
    end)

    it("splits requests into asked of you and you asked, ended ones last", function()
      local a = req({ id = "a", side = "crafter", changed = 300 })
      local b = req({ id = "b", side = "crafter", changed = 400, state = "handed" })
      local c = req({ id = "c", side = "asker", changed = 200 })
      local into, out = GuildPage.Split({ a, b, c }, 500, {})
      assert.same({ "a", "b" }, { into[1].key, into[2].key })
      assert.is_true(into[2].faded)
      assert.equals("c", out[1].key)
    end)

    it("the strip lights where it stands; worth adds up the craft", function()
      local r = req({ side = "crafter" })
      assert.equals(1, GuildPage.Strip(r).current)
      r.state = "declined"
      assert.equals("declined", GuildPage.Strip(r).ended)
      local price = function(id)
        return ({ [13463] = 950, [18256] = 200 })[id]
      end
      local w = GuildPage.WorthRows(r, 98000, price)
      assert.equals(490000, w[1].copper)
      assert.equals(15 * 950 + 5 * 200, w[2].copper)
      assert.equals(490000 - (15 * 950 + 5 * 200), w[3].copper)
      assert.is_true(w[4].total)
    end)

    it("your crafts: most asked first; the month's requests and tips", function()
      local rows = GuildPage.OfferRows({
        { recipe = 1, name = "A", who = { "Kke" } },
        { recipe = 2, name = "B", who = { "Kke", "Tyken" } },
      }, {
        asked = function(id)
          return id == 2 and 3 or 0
        end,
        tip = function(id)
          return id == 1 and 50000 or nil
        end,
      })
      assert.equals("2", rows[1].key)
      assert.equals("Kke, Tyken", rows[1].yours)
      assert.equals("suggested", rows[1].tip.text)
      local month = GuildPage.Month(
        { req({ side = "crafter", state = "handed", at = 1000 }), req({ side = "crafter", at = 1000 }) },
        2000
      )
      assert.equals("2", month[1].text)
      assert.equals("1", month[2].text)
      assert.equals(50000, month[3].copper)
    end)

    it("the advert links what's most asked", function()
      local parts, text = GuildPage.Advert("Kke", "Alchemy", 300, { 13444 }, function(id)
        return "[" .. id .. "]"
      end)
      assert.equals("Kke (Alchemy 300) is taking orders:", parts[1])
      assert.same({ item = 13444 }, parts[3])
      assert.equals("Kke (Alchemy 300) is taking orders: [13444] Whisper me, or ask through AME.", text)
    end)

    it("guild lists: theirs newest first with Copy, yours last with Stop sharing", function()
      local rows = GuildPage.ListRows({
        watch = {
          { key = "Klydig/Herbs", owner = "Klydig", name = "Herbs", items = { [1] = true, [2] = true }, t = 100 },
        },
        shopping = { { key = "Zakzu/Raid", owner = "Zakzu", name = "Raid", items = { [3] = { need = 40 } }, t = 200 } },
        mineWatch = { { i = 1, name = "Alchemy", n = 8 } },
      }, 300)
      assert.equals("s:Zakzu/Raid", rows[1].key)
      assert.equals("w:Klydig/Herbs", rows[2].key)
      assert.equals(2, rows[2].items)
      assert.equals("mw:1", rows[3].key)
      assert.equals("Stop sharing", rows[3].act)
      local items = GuildPage.ListItems({ [3] = { need = 40 }, [4] = { need = 5 } }, function()
        return 100
      end)
      assert.equals(3, items[1].item)
      assert.equals(40, items[1].need)
    end)
  end)

  describe("the screens", function()
    local App

    before_each(function()
      addon.load({
        "Core/UI/Help.lua",
        "Core/UI/DataTable.lua",
        "Core/UI/Parts/Primitives.lua",
        "Core/UI/Parts/Chrome.lua",
        "Core/UI/Parts/Table.lua",
        "Core/UI/Parts/Composites.lua",
        "Core/UI/Parts/Guild.lua",
        "Core/UI/App.lua",
        "Core/UI/Requests.lua",
        "Core/UI/Screens/Guild.lua",
        "Core/UI/Screens/GuildMates.lua",
        "Core/RecipeAsk.lua",
        "Core/UI/Screens/GuildRequests.lua",
        "Core/UI/Screens/GuildOffers.lua",
        "Core/UI/Screens/GuildLists.lua",
        "Core/UI/Screens/GuildSharing.lua",
      }, ns)
      App = ns.App
      AME_DB.watch, AME_DB.shopping = {}, {}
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
        watch = ns.Watch.New(AME_DB.watch),
        shopping = ns.Shopping.New(AME_DB.shopping),
        Say = function() end,
      }
      ns.ShardKey = ns.ShardKey or function(r, h)
        return r .. "|" .. h
      end
      ns.Recipes = {
        Get = function(id)
          return { id = id, product = 13444, made = 1, profession = 171, reagents = { { 13463, 3 }, { 18256, 1 } } }
        end,
        TaughtBy = function()
          return { { item = 13501 } }
        end,
        Stamp = function()
          return 1
        end,
      }
      ns.UI = {
        Freshness = function()
          return { { house = "Horde", t = env.now - 7200, src = "Tyken", items = 6782 }, { house = "Neutral" } }
        end,
        SyncActivityData = function()
          return {
            next = "Next announce in 8 min",
            moving = {
              { who = "From Klydig", what = "Goblin AH: full scan", frac = 0.4, left = "~6 min left", why = "slow" },
            },
            rows = { { "Klydig", "Goblin AH", "1 day newer", "14", "—", "~186 KB", "~14 min", "receiving" } },
            total = "In all: full scan",
            receivingFrom = 1,
            catchUp = 600,
          }
        end,
      }
      AME_DB.crafting.chars["Forever:Kke"] = {
        professions = { [171] = { name = "Alchemy", skill = 300, learned = { [17580] = true } } },
      }
      AME_DB.crafters.Sela =
        { owner = "sela", t = env.now, profs = { [171] = { skill = 300, ids = { [17580] = true } } } }
      ns.Crafters.RecipeName = function()
        return "Major Mana Potion"
      end
      ns.ItemCache.Name = function()
        return "Major Mana Potion"
      end
    end)

    local function draws(id, params)
      App:Show()
      App:Go(id, params)
      local tree = App:Tree()
      assert.same({}, ns.Layout.Validate(tree))
      assert.is_nil(ns.Layout.Find(tree, "error"))
      assert.equals("string", type(App.screens[id].Status(App, params or {})))
      return tree
    end

    it("Crafters: empty, then a search with its crafters and the formula", function()
      draws("guild")
      local tree = draws("guild", { search = "mana" })
      assert.is_not_nil(ns.Layout.Find(tree, "guild.crafters"))
      assert.is_not_nil(ns.Layout.Find(tree, "guild.formula"))
      local rows = App.ctx.sources["guild.crafters"]
      assert.equals(2, #rows)
      assert.is_false(rows[1].ask) -- Kke is yours
      assert.equals("Ask", rows[2].ask)
      assert.equals("guild", App:TabScreen("guild"))
    end)

    it("Crafters: the Cooldown column is there only for a recipe someone waits on, or that has one", function()
      local function cols(tree)
        local keys = {}
        for _, c in ipairs(ns.Layout.Find(tree, "guild.crafters").props.columns) do
          keys[#keys + 1] = c.key
        end
        return table.concat(keys, " ")
      end
      assert.equals("crafter skill ask", cols(draws("guild", { search = "mana" })))
      ns.CraftingPage = ns.CraftingPage or {
        Wait = function(s)
          return s .. " s"
        end,
      }
      for _, c in pairs(AME_DB.crafters) do
        c.cds = {}
        for _, p in pairs(c.profs) do
          for id in pairs(p.ids) do
            c.cds[id] = GetServerTime() + 7200
          end
        end
      end
      assert.equals("crafter skill cooldown ask", cols(draws("guild", { search = "mana" })))
      local waits = 0
      for _, r in ipairs(App.ctx.sources["guild.crafters"]) do
        waits = waits + ((type(r.cooldown) == "table" and r.cooldown.color == "warn") and 1 or 0)
      end
      assert.is_true(waits > 0)
    end)

    it("Crafters opens on the professions; picking one lists its recipes, a recipe who makes it", function()
      local tree = draws("guild")
      assert.is_not_nil(ns.Layout.Find(tree, "guild.profs"))
      local profs = App.ctx.sources["guild.profs"]
      assert.equals(1, #profs)
      assert.equals("171", profs[1].key)
      assert.equals(2, profs[1].crafters) -- Kke and Sela
      App.ctx:Dispatch("pickProf", { key = "171" })
      tree = App:Tree()
      assert.same({}, ns.Layout.Validate(tree))
      assert.is_nil(ns.Layout.Find(tree, "guild.profs"))
      assert.equals(1, #App.ctx.sources["guild.recipes"])
      assert.equals(2, #App.ctx.sources["guild.crafters"])
      local nav = ns.Layout.Find(tree, "guild.nav").props.entries
      assert.equals("prof:171", nav[3].key)
      assert.is_true(nav[3].selected)
      App.ctx:Dispatch("guildNav", { key = "guild" }) -- back to the professions
      assert.is_not_nil(ns.Layout.Find(App:Tree(), "guild.profs"))
      App.ctx:Dispatch("guildNav", { key = "prof:171" })
      assert.equals(171, select(2, App:Current()).prof)
    end)

    it("Guildmates lists the characters; Ask whispers the player", function()
      local tree = draws("guildmates")
      assert.is_not_nil(ns.Layout.Find(tree, "guild.mates"))
      local rows = App.ctx.sources["guild.mates"]
      assert.equals(2, #rows)
      assert.is_true(rows[1].mine)
      local asked
      ns.RecipeAsk.Ask = function(who)
        asked = who
      end
      ns.Crafters.Online = function()
        return true
      end
      ns.CraftRequests.InGuild = function()
        return true
      end
      App:Render()
      App.ctx:Dispatch("askRecipes", { key = "Sela" })
      assert.equals("Sela", asked)
      draws("guildmates", { search = "zzz" })
      assert.equals(0, #App.ctx.sources["guild.mates"])
    end)

    it("Ask opens the request form, and it draws", function()
      App:Show()
      App:Go("guild", { search = "mana" })
      App.ctx:Dispatch("ask", { key = "Sela" })
      local Q = ns.Requests
      assert.equals("form", Q.state.mode)
      assert.equals("Sela", Q.state.crafter)
      assert.same({}, ns.Layout.Validate(Q.Tree()))
      assert.is_true(Q.frame:IsShown())
    end)

    it("Requests: empty, and with requests both ways in their states", function()
      draws("requests")
      local db = R.DB()
      db.list.a = req({ id = "a", side = "crafter", changed = 300 })
      db.list.b = req({
        id = "b",
        side = "asker",
        state = "answered",
        by = "crafter",
        changed = 200,
        prev = { offer = 1, tip = 1, bring = { 15, 0 } },
      })
      db.list.c = req({ id = "c", side = "crafter", state = "handed", changed = 100 })
      for _, id in ipairs({ "a", "b", "c" }) do
        local tree = draws("requests", { request = id })
        assert.is_not_nil(ns.Layout.Find(tree, "req.strip"))
      end
      assert.equals(2, #App.ctx.sources["guild.in"])
      for _, s in ipairs({ "accepted", "crafted" }) do
        db.list.a.state = s
        draws("requests", { request = "a" })
      end
    end)

    it("the answer frame draws for the crafter and the asker", function()
      local db = R.DB()
      db.list.a = req({ id = "a", side = "crafter" })
      db.list.b = req({
        id = "b",
        side = "asker",
        state = "answered",
        by = "crafter",
        note = "Vials are short",
        prev = { offer = 4000, tip = 50000, bring = { 15, 0 } },
      })
      local Q = ns.Requests
      for _, id in ipairs({ "a", "b" }) do
        Q.Answer(id)
        local tree = Q.Tree()
        assert.same({}, ns.Layout.Validate(tree))
        assert.equals("requestanswer", tree.type)
      end
      -- the crafter changes the price: the answer goes back
      Q.Answer("a")
      Q.ctx:Dispatch("offer", { text = "60s" })
      assert.is_not_nil(ns.Layout.Find(Q.Tree(), "ra.b.send"))
      Q.ctx:Dispatch("sendAnswer", {})
      assert.equals("answered", db.list.a.state)
      assert.equals(6000, db.list.a.offer)
    end)

    it("Your crafts, Guild lists and Sharing draw", function()
      draws("offers")
      R.DB().taking["Kke:171"] = true
      local tree = draws("offers", { recipe = "17580" })
      assert.is_not_nil(ns.Layout.Find(tree, "offers.tiprow"))
      assert.is_not_nil(ns.Layout.Find(tree, "offers.tell.text"))
      draws("guildlists")
      ns.AME.watch:SetGuildList("Klydig", "Herbs", 100, { 1, 2 })
      ns.AME.shopping:SetGuildList("Zakzu", "Raid", 200, { { 3, 40 } })
      ns.AME.watch:SetShared(1, true)
      tree = draws("guildlists")
      assert.is_not_nil(ns.Layout.Find(tree, "lists.copy"))
      draws("guildlists", { list = "mw:1" })
      draws("sharing")
    end)

    it(
      "Sharing: someone asking can be approved, declined or blocked; it says what last came in or was rejected",
      function()
        local calls = {}
        local pending = { { name = "Yuki" } }
        local function list()
          return {}
        end
        ns.SyncService = {
          enabled = true,
          IsMine = function()
            return false
          end,
          trust = {
            PendingList = function()
              return pending
            end,
            TrustedList = function()
              return { { name = "Mistwalker", mutual = true } }
            end,
            BlockedList = list,
            PeerList = list,
            LastHeard = function() end,
            IsBlocked = function()
              return false
            end,
          },
          Decline = function(_, name)
            calls[#calls + 1] = "decline " .. name
          end,
          Block = function(_, name)
            calls[#calls + 1] = "block " .. name
          end,
        }
        finally(function()
          ns.SyncService = nil
          AME_DB.stats = nil
        end)
        AME_DB.stats = {
          lastSyncReceived = { items = 6782, from = "Klydig", at = GetServerTime() - 180 },
          lastSyncRejection = "Spamtrader: blocked",
        }
        local inGuild = _G.IsInGuild
        _G.IsInGuild = function()
          return true
        end
        finally(function()
          _G.IsInGuild = inGuild
        end)
        local tree = draws("sharing")
        local rows = App.ctx.sources["guild.trusted"]
        assert.equals("p:Yuki", rows[1].key)
        assert.is_nil(rows[1].decline) -- shown
        assert.is_false(rows[2].decline) -- a trusted player has Remove alone
        assert.is_false(rows[2].block)
        assert.equals(5, #ns.Layout.Find(tree, "share.t.list").props.columns)
        assert.matches("Last received: 6782 items from Klydig", ns.Layout.Find(tree, "share.g.note").props.text)
        assert.is_not_nil(ns.Layout.Find(tree, "share.g.peers"))
        assert.equals("Last rejected: Spamtrader: blocked", ns.Layout.Find(tree, "share.b.last").props.text)
        App.ctx:Dispatch("peerDecline", { key = "p:Yuki" })
        App.ctx:Dispatch("peerBlock", { key = "p:Yuki" })
        App.ctx:Dispatch("peerBlock", { key = "t:Mistwalker" }) -- only for someone asking
        assert.same({ "decline Yuki", "block Yuki" }, calls)
        -- why sharing can't work comes first
        local G = ns.GuildScreen
        assert.matches("AceComm", (G.SharingNote({ service = true, enabled = false, guildOn = true })))
        assert.equals("You're not in a guild.", (G.SharingNote({ service = true, enabled = true, guildOn = true })))
        assert.is_nil(G.SharingNote({ service = true, enabled = true, guildOn = true, inGuild = true }))
      end
    )
  end)
end)
