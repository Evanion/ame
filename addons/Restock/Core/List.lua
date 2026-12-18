-- The character's list (ns.char.items) and the settings: every change goes through here and says so
-- (RESTOCK_CHANGED), so the window, the minimap button and the buy box follow.
--
--   List.Add(id) -> true when added     keep starts at what the bags hold (at least 1)
--   List.Remove(id)                     List.Set(id, field, value)   field: "keep" | "low" | "buy" | "bank"
--   List.Setting(key, value)            List.Items() -> the entries
local _, ns = ...
local Stock = ns.Stock

local List = {}
ns.List = List

function List.Items()
  return ns.char and ns.char.items or {}
end

function List.Add(id, have)
  id = tonumber(id)
  if not (id and ns.char) or Stock.Find(ns.char.items, id) then
    return false
  end
  have = have or (ns.Bags and ns.Bags.Count()[id]) or 0
  table.insert(ns.char.items, Stock.Entry(id, math.max(1, have)))
  ns.Fire("RESTOCK_CHANGED")
  return true
end

function List.Remove(id)
  local _, i = Stock.Find(List.Items(), id)
  if i then
    table.remove(ns.char.items, i)
    ns.Fire("RESTOCK_CHANGED")
  end
end

function List.Set(id, field, value)
  local e = Stock.Find(List.Items(), id)
  if not e then
    return
  end
  if field == "keep" or field == "low" then
    value = tonumber(value)
    if not value then
      return ns.Fire("RESTOCK_CHANGED") -- not a number: the row shows the old value again
    end
    if field == "keep" and e.low == Stock.DefaultLow(e.keep) then
      e.low = nil -- low still at its starting value: it follows keep
    end
    e[field] = value
  else
    e[field] = value and true or false
  end
  Stock.Clean(e)
  ns.Fire("RESTOCK_CHANGED")
end

function List.Setting(key, value)
  if key == "minimap" then
    ns.db.settings.minimap.hide = not value
  else
    ns.db.settings[key] = value and true or false
  end
  ns.Fire("RESTOCK_CHANGED")
end
