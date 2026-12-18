-- Accounts: a guild bank's trades kept apart from your own (Settings: guildAccounts, off by default; board
-- Portfolio · trading for a guild bank). For a guild's banker, whose one character buys and sells for both.
--
-- An account is yourself (nil on a ledger entry, "me" as a filter) or a guild: its key "<market>:<guild>", the
-- guild bank's key in AME_DB.guildBanks. Nothing to set up: the guild a character is in is its guild account.
--
--   AME_DB.accounts = {
--     active   = { [charKey] = account },                 who the character trades for now (the title bar's switch)
--     auctions = { [charKey] = { [auctionID] = account or false } }   each auction's account, set when first seen
--     bought   = { [charKey] = { { name, qty, account or false, t }, ... } }   purchases whose mail hasn't come
--     stock    = { [account] = { [charKey] = { [itemID] = n } } }     the account's items a character carries
--     gold     = { [account] = { [charKey] = copper } }               and its gold (negative: you laid yours out)
--     moves    = { { id, t, account, char, kind, itemID, qty, amount }, ... }   kind "in" / "out": to and from
--                the bank; "fee": a listing deposit paid for an auction; "refund": one back with a sale's mail;
--                "assign" / "unassign": items you hold marked as the account's, or as your own again
--     fees     = { [account] = { [charKey] = { [itemID] = copper } } }   deposits paid and not back yet
--   }
--
-- The gold a character carries for a guild balances: out of the bank, less what it bought, less each listing deposit,
-- plus each sale after the cut with its deposit back, less what went into the bank. A deposit on an auction that
-- expired or was cancelled never comes back: the guild's loss.
--
-- What belongs to the guild: what you buy while the switch says so; auctions posted while it says so, and auctions
-- of items the character carries for the guild (taken out of its bank, or bought for it); what goes into and comes
-- out of the guild bank. A sale follows its auction. Any sale or purchase can be moved afterwards (Accounts.Move).
local _, ns = ...

local A = {}
ns.Accounts = A

A.ME = "me"
A.KEEP = 90 * 86400 -- bank moves are kept as long as the ledger's entries
A.BOUGHT_WINDOW = 35 * 86400 -- a purchase's mail comes within the mail's life

function A.On()
  return ns.Settings and ns.Settings.Get and ns.Settings:Get("guildAccounts") and true or false
end

function A.Db()
  AME_DB.accounts = AME_DB.accounts or {}
  local db = AME_DB.accounts
  for _, k in ipairs({ "active", "auctions", "bought", "stock", "gold", "moves", "fees" }) do
    db[k] = db[k] or {}
  end
  return db
end

local function now()
  return GetServerTime and GetServerTime() or os.time()
end

local function charKey()
  return ns.Trading.CharKey()
end

-- this character's guild account (nil: not in a guild, or the setting is off)
function A.Guild()
  if not A.On() then
    return nil
  end
  local guild = GetGuildInfo and GetGuildInfo("player")
  if type(guild) ~= "string" or guild == "" then
    return nil
  end
  return ns.AME:MarketRealmName() .. ":" .. guild
end

-- an account's name: the guild's, or "Me"
function A.Name(account)
  if not account or account == A.ME then
    return ns.L["Me"]
  end
  return (tostring(account):gsub("^[^:]*:", ""))
end

-- the guild accounts there are: this character's guild, and every one with something recorded. Sorted by name.
function A.List(ledger)
  local seen, out = {}, {}
  local function add(account)
    if account and account ~= A.ME and not seen[account] then
      seen[account] = true
      out[#out + 1] = account
    end
  end
  if not A.On() then
    return out
  end
  add(A.Guild())
  local db = A.Db()
  for account in pairs(db.stock) do
    add(account)
  end
  for account in pairs(db.gold) do
    add(account)
  end
  for _, m in ipairs(db.moves) do
    add(m.account)
  end
  for _, e in ipairs(ledger and ledger.db and ledger.db.entries or {}) do
    add(e.account)
  end
  table.sort(out)
  return out
end

-- who this character trades for now: nil (yourself) or its guild
function A.Active(char)
  if not A.On() then
    return nil
  end
  local account = A.Db().active[char or charKey()]
  if account and account == A.Guild() then
    return account
  end
  return nil
end

function A.SetActive(account)
  A.Db().active[charKey()] = account ~= A.ME and account or nil
end

-- ------------------------------------------------------------------------------------------------ what you carry

local function slot(tbl, account, char)
  tbl[account] = tbl[account] or {}
  tbl[account][char] = tbl[account][char] or {}
  return tbl[account][char]
end

local function addStock(account, char, itemID, n)
  if not (account and itemID and n and n ~= 0) then
    return
  end
  local s = slot(A.Db().stock, account, char)
  local left = math.max(0, (s[itemID] or 0) + n)
  s[itemID] = left > 0 and left or nil
end

local function addGold(account, char, copper)
  if not (account and copper and copper ~= 0) then
    return
  end
  local g = A.Db().gold
  g[account] = g[account] or {}
  g[account][char] = (g[account][char] or 0) + copper
end

-- what a character carries for an account of one item
function A.Carried(account, char, itemID)
  local s = A.Db().stock[account]
  s = s and s[char]
  return s and s[itemID] or 0
end

-- what an account's characters carry: { gold, items = { [itemID] = n }, units, chars = { [charKey] = copper } }
function A.Held(account)
  local db, out = A.Db(), { gold = 0, items = {}, units = 0, chars = {} }
  for char, copper in pairs(db.gold[account] or {}) do
    out.gold, out.chars[char] = out.gold + copper, copper
  end
  for _, items in pairs(db.stock[account] or {}) do
    for itemID, n in pairs(items) do
      out.items[itemID], out.units = (out.items[itemID] or 0) + n, out.units + n
    end
  end
  return out
end

-- a ledger sale or purchase counts for (sign 1) or no longer for (-1) its account: a purchase puts the items with
-- the character and takes the gold; a sale takes the items and brings the gold after the cut
function A.Apply(e, sign)
  local account = e.account
  if not account then
    return
  end
  local char = e.char and (ns.AME:MarketRealmName() .. ":" .. e.char) or charKey()
  if e.kind == "buy" then
    addStock(account, char, e.itemID, sign * (e.qty or 0))
    addGold(account, char, -sign * (e.amount or 0))
  elseif e.kind == "sale" then
    addStock(account, char, e.itemID, -sign * (e.qty or 0))
    addGold(account, char, sign * ((e.amount or 0) - (e.cut or 0)))
  end
end

local function record(account, kind, itemID, qty, amount, t)
  local db, char = A.Db(), charKey()
  t = t or now()
  db.seq = (db.seq or 0) + 1
  local m = {
    id = char .. ":" .. t .. ":" .. db.seq, -- one move, whoever holds a copy of it
    t = t,
    account = account,
    char = UnitName and UnitName("player") or nil,
    kind = kind,
    itemID = itemID,
    qty = itemID and qty or nil,
    amount = amount,
  }
  db.moves[#db.moves + 1] = m
  return m
end

-- How many of an item your characters hold could still be marked as an account's, and how many are:
-- chars = { [charKey] = held } -> free, carried
function A.Assignable(account, chars, itemID)
  local free, carried = 0, 0
  for char, held in pairs(chars or {}) do
    local c = math.min(held, A.Carried(account, char, itemID))
    free, carried = free + held - c, carried + c
  end
  return free, carried
end

-- Mark n of an item your characters hold as an account's: stock you already had that is the guild's. No gold
-- changes hands. chars = { [charKey] = held }. -> how many were marked
function A.Assign(account, chars, itemID, n)
  local names = {}
  for char in pairs(chars or {}) do
    names[#names + 1] = char
  end
  table.sort(names)
  local left = math.max(0, math.floor(tonumber(n) or 0))
  local done = 0
  for _, char in ipairs(names) do
    local room = chars[char] - math.min(chars[char], A.Carried(account, char, itemID))
    local take = math.min(room, left)
    if take > 0 then
      addStock(account, char, itemID, take)
      left, done = left - take, done + take
    end
  end
  if done > 0 then
    record(account, "assign", itemID, done)
  end
  return done
end

-- the account's items of a kind your characters carry are your own again -> how many
function A.Unassign(account, itemID)
  local done = 0
  for char in pairs(A.Db().stock[account] or {}) do
    local n = A.Carried(account, char, itemID)
    if n > 0 then
      addStock(account, char, itemID, -n)
      done = done + n
    end
  end
  if done > 0 then
    record(account, "unassign", itemID, done)
  end
  return done
end

-- a listing deposit was paid for an auction of the account's: its gold, until a sale's mail brings it back
function A.Fee(account, itemID, copper, t)
  if not (account and copper and copper > 0) then
    return nil
  end
  local char = charKey()
  addGold(account, char, -copper)
  local f = slot(A.Db().fees, account, char)
  f[itemID or 0] = (f[itemID or 0] or 0) + copper
  return record(account, "fee", itemID, nil, copper, t)
end

-- a sale's mail brought a deposit back: the account's again, as far as it paid deposits for that item
local function refund(e)
  local char = charKey()
  local f = slot(A.Db().fees, e.account, char)
  local key = e.itemID and f[e.itemID] and e.itemID or 0
  local back = math.min(e.deposit or 0, f[key] or 0)
  if back > 0 then
    f[key] = f[key] - back > 0 and f[key] - back or nil
    addGold(e.account, char, back)
    record(e.account, "refund", e.itemID, nil, back, e.t)
  end
end

-- move a sale or purchase to another account ("me" or nil: your own)
function A.Move(e, account)
  account = account ~= A.ME and account or nil
  if e.account == account then
    return false
  end
  A.Apply(e, -1)
  e.account = account
  A.Apply(e, 1)
  return true
end

-- ------------------------------------------------------------------------------------------------ purchases

-- bought on the auction house just now: the mail's invoice takes this account when it comes
function A.NoteBought(name, qty)
  if not (A.On() and name) then
    return
  end
  local db, char, t = A.Db(), charKey(), now()
  local list = db.bought[char] or {}
  db.bought[char] = list
  for k = #list, 1, -1 do
    if t - list[k].t > A.BOUGHT_WINDOW then
      table.remove(list, k)
    end
  end
  list[#list + 1] = { name = name, qty = qty or 1, account = A.Active() or false, t = t }
end

-- the account of a purchase whose invoice arrived: the one noted when it was bought (the same quantity first),
-- else who the character trades for now
local function forBuy(name, qty)
  local list = A.Db().bought[charKey()] or {}
  local pick
  for k, b in ipairs(list) do
    if b.name == name and (b.qty == qty or not pick) then
      pick = k
      if b.qty == qty then
        break
      end
    end
  end
  if pick then
    local b = table.remove(list, pick)
    return b.account or nil
  end
  return A.Active()
end

-- ------------------------------------------------------------------------------------------------ auctions

-- the account a new auction of an item belongs to: who the character trades for, or the guild whose items of that
-- kind it carries
function A.ForAuction(itemID)
  local active = A.Active()
  if active then
    return active
  end
  local guild = A.Guild()
  if guild and itemID and A.Carried(guild, charKey(), itemID) > 0 then
    return guild
  end
  return nil
end

-- an owned auction's account, set the first time it is seen (nil: your own, or the setting is off)
function A.TagAuction(auctionID, itemID)
  if not (A.On() and auctionID) then
    return nil
  end
  local db, char = A.Db(), charKey()
  local tags = db.auctions[char] or {}
  db.auctions[char] = tags
  if tags[auctionID] == nil then
    tags[auctionID] = A.ForAuction(itemID) or false
  end
  return tags[auctionID] or nil
end

function A.AuctionAccount(auctionID)
  local tags = auctionID and A.Db().auctions[charKey()]
  return tags and tags[auctionID] or nil
end

-- the owned list was read: forget the auctions no longer in it (seen: { [auctionID] = true })
function A.KeepAuctions(seen)
  local tags = A.Db().auctions[charKey()]
  for id in pairs(tags or {}) do
    if not seen[id] then
      tags[id] = nil
    end
  end
end

-- an auction mail's invoice was recorded (Trading:ScanMail): its account. A sale takes its auction's (the pending
-- sale AME recorded from the owned list); one AME never saw listed goes by ForAuction.
function A.OnInvoice(e, pending)
  if not A.On() then
    return
  end
  if e.kind == "buy" then
    e.account = forBuy(e.name, e.qty)
  elseif pending and pending.listed then
    e.account = pending.account
  else
    e.account = A.ForAuction(e.itemID)
  end
  A.Apply(e, 1)
  if e.account and e.kind == "sale" then
    refund(e)
  end
end

-- ------------------------------------------------------------------------------------------------ the guild bank

-- something went into ("in") or came out of ("out") this character's guild bank: items (itemID, qty) or gold
-- (amount). What comes out is the guild's while the character carries it. -> the move recorded, or nil
function A.BankMove(kind, itemID, qty, amount, t)
  local account = A.Guild()
  if not account then
    return nil
  end
  local char = charKey()
  local sign = kind == "out" and 1 or -1
  if itemID then
    addStock(account, char, itemID, sign * (qty or 0))
  end
  addGold(account, char, sign * (amount or 0))
  return record(account, kind, itemID, qty, amount, t)
end

-- the bags changed while the guild bank was open: what left them went in, what came came out
function A.BagsChanged(before, after)
  if not A.Guild() then
    return 0
  end
  local n, t = 0, now()
  for itemID, have in pairs(after) do
    local d = have - (before[itemID] or 0)
    if d ~= 0 then
      A.BankMove(d > 0 and "out" or "in", itemID, math.abs(d), nil, t)
      n = n + 1
    end
  end
  for itemID, had in pairs(before) do
    if after[itemID] == nil then
      A.BankMove("in", itemID, had, nil, t)
      n = n + 1
    end
  end
  return n
end

function A.Prune(t)
  local db = A.Db()
  local keep = {}
  for _, m in ipairs(db.moves) do
    if m.t >= t - A.KEEP then
      keep[#keep + 1] = m
    end
  end
  db.moves = keep
end

-- an account's bank moves since a time, newest first
function A.Moves(account, since)
  local out = {}
  local list = A.Db().moves
  for k = #list, 1, -1 do
    local m = list[k]
    if m.account == account and m.t >= (since or 0) then
      out[#out + 1] = m
    end
  end
  table.sort(out, function(x, y)
    return x.t > y.t
  end)
  return out
end

-- ------------------------------------------------------------------------------------------------ the report

-- An account over a range, for the report: the ledger's totals, what went into and out of the bank, what is carried
--   { summary, into = { gold, items }, out = { gold, items }, fees = { paid, back }, held }
function A.Totals(account, since, ledger)
  local t = {
    summary = ledger and ledger:Summary(since, nil, account) or {},
    into = { gold = 0, items = 0 },
    out = { gold = 0, items = 0 },
    fees = { paid = 0, back = 0 },
    held = A.Held(account),
  }
  for _, m in ipairs(A.Moves(account, since)) do
    if m.kind == "fee" then
      t.fees.paid = t.fees.paid + (m.amount or 0)
    elseif m.kind == "refund" then
      t.fees.back = t.fees.back + (m.amount or 0)
    elseif m.kind == "in" or m.kind == "out" then
      local side = m.kind == "in" and t.into or t.out
      side.gold, side.items = side.gold + (m.amount or 0), side.items + (m.qty or 0)
    end
  end
  return t
end

-- the report as text to copy: money(copper) -> text (plain, no colour codes)
function A.Report(account, rangeLabel, totals, money)
  local L, s = ns.L, totals.summary
  local function line(label, text)
    return ("%-14s %s"):format(label, text)
  end
  local function both(side)
    return money(side.gold) .. " · " .. L["%d items"]:format(side.items)
  end
  return table.concat({
    A.Name(account) .. " · " .. (rangeLabel or ""),
    line(L["Sold"], money(s.income or 0) .. "  (" .. L["%d sales"]:format(s.sales or 0) .. ")"),
    line(L["Bought"], money(s.spent or 0) .. "  (" .. L["%d purchases"]:format(s.buys or 0) .. ")"),
    line(L["Profit"], money(s.profit or 0)),
    line(L["AH deposits"], L["paid %s · back %s"]:format(money(totals.fees.paid), money(totals.fees.back))),
    line(L["Into the bank"], both(totals.into)),
    line(L["Out of it"], both(totals.out)),
    line(L["Carried"], money(totals.held.gold) .. " · " .. L["%d items"]:format(totals.held.units)),
  }, "\n")
end
