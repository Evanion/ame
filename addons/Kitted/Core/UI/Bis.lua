-- The Best in slot tab (boards "Best in slot", "A slot opened", "Loadouts"): the character screen with the
-- loadout's items, or the set's own, in its slots; a slot opened lists every choice for it in place of the model.
--
--   Bis.Tree(s) -> the tab's layout tree (pure). s = {
--     sets = { { key, label } }, set,                        the set picker
--     loadouts = { { key, label, note?, head? } }, loadout, loadoutLabel,
--     mode = "loadout" | "mine",
--     slots = { [slot] = { id, enchant?, source?, owned? } }, what the slots show
--     picked = slot | nil, choices = { { ids, note, learn?, score, picked? } }, offset, title, subtitle,
--     pickedEnchant = slot | nil: the slot's enchants listed instead, choices = { { spell, note, score, picked? } },
--     score, compare,                                       the toolbar's right side, as text
--     caps = { Caps.Status rows }, capsSub                  under the model (board "Caps under the model")
--   }
local _, ns = ...

local Bis = {}
ns.Bis = Bis

-- the game's inventory slots, as the character window lays them out
Bis.LEFT = { 1, 2, 3, 15, 5, 4, 19, 9 }
Bis.RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
Bis.WEAPONS = { 16, 17, 18 }
Bis.NAMES = {
  [1] = "Head",
  [2] = "Neck",
  [3] = "Shoulder",
  [4] = "Shirt",
  [5] = "Chest",
  [6] = "Waist",
  [7] = "Legs",
  [8] = "Feet",
  [9] = "Wrist",
  [10] = "Hands",
  [11] = "Finger",
  [12] = "Finger",
  [13] = "Trinket",
  [14] = "Trinket",
  [15] = "Back",
  [16] = "Main hand",
  [17] = "Off hand",
  [18] = "Relic",
  [19] = "Tabard",
}
-- slots that take an enchant
Bis.ENCHANTABLE =
  { [1] = true, [2] = true, [3] = true, [5] = true, [7] = true, [8] = true, [9] = true, [10] = true, [15] = true }
Bis.ENCHANTABLE[16], Bis.ENCHANTABLE[17] = true, true
-- the slots that are scored (shirt and tabard are not)
Bis.SCORED = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
Bis.ROWS = 8 -- choices shown at once: what fits beside the slot columns, with the header, note and buttons

local function slot(s, n, right)
  local v = s.slots[n] or {}
  return {
    id = "slot." .. n,
    type = "dollslot",
    props = {
      slot = Bis.NAMES[n],
      inv = n,
      id = v.id,
      enchant = v.enchant,
      enchantable = Bis.ENCHANTABLE[n] and s.mode == "loadout" or nil, -- your set: only the enchants it has
      enchAction = Bis.ENCHANTABLE[n] and s.mode == "loadout" and "enchant" or nil,
      enchPicked = s.pickedEnchant == n or nil,
      source = v.source,
      owned = v.owned,
      right = right or nil,
      picked = s.picked ~= nil and (s.picked == n or (s.picked >= 16 and s.picked <= 17 and (n == 16 or n == 17)))
        or nil,
      action = n ~= 4 and n ~= 19 and "slot" or nil,
      payload = n,
    },
    meta = { w = 250, h = 46 },
  }
end

local function column(s, id, list, right)
  local kids = {}
  for _, n in ipairs(list) do
    kids[#kids + 1] = slot(s, n, right)
  end
  return { id = id, type = "column", props = { gap = 4 }, meta = { w = 250 }, children = kids }
end

local function picker(s)
  local kids = {
    {
      id = "pick.head",
      type = "listrow",
      props = { line = "bottom", padX = 8, gap = 8 },
      meta = { h = 30 },
      children = {
        {
          id = "pick.title",
          type = "text",
          props = { text = s.title, bold = true, color = "heading" },
        },
        {
          id = "pick.sub",
          type = "text",
          props = { text = s.subtitle, size = 11, color = "dim", justify = "RIGHT" },
          meta = { grow = 1 }, -- the subtitle gives way first
        },
      },
    },
  }
  local first = (s.offset or 0) + 1
  for i = first, math.min(#s.choices, first + Bis.ROWS - 1) do
    local c = s.choices[i]
    if s.pickedEnchant then
      kids[#kids + 1] = {
        id = "pick.ench." .. (i - first + 1),
        type = "enchantchoice",
        props = {
          rank = i,
          spell = c.spell,
          name = c.name,
          item = c.item,
          note = c.note,
          score = c.score,
          picked = c.picked,
          action = "choose",
          payload = i,
        },
      }
    else
      kids[#kids + 1] = {
        id = "pick.row." .. (i - first + 1),
        type = "choice",
        props = {
          rank = i,
          ids = c.ids,
          note = c.note,
          learn = c.learn,
          score = c.score,
          picked = c.picked,
          action = "choose",
          payload = i,
        },
      }
    end
  end
  if #s.choices == 0 then
    kids[#kids + 1] = {
      id = "pick.none",
      type = "text",
      props = { text = "Nothing in the data fits this slot for you.", color = "dim", justify = "CENTER" },
      meta = { h = 40 },
    }
  end
  kids[#kids + 1] = {
    id = "pick.foot",
    type = "text",
    props = { text = s.footnote or "", size = 11, color = "dim" },
    meta = { h = 22 },
  }
  kids[#kids + 1] = { id = "pick.gap", type = "column", meta = { grow = 1 } }
  kids[#kids + 1] = {
    id = "pick.tools",
    type = "listrow",
    props = { line = "top", pad = 8, gap = 6 },
    meta = { h = 40 },
    children = s.pickedEnchant and {
      { id = "pick.back", type = "button", props = { label = "Back", action = "back" } },
    } or {
      { id = "pick.compare", type = "button", props = { label = "Compare with mine", action = "compare" } },
      { id = "pick.back", type = "button", props = { label = "Back", action = "back" } },
    },
  }
  return {
    id = "pick",
    type = "box",
    props = { fill = "panel", line = "line", wheel = "scroll" },
    meta = { grow = 1 },
    children = kids,
  }
end

function Bis.Tree(s)
  local centre = (s.picked or s.pickedEnchant) and picker(s)
    or { id = "model", type = "model", props = { slots = s.modelSlots or {} }, meta = { grow = 1 } }
  if not (s.picked or s.pickedEnchant) and s.caps and #s.caps > 0 then
    centre = {
      id = "centre",
      type = "column",
      props = { gap = 8 },
      meta = { grow = 1 },
      children = { centre, ns.Caps.Box("caps", s.caps, "Caps", s.capsSub) },
    }
  end
  local weapons = {}
  for i, n in ipairs(Bis.WEAPONS) do
    weapons[#weapons + 1] = slot(s, n, false)
    if i < #Bis.WEAPONS then
      weapons[#weapons + 1] = { id = "weapons.gap" .. i, type = "row", meta = { grow = 1 } }
    end
  end
  local tools
  if s.editing then
    -- naming a loadout, or pasting or copying one: the toolbar asks (board "Naming a loadout of yours")
    tools = {
      id = "tools.edit",
      type = "row",
      props = { gap = 8, align = "center" },
      meta = { h = 24 },
      children = {
        {
          id = "tools.set",
          type = "dropdown",
          props = { label = s.setLabel, options = s.sets, selected = s.set, action = "set", w = 200 },
        },
        {
          id = "tools.text",
          type = "field",
          props = {
            value = s.editing.text,
            placeholder = s.editing.placeholder,
            focus = true,
            select = s.editing.kind == "export",
            change = "editText",
            action = "editKeep",
          },
          meta = { w = 330 },
        },
        {
          id = "tools.keep",
          type = "button",
          props = { label = s.editing.keep or "Keep", variant = "primary", action = "editKeep" },
        },
        { id = "tools.cancel", type = "button", props = { label = "Cancel", action = "editCancel" } },
        { id = "tools.gap", type = "row", meta = { grow = 1 } },
        { id = "tools.hint", type = "text", props = { text = s.editing.hint, color = "dim" } },
      },
    }
  end
  return {
    tools
      or {
        id = "tools",
        type = "row",
        props = { gap = 8, align = "center" },
        meta = { h = 24 },
        children = {
          {
            id = "tools.set",
            type = "dropdown",
            props = { label = s.setLabel, options = s.sets, selected = s.set, action = "set", w = 200 },
          },
          {
            id = "tools.loadout",
            type = "dropdown",
            props = { label = s.loadoutLabel, options = s.loadouts, selected = s.loadout, action = "loadout", w = 230 },
          },
          {
            id = "tools.mode",
            type = "segmented",
            props = { options = { { "loadout", "Loadout" }, { "mine", "My set" } }, selected = s.mode, action = "mode" },
          },
          { id = "tools.gap", type = "row", meta = { grow = 1 } },
          { id = "tools.score", type = "text", props = { text = s.score or "" } },
        },
      },
    {
      id = "doll",
      type = "row",
      props = { gap = 12 },
      meta = { grow = 1 },
      children = { column(s, "doll.left", Bis.LEFT, false), centre, column(s, "doll.right", Bis.RIGHT, true) },
    },
    { id = "weapons", type = "row", meta = { h = 46 }, children = weapons },
  }
end
