-- Legacy: the Professions Legacy Tree perks a character has specced (WoW Forever), and what they change in AME's
-- crafting math. Legacy points are spent per character in the game's trait trees (C_Traits); AME reads the
-- Professions tree when you log in and whenever it changes, and keeps the ranks with the character's professions:
--   AME_DB.crafting.chars[charKey].legacy = { chef = rank, overtime = rank, bartering = rank, at = time }
--
--   Master Chef       cooking recipes: 10% per rank to make an extra result -> expected yield x (1 + 0.10 x rank)
--   Working Overtime  skill-up chance +4 points per rank (added to the chance while a recipe is yellow or green)
--   Bartering         vendor prices -5% per rank (what reagents from a vendor cost)
--   Performance Bonus a chance of double Merchant's Favor from a Waylaid Crate (Core/Commerce.lua): favor, favorMax
--
-- Read is pure (the client's C_Traits is passed in), tested with a fake.
local _, ns = ...

local Legacy = {}
ns.Legacy = Legacy

Legacy.TREE = 1187 -- the Professions Legacy Tree (Constants.LegacyConsts.LEGACY_TREE_PROFESSIONS_ID when there)
Legacy.COOKING = 185
Legacy.PERKS = { [1225457] = "chef", [1225451] = "overtime", [1225459] = "bartering", [1225456] = "favor" } -- by spell
Legacy.PER_RANK = { chef = 0.10, overtime = 0.04, bartering = 0.05 }

local function call(api, name, ...)
  local f = api and api[name]
  if type(f) ~= "function" then
    return nil
  end
  local ok, a = pcall(f, ...)
  return ok and a or nil
end

local function plain(v)
  local secret = _G.issecretvalue
  if secret and secret(v) then
    return nil
  end
  return v
end

function Legacy.TreeID()
  local c = _G.Constants and _G.Constants.LegacyConsts
  return c and c.LEGACY_TREE_PROFESSIONS_ID or Legacy.TREE
end

-- The perks specced in the tree, through api (C_Traits): { chef = rank, ... } (a perk not specced is 0), or nil when
-- the game has no such tree (a flavour without Legacy).
function Legacy.Read(api, treeID)
  local config = call(api, "GetConfigIDByTreeID", treeID)
  local nodes = config and call(api, "GetTreeNodes", treeID)
  if type(nodes) ~= "table" then
    return nil
  end
  local out = { chef = 0, overtime = 0, bartering = 0, favor = 0 }
  for _, nodeID in ipairs(nodes) do
    local info = call(api, "GetNodeInfo", config, nodeID)
    if type(info) == "table" then
      local entryID = (type(info.activeEntry) == "table" and info.activeEntry.entryID)
        or (type(info.entryIDs) == "table" and info.entryIDs[1])
      local entry = entryID and call(api, "GetEntryInfo", config, entryID)
      local def = type(entry) == "table" and entry.definitionID and call(api, "GetDefinitionInfo", entry.definitionID)
      local perk = type(def) == "table" and Legacy.PERKS[plain(def.spellID)]
      if perk then
        out[perk] = plain(info.activeRank) or plain(info.currentRank) or 0
        if perk == "favor" then
          out.favorMax = plain(info.maxRanks) -- its chance is a share of the full perk's (Core/Commerce.lua)
        end
      end
    end
  end
  return out
end

local function chars()
  return ns.Professions and ns.Professions:Characters() or {}
end

local function me()
  return ns.Trading and ns.Trading.CharKey and ns.Trading.CharKey()
end

-- a character's rank in a perk (0 when not specced or never read)
function Legacy.Rank(key, perk, all)
  local c = key and (all or chars())[key]
  return c and c.legacy and c.legacy[perk] or 0
end

-- The rank a recipe is made at: the character you're on when it knows the recipe, else the best of your characters
-- who know it, else (a recipe none of yours knows yet) the character you're on.
function Legacy.RecipeRank(recipe, perk, all, current)
  all = all or chars()
  current = current or me()
  local function knows(key)
    local c = all[key]
    local p = c and c.professions and recipe.profession and c.professions[recipe.profession]
    return p and p.learned and p.learned[recipe.id]
  end
  if current and knows(current) then
    return Legacy.Rank(current, perk, all)
  end
  local best
  for key in pairs(all) do
    if knows(key) then
      best = math.max(best or 0, Legacy.Rank(key, perk, all))
    end
  end
  return best or Legacy.Rank(current, perk, all)
end

-- what one craft is expected to make: the recipe's yield, with Master Chef's extra results on a cooking recipe
function Legacy.Made(recipe, all, current)
  local made = recipe.made or 1
  if recipe.profession ~= Legacy.COOKING then
    return made
  end
  return made * (1 + Legacy.PER_RANK.chef * Legacy.RecipeRank(recipe, "chef", all, current))
end

-- what a vendor charges the character you're on, after Bartering
function Legacy.VendorPrice(price, all, current)
  if not price then
    return nil
  end
  local rank = Legacy.Rank(current or me(), "bartering", all)
  return rank > 0 and math.floor(price * (1 - Legacy.PER_RANK.bartering * rank) + 0.5) or price
end

-- what Working Overtime adds to a character's skill-up chance (0.04 a rank)
function Legacy.ChanceBonus(key, all)
  return Legacy.PER_RANK.overtime * Legacy.Rank(key, "overtime", all)
end

function Legacy:Record()
  local ranks = _G.C_Traits and Legacy.Read(_G.C_Traits, Legacy.TreeID())
  local key = me()
  if not (ranks and key and AME_DB) then
    return
  end
  AME_DB.crafting = AME_DB.crafting or {}
  AME_DB.crafting.chars = AME_DB.crafting.chars or {}
  local c = AME_DB.crafting.chars[key] or {}
  AME_DB.crafting.chars[key] = c
  local old = c.legacy or {}
  ranks.at = _G.GetServerTime and _G.GetServerTime() or 0
  c.legacy = ranks
  if
    old.chef ~= ranks.chef
    or old.overtime ~= ranks.overtime
    or old.bartering ~= ranks.bartering
    or old.favor ~= ranks.favor
  then
    ns.Events.Fire("RecipesChanged") -- profits and plans are worked out again
  end
end

function Legacy:Start()
  if self.frame or not (_G.C_Traits and CreateFrame) then
    return
  end
  local f = CreateFrame("Frame")
  self.frame = f
  local pending = false
  for _, e in ipairs({
    "PLAYER_ENTERING_WORLD",
    "TRAIT_CONFIG_UPDATED",
    "TRAIT_NODE_CHANGED",
    "TRAIT_TREE_CURRENCY_INFO_UPDATED",
  }) do
    pcall(f.RegisterEvent, f, e) -- tolerate events a client flavour doesn't have
  end
  f:SetScript("OnEvent", function()
    if pending or not (C_Timer and C_Timer.After) then
      return
    end
    pending = true
    C_Timer.After(1, function()
      pending = false
      Legacy:Record()
    end)
  end)
end
