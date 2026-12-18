-- The Settings tab (board "Settings"): two columns of groups, each a heading over checks with a dim note. Pure.
--   SettingsTab.Tree(get) -> the body's nodes; get(key) -> on?
local _, ns = ...

local SettingsTab = {}
ns.SettingsTab = SettingsTab

SettingsTab.GROUPS = {
  {
    {
      "Tooltips",
      {
        { "itemTips", "LOLA's lines in item tooltips", "Score, the change for each set, effects, best in slot." },
        { "playerTips", "GearScore in player tooltips", "Not while another GearScore addon is installed." },
      },
    },
    {
      "Upgrade arrows",
      {
        { "bagArrows", "In your bags", "The game's bags, or Baganator's." },
        { "shopArrows", "At vendors, in loot and the auction house" },
      },
    },
    {
      "Group loot",
      {
        {
          "rollCards",
          "Roll cards instead of the game's roll frames",
          "Off: your group gets no Off spec or Disenchant either.",
        },
      },
    },
    {
      "Caps",
      {
        {
          "capsSheet",
          "Under your character window",
          "Hit, expertise and defense. Not for healers.",
        },
      },
    },
  },
  {
    {
      "GearScore",
      {
        { "gsLines", "Under your character and in the inspect window" },
        { "plates", "On nameplates", "Players LOLA has read: your group, and players you hover." },
        {
          "inspect",
          "Inspect your group to read their GearScore",
          "One player at a time, out of combat.",
        },
      },
    },
    {
      "Raid loot",
      {
        {
          "lootAltClick",
          "Alt-click an item in your bags to add it to the loot",
          "Leader, assistant, loot master or the council.",
        },
        { "lootChat", "Awards, trades and take-backs in raid chat", "Rolls and offers are always said." },
        {
          "lootPost",
          "Post the loot in raid chat when you loot a boss",
          "In rolls mode: each item, and who reserved it.",
        },
        { "lootGargul", "Roll together with Gargul", "Your rolls open its window, and its rolls open LOLA's." },
      },
    },
    {
      "Minimap",
      { { "minimap", "Minimap button", "Click: LOLA. Right-click: settings. Hover: GearScore." } },
    },
  },
}

local function group(g, get)
  local h = 20 + 16 -- the padding, the heading
  local kids = {
    { id = "set." .. g[1], type = "text", props = { text = g[1], color = "heading", bold = true }, meta = { h = 16 } },
  }
  for _, row in ipairs(g[2]) do
    kids[#kids + 1] = {
      id = "set." .. row[1],
      type = "check",
      props = { label = row[2], checked = get(row[1]), action = "setting", payload = row[1] },
      meta = { h = 16 },
    }
    h = h + 22
    if row[3] then
      h = h + 22
      kids[#kids + 1] = {
        id = "set." .. row[1] .. ".note",
        type = "text",
        props = { text = row[3], color = "dim", indent = 22 },
        meta = { h = 16 },
      }
    end
  end
  return {
    id = "set.group." .. g[1],
    type = "box",
    props = { fill = "panel", line = "line", padX = 12, padY = 10, gap = 6 },
    meta = { h = h + 2 },
    children = kids,
  }
end

function SettingsTab.Tree(get)
  local cols = {}
  for i, column in ipairs(SettingsTab.GROUPS) do
    local kids = {}
    for _, g in ipairs(column) do
      kids[#kids + 1] = group(g, get)
    end
    cols[i] = { id = "set.col" .. i, type = "column", props = { gap = 10 }, meta = { grow = 1 }, children = kids }
  end
  return { { id = "settings", type = "row", props = { gap = 10 }, meta = { grow = 1 }, children = cols } }
end
