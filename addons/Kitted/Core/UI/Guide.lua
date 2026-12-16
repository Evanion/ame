-- The Guide tab (board "Guide"): what Kitted does and where its numbers come from, in short sections of points.
-- It says only what Kitted does now. Pure.
local _, ns = ...

local Guide = {}
ns.Guide = Guide

Guide.SECTIONS = {
  {
    "Scores",
    {
      "An item's score is each stat times its weight in the scale, added up.",
      "Each equipment set and talent group has a spec and a scale: pick them on the Scales tab. "
        .. "Kitted guesses a set's from its name, a talent group's from its points.",
      "Scales: Kitted's own, WoWSims', or yours. Copy one to change its weights, or Import a Pawn string.",
    },
  },
  {
    "Loadouts",
    {
      "Kitted builds three from the set's scale: Raid BiS (this phase), Pre-raid BiS (no raid loot) and "
        .. "Low effort (quests, dungeons, vendors, crafting). WoWSims' loadouts are listed too.",
      "Only items you can use at your level, or could after training a weapon skill. Bind-on-pickup crafts "
        .. "only with the profession.",
      "Click a slot for every choice, ranked. Weapons rank as both hands. My set shows the set as it is.",
    },
  },
  {
    "Equipment sets",
    {
      "An item is compared with each set from the game's Equipment Manager, scored with that set's scale, "
        .. "even a set whose items are in your bank.",
    },
  },
  {
    "Set bonuses and effects",
    {
      "Kitted counts a set's pieces with the new item in. Set bonuses are not scored yet.",
      "A proc that gives stats counts as how often it is up, times those stats; an on-use effect as its "
        .. "length over its cooldown. Other effects are not scored: the tooltip says so.",
    },
  },
  {
    "For a real answer",
    { "Compare, then Copy for WoWSims, and paste it in WoWSims' JSON import to sim both sets." },
  },
  {
    "Where the data comes from",
    {
      "Items, sources, sets and effects: the WoWSims Forever database, with Kitted's fixes. "
        .. "Items it lacks are read from the game.",
    },
  },
}

local PER_LINE = 120 -- characters on a line at the window's width

function Guide.Tree()
  local kids = {}
  for i, section in ipairs(Guide.SECTIONS) do
    local h = 18
    for _, point in ipairs(section[2]) do
      h = h + 16 * math.ceil(#point / PER_LINE)
    end
    kids[#kids + 1] = {
      id = "guide." .. i,
      type = "guidesection",
      props = { title = section[1], points = section[2] },
      meta = { h = h },
    }
  end
  return {
    {
      id = "guide",
      type = "box",
      props = { fill = "panel", line = "line", padX = 12, padY = 10, gap = 8 },
      meta = { grow = 1 },
      children = kids,
    },
  }
end
