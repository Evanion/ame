-- A raider's raid spec, tracked over time (the Guide's Loot): the talent tree at every boss kill, for four weeks.
-- Each raid weighs the same, whatever its number of bosses: a tree's share is its share of the kills in each raid,
-- averaged over the raids. An officer's pick (Ledger.SpecPicks) beats it. Pure.
--
-- kill = { t, raid (instance id), tree, spec }
local _, ns = ...

local SpecHistory = {}
ns.SpecHistory = SpecHistory

SpecHistory.WINDOW = 28 * 24 * 3600

-- Record(kills, kill, now) -> kills, with the new one and without those past the window
function SpecHistory.Record(kills, kill, now)
  local out = {}
  for _, k in ipairs(kills or {}) do
    if now - k.t <= SpecHistory.WINDOW then
      out[#out + 1] = k
    end
  end
  out[#out + 1] = kill
  return out
end

-- Primary(kills, now) -> { spec, tree, kills = of that tree, of = all kills, share = 0..1 }, or nil with no kills
-- in the window
function SpecHistory.Primary(kills, now)
  local raids, total = {}, 0
  for _, k in ipairs(kills or {}) do
    if now - k.t <= SpecHistory.WINDOW and k.tree then
      local r = raids[k.raid] or { n = 0, trees = {} }
      raids[k.raid] = r
      r.n = r.n + 1
      r.trees[k.tree] = (r.trees[k.tree] or 0) + 1
      total = total + 1
    end
  end
  if total == 0 then
    return nil
  end
  local share, raidCount, count, specOf = {}, 0, {}, {}
  for _, r in pairs(raids) do
    raidCount = raidCount + 1
    for tree, n in pairs(r.trees) do
      share[tree] = (share[tree] or 0) + n / r.n
      count[tree] = (count[tree] or 0) + n
    end
  end
  for _, k in ipairs(kills) do
    if k.tree and k.spec then
      specOf[k.tree] = k.spec -- the latest spec seen with that tree
    end
  end
  local best
  for tree, s in pairs(share) do
    if not best or s > share[best] or (s == share[best] and tree < best) then
      best = tree
    end
  end
  return { tree = best, spec = specOf[best], kills = count[best], of = total, share = share[best] / raidCount }
end
