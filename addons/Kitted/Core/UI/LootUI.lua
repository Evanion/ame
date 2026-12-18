-- The loot windows as layout data (boards "Want", "Council", "Prices", "Log"). Pure: Game/LootWindow.lua builds the
-- states from the session, the log and the prices, and handles the actions.
--   LootUI.Want(w) -> tree        LootUI.Council(c) -> tree      (c.tab: "council" | "prices" | "log")
local _, ns = ...

local LootUI = {}
ns.LootUI = LootUI

LootUI.WANT_W = 680
LootUI.COUNCIL_W, LootUI.COUNCIL_H = 1040, 520
LootUI.TABS =
  { { id = "council", label = "Council" }, { id = "prices", label = "Prices" }, { id = "log", label = "Log" } }

local function text(id, t, meta, props)
  props = props or {}
  props.text = t or ""
  return { id = id, type = "text", props = props, meta = meta }
end

-- a cell of a table row: w px wide (grow when w is 0)
local function cell(id, t, w, color, justify)
  return text(id, t, w == 0 and { grow = 1 } or { w = w }, { color = color or "soft", justify = justify })
end

local function head(id, cols)
  local kids = {}
  for i, c in ipairs(cols) do
    kids[i] = cell(id .. ".h" .. i, c[1], c[2], "dim", c[3])
    kids[i].props.size = 11
  end
  return {
    id = id,
    type = "listrow",
    props = { line = "bottom", gap = 10, padX = 8 },
    meta = { h = 24 },
    children = kids,
  }
end

local function tableBox(id, header, rows, meta, wheel)
  local kids = { header }
  for _, r in ipairs(rows) do
    kids[#kids + 1] = r
  end
  return {
    id = id,
    type = "box",
    props = { fill = "panel", line = "line", wheel = wheel },
    meta = meta or { grow = 1 },
    children = kids,
  }
end

local function heading(id, t)
  return text(id, t, { h = 16 }, { color = "heading", bold = true })
end

-- ------------------------------------------------------------------------------------------------------ Want

-- w = { header, closes?, rows = { { n, id, sub, up, gp, answer? } }, foot }; up: the upgrade in loot points, nil
-- when Kitted cannot score the item
function LootUI.Want(w)
  local body = {
    {
      id = "want.head",
      type = "row",
      props = { gap = 10 },
      meta = { h = 16 },
      children = {
        text("want.head.l", w.header, { grow = 1 }, { color = "dim" }),
        text("want.head.r", w.closes and ("Closes in " .. ns.Kit.Color("text", w.closes)) or "Closed", { w = 120 }, {
          color = "dim",
          justify = "RIGHT",
        }),
      },
    },
  }
  for _, r in ipairs(w.rows) do
    local answer
    if r.answer then
      answer = {
        id = "want.a" .. r.n,
        type = "row",
        props = { gap = 4, align = "right" },
        meta = { w = 170 },
        children = {
          text(
            "want.a" .. r.n .. ".t",
            r.answer == "want" and "You want it \194\183" or "You passed \194\183",
            { grow = 1 },
            { color = r.answer == "want" and "accent" or "dim", justify = "RIGHT" }
          ),
          {
            id = "want.a" .. r.n .. ".c",
            type = "button",
            props = { label = "change", variant = "ghost", action = "wantChange", payload = r.n },
          },
        },
      }
    else
      answer = {
        id = "want.a" .. r.n,
        type = "row",
        props = { gap = 6, align = "right" },
        meta = { w = 170 },
        children = {
          {
            id = "want.a" .. r.n .. ".w",
            type = "button",
            props = { label = "Want", variant = "primary", action = "want", payload = r.n },
            meta = { w = 70 },
          },
          {
            id = "want.a" .. r.n .. ".p",
            type = "button",
            props = { label = "Pass", action = "pass", payload = r.n },
            meta = { w = 70 },
          },
        },
      }
    end
    body[#body + 1] = {
      id = "want.r" .. r.n,
      type = "box",
      props = { fill = "panel", line = "line", layout = "row", gap = 10, padX = 8, padY = 0 },
      meta = { h = 48 },
      children = {
        { id = "want.r" .. r.n .. ".i", type = "lootitem", props = { id = r.id, sub = r.sub }, meta = { grow = 1 } },
        text(
          "want.r" .. r.n .. ".up",
          r.up and (r.up > 0 and ("+" .. r.up) or tostring(r.up)) or "\226\128\148",
          { w = 44 },
          { color = r.up and r.up > 0 and "up" or "dim", justify = "RIGHT" }
        ),
        text("want.r" .. r.n .. ".gp", r.gp .. " GP", { w = 50 }, { color = "heading", justify = "RIGHT" }),
        answer,
      },
    }
  end
  body[#body + 1] = text("want.foot", w.foot, { h = 32 }, { color = "dim", wrap = true })
  return {
    id = "want",
    type = "column",
    children = {
      {
        id = "want.title",
        type = "titlebar",
        props = { title = "Kitted \194\183 Loot", action = "close" },
        meta = { h = 36 },
      },
      { id = "want.body", type = "column", props = { gap = 10, pad = 10 }, meta = { grow = 1 }, children = body },
    },
  }
end

-- WantHeight(rows) -> the window's height for this many items
function LootUI.WantHeight(rows)
  return 36 + 10 + 16 + rows * 58 + 10 + 32 + 10 + 2
end

-- ----------------------------------------------------------------------------------------------------- Trade

LootUI.TRADE_H = 40

-- TradeStrip(t) -> the strip under the game's trade window (board "Trade"); t = { id } the next item to put in
function LootUI.TradeStrip(t)
  return {
    id = "trade",
    type = "box",
    props = { fill = "bg", line = "frame", layout = "row", gap = 8, padX = 8 },
    children = {
      text("trade.l", "Next:", nil, { color = "dim" }),
      { id = "trade.item", type = "itemlink", props = { id = t.id }, meta = { grow = 1 } },
      {
        id = "trade.put",
        type = "button",
        props = { label = "Put it in", variant = "primary", action = "tradePut" },
        meta = { w = 80 },
      },
    },
  }
end

-- --------------------------------------------------------------------------------------------------- Council

-- c.left = { title, groups = { { boss, items = { { key, id, sub, picked } } } }, more? }
-- c.sel = { id, info } the picked item; c.rows = wanters; c.confirm = { id, player, color, gp, after, votes }
local COLS = {
  { "Player", 108 },
  { "Raid spec", 130 },
  { "Priority (EP / GP)", 112 },
  { "Upgrade", 54, "RIGHT" },
  { "Replaces", 0 },
  { "Checked", 80 },
  { "Votes", 104, "RIGHT" },
}

local function wanterRow(i, r, officer)
  local id = "c.w" .. i
  local replaces = r.replaces
      and { id = id .. ".rep", type = "itemlink", props = { id = r.replaces }, meta = { grow = 1 } }
    or cell(id .. ".rep", r.report and "nothing" or "\226\128\148", 0)
  local votes = {
    cell(id .. ".vn", r.votes > 0 and tostring(r.votes) or "\226\128\148", 0, r.votes > 0 and "text" or "dim", "RIGHT"),
  }
  if officer then
    votes[2] = {
      id = id .. ".vb",
      type = "button",
      props = {
        label = r.mine and "Your vote" or "Vote",
        variant = r.mine and "primary" or "normal",
        action = "vote",
        payload = r.player,
        tip = #r.voters > 0 and ("Votes: " .. table.concat(r.voters, ", ")) or nil,
      },
    }
  end
  return {
    id = id,
    type = "listrow",
    props = {
      line = "bottom",
      gap = 10,
      padX = 8,
      action = officer and "pickPlayer" or nil,
      payload = r.player,
      picked = r.picked,
    },
    meta = { h = 28 },
    children = {
      cell(id .. ".n", ns.Kit.Color(r.color, r.player), 108),
      cell(id .. ".s", r.spec, 130, "text"),
      cell(id .. ".p", r.priority, 112, "dim"),
      cell(id .. ".u", r.upgrade, 54, r.upgradeColor, "RIGHT"),
      replaces,
      cell(id .. ".c", r.checked, 80, r.checkedColor),
      { id = id .. ".v", type = "row", props = { gap = 6, align = "right" }, meta = { w = 104 }, children = votes },
    },
  }
end

local function councilBody(c)
  local left = { text("c.l.t", c.left.title, { h = 16 }, { color = "text" }) }
  for gi, g in ipairs(c.left.groups) do
    left[#left + 1] = text("c.l.b" .. gi, g.boss, { h = 16 }, { color = "dim", size = 11 })
    for _, it in ipairs(g.items) do
      left[#left + 1] = {
        id = "c.l.i." .. it.key,
        type = "lootitem",
        props = {
          id = it.id,
          sub = it.sub,
          icon = 24,
          boxed = true,
          picked = it.picked,
          action = "pickItem",
          payload = it.key,
        },
        meta = { h = 40 },
      }
    end
  end
  if c.left.more then
    left[#left + 1] = text("c.l.more", c.left.more, { h = 16 }, { color = "dim", size = 11 })
  end
  left[#left + 1] = { id = "c.l.gap", type = "column", meta = { grow = 1 } }
  if c.add then
    left[#left + 1] = {
      id = "c.l.add",
      type = "field",
      props = {
        value = c.add,
        placeholder = "Shift-click an item to add it",
        action = "addHeld",
        change = "addHeldText",
      },
      meta = { h = 24 },
    }
  end
  if c.closes then -- the loot master's open offer: the time left, and closing it early
    left[#left + 1] = {
      id = "c.l.close",
      type = "row",
      props = { gap = 6 },
      meta = { h = 24 },
      children = {
        text("c.l.close.t", "Answers close in " .. c.closes, { grow = 1 }, { color = "dim" }),
        { id = "c.l.close.b", type = "button", props = { label = "Close now", action = "closeNow" } },
      },
    }
  end
  if c.canOffer then
    left[#left + 1] = {
      id = "c.l.btns",
      type = "row",
      props = { gap = 6 },
      meta = { h = 24 },
      children = {
        {
          id = "c.l.offer",
          type = "button",
          props = {
            label = "Offer all to the raid",
            variant = "primary",
            action = "offer",
            off = c.offerOff,
            tip = c.offerTip,
          },
        },
        {
          id = "c.l.again",
          type = "button",
          props = { label = "Offer again", action = "offerAgain", off = c.againOff },
        },
      },
    }
  end
  local right
  if c.sel then
    local rows = {}
    for i, r in ipairs(c.rows) do
      rows[i] = wanterRow(i, r, c.officer)
    end
    if #rows == 0 then
      rows[1] = text("c.none", "Nobody wants it yet.", { h = 28 }, { color = "dim", indent = 8 })
    end
    right = {
      {
        id = "c.r.head",
        type = "row",
        props = { gap = 8 },
        meta = { h = 24 },
        children = {
          { id = "c.r.item", type = "itemlink", props = { id = c.sel.id } },
          text("c.r.info", c.sel.info, { grow = 1 }, { color = "dim" }),
        },
      },
      tableBox("c.r.table", head("c.r.th", COLS), rows),
    }
    if c.confirm then
      local k = c.confirm
      right[#right + 1] = {
        id = "c.r.confirm",
        type = "box",
        props = { fill = "panel", line = "accent", layout = "row", gap = 6, padX = 10 },
        meta = { h = 40 },
        children = {
          text("c.r.k1", "Give", nil, { color = "text" }),
          { id = "c.r.k2", type = "itemlink", props = { id = k.id } },
          text("c.r.k3", k.text, { grow = 1 }, { color = "text" }),
          {
            id = "c.r.award",
            type = "button",
            props = { label = "Award", variant = "primary", action = "award" },
            meta = { w = 80 },
          },
          {
            id = "c.r.cancel",
            type = "button",
            props = { label = "Cancel", action = "cancelPick" },
            meta = { w = 70 },
          },
        },
      }
    end
  else
    right = { text("c.r.empty", c.empty or "", { grow = 1 }, { color = "dim", wrap = true }) }
  end
  return {
    {
      id = "c.cols",
      type = "row",
      props = { gap = 10 },
      meta = { grow = 1 },
      children = {
        { id = "c.left", type = "column", props = { gap = 4 }, meta = { w = 250 }, children = left },
        { id = "c.right", type = "column", props = { gap = 8 }, meta = { grow = 1 }, children = right },
      },
    },
  }
end

-- p = { types = { { key, label, value } }, items = { { id, type, value } }, add, council = { label, options },
--       base, answer, countdown, note, canSave, officer }
local function pricesBody(p)
  local typeRows = {}
  for i, t in ipairs(p.types) do
    typeRows[i] = {
      id = "p.t." .. t.key,
      type = "listrow",
      props = { line = "bottom", gap = 10, padX = 8 },
      meta = { h = 28 },
      children = {
        cell("p.t." .. t.key .. ".l", t.label, 0, "text"),
        {
          id = "p.t." .. t.key .. ".v",
          type = "field",
          props = { value = t.value, action = "priceType", change = "priceType", payload = t.key, max = 4 },
          meta = { w = 60, h = 22 },
        },
      },
    }
  end
  local itemRows = {}
  for i, it in ipairs(p.items) do
    local id = "p.i." .. it.id
    itemRows[i] = {
      id = id,
      type = "listrow",
      props = { line = "bottom", gap = 10, padX = 8 },
      meta = { h = 28 },
      children = {
        { id = id .. ".n", type = "itemlink", props = { id = it.id }, meta = { grow = 1 } },
        cell(id .. ".t", it.type, 90, "dim"),
        {
          id = id .. ".v",
          type = "field",
          props = { value = it.value, action = "priceItem", change = "priceItem", payload = it.id, max = 4 },
          meta = { w = 60, h = 22 },
        },
        {
          id = id .. ".x",
          type = "button",
          props = {
            label = "\195\151",
            variant = "ghost",
            action = "priceRemove",
            payload = it.id,
            tip = "Back to its type's price",
          },
          meta = { w = 20 },
        },
      },
    }
  end
  if #itemRows == 0 then
    itemRows[1] = text(
      "p.i.none",
      "None: every item costs its type's price.",
      { h = 28 },
      { color = "dim", indent = 8 }
    )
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
            tableBox("p.types", head("p.th", { { "Type", 0 }, { "GP", 60, "RIGHT" } }), typeRows),
          },
        },
        {
          id = "p.right",
          type = "column",
          props = { gap = 6 },
          meta = { grow = 1 },
          children = {
            heading("p.rh", "Items with their own price"),
            tableBox(
              "p.items",
              head("p.ih", { { "Item", 0 }, { "", 90 }, { "GP", 60, "RIGHT" }, { "", 20 } }),
              itemRows
            ),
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
                text("p.council.l", "Loot council", nil, { color = "text" }),
                {
                  id = "p.council.d",
                  type = "dropdown",
                  props = { label = p.council.label, options = p.council.options, action = "councilRank", w = 170 },
                  meta = { w = 170 },
                },
                text("p.base.l", "Base GP", nil, { color = "dim" }),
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
                text("p.time.l", "Time to answer", nil, { color = "text" }),
                {
                  id = "p.answer",
                  type = "field",
                  props = { value = p.answer, action = "answerTime", change = "answerTime", max = 3 },
                  meta = { w = 40 },
                },
                text("p.time.s", "s", nil, { color = "dim" }),
                text("p.cd.l", "Countdown", nil, { color = "dim" }),
                {
                  id = "p.countdown",
                  type = "field",
                  props = { value = p.countdown, action = "countdownTime", change = "countdownTime", max = 2 },
                  meta = { w = 40 },
                },
                text("p.cd.s", "s, on everyone's screen", nil, { color = "dim" }),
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
        text("p.foot.t", p.note, { grow = 1 }, { color = "dim" }),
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

-- l = { ep, note, decay, standings = { { player, color, ep, gp, pr, spec = { label, options } } },
--       entries = { { id, when, by, what, itemId?, undone, canUndo } }, export? }
local function logBody(l)
  local stand = {}
  for i, s in ipairs(l.standings) do
    local id = "l.s" .. i
    stand[i] = {
      id = id,
      type = "listrow",
      props = { line = "bottom", gap = 10, padX = 8 },
      meta = { h = 28 },
      children = {
        cell(id .. ".n", ns.Kit.Color(s.color, s.player), 0),
        cell(id .. ".e", s.ep, 50, "soft", "RIGHT"),
        cell(id .. ".g", s.gp, 44, "soft", "RIGHT"),
        cell(id .. ".p", s.pr, 54, "text", "RIGHT"),
        {
          id = id .. ".d",
          type = "dropdown",
          props = { label = s.spec.label, options = s.spec.options, action = "specPick", w = 152 },
          meta = { w = 152 },
        },
      },
    }
  end
  if #stand == 0 then
    stand[1] = text("l.s.none", "No one has EP or GP yet.", { h = 28 }, { color = "dim", indent = 8 })
  end
  local rows = {}
  for i, e in ipairs(l.entries) do
    local id = "l.e." .. e.id
    local what = e.itemId
        and {
          id = id .. ".w",
          type = "row",
          props = { gap = 4 },
          meta = { grow = 1 },
          children = {
            { id = id .. ".wi", type = "itemlink", props = { id = e.itemId } },
            text(id .. ".wt", e.what, { grow = 1 }, { color = e.undone and "dim" or "text" }),
          },
        }
      or cell(id .. ".w", e.what, 0, e.undone and "dim" or "text")
    rows[i] = {
      id = id,
      type = "listrow",
      props = { line = "bottom", gap = 10, padX = 8 },
      meta = { h = 28 },
      children = {
        cell(id .. ".t", e.when, 66, "dim"),
        cell(id .. ".b", e.by, 80, "dim"),
        what,
        e.canUndo and {
          id = id .. ".u",
          type = "button",
          props = { label = "Undo", variant = "ghost", action = "undo", payload = e.id },
          meta = { w = 40 },
        } or cell(id .. ".u", "", 40),
      },
    }
  end
  if #rows == 0 then
    rows[1] = text("l.e.none", "Nothing yet.", { h = 28 }, { color = "dim", indent = 8 })
  end
  local logPart
  if l.export then
    logPart = {
      id = "l.export",
      type = "textbox",
      props = { value = l.export },
      meta = { grow = 1 },
    }
  else
    logPart = tableBox(
      "l.log",
      head("l.lh", { { "When", 66 }, { "Officer", 80 }, { "What", 0 }, { "", 40 } }),
      rows,
      nil,
      "logScroll"
    )
  end
  return {
    {
      id = "l.acts",
      type = "row",
      props = { gap = 8 },
      meta = { h = 24 },
      children = {
        text("l.ep.l", "EP to the raid", nil, { color = "text" }),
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
        text("l.decay.l", "Decay", nil, { color = "text" }),
        {
          id = "l.decay",
          type = "field",
          props = { value = l.decay, change = "decayAmount", max = 2 },
          meta = { w = 40 },
        },
        text("l.decay.pct", "%", nil, { color = "dim" }),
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
            heading("l.sh", "Standings"),
            tableBox(
              "l.stand",
              head("l.sth", {
                { "Player", 0 },
                { "EP", 50, "RIGHT" },
                { "GP", 44, "RIGHT" },
                { "Priority", 54, "RIGHT" },
                { "Raid spec", 152, "RIGHT" },
              }),
              stand,
              nil,
              "standScroll"
            ),
          },
        },
        {
          id = "l.right",
          type = "column",
          props = { gap = 6 },
          meta = { grow = 1 },
          children = { heading("l.lhd", l.export and "Export: paste it where you keep a copy" or "Log"), logPart },
        },
      },
    },
  }
end

function LootUI.Council(c)
  local body
  if c.tab == "prices" then
    body = pricesBody(c.prices)
  elseif c.tab == "log" then
    body = logBody(c.log)
  else
    body = councilBody(c)
  end
  return {
    id = "council",
    type = "column",
    children = {
      {
        id = "council.title",
        type = "titlebar",
        props = { title = "Kitted \194\183 Loot council", action = "close" },
        meta = { h = 36 },
      },
      {
        id = "council.tabs",
        type = "tabs",
        props = { tabs = LootUI.TABS, active = c.tab, action = "tab" },
        meta = { h = 28 },
      },
      {
        id = "council.body." .. c.tab,
        type = "column",
        props = { gap = 10, pad = 10 },
        meta = { grow = 1 },
        children = body,
      },
      {
        id = "council.status",
        type = "statusbar",
        props = { left = c.statusLeft, right = c.statusRight },
        meta = { h = 26 },
      },
    },
  }
end
