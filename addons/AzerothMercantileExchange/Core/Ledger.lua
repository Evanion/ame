-- Ledger (pure): your auction house sales and purchases, from the game's auction mail invoices.
--
--   db = { entries = { entry, ... oldest first }, keys = { [dedupe key] = t } }
--   entry = { t, kind = "sale" | "buy" | "pending", itemID?, name, qty, amount, cut, char, account? }
--     account: the guild account it belongs to (Core/Accounts.lua); nil: your own
--     pending: the game said an auction sold; the mail with the real quantity and price hasn't arrived yet
--     sale: amount = sale price (bid/buyout), cut = the auction house's cut; you received amount - cut
--     buy:  amount = what you paid
--
-- Realized profit matches sales against purchases first-in-first-out per item; units sold that you never bought
-- through the AH (looted, crafted) have no cost and count fully as profit.
local _, ns = ...

local Ledger = {}
Ledger.__index = Ledger
ns.Ledger = Ledger

Ledger.KEEP = 90 * 86400

function Ledger.New(db)
  db.entries = db.entries or {}
  db.keys = db.keys or {}
  return setmetatable({ db = db }, Ledger)
end

Ledger.PENDING_WINDOW = 12 * 3600 -- a mail settles a pending sale of the same item within this much time

-- returns true when added (false: already recorded under that key), and the pending sale it settled
function Ledger:Add(e, key)
  if key and self.db.keys[key] then
    return false
  end
  local pending
  if e.kind == "sale" then
    pending = self:Settle(e)
    if pending then
      e.settled = true -- it accounted for its pending sale (SettleLate leaves it be)
    end
  end
  local list = self.db.entries
  local pos = #list + 1
  while pos > 1 and list[pos - 1].t > e.t do
    pos = pos - 1
  end
  table.insert(list, pos, e)
  if key then
    self.db.keys[key] = e.t
  end
  return true, pending
end

Ledger.SAME_MAIL = 3600 -- an invoice's arrival time is estimated from the mail's days left: this close = same mail

-- Record an auction invoice once. The game gives no mail ID, and the arrival time is only estimated, so an invoice
-- that matches an entry already recorded (same kind, item, amount, quantity and character, arriving within
-- SAME_MAIL) is that entry. claimed (one table per mailbox pass) lets two identical invoices - two equal sales -
-- each keep their own entry. Returns true when added.
function Ledger:AddInvoice(e, claimed)
  for _, x in ipairs(self.db.entries) do
    if
      not claimed[x]
      and x.kind == e.kind
      and x.name == e.name
      and x.amount == e.amount
      and x.qty == e.qty
      and x.char == e.char
      and math.abs(x.t - e.t) <= Ledger.SAME_MAIL
    then
      claimed[x] = true
      return false
    end
  end
  local _, pending = self:Add(e)
  claimed[e] = true
  return true, pending
end

Ledger.SETTLE_WITHIN = 31 * 86400 -- an auction mail is kept this long at most: its sale can be no older

-- a pending sale a sale's mail can settle: the same item and character, sold before the mail was read. The mail's
-- time is when it arrived as far as the game says; where it doesn't, it is when the mailbox was read, which can be
-- days after the sale.
local function settles(e, sale)
  return e.kind == "pending"
    and e.name == sale.name
    and (not sale.char or not e.char or e.char == sale.char)
    and e.t - sale.t <= Ledger.PENDING_WINDOW
    and sale.t - e.t <= Ledger.SETTLE_WITHIN
end

-- the same auction: a pending sale read from your auction list knows its quantity and what it sold for
local function sameAuction(e, sale)
  return e.qty ~= nil and e.qty == sale.qty and e.amount ~= nil and e.amount == sale.amount
end

-- the mail for a sale arrived: drop the pending sale it is - the one of that item (and character) with its quantity
-- and amount, else the oldest
function Ledger:Settle(sale)
  local list = self.db.entries
  local pick
  for k, e in ipairs(list) do
    if settles(e, sale) then
      if sameAuction(e, sale) then
        pick = k
        break
      end
      pick = pick or k
    end
  end
  if pick then
    return table.remove(list, pick)
  end
end

-- Pending sales whose mail was already recorded without settling them (a mail read long after its sale), and ones
-- too old for their mail to still come: dropped. Each recorded sale accounts for one pending sale: the one with its
-- quantity and amount, else its quantity, else any of the item (a pending sale's price can be a unit price or
-- unknown, from the game's message). -> how many
function Ledger:SettleLate(now)
  local list = self.db.entries
  local drop = {}
  for _, e in ipairs(list) do
    if e.kind == "pending" then
      local found
      for pass = 1, 3 do
        for _, s in ipairs(list) do
          if
            not found
            and s.kind == "sale"
            and not s.settled
            and settles(e, s)
            and s.t >= e.t
            and (pass == 3 or (pass == 2 and e.qty == s.qty) or sameAuction(e, s))
          then
            found = s
          end
        end
      end
      if found then
        found.settled, drop[e] = true, true
      elseif now - e.t > Ledger.SETTLE_WITHIN then
        drop[e] = true
      end
    end
  end
  local keep, n = {}, 0
  for _, e in ipairs(list) do
    if drop[e] then
      n = n + 1
    else
      keep[#keep + 1] = e
    end
  end
  self.db.entries = keep
  return n
end

function Ledger:Pending()
  local out = {}
  for _, e in ipairs(self.db.entries) do
    if e.kind == "pending" then
      out[#out + 1] = e
    end
  end
  return out
end

function Ledger:Prune(now)
  local cutoff = now - Ledger.KEEP
  local list = self.db.entries
  local keep = {}
  for _, e in ipairs(list) do
    if e.t >= cutoff then
      keep[#keep + 1] = e
    end
  end
  self.db.entries = keep
  for k, t in pairs(self.db.keys) do
    if t < cutoff then
      self.db.keys[k] = nil
    end
  end
end

-- Entries are matched by item name: invoices always carry it, while the item ID is sometimes only known later
-- (or only on some of an item's entries).
local function itemKey(e)
  return e.name or e.itemID
end

-- Walk all entries in time order, matching sales to bought lots (FIFO), each account's on its own. Returns
--   lots    = { [item] = { { qty, unit }, ... } }  units bought and not sold yet
--   profits = { [entry] = realized profit }       per sale
local function match(entries)
  local lots, profits = {}, {}
  for _, e in ipairs(entries) do
    local key = (e.account or "") .. "\0" .. tostring(itemKey(e))
    local q = lots[key] or {}
    lots[key] = q
    if e.kind == "buy" and (e.qty or 0) > 0 then
      q[#q + 1] = { qty = e.qty, unit = e.amount / e.qty }
    elseif e.kind == "sale" then
      local left, cost = e.qty or 0, 0
      while left > 0 and q[1] do
        local lot = q[1]
        local take = math.min(left, lot.qty)
        cost, left, lot.qty = cost + take * lot.unit, left - take, lot.qty - take
        if lot.qty == 0 then
          table.remove(q, 1)
        end
      end
      profits[e] = e.amount - (e.cut or 0) - cost
    end
  end
  return lots, profits
end

-- an entry belongs to a character (nil: any; entries without a character count for everyone)
local function byChar(e, char)
  return not char or not e.char or e.char == char
end

-- an entry belongs to an account (nil: any; "me": your own, the entries without one)
local function byAccount(e, account)
  if not account then
    return true
  elseif account == "me" then
    return e.account == nil
  end
  return e.account == account
end

-- totals since a time (optionally one character's, one account's): income (sales after the cut), spent
-- (purchases), profit (realized), counts
function Ledger:Summary(since, char, account)
  local _, profits = match(self.db.entries)
  local s = { income = 0, spent = 0, profit = 0, sales = 0, buys = 0 }
  for _, e in ipairs(self.db.entries) do
    if e.t >= (since or 0) and byChar(e, char) and byAccount(e, account) then
      if e.kind == "sale" then
        s.income = s.income + e.amount - (e.cut or 0)
        s.profit = s.profit + (profits[e] or 0)
        s.sales = s.sales + 1
      elseif e.kind == "buy" then
        s.spent = s.spent + e.amount
        s.buys = s.buys + 1
      end
    end
  end
  return s
end

-- per item: units still held from AH purchases and their average unit cost (optionally one account's)
function Ledger:CostBasis(account)
  local lots = match(self.db.entries)
  local want = account and ((account == "me" and "" or account) .. "\0")
  local ids = {} -- name -> an item ID seen on any of its entries
  for _, e in ipairs(self.db.entries) do
    if e.itemID and e.name then
      ids[e.name] = e.itemID
    end
  end
  local out = {}
  for lotKey, q in pairs(lots) do
    local name = lotKey:match("%z(.*)$")
    name = tonumber(name) or name
    if not want or lotKey:sub(1, #want) == want then
      local key = ids[name] or name
      local units, cost = 0, 0
      for _, lot in ipairs(q) do
        units, cost = units + lot.qty, cost + lot.qty * lot.unit
      end
      if units > 0 then
        local o = out[key]
        if o then -- the same item bought for two accounts
          o.unit, o.units = (o.unit * o.units + cost) / (o.units + units), o.units + units
        else
          out[key] = { units = units, unit = cost / units }
        end
      end
    end
  end
  return out
end

-- realized profit of every sale: { [sale entry] = profit } (one FIFO pass; use this for lists)
function Ledger:Profits()
  local _, profits = match(self.db.entries)
  return profits
end

-- realized profit of one sale entry
function Ledger:Profit(entry)
  return self:Profits()[entry]
end

-- Who you trade with: kind "sale" -> your customers (buyers), "buy" -> your suppliers (sellers). Only entries whose
-- mail named the other player count. Sorted by gold, biggest first:
--   { { name, trades, amount, units, last, favourite = item name }, ... }
function Ledger:Counterparties(kind, since, char, account)
  local by = {}
  for _, e in ipairs(self.db.entries) do
    if e.kind == kind and e.counterparty and e.t >= (since or 0) and byChar(e, char) and byAccount(e, account) then
      local c = by[e.counterparty]
      if not c then
        c = { name = e.counterparty, trades = 0, amount = 0, units = 0, last = 0, items = {} }
        by[e.counterparty] = c
      end
      c.trades, c.amount, c.units = c.trades + 1, c.amount + (e.amount or 0), c.units + (e.qty or 0)
      c.last = math.max(c.last, e.t)
      local item = e.name or "?"
      c.items[item] = (c.items[item] or 0) + (e.amount or 0)
    end
  end
  local out = {}
  for _, c in pairs(by) do
    local best, bestAmount = nil, -1
    for item, amount in pairs(c.items) do
      if amount > bestAmount or (amount == bestAmount and item < best) then
        best, bestAmount = item, amount
      end
    end
    c.favourite, c.items = best, nil
    out[#out + 1] = c
  end
  table.sort(out, function(a, b)
    if a.amount == b.amount then
      return a.name < b.name
    end
    return a.amount > b.amount
  end)
  return out
end

-- newest first, optionally since a time, for one character and one account
function Ledger:Recent(since, limit, char, account)
  local out = {}
  local list = self.db.entries
  for k = #list, 1, -1 do
    local e = list[k]
    if e.t < (since or 0) or (limit and #out >= limit) then
      break
    end
    if byChar(e, char) and byAccount(e, account) then
      out[#out + 1] = e
    end
  end
  return out
end
