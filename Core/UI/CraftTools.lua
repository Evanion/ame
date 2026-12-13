-- The tools a recipe needs, and how to get them (the Crafting screen, Core/CraftingPage.lua): each tool
-- the profession window named (Professions: recipe.tools, item IDs in recipe.toolIDs), whether one of your characters
-- has it, and the ways to get one - make it (a recipe of yours; else the pattern that teaches it, with its price and
-- where it's sold), buy it from a vendor (who and where, as seen; else "vendors" and the shipped price), or the
-- auction house. A place to make it ("at an Anvil": recipe.at) is shown too.
--
--   UI.CraftTools(recipe, env) -> { tools = { tool, ... }, at = { name, ... } } or nil (no tool, no place)
--     tool = { id, name, held = { total, chars = { name, ... } }, ways = { way, ... } }
--     way  = { kind = "known", who, profession }                           a character of yours makes it
--          | { kind = "make", profession, skill, patterns = { { item, price, source }, ... } }
--          | { kind = "vendor", npc, zone, price } | { kind = "vendors", price } | { kind = "ah", price }
--   env: what it reads, injectable for tests - market(id), held(id), recipesFor(id), producers(id), recipe(id),
--        taughtBy(spell), vendorPrice(id), sources(id), profession(skillLine), keyByName(name)
local _, ns = ...

local UI = ns.UI

local function charName(key)
  return key and key:match("[^:]+$") or key
end

-- the game's own data and AME's, read in game
function UI.CraftToolsEnv()
  local index = ns.AME and ns.AME.FactionIndex and ns.AME:FactionIndex()
  local db = AME_DB and AME_DB.crafting or {}
  return {
    market = function(id)
      local s = index and index.items[id]
      return s and s.market
    end,
    held = function(id)
      return ns.Trading and ns.Trading.Held and ns.Trading.Held(id)
    end,
    recipesFor = function(id)
      return ns.Crafters and ns.Crafters.RecipesFor and ns.Crafters.RecipesFor(id) or {}
    end,
    producers = function(id)
      return ns.Recipes.Producers(id)
    end,
    recipe = function(id)
      return ns.Recipes.Get(id)
    end,
    taughtBy = function(spell)
      return ns.Recipes.TaughtBy(spell)
    end,
    vendorPrice = function(id)
      return ns.CraftingData and ns.CraftingData.VendorPrice and ns.CraftingData:VendorPrice(id)
    end,
    sources = function(id)
      return ns.RecipeSources and ns.RecipeSources.DB and ns.RecipeSources.DB()[id]
    end,
    profession = function(skillLine)
      local c = db.catalog and db.catalog[skillLine]
      if c and c.name then
        return c.name
      end
      for _, ch in pairs(ns.Professions:Characters()) do
        local p = ch.professions and ch.professions[skillLine]
        if p and p.name then
          return p.name
        end
      end
      return nil
    end,
    keyByName = function(name)
      return ns.ItemCache.KeyByName and ns.ItemCache.KeyByName(name)
    end,
  }
end

-- where something is sold, from what AME has seen: the first vendor sighting
local function vendorOf(env, id)
  for _, s in ipairs(env.sources(id) or {}) do
    if s.kind == "vendor" then
      return s
    end
  end
end

function UI.CraftTools(recipe, env)
  if not recipe or not ((recipe.tools and #recipe.tools > 0) or (recipe.at and #recipe.at > 0)) then
    return nil
  end
  env = env or UI.CraftToolsEnv()
  local out = { tools = {}, at = recipe.at }
  for _, name in ipairs(recipe.tools or {}) do
    local id = recipe.toolIDs and recipe.toolIDs[name] or env.keyByName(name)
    local tool = { id = id, name = name, ways = {} }
    if id then
      -- yours: who has one
      local h = env.held(id)
      if h and (h.total or 0) > 0 then
        local names = {}
        -- Holdings.Count gives a list of { name, bags, bank, ... }; a map of char -> count reads too
        for key, n in pairs(h.chars or {}) do
          if type(n) == "table" then
            names[#names + 1] = n.name
          elseif (tonumber(n) or 0) > 0 then
            names[#names + 1] = charName(key)
          end
        end
        table.sort(names)
        tool.held = { total = h.total, chars = names }
      end
      -- make it: a character of yours who knows a recipe for it, else the pattern that teaches one
      local known = env.producers(id)
      if known[1] and known[1].crafters and known[1].crafters[1] then
        local r = env.recipe(known[1].recipe)
        tool.ways[#tool.ways + 1] = {
          kind = "known",
          who = charName(known[1].crafters[1]),
          profession = r and env.profession(r.profession),
        }
      else
        local spell = env.recipesFor(id)[1] -- one recipe is enough to say how
        if spell then
          local r = env.recipe(spell)
          local way = { kind = "make", profession = r and env.profession(r.profession), patterns = {} }
          for _, t in ipairs(env.taughtBy(spell)) do
            way.skill = way.skill or t.rank
            local v = vendorOf(env, t.item)
            way.patterns[#way.patterns + 1] = {
              item = t.item,
              price = env.market(t.item),
              source = v and { npc = v.npc, zone = v.zone, price = v.price },
            }
          end
          way.skill = way.skill or (r and r.yellow)
          tool.ways[#tool.ways + 1] = way
        end
      end
      -- buy it: a vendor seen selling it, else the shipped vendor price; the auction house
      local v = vendorOf(env, id)
      if v then
        tool.ways[#tool.ways + 1] = { kind = "vendor", npc = v.npc, zone = v.zone, price = v.price }
      elseif env.vendorPrice(id) then
        tool.ways[#tool.ways + 1] = { kind = "vendors", price = env.vendorPrice(id) }
      end
      local ah = env.market(id)
      if ah then
        tool.ways[#tool.ways + 1] = { kind = "ah", price = ah }
      end
    end
    out.tools[#out.tools + 1] = tool
  end
  return out
end
