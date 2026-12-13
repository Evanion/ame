-- Toasts (board Toast): what a click just did, and what just happened, in the bell's row: a pill, a line with item
-- links, a dim line, and at most one link that opens what it is about. They have their own place on the screen,
-- top right under the minimap, the same with AME's window open or closed. The game's Edit Mode moves them (through
-- LibEditMode: the box "AME toasts") and picks whether the stack grows down or up; the newest sits at the anchor.
-- A toast slides in from the nearer screen edge while it fades in, the others glide to make room, and it fades
-- out in place. A timed toast goes after Toast.LIFE seconds (the mouse over the stack holds it); a sticky one
-- stays until its link or its x.
--
--   Toast.Show(t) -> key      t = { pill, tone?, title = parts, sub = parts?, link?, screen?, params?, sticky?, key?,
--                             kind = "action" (what you did, the default) | "event" (what happened) }
--                             nil when Settings has that kind off. A toast with a key that is showing is replaced.
--   Toast.Close(key)          Toast.Clear()
--   Toast.Added(i, items, note)   "ADDED": items = { { key, count }, ... } went on shopping list i; note: what was
--                             left out and why ("you hold the crate")
--   Toast.Queued(recipe, count, name)   "QUEUED": onto the craft queue
--   Toast.Notice(e)           a notice (Core/Notices.lua) as a toast: an alert or a request stays, the rest are timed
--   Toast.Start()             at login: follow the notices, and join Edit Mode
--   Toast.Tick(now, dt)       drops what ran out and moves the rest; true while anything is moving or fading
--   Toast.Tree(now) -> layout tree       Toast.Slots() -> the toasts to draw, newest first, with x, y and alpha
local _, ns = ...
local L = ns.L

local App, Kit, Layout, W = ns.App, ns.Kit, ns.Layout, ns.Widgets

local Toast = {
  W = 380,
  ROW_H = 46,
  GAP = 6,
  MAX = 3,
  LIFE = 6, -- seconds a timed toast shows
  FADE = 0.5, -- its last seconds, fading
  ENTER = 0.2, -- sliding and fading in
  SLIDE = 40, -- pixels it slides in from
  GLIDE = 0.15, -- seconds the others take to move one row
  DEFAULT = { point = "TOPRIGHT", x = -24, y = -240, up = false },
  list = {},
}
ns.Toast = Toast

local serial = 0

local function clock()
  return GetTime and GetTime() or 0
end

local function setting(key)
  return not ns.Settings or ns.Settings:Get(key) ~= false
end

-- where the stack sits and which way it grows, per Edit Mode layout (AME_DB.toasts)
function Toast.Layout(name)
  local db = _G.AME_DB
  if not db then
    return Toast.DEFAULT
  end
  db.toasts = db.toasts or { layouts = {} }
  name = name or Toast.layoutName or "default"
  local l = db.toasts.layouts[name]
  if not l then
    local d = Toast.DEFAULT
    l = { point = d.point, x = d.x, y = d.y, up = d.up }
    db.toasts.layouts[name] = l
  end
  return l
end

-- ------------------------------------------------------------------------------------------------ the widget

local PILL_W = 66

Layout.Register("toast", {
  props = {
    key = "string",
    pill = "string?",
    tone = "any?",
    title = "any",
    sub = "any?",
    link = "string?",
    alpha = "number?",
  },
  create = function(parent, ctx)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:EnableMouse(true)
    f.edge = f:CreateTexture(nil, "ARTWORK")
    f.edge:SetPoint("TOPLEFT", 1, -1)
    f.edge:SetPoint("BOTTOMLEFT", 1, 1)
    f.edge:SetWidth(2)
    f.pill = CreateFrame("Frame", nil, f, "BackdropTemplate")
    f.pill:SetSize(PILL_W, 18)
    f.pill:SetPoint("LEFT", 12, 0)
    f.pill.text = Kit.Text(f.pill, { size = 9, justify = "CENTER" })
    f.pill.text:SetPoint("CENTER", 0, 0)
    f.close = CreateFrame("Button", nil, f)
    f.close:SetSize(18, 18)
    f.close:SetPoint("RIGHT", -6, 0)
    f.close.label = Kit.Text(f.close, { size = 13, color = "dim", justify = "CENTER" })
    f.close.label:SetPoint("CENTER", 0, 0)
    f.close.label:SetText("×")
    f.close:SetScript("OnEnter", function(self)
      Kit.SetColor(self.label, "white")
    end)
    f.close:SetScript("OnLeave", function(self)
      Kit.SetColor(self.label, "dim")
    end)
    f.close:SetScript("OnClick", function()
      ctx:Dispatch("toastClose", { key = f.key })
    end)
    f.link = CreateFrame("Button", nil, f)
    f.link:SetHeight(18)
    f.link:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
    f.link.label = Kit.Text(f.link, { size = 11, color = "link" })
    f.link.label:SetPoint("CENTER", 0, 0)
    f.link:SetScript("OnClick", function()
      ctx:Dispatch("toastOpen", { key = f.key })
    end)
    f.text = CreateFrame("Frame", nil, f)
    f.title = Kit.Text(f.text, { size = 12 })
    f.sub = Kit.Text(f.text, { size = 11, color = "dim" })
    f.sub:SetPoint("BOTTOMLEFT", 0, 7)
    f.sub:SetPoint("RIGHT", 0, 0)
    if W and W.EnableLinks then
      W.EnableLinks(f.text)
    end
    return f
  end,
  update = function(f, p)
    f.key = p.key
    Kit.Box(f, "panel", "frameLit")
    Kit.Box(f.pill, "control", false)
    Kit.Fill(f.edge, Kit.Accent())
    f.pill.text:SetText(p.pill or "")
    Kit.SetColor(f.pill.text, p.tone or "soft")
    f.link:SetShown(p.link ~= nil)
    f.link.label:SetText(p.link or "")
    f.link:SetWidth(math.ceil(f.link.label:GetStringWidth() or 0) + 4)
    f.title:SetText(Kit.Parts(p.title))
    f.sub:SetText(Kit.Parts(p.sub))
    f.sub:SetShown(p.sub ~= nil)
    f.title:ClearAllPoints()
    if p.sub ~= nil then
      f.title:SetPoint("TOPLEFT", 0, -7)
    else
      f.title:SetPoint("LEFT", 0, 0)
    end
    f.title:SetPoint("RIGHT", 0, 0)
    f.text:ClearAllPoints()
    f.text:SetPoint("TOPLEFT", f.pill, "TOPRIGHT", 10, 14)
    f.text:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
    f.text:SetPoint("RIGHT", p.link ~= nil and f.link or f.close, "LEFT", -8, 0)
    f:SetAlpha(p.alpha or 1)
  end,
  size = function()
    return Toast.W, Toast.ROW_H
  end,
})

-- ------------------------------------------------------------------------------------------------ the stack

local function find(key)
  for i, t in ipairs(Toast.list) do
    if t.key == key then
      return i, t
    end
  end
end

-- how lit a toast is at `now`: fading in over Toast.ENTER, then 1, falling to 0 over its last Toast.FADE seconds;
-- nil once it has run out
function Toast.Alpha(t, now)
  local a = 1
  if t.expires then
    local left = t.expires - now
    if left <= 0 then
      return nil
    end
    a = left < Toast.FADE and left / Toast.FADE or 1
  end
  local age = now - (t.born or now)
  if age < Toast.ENTER then
    a = math.min(a, math.max(0, age / Toast.ENTER))
  end
  return a
end

function Toast.Height()
  return Toast.MAX * Toast.ROW_H + (Toast.MAX - 1) * Toast.GAP
end

-- what Edit Mode shows while you place the stack
local function samples()
  return {
    {
      key = "s1",
      pill = L["ALERT"],
      tone = "warn",
      title = L["A price alert that fired"],
      sub = L["Stays until you open or close it"],
    },
    {
      key = "s2",
      pill = L["SOLD"],
      tone = "gold",
      title = L["An auction that sold"],
      sub = L["Fades after a few seconds"],
    },
    {
      key = "s3",
      pill = L["ADDED"],
      tone = Kit.Accent(),
      title = L["What a click added"],
      sub = L["The newest sits here"],
    },
  }
end

-- the row a toast belongs in, from the top of the box: the newest (the last in the list) at the anchor
local function slotY(i, n, up)
  local step = Toast.ROW_H + Toast.GAP
  local k = n - i -- 0 for the newest
  return up and (Toast.Height() - Toast.ROW_H - k * step) or k * step
end

-- the toasts to draw: { t, x, y, alpha }, each at where it is now on its way to its row. side: 1 when the stack is
-- on the right half of the screen (a toast slides in from the right edge), -1 on the left
function Toast.Slots(now, side)
  local list = Toast.editing and samples() or Toast.list
  local up = Toast.Layout().up
  local out = {}
  for i, t in ipairs(list) do
    local target = slotY(i, #list, up)
    if Toast.editing or t.y == nil then
      t.y = target
    end
    t.target = target
    local age = now - (t.born or (now - Toast.ENTER))
    local p = math.min(1, math.max(0, age / Toast.ENTER))
    out[#out + 1] = {
      t = t,
      x = (side or 1) * Toast.SLIDE * (1 - p),
      y = t.y,
      alpha = Toast.editing and 1 or (Toast.Alpha(t, now) or 0),
    }
  end
  return out
end

function Toast.Tree(now, side)
  local kids = {}
  for i, s in ipairs(Toast.Slots(now, side)) do
    local t = s.t
    kids[i] = {
      id = "toast." .. t.key,
      type = "toast",
      props = {
        key = t.key,
        pill = t.pill,
        tone = t.tone,
        title = t.title,
        sub = t.sub,
        link = t.link,
        alpha = s.alpha,
      },
      meta = { x = s.x, y = s.y, w = Toast.W, h = Toast.ROW_H },
    }
  end
  return { id = "toasts", type = "fill", props = {}, children = kids }
end

-- drops the toasts that ran out and moves the others toward their rows; true while anything is moving or fading
function Toast.Tick(now, dt)
  local busy = false
  for i = #Toast.list, 1, -1 do
    local t = Toast.list[i]
    local a = Toast.Alpha(t, now)
    if not a then
      table.remove(Toast.list, i)
      busy = true
    elseif a < 1 then
      busy = true
    end
  end
  local up = Toast.Layout().up
  local speed = (Toast.ROW_H + Toast.GAP) / Toast.GLIDE
  for i, t in ipairs(Toast.list) do
    local target = slotY(i, #Toast.list, up)
    if t.y == nil then
      t.y = target
    elseif t.y ~= target then
      local step = speed * (dt or 0)
      if math.abs(target - t.y) <= step or step <= 0 then
        t.y = target
      else
        t.y = t.y + (target > t.y and step or -step)
      end
      busy = true
    end
  end
  return busy
end

local function place(h)
  local l = Toast.Layout()
  h:ClearAllPoints()
  h:SetPoint(l.point, UIParent, l.point, l.x, l.y)
end

-- joins the game's Edit Mode: a box to drag, and the way the stack grows
local function editMode(h)
  local lem = LibStub and LibStub("LibEditMode", true)
  if not (lem and lem.AddFrame) then
    return -- run without the library: the stack stays at its default place
  end
  local d = Toast.DEFAULT
  lem:AddFrame(h, function(_, layoutName, point, x, y)
    local l = Toast.Layout(layoutName)
    l.point, l.x, l.y = point, x, y
  end, { point = d.point, x = d.x, y = d.y }, L["AME toasts"])
  lem:AddFrameSettings(h, {
    {
      name = L["Grow up"],
      desc = L["New toasts appear at the bottom of the box and push the older ones up. Untick to have them appear at the top and push the older ones down."],
      kind = lem.SettingType.Checkbox,
      default = d.up,
      get = function(layoutName)
        return Toast.Layout(layoutName).up
      end,
      set = function(layoutName, value)
        Toast.Layout(layoutName).up = value and true or false
        Toast.Draw()
      end,
    },
  })
  lem:RegisterCallback("layout", function(layoutName)
    Toast.layoutName = layoutName
    place(h)
    Toast.Draw()
  end)
  lem:RegisterCallback("enter", function()
    Toast.editing = true
    Toast.Draw()
  end)
  lem:RegisterCallback("exit", function()
    Toast.editing = false
    Toast.Draw()
  end)
end

-- the frame the toasts are drawn in: its own place on the screen
local function host()
  if Toast.host then
    return Toast.host
  end
  if not (App and CreateFrame) then
    return nil
  end
  App:Create()
  if not App.ctx then
    return nil
  end
  local h = CreateFrame("Frame", "AMEToasts", UIParent)
  h:SetFrameStrata("DIALOG")
  h:SetClampedToScreen(true)
  h:SetSize(Toast.W, Toast.Height())
  h.editModeName = L["AME toasts"]
  h:Hide()
  h.renderer = Layout.Renderer(h, App.ctx)
  h:SetScript("OnUpdate", function(self)
    local now = clock()
    local dt = now - (self.last or now)
    self.last = now
    -- the mouse over the stack holds the timed ones
    if self:IsMouseOver() then
      for _, t in ipairs(Toast.list) do
        if t.expires then
          t.expires = t.expires + dt
        end
      end
    end
    if Toast.Tick(now, dt) then
      Toast.Draw()
    end
  end)
  Toast.host = h
  place(h)
  editMode(h)
  return h
end

function Toast.Draw()
  local h = host()
  if not h then
    return
  end
  if #Toast.list == 0 and not Toast.editing then
    h:Hide()
    return
  end
  h:SetScale(ns.Settings and ns.Settings:Get("windowScale") or 1)
  h:Show()
  local x = h.GetCenter and h:GetCenter()
  local mid = UIParent and UIParent.GetWidth and (UIParent:GetWidth() or 0) / 2 or 0
  h.renderer:Render(Toast.Tree(clock(), (x or mid) < mid and -1 or 1))
end

function Toast.Show(t)
  if not setting(t.kind == "event" and "toastEvents" or "toastActions") then
    return nil
  end
  local now = clock()
  serial = serial + 1
  local key = t.key or ("t" .. serial)
  local at, old = find(key)
  if at then
    table.remove(Toast.list, at)
  end
  Toast.list[#Toast.list + 1] = {
    key = key,
    pill = t.pill,
    tone = t.tone,
    title = t.title,
    sub = t.sub,
    link = t.link,
    screen = t.screen,
    params = t.params,
    expires = not t.sticky and (now + Toast.LIFE) or nil,
    born = old and old.born or now, -- replaced in place: it doesn't slide in again
    y = old and old.y or nil,
  }
  -- more than fit: the oldest timed one goes, else the oldest
  while #Toast.list > Toast.MAX do
    local drop = 1
    for i, o in ipairs(Toast.list) do
      if o.expires then
        drop = i
        break
      end
    end
    table.remove(Toast.list, drop)
  end
  Toast.Draw()
  return key
end

function Toast.Close(key)
  local at = find(key)
  if at then
    table.remove(Toast.list, at)
    Toast.Draw()
  end
end

function Toast.Clear()
  Toast.list = {}
  if Toast.host and not Toast.editing then
    Toast.host:Hide()
  end
end

App.actions.toastClose = function(_, p)
  Toast.Close(p and p.key)
end

-- the link: opens what the toast is about, and the toast goes
App.actions.toastOpen = function(app, p)
  local _, t = find(p and p.key)
  if not t then
    return
  end
  Toast.Close(t.key)
  if t.screen then
    app:Show()
    app:Go(App.screens[t.screen] and t.screen or app:TabScreen(t.screen), t.params)
  end
end

-- ------------------------------------------------------------------------------------------------ what toasts

-- items = { { key, count }, ... } went on shopping list i
function Toast.Added(i, items, note)
  local shop = ns.AME and ns.AME.shopping
  local list = shop and shop:Lists()[i]
  if not (list and items and items[1]) then
    return
  end
  local title = { { item = items[1][1], count = items[1][2] } }
  if #items > 1 then
    title[2] = " " .. L["and %d more"]:format(#items - 1)
  end
  local sub = L["To %s"]:format(list.name)
  if note then
    sub = sub .. " · " .. note
  end
  return Toast.Show({
    pill = L["ADDED"],
    tone = Kit.Accent(),
    title = title,
    sub = sub,
    link = L["Open the list"],
    screen = "market",
    params = { mode = "lists", list = "shop:" .. i },
  })
end

-- name: the recipe's, already resolved
function Toast.Queued(recipe, count, name)
  return Toast.Show({
    key = "queued:" .. tostring(recipe),
    pill = L["QUEUED"],
    tone = "good",
    title = ("%d × %s"):format(count or 1, tostring(name or recipe)),
    sub = L["On the craft queue"],
    link = L["Open the queue"],
    screen = "crafting",
    params = { filter = "queued" },
  })
end

-- a notice as a toast, in the bell's own row. What asks something of you stays; news is timed.
local STICKY = { alert = true, craft = true, request = true }
local OPEN = { sold = L["Open auctions"], expired = L["Open auctions"] }
function Toast.Notice(e)
  local Notify = ns.NotifyScreen
  if not (Notify and e) then
    return
  end
  local row = Notify.Row(e, e.at, false)
  local screen, params = Notify.Target(e)
  local sub
  if e.kind == "sold" then
    sub = L["The gold comes by mail in about an hour"]
  elseif e.kind == "expired" then
    sub = L["It comes back by mail"]
  end
  return Toast.Show({
    kind = "event",
    key = "notice:" .. Notify.Key(e),
    pill = row.pill,
    tone = row.tone,
    title = row.title,
    sub = sub,
    link = screen and (OPEN[e.kind] or L["Open"]) or nil,
    screen = screen,
    params = params,
    sticky = STICKY[e.kind] or false,
  })
end

-- follow the notices: one newer than the last seen becomes a toast
function Toast.Follow(notices)
  if not (notices and notices.OnChange) or Toast.following == notices then
    return
  end
  Toast.following = notices
  local newest = notices:List()[1]
  local seen = newest and newest.at or 0
  notices:OnChange(function()
    local e = notices:List()[1]
    if e and (e.at or 0) > seen then
      seen = e.at
      Toast.Notice(e)
    end
  end)
end

-- at login (Launcher:Init): the notices are followed whether or not the window was ever opened
function Toast.Start()
  if ns.AME and ns.AME.notices then
    Toast.Follow(ns.AME.notices)
  end
end
