-- A short diary in the saved variables (LOLA_DB.groupLoot.log): what LOLA rolled by itself, and what went wrong. It
-- is what to read when a roll did not go as expected.
local _, addon = ...
addon.GroupLoot = addon.GroupLoot or {}
local ns = addon.GroupLoot

local KEEP = 200

-- DB() -> what the cards save: LOLA_DB.groupLoot = { off, needsClick, owed, log, layouts }. The rest of LOLA_DB is
-- the rest of the addon's.
function ns.DB()
  LOLA_DB = LOLA_DB or {}
  LOLA_DB.groupLoot = LOLA_DB.groupLoot or {}
  return LOLA_DB.groupLoot
end

function ns.Log(kind, text)
  local db = ns.DB()
  db.log = db.log or {}
  local log = db.log
  log[#log + 1] = ("%s %s %s"):format(date and date("%Y-%m-%d %H:%M:%S") or "", kind, tostring(text))
  while #log > KEEP do
    table.remove(log, 1)
  end
end

function ns.Say(text)
  print("|cffffd100LOLA|r: " .. text)
end
