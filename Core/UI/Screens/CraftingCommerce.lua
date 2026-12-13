-- Crafting · Crates and writs (boards CraftingCrates, CraftingWrits; WoW Forever): the Waylaid Crates and
-- Craftsman's Writs you hold or could buy, ranked by what a Merchant's Favor or a point of reputation costs at
-- today's prices (Core/Commerce.lua). One page with a Crates | Writs switch: the table on the left, the picked
-- crate's bundles or the picked writ's item on the right, with what it adds up to.
--
--   params: kind "crate" | "writ", selected (row key)
local _, ns = ...
local L = ns.L

local App, CP, W = ns.App, ns.CraftingPage, ns.Widgets
local Screen = ns.CraftingScreen
local Commerce = ns.Commerce

local Cm = {}
ns.CraftingCommerceScreen = Cm

Cm.KINDS = { { "crate", L["Crates"] }, { "writ", L["Writs"] } }
Cm.TIERS = { [1] = L["Apprentice"], [2] = L["Journeyman"], [3] = L["Expert"], [4] = L["Artisan"] }

local CRATE_COLS = {
  { key = "item", label = L["Crate"], width = 230, item = true },
  { key = "have", label = L["Have"], width = 40, format = "count" },
  { key = "pays", label = L["Favor"], width = 44, format = "count" },
  { key = "bundle", label = L["Cheapest bundle"], width = 170, item = "bundle" },
  { key = "fill", label = L["To fill"], width = 76, format = "money" },
  { key = "own", label = L["Crate"], width = 70, format = "money" },
  { key = "per", label = L["A favor"], width = 70, format = "money" },
  { key = "go", label = "", width = 56, button = { action = "rowGo" } },
}
local WRIT_COLS = {
  { key = "item", label = L["Writ"], width = 270, item = true },
  { key = "have", label = L["Have"], width = 40, format = "count" },
  { key = "pays", label = L["Rep"], width = 40, format = "count" },
  { key = "from", label = L["From"], width = 130, align = "LEFT" },
  { key = "fill", label = L["Item"], width = 76, format = "money" },
  { key = "own", label = L["Writ"], width = 70, format = "money" },
  { key = "per", label = L["A rep"], width = 70, format = "money" },
  { key = "go", label = "", width = 56, button = { action = "rowGo" } },
}
local BUNDLE_COLS = {
  { key = "item", label = L["Bundle"], width = 130, item = true },
  { key = "have", label = L["Have"], width = 36, format = "count" },
  { key = "fill", label = L["To fill"], width = 68, format = "money" },
  { key = "per", label = L["A favor"], width = 60, format = "money" },
}
local WAY_COLS = {
  { key = "item", label = L["Item"], width = 130, item = true },
  { key = "from", label = L["From"], width = 96, align = "LEFT" },
  { key = "fill", label = L["Cost"], width = 68, format = "money" },
}

local function whole(copper)
  return copper and math.floor(copper + 0.5) or nil
end

local function dim(text)
  return { text = text, color = "dim" }
end

local function times(n)
  return ns.Kit.Color("dim", "  ×" .. n)
end

-- where a writ's item comes from, in a word (and the profession that makes it)
function Cm.From(w, profName)
  if not w.cost then
    return dim(L["none for sale"])
  elseif w.source == "craft" then
    local prof = w.via and w.via.profession and profName and profName(w.via.profession)
    return prof and L["Craft · %s"]:format(prof) or L["Craft"]
  elseif w.source == "vendor" then
    return L["Vendor"]
  elseif w.source == "held" then
    return L["Yours"]
  end
  return L["AH"]
end

-- what a row's button does: make the item, buy the crate or writ, or put what's missing on a list (nil: nothing)
function Cm.Step(e, kind)
  if not e.per then
    return nil
  elseif e.have == 0 then
    return "buy"
  elseif kind == "writ" and e.source == "craft" then
    return "queue"
  elseif kind == "writ" and e.source == "held" then
    return nil -- the writ and the item are both in your bags
  end
  return "list"
end
local STEP_LABELS = { buy = L["Buy"], queue = L["Queue"], list = L["List"] }

function Cm.Rows(list, kind, profName)
  local rows = {}
  for i, e in ipairs(list) do
    local step = Cm.Step(e, kind)
    local r = {
      key = kind .. ":" .. e.id,
      item = e.id,
      have = e.have > 0 and e.have or nil,
      own = e.have == 0 and whole(e.price) or nil,
      per = whole(e.per),
      go = step and STEP_LABELS[step] or false,
      faded = e.per == nil or nil,
    }
    if kind == "crate" then
      r.pays = e.favor
      r.bundle = e.best and e.best.item
      r.bundleSuffix = e.best and times(e.best.n)
      r.fill = whole(e.fill)
    else
      r.pays = e.rep
      r.from = Cm.From(e, profName)
      r.fill = whole(e.cost)
    end
    rows[i] = r
  end
  return rows
end

-- what a crate or writ still needs bought: { [item] = count } (the cheapest bundle less what you hold; the writ's
-- item, as many as it asks for; and the crate or writ itself when you hold none)
function Cm.Needs(e, kind)
  local need = {}
  if kind == "crate" then
    local b = e.best
    if b and b.n - b.have > 0 then
      need[b.item] = b.n - b.have
    end
  elseif e.cost and (e.haveItem or 0) < e.n then
    need[e.item] = e.n - (e.haveItem or 0)
  end
  if e.have == 0 and e.price then
    need[e.id] = 1
  end
  return need
end

local function favorHeld()
  local api = _G.C_CurrencyInfo
  local ok, info = pcall(api and api.GetCurrencyInfo or error, Commerce.FAVOR)
  return ok and type(info) == "table" and info.quantity or nil
end

local function text(id, str, h)
  return { id = id, type = "text", props = { text = str, color = "dim", size = 11, wrap = true }, meta = { h = h } }
end

local function title(id, str)
  return { id = id, type = "text", props = { text = str, font = "display", size = 14 }, meta = { h = 20 } }
end

local function crateDetail(app, e, env)
  local rows = {}
  for i, b in ipairs(e.bundles) do
    rows[i] = {
      key = "b:" .. b.item,
      item = b.item,
      suffix = times(b.n),
      have = b.have,
      fill = whole(b.cost),
      per = whole(b.each),
      faded = b.cost == nil or nil,
    }
  end
  app:Source("cm.bundles", rows)
  local sub = L["Requires level %d"]:format(e.level)
  if e.have > 0 then
    sub = sub .. " · " .. L["you hold %d"]:format(e.have)
  end
  local kv = {}
  if e.best then
    kv[#kv + 1] = { item = e.best.item, count = e.best.n, copper = whole(e.fill) }
  end
  kv[#kv + 1] = e.have > 0 and { label = L["The crate"], text = L["yours"], tone = "dim" }
    or { label = L["The crate"], copper = whole(e.price), text = not e.price and L["none for sale"] or nil }
  kv[#kv + 1] = { label = L["Pays"], text = L["%d favor"]:format(e.favor) }
  if e.perFavor then
    kv[#kv + 1] = { label = L["A favor"], copper = whole(e.perFavor), total = true }
  end
  if e.perAverage then
    kv[#kv + 1] = { label = L["With your bonus"], copper = whole(e.perAverage) }
  end
  local out = {
    { id = "cm.d.head", type = "crafthead", props = { item = e.id, subtitle = sub }, meta = { h = 48 } },
    title("cm.d.title", L["Any one bundle fills it"]),
    {
      id = "cm.d.bundles",
      type = "crafttable",
      props = { source = "cm.bundles", columns = BUNDLE_COLS, selected = e.best and ("b:" .. e.best.item) },
      meta = { h = ns.DataTable.Height(#rows) },
    },
    Screen.KvCard("cm.d.cost", L["What a favor costs"], kv),
  }
  if e.perAverage then
    out[#out + 1] = text(
      "cm.d.bonus",
      L["On average %s favor: your Performance Bonus doubles it %d%% of the time."]:format(
        ("%.4g"):format(e.average),
        math.floor((env.bonus or 0) * 100 + 0.5)
      ),
      28
    )
  end
  return out, L["Fill a crate from your bags, then hand it in."]
end

local function writDetail(app, e, f)
  app:Source("cm.ways", {
    {
      key = "w:" .. e.item,
      item = e.item,
      suffix = times(e.n),
      from = Cm.From(e, f.profName),
      fill = whole(e.cost),
      faded = e.cost == nil or nil,
    },
  })
  local sub = Cm.TIERS[e.tier] or ""
  if e.have > 0 then
    sub = sub .. " · " .. L["you hold %d"]:format(e.have)
  end
  local kv = {}
  if e.cost then
    kv[#kv + 1] = { item = e.item, count = e.n, copper = whole(e.cost) }
  end
  kv[#kv + 1] = e.have > 0 and { label = L["The writ"], text = L["yours"], tone = "dim" }
    or { label = L["The writ"], copper = whole(e.price), text = not e.price and L["none for sale"] or nil }
  kv[#kv + 1] = { label = L["Pays"], text = L["%d reputation"]:format(e.rep) }
  if e.perRep then
    kv[#kv + 1] = { label = L["A rep"], copper = whole(e.perRep), total = true }
  end
  local out = {
    { id = "cm.d.head", type = "crafthead", props = { item = e.id, subtitle = sub }, meta = { h = 48 } },
    title("cm.d.title", e.n > 1 and L["It asks for %d of one item"]:format(e.n) or L["It asks for one item"]),
    {
      id = "cm.d.ways",
      type = "crafttable",
      props = { source = "cm.ways", columns = WAY_COLS },
      meta = { h = ns.DataTable.Height(1) },
    },
    Screen.KvCard("cm.d.cost", L["What a reputation costs"], kv),
  }
  local faction = Commerce.Faction()
  if faction and faction.label then
    local standing = faction.max and ("%s, %s / %s"):format(faction.label, W.Count(faction.value), W.Count(faction.max))
      or faction.label
    out[#out + 1] = text("cm.d.standing", L["%s: you are %s."]:format(faction.name, standing), 28)
  end
  return out, L["Use the writ to take its quest, then hand in the writ and the item."]
end

function Cm.Build(app, params)
  local f = Screen.Facts()
  local kind = params.kind == "writ" and "writ" or "crate"
  local env = f.m and Commerce.Env()
  local list = env and Commerce.List(kind, env) or {}
  app:Source("cm.rows", Cm.Rows(list, kind, f.profName))
  local picked
  for _, e in ipairs(list) do
    if kind .. ":" .. e.id == params.selected or not picked then
      picked = e
    end
    if kind .. ":" .. e.id == params.selected then
      break
    end
  end
  Cm.list, Cm.kind, Cm.picked = list, kind, picked

  local right, hint
  if picked then
    if kind == "crate" then
      right, hint = crateDetail(app, picked, env)
    else
      right, hint = writDetail(app, picked, f)
    end
  else
    right = { text("cm.d.none", L["Pick a row for what it takes and what it adds up to."], 30) }
  end
  right[#right + 1] = { id = "cm.d.gap", type = "spacer", meta = { grow = 1 } }
  if hint then
    right[#right + 1] = text("cm.d.hint", hint, 28)
  end
  local needs = picked and next(Cm.Needs(picked, kind)) ~= nil
  right[#right + 1] = {
    id = "cm.d.buttons",
    type = "row",
    props = { gap = 6 },
    meta = { h = 24 },
    children = {
      {
        id = "cm.search",
        type = "button",
        props = {
          label = app:AtAH() and L["Search the AH"] or L["Open the item"],
          variant = needs and "primary" or "disabled",
          action = "find",
        },
      },
      {
        id = "cm.list",
        type = "button",
        props = {
          label = L["Add to a shopping list"] .. (W.ARROW_DOWN or ""),
          variant = not needs and "disabled" or nil,
          action = "toList",
        },
      },
    },
  }

  local empty = not f.m and L["Crates and writs need prices: scan the auction house once."]
    or kind == "crate" and L["No Waylaid Crates in your bags or bank, and none seen for sale."]
    or L["No Craftsman's Writs in your bags or bank, and none seen for sale."]
  local note = kind == "crate"
      and L["A favor: the cheapest bundle, and the crate's price when you don't hold one, for each Merchant's Favor it pays. Faded: no bundle is for sale."]
    or L["A rep: the item, and the writ's price when you don't hold one, for each point of reputation it pays. Faded: the item is not for sale and none of your characters can make it."]
  return {
    id = "cm",
    type = "column",
    props = { gap = 8 },
    children = {
      Screen.Filters("none", false, CP.State()),
      {
        id = "cm.body",
        type = "row",
        props = { gap = 10 },
        meta = { grow = 1 },
        children = {
          {
            id = "cm.center",
            type = "column",
            props = { gap = 8 },
            meta = { grow = 1 },
            children = {
              {
                id = "cm.bar",
                type = "row",
                props = { gap = 6, align = "center" },
                meta = { h = 24 },
                children = {
                  {
                    id = "cm.kind",
                    type = "segmented",
                    props = { options = Cm.KINDS, selected = kind, action = "kind" },
                    meta = { h = 24 },
                  },
                  { id = "cm.bar.gap", type = "spacer", meta = { grow = 1 } },
                },
              },
              {
                id = "cm.table",
                type = "crafttable",
                props = {
                  source = "cm.rows",
                  columns = kind == "crate" and CRATE_COLS or WRIT_COLS,
                  action = "row",
                  selected = picked and (kind .. ":" .. picked.id),
                  note = note,
                  empty = empty,
                  flex = "item",
                },
                meta = { grow = 1 },
              },
            },
          },
          {
            id = "cm.right",
            type = "column",
            props = { gap = 8 },
            meta = { w = app.compact and 250 or 320 },
            children = right,
          },
        },
      },
    },
  }
end

local function find(key)
  for _, e in ipairs(Cm.list or {}) do
    if (Cm.kind or "crate") .. ":" .. e.id == key then
      return e
    end
  end
  return nil
end

-- the item to look for first: what's missing of the bundle or the writ's item, else the crate or writ itself
local function wanted(e, kind)
  local need = Cm.Needs(e, kind)
  local first = kind == "crate" and e.best and e.best.item or e.item
  if first and need[first] then
    return first
  end
  return next(need)
end

local function toList(app, e, kind, anchor)
  local need = Cm.Needs(e, kind)
  if next(need) == nil then
    return
  end
  local name = ns.ItemCache and ns.ItemCache.Name and ns.ItemCache.Name(e.id)
  name = name or (kind == "crate" and L["Waylaid Crate"] or L["Craftsman's Writ"])
  Screen.ListMenu(app, anchor, name, function(shop, i)
    local first = wanted(e, kind)
    local items = {}
    for id, n in pairs(need) do
      shop:AddItem(i, id, n)
      table.insert(items, id == first and 1 or #items + 1, { id, n })
    end
    if ns.UI and ns.UI.ShoppingChanged then
      ns.UI:ShoppingChanged(i)
    end
    -- the crate or writ itself is left out when you hold one
    local held = (e.have or 0) > 0
    return items, held and (kind == "crate" and L["you hold the crate"] or L["you hold the writ"]) or nil
  end)
end

Cm.actions = {
  kind = function(app, p)
    app:Set({ kind = p.key, selected = false })
  end,
  row = function(app, p)
    app:Set({ selected = p.key })
  end,
  rowGo = function(app, p)
    local e, kind = find(p.key), Cm.kind
    local step = e and Cm.Step(e, kind)
    if step == "buy" then
      Screen.SearchOrOpen(app, e.id)
    elseif step == "queue" and e.via then
      local short = e.n - (e.haveItem or 0)
      Screen.AddQueue(app, e.via.id, math.max(1, math.ceil(short / (e.via.made or 1))))
    elseif step == "list" then
      app:Set({ selected = p.key })
      toList(app, e, kind, "cm.table")
    end
  end,
  find = function(app)
    local e = Cm.picked
    local item = e and wanted(e, Cm.kind)
    if item then
      Screen.SearchOrOpen(app, item)
    end
  end,
  toList = function(app)
    if Cm.picked then
      toList(app, Cm.picked, Cm.kind, "cm.list")
    end
  end,
  -- the Crafting toolbar on this page: its filters and search lead back to the recipe list
  filter = function(app, p)
    CP.State().filter = p.key
    app:Go("crafting", { filter = p.key })
  end,
  search = function(app, p)
    local state = CP.State()
    if (p.text or "") ~= "" and (state.search or "") ~= p.text then
      state.search = p.text
      app:Go("crafting")
    end
  end,
}

App.Screen("commerce", {
  tab = "crafting",
  sub = true,
  Build = Cm.Build,
  Status = function()
    local kind, list = Cm.kind or "crate", Cm.list or {}
    local held = 0
    for _, e in ipairs(list) do
      held = held + (e.have > 0 and 1 or 0)
    end
    local parts = {
      (kind == "crate" and L["%d crates"] or L["%d writs"]):format(#list),
      L["%d you hold"]:format(held),
    }
    if kind == "crate" then
      local favor = favorHeld()
      if favor then
        parts[#parts + 1] = L["you have %s Merchant's Favor"]:format(W.Count(favor))
      end
    else
      local faction = Commerce.Faction()
      if faction and faction.label then
        parts[#parts + 1] = ("%s: %s"):format(faction.name, faction.label)
      end
    end
    return table.concat(parts, " · ")
  end,
  Title = function()
    return L["Crates and writs"]
  end,
  actions = Cm.actions,
})
