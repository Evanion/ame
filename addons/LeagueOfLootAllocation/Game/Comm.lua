-- LOLA's addon messages between players (the loot council): a kind and a value, encoded (Core/Loot/Codec.lua),
-- cut into chunks, sent from a queue that keeps under the game's limit, and joined again on the other side.
--   Comm.Send(kind, value, channel, target?)   channel "RAID" | "PARTY" | "GUILD" | "WHISPER"
--   Comm.SendChunks(prefix, chunks, channel)   another addon's messages, already in its form (Game/Gargul.lua)
--   Comm.OnPrefix(prefix, fn)                  fn(text, sender, channel) for each chunk of them
--   Comm.On(kind, fn)                          fn(value, sender, channel); sender as the raid and guild name them
--   Comm.Name(full) -> a player's name as LOLA keeps it: without the realm when it is the player's own
local _, ns = ...

local Comm = { PREFIX = "LeagueOfLootRaid" }
ns.Comm = Comm

local handlers, queue, sending = {}, {}, false
local others = {} -- [another addon's prefix] = fn
local serial = 0
local joiner = ns.Codec.Joiner(function()
  return GetTime()
end)

-- Name(full) -> a player's name as LOLA keeps it: the whole name, "Wren Alder". Forever gives a surname where
-- other clients give the realm (UnitName -> "Wren", "Alder"), and first names repeat ("Wren Ashdown"): only the
-- whole name tells players apart. "Name-Surname" and "Name Surname" are the same player.
function Comm.Name(full)
  if type(full) ~= "string" then
    return nil
  end
  return strtrim((full:gsub("%-", " ")))
end

-- UnitFull(unit) -> the whole name of a unit ("player", "raid3", "NPC"), as Name keeps it
function Comm.UnitFull(unit)
  local name = GetUnitName and GetUnitName(unit, true)
  if not name or name == "" then
    local first, surname = UnitName(unit)
    name = first and (surname and surname ~= "" and (first .. " " .. surname) or first)
  end
  return Comm.Name(name)
end

function Comm.On(kind, fn)
  handlers[kind] = fn
end

-- the queue: one chunk every 0.15 s; a chunk the game holds back (its limit per prefix) is tried again a second later
local function pump()
  local item = queue[1]
  if not item then
    sending = false
    return
  end
  local ok, result = pcall(C_ChatInfo.SendAddonMessage, item.prefix, item.text, item.channel, item.target)
  -- newer clients answer with a result: 3 and 8 are the game's limits (per prefix, per channel): wait and try again
  local throttled = ok and (result == 3 or result == 8) and (item.tries or 0) < 10
  if throttled then
    item.tries = (item.tries or 0) + 1
    C_Timer.After(1, pump)
    return
  end
  table.remove(queue, 1)
  C_Timer.After(0.15, pump)
end

function Comm.SendChunks(prefix, chunks, channel, target)
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
    return
  end
  if channel == "RAID" and not IsInRaid() then
    channel = IsInGroup() and "PARTY" or nil
  end
  if (channel == "PARTY" and not IsInGroup()) or (channel == "GUILD" and not IsInGuild()) or not channel then
    return
  end
  for _, chunk in ipairs(chunks) do
    queue[#queue + 1] = { prefix = prefix, text = chunk, channel = channel, target = target }
  end
  if not sending then
    sending = true
    pump()
  end
end

function Comm.Send(kind, value, channel, target)
  serial = (serial + 1) % 1000
  local text = kind .. ns.Codec.Encode(value)
  Comm.SendChunks(Comm.PREFIX, ns.Codec.Split(tostring(serial), text, 250), channel, target)
end

function Comm.OnPrefix(prefix, fn)
  others[prefix] = fn
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(prefix)
  end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, _, prefix, text, channel, sender)
  if prefix ~= Comm.PREFIX and not others[prefix] then
    return
  end
  if (issecretvalue and (issecretvalue(text) or issecretvalue(sender))) or type(text) ~= "string" then
    return -- hidden from addons (in combat, in an instance): nothing to read
  end
  if others[prefix] then
    others[prefix](text, Comm.Name(sender), channel)
    return
  end
  local whole = joiner:Add(sender, text)
  if not whole then
    return
  end
  local kind = whole:sub(1, 1)
  local fn = handlers[kind]
  if fn then
    local value = ns.Codec.Decode(whole:sub(2))
    local ok, err = pcall(fn, value, Comm.Name(sender), channel)
    if not ok and ns.Dev and ns.Dev.Warn then
      ns.Dev.Warn("LOLA loot message " .. kind .. ": " .. tostring(err))
    end
  end
end)

function Comm.Install()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(Comm.PREFIX)
  end
end
