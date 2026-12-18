-- The namespace: saved data and its defaults, game events, a change signal, chat output.
--
--   ns.db     RestockDB (account): settings { autoBuy, autoBank, warnCapital, minimap = { hide } }, prices
--             { [itemID] = copper per unit, as last seen at a vendor }, window { point, x, y }
--   ns.char   RestockCharDB (this character): items { { id, keep, low, buy, bank }, ... } in list order
--   ns.On(event, fn)        a game event (or one of Restock's own, sent with ns.Fire)
--   ns.Fire(event, ...)     "RESTOCK_READY" once the saved data is in, "RESTOCK_CHANGED" when the list, a setting
--                           or the bags changed
--   ns.Print(text)          a chat line, "Restock:" in front
local ADDON, ns = ...
local L = ns.L

ns.ADDON = ADDON
ns.VERSION = 1

local DEFAULTS = { autoBuy = true, autoBank = true, warnCapital = true }

local handlers = {}
local frame = CreateFrame and CreateFrame("Frame")

function ns.Fire(event, ...)
  for _, fn in ipairs(handlers[event] or {}) do
    fn(...)
  end
end

function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    if frame and not event:find("^RESTOCK_") then
      pcall(frame.RegisterEvent, frame, event)
    end
  end
  table.insert(handlers[event], fn)
end

if frame then
  frame:SetScript("OnEvent", function(_, event, ...)
    ns.Fire(event, ...)
  end)
end

function ns.After(seconds, fn)
  if C_Timer and C_Timer.After then
    C_Timer.After(seconds, fn)
  else
    fn()
  end
end

function ns.Print(text)
  local line = "|cff4dd9c8" .. L["Restock:"] .. "|r " .. text
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage(line)
  else
    print(line)
  end
end

-- the saved tables, filled in where a field is missing
function ns.Load()
  RestockDB = type(RestockDB) == "table" and RestockDB or {}
  RestockCharDB = type(RestockCharDB) == "table" and RestockCharDB or {}
  local db, char = RestockDB, RestockCharDB
  db.version, char.version = ns.VERSION, ns.VERSION
  db.probe = nil -- the API probe's notes, from before the addon was built
  db.settings = type(db.settings) == "table" and db.settings or {}
  for key, value in pairs(DEFAULTS) do
    if db.settings[key] == nil then
      db.settings[key] = value
    end
  end
  db.settings.minimap = type(db.settings.minimap) == "table" and db.settings.minimap or { hide = false }
  db.prices = type(db.prices) == "table" and db.prices or {}
  char.items = type(char.items) == "table" and char.items or {}
  local clean = {}
  for _, e in ipairs(char.items) do
    if type(e) == "table" and type(e.id) == "number" and not ns.Stock.Find(clean, e.id) then
      clean[#clean + 1] = ns.Stock.Clean(e)
    end
  end
  char.items = clean
  ns.db, ns.char = db, char
  return db, char
end

ns.On("ADDON_LOADED", function(name)
  if name == ADDON then
    ns.Load()
    ns.Fire("RESTOCK_READY")
  end
end)

-- the bags changed: once per burst
ns.On("BAG_UPDATE_DELAYED", function()
  if ns.db then
    ns.Fire("RESTOCK_CHANGED")
  end
end)
