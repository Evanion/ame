-- Loot by rolls (boards "Rolls", "Awards", "Loot in chat"): for raids without the loot council. One item at a time:
-- the loot master starts a roll, players /roll (1-100 for main spec, 1-99 for off spec), and Kitted orders them: when
-- the item is soft reserved, only those who reserved it; then main spec before off spec; fewer +1s first (a +1 for
-- each main spec item won tonight); then the higher roll. Pure.
--
-- roll  = { key, id, boss?, t, closes, reserved = { player, ... }, rolls = { [player] = { v, max, again? } }, award? }
-- award = { p, how = "sr" | "ms" | "os" | "free", v?, plus? (the +1 it added) }
--   Rolls.Pattern(format) -> a Lua pattern for the game's RANDOM_ROLL_RESULT ("%s rolls %d (%d-%d)")
--   Rolls.Parse(text, pattern) -> player, roll, min, max
--   Rolls.Add(roll, player, v, min, max) -> "ms" | "os" | nil (not a loot roll, or a second roll: kept as again)
--   Rolls.Order(roll, plus) -> rows: { player, kind, v, plus, sr, out = why it does not count? }, the winner first
--   Rolls.How(award) -> "soft reserve, MS 64" / "MS 97" / "OS 88"
--   Rolls.Csv(awards, name) -> the loot report; awards = { { t, p, id, how, gp?, v? } }, name(id) -> the item's name
local _, ns = ...

local Rolls = {}
ns.Rolls = Rolls

Rolls.MS, Rolls.OS = 100, 99 -- the top of each roll
Rolls.TIME = 20 -- seconds to roll

-- Pattern(format): "%s rolls %d (%d-%d)" -> "^(.+) rolls (%d+) %((%d+)%-(%d+)%)$"
function Rolls.Pattern(format)
  format = format or "%s rolls %d (%d-%d)"
  local p = format:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
  p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
  return "^" .. p .. "$"
end

function Rolls.Parse(text, pattern)
  if type(text) ~= "string" then
    return nil
  end
  local player, v, lo, hi = text:match(pattern)
  if not player then
    return nil
  end
  return player, tonumber(v), tonumber(lo), tonumber(hi)
end

function Rolls.New(key, id, t, closes, reserved, boss)
  return { key = key, id = id, boss = boss, t = t, closes = closes, reserved = reserved or {}, rolls = {} }
end

function Rolls.Add(roll, player, v, lo, hi)
  if lo ~= 1 or (hi ~= Rolls.MS and hi ~= Rolls.OS) or not v then
    return nil
  end
  local old = roll.rolls[player]
  if old and old.pass then
    old = nil -- passed, then rolled after all: the roll counts
  end
  if old then
    old.again = (old.again or 0) + 1 -- the first roll counts
    return nil
  end
  roll.rolls[player] = { v = v, max = hi }
  return hi == Rolls.MS and "ms" or "os"
end

-- Pass(roll, player): a raider pressed Pass (their Kitted tells the loot master); a roll of theirs stays
function Rolls.Pass(roll, player)
  if not roll.rolls[player] then
    roll.rolls[player] = { pass = true }
  end
end

local function isReserved(roll, player)
  for _, p in ipairs(roll.reserved or {}) do
    if p:lower() == player:lower() then
      return true
    end
  end
  return false
end

-- Reserved(roll) -> whether only the reservers win: the item is soft reserved, not opened to all, and a
-- reserver in the raid has rolled (none rolled, or all passed: MS and OS for everyone)
function Rolls.Reserved(roll)
  if roll.open or #(roll.reserved or {}) == 0 then
    return false
  end
  for player, r in pairs(roll.rolls) do
    if not r.pass and isReserved(roll, player) then
      return true
    end
  end
  return false
end

local RANK = { ms = 1, os = 2, pass = 3 }

function Rolls.Order(roll, plus)
  plus = plus or {}
  local reservedItem = Rolls.Reserved(roll)
  local rows = {}
  local back, only = roll.back or {}, nil
  if roll.only then
    only = {}
    for _, p in ipairs(roll.only) do
      only[p] = true
    end
  end
  for player, r in pairs(roll.rolls) do
    local sr = isReserved(roll, player)
    local kind = r.pass and "pass" or (only and only[player] and roll.tieKind) or (r.max == Rolls.MS and "ms" or "os")
    rows[#rows + 1] = {
      player = player,
      kind = kind,
      v = r.v or 0,
      plus = plus[player] or 0,
      sr = sr,
      again = r.again,
      -- taken back from them: the next one wins
      out = back[player] and "taken back"
        or (r.pass and "passed")
        or (only and not only[player] and "not in the tie")
        or (reservedItem and not sr and "not reserved")
        or nil,
    }
  end
  table.sort(rows, function(a, b)
    if (a.out == nil) ~= (b.out == nil) then
      return a.out == nil
    end
    if a.kind ~= b.kind then
      return RANK[a.kind] < RANK[b.kind]
    end
    if a.plus ~= b.plus then
      return a.plus < b.plus
    end
    if a.v ~= b.v then
      return a.v > b.v
    end
    return a.player < b.player
  end)
  return rows
end

-- Tie(order) -> the players tied at the top (same spec, +1s and roll), when two or more are
function Rolls.Tie(order)
  local top = order[1]
  if not top or top.out or top.kind == "pass" then
    return nil
  end
  local tied = {}
  for _, row in ipairs(order) do
    if not row.out and row.kind == top.kind and row.plus == top.plus and row.v == top.v and row.sr == top.sr then
      tied[#tied + 1] = row.player
    end
  end
  return #tied > 1 and tied or nil
end

-- RollOff(roll, tied, t, closes): only the tied roll again; their first rolls are kept in roll.first
function Rolls.RollOff(roll, tied, kind, t, closes)
  roll.first = roll.first or roll.rolls
  roll.rolls, roll.only, roll.tieKind, roll.t, roll.closes = {}, tied, kind, t, closes
end

-- Disenchanter(text, raid) -> the raid member the Disenchanter field names: their whole name, or the start
-- of it ("Kaelith" for "Kaelith Dawnmere"), when only one fits
function Rolls.Disenchanter(text, raid)
  text = type(text) == "string" and text:match("^%s*(.-)%s*$"):lower() or ""
  if text == "" then
    return nil
  end
  local found
  for _, p in ipairs(raid or {}) do
    local low = p:lower()
    if low == text then
      return p
    elseif low:sub(1, #text) == text and (low:sub(#text + 1, #text + 1) == " " or #low == #text) then
      if found then
        return nil
      end
      found = p
    end
  end
  return found
end

-- AwardFor(roll, row) -> the award a row wins: a reserve or off spec adds no +1
-- reserved: false when the item went to MS and OS for everyone (a reserver who wins it then wins it on MS)
function Rolls.AwardFor(row, reserved)
  local how = row.kind == "pass" and "free" or (row.sr and reserved ~= false and "sr") or row.kind
  return { p = row.player, how = how, v = row.v, plus = how == "ms" and 1 or nil }
end

function Rolls.How(award)
  local kind = award.how == "os" and "OS" or "MS"
  if award.how == "free" then
    return "given"
  elseif award.how == "de" then
    return "disenchant"
  elseif award.how == "council" then
    return ("loot council, %d GP"):format(award.gp or 0)
  end
  local text = award.v and (kind .. " " .. award.v) or kind
  return award.how == "sr" and ("soft reserve, " .. text) or text
end

local function csv(v)
  v = tostring(v or "")
  if v:find('[,"\n]') then
    return '"' .. v:gsub('"', '""') .. '"'
  end
  return v
end

-- the loot report in RCLootCouncil's CSV layout, which loot sites such as oxm.gg read; each award's id
-- (its time and item) stays the same from one export to the next, so a site skips what it has already
local HEADER = "player,date,time,id,item,itemID,itemString,response,votes,class,instance,boss,difficultyID,"
  .. "mapID,groupSize,gear1,gear2,responseID,isAwardReason,subType,equipLoc,note,owner"
local RESPONSE = {
  sr = "Soft reserve",
  ms = "Main spec",
  os = "Off spec",
  council = "Loot council",
  free = "Given",
  de = "Disenchant",
}
local RESPONSE_ID = { sr = 1, ms = 1, os = 2, council = 1 }

-- Csv(awards, o) -> the loot report; o.date(t) -> "2026/12/18", "22:41:05"; o.item(id) -> link, subType,
-- equipLoc; o.class(player) -> "PRIEST"
function Rolls.Csv(awards, o)
  o = o or {}
  local lines = { HEADER }
  for _, a in ipairs(awards) do
    local day, time = "", ""
    if o.date then
      day, time = o.date(a.t)
    end
    local link, subType, equipLoc
    if o.item then
      link, subType, equipLoc = o.item(a.id)
    end
    local row = {
      a.p,
      day,
      time,
      ("%d-%d"):format(a.t or 0, a.id or 0),
      link or "",
      a.id,
      "item:" .. tostring(a.id),
      RESPONSE[a.how] or a.how,
      0,
      o.class and o.class(a.p) or "",
      "",
      "",
      "",
      "",
      "",
      "",
      "",
      RESPONSE_ID[a.how] or "",
      "false",
      subType or "",
      equipLoc or "",
      Rolls.How(a),
      "",
    }
    for i, v in ipairs(row) do
      row[i] = csv(v)
    end
    lines[#lines + 1] = table.concat(row, ",")
  end
  return table.concat(lines, "\n")
end
