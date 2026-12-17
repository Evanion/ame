-- Pawn scale strings, read and written, so scales move between Kitted and Pawn:
--   ( Pawn: v1: "Name": Stat=1.5, Other=0.4, Class=Druid )
-- Kitted's own reading of the published format, not Pawn's code. Hit, crit, haste and expertise weights are per 1%
-- in Pawn, as Forever's tooltips show them, and per rating point inside Kitted (Stats.PER_PCT). Pure.
local _, ns = ...

local Pawn = {}
ns.Pawn = Pawn

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Parse(text) -> scale, unknown | nil, reason
-- scale = { name, weights = { [stat] = number }, class?, spec? }; unknown lists the entries Kitted skipped.
function Pawn.Parse(text)
  if type(text) ~= "string" then
    return nil, "not text"
  end
  local body = text:match("%(%s*Pawn%s*:%s*v1%s*:(.*)%)")
  if not body then
    return nil, "not a Pawn scale string"
  end
  local name, rest = body:match('^%s*"(.-)"%s*:(.*)$')
  if not name then
    return nil, "no scale name"
  end
  local scale = { name = name, weights = {} }
  local unknown = {}
  for entry in rest:gmatch("[^,]+") do
    local key, value = entry:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if key then
      local lower = key:lower()
      local stat = ns.Stats.FROM_PAWN[lower]
      local number = tonumber(value)
      if lower == "class" then
        scale.class = value
      elseif lower == "spec" then
        scale.spec = value
      elseif stat and number then
        number = ns.Stats.RatingWeight(stat, number) -- Pawn's hit, crit, haste, expertise: per 1%
        -- two Pawn names for one stat (SpellHasteRating and HasteRating): the larger weight counts once
        if not scale.weights[stat] or number > scale.weights[stat] then
          scale.weights[stat] = number
        end
      else
        unknown[#unknown + 1] = trim(entry)
      end
    elseif trim(entry) ~= "" then
      unknown[#unknown + 1] = trim(entry)
    end
  end
  return scale, unknown
end

-- Format(scale) -> the scale as a Pawn string; stats in a fixed order so the text is stable
function Pawn.Format(scale)
  local names = {}
  for stat in pairs(scale.weights) do
    if ns.Stats.TO_PAWN[stat] then
      names[#names + 1] = stat
    end
  end
  table.sort(names, function(a, b)
    local wa, wb = ns.Stats.PawnWeight(a, scale.weights[a]), ns.Stats.PawnWeight(b, scale.weights[b])
    if wa ~= wb then
      return wa > wb
    end
    return a < b
  end)
  local parts = {}
  for _, stat in ipairs(names) do
    local w = ns.Stats.PawnWeight(stat, scale.weights[stat])
    w = math.floor(w * 10000 + 0.5) / 10000
    parts[#parts + 1] = ns.Stats.TO_PAWN[stat] .. "=" .. (w == math.floor(w) and ("%d"):format(w) or ("%g"):format(w))
  end
  if scale.class then
    parts[#parts + 1] = "Class=" .. scale.class
  end
  if scale.spec then
    parts[#parts + 1] = "Spec=" .. scale.spec
  end
  local name = scale.name:gsub('"', "'")
  return ('( Pawn: v1: "%s": %s )'):format(name, table.concat(parts, ", "))
end
