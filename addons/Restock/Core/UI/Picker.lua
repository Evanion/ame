-- "In your bags" (board of that name): the reagents, consumables and ammunition the bags hold that are not on the
-- list yet, each with an Add button. Opens beside the window.
local _, ns = ...
local L = ns.L
local Layout = ns.Layout

local Picker = { W = 300, H = 240, ROWS = 6, offset = 0 }
ns.Picker = Picker

function Picker.Tree(items, offset)
  local kids = {
    {
      id = "pick.head",
      type = "listrow",
      props = { padX = 10, align = "center", line = "bottom" },
      meta = { h = 26 },
      children = {
        {
          id = "pick.title",
          type = "text",
          props = { text = L["In your bags"], font = "display", size = 14, color = "heading" },
          meta = { grow = 1, h = 20 },
        },
        {
          id = "pick.note",
          type = "text",
          props = { text = L["reagents and consumables"], size = 11, color = "dim", justify = "RIGHT" },
          meta = { w = 150, h = 18 },
        },
      },
    },
  }
  for i = offset + 1, math.min(#items, offset + Picker.ROWS) do
    local it = items[i]
    local id = "pick." .. it.id
    kids[#kids + 1] = {
      id = id,
      type = "listrow",
      props = { gap = 8, padX = 10, align = "center", line = i > offset + 1 and "top" or nil },
      meta = { h = 26 },
      children = {
        { id = id .. ".item", type = "itemlink", props = { item = it.id }, meta = { grow = 1, h = 18 } },
        {
          id = id .. ".count",
          type = "text",
          props = { text = tostring(it.count), color = "dim", justify = "RIGHT" },
          meta = { w = 36, h = 18 },
        },
        {
          id = id .. ".add",
          type = "button",
          props = { label = L["Add"], action = "add", payload = it.id },
          meta = { h = 20 },
        },
      },
    }
  end
  if #items == 0 then
    kids[#kids + 1] = {
      id = "pick.empty",
      type = "text",
      props = { text = "  " .. L["Nothing else to add from your bags."], color = "dim" },
      meta = { h = 26 },
    }
  end
  kids[#kids + 1] = { id = "pick.fill", type = "text", props = { text = "" }, meta = { grow = 1 } }
  kids[#kids + 1] = {
    id = "pick.foot",
    type = "listrow",
    props = { padX = 10, padY = 6, line = "top" },
    meta = { h = 43 },
    children = {
      {
        id = "pick.help",
        type = "text",
        props = {
          text = L["Adds it with Keep set to what you carry now. Items already on the list are left out."],
          size = 11,
          color = "dim",
          wrap = true,
        },
        meta = { grow = 1 },
      },
    },
  }
  return { id = "picker", type = "box", props = { fill = "panel", line = "frame", wheel = "scroll" }, children = kids }
end

function Picker:Items()
  local skip = {}
  for _, e in ipairs(ns.List.Items()) do
    skip[e.id] = true
  end
  return ns.Bags.Consumables(skip)
end

local handlers = {
  add = function(id)
    ns.Window.Add(id)
  end,
  scroll = function(p)
    Picker.offset = Picker.offset - p.delta
    Picker:Refresh()
  end,
}

function Picker:Create()
  local f = CreateFrame("Frame", "RestockPicker", ns.Window.frame)
  f:SetSize(Picker.W, Picker.H)
  f:SetPoint("TOPLEFT", ns.Window.frame, "TOPRIGHT", 4, 0)
  f:EnableMouse(true)
  f:Hide()
  self.ctx = Layout.Context(handlers)
  self.renderer = Layout.Renderer(f, self.ctx)
  self.frame = f
  return f
end

function Picker:Refresh()
  local f = self.frame
  if not (f and f:IsShown()) then
    return
  end
  local items = self:Items()
  self.offset = math.max(0, math.min(self.offset, #items - Picker.ROWS))
  self.renderer:Render(Picker.Tree(items, self.offset))
end

function Picker:Toggle()
  local f = self.frame or self:Create()
  f:SetShown(not f:IsShown())
  self:Refresh()
end

function Picker:Hide()
  if self.frame then
    self.frame:Hide()
  end
end

ns.On("RESTOCK_CHANGED", function()
  Picker:Refresh()
end)
