-- What Kitted knows about this character, read from the game and kept until something changes (Game/Events.lua
-- clears it): items by link, who the character is, the gear it is scored against.
local _, ns = ...

local State = {}
ns.State = State

local items = {} -- link or id -> item
local character, contexts

function State.Clear()
  character, contexts = nil, nil
end

function State.ClearItems()
  items = {}
  State.Clear()
end

-- the item part of a link ("item:id:enchant:gem1:gem2:gem3:gem4:suffix:...") has a random suffix
local function suffix(link)
  local fields = link and link:match("item:([%-%d:]+)")
  if not fields then
    return false
  end
  local n = 0
  for field in (fields .. ":"):gmatch("(%-?%d*):") do
    n = n + 1
    if n == 7 then
      return field ~= "" and field ~= "0"
    end
  end
  return false
end

-- Item(id, link?) -> item as Core/Items.lua shapes it, or nil when the game has not loaded it yet
function State.Item(id, link)
  local key = link or id
  if items[key] ~= nil then
    return items[key] or nil
  end
  local row = KittedData and KittedData.items and KittedData.items[id]
  local item = row and ns.Items.FromData(id, row)
  if not item or (link and suffix(link)) then
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(id)
    if not equipLoc or equipLoc == "" or not ns.Gear.SLOTS[equipLoc] then
      items[key] = false -- not gear (a consumable, a quest item): never scored
      return nil
    end
    local stats = link and C_Item.GetItemStats(link)
    if not stats then
      return nil -- not loaded yet: asked again on the next tooltip
    end
    item = item or { id = id, reqLevel = 0, phase = 1, sources = {} }
    item.equipLoc = item.equipLoc or equipLoc
    item.stats = ns.Stats.FromGame(stats)
  end
  item.link = link
  items[key] = item
  return item
end

local WEAPON_SKILLS = { -- WoWSims' WeaponType -> the game's skill lines, one-handed and two-handed
  [1] = { 44, 172 }, -- axes
  [2] = { 173 }, -- daggers
  [3] = { 473 }, -- fist weapons
  [4] = { 54, 160 }, -- maces
  [6] = { 229, 229 }, -- polearms
  [8] = { 136, 136 }, -- staves
  [9] = { 43, 55 }, -- swords
}

local PROFESSIONS = { -- the game's skill line -> WoWSims' Profession
  [171] = 1,
  [164] = 2,
  [333] = 3,
  [202] = 4,
  [182] = 5,
  [165] = 8,
  [186] = 9,
  [393] = 10,
  [197] = 11,
}

-- Tree() -> the talent tree with the most points spent (Forever's talents are classic ones: the game's "primary"
-- tree is not the player's spec), else the game's own pick. With dual talents, the active group's points.
function State.Tree()
  local group = C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup() or nil
  local best, most = nil, 0
  for index = 1, 3 do
    local points = select(7, C_SpecializationInfo.GetSpecializationInfo(index, false, false, nil, nil, group))
    if points and points > most then
      best, most = index, points
    end
  end
  return best or C_SpecializationInfo.GetSpecialization()
end

-- Character() -> { class, level, tree, professions, knows(weaponType, twoHanded), canDualWield }
function State.Character()
  if character then
    return character
  end
  local _, class = UnitClass("player")
  local level = UnitLevel("player")
  local professions = {}
  for _, index in ipairs({ GetProfessions() }) do
    local skillLine = select(7, GetProfessionInfo(index))
    if PROFESSIONS[skillLine] then
      professions[PROFESSIONS[skillLine]] = true
    end
  end
  character = {
    class = class,
    level = level,
    tree = State.Tree(),
    group = C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup() or 1,
    professions = professions,
    canDualWield = ns.Usable.CanDualWield(class, level),
    knows = function(weaponType, twoHanded)
      local lines = WEAPON_SKILLS[weaponType]
      local line = lines and (twoHanded and lines[2] or lines[1])
      return not line or C_SkillInfo.GetSkillLineInfoByID(line) ~= nil
    end,
  }
  return character
end

-- ScaleFor(spec, pickedName) -> the scale the player put on the set or talent group (by name), else the player's
-- for the spec, else Kitted's default, else WoWSims' first for the spec
function State.ScaleFor(spec, pickedName)
  local own = pickedName and KittedDB.ownScales and KittedDB.ownScales[pickedName]
  if own then
    return own
  end
  local saved = KittedDB.scales and KittedDB.scales[spec]
  if saved then
    return saved
  end
  local default = ns.Scales.Default(spec)
  if default then
    return default
  end
  local keys = {}
  for key, row in pairs(KittedData and KittedData.scales or {}) do
    if row.spec == spec then
      keys[#keys + 1] = key
    end
  end
  table.sort(keys)
  return keys[1] and ns.Scales.FromData(KittedData.scales[keys[1]]) or nil
end

local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local function worn()
  local gear = {}
  for _, slot in ipairs(SLOTS) do
    local id = GetInventoryItemID("player", slot)
    if id then
      gear[slot] = State.Item(id, GetInventoryItemLink("player", slot))
    end
  end
  return gear
end

-- the links of a set's items, remembered while it is worn: the game keeps only item ids, and a random suffix
-- needs the link
local function remember(name, gear)
  KittedDB.setLinks = KittedDB.setLinks or {}
  local links = {}
  for slot, item in pairs(gear) do
    links[slot] = item.link
  end
  KittedDB.setLinks[name] = links
end

local function setGear(setId, name, isEquipped, wornGear)
  local ids = C_EquipmentSet.GetItemIDs(setId) or {}
  local links = KittedDB.setLinks and KittedDB.setLinks[name] or {}
  local gear, away = {}, {}
  for _, slot in ipairs(SLOTS) do
    local id = ids[slot]
    if id and id > 1 then -- 1: an ignored slot
      local link = links[slot]
      if link and not link:find("item:" .. id .. ":", 1, true) then
        link = nil
      end
      local wearing = wornGear[slot]
      if wearing and wearing.id == id then
        gear[slot] = wearing
      else
        gear[slot] = State.Item(id, link)
        away[slot] = C_Item.GetItemCount(id, false) == 0 or nil
      end
    end
  end
  if isEquipped then
    remember(name, gear)
  end
  return gear, away
end

-- Contexts() -> what an item is compared with: each equipment set that has a spec, or, with none, what is worn
-- under the talents' spec (Core/Upgrade.lua)
function State.Contexts()
  if contexts then
    return contexts
  end
  local who = State.Character()
  local wornGear = worn()
  contexts = {}
  KittedDB.setSpecs = KittedDB.setSpecs or {}
  for _, setId in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
    local name, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setId)
    local tree = C_EquipmentSet.GetEquipmentSetAssignedSpec(setId)
    local pick = KittedDB.setSpecs[name] or {}
    local spec = name and ns.Specs.For(who.class, tree, name, pick.spec)
    local scale = spec and State.ScaleFor(spec, pick.scale)
    if scale then
      local gear, away = setGear(setId, name, isEquipped, wornGear)
      contexts[#contexts + 1] = {
        name = name,
        spec = spec,
        scale = scale,
        gear = gear,
        away = away,
        worn = isEquipped,
        canDualWield = who.canDualWield,
      }
    end
  end
  if #contexts == 0 then
    -- the player's pick for the active talent group (builds mix trees), else the guess from its points
    KittedDB.groupSpecs = KittedDB.groupSpecs or {}
    local pick = KittedDB.groupSpecs[who.group] or {}
    local spec = ns.Specs.For(who.class, who.tree, nil, pick.spec)
    local scale = spec and State.ScaleFor(spec, pick.scale)
    if scale then
      contexts[1] =
        { name = "", spec = spec, scale = scale, gear = wornGear, worn = true, canDualWield = who.canDualWield }
    end
  end
  return contexts
end

-- Evaluate(id, link) -> item, rows; false when the character cannot use it or it has no slot, nil when the game
-- has not loaded it yet
function State.Evaluate(id, link)
  local item = State.Item(id, link)
  if not item then
    if items[link or id] == false then
      return false
    end
    return nil
  end
  if not ns.Usable.Check(item, State.Character()) then
    return false
  end
  return item, ns.Upgrade.Evaluate(item, State.Contexts())
end
