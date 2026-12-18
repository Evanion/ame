-- The loot windows as layout data (boards "Want", "Council", "Prices", "Log"). Pure: Game/LootWindow.lua builds the
-- states from the session, the log and the prices, and handles the actions.
--   LootUI.Want(w) -> tree        LootUI.Council(c) -> tree
--   c.mode "council": c.tab "council" | "prices" | "log" | "awards"; c.mode "rolls" (boards "Rolls", "Soft reserves",
--   "Awards"): c.tab "rolls" | "sr" | "awards"
local _, ns = ...

local LootUI = {}
ns.LootUI = LootUI

LootUI.WANT_W = 680
LootUI.COUNCIL_W, LootUI.COUNCIL_H = 1040, 520
LootUI.TABS = {
  council = {
    { id = "council", label = "Council" },
    { id = "prices", label = "Prices" },
    { id = "log", label = "Log" },
    { id = "awards", label = "Awards" },
  },
  rolls = {
    { id = "rolls", label = "Rolls" },
    { id = "sr", label = "Soft reserves" },
    { id = "awards", label = "Awards" },
  },
}
LootUI.MODES = { { "council", "Loot council" }, { "rolls", "Rolls" } }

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

-- ----------------------------------------------------------------------------------------------------- RollFor

-- the raiders' roll popup (board "RollFor"): the item, the time left, Main spec, Off spec, Pass
LootUI.ROLLFOR_W, LootUI.ROLLFOR_H = 360, 190

-- f = { id, sub, left, share (0 to 1), note?, noteColor?, rolled?, off? }
function LootUI.RollFor(f)
  local buttons
  if f.rolled then
    buttons = text("rf.done", f.rolled, { h = 24 }, { color = "text" })
  else
    buttons = {
      id = "rf.btns",
      type = "row",
      props = { gap = 6 },
      meta = { h = 24 },
      children = {
        {
          id = "rf.ms",
          type = "button",
          props = { label = "Main spec", variant = "primary", action = "rollMS", off = f.off },
          meta = { w = 104 },
        },
        {
          id = "rf.os",
          type = "button",
          props = { label = "Off spec", action = "rollOS", off = f.off or f.tie },
          meta = { w = 104 },
        },
        {
          id = "rf.pass",
          type = "button",
          props = { label = "Pass", action = "rollPass", off = f.off },
          meta = { w = 104 },
        },
      },
    }
  end
  return {
    id = "rf",
    type = "column",
    children = {
      {
        id = "rf.title",
        type = "titlebar",
        props = { title = "Kitted \194\183 Roll", action = "close" },
        meta = { h = 36 },
      },
      {
        id = "rf.body",
        type = "column",
        props = { gap = 8, pad = 10 },
        meta = { grow = 1 },
        children = {
          {
            id = "rf.head",
            type = "row",
            props = { gap = 10 },
            meta = { h = 40 },
            children = {
              { id = "rf.item", type = "lootitem", props = { id = f.id, sub = f.sub, icon = 32 }, meta = { grow = 1 } },
              text("rf.left", f.left, { w = 40 }, { color = "text", justify = "RIGHT" }),
            },
          },
          { id = "rf.meter", type = "meter", props = { value = f.share }, meta = { h = 4 } },
          text("rf.note", f.note or "", { h = 16 }, { color = f.noteColor or "dim" }),
          buttons,
        },
      },
      {
        id = "rf.status",
        type = "statusbar",
        props = { left = f.tie and "Only the tied roll: /roll" or "Main spec: /roll \194\183 Off spec: /roll 99" },
        meta = { h = 26 },
      },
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

-- the end of the item list: where an Alt-clicked item goes
local function addSlot(id)
  return {
    id = id,
    type = "box",
    props = { fill = "bg", line = "controlLine", layout = "row", padX = 8 },
    meta = { h = 30 },
    children = {
      text(id .. ".t", "Alt-click an item in your bags or a boss's loot", { grow = 1 }, {
        color = "dim",
        size = 11,
        justify = "CENTER",
      }),
    },
  }
end

-- the loot master's controls under the item list, in one panel: its state or settings (rows), then the main
-- action across it, and the two lesser ones side by side under that; buttons = { label, action, off?, tip? }
local function handOut(id, rows, main, lesser)
  local kids = {}
  for _, r in ipairs(rows) do
    kids[#kids + 1] = r
  end
  if #rows > 0 then
    kids[#kids + 1] =
      { id = id .. ".rule", type = "box", props = { fill = "lineSoft", line = "lineSoft" }, meta = { h = 1 } }
  end
  kids[#kids + 1] = {
    id = id .. ".main",
    type = "button",
    props = { label = main.label, variant = "primary", action = main.action, off = main.off, tip = main.tip },
    meta = { h = 24 },
  }
  local two = {}
  for i, b in ipairs(lesser) do
    two[i] = {
      id = id .. ".b" .. i,
      type = "button",
      props = { label = b.label, action = b.action, off = b.off, tip = b.tip },
      meta = { grow = 1 },
    }
  end
  kids[#kids + 1] = { id = id .. ".two", type = "row", props = { gap = 6 }, meta = { h = 24 }, children = two }
  return {
    id = id,
    type = "box",
    props = { fill = "panel", line = "line", layout = "column", gap = 6, padX = 8, padY = 8 },
    meta = { h = 16 + 24 + 6 + 24 + #rows * 30 + (#rows > 0 and 7 or 0) + 2 },
    children = kids,
  }
end

local function join(a, b)
  local out = {}
  for _, v in ipairs(a) do
    out[#out + 1] = v
  end
  for _, v in ipairs(b) do
    out[#out + 1] = v
  end
  return out
end

-- the time left in the hand-out panel, and its bar: the council's answers, a roll
local function countdown(id, label, left, share)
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
          text(id .. ".l", label, { grow = 1 }, { color = "dim" }),
          text(id .. ".t", left, nil, { color = "text" }),
        },
      },
      { id = id .. ".meter", type = "meter", props = { value = share or 0 }, meta = { h = 4 } },
    },
  }
end

-- a labelled row in the hand-out panel
local function handRow(id, label, kids, h)
  local children = { text(id .. ".l", label, { grow = 1 }, { color = "dim" }) }
  for _, k in ipairs(kids) do
    children[#children + 1] = k
  end
  return { id = id, type = "row", props = { gap = 6, align = "center" }, meta = { h = h or 24 }, children = children }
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
  left[#left + 1] = addSlot("c.l.add")
  left[#left + 1] = { id = "c.l.gap", type = "column", meta = { grow = 1 } }
  if c.canOffer then
    local rows = {}
    if c.de then
      rows[1] = handRow("c.l.de", "Disenchanter", {
        {
          id = "c.l.de.f",
          type = "dropdown",
          props = {
            label = c.de.label,
            options = c.de.options,
            selected = c.de.selected,
            action = "disenchanter",
            w = 120,
          },
          meta = { w = 120 },
        },
      })
    end
    if c.closes then -- the loot master's open offer: the time left
      rows[#rows + 1] = countdown("c.l.state", "Answers close in", c.closes, c.closesShare)
    end
    left[#left + 1] = handOut(
      "c.l.hand",
      rows,
      { label = "Offer all to the raid", action = "offer", off = c.offerOff, tip = c.offerTip },
      {
        { label = "Offer again", action = "offerAgain", off = c.againOff },
        { label = "Close now", action = "closeNow", off = not c.closes },
      }
    )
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
          c.officer and {
            id = "c.r.de",
            type = "button",
            props = { label = "Disenchant", action = "disenchant", off = c.deOff ~= false, tip = c.deTip },
          } or nil,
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

-- ----------------------------------------------------------------------------------------------- loot by rolls

-- the left column of the Rolls tab, as the council's: items by boss, then the roll's tools
-- r = { left = { title, groups, more? }, time, canStart, startLabel, startOff, closeOff, againOff, sel? = { id, info },
--       rows = { { player, color, sr, roll, plus, note, dim, picked } }, confirm? = { id, text }, empty? }
local ROLL_COLS = { { "Player", 130 }, { "Reserve", 70 }, { "Roll", 90 }, { "+1", 40, "RIGHT" }, { "", 0 } }

function LootUI.RollsBody(r)
  local left = { text("r.l.t", r.left.title, { h = 16 }, { color = "text" }) }
  for gi, g in ipairs(r.left.groups) do
    left[#left + 1] = text("r.l.b" .. gi, g.boss, { h = 16 }, { color = "dim", size = 11 })
    for _, it in ipairs(g.items) do
      left[#left + 1] = {
        id = "r.l.i." .. it.key,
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
  if r.left.more then
    left[#left + 1] = text("r.l.more", r.left.more, { h = 16 }, { color = "dim", size = 11 })
  end
  left[#left + 1] = addSlot("r.l.add")
  left[#left + 1] = { id = "r.l.gap", type = "column", meta = { grow = 1 } }
  local hand = {}
  if r.closes then -- a roll open: its time left
    hand[1] = countdown("r.l.state", "Rolls close in", r.closes, r.closesShare)
  end
  left[#left + 1] = handOut(
    "r.l.hand",
    join(hand, {
      handRow("r.l.time", "Roll time", {
        {
          id = "r.l.time.f",
          type = "field",
          props = { value = r.time, change = "rollTime", max = 3 },
          meta = { w = 40 },
        },
        text("r.l.time.s", "s", nil, { color = "dim" }),
      }),
      handRow("r.l.de", "Disenchanter", {
        {
          id = "r.l.de.f",
          type = "dropdown",
          props = {
            label = r.de.label,
            options = r.de.options,
            selected = r.de.selected,
            action = "disenchanter",
            w = 120,
          },
          meta = { w = 120 },
        },
      }),
    }),
    { label = "Roll", action = "startRoll", off = r.startOff, tip = r.startTip },
    {
      { label = "Roll again", action = "rollAgain", off = r.againOff },
      { label = "Close now", action = "closeRoll", off = r.closeOff },
    }
  )
  local right
  if r.sel then
    local rows = {}
    for i, row in ipairs(r.rows) do
      local id = "r.w" .. i
      rows[i] = {
        id = id,
        type = "listrow",
        props = {
          line = "bottom",
          gap = 10,
          padX = 8,
          action = "pickRoller",
          payload = row.player,
          picked = row.picked,
        },
        meta = { h = 28 },
        children = {
          cell(id .. ".n", ns.Kit.Color(row.dim and "dim" or row.color, row.player), 130),
          cell(id .. ".s", row.sr and "SR" or "\226\128\148", 70, row.sr and "text" or "dim"),
          cell(id .. ".r", row.roll, 90, row.dim and "dim" or "text"),
          cell(id .. ".p", tostring(row.plus), 40, row.plus > 0 and "text" or "dim", "RIGHT"),
          cell(id .. ".x", row.note or "", 0, "dim"),
        },
      }
    end
    if #rows == 0 then
      rows[1] = text("r.none", r.none or "Nobody has rolled.", { h = 28 }, { color = "dim", indent = 8 })
    end
    right = {
      {
        id = "r.r.head",
        type = "row",
        props = { gap = 8 },
        meta = { h = 24 },
        children = {
          { id = "r.r.item", type = "itemlink", props = { id = r.sel.id } },
          text("r.r.info", r.sel.info, { grow = 1 }, { color = "dim" }),
          {
            id = "r.r.open",
            type = "button",
            props = { label = "Open to all", action = "openToAll", off = r.openOff ~= false, tip = r.openTip },
          },
          {
            id = "r.r.give",
            type = "dropdown",
            props = { label = "Give to", options = r.give.options, action = "giveTo", w = 90 },
            meta = { w = 90 },
          },
          {
            id = "r.r.de",
            type = "button",
            props = { label = "Disenchant", action = "disenchant", off = r.deOff, tip = r.deTip },
          },
        },
      },
      tableBox("r.r.table", head("r.r.th", ROLL_COLS), rows),
    }
    if r.tie and not r.confirm then
      right[#right + 1] = {
        id = "r.r.tie",
        type = "box",
        props = { fill = "panel", line = "accent", layout = "row", gap = 6, padX = 10 },
        meta = { h = 40 },
        children = {
          text("r.r.t1", r.tie.text, nil, { color = "text" }),
          text("r.r.t2", "Click one to award it, or let only them roll again.", { grow = 1 }, { color = "dim" }),
          {
            id = "r.r.tieroll",
            type = "button",
            props = { label = "Roll off the tie", variant = "primary", action = "rollOffTie" },
          },
        },
      }
    end
    if r.confirm then
      right[#right + 1] = {
        id = "r.r.confirm",
        type = "box",
        props = { fill = "panel", line = "accent", layout = "row", gap = 6, padX = 10 },
        meta = { h = 40 },
        children = {
          text("r.r.k1", "Give", nil, { color = "text" }),
          { id = "r.r.k2", type = "itemlink", props = { id = r.confirm.id } },
          text("r.r.k3", r.confirm.text, { grow = 1 }, { color = "text" }),
          {
            id = "r.r.award",
            type = "button",
            props = { label = "Award", variant = "primary", action = "awardRoll" },
            meta = { w = 80 },
          },
          {
            id = "r.r.cancel",
            type = "button",
            props = { label = "Cancel", action = "cancelPick" },
            meta = { w = 70 },
          },
        },
      }
    end
  else
    right = { text("r.r.empty", r.empty or "", { grow = 1 }, { color = "dim", wrap = true }) }
  end
  return {
    {
      id = "r.cols",
      type = "row",
      props = { gap = 10 },
      meta = { grow = 1 },
      children = {
        { id = "r.left", type = "column", props = { gap = 4 }, meta = { w = 250 }, children = left },
        { id = "r.right", type = "column", props = { gap = 8 }, meta = { grow = 1 }, children = right },
      },
    },
  }
end

-- s = { url, text, note, rows = { { id, boss, who } }, remindOff }
function LootUI.SoftResBody(s)
  local rows = {}
  for i, r in ipairs(s.rows) do
    local id = "sr.r" .. i
    rows[i] = {
      id = id,
      type = "listrow",
      props = { line = "bottom", gap = 10, padX = 8 },
      meta = { h = 28 },
      children = {
        { id = id .. ".i", type = "itemlink", props = { id = r.id }, meta = { grow = 1 } },
        cell(id .. ".b", r.boss or "", 150, "dim"),
        cell(id .. ".w", r.who, 260, "text"),
      },
    }
  end
  if #rows == 0 then
    rows[1] = text("sr.none", "No soft reserves yet.", { h = 28 }, { color = "dim", indent = 8 })
  end
  return {
    {
      id = "sr.page",
      type = "row",
      props = { gap = 8, align = "center" },
      meta = { h = 24 },
      children = {
        text("sr.page.l", "Page", nil, { color = "text" }),
        text("sr.page.v", s.url or "\226\128\148", { grow = 1 }, { color = s.url and "soft" or "dim" }),
        {
          id = "sr.remind",
          type = "button",
          props = { label = "Post missing SRs", action = "remindSR", off = s.remindOff },
        },
      },
    },
    text(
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
        text("sr.note", s.note or "", { grow = 1 }, { color = "dim" }),
        { id = "sr.import", type = "button", props = { label = "Import", variant = "primary", action = "importSR" } },
        { id = "sr.clear", type = "button", props = { label = "Clear", action = "clearSR" } },
      },
    },
    tableBox(
      "sr.table",
      head("sr.th", { { "Item", 0 }, { "Drops from", 150 }, { "Reserved by", 260 } }),
      rows,
      nil,
      "srScroll"
    ),
  }
end

-- a = { range, export?, rows = { { n, when, id, who, how, undone } }, plus = { { who, n } }, plusOff }
LootUI.RANGES = { { "tonight", "Tonight" }, { "week", "7 days" }, { "all", "All" } }

function LootUI.AwardsBody(a)
  local rows = {}
  for i, r in ipairs(a.rows) do
    local id = "aw.r" .. i
    rows[i] = {
      id = id,
      type = "listrow",
      props = { line = "bottom", gap = 10, padX = 8 },
      meta = { h = 28 },
      children = {
        cell(id .. ".t", r.when, 66, "dim"),
        { id = id .. ".i", type = "itemlink", props = { id = r.id }, meta = { grow = 1 } },
        cell(id .. ".p", r.who, 110, r.undone and "dim" or "soft"),
        cell(id .. ".h", r.undone and "taken back" or r.how, 150, r.undone and "dim" or "soft"),
        r.undone and cell(id .. ".u", "", 70) or {
          id = id .. ".u",
          type = "button",
          props = { label = "Take back", variant = "ghost", action = "takeBack", payload = r.n },
          meta = { w = 70 },
        },
      },
    }
  end
  if #rows == 0 then
    rows[1] = text("aw.none", "No awards in this time.", { h = 28 }, { color = "dim", indent = 8 })
  end
  local plus = {}
  for i, p in ipairs(a.plus) do
    plus[i] = {
      id = "aw.p" .. i,
      type = "listrow",
      props = { line = "bottom", gap = 10, padX = 8 },
      meta = { h = 28 },
      children = {
        cell("aw.p" .. i .. ".n", p.who, 0),
        cell("aw.p" .. i .. ".v", "+" .. p.n, 30, p.n > 0 and "text" or "dim", "RIGHT"),
        {
          id = "aw.p" .. i .. ".d",
          type = "button",
          props = { label = "-", action = "plusDown", payload = p.name, off = p.n == 0 },
          meta = { w = 22, h = 20 },
        },
        {
          id = "aw.p" .. i .. ".u",
          type = "button",
          props = { label = "+", action = "plusUp", payload = p.name },
          meta = { w = 22, h = 20 },
        },
      },
    }
  end
  if #plus == 0 then
    plus[1] = text("aw.p.none", "No +1s.", { h = 28 }, { color = "dim", indent = 8 })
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
    body[#body + 1] = text(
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
      tableBox(
        "aw.list",
        head("aw.th", { { "When", 66 }, { "Item", 0 }, { "Player", 110 }, { "How", 150 }, { "", 70 } }),
        rows,
        { grow = 1 },
        "awardScroll"
      ),
      tableBox("aw.plus", head("aw.ph", { { "+1s", 0 }, { "", 30 }, { "", 54 } }), plus, { w = 200 }),
    },
  }
  return body
end

function LootUI.Council(c)
  local body
  if c.tab == "prices" then
    body = pricesBody(c.prices)
  elseif c.tab == "log" then
    body = logBody(c.log)
  elseif c.tab == "rolls" then
    body = LootUI.RollsBody(c.rolls)
  elseif c.tab == "sr" then
    body = LootUI.SoftResBody(c.sr)
  elseif c.tab == "awards" then
    body = LootUI.AwardsBody(c.awards)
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
        props = { title = "Kitted \194\183 Loot", action = "close" },
        meta = { h = 36 },
      },
      {
        id = "council.tabs",
        type = "tabs",
        props = {
          tabs = LootUI.TABS[c.mode or "council"],
          active = c.tab,
          action = "tab",
          toggle = { label = "Loot by", options = LootUI.MODES, selected = c.mode or "council", action = "mode" },
        },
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
