-- Guild > Crafters (board CraftingCrafters), and what every Guild page shares: the nav on the left (GuildNav) and
-- the page's frame. Who can make it: type an item or enchant, pick what makes it, and Ask one of its crafters (the
-- request frame, Core/UI/Requests.lua). The model is Core/GuildPage.lua; the recipes come from Core/Crafters.lua.
local _, ns = ...
local L = ns.L

local App, GuildPage = ns.App, ns.GuildPage

local G = {}
ns.GuildScreen = G

-- the nav's counts: requests waiting on you, lists shared in the guild
function G.Counts()
  local AME = ns.AME or {}
  local lists = 0
  for _, l in ipairs(AME.watch and AME.watch.GuildLists and AME.watch:GuildLists() or {}) do
    lists = lists + (l and 1 or 0)
  end
  for _, l in ipairs(AME.shopping and AME.shopping.GuildLists and AME.shopping:GuildLists() or {}) do
    lists = lists + (l and 1 or 0)
  end
  local requests = ns.CraftRequests and ns.CraftRequests.Waiting and ns.CraftRequests.Waiting() or 0
  return { requests = requests, lists = lists }
end

-- a Guild page: the nav, the page, and its right-hand column (optional)
-- nav: { profs, picked } for Crafters' professions under its entry
function G.Page(active, main, right, rightW, nav)
  main.meta = main.meta or {}
  main.meta.grow = 1
  nav = nav or {}
  local kids = {
    {
      id = "guild.nav",
      type = "sidebar",
      props = { entries = GuildPage.Nav(active, G.Counts(), nav.profs, nav.picked), action = "guildNav" },
      meta = { w = 190 },
    },
    main,
  }
  if right then
    right.meta = right.meta or {}
    right.meta.w = rightW or 290
    kids[#kids + 1] = right
  end
  return { id = "guild", type = "row", props = { gap = 10 }, children = kids }
end

-- the title over a page's table: "Crafters  who can make it: ..."
function G.Heading(id, title, note)
  return { id = id, type = "heading", props = { title = title, note = note }, meta = { h = 20 } }
end

function G.Text(id, text, opts)
  opts = opts or {}
  return {
    id = id,
    type = "text",
    props = {
      text = text or "",
      color = opts.color or "dim",
      size = opts.size or 11,
      wrap = opts.wrap,
      justify = opts.justify,
    },
    meta = opts.meta,
  }
end

-- every Guild page's actions
function G.Actions(own)
  local out = {
    guildNav = function(app, p)
      local key = p.key
      if not key then
        return
      end
      local prof = tonumber(tostring(key):match("^prof:(%d+)$"))
      local here = app:Current()
      if prof or key == "guild" then
        -- a profession of Crafters' (or Crafters itself): its recipes, a fresh pick
        local params = { prof = prof or false, search = "", item = false, recipe = false, crafter = false }
        if here == "guild" then
          app:Set(params)
        else
          app:Go("guild", params)
        end
        return
      end
      app:Go(key)
    end,
  }
  for k, v in pairs(own or {}) do
    out[k] = v
  end
  return out
end

-- ------------------------------------------------------------------------------------------------ crafters

local RECIPE_COLUMNS = {
  { key = "item", label = L["Makes"], width = 260, item = true, fallback = "name" },
  { key = "prof", label = L["Profession"], width = 110 },
  { key = "n", label = L["Can make it"], width = 80, format = "count" },
}

-- a profession picked: what its recipes make, and how many can (the profession is the page's)
local RECIPE_COLUMNS_PROF = {
  { key = "item", label = L["Makes"], width = 300, item = true, fallback = "name" },
  { key = "n", label = L["Can make it"], width = 80, format = "count" },
}

local CRAFTER_COLUMNS = {
  { key = "crafter", label = L["Crafter"], width = 170 },
  { key = "skill", label = L["Skill"], width = 44 },
  { key = "ask", label = "", width = 56, button = { label = L["Ask"], action = "ask" } },
}

-- a recipe with a cooldown (a transmute): who can make it now, and how long the others wait
local CRAFTER_COLUMNS_COOLDOWN = {
  { key = "crafter", label = L["Crafter"], width = 124 },
  { key = "skill", label = L["Skill"], width = 36 },
  { key = "cooldown", label = L["Cooldown"], width = 62 },
  { key = "ask", label = "", width = 50, button = { label = L["Ask"], action = "ask" } },
}

-- what Crafters shows: { search, results, rows, picked = result?, crafterRows, formula = { item, price }? }
function G.CraftersData(params)
  local crafters = ns.Crafters and ns.Crafters.Shared()
  local search = params.search
  if not search and params.item then
    search = ns.ItemCache.Name(params.item) or ""
  end
  search = search or ""
  local prof = params.prof or nil
  local results
  if crafters and prof then
    results = crafters:InProfession(prof, search)
  else
    results = crafters and search ~= "" and crafters:Search(search) or {}
  end
  local d = { search = search, results = results, players = crafters and crafters:Players() or 0, prof = prof }
  -- the professions anyone has shared: the nav's entries, and the table before one is picked
  d.profs = {}
  for _, p in ipairs(crafters and crafters:Professions(ns.Crafters.Mine()) or {}) do
    p.name = GuildPage.ProfessionName(p.skillLine)
    if p.name == "" then
      p.name = tostring(p.skillLine)
    end
    d.profs[#d.profs + 1] = p
    if p.skillLine == prof then
      d.profName = p.name
    end
  end
  d.profName = d.profName or (prof and GuildPage.ProfessionName(prof)) or nil
  d.landing = not prof and search == ""
  d.profRows = GuildPage.ProfessionRows(d.profs)
  d.rows = GuildPage.RecipeRows(results, GuildPage.RecipeInfo)
  for _, r in ipairs(results) do
    if r.recipe == params.recipe then
      d.picked = r
    end
  end
  d.picked = d.picked or results[1]
  if d.picked then
    local svc = ns.SyncService
    local now = GetServerTime()
    d.crafterRows = GuildPage.CrafterRows(d.picked.who, {
      trusted = function(owner)
        return svc and svc.trust and svc.trust:IsTrusted(owner) or false
      end,
      now = now,
    })
    -- the Cooldown column: for a recipe the data says has one, or that someone is waiting on
    d.cooldown = (ns.CraftingData and ns.CraftingData.data and ns.CraftingData:Cooldown(d.picked.recipe)) and true
      or false
    for _, c in ipairs(d.picked.who) do
      d.cooldown = d.cooldown or (c.readyAt or 0) > now
    end
    d.info = GuildPage.RecipeInfo(d.picked.recipe)
    local taught = ns.Recipes.TaughtBy and ns.Recipes.TaughtBy(d.picked.recipe) or {}
    if taught[1] then
      d.formula = { item = taught[1].item, price = GuildPage.Price()(taught[1].item) }
    end
  end
  return d
end

local PROF_COLUMNS = {
  { key = "name", label = L["Profession"], width = 200 },
  { key = "crafters", label = L["Crafters"], width = 80, format = "count" },
  { key = "recipes", label = L["Recipes"], width = 80, format = "count" },
  { key = "best", label = L["Best skill"], width = 80 },
}

-- Crafters before a profession is picked (and nothing typed): the professions, a row picks one
local function landing(app, d)
  app:Source("guild.profs", d.profRows)
  local main = {
    id = "guild.main",
    type = "column",
    props = { gap = 8 },
    children = {
      G.Heading(
        "guild.h",
        L["Crafters"],
        L["every profession your guild has shared: pick one to see its recipes, or type above"]
      ),
      {
        id = "guild.profs",
        type = "table",
        props = {
          source = "guild.profs",
          columns = PROF_COLUMNS,
          action = "pickProf",
          note = L["Your guild, trusted players and your own characters, as their profession windows recorded them."],
          empty = L["No recipes shared yet. Your guildmates' recipes arrive with sync; Guildmates asks for them."],
        },
        meta = { grow = 1 },
      },
    },
  }
  local right = {
    id = "guild.right",
    type = "column",
    props = { gap = 8 },
    children = {
      G.Text(
        "guild.none",
        L["Pick a profession to list the recipes your guild knows in it, then a recipe to see who makes it."],
        { wrap = true, meta = { h = 30 } }
      ),
      G.Text(
        "guild.missing",
        L["Someone missing? Guildmates lists whose recipes you have, and asks the others for theirs."],
        { wrap = true, meta = { h = 30 } }
      ),
    },
  }
  return main, right
end

local function crafters(app, params)
  local d = G.CraftersData(params)
  app:Source("guild.recipes", d.rows)
  app:Source("guild.crafters", d.crafterRows or {})
  local picked = d.picked
  local title, note = L["Crafters"], L["who can make it: type an item or enchant above, pick what makes it"]
  if d.prof then
    title = d.profName or title
    note = (#d.results == 1 and L["1 recipe your guild knows"] or L["%d recipes your guild knows"]:format(#d.results))
      .. ": "
      .. L["pick one to see who makes it, or type above to narrow them"]
  end
  local main = {
    id = "guild.main",
    type = "column",
    props = { gap = 8 },
    children = {
      G.Heading("guild.h", title, note),
      {
        id = "guild.recipes",
        type = "table",
        props = {
          source = "guild.recipes",
          columns = d.prof and RECIPE_COLUMNS_PROF or RECIPE_COLUMNS,
          action = "pickRecipe",
          selected = picked and tostring(picked.recipe) or nil,
          note = L["Your guild, trusted players and your own characters, as their profession windows recorded them."],
          empty = d.prof
              and d.search ~= ""
              and L["Nobody in %s knows a recipe by that name yet."]:format(d.profName or "")
            or d.search == "" and L["Type part of an item or enchant name, or pick a profession on the left."]
            or L["Nobody you share with knows a recipe by that name yet."],
        },
        meta = { grow = 1 },
      },
    },
  }
  local rightKids = {}
  if picked then
    local whatKid = d.info.item
        and {
          id = "guild.what.item",
          type = "itemlink",
          props = { item = d.info.item, size = 13, bold = true },
          meta = { h = 18 },
        }
      or {
        id = "guild.what.item",
        type = "text",
        props = { text = picked.name, color = "white", size = 13 },
        meta = { h = 18 },
      }
    rightKids[#rightKids + 1] = {
      id = "guild.what",
      type = "card",
      props = { gap = 2 },
      meta = { h = 54 },
      children = {
        whatKid,
        G.Text("guild.what.sub", GuildPage.RecipeSub(d.info.profession, #picked.who), { meta = { h = 14 } }),
      },
    }
    rightKids[#rightKids + 1] = {
      id = "guild.crafters",
      type = "table",
      props = {
        source = "guild.crafters",
        columns = d.cooldown and CRAFTER_COLUMNS_COOLDOWN or CRAFTER_COLUMNS,
        action = "pickCrafter",
        selected = params.crafter,
      },
      meta = { grow = 1 },
    }
    rightKids[#rightKids + 1] = G.Text(
      "guild.askhint",
      L["Ask opens the request: tick the reagents you bring, set the tip, and send."],
      { wrap = true, meta = { h = 28 } }
    )
    if d.formula then
      rightKids[#rightKids + 1] = {
        id = "guild.formula",
        type = "card",
        meta = { h = 40 },
        children = {
          {
            id = "guild.formula.kv",
            type = "keyvalue",
            props = {
              item = d.formula.item,
              label = L["on the AH"],
              copper = d.formula.price,
              text = not d.formula.price and L["not on the AH"] or nil,
            },
            meta = { h = 18 },
          },
        },
      }
    end
  else
    rightKids[1] = G.Text("guild.none", L["Pick a recipe to see who makes it."], { wrap = true, meta = { h = 30 } })
  end
  local right = { id = "guild.right", type = "column", props = { gap = 8 }, children = rightKids }
  if d.landing then
    main, right = landing(app, d)
  end
  local hint = d.prof and L["Search %s: crusader"]:format(d.profName or "") or L["An item or enchant: crusader"]
  return {
    id = "guild.screen",
    type = "column",
    props = { gap = 8 },
    children = {
      {
        id = "guild.toolbar",
        type = "row",
        props = { gap = 8 },
        meta = { h = 24 },
        children = {
          {
            id = "guild.search",
            type = "input",
            props = { value = d.search, hint = hint, action = "search" },
            meta = { w = 320 },
          },
        },
      },
      (function()
        local page = G.Page("guild", main, right, 300, { profs = d.profs, picked = d.prof })
        page.meta = { grow = 1 }
        return page
      end)(),
    },
  }
end

local function askNote(row, info)
  local parts = { row.online and L["online"] or L["offline"] }
  if info and info.profession ~= "" then
    parts[#parts + 1] = info.profession .. (row.skill and (" " .. row.skill) or "")
  end
  return table.concat(parts, " · ")
end

App.Screen("guild", {
  tab = "guild",
  Build = crafters,
  Title = function()
    return L["Crafters"]
  end,
  Status = function()
    local c = ns.Crafters and ns.Crafters.Shared()
    local n = c and c:Players() or 0
    return L["Recipes from %d players: your guild, trusted players and your characters · they arrive with guild sync"]:format(
      n
    )
  end,
  actions = G.Actions({
    search = function(app, p)
      app:Set({ search = p.text or "", recipe = false, item = false, crafter = false })
    end,
    pickProf = function(app, p)
      app:Set({ prof = tonumber(p.key), search = "", item = false, recipe = false, crafter = false })
    end,
    pickRecipe = function(app, p)
      app:Set({ recipe = tonumber(p.key), crafter = false })
    end,
    pickCrafter = function(app, p)
      app:Set({ crafter = p.key })
    end,
    ask = function(app, p)
      local _, params = app:Current()
      local d = G.CraftersData(params)
      if not d.picked then
        return
      end
      local who
      for _, c in ipairs(d.picked.who) do
        if c.name == p.key then
          who = c
        end
      end
      if who and not who.mine and ns.Requests then
        ns.Requests.Ask(d.picked.recipe, who.name, askNote({ online = who.online, skill = who.skill }, d.info))
      end
    end,
  }),
})
