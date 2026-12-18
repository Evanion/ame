-- Restock's colours and fonts: the one source for the design boards (docs/design) and the game. The palette is
-- Azeroth Mercantile Exchange's (flat dark content, warm chrome, gold headings) with one accent of Restock's own.
local _, ns = ...
local T = {
  accent = { 77, 217, 200 }, -- teal: the title bar's strip, ticks, a primary button's border
  primaryContrast = 7, -- a primary button's fill: the accent darkened until white text on it reaches this
  primaryHoverContrast = 5,

  color = {
    -- surfaces
    bg = "#0f1014", -- the window, behind the panels
    panel = "#15171c", -- the list, cards
    control = "#1d2027", -- buttons, tick boxes
    chromeTop = "#241e15", -- the title bar: warm, game-flavoured
    chromeBottom = "#16130e", -- and the status row
    icon = "#2a2e38", -- behind an item icon
    -- lines
    line = "#262930", -- panel borders
    lineSoft = "#1e2127", -- between rows
    controlLine = "#3a3d44",
    frame = "#5a4a2e", -- the window's own frame: bronze
    frameLit = "#6b5a3a", -- the title bar's edge
    -- text
    text = "#e6e4df",
    soft = "#cfcdc7", -- button labels
    dim = "#9a9fa8", -- secondary text
    heading = "#ffd100", -- headings and the title: the game's gold
    tab = "#c9b68c", -- the close button at rest: parchment
    white = "#ffffff",
    -- meaning
    bad = "#ff6159", -- low
    warn = "#ffcc33", -- short of Keep, the capital notice
    badge = "#e0442f", -- the count on the minimap button
    -- coins
    gold = "#ffd100",
    silver = "#c7c7cf",
    copper = "#eda55f",
    -- item quality, as the game colours names (rare and epic lightened to read on dark)
    q0 = "#9d9d9d",
    q1 = "#ffffff",
    q2 = "#1eff00",
    q3 = "#3d9bff",
    q4 = "#b866ff",
    q5 = "#ff8000",
  },

  font = {
    ui = "Inter, system-ui, sans-serif", -- in game: Inter, shipped in media/Fonts
    display = "Marcellus, Georgia, serif", -- headings; in game: Marcellus, shipped in media/Fonts
  },
}
if type(ns) == "table" then
  ns.Tokens = T
end
return T
