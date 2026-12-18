-- The Rolls tab (board "Rolls"): the items to hand out on the left with the roll's panel under them; on the right,
-- the picked item's rolls in order, a tie's bar or the award bar.
--   r = { left, time, de, closes?, closesShare?, again, startOff, startTip, closeOff, sel? = { id, info },
--         rows = { { player, color, sr, roll, plus, note, dim, picked } }, tie?, confirm? = { id, text }, empty?,
--         give = { options }, openOff, openTip, deOff, deTip }
local _, ns = ...

local LootUI, Kit = ns.LootUI, ns.Kit

local COLS = { { "Player", 130 }, { "Reserve", 70 }, { "Roll", 90 }, { "+1", 40, "RIGHT" }, { "", 0 } }

function LootUI.RollsBody(r)
  -- the panel's rows in the council's order: who disenchants, then the settings, then the time left
  local rows = {
    {
      label = "Disenchanter for raid loot",
      wide = true,
      dropdown = { label = r.de.label, options = r.de.options, selected = r.de.selected, action = "disenchanter" },
      button = { label = "Disenchant", action = "disenchant", off = r.deOff, tip = r.deTip },
    },
    { label = "Roll time", field = { value = r.time, change = "rollTime", max = 3, suffix = "s" } },
  }
  if r.closes then -- a roll open: its time left
    rows[#rows + 1] = { countdown = { label = "Rolls close in", left = r.closes, share = r.closesShare } }
  end
  local left = {
    { id = "r.items", type = "itemlist", props = r.left },
    {
      id = "r.hand",
      type = "handout",
      props = {
        rows = rows,
        main = {
          label = r.again and "Roll again" or "Roll",
          variant = r.again and "normal" or "primary",
          action = "startRoll",
          off = r.startOff,
          tip = r.startTip,
        },
        lesser = { { label = "Close now", action = "closeRoll", off = r.closeOff } },
      },
    },
  }
  local right
  if r.sel then
    local list = {}
    for i, row in ipairs(r.rows) do
      list[i] = {
        action = "pickRoller",
        payload = row.player,
        picked = row.picked,
        cells = {
          Kit.Color(row.dim and "dim" or row.color, row.player),
          { text = row.sr and "SR" or "\226\128\148", color = row.sr and "text" or "dim" },
          { text = row.roll, color = row.dim and "dim" or "text" },
          { text = tostring(row.plus), color = row.plus > 0 and "text" or "dim" },
          { text = row.note or "", color = "dim" },
        },
      }
    end
    right = {
      {
        id = "r.head",
        type = "itemhead",
        props = {
          id = r.sel.id,
          info = r.sel.info,
          tools = {
            { button = { label = "Open to all", action = "openToAll", off = r.openOff ~= false, tip = r.openTip } },
            { dropdown = { label = "Give to", options = r.give.options, action = "giveTo" }, w = 90 },
          },
        },
      },
      {
        id = "r.table",
        type = "datatable",
        props = { cols = COLS, rows = list, empty = r.none or "Nobody has rolled." },
      },
    }
    if r.tie and not r.confirm then
      right[#right + 1] = {
        id = "r.tie",
        type = "actionbar",
        props = {
          text = r.tie.text,
          note = "Click one to award it, or let only them roll again.",
          buttons = { { label = "Roll off the tie", variant = "primary", action = "rollOffTie" } },
        },
      }
    end
    if r.confirm then
      right[#right + 1] = {
        id = "r.confirm",
        type = "actionbar",
        props = {
          lead = "Give",
          item = r.confirm.id,
          text = r.confirm.text,
          buttons = {
            { label = "Award", variant = "primary", action = "awardRoll", w = 80 },
            { label = "Cancel", action = "cancelPick", w = 70 },
          },
        },
      }
    end
  else
    right = { Kit.Label("r.empty", r.empty or "", { grow = 1 }, { color = "dim", wrap = true }) }
  end
  return LootUI.TwoColumns("r", left, right)
end
