-- Kitted's widgets, registered with the layout engine (Core/UI/Layout.lua) and drawn with Core/UI/Kit.lua. Each
-- is the board component of the same look (docs/design). A widget reports a click by dispatching its named action.
--
--   text      { text, color?, font? "ui"|"display", size?, bold?, justify?, wrap? }
--   button    { label, action?, payload?, variant? "normal"|"primary"|"ghost", off?, size?, tip? }
--             off: drawn faded, does nothing (its tip says why)
--   check     { label?, checked?, action?, payload?, center?, tip? }   action gets { checked, payload }
--   field     { value?, placeholder?, max?, focus?, action?, change?, cancel?, payload?, tip? }   a line of text.
--             change gets { text, payload } as it is typed; action gets it on Enter and when the box loses focus;
--             Escape puts the old value back and sends cancel. focus: takes the keyboard when it appears
--   textbox   { value?, placeholder?, change?, payload? }   several lines of text; change as for field
--   tabs      { tabs = { { id, label }, ... }, active, action }       action gets the tab's id
--   box       container: a flat framed block; { fill?, line?, layout? "column"|"row"|"fill", wheel?, gap, pad... }
--             wheel: an action that gets { delta } when the mouse wheel turns over it
--   listrow   container: a row of a list; { line? "top"|"bottom", action?, payload?, picked?, gap, pad... }
--             action: a click on the row sends it; picked: the control fill and the accent's mark on the left
--   titlebar  { title, action, right?, stripe? } the warm bar: the title, rich text right (right), a close
--             button (action), the left stripe in stripe's colour ({ r, g, b }); drags the window
--   statusbar { left?, right?, tip? }  the row under the window; tip: shown while the mouse is over it
--   meter     { value }                 a thin bar, filled to value (0 to 1) in the accent colour
local _, ns = ...

local Layout, Kit = ns.Layout, ns.Kit

local function dispatch(ctx, action, payload, extra)
  if action and ctx then
    if extra then
      payload = { payload = payload }
      for k, v in pairs(extra) do
        payload[k] = v
      end
    end
    ctx:Dispatch(action, payload)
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
    bold = "boolean?",
    justify = "string?",
    wrap = "boolean?",
    indent = "number?",
  },
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.fs = Kit.Text(f)
    return f
  end,
  update = function(f, p)
    -- One line: held by its left and right edges only and centred, its height its own. Wrapped text fills its cell.
    local fs = f.fs
    fs:ClearAllPoints()
    if p.wrap then
      fs:SetAllPoints()
    else
      fs:SetPoint("LEFT", p.indent or 0, 0)
      fs:SetPoint("RIGHT", 0, 0)
    end
    Kit.SetFont(fs, p.font, p.size or 12, p.bold)
    Kit.SetColor(fs, p.color or "text")
    fs:SetJustifyH(p.justify or "LEFT")
    fs:SetJustifyV(p.wrap and "MIDDLE" or "MIDDLE")
    fs:SetWordWrap(p.wrap and true or false)
    fs:SetText(p.text)
  end,
  size = function(f, p)
    return textWidth(f.fs) + 2 + (p.indent or 0), (p.size or 12) + 6
  end,
})

-- ----------------------------------------------------------------------------------------------------- button

local function lookButton(b)
  local v, off = b.variant, b.props.off
  if v == "ghost" then
    Kit.SetColor(b.label, b.over and not off and "white" or "dim")
  elseif v == "primary" and not off then
    Kit.Box(b, b.over and Kit.PrimaryHover() or Kit.Primary(), Kit.Accent())
    Kit.SetColor(b.label, "white")
  else
    Kit.Box(b, "control", "controlLine")
    Kit.SetColor(b.label, b.over and not off and "white" or "soft")
  end
  b:SetAlpha(off and 0.45 or 1)
end

Layout.Register("button", {
  props = {
    label = "string",
    action = "string?",
    payload = "any?",
    variant = "string?",
    off = "boolean?",
    size = "number?",
    tip = "string?",
  },
  create = function(parent, ctx)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b.label = Kit.Text(b, { size = 11, justify = "CENTER" })
    b.label:SetPoint("CENTER")
    b:SetScript("OnClick", function(self)
      if not self.props.off then
        dispatch(ctx, self.props.action, self.props.payload)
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
      return math.max(textWidth(b.label) + 4, 18), 18
    end
    return math.max(textWidth(b.label) + 22, 24), 24
  end,
})

-- ----------------------------------------------------------------------------------------------------- check

Layout.Register("check", {
  props = {
    label = "string?",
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
    b:SetScript("OnClick", function(self)
      self.checked = not self.checked
      self:Draw()
      dispatch(ctx, self.props.action, self.props.payload, { checked = self.checked })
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
    b:Draw()
  end,
  size = function(b, p)
    if not p.label then
      return 14, 14
    end
    return 22 + textWidth(b.label), 15
  end,
})

-- ----------------------------------------------------------------------------------------------------- field

Layout.Register("field", {
  props = {
    value = "string?",
    placeholder = "string?",
    max = "number?",
    focus = "boolean?",
    select = "boolean?",
    action = "string?",
    change = "string?",
    cancel = "string?",
    payload = "any?",
    tip = "string?",
  },
  create = function(parent, ctx)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    Kit.Box(box, "bg", "controlLine")
    box:SetAutoFocus(false)
    box:SetTextInsets(8, 8, 0, 0)
    Kit.SetFont(box, "ui", 12)
    Kit.SetColor(box, "text")
    box.hint = Kit.Text(box, { size = 12, color = "dim" })
    box.hint:SetPoint("LEFT", 8, 0)
    box.hint:SetPoint("RIGHT", -8, 0)
    box:SetScript("OnTextChanged", function(self, user)
      self.hint:SetShown(self:GetText() == "")
      if user then
        dispatch(ctx, self.props.change, self.props.payload, { text = self:GetText() })
      end
    end)
    box:SetScript("OnEnterPressed", function(self)
      self.entered = true
      self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
      self.cancelled = true
      self:ClearFocus()
    end)
    box:SetScript("OnEditFocusGained", function(self)
      Kit.Box(self, "bg", Kit.Accent())
    end)
    box:SetScript("OnEditFocusLost", function(self)
      Kit.Box(self, "bg", "controlLine")
      local p = self.props or {}
      local entered = self.entered
      self.entered = nil
      if self.cancelled then
        self.cancelled = nil
        self:SetText(p.value or "")
        dispatch(ctx, p.cancel, p.payload)
      elseif p.action then
        dispatch(ctx, p.action, p.payload, { text = self:GetText(), entered = entered or false })
      end
    end)
    tip(box)
    return box
  end,
  update = function(box, p)
    box.props = p
    box:SetMaxBytes(p.max and p.max + 1 or 0) -- 0: no limit (a WoWSims export or a pasted import is long)
    box.hint:SetText(p.placeholder or "")
    if not box:HasFocus() then
      box:SetText(p.value or "")
    end
    box.hint:SetShown(box:GetText() == "")
    if p.focus then
      if box.focusFor ~= (p.payload or true) then
        box.focusFor = p.payload or true
        box:SetText(p.value or "")
        box:SetFocus()
        if p.select then
          box:HighlightText() -- ready for Ctrl+C
        end
      end
    else
      box.focusFor = nil
    end
  end,
  size = function()
    return 150, 28
  end,
})

-- ----------------------------------------------------------------------------------------------------- tabs

-- several lines of text, to paste into
Layout.Register("textbox", {
  props = { value = "string?", placeholder = "string?", change = "string?", payload = "any?" },
  create = function(parent, ctx)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    Kit.Box(f, "bg", "controlLine")
    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", 8, -6)
    scroll:SetPoint("BOTTOMRIGHT", -8, 6)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetMaxBytes(0)
    Kit.SetFont(box, "ui", 12)
    Kit.SetColor(box, "text")
    box:SetWidth(400)
    scroll:SetScrollChild(box)
    scroll:SetScript("OnSizeChanged", function(_, w)
      box:SetWidth(w)
    end)
    local function scrollTo(y)
      local max = scroll:GetVerticalScrollRange() or 0
      scroll:SetVerticalScroll(math.max(0, math.min(max, y)))
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
      scrollTo((scroll:GetVerticalScroll() or 0) - delta * 32)
    end)
    box:SetScript("OnCursorChanged", function(_, _, y, _, h)
      local top, view = scroll:GetVerticalScroll() or 0, scroll:GetHeight() or 0
      y = -(y or 0)
      if y < top then
        scrollTo(y)
      elseif y + (h or 0) > top + view then
        scrollTo(y + (h or 0) - view)
      end
    end)
    local function focus()
      box:SetFocus()
    end
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", focus)
    scroll:SetScript("OnMouseDown", focus)
    f.hint = Kit.Text(f, { size = 12, color = "dim" })
    f.hint:SetPoint("TOPLEFT", 8, -8)
    box:SetScript("OnTextChanged", function(self, user)
      f.hint:SetShown(self:GetText() == "")
      if user then
        dispatch(ctx, f.props.change, f.props.payload, { text = self:GetText() })
      end
    end)
    box:SetScript("OnEscapePressed", function(self)
      self:ClearFocus()
    end)
    box:SetScript("OnEditFocusGained", function()
      Kit.Box(f, "bg", Kit.Accent())
    end)
    box:SetScript("OnEditFocusLost", function()
      Kit.Box(f, "bg", "controlLine")
    end)
    f.box = box
    return f
  end,
  update = function(f, p)
    f.props = p
    f.hint:SetText(p.placeholder or "")
    if not f.box:HasFocus() then
      f.box:SetText(p.value or "")
    end
    f.hint:SetShown(f.box:GetText() == "")
  end,
  size = function()
    return 300, 120
  end,
})

-- tabs { tabs = { { id, label } }, active, action, toggle? }
--   toggle = { label, options = { { key, label } }, selected, action }
-- toggle: a choice at the right end of the tab row (the loot window's "Loot by"); its action gets { key }
Layout.Register("tabs", {
  props = { tabs = "table", active = "string", action = "string", toggle = "table?" },
  create = function(parent, ctx)
    local f = CreateFrame("Frame", nil, parent)
    Kit.Line(f, "BOTTOM", "line")
    f.buttons = {}
    f.ctx = ctx
    return f
  end,
  update = function(f, p)
    f.props = p
    local x = 8
    for i, tab in ipairs(p.tabs) do
      local b = f.buttons[i]
      if not b then
        b = CreateFrame("Button", nil, f)
        b.label = Kit.Text(b, { size = 12, justify = "CENTER" })
        b.label:SetPoint("CENTER")
        b.under = b:CreateTexture(nil, "OVERLAY")
        b.under:SetPoint("BOTTOMLEFT")
        b.under:SetPoint("BOTTOMRIGHT")
        b.under:SetHeight(2)
        Kit.Fill(b.under, Kit.Accent())
        b:SetScript("OnClick", function(self)
          dispatch(f.ctx, f.props.action, self.id)
        end)
        b:SetScript("OnEnter", function(self)
          if not self.on then
            Kit.SetColor(self.label, "white")
          end
        end)
        b:SetScript("OnLeave", function(self)
          Kit.SetColor(self.label, self.on and "heading" or "dim")
        end)
        f.buttons[i] = b
      end
      b.id, b.on = tab.id, tab.id == p.active
      b.label:SetText(tab.label)
      Kit.SetColor(b.label, b.on and "heading" or "dim")
      b.under:SetShown(b.on)
      local w = textWidth(b.label) + 24
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", x, 0)
      b:SetSize(w, 28)
      b:Show()
      x = x + w + 2
    end
    for i = #p.tabs + 1, #f.buttons do
      f.buttons[i]:Hide()
    end
    f.toggles = f.toggles or {}
    local t = p.toggle
    local right = -8
    for i = #(t and t.options or {}), 1, -1 do
      local opt = t.options[i]
      local b = f.toggles[i]
      if not b then
        b = CreateFrame("Button", nil, f, "BackdropTemplate")
        b.label = Kit.Text(b, { size = 12, justify = "CENTER" })
        b.label:SetPoint("CENTER")
        b:SetScript("OnClick", function(self)
          dispatch(f.ctx, f.props.toggle.action, { key = self.key })
        end)
        f.toggles[i] = b
      end
      local on = opt[1] == t.selected
      b.key = opt[1]
      b.label:SetText(opt[2])
      Kit.Box(b, on and Kit.Primary() or "control", on and Kit.Accent() or "controlLine")
      Kit.SetColor(b.label, on and "white" or "soft")
      local w = textWidth(b.label) + 20
      b:ClearAllPoints()
      b:SetPoint("TOPRIGHT", right, -3)
      b:SetSize(w, 22)
      b:Show()
      right = right - w
    end
    for i = #(t and t.options or {}) + 1, #f.toggles do
      f.toggles[i]:Hide()
    end
    if not f.toggleLabel then
      f.toggleLabel = Kit.Text(f, { size = 11, color = "dim" })
    end
    f.toggleLabel:ClearAllPoints()
    f.toggleLabel:SetPoint("RIGHT", f, "TOPRIGHT", right - 8, -14)
    f.toggleLabel:SetText(t and t.label or "")
    f.toggleLabel:SetShown(t ~= nil)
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
      dispatch(ctx, self.props.wheel, nil, { delta = delta })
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
  props = with({ line = "string?", action = "string?", payload = "any?", picked = "boolean?" }),
  create = function(parent, ctx)
    local f = CreateFrame("Button", nil, parent)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.mark = Kit.Line(f, "LEFT", Kit.Accent(), 2)
    f.top = Kit.Line(f, "TOP", "lineSoft")
    f.bottom = Kit.Line(f, "BOTTOM", "line")
    f:SetScript("OnClick", function(self)
      dispatch(ctx, self.props.action, self.props.payload)
    end)
    return f
  end,
  update = function(f, p)
    f.props = p
    f.top:SetShown(p.line == "top")
    f.bottom:SetShown(p.line == "bottom")
    Kit.Fill(f.bg, "control")
    f.bg:SetShown(p.picked and true or false)
    f.mark:SetShown(p.picked and true or false)
    f:EnableMouse(p.action ~= nil)
  end,
  arrange = Layout.ARRANGE.row,
})

-- ----------------------------------------------------------------------------------------------------- chrome

Layout.Register("titlebar", {
  props = { title = "string", action = "string", right = "string?", stripe = "table?" },
  create = function(parent, ctx)
    local f = CreateFrame("Frame", nil, parent)
    Kit.Chrome(f)
    f.right = Kit.Text(f, { size = 13, color = "text", justify = "RIGHT" })
    f.right:SetPoint("RIGHT", -40, 0)
    Kit.Line(f, "BOTTOM", "frameLit")
    f.stripe = Kit.Line(f, "LEFT", Kit.Accent(), 4)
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
      dispatch(ctx, f.props.action)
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
    f.right:SetText(p.right or "")
    if p.stripe then -- { r, g, b }: your GearScore's colour
      f.stripe:SetColorTexture(p.stripe[1], p.stripe[2], p.stripe[3], 1)
    else
      Kit.Fill(f.stripe, Kit.Accent())
    end
  end,
  size = function()
    return 200, 36
  end,
})

Layout.Register("meter", {
  props = { value = "number" },
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    Kit.Fill(bg, "control")
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT")
    f.fill:SetPoint("BOTTOMLEFT")
    Kit.Fill(f.fill, "accent")
    f:SetScript("OnSizeChanged", function(self)
      self.fill:SetWidth(math.max(0.01, self:GetWidth() * (self.value or 0)))
    end)
    return f
  end,
  update = function(f, p)
    f.value = math.max(0, math.min(1, p.value or 0))
    f.fill:SetWidth(math.max(0.01, f:GetWidth() * f.value))
  end,
  size = function()
    return 100, 4
  end,
})

Layout.Register("statusbar", {
  props = { left = "string?", right = "string?", tip = "string?" },
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(true)
    tip(f)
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
    f.props = p
    f.left:SetText(p.left or "")
    f.right:SetText(p.right or "")
  end,
  size = function()
    return 200, 26
  end,
})
