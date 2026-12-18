-- Where an item comes from, as one tooltip line, from Kitted_Data's source tuples. Pure.
local _, ns = ...

local Sources = {}
ns.Sources = Sources

-- WoWSims' Profession numbers
Sources.PROFESSIONS = {
  [1] = "Alchemy",
  [2] = "Blacksmithing",
  [3] = "Enchanting",
  [4] = "Engineering",
  [5] = "Herbalism",
  [8] = "Leatherworking",
  [9] = "Mining",
  [10] = "Skinning",
  [11] = "Tailoring",
}

local function join(...)
  local parts = {}
  for i = 1, select("#", ...) do
    local part = select(i, ...)
    if part and part ~= "" then
      parts[#parts + 1] = part
    end
  end
  return table.concat(parts, " \194\183 ")
end

-- Text(src, data) -> "Blackrock Depths · Emperor Dagran Thaurissan"; data = KittedData (npcs, zones, factions)
function Sources.Text(src, data)
  local kind = src[1]
  local function name(t, id)
    local row = id and id ~= 0 and t[id]
    return row and (type(row) == "table" and row.n or row) or nil
  end
  local zone = name(data.zones, src[3])
  if kind == "d" then
    return join(zone, name(data.npcs, src[2]) or src[5])
  elseif kind == "q" then
    return join(zone, "quest")
  elseif kind == "v" then
    return join(zone, name(data.npcs, src[2]), "vendor")
  elseif kind == "c" then
    return join(Sources.PROFESSIONS[src[2]], "crafted")
  elseif kind == "r" then
    return join(name(data.factions, src[2]), "reputation")
  elseif kind == "p" then
    return "PvP"
  end
  return nil
end

-- Side(src) -> the faction a quest, vendor or reputation source is for (1 Alliance, 2 Horde), or nil for both
function Sources.Side(src)
  local kind = src[1]
  if (kind == "q" or kind == "v" or kind == "r") and src[4] and src[4] ~= 0 then
    return src[4]
  end
  return nil
end

-- First(item, data, faction?) -> the text of the item's first source for the player's faction, or nil
function Sources.First(item, data, faction)
  for _, src in ipairs(item.sources or {}) do
    local side = Sources.Side(src)
    if not faction or not side or side == faction then
      return Sources.Text(src, data)
    end
  end
  return nil
end
