-- The list (pure): entries keyed by player, newest version wins, removals kept as tombstones. docs/spec.md.
--
--   List.Key(name, realm) -> the key a player is listed under
--   List.New(store) -> list     store = { entries = { [key] = entry }, seen = t } (a guild's saved table)
--   entry = { name, t, who, at, by, note, del }
--   list:Add(name, note, who, now), list:Remove(key, who, now), list:SetNote(key, note, who, now) -> entry or nil, why
--   list:Merge(entry, now) -> "new" | "same" | "old" | "bad"    an entry from someone else
--   list:Live() -> the entries not removed, newest first
--   list:Sums() -> 16 bucket checksums; list:Index(bucket) -> { { key, t, check }, ... } by key
local _, ns = ...

local List = {}
List.__index = List
ns.List = List

List.NOTE_MAX = 100 -- bytes
List.NAME_MAX = 32
List.TOMB_KEEP = 180 -- days a removed entry is kept
List.FUTURE = 300 -- seconds an entry's time may be ahead of ours
List.BUCKETS = 16
List.MOD = 16777216

local DAY = 86400
local floor = math.floor

local function trim(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- text safe in a message field: no separators, no line breaks, no colour codes
function List.Clean(s, max)
  s = trim(tostring(s or ""):gsub("[|\r\n]", " "))
  if max and #s > max then
    s = s:sub(1, max)
    -- not in the middle of a UTF-8 character
    while #s > 0 and s:byte(#s) >= 128 and s:byte(#s) < 192 do
      s = s:sub(1, -2)
    end
    if #s > 0 and s:byte(#s) >= 192 then
      s = s:sub(1, -2)
    end
    s = trim(s)
  end
  return s
end

-- "Name", "Name-Realm" -> name, realm (realm nil when there is none)
function List.Split(name)
  name = trim(name)
  local n, r = name:match("^([^%-]+)%-(.+)$")
  if n then
    return trim(n), (r:gsub("%s+", ""))
  end
  return name, nil
end

-- the key: lower case, the realm left out when it is ours (or unknown)
function List.Key(name, realm)
  if type(name) ~= "string" then
    return nil
  end
  local n, r = List.Split(name:gsub('[|:,"\r\n]', ""):gsub("%s+", " "))
  if n == "" then
    return nil
  end
  local mine = realm and realm:gsub("%s+", ""):lower() or nil
  if r and r ~= "" and r:lower() ~= mine then
    return (n .. "-" .. r):lower()
  end
  return n:lower()
end

-- the name to show and store: the realm only when it is another one
function List.Display(name, realm)
  local n, r = List.Split(List.Clean(name, List.NAME_MAX):gsub('[:,"]', ""):gsub("%s+", " "))
  local mine = realm and realm:gsub("%s+", ""):lower() or nil
  if r and r ~= "" and r:lower() ~= mine then
    return n .. "-" .. r
  end
  return n
end

-- Pasted lines -> { { name, note }, ... }, and how many lines were not a player. One player per line:
-- "Name, reason" (also ; tab | " - " ": " between them, quotes as in a CSV file, a list's bullets or numbers,
-- Discord's ** and `). A first line of column titles is left out.
local HEADERS = { name = true, player = true, players = true, character = true, char = true }

local function unquote(s)
  s = trim(s)
  local inner = s:match('^"(.*)"$')
  return inner and (inner:gsub('""', '"')) or s
end

function List.Parse(text)
  local out, skipped = {}, 0
  for line in (tostring(text or "") .. "\n"):gmatch("(.-)\r?\n") do
    line = trim(line:gsub("%*%*", ""):gsub("[`|]", function(c)
      return c == "|" and "\t" or ""
    end))
    line = line:gsub("^[%-%*•]+%s+", ""):gsub("^%d+[%.%)]%s+", "")
    if line ~= "" then
      local name, note = line:match('^"([^"]*)"%s*[,;\t:%-]?%s*(.*)$')
      if not name then
        name, note = line:match("^([^,;\t]-)%s*[,;\t]%s*(.*)$")
      end
      if not name then
        name, note = line:match("^(.-)%s+%-%s+(.*)$")
      end
      if not name then
        name, note = line:match("^([^:]-):%s+(.*)$")
      end
      if not name then
        name, note = line, ""
      end
      name, note = trim(name), unquote(note)
      if HEADERS[name:lower()] and #out == 0 then
        name = nil
      elseif name == "" or #name > List.NAME_MAX or not List.Key(name) then
        name, skipped = nil, skipped + 1
      end
      if name then
        out[#out + 1] = { name = name, note = List.Clean(note, List.NOTE_MAX) }
      end
    end
  end
  return out, skipped
end

function List.Checksum(s)
  local a, b = 1, 0
  for i = 1, #s do
    a = (a + s:byte(i)) % 65521
    b = (b + a) % 65521
  end
  return (b * 65536 + a) % List.MOD
end

function List.Bucket(key)
  return List.Checksum(key) % List.BUCKETS
end

local function text(e)
  return table.concat(
    { e.t, e.who or "", e.del and "-" or "+", e.at or 0, e.by or "", e.note or "", e.name or "" },
    "|"
  )
end

function List.Digest(key, e)
  return List.Checksum(key .. "|" .. text(e))
end

-- is version a newer than version b? The same answer on every client.
function List.Newer(a, b)
  if a.t ~= b.t then
    return a.t > b.t
  end
  local wa, wb = (a.who or ""):lower(), (b.who or ""):lower()
  if wa ~= wb then
    return wa > wb
  end
  if (a.del and true or false) ~= (b.del and true or false) then
    return a.del and true or false
  end
  return text(a) > text(b)
end

function List.Same(a, b)
  return text(a) == text(b)
end

function List.New(store, realm)
  store = store or {}
  store.entries = type(store.entries) == "table" and store.entries or {}
  return setmetatable({ store = store, entries = store.entries, realm = realm }, List)
end

function List:KeyOf(name)
  return List.Key(name, self.realm)
end

function List:Get(key)
  return self.entries[key]
end

-- the live entry for a player, by name
function List:Listed(name)
  local key = self:KeyOf(name)
  local e = key and self.entries[key]
  if e and not e.del then
    return e, key
  end
  return nil
end

local function valid(e)
  return type(e) == "table"
    and type(e.name) == "string"
    and e.name ~= ""
    and type(e.t) == "number"
    and e.t > 0
    and e.t == floor(e.t)
    and type(e.who) == "string"
    and e.who ~= ""
end

local function expired(e, now)
  return e.del and floor(now / DAY) - floor(e.t / DAY) > List.TOMB_KEEP
end

-- take in a version of an entry; keeps it when it is newer than ours
function List:Merge(e, now)
  if not valid(e) or (now and e.t > now + List.FUTURE) then
    return "bad"
  end
  local key = self:KeyOf(e.name)
  if not key then
    return "bad"
  end
  if now and expired(e, now) then
    return "old"
  end
  local mine = self.entries[key]
  if mine then
    if List.Same(mine, e) then
      return "same"
    elseif not List.Newer(e, mine) then
      return "old"
    end
  end
  self.entries[key] = {
    name = List.Display(e.name, self.realm),
    t = e.t,
    who = List.Clean(e.who, List.NAME_MAX),
    at = tonumber(e.at) or e.t,
    by = List.Clean(e.by or e.who, List.NAME_MAX),
    note = List.Clean(e.note, List.NOTE_MAX),
    del = e.del and true or nil,
  }
  self.sums = nil
  return "new", key, mine
end

-- a change of mine is always later than what it replaces
local function stamp(old, now)
  return old and old.t >= now and old.t + 1 or now
end

function List:Add(name, note, who, now)
  local key = self:KeyOf(name)
  if not key then
    return nil, "name"
  end
  if key == self:KeyOf(who) then
    return nil, "self"
  end
  local old = self.entries[key]
  if old and not old.del then
    return nil, "listed"
  end
  local e = {
    name = List.Display(name, self.realm),
    t = stamp(old, now),
    who = who,
    at = now,
    by = who,
    note = List.Clean(note, List.NOTE_MAX),
  }
  self.entries[key] = e
  self.sums = nil
  return e, key
end

function List:Remove(key, who, now)
  local old = self.entries[key]
  if not old or old.del then
    return nil, "missing"
  end
  local e = { name = old.name, t = stamp(old, now), who = who, at = old.at, by = old.by, note = old.note, del = true }
  self.entries[key] = e
  self.sums = nil
  return e, key
end

function List:SetNote(key, note, who, now)
  local old = self.entries[key]
  if not old or old.del then
    return nil, "missing"
  end
  note = List.Clean(note, List.NOTE_MAX)
  if note == old.note then
    return nil, "same"
  end
  local e = { name = old.name, t = stamp(old, now), who = who, at = old.at, by = old.by, note = note }
  self.entries[key] = e
  self.sums = nil
  return e, key
end

-- May `who` make this change? old = the entry it replaces (nil: none). officer(name) -> true, false, or nil when
-- the roster cannot say. Adding is anyone's; removing and editing are the adder's and the officers'.
function List.Allowed(old, e, officer, realm)
  if not old or old.del then
    return true
  end
  if not e.del and (e.note or "") == (old.note or "") and (e.by or "") == (old.by or "") then
    return true
  end
  if List.Key(e.who, realm) == List.Key(old.by, realm) then
    return true
  end
  local is = officer and officer(e.who)
  return is == nil or is == true
end

-- drop the removed entries that have been kept long enough
function List:Prune(now)
  for key, e in pairs(self.entries) do
    if not valid(e) or expired(e, now) then
      self.entries[key] = nil
      self.sums = nil
    end
  end
end

-- a copy not synced for longer than removals are kept could bring removed players back: it keeps only what
-- `me` added, and is given the rest afresh
function List:DropStale(now, me)
  local seen = self.store.seen
  if not seen or now - seen <= List.TOMB_KEEP * DAY then
    return false
  end
  local mine = self:KeyOf(me)
  for key, e in pairs(self.entries) do
    if e.del or self:KeyOf(e.by) ~= mine then
      self.entries[key] = nil
    end
  end
  self.sums = nil
  return true
end

function List:Live()
  local out = {}
  for key, e in pairs(self.entries) do
    if not e.del then
      out[#out + 1] = { key = key, entry = e }
    end
  end
  table.sort(out, function(a, b)
    if a.entry.at ~= b.entry.at then
      return a.entry.at > b.entry.at
    end
    return a.key < b.key
  end)
  return out
end

function List:Count()
  local n = 0
  for _, e in pairs(self.entries) do
    if not e.del then
      n = n + 1
    end
  end
  return n
end

-- one checksum per bucket (1..BUCKETS), the same for the same entries in any order
function List:Sums()
  if self.sums then
    return self.sums
  end
  local sums = {}
  for i = 1, List.BUCKETS do
    sums[i] = 0
  end
  for key, e in pairs(self.entries) do
    local b = List.Bucket(key) + 1
    sums[b] = (sums[b] + List.Digest(key, e)) % List.MOD
  end
  self.sums = sums
  return sums
end

-- a bucket's entries by key: { { key, t, check }, ... } (bucket 0..BUCKETS-1)
function List:Index(bucket)
  local out = {}
  for key, e in pairs(self.entries) do
    if List.Bucket(key) == bucket then
      out[#out + 1] = { key = key, t = e.t, check = List.Digest(key, e) % 1296 }
    end
  end
  table.sort(out, function(a, b)
    return a.key < b.key
  end)
  return out
end
