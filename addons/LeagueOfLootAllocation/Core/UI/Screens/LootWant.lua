-- The raiders' windows (boards "Want", "RollFor", "Trade"): answering an offer, rolling, and the strip under the
-- game's trade window.
local _, ns = ...

local LootUI = ns.LootUI
local text = ns.Kit.Label

-- ------------------------------------------------------------------------------------------------------ Want

-- w = { header, closes?, rows = { { n, id, sub, up, gp, answer? } }, foot }; up: the upgrade in loot points, nil
-- when LOLA cannot score the item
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
        props = { title = "LOLA \194\183 Loot", action = "close" },
        meta = { h = 36 },
      },
      { id = "want.body", type = "column", props = { gap = 10, pad = 10 }, meta = { grow = 1 }, children = body },
    },
  }
end

-- ----------------------------------------------------------------------------------------------------- RollFor

-- the raiders' roll popup (board "RollFor"): the item, the time left, Main spec, Off spec, Pass
LootUI.ROLLFOR_W, LootUI.ROLLFOR_H = 360, 190

local PER_ROW = 3

-- RollForHeight(buttons?) -> the popup's height: Gargul's buttons and Pass, three to a row
function LootUI.RollForHeight(buttons)
  local rows = buttons and math.ceil((#buttons + 1) / PER_ROW) or 1
  return LootUI.ROLLFOR_H + (rows > 1 and 10 + (rows - 1) * 32 or 0)
end

local function rollButtons(f)
  local list = {}
  if f.buttons then
    for i, b in ipairs(f.buttons) do
      list[i] = { label = b.label, variant = i == 1 and "primary" or nil, action = "rollAs", payload = i, off = f.off }
    end
  else
    list[1] = { label = "Main spec", variant = "primary", action = "rollMS", off = f.off }
    list[2] = { label = "Off spec", action = "rollOS", off = f.off or f.tie }
  end
  list[#list + 1] = { label = "Pass", action = "rollPass", off = f.off }
  local rows = {}
  for i, props in ipairs(list) do
    local n = math.ceil(i / PER_ROW)
    rows[n] = rows[n] or { id = "rf.btns" .. n, type = "row", props = { gap = 6 }, meta = { h = 24 }, children = {} }
    table.insert(rows[n].children, { id = "rf.b" .. i, type = "button", props = props, meta = { w = 104 } })
  end
  return rows
end

-- how to roll by hand, under the buttons: Gargul's loot master picks the rolls, so up to three are spelled out
local function rollHelp(f)
  if f.tie then
    return "Only the tied roll: /roll"
  elseif not f.buttons then
    return "Main spec: /roll \194\183 Off spec: /roll 99"
  elseif #f.buttons > 3 then
    return "The buttons roll for you"
  end
  local out = {}
  for i, b in ipairs(f.buttons) do
    local range = b.lo ~= 1 and (" " .. b.lo .. "-" .. b.hi) or (b.hi ~= 100 and (" " .. b.hi) or "")
    out[i] = b.label .. ": /roll" .. range
  end
  return table.concat(out, " \194\183 ")
end

-- f = { id, sub, left, share (0 to 1), note?, noteColor?, rolled?, off?, buttons? = { { label, lo, hi } } (Gargul's) }
function LootUI.RollFor(f)
  local body = {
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
  }
  if f.rolled then
    body[#body + 1] = text("rf.done", f.rolled, { h = 24 }, { color = "text" })
  else
    for _, row in ipairs(rollButtons(f)) do
      body[#body + 1] = row
    end
  end
  return {
    id = "rf",
    type = "column",
    children = {
      {
        id = "rf.title",
        type = "titlebar",
        props = { title = "LOLA \194\183 Roll", action = "close" },
        meta = { h = 36 },
      },
      {
        id = "rf.body",
        type = "column",
        props = { gap = 8, pad = 10 },
        meta = { grow = 1 },
        children = body,
      },
      {
        id = "rf.status",
        type = "statusbar",
        props = { left = rollHelp(f) },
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
