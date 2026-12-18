-- The Log tab (board "Log"): EP to the raid, decay, the standings and the EP/GP log, or its export.
--   l = { ep, note, decay, standings = { { player, color, ep, gp, pr, spec = { label, options } } },
--         entries = { { id, when, by, what, itemId?, undone, canUndo } }, export?, giveOff, giveTip }
local _, ns = ...

local LootUI, Kit = ns.LootUI, ns.Kit

function LootUI.LogBody(l)
  local stand = {}
  for i, s in ipairs(l.standings) do
    stand[i] = {
      cells = {
        Kit.Color(s.color, s.player),
        s.ep,
        s.gp,
        { text = s.pr, color = "text" },
        { dropdown = { label = s.spec.label, options = s.spec.options, action = "specPick" } },
      },
    }
  end
  local rows = {}
  for i, e in ipairs(l.entries) do
    local tone = e.undone and "dim" or "text"
    rows[i] = {
      cells = {
        { text = e.when, color = "dim" },
        { text = e.by, color = "dim" },
        e.itemId and { item = e.itemId, text = e.what, color = tone } or { text = e.what, color = tone },
        e.canUndo and { button = { label = "Undo", variant = "ghost", action = "undo", payload = e.id } } or "",
      },
    }
  end
  local logPart
  if l.export then
    logPart = { id = "l.export", type = "textbox", props = { value = l.export }, meta = { grow = 1 } }
  else
    logPart = {
      id = "l.log",
      type = "datatable",
      props = {
        cols = { { "When", 66 }, { "Officer", 80 }, { "What", 0 }, { "", 40 } },
        rows = rows,
        empty = "Nothing yet.",
        wheel = "logScroll",
      },
    }
  end
  return {
    {
      id = "l.acts",
      type = "row",
      props = { gap = 8 },
      meta = { h = 24 },
      children = {
        Kit.Label("l.ep.l", "EP to the raid", nil, { color = "text" }),
        { id = "l.ep", type = "field", props = { value = l.ep, change = "epAmount", max = 4 }, meta = { w = 50 } },
        {
          id = "l.note",
          type = "field",
          props = { value = l.note, placeholder = "What for: a boss, on time", change = "epNote", max = 60 },
          meta = { w = 200 },
        },
        {
          id = "l.give",
          type = "button",
          props = { label = "Give", variant = "primary", action = "giveEP", off = l.giveOff, tip = l.giveTip },
        },
        { id = "l.gap", type = "column", meta = { grow = 1 } },
        Kit.Label("l.decay.l", "Decay", nil, { color = "text" }),
        {
          id = "l.decay",
          type = "field",
          props = { value = l.decay, change = "decayAmount", max = 2 },
          meta = { w = 40 },
        },
        Kit.Label("l.decay.pct", "%", nil, { color = "dim" }),
        { id = "l.decayB", type = "button", props = { label = "Decay everyone", action = "decay" } },
        {
          id = "l.exportB",
          type = "button",
          props = { label = l.export and "Close export" or "Export", action = "export" },
        },
      },
    },
    {
      id = "l.cols",
      type = "row",
      props = { gap = 10 },
      meta = { grow = 1 },
      children = {
        {
          id = "l.left",
          type = "column",
          props = { gap = 6 },
          meta = { w = 470 },
          children = {
            Kit.Label("l.sh", "Standings", { h = 16 }, { color = "heading", bold = true }),
            {
              id = "l.stand",
              type = "datatable",
              props = {
                cols = {
                  { "Player", 0 },
                  { "EP", 50, "RIGHT" },
                  { "GP", 44, "RIGHT" },
                  { "Priority", 54, "RIGHT" },
                  { "Raid spec", 152, "RIGHT" },
                },
                rows = stand,
                empty = "No one has EP or GP yet.",
                wheel = "standScroll",
              },
            },
          },
        },
        {
          id = "l.right",
          type = "column",
          props = { gap = 6 },
          meta = { grow = 1 },
          children = {
            Kit.Label(
              "l.lhd",
              l.export and "Export: paste it where you keep a copy" or "Log",
              { h = 16 },
              { color = "heading", bold = true }
            ),
            logPart,
          },
        },
      },
    },
  }
end
