-- The namespace: saved data and its defaults, game events, a change signal, chat output.
--
--   ns.db     NORA_DB (account): settings, guilds { [<guild>-<realm>] = { entries, seen } },
--             optOut { [<guild>-<realm>] = { [key] = true } }, window { point, x, y }
--   ns.On(event, fn)        a game event (or one of NORA's own, sent with ns.Fire)
--   ns.Fire(event, ...)     "NORA_READY" once the saved data is in, "NORA_CHANGED" when the list, the
--                           guild, a setting or who is online with NORA changed
--   ns.Print(text)          a chat line, "NORA:" in front
--   ns.Me(), ns.Realm(), ns.Now() (server time)
local ADDON, ns = ...
local L = ns.L

ns.ADDON = ADDON
ns.DB_VERSION = 1

-- tell: posting a name and its note where the whole group reads it is for each player to choose
ns.DEFAULTS = { chat = true, invites = true, trade = true, warn = true, tell = false, announce = true }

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
    if frame and not event:find("^NORA_") then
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
  local line = "|cffe0584a" .. L["NORA:"] .. "|r " .. text
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage(line)
  else
    print(line)
  end
end

function ns.Me()
  return UnitName and UnitName("player") or "?"
end

function ns.Realm()
  return (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
end

function ns.Now()
  return GetServerTime and GetServerTime() or time()
end

function ns.Version()
  local meta = C_AddOns and C_AddOns.GetAddOnMetadata
  local v = meta and meta(ADDON, "Version")
  return type(v) == "string" and v:match("^%d[%d%.]*") or "0"
end

-- the saved table, filled in where a field is missing
function ns.Load()
  NORA_DB = type(NORA_DB) == "table" and NORA_DB or {}
  local db = NORA_DB
  db.version = ns.DB_VERSION
  db.settings = type(db.settings) == "table" and db.settings or {}
  for key, value in pairs(ns.DEFAULTS) do
    if db.settings[key] == nil then
      db.settings[key] = value
    end
  end
  db.guilds = type(db.guilds) == "table" and db.guilds or {}
  db.optOut = type(db.optOut) == "table" and db.optOut or {}
  ns.db = db
  return db
end

ns.On("ADDON_LOADED", function(name)
  if name == ADDON then
    ns.Load()
    ns.Fire("NORA_READY")
  end
end)
