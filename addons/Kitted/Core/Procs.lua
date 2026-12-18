-- Procs and on-use effects valued as the stats they give times how long they are up: an estimate, always shown
-- apart from the item's own stats. A proc that heals (effect.heal, the healing one proc does) counts as the +healing
-- that would heal as much per second. Effects that give no stats and do not heal are not scored. Pure.
local _, ns = ...

local Procs = {}
ns.Procs = Procs

-- How often a chance-on-hit effect gets a roll, per second, when the item says nothing more: one swing every
-- two seconds. The Guide says so.
Procs.ROLLS_PER_SECOND = 0.5

-- Uptime(effect) -> the share of time the effect is up (0..1), or nil when it cannot be told
function Procs.Uptime(effect)
  if effect.on == "equip" then
    return 1 -- always on
  end
  local duration = effect.dur
  if not duration or duration <= 0 then
    return nil
  end
  if effect.on == "use" then
    local cooldown = effect.cd or 0
    if cooldown <= 0 then
      return nil
    end
    return math.min(1, duration / math.max(cooldown, duration))
  end
  if effect.on ~= "proc" then
    return nil
  end
  local rate -- procs per second
  if effect.ppm then
    rate = effect.ppm / 60
  elseif effect.chance then
    rate = effect.chance * Procs.ROLLS_PER_SECOND
  else
    return nil
  end
  local icd = effect.icd or 0
  if icd >= duration then
    -- never overlaps: one proc per (cooldown + wait for the next proc)
    return duration / (icd + 1 / rate)
  end
  -- procs while up refresh it: the chance it procced within the last `duration` seconds
  return 1 - math.exp(-rate * duration)
end

-- How much healing per second one point of +healing gives a healer casting all fight (Healing Touch 1.0 over a
-- 3.5 s cast, Rejuvenation 0.8 over a 1.5 s global cooldown, a mix): the rate a healing proc is turned into
-- +healing by. The Guide says so.
Procs.HPS_PER_HEALING = 0.4

-- HealValue(scale, effect) -> a healing proc's score: its healing per second as +healing, times the healing weight
function Procs.HealValue(scale, effect)
  local rate = effect.ppm and effect.ppm / 60 or (effect.chance or 0) * Procs.ROLLS_PER_SECOND
  if rate <= 0 then
    return nil
  end
  local every = (effect.icd or 0) + 1 / rate -- seconds between procs
  local hps = effect.heal / every
  return hps / Procs.HPS_PER_HEALING * (scale.weights.healing or 0)
end

-- Value(scale, effect) -> the estimated score, or nil when the effect is not scored
function Procs.Value(scale, effect)
  if effect.heal and effect.on == "proc" then
    return Procs.HealValue(scale, effect)
  end
  if not effect.st then
    return nil
  end
  local uptime = Procs.Uptime(effect)
  if not uptime then
    return nil
  end
  return uptime * ns.Scales.Score(scale, ns.Stats.FromData(effect.st))
end
