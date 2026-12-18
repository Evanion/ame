-- Rolls shared with players who run Gargul: the two of its addon messages that matter here, a roll started and a
-- roll stopped, in the form it sends them. A message is a table, serialized (LibSerialize), compressed (LibDeflate)
-- and sent as AceComm cuts long messages. LOLA writes and reads that form; none of Gargul's code is used. Pure.
--   Gargul.Start(r, to?) -> message       r = { id, secs, note? }; to: the only player it is for
--   Gargul.Stop(to?) -> message
--   Gargul.Pack(message, libs) -> text    libs = { serialize = LibSerialize, deflate = LibDeflate }
--   Gargul.Unpack(text, libs) -> message or nil
--   Gargul.Split(text) -> { chunk, ... }  each at most 255 bytes
--   Gargul.Joiner(now) -> j               j:Add(sender, chunk) -> the whole text once its last chunk is in, else nil
--   Gargul.Read(message, me, sender, cache) -> roll or nil
--       { kind = "stop" } | { kind = "start", id, secs, note?, buttons = { { label, lo, hi } }, bonus? }
--       bonus = "unknown": the loot master gives bonus rolls, and LOLA has not been told the player's range
--       cache: kept between rolls by the caller: each sender's last bonus ranges, sent only when they change
local _, ns = ...

local Gargul = { PREFIX = "GargulComm2" }
ns.Gargul = Gargul

local START, STOP = 10, 11
local MAX = 8 * 1024 -- a roll is far smaller: longer messages are Gargul's other data, not read
local CHUNK = 255
local FIRST, NEXT, LAST, ESCAPE = "\1", "\2", "\3", "\4"

-- label, lowest, highest, sort order, for off spec, gives a +1: LOLA's own two rolls
local function brackets()
  return { { "MS", 1, ns.Rolls.MS, 2, false, false }, { "OS", 1, ns.Rolls.OS, 3, true, false } }
end

-- lola: so that LOLA, which hears of the roll from LOLA itself, knows the message for its own
function Gargul.Start(r, to)
  return {
    a = START,
    b = { item = "item:" .. r.id, time = r.secs, note = r.note, SupportedRolls = brackets(), lola = true },
    r = to,
  }
end

function Gargul.Stop(to)
  return { a = STOP, b = { lola = true }, r = to }
end

function Gargul.Pack(message, libs)
  local packed = libs.deflate:CompressDeflate(libs.serialize:Serialize(message), { level = 5 })
  return libs.deflate:EncodeForWoWAddonChannel(packed)
end

function Gargul.Unpack(text, libs)
  local ok, message = pcall(function()
    local packed = assert(libs.deflate:DecodeForWoWAddonChannel(text))
    local read, value = libs.serialize:Deserialize((assert(libs.deflate:DecompressDeflate(packed))))
    return read and value
  end)
  return ok and type(message) == "table" and message or nil
end

-- ------------------------------------------------------------------------------------------------- chunks

-- a first byte of 1 to 9 marks a chunk: the first, the next and the last of several, or a text that happens to
-- start with such a byte
function Gargul.Split(text)
  local marked = text:find("^[\1-\9]") ~= nil
  if #text + (marked and 1 or 0) <= CHUNK then
    return { marked and (ESCAPE .. text) or text }
  end
  local out, room = {}, CHUNK - 1
  for at = 1, #text, room do
    local mark = at == 1 and FIRST or (at + room > #text and LAST or NEXT)
    out[#out + 1] = mark .. text:sub(at, at + room - 1)
  end
  return out
end

function Gargul.Joiner(now)
  local j = { open = {} }
  function j:Add(sender, chunk)
    local mark = chunk:match("^[\1-\9]")
    if not mark then
      return chunk
    end
    local part, t = chunk:sub(2), now and now() or 0
    if mark == ESCAPE then
      return part
    end
    for key, m in pairs(self.open) do
      if t - m.at > 60 then
        self.open[key] = nil
      end
    end
    local m = self.open[sender]
    if mark == FIRST then
      m = { size = 0 }
      self.open[sender] = m
    end
    if not m or (mark ~= FIRST and mark ~= NEXT and mark ~= LAST) then
      return nil
    end
    m.at, m.size = t, m.size + #part
    if m.size > MAX then
      self.open[sender] = nil -- not a roll: the rest of it is dropped as it comes
      return nil
    end
    m[#m + 1] = part
    if mark == LAST then
      self.open[sender] = nil
      return table.concat(m)
    end
  end
  return j
end

-- ------------------------------------------------------------------------------------------------- reading

local function same(a, b)
  return type(a) == "string" and type(b) == "string" and a:lower():gsub("%-", " ") == b:lower():gsub("%-", " ")
end

-- another player's words on our buttons and lines: no colour, texture or link codes
local function plain(s)
  return type(s) == "string" and (s:gsub("|", "||"):gsub("%c", " ")):match("^%s*(.-)%s*$") or ""
end

local function button(label, lo, hi)
  label, lo, hi = plain(label), tonumber(lo), tonumber(hi)
  if label == "" or not lo or not hi then
    return nil
  end
  lo, hi = math.floor(lo), math.floor(hi)
  if lo < 0 or hi < lo or hi > 1000000 then
    return nil -- the game takes no such roll
  end
  return { label = #label <= 24 and label or (lo .. "-" .. hi), lo = lo, hi = hi }
end

-- Bonus(b, me, sender, cache) -> the player's bonus button | nil, "unknown"
local function bonus(b, me, sender, cache)
  if type(b) ~= "table" or type(b.i) ~= "string" or b.i == "" then
    return nil
  end
  if type(b.R) == "table" then
    local mine
    for player, range in pairs(b.R) do
      if same(player, me) then
        mine = range
      end
    end
    cache[sender] = { h = b.h, r = type(mine) == "string" and mine or nil }
  end
  local known = cache[sender]
  if not known or known.h ~= b.h then
    return nil, "unknown"
  end
  local lo, hi = (known.r or ""):match("^(%d+)%-(%d+)$")
  return lo and button(b.i, lo, hi) or nil
end

function Gargul.Read(message, me, sender, cache)
  local c = message.b
  if message.r and not same(message.r, me) then
    return nil
  end
  if type(c) == "table" and c.lola then
    return nil
  end
  if message.a == STOP then
    return { kind = "stop" }
  end
  if message.a ~= START or type(c) ~= "table" then
    return nil
  end
  local id = tonumber(c.item) or tonumber(tostring(c.item):match("item:(%d+)"))
  local secs = tonumber(c.time)
  if not id or not secs or secs < 1 or secs > 3600 then
    return nil
  end
  local out = { kind = "start", id = id, secs = math.floor(secs), buttons = {} }
  local note = plain(c.note)
  out.note = note ~= "" and note or nil
  local extra
  extra, out.bonus = bonus(c.b, me, sender, cache)
  for i = 1, 10 do
    local row = type(c.SupportedRolls) == "table" and c.SupportedRolls[i]
    local b = type(row) == "table" and button(row[1], row[2], row[3])
    if b then
      out.buttons[#out.buttons + 1] = b
      if extra and extra.label == b.label then
        extra = nil
      end
    end
  end
  out.buttons[#out.buttons + 1] = extra
  return out
end
