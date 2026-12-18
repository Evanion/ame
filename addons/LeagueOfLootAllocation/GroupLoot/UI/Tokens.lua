-- LOLA's colours and fonts: the one source for the game and for the design boards (scripts/design-boards.py
-- carries the same values). The palette is AME's; a card's only accent is its item's quality colour.
local _, addon = ...
local ns = addon.GroupLoot

ns.Tokens = {
  color = {
    bg = "#0f1014", -- tooltips
    panel = "#15171c", -- a card
    control = "#1d2027", -- buttons, the timer's track
    picked = "#2e323c", -- the button you chose: a little lighter, never the quality colour
    line = "#262930",
    controlLine = "#3a3d44",
    pickedLine = "#7d828c",
    frame = "#5a4a2e", -- a card's border: bronze
    text = "#e6e4df",
    soft = "#cfcdc7", -- button labels
    dim = "#9a9fa8", -- secondary text
    off = "#6b6f78", -- a disabled button's label
    heading = "#ffd100",
    white = "#ffffff",
    icon = "#2a2e38", -- behind an icon that has not loaded
    -- the counts
    need = "#4dd973",
    held = "#4dd9c8", -- off spec: not a quality colour, and not Need's green
    de = "#b49cff", -- disenchant: AME's colour for it
    greed = "#ffd100",
    pass = "#9a9fa8",
    none = "#e6e4df",
  },
  -- AME's signal after the price (AME's own colours)
  signal = { sell = "#ffffff", vendor = "#c8a272", disenchant = "#b49cff" },
  -- where a drop came from: the card's border, and the strip above the item (its fill and its label)
  source = {
    boss = { line = "#c9a227", fill = "#2b2412", text = "#ffd100" },
    rare = { line = "#aab0bc", fill = "#23262d", text = "#d5dae3" },
  },
  -- item quality, as the game colours names (rare and epic lightened to read on dark)
  quality = {
    [0] = "#9d9d9d",
    [1] = "#ffffff",
    [2] = "#1eff00",
    [3] = "#3d9bff",
    [4] = "#b866ff",
    [5] = "#ff8000",
  },
  font = {
    regular = "Interface\\AddOns\\LeagueOfLootAllocation\\media\\Fonts\\Inter-Medium.ttf",
    bold = "Interface\\AddOns\\LeagueOfLootAllocation\\media\\Fonts\\Inter-SemiBold.ttf",
  },
}

-- "#rrggbb" -> r, g, b (0..1)
function ns.RGB(hex)
  return tonumber(hex:sub(2, 3), 16) / 255, tonumber(hex:sub(4, 5), 16) / 255, tonumber(hex:sub(6, 7), 16) / 255
end

-- text wrapped in a colour code
function ns.Paint(hex, text)
  return "|cff" .. hex:sub(2) .. text .. "|r"
end
