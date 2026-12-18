-- The look in game: colours from Core/UI/Tokens.lua (the values the design boards use), the accent and the shades
-- derived from it, the two fonts, flat boxes and lines, and the one money formatter. Widgets draw with this, never
-- with literal colours. Cut down from Azeroth Mercantile Exchange's Core/UI/Kit.lua (same author and licence).
--
--   Kit.C("panel") -> { r, g, b, 1 }       Kit.Hex("dim") -> "9a9fa8"       Kit.Color("dim", text)
--   Kit.Accent(), Kit.Primary(), Kit.PrimaryHover()
--   Kit.Text(parent, opts)   opts.font "ui" | "display", opts.size, opts.color, opts.justify, opts.wrap
--   Kit.SetFont(fs, font, size, bold), Kit.SetColor(fs, color)
--   Kit.Box(frame, fill, line), Kit.Fill(tex, color), Kit.Line(frame, side, color), Kit.Chrome(frame)
--   Kit.Money(copper) -> "1g 20s" with each unit in its coin's colour: every amount of money goes through here
local _, ns = ...

local T = ns.Tokens
local Kit = {}
ns.Kit = Kit

local cache = {}
local function parse(hex)
  hex = hex:gsub("#", "")
  return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, 1 }
end

function Kit.C(name)
  local c = cache[name]
  if not c then
    local hex = T.color[name] or (type(name) == "string" and name:match("^#?%x%x%x%x%x%x$") and name)
    c = parse(hex or "#ff00ff")
    cache[name] = c
  end
  return c
end

function Kit.Hex(name)
  local c = type(name) == "table" and name or Kit.C(name)
  return ("%02x%02x%02x"):format(c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5)
end

function Kit.Color(name, text)
  return "|cff" .. Kit.Hex(name) .. tostring(text) .. "|r"
end

-- ------------------------------------------------------------------------------------------------ accent

local function lin(v)
  return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
end
local function luminance(c)
  return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3])
end

-- the accent darkened until white text on it reaches the contrast
local function shade(c, ratio)
  for step = 100, 0, -1 do
    local s = { c[1] * step / 100, c[2] * step / 100, c[3] * step / 100, 1 }
    if 1.05 / (luminance(s) + 0.05) >= ratio then
      return s
    end
  end
  return { 0, 0, 0, 1 }
end

local accent = { T.accent[1] / 255, T.accent[2] / 255, T.accent[3] / 255, 1 }
local primary = shade(accent, T.primaryContrast)
local primaryHover = shade(accent, T.primaryHoverContrast)

function Kit.Accent()
  return accent
end
function Kit.Primary()
  return primary
end
function Kit.PrimaryHover()
  return primaryHover
end

-- ------------------------------------------------------------------------------------------------ fonts

-- The boards' fonts, shipped in media/Fonts (SIL Open Font License, the licences beside them): Inter for text,
-- Marcellus for headings. Korean and Chinese clients keep the game's own font (the two lack the glyphs).
local FONT_DIR = "Interface\\AddOns\\ReagentOrderingAndSupplyExchange\\media\\Fonts\\"
Kit.FONTS = {
  ui = FONT_DIR .. "Inter-Medium.ttf", -- Medium: the game draws fonts thinner than a browser does
  uiBold = FONT_DIR .. "Inter-SemiBold.ttf",
  display = FONT_DIR .. "Marcellus-Regular.ttf",
}

function Kit.FontPath(font, bold)
  local loc = GetLocale and GetLocale() or "enUS"
  if loc == "koKR" or loc == "zhCN" or loc == "zhTW" then
    return _G.STANDARD_TEXT_FONT
  end
  return font == "display" and Kit.FONTS.display or bold and Kit.FONTS.uiBold or Kit.FONTS.ui
end

function Kit.SetFont(fs, font, size, bold)
  if fs.SetFont then
    fs:SetFont(Kit.FontPath(font or "ui", bold), size or 12, "")
  end
end

function Kit.SetColor(fs, color)
  local c = type(color) == "table" and color or Kit.C(color or "text")
  fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end

function Kit.Text(parent, opts)
  opts = opts or {}
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  Kit.SetFont(fs, opts.font, opts.size, opts.bold)
  Kit.SetColor(fs, opts.color or "text")
  fs:SetJustifyH(opts.justify or "LEFT")
  if fs.SetWordWrap then
    fs:SetWordWrap(opts.wrap and true or false)
  end
  return fs
end

-- ------------------------------------------------------------------------------------------------ skins

local WHITE = "Interface\\Buttons\\WHITE8x8"
local EDGE = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
Kit.WHITE = WHITE

local function rgba(c)
  c = type(c) == "table" and c or Kit.C(c)
  return c[1], c[2], c[3], c[4] or 1
end

-- a flat box: fill and line are token names or colours; line false: no border
function Kit.Box(frame, fill, line)
  if frame.SetBackdrop then
    frame:SetBackdrop(EDGE)
    frame:SetBackdropColor(rgba(fill or "panel"))
    if line == false then
      frame:SetBackdropBorderColor(0, 0, 0, 0)
    else
      frame:SetBackdropBorderColor(rgba(line or "line"))
    end
  end
end

function Kit.Fill(tex, color)
  tex:SetColorTexture(rgba(color))
end

-- the warm gradient of the title bar (top to bottom)
function Kit.Chrome(frame)
  local tex = frame:CreateTexture(nil, "BACKGROUND")
  tex:SetAllPoints()
  tex:SetTexture(WHITE)
  local top, bottom = Kit.C("chromeTop"), Kit.C("chromeBottom")
  if tex.SetGradient and CreateColor then
    tex:SetGradient("VERTICAL", CreateColor(rgba(bottom)), CreateColor(rgba(top)))
  else
    tex:SetColorTexture(rgba(top))
  end
  return tex
end

-- a thin line inside a frame: side "TOP" | "BOTTOM" | "LEFT" | "RIGHT"
function Kit.Line(frame, side, color, thickness)
  local tex = frame:CreateTexture(nil, "BORDER")
  Kit.Fill(tex, color or "line")
  thickness = thickness or 1
  if side == "TOP" or side == "BOTTOM" then
    tex:SetPoint(side .. "LEFT")
    tex:SetPoint(side .. "RIGHT")
    tex:SetHeight(thickness)
  else
    tex:SetPoint("TOP" .. side)
    tex:SetPoint("BOTTOM" .. side)
    tex:SetWidth(thickness)
  end
  return tex
end

-- ------------------------------------------------------------------------------------------------ money

local function commas(n)
  local s = tostring(n)
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

local function coin(n, unit, token)
  return "|cff" .. Kit.Hex("text") .. n .. "|r|cff" .. Kit.Hex(token) .. unit .. "|r"
end

-- "1g 20s", "17s", "3s 50c": zero lower units are left out; from 1,000 gold up, whole gold
function Kit.Money(copper)
  copper = math.floor((copper or 0) + 0.5)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  if g >= 1000 then
    return coin(commas(math.floor(copper / 10000 + 0.5)), "g", "gold")
  end
  local parts = {}
  if g > 0 then
    parts[#parts + 1] = coin(commas(g), "g", "gold")
  end
  if s > 0 then
    parts[#parts + 1] = coin(s, "s", "silver")
  end
  if c > 0 or #parts == 0 then
    parts[#parts + 1] = coin(c, "c", "copper")
  end
  return table.concat(parts, " ")
end
