-- What sharing is doing, as data for the Guild screen's Sharing page (Core/UI/Screens/GuildSharing.lua): how fresh
-- each auction house's data is, when the next announcement goes out, what's being sent and received right now, and
-- what others announced that you don't have yet - per player and auction house, with its size and how long it takes
-- to come (SyncService:V2Missing).
local _, ns = ...
local L = ns.L

local W = ns.Widgets
local UI = ns.UI

local MAX_MISSING = 8

-- the auction houses in the order a player cares about: their own faction's, the goblin one, the other faction's
function UI:SyncHouses()
  local own = UnitFactionGroup and UnitFactionGroup("player") or "Horde"
  if own ~= "Alliance" and own ~= "Horde" then
    own = "Horde"
  end
  return { own, "Neutral", own == "Horde" and "Alliance" or "Horde" }
end

-- How fresh each auction house's data is: the newest full scan kept for it, when, who ran it, how many items.
--   { { house, t, src, items }, ... }
function UI:Freshness()
  local AME, out = ns.AME, {}
  local realm = AME:MarketRealmName()
  for _, house in ipairs(self:SyncHouses()) do
    local shard = ns.ShardKey(realm, house)
    local data = AME:HistoryLoaded() and AME.history.shards[shard]
    local best
    for _, e in ipairs(data and data.raw or {}) do
      if e.k == "full" and (not best or e.t > best.t) then
        best = e
      end
    end
    local index = AME.CachedIndex and AME:CachedIndex(shard)
    out[#out + 1] = { house = house, t = best and best.t, src = best and best.src, items = index and index.count }
  end
  return out
end

-- a player's AME version for their row, then a separator: "0.4.2 (newer)  ·  " - newer than mine in the warning
-- colour, older dim; "" when they haven't said
function UI.SyncVersionText(name)
  local svc = ns.SyncService
  local version = svc.VersionOf and svc:VersionOf(name)
  if not version then
    return ""
  end
  local cmp = ns.Sync.CompareVersions(version, ns.VERSION)
  if cmp == 1 then
    return "|r" .. W.Color("warn", version .. " " .. L["(newer)"]) .. "|cff" .. ns.HEX.dim .. "  ·  "
  end
  return version .. "  ·  "
end

-- a wait in seconds, roughly: "40 s", "12 min", "1 h 50 min"
function UI.Duration(seconds)
  seconds = math.max(0, math.floor(seconds or 0))
  if seconds < 60 then
    return L["%d s"]:format(seconds)
  elseif seconds < 3600 then
    return L["%d min"]:format(math.ceil(seconds / 60))
  end
  local h = math.floor(seconds / 3600)
  local m = math.floor((seconds % 3600) / 60)
  return m > 0 and L["%d h %d min"]:format(h, m) or L["%d h"]:format(h)
end

-- bytes, roughly: "12 KB", "1.4 MB"
function UI.SyncBytes(bytes)
  bytes = bytes or 0
  if bytes >= 1024 * 1024 then
    return ("%.1f MB"):format(bytes / 1024 / 1024)
  end
  return ("%d KB"):format(math.max(1, math.floor(bytes / 1024 + 0.5)))
end

-- what objects are, in words: { s = 1, h = 3 } -> "full scan, 3 hours of prices" (an hour: one hourly price point
-- per item, for the 7D chart; a day: one day's prices)
function UI.SyncKinds(kinds)
  local parts = {}
  local s, h, d = kinds.s or 0, kinds.h or 0, kinds.d or 0
  if s > 0 then
    parts[#parts + 1] = s == 1 and L["full scan"] or L["%d full scans"]:format(s)
  end
  if h > 0 then
    parts[#parts + 1] = h == 1 and L["1 hour of prices"] or L["%d hours of prices"]:format(h)
  end
  if d > 0 then
    parts[#parts + 1] = d == 1 and L["1 day of prices"] or L["%d days of prices"]:format(d)
  end
  return table.concat(parts, ", ")
end

local function houseOf(shard)
  local _, house = ns.SplitShard(shard or "")
  return ns.HOUSE_LABEL[house] or house or "?"
end

-- one object in words: "Horde AH full scan", "Goblin AH hour 14:00", "Alliance AH day Nov 20"
function UI.SyncObject(o)
  local what
  if o.kind == "s" then
    what = L["full scan"]
  elseif o.kind == "h" then
    what = L["hour %s"]:format(date("%H:00", o.ref * 3600))
  else
    what = L["day %s"]:format(date("%b %d", o.ref * 86400))
  end
  return houseOf(o.shard) .. " " .. what
end

-- the transfers under way, as rows: { who, what, frac, left, mine }
function UI.SyncMoving(status)
  local out = {}
  if not status then
    return out
  end
  local pace = ns.SyncV2.PACE
  if status.sending then
    local s = status.sending
    local what = UI.SyncObject(s) .. " " .. L["to the guild"]
    if #(status.queue or {}) > 0 then
      local kinds = {}
      for _, q in ipairs(status.queue) do
        kinds[q.kind] = (kinds[q.kind] or 0) + 1
      end
      what = what .. W.SEP .. L["next: %s"]:format(UI.SyncKinds(kinds))
    end
    out[#out + 1] = {
      who = L["Sending"],
      what = what,
      frac = s.sent / math.max(1, s.n),
      left = L["~%s left"]:format(UI.Duration(math.ceil((status.sendLeft or 0) * pace))),
      mine = true,
    }
  end
  for _, e in ipairs(status.senders or {}) do
    local houses = {}
    for shard in pairs(e.shards or {}) do
      houses[#houses + 1] = houseOf(shard)
    end
    table.sort(houses)
    local what = table.concat(houses, ", ") .. ": " .. UI.SyncKinds(e.kinds or {})
    local left, why = L["~%s left"]:format(UI.Duration(e.secondsLeft)), nil
    if e.state == "turn" then
      -- offered, but the sender is sending other data first: it waits its turn there
      left = W.Color("warn", L["waiting %s"]:format(UI.Duration(e.since)))
      why = L["%s is sending other data first"]:format(e.from)
    elseif e.state == "stalled" then
      left = W.Color("bad", L["stalled %s"]:format(UI.Duration(e.since)))
      why = (e.asked or 0) > 0
          and L["Nothing from %s · asked again %d of %d"]:format(e.from, e.asked, ns.SyncV2.MAX_NACKS)
        or L["Nothing from %s lately"]:format(e.from)
    end
    out[#out + 1] = {
      who = L["From %s"]:format(e.from),
      what = what,
      why = why,
      frac = e.got / math.max(1, e.n),
      left = left,
      from = e.from,
      state = e.state,
    }
  end
  return out
end

UI.SYNC_STATES = {
  receiving = { "good", L["receiving"] },
  offered = { "good", L["offered"] },
  asked = { "dim", L["asked"] },
  waiting = { "dim", L["not asked yet"] },
}

-- a Missing here row's cells, in COLUMNS order (text with colour codes). Their scan says when it was taken ("20 min
-- ago"), not how much newer it is than yours: a duration there read as the time it takes to arrive (Takes)
function UI.SyncMissingCells(r, now)
  local scan = W.NONE
  if r.scan then
    scan = W.Ago(r.scan, now or (GetServerTime and GetServerTime()) or r.scan)
  end
  local count = function(n)
    return n > 0 and W.Thousands(n) or W.NONE
  end
  local size = r.bytes > 0 and ("~" .. UI.SyncBytes(r.bytes)) or W.Dim("?")
  if r.bytes > 0 and r.unknown > 0 then
    size = size .. "+"
  end
  local time = (r.bytes > 0 or r.state == "receiving") and ("~" .. UI.Duration(r.seconds)) or W.Dim("?")
  local state = UI.SYNC_STATES[r.state] or UI.SYNC_STATES.waiting
  return {
    r.from,
    houseOf(r.shard),
    scan,
    count(r.hours),
    count(r.days),
    size,
    time,
    W.Color(state[1], state[2]),
  }
end

-- the line under the table: what's missing in all, its size and how long until you're caught up
function UI.SyncMissingTotal(total)
  local kinds = UI.SyncKinds({ s = total.scans, h = total.hours, d = total.days })
  local parts = { L["In all: %s"]:format(W.Color("white", kinds)) }
  if total.bytes > 0 then
    parts[#parts + 1] =
      L["about %s"]:format(W.Color("white", UI.SyncBytes(total.bytes) .. (total.unknown > 0 and "+" or "")))
    parts[#parts + 1] = L["~%s to catch up"]:format(W.Color("white", UI.Duration(total.seconds)))
  end
  local text = table.concat(parts, W.SEP)
  if total.senders > 1 then
    text = text .. " " .. L["(players send at once)"]
  end
  return text
end

-- what the card shows now (RefreshSync calls it; the layout happens when the section measures itself)
function UI:SyncActivityData()
  local svc = ns.SyncService
  local d = {}
  local now = GetServerTime()
  local nextIn = svc.NextAnnounceIn and svc:NextAnnounceIn(now)
  if nextIn then
    d.next = L["Next announce in %s"]:format(W.Color("white", UI.Duration(nextIn)))
    local every = svc.ANNOUNCE_EVERY or 600
    d.nextFrac = math.max(0, math.min(1, 1 - nextIn / every))
  else
    d.next = W.Dim(L["Sharing is off"])
  end
  local status = svc.V2Status and svc:V2Status()
  d.moving = UI.SyncMoving(status)
  local rows, total = nil, nil
  if svc.V2Missing then
    rows, total = svc:V2Missing()
  end
  d.rows = {}
  for i, r in ipairs(rows or {}) do
    if i <= MAX_MISSING then
      d.rows[i] = UI.SyncMissingCells(r)
    end
  end
  d.more = rows and math.max(0, #rows - MAX_MISSING) or 0
  d.total = rows and #rows > 0 and UI.SyncMissingTotal(total) or nil
  if not svc.v2 then
    d.emptyText = L["Needs the v2 sync protocol (Guild sharing)."]
  elseif not rows then
    d.emptyText = L["Loading your price history..."]
  else
    d.emptyText = L["Nothing: you're up to date."]
  end
  d.receivingFrom, d.catchUp = #(status and status.senders or {}), total and total.seconds or 0
  return d
end
