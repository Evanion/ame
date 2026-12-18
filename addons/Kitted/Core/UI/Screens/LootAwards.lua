-- The Awards tab (board "Awards"): what went to whom, and how; the +1s; the loot report.
--   a = { range, export?, rows = { { n, when, id, who, how, undone } }, plus = { { who, name, n } }, plusOff }
local _, ns = ...

local LootUI, Kit = ns.LootUI, ns.Kit

LootUI.RANGES = { { "tonight", "Tonight" }, { "week", "7 days" }, { "all", "All" } }

function LootUI.AwardsBody(a)
  local rows = {}
  for i, r in ipairs(a.rows) do
    local tone = r.undone and "dim" or "soft"
    rows[i] = {
      cells = {
        { text = r.when, color = "dim" },
        { item = r.id },
        { text = r.who, color = tone },
        { text = r.undone and "taken back" or r.how, color = tone },
        r.undone and "" or { button = { label = "Take back", variant = "ghost", action = "takeBack", payload = r.n } },
      },
    }
  end
  local plus = {}
  for i, p in ipairs(a.plus) do
    plus[i] = {
      cells = {
        p.who,
        { text = "+" .. p.n, color = p.n > 0 and "text" or "dim" },
        { button = { label = "-", action = "plusDown", payload = p.name, off = p.n == 0, h = 20 } },
        { button = { label = "+", action = "plusUp", payload = p.name, h = 20 } },
      },
    }
  end
  local body = {
    {
      id = "aw.tools",
      type = "row",
      props = { gap = 8, align = "center" },
      meta = { h = 24 },
      children = {
        {
          id = "aw.range",
          type = "segmented",
          props = { options = LootUI.RANGES, selected = a.range, action = "range" },
        },
        { id = "aw.gap", type = "column", meta = { grow = 1 } },
        {
          id = "aw.export",
          type = "button",
          props = {
            label = a.export and "Close the report" or "Export loot report",
            variant = "primary",
            action = "report",
          },
        },
        { id = "aw.clear", type = "button", props = { label = "Clear +1s", action = "clearPlus", off = a.plusOff } },
      },
    },
  }
  if a.export then
    body[#body + 1] = { id = "aw.csv", type = "textbox", props = { value = a.export }, meta = { h = 52 } }
    body[#body + 1] = Kit.Label(
      "aw.csv.help",
      "Ctrl+A, Ctrl+C copies it: RCLootCouncil's CSV, for oxm.gg, a spreadsheet or your guild's site.",
      { h = 14 },
      { color = "dim", size = 11 }
    )
  end
  body[#body + 1] = {
    id = "aw.cols",
    type = "row",
    props = { gap = 10 },
    meta = { grow = 1 },
    children = {
      {
        id = "aw.list",
        type = "datatable",
        props = {
          cols = { { "When", 66 }, { "Item", 0 }, { "Player", 110 }, { "How", 150 }, { "", 70 } },
          rows = rows,
          empty = "No awards in this time.",
          wheel = "awardScroll",
        },
      },
      {
        id = "aw.plus",
        type = "datatable",
        props = {
          cols = { { "+1s", 0 }, { "", 30, "RIGHT" }, { "", 22 }, { "", 22 } },
          rows = plus,
          empty = "No +1s.",
        },
        meta = { w = 200 },
      },
    },
  }
  return body
end
