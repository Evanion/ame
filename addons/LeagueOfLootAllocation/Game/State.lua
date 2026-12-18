-- What LOLA knows about this character, read from the game and kept until something changes (Game/Events.lua
-- clears it): items by link, who the character is, the gear it is scored against.
local _, ns = ...

local State = {}
ns.State = State

local items = {} -- link or id -> item
local character, contexts, known

function State.Clear()
  character, contexts, known = nil, nil, nil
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

-- fromGame(id) -> an item LOLA Data does not have (most low-level greens and whites), from the game: its slot, its
-- armour or weapon type and its required level, no stats; loaded: false while the game has not told the level
local function fromGame(id)
  local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
  local item = ns.Usable.FromGame(equipLoc, classID, subclassID)
  local level = select(5, C_Item.GetItemInfo(id))
  item.id, item.reqLevel, item.phase, item.sources = id, level or 0, 1, {}
  return item, level ~= nil
end

-- Item(id, link?) -> item as Core/Items.lua shapes it, or nil when the game has not loaded it yet
function State.Item(id, link)
  local key = link or id
  if items[key] ~= nil then
    return items[key] or nil
  end
  local row = LOLA_Data and LOLA_Data.items and LOLA_Data.items[id]
  local item = row and ns.Items.FromData(id, row)
  if item and not (item.armorType or item.weaponType or item.rangedType) then -- a few rows do not say
    local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
    local typed = ns.Usable.FromGame(equipLoc, classID, subclassID)
    item.armorType, item.weaponType, item.rangedType = typed.armorType, typed.weaponType, typed.rangedType
  end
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
    if not item then
      local loaded
      item, loaded = fromGame(id)
      if not loaded then
        return nil
      end
    end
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

-- Points(group) -> { points in tree 1, 2, 3 } for a talent group. Forever's talent frame is trait based: each
-- tree is a node group of the group's config, its points the group's spent currency. Older clients: the
-- specialization info's points.
function State.Points(group)
  local points = { 0, 0, 0 }
  local getConfig = C_SpecializationInfo.GetCombatConfigIDForSpecGroup
  local configID = getConfig and getConfig(group)
  local info = configID and C_Traits and C_Traits.GetConfigInfo(configID)
  local treeID = info and info.treeIDs and info.treeIDs[1]
  local displays = treeID and C_Traits.GetGroupDisplayInfoByTreeID(treeID)
  if displays and #displays > 0 then
    local ids = {}
    for i, d in ipairs(displays) do
      ids[i] = d.groupID
    end
    local spent = {}
    for _, g in ipairs(C_Traits.GetGroupCurrencyInfo(configID, ids) or {}) do
      local c = g.currencyInfos and g.currencyInfos[1]
      spent[g.traitNodeGroupID] = c and c.spent or 0
    end
    for i, d in ipairs(displays) do
      if i <= 3 then
        points[i] = spent[d.groupID] or 0
      end
    end
    return points
  end
  for index = 1, 3 do
    points[index] = select(7, C_SpecializationInfo.GetSpecializationInfo(index, false, false, nil, nil, group)) or 0
  end
  return points
end

-- Known(group) -> { [spellID] = rank } for the talents of a group LOLA weighs (Core/Talents.lua). Forever's
-- talents are traits: each node's active entry names its spell. The active group falls back on the spells known.
function State.Known(group)
  known = known or {}
  if known[group] then
    return known[group]
  end
  local out = {}
  local getConfig = C_SpecializationInfo.GetCombatConfigIDForSpecGroup
  local configID = getConfig and getConfig(group)
  local info = configID and C_Traits and C_Traits.GetConfigInfo(configID)
  local treeID = info and info.treeIDs and info.treeIDs[1]
  for _, nodeID in ipairs(treeID and C_Traits.GetTreeNodes(treeID) or {}) do
    local node = C_Traits.GetNodeInfo(configID, nodeID)
    local entry = node and (node.activeRank or 0) > 0 and node.activeEntry
    local e = entry and C_Traits.GetEntryInfo(configID, entry.entryID)
    local def = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
    if def and def.spellID then
      out[def.spellID] = node.activeRank
    end
  end
  local active = C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup() or 1
  if next(out) == nil and group == active and IsPlayerSpell then
    for id in pairs(ns.Talents.LIST) do
      out[id] = IsPlayerSpell(id) or nil -- known, rank unknown: counted at full rank
    end
    for _, id in ipairs({ ns.Talents.BLOOM, ns.Talents.SPLENDOR }) do
      out[id] = IsPlayerSpell(id) and 1 or nil
    end
  end
  known[group] = out
  return out
end

-- Race() -> the player's race file name ("Human", "Tauren", ...), for its racials (Core/Talents.lua RACES)
function State.Race()
  return UnitRace and select(2, UnitRace("player")) or nil
end

-- GroupFor(spec) -> the talent group scored as this spec (the player's pick, else its points), else the active one
function State.GroupFor(spec)
  local who = State.Character()
  local groups = GetNumSpecGroups and GetNumSpecGroups() or 1
  LOLA_DB.groupSpecs = LOLA_DB.groupSpecs or {}
  if ns.Specs.For(who.class, who.tree, nil, (LOLA_DB.groupSpecs[who.group] or {}).spec) == spec then
    return who.group
  end
  for group = 1, math.max(1, groups) do
    local pick = LOLA_DB.groupSpecs[group] or {}
    if ns.Specs.For(who.class, State.Tree(group), nil, pick.spec) == spec then
      return group
    end
  end
  return who.group
end

-- Tree(group) -> the talent tree with the most points spent (Forever's talents are classic ones: the game's
-- "primary" tree is not the player's spec), else the game's own pick. Default: the active group.
function State.Tree(group)
  group = group or (C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup()) or 1
  local best, most = nil, 0
  for index, points in ipairs(State.Points(group)) do
    if points > most then
      best, most = index, points
    end
  end
  return best or C_SpecializationInfo.GetSpecialization()
end

-- Character() -> { class, faction, level, tree, professions, knows(weaponType, twoHanded), canDualWield }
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
    faction = UnitFactionGroup("player") == "Horde" and 2 or 1, -- WoWSims' numbers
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

-- Scale references, as the picks keep them: "preset:<spec>" (LOLA's default), "wowsims:<key>" (LOLA Data),
-- "own:<name>" (the player's, LOLA_DB.ownScales). A plain name is an own scale (as older picks kept them).
function State.Scale(ref)
  if type(ref) ~= "string" then
    return nil
  end
  local kind, rest = ref:match("^(%a+):(.+)$")
  if kind == "preset" then
    return ns.Scales.Default(tonumber(rest) or rest)
  elseif kind == "wowsims" then
    local row = LOLA_Data and LOLA_Data.scales and LOLA_Data.scales[rest]
    return row and ns.Scales.FromData(row) or nil
  end
  local own = LOLA_DB.ownScales and LOLA_DB.ownScales[kind == "own" and rest or ref]
  if own then
    own.source = "yours"
  end
  return own
end

-- ScaleRefs(class) -> every scale the class can pick: LOLA's defaults, WoWSims', the player's.
-- { { ref, name, note, spec?, source = "preset" | "wowsims" | "yours" } }, by spec then name
function State.ScaleRefs(class)
  local specs = {}
  for spec, info in pairs(ns.Scales.SPECS) do
    specs[spec] = info.class == class or nil
  end
  local out = {}
  for key in pairs(ns.Scales.DEFAULTS) do
    local spec = tonumber(tostring(key):match("^%d+"))
    if specs[spec] then
      local name = key == spec and ns.Specs.Name(spec) or ns.Scales.Default(key).name:gsub("^LOLA ", "")
      out[#out + 1] = { ref = "preset:" .. key, name = name, spec = spec, source = "preset" }
    end
  end
  for key, row in pairs(LOLA_Data and LOLA_Data.scales or {}) do
    if specs[row.spec] then
      out[#out + 1] = { ref = "wowsims:" .. key, name = row.name, spec = row.spec, source = "wowsims" }
    end
  end
  for name, scale in pairs(LOLA_DB.ownScales or {}) do
    out[#out + 1] = { ref = "own:" .. name, name = name, spec = scale.specId, source = "yours" }
  end
  local by = { preset = "LOLA", wowsims = "WoWSims", yours = "yours" }
  for _, r in ipairs(out) do
    r.note = (r.spec and ns.Specs.Name(r.spec) .. " \194\183 " or "") .. by[r.source]
    if r.spec == 3 and r.source ~= "yours" then -- the two Bear scales: what each puts first
      r.note = r.note .. (r.source == "preset" and ", survival first" or ", threat first")
    end
  end
  table.sort(out, function(a, b)
    local sa, sb = a.spec or 99, b.spec or 99
    if sa ~= sb then
      return sa < sb
    end
    if a.source ~= b.source then
      return a.source < b.source
    end
    return a.name < b.name
  end)
  return out
end

-- DefaultRef(spec, tree) -> the reference of the scale a spec gets when the player has picked none: theirs for the
-- spec, else LOLA's default by the talent tree (Scales.DefaultRef)
function State.DefaultRef(spec, tree)
  if LOLA_DB.scales and LOLA_DB.scales[spec] then
    return "own:" .. (LOLA_DB.scales[spec].name or "")
  end
  return ns.Scales.DefaultRef(spec, tree, LOLA_Data and LOLA_Data.scales)
end

-- ScaleFor(spec, picked) -> the scale the player put on the set or talent group, else the spec's default
-- with what the talents of the group scored as that spec, and the race, change (Core/Talents.lua)
function State.ScaleFor(spec, picked)
  local group = State.GroupFor(spec)
  local scale = State.Scale(picked) or State.Scale(State.DefaultRef(spec, State.Tree(group)))
  return ns.Talents.Apply(scale, State.Known(group), State.Race())
end

-- Users() -> who is scored with what: each equipment set and talent group, its spec and scale, and whether LOLA
-- guessed them. { { key = "set:<name>" | "group:<n>", who, kind, spec, scale (ref), guessed } }
function State.Users()
  local who = State.Character()
  local out = {}
  LOLA_DB.setSpecs, LOLA_DB.groupSpecs = LOLA_DB.setSpecs or {}, LOLA_DB.groupSpecs or {}
  for _, setId in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
    local name = C_EquipmentSet.GetEquipmentSetInfo(setId)
    if name then
      local pick = LOLA_DB.setSpecs[name] or {}
      local spec = ns.Specs.For(who.class, C_EquipmentSet.GetEquipmentSetAssignedSpec(setId), name, pick.spec)
      out[#out + 1] = {
        key = "set:" .. name,
        who = name,
        kind = "equipment set",
        spec = spec,
        scale = pick.scale or (spec and State.DefaultRef(spec, State.Tree(State.GroupFor(spec)))),
        guessed = pick.spec == nil,
      }
    end
  end
  local groups = GetNumSpecGroups and GetNumSpecGroups() or 1
  for group = 1, math.max(1, groups) do
    local points = State.Points(group)
    local tree = State.Tree(group)
    local pick = LOLA_DB.groupSpecs[group] or {}
    local spec = ns.Specs.For(who.class, tree, nil, pick.spec)
    out[#out + 1] = {
      key = "group:" .. group,
      who = group == 1 and "Primary" or "Secondary",
      kind = ("talents, %d/%d/%d"):format(points[1], points[2], points[3])
        .. (group == who.group and " \194\183 active" or ""),
      spec = spec,
      scale = pick.scale or (spec and State.DefaultRef(spec, tree)),
      guessed = pick.spec == nil,
      -- for the Scales tab's suggestions (Core/Suggest.lua)
      group = group,
      tree = tree,
      points = points,
      pickedSpec = pick.spec,
      pickedScale = pick.scale,
      guess = ns.Specs.For(who.class, tree, nil, nil),
    }
  end
  return out
end

-- Pick(key, spec, scale) -> keeps the player's pick for a set or talent group (nil leaves that part as it is)
function State.Pick(key, spec, scale)
  local kind, rest = key:match("^(%a+):(.+)$")
  local store = kind == "set" and "setSpecs" or "groupSpecs"
  LOLA_DB[store] = LOLA_DB[store] or {}
  local id = kind == "set" and rest or tonumber(rest)
  local pick = LOLA_DB[store][id] or {}
  if spec then
    pick.spec, pick.scale = spec, nil -- a new spec: its default scale until one is picked
  end
  if scale then
    pick.scale = scale
  end
  LOLA_DB[store][id] = pick
  State.Clear()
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
  LOLA_DB.setLinks = LOLA_DB.setLinks or {}
  local links = {}
  for slot, item in pairs(gear) do
    links[slot] = item.link
  end
  LOLA_DB.setLinks[name] = links
end

local function setGear(setId, name, isEquipped, wornGear)
  local ids = C_EquipmentSet.GetItemIDs(setId) or {}
  local links = LOLA_DB.setLinks and LOLA_DB.setLinks[name] or {}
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
  LOLA_DB.setSpecs = LOLA_DB.setSpecs or {}
  for _, setId in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
    local name, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setId)
    local tree = C_EquipmentSet.GetEquipmentSetAssignedSpec(setId)
    local pick = LOLA_DB.setSpecs[name] or {}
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
        bonuses = ns.Gear.Bonuses(LOLA_Data),
      }
    end
  end
  if #contexts == 0 then
    -- the player's pick for the active talent group (builds mix trees), else the guess from its points
    LOLA_DB.groupSpecs = LOLA_DB.groupSpecs or {}
    local pick = LOLA_DB.groupSpecs[who.group] or {}
    local spec = ns.Specs.For(who.class, who.tree, nil, pick.spec)
    local scale = spec and State.ScaleFor(spec, pick.scale)
    if scale then
      contexts[1] = {
        name = "",
        spec = spec,
        scale = scale,
        gear = wornGear,
        worn = true,
        canDualWield = who.canDualWield,
        bonuses = ns.Gear.Bonuses(LOLA_Data),
      }
    end
  end
  local mains = State.Mains(wornGear, contexts)
  for _, ctx in ipairs(contexts) do
    ctx.mains = mains
  end
  return contexts
end

-- Mains(wornGear, sets) -> the one-hand main hands the player owns: in the bags, worn, or in an equipment set
-- (bank included), each once; an off hand against a two-hander is scored with the best of them
function State.Mains(wornGear, sets)
  local out, seen = {}, {}
  local function take(item)
    if
      item
      and not seen[item.id]
      and (item.equipLoc == "INVTYPE_WEAPON" or item.equipLoc == "INVTYPE_WEAPONMAINHAND")
    then
      seen[item.id] = true
      out[#out + 1] = item
    end
  end
  for bag = 0, NUM_BAG_SLOTS or 4 do
    for index = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local id = C_Container.GetContainerItemID(bag, index)
      if id then
        take(State.Item(id, C_Container.GetContainerItemLink(bag, index)))
      end
    end
  end
  take(wornGear[16])
  for _, ctx in ipairs(sets) do
    take(ctx.gear[16])
  end
  for _, link in ipairs(State.Bank()) do
    local id = tonumber(link:match("item:(%d+)"))
    take(id and State.Item(id, link))
  end
  return out
end

local function who()
  return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- Bank() -> the item links in this character's bank, as LOLA saw it the last time the bank was open
function State.Bank()
  local banks = LOLA_DB.bank or {}
  return banks[who()] or {}
end

-- ScanBank(): remember what is in the bank (its own slots and its bags); the game shows it only while it is open
function State.ScanBank()
  local bags = { Enum and Enum.BagIndex and Enum.BagIndex.Bank or -1 }
  local first = (NUM_BAG_SLOTS or 4) + 1
  for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do
    bags[#bags + 1] = bag
  end
  local links = {}
  for _, bag in ipairs(bags) do
    for index = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local link = C_Container.GetContainerItemLink(bag, index)
      if link then
        links[#links + 1] = link
      end
    end
  end
  LOLA_DB.bank = LOLA_DB.bank or {}
  LOLA_DB.bank[who()] = links
end

-- Evaluate(id, link) -> item, rows; false when the character cannot use it or it has no slot, nil when the game
-- has not loaded it yet. Without LOLA Data nothing is scored (board "NoData").
function State.Evaluate(id, link)
  if not LOLA_Data then
    return false
  end
  local item = State.Item(id, link)
  if not item then
    if items[link or id] == false then
      return false
    end
    -- no stats yet, or no link to ask them with (a roll's item): its type alone can rule it out
    if C_Item.GetItemInfoInstant(id) and not ns.Usable.Check(fromGame(id), State.Character()) then
      return false
    end
    return nil
  end
  if not ns.Usable.Check(item, State.Character()) then
    return false
  end
  return item, ns.Upgrade.Evaluate(item, State.Contexts())
end
