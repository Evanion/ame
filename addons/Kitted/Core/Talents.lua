-- Talents that change what a stat is worth (board "Scales", the Guide's Scores): each adds weight to the scale
-- for the talent group that has it. The scale's own weights stay as they are; Apply returns a copy. Pure.
local _, ns = ...

local Talents = {}
ns.Talents = Talents

Talents.BLOOM = 1328621 -- a Rejuvenation or Regrowth that runs out heals for 100% of your spirit
Talents.SPLENDOR = 1223083 -- Nature's Splendor: Rejuvenation 3 s longer, Regrowth 6 s

-- the HoTs a raiding resto druid keeps rolling, each running out: { kept, seconds, seconds with Nature's Splendor }
Talents.HOTS = {
  { kept = 4, dur = 12, splendor = 3 }, -- Rejuvenation
  { kept = 1, dur = 21, splendor = 6 }, -- Regrowth
}

-- BloomRate(known) -> Blooms a second: each HoT kept rolling runs out once a duration
function Talents.BloomRate(known)
  local rate = 0
  for _, h in ipairs(Talents.HOTS) do
    rate = rate + h.kept / (h.dur + (known[Talents.SPLENDOR] and h.splendor or 0))
  end
  return rate
end

-- Adds(scale, known) -> { { stat, add, why } } for the talents known ({ [spellID] = rank })
function Talents.Adds(scale, known)
  local out = {}
  if known and known[Talents.BLOOM] then
    -- a Bloom heals for your spirit: a point of spirit is that many HPS, worth what that much healing power is
    local add = Talents.BloomRate(known) / ns.Procs.HPS_PER_HEALING * (scale.weights.healing or 0)
    if add > 0 then
      out[#out + 1] = {
        stat = "spirit",
        add = add,
        why = known[Talents.SPLENDOR] and "Bloom, with Nature's Splendor's longer HoTs" or "Bloom",
      }
    end
  end
  return out
end

-- Apply(scale, known) -> the scale with its talents' weight added (a copy), or the scale itself when none add any
function Talents.Apply(scale, known)
  local adds = scale and Talents.Adds(scale, known) or {}
  if #adds == 0 then
    return scale
  end
  local copy = {}
  for k, v in pairs(scale) do
    copy[k] = v
  end
  copy.weights = {}
  for k, v in pairs(scale.weights) do
    copy.weights[k] = v
  end
  for _, a in ipairs(adds) do
    copy.weights[a.stat] = (copy.weights[a.stat] or 0) + a.add
  end
  copy.talents = adds
  return copy
end

-- Text(adds, who, label, mark) -> "Your Secondary talents add Spirit +0.76: Bloom, …" or nil; label(stat) names a
-- stat, mark(text) colours each "Spirit +0.76" (optional)
function Talents.Text(adds, who, label, mark)
  if not adds or #adds == 0 then
    return nil
  end
  local parts, whys = {}, {}
  for _, a in ipairs(adds) do
    local part = ("%s +%.2f"):format(label(a.stat), a.add)
    parts[#parts + 1] = mark and mark(part) or part
    whys[#whys + 1] = a.why
  end
  return ("Your %s talents add %s: %s. The weights above are without them."):format(
    who,
    table.concat(parts, ", "),
    table.concat(whys, "; ")
  )
end
