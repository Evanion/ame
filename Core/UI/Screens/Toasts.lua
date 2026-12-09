-- Toasts (board Toast): what a click just did, and what just happened, in the bell's row: a pill, a line with item
-- links, a dim line, and at most one link that opens what it is about. They stack in the window's bottom right
-- corner, over the screen, the newest at the bottom; with the window closed they sit above the action bars.
-- A timed toast fades after Toast.LIFE seconds (the mouse over the stack holds it); a sticky one stays until its
-- link or its x.
--
--   Toast.Show(t) -> key      t = { pill, tone?, title = parts, sub = parts?, link?, screen?, params?, sticky?, key? }
--                             a toast with a key that is showing is replaced, not added again
--   Toast.Close(key)          Toast.Clear()
--   Toast.Added(i, items, note)   "ADDED": items = { { key, count }, ... } went on shopping list i; note: what was
--                             left out and why ("you hold the crate")
--   Toast.Queued(recipe, count, name)   "QUEUED": onto the craft queue
--   Toast.Notice(e)           a notice (Core/Notices.lua) as a sticky toast, while the window is open
--   Toast.Tick(now)           drops what has run out; the host's OnUpdate calls it
--   Toast.Tree(now) -> layout tree
local _, ns = ...
local L = ns.L

local App, Kit, Layout, W = ns.App, ns.Kit, ns.Layout, ns.Widgets

local Toast = { W = 380, ROW_H = 46, GAP = 6, MAX = 3, LIFE = 6, FADE = 0.5, list = {} }
ns.Toast = Toast

local serial = 0

local function clock()
  return GetTime and GetTime() or 0
end

-- ------------------------------------------------------------------------------------------------ the widget

local PILL_W = 66

Layout.Register("toast", {
  props = {
    key = "string",
    pill = "string?",
    tone = "any",
    title = "any",
    sub = "any",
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

-- how lit a toast is at `now`: 1, falling to 0 over its last Toast.FADE seconds; nil once it has run out
function Toast.Alpha(t, now)
  if not t.expires then
    return 1
  end
  local left = t.expires - now
  if left <= 0 then
    return nil
  end
  return left < Toast.FADE and left / Toast.FADE or 1
end

function Toast.Tree(now)
  local kids = {}
  for i, t in ipairs(Toast.list) do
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
        alpha = Toast.Alpha(t, now) or 0,
      },
      meta = { h = Toast.ROW_H },
    }
  end
  return { id = "toasts", type = "column", props = { gap = Toast.GAP }, children = kids }
end

function Toast.Height()
  local n = #Toast.list
  return n * Toast.ROW_H + math.max(0, n - 1) * Toast.GAP
end

-- the frame the toasts are drawn in: the window's while it shows, else the screen's, above the action bars
local function host()
  if Toast.host then
    return Toast.host
  end
  if not (App and App.Enabled and App.Enabled() and CreateFrame) then
    return nil
  end
  App:Create()
  if not App.ctx then
    return nil
  end
  local h = CreateFrame("Frame", "AMEToasts", UIParent)
  h:SetFrameStrata("DIALOG")
  h:Hide()
  h.renderer = Layout.Renderer(h, App.ctx)
  h:SetScript("OnUpdate", function(self)
    local now = clock()
    -- the mouse over the stack holds the timed ones
    if self:IsMouseOver() then
      local dt = now - (self.last or now)
      for _, t in ipairs(Toast.list) do
        if t.expires then
          t.expires = t.expires + dt
        end
      end
    end
    self.last = now
    local fading = Toast.Tick(now)
    local inWindow = App.frame and App.frame:IsShown() or false
    if fading or inWindow ~= self.inWindow then
      Toast.Draw()
    end
  end)
  Toast.host = h
  return h
end

function Toast.Draw()
  local h = host()
  if not h then
    return
  end
  if #Toast.list == 0 then
    h:Hide()
    return
  end
  local inWindow = App.frame and App.frame:IsShown() or false
  h.inWindow = inWindow
  h:ClearAllPoints()
  if inWindow then
    h:SetScale(App.frame:GetScale() or 1)
    h:SetPoint("BOTTOMRIGHT", App.frame, "BOTTOMRIGHT", -12, 34)
  else
    h:SetScale(ns.Settings and ns.Settings:Get("windowScale") or 1)
    h:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220)
  end
  h:SetSize(Toast.W, Toast.Height())
  h:Show()
  h.renderer:Render(Toast.Tree(clock()))
end

-- drops the toasts that ran out; true while one is fading (it wants drawing every frame)
function Toast.Tick(now)
  local fading, dropped = false, false
  for i = #Toast.list, 1, -1 do
    local a = Toast.Alpha(Toast.list[i], now)
    if not a then
      table.remove(Toast.list, i)
      dropped = true
    elseif a < 1 then
      fading = true
    end
  end
  return fading or dropped
end

function Toast.Show(t)
  local now = clock()
  serial = serial + 1
  local key = t.key or ("t" .. serial)
  local at = find(key)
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
  }
  -- more than fit: the oldest timed one goes, else the oldest
  while #Toast.list > Toast.MAX do
    local drop = 1
    for i, old in ipairs(Toast.list) do
      if old.expires then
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
  if Toast.host then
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

-- a notice that came in while the window is open: sticky, in the bell's own row
function Toast.Notice(e)
  local Notify = ns.NotifyScreen
  if not (Notify and e and App.frame and App.frame:IsShown()) then
    return
  end
  local row = Notify.Row(e, e.at, false)
  local screen, params = Notify.Target(e)
  return Toast.Show({
    key = "notice:" .. Notify.Key(e),
    pill = row.pill,
    tone = row.tone,
    title = row.title,
    sub = e.kind == "alert" and L["Your alert fired"] or nil,
    link = screen and L["Open"] or nil,
    screen = screen,
    params = params,
    sticky = true,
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

-- the window's notices are followed from the moment it exists
local create = App.Create
function App:Create()
  local f = create(self)
  if ns.AME and ns.AME.notices then
    Toast.Follow(ns.AME.notices)
  end
  return f
end
