-- The text of the sync messages (pure). docs/spec.md, "Sync".
--
--   entry    "1|E|<+ or ->|<t>|<at>|<name>|<who>|<by>|<note>"
--   manifest "1|M|<version>|<sum>,<sum>,..."                    one checksum per bucket
--   index    "1|I|<bucket>|<sum>|<after>|<upto>|<key:t:check,...>"  my entries of one bucket, for the keys after
--            <after> up to <upto> (empty: from the start, to the end)
--
-- Numbers are base 36. A message is at most 255 bytes: an entry always fits (names 32 bytes, a note 100), an
-- index is cut into pages by key.
local _, ns = ...
local List = ns.List

local P = {}
ns.Protocol = P

P.PREFIX = "BLKLST"
P.PROTO = "1"
P.MAX = 255

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

function P.To36(n)
  n = math.floor(tonumber(n) or 0)
  if n <= 0 then
    return "0"
  end
  local out = ""
  while n > 0 do
    local d = n % 36
    out = DIGITS:sub(d + 1, d + 1) .. out
    n = (n - d) / 36
  end
  return out
end

function P.From36(s)
  if type(s) ~= "string" or not s:match("^[0-9a-z]+$") or #s > 10 then
    return nil
  end
  return tonumber(s, 36)
end

local function split(s, sep, max)
  local out, start = {}, 1
  while true do
    local at = (not max or #out < max - 1) and s:find(sep, start, true)
    if not at then
      out[#out + 1] = s:sub(start)
      return out
    end
    out[#out + 1] = s:sub(start, at - 1)
    start = at + 1
  end
end
P.Split = split

function P.Entry(e)
  return table.concat({
    P.PROTO,
    "E",
    e.del and "-" or "+",
    P.To36(e.t),
    P.To36(e.at or e.t),
    List.Clean(e.name, List.NAME_MAX),
    List.Clean(e.who, List.NAME_MAX),
    List.Clean(e.by or e.who, List.NAME_MAX),
    List.Clean(e.note, List.NOTE_MAX),
  }, "|")
end

function P.Manifest(version, sums)
  local parts = {}
  for i = 1, List.BUCKETS do
    parts[i] = P.To36(sums[i] or 0)
  end
  return table.concat({ P.PROTO, "M", List.Clean(version, 16), table.concat(parts, ",") }, "|")
end

-- the pages of one bucket's index (List:Index): a list of messages, at least one
function P.Index(bucket, sum, index)
  local pages = {}
  local head = table.concat({ P.PROTO, "I", P.To36(bucket), P.To36(sum) }, "|") .. "|"
  local after, i = "", 1
  repeat
    local items, len = {}, #head + #after + 2
    local upto = ""
    while i <= #index do
      local it = index[i]
      local text = it.key .. ":" .. P.To36(it.t) .. ":" .. P.To36(it.check)
      -- room for this item and for its key as the page's <upto>
      if #items > 0 and len + #text + 1 + #it.key > P.MAX then
        break
      end
      items[#items + 1] = text
      len = len + #text + 1
      upto = it.key
      i = i + 1
    end
    if i > #index then
      upto = "" -- the last page runs to the end
    end
    pages[#pages + 1] = head .. after .. "|" .. upto .. "|" .. table.concat(items, ",")
    after = upto
  until i > #index
  return pages
end

-- a message as a table { type = "entry" | "manifest" | "index", ... }, or nil when it is not one of ours
function P.Decode(text)
  if type(text) ~= "string" or #text > P.MAX then
    return nil
  end
  local kind = text:match("^" .. P.PROTO .. "|(%u)|")
  if kind == "E" then
    local f = split(text, "|", 9)
    local t, at = P.From36(f[4]), P.From36(f[5])
    if #f < 9 or (f[3] ~= "+" and f[3] ~= "-") or not t or not at or f[6] == "" or f[7] == "" then
      return nil
    end
    return {
      type = "entry",
      entry = {
        del = f[3] == "-" or nil,
        t = t,
        at = at,
        name = f[6],
        who = f[7],
        by = f[8] ~= "" and f[8] or f[7],
        note = List.Clean(f[9], List.NOTE_MAX),
      },
    }
  elseif kind == "M" then
    local f = split(text, "|")
    if #f ~= 4 then
      return nil
    end
    local sums = {}
    for i, s in ipairs(split(f[4], ",")) do
      sums[i] = P.From36(s)
      if not sums[i] then
        return nil
      end
    end
    if #sums ~= List.BUCKETS then
      return nil
    end
    return { type = "manifest", version = f[3], sums = sums }
  elseif kind == "I" then
    local f = split(text, "|")
    local bucket, sum = P.From36(f[3]), P.From36(f[4])
    if #f ~= 7 or not bucket or bucket >= List.BUCKETS or not sum then
      return nil
    end
    local items = {}
    if f[7] ~= "" then
      for _, item in ipairs(split(f[7], ",")) do
        local key, t, check = item:match("^([^:]+):([0-9a-z]+):([0-9a-z]+)$")
        t, check = P.From36(t), P.From36(check)
        if not key or not t or not check then
          return nil
        end
        items[key] = { t = t, check = check }
      end
    end
    return { type = "index", bucket = bucket, sum = sum, after = f[5], upto = f[6], items = items }
  end
  return nil
end

-- "0.2.1" against "0.10": 1, 0 or -1
function P.CompareVersions(a, b)
  local x, y = split(tostring(a), "."), split(tostring(b), ".")
  for i = 1, math.max(#x, #y) do
    local m, n = tonumber((x[i] or "0"):match("^%d+")) or 0, tonumber((y[i] or "0"):match("^%d+")) or 0
    if m ~= n then
      return m > n and 1 or -1
    end
  end
  return 0
end
