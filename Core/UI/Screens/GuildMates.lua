-- Guild > Guildmates (board GuildGuildmates): every character whose recipes you have (yours, your guild's, trusted
-- players'), and the players running AME whose recipes haven't arrived. Ask whispers a player for theirs: their AME
-- shows them who asks and sends when they agree (Core/RecipeAsk.lua). The rows come from Core/GuildPage.lua.
local _, ns = ...
local L = ns.L

local App, GuildPage = ns.App, ns.GuildPage
local G = ns.GuildScreen

local COLUMNS = {
  { key = "who", label = L["Character"], width = 170 },
  { key = "profs", label = L["Professions"], width = 260 },
  { key = "recipes", label = L["Recipes"], width = 64, format = "count" },
  { key = "heard", label = L["Heard"], width = 110 },
  { key = "ask", label = "", width = 56, button = { label = L["Ask"], action = "askRecipes" } },
}

local function text(v)
  return type(v) == "table" and tostring(v.text or "") or tostring(v or "")
end

-- what Guildmates shows: { rows, chars, players, unshared }
function G.GuildmatesData(params)
  local crafters = ns.Crafters and ns.Crafters.Shared()
  local svc = ns.SyncService
  local trust = svc and svc.trust
  local chars = crafters and crafters:Characters(ns.Crafters.Mine(), ns.Crafters.Online) or {}
  local peers = trust and trust.PeerList and trust:PeerList() or {}
  local inGuild = ns.CraftRequests and ns.CraftRequests.InGuild
  local rows = GuildPage.GuildmateRows(chars, peers, GetServerTime(), {
    name = GuildPage.ProfessionName,
    online = ns.Crafters and ns.Crafters.Online,
    asked = ns.RecipeAsk and ns.RecipeAsk.AskedAt,
    trusted = function(owner)
      return trust and trust:IsTrusted(owner) or false
    end,
    canAsk = function(name)
      return (inGuild and inGuild(name)) or (trust and trust:IsTrusted(name)) or false
    end,
  })
  local d = { chars = 0, players = crafters and crafters:Players() or 0, unshared = 0, rows = {} }
  local search = tostring(params.search or ""):lower()
  for _, r in ipairs(rows) do
    if r.recipes then
      d.chars = d.chars + 1
    else
      d.unshared = d.unshared + 1
    end
    if search == "" or (text(r.who) .. " " .. text(r.profs)):lower():find(search, 1, true) then
      d.rows[#d.rows + 1] = r
    end
  end
  d.search = params.search or ""
  return d
end

local function build(app, params)
  local d = G.GuildmatesData(params)
  app:Source("guild.mates", d.rows)
  local main = {
    id = "guild.main",
    type = "column",
    props = { gap = 8 },
    children = {
      G.Heading(
        "guild.h",
        L["Guildmates"],
        L["every character whose recipes you have, and the players running AME who haven't shared theirs"]
      ),
      {
        id = "guild.mates",
        type = "table",
        props = {
          source = "guild.mates",
          columns = COLUMNS,
          note = L["Online first. Ask needs them online; their AME asks them before it sends anything."],
          empty = d.search ~= "" and L["Nobody by that name or profession."]
            or L["Nobody's recipes yet. They arrive with guild sync, from guildmates running AME."],
        },
        meta = { grow = 1 },
      },
    },
  }
  local page = G.Page("guildmates", main)
  page.meta = { grow = 1 }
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
            props = { value = d.search, hint = L["A name or profession"], action = "search" },
            meta = { w = 320 },
          },
        },
      },
      page,
    },
  }
end

App.Screen("guildmates", {
  tab = "guild",
  Build = build,
  Title = function()
    return L["Guildmates"]
  end,
  Status = function(_, params)
    local d = G.GuildmatesData(params or {})
    local parts = { L["%d characters of %d players"]:format(d.chars, d.players) }
    if d.unshared > 0 then
      parts[#parts + 1] = (
        d.unshared == 1 and L["1 player running AME hasn't shared recipes"]
        or L["%d players running AME haven't shared recipes"]:format(d.unshared)
      )
      parts[#parts + 1] = L["Ask sends them a request"]
    end
    return table.concat(parts, " · ")
  end,
  actions = G.Actions({
    search = function(app, p)
      app:Set({ search = p.text or "" })
    end,
    askRecipes = function(app, p)
      local _, params = app:Current()
      for _, r in ipairs(G.GuildmatesData(params).rows) do
        if r.key == p.key and r.ask and ns.RecipeAsk then
          ns.RecipeAsk.Ask(r.to)
          app:Render()
          return
        end
      end
    end,
  }),
})
