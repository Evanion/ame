-- Blocking the listed players (docs/spec.md, "Blocking"): their chat hidden, their invites declined, their trades
-- and duels cancelled, and the group told why when one is in your party or raid.
local _, ns = ...
local L = ns.L
local List, P = ns.List, ns.Protocol

local Filter = { warned = {}, claimed = {}, said = {} }
ns.Filter = Filter

Filter.CHAT = {
  "CHAT_MSG_WHISPER",
  "CHAT_MSG_SAY",
  "CHAT_MSG_YELL",
  "CHAT_MSG_EMOTE",
  "CHAT_MSG_TEXT_EMOTE",
  "CHAT_MSG_CHANNEL",
}
Filter.SAY_EVERY = 10 -- seconds: one chat line per player per kind, however often they try
Filter.TELL_DELAY = 2.5 -- the group is told after a random 0.5..3 s, by whoever is first

local function setting(key)
  return ns.db and ns.db.settings[key]
end

local function secret(v)
  local is = _G.issecretvalue
  return is and is(v) or false
end

local function blocked(name)
  if type(name) ~= "string" or secret(name) then
    return nil
  end
  return ns.Guild:Blocked(name)
end

local function white(text)
  return "|cffffffff" .. text .. "|r"
end

local function dim(text)
  return "|cff9a9fa8" .. text .. "|r"
end

local function say(kind, e, text)
  local now = GetTime and GetTime() or 0
  local id = kind .. ":" .. e.name
  if Filter.said[id] and now - Filter.said[id] < Filter.SAY_EVERY then
    return
  end
  Filter.said[id] = now
  ns.Print(text:format(white(e.name)) .. (e.note ~= "" and (" " .. dim("(" .. e.note .. ")")) or ""))
end

local function hide(popup)
  if StaticPopup_Hide then
    StaticPopup_Hide(popup)
    ns.After(0, function() -- the game may show it after our handler ran
      StaticPopup_Hide(popup)
    end)
  end
end

-- the chat filter: true hides the message. The game does not call it when the sender is hidden from addons
-- (dungeons, raids, battlegrounds), so chat is not filtered there.
function Filter.Chat(_, _, _, sender)
  if setting("chat") and blocked(sender) then
    return true
  end
  return false
end

function Filter.Invite(name)
  local e = setting("invites") and blocked(name)
  if e and DeclineGroup then
    DeclineGroup()
    hide("PARTY_INVITE")
    say("invite", e, L["declined a group invite from %s"])
  end
end

function Filter.Duel(name)
  local e = setting("trade") and blocked(name)
  if e and CancelDuel then
    CancelDuel()
    hide("DUEL_REQUESTED")
    say("duel", e, L["declined a duel with %s"])
  end
end

function Filter.TradeRequest(name)
  local e = setting("trade") and blocked(name)
  if e and CancelTrade then
    CancelTrade()
    hide("TRADE")
    say("trade", e, L["cancelled a trade with %s"])
  end
end

-- a trade window that opened without a request first
function Filter.TradeShow()
  local name = (GetUnitName and GetUnitName("NPC", true)) or (UnitName and UnitName("NPC"))
  local e = setting("trade") and blocked(name)
  if e then
    local close = CloseTrade or CancelTrade
    if close then
      close()
      say("trade", e, L["cancelled a trade with %s"])
    end
  end
end

-- ------------------------------------------------------------------------------------------------ in a group

local function groupChannel()
  if IsInRaid and IsInRaid() then
    return "RAID"
  end
  return "PARTY"
end

-- what the group is told: one line of party or raid chat
function Filter.TellText(e, guild)
  local text = L["[Blacklist] %s is on the blacklist of <%s>: %s"]:format(
    e.name,
    guild or "?",
    e.note ~= "" and e.note or L["no reason given"]
  )
  local tail = L[" (added by %s, %s)"]:format(e.by, date("%Y-%m-%d", e.at))
  if #text + #tail <= 255 then
    text = text .. tail
  end
  return text:sub(1, 255)
end

local function sendChat(text, channel)
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or _G.SendChatMessage
  if not send then
    return false
  end
  return (pcall(send, text, channel))
end

-- Tell the group, unless another member with Blacklist did: each waits a random moment, and the first says "mine"
-- on the group's addon channel before posting.
local function tell(e, key)
  ns.After(0.5 + math.random() * Filter.TELL_DELAY, function()
    if Filter.claimed[key] or not (IsInGroup and IsInGroup()) or not ns.Guild:Blocked(e.name) then
      return
    end
    Filter.claimed[key] = true
    local channel = groupChannel()
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
      pcall(C_ChatInfo.SendAddonMessage, P.PREFIX, "1|W|" .. key, channel)
    end
    if not sendChat(Filter.TellText(e, ns.Guild.Name()), channel) then
      ns.Print(("|cffffcc33" .. L["%s is in your group."] .. "|r "):format(e.name) .. dim(e.note))
    end
  end)
end

-- another member's "mine" for a listed player in this group
function Filter.Claim(text, channel, sender)
  local key = (channel == "PARTY" or channel == "RAID") and type(text) == "string" and text:match("^1|W|(.+)$")
  if key and List.Key(sender, ns.Realm()) ~= List.Key(ns.Me(), ns.Realm()) then
    Filter.claimed[key] = true
  end
end

local function units()
  local out = {}
  if IsInRaid and IsInRaid() then
    for i = 1, GetNumGroupMembers() or 0 do
      out[#out + 1] = "raid" .. i
    end
  else
    for i = 1, 4 do
      out[#out + 1] = "party" .. i
    end
  end
  return out
end

function Filter.Group()
  if not (IsInGroup and IsInGroup()) then
    Filter.warned, Filter.claimed = {}, {}
    return
  end
  if not (setting("warn") or setting("tell")) then
    return
  end
  for _, unit in ipairs(units()) do
    local name = UnitExists and UnitExists(unit) and GetUnitName and GetUnitName(unit, true)
    local e, key = blocked(name)
    if e and not Filter.warned[key] then
      Filter.warned[key] = true
      if setting("tell") then
        tell(e, key)
      else
        ns.Print(
          ("|cffffcc33" .. L["%s is in your group."] .. "|r "):format(e.name)
            .. dim(("%s (%s, %s)"):format(e.note, e.by, date("%Y-%m-%d", e.at)))
        )
      end
    end
  end
end

ns.On("BLACKLIST_READY", function()
  local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or _G.ChatFrame_AddMessageEventFilter
  if add then
    for _, event in ipairs(Filter.CHAT) do
      add(event, Filter.Chat)
    end
  end
end)
ns.On("PARTY_INVITE_REQUEST", Filter.Invite)
ns.On("DUEL_REQUESTED", Filter.Duel)
ns.On("TRADE_REQUEST", Filter.TradeRequest)
ns.On("TRADE_SHOW", Filter.TradeShow)
ns.On("GROUP_ROSTER_UPDATE", Filter.Group)
ns.On("BLACKLIST_CHANGED", Filter.Group) -- someone in the group was just added
ns.On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
  if prefix == P.PREFIX then
    Filter.Claim(text, channel, sender)
  end
end)
