-- The Soft reserves tab (board "Soft reserves"): the softres.it page, the paste box, and who reserved what.
--   s = { url, text, note, rows = { { id, boss, who } }, remindOff }
local _, ns = ...

local LootUI, Kit = ns.LootUI, ns.Kit

function LootUI.SoftResBody(s)
  local rows = {}
  for i, r in ipairs(s.rows) do
    rows[i] = { cells = { { item = r.id }, { text = r.boss or "", color = "dim" }, { text = r.who, color = "text" } } }
  end
  return {
    {
      id = "sr.page",
      type = "row",
      props = { gap = 8, align = "center" },
      meta = { h = 24 },
      children = {
        Kit.Label("sr.page.l", "Page", nil, { color = "text" }),
        Kit.Label("sr.page.v", s.url or "\226\128\148", { grow = 1 }, { color = s.url and "soft" or "dim" }),
        {
          id = "sr.remind",
          type = "button",
          props = { label = "Post missing SRs", action = "remindSR", off = s.remindOff },
        },
      },
    },
    Kit.Label(
      "sr.help",
      "Paste the soft reserves from softres.it: its Gargul export, or its CSV. A new paste replaces the old.",
      { h = 16 },
      { color = "soft" }
    ),
    {
      id = "sr.text",
      type = "textbox",
      props = { value = s.text, placeholder = "( softres.it, Gargul export: eNpt... )", change = "srText" },
      meta = { h = 64 },
    },
    {
      id = "sr.foot",
      type = "row",
      props = { gap = 8, align = "center" },
      meta = { h = 24 },
      children = {
        Kit.Label("sr.note", s.note or "", { grow = 1 }, { color = "dim" }),
        { id = "sr.import", type = "button", props = { label = "Import", variant = "primary", action = "importSR" } },
        { id = "sr.clear", type = "button", props = { label = "Clear", action = "clearSR" } },
      },
    },
    {
      id = "sr.table",
      type = "datatable",
      props = {
        cols = { { "Item", 0 }, { "Drops from", 150 }, { "Reserved by", 260 } },
        rows = rows,
        empty = "No soft reserves yet.",
        wheel = "srScroll",
      },
    },
  }
end
