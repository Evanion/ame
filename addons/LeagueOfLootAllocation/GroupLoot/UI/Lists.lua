-- Two small windows for the disenchanter feature, drawn like a roll card: the leader's list of the group's
-- enchanters (click one to name them), and the disenchanter's list of materials owed. docs/group-loot.md D9, D12; the
-- "A disenchanter is named" board.
local _, addon = ...
local ns = addon.GroupLoot
local T = ns.Tokens
local C = T.color
local RGB = ns.RGB
local Draw = ns.Draw

local Lists = { windows = {} }
ns.Lists = Lists

local WIDTH, HEAD, ROW, PAD = 320, 26, 24, 8
local L = {
  PICKER = "Disenchanter",
  OWED = "Materials owed",
  ENCHANTING = "Enchanting %d",
  PICKED = "Enchanting %d · disenchants for the group",
  NOBODY = "Nobody in the group has told LOLA they have Enchanting.",
  LEADER = "Only the group leader can pick. Click the picked one to end it.",
  NOTHING = "Nothing is owed.",
  FROM = "materials of %s",
  GIVEN = "Click when handed over",
  CLEAR = "Clear",
}

local function class(name)
  local color = RAID_CLASS_COLORS and ns.ClassOf and RAID_CLASS_COLORS[ns.ClassOf(name) or ""]
  return color and ("|c%s%s|r"):format(color.colorStr, name) or name
end

local function window(key, title)
  local w = Lists.windows[key]
  if w then
    return w
  end
  local f = CreateFrame("Frame", "LOLA" .. key, UIParent)
  w = { frame = f, rows = {} }
  Lists.windows[key] = w
  f:SetSize(WIDTH, HEAD)
  f:SetPoint("CENTER", 0, key == "owed" and -60 or 120)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  w.box = Draw.box(f, C.panel, C.frame)
  w.title = Draw.text(f, 12, true, C.heading)
  w.title:SetPoint("TOPLEFT", PAD, -6)
  w.title:SetText(title)
  w.note = Draw.text(f, 11, false, C.dim)
  w.note:SetWordWrap(true)
  w.note:SetWidth(WIDTH - 2 * PAD)
  local close = CreateFrame("Button", nil, f)
  close:SetSize(18, 18)
  close:SetPoint("TOPRIGHT", -4, -4)
  close.label = Draw.text(close, 12, true, C.dim)
  close.label:SetPoint("CENTER")
  close.label:SetText("x")
  close:SetScript("OnClick", function()
    f:Hide()
  end)
  f:Hide()
  if UISpecialFrames then
    table.insert(UISpecialFrames, "LOLA" .. key) -- Escape closes it
  end
  return w
end

local function row(w, i)
  local r = w.rows[i]
  if r then
    return r
  end
  r = CreateFrame("Button", nil, w.frame)
  w.rows[i] = r
  r:SetSize(WIDTH - 2, ROW)
  r.bg = Draw.fill(r, "BACKGROUND", C.panel)
  r.bg:SetAllPoints()
  r.line = Draw.fill(r, "BORDER", C.line)
  r.line:SetPoint("TOPLEFT")
  r.line:SetPoint("TOPRIGHT")
  r.line:SetHeight(1)
  r.left = Draw.text(r, 12, false, C.text)
  r.left:SetPoint("LEFT", PAD, 0)
  r.right = Draw.text(r, 11, false, C.dim)
  r.right:SetPoint("RIGHT", -PAD, 0)
  r.right:SetJustifyH("RIGHT")
  r.left:SetPoint("RIGHT", r.right, "LEFT", -PAD, 0)
  r:SetScript("OnEnter", function(self)
    if self.link then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(self.link)
      if self.tip then
        GameTooltip:AddLine(self.tip, RGB(C.dim))
      end
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  r:SetScript("OnClick", function(self)
    if self.link and IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then
      HandleModifiedItemClick(self.link) -- Shift-click links the item
    elseif self.onClick then
      self.onClick()
    end
  end)
  return r
end

-- rows: { { left, right, picked, link, tip, onClick }, ... }; note: a line under them
local function fill(w, rows, note)
  local y = -HEAD
  for i, spec in ipairs(rows) do
    local r = row(w, i)
    r.link, r.tip, r.onClick = spec.link, spec.tip, spec.onClick
    r.left:SetText(spec.left)
    r.right:SetText(spec.right or "")
    r.bg:SetColorTexture(RGB(spec.picked and C.picked or C.panel))
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", w.frame, "TOPLEFT", 1, y)
    r:Show()
    y = y - ROW
  end
  for i = #rows + 1, #w.rows do
    w.rows[i]:Hide()
  end
  w.note:SetShown(note ~= nil)
  if note then
    w.note:SetText(note)
    w.note:ClearAllPoints()
    w.note:SetPoint("TOPLEFT", w.frame, "TOPLEFT", PAD, y - 4)
    y = y - 4 - math.max(14, w.note.GetStringHeight and w.note:GetStringHeight() or 14) - 6
  end
  w.frame:SetHeight(-y)
end

local function picker()
  local w = window("picker", L.PICKER)
  local rows = {}
  for i, e in ipairs(ns.Comm:Enchanters()) do
    local picked = ns.Comm.de == e.name
    rows[i] = {
      left = class(e.name),
      right = (picked and L.PICKED or L.ENCHANTING):format(e.skill),
      picked = picked,
      onClick = function()
        ns.Comm:Name(not picked and e.name or nil)
      end,
    }
  end
  fill(w, rows, #rows == 0 and L.NOBODY or L.LEADER)
end

local function owed()
  local w = window("owed", L.OWED)
  if not w.clear then
    local b = CreateFrame("Button", nil, w.frame)
    w.clear = b
    b:SetSize(52, 18)
    b:SetPoint("TOPRIGHT", -26, -4)
    b.box = Draw.box(b, C.control, C.controlLine)
    b.label = Draw.text(b, 11, false, C.soft)
    b.label:SetPoint("CENTER")
    b.label:SetText(L.CLEAR)
    b:SetScript("OnClick", ns.Materials.Clear)
  end
  local rows = {}
  for _, group in ipairs(ns.Materials.Owed()) do
    rows[#rows + 1] = { left = class(group.to) }
    for _, entry in ipairs(group.items) do
      rows[#rows + 1] = {
        left = "  " .. L.FROM:format(entry.link or entry.name or "?"),
        right = entry.roll and tostring(entry.roll) or "",
        link = entry.link,
        tip = L.GIVEN,
        onClick = function()
          ns.Materials.Given(entry)
        end,
      }
    end
  end
  fill(w, rows, #rows == 0 and L.NOTHING or nil)
end

local DRAW = { picker = picker, owed = owed }

function Lists:Update()
  for key, w in pairs(self.windows) do
    if w.frame:IsShown() then
      DRAW[key]()
    end
  end
end

function Lists:Toggle(key)
  local w = self.windows[key]
  if w and w.frame:IsShown() then
    w.frame:Hide()
    return
  end
  DRAW[key]()
  self.windows[key].frame:Show()
end
