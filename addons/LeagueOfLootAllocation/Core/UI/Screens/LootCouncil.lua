-- The Council tab (board "Council"): the items to hand out on the left with the loot master's panel under them; on
-- the right, the picked item's wanters, their priority, upgrade and the officers' votes, then the award bar.
--   c.left = { title, groups, more? }  c.sel = { id, info }  c.rows = wanters  c.confirm = { id, text }
local _, ns = ...

local LootUI, Kit = ns.LootUI, ns.Kit

local COLS = {
  { "Player", 108 },
  { "Raid spec", 130 },
  { "Priority (EP / GP)", 112 },
  { "Upgrade", 54, "RIGHT" },
  { "Replaces", 0 },
  { "Checked", 80 },
  { "Votes", 104, "RIGHT" },
}

local function wanterRow(r, officer)
  local votes = {
    {
      text = r.votes > 0 and tostring(r.votes) or "\226\128\148",
      color = r.votes > 0 and "text" or "dim",
      justify = "RIGHT",
    },
  }
  if officer then
    votes[2] = {
      button = {
        label = r.mine and "Your vote" or "Vote",
        variant = r.mine and "primary" or "normal",
        action = "vote",
        payload = r.player,
        tip = #r.voters > 0 and ("Votes: " .. table.concat(r.voters, ", ")) or nil,
      },
    }
  end
  return {
    action = officer and "pickPlayer" or nil,
    payload = r.player,
    picked = r.picked,
    cells = {
      Kit.Color(r.color, r.player),
      { text = r.spec, color = "text" },
      { text = r.priority, color = "dim" },
      { text = r.upgrade, color = r.upgradeColor },
      r.replaces and { item = r.replaces } or (r.report and "nothing" or "\226\128\148"),
      { text = r.checked, color = r.checkedColor },
      { parts = votes },
    },
  }
end

function LootUI.CouncilBody(c)
  local left = { { id = "c.items", type = "itemlist", props = c.left } }
  if c.canOffer then
    local rows = {}
    if c.de then
      rows[#rows + 1] = {
        label = "Disenchanter for raid loot",
        wide = true,
        dropdown = { label = c.de.label, options = c.de.options, selected = c.de.selected, action = "disenchanter" },
      }
    end
    if c.closes then -- the loot master's open offer: the time left
      rows[#rows + 1] = { countdown = { label = "Answers close in", left = c.closes, share = c.closesShare } }
    end
    left[#left + 1] = {
      id = "c.hand",
      type = "handout",
      props = {
        rows = rows,
        main = { label = "Offer all to the raid", action = "offer", off = c.offerOff, tip = c.offerTip },
        lesser = {
          { label = "Offer again", action = "offerAgain", off = c.againOff },
          { label = "Close now", action = "closeNow", off = not c.closes },
        },
      },
    }
  end
  local right
  if c.sel then
    local rows = {}
    for i, r in ipairs(c.rows) do
      rows[i] = wanterRow(r, c.officer)
    end
    right = {
      {
        id = "c.head",
        type = "itemhead",
        props = {
          id = c.sel.id,
          info = c.sel.info,
          tools = c.officer
              and {
                { button = { label = "Disenchant", action = "disenchant", off = c.deOff ~= false, tip = c.deTip } },
              }
            or nil,
        },
      },
      { id = "c.table", type = "datatable", props = { cols = COLS, rows = rows, empty = "Nobody wants it yet." } },
    }
    if c.confirm then
      right[#right + 1] = {
        id = "c.confirm",
        type = "actionbar",
        props = {
          lead = "Give",
          item = c.confirm.id,
          text = c.confirm.text,
          buttons = {
            { label = "Award", variant = "primary", action = "award", w = 80 },
            { label = "Cancel", action = "cancelPick", w = 70 },
          },
        },
      }
    end
  else
    right = { Kit.Label("c.empty", c.empty or "", { grow = 1 }, { color = "dim", wrap = true }) }
  end
  return LootUI.TwoColumns("c", left, right)
end
