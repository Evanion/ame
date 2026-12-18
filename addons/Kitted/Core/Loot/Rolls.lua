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
  if old then
    old.again = (old.again or 0) + 1 -- the first roll counts
    return nil
  end
  roll.rolls[player] = { v = v, max = hi }
  return hi == Rolls.MS and "ms" or "os"
end

local function isReserved(roll, player)
  for _, p in ipairs(roll.reserved or {}) do
    if p:lower() == player:lower() then
      return true
    end
  end
  return false
end

function Rolls.Order(roll, plus)
  plus = plus or {}
  local reservedItem = #(roll.reserved or {}) > 0
  local rows = {}
  local back = roll.back or {}
  for player, r in pairs(roll.rolls) do
    local sr = isReserved(roll, player)
    rows[#rows + 1] = {
      player = player,
      kind = r.max == Rolls.MS and "ms" or "os",
      v = r.v,
      plus = plus[player] or 0,
      sr = sr,
      again = r.again,
      -- taken back from them: the next one wins
      out = back[player] and "taken back" or (reservedItem and not sr and "not reserved") or nil,
    }
  end
  table.sort(rows, function(a, b)
    if (a.out == nil) ~= (b.out == nil) then
      return a.out == nil
    end
    if a.kind ~= b.kind then
      return a.kind == "ms"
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
function Rolls.AwardFor(row)
  local how = row.sr and "sr" or row.kind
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
