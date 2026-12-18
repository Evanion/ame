-- The gear a raider wore at boss kills, so a worse item put on before the loot is handed out does not make an
-- upgrade look bigger: an upgrade is measured against the better of what is worn now and what was worn at the
-- kills of the last week, slot by slot. Pure: Game/Loot.lua records the links and reads the items.
local _, ns = ...

local KillGear = {}
ns.KillGear = KillGear

KillGear.WINDOW = 7 * 24 * 3600 -- a week: this lockout's kills, and last week's

-- Links(kills, now, spec) -> { { [slot] = link } } the gear at each kill in the window, in that spec
function KillGear.Links(kills, now, spec)
  local out = {}
  for _, k in ipairs(kills or {}) do
    if k.gear and now - k.t <= KillGear.WINDOW and (not spec or k.spec == spec) then
      out[#out + 1] = k.gear
    end
  end
  return out
end

-- slots that go together: two rings and two trinkets can swap places, and a two-hander stands for both hands
local PAIRS =
  { [11] = { 11, 12 }, [12] = { 11, 12 }, [13] = { 13, 14 }, [14] = { 13, 14 }, [16] = { 16, 17 }, [17] = { 16, 17 } }

-- Baseline(gear, past, score) -> gear, used: the worn gear with each slot (each pair of rings, of trinkets, the
-- two hands) the better of now and the past kills; past = { { [slot] = item } }, score(item, slot) -> number;
-- used: whether something came from a kill
function KillGear.Baseline(gear, past, score)
  local out, used = {}, false
  for slot, item in pairs(gear) do
    out[slot] = item
  end
  local function worth(g, slots)
    local sum, ids = 0, {}
    for _, slot in ipairs(slots) do
      if g[slot] then
        sum = sum + score(g[slot], slot)
        ids[#ids + 1] = g[slot].id
      end
    end
    table.sort(ids)
    return sum, table.concat(ids, ",")
  end
  for _, kill in ipairs(past) do
    local done = {}
    for slot in pairs(kill) do
      local slots = PAIRS[slot] or { slot }
      if not done[slots[1]] then
        done[slots[1]] = true
        local then_, thenIds = worth(kill, slots)
        local now, nowIds = worth(out, slots)
        if thenIds ~= nowIds and then_ > now then
          for _, s in ipairs(slots) do
            out[s] = kill[s]
          end
          used = true
        end
      end
    end
  end
  return out, used
end

return KillGear
