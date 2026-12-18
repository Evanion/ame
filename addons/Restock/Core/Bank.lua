-- At the bank: what it holds of the list moves to the bags up to Keep (Stock.Withdrawals), when settings.autoBank
-- is on.
--
-- A move is the game's own pick up and put down: C_Container.PickupContainerItem on the bank slot (or
-- SplitContainerItem for part of a stack), then PickupContainerItem on a bag slot. One move at a time: the next
-- waits until the bank slot is unlocked again.
--
--   Bank:Plan() -> moves, rows     Bank:Run()
local _, ns = ...
local Stock = ns.Stock

local Bank = { open = false, PAUSE = 0.25, TRIES = 12 }
ns.Bank = Bank

local function listed()
  local ids = {}
  for _, e in ipairs(ns.List.Items()) do
    ids[e.id] = true
  end
  return ids
end

function Bank:Plan()
  local have = ns.Bags.Count()
  return Stock.Withdrawals(ns.List.Items(), have, ns.Bags.BankSlots(), ns.Bags.Space(listed()))
end

local function finish(self)
  self.running = false
  local have = ns.Bags.Count()
  local rows = {}
  for _, r in ipairs(self.rows) do
    local got = math.max(0, (have[r.id] or 0) - (self.before[r.id] or 0))
    local short = got < r.want and (r.partial or (self.full and "bags")) or nil
    rows[#rows + 1] = { id = r.id, units = got, want = r.want, partial = short }
  end
  local line = ns.Report.Took(rows)
  if line then
    ns.Print(line)
  end
  ns.Fire("RESTOCK_CHANGED")
end

local function cursorHolds()
  return GetCursorInfo and GetCursorInfo() ~= nil
end

local function step(self, token, tries)
  if token ~= self.token or not self.running then
    return
  end
  local C = C_Container
  local move = self.queue[1]
  if not (self.open and move) or (InCombatLockdown and InCombatLockdown()) then
    -- the last move still has to land before the bags are counted
    return ns.After(Bank.PAUSE * 2, function()
      if token == self.token and self.running then
        finish(self)
      end
    end)
  end
  local function later(n)
    ns.After(Bank.PAUSE, function()
      step(self, token, n)
    end)
  end
  local info = C.GetContainerItemInfo(move.bag, move.slot)
  if info and info.isLocked and tries < Bank.TRIES then
    return later(tries + 1) -- the move before it is still on its way
  end
  table.remove(self.queue, 1)
  if not info or info.itemID ~= move.id or info.isLocked or cursorHolds() then
    return later(0) -- the slot changed under us (or the player holds something): leave it
  end
  local units = math.min(move.count, info.stackCount or 1)
  local bag, slot, empty = ns.Bags.Target(move.id, units, self.claimed)
  if not bag then
    self.full = true
    self.queue = {}
    return later(0)
  end
  if units >= (info.stackCount or 1) then
    C.PickupContainerItem(move.bag, move.slot)
  else
    C.SplitContainerItem(move.bag, move.slot, units)
  end
  if cursorHolds() then
    C.PickupContainerItem(bag, slot)
    local key = bag .. ":" .. slot
    self.claimed[key] = empty and true or ((self.claimed[key] or 0) + units)
  end
  if cursorHolds() then
    ClearCursor() -- it would not go there: back where it came from
  end
  later(0)
end

function Bank:Run()
  if self.running or not self.open then
    return false
  end
  local moves, rows = self:Plan()
  if #rows == 0 then
    return false
  end
  self.running, self.queue, self.rows, self.full = true, moves, rows, false
  self.before, self.claimed = ns.Bags.Count(), {}
  self.token = (self.token or 0) + 1
  step(self, self.token, 0)
  return true
end

ns.On("BANKFRAME_OPENED", function()
  Bank.open = true
  if ns.db and ns.db.settings.autoBank then
    -- a moment for the bank's contents to arrive
    ns.After(0.3, function()
      Bank:Run()
    end)
  end
end)

ns.On("BANKFRAME_CLOSED", function()
  Bank.open = false
end)
