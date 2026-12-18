-- At a vendor: what it sells of the list is bought up to Keep (Stock.Purchases), by itself or after one click in
-- the buy box (settings.autoBuy).
--
-- This client (probed 2026-12-08): GetMerchantNumItems, GetMerchantItemID, C_MerchantFrame.GetItemInfo (price,
-- stackCount, numAvailable, hasExtendedCost), GetMerchantItemMaxStack, BuyMerchantItem(index, units). Until an
-- item's data has loaded its name is nil and its max stack reads 1, so the offers are read again a moment later.
-- Purchases go out one call at a time, each waiting until the bags hold what it bought: several sent together can
-- be refused ("merchant is busy"). Nothing is sent twice. Offer reading and call splitting from Azeroth Mercantile
-- Exchange (Core/UI/VendorPanel.lua).
--
--   Merchant.Offers() -> offers, loaded     Merchant:Plan() -> rows, total     Merchant:Run()
local _, ns = ...
local Stock = ns.Stock

local Merchant = { open = false, WAIT = 4, RETRIES = 6 }
ns.Merchant = Merchant

function Merchant.Offers()
  local n = GetMerchantNumItems and GetMerchantNumItems() or 0
  local get = C_MerchantFrame and C_MerchantFrame.GetItemInfo
  local out, loaded = {}, true
  for i = 1, n do
    local id = GetMerchantItemID and GetMerchantItemID(i)
    local info = get and get(i)
    if id and info and (info.price or 0) > 0 and not info.hasExtendedCost then
      local stack = math.max(1, info.stackCount or 1)
      local max = GetMerchantItemMaxStack and GetMerchantItemMaxStack(i) or 1
      local known = ns.Items.Info(id).maxStack
      if not info.name and not known then
        loaded = false
        if C_Item and C_Item.RequestLoadItemDataByID then
          C_Item.RequestLoadItemDataByID(id)
        end
      end
      local available = info.numAvailable
      if ns.db and (not available or available < 0) then
        ns.db.prices[id] = math.floor(info.price / stack + 0.5)
      end
      out[#out + 1] = {
        index = i,
        id = id,
        price = info.price,
        stack = stack,
        available = available or -1,
        maxStack = math.max(max or 1, known or 1, stack),
      }
    end
  end
  return out, loaded
end

function Merchant:Plan()
  local offers, loaded = Merchant.Offers()
  local rows, total = Stock.Purchases(ns.List.Items(), ns.Bags.Count(), offers, GetMoney and GetMoney() or math.huge)
  return rows, total, loaded
end

-- what arrived, counted from the bags; what it cost, from the vendor's prices (the gold itself arrives a moment
-- after the items, so the purse is not asked)
local function result(self)
  local have = ns.Bags.Count()
  local rows, cost = {}, 0
  for _, w in ipairs(self.wanted) do
    local got = math.max(0, (have[w.id] or 0) - (self.before[w.id] or 0))
    local partial = w.partial
    if not partial and got < w.units and not self.closed then
      partial = "refused"
    end
    cost = cost + got * w.each
    rows[#rows + 1] = { id = w.id, units = got, want = w.want, partial = partial }
  end
  local line = ns.Report.Bought(rows, cost)
  if line then
    ns.Print(line)
  end
end

local function finish(self)
  self.running, self.current = false, nil
  result(self)
  ns.Fire("RESTOCK_CHANGED")
end

-- Send the next call. The one after it goes when the bags hold what this one bought, and not before: any other
-- change to the bags says nothing about it. An order is never sent twice: one that has not arrived after WAIT
-- seconds is left, and the report says what is missing (buying it again on a guess could buy it double).
local function step(self, token)
  if token ~= self.token or not self.running then
    return
  end
  local call = self.open and table.remove(self.queue, 1)
  if not call then
    return finish(self)
  end
  local current = { id = call.id, target = (ns.Bags.Count()[call.id] or 0) + call.units }
  self.current = current
  BuyMerchantItem(call.index, call.units)
  ns.After(Merchant.WAIT, function()
    if self.current == current then
      self.current = nil
      step(self, token)
    end
  end)
end

function Merchant:Run(rows)
  if self.running or not self.open then
    return false
  end
  rows = rows or self:Plan()
  local queue, wanted = {}, {}
  for _, r in ipairs(rows) do
    wanted[#wanted + 1] =
      { id = r.id, want = r.want, units = r.units, partial = r.partial, each = r.units > 0 and r.cost / r.units or 0 }
    for _, units in ipairs(r.calls) do
      queue[#queue + 1] = { index = r.index, id = r.id, units = units }
    end
  end
  if #wanted == 0 then
    return false
  end
  self.running, self.queue, self.wanted, self.closed = true, queue, wanted, false
  self.before = ns.Bags.Count()
  self.token = (self.token or 0) + 1
  step(self, self.token)
  return true
end

-- the vendor just opened: buy, or show the box; attempt counts the waits for item data
local function opened(self, visit, attempt)
  if visit ~= self.visit or not self.open or self.running then
    return
  end
  local rows, total, loaded = self:Plan()
  if not loaded and attempt < Merchant.RETRIES then
    return ns.After(0.3, function()
      opened(self, visit, attempt + 1)
    end)
  end
  if #rows == 0 then
    return
  end
  if ns.db.settings.autoBuy then
    self:Run(rows)
  elseif ns.BuyBox then
    ns.BuyBox:Show(rows, total)
  end
end

ns.On("MERCHANT_SHOW", function()
  Merchant.open = true
  Merchant.visit = (Merchant.visit or 0) + 1
  if ns.db then
    opened(Merchant, Merchant.visit, 1)
  end
end)

ns.On("MERCHANT_CLOSED", function()
  Merchant.open = false
  if Merchant.running then
    Merchant.closed = true
    finish(Merchant)
  end
  if ns.BuyBox then
    ns.BuyBox:Hide()
  end
end)

ns.On("BAG_UPDATE_DELAYED", function()
  local self = Merchant
  local current = self.running and self.current
  if current and (ns.Bags.Count()[current.id] or 0) >= current.target then
    self.current = nil
    step(self, self.token)
  end
end)
