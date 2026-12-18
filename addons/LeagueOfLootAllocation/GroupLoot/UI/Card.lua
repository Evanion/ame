-- One roll card, drawn from a view (GroupLoot/View.lua). Two shapes, as on the boards: the full card with the roll
-- buttons, and the one-line card once you have chosen. Flat fills, 1 px lines, square corners.
local _, addon = ...
local ns = addon.GroupLoot
local T = ns.Tokens
local C = T.color
local RGB, Paint = ns.RGB, ns.Paint

local Card = {}
Card.__index = Card
ns.Card = Card

Card.WIDTH = 320
Card.FULL, Card.FULL_STATUS, Card.COMPACT = 105, 127, 57
Card.STRIP = 18 -- added to a full card whose drop has a source (a boss, a rare)
local EDGE, PAD, GAP = 1, 8, 6
local COUNT_LABEL = { need = "NEED", held = "OS", de = "DE", greed = "GREED", pass = "PASS", none = "WAITING" }

-- the flat pieces, for the other windows (GroupLoot/UI/Lists.lua)
ns.Draw = {}

local function fill(parent, layer, hex)
  local tex = parent:CreateTexture(nil, layer)
  tex:SetColorTexture(RGB(hex))
  return tex
end

-- a flat box: a fill and four 1 px edges, recoloured with :Paint(fill, line)
local function box(frame, fillHex, lineHex)
  local b = { bg = fill(frame, "BACKGROUND", fillHex), edges = {} }
  b.bg:SetAllPoints()
  for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
    local e = fill(frame, "BORDER", lineHex)
    if i <= 2 then
      e:SetPoint(side .. "LEFT")
      e:SetPoint(side .. "RIGHT")
      e:SetHeight(EDGE)
    else
      e:SetPoint("TOP" .. side)
      e:SetPoint("BOTTOM" .. side)
      e:SetWidth(EDGE)
    end
    b.edges[i] = e
  end
  function b:Paint(f, l)
    self.bg:SetColorTexture(RGB(f))
    for _, e in ipairs(self.edges) do
      e:SetColorTexture(RGB(l))
    end
  end
  return b
end

local function text(parent, size, bold, hex)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(bold and T.font.bold or T.font.regular, size, "")
  fs:SetTextColor(RGB(hex))
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

ns.Draw.fill, ns.Draw.box, ns.Draw.text = fill, box, text

local function className(name)
  local class = ns.ClassOf and ns.ClassOf(name)
  local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  return color and color:WrapTextInColorCode(name) or name
end

local function classNames(names)
  local out = {}
  for i, name in ipairs(names) do
    out[i] = className(name)
  end
  return table.concat(out, ", ")
end

local BUTTON_LOOK = {
  plain = { C.control, C.controlLine, C.soft },
  picked = { C.picked, C.pickedLine, C.white },
  off = { C.panel, C.line, C.off },
}

local function rollButton(card)
  local b = CreateFrame("Button", nil, card.frame)
  b:SetHeight(24)
  b.box = box(b, C.control, C.controlLine)
  b.label = text(b, 11, false, C.soft)
  b.label:SetPoint("CENTER")
  function b:Look(state)
    self.state = state
    local look = BUTTON_LOOK[state]
    self.box:Paint(look[1], look[2])
    self.label:SetTextColor(RGB(look[3]))
  end
  b:SetScript("OnEnter", function(self)
    if self.state == "plain" then
      self.box:Paint(C.control, C.dim)
    end
    if self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -4)
      GameTooltip:SetText(self.label:GetText(), RGB(C.heading))
      for _, line in ipairs(self.tip) do
        if type(line) == "table" then
          GameTooltip:AddLine(line[1]:format(classNames(line[2])), RGB(C.dim))
        else
          GameTooltip:AddLine(line, 1, 1, 1, true)
        end
      end
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    self:Look(self.state)
    GameTooltip:Hide()
  end)
  b:SetScript("OnClick", function(self)
    if self.state ~= "off" and card.onChoice then
      card.onChoice(card, self.key)
    end
  end)
  return b
end

function Card.New(parent)
  local self = setmetatable({}, Card)
  local f = CreateFrame("Frame", nil, parent)
  self.frame = f
  f:SetSize(Card.WIDTH, Card.FULL)
  self.box = box(f, C.panel, C.frame)

  -- where it dropped: a strip above the item, on full cards only
  local strip = CreateFrame("Frame", nil, f)
  self.strip = strip
  strip:SetPoint("TOPLEFT", EDGE, -EDGE)
  strip:SetPoint("TOPRIGHT", -EDGE, -EDGE)
  strip:SetHeight(Card.STRIP)
  strip.bg = fill(strip, "BACKGROUND", C.panel)
  strip.bg:SetAllPoints()
  strip.line = fill(strip, "BORDER", C.frame)
  strip.line:SetPoint("BOTTOMLEFT")
  strip.line:SetPoint("BOTTOMRIGHT")
  strip.line:SetHeight(EDGE)
  strip.label = text(strip, 11, true, C.heading)
  strip.label:SetPoint("LEFT", PAD, 0)
  strip.name = text(strip, 11, false, C.text)
  strip.name:SetPoint("LEFT", strip.label, "RIGHT", GAP, 0)
  strip.name:SetPoint("RIGHT", -PAD, 0)

  -- the item: icon and name are one hover and click region (tooltip; Shift-click links it)
  local icon = CreateFrame("Frame", nil, f)
  self.icon = icon
  icon.box = box(icon, C.icon, C.white)
  icon.tex = icon:CreateTexture(nil, "ARTWORK")
  icon.tex:SetPoint("TOPLEFT", EDGE, -EDGE)
  icon.tex:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
  icon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  self.name = text(f, 13, true, C.white)
  self.sub = text(f, 11, false, C.dim)
  self.time = text(f, 13, false, C.text)
  self.time:SetJustifyH("RIGHT")
  self.mine = text(f, 11, false, C.dim)
  self.mine:SetJustifyH("RIGHT")

  local hover = CreateFrame("Button", nil, f)
  self.hover = hover
  hover:SetPoint("TOPLEFT", icon, "TOPLEFT")
  hover:SetPoint("BOTTOM", icon, "BOTTOM")
  hover:SetPoint("RIGHT", self.name, "RIGHT")
  hover:SetScript("OnEnter", function(h)
    if self.link then
      GameTooltip:SetOwner(h, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(self.link)
      GameTooltip:Show()
    end
  end)
  hover:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  hover:SetScript("OnClick", function()
    if self.link and HandleModifiedItemClick then
      HandleModifiedItemClick(self.link)
    end
  end)

  -- the counts, and the names behind them on hover
  self.counts = {}
  for _, key in ipairs(ns.Tally.ORDER) do
    self.counts[key] = text(f, 11, false, C.text)
  end
  self.result = text(f, 11, false, C.text)
  local tally = CreateFrame("Frame", nil, f)
  self.tally = tally
  tally:SetHeight(16)
  tally:EnableMouse(true)
  tally:SetScript("OnEnter", function(t)
    local view = self.view
    if not (view and view.names) or view.result then
      return
    end
    GameTooltip:SetOwner(t, "ANCHOR_BOTTOMLEFT", 0, -4)
    GameTooltip:SetText(view.name or "", RGB(T.quality[view.quality] or C.white))
    for _, key in ipairs(ns.Tally.ORDER) do
      if view.shown[key] then
        local names = view.names[key]
        local who = #names > 0 and classNames(names) or Paint(C.dim, ns.L.NOBODY)
        GameTooltip:AddLine(Paint(C[key], ns.L[COUNT_LABEL[key]]) .. " " .. who, 1, 1, 1, true)
      end
    end
    GameTooltip:Show()
  end)
  tally:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  self.status = text(f, 11, false, C.held)
  self.buttons = {}
  for i = 1, 4 do
    self.buttons[i] = rollButton(self)
  end

  self.track = fill(f, "ARTWORK", C.control)
  self.track:SetPoint("BOTTOMLEFT", EDGE, EDGE)
  self.track:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
  self.track:SetHeight(3)
  self.bar = fill(f, "OVERLAY", C.white)
  self.bar:SetPoint("BOTTOMLEFT", EDGE, EDGE)
  self.bar:SetHeight(3)
  return self
end

-- the time left and the bar alone: called every frame while a roll runs
function Card:SetTime(label, fraction)
  self.time:SetText(label)
  local width = (Card.WIDTH - 2 * EDGE) * fraction
  self.bar:SetShown(width >= 1)
  self.bar:SetWidth(math.max(1, width))
end

function Card:LayoutCounts(view, y)
  local x = EDGE + PAD
  for _, key in ipairs(ns.Tally.ORDER) do
    local fs = self.counts[key]
    local shown = not view.result and view.shown[key]
    fs:SetShown(shown)
    if shown then
      fs:SetText(Paint(C[key], ns.L[COUNT_LABEL[key]]) .. " " .. view.counts[key])
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, y)
      fs:SetHeight(16)
      x = x + fs:GetStringWidth() + 12
    end
  end
  self.tally:ClearAllPoints()
  self.tally:SetPoint("TOPLEFT", self.frame, "TOPLEFT", EDGE + PAD, y)
  self.tally:SetPoint("RIGHT", self.frame, "RIGHT", -(EDGE + PAD), 0)
end

function Card:Render(view)
  self.view = view
  self.link = view.link
  local f = self.frame
  local quality = T.quality[view.quality] or C.white
  local size = view.compact and 20 or 32
  local source = view.source and T.source[view.source.kind]
  local strip = (source and not view.compact) and Card.STRIP or 0
  local top = EDGE + strip + (view.compact and 6 or PAD)
  self.box:Paint(C.panel, source and source.line or C.frame)
  self.strip:SetShown(strip > 0)
  if strip > 0 then
    self.strip.bg:SetColorTexture(RGB(source.fill))
    self.strip.line:SetColorTexture(RGB(source.line))
    self.strip.label:SetTextColor(RGB(source.text))
    self.strip.label:SetText(view.source.kind == "rare" and ns.L.RARE or ns.L.BOSS)
    self.strip.name:SetText(view.source.name or "")
  end

  self.icon:ClearAllPoints()
  self.icon:SetPoint("TOPLEFT", EDGE + PAD, -top)
  self.icon:SetSize(size, size)
  self.icon.box:Paint(C.icon, quality)
  self.icon.tex:SetTexture(view.texture)

  self.time:ClearAllPoints()
  self.time:SetPoint("TOPRIGHT", -(EDGE + PAD), -top - (view.compact and 2 or 0))
  self.time:SetHeight(16)
  self:SetTime(view.time, view.fraction)
  self.bar:SetColorTexture(RGB(quality))

  self.mine:SetShown(view.compact and view.mine ~= nil)
  self.mine:SetText(view.mine or "")
  self.mine:ClearAllPoints()
  self.mine:SetPoint("TOPRIGHT", -(EDGE + PAD) - 30 - GAP, -top - 2)
  self.mine:SetHeight(16)

  self.name:SetTextColor(RGB(quality))
  self.name:SetText((view.name or "") .. (view.count and Paint(C.text, " ×" .. view.count) or ""))
  self.name:ClearAllPoints()
  self.name:SetHeight(16)
  if view.compact then
    self.name:SetPoint("LEFT", self.icon, "RIGHT", GAP, 0)
    self.name:SetPoint("RIGHT", view.mine and self.mine or self.time, "LEFT", -GAP, 0)
  else
    self.name:SetPoint("TOPLEFT", self.icon, "TOPRIGHT", PAD, 0)
    self.name:SetPoint("RIGHT", self.time, "LEFT", -PAD, 0)
  end

  local sub = view.sub
  if view.signal then
    local word = Paint(T.signal[view.signal.key], view.signal.label)
    sub = sub and (sub .. "  " .. word) or word
  end
  self.sub:SetShown(not view.compact and sub ~= nil)
  self.sub:SetText(sub or "")
  self.sub:ClearAllPoints()
  self.sub:SetPoint("BOTTOMLEFT", self.icon, "BOTTOMRIGHT", PAD, 0)

  local y = -(top + size + (view.compact and 4 or GAP))
  self:LayoutCounts(view, y)

  local r = view.result
  self.result:SetShown(r ~= nil)
  if r then
    local label = r.kind and Paint(C[r.kind], r.label) or nil
    if r.to then
      self.result:SetText(r.text:format(className(r.winner), className(r.to), r.roll))
    elseif r.plain then
      self.result:SetText(r.text:format(className(r.winner)))
    else
      self.result:SetText(r.winner and r.text:format(className(r.winner), label, r.roll) or r.text)
    end
    self.result:ClearAllPoints()
    self.result:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE + PAD, y)
    self.result:SetHeight(16)
  end

  local height = Card.COMPACT
  if not view.compact then
    y = y - 16 - GAP
    self.status:SetShown(view.status ~= nil)
    if view.status then
      self.status:SetText(view.status)
      self.status:ClearAllPoints()
      self.status:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE + PAD, y)
      self.status:SetHeight(16)
      y = y - 16 - GAP
    end
    local width = (Card.WIDTH - 2 * (EDGE + PAD) - 3 * GAP) / 4
    for i, b in ipairs(self.buttons) do
      local spec = view.buttons[i]
      b.key, b.tip = spec.key, spec.tip
      b.label:SetText(spec.label)
      b:Look(spec.state)
      b:SetWidth(width)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE + PAD + (i - 1) * (width + GAP), y)
      b:Show()
    end
    height = (view.status and Card.FULL_STATUS or Card.FULL) + strip
  else
    self.status:Hide()
    for _, b in ipairs(self.buttons) do
      b:Hide()
    end
  end
  f:SetHeight(height)
  f:Show()
end
