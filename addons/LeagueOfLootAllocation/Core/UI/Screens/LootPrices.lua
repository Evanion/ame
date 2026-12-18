-- The Prices tab (board "Prices"): GP by item type, items with their own price, the council's rank, base GP and the
-- time to answer.
--   p = { types = { { key, label, value } }, items = { { id, type, value } }, add, council = { label, options },
--         base, answer, countdown, note, canSave }
local _, ns = ...

local LootUI, Kit = ns.LootUI, ns.Kit

local function heading(id, t)
  return Kit.Label(id, t, { h = 16 }, { color = "heading", bold = true })
end

function LootUI.PricesBody(p)
  local types = {}
  for i, t in ipairs(p.types) do
    types[i] = {
      cells = {
        { text = t.label, color = "text" },
        { field = { value = t.value, action = "priceType", change = "priceType", payload = t.key, max = 4 } },
      },
    }
  end
  local items = {}
  for i, it in ipairs(p.items) do
    items[i] = {
      cells = {
        { item = it.id },
        { text = it.type, color = "dim" },
        { field = { value = it.value, action = "priceItem", change = "priceItem", payload = it.id, max = 4 } },
        {
          button = {
            label = "\195\151",
            variant = "ghost",
            action = "priceRemove",
            payload = it.id,
            tip = "Back to its type's price",
          },
        },
      },
    }
  end
  return {
    {
      id = "p.cols",
      type = "row",
      props = { gap = 10 },
      meta = { grow = 1 },
      children = {
        {
          id = "p.left",
          type = "column",
          props = { gap = 6 },
          meta = { grow = 1 },
          children = {
            heading("p.lh", "By item type"),
            {
              id = "p.types",
              type = "datatable",
              props = { cols = { { "Type", 0 }, { "GP", 60, "RIGHT" } }, rows = types },
            },
          },
        },
        {
          id = "p.right",
          type = "column",
          props = { gap = 6 },
          meta = { grow = 1 },
          children = {
            heading("p.rh", "Items with their own price"),
            {
              id = "p.items",
              type = "datatable",
              props = {
                cols = { { "Item", 0 }, { "", 90 }, { "GP", 60, "RIGHT" }, { "", 20 } },
                rows = items,
                empty = "None: every item costs its type's price.",
              },
            },
            {
              id = "p.add",
              type = "row",
              props = { gap = 6 },
              meta = { h = 24 },
              children = {
                {
                  id = "p.add.f",
                  type = "field",
                  props = {
                    value = p.add,
                    placeholder = "Shift-click an item",
                    action = "priceAddText",
                    change = "priceAddText",
                  },
                  meta = { grow = 1 },
                },
                { id = "p.add.b", type = "button", props = { label = "Add", action = "priceAdd" } },
              },
            },
            {
              id = "p.council",
              type = "row",
              props = { gap = 8 },
              meta = { h = 24 },
              children = {
                Kit.Label("p.council.l", "Loot council", nil, { color = "text" }),
                {
                  id = "p.council.d",
                  type = "dropdown",
                  props = { label = p.council.label, options = p.council.options, action = "councilRank", w = 170 },
                  meta = { w = 170 },
                },
                Kit.Label("p.base.l", "Base GP", nil, { color = "dim" }),
                {
                  id = "p.base",
                  type = "field",
                  props = { value = p.base, action = "baseGP", change = "baseGP", max = 4 },
                  meta = { w = 50 },
                },
              },
            },
            {
              id = "p.time",
              type = "row",
              props = { gap = 8 },
              meta = { h = 24 },
              children = {
                Kit.Label("p.time.l", "Time to answer", nil, { color = "text" }),
                {
                  id = "p.answer",
                  type = "field",
                  props = { value = p.answer, action = "answerTime", change = "answerTime", max = 3 },
                  meta = { w = 40 },
                },
                Kit.Label("p.time.s", "s", nil, { color = "dim" }),
                Kit.Label("p.cd.l", "Countdown", nil, { color = "dim" }),
                {
                  id = "p.countdown",
                  type = "field",
                  props = { value = p.countdown, action = "countdownTime", change = "countdownTime", max = 2 },
                  meta = { w = 40 },
                },
                Kit.Label("p.cd.s", "s, on everyone's screen", nil, { color = "dim" }),
              },
            },
          },
        },
      },
    },
    {
      id = "p.foot",
      type = "row",
      props = { gap = 10 },
      meta = { h = 24 },
      children = {
        Kit.Label("p.foot.t", p.note, { grow = 1 }, { color = "dim" }),
        {
          id = "p.save",
          type = "button",
          props = { label = "Save", variant = "primary", action = "priceSave", off = not p.canSave },
          meta = { w = 80 },
        },
      },
    },
  }
end
