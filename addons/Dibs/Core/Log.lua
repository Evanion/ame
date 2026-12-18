-- A short diary in the saved variables (DibsDB.log): what Dibs rolled by itself, and what went wrong. It is what
-- to read when a roll did not go as expected.
local _, ns = ...

local KEEP = 200

function ns.Log(kind, text)
  DibsDB = DibsDB or {}
  DibsDB.log = DibsDB.log or {}
  local log = DibsDB.log
  log[#log + 1] = ("%s %s %s"):format(date and date("%Y-%m-%d %H:%M:%S") or "", kind, tostring(text))
  while #log > KEEP do
    table.remove(log, 1)
  end
end

function ns.Say(text)
  print("|cffffd100Dibs|r: " .. text)
end
