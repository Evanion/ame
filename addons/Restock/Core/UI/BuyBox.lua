-- The ask-first box (board "Ask before buying"): under the merchant window when "Buy at vendors without asking" is
-- off and the vendor sells something the list is short of. One click buys it all; "Not now" hides it for this visit.
local _, ns = ...
local L = ns.L
local Kit, Layout = ns.Kit, ns.Layout

local BuyBox = { W = 360, ROW = 24 }
ns.BuyBox = BuyBox

-- frame 2, pads 20, title 20, table frame and header 2 + 22, total 18, buttons 24, note 32, gaps 4 x 6
local FIXED = 2 + 20 + 20 + 24 + 18 + 24 + 32 + 24

function BuyBox.Height(rows)
  return FIXED + rows * BuyBox.ROW
end

local function buys(r)
  if r.stack > 1 then
    return r.units .. " " .. Kit.Color("dim", ("(%d × %d)"):format(r.bundles, r.stack))
  end
  return tostring(r.units)
end

function BuyBox.Tree(rows, total)
  local count = 0
  local list = {
    {
      id = "buy.head",
      type = "listrow",
      props = { gap = 8, padX = 8, line = "bottom" },
      meta = { h = 22 },
      children = {
        {
          id = "buy.h1",
          type = "text",
          props = { text = L["This vendor sells"], size = 11, color = "dim" },
          meta = { grow = 1 },
        },
        {
          id = "buy.h2",
          type = "text",
          props = { text = L["Buys"], size = 11, color = "dim", justify = "RIGHT" },
          meta = { w = 70 },
        },
        {
          id = "buy.h3",
          type = "text",
          props = { text = L["Cost"], size = 11, color = "dim", justify = "RIGHT" },
          meta = { w = 76 },
        },
      },
    },
  }
  for i, r in ipairs(rows) do
    local id = "buy." .. r.id
    count = count + (r.units > 0 and 1 or 0)
    list[#list + 1] = {
      id = id,
      type = "listrow",
      props = { gap = 8, padX = 8, align = "center", line = i > 1 and "top" or nil },
      meta = { h = BuyBox.ROW },
      children = {
        { id = id .. ".item", type = "itemlink", props = { item = r.id }, meta = { grow = 1, h = 18 } },
        {
          id = id .. ".units",
          type = "text",
          props = { text = buys(r), justify = "RIGHT" },
          meta = { w = 70, h = 18 },
        },
        {
          id = id .. ".cost",
          type = "text",
          props = { text = Kit.Money(r.cost), justify = "RIGHT" },
          meta = { w = 76, h = 18 },
        },
      },
    }
  end
  local label = count == 1 and L["Buy 1 item"] or L["Buy %d items"]:format(count)
  return {
    id = "buybox",
    type = "column",
    props = { gap = 6, pad = 10 },
    children = {
      {
        id = "buy.title",
        type = "row",
        props = { align = "center" },
        meta = { h = 20 },
        children = {
          {
            id = "buy.name",
            type = "text",
            props = { text = L["Restock here"], font = "display", size = 15, color = "heading" },
            meta = { grow = 1, h = 20 },
          },
          {
            id = "buy.count",
            type = "text",
            props = {
              text = #rows == 1 and L["1 item on your list"] or L["%d items on your list"]:format(#rows),
              size = 11,
              color = "dim",
              justify = "RIGHT",
            },
            meta = { w = 140, h = 18 },
          },
        },
      },
      { id = "buy.list", type = "box", meta = { grow = 1 }, children = list },
      {
        id = "buy.total",
        type = "row",
        meta = { h = 18 },
        children = {
          { id = "buy.all", type = "text", props = { text = L["All of it"], color = "dim" }, meta = { grow = 1 } },
          { id = "buy.sum", type = "text", props = { text = Kit.Money(total), justify = "RIGHT" }, meta = { w = 120 } },
        },
      },
      {
        id = "buy.actions",
        type = "row",
        props = { gap = 8 },
        meta = { h = 24 },
        children = {
          {
            id = "buy.go",
            type = "button",
            props = { label = label, action = "buy", variant = count > 0 and "primary" or "disabled" },
          },
          { id = "buy.no", type = "button", props = { label = L["Not now"], action = "close" } },
        },
      },
      {
        id = "buy.note",
        type = "text",
        props = {
          text = L["Buys up to Keep, in the vendor's stacks. Change what is bought in /restock."],
          size = 11,
          color = "dim",
          wrap = true,
        },
        meta = { h = 32 },
      },
    },
  }
end

local handlers = {
  buy = function()
    BuyBox:Hide()
    ns.Merchant:Run()
  end,
  close = function()
    BuyBox.dismissed = true
    BuyBox:Hide()
  end,
}

function BuyBox:Create()
  local f = CreateFrame("Frame", "RestockBuyBox", UIParent, "BackdropTemplate")
  Kit.Box(f, "bg", "frame")
  f:SetWidth(BuyBox.W)
  f:SetFrameStrata("HIGH")
  f:EnableMouse(true)
  f:Hide()
  local root = CreateFrame("Frame", nil, f)
  root:SetPoint("TOPLEFT", 1, -1)
  root:SetPoint("BOTTOMRIGHT", -1, 1)
  self.renderer = Layout.Renderer(root, Layout.Context(handlers))
  self.frame = f
  return f
end

function BuyBox:Show(rows, total)
  local f = self.frame or self:Create()
  f:ClearAllPoints()
  if MerchantFrame then
    f:SetPoint("TOPLEFT", MerchantFrame, "BOTTOMLEFT", 0, -4)
  else
    f:SetPoint("CENTER")
  end
  f:SetHeight(BuyBox.Height(#rows))
  f:Show()
  self.renderer:Render(BuyBox.Tree(rows, total))
end

function BuyBox:Hide()
  if self.frame then
    self.frame:Hide()
  end
end

-- while it is open: follow the bags, the list and the gold
local function refresh()
  local f = BuyBox.frame
  if not (f and f:IsShown()) or ns.Merchant.running then
    return
  end
  local rows, total = ns.Merchant:Plan()
  if #rows == 0 then
    BuyBox:Hide()
  else
    BuyBox:Show(rows, total)
  end
end

ns.On("RESTOCK_CHANGED", refresh)
ns.On("PLAYER_MONEY", refresh)
ns.On("MERCHANT_SHOW", function()
  BuyBox.dismissed = false
end)
