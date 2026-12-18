-- Suggestions on the Scales tab (board "Scales"): what Kitted would change from the player's talents, each applied
-- only on the player's click. Kitted already scores every set and talent group by the talents' tree when the player
-- has picked nothing; these are for picks that no longer fit, and for the player's own copies of a scale whose
-- weights Kitted has changed since. Pure.
--
--   Suggest.Spec(u, name) / Suggest.Tree(u, want, wantName, pickedName, pickedSpec, byTree) /
--   Suggest.Update(name, own, default, label) -> a suggestion or nil:
--     { id, text, label, apply = { key, spec } | { key, scale } | { own = name } }
--   u = { key, who, spec, pickedSpec, pickedScale, guess, points = { a, b, c }, treeName }
--   Suggest.Merge(own, base, default) -> own's weights moved by what changed from base to default
local _, ns = ...

local Suggest = {}
ns.Suggest = Suggest

Suggest.CHANGED = 0.05 -- a weight that moved more than 5% has changed

local FERAL = { [2] = true, [3] = true } -- cat and bear share a tree: either fits it

local function points(u)
  local p = u.points or {}
  return ("%d/%d/%d"):format(p[1] or 0, p[2] or 0, p[3] or 0)
end

-- Spec(u, name): a talent group the player put on one spec, whose points are now mostly in another tree
function Suggest.Spec(u, name)
  if not (u.pickedSpec and u.guess and u.guess ~= u.pickedSpec) then
    return nil
  end
  if FERAL[u.guess] and FERAL[u.pickedSpec] then
    return nil
  end
  return {
    id = "spec:" .. u.key .. ":" .. u.guess .. ":" .. u.pickedSpec,
    text = ("%s is mostly %s (%s), but it is scored as %s."):format(
      u.who,
      u.treeName or name(u.guess),
      points(u),
      name(u.pickedSpec)
    ),
    label = "Use " .. name(u.guess),
    apply = { key = u.key, spec = u.guess },
  }
end

-- Tree(u, want, wantName, pickedName, pickedSpec, byTree): a scale the player picked that is another talent tree's
-- (Kitted's Fire scale on Frost talents), or another spec's, where Kitted's default for the tree is want
function Suggest.Tree(u, want, wantName, pickedName, pickedSpec, byTree)
  local picked = u.pickedScale
  if not picked or not want or picked == want or picked:match("^own:") then
    return nil
  end
  local otherTree = false
  for _, ref in ipairs(byTree or {}) do
    otherTree = otherTree or ref == picked
  end
  local otherSpec = pickedSpec ~= nil and pickedSpec ~= u.spec
  if not (otherTree or otherSpec) then
    return nil
  end
  local why = otherSpec and "a scale for another spec"
    or ("a scale for another tree: your talents are mostly %s (%s)"):format(u.treeName or "?", points(u))
  return {
    id = "scale:" .. u.key .. ":" .. picked .. ":" .. want,
    text = ("%s is scored with %s, %s."):format(u.who, pickedName or picked, why),
    label = "Use " .. (wantName or want),
    apply = { key = u.key, scale = want },
  }
end

local function moved(a, b)
  a, b = a or 0, b or 0
  local big = math.max(math.abs(a), math.abs(b))
  return big > 0.0001 and math.abs(a - b) > Suggest.CHANGED * big
end

-- Update(name, own, default, label): the player's copy of a scale (own.base: the weights it was copied from) whose
-- scale Kitted has changed since; label(stat, w) -> "Spirit 1.20"
function Suggest.Update(name, own, default, label)
  if not (own and own.base and default and default.weights) then
    return nil
  end
  local stats = {}
  for stat in pairs(own.base) do
    stats[stat] = true
  end
  for stat in pairs(default.weights) do
    stats[stat] = true
  end
  local diffs, keys = {}, {}
  for stat in pairs(stats) do
    if moved(own.base[stat], default.weights[stat]) then
      diffs[#diffs + 1] = stat
    end
  end
  if #diffs == 0 then
    return nil
  end
  table.sort(diffs, function(x, y)
    return math.abs((default.weights[x] or 0) - (own.base[x] or 0))
      > math.abs((default.weights[y] or 0) - (own.base[y] or 0))
  end)
  local shown = {}
  for i = 1, math.min(2, #diffs) do
    local stat = diffs[i]
    shown[i] = label(stat, own.base[stat] or 0) .. " \226\134\146 " .. label(stat, default.weights[stat] or 0, true)
  end
  for _, stat in ipairs(diffs) do
    keys[#keys + 1] = stat .. "=" .. ("%.3f"):format(default.weights[stat] or 0)
  end
  table.sort(keys)
  return {
    id = "update:" .. name .. ":" .. table.concat(keys, ","),
    text = ("%s: %s changed since you copied it (%s%s). Your own changes stay."):format(
      name,
      default.name or "its scale",
      table.concat(shown, ", "),
      #diffs > 2 and (", " .. (#diffs - 2) .. " more") or ""
    ),
    label = "Update",
    apply = { own = name },
  }
end

-- Merge(own, base, default) -> the weights of a copy brought up to date: the default's, plus what the player changed
-- from the weights they copied (a weight of 0 left out)
function Suggest.Merge(own, base, default)
  local out, stats = {}, {}
  for _, t in ipairs({ own, base, default }) do
    for stat in pairs(t or {}) do
      stats[stat] = true
    end
  end
  for stat in pairs(stats) do
    local w = (default[stat] or 0) + ((own or {})[stat] or 0) - ((base or {})[stat] or 0)
    if math.abs(w) > 1e-9 then
      out[stat] = w
    end
  end
  return out
end
