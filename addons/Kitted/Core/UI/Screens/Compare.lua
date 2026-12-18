-- The Compare tab (board "Compare", G9, G10): one item tried against what a set has in that slot, stat by stat,
-- with set pieces, effects and the score under the set's scale; a button copies the set, the item swapped in, for
-- the WoWSims site. Pure: Compare.Rows and Compare.Export take items (Core/Items.lua), Compare.Tree a state.
local _, ns = ...

local Compare = {}
ns.Compare = Compare

local NAMES = {
  attackPower = "Attack power",
  rangedAttackPower = "Ranged attack power",
  feralAttackPower = "Feral attack power",
  spellDamage = "Spell damage",
  spellPenetration = "Spell penetration",
  armorPenetration = "Armor penetration",
  blockValue = "Block value",
  bonusArmor = "Bonus armor",
  mp5 = "Mana per 5 sec",
  hit = "Hit rating",
  crit = "Crit rating",
  meleeCrit = "Melee crit rating",
  haste = "Haste rating",
  expertise = "Expertise rating",
  defense = "Defense rating",
  dodge = "Dodge rating",
  parry = "Parry rating",
  block = "Block rating",
}

function Compare.StatName(key)
  if NAMES[key] then
    return NAMES[key]
  end
  local words = key:gsub("(%u)", " %1"):lower()
  return words:sub(1, 1):upper() .. words:sub(2)
end

local function num(v)
  if v == nil or v == 0 then
    return "\226\128\148" -- —
  end
  local s = v == math.floor(v) and tostring(v) or ("%.1f"):format(v)
  return (v > 0 and "+" or "") .. s
end

local function delta(a, b)
  local d = (b or 0) - (a or 0)
  if d == 0 then
    return "", nil
  end
  local s = d == math.floor(d) and tostring(math.abs(d)) or ("%.1f"):format(math.abs(d))
  return (d > 0 and "+" or "-") .. s, d > 0
end

-- Rows(scale, worn, trying, slot, opts) -> { { section } | { label, worn, new, change, good } }
-- opts: setName(setId) -> name, setSize(setId) -> pieces, pieces(setId) -> pieces the set has now (with worn)
function Compare.Rows(scale, worn, trying, slot, opts)
  opts = opts or {}
  local rows = { { section = "Stats" } }
  local keys, seen = {}, {}
  for _, it in ipairs({ worn or {}, trying or {} }) do
    for k in pairs(it.stats or {}) do
      if not seen[k] then
        seen[k], keys[#keys + 1] = true, k
      end
    end
  end
  table.sort(keys, function(a, b)
    return Compare.StatName(a) < Compare.StatName(b)
  end)
  for _, k in ipairs(keys) do
    local a, b = worn and worn.stats[k], trying and trying.stats[k]
    local change, good = delta(a, b)
    rows[#rows + 1] = { label = Compare.StatName(k), worn = num(a), new = num(b), change = change, good = good }
  end
  if (worn and worn.dps) or (trying and trying.dps) then
    local a, b = worn and worn.dps, trying and trying.dps
    local change, good = delta(a, b)
    rows[#rows + 1] = {
      label = "Weapon damage per second",
      worn = a and ("%.1f"):format(a) or "\226\128\148",
      new = b and ("%.1f"):format(b) or "\226\128\148",
      change = change,
      good = good,
    }
  end

  local sets = {}
  for _, it in ipairs({ worn or {}, trying or {} }) do
    if it.setId and not sets[it.setId] then
      sets[it.setId], sets[#sets + 1] = true, it.setId
    end
  end
  if #sets > 0 then
    rows[#rows + 1] = { section = "Set pieces" }
    for _, setId in ipairs(sets) do
      local now = opts.pieces and opts.pieces(setId) or 0
      local after = now - ((worn and worn.setId == setId) and 1 or 0) + ((trying and trying.setId == setId) and 1 or 0)
      local size = opts.setSize and opts.setSize(setId) or "?"
      rows[#rows + 1] = {
        label = (opts.setName and opts.setName(setId) or "Set") .. ", " .. size .. " pieces",
        worn = now .. "/" .. size,
        new = after .. "/" .. size,
        change = "bonuses not scored",
      }
    end
  end

  local effects = {}
  for _, it in ipairs({ worn or false, trying or false }) do
    for _, e in ipairs(it and it.effects or {}) do
      effects[#effects + 1] = { item = it, effect = e }
    end
  end
  if #effects > 0 then
    rows[#rows + 1] = { section = "Effects" }
    for _, e in ipairs(effects) do
      local value = ns.Procs.Value(scale, e.effect)
      local on = e.effect.on == "use" and "use" or e.effect.on == "equip" and "equip" or "chance on hit"
      local mine = e.item == worn
      rows[#rows + 1] = {
        label = (mine and "Worn" or "Trying") .. ": " .. on,
        worn = mine and (value and ("%.1f"):format(value) or "not scored") or "",
        new = mine and "" or (value and ("%.1f"):format(value) or "not scored"),
        change = "",
      }
    end
  end

  local a = worn and ns.Gear.ItemScore(scale, worn, slot) or 0
  local b = trying and ns.Gear.ItemScore(scale, trying, slot) or 0
  local change, good = delta(a, b)
  rows[#rows + 1] = { section = "Score" }
  rows[#rows + 1] = {
    label = "Score",
    worn = ("%.1f"):format(a),
    new = ("%.1f"):format(b),
    change = change,
    good = good,
    score = true,
  }
  return rows
end

-- Export(gear) -> the gear as WoWSims' import JSON: { "items": [ { "id", "enchant" }, ... ] } in WoWSims' slot
-- order. gear = { [slot] = { id, enchant? } }, the game's slots.
function Compare.Export(gear)
  local out = {}
  for i, slot in ipairs(ns.Loadouts.FROM_WOWSIMS) do
    local g = gear[slot]
    if g and g.id then
      out[i] = g.enchant and ('{"id":%d,"enchant":%d}'):format(g.id, g.enchant) or ('{"id":%d}'):format(g.id)
    else
      out[i] = "{}"
    end
  end
  return '{"items":[' .. table.concat(out, ",") .. "]}"
end

-- -------------------------------------------------------------------------------------------------------- tree

-- the change's colour: better, worse, or neither
local function tone(good)
  return good == true and "up" or good == false and "down" or "dim"
end

-- the table "Against: every set" shows (board "Compare against your equipment sets"):
-- s.every = { { name, scale, scored?, replaces?, change, good? } }
local function everySet(s)
  local rows = {}
  for i, r in ipairs(s.every) do
    rows[i] = {
      cells = {
        { text = r.name, color = "text" },
        { text = r.scale, color = r.scored and "soft" or "dim" },
        r.replaces and { item = r.replaces } or "",
        { text = r.good and ("|A:bags-greenarrow:12:12|a " .. r.change) or r.change, color = tone(r.good) },
      },
    }
  end
  return {
    id = "cmp.every",
    type = "datatable",
    props = {
      cols = { { "Equipment set", 130 }, { "Scored with", 110 }, { "It would replace", 0 }, { "Change", 110, "RIGHT" } },
      rows = rows,
      foot = "Sets are the game's own, from the Equipment Manager in the character window. Each is scored with the "
        .. "scale you give it on the Scales tab. Pick a set above for the stat by stat comparison.",
    },
  }
end

-- the stat by stat table (board "Compare before you equip")
local function statTable(s)
  local rows = {}
  for i, r in ipairs(s.rows) do
    if r.section then
      rows[i] = { section = r.section }
    else
      local change = r.change
      if r.score and r.good then
        change = "|A:bags-greenarrow:12:12|a " .. change
      end
      rows[i] =
        { cells = { r.label, r.worn, { text = r.new, color = "text" }, { text = change, color = tone(r.good) } } }
    end
  end
  return {
    id = "cmp.table",
    type = "datatable",
    props = {
      cols = { { "", 0 }, { s.setName, 110, "RIGHT" }, { "Trying", 110, "RIGHT" }, { "Change", 90, "RIGHT" } },
      rows = rows,
      rowH = 22,
      line = "top",
    },
  }
end

-- Tree(s) -> the tab's body. s = { slots = options, slot, sets = options, set, setName, worn?, trying?, rows,
-- export? (the text to copy), canEquip }
function Compare.Tree(s)
  local tools = {
    {
      id = "cmp.slot",
      type = "dropdown",
      props = { label = s.slotLabel, options = s.slots, selected = s.slot, action = "cmpSlot", w = 120 },
    },
    {
      id = "cmp.set",
      type = "dropdown",
      props = { label = "Against: " .. s.setName, options = s.sets, selected = s.set, action = "set", w = 170 },
    },
  }
  if s.worn and not s.every then
    tools[#tools + 1] = { id = "cmp.worn", type = "itemlink", props = { id = s.worn } }
  end
  tools[#tools + 1] = { id = "cmp.arrow", type = "text", props = { text = "\226\134\146 trying", color = "dim" } }
  if s.trying then
    tools[#tools + 1] = { id = "cmp.trying", type = "itemlink", props = { id = s.trying } }
  end

  if s.every then
    return {
      { id = "cmp.tools", type = "row", props = { gap = 8, align = "center" }, meta = { h = 24 }, children = tools },
      everySet(s),
    }
  end
  local body = {
    { id = "cmp.tools", type = "row", props = { gap = 8, align = "center" }, meta = { h = 24 }, children = tools },
    statTable(s),
  }
  if s.export then
    body[#body + 1] = {
      id = "cmp.export",
      type = "field",
      props = {
        value = s.export,
        focus = true,
        select = true,
        tip = "Ctrl+C copies it; paste it in WoWSims' Import, JSON",
      },
      meta = { h = 24 },
    }
  end
  body[#body + 1] = {
    id = "cmp.foot",
    type = "row",
    props = { gap = 8, align = "center" },
    meta = { h = 24 },
    children = {
      {
        id = "cmp.note",
        type = "text",
        props = {
          text = "For a real fight, sim both sets on the WoWSims site: the button copies your set with this item in.",
          color = "dim",
        },
        meta = { grow = 1 },
      },
      {
        id = "cmp.copy",
        type = "button",
        props = { label = "Copy for WoWSims", variant = "primary", action = "export" },
      },
      {
        id = "cmp.equip",
        type = "button",
        props = {
          label = "Equip",
          action = "equip",
          off = not s.canEquip,
          tip = not s.canEquip and "Only an item in your bags can be equipped" or nil,
        },
      },
    },
  }
  return body
end
