-- The Guide (boards Guide, GuideAH): the article list on the left, the picked article on the right. One screen with
-- an article param (params.article = an article's key, or a glossary term's). The texts are the Guide's own
-- (Core/UI/Help.lua: Help.Articles, Help.TERMS, Help.GLOSSARY); this file orders them as the board does, adds the
-- buttons that open each article's screen and the See also links. Slash commands in the text are links that put the
-- command in the chat box.
--
--   Guide.Groups() -> { { key, title, articles = { article, ... } }, ... }    the sidebar's groups, in order
--   Guide.Index(groups) -> byKey                    every article and glossary term by key
--   Guide.Entries(groups, current, search) -> sidebar entries (headings, articles; the shown one picked)
--   Guide.Blocks(article, byKey) -> guidearticle blocks (its open buttons first, See also last)
--   Guide.Matches(article, text) -> bool            the search box: title, sidebar name or any paragraph
local _, ns = ...
local L = ns.L

local App = ns.App

local Guide = {}
ns.GuideScreen = Guide

-- the sidebar's groups: getting started, one article per tab and page in the tab row's order, then the topics that
-- cut across them; the glossary comes last. Keys Help.Articles doesn't have are skipped.
Guide.ORDER = {
  { key = "start", title = L["Getting started"], keys = { "start", "window", "tooltips", "data" } },
  {
    key = "tabs",
    title = L["Tabs"],
    keys = {
      "tabHome",
      "tabMarket",
      "marketOverview",
      "tabArbitrage",
      "shopping",
      "tabItem",
      "ah",
      "crafting",
      "craftQueue",
      "toLearn",
      "yourProfessions",
      "crates",
      "professions",
      "guild",
      "requests",
      "tabSync",
      "tabPortfolio",
    },
  },
  {
    key = "topics",
    title = L["Topics"],
    keys = { "selling", "numbers", "watch", "vendor", "session", "tabSettings", "otherAddons", "commands" },
  },
}

Guide.CREDIT = L["Created by Tyken Evanion"] .. "\n" .. L["PvP Horde, WoW Forever"]

-- sidebar names where they differ from the article's own
Guide.LABELS = { selling = L["Posting prices"] }

-- what each article's buttons open: { label, screen, params? }
Guide.OPEN = {
  tabHome = { { L["Open Home"], "home" } },
  tabMarket = { { L["Open Market"], "market", { mode = "screener" } } },
  marketOverview = { { L["Open the Overview"], "market", { mode = "overview" } } },
  tabArbitrage = { { L["Open Arbitrage"], "market", { mode = "arbitrage" } } },
  shopping = { { L["Open your lists"], "market", { mode = "lists" } } },
  tabItem = { { L["Open the Item tab"], "item" } },
  ah = { { L["Open Market"], "market" }, { L["Open Portfolio"], "portfolio" } },
  crafting = { { L["Open Crafting"], "crafting" } },
  craftQueue = { { L["Open the queue"], "crafting", { filter = "queued" } } },
  toLearn = { { L["Open To learn"], "crafting", { filter = "learn" } } },
  yourProfessions = { { L["Open Professions"], "professions" }, { L["Open Leveling"], "leveling" } },
  crates = { { L["Open Crates and writs"], "commerce" } },
  guild = { { L["Open Guild"], "guild" } },
  requests = { { L["Open Requests"], "requests" }, { L["Open Your crafts"], "offers" } },
  tabSync = { { L["Open Sharing"], "sharing" } },
  tabPortfolio = { { L["Open Portfolio"], "portfolio" } },
  tabSettings = { { L["Open Settings"], "settings" } },
  watch = { { L["Open your alerts"], "market", { view = "alerts" } }, { L["Open the notifications"], "notifications" } },
}

Guide.SEE = {
  start = { "window", "data", "ah" },
  tabHome = { "shopping", "requests", "watch" },
  tabMarket = { "marketOverview", "tabArbitrage", "shopping", "watch" },
  tabArbitrage = { "tabMarket", "selling" },
  shopping = { "ah", "vendor", "craftQueue" },
  tabItem = { "ah", "selling", "watch", "numbers" },
  ah = { "tabItem", "selling", "shopping", "tabPortfolio" },
  crafting = { "craftQueue", "toLearn", "yourProfessions", "professions" },
  craftQueue = { "crafting", "shopping" },
  toLearn = { "crafting", "guild" },
  yourProfessions = { "crafting", "requests" },
  crates = { "crafting", "tooltips" },
  professions = { "crafting", "craftQueue" },
  guild = { "requests", "tabSync" },
  requests = { "guild", "craftQueue" },
  tabSync = { "guild", "data" },
  tabPortfolio = { "ah", "selling" },
  selling = { "ah", "tabItem", "numbers" },
  watch = { "tabMarket", "shopping" },
  vendor = { "shopping", "ah" },
}

local function glossaryArticle(terms)
  local body = {}
  for _, t in ipairs(terms) do
    body[#body + 1] = { h = t.title }
    for _, b in ipairs(t.body) do
      body[#body + 1] = b
    end
  end
  return { key = "glossary", title = L["Glossary"], label = L["All terms"], body = body, terms = terms }
end

function Guide.Groups()
  local byKey, glossary = {}, {}
  local Help = ns.Help
  for _, g in ipairs(Help and Help.Articles and Help.Articles() or {}) do
    for _, a in ipairs(g[2]) do
      if g[1] == L["Glossary"] then
        a.group = L["Glossary"]
        glossary[#glossary + 1] = a
      else
        byKey[a.key] = a
      end
    end
  end
  local groups = {}
  for _, spec in ipairs(Guide.ORDER) do
    local list = {}
    for _, key in ipairs(spec.keys) do
      local a = byKey[key]
      if a then
        a.group = spec.title
        a.label = Guide.LABELS[key] or a.label
        list[#list + 1] = a
      end
    end
    groups[#groups + 1] = { key = spec.key, title = spec.title, articles = list }
  end
  local all = glossaryArticle(glossary)
  all.group = L["Glossary"]
  groups[#groups + 1] = { key = "glossary", title = L["Glossary"], articles = { all }, terms = glossary }
  return groups
end

function Guide.Index(groups)
  local byKey = {}
  for _, g in ipairs(groups) do
    for _, a in ipairs(g.articles) do
      byKey[a.key] = a
    end
    for _, t in ipairs(g.terms or {}) do
      byKey[t.key] = t
    end
  end
  return byKey
end

local function blockText(b)
  return ns.Help.BlockText(b)
end

function Guide.Matches(a, text)
  if not text or text == "" then
    return true
  end
  text = text:lower()
  if a.title:lower():find(text, 1, true) or (a.label and a.label:lower():find(text, 1, true)) then
    return true
  end
  for _, b in ipairs(a.body or {}) do
    if blockText(b):lower():find(text, 1, true) then
      return true
    end
  end
  return false
end

-- the sidebar: a heading per group with its articles; while searching, only what matches (glossary terms each)
function Guide.Entries(groups, current, search)
  local entries = {}
  local searching = search and search ~= ""
  for _, g in ipairs(groups) do
    local shown = {}
    if g.terms and searching then
      for _, t in ipairs(g.terms) do
        if Guide.Matches(t, search) then
          shown[#shown + 1] = t
        end
      end
    else
      for _, a in ipairs(g.articles) do
        if Guide.Matches(a, search) then
          shown[#shown + 1] = a
        end
      end
    end
    if #shown > 0 then
      local title = g.terms and L["Glossary · %d terms"]:format(#g.terms) or g.title
      entries[#entries + 1] = { heading = true, label = title }
      for _, a in ipairs(shown) do
        -- a term not listed on its own lights the glossary's entry
        local picked = a.key == current or (a.key == "glossary" and g.terms and Guide.IsTerm(g.terms, current))
        entries[#entries + 1] = { key = a.key, label = a.label or a.title, selected = picked and true or false }
      end
    end
  end
  if #entries == 0 then
    entries[1] = { heading = true, label = L["No articles match"] }
  end
  return entries
end

function Guide.IsTerm(terms, key)
  for _, t in ipairs(terms or {}) do
    if t.key == key then
      return true
    end
  end
  return false
end

function Guide.Blocks(a, byKey)
  local blocks = {}
  local open = Guide.OPEN[a.key]
  if open then
    local buttons = {}
    for i, o in ipairs(open) do
      buttons[i] = { label = o[1], action = "openScreen", payload = { screen = o[2], params = o[3] } }
    end
    blocks[#blocks + 1] = { buttons = buttons }
  end
  for _, b in ipairs(a.body or {}) do
    if type(b) == "string" then
      blocks[#blocks + 1] = { p = b }
    elseif b.h then
      blocks[#blocks + 1] = { h = b.h }
    elseif b.example then
      blocks[#blocks + 1] = { example = b.example }
    elseif b.list then
      -- an entry is its text, or { term, text }
      for _, item in ipairs(b.list) do
        if type(item) == "table" then
          blocks[#blocks + 1] = { li = item[2], term = item[1] }
        else
          blocks[#blocks + 1] = { li = item }
        end
      end
    end
  end
  local see = Guide.SEE[a.key]
  if see then
    local links = {}
    for _, key in ipairs(see) do
      local other = byKey[key]
      if other then
        links[#links + 1] = { key = key, label = Guide.LABELS[key] or other.label or other.title }
      end
    end
    if #links > 0 then
      blocks[#blocks + 1] = { h = L["See also"] }
      blocks[#blocks + 1] = { links = links }
    end
  end
  return blocks
end

-- ------------------------------------------------------------------------------------------------ the screen

local function current(params, byKey)
  local key = params.article
  if not (key and byKey[key]) then
    key = "start"
  end
  return byKey[key] or { key = "start", title = L["Guide"], body = {} }
end

local function build(app, params)
  local groups = Guide.Groups()
  local byKey = Guide.Index(groups)
  local a = current(params, byKey)
  return {
    id = "guide",
    type = "row",
    props = { gap = 10 },
    children = {
      {
        id = "guide.left",
        type = "column",
        props = { gap = 6 },
        meta = { w = app.compact and 170 or 200 },
        children = {
          {
            id = "guide.search",
            type = "input",
            props = { value = params.search or "", hint = L["Search the guide"], action = "guideSearch" },
            meta = { h = 24 },
          },
          {
            id = "guide.navscroll",
            type = "scrollcolumn",
            props = { gap = 0 },
            meta = { grow = 1 },
            children = {
              {
                id = "guide.nav",
                type = "sidebar",
                props = { entries = Guide.Entries(groups, a.key, params.search), action = "article" },
              },
            },
          },
          -- who made AME: one dim line under the article list
          {
            id = "guide.credit",
            type = "text",
            props = { text = Guide.CREDIT, color = "dim", size = 11, wrap = true },
            meta = { h = 28 },
          },
        },
      },
      {
        id = "guide.article",
        type = "guidearticle",
        props = { key = a.key, crumb = a.group, title = a.title, blocks = Guide.Blocks(a, byKey), action = "article" },
        meta = { grow = 1 },
      },
    },
  }
end

App.Screen("guide", {
  tab = "guide",
  Build = build,
  Title = function(_, params)
    local byKey = Guide.Index(Guide.Groups())
    return current(params or {}, byKey).title
  end,
  Status = function(_, params)
    local byKey = Guide.Index(Guide.Groups())
    return L["Guide · %s"]:format(current(params or {}, byKey).title)
  end,
  actions = {
    -- another article is a step in the history, as a link in a browser is
    article = function(app, p)
      if p and p.key then
        local _, params = app:Current()
        app:Go("guide", { article = p.key, search = params.search })
      end
    end,
    guideSearch = function(app, p)
      local text = p and p.text or ""
      local _, params = app:Current()
      if text == (params.search or "") then
        return
      end
      local groups = Guide.Groups()
      local byKey = Guide.Index(groups)
      local shown = current(params, byKey)
      local article = params.article
      -- the article on show no longer matches: the first that does
      if text ~= "" and not Guide.Matches(shown, text) then
        for _, e in ipairs(Guide.Entries(groups, nil, text)) do
          if e.key then
            article = e.key
            break
          end
        end
      end
      app:Set({ search = text, article = article })
    end,
    openScreen = function(app, p)
      if p and p.screen then
        local screen = p.screen
        if screen == "portfolio" and app:AtAH() and App.screens.sell then
          screen = "sell" -- at the auction house, Portfolio opens on Sell
        end
        local params = {}
        for k, v in pairs(p.params or {}) do
          params[k] = v
        end
        app:Go(App.screens[screen] and screen or app:TabScreen(screen), params)
      end
    end,
  },
})
