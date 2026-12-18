-- The loot windows as layout data. Pure: Game/LootWindow.lua builds the states from the session, the log and the
-- prices, and handles the actions. This file is the window around the tabs; each tab is its own screen file
-- (LootCouncil, LootPrices, LootLog, LootRolls, LootSoftRes, LootAwards), and the raiders' windows are in LootWant.
-- They are made of the shared pieces in Core/UI/Parts (datatable, itemlist, handout, itemhead, actionbar, ...).
--   LootUI.Council(c) -> tree
--   c.mode "council": c.tab "council" | "prices" | "log" | "awards"; c.mode "rolls": c.tab "rolls" | "sr" | "awards"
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

-- the tab's two columns: the items and their panel (250 px), and the picked item
function LootUI.TwoColumns(id, left, right)
  return {
    {
      id = id .. ".cols",
      type = "row",
      props = { gap = 10 },
      meta = { grow = 1 },
      children = {
        { id = id .. ".left", type = "column", props = { gap = 6 }, meta = { w = 250 }, children = left },
        { id = id .. ".right", type = "column", props = { gap = 8 }, meta = { grow = 1 }, children = right },
      },
    },
  }
end

local BODIES = {
  council = "CouncilBody",
  prices = "PricesBody",
  log = "LogBody",
  rolls = "RollsBody",
  sr = "SoftResBody",
  awards = "AwardsBody",
}
local STATE = { council = false, prices = "prices", log = "log", rolls = "rolls", sr = "sr", awards = "awards" }

function LootUI.Council(c)
  local tab = BODIES[c.tab] and c.tab or "council"
  local body = LootUI[BODIES[tab]](STATE[tab] and c[STATE[tab]] or c)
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
