-- Restock's widgets, registered with the layout engine (Core/UI/Layout.lua) and drawn with Core/UI/Kit.lua. Each is
-- the board component of the same look (docs/design). A widget reports a click by dispatching its named action.
--
--   text      { text, color?, font? "ui"|"display", size?, justify?, wrap? }
--   button    { label, action?, payload?, variant? "normal"|"primary"|"ghost"|"disabled", tip? }
--   check     { label?, note?, checked?, action?, payload?, center?, tip? }   action gets { checked, payload }
--   input     { value?, action?, payload?, tip? }      whole numbers; action gets { text, payload } on Enter and
--                                                      when the box loses focus; Escape puts the old value back
--   itemlink  { item }                 icon, the name in its quality colour; tooltip, Shift-click links it
--   dropzone  { text, action }         takes an item dropped or clicked onto it: action gets { item = itemID }
--   box       container: a flat framed block; { fill?, line?, layout? "column"|"row"|"fill", wheel?, gap, pad... }
--             wheel: an action that gets { delta } when the mouse wheel turns over it
--   listrow   container: a row of a list; { line? "top"|"bottom", gap, pad... }
--   titlebar  { title, action }        the warm bar: the title, a close button (action), drags the window
--   statusbar { left?, right? }        the row under the window
local _, ns = ...

local Layout, Kit = ns.Layout, ns.Kit

local function dispatch(ctx, props, extra)
  if props and props.action and ctx then
    local payload = props.payload
    if extra then
      payload = { payload = payload }
      for k, v in pairs(extra) do
        payload[k] = v
      end
    end
    ctx:Dispatch(props.action, payload)
  end
end

local function textWidth(fs)
  return math.ceil(fs:GetStringWidth() or 0)
end

-- a plain tooltip from props.tip
local function tip(frame)
  frame:HookScript("OnEnter", function(self)
    local text = self.props and self.props.tip
    if text and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(text, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  frame:HookScript("OnLeave", function()
    if GameTooltip then
      GameTooltip:Hide()
    end
  end)
end

-- ----------------------------------------------------------------------------------------------------- text

Layout.Register("text", {
  props = {
    text = "string",
    color = "string?",
    font = "string?",
    size = "number?",
    justify = "string?",
    wrap = "boolean?",
  },
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.fs = Kit.Text(f)
    return f
  end,
  update = function(f, p)
    -- One line: held by its left and right edges only and centred, its height its own (as the labels of the other
    -- widgets are). Fully anchored into a cell taller than its line, the column headers did not draw in game.
    -- Wrapped text fills its cell from the top.
    local fs = f.fs
    fs:ClearAllPoints()
    if p.wrap then
      fs:SetAllPoints()
    else
      fs:SetPoint("LEFT", 0, 0)
      fs:SetPoint("RIGHT", 0, 0)
    end
    Kit.SetFont(fs, p.font, p.size or 12)
    Kit.SetColor(fs, p.color or "text")
    fs:SetJustifyH(p.justify or "LEFT")
    fs:SetJustifyV(p.wrap and "TOP" or "MIDDLE")
    fs:SetWordWrap(p.wrap and true or false)
    fs:SetText(p.text)
  end,
  size = function(f, p)
    return textWidth(f.fs) + 2, (p.size or 12) + 6
  end,
})

-- ----------------------------------------------------------------------------------------------------- button

local function lookButton(b)
  local v = b.variant
  if v == "ghost" then
    Kit.SetColor(b.label, b.over and "white" or (b.props.color or "dim"))
    return
  end
  if v == "primary" then
    Kit.Box(b, b.over and Kit.PrimaryHover() or Kit.Primary(), Kit.Accent())
    Kit.SetColor(b.label, "white")
  else
    Kit.Box(b, "control", "controlLine")
    Kit.SetColor(b.label, b.over and v ~= "disabled" and "white" or "soft")
  end
  b:SetAlpha(v == "disabled" and 0.45 or 1)
end

Layout.Register("button", {
  props = {
    label = "string",
    action = "string?",
    payload = "any?",
    variant = "string?",
    color = "string?",
    size = "number?",
    tip = "string?",
  },
  create = function(parent, ctx)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b.label = Kit.Text(b, { size = 11, justify = "CENTER" })
    b.label:SetPoint("CENTER")
    b:SetScript("OnClick", function(self)
      if self.variant ~= "disabled" then
        dispatch(ctx, self.props)
      end
    end)
    b:SetScript("OnEnter", function(self)
      self.over = true
      lookButton(self)
    end)
    b:SetScript("OnLeave", function(self)
      self.over = false
      lookButton(self)
    end)
    tip(b)
    return b
  end,
  update = function(b, p)
    b.props, b.variant = p, p.variant or "normal"
    if b.variant == "ghost" and b.SetBackdrop then
      b:SetBackdrop(nil)
    end
    Kit.SetFont(b.label, "ui", p.size or 11)
    b.label:SetText(p.label)
    lookButton(b)
  end,
  size = function(b, p)
    if p.variant == "ghost" then
      return 18, 18
    end
    return math.max(textWidth(b.label) + 22, 24), 24
  end,
})

-- ----------------------------------------------------------------------------------------------------- check

Layout.Register("check", {
  props = {
    label = "string?",
    note = "string?",
    checked = "boolean?",
    action = "string?",
    payload = "any?",
    center = "boolean?",
    tip = "string?",
  },
  create = function(parent, ctx)
    local b = CreateFrame("Button", nil, parent)
    b.box = CreateFrame("Frame", nil, b, "BackdropTemplate")
    b.box:SetSize(14, 14)
    b.mark = b.box:CreateTexture(nil, "OVERLAY")
    b.mark:SetPoint("TOPLEFT", 4, -4)
    b.mark:SetPoint("BOTTOMRIGHT", -4, 4)
    b.label = Kit.Text(b, { size = 12, color = "text" })
    b.label:SetPoint("LEFT", b.box, "RIGHT", 8, 0)
    b.note = Kit.Text(b, { size = 11, color = "dim" })
    b.note:SetPoint("LEFT", b.label, "RIGHT", 8, 0)
    b:SetScript("OnClick", function(self)
      self.checked = not self.checked
      self:Draw()
      dispatch(ctx, self.props, { checked = self.checked })
    end)
    function b:Draw()
      Kit.Box(self.box, "control", self.checked and Kit.Accent() or "controlLine")
      Kit.Fill(self.mark, Kit.Accent())
      self.mark:SetShown(self.checked)
    end
    tip(b)
    return b
  end,
  update = function(b, p)
    b.props, b.checked = p, p.checked and true or false
    b.box:ClearAllPoints()
    b.box:SetPoint(p.center and "CENTER" or "LEFT", 0, 0)
    b.label:SetText(p.label or "")
    b.note:SetText(p.note or "")
    b:Draw()
  end,
  size = function(b, p)
    if not p.label then
      return 14, 14
    end
    return 22 + textWidth(b.label) + (p.note and 8 + textWidth(b.note) or 0), 15
  end,
})

-- ----------------------------------------------------------------------------------------------------- input

Layout.Register("input", {
  props = { value = "string?", action = "string?", payload = "any?", tip = "string?" },
  create = function(parent, ctx)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    Kit.Box(box, "bg", "controlLine")
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(4)
    box:SetJustifyH("RIGHT")
    box:SetTextInsets(4, 5, 0, 0)
    Kit.SetFont(box, "ui", 11)
    Kit.SetColor(box, "soft")
    box:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
      self.cancelled = true
      self:ClearFocus()
    end)
    box:SetScript("OnEditFocusGained", function(self)
      Kit.Box(self, "bg", Kit.Accent())
      self:HighlightText()
    end)
    box:SetScript("OnEditFocusLost", function(self)
      Kit.Box(self, "bg", "controlLine")
      self:HighlightText(0, 0)
      local old = self.props and self.props.value or ""
      if self.cancelled or self:GetText() == old then
        self.cancelled = nil
        self:SetText(old)
        return
      end
      dispatch(ctx, self.props, { text = self:GetText() })
    end)
    tip(box)
    return box
  end,
  update = function(box, p)
    box.props = p
    if not box:HasFocus() then
      box:SetText(p.value or "")
    end
  end,
  size = function()
    return 40, 20
  end,
})

-- ----------------------------------------------------------------------------------------------------- item link

-- An item name is always a link: its icon with a 1 px edge in its quality colour, the name in that colour, the
-- game's tooltip on hover, and a modified click does what the game does with a link (Shift: into chat).
Layout.Register("itemlink", {
  props = { item = "number" },
  create = function(parent)
    local f = CreateFrame("Button", nil, parent)
    f.edge = f:CreateTexture(nil, "BACKGROUND")
    f.edge:SetSize(14, 14)
    f.edge:SetPoint("LEFT", 0, 0)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", f.edge, "TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", f.edge, "BOTTOMRIGHT", -1, 1)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.name = Kit.Text(f, { size = 12 })
    f.name:SetPoint("LEFT", 19, 0)
    f.name:SetPoint("RIGHT", 0, 0)
    function f:Draw()
      local id = self.item
      local info = ns.Items.Info(id)
      local text, loaded = ns.Items.Name(id)
      Kit.Fill(self.edge, "q" .. (info.quality or 1))
      if info.icon then
        self.icon:SetTexture(info.icon)
      else
        Kit.Fill(self.icon, "icon")
      end
      self.name:SetText(text)
      if not loaded and self.asked ~= id then
        self.asked = id
        ns.Items.OnLoad(id, function()
          if self.item == id then
            self:Draw()
          end
        end)
      end
    end
    f:SetScript("OnEnter", function(self)
      if GameTooltip and self.item then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then
          GameTooltip:SetItemByID(self.item)
        else
          GameTooltip:SetHyperlink("item:" .. self.item)
        end
        GameTooltip:Show()
      end
    end)
    f:SetScript("OnLeave", function()
      if GameTooltip then
        GameTooltip:Hide()
      end
    end)
    f:SetScript("OnClick", function(self)
      local link = self.item and ns.Items.Info(self.item).link
      if link and HandleModifiedItemClick then
        ns.linking = true -- our own link: not a request to add it to the list
        HandleModifiedItemClick(link)
        ns.linking = nil
      end
    end)
    return f
  end,
  update = function(f, p)
    f.item = p.item
    f:Draw()
  end,
  size = function(f)
    return 21 + textWidth(f.name), 18
  end,
})

-- ----------------------------------------------------------------------------------------------------- drop zone

local function cursorItem()
  if GetCursorInfo then
    local kind, id = GetCursorInfo()
    if kind == "item" and id then
      return id
    end
  end
end

Layout.Register("dropzone", {
  props = { text = "string", action = "string" },
  create = function(parent, ctx)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    Kit.Box(b, "bg", "controlLine")
    b.label = Kit.Text(b, { size = 11, color = "dim" })
    b.label:SetPoint("LEFT", 10, 0)
    b.label:SetPoint("RIGHT", -10, 0)
    local function take(self)
      local id = cursorItem()
      if id then
        ClearCursor()
        dispatch(ctx, self.props, { item = id })
      end
    end
    b:SetScript("OnReceiveDrag", take)
    b:SetScript("OnClick", take)
    b:SetScript("OnEnter", function(self)
      Kit.Box(self, "bg", cursorItem() and Kit.Accent() or "controlLine")
    end)
    b:SetScript("OnLeave", function(self)
      Kit.Box(self, "bg", "controlLine")
    end)
    return b
  end,
  update = function(b, p)
    b.props = p
    b.label:SetText(p.text)
  end,
  size = function()
    return 200, 28
  end,
})

-- ----------------------------------------------------------------------------------------------------- containers

local LAYOUT = {
  gap = "number?",
  pad = "number?",
  padX = "number?",
  padY = "number?",
  align = "string?",
}

local function with(extra)
  local props = {}
  for k, v in pairs(LAYOUT) do
    props[k] = v
  end
  for k, v in pairs(extra) do
    props[k] = v
  end
  return props
end

Layout.Register("box", {
  container = true,
  props = with({ fill = "string?", line = "string?", layout = "string?", wheel = "string?" }),
  create = function(parent, ctx)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f.inner = CreateFrame("Frame", nil, f)
    f.inner:SetPoint("TOPLEFT", 1, -1)
    f.inner:SetPoint("BOTTOMRIGHT", -1, 1)
    f:SetScript("OnMouseWheel", function(self, delta)
      dispatch(ctx, { action = self.props.wheel }, { delta = delta })
    end)
    return f
  end,
  update = function(f, p)
    f.props = p
    Kit.Box(f, p.fill or "panel", p.line or "line")
    f:EnableMouseWheel(p.wheel ~= nil)
  end,
  content = function(f)
    return f.inner
  end,
  inset = function()
    return 1, 1, 1, 1
  end,
  arrange = function(frame, kids, w, h, props)
    Layout.ARRANGE[props.layout or "column"](frame, kids, w, h, props)
  end,
})

Layout.Register("listrow", {
  container = true,
  props = with({ line = "string?" }),
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.top = Kit.Line(f, "TOP", "lineSoft")
    f.bottom = Kit.Line(f, "BOTTOM", "line")
    return f
  end,
  update = function(f, p)
    f.top:SetShown(p.line == "top")
    f.bottom:SetShown(p.line == "bottom")
  end,
  arrange = Layout.ARRANGE.row,
})

-- ----------------------------------------------------------------------------------------------------- chrome

Layout.Register("titlebar", {
  props = { title = "string", action = "string" },
  create = function(parent, ctx)
    local f = CreateFrame("Frame", nil, parent)
    Kit.Chrome(f)
    Kit.Line(f, "BOTTOM", "frameLit")
    Kit.Line(f, "LEFT", Kit.Accent(), 4)
    f.title = Kit.Text(f, { font = "display", size = 15, color = "heading" })
    f.title:SetPoint("LEFT", 14, 0)
    f.close = CreateFrame("Button", nil, f)
    f.close:SetSize(24, 24)
    f.close:SetPoint("RIGHT", -8, 0)
    f.close.label = Kit.Text(f.close, { size = 16, color = "tab", justify = "CENTER" })
    f.close.label:SetPoint("CENTER")
    f.close.label:SetText("×")
    f.close:SetScript("OnEnter", function(self)
      Kit.SetColor(self.label, "white")
    end)
    f.close:SetScript("OnLeave", function(self)
      Kit.SetColor(self.label, "tab")
    end)
    f.close:SetScript("OnClick", function()
      dispatch(ctx, f.props)
    end)
    -- the bar drags the window it sits in
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function()
      if ctx.window and ctx.window:IsMovable() then
        ctx.window:StartMoving()
      end
    end)
    f:SetScript("OnDragStop", function()
      if ctx.window then
        ctx.window:StopMovingOrSizing()
        ctx:Dispatch("moved")
      end
    end)
    return f
  end,
  update = function(f, p)
    f.props = p
    f.title:SetText(p.title)
  end,
  size = function()
    return 200, 36
  end,
})

Layout.Register("statusbar", {
  props = { left = "string?", right = "string?" },
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    Kit.Fill(bg, "chromeBottom")
    Kit.Line(f, "TOP", "frame")
    f.left = Kit.Text(f, { size = 11, color = "dim" })
    f.left:SetPoint("LEFT", 12, 0)
    f.right = Kit.Text(f, { size = 11, color = "dim", justify = "RIGHT" })
    f.right:SetPoint("RIGHT", -12, 0)
    return f
  end,
  update = function(f, p)
    f.left:SetText(p.left or "")
    f.right:SetText(p.right or "")
  end,
  size = function()
    return 200, 26
  end,
})
