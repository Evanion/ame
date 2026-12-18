-- LOLA's tooltip lines, as on the Tooltip board: a head, the score, each set's change, set pieces, best in slot,
-- notes. Pure: returns { left, right?, leftColor, rightColor } rows; the game layer adds them to the tooltip.
local _, ns = ...

local Lines = {}
ns.Lines = Lines

Lines.COLOR = {
  accent = "4fb477",
  up = "5fd068",
  down = "e0584a",
  soft = "cfcdc7",
  dim = "9a9fa8",
  white = "ffffff",
  heading = "ffd100",
}

-- Link(link) -> the link with rare and epic in LOLA's lighter colours (Core/UI/Tokens.lua q3, q4), as the game
-- writes them in either of its ways; other qualities as they are
function Lines.Link(link)
  return (
    link
      :gsub("^|cff0070dd", "|cff3d9bff")
      :gsub("^|cffa335ee", "|cffb866ff")
      :gsub("^|cnIQ3:", "|cff3d9bff")
      :gsub("^|cnIQ4:", "|cffb866ff")
  )
end

local function color(hex, text)
  return "|cff" .. hex .. text .. "|r"
end

local function number(n)
  return ("%.1f"):format(n)
end

-- the game font has no triangles: an upgrade gets the bag's own green arrow, a loss only its red number
Lines.UP_MARK = "|A:bags-greenarrow:12:12|a"

local function change(row)
  if row.needsMain then
    return "needs a main hand", Lines.COLOR.dim
  elseif row.delta > 0.05 then
    local text = Lines.UP_MARK .. " +" .. number(row.delta)
    if row.pct then
      text = text .. (" (%d%%)"):format(math.floor(row.pct + 0.5))
    end
    return text, Lines.COLOR.up
  elseif row.delta < -0.05 then
    return "-" .. number(-row.delta), Lines.COLOR.down
  end
  return "=", Lines.COLOR.dim
end

local function add(out, left, right, leftColor, rightColor)
  out[#out + 1] = { left = left, right = right, leftColor = leftColor, rightColor = rightColor or leftColor }
end

-- Build(item, rows, opts) -> lines
-- opts = { linkOf = function(item) -> link, setName = function(setId) -> name?, setSize = function(setId) -> n?,
--          bis = { spec, slotName, rank }?, source = text?, single = context? (one scale: show its score) }
function Lines.Build(item, rows, opts)
  local out = {}
  local single = #rows == 1 and rows[1].context or opts.single
  local head = single and ns.Specs.Name(single.spec) or "your equipment sets"
  add(out, color(Lines.COLOR.accent, "LOLA") .. " \194\183 " .. head, nil, Lines.COLOR.white)
  if single then
    local score, effects = ns.Gear.ItemScore(single.scale, item, rows[1] and rows[1].slot or 0)
    add(out, "Score", number(score), Lines.COLOR.soft, Lines.COLOR.white)
    if effects > 0 then
      add(out, "of which its effect, estimated", number(effects), Lines.COLOR.soft, Lines.COLOR.dim)
    end
  end
  for _, row in ipairs(rows) do
    local replaced = {}
    for slot, worn in pairs(row.replaced) do
      replaced[#replaced + 1] = { slot = slot, link = opts.linkOf(worn) }
    end
    table.sort(replaced, function(a, b)
      return a.slot < b.slot
    end)
    local links = {}
    for _, r in ipairs(replaced) do
      links[#links + 1] = r.link
    end
    local label = row.context.name ~= "" and ("Set " .. row.context.name) or "Wearing"
    local what = #links > 0 and table.concat(links, " + ") or "empty slot"
    local text, hex = change(row)
    add(out, label .. ": " .. what, text, Lines.COLOR.soft, hex)
    if row.setWith and row.setWith >= 2 and opts.setName then
      local name = opts.setName(item.setId)
      local size = opts.setSize and opts.setSize(item.setId)
      if name then
        add(out, ("%s, %d%s with it"):format(name, row.setWith, size and (" of " .. size) or ""), nil, Lines.COLOR.soft)
      end
    end
    for slot in pairs(row.replaced) do
      if row.context.away and row.context.away[slot] then
        add(out, ("Its %s is in your bank"):format(opts.linkOf(row.replaced[slot])), nil, Lines.COLOR.dim)
      end
    end
    if row.with then
      add(out, ("With your %s in the main hand"):format(opts.linkOf(row.with)), nil, Lines.COLOR.dim)
    end
    local main = row.replaced[16]
    if row.slot == 16 and item.equipLoc ~= "INVTYPE_2HWEAPON" and main and main.equipLoc == "INVTYPE_2HWEAPON" then
      add(out, "With an empty off hand", nil, Lines.COLOR.dim)
    end
  end
  for _, effect in ipairs(item.effects or {}) do
    if not ns.Procs.Value({ weights = {} }, effect) then
      add(out, "Its effect is not scored", nil, Lines.COLOR.dim)
      break
    end
  end
  if opts.bis then
    add(
      out,
      "Best in slot for " .. ns.Specs.Name(opts.bis.spec),
      ("%s #%d"):format(opts.bis.slotName, opts.bis.rank),
      Lines.COLOR.soft,
      Lines.COLOR.heading
    )
  end
  if opts.source then
    add(out, opts.source, nil, Lines.COLOR.dim)
  end
  return out
end
