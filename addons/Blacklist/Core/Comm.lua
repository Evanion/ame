-- The sync engine (Core/Sync.lua) in game: the guild's addon channel under Blacklist's own prefix.
local _, ns = ...
local List, P, Sync = ns.List, ns.Protocol, ns.Sync

local SUCCESS = 0 -- Enum.SendAddonMessageResult.Success

local Comm = {}
ns.Comm = Comm

function Comm.Send(text)
  if not (IsInGuild and IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage) then
    return false
  end
  local ok, result = pcall(C_ChatInfo.SendAddonMessage, P.PREFIX, text, "GUILD")
  return ok and (result == true or result == SUCCESS)
end

ns.sync = Sync.New({
  list = function()
    return ns.Guild:List()
  end,
  send = Comm.Send,
  now = function()
    return GetTime()
  end,
  clock = ns.Now,
  after = ns.After,
  random = math.random,
  isMe = function(sender)
    return List.Key(sender, ns.Realm()) == List.Key(ns.Me(), ns.Realm())
  end,
  version = ns.Version(),
  allowed = function(old, e)
    return List.Allowed(old, e, function(who)
      return ns.Guild:IsOfficer(who)
    end, ns.Realm())
  end,
  changed = function(key, e, old)
    ns.Guild:Arrived(key, e, old)
  end,
})

ns.On("PLAYER_LOGIN", function()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(P.PREFIX)
  end
  ns.sync.o.version = ns.Version()
  ns.sync:Start()
end)

ns.On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
  if prefix ~= P.PREFIX or channel ~= "GUILD" then
    return
  end
  local before = ns.sync:Peers()
  local ok, err = pcall(ns.sync.OnMessage, ns.sync, text, sender)
  if not ok then
    Comm.lastError = tostring(err)
  end
  if ns.sync:Peers() ~= before then
    ns.Fire("BLACKLIST_CHANGED") -- the status row counts who runs Blacklist
  end
end)
