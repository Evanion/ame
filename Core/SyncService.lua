-- Guild sync glue: announces our full scans, requests ones we lack, serves requests, merges received scans.
-- Transport is injectable (default: AceComm-3.0 at BULK priority via ChatThrottleLib).
local _, ns = ...
local L = ns.L

local Sync = ns.Sync

local Service = {}
ns.SyncService = Service

Service.PREFIX = "AME1"
Service.ANNOUNCE_EVERY = 600 -- seconds
Service.FIRST_ANNOUNCE = 30 -- seconds after login
Service.REQUEST_COOLDOWN = 600
Service.MAX_REQUESTS_PER_ANNOUNCE = 4
Service.GONE_QUIET = 600 -- a player who went offline mid-transfer gets nothing for this long (unless heard from)
Service.SENT_RECENTLY = 600 -- "no player named X" counts as ours when we whispered X within this long

local function aceTransport()
  local AceComm = LibStub and LibStub("AceComm-3.0", true)
  if not AceComm then
    return nil
  end
  local t = {}
  AceComm:Embed(t)
  return {
    Register = function(_, prefix, handler)
      t:RegisterComm(prefix, function(_, msg, distribution, sender)
        handler(msg, distribution, sender)
      end)
    end,
    -- prio: ChatThrottleLib's. Price data is BULK; what a player waits for (a craft request) goes as NORMAL, which
    -- the library sends alongside the bulk queue instead of behind it
    Send = function(_, prefix, msg, distribution, target, prio)
      t:SendCommMessage(prefix, msg, distribution, target, prio or "BULK")
    end,
  }
end

-- The sync log, for /amedev sync and the report /amedev send whispers (debugging a player who gets nothing): the
-- last TRACE_MAX messages in and out - what, from or to whom, over what, and for one turned down, why. v2's blocks
-- (one a second, thousands in a catch-up) are only counted, per player.
Service.TRACE_MAX = 120

local function traceKind(msg)
  if type(msg) ~= "string" then
    return "?"
  end
  local proto, kind = msg:match("^(%d)|(%a)")
  return proto and (proto .. kind) or msg:sub(1, 6)
end

function Service:Trace(dir, msg, who, distribution, why)
  local kind = traceKind(msg)
  if kind == "2B" and not why then
    self.traceBlocks = self.traceBlocks or {}
    local k = dir .. ":" .. tostring(who or "guild")
    self.traceBlocks[k] = (self.traceBlocks[k] or 0) + 1
    return
  end
  local trace = self.trace or {}
  self.trace = trace
  trace[#trace + 1] = { t = GetServerTime(), dir = dir, kind = kind, who = who, via = distribution, why = why }
  if #trace > Service.TRACE_MAX then
    table.remove(trace, 1)
  end
end

-- Whispers to players who logged off: every queued chunk of a scan would bounce with "No player named X is currently
-- playing" in our chat. The transport remembers whom we whisper; that message for one of them drops the rest of the
-- queue to them (DropQueued), hides the message (ChatFilter), and pauses whispers to them until they're heard again.
function Service:WrapTransport(raw)
  self.sentTo, self.gone = {}, {}
  return {
    Register = function(_, ...)
      return raw:Register(...)
    end,
    Send = function(_, prefix, msg, distribution, target, prio)
      if distribution == "WHISPER" then
        local k = ns.Trust.Key(target)
        local gone = self.gone[k]
        if gone and GetTime() - gone < Service.GONE_QUIET then
          return -- logged off a moment ago: don't bounce more whispers
        end
        self.sentTo[k] = GetTime()
      end
      self:Trace("out", msg, target, distribution)
      return raw:Send(prefix, msg, distribution, target, prio)
    end,
  }
end

-- the player a "No player named X is currently playing" system message names, when we whispered them lately
function Service:NotFoundName(msg)
  local secret = _G.issecretvalue
  if type(msg) ~= "string" or (secret and secret(msg)) or not self.sentTo then
    return nil
  end
  self.notFound = self.notFound
    or ns.Trading.Pattern(_G.ERR_CHAT_PLAYER_NOT_FOUND_S, "No player named '%s' is currently playing.")
  local name = msg:match(self.notFound)
  local k = name and ns.Trust.Key(name)
  local sent = k and self.sentTo[k]
  if sent and GetTime() - sent < Service.SENT_RECENTLY then
    return name, k
  end
end

-- the system message, once (CHAT_MSG_SYSTEM): stop sending to that player
function Service:OnSystemMessage(msg)
  local name, k = self:NotFoundName(msg)
  if not name then
    return false
  end
  self.gone[k] = GetTime()
  self.stats.syncGone = (self.stats.syncGone or 0) + 1
  Service.DropQueued(_G.ChatThrottleLib, Service.PREFIX, k)
  return true
end

-- chat filter (runs once per chat frame): hide the bounce when it's about a player we were whispering
function Service:ChatFilter(msg)
  return self:NotFoundName(msg) ~= nil
end

-- Neutralise the whispers still queued to a player in ChatThrottleLib: they drain at once without being sent (the
-- queue is shared by all of AME's sync traffic, so removing them would be unsafe; a no-op send counts as sent).
local function noop() end
function Service.DropQueued(ctl, prefix, key)
  local dropped = 0
  for _, prio in pairs(ctl and ctl.Prio or {}) do
    local pipe = prio.ByName and prio.ByName[prefix]
    for _, m in ipairs(pipe or {}) do
      if m[3] == "WHISPER" and ns.Trust.Key(m[4]) == key and m.f ~= noop then
        m.f, m.nSize = noop, 1
        dropped = dropped + 1
      end
    end
  end
  return dropped
end

function Service:Init(AME, transport)
  self.AME = AME
  self.transport = transport or aceTransport()
  if self.transport then
    self.transport = self:WrapTransport(self.transport)
  end
  self.requested = {}
  self.requestedFrom = {}
  self.stats = AME_DB.stats
  AME_DB.sync = AME_DB.sync or {}
  self.trust = ns.Trust.New(AME_DB.sync)
  self:RefreshGuildBlocklist()
  if not self.transport then
    return false
  end
  self.transport:Register(Service.PREFIX, function(msg, distribution, sender)
    local ok, err = pcall(self.OnMessage, self, msg, distribution, sender)
    if not ok then
      self.stats.syncErrors = (self.stats.syncErrors or 0) + 1
      self.stats.lastSyncError = tostring(err)
    end
  end)
  self.enabled = true
  self:InitV2()
  return true
end

function Service:GuildActive()
  return self.enabled and ns.Settings:Get("syncGuild") and IsInGuild and IsInGuild()
end

function Service:TrustActive()
  return self.enabled and ns.Settings:Get("syncTrusted")
end

function Service:Active()
  return self:GuildActive() or self:TrustActive()
end

local function friendOnline(name)
  if not (C_FriendList and C_FriendList.GetFriendInfo) then
    return false
  end
  local ok, info = pcall(C_FriendList.GetFriendInfo, name)
  return ok and info and info.connected or false
end

-- add a trusted player and ask them to trust us back
function Service:AddTrusted(name)
  if self:IsMine(name) then
    return nil, ns.L["That's one of your characters: they already share AME's data"]
  end
  local e, why = self.trust:Add(name, GetServerTime())
  if e and self.enabled then
    self.transport:Send(Service.PREFIX, Sync.EncodeHello(self.AME:CurrentShard()), "WHISPER", e.name)
  end
  return e, why
end

function Service:Approve(name)
  local e = self.trust:Approve(name, GetServerTime())
  if e and self.enabled then
    self.transport:Send(Service.PREFIX, Sync.EncodeAccept(self.AME:CurrentShard()), "WHISPER", e.name)
    self:Announce()
  end
  return e
end

function Service:Decline(name)
  self.trust:Decline(name, GetServerTime())
end

function Service:RemoveTrusted(name)
  self.trust:Remove(name)
end

function Service:Block(name)
  if self:IsMine(name) then
    return nil
  end
  return self.trust:Block(name, GetServerTime())
end

function Service:Unblock(name)
  self.trust:Unblock(name)
end

-- The game blocks reading the guild information in combat and in instances (ADDON_ACTION_BLOCKED): wait for later.
local function guildInfoBlocked()
  if InCombatLockdown and InCombatLockdown() then
    return true
  end
  local inInstance, kind = false, nil
  if _G.IsInInstance then
    inInstance, kind = _G.IsInInstance()
  end
  return inInstance and kind ~= "none" or false
end

Service.GUILD_INFO_EVERY = 60 -- seconds between re-reads on roster updates (they fire whenever anyone logs on or off)

-- re-read the officers' blocklist from the guild information text; while the game won't allow it, once it does
-- (RetryGuildBlocklist, on leaving combat or an instance)
function Service:RefreshGuildBlocklist()
  if guildInfoBlocked() then
    self.guildInfoPending = true
    return
  end
  self.guildInfoPending = nil
  self.guildInfoAt = GetTime and GetTime() or 0
  local text = IsInGuild and IsInGuild() and GetGuildInfoText and GetGuildInfoText() or nil
  self.trust:SetGuildBlocklist(Sync.ParseBlocklist(text))
  self:Changed()
end

-- a guild roster update: re-read at most once a GUILD_INFO_EVERY; one inside it is done when it's up
function Service:GuildRosterChanged()
  local now = GetTime and GetTime() or 0
  local wait = self.guildInfoAt and self.guildInfoAt + Service.GUILD_INFO_EVERY - now or 0
  if wait <= 0 then
    self:RefreshGuildBlocklist()
  elseif not self.guildInfoTimer and C_Timer then
    self.guildInfoTimer = true
    C_Timer.After(wait, function()
      self.guildInfoTimer = nil
      self:RefreshGuildBlocklist()
    end)
  end
end

-- left combat or an instance: a re-read that had to wait
function Service:RetryGuildBlocklist()
  if self.guildInfoPending and self.trust then
    self:RefreshGuildBlocklist()
  end
end

function Service:Changed()
  ns.Events.Fire("SyncChanged", self)
end

-- a sender's character name: senders come as "Name", "Name-Realm", or (WoW Forever) "Name Suffix"
local function charName(sender)
  return type(sender) == "string" and sender:match("^%s*([^%-%s]+)") or nil
end
Service.CharName = charName

local function isMe(sender)
  local me, name = UnitName("player"), charName(sender)
  return me ~= nil and name ~= nil and name:lower() == me:lower()
end

-- one of my characters: this one, or another on this account (AME_DB.holdings: they share AME's saved data, so
-- there's nothing to swap with them, nor to block)
function Service:IsMine(name)
  if type(name) ~= "string" or name == "" then
    return false
  end
  if isMe(name) then
    return true
  end
  local short = charName(name):lower()
  for key in pairs(AME_DB and AME_DB.holdings or {}) do
    local char = key:match(":([^:]+)$")
    if char and char:lower() == short then
      return true
    end
  end
  return false
end

-- Announce the full scans we hold (our own and relayed ones) for every auction house of our market - faction AHs
-- and the goblin AH - so scans reach players who weren't online when they were made.
-- trusted players online who trust us back (they get whispers; guild members the guild broadcast)
function Service:TrustedTargets()
  local targets = {}
  if self:TrustActive() then
    for _, name in ipairs(self.trust:OnlineTargets(GetServerTime(), friendOnline)) do
      local e = self.trust.db.trusted[ns.Trust.Key(name)]
      if e and e.mutual then
        targets[#targets + 1] = name
      end
    end
  end
  return targets
end

Service.SYNC_NOW_EVERY = 60 -- seconds between Sync now clicks
Service.ANSWER_EVERY = 30 -- seconds between answers to Sync now queries (one click reaches the whole guild)

-- Sync now (Settings, Sharing): announce what we hold, and ask guild members and trusted players to announce what
-- they hold, so missing scans are fetched now instead of within the next ANNOUNCE_EVERY. Returns ok, or nil and why.
function Service:SyncNow()
  if not self:Active() then
    return nil, L["Sync is off: turn on guild or trusted sharing below"]
  end
  local t = GetServerTime()
  if self.syncNowAt and t - self.syncNowAt < Service.SYNC_NOW_EVERY then
    return nil, L["Just synced - try again in %d s"]:format(Service.SYNC_NOW_EVERY - (t - self.syncNowAt))
  end
  self.syncNowAt = t
  local shard = self.AME:CurrentShard()
  local msg = Sync.EncodeQuery(shard)
  if self:GuildActive() then
    self.transport:Send(Service.PREFIX, msg, "GUILD")
  end
  for _, name in ipairs(self:TrustedTargets()) do
    self.transport:Send(Service.PREFIX, msg, "WHISPER", name)
  end
  self.outcomesAt = nil -- our auction outcomes go out too
  self:Announce()
  return true
end

function Service:Announce()
  if not self:Active() or not self.AME:LoadHistory() then
    return
  end
  local realm = self.AME:MarketRealmName()
  local targets = self:TrustedTargets()
  local any = false
  -- on v2 the guild hears the v2 manifest; v1 announcements only while a v1-only player is around
  local v1Guild = self:GuildActive() and (not self.v2 or self:V1Around())
  for shard, data in pairs(self.AME.history.shards) do
    if ns.SplitShard(shard) == realm then
      local inventory = Sync.Inventory(data.raw or {}, Sync.MAX_ANNOUNCE)
      if #inventory > 0 then
        local msg = Sync.EncodeAnnounce(shard, inventory)
        if v1Guild then
          self.transport:Send(Service.PREFIX, msg, "GUILD")
        end
        for _, name in ipairs(targets) do
          self.transport:Send(Service.PREFIX, msg, "WHISPER", name)
        end
        any = true
      end
    end
  end
  if any then
    self.stats.syncAnnounced = (self.stats.syncAnnounced or 0) + 1
  end
  if self.v2 and self:GuildActive() then
    self.v2:Announce()
  end
  self:ShareVersion(targets)
  self:ShareWatchlists()
  self:ShareOutcomes(targets)
  self:ShareRecipes(targets)
  self:ShareSources(targets)
end

-- where recipe items are sold or drop (what this account saw at merchants and in loot), hourly or when it grew
function Service:ShareSources(targets)
  local rs = ns.RecipeSources
  if not (rs and AME_DB.recipeSources and next(AME_DB.recipeSources)) then
    return
  end
  local t = GetServerTime()
  if not rs.changed and self.sourcesAt and t - self.sourcesAt < Service.SHARE_RECIPES_EVERY then
    return
  end
  self.sourcesAt, rs.changed = t, false
  local msg = Sync.EncodeSources(self.AME:FactionShard(), t, rs.Encode(AME_DB.recipeSources))
  if self:GuildActive() then
    self.transport:Send(Service.PREFIX, msg, "GUILD")
  end
  for _, who in ipairs(targets or {}) do
    self.transport:Send(Service.PREFIX, msg, "WHISPER", who)
  end
end

Service.SHARE_RECIPES_EVERY = 3600 -- seconds: your recipes go out at most this often unless they changed

-- What your characters on this market can craft (Settings: Share my recipes), for guildmates' "who can make it".
function Service:ShareRecipes(targets)
  if not ns.Settings:Get("shareRecipes") or not ns.Crafters then
    return
  end
  local t = GetServerTime()
  local changed = ns.Professions and ns.Professions.changed
  if not changed and self.recipesAt and t - self.recipesAt < Service.SHARE_RECIPES_EVERY then
    return
  end
  self.recipesAt = t
  self.recipesSent = { chars = 0, guild = self:GuildActive() and true or false } -- for /amedev sync
  if ns.Professions then
    ns.Professions.changed = false
  end
  local shard = self.AME:FactionShard()
  for name, c in pairs(ns.Crafters.Mine()) do
    local body = ns.Crafters.Encode(c.profs, t)
    if body ~= "" then
      local msg = Sync.EncodeRecipes(shard, t, name, body)
      if self:GuildActive() then
        self.transport:Send(Service.PREFIX, msg, "GUILD")
      end
      for _, who in ipairs(targets or {}) do
        self.transport:Send(Service.PREFIX, msg, "WHISPER", who)
      end
      self.recipesSent.chars = self.recipesSent.chars + 1
    end
  end
end

-- Guildmates' Ask: whisper a player "please send me your recipes"
function Service:AskRecipes(who)
  self.transport:Send(Service.PREFIX, Sync.EncodeAskRecipes(self.AME:FactionShard()), "WHISPER", who)
end

-- The answer to an Ask, once you agreed: what your characters on this market can craft, whispered to that player
-- alone (whether or not Share my recipes is on)
function Service:SendRecipesTo(who)
  if not ns.Crafters then
    return 0
  end
  local t, shard, n = GetServerTime(), self.AME:FactionShard(), 0
  for name, c in pairs(ns.Crafters.Mine()) do
    local body = ns.Crafters.Encode(c.profs, t)
    if body ~= "" then
      self.transport:Send(Service.PREFIX, Sync.EncodeRecipes(shard, t, name, body), "WHISPER", who)
      n = n + 1
    end
  end
  return n
end

Service.SHARE_OUTCOMES_EVERY = 3600 -- seconds: your auction outcomes go out at most this often unless they changed

-- Your auction outcomes per item (sold / expired / cancelled, and what they taught your posting model), for every
-- auction house of your market: guildmates' sell-through and posting advice learn from everyone's listings.
-- targets: trusted players to whisper (guild members get the guild broadcast).
function Service:ShareOutcomes(targets)
  local posting = ns.Posting
  if not (posting and AME_DB.sellThrough) then
    return
  end
  local t = GetServerTime()
  if not posting.stChanged and self.outcomesAt and t - self.outcomesAt < Service.SHARE_OUTCOMES_EVERY then
    return
  end
  self.outcomesAt, posting.stChanged = t, false
  local realm = self.AME:MarketRealmName()
  for shard in pairs(AME_DB.sellThrough) do
    if ns.SplitShard(shard) == realm then
      local entries = posting:ShareEntries(shard)
      if #entries > 0 then
        local msg = Sync.EncodeOutcomes(shard, t, ns.SellThrough.EncodeItems(entries))
        if self:GuildActive() then
          self.transport:Send(Service.PREFIX, msg, "GUILD")
        end
        for _, name in ipairs(targets or {}) do
          self.transport:Send(Service.PREFIX, msg, "WHISPER", name)
        end
      end
    end
  end
end

-- a shared list changed: send soon (several quick changes go out once). removed: watchlist names no longer
-- shared; removedShopping: shopping list names no longer shared (they go out empty once)
function Service:QueueShare(removed, removedShopping)
  for _, name in ipairs(removed or {}) do
    self.pendingRemoved = self.pendingRemoved or {}
    self.pendingRemoved[#self.pendingRemoved + 1] = name
  end
  for _, name in ipairs(removedShopping or {}) do
    self.pendingRemovedShop = self.pendingRemovedShop or {}
    self.pendingRemovedShop[#self.pendingRemovedShop + 1] = name
  end
  if self.sharePending then
    return
  end
  self.sharePending = true
  C_Timer.After(3, function()
    self.sharePending = false
    local gone, goneShop = self.pendingRemoved, self.pendingRemovedShop
    self.pendingRemoved, self.pendingRemovedShop = nil, nil
    self:ShareWatchlists(gone, goneShop)
  end)
end

-- Send your shared watchlists and shopping lists to the guild; unshared/deleted names go out empty once so others
-- drop them.
function Service:ShareWatchlists(removed, removedShopping)
  if not self:GuildActive() or not self.AME.watch then
    return
  end
  local shard, t = self.AME:CurrentShard(), GetServerTime()
  for _, l in ipairs(self.AME.watch:SharedLists()) do
    self.transport:Send(Service.PREFIX, Sync.EncodeWatchlist(shard, l.name, t, l.ids), "GUILD")
  end
  for _, name in ipairs(removed or {}) do
    self.transport:Send(Service.PREFIX, Sync.EncodeWatchlist(shard, name, t, {}), "GUILD")
  end
  local shopping = self.AME.shopping
  for _, l in ipairs(shopping and shopping:SharedLists() or {}) do
    self.transport:Send(Service.PREFIX, Sync.EncodeShoppingList(shard, l.name, t, l.entries), "GUILD")
  end
  for _, name in ipairs(removedShopping or {}) do
    self.transport:Send(Service.PREFIX, Sync.EncodeShoppingList(shard, name, t, {}), "GUILD")
  end
end

local function sameRealm(shard)
  return shard and ns.SplitShard(shard) == ns.SyncService.AME:MarketRealmName()
end

-- Is a message over this channel from this sender acceptable?
--   GUILD: guild sync on.  WHISPER: hello/accept always (they only create requests), requests from anyone we'd
--   serve (guild members answer our guild announcements), announcements from trusted players, scans only when we
--   asked that sender for them.
function Service:Allowed(m, distribution, sender)
  if distribution == "GUILD" then
    return self:GuildActive()
  end
  if m.type == "hello" or m.type == "accept" then
    return self.enabled
  end
  if m.type == "watchlist" or m.type == "shopping" then
    return false -- guild only (handled above)
  end
  local trusted = self:TrustActive() and self.trust:IsTrusted(sender)
  if m.type == "craft" then
    -- craft requests: whispered between guild members, or with a trusted player
    local guild = self:GuildActive() and ns.CraftRequests and ns.CraftRequests.InGuild(sender)
    return (trusted or guild) and true or false
  end
  if m.type == "askRecipes" or m.type == "recipes" then
    -- asking for recipes, and the answer: whispered between guild members, or with a trusted player
    local guild = self:GuildActive() and ns.CraftRequests and ns.CraftRequests.InGuild(sender)
    return (trusted or guild) and true or false
  end
  if m.type == "request" then
    return trusted or self:GuildActive()
  elseif
    m.type == "announce"
    or m.type == "outcomes"
    or m.type == "query"
    or m.type == "sources"
    or m.type == "version"
  then
    return trusted
  elseif m.type == "scan" then
    return trusted or self.requestedFrom[ns.Trust.Key(sender) .. ":" .. m.shard .. ":" .. m.t .. ":" .. m.src]
  end
  return false
end

function Service:OnMessage(msg, distribution, sender)
  if self:IsMine(sender) then
    return
  end
  if not self:Active() then
    return self:Trace("in", msg, sender, distribution, "sharing is off here")
  end
  if self.gone then
    self.gone[ns.Trust.Key(sender)] = nil -- heard from: back online
  end
  local m = Sync.Decode(msg)
  if not m then
    return self:Trace("in", msg, sender, distribution, "not readable (another version?)")
  elseif not sameRealm(m.shard) then
    return self:Trace(
      "in",
      msg,
      sender,
      distribution,
      ("another market: %s (mine: %s)"):format(tostring(m.shard), tostring(self.AME:MarketRealmName()))
    )
  elseif not self:Allowed(m, distribution, sender) then
    return self:Trace("in", msg, sender, distribution, "not taken over " .. tostring(distribution))
  end
  -- blocked players: by me, or by the guild officers (guild info text); scans relayed from them too
  if self.trust:IsBlocked(sender) or (m.src and self.trust:IsBlocked(m.src)) then
    self.stats.syncBlocked = (self.stats.syncBlocked or 0) + 1
    return self:Trace("in", msg, sender, distribution, "blocked")
  end
  self:Trace("in", msg, sender, distribution)
  self.trust:Heard(sender, GetServerTime(), distribution)
  if ns.CraftRequests and ns.CraftRequests.Heard then
    ns.CraftRequests.Heard(sender)
  end
  if m.type == "craft" then
    if distribution == "WHISPER" and ns.CraftRequests then
      ns.CraftRequests.OnMessage(m.body, sender)
    end
    return
  end
  if m.type == "askRecipes" then
    if distribution == "WHISPER" and ns.RecipeAsk then
      ns.RecipeAsk.Incoming(sender)
    end
    return
  end
  if m.type == "version" then
    self:HeardVersion(sender, m.version)
    return
  end
  if m.type == "watchlist" then
    if self.AME.watch and self.AME.watch:SetGuildList(sender, m.name, m.t, m.ids) then
      self:Changed()
      if ns.UI and ns.UI.WatchChanged then
        ns.UI:WatchChanged()
      end
    end
    return
  end
  if m.type == "shopping" then
    if self.AME.shopping and self.AME.shopping:SetGuildList(sender, m.name, m.t, m.entries) then
      self:Changed()
      if ns.UI and ns.UI.WatchChanged then
        ns.UI:WatchChanged()
      end
    end
    return
  end
  if m.type == "query" then
    -- someone pressed Sync now: announce what we hold (once for several askers)
    local t = GetServerTime()
    if not ns.InInstance() and (not self.answeredAt or t - self.answeredAt >= Service.ANSWER_EVERY) then
      self.answeredAt = t
      self.outcomesAt = nil
      self:Announce()
    end
    return
  end
  if m.type == "sources" then
    if ns.RecipeSources and ns.RecipeSources:Merge(m.body, m.t, ns.Trust.Key(sender)) then
      self.stats.syncSources = (self.stats.syncSources or 0) + 1
    end
    return
  end
  if m.type == "recipes" then
    local crafters = ns.Crafters.Shared()
    if crafters and crafters:Set(ns.Trust.Key(sender), m.char, m.t, ns.Crafters.Decode(m.body)) then
      self.stats.syncRecipes = (self.stats.syncRecipes or 0) + 1
    end
    return
  end
  if m.type == "outcomes" then
    if ns.Posting and ns.Posting:SetPeer(m.shard, sender, m.t, m.items) then
      self.stats.syncOutcomes = (self.stats.syncOutcomes or 0) + 1
    end
    return
  end
  if m.type == "hello" then
    if self.trust:IsTrusted(sender) then
      -- we already trust them: they trust us now too
      self.trust:MarkMutual(sender)
      self.transport:Send(Service.PREFIX, Sync.EncodeAccept(m.shard), "WHISPER", sender)
    elseif self.trust:Request(sender, GetServerTime()) then
      if self.AME.notices then
        self.AME.notices:Add({ kind = "request", who = sender }, GetServerTime())
      end
      self.AME.Say(
        L["%s wants to share auction prices with you. Type |cffffffff/ame config|r and open Sharing to approve."],
        sender
      )
    end
    self:Changed()
    return
  elseif m.type == "accept" then
    self.trust:MarkMutual(sender)
    self:Changed()
    return
  end
  if not self.AME:LoadHistory() then
    return
  end
  local data = self.AME.history.shards[m.shard]

  if m.type == "announce" then
    if distribution == "GUILD" then
      self:HeardProtocol(sender, 1)
      -- on v2, guild members' scans come over v2; a v1-only player's only this way
      if self.v2 and not self:IsV1Only(sender) then
        return
      end
    end
    local want = Sync.Wanted(m, m.shard, data and data.raw or {}, GetServerTime(), Sync.WINDOW)
    local sent = 0
    for _, s in ipairs(want) do
      local key = m.shard .. ":" .. s.t .. ":" .. s.src
      local last = self.requested[key]
      if self.trust:IsBlocked(s.src) then
        self.stats.syncBlocked = (self.stats.syncBlocked or 0) + 1
      elseif not last or GetServerTime() - last > Service.REQUEST_COOLDOWN then
        self.requested[key] = GetServerTime()
        self.requestedFrom[ns.Trust.Key(sender) .. ":" .. key] = true
        self.transport:Send(Service.PREFIX, Sync.EncodeRequest(m.shard, s.t, s.src), "WHISPER", sender)
        sent = sent + 1
        if sent >= Service.MAX_REQUESTS_PER_ANNOUNCE then
          break
        end
      end
    end
  elseif m.type == "request" then
    for _, e in ipairs(data and data.raw or {}) do
      if e.t == m.t and (e.src or ""):gsub("[|;:]", "") == m.src and (e.k or "full") == "full" then
        self.transport:Send(Service.PREFIX, Sync.EncodeScan(m.shard, e), "WHISPER", sender)
        self.stats.syncServed = (self.stats.syncServed or 0) + 1
        break
      end
    end
  elseif m.type == "scan" then
    self:Merge(m, sender)
  end
end

-- A received scan: decoded, checked and stored in a background job (decoding a full scan takes ~60 ms - not in the
-- chat event). The packed payload is the sender's stored string, so it's stored as is, not packed again.
function Service:Merge(m, sender)
  local AME = self.AME
  local snap
  AME:WithStore("sync-merge", m.shard, function(store)
    local ok, decoded = ns.Try(function()
      -- in pieces, pausing between them: a full scan is ~450 KB of text
      local pause = store:pauser()
      if m.wire then -- sync v2: as it travelled (Compress Wire) - stored as the packed string inside it
        m.packed = assert(AME.compressor:Unwire(m.wire, pause))
      end
      return ns.Codec.DecodeSnapshot(ns.Codec.Unpack(m.packed, AME.compressor, pause), pause)
    end)
    if not ok or not decoded then
      return { rejected = "undecodable" }
    end
    snap = decoded
    store.yield()
    -- compare with our own prices for that same auction house (goblin AH scans against goblin AH prices)
    local ref = AME:CachedIndex(m.shard)
    local plausible, why = Sync.Plausible(snap, ref and ref.items or {}, store:pauser())
    if not plausible then
      return { rejected = why }
    end
    -- a guildmate's summary scan (cheapest only): its market from our spreads; then it's stored as we read it
    local raised = ns.Spread.Take(m.shard, snap, nil, store:pauser())
    local packed = raised == 0 and m.packed or nil
    return { added = store:AddScan(snap, m.t, m.src, m.kind == "partial" and "partial" or "full", packed) }
  end, function(done, result)
    self:Received(m.shard, sender, done, result, snap and { src = m.src, items = #snap.ids })
  end)
end

-- start periodic announcements (call after login)
function Service:Start()
  if not self.enabled then
    return
  end
  local function loop()
    if not ns.InInstance() then -- in an instance, this one is skipped: the next comes in ANNOUNCE_EVERY
      self:Announce()
    end
    self.nextAnnounceAt = GetServerTime() + Service.ANNOUNCE_EVERY
    C_Timer.After(Service.ANNOUNCE_EVERY, loop)
    self:Changed() -- the Sharing status counts down to the next one
  end
  self.nextAnnounceAt = GetServerTime() + Service.FIRST_ANNOUNCE
  C_Timer.After(Service.FIRST_ANNOUNCE, loop)
end

---------------------------------------------------------------------------------------------------------------------
-- versions: everyone's AME version goes out with each announcement (guild, and whispered to trusted players); a
-- newer one than mine says so once per version - in chat and the notification center - and the window's footer
-- recommends updating

Service.VERSION_FORGET = 30 * 86400

function Service:ShareVersion(targets)
  if not Sync.ParseVersion(ns.VERSION) then
    return -- a development build: nothing to compare
  end
  local msg = Sync.EncodeVersion(self.AME:CurrentShard(), ns.VERSION)
  if self:GuildActive() then
    self.transport:Send(Service.PREFIX, msg, "GUILD")
  end
  for _, name in ipairs(targets or self:TrustedTargets()) do
    self.transport:Send(Service.PREFIX, msg, "WHISPER", name)
  end
end

local function versions()
  AME_DB.sync.versions = AME_DB.sync.versions or {}
  return AME_DB.sync.versions
end

function Service:HeardVersion(sender, version)
  if not Sync.ParseVersion(version) then
    return
  end
  local now = GetServerTime()
  local all = versions()
  all[ns.Trust.Key(sender)] = { v = version, at = now, name = sender }
  for k, e in pairs(all) do
    if now - (e.at or 0) > Service.VERSION_FORGET then
      all[k] = nil
    end
  end
  local newer = self:NewerVersion()
  if newer and AME_DB.sync.updateNotified ~= newer.v then
    AME_DB.sync.updateNotified = newer.v
    self.AME.Say(
      L["%s has a newer version (%s; you have %s). Update from CurseForge or your addon manager for the latest fixes."],
      newer.name,
      newer.v,
      ns.VERSION
    )
    if self.AME.notices then
      self.AME.notices:Add({ kind = "update", text = newer.v, who = newer.name }, now)
    end
  end
  self:Changed()
  if ns.UI and ns.UI.UpdateFooter then
    ns.UI:UpdateFooter()
  end
end

-- the version a player runs (heard within VERSION_FORGET), or nil
function Service:VersionOf(name)
  local e = AME_DB.sync and AME_DB.sync.versions and AME_DB.sync.versions[ns.Trust.Key(name)]
  return e and e.v
end

-- the newest version heard that's newer than mine: { v, name, at }, or nil (none; or I run a development build)
function Service:NewerVersion()
  local best
  for _, e in pairs(AME_DB.sync and AME_DB.sync.versions or {}) do
    if Sync.CompareVersions(e.v, ns.VERSION) == 1 and (not best or Sync.CompareVersions(e.v, best.v) == 1) then
      best = e
    end
  end
  return best
end

-- seconds until the next periodic announcement (at least 0); nil while sharing is off or none is scheduled
function Service:NextAnnounceIn(now)
  if not (self.nextAnnounceAt and self:Active()) then
    return nil
  end
  return math.max(0, self.nextAnnounceAt - (now or GetServerTime()))
end

---------------------------------------------------------------------------------------------------------------------
-- diagnostics: everything that decides whether sync works here, for /amedev sync and the report /amedev send
-- whispers to the developer (a player who gets nothing: is sharing on, in a guild, on the same market, on v2, are the
-- prefixes registered, who was heard, what came in and why it was turned down)

local function prefixRegistered(prefix)
  local reg = C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered
  if not reg then
    return nil
  end
  local ok, on = pcall(reg, prefix)
  return ok and on or false
end

-- What Share my recipes has to send, and whether it went: your characters on this market with what each holds (and
-- how long its message is), and the characters recorded under another market's name, which are never shared.
function Service:RecipeDiagnostics(now)
  local r = {
    setting = ns.Settings:Get("shareRecipes") and true or false,
    sentAgo = self.recipesAt and (now - self.recipesAt) or nil,
    sent = self.recipesSent,
    chars = {},
    elsewhere = {},
  }
  if not ns.Crafters then
    return r
  end
  local ok, err = pcall(function()
    for name, c in pairs(ns.Crafters.Mine()) do
      local profs, ids = 0, 0
      for _, p in pairs(c.profs) do
        profs = profs + 1
        for _ in pairs(p.ids or {}) do
          ids = ids + 1
        end
      end
      r.chars[#r.chars + 1] = { name = name, profs = profs, ids = ids, bytes = #ns.Crafters.Encode(c.profs) }
    end
    table.sort(r.chars, function(a, b)
      return a.name < b.name
    end)
    local prefix = self.AME:MarketRealmName() .. ":"
    for key in pairs(AME_DB.crafting and AME_DB.crafting.chars or {}) do
      if key:sub(1, #prefix) ~= prefix then
        r.elsewhere[#r.elsewhere + 1] = key
      end
    end
    table.sort(r.elsewhere)
  end)
  if not ok then
    r.error = tostring(err)
  end
  return r
end

function Service:Diagnostics()
  local AME = self.AME
  local now = GetServerTime()
  local okRules, ruleset = pcall(AME and AME.RulesetFromGameRules or function() end)
  local d = {
    version = ns.VERSION,
    enabled = self.enabled and true or false, -- AceComm loaded
    guildSetting = ns.Settings:Get("syncGuild") and true or false,
    trustSetting = ns.Settings:Get("syncTrusted") and true or false,
    inGuild = IsInGuild and IsInGuild() and true or false,
    guildActive = self:GuildActive() and true or false,
    protocol = self:Protocol(),
    v2 = self.v2 ~= nil,
    prefixV1 = prefixRegistered(Service.PREFIX),
    prefixV2 = ns.SyncV2 and prefixRegistered(ns.SyncV2.PREFIX),
    realm = GetRealmName and GetRealmName(),
    normalizedRealm = GetNormalizedRealmName and GetNormalizedRealmName(),
    ruleset = okRules and ruleset or ("error: " .. tostring(ruleset)), -- what names the market on Forever
    uniqueNames = RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() and true or false,
    market = AME and AME:MarketRealmName(),
    shard = AME and AME:CurrentShard(),
    factionShard = AME and AME:FactionShard(),
    historyLoaded = AME and AME:HistoryLoaded() or false,
    nextAnnounceIn = self:NextAnnounceIn(now),
    stats = {
      announced = self.stats.syncAnnounced,
      served = self.stats.syncServed,
      received = self.stats.syncReceived,
      rejected = self.stats.syncRejected,
      rejectedWhy = self.stats.rejectedWhy,
      lastRejection = self.stats.lastSyncRejection,
      errors = self.stats.syncErrors,
      lastError = self.stats.lastSyncError,
      blocked = self.stats.syncBlocked,
    },
    v2stats = self.v2 and self.v2.stats or nil,
    recipes = self:RecipeDiagnostics(now),
    trace = self.trace,
    blocks = self.traceBlocks,
    shards = {},
    peers = {},
  }
  -- what's held per auction house: the newest full scan, hours of the last week, days
  if d.historyLoaded then
    for shard, data in pairs(AME.history.shards) do
      local newest, hours, days = 0, 0, 0
      for _, e in ipairs(data.raw or {}) do
        if (e.k or "full") == "full" and e.t > newest then
          newest = e.t
        end
      end
      for _ in pairs(data.hours or {}) do
        hours = hours + 1
      end
      for _ in pairs(data.days or {}) do
        days = days + 1
      end
      d.shards[shard] = { newest = newest > 0 and newest or nil, hours = hours, days = days }
    end
  end
  -- who was heard, on what, running which version; what each last announced over v2
  for _, p in ipairs(self.trust and self.trust:PeerList() or {}) do
    d.peers[#d.peers + 1] = {
      name = p.name,
      at = p.at,
      via = p.via,
      protocol = self:ProtocolOf(p.name),
      version = self:VersionOf(p.name),
      blocked = self.trust:IsBlocked(p.name) or nil,
    }
  end
  if self.v2 then
    d.manifests = {}
    for sender, shards in pairs(self.v2.manifests or {}) do
      for shard, e in pairs(shards) do
        d.manifests[#d.manifests + 1] = { from = sender, shard = shard, at = e.at, scanT = e.m and e.m.scanT }
      end
    end
    local st = self.v2:Status()
    d.v2now = { sending = st.sending, queued = st.queued, receiving = #st.receiving, sendLeft = st.sendLeft }
  end
  return d
end

-- the same, as a few lines for chat (the tester reads them, or sends them all with /amedev send)
function Service:DiagnosticLines()
  local d = self:Diagnostics()
  local function yes(b)
    return b and "yes" or "NO"
  end
  local lines = {
    ("AME %s · sync library %s · guild sharing %s (in a guild: %s) · trusted %s · protocol v%d"):format(
      tostring(d.version),
      yes(d.enabled),
      yes(d.guildSetting),
      yes(d.inGuild),
      d.trustSetting and "on" or "off",
      d.protocol
    ),
    ("market %s (ruleset %s) · here %s · your faction's %s · realm %s"):format(
      tostring(d.market),
      tostring(d.ruleset),
      tostring(d.shard),
      tostring(d.factionShard),
      tostring(d.realm)
    ),
    ("prefixes: v1 %s, v2 %s · history loaded %s · next announce in %s s"):format(
      tostring(d.prefixV1),
      tostring(d.prefixV2),
      yes(d.historyLoaded),
      tostring(d.nextAnnounceIn)
    ),
    ("announced %d · served %d · received %d · rejected %d · errors %d%s"):format(
      d.stats.announced or 0,
      d.stats.served or 0,
      d.stats.received or 0,
      d.stats.rejected or 0,
      d.stats.errors or 0,
      d.stats.lastError and (" (" .. tostring(d.stats.lastError) .. ")") or ""
    ),
  }
  -- your recipes: whether they go out, when they last did, and what each character has to send
  local r = d.recipes
  lines[#lines + 1] = ("recipes: sharing %s · %s"):format(
    yes(r.setting),
    r.sentAgo
        and ("last sent %d s ago (%d characters, %s)"):format(
          r.sentAgo,
          r.sent and r.sent.chars or 0,
          r.sent and r.sent.guild and "to the guild" or "NOT to the guild"
        )
      or "not sent since you logged in"
  )
  for _, c in ipairs(r.chars) do
    lines[#lines + 1] = ("  %s: %d professions, %d recipes, %d bytes%s"):format(
      c.name,
      c.profs,
      c.ids,
      c.bytes,
      c.ids == 0 and " (nothing to send: open each profession window once)" or ""
    )
  end
  if #r.chars == 0 then
    lines[#lines + 1] = "  no professions recorded on this market: open each profession window once"
  end
  if #r.elsewhere > 0 then
    lines[#lines + 1] = "  recorded under another market, not shared: " .. table.concat(r.elsewhere, ", ")
  end
  if r.error then
    lines[#lines + 1] = "  recipes could not be read: " .. r.error
  end
  local heard = {}
  for i, p in ipairs(d.peers) do
    if i <= 6 then
      heard[#heard + 1] = ("%s (v%s, %s)"):format(
        tostring(p.name),
        tostring(p.protocol or "?"),
        tostring(p.version or "?")
      )
    end
  end
  lines[#lines + 1] = "heard: " .. (#heard > 0 and table.concat(heard, ", ") or "nobody")
  -- why things were turned down lately
  local why = {}
  for _, e in ipairs(d.trace or {}) do
    if e.why then
      why[e.why] = (why[e.why] or 0) + 1
    end
  end
  local parts = {}
  for reason, n in pairs(why) do
    parts[#parts + 1] = n .. "x " .. reason
  end
  table.sort(parts)
  lines[#lines + 1] = "turned down lately: " .. (#parts > 0 and table.concat(parts, "; ") or "nothing")
  return lines
end
