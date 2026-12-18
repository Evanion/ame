-- The loot council's wire format: Lua values as short strings, and long strings cut into addon-message chunks.
-- Pure.
--   Codec.Encode(value) -> string      nil, booleans, numbers, strings and tables of them
--   Codec.Decode(string) -> value      nil when the string is not one Encode wrote
--   Codec.Split(id, text, size?) -> { chunk, ... }   "<id>:<i>/<n>:<part>", each at most `size` (240) bytes
--   Codec.Joiner() -> j                j:Add(sender, chunk) -> the whole text once its last chunk is in, else nil
local _, ns = ...

local Codec = {}
ns.Codec = Codec

-- numbers: integers as they are, others to six significant digits (scores and percentages)
local function number(n)
  if n == math.floor(n) and math.abs(n) < 2 ^ 53 then
    return ("%d"):format(n)
  end
  return ("%.6g"):format(n)
end

local function encode(v, out)
  local t = type(v)
  if v == nil then
    out[#out + 1] = "Z"
  elseif t == "boolean" then
    out[#out + 1] = v and "T" or "F"
  elseif t == "number" then
    out[#out + 1] = "n" .. number(v) .. ";"
  elseif t == "string" then
    out[#out + 1] = "s" .. #v .. ":" .. v
  elseif t == "table" then
    out[#out + 1] = "{"
    -- the array part first, in order, then the rest sorted, so the same table always encodes the same
    local n = #v
    for i = 1, n do
      encode(v[i], out)
    end
    out[#out + 1] = "!"
    local keys = {}
    for k in pairs(v) do
      if not (type(k) == "number" and k >= 1 and k <= n and k == math.floor(k)) then
        keys[#keys + 1] = k
      end
    end
    table.sort(keys, function(a, b)
      if type(a) == type(b) then
        return a < b
      end
      return type(a) < type(b)
    end)
    for _, k in ipairs(keys) do
      encode(k, out)
      encode(v[k], out)
    end
    out[#out + 1] = "}"
  else
    error("Codec.Encode: cannot encode a " .. t)
  end
end

function Codec.Encode(v)
  local out = {}
  encode(v, out)
  return table.concat(out)
end

-- decode(s, i) -> value, next index; raises on a bad string
local function decode(s, i)
  local c = s:sub(i, i)
  if c == "Z" then
    return nil, i + 1
  elseif c == "T" then
    return true, i + 1
  elseif c == "F" then
    return false, i + 1
  elseif c == "n" then
    local j = assert(s:find(";", i, true))
    return assert(tonumber(s:sub(i + 1, j - 1))), j + 1
  elseif c == "s" then
    local j = assert(s:find(":", i, true))
    local len = assert(tonumber(s:sub(i + 1, j - 1)))
    assert(j + len <= #s)
    return s:sub(j + 1, j + len), j + len + 1
  elseif c == "{" then
    local t, n = {}, 0
    i = i + 1
    while s:sub(i, i) ~= "!" do
      assert(i <= #s)
      n = n + 1
      t[n], i = decode(s, i)
    end
    i = i + 1
    while s:sub(i, i) ~= "}" do
      assert(i <= #s)
      local k
      k, i = decode(s, i)
      t[k], i = decode(s, i)
    end
    return t, i + 1
  end
  error("bad")
end

function Codec.Decode(s)
  if type(s) ~= "string" or s == "" then
    return nil
  end
  local ok, v, i = pcall(decode, s, 1)
  if ok and i == #s + 1 then
    return v
  end
  return nil
end

function Codec.Split(id, text, size)
  size = size or 240
  local head = #(id .. ":999/999:")
  local room = math.max(1, size - head)
  local parts = {}
  for at = 1, math.max(1, #text), room do
    parts[#parts + 1] = text:sub(at, at + room - 1)
  end
  local out = {}
  for i, part in ipairs(parts) do
    out[i] = ("%s:%d/%d:%s"):format(id, i, #parts, part)
  end
  return out
end

-- a joiner keeps the chunks of each sender's messages until the last one is in; an unfinished message is dropped
-- once 60 seconds pass with no chunk for it (now: a clock in seconds, the game's GetTime)
function Codec.Joiner(now)
  local j = { open = {} }
  function j:Add(sender, chunk)
    local id, i, n, part = tostring(chunk):match("^([^:]+):(%d+)/(%d+):(.*)$")
    if not id then
      return nil
    end
    i, n = tonumber(i), tonumber(n)
    local t = now and now() or 0
    for key, m in pairs(self.open) do
      if t - m.at > 60 then
        self.open[key] = nil
      end
    end
    if n == 1 then
      return part
    end
    local key = sender .. "\0" .. id
    local m = self.open[key] or { parts = {}, got = 0 }
    self.open[key] = m
    m.at = t
    if not m.parts[i] then
      m.parts[i], m.got = part, m.got + 1
    end
    if m.got < n then
      return nil
    end
    self.open[key] = nil
    return table.concat(m.parts, "", 1, n)
  end
  return j
end
