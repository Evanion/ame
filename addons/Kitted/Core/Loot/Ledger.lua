-- EP/GP as a log (the Guide's Loot): every award, EP grant, decay, undo and raid-spec override is an entry, kept by
-- the officers' Kitted and shared between them; standings are worked out from the log, never stored. Pure.
--
-- entry = { id, t, by, k, p?, v?, item?, note?, ref?, tree? }
--   k "gp"     p = player, v = GP, item = item id           an award
--   k "ep"     p = { player, ... }, v = EP, note             EP for a boss, a raid, being on time ...
--   k "decay"  v = percent                                    everyone's EP and GP shrink by it
--   k "undo"   ref = the id of the entry it takes back
--   k "spec"   p = player, v = spec id (nil: the officers' pick is cleared), tree = talent tree
-- ids are "<officer>-<time>-<n>", unique without asking anyone; t is the server time (seconds)
local _, ns = ...

local Ledger = {}
ns.Ledger = Ledger

Ledger.BASE_GP = 100 -- every player's GP starts here, so a first item does not make their priority infinite
Ledger.WEEK = 7 * 24 * 3600

local count = 0
-- New(by, t, k, fields) -> an entry
function Ledger.New(by, t, k, fields)
  count = count + 1
  local e = { id = ("%s-%d-%d"):format(by, t, count), t = t, by = by, k = k }
  for key, v in pairs(fields or {}) do
    e[key] = v
  end
  return e
end

local KINDS = { gp = true, ep = true, decay = true, undo = true, spec = true }

-- Valid(e) -> whether an entry from someone else is well formed
function Ledger.Valid(e)
  if type(e) ~= "table" or type(e.id) ~= "string" or type(e.t) ~= "number" or type(e.by) ~= "string" then
    return false
  end
  if not KINDS[e.k] then
    return false
  end
  if e.k == "gp" then
    return type(e.p) == "string" and type(e.v) == "number"
  elseif e.k == "ep" then
    return type(e.p) == "table" and type(e.v) == "number"
  elseif e.k == "decay" then
    return type(e.v) == "number" and e.v > 0 and e.v < 100
  elseif e.k == "undo" then
    return type(e.ref) == "string"
  end
  return type(e.p) == "string"
end

-- Add(log, entries) -> how many were new; log = { entries = { e, ... }, ids = { [id] = e } }
function Ledger.Add(log, entries)
  log.entries, log.ids = log.entries or {}, log.ids or {}
  local added = 0
  for _, e in ipairs(entries) do
    if Ledger.Valid(e) and not log.ids[e.id] then
      log.ids[e.id] = e
      log.entries[#log.entries + 1] = e
      added = added + 1
    end
  end
  return added
end

-- Index(log): rebuilds the ids from the entries (after loading the saved log)
function Ledger.Index(log)
  log.entries, log.ids = log.entries or {}, {}
  for _, e in ipairs(log.entries) do
    log.ids[e.id] = e
  end
  return log
end

local function ordered(entries)
  local out = {}
  for i, e in ipairs(entries) do
    out[i] = e
  end
  table.sort(out, function(a, b)
    if a.t ~= b.t then
      return a.t < b.t
    end
    return a.id < b.id
  end)
  return out
end

-- Undone(entries) -> { [id] = true } for the entries an undo took back
function Ledger.Undone(entries)
  local out = {}
  for _, e in ipairs(entries) do
    if e.k == "undo" then
      out[e.ref] = true
    end
  end
  return out
end

-- Standings(entries, base?) -> { [player] = { ep, gp, spent, pr } }: gp = base + what they spent (both decay),
-- pr = ep / gp, the priority
function Ledger.Standings(entries, base)
  base = base or Ledger.BASE_GP
  local undone = Ledger.Undone(entries)
  local ep, spent, seen = {}, {}, {}
  for _, e in ipairs(ordered(entries)) do
    if not undone[e.id] then
      if e.k == "gp" then
        spent[e.p] = (spent[e.p] or 0) + e.v
        seen[e.p] = true
      elseif e.k == "ep" then
        for _, p in ipairs(e.p) do
          ep[p] = (ep[p] or 0) + e.v
          seen[p] = true
        end
      elseif e.k == "decay" then
        local keep = 1 - e.v / 100
        for p in pairs(ep) do
          ep[p] = ep[p] * keep
        end
        for p in pairs(spent) do
          spent[p] = spent[p] * keep
        end
      end
    end
  end
  local out = {}
  for p in pairs(seen) do
    local gp = base + (spent[p] or 0)
    out[p] = { ep = ep[p] or 0, spent = spent[p] or 0, gp = gp, pr = (ep[p] or 0) / gp }
  end
  return out
end

-- Of(standings, player, base?) -> a player's standing, zero for one with no entries yet
function Ledger.Of(standings, player, base)
  local gp = base or Ledger.BASE_GP
  return standings[player] or { ep = 0, spent = 0, gp = gp, pr = 0 }
end

-- SpecPicks(entries) -> { [player] = { spec, tree } } the officers' raid-spec picks, the latest one each
function Ledger.SpecPicks(entries)
  local undone, out = Ledger.Undone(entries), {}
  for _, e in ipairs(ordered(entries)) do
    if e.k == "spec" and not undone[e.id] then
      out[e.p] = e.v and { spec = e.v, tree = e.tree } or nil
    end
  end
  return out
end

-- a string hash that is the same in every client: djb2, kept to 32 bits with arithmetic (Lua 5.1 has no bit ops)
local function hash(s, h)
  h = h or 5381
  for i = 1, #s do
    h = (h * 33 + s:byte(i)) % 4294967296
  end
  return h
end

-- Weeks(entries) -> { [week] = "<count>.<hash>" }: a summary to compare logs by; two officers whose summaries
-- differ for a week send each other that week's entries
function Ledger.Weeks(entries)
  local ids = {}
  for _, e in ipairs(entries) do
    local w = math.floor(e.t / Ledger.WEEK)
    ids[w] = ids[w] or {}
    ids[w][#ids[w] + 1] = e.id
  end
  local out = {}
  for w, list in pairs(ids) do
    table.sort(list)
    out[w] = #list .. "." .. hash(table.concat(list, ","))
  end
  return out
end

-- Differ(mine, theirs) -> { week, ... }: the weeks where the summaries differ, or one side has entries and the
-- other none
function Ledger.Differ(mine, theirs)
  local out = {}
  for w, s in pairs(mine) do
    if theirs[w] ~= s then
      out[#out + 1] = w
    end
  end
  for w in pairs(theirs) do
    if not mine[w] then
      out[#out + 1] = w
    end
  end
  table.sort(out)
  return out
end

-- InWeek(entries, week) -> the entries of that week
function Ledger.InWeek(entries, week)
  local out = {}
  for _, e in ipairs(entries) do
    if math.floor(e.t / Ledger.WEEK) == week then
      out[#out + 1] = e
    end
  end
  return out
end
