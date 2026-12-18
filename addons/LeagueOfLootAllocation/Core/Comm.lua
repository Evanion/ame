-- Talking to the other LOLA clients in the group: the hello that makes someone a peer, and the choices that let a
-- held Off spec resolve before the timer. The text of the messages is Core/Protocol.lua. docs/spec.md, "Messages".
local _, ns = ...
local P = ns.Protocol

local Comm = { peers = P.NewPeers(), lastHello = -1000, members = 0 }
ns.Comm = Comm

local HELLO_EVERY = 5 -- seconds: no more hellos than this, so two clients never answer each other in a loop
local SUCCESS = 0 -- Enum.SendAddonMessageResult.Success

function Comm.Version()
  local meta = C_AddOns and C_AddOns.GetAddOnMetadata
  return meta and meta("LeagueOfLootAllocation", "Version") or "0"
end

-- a name without its realm: the roll list and the message sender do not always agree on it
local function short(name)
  return (name:gsub("%-[^%-]+$", ""))
end

function Comm:IsMe(sender)
  local me = UnitName and UnitName("player")
  return sender == me or sender == ns.me or short(sender) == me or short(sender) == ns.me
end

function Comm:Send(text)
  if not text or not IsInGroup() then
    return false
  end
  local instance = LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
  local channel = P.Channel(IsInRaid(), instance)
  local ok, result = pcall(C_ChatInfo.SendAddonMessage, P.PREFIX, text, channel)
  local sent = ok and (result == true or result == SUCCESS)
  if not sent then
    ns.Log("send", ("%s to %s failed: %s"):format(text, channel, tostring(result)))
  end
  return sent
end

-- "I run LOLA", after a short random wait so a whole raid does not answer in the same instant
function Comm:Hello()
  if self.helloPending or not IsInGroup() then
    return
  end
  self.helloPending = true
  local wait = math.max(0, self.lastHello + HELLO_EVERY - GetTime())
  C_Timer.After(wait + 0.5 + math.random() * 1.5, function()
    self.helloPending = false
    self.lastHello = GetTime()
    self:Send(P.Hello(Comm.Version(), ns.CanPriceDisenchant(), Comm.Enchanting()))
  end)
end

local ENCHANTING = 333 -- the skill line

-- this character's Enchanting skill, or nil
function Comm.Enchanting()
  if not (GetProfessions and GetProfessionInfo) then
    return nil
  end
  for _, index in ipairs({ GetProfessions() }) do
    local _, _, skill, _, _, _, line = GetProfessionInfo(index)
    if line == ENCHANTING then
      return skill
    end
  end
  return nil
end

function Comm.Me()
  return ns.me or (UnitName and UnitName("player"))
end

-- the group members with Enchanting, you included: { { name, skill }, ... } by name
function Comm:Enchanters()
  local out = {}
  local mine = Comm.Enchanting()
  if mine then
    out[1] = { name = Comm.Me(), skill = mine }
  end
  for name, peer in pairs(self.peers.list) do
    if peer.enchanting then
      out[#out + 1] = { name = name, skill = peer.enchanting }
    end
  end
  table.sort(out, function(a, b)
    return a.name < b.name
  end)
  return out
end

-- Who prices disenchants for the group: the alphabetically first member whose client can (it has AME). One voice,
-- so two clients with different scans never disagree about a roll.
function Comm:Keeper()
  local first = ns.CanPriceDisenchant() and Comm.Me() or nil
  for name, peer in pairs(self.peers.list) do
    if peer.ame and (not first or name < first) then
      first = name
    end
  end
  return first
end

local function leads(sender)
  local raid, known = IsInRaid(), false
  for i = 1, GetNumGroupMembers() do
    local unit = (raid and "raid" or "party") .. i
    if UnitExists(unit) and UnitIsGroupLeader(unit) then
      known = true
      local name, full = UnitName(unit), GetUnitName and GetUnitName(unit, true)
      if sender == name or sender == full or short(sender) == name or sender:match("^%S+") == name then
        return true
      end
    end
  end
  -- you lead (the party units leave you out), or the leader's name is not readable: then nobody else's word counts
  return not known and not UnitIsGroupLeader("player")
end

-- the leader names the disenchanter (nil: nobody)
function Comm:Name(name)
  if not UnitIsGroupLeader("player") then
    ns.Say("only the group leader can name the disenchanter.")
    return false
  end
  self:SetDisenchanter(name)
  self:Send(P.Disenchanter(name))
  return true
end

function Comm:SetDisenchanter(name)
  if self.de == name then
    return
  end
  self.de = name
  ns.Say(name and (name .. " disenchants for the group.") or "nobody disenchants for the group now.")
  if ns.Rolls then
    ns.Rolls:Refresh()
  end
  if ns.Lists then
    ns.Lists:Update()
  end
end

-- name -> protocol number, under the sender's name with and without its realm
function Comm:Protocols()
  local out = {}
  for name, protocol in pairs(self.peers:Protocols()) do
    out[name] = protocol
    out[short(name)] = out[short(name)] or protocol
  end
  return out
end

function Comm:Receive(prefix, text, _, sender)
  if prefix ~= P.PREFIX or type(sender) ~= "string" then
    return
  end
  local msg = P.Decode(text)
  if not msg or self:IsMe(sender) then
    return
  end
  if msg.type == "hello" then
    self.peers:Hello(sender, msg.protocol, msg.version, msg.ame, msg.enchanting)
    if self.de and UnitIsGroupLeader("player") then
      self:Send(P.Disenchanter(self.de)) -- the newcomer learns who it is
    end
    if ns.Lists then
      ns.Lists:Update()
    end
    if not self.toldNewer and P.CompareVersions(msg.version, Comm.Version()) > 0 then
      self.toldNewer = true
      ns.Say(("a newer version is out (%s has %s)."):format(sender, msg.version))
    end
    -- answer, so someone who reloaded learns about us; not when we just said it
    if not self.helloPending and GetTime() - self.lastHello > HELLO_EVERY then
      self:Hello()
    end
    self:Send(P.Sync(ns.Rolls and ns.Rolls:Held() or {}))
  elseif msg.type == "disenchanter" then
    if leads(sender) then
      self:SetDisenchanter(msg.name)
    end
  elseif ns.Rolls then
    if msg.type == "verdict" then
      ns.Rolls:OnVerdict(sender, msg.roll, msg.worth)
    elseif msg.type == "choice" then
      ns.Rolls:OnChoice(sender, msg.roll, msg.choice)
    elseif msg.type == "sync" then
      for _, c in ipairs(msg.choices) do
        ns.Rolls:OnChoice(sender, c.roll, c.choice)
      end
    end
  end
end

function Comm:Roster()
  if not IsInGroup() then
    self.peers = P.NewPeers() -- you left: everyone is forgotten
    self.members = 0
    if self.de then
      self:SetDisenchanter(nil)
    end
    return
  end
  local members = GetNumGroupMembers()
  if members > self.members then
    self:Hello() -- someone joined (or you did)
  end
  self.members = members
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_ADDON" then
    Comm:Receive(...)
  elseif event == "PLAYER_LOGIN" then
    C_ChatInfo.RegisterAddonMessagePrefix(P.PREFIX)
  elseif event == "PLAYER_ENTERING_WORLD" then
    Comm.members = IsInGroup() and GetNumGroupMembers() or 0
    Comm:Hello()
  else
    Comm:Roster()
  end
end)
