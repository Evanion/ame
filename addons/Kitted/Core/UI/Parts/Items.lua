-- Kitted's own widgets, on top of Core/UI/Widgets.lua: the pieces of the boards "Best in slot", "A slot opened" and
-- "Loadouts". Every item name is a link: its quality colour and icon, the game's tooltip on hover, and a modified
-- click (Shift: link it in chat, Ctrl: try it on) does what it does on a link in your bags.
--
--   itemlink  { id, size? }                                  one item, icon and name
--   dropdown  { label, options, selected?, action, w? }      a menu button, the game's own menu; options =
--             { { key, label, note?, head?, divider?, button? } }: head rows are titles, button rows plain (an
--             action, not a choice). action gets { key }
--   segmented { options = { { key, label } }, selected, action }   action gets { key }
--   dollslot  { slot, id?, enchant?, enchantable?, source?, owned?, right?, picked?, action?, payload? }
--             a slot of the character screen: the item's icon, the enchant's small slot, the name, source and
--             enchant. id nil: an empty slot. enchant: a spell id; enchantable and no enchant: an empty small slot
--   model     { slots = { [slot] = id } }                    the player's model wearing these items; drag turns it
--   choice    { rank, ids, note, learn?, score, picked?, action?, payload? }   a ranked row of a slot's list
local _, ns = ...

local Layout, Kit = ns.Layout, ns.Kit

local function dispatch(ctx, action, payload)
  if action and ctx then
    ctx:Dispatch(action, payload)
  end
end

local function textWidth(fs)
  return math.ceil(fs:GetStringWidth() or 0)
end

-- ---------------------------------------------------------------------------------------------------- items

local Item = { missing = {}, asked = {}, binding = {} }
ns.ItemInfo = Item

-- Bind(id) -> the game's bind type (1 on pickup, 2 on equip ...), or nil until the client has the item: it asks,
-- and the loadouts are built again when it comes (Game/Events.lua, Item.binding)
function Item.Bind(id)
  local bind = select(14, C_Item.GetItemInfo(id))
  if bind == nil and C_Item.RequestLoadItemDataByID and not Item.missing[id] then
    Item.binding[id] = true
    C_Item.RequestLoadItemDataByID(id)
  end
  return bind
end

-- Exists(id) -> false for an item the game client does not have, or whose info the server refused
function Item.Exists(id)
  if Item.missing[id] then
    return false
  end
  return not C_Item.DoesItemExistByID or C_Item.DoesItemExistByID(id)
end

-- Info(id) -> name, link, quality, icon; name is nil until the client has the item (it asks for it: the window
-- draws again on GET_ITEM_INFO_RECEIVED)
function Item.Info(id)
  local name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
  if not name and C_Item.RequestLoadItemDataByID and not Item.missing[id] then
    C_Item.RequestLoadItemDataByID(id)
    -- an item the client knows but the server never sends (not in the game yet) shows as "item:<id>": after a
    -- while it counts as missing, and the loadouts are built again without it
    if not Item.asked[id] and C_Timer then
      Item.asked[id] = true
      C_Timer.After(5, function()
        if not C_Item.GetItemInfo(id) then
          Item.missing[id] = true
          if ns.Rebuild then
            ns.Rebuild()
          end
        end
      end)
    end
  end
  return name, link, quality, icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or 134400
end

function Item.Quality(quality)
  return "q" .. (quality and math.min(math.max(quality, 0), 5) or 1)
end

-- the text of a link: [Name] in its quality colour
function Item.Text(id)
  local name, _, quality = Item.Info(id)
  return Kit.Color(Item.Quality(quality), "[" .. (name or ("item:" .. id)) .. "]")
end

-- a modified click does what it does on a link: chat, try on. Answers whether it did.
function Item.Click(id)
  if not id then
    return false
  end
  local _, link = Item.Info(id)
  link = link or ("item:" .. id)
  if IsModifiedClick and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) and HandleModifiedItemClick then
    HandleModifiedItemClick(link)
    return true
  end
  return false
end

function Item.Tip(owner, id, anchor)
  if not id or not GameTooltip then
    return
  end
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(id)
  GameTooltip:Show()
end

local function hideTip()
  if GameTooltip then
    GameTooltip:Hide()
  end
end

-- A name that is a link: a button around a font string. b:SetItem(id); b.onClick(id) for a plain click.
local function nameButton(parent, size)
  local b = CreateFrame("Button", nil, parent)
  b.fs = Kit.Text(b, { size = size or 12 })
  b.fs:SetPoint("LEFT")
  b.fs:SetPoint("RIGHT")
  b.fs:SetWordWrap(false) -- too long: cut with "..."
  b:SetHeight((size or 12) + 4)
  b:SetScript("OnEnter", function(self)
    Item.Tip(self, self.id)
  end)
  b:SetScript("OnLeave", hideTip)
  b:SetScript("OnClick", function(self)
    if not Item.Click(self.id) and self.onClick then
      self.onClick(self.id)
    end
  end)
  function b:SetItem(id)
    self.id = id
    self.fs:SetText(id and Item.Text(id) or "")
    self:SetShown(id ~= nil)
  end
  function b:Natural()
    return textWidth(self.fs)
  end
  return b
end

-- an item's icon with a border in its quality colour
local function iconBox(parent, size)
  local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
  f:SetSize(size, size)
  f.tex = f:CreateTexture(nil, "ARTWORK")
  f.tex:SetPoint("TOPLEFT", 1, -1)
  f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
  f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  f:SetScript("OnEnter", function(self)
    Item.Tip(self, self.id)
  end)
  f:SetScript("OnLeave", hideTip)
  function f:SetItem(id)
    self.id = id
    if id then
      local _, _, quality, icon = Item.Info(id)
      self.tex:SetTexture(icon)
      self.tex:Show()
      Kit.Box(self, "slotEmpty", Item.Quality(quality))
    else
      self.tex:Hide()
      Kit.Box(self, "slotEmpty", "slotLine")
    end
  end
  return f
end

Layout.Register("itemlink", {
  props = { id = "number", size = "number?" },
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.icon = iconBox(f, 16)
    f.icon:SetPoint("LEFT")
    f.name = nameButton(f)
    f.name:SetPoint("LEFT", f.icon, "RIGHT", 6, 0)
    f.name:SetPoint("RIGHT")
    return f
  end,
  update = function(f, p)
    f.icon:SetItem(p.id)
    Kit.SetFont(f.name.fs, "ui", p.size or 12)
    f.name:SetItem(p.id)
  end,
  size = function(f, p)
    return 22 + f.name:Natural(), math.max(16, (p.size or 12) + 4)
  end,
})

-- --------------------------------------------------------------------------------------------------- dropdown

local function controlLook(b)
  Kit.Box(b, "control", b.over and "dim" or "controlLine")
end

Layout.Register("dropdown", {
  props = { label = "string", options = "table", selected = "string?", action = "string", w = "number?" },
  create = function(parent, ctx)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b.label = Kit.Text(b, { size = 12 })
    b.label:SetPoint("LEFT", 8, 0)
    b.label:SetPoint("RIGHT", -18, 0)
    b.arrow = b:CreateTexture(nil, "ARTWORK") -- the fonts have no ▾: the game's own down arrow
    b.arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    b.arrow:SetTexCoord(0.25, 0.75, 0.25, 0.75)
    b.arrow:SetSize(12, 12)
    b.arrow:SetPoint("RIGHT", -6, 0)
    b.arrow:SetVertexColor(unpack(Kit.C("dim")))
    b:SetScript("OnEnter", function(self)
      self.over = true
      controlLook(self)
    end)
    b:SetScript("OnLeave", function(self)
      self.over = false
      controlLook(self)
    end)
    b:SetScript("OnClick", function(self)
      local p = self.props
      if not (MenuUtil and MenuUtil.CreateContextMenu) then
        return
      end
      MenuUtil.CreateContextMenu(self, function(_, root)
        for _, o in ipairs(p.options) do
          if o.head then
            root:CreateTitle(o.label)
          elseif o.divider then
            root:CreateDivider()
          elseif o.button then
            root:CreateButton(o.label, function()
              dispatch(ctx, p.action, { key = o.key })
            end)
          else
            local text = o.note and (o.label .. "  " .. Kit.Color("dim", o.note)) or o.label
            root:CreateRadio(text, function()
              return o.key == p.selected
            end, function()
              dispatch(ctx, p.action, { key = o.key })
            end)
          end
        end
      end)
    end)
    return b
  end,
  update = function(b, p)
    b.props = p
    b.label:SetText(p.label)
    controlLook(b)
  end,
  size = function(b, p)
    return p.w or (textWidth(b.label) + 32), 24
  end,
})

-- --------------------------------------------------------------------------------------------------- segmented

Layout.Register("segmented", {
  props = { options = "table", selected = "string?", action = "string" },
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.buttons = {}
    return f
  end,
  update = function(f, p, ctx)
    local x = 0
    for i, opt in ipairs(p.options) do
      local b = f.buttons[i]
      if not b then
        b = CreateFrame("Button", nil, f, "BackdropTemplate")
        b.label = Kit.Text(b, { size = 12, justify = "CENTER" })
        b.label:SetPoint("CENTER")
        b:SetScript("OnClick", function(self)
          dispatch(ctx, f.props.action, { key = self.key })
        end)
        f.buttons[i] = b
      end
      local on = opt[1] == p.selected
      b.key = opt[1]
      b.label:SetText(opt[2])
      Kit.Box(b, on and Kit.Primary() or "control", on and Kit.Accent() or "controlLine")
      Kit.SetColor(b.label, on and "white" or "soft")
      local w = textWidth(b.label) + 20
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", x, 0)
      b:SetSize(w, 24)
      b:Show()
      x = x + w
    end
    for i = #p.options + 1, #f.buttons do
      f.buttons[i]:Hide()
    end
    f.props, f.natural = p, x
  end,
  size = function(f)
    return f.natural or 0, 24
  end,
})

-- ---------------------------------------------------------------------------------------------------- dollslot

-- an enchant's tooltip: its item's (the formula, scroll or kit, which says what it does) when the data has one; else
-- its effect's spell, which the game shows only as "Passive"
local function enchantTip(item, spell)
  if item then
    GameTooltip:SetItemByID(item)
  elseif spell then
    GameTooltip:SetSpellByID(spell)
  end
end

-- the enchant's name: the game's, or the data's while the game has not loaded the spell
-- Some effects have only the game's internal name ("Item +INT/SPI Leg R3", the arcanums): their item's name then.
local function enchantName(spell, fallback, item)
  local name = spell and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell)
  if name and name:find("^Item %+") then
    local own = item and C_Item.GetItemInfo(item)
    if item and not own and C_Item.RequestLoadItemDataByID then
      C_Item.RequestLoadItemDataByID(item) -- the name next time the window draws
    end
    name = own or fallback
  end
  return (name and name ~= "") and name or fallback
end

-- inventory slot number -> the game's slot name, for its empty-slot picture
local EMPTY_ART = {
  "HeadSlot",
  "NeckSlot",
  "ShoulderSlot",
  "ShirtSlot",
  "ChestSlot",
  "WaistSlot",
  "LegsSlot",
  "FeetSlot",
  "WristSlot",
  "HandsSlot",
  "Finger0Slot",
  "Finger1Slot",
  "Trinket0Slot",
  "Trinket1Slot",
  "BackSlot",
  "MainHandSlot",
  "SecondaryHandSlot",
  "RangedSlot",
  "TabardSlot",
}

Layout.Register("dollslot", {
  props = {
    slot = "string",
    inv = "number?", -- the inventory slot: its empty-slot picture when nothing is in it
    id = "number?",
    enchant = "number?",
    enchantable = "boolean?",
    source = "string?",
    owned = "boolean?",
    right = "boolean?",
    picked = "boolean?",
    enchPicked = "boolean?", -- the enchant's list is open: the small slot has the accent's ring
    action = "string?",
    enchAction = "string?", -- the small slot's click, with the same payload
    payload = "any?",
  },
  create = function(parent, ctx)
    local f = CreateFrame("Frame", nil, parent)
    f.big = iconBox(f, 37)
    f.big:SetScript("OnClick", function(self)
      if not Item.Click(self.id) then
        dispatch(ctx, f.props.action, f.props.payload)
      end
    end)
    f.ring = CreateFrame("Frame", nil, f.big, "BackdropTemplate")
    f.ring:SetPoint("TOPLEFT", -2, 2)
    f.ring:SetPoint("BOTTOMRIGHT", 2, -2)
    f.ring:SetBackdrop({ edgeFile = Kit.WHITE, edgeSize = 2 })
    f.ring:SetBackdropBorderColor(unpack(Kit.Accent()))
    f.ench = CreateFrame("Button", nil, f, "BackdropTemplate")
    f.ench:SetSize(18, 18)
    f.ench.tex = f.ench:CreateTexture(nil, "ARTWORK")
    f.ench.tex:SetPoint("TOPLEFT", 1, -1)
    f.ench.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    f.ench:SetScript("OnEnter", function(self)
      if GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.spell then
          enchantTip(self.item, self.spell)
        else
          GameTooltip:SetText("No enchant in this list", 1, 1, 1, 1, true)
        end
        if f.props.enchAction then
          GameTooltip:AddLine("Click for every choice", 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
      end
    end)
    f.ench:SetScript("OnLeave", hideTip)
    f.ench:SetScript("OnClick", function()
      dispatch(ctx, f.props.enchAction, f.props.payload)
    end)
    f.enchRing = CreateFrame("Frame", nil, f.ench, "BackdropTemplate")
    f.enchRing:SetPoint("TOPLEFT", -2, 2)
    f.enchRing:SetPoint("BOTTOMRIGHT", 2, -2)
    f.enchRing:SetBackdrop({ edgeFile = Kit.WHITE, edgeSize = 2 })
    f.enchRing:SetBackdropBorderColor(unpack(Kit.Accent()))
    f.name = nameButton(f)
    f.name.onClick = function()
      dispatch(ctx, f.props.action, f.props.payload)
    end
    f.source = Kit.Text(f, { size = 11, color = "dim" })
    f.enchText = Kit.Text(f, { size = 11, color = "q2" })
    return f
  end,
  update = function(f, p)
    f.props = p
    local right = p.right
    local side, other = right and "RIGHT" or "LEFT", right and "LEFT" or "RIGHT"
    local dir = right and -1 or 1
    f.big:ClearAllPoints()
    f.big:SetPoint(side, 0, 0)
    f.big:SetItem(p.id)
    local art = not p.id and p.inv and EMPTY_ART[p.inv]
    if art then
      local _, texture = GetInventorySlotInfo(art) -- the game's own empty-slot picture
      f.big.tex:SetTexture(texture)
      f.big.tex:Show()
    end
    f.big:SetAlpha(p.id and 1 or 0.8)
    f.ring:SetShown(p.picked == true)
    f.ench:ClearAllPoints()
    f.ench:SetPoint(side, f.big, other, 6 * dir, 0)
    local row = p.enchant and KittedData and KittedData.enchants and KittedData.enchants[p.enchant]
    local spell = row and row.spell
    f.ench.spell, f.ench.item = spell, row and row.item
    if spell and C_Spell and C_Spell.GetSpellTexture then
      f.ench.tex:SetTexture(C_Spell.GetSpellTexture(spell))
      f.ench.tex:Show()
      Kit.Box(f.ench, "slotEmpty", "q2")
    else
      f.ench.tex:Hide()
      Kit.Box(f.ench, "bg", "controlLine")
    end
    f.ench:SetShown(p.id ~= nil and (spell ~= nil or p.enchantable == true))
    f.enchRing:SetShown(p.enchPicked == true)
    local x = 37 + 6 + 18 + 6
    for _, fs in ipairs({ f.name, f.source, f.enchText }) do
      fs:ClearAllPoints()
    end
    f.name:SetPoint("TOP" .. side, x * dir, -2)
    f.name:SetPoint("TOP" .. other, 0, -2)
    f.name.fs:SetJustifyH(side)
    f.name:SetItem(p.id)
    f.source:SetPoint("TOP" .. side, x * dir, -18)
    f.source:SetPoint("TOP" .. other, 0, -18)
    f.source:SetJustifyH(side)
    local owned = p.owned and Kit.Color("accent", "Owned") .. " \194\183 " or ""
    f.source:SetText(p.id and (owned .. (p.source or "")) or "")
    f.enchText:SetPoint("TOP" .. side, x * dir, -31)
    f.enchText:SetPoint("TOP" .. other, 0, -31)
    f.enchText:SetJustifyH(side)
    f.enchText:SetText(p.id and enchantName(spell, row and row.n, row and row.item) or "")
  end,
  size = function()
    return 250, 46
  end,
})

-- ------------------------------------------------------------------------------------------------------- model

local SLOT_NAMES = { [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT", [18] = "RANGEDSLOT" }

Layout.Register("model", {
  props = { slots = "table" },
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    Kit.Box(f, "panel", "line")
    local ok, m = pcall(CreateFrame, "DressUpModel", nil, f)
    if ok and m then
      m:SetPoint("TOPLEFT", 1, -1)
      m:SetPoint("BOTTOMRIGHT", -1, 1)
      m:EnableMouse(true)
      m:EnableMouseWheel(true)
      m.facing, m.zoom = 0, 0
      m:SetScript("OnMouseDown", function(self)
        self.turning = GetCursorPosition()
      end)
      m:SetScript("OnMouseUp", function(self)
        self.turning = nil
      end)
      m:SetScript("OnUpdate", function(self)
        if self.turning then
          local x = GetCursorPosition()
          self.facing = self.facing + (x - self.turning) / 80
          self.turning = x
          self:SetFacing(self.facing)
        end
      end)
      m:SetScript("OnMouseWheel", function(self, delta)
        self.zoom = math.min(0.9, math.max(0, self.zoom + delta * 0.1))
        if self.SetPortraitZoom then
          self:SetPortraitZoom(self.zoom)
        end
      end)
      f.model = m
      -- the game reloads the model now and then (shown again, the player's looks changed): dress it again
      f.dress = function()
        if f.dressing then
          return -- SetUnit fires OnModelLoaded at once: no dressing inside a dressing
        end
        f.dressing = true
        if not f.unitSet then
          f.unitSet = true
          m:SetUnit("player")
        end
        m:Undress()
        for _, slot in ipairs(f.order or {}) do
          m:TryOn("item:" .. f.slots[slot], SLOT_NAMES[slot])
        end
        m:SetFacing(m.facing)
        f.dressing = false
      end
      m:SetScript("OnModelLoaded", function()
        if f.order then
          f.dress()
        end
      end)
      m:HookScript("OnShow", function()
        if f.order then
          f.dress()
        end
      end)
    end
    return f
  end,
  update = function(f, p)
    local m = f.model
    if not m then
      return
    end
    -- dressed again only when the items change: every redraw would make the model flash
    local slots = {}
    for slot in pairs(p.slots) do
      slots[#slots + 1] = slot
    end
    table.sort(slots)
    local key = {}
    for i, slot in ipairs(slots) do
      key[i] = slot .. ":" .. p.slots[slot]
    end
    key = table.concat(key, ",")
    if key == f.dressed then
      return
    end
    f.dressed, f.slots, f.order = key, p.slots, slots
    f.dress()
  end,
})

-- ------------------------------------------------------------------------------------------------------ choice

Layout.Register("choice", {
  props = {
    rank = "number",
    ids = "table",
    note = "string",
    learn = "boolean?",
    score = "string",
    picked = "boolean?",
    action = "string?",
    payload = "any?",
  },
  create = function(parent, ctx)
    local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
    f.line = Kit.Line(f, "TOP", "lineSoft")
    f.rank = Kit.Text(f, { color = "dim", justify = "RIGHT" })
    f.rank:SetPoint("LEFT", 8, 0)
    f.rank:SetWidth(18)
    f.icons, f.names = {}, {}
    f.plus = Kit.Text(f, { color = "dim" })
    f.plus:SetText(" + ")
    f.note = Kit.Text(f, { size = 11, color = "dim" })
    f.score = Kit.Text(f, { justify = "RIGHT" })
    f.score:SetPoint("RIGHT", -8, 0)
    f:SetScript("OnClick", function(self)
      dispatch(ctx, self.props.action, self.props.payload)
    end)
    f.click = function()
      dispatch(ctx, f.props.action, f.props.payload)
    end
    -- the names in the room left of the score: the second gives way first, but each keeps half the room
    f.fit = function()
      if not f.props then
        return
      end
      local shown = {}
      for i, name in ipairs(f.names) do
        if f.props.ids[i] then
          shown[#shown + 1] = name
        end
      end
      local plus = #shown > 1 and textWidth(f.plus) or 0
      local room = math.max(40, f:GetWidth() - f.x - textWidth(f.score) - 16 - plus)
      local widths = {}
      for i, name in ipairs(shown) do
        widths[i] = name:Natural() + 2
      end
      if #shown > 1 and widths[1] + widths[2] > room then
        widths[1] = math.min(widths[1], math.max(room / 2, room - widths[2]))
        widths[2] = room - widths[1]
      elseif shown[1] then
        widths[1] = math.min(widths[1], room)
      end
      local nx = f.x
      f.plus:Hide()
      for i, name in ipairs(shown) do
        name:ClearAllPoints()
        name:SetPoint("TOPLEFT", nx, -6)
        name:SetWidth(widths[i])
        nx = nx + widths[i]
        if shown[i + 1] then
          f.plus:ClearAllPoints()
          f.plus:SetPoint("LEFT", name, "RIGHT", 0, 0)
          f.plus:Show()
          nx = nx + plus
        end
      end
    end
    f:SetScript("OnSizeChanged", f.fit)
    return f
  end,
  update = function(f, p)
    f.props = p
    Kit.Box(f, p.picked and "control" or "panel", false)
    f.rank:SetText(tostring(p.rank))
    local x = 34
    for i = 1, math.max(#p.ids, #f.icons) do
      local icon = f.icons[i]
      if not icon and p.ids[i] then
        local name
        icon, name = iconBox(f, 24), nameButton(f)
        icon:SetScript("OnClick", f.click)
        name.onClick = f.click
        f.icons[i], f.names[i] = icon, name
      end
      if icon then
        icon:SetShown(p.ids[i] ~= nil)
        icon:SetItem(p.ids[i])
        icon:ClearAllPoints()
        icon:SetPoint("LEFT", x, 0)
        x = x + (p.ids[i] and 32 or 0)
      end
    end
    f.x = x
    for i, name in ipairs(f.names) do
      name:SetItem(p.ids[i])
    end
    f.score:SetText(p.score)
    f.fit()
    f.note:ClearAllPoints()
    f.note:SetPoint("BOTTOMLEFT", x, 6)
    f.note:SetPoint("RIGHT", f.score, "LEFT", -8, 0)
    Kit.SetColor(f.note, p.learn and "heading" or "dim")
    f.note:SetText(p.note)
    f.score:SetText(p.score)
  end,
  size = function()
    return 400, 40
  end,
})

-- ----------------------------------------------------------------------------------------------- enchantchoice

-- an enchant in an enchant slot's list (board "An enchant slot opened"): rank, the enchant's icon and name (its
-- tooltip on hover), where it comes from, its score
Layout.Register("enchantchoice", {
  props = {
    rank = "number",
    spell = "number?",
    name = "string?", -- the data's name, while the game has not loaded the spell
    item = "number?", -- the enchant's item (formula, scroll or kit): its tooltip says what the enchant does
    note = "string",
    score = "string",
    picked = "boolean?",
    action = "string?",
    payload = "any?",
  },
  create = function(parent, ctx)
    local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
    f.line = Kit.Line(f, "TOP", "lineSoft")
    f.rank = Kit.Text(f, { color = "dim", justify = "RIGHT" })
    f.rank:SetPoint("LEFT", 8, 0)
    f.rank:SetWidth(18)
    f.icon = CreateFrame("Frame", nil, f, "BackdropTemplate")
    f.icon:SetSize(24, 24)
    f.icon:SetPoint("LEFT", 34, 0)
    f.icon.tex = f.icon:CreateTexture(nil, "ARTWORK")
    f.icon.tex:SetPoint("TOPLEFT", 1, -1)
    f.icon.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    f.icon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.score = Kit.Text(f, { justify = "RIGHT" })
    f.score:SetPoint("RIGHT", -8, 0)
    f.name = Kit.Text(f, { color = "q2" })
    f.name:SetPoint("TOPLEFT", 66, -6)
    f.name:SetPoint("RIGHT", f.score, "LEFT", -8, 0)
    f.name:SetWordWrap(false)
    f.note = Kit.Text(f, { size = 11, color = "dim" })
    f.note:SetPoint("BOTTOMLEFT", 66, 6)
    f.note:SetPoint("RIGHT", f.score, "LEFT", -8, 0)
    f.note:SetWordWrap(false)
    f:SetScript("OnClick", function(self)
      dispatch(ctx, self.props.action, self.props.payload)
    end)
    f:SetScript("OnEnter", function(self)
      if GameTooltip and (self.props.spell or self.props.item) then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        enchantTip(self.props.item, self.props.spell)
        GameTooltip:Show()
      end
    end)
    f:SetScript("OnLeave", hideTip)
    return f
  end,
  update = function(f, p)
    f.props = p
    Kit.Box(f, p.picked and "control" or "panel", false)
    f.rank:SetText(tostring(p.rank))
    local texture = p.spell and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(p.spell)
    f.icon.tex:SetTexture(texture)
    f.icon.tex:SetShown(texture ~= nil)
    Kit.Box(f.icon, "slotEmpty", "q2")
    f.name:SetText(enchantName(p.spell, p.name, p.item) or "")
    f.note:SetText(p.note)
    f.score:SetText(p.score)
  end,
  size = function()
    return 400, 40
  end,
})

-- --------------------------------------------------------------------------------------------------- scaleitem

-- a scale in the Scales tab's list: its name over a dim note; the picked one has the accent's edge
Layout.Register("scaleitem", {
  props = { name = "string", note = "string", on = "boolean?", action = "string?", payload = "any?" },
  create = function(parent, ctx)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b.edge = Kit.Line(b, "LEFT", Kit.Accent(), 2)
    b.name = Kit.Text(b, { size = 12 })
    b.name:SetPoint("TOPLEFT", 10, -6)
    b.name:SetPoint("RIGHT", -6, 0)
    b.note = Kit.Text(b, { size = 11, color = "dim" })
    b.note:SetPoint("BOTTOMLEFT", 10, 6)
    b.note:SetPoint("RIGHT", -6, 0)
    b:SetScript("OnClick", function(self)
      dispatch(ctx, self.props.action, self.props.payload)
    end)
    return b
  end,
  update = function(b, p)
    b.props = p
    Kit.Box(b, p.on and "control" or "panel", false)
    b.edge:SetShown(p.on == true)
    Kit.SetColor(b.name, p.on and "heading" or "text")
    b.name:SetText(p.name)
    b.note:SetText(p.note)
  end,
  size = function()
    return 200, 40
  end,
})

-- ------------------------------------------------------------------------------------------------ guidesection

-- a Guide section: a gold heading over points, each after an accent dot, wrapped
Layout.Register("guidesection", {
  props = { title = "string", points = "table" },
  create = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.title = Kit.Text(f, { size = 12, bold = true, color = "heading" })
    f.title:SetPoint("TOPLEFT")
    f.points, f.dots = {}, {}
    return f
  end,
  update = function(f, p)
    f.title:SetText(p.title)
    local above = f.title
    for i, text in ipairs(p.points) do
      local fs, dot = f.points[i], f.dots[i]
      if not fs then
        dot = Kit.Text(f, { size = 12, color = "accent" })
        dot:SetText("\194\183")
        fs = Kit.Text(f, { size = 12, color = "soft", wrap = true })
        f.points[i], f.dots[i] = fs, dot
      end
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", above, "BOTTOMLEFT", i == 1 and 12 or 0, i == 1 and -4 or -2)
      fs:SetPoint("RIGHT", f, "RIGHT")
      fs:SetText(text)
      fs:Show()
      dot:ClearAllPoints()
      dot:SetPoint("TOPRIGHT", fs, "TOPLEFT", -6, 0)
      dot:Show()
      above = fs
    end
    for i = #p.points + 1, #f.points do
      f.points[i]:Hide()
      f.dots[i]:Hide()
    end
  end,
})

-- ------------------------------------------------------------------------------------------------- lootitem

-- lootitem  { id, sub?, icon?, boxed?, picked?, action?, payload? }   an offered item (boards "Want", "Council"):
--           its icon (icon px, 32), the name as a link, a dim line under it (rich text). boxed: a panel with a line,
--           the accent's when picked; a click on the box sends action
Layout.Register("lootitem", {
  props = {
    id = "number",
    sub = "string?",
    icon = "number?",
    boxed = "boolean?",
    picked = "boolean?",
    action = "string?",
    payload = "any?",
  },
  create = function(parent, ctx)
    local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
    f.icon = iconBox(f, 32)
    f.name = nameButton(f)
    f.name.onClick = function()
      dispatch(ctx, f.props.action, f.props.payload)
    end
    f.sub = Kit.Text(f, { size = 11, color = "dim" })
    f.sub:SetWordWrap(false)
    f:SetScript("OnClick", function(self)
      dispatch(ctx, self.props.action, self.props.payload)
    end)
    return f
  end,
  update = function(f, p)
    f.props = p
    local size, pad = p.icon or 32, p.boxed and 8 or 0
    if p.boxed then
      Kit.Box(f, p.picked and "control" or "panel", p.picked and Kit.Accent() or "line")
    elseif f.SetBackdrop then
      f:SetBackdrop(nil)
    end
    f.icon:SetSize(size, size)
    f.icon:ClearAllPoints()
    f.icon:SetPoint("LEFT", pad, 0)
    f.icon:SetItem(p.id)
    f.name:ClearAllPoints()
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, p.sub and 1 or -((size - 16) / 2))
    f.name:SetPoint("RIGHT", -pad, 0)
    f.name:SetItem(p.id)
    f.sub:ClearAllPoints()
    f.sub:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 8, 0)
    f.sub:SetPoint("RIGHT", -pad, 0)
    f.sub:SetText(p.sub or "")
  end,
  size = function(_, p)
    return 200, (p.icon or 32) + (p.boxed and 8 or 0)
  end,
})
