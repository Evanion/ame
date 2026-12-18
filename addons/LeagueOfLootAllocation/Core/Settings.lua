-- LOLA's settings (board "Settings"): what it adds to the game, each one on or off. Pure.
--   Settings.Get(key) -> on?   Settings.Set(key, on)   Settings.OnChange(fn): fn(key, on) after each Set
local _, ns = ...

local Settings = {}
ns.Settings = Settings

Settings.DEFAULTS = {
  itemTips = true, -- LOLA's lines in item tooltips
  playerTips = true, -- GearScore and item level in player tooltips
  bagArrows = true, -- arrows in the bags (the game's or Baganator's)
  shopArrows = true, -- arrows at vendors, in loot and the auction house
  gsLines = true, -- GearScore under the character and inspect models
  capsSheet = true, -- caps under the character window
  plates = true, -- GearScore beside players' health bars on nameplates (Plater's or the game's)
  inspect = true, -- inspect group members to read their GearScore
  minimap = false, -- the minimap button
  lootAltClick = true, -- Alt-click an item in the bags adds it to the loot (Game/Rolls.lua)
  lootChat = true,
  lootPost = true, -- awards, trades and take-backs in raid chat
  lootGargul = true, -- rolls open Gargul's window for those who run it, and its rolls open LOLA's (Game/Gargul.lua)
}

local listeners = {}

local function store()
  local db = _G.LOLA_DB
  if not db then
    return nil
  end
  db.settings = db.settings or {}
  return db.settings
end

function Settings.Get(key)
  local s = store()
  local v = s and s[key]
  if v == nil then
    return Settings.DEFAULTS[key]
  end
  return v
end

function Settings.Set(key, on)
  local s = store()
  if s then
    s[key] = on and true or false
  end
  for _, fn in ipairs(listeners) do
    fn(key, on and true or false)
  end
end

function Settings.OnChange(fn)
  listeners[#listeners + 1] = fn
end
