-- The one table every screen draws (boards "Council", "Rolls", "Prices", "Log", "Soft reserves", "Awards", "Compare
-- against your equipment sets"): a panel, a header row of dim column labels, then rows of cells. Columns have fixed
-- widths, and a width of 0 takes what is left. A composite: it builds itself out of text, itemlink, button, field
-- and dropdown, so it has no frames of its own.
--
--   datatable { cols, rows, empty?, wheel?, rowH?, headH?, line?, bare?, foot? }
--     cols = { { label, w, justify? } }          justify "RIGHT" also right-aligns the column's cells
--     rows = { row }   row = { cells = { cell, ... }, action?, payload?, picked?, color? } or { section = text }
--     cell = "text" | { text, color?, justify?, size? } | { item = id, text?, color? } | { button = props }
--          | { field = props } | { dropdown = props } | { parts = { cell, ... } } (side by side, in one column)
--     empty: the text in place of no rows; wheel: the action the mouse wheel sends; line "bottom" (default) or "top";
--     bare: no panel around it (a table inside another panel); foot: a note at the panel's bottom, under a line
local _, ns = ...

local Layout = ns.Layout

local text = ns.Kit.Label

local function width(w)
  return w == 0 and { grow = 1 } or { w = w }
end

-- one cell: its widget, w px wide (grow when 0)
local function cell(id, c, w, justify, color)
  local meta = width(w)
  if type(c) ~= "table" then
    return text(id, c ~= nil and tostring(c) or "", meta, { color = color or "soft", justify = justify })
  end
  if c.item then
    if not c.text then
      return { id = id, type = "itemlink", props = { id = c.item }, meta = meta }
    end
    return {
      id = id,
      type = "row",
      props = { gap = 4 },
      meta = meta,
      children = {
        { id = id .. ".i", type = "itemlink", props = { id = c.item } },
        text(id .. ".t", c.text, { grow = 1 }, { color = c.color or "text" }),
      },
    }
  end
  if c.button then
    local b = c.button
    local props = {}
    for k, v in pairs(b) do
      if k ~= "h" then
        props[k] = v
      end
    end
    return {
      id = id,
      type = "button",
      props = props,
      meta = { w = w > 0 and w or nil, grow = w == 0 and 1 or nil, h = b.h },
    }
  end
  if c.field then
    local props = {}
    for k, v in pairs(c.field) do
      if k ~= "h" then
        props[k] = v
      end
    end
    return { id = id, type = "field", props = props, meta = { w = w, h = c.field.h or 22 } }
  end
  if c.dropdown then
    local props = { w = w }
    for k, v in pairs(c.dropdown) do
      props[k] = v
    end
    return { id = id, type = "dropdown", props = props, meta = meta }
  end
  if c.parts then
    local kids = {}
    for i, p in ipairs(c.parts) do
      kids[i] = cell(id .. "." .. i, p, p.w or 0, justify, color)
      if p.w == nil and type(p) == "table" and (p.button or p.item) then
        kids[i].meta = nil -- its natural width
      end
    end
    return {
      id = id,
      type = "row",
      props = { gap = 6, align = justify == "RIGHT" and "right" or nil },
      meta = meta,
      children = kids,
    }
  end
  return text(id, c.text, meta, { color = c.color or color or "soft", justify = c.justify or justify, size = c.size })
end

Layout.Compose("datatable", {
  props = {
    cols = "table",
    rows = "table",
    empty = "string?",
    wheel = "string?",
    rowH = "number?",
    headH = "number?",
    line = "string?",
    bare = "boolean?",
    foot = "string?",
  },
  build = function(p, id)
    local line = p.line or "bottom"
    local head = {}
    for i, c in ipairs(p.cols) do
      head[i] = text(id .. ".h" .. i, c[1], width(c[2]), { color = "dim", size = 11, justify = c[3] })
    end
    local kids = {
      {
        id = id .. ".head",
        type = "listrow",
        props = { line = line, gap = 10, padX = 8 },
        meta = { h = p.headH or 24 },
        children = head,
      },
    }
    for i, r in ipairs(p.rows) do
      local rid = id .. ".r" .. i
      if r.section then
        kids[#kids + 1] = {
          id = rid,
          type = "listrow",
          props = { line = line, gap = 10, padX = 8 },
          meta = { h = p.rowH or 28 },
          children = { text(rid .. ".s", r.section, { grow = 1 }, { color = "heading", size = 11, bold = true }) },
        }
      else
        local cells = {}
        for j, c in ipairs(p.cols) do
          cells[j] = cell(rid .. ".c" .. j, r.cells[j], c[2], c[3], j == 1 and r.color or nil)
        end
        kids[#kids + 1] = {
          id = rid,
          type = "listrow",
          props = { line = line, gap = 10, padX = 8, action = r.action, payload = r.payload, picked = r.picked },
          meta = { h = p.rowH or 28 },
          children = cells,
        }
      end
    end
    if #p.rows == 0 and p.empty then
      kids[#kids + 1] = text(id .. ".none", p.empty, { h = p.rowH or 28 }, { color = "dim", indent = 8 })
    end
    if p.foot then
      kids[#kids + 1] = { id = id .. ".gap", type = "column", meta = { grow = 1 } }
      kids[#kids + 1] = {
        id = id .. ".foot",
        type = "listrow",
        props = { line = "top", padX = 8 },
        meta = { h = 48 },
        children = { text(id .. ".foot.t", p.foot, { grow = 1 }, { color = "dim", wrap = true }) },
      }
    end
    if p.bare then
      return { id = id, type = "column", meta = { grow = 1 }, children = kids }
    end
    return {
      id = id,
      type = "box",
      props = { fill = "panel", line = "line", wheel = p.wheel },
      meta = { grow = 1 },
      children = kids,
    }
  end,
})
