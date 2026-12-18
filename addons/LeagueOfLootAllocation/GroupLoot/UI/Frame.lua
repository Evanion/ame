-- The stack of roll cards, and its place on screen. The game's Edit Mode moves it (through LibEditMode, which draws
-- the game's own selection box and settings); the position is kept per Edit Mode layout in LOLA_DB.groupLoot.layouts.
local _, addon = ...
local ns = addon.GroupLoot

local Frame = { cards = {}, views = {} }
ns.Frame = Frame

local GAP, SLOTS = 4, 3
local DEFAULT = { point = "BOTTOM", x = 0, y = 260, up = true }

local function layout(name)
  local db = ns.DB()
  db.layouts = db.layouts or {}
  name = name or Frame.layout or "default"
  local l = db.layouts[name]
  if not l then
    l = { point = DEFAULT.point, x = DEFAULT.x, y = DEFAULT.y, up = DEFAULT.up }
    db.layouts[name] = l
  end
  return l
end

-- three cards for Edit Mode, so there is something to move
local function samples()
  local players = { "A", "B", "C", "D", "E" }
  local function sample(quality, over)
    local roll = {
      name = "Sample item",
      quality = quality,
      texture = 134400,
      players = players,
      game = {},
      offered = true,
      duration = 60,
    }
    for k, v in pairs(over) do
      roll[k] = v
    end
    return ns.View.Build(roll)
  end
  return {
    sample(4, {
      price = 124000,
      timeLeft = 45,
      game = { A = "need", B = "greed" },
      source = { kind = "boss", name = "Sample boss" },
    }),
    sample(3, { bop = true, timeLeft = 38, game = { A = "greed", B = "greed", C = "pass" } }),
    sample(2, { price = 8500, timeLeft = 30 }),
  }
end

function Frame:Create()
  if self.frame then
    return self.frame
  end
  local f = CreateFrame("Frame", "LOLAFrame", UIParent)
  self.frame = f
  f:SetSize(ns.Card.WIDTH, SLOTS * ns.Card.FULL + (SLOTS - 1) * GAP)
  f:SetFrameStrata("HIGH")
  f:SetClampedToScreen(true)
  f.editModeName = "LOLA roll cards"
  self:Place()

  local lem = LibStub and LibStub("LibEditMode", true)
  if not lem then
    return f -- run from the repository without scripts/fetch-libs.sh: it works, at its default place
  end
  self.lem = lem
  lem:AddFrame(f, function(_, layoutName, point, x, y)
    local l = layout(layoutName)
    l.point, l.x, l.y = point, x, y
  end, { point = DEFAULT.point, x = DEFAULT.x, y = DEFAULT.y }, "LOLA roll cards")
  lem:AddFrameSettings(f, {
    {
      name = "Stack upwards",
      desc = "New rolls are added above the first one. Untick to add them below.",
      kind = lem.SettingType.Checkbox,
      default = DEFAULT.up,
      get = function(layoutName)
        return layout(layoutName).up
      end,
      set = function(layoutName, value)
        layout(layoutName).up = value and true or false
        Frame:Render()
      end,
    },
  })
  lem:RegisterCallback("layout", function(layoutName)
    Frame.layout = layoutName
    Frame:Place()
    Frame:Render()
  end)
  lem:RegisterCallback("enter", function()
    Frame.editing = true
    Frame:Render()
  end)
  lem:RegisterCallback("exit", function()
    Frame.editing = false
    Frame:Render()
  end)
  return f
end

function Frame:Place()
  local l = layout()
  self.frame:ClearAllPoints()
  self.frame:SetPoint(l.point, UIParent, l.point, l.x, l.y)
end

-- views: the running rolls' views, oldest first (kept until the next call). onChoice(index, key): a button's click.
function Frame:Show(views, onChoice)
  self.views, self.onChoice = views, onChoice
  self:Render()
end

-- the time on one card, between renders
function Frame:SetTime(index, label, fraction)
  local card = self.cards[index]
  if card and not self.editing then
    card:SetTime(label, fraction)
  end
end

function Frame:Render()
  local f = self:Create()
  local views = self.editing and samples() or self.views
  local up = layout().up
  local offset = 0
  for i, view in ipairs(views) do
    local card = self.cards[i]
    if not card then
      card = ns.Card.New(f)
      self.cards[i] = card
    end
    card.index = i
    card.onChoice = not self.editing
        and function(c, key)
          if Frame.onChoice then
            Frame.onChoice(c.index, key)
          end
        end
      or nil
    card:Render(view)
    card.frame:ClearAllPoints()
    if up then
      card.frame:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, offset)
    else
      card.frame:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -offset)
    end
    offset = offset + card.frame:GetHeight() + GAP
  end
  for i = #views + 1, #self.cards do
    self.cards[i].frame:Hide()
  end
  f:SetShown(#views > 0)
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
  Frame:Create()
  Frame:Render()
end)
