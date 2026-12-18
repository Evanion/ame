-- A short diary in the saved variables (LOLA_DB.log): what LOLA rolled by itself, and what went wrong. It is what
-- to read when a roll did not go as expected.
local _, addon = ...
addon.GroupLoot = addon.GroupLoot or {}
local ns = addon.GroupLoot

local KEEP = 200

function ns.Log(kind, text)
  LOLA_DB = LOLA_DB or {}
  LOLA_DB.log = LOLA_DB.log or {}
  local log = LOLA_DB.log
  log[#log + 1] = ("%s %s %s"):format(date and date("%Y-%m-%d %H:%M:%S") or "", kind, tostring(text))
  while #log > KEEP do
    table.remove(log, 1)
  end
end

function ns.Say(text)
  print("|cffffd100LOLA|r: " .. text)
end
