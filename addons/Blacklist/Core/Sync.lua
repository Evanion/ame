-- The sync engine (pure: sending, time, timers and randomness are handed in). docs/spec.md, "Sync".
--
-- AME's guild sync design: everything goes to the guild channel, so one send reaches everyone. A manifest says what
-- I hold as a checksum per bucket; whoever differs in a bucket sends its index of that bucket ("send me what is
-- newer than this"); whoever holds something newer answers with the entry after a random moment, and stays quiet
-- when another sent it first. One message goes out per PACE: the game allows a player about one addon message a
-- second per prefix after a short burst, and drops the rest without saying so.
--
--   Sync.New({ list = fn -> List or nil, send = fn(text) -> sent, now = fn (seconds, steady), clock = fn (server
--     time), after = fn(seconds, fn), random = fn -> 0..1, isMe = fn(sender), version = "0.1.0",
--     allowed = fn(old, entry) -> bool, changed = fn(key, entry, old, sender) })
--   s:Start()            manifests from now on
--   s:Changed(entry)     a change of mine: out at once
--   s:SyncNow()          a manifest now
--   s:OnMessage(text, sender)
local _, ns = ...
local List, P = ns.List, ns.Protocol

local Sync = {}
Sync.__index = Sync
ns.Sync = Sync

Sync.PACE = 1.05 -- seconds between messages
Sync.FIRST = 20 -- the first manifest: this long after Start, plus up to FIRST_SPREAD
Sync.FIRST_SPREAD = 20
Sync.EVERY = 600 -- then this often, plus up to EVERY_SPREAD
Sync.EVERY_SPREAD = 60
Sync.INDEX_DELAY = 4 -- an index goes out after a random 0..4 s
Sync.INDEX_COOLDOWN = 20 -- and not again for the same bucket within this long
Sync.ANSWER_DELAY = 3 -- an entry someone lacks goes out after a random 0..3 s
Sync.FRESH = 300 -- a change straight from its author this recently is checked against their rights
Sync.NOW_COOLDOWN = 10
Sync.PEER_KEEP = 1800 -- a member heard this recently counts as running Blacklist

function Sync.New(o)
  return setmetatable({
    o = o,
    urgent = {},
    answers = {},
    answerCount = 0,
    pending = {},
    lastIndex = {},
    token = 0,
    peers = {},
    stats = { sent = 0, heard = 0, merged = 0, refused = 0, failed = 0 },
  }, Sync)
end

function Sync:List()
  local list = self.o.list()
  if list then
    list:Prune(self.o.clock())
  end
  return list
end

-- ---------------------------------------------------------------------------------------------------- sending

local function step(self)
  local list = self.o.list()
  local text
  if not list then
    self.urgent, self.answers, self.answerCount = {}, {}, 0
  elseif #self.urgent > 0 then
    text = table.remove(self.urgent, 1)
  elseif self.answerCount > 0 then
    local now, ready, soonest = self.o.now(), {}, nil
    for key, at in pairs(self.answers) do
      if at <= now then
        ready[#ready + 1] = key
      elseif not soonest or at < soonest then
        soonest = at
      end
    end
    if #ready == 0 then
      return self.o.after(soonest - now, function()
        step(self)
      end)
    end
    table.sort(ready)
    local key = ready[math.min(#ready, math.floor(self.o.random() * #ready) + 1)]
    self.answers[key] = nil
    self.answerCount = self.answerCount - 1
    local e = list:Get(key)
    text = e and P.Entry(e)
  end
  if not text then
    if #self.urgent == 0 and self.answerCount == 0 then
      self.pumping = false
      return
    end
    return step(self)
  end
  if self.o.send(text) then
    self.stats.sent = self.stats.sent + 1
  else
    self.stats.failed = self.stats.failed + 1 -- the next manifest repairs it
  end
  self.o.after(Sync.PACE, function()
    step(self)
  end)
end

local function pump(self)
  if not self.pumping then
    self.pumping = true
    step(self)
  end
end

local function queue(self, text)
  self.urgent[#self.urgent + 1] = text
  pump(self)
end

local function answer(self, key)
  if not self.answers[key] then
    self.answers[key] = self.o.now() + self.o.random() * Sync.ANSWER_DELAY
    self.answerCount = self.answerCount + 1
    pump(self)
  end
end

local function unanswer(self, key)
  if self.answers[key] then
    self.answers[key] = nil
    self.answerCount = self.answerCount - 1
  end
end

function Sync:Changed(e)
  if self.o.list() then
    queue(self, P.Entry(e))
  end
end

function Sync:Manifest()
  local list = self:List()
  if list then
    list.store.seen = self.o.clock()
    queue(self, P.Manifest(self.o.version or "0", list:Sums()))
  end
end

function Sync:SyncNow()
  local now = self.o.now()
  if self.lastNow and now - self.lastNow < Sync.NOW_COOLDOWN then
    return false
  end
  self.lastNow = now
  self:Manifest()
  return true
end

function Sync:Start()
  if self.started then
    return
  end
  self.started = true
  local function loop()
    -- someone just sent the manifest I would send: nothing to add
    if not (self.equalAt and self.o.now() - self.equalAt < Sync.EVERY / 2) then
      self:Manifest()
    end
    self.o.after(Sync.EVERY + self.o.random() * Sync.EVERY_SPREAD, loop)
  end
  self.o.after(Sync.FIRST + self.o.random() * Sync.FIRST_SPREAD, loop)
end

-- my index of a bucket, after a random moment (and the cooldown), unless an equal one is heard first
local function wantIndex(self, bucket)
  if self.pending[bucket] then
    return
  end
  local now = self.o.now()
  local wait = self.o.random() * Sync.INDEX_DELAY
  local last = self.lastIndex[bucket]
  if last and last + Sync.INDEX_COOLDOWN > now + wait then
    wait = last + Sync.INDEX_COOLDOWN - now
  end
  self.token = self.token + 1
  local token = self.token
  self.pending[bucket] = token
  self.o.after(wait, function()
    if self.pending[bucket] ~= token then
      return
    end
    self.pending[bucket] = nil
    local list = self:List()
    if not list then
      return
    end
    self.lastIndex[bucket] = self.o.now()
    for _, page in ipairs(P.Index(bucket, list:Sums()[bucket + 1], list:Index(bucket))) do
      queue(self, page)
    end
  end)
end

-- ---------------------------------------------------------------------------------------------------- hearing

local function onManifest(self, list, msg)
  local sums, equal = list:Sums(), true
  for b = 1, List.BUCKETS do
    if sums[b] ~= msg.sums[b] then
      equal = false
      wantIndex(self, b - 1)
    end
  end
  if equal then
    self.equalAt = self.o.now()
  end
end

local function onIndex(self, list, msg)
  local bucket = msg.bucket
  if msg.sum == list:Sums()[bucket + 1] then
    self.pending[bucket] = nil -- theirs asks for what mine would
    return
  end
  local behind = false
  for _, mine in ipairs(list:Index(bucket)) do
    if mine.key > msg.after and (msg.upto == "" or mine.key <= msg.upto) then
      local theirs = msg.items[mine.key]
      if not theirs or theirs.t < mine.t or (theirs.t == mine.t and theirs.check ~= mine.check) then
        answer(self, mine.key)
      end
    end
  end
  for key, theirs in pairs(msg.items) do
    local mine = list:Get(key)
    if not mine or mine.t < theirs.t or (mine.t == theirs.t and List.Digest(key, mine) % 1296 ~= theirs.check) then
      behind = true
    end
  end
  if behind then
    wantIndex(self, bucket)
  end
end

local function onEntry(self, list, msg, sender)
  local e = msg.entry
  local key = list:KeyOf(e.name)
  if not key then
    return
  end
  local old = list:Get(key)
  local clock = self.o.clock()
  if
    self.o.allowed
    and list:KeyOf(sender) == list:KeyOf(e.who)
    and clock - e.t < Sync.FRESH
    and not (old and List.Same(old, e))
    and not self.o.allowed(old, e)
  then
    self.stats.refused = self.stats.refused + 1
    return
  end
  local result = list:Merge(e, clock)
  if result == "new" then
    unanswer(self, key)
    self.stats.merged = self.stats.merged + 1
    if self.o.changed then
      self.o.changed(key, list:Get(key), old, sender)
    end
  elseif result == "same" then
    unanswer(self, key) -- someone sent what I was about to
  elseif result == "old" and list:Get(key) then
    answer(self, key) -- theirs is behind mine
  end
end

function Sync:OnMessage(text, sender)
  if type(sender) ~= "string" or (self.o.isMe and self.o.isMe(sender)) then
    return
  end
  local msg = P.Decode(text)
  local list = msg and self:List()
  if not list then
    return
  end
  self.stats.heard = self.stats.heard + 1
  local peer = self.peers[sender] or {}
  self.peers[sender] = peer
  peer.at = self.o.now()
  if msg.type == "manifest" then
    peer.version = msg.version
    onManifest(self, list, msg)
  elseif msg.type == "index" then
    onIndex(self, list, msg)
  else
    onEntry(self, list, msg, sender)
  end
end

-- how many members were heard lately, the newest version among them, and who: { { name, version }, ... }
function Sync:Peers()
  local now, n, newest, who = self.o.now(), 0, nil, {}
  for name, peer in pairs(self.peers) do
    if now - peer.at > Sync.PEER_KEEP then
      self.peers[name] = nil
    else
      n = n + 1
      who[n] = { name = name, version = peer.version }
      if peer.version and (not newest or P.CompareVersions(peer.version, newest) > 0) then
        newest = peer.version
      end
    end
  end
  table.sort(who, function(a, b)
    return a.name:lower() < b.name:lower()
  end)
  return n, newest, who
end

-- left the guild, or switched: nothing of the old one goes out
function Sync:Reset()
  self.urgent, self.answers, self.answerCount = {}, {}, 0
  self.pending, self.lastIndex, self.peers, self.equalAt = {}, {}, {}, nil
end
