-- The Scales tab (boards "Scales", "Importing a Pawn string"): who is scored with what (each equipment set and talent
-- group: a spec and a scale), the scales to pick from, and one scale's weights. Kitted's and WoWSims' scales are
-- read-only: Copy makes one of your own, whose weights you type. Import reads a Pawn string. Pure.
--
--   ScalesTab.Tree(s) -> the tab's body. s = {
--     users = { { key, who, kind, spec, specName, scale, scaleName, guessed } }, specs = options, scales = options,
--     list = { { ref, name, note } }, selected = ref, scale = { name, weights }, own, note,
--     rows = { { stat, label, weight } }, offset, export?,
--     import? = { text, rows = { { label, weight } }, note, ok },
--     suggest? = { text, label, n, of }   one suggestion from the talents (Core/Suggest.lua), on a row of its own
--   }
local _, ns = ...

local ScalesTab = {}
ns.ScalesTab = ScalesTab

ScalesTab.ROWS = 9 -- weights shown at once (two fewer under a suggestion)

-- Shown(s) -> how many weights fit
function ScalesTab.Shown(s)
  return ScalesTab.ROWS - (s and s.suggest and 2 or 0)
end

local function weightText(w)
  return ("%.2f"):format(w or 0)
end

-- Label(stat) -> the stat's name; hit, crit, haste and expertise weigh per 1%, as Forever's tooltips count them
function ScalesTab.Label(stat)
  local name = ns.Compare.StatName(stat)
  return ns.Stats.PER_PCT[stat] and (name:gsub(" rating$", "") .. ", per 1%") or name
end

-- Rows(scale, own) -> the weights to list, as Pawn writes them: every stat with one, heaviest first; your own
-- scales list every stat
-- Kitted scores, so any can be given a weight
function ScalesTab.Rows(scale, own)
  local rows = {}
  local seen = {}
  for stat, w in pairs(scale.weights or {}) do
    if w ~= 0 then
      rows[#rows + 1] = { stat = stat, label = ScalesTab.Label(stat), weight = ns.Stats.PawnWeight(stat, w) }
      seen[stat] = true
    end
  end
  table.sort(rows, function(a, b)
    if a.weight ~= b.weight then
      return a.weight > b.weight
    end
    return a.label < b.label
  end)
  if own then
    local rest = {}
    for stat in pairs(ns.Stats.KNOWN) do
      if not seen[stat] and stat ~= "weaponSpeed" then
        rest[#rest + 1] = { stat = stat, label = ScalesTab.Label(stat), weight = 0 }
      end
    end
    table.sort(rest, function(a, b)
      return a.label < b.label
    end)
    for _, r in ipairs(rest) do
      rows[#rows + 1] = r
    end
  end
  return rows
end

local function users(s)
  local kids = {
    {
      id = "users.head",
      type = "row",
      props = { padX = 8, gap = 8, align = "center" },
      meta = { h = 26 },
      children = {
        {
          id = "users.title",
          type = "text",
          props = { text = "Your sets and talents", bold = true, color = "heading" },
          meta = { grow = 1 },
        },
        { id = "users.sub", type = "text", props = { text = "what each is scored as", size = 11, color = "dim" } },
      },
    },
  }
  for i, u in ipairs(s.users) do
    local id = "users." .. i
    kids[#kids + 1] = {
      id = id,
      type = "listrow",
      props = { line = "top", padX = 8, gap = 8 },
      meta = { h = 30 },
      children = {
        {
          id = id .. ".who",
          type = "text",
          props = { text = ns.Kit.Color("text", u.who) .. ns.Kit.Color("dim", " \194\183 " .. u.kind), color = "soft" },
          meta = { grow = 1 },
        },
        {
          id = id .. ".spec",
          type = "dropdown",
          props = {
            label = u.specName,
            options = u.specOptions,
            selected = u.key .. "|" .. tostring(u.spec),
            action = "pickSpec",
            w = 150,
          },
        },
        {
          id = id .. ".scale",
          type = "dropdown",
          props = {
            label = u.scaleName,
            options = u.scaleOptions,
            selected = u.key .. "|" .. tostring(u.scale),
            action = "pickScale",
            w = 210,
          },
        },
        {
          id = id .. ".guess",
          type = "text",
          props = { text = u.guessed and "guessed" or "", color = "dim", justify = "RIGHT" },
          meta = { w = 70 },
        },
      },
    }
  end
  return {
    id = "users",
    type = "box",
    props = { fill = "panel", line = "line" },
    meta = { h = 28 + 30 * #s.users },
    children = kids,
  }
end

local function list(s)
  local kids = {}
  for i, r in ipairs(s.list) do
    kids[#kids + 1] = {
      id = "list." .. i,
      type = "scaleitem",
      props = { name = r.name, note = r.note, on = r.ref == s.selected, action = "pickList", payload = r.ref },
      meta = { h = 40 },
    }
  end
  kids[#kids + 1] = { id = "list.gap", type = "column", meta = { grow = 1 } }
  kids[#kids + 1] = {
    id = "list.tools",
    type = "row",
    props = { pad = 8, gap = 6 },
    meta = { h = 40 },
    children = {
      { id = "list.new", type = "button", props = { label = "New", action = "newScale" } },
      { id = "list.import", type = "button", props = { label = "Import", action = "importScale" } },
    },
  }
  return {
    id = "list",
    type = "box",
    props = { fill = "panel", line = "line", wheel = "listScroll" },
    meta = { w = 200 },
    children = kids,
  }
end

local function weights(s)
  local kids = {
    {
      id = "w.head",
      type = "listrow",
      props = { line = "bottom", padX = 8, gap = 10 },
      meta = { h = 24 },
      children = {
        { id = "w.h1", type = "text", props = { text = "Stat", color = "dim" }, meta = { grow = 1 } },
        {
          id = "w.h2",
          type = "text",
          props = { text = "Weight", color = "dim", justify = "RIGHT" },
          meta = { w = 64 },
        },
      },
    },
  }
  local first = (s.offset or 0) + 1
  for i = first, math.min(#s.rows, first + ScalesTab.Shown(s) - 1) do
    local r = s.rows[i]
    local id = "w." .. (i - first + 1)
    local value = s.own
        and {
          id = id .. ".v",
          type = "field",
          props = { value = weightText(r.weight), action = "weight", payload = r.stat },
          meta = { w = 64 },
        }
      or {
        id = id .. ".v",
        type = "text",
        props = { text = weightText(r.weight), justify = "RIGHT" },
        meta = { w = 64 },
      }
    kids[#kids + 1] = {
      id = id,
      type = "listrow",
      props = { line = "top", padX = 8, gap = 10 },
      meta = { h = 26 },
      children = {
        { id = id .. ".l", type = "text", props = { text = r.label, color = "soft" }, meta = { grow = 1 } },
        value,
      },
    }
  end
  return {
    id = "w",
    type = "box",
    props = { fill = "panel", line = "line", wheel = "weightScroll" },
    meta = { grow = 1 },
    children = kids,
  }
end

local function importBody(s)
  local im = s.import
  local read = {
    {
      id = "im.head",
      type = "listrow",
      props = { line = "bottom", padX = 8, gap = 10 },
      meta = { h = 24 },
      children = {
        { id = "im.h1", type = "text", props = { text = "Read", color = "dim" }, meta = { grow = 1 } },
        {
          id = "im.h2",
          type = "text",
          props = { text = "Weight", color = "dim", justify = "RIGHT" },
          meta = { w = 80 },
        },
      },
    },
  }
  for i, r in ipairs(im.rows) do
    read[#read + 1] = {
      id = "im.r" .. i,
      type = "listrow",
      props = { line = "top", padX = 8, gap = 10 },
      meta = { h = 22 },
      children = {
        { id = "im.r" .. i .. ".l", type = "text", props = { text = r.label, color = "soft" }, meta = { grow = 1 } },
        {
          id = "im.r" .. i .. ".v",
          type = "text",
          props = { text = weightText(r.weight), justify = "RIGHT" },
          meta = { w = 80 },
        },
      },
    }
  end
  return {
    {
      id = "im.title",
      type = "text",
      props = { text = "Import a scale", bold = true, color = "heading" },
      meta = { h = 18 },
    },
    {
      id = "im.help",
      type = "text",
      props = { text = "Paste a Pawn scale string, or one exported from Kitted.", color = "soft" },
      meta = { h = 18 },
    },
    {
      id = "im.text",
      type = "textbox",
      props = { value = im.text, placeholder = '( Pawn: v1: "Name": Stamina=1, ... )', change = "importText" },
      meta = { h = 64 },
    },
    { id = "im.read", type = "box", props = { fill = "panel", line = "line" }, meta = { grow = 1 }, children = read },
    {
      id = "im.foot",
      type = "row",
      props = { gap = 8, align = "center" },
      meta = { h = 24 },
      children = {
        { id = "im.note", type = "text", props = { text = im.note, color = "dim" }, meta = { grow = 1 } },
        {
          id = "im.add",
          type = "button",
          props = { label = "Add scale", variant = "primary", action = "importAdd", off = not im.ok },
        },
        { id = "im.cancel", type = "button", props = { label = "Cancel", action = "importCancel" } },
      },
    },
  }
end

function ScalesTab.Tree(s)
  if s.import then
    return importBody(s)
  end
  local tools = {
    {
      id = "sc.name",
      type = "text",
      props = { text = ns.Kit.Color("heading", s.scale.name) .. "  " .. ns.Kit.Color("dim", s.note), bold = true },
      meta = { grow = 1 },
    },
  }
  if s.own then
    tools[#tools + 1] = { id = "sc.delete", type = "button", props = { label = "Delete", action = "deleteScale" } }
  else
    tools[#tools + 1] = { id = "sc.copy", type = "button", props = { label = "Copy", action = "copyScale" } }
  end
  tools[#tools + 1] = { id = "sc.export", type = "button", props = { label = "Export", action = "exportScale" } }
  local right = {
    { id = "sc.tools", type = "row", props = { gap = 8, align = "center" }, meta = { h = 24 }, children = tools },
  }
  if s.export then
    right[#right + 1] = {
      id = "sc.exported",
      type = "field",
      props = { value = s.export, focus = true, tip = "Ctrl+C copies it, for Pawn or another Kitted" },
      meta = { h = 24 },
    }
  end
  right[#right + 1] = weights(s)
  if s.talents then
    right[#right + 1] = {
      id = "sc.talents",
      type = "text",
      props = { text = s.talents, color = "soft", wrap = true },
      meta = { h = 32 },
    }
  end
  right[#right + 1] = {
    id = "sc.caps",
    type = "text",
    props = { text = ns.Caps.Text(s.scale), color = "soft", wrap = true },
    meta = { h = 32 },
  }
  right[#right + 1] = {
    id = "sc.foot",
    type = "text",
    props = {
      text = s.own and "Type a weight; Enter keeps it. Every stat not listed weighs 0."
        or "Every other stat weighs 0. Copy it to change the weights.",
      size = 11,
      color = "dim",
    },
    meta = { h = 16 },
  }
  local body = { users(s) }
  if s.suggest then
    local g = s.suggest
    body[#body + 1] = {
      id = "sc.suggest",
      type = "box",
      props = { fill = "panel", line = "accent", layout = "row", gap = 8, padX = 10, align = "center" },
      meta = { h = 34 },
      children = {
        { id = "sc.sg.t", type = "text", props = { text = "Suggestion", bold = true, color = "heading" } },
        {
          id = "sc.sg.n",
          type = "text",
          props = { text = ("%d of %d"):format(g.n, g.of), size = 11, color = "dim" },
        },
        { id = "sc.sg.x", type = "text", props = { text = g.text, color = "soft" }, meta = { grow = 1 } },
        {
          id = "sc.sg.apply",
          type = "button",
          props = { label = g.label, variant = "primary", action = "applySuggest" },
        },
        { id = "sc.sg.dismiss", type = "button", props = { label = "Dismiss", action = "dismissSuggest" } },
        { id = "sc.sg.next", type = "button", props = { label = "Next", action = "nextSuggest", off = g.of < 2 } },
      },
    }
  end
  body[#body + 1] = {
    id = "sc.main",
    type = "row",
    props = { gap = 10 },
    meta = { grow = 1 },
    children = {
      list(s),
      { id = "sc.right", type = "column", props = { gap = 10 }, meta = { grow = 1 }, children = right },
    },
  }
  return body
end
