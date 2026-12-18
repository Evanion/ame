-- The messages LOLA clients send each other, and who in the group has said hello. Pure: text in, tables out; the
-- sending is GroupLoot/Comm.lua. docs/group-loot.md, "Messages".
local _, addon = ...
local ns = addon.GroupLoot
local Protocol = {}
ns.Protocol = Protocol

Protocol.PREFIX = "LeagueOfLoot"
Protocol.VERSION = 1 -- the protocol number: clients on another number are not peers

local LETTER = { ms = "M", os = "O", greed = "G", pass = "P", de = "D" }
local CHOICE = { M = "ms", O = "os", G = "greed", P = "pass", D = "de" }
local ROLL = "^[%w:_%.%-]+$" -- a roll's name: no spaces

-- ame: this client can price a disenchant; enchanting: the character's Enchanting skill, or nil
function Protocol.Hello(version, ame, enchanting)
  local text = ("H %d %s"):format(Protocol.VERSION, version)
  if ame then
    text = text .. " A"
  end
  if enchanting then
    text = text .. (" E%d"):format(enchanting)
  end
  return text
end

-- "my cards are off": the sender stops counting as someone who runs LOLA until it says hello again
function Protocol.Bye()
  return "B"
end

-- the group's disenchanter, from the leader; nil ends it. A name may hold spaces: it is the rest of the line.
function Protocol.Disenchanter(name)
  return "E " .. (name or "-")
end

-- the price keeper's word on a roll: are the materials worth more than a vendor pays for the item?
function Protocol.Verdict(roll, worth)
  return ("V %s %d"):format(roll, worth and 1 or 0)
end

function Protocol.Choice(roll, choice)
  assert(LETTER[choice], "unknown choice")
  return ("C %s %s"):format(roll, LETTER[choice])
end

-- choices: { { roll, choice }, ... }; nil when there is nothing to tell
function Protocol.Sync(choices)
  if #choices == 0 then
    return nil
  end
  local parts = { "S" }
  for _, c in ipairs(choices) do
    parts[#parts + 1] = c[1]
    parts[#parts + 1] = LETTER[c[2]]
  end
  return table.concat(parts, " ")
end

-- A received message as a table, or nil for anything malformed (another addon's text, a newer client's message):
--   { type = "hello", protocol = 1, version = "0.1.0", ame = true, enchanting = 300 }
--   { type = "bye" }
--   { type = "disenchanter", name = "Anna" } (name nil: nobody)
--   { type = "verdict", roll = "12", worth = true }
--   { type = "choice", roll = "12:3", choice = "os" }
--   { type = "sync", choices = { { roll = "12:3", choice = "ms" }, ... } }
function Protocol.Decode(text)
  if type(text) ~= "string" then
    return nil
  end
  local named = text:match("^E (.+)$")
  if named then
    return { type = "disenchanter", name = named ~= "-" and named or nil }
  end
  local words = {}
  for word in text:gmatch("%S+") do
    words[#words + 1] = word
  end
  local kind = words[1]
  if kind == "B" and #words == 1 then
    return { type = "bye" }
  elseif kind == "H" and #words >= 3 then
    local protocol = tonumber(words[2])
    if protocol and protocol == math.floor(protocol) and protocol > 0 then
      local hello = { type = "hello", protocol = protocol, version = words[3] }
      for i = 4, #words do
        hello.ame = hello.ame or words[i] == "A" or nil
        hello.enchanting = hello.enchanting or tonumber(words[i]:match("^E(%d+)$"))
      end
      return hello
    end
  elseif kind == "V" and #words == 3 then
    if words[2]:find(ROLL) and (words[3] == "1" or words[3] == "0") then
      return { type = "verdict", roll = words[2], worth = words[3] == "1" }
    end
  elseif kind == "C" and #words == 3 then
    if words[2]:find(ROLL) and CHOICE[words[3]] then
      return { type = "choice", roll = words[2], choice = CHOICE[words[3]] }
    end
  elseif kind == "S" and #words >= 3 and #words % 2 == 1 then
    local choices = {}
    for i = 2, #words, 2 do
      if not (words[i]:find(ROLL) and CHOICE[words[i + 1]]) then
        return nil
      end
      choices[#choices + 1] = { roll = words[i], choice = CHOICE[words[i + 1]] }
    end
    return { type = "sync", choices = choices }
  end
  return nil
end

-- where a group message goes
function Protocol.Channel(inRaid, inInstanceGroup)
  if inInstanceGroup then
    return "INSTANCE_CHAT"
  end
  return inRaid and "RAID" or "PARTY"
end

-- "0.10.2" against "0.9": 1 when a is newer, -1 when older, 0 when the same (missing parts count as 0)
function Protocol.CompareVersions(a, b)
  local function parts(v)
    local out = {}
    for n in tostring(v):gmatch("%d+") do
      out[#out + 1] = tonumber(n)
    end
    return out
  end
  local pa, pb = parts(a), parts(b)
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then
      return x > y and 1 or -1
    end
  end
  return 0
end

-- The group members who have said hello: name -> { protocol, version }.
local Peers = {}
Peers.__index = Peers

function Protocol.NewPeers()
  return setmetatable({ list = {} }, Peers)
end

function Peers:Hello(name, protocol, version, ame, enchanting)
  self.list[name] = { protocol = protocol, version = version, ame = ame, enchanting = enchanting }
end

-- they said goodbye: their cards are off
function Peers:Bye(name)
  self.list[name] = nil
end

-- forget everyone who is no longer in the group. roster: name -> true
function Peers:Keep(roster)
  for name in pairs(self.list) do
    if not roster[name] then
      self.list[name] = nil
    end
  end
end

-- name -> protocol number, for Decide.Offered
function Peers:Protocols()
  local out = {}
  for name, peer in pairs(self.list) do
    out[name] = peer.protocol
  end
  return out
end

-- whether anyone runs a newer LOLA than ours
function Peers:Newer(version)
  for _, peer in pairs(self.list) do
    if Protocol.CompareVersions(peer.version, version) > 0 then
      return true
    end
  end
  return false
end
