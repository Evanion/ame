-- The stocking rules (pure: no game calls; docs/spec.md, "Stocking rules").
--
--   entry      { id, keep, low, buy, bank }   one item on the list
--   have       { [itemID] = units in the bags }
--   Stock.DefaultLow(keep) -> a quarter of keep, rounded up
--   Stock.Entry(id, keep) -> a new entry       Stock.Clean(entry) -> the entry with whole, sane numbers
--   Stock.Short(entry, have) -> units missing to keep        Stock.IsLow(entry, have)
--   Stock.Low(entries, have) -> { { entry, have }, ... }     what is low, the emptiest first
--   Stock.Purchases(entries, have, offers, money) -> rows, total
--       offers { { index, id, price (per bundle), stack (units per bundle), available (bundles; -1: no end),
--                  maxStack (units per call) } }
--       rows   { { id, index, want, units, bundles, cost, calls = { units, ... }, partial = "gold" | "stock" } }
--   Stock.Withdrawals(entries, have, slots, space) -> moves, rows
--       slots  { { id, bag, slot, count } }    what the open bank holds
--       space  { free = empty bag slots, room = { [id] = units that fit on started stacks }, max = { [id] = stack } }
--       moves  { { id, bag, slot, count, whole } }            rows { { id, want, units, partial = "bags" } }
--   Stock.Cost(entries, have, prices) -> copper to fill everything a vendor may fill, known = how many are priced
local _, ns = ...

local Stock = { MAX_KEEP = 9999 }
if type(ns) == "table" then
  ns.Stock = Stock
end

local function whole(n, least, most)
  n = math.floor((tonumber(n) or 0) + 0.5)
  return math.max(least, math.min(most, n))
end

function Stock.DefaultLow(keep)
  return math.ceil((keep or 0) / 4)
end

function Stock.Clean(entry)
  entry.keep = whole(entry.keep, 1, Stock.MAX_KEEP)
  entry.low = whole(entry.low == nil and Stock.DefaultLow(entry.keep) or entry.low, 0, entry.keep)
  entry.buy = entry.buy ~= false
  entry.bank = entry.bank ~= false
  return entry
end

function Stock.Entry(id, keep)
  return Stock.Clean({ id = id, keep = keep or 1 })
end

function Stock.Short(entry, have)
  return math.max(0, entry.keep - (have[entry.id] or 0))
end

function Stock.IsLow(entry, have)
  return (have[entry.id] or 0) < entry.low
end

function Stock.Low(entries, have)
  local out = {}
  for i, e in ipairs(entries or {}) do
    if Stock.IsLow(e, have) then
      out[#out + 1] = { entry = e, have = have[e.id] or 0, order = i }
    end
  end
  table.sort(out, function(a, b)
    local sa, sb = a.have / a.entry.keep, b.have / b.entry.keep
    if sa ~= sb then
      return sa < sb
    end
    return a.order < b.order
  end)
  return out
end

-- one purchase as the game's calls: whole bundles, at most maxStack units a call
local function calls(units, stack, maxStack)
  local per = math.max(stack, math.floor((maxStack or units) / stack) * stack)
  local out, left = {}, units
  while left > 0 do
    local n = math.min(left, per)
    out[#out + 1] = n
    left = left - n
  end
  return out
end

function Stock.Purchases(entries, have, offers, money)
  local byID = {}
  for _, o in ipairs(offers or {}) do
    if o.id and (o.price or 0) > 0 and not byID[o.id] then
      byID[o.id] = o
    end
  end
  money = money or math.huge
  local rows, total = {}, 0
  for _, e in ipairs(entries or {}) do
    local o = byID[e.id]
    local want = Stock.Short(e, have)
    if o and e.buy and want > 0 then
      local stack = math.max(1, o.stack or 1)
      local bundles, partial = math.ceil(want / stack), nil
      if o.available and o.available >= 0 and bundles > o.available then
        bundles, partial = o.available, "stock"
      end
      local afford = math.floor(money / o.price)
      if bundles > afford then
        bundles, partial = afford, "gold"
      end
      if bundles > 0 or partial then
        local cost = bundles * o.price
        money, total = money - cost, total + cost
        rows[#rows + 1] = {
          id = e.id,
          index = o.index,
          want = want,
          units = bundles * stack,
          bundles = bundles,
          stack = stack,
          cost = cost,
          calls = calls(bundles * stack, stack, o.maxStack),
          partial = partial,
        }
      end
    end
  end
  return rows, total
end

function Stock.Withdrawals(entries, have, slots, space)
  space = space or {}
  local free, room, max = space.free or 0, space.room or {}, space.max or {}
  local byID = {}
  for _, s in ipairs(slots or {}) do
    if s.id and (s.count or 0) > 0 then
      byID[s.id] = byID[s.id] or {}
      table.insert(byID[s.id], s)
    end
  end
  local moves, rows, seen = {}, {}, {}
  for _, e in ipairs(entries or {}) do
    local stacks = byID[e.id]
    local want = Stock.Short(e, have)
    if stacks and e.bank and want > 0 and not seen[e.id] then
      seen[e.id] = true
      table.sort(stacks, function(a, b)
        if a.count ~= b.count then
          return a.count < b.count
        end
        if a.bag ~= b.bag then
          return a.bag < b.bag
        end
        return a.slot < b.slot
      end)
      local left, fits, taken, partial = want, room[e.id] or 0, 0, nil
      for _, s in ipairs(stacks) do
        if left <= 0 then
          break
        end
        local n = math.min(left, s.count)
        if n > fits then
          if free > 0 then
            free, fits = free - 1, fits + math.max(max[e.id] or n, n)
          else
            n = fits -- what still fits on started stacks
          end
        end
        if n <= 0 then
          partial = "bags"
          break
        end
        moves[#moves + 1] = { id = e.id, bag = s.bag, slot = s.slot, count = n, whole = n == s.count }
        left, fits, taken = left - n, fits - n, taken + n
        if n < math.min(left + n, s.count) then
          partial = "bags"
          break
        end
      end
      if taken > 0 or partial then
        rows[#rows + 1] = { id = e.id, want = want, units = taken, partial = partial }
      end
    end
  end
  return moves, rows
end

function Stock.Cost(entries, have, prices)
  local total, known = 0, 0
  for _, e in ipairs(entries or {}) do
    local price = prices and prices[e.id]
    local want = Stock.Short(e, have)
    if e.buy and price and want > 0 then
      total, known = total + want * price, known + 1
    end
  end
  return total, known
end

-- how many entries are short of keep at all
function Stock.ShortCount(entries, have)
  local n = 0
  for _, e in ipairs(entries or {}) do
    if Stock.Short(e, have) > 0 then
      n = n + 1
    end
  end
  return n
end

function Stock.Find(entries, id)
  for i, e in ipairs(entries or {}) do
    if e.id == id then
      return e, i
    end
  end
end

return Stock
