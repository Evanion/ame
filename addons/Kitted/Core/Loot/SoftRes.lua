-- Soft reserves for loot by rolls (boards "Soft reserves", "Loot in chat"): read from what softres.it gives loot
-- addons, a block of base64 text holding zlib-compressed JSON, or its plain JSON or CSV. Pure: the zlib step is passed
-- in (Game/Rolls.lua: LibDeflate).
--
--   SoftRes.Read(text, inflate) -> sr, or nil and why
--     sr = { id, url, t, by = { [player] = { [itemId] = times } }, names = { [lower name] = player },
--            items = { [itemId] = { player, ... } }, hard = { [itemId] = { for, note } }, plus = { [player] = n },
--            count, players }
--   SoftRes.Who(sr, id) -> { player, ... }, by name    SoftRes.Of(sr, player) -> { { id, times } }, by id
--   SoftRes.Missing(sr, raid) -> the players in the raid with no reserve, by name
--   SoftRes.Base64(text) -> bytes or nil               SoftRes.Json(text) -> value or nil
local _, ns = ...

local SoftRes = {}
ns.SoftRes = SoftRes

-- ------------------------------------------------------------------------------------------------- base64

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_VALUE = {}
for i = 1, #B64 do
  B64_VALUE[B64:byte(i)] = i - 1
end
B64_VALUE[("-"):byte()], B64_VALUE[("_"):byte()] = 62, 63 -- the URL-safe alphabet too

function SoftRes.Base64(text)
  if type(text) ~= "string" then
    return nil
  end
  text = text:gsub("%s", ""):gsub("=+$", "")
  if text == "" or #text % 4 == 1 then
    return nil
  end
  local out, bits, nbits = {}, 0, 0
  for i = 1, #text do
    local v = B64_VALUE[text:byte(i)]
    if not v then
      return nil
    end
    bits, nbits = bits * 64 + v, nbits + 6
    if nbits >= 8 then
      nbits = nbits - 8
      local byte = math.floor(bits / 2 ^ nbits)
      out[#out + 1] = string.char(byte)
      bits = bits - byte * 2 ^ nbits
    end
  end
  return table.concat(out)
end

-- ------------------------------------------------------------------------------------------------- JSON

local function utf8(code)
  if code < 0x80 then
    return string.char(code)
  elseif code < 0x800 then
    return string.char(0xC0 + math.floor(code / 0x40), 0x80 + code % 0x40)
  elseif code < 0x10000 then
    return string.char(0xE0 + math.floor(code / 0x1000), 0x80 + math.floor(code / 0x40) % 0x40, 0x80 + code % 0x40)
  end
  return string.char(
    0xF0 + math.floor(code / 0x40000),
    0x80 + math.floor(code / 0x1000) % 0x40,
    0x80 + math.floor(code / 0x40) % 0x40,
    0x80 + code % 0x40
  )
end

local ESCAPES = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }

-- Json(text) -> the value (null is nil, so a key whose value is null is left out), or nil when it is not JSON
function SoftRes.Json(text)
  if type(text) ~= "string" then
    return nil
  end
  local pos = 1
  local value
  local function skip()
    pos = text:find("[^ \t\r\n]", pos) or #text + 1
  end
  local function str()
    local out = {}
    pos = pos + 1
    while true do
      local c = text:sub(pos, pos)
      if c == "" then
        error("string")
      elseif c == '"' then
        pos = pos + 1
        return table.concat(out)
      elseif c == "\\" then
        local e = text:sub(pos + 1, pos + 1)
        if e == "u" then
          local code = tonumber(text:sub(pos + 2, pos + 5), 16) or error("escape")
          pos = pos + 6
          if code >= 0xD800 and code < 0xDC00 and text:sub(pos, pos + 1) == "\\u" then
            local low = tonumber(text:sub(pos + 2, pos + 5), 16) or 0
            code, pos = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00), pos + 6
          end
          out[#out + 1] = utf8(code)
        else
          out[#out + 1] = ESCAPES[e] or error("escape")
          pos = pos + 2
        end
      else
        local stop = text:find('["\\]', pos) or #text + 1
        out[#out + 1] = text:sub(pos, stop - 1)
        pos = stop
      end
    end
  end
  function value()
    skip()
    local c = text:sub(pos, pos)
    if c == "{" then
      local t = {}
      pos = pos + 1
      skip()
      if text:sub(pos, pos) == "}" then
        pos = pos + 1
        return t
      end
      while true do
        skip()
        if text:sub(pos, pos) ~= '"' then
          error("key")
        end
        local k = str()
        skip()
        if text:sub(pos, pos) ~= ":" then
          error(":")
        end
        pos = pos + 1
        t[k] = value()
        skip()
        local sep = text:sub(pos, pos)
        pos = pos + 1
        if sep == "}" then
          return t
        elseif sep ~= "," then
          error(",")
        end
      end
    elseif c == "[" then
      local t, n = {}, 0
      pos = pos + 1
      skip()
      if text:sub(pos, pos) == "]" then
        pos = pos + 1
        return t
      end
      while true do
        n = n + 1
        t[n] = value()
        skip()
        local sep = text:sub(pos, pos)
        pos = pos + 1
        if sep == "]" then
          return t
        elseif sep ~= "," then
          error(",")
        end
      end
    elseif c == '"' then
      return str()
    elseif text:sub(pos, pos + 3) == "true" then
      pos = pos + 4
      return true
    elseif text:sub(pos, pos + 4) == "false" then
      pos = pos + 5
      return false
    elseif text:sub(pos, pos + 3) == "null" then
      pos = pos + 4
      return nil
    end
    local num = text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
    if not num or num == "" or num == "-" then
      error("value")
    end
    pos = pos + #num
    return tonumber(num) or error("number")
  end
  local ok, v = pcall(value)
  if not ok then
    return nil
  end
  skip()
  return pos > #text and v or nil
end

-- ------------------------------------------------------------------------------------------------- reading

local function new()
  return { by = {}, names = {}, class = {}, items = {}, hard = {}, plus = {}, count = 0, players = 0 }
end

local function add(sr, player, id, times)
  player = type(player) == "string" and strtrim and strtrim(player) or player
  if type(player) ~= "string" or player == "" or not id or id <= 0 then
    return false
  end
  local key = player:lower()
  player = sr.names[key] or player
  if not sr.by[player] then
    sr.by[player], sr.names[key] = {}, player
    sr.players = sr.players + 1
  end
  local mine = sr.by[player]
  if not mine[id] then
    sr.items[id] = sr.items[id] or {}
    table.insert(sr.items[id], player)
  end
  mine[id] = (mine[id] or 0) + (times or 1)
  sr.count = sr.count + (times or 1)
  return true
end

local function fromData(data)
  if type(data) ~= "table" or type(data.softreserves) ~= "table" then
    return nil, "no soft reserves in it"
  end
  local sr = new()
  local meta = type(data.metadata) == "table" and data.metadata or {}
  sr.id = meta.id and tostring(meta.id) or nil
  sr.url = type(meta.url) == "string" and meta.url or (sr.id and ("https://softres.it/raid/" .. sr.id)) or nil
  sr.t = tonumber(meta.updated_at or meta.updatedAt)
  for _, e in ipairs(data.softreserves) do
    if type(e) == "table" and type(e.name) == "string" then
      for _, it in ipairs(type(e.items) == "table" and e.items or {}) do
        add(sr, e.name, tonumber(type(it) == "table" and it.id or it))
      end
      local real = sr.names[e.name:lower()]
      if real and type(e.class) == "string" and e.class ~= "" then
        sr.class[real] = e.class:upper():gsub("[^A-Z]", "")
      end
      local plus = tonumber(e.plusOnes)
      if plus and plus > 0 and sr.by[sr.names[e.name:lower()] or ""] then
        sr.plus[sr.names[e.name:lower()]] = math.floor(plus)
      end
    end
  end
  for _, e in ipairs(type(data.hardreserves) == "table" and data.hardreserves or {}) do
    local id = type(e) == "table" and tonumber(e.id)
    if id and id > 0 then
      sr.hard[id] = { ["for"] = e["for"] and tostring(e["for"]) or nil, note = e.note and tostring(e.note) or nil }
    end
  end
  return sr
end

local function split(line)
  local out = {}
  for _, field in (line .. ","):gmatch('%s*("?)(.-)%1%s*,') do
    out[#out + 1] = field
  end
  return out
end

-- a CSV with a header naming its columns: the item's id ("ID", "ItemId") and the player ("Attendee", "Name")
local function fromCsv(text)
  local lines = {}
  for line in text:gmatch("[^\r\n]+") do
    lines[#lines + 1] = line
  end
  local head = lines[1] and split(lines[1]) or {}
  local idCol, nameCol
  for i, h in ipairs(head) do
    h = h:lower():gsub("[%s_]", "")
    if h == "id" or h == "itemid" then
      idCol = idCol or i
    elseif h == "attendee" or h == "name" or h == "player" or h == "character" then
      nameCol = nameCol or i
    end
  end
  if not (idCol and nameCol) then
    return nil, "not a soft reserve export"
  end
  local sr = new()
  sr.skipped = 0
  for i = 2, #lines do
    local f = split(lines[i])
    if not add(sr, f[nameCol], tonumber(f[idCol] or "")) then
      sr.skipped = sr.skipped + 1
    end
  end
  return sr
end

function SoftRes.Read(text, inflate)
  if type(text) ~= "string" then
    return nil, "nothing pasted"
  end
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then
    return nil, "nothing pasted"
  end
  local sr, why
  if text:sub(1, 1) == "{" then
    sr, why = fromData(SoftRes.Json(text))
  elseif text:find(",", 1, true) and text:find("\n", 1, true) then
    sr, why = fromCsv(text)
  else
    local bytes = SoftRes.Base64(text)
    local json = bytes and inflate and inflate(bytes)
    if not json then
      return nil, "Kitted cannot read it: paste all of softres.it's Gargul export, as it is"
    end
    sr, why = fromData(SoftRes.Json(json))
  end
  if not sr then
    return nil, why
  end
  if sr.count == 0 then
    return nil, "no one has reserved anything in it"
  end
  return sr
end

-- FromBy(by, id, url, hard) -> the soft reserves another player's Kitted shared ({ [player] = { [itemId] = times } })
function SoftRes.FromBy(by, id, url, hard)
  local sr = new()
  sr.id, sr.url = id, url
  for player, items in pairs(type(by) == "table" and by or {}) do
    for itemId, times in pairs(type(items) == "table" and items or {}) do
      add(sr, player, tonumber(itemId), tonumber(times) or 1)
    end
  end
  for itemId, h in pairs(type(hard) == "table" and hard or {}) do
    if tonumber(itemId) and type(h) == "table" then
      sr.hard[tonumber(itemId)] = h
    end
  end
  return sr
end

-- ------------------------------------------------------------------------------------------------- asking

function SoftRes.Who(sr, id)
  local out = {}
  for _, p in ipairs(sr and sr.items[id] or {}) do
    out[#out + 1] = p
  end
  table.sort(out)
  return out
end

-- Has(sr, player, id) -> how many times the player reserved the item (0: not)
function SoftRes.Has(sr, player, id)
  local real = sr and player and sr.names[player:lower()]
  return real and sr.by[real][id] or 0
end

function SoftRes.Of(sr, player)
  local real = sr and player and sr.names[player:lower()]
  local out = {}
  for id, times in pairs(real and sr.by[real] or {}) do
    out[#out + 1] = { id = id, times = times }
  end
  table.sort(out, function(a, b)
    return a.id < b.id
  end)
  return out
end

function SoftRes.Missing(sr, raid)
  local out = {}
  for _, p in ipairs(raid or {}) do
    if not (sr and sr.names[p:lower()]) then
      out[#out + 1] = p
    end
  end
  table.sort(out)
  return out
end
