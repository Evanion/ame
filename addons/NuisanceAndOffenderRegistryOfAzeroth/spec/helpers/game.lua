-- A small stand-in for the game, enough to load NORA's files and drive several clients at once: frames that
-- take any call, events, timers moved by hand, a guild with ranks, a group, the addon channel between the clients,
-- chat. One client is "in use" at a time: the globals answer for it.
local M = {}

local REALM = "Stormwind"

local function readToc(path)
  local files = {}
  for line in io.lines(path) do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then
      files[#files + 1] = (line:gsub("\\", "/"))
    end
  end
  return files
end

local function newObject()
  local o = { scripts = {}, shown = true, w = 100, h = 20, text = "" }
  local methods = {
    SetScript = function(self, name, fn)
      self.scripts[name] = fn
    end,
    HookScript = function(self, name, fn)
      local old = self.scripts[name]
      self.scripts[name] = function(...)
        if old then
          old(...)
        end
        fn(...)
      end
    end,
    RegisterEvent = function(self, e)
      local c = self.client
      c.listeners[e] = c.listeners[e] or {}
      c.listeners[e][self] = true
    end,
    Show = function(self)
      self.shown = true
    end,
    Hide = function(self)
      self.shown = false
    end,
    SetShown = function(self, v)
      self.shown = not not v
    end,
    IsShown = function(self)
      return self.shown
    end,
    SetSize = function(self, w, h)
      self.w, self.h = w, h
    end,
    SetWidth = function(self, w)
      self.w = w
    end,
    SetHeight = function(self, h)
      self.h = h
    end,
    GetWidth = function(self)
      return self.w
    end,
    GetHeight = function(self)
      return self.h
    end,
    SetText = function(self, t)
      self.text = t
    end,
    GetText = function(self)
      return self.text
    end,
    GetStringWidth = function(self)
      return #tostring(self.text or "") * 6
    end,
    GetParent = function(self)
      return self.parent
    end,
    SetParent = function(self, p)
      self.parent = p
    end,
    HasFocus = function()
      return false
    end,
    IsMovable = function()
      return true
    end,
    GetPoint = function()
      return "CENTER", nil, "CENTER", 0, 0
    end,
    CreateFontString = function(self)
      local fs = newObject()
      fs.parent, fs.client = self, self.client
      return fs
    end,
    CreateTexture = function(self)
      local t = newObject()
      t.parent, t.client = self, self.client
      return t
    end,
  }
  return setmetatable(o, {
    __index = function(_, key)
      return methods[key] or function() end
    end,
  })
end

local function strip(text)
  return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- opts: roster = { { "Name", rankIndex }, ... }, info = the guild information text
function M.setup(opts)
  opts = opts or {}
  M.now, M.clients, M.cur, M.pending = 0, {}, nil, {}
  M.roster = opts.roster or {}
  M.info = opts.info or ""
  M.guild = "Stormwind Trading Company"
  M.group = {} -- names in the group
  M.groupChat = {} -- { sender, text, channel }
  M.wire = {} -- every addon message sent

  _G.CreateFrame = function(_, name, parent)
    local f = newObject()
    f.parent, f.client = parent, M.cur
    if name then
      _G[name] = f
    end
    return f
  end
  _G.UIParent = newObject()
  _G.GameTooltip = newObject()
  _G.DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, text)
      table.insert(M.cur.chat, strip(text))
    end,
  }
  _G.UISpecialFrames = {}
  _G.SlashCmdList = {}
  _G.date = os.date
  _G.GetLocale = function()
    return "enUS"
  end
  _G.GetTime = function()
    return M.now
  end
  _G.GetServerTime = function()
    return 1800000000 + math.floor(M.now)
  end
  _G.C_Timer = {
    After = function(seconds, fn)
      M.seq = (M.seq or 0) + 1
      table.insert(M.cur.timers, { at = M.now + seconds, seq = M.seq, fn = fn })
    end,
  }
  _G.C_AddOns = {
    GetAddOnMetadata = function()
      return "0.1.0"
    end,
  }
  _G.UnitName = function(unit)
    if unit == "player" then
      return M.cur.name
    elseif unit == "NPC" then
      return M.cur.trader
    end
  end
  _G.GetRealmName = function()
    return REALM
  end
  _G.GetNormalizedRealmName = _G.GetRealmName
  _G.InCombatLockdown = function()
    return false
  end
  _G.IsInInstance = function()
    return false, "none"
  end

  -- the guild
  local function rankOf(name)
    for _, m in ipairs(M.roster) do
      if m[1] == name then
        return m[2]
      end
    end
  end
  _G.IsInGuild = function()
    return M.cur.guild ~= nil
  end
  _G.GetGuildInfo = function()
    if M.cur.guild then
      return M.cur.guild, "Rank", rankOf(M.cur.name) or 9, nil
    end
  end
  _G.GetNumGuildMembers = function()
    return M.cur.guild and #M.roster or 0
  end
  _G.GetGuildRosterInfo = function(i)
    local m = M.roster[i]
    if m then
      return m[1] .. "-" .. REALM, "Rank", m[2]
    end
  end
  _G.GuildControlGetRankName = function(i)
    return ({ "Guild Master", "Officer", "Veteran", "Member" })[i]
  end
  _G.C_GuildInfo = {
    GuildRoster = function() end,
    GetInfoText = function()
      return M.info
    end,
  }

  -- the group
  local function others()
    local out = {}
    for _, name in ipairs(M.group) do
      if name ~= M.cur.name then
        out[#out + 1] = name
      end
    end
    return out
  end
  local function grouped()
    for _, name in ipairs(M.group) do
      if name == M.cur.name then
        return #M.group > 1
      end
    end
    return false
  end
  _G.IsInGroup = grouped
  _G.IsInRaid = function()
    return false
  end
  _G.GetNumGroupMembers = function()
    return grouped() and #M.group or 0
  end
  _G.UnitExists = function(unit)
    local i = tonumber(unit:match("^party(%d)$"))
    return grouped() and i ~= nil and others()[i] ~= nil
  end
  _G.GetUnitName = function(unit)
    if unit == "NPC" then
      return M.cur.trader
    end
    local i = tonumber(unit:match("^party(%d)$"))
    return i and others()[i]
  end

  -- messages
  _G.C_ChatInfo = {
    RegisterAddonMessagePrefix = function(prefix)
      M.cur.prefixes[prefix] = true
    end,
    SendAddonMessage = function(prefix, text, channel)
      assert(#text <= 255, "addon message too long")
      local msg = { prefix = prefix, text = text, channel = channel, sender = M.cur }
      table.insert(M.wire, msg)
      table.insert(M.pending, msg)
      return 0
    end,
    SendChatMessage = function(text, channel)
      assert(#text <= 255, "chat message too long")
      table.insert(M.groupChat, { sender = M.cur.name, text = text, channel = channel })
    end,
  }
  _G.ChatFrameUtil = {
    AddMessageEventFilter = function(event, fn)
      M.cur.filters[event] = fn
    end,
  }
  local function call(name)
    return function(...)
      table.insert(M.cur.calls, { name, ... })
    end
  end
  _G.DeclineGroup = call("DeclineGroup")
  _G.CancelDuel = call("CancelDuel")
  _G.CancelTrade = call("CancelTrade")
  _G.CloseTrade = call("CloseTrade")
  _G.StaticPopup_Hide = call("StaticPopup_Hide")
  _G.GetCurrentKeyBoardFocus = function() end
  _G.Menu = {
    ModifyMenu = function(tag, fn)
      M.cur.menus[tag] = fn
    end,
  }
end

function M.use(client)
  if M.cur then
    M.cur.db = _G.NORA_DB
  end
  M.cur = client
  _G.NORA_DB = client.db
  return client
end

-- fire an event on the client in use
function M.fire(event, ...)
  local client = M.cur
  local frames = {}
  for frame in pairs(client.listeners[event] or {}) do
    frames[#frames + 1] = frame
  end
  for _, frame in ipairs(frames) do
    local fn = frame.scripts.OnEvent
    if fn then
      fn(frame, event, ...)
    end
  end
end

local function sameGroup(a, b)
  local ina, inb = false, false
  for _, name in ipairs(M.group) do
    ina = ina or name == a.name
    inb = inb or name == b.name
  end
  return ina and inb
end

-- hand the addon messages sent so far to the clients that would hear them (the sender too, as in the game)
function M.deliver()
  local back = M.cur
  while #M.pending > 0 do
    local msg = table.remove(M.pending, 1)
    for _, client in ipairs(M.clients) do
      local hears = client.online and client.prefixes[msg.prefix]
      if msg.channel == "GUILD" then
        hears = hears and client.guild ~= nil and client.guild == msg.sender.guild
      else
        hears = hears and sameGroup(client, msg.sender)
      end
      if hears then
        M.use(client)
        M.fire("CHAT_MSG_ADDON", msg.prefix, msg.text, msg.channel, msg.sender.name .. "-" .. REALM)
      end
    end
  end
  if back then
    M.use(back)
  end
end

-- move time on, running every client's timers in order and delivering what they send
function M.advance(seconds)
  local back = M.cur
  local stop = M.now + seconds
  M.deliver()
  while true do
    local best, owner, index
    for _, client in ipairs(M.clients) do
      for i, t in ipairs(client.timers) do
        if t.at <= stop and (not best or t.at < best.at or (t.at == best.at and t.seq < best.seq)) then
          best, owner, index = t, client, i
        end
      end
    end
    if not best then
      break
    end
    table.remove(owner.timers, index)
    M.now = math.max(M.now, best.at)
    if owner.online then
      M.use(owner)
      best.fn()
    end
    M.deliver()
  end
  M.now = stop
  if back then
    M.use(back)
  end
end

-- a player logs in with NORA. opts.guild = false: not in a guild. opts.db: saved data from before.
function M.client(name, opts)
  opts = opts or {}
  local client = {
    name = name,
    online = true,
    guild = opts.guild ~= false and (opts.guild or M.guild) or nil,
    db = opts.db,
    listeners = {},
    timers = {},
    chat = {},
    calls = {},
    filters = {},
    menus = {},
    prefixes = {},
  }
  table.insert(M.clients, client)
  M.use(client)
  local ns = {}
  for _, path in ipairs(readToc("NuisanceAndOffenderRegistryOfAzeroth.toc")) do
    assert(loadfile(path))("NuisanceAndOffenderRegistryOfAzeroth", ns)
  end
  client.ns = ns
  M.fire("ADDON_LOADED", "NuisanceAndOffenderRegistryOfAzeroth")
  M.fire("PLAYER_LOGIN")
  M.fire("PLAYER_ENTERING_WORLD")
  M.fire("GUILD_ROSTER_UPDATE")
  return client
end

function M.logout(client)
  M.use(client)
  client.online = false
  return _G.NORA_DB
end

-- would this chat message be hidden on the client in use?
function M.hidden(event, text, sender)
  local fn = M.cur.filters[event]
  return fn ~= nil and fn(nil, event, text, sender) == true
end

function M.called(name)
  local n = 0
  for _, c in ipairs(M.cur.calls) do
    if c[1] == name then
      n = n + 1
    end
  end
  return n
end

return M
