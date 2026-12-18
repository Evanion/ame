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
--   /kprobe report   prints every result. They are saved in KittedProbeDB (WTF\...\SavedVariables).
-- Every original is saved before anything is written.
local PREFIX = "KittedProbe"
local MARK_NOTE = "KPROBE"
local MARK_INFO = "[GP]probe[/GP]"

KittedProbeDB = KittedProbeDB or {}

local frame = CreateFrame("Frame")
local pending -- the step waiting for the guild roster to update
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

-- myIndex() -> the player's index in the guild roster and their officer note
local function myIndex()
  local me = UnitName("player")
  for i = 1, (GetNumGuildMembers() or 0) do
    local name, _, _, _, _, _, _, officerNote = GetGuildRosterInfo(i)
    if name and (name == me or name:match("^([^-]+)") == me) then
      return i, officerNote or ""
    end
  end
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

-- officer note ---------------------------------------------------------------------------------------------------

local function noteStart()
  if not IsInGuild() then
    return result("officer note", false, "not in a guild")
  end
  if not GuildRosterSetOfficerNote then
    return result("officer note", false, "GuildRosterSetOfficerNote is missing")
  end
  if not canEditNote() then
    return result("officer note", false, "your rank cannot edit officer notes")
  end
  local index, note = myIndex()
  if not index then
    roster()
    pending = "noteStart"
    return print("|cff4fb477Kitted Probe|r reading the guild roster, a moment...")
  end
  db().noteBackup = note
  local test = (MARK_NOTE .. " " .. date("%H%M%S")):sub(1, 31)
  db().noteTest = test
  local ok, err = pcall(GuildRosterSetOfficerNote, index, test)
  if not ok then
    return result("officer note", false, "writing failed: " .. tostring(err))
  end
  pending = "noteCheck"
  C_Timer.After(1, roster)
end

local function noteCheck()
  local index, note = myIndex()
  local test = db().noteTest
  local ok = index and note == test
  result("officer note", ok, ok and "wrote and read back " .. test or ("read back " .. tostring(note)))
  if index then
    pcall(GuildRosterSetOfficerNote, index, db().noteBackup or "")
    pending = "noteRestored"
    C_Timer.After(1, roster)
  end
end

local function noteRestored()
  local _, note = myIndex()
  local ok = note == (db().noteBackup or "")
  result("officer note restored", ok, ok and "your note is as it was" or "type /kprobe restore")
  if ok then
    db().noteBackup = nil
  end
end

-- guild info ------------------------------------------------------------------------------------------------------

local function infoStart()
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
  local test = text .. (text ~= "" and "\n" or "") .. MARK_INFO
  db().infoLength = #text
  local ok, err = pcall(SetGuildInfoText, test)
  if not ok then
    return result("guild info", false, "writing failed: " .. tostring(err))
  end
  pending = "infoCheck"
  C_Timer.After(2, roster)
end

local function infoCheck()
  local text = GetGuildInfoText() or ""
  local ok = text:find(MARK_INFO, 1, true) ~= nil
  result(
    "guild info",
    ok,
    ("%s; your text is %d characters, so about %d are left"):format(
      ok and "wrote and read back the test line" or "the test line is not there",
      db().infoLength or 0,
      500 - (db().infoLength or 0)
    )
  )
  pcall(SetGuildInfoText, db().infoBackup or "")
  pending = "infoRestored"
  C_Timer.After(2, roster)
end

local function infoRestored()
  local ok = (GetGuildInfoText() or "") == (db().infoBackup or "")
  result("guild info restored", ok, ok and "guild info is as it was" or "type /kprobe restore")
  if ok then
    db().infoBackup = nil
  end
end

local function restore()
  local done = false
  if db().noteBackup then
    local index = myIndex()
    if index then
      pcall(GuildRosterSetOfficerNote, index, db().noteBackup)
      pending = "noteRestored"
      done = true
    end
  end
  if db().infoBackup and SetGuildInfoText then
    pcall(SetGuildInfoText, db().infoBackup)
    C_Timer.After(2, infoRestored)
    done = true
  end
  if done then
    C_Timer.After(1, roster)
  else
    print("|cff4fb477Kitted Probe|r nothing to restore")
  end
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

local STEPS = {
  noteStart = noteStart,
  noteCheck = noteCheck,
  noteRestored = noteRestored,
  infoCheck = infoCheck,
  infoRestored = infoRestored,
}

frame:RegisterEvent("GUILD_ROSTER_UPDATE")
frame:RegisterEvent("CHAT_MSG_ADDON")
for _, e in ipairs(CHAT) do
  frame:RegisterEvent(e)
end
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "GUILD_ROSTER_UPDATE" then
    local step = pending and STEPS[pending]
    if step then
      pending = nil
      step()
    end
  elseif event == "CHAT_MSG_ADDON" then
    onAddon(...)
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
  if cmd == "note" then
    noteStart()
  elseif cmd == "info" then
    infoStart()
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
  elseif cmd == "report" then
    report()
  else
    print("|cff4fb477Kitted Probe|r /kprobe note | info | chat | addon | restore | report")
  end
end
