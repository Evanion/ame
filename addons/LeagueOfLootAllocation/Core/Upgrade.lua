-- Is an item an upgrade, and for which of the character's gear: what they wear now, and each equipment set, each
-- scored with its own scale. Pure: the game layer builds the contexts.
--
-- context = { name, spec, scale, gear = { [slot] = item }, bonuses?, canDualWield?, worn = true for what is worn,
--             away = { [slot] = true } for a set's items not on the character (in the bank),
--             mains = { item } one-hand main hands the player owns, to go with an off hand against a two-hander }
local _, ns = ...

local Upgrade = {}
ns.Upgrade = Upgrade

-- Evaluate(item, contexts) -> rows, sorted best change first:
-- { context, delta, pct?, slot, replaced = { [slot] = item }, setNow?, setWith?, with?, needsMain? }
-- A context whose gear already holds this item, or where it cannot go, is left out.
function Upgrade.Evaluate(item, contexts)
  local rows = {}
  for _, context in ipairs(contexts) do
    local holds = false
    for _, worn in pairs(context.gear) do
      holds = holds or worn.id == item.id
    end
    local best = not holds
      and ns.Gear.Compare(context.scale, context.gear, item, context.bonuses, context.canDualWield, context.mains)
    if best then
      local before = 0
      for slot, replaced in pairs(best.replaced) do
        before = before + ns.Gear.ItemScore(context.scale, replaced, slot)
      end
      local row = { context = context, delta = best.delta, slot = best.slot, replaced = best.replaced }
      row.with, row.needsMain = best.with, best.needsMain
      if before > 0 and not best.needsMain then
        row.pct = best.delta / before * 100
      end
      if item.setId then
        local pieces = ns.Gear.SetPieces(context.gear)[item.setId] or 0
        local removed = 0
        for _, replaced in pairs(best.replaced) do
          if replaced.setId == item.setId then
            removed = removed + 1
          end
        end
        row.setWith = pieces - removed + 1
      end
      rows[#rows + 1] = row
    end
  end
  table.sort(rows, function(a, b)
    return a.delta > b.delta
  end)
  return rows
end

-- IsUpgrade(item, contexts) -> true when it beats what one of them holds, false when it beats none, nil when it
-- goes in none of them
function Upgrade.IsUpgrade(item, contexts)
  local rows = Upgrade.Evaluate(item, contexts)
  if #rows == 0 then
    return nil
  end
  return rows[1].delta > 0.05
end
