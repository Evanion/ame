-- Raids: how often a phase's raid bosses are each creature type, to value stats that count only against a type
-- (Forever's "+36 attack power against Humanoids"). All of the phase's raids count together: each boss is one
-- fight, a fight of several types split between them (Kitted_Data raids, from scripts/data-overrides.json). Pure.
local _, ns = ...

local Raids = {}
ns.Raids = Raids

Raids.PHASE = 1 -- the phase whose raids are in the game

-- Share(raids, phase) -> { [mobType] = share of the phase's boss fights }, the shares summing to 1
function Raids.Share(raids, phase)
  local counts, fights = {}, 0
  for _, raid in pairs(raids or {}) do
    if (raid.p or 1) == phase then
      for _, types in ipairs(raid.b or {}) do
        fights = fights + 1
        for _, t in ipairs(types) do
          counts[t] = (counts[t] or 0) + 1 / #types
        end
      end
    end
  end
  local share = {}
  for t, n in pairs(counts) do
    share[t] = n / fights
  end
  return share
end

local current
-- Current() -> the share for the phase in the game, from KittedData (none without it)
function Raids.Current()
  if not current then
    current = Raids.Share(KittedData and KittedData.raids, Raids.PHASE)
  end
  return current
end

-- Against(mob, share) -> { stat = what it is worth on average over the fights }, Kitted's stat names;
-- mob = { [mobType] = { [WoWSims stat] = value } }
function Raids.Against(mob, share)
  local out = {}
  for t, st in pairs(mob or {}) do
    local s = share[t] or 0
    if s > 0 then
      for stat, value in pairs(ns.Stats.FromData(st)) do
        out[stat] = (out[stat] or 0) + value * s
      end
    end
  end
  return out
end
