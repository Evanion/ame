-- The loot window's pieces, shared by the council and the rolls (boards "Council" and "Rolls"). Composites: each builds
-- itself out of the plain widgets, so the two modes draw the same piece the same way.
--
--   itemlist   { title, groups = { { boss, items = { { key, id, sub, picked? } } } }, more?, action? }
--              the items to hand out, by boss, then where an Alt-clicked item goes. action: what a click sends
--              (default "pickItem"), with the item's key
--   addslot    { text? }                                   the end of the item list: where an Alt-clicked item goes
--   countdown  { label, left, share }                      the time left and its bar (share 0 to 1)
--   handout    { rows?, main, lesser }                     the loot master's controls under the items, in one panel:
--              rows, a rule, the main action across it, the two lesser ones side by side. row = { countdown = props }
--              | { label, field = { value, change, max, suffix? } } | { label, dropdown = props }; buttons =
--              { label, action, off?, tip? }
--   itemhead   { id, info, tools? }                        the picked item, what it is, and its tools on the right:
--              tools = { { button = props } | { dropdown = props, w } }
--   actionbar  { lead?, item?, text, note?, buttons }      a bar edged in the accent: "Give [item] to Ann?", or a tie.
--              text grows unless note is given, then note grows; buttons = { { label, action, variant?, w? } }
local _, ns = ...

local Layout = ns.Layout

local text = ns.Kit.Label

-- ----------------------------------------------------------------------------------------------- the item list

Layout.Compose("addslot", {
  props = { text = "string?" },
  build = function(p, id)
    return {
      id = id,
      type = "box",
      props = { fill = "bg", line = "controlLine", layout = "row", padX = 8 },
      meta = { h = 30 },
      children = {
        text(id .. ".t", p.text or "Alt-click an item in your bags or a boss's loot", { grow = 1 }, {
          color = "dim",
          size = 11,
          justify = "CENTER",
        }),
      },
    }
  end,
})

Layout.Compose("itemlist", {
  props = { title = "string", groups = "table", more = "string?", action = "string?" },
  build = function(p, id)
    local kids = { text(id .. ".t", p.title, { h = 16 }, { color = "text" }) }
    for gi, g in ipairs(p.groups) do
      kids[#kids + 1] = text(id .. ".b" .. gi, g.boss, { h = 16 }, { color = "dim", size = 11 })
      for _, it in ipairs(g.items) do
        kids[#kids + 1] = {
          id = id .. ".i." .. it.key,
          type = "lootitem",
          props = {
            id = it.id,
            sub = it.sub,
            icon = 24,
            boxed = true,
            picked = it.picked,
            action = p.action or "pickItem",
            payload = it.key,
          },
          meta = { h = 40 },
        }
      end
    end
    if p.more then
      kids[#kids + 1] = text(id .. ".more", p.more, { h = 16 }, { color = "dim", size = 11 })
    end
    kids[#kids + 1] = { id = id .. ".add", type = "addslot" }
    return { id = id, type = "column", props = { gap = 4 }, meta = { grow = 1 }, children = kids }
  end,
})

-- --------------------------------------------------------------------------------------------- the hand-out panel

Layout.Compose("countdown", {
  props = { label = "string", left = "string", share = "number?" },
  build = function(p, id)
    return {
      id = id,
      type = "column",
      props = { gap = 4 },
      meta = { h = 24 },
      children = {
        {
          id = id .. ".row",
          type = "row",
          props = { gap = 6, align = "center" },
          meta = { h = 16 },
          children = {
            text(id .. ".l", p.label, { grow = 1 }, { color = "dim" }),
            text(id .. ".t", p.left, nil, { color = "text" }),
          },
        },
        { id = id .. ".meter", type = "meter", props = { value = p.share or 0 }, meta = { h = 4 } },
      },
    }
  end,
})

local HAND_W = 232 -- the panel's width inside its padding
local BESIDE_W = 88 -- a button beside a wide row's dropdown

local function handHeight(r)
  return r.wide and 16 + 6 + 24 or 24
end

local function button(id, b, variant, meta)
  return {
    id = id,
    type = "button",
    props = { label = b.label, variant = variant, action = b.action, payload = b.payload, off = b.off, tip = b.tip },
    meta = meta,
  }
end

-- a row of the panel: a label on the left, its control on the right; wide: the label on its own line, over a control
-- as wide as the panel, or shared with a button that acts on what it picks
local function handRow(id, r)
  if r.countdown then
    return { id = id, type = "countdown", props = r.countdown }
  end
  local kids = { text(id .. ".l", r.label, { grow = 1 }, { color = "dim" }) }
  if r.field then
    local f = r.field
    kids[2] = {
      id = id .. ".f",
      type = "field",
      props = { value = f.value, change = f.change, action = f.action, max = f.max },
      meta = { w = f.w or 40 },
    }
    if f.suffix then
      kids[3] = text(id .. ".s", f.suffix, nil, { color = "dim" })
    end
  elseif r.dropdown then
    local props = { w = r.wide and HAND_W or 120 }
    for k, v in pairs(r.dropdown) do
      props[k] = v
    end
    if r.wide then
      kids[1].meta = { h = 16 }
      if r.button then
        props.w = HAND_W - 6 - BESIDE_W
        kids[2] = {
          id = id .. ".pair",
          type = "row",
          props = { gap = 6 },
          meta = { h = 24 },
          children = {
            { id = id .. ".f", type = "dropdown", props = props, meta = { w = props.w } },
            button(id .. ".b", r.button, nil, { w = BESIDE_W }),
          },
        }
      else
        kids[2] = { id = id .. ".f", type = "dropdown", props = props, meta = { h = 24 } }
      end
      return { id = id, type = "column", props = { gap = 6 }, meta = { h = handHeight(r) }, children = kids }
    end
    kids[2] = { id = id .. ".f", type = "dropdown", props = props, meta = { w = props.w } }
  end
  return { id = id, type = "row", props = { gap = 6, align = "center" }, meta = { h = 24 }, children = kids }
end

Layout.Compose("handout", {
  props = { rows = "table?", main = "table", lesser = "table" },
  build = function(p, id)
    local rows = p.rows or {}
    local kids, rowsH = {}, 0
    for i, r in ipairs(rows) do
      kids[i] = handRow(id .. ".row" .. i, r)
      rowsH = rowsH + handHeight(r) + 6
    end
    if #rows > 0 then
      kids[#kids + 1] =
        { id = id .. ".rule", type = "box", props = { fill = "lineSoft", line = "lineSoft" }, meta = { h = 1 } }
    end
    kids[#kids + 1] = button(id .. ".main", p.main, p.main.variant or "primary", { h = 24 })
    local two = {}
    for i, b in ipairs(p.lesser) do
      two[i] = button(id .. ".b" .. i, b, nil, { grow = 1 })
    end
    kids[#kids + 1] = { id = id .. ".two", type = "row", props = { gap = 6 }, meta = { h = 24 }, children = two }
    return {
      id = id,
      type = "box",
      props = { fill = "panel", line = "line", layout = "column", gap = 6, padX = 8, padY = 8 },
      -- pad, main, gap, the two, edges; each row and its gap; the rule and its gap
      meta = { h = 16 + 24 + 6 + 24 + 2 + rowsH + (#rows > 0 and 7 or 0) },
      children = kids,
    }
  end,
})

-- ------------------------------------------------------------------------------------------------ the right side

Layout.Compose("itemhead", {
  props = { id = "number", info = "string", tools = "table?" },
  build = function(p, id)
    local kids = {
      { id = id .. ".item", type = "itemlink", props = { id = p.id } },
      text(id .. ".info", p.info, { grow = 1 }, { color = "dim" }),
    }
    for i, t in ipairs(p.tools or {}) do
      if t.button then
        kids[#kids + 1] = { id = id .. ".t" .. i, type = "button", props = t.button }
      elseif t.dropdown then
        local props = { w = t.w }
        for k, v in pairs(t.dropdown) do
          props[k] = v
        end
        kids[#kids + 1] = { id = id .. ".t" .. i, type = "dropdown", props = props, meta = { w = t.w } }
      end
    end
    return { id = id, type = "row", props = { gap = 8 }, meta = { h = 24 }, children = kids }
  end,
})

Layout.Compose("actionbar", {
  props = { lead = "string?", item = "number?", text = "string", note = "string?", buttons = "table" },
  build = function(p, id)
    local kids = {}
    if p.lead then
      kids[#kids + 1] = text(id .. ".lead", p.lead, nil, { color = "text" })
    end
    if p.item then
      kids[#kids + 1] = { id = id .. ".item", type = "itemlink", props = { id = p.item } }
    end
    kids[#kids + 1] = text(id .. ".text", p.text, not p.note and { grow = 1 } or nil, { color = "text" })
    if p.note then
      kids[#kids + 1] = text(id .. ".note", p.note, { grow = 1 }, { color = "dim" })
    end
    for i, b in ipairs(p.buttons) do
      kids[#kids + 1] = button(id .. ".b" .. i, b, b.variant, b.w and { w = b.w } or nil)
    end
    return {
      id = id,
      type = "box",
      props = { fill = "panel", line = "accent", layout = "row", gap = 6, padX = 10 },
      meta = { h = 40 },
      children = kids,
    }
  end,
})
