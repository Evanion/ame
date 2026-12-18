-- Without LOLA Data (board "NoData"): what Best in slot, Compare and Scales show instead, as it is an addon of its
-- own that may be missing or turned off. Pure.
--   NoData.Tree() -> the tab's nodes
local _, ns = ...

local NoData = {}
ns.NoData = NoData

NoData.STATUS = "LOLA Data: not installed"

local LISTS = {
  {
    "With it",
    {
      "Best-in-slot loadouts, with where each item drops",
      "Item scores in tooltips, Compare, and the upgrade arrows",
      "Your upgrade on each item, for the loot council",
    },
  },
  {
    "Without it",
    {
      "The roll cards for group loot",
      "Raid loot: rolls, soft reserves, the council and its prices",
      "GearScore, yours and other players'",
    },
  },
}

local GAP, PAD = 12, 14

function NoData.Tree()
  local kids = {
    {
      id = "nodata.title",
      type = "text",
      props = { text = "LOLA Data is needed here", color = "heading", bold = true, size = 14 },
      meta = { h = 18 },
    },
    {
      id = "nodata.why",
      type = "text",
      props = {
        text = "It is an addon of its own, with Forever's items, enchants and drops. It is not installed, or it is "
          .. "turned off in the game's AddOns list.",
        color = "soft",
        wrap = true,
      },
      meta = { h = 32 },
    },
  }
  for i, list in ipairs(LISTS) do
    kids[#kids + 1] = {
      id = "nodata.list" .. i,
      type = "guidesection",
      props = { title = list[1], points = list[2] },
      meta = { h = 18 + #list[2] * 18 },
    }
  end
  kids[#kids + 1] = {
    id = "nodata.how",
    type = "text",
    props = { text = "Get LOLA Data where you got LOLA, then restart the game.", color = "soft" },
    meta = { h = 16 },
  }
  kids[#kids + 1] = {
    id = "nodata.settings",
    type = "row",
    meta = { h = 24 },
    children = {
      {
        id = "nodata.settings.b",
        type = "button",
        props = { label = "Open Settings", variant = "primary", action = "tab", payload = "settings" },
        meta = { w = 140 },
      },
    },
  }
  local h = 2 * PAD + 2 + (#kids - 1) * GAP
  for _, kid in ipairs(kids) do
    h = h + kid.meta.h
  end
  return {
    {
      id = "nodata",
      type = "box",
      props = { fill = "panel", line = "line", layout = "column", gap = GAP, padX = 16, padY = PAD },
      meta = { h = h },
      children = kids,
    },
  }
end
