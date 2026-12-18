-- Kitted Probe: a test, not part of Kitted (scripts/ is not packaged). It answers, on Forever's client, what the loot
-- council needs before it is built:
--   /kprobe note     can an addon write an officer note? Writes a test value into YOUR OWN officer note, reads it
--                    back, then puts your note back as it was.
--   /kprobe info     can an addon write guild info? Adds a [GP]...[/GP] test line, reads it back, then puts the
--                    guild info back exactly as it was.
--   /kprobe chat     listens to raid, party, say and whisper chat (on/off): does an addon see the text, in combat
--                    and out, in an instance and out? Type "!w probe" to test.
--   /kprobe addon    sends a test addon message to the guild, the group and yourself: does it arrive?
--   /kprobe restore  puts your officer note and the guild info back from the saved copy, if a test was cut off.
--   /kprobe note public  the same on your public note.
--   /kprobe info plain  the same with a plain word on the same line, no brackets or new line.
--   /kprobe api     lists which guild functions this client has.
--   /kprobe report   prints every result. They are saved in KittedProbeDB (WTF\...\SavedVariables).
-- Every original is saved before anything is written.
local PREFIX = "KittedProbe"
local MARK_NOTE = "KPROBE"
local MARK_INFO = "[GP]probe[/GP]"

KittedProbeDB = KittedProbeDB or {}

local frame = CreateFrame("Frame")
local listening = false

local function db()
  KittedProbeDB.results = KittedProbeDB.results or {}
  return KittedProbeDB
end

local function secret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function where()
  local inInstance, kind = IsInInstance()
  return ("%s%s, %s"):format(
    inInstance and "instance " or "world",
    inInstance and tostring(kind) or "",
    (InCombatLockdown() or UnitAffectingCombat("player")) and "in combat" or "out of combat"
  )
end

local function result(key, ok, detail)
  local line = ("%s: %s%s"):format(key, ok and "yes" or "NO", detail and (" (" .. detail .. ")") or "")
  db().results[key] = { ok = ok, detail = detail, at = date("%Y-%m-%d %H:%M:%S"), where = where() }
  print("|cff4fb477Kitted Probe|r " .. line)
end

local function roster()
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    C_GuildInfo.GuildRoster()
  elseif GuildRoster then
    GuildRoster()
  end
end

local notePublic = false -- /kprobe note public: test the public note instead

-- me() -> the player's roster index, GUID and officer note: matched by GUID, else by name with or without realm
local function me()
  local name, myGuid = UnitName("player"), UnitGUID("player")
  for i = 1, (GetNumGuildMembers() or 0) do
    local n, _, _, _, _, _, publicNote, officerNote, _, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
    if notePublic then
      officerNote = publicNote
    end
    local short = n and n:match("^([^%- ]+)")
    if (guid and guid == myGuid) or n == name or short == name then
      return i, guid or myGuid, officerNote or ""
    end
  end
end

-- roster dump, for when me() finds nothing
local function rosterInfo()
  local count = GetNumGuildMembers() or 0
  local n, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(1)
  return ("%d members; first %q, guid %s; you %q, guid %s"):format(
    count,
    tostring(n),
    tostring(guid),
    tostring(UnitName("player")),
    tostring(UnitGUID("player"))
  )
end

local function canEditNote()
  if C_GuildInfo and C_GuildInfo.CanEditOfficerNote then
    return C_GuildInfo.CanEditOfficerNote()
  end
  return CanEditOfficerNote and CanEditOfficerNote()
end

local function canEditInfo()
  if C_GuildInfo and C_GuildInfo.CanEditGuildInfo then
    return C_GuildInfo.CanEditGuildInfo()
  end
  return CanEditGuildInfo and CanEditGuildInfo()
end

-- setNote(index, guid, text) -> ok, how: the old roster call, or C_GuildInfo.SetNote(guid, text, isPublic)
local function setNote(index, guid, text)
  local old = notePublic and GuildRosterSetPublicNote or GuildRosterSetOfficerNote
  if old then
    local ok, err = pcall(old, index, text)
    return ok, "the roster call" .. (ok and "" or (": " .. tostring(err)))
  end
  if C_GuildInfo and C_GuildInfo.SetNote then
    local r = { pcall(C_GuildInfo.SetNote, guid, text, notePublic) }
    local back = {}
    for i = 2, #r do
      back[#back + 1] = tostring(r[i])
    end
    return r[1],
      ("C_GuildInfo.SetNote(guid, text, %s) returned %s"):format(
        tostring(notePublic),
        #back > 0 and table.concat(back, ", ") or "nothing"
      )
  end
  return false, "no function to set an officer note"
end

-- poll(test, done): asks for the roster every 2 seconds, up to 15, until test() is true; done(ok, seconds)
local function poll(test, done)
  local t = 0
  local function step()
    if test() then
      return done(true, t)
    end
    if t >= 15 then
      return done(false, t)
    end
    t = t + 2
    roster()
    C_Timer.After(2, step)
  end
  roster()
  C_Timer.After(1, step)
end

-- officer note ---------------------------------------------------------------------------------------------------

local function noteRestore(index, guid)
  setNote(index, guid, db().noteBackup or "")
  poll(function()
    local _, _, note = me()
    return note == (db().noteBackup or "")
  end, function(ok)
    result(
      (notePublic and "public" or "officer") .. " note restored",
      ok,
      ok and "your note is as it was" or "type /kprobe restore"
    )
    if ok then
      db().noteBackup = nil
    end
  end)
end

local function noteStart(variant)
  notePublic = variant == "public"
  if not IsInGuild() then
    return result("officer note", false, "not in a guild")
  end
  if not canEditNote() then
    return result("officer note", false, "your rank cannot edit officer notes")
  end
  local index, guid, note = me()
  if not index then
    roster()
    return result("officer note", false, "you are not in the roster read: " .. rosterInfo())
  end
  db().noteBackup = note
  local test = (MARK_NOTE .. " " .. date("%H%M%S")):sub(1, 31)
  local ok, how = setNote(index, guid, test)
  if not ok then
    return result("officer note", false, how)
  end
  poll(function()
    local _, _, now = me()
    return now == test
  end, function(found, secs)
    result(
      notePublic and "public note" or "officer note",
      found,
      found and ("wrote and read back %s after %ds, via %s"):format(test, secs, how)
        or ("not read back after %ds, via %s"):format(secs, how)
    )
    noteRestore(index, guid)
  end)
end

-- guild info ------------------------------------------------------------------------------------------------------

local function infoRestore()
  pcall(SetGuildInfoText, db().infoBackup or "")
  poll(function()
    return (GetGuildInfoText() or "") == (db().infoBackup or "")
  end, function(ok)
    result("guild info restored", ok, ok and "guild info is as it was" or "type /kprobe restore")
    if ok then
      db().infoBackup = nil
    end
  end)
end

local function infoStart(variant)
  if not IsInGuild() then
    return result("guild info", false, "not in a guild")
  end
  if not SetGuildInfoText then
    return result("guild info", false, "SetGuildInfoText is missing")
  end
  if not canEditInfo() then
    return result("guild info", false, "your rank cannot edit guild info")
  end
  local text = GetGuildInfoText() or ""
  db().infoBackup = text
  local mark = variant == "plain" and "kprobe" or MARK_INFO
  local new = variant == "plain" and (text .. " " .. mark) or (text .. (text ~= "" and "\n" or "") .. mark)
  local ok, err = pcall(SetGuildInfoText, new)
  if not ok then
    return result("guild info", false, "writing failed: " .. tostring(err))
  end
  poll(function()
    return (GetGuildInfoText() or ""):find(mark, 1, true) ~= nil
  end, function(found, secs)
    result(
      "guild info" .. (variant == "plain" and " (plain text)" or ""),
      found,
      ("%s after %ds; your text is %d characters"):format(
        found and "wrote and read back the test line" or "the test line is not there",
        secs,
        #text
      )
    )
    infoRestore()
  end)
end

local function restore()
  local done = false
  if db().noteBackup then
    local index, guid = me()
    if index then
      noteRestore(index, guid)
      done = true
    end
  end
  if db().infoBackup and SetGuildInfoText then
    infoRestore()
    done = true
  end
  if not done then
    print("|cff4fb477Kitted Probe|r nothing to restore")
  end
end

-- api: which guild functions this client has
local API = {
  "GuildRosterSetOfficerNote",
  "GuildRosterSetPublicNote",
  "C_GuildInfo.SetNote",
  "C_GuildInfo.CanEditOfficerNote",
  "C_GuildInfo.CanViewOfficerNote",
  "CanEditOfficerNote",
  "SetGuildInfoText",
  "GetGuildInfoText",
  "C_GuildInfo.CanEditGuildInfo",
  "CanEditGuildInfo",
  "C_GuildInfo.GuildRoster",
  "GuildRoster",
  "C_ChatInfo.SendAddonMessage",
}

local function api()
  local have, missing = {}, {}
  for _, name in ipairs(API) do
    local v = _G
    for part in name:gmatch("[^%.]+") do
      v = type(v) == "table" and v[part] or nil
    end
    table.insert(type(v) == "function" and have or missing, name)
  end
  result(
    "guild functions",
    #missing == 0,
    "has " .. table.concat(have, ", ") .. "; missing " .. table.concat(missing, ", ")
  )
end

-- chat and addon messages -----------------------------------------------------------------------------------------

local CHAT = {
  "CHAT_MSG_RAID",
  "CHAT_MSG_RAID_LEADER",
  "CHAT_MSG_RAID_WARNING",
  "CHAT_MSG_PARTY",
  "CHAT_MSG_PARTY_LEADER",
  "CHAT_MSG_SAY",
  "CHAT_MSG_WHISPER",
  "CHAT_MSG_GUILD",
}

local function onChat(event, text, sender)
  if not listening then
    return
  end
  local hidden = secret(text) or secret(sender)
  local seen = not hidden and type(text) == "string" and text:match("^!w") ~= nil
  local key = ("chat %s, %s"):format(event:gsub("CHAT_MSG_", ""):lower(), where())
  if hidden then
    result(key, false, "the text is hidden from addons (a secret value)")
  elseif seen then
    result(key, true, "read the command from " .. tostring(sender))
  end
end

local function sendAddon()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  end
  local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
  if not send then
    return result("addon messages", false, "C_ChatInfo.SendAddonMessage is missing")
  end
  local stamp = date("%H%M%S")
  db().addonSent = stamp
  if IsInGuild() then
    send(PREFIX, "guild " .. stamp, "GUILD")
  end
  if IsInRaid() then
    send(PREFIX, "raid " .. stamp, "RAID")
  elseif IsInGroup() then
    send(PREFIX, "party " .. stamp, "PARTY")
  end
  send(PREFIX, "whisper " .. stamp, "WHISPER", UnitName("player"))
  print("|cff4fb477Kitted Probe|r sent; results in a few seconds")
end

local function onAddon(prefix, text, channel, sender)
  if prefix ~= PREFIX then
    return
  end
  local hidden = secret(text)
  result(
    ("addon message %s, %s"):format(tostring(channel):lower(), where()),
    not hidden,
    hidden and "hidden (a secret value)" or ("got %q from %s"):format(text, tostring(sender))
  )
end

-- events ----------------------------------------------------------------------------------------------------------

frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
frame:RegisterEvent("ADDON_ACTION_BLOCKED")
for _, e in ipairs(CHAT) do
  frame:RegisterEvent(e)
end
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_ADDON" then
    onAddon(...)
  elseif event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
    local addon, func = ...
    if addon == "KittedProbe" then
      result("blocked call", false, ("%s: %s"):format(event, tostring(func)))
    end
  else
    onChat(event, ...)
  end
end)

local function report()
  local any = false
  for key, r in pairs(db().results) do
    any = true
    print(
      ("|cff4fb477Kitted Probe|r %s: %s%s, %s, %s"):format(
        key,
        r.ok and "yes" or "NO",
        r.detail and (" (" .. r.detail .. ")") or "",
        r.where,
        r.at
      )
    )
  end
  if not any then
    print("|cff4fb477Kitted Probe|r no results yet: /kprobe note, info, chat, addon")
  end
end

SLASH_KITTEDPROBE1 = "/kprobe"
SlashCmdList.KITTEDPROBE = function(msg)
  local cmd = (msg or ""):lower():match("^%s*(%S*)")
  local arg = (msg or ""):lower():match("^%s*%S+%s+(%S+)")
  if cmd == "note" then
    noteStart(arg)
  elseif cmd == "info" then
    infoStart(arg)
  elseif cmd == "chat" then
    listening = not listening
    print(
      "|cff4fb477Kitted Probe|r chat listening "
        .. (listening and "on: type !w probe in raid chat, say or a whisper" or "off")
    )
  elseif cmd == "addon" then
    sendAddon()
  elseif cmd == "restore" then
    restore()
  elseif cmd == "api" then
    api()
  elseif cmd == "report" then
    report()
  else
    print("|cff4fb477Kitted Probe|r /kprobe api | note | info | chat | addon | restore | report")
  end
end
