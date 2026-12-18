-- The window (board "The window"): the list, the add row, the settings, the status row. Its layout is data
-- (Window.Tree), drawn by the layout renderer; the handlers below are its actions.
--
--   Window.State() -> what the tree shows, from the list, the bags and the settings
--   Window.Tree(state) -> layout tree (pure)     Window.Height(rows) -> the window's height for that many rows
--   Window:Toggle(), Window:Show(), Window:Hide(), Window:Refresh()
local _, ns = ...
local L = ns.L
local Kit, Layout, Stock = ns.Kit, ns.Layout, ns.Stock

local Window = { W = 480, ROW = 26, HEAD = 24, MIN_ROWS = 4, MAX_ROWS = 12, offset = 0 }
ns.Window = Window

-- everything but the rows: frame 2, title 36, body pads 20, list frame and header 2 + 24, gaps 20, add row 28,
-- settings 2 + 18 + 4 x 15 + 3 x 7, gap 10, status 26
local FIXED = 2 + 36 + 20 + 2 + 24 + 20 + 28 + 101 + 26

function Window.Rows(count)
  return math.max(Window.MIN_ROWS, math.min(Window.MAX_ROWS, count))
end

function Window.Height(count)
  return FIXED + Window.Rows(count) * Window.ROW
end

local function haveText(e, have)
  local color = have < e.low and "bad" or have < e.keep and "warn" or "text"
  return Kit.Color(color, have) .. Kit.Color("dim", " / " .. e.keep)
end

local function header()
  local function label(id, text, w, justify)
    return {
      id = "head." .. id,
      type = "text",
      props = { text = text, size = 11, color = "dim", justify = justify },
      meta = w and { w = w } or { grow = 1 },
    }
  end
  return {
    id = "head",
    type = "listrow",
    props = { gap = 6, padX = 8, line = "bottom" },
    meta = { h = Window.HEAD },
    children = {
      label("item", L["Item"]),
      label("have", L["In bags"], 56, "RIGHT"),
      label("keep", L["Keep"], 40, "RIGHT"),
      label("low", L["Low at"], 40, "RIGHT"),
      label("buy", L["Buy"], 30, "CENTER"),
      label("bank", L["Bank"], 30, "CENTER"),
      { id = "head.end", type = "text", props = { text = "" }, meta = { w = 18 } },
    },
  }
end

local function row(r)
  local id = "row." .. r.id
  return {
    id = id,
    type = "listrow",
    props = { gap = 6, padX = 8, align = "center", line = "top" },
    meta = { h = Window.ROW },
    children = {
      { id = id .. ".item", type = "itemlink", props = { item = r.id }, meta = { grow = 1, h = 18 } },
      {
        id = id .. ".have",
        type = "text",
        props = { text = r.haveText, justify = "RIGHT" },
        meta = { w = 56, h = 18 },
      },
      {
        id = id .. ".keep",
        type = "input",
        props = { value = tostring(r.keep), action = "keep", payload = r.id, tip = L["How many to carry"] },
        meta = { w = 40, h = 20 },
      },
      {
        id = id .. ".low",
        type = "input",
        props = {
          value = tostring(r.low),
          action = "low",
          payload = r.id,
          tip = L["Counts as low with fewer than this in your bags (0: never)"],
        },
        meta = { w = 40, h = 20 },
      },
      {
        id = id .. ".buy",
        type = "check",
        props = { checked = r.buy, action = "buy", payload = r.id, center = true, tip = L["Buy it at vendors"] },
        meta = { w = 30, h = 18 },
      },
      {
        id = id .. ".bank",
        type = "check",
        props = { checked = r.bank, action = "bank", payload = r.id, center = true, tip = L["Take it from the bank"] },
        meta = { w = 30, h = 18 },
      },
      {
        id = id .. ".remove",
        type = "button",
        props = { label = "×", action = "remove", payload = r.id, variant = "ghost", size = 14, tip = L["Remove"] },
        meta = { w = 18, h = 18 },
      },
    },
  }
end

local function setting(key, label, checked, note)
  return {
    id = "set." .. key,
    type = "check",
    props = { label = label, note = note, checked = checked, action = "setting", payload = key },
    meta = { h = 15 },
  }
end

function Window.Tree(state)
  local list = { header() }
  for _, r in ipairs(state.rows) do
    list[#list + 1] = row(r)
  end
  if state.total == 0 then
    list[#list + 1] = {
      id = "empty",
      type = "text",
      props = { text = L["Nothing on your list yet. Add what you want to keep stocked below."], color = "dim" },
      meta = { h = 40 },
    }
  end
  local s = state.settings
  return {
    id = "window",
    type = "column",
    children = {
      { id = "title", type = "titlebar", props = { title = "Restock", action = "close" }, meta = { h = 36 } },
      {
        id = "body",
        type = "column",
        props = { gap = 10, pad = 10 },
        meta = { grow = 1 },
        children = {
          { id = "list", type = "box", props = { wheel = "scroll" }, meta = { grow = 1 }, children = list },
          {
            id = "add",
            type = "row",
            props = { gap = 8 },
            meta = { h = 28 },
            children = {
              {
                id = "add.drop",
                type = "dropzone",
                props = { text = L["Drop an item here, or Shift-click one, to add it"], action = "add" },
                meta = { grow = 1 },
              },
              {
                id = "add.bags",
                type = "button",
                props = { label = L["In your bags"], action = "picker" },
                meta = { h = 28 },
              },
            },
          },
          {
            id = "settings",
            type = "box",
            props = { gap = 7, padX = 10, padY = 9 },
            meta = { h = 101 },
            children = {
              setting("autoBuy", L["Buy at vendors without asking"], s.autoBuy, L["off: a box asks first"]),
              setting("autoBank", L["Take from the bank when it opens"], s.autoBank),
              setting("warnCapital", L["Tell me in a capital when something is low"], s.warnCapital),
              setting("minimap", L["Minimap button"], s.minimap),
            },
          },
        },
      },
      { id = "status", type = "statusbar", props = { left = state.left, right = state.right }, meta = { h = 26 } },
    },
  }
end

-- pure: the tree's state from the list and the bags. offset: the first row shown (the mouse wheel moves it)
function Window.Build(items, have, settings, prices, offset)
  local visible = Window.Rows(#items)
  offset = math.max(0, math.min(offset or 0, #items - visible))
  local rows = {}
  for i = offset + 1, math.min(#items, offset + visible) do
    local e = items[i]
    local n = have[e.id] or 0
    rows[#rows + 1] = { id = e.id, keep = e.keep, low = e.low, buy = e.buy, bank = e.bank, haveText = haveText(e, n) }
  end
  local low, short = #Stock.Low(items, have), Stock.ShortCount(items, have)
  local left
  if #items == 0 then
    left = ""
  elseif short == 0 then
    left = L["Fully stocked"]
  else
    left = (low > 0 and (Kit.Color("bad", L["%d low"]:format(low)) .. " · ") or "")
      .. L["%d short of Keep"]:format(short)
  end
  local cost = Stock.Cost(items, have, prices)
  return {
    rows = rows,
    total = #items,
    offset = offset,
    settings = {
      autoBuy = settings.autoBuy,
      autoBank = settings.autoBank,
      warnCapital = settings.warnCapital,
      minimap = not (settings.minimap and settings.minimap.hide),
    },
    left = left,
    right = cost > 0 and L["Filling up costs about %s"]:format(Kit.Money(cost)) or "",
  }
end

function Window.State()
  local state = Window.Build(ns.List.Items(), ns.Bags.Count(), ns.db.settings, ns.db.prices, Window.offset)
  Window.offset = state.offset
  return state
end

-- ------------------------------------------------------------------------------------------------ in game

local handlers = {
  close = function()
    Window:Hide()
  end,
  moved = function()
    local f = Window.frame
    local point, _, to, x, y = f:GetPoint(1)
    ns.db.window = { point = point, to = to, x = x, y = y }
  end,
  keep = function(p)
    ns.List.Set(p.payload, "keep", p.text)
  end,
  low = function(p)
    ns.List.Set(p.payload, "low", p.text)
  end,
  buy = function(p)
    ns.List.Set(p.payload, "buy", p.checked)
  end,
  bank = function(p)
    ns.List.Set(p.payload, "bank", p.checked)
  end,
  remove = function(id)
    ns.List.Remove(id)
  end,
  add = function(p)
    Window.Add(p.item)
  end,
  picker = function()
    ns.Picker:Toggle()
  end,
  setting = function(p)
    ns.List.Setting(p.payload, p.checked)
  end,
  scroll = function(p)
    Window.offset = Window.offset - p.delta
    Window:Refresh()
  end,
}

-- add an item and say so when it was there already
function Window.Add(id)
  if not ns.List.Add(id) then
    ns.Print(L["%s is on your list already."]:format(ns.Items.Link(id)))
  else
    Window.offset = math.huge -- the new row is the last one: show it
    Window:Refresh()
  end
end

function Window:Create()
  local f = CreateFrame("Frame", "RestockWindow", UIParent, "BackdropTemplate")
  Kit.Box(f, "bg", "frame")
  f:SetSize(Window.W, Window.Height(0))
  local at = ns.db.window
  f:SetPoint(
    at and at.point or "CENTER",
    UIParent,
    at and (at.to or at.point) or "CENTER",
    at and at.x or 0,
    at and at.y or 0
  )
  f:SetFrameStrata("HIGH")
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:Hide()
  f:SetScript("OnReceiveDrag", function()
    local kind, id = GetCursorInfo()
    if kind == "item" and id then
      ClearCursor()
      Window.Add(id)
    end
  end)
  -- a click on the window's own background ends typing in a number box (the box then saves its value)
  f:SetScript("OnMouseDown", function()
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus and focus.ClearFocus then
      focus:ClearFocus()
    end
  end)
  f:SetScript("OnHide", function()
    if ns.Picker then
      ns.Picker:Hide()
    end
  end)
  if UISpecialFrames then
    table.insert(UISpecialFrames, "RestockWindow") -- Escape closes it
  end
  local root = CreateFrame("Frame", nil, f)
  root:SetPoint("TOPLEFT", 1, -1)
  root:SetPoint("BOTTOMRIGHT", -1, 1)
  self.ctx = Layout.Context(handlers, { window = f })
  self.renderer = Layout.Renderer(root, self.ctx)
  self.frame = f
  return f
end

function Window:Refresh()
  local f = self.frame
  if not (f and f:IsShown()) then
    return
  end
  local state = Window.State()
  f:SetHeight(Window.Height(state.total))
  self.renderer:Render(Window.Tree(state))
end

function Window:Show()
  local f = self.frame or self:Create()
  f:Show()
  self:Refresh()
end

function Window:Hide()
  if self.frame then
    self.frame:Hide()
  end
end

function Window:Toggle()
  if self.frame and self.frame:IsShown() then
    self:Hide()
  else
    self:Show()
  end
end

ns.On("RESTOCK_CHANGED", function()
  Window:Refresh()
end)

-- Shift-click an item (bags, chat, a vendor) while the window is open and no chat box is: onto the list
if hooksecurefunc and HandleModifiedItemClick then
  hooksecurefunc("HandleModifiedItemClick", function(link)
    local f = Window.frame
    if ns.linking or not (f and f:IsShown() and link) then
      return
    end
    if not (IsModifiedClick and IsModifiedClick("CHATLINK")) then
      return
    end
    if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then
      return
    end
    local id = tonumber(tostring(link):match("item:(%d+)"))
    if id then
      Window.Add(id)
    end
  end)
end

-- (SlashCmdList itself is never assigned: writing the game's own global marks every slash command as Restock's,
-- and the protected ones, /invite among them, then fail)
SLASH_RESTOCK1 = "/restock"
SlashCmdList.RESTOCK = function(text)
  local id = tonumber(tostring(text or ""):match("item:(%d+)"))
  if id and ns.db then
    Window:Show()
    Window.Add(id) -- /restock [item link]
  elseif ns.db then
    Window:Toggle()
  end
end
