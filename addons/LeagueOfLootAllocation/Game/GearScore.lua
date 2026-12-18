-- GearScore in the game (G14, board "GearScore"): your score, other players' by inspecting them one at a time, the
-- group's list, a broker feed, the LeagueOfLootAllocation.GearScore API for other addons. With another
-- GearScore addon installed, LOLA shows no score lines of its own: that addon shows them.
local _, ns = ...

local GS = ns.GearScore
local Live = {}
ns.GearScoreLive = Live

local OTHERS = { "Gearscore_Forever", "GearScore", "GearScoreLite", "TacoTip" }
local TTL = 300 -- seconds before a player is read again
local THROTTLE = 1.5 -- seconds between inspects
local cache = {} -- guid -> { score, ilvl, name, class, spec, time }
local listeners = {}
local queue, lastInspect, waiting = {}, 0, nil
local INSPECTS = 3 -- inspects of one player that may come back empty before LOLA leaves them alone
local REST = 15 -- for this many seconds
local rested = {} -- guid -> when the last of those came back empty

-- Other() -> the name of another GearScore addon that is loaded, or nil
function Live.Other()
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
  for _, name in ipairs(OTHERS) do
    if loaded and loaded(name) then
      return name
    end
  end
end

-- hidden(v): the game hides this value from addons (a world tooltip's unit, some GUIDs in combat)
local function hidden(v)
  return issecretvalue and issecretvalue(v)
end

-- open(v) -> the value, or nil when the game hides it
local function open(v)
  if not hidden(v) then
    return v
  end
end

-- tokenOf(guid, unit): a unit token that still names this player, or nil (the mouse moved on)
local function tokenOf(guid, unit)
  local token = UnitTokenFromGUID and UnitTokenFromGUID(guid)
  if token and not hidden(token) then
    return token
  end
  local now = unit and UnitGUID(unit)
  if now and not hidden(now) and now == guid then
    return unit
  end
end

-- read(unit) -> score, item level, whether every item's data was there, whether the game gave any gear at all
local function read(unit)
  local items, complete, any = {}, true, false
  for slot = 1, 18 do
    local link = GetInventoryItemLink(unit, slot)
    if link then
      any = true
      local _, _, quality, level, _, _, _, _, equipLoc = C_Item.GetItemInfo(link)
      if quality then
        local real = C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link)
        items[slot] = { level = real or level, quality = quality, equipLoc = equipLoc }
      else
        complete = false
      end
    elseif GetInventoryItemID(unit, slot) then
      any, complete = true, false
    end
  end
  local _, class = UnitClass(unit)
  local score, ilvl = GS.Total(items, class == "HUNTER")
  return score, ilvl, complete, any
end

local function notify(guid, entry)
  for _, fn in ipairs(listeners) do
    pcall(fn, guid, entry)
  end
end

local function specName(unit)
  local id = GetInspectSpecialization and GetInspectSpecialization(unit)
  local name = id and id > 0 and GetSpecializationInfoByID and select(2, GetSpecializationInfoByID(id))
  return name or (UnitClass(unit))
end

-- store(unit, guid, done): reads an inspected player into the cache, again while item data is missing, then calls
-- done(whether the game gave no gear). No gear is never a score of 0: the inspect was cleared by another addon.
local function store(unit, guid, done, tries)
  tries = tries or 0
  local score, ilvl, complete, any = read(unit)
  if not (complete and any) and tries < (any and 8 or 2) then
    C_Timer.After(0.4, function()
      local token = tokenOf(guid, unit)
      if token then
        store(token, guid, done, tries + 1)
      elseif done then
        done(false)
      end
    end)
    return
  end
  if not any then
    if done then
      done(true)
    end
    return
  end
  local _, class = UnitClass(unit)
  cache[guid] =
    { score = score, ilvl = ilvl, name = UnitName(unit), class = class, spec = specName(unit), time = GetTime() }
  notify(guid, cache[guid])
  if done then
    done(false)
  end
end

-- isMe(unit): a token such as "mouseover" that names you
local function isMe(unit)
  return open(UnitIsUnit(unit, "player")) and true or false
end

-- Entry(unit or guid) -> { score, ilvl, name, class, spec } or nil. The player is always read.
function Live.Entry(who)
  local isGuid = who and who:find("^Player%-")
  if who and (who == "player" or who == UnitGUID("player") or (not isGuid and isMe(who))) then
    local score, ilvl = read("player")
    local _, class = UnitClass("player")
    return {
      score = score,
      ilvl = ilvl,
      name = UnitName("player"),
      class = class,
      spec = ns.Specs.Name(ns.Specs.For(class, ns.State.Tree())),
    }
  end
  local guid = who and (isGuid and who or UnitGUID(who))
  if hidden(guid) then
    return -- the game hides who this is (combat, a world tooltip): nothing to read
  end
  local e = guid and cache[guid]
  if e and GetTime() - e.time < TTL then
    return e
  end
end

local function pump()
  if waiting or InCombatLockdown() or (InspectFrame and InspectFrame:IsShown()) then
    return
  end
  if GetTime() - lastInspect < THROTTLE then
    return
  end
  while #queue > 0 do
    local q = table.remove(queue, 1)
    local guid, unit = q.guid, tokenOf(q.guid, q.unit)
    if unit and not Live.Entry(guid) and CanInspect(unit) and UnitIsConnected(unit) then
      waiting, lastInspect = { unit = unit, guid = guid, empty = q.empty }, GetTime()
      NotifyInspect(unit)
      return
    end
  end
end

-- Want(unit): read this player when the throttle allows
function Live.Want(unit)
  if not unit or not open(UnitIsPlayer(unit)) or isMe(unit) then
    return
  end
  local guid = open(UnitGUID(unit))
  if not guid or Live.Entry(guid) or (waiting and waiting.guid == guid) then
    return
  end
  if rested[guid] and GetTime() - rested[guid] < REST then
    return
  end
  for _, q in ipairs(queue) do
    if q.guid == guid then
      q.unit = unit
      pump()
      return
    end
  end
  queue[#queue + 1] = { guid = guid, unit = unit } -- the guid: "mouseover" names someone else a moment later
  pump()
end

-- finish(w, empty): an inspect is read, or given up. Only now may the game forget it: item data can come late.
local function finish(w, empty)
  if waiting == w then
    waiting = nil
  end
  if not (InspectFrame and InspectFrame:IsShown()) then
    ClearInspectPlayer()
  end
  if empty then -- another addon cleared it first: ask again, a few times
    local n = (w.empty or 0) + 1
    if n < INSPECTS then
      queue[#queue + 1] = { guid = w.guid, unit = w.unit, empty = n }
    else
      rested[w.guid] = GetTime()
    end
  end
end

-- a group member, read only with the setting on (Settings tab: "Inspect your group")
local function wantMember(unit)
  if ns.Settings.Get("inspect") then
    Live.Want(unit)
  end
end

-- Group() -> the group's members (not you): { unit, entry? }, in order
function Live.Group()
  local out = {}
  local raid = IsInRaid()
  local n = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
  for i = 1, n do
    local unit = (raid and "raid" or "party") .. i
    if UnitExists(unit) and not UnitIsUnit(unit, "player") then
      out[#out + 1] = { unit = unit, entry = Live.Entry(unit) }
    end
  end
  return out
end

local function colored(score)
  return "|cff" .. GS.Hex(score) .. score .. "|r"
end

local function classColored(name, class)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  return c and ("|c%s%s|r"):format(c.colorStr, name or "?") or (name or "?")
end

-- GroupTip(tooltip): you, then your group (board "Broker feed and the group")
function Live.GroupTip(tt)
  tt:AddLine("LOLA \194\183 GearScore", 1, 1, 1)
  local me = Live.Entry("player")
  tt:AddLine("You", 0.81, 0.8, 0.78)
  tt:AddDoubleLine(
    classColored(me.name, me.class) .. "  |cff9a9fa8" .. (me.spec or "") .. "|r",
    colored(me.score) .. "  |cff9a9fa8iLvl " .. me.ilvl .. "|r"
  )
  local group = Live.Group()
  if #group > 0 then
    local seen, total = 0, 0
    for _, m in ipairs(group) do
      if m.entry then
        seen, total = seen + 1, total + m.entry.score
      end
    end
    tt:AddLine(" ")
    tt:AddLine(("Your group, %d of %d read"):format(seen, #group), 0.81, 0.8, 0.78)
    for _, m in ipairs(group) do
      local _, class = UnitClass(m.unit)
      local name = classColored(UnitName(m.unit), class)
      if m.entry then
        tt:AddDoubleLine(
          name .. "  |cff9a9fa8" .. (m.entry.spec or "") .. "|r",
          colored(m.entry.score) .. "  |cff9a9fa8iLvl " .. m.entry.ilvl .. "|r"
        )
      else
        wantMember(m.unit)
        local why = (UnitIsConnected(m.unit) and CanInspect(m.unit)) and "reading\226\128\166" or "out of range"
        if not ns.Settings.Get("inspect") then
          why = "not read"
        end
        tt:AddDoubleLine(name, "|cff9a9fa8" .. why .. "|r")
      end
    end
    if seen > 0 then
      tt:AddLine(" ")
      tt:AddDoubleLine("Average", colored(math.floor((total + me.score) / (seen + 1))), 0.81, 0.8, 0.78)
    end
  end
  tt:AddLine(" ")
  tt:AddLine("Click: open LOLA   Right-click: settings", 0.6, 0.62, 0.66)
end

-- the broker feed: your score as text, the group in its tooltip
local broker
local function updateBroker()
  if broker then
    broker.text = "GS " .. colored(Live.Entry("player").score)
  end
end

local pendingTip -- the GUID of the player on GameTooltip whose score is still being read

local function tipLines(tooltip, e)
  tooltip:AddDoubleLine("GearScore", colored(e.score), 0.81, 0.8, 0.78)
  tooltip:AddDoubleLine("Item level", tostring(e.ilvl), 0.81, 0.8, 0.78, 1, 1, 1)
end

-- tipPlayer(tooltip, data) -> the unit and GUID of the player a tooltip shows, as far as the game tells. A world
-- tooltip can hide its unit or have none: then the tooltip's own GUID and "mouseover" say who it is.
local function tipPlayer(tooltip, data)
  local guid = open(data and data.guid)
  local _, named = tooltip:GetUnit()
  local unit = open(named)
  if not unit then
    if guid then
      unit = tokenOf(guid, "mouseover")
    elseif open(UnitExists("mouseover")) then
      unit = "mouseover"
    end
  end
  if unit and not open(UnitIsPlayer(unit)) then
    return
  end
  guid = guid or (unit and open(UnitGUID(unit)))
  if guid and not guid:find("^Player%-") then
    return
  end
  return unit, guid
end

-- a player's tooltip, when no other GearScore addon is in
local function onUnit(tooltip, data)
  if tooltip ~= GameTooltip or Live.Other() or not ns.Settings.Get("playerTips") then
    return
  end
  local unit, guid = tipPlayer(tooltip, data)
  local e = Live.Entry(guid) or Live.Entry(unit)
  if not e then
    pendingTip = guid -- the lines come when the inspect answers
    Live.Want(unit)
    return
  end
  tipLines(tooltip, e)
end

-- the tooltip still shows the player just read: add the lines now
local function onRead(guid, entry)
  if pendingTip and guid == pendingTip and GameTooltip:IsShown() then
    pendingTip = nil
    tipLines(GameTooltip, entry)
    GameTooltip:Show() -- resize to the new lines
  end
end

-- the line above the weapon slots of the character and inspect windows (board "Character and inspect windows"), on a
-- dark strip so it reads over any model. It belongs to the window's item slots, so it hides with them (the pet's page).
local lines = {} -- the slots' frame -> its line
local function windowLine(slots, entry, ...)
  if not slots then
    return
  end
  local line = lines[slots]
  if not entry or Live.Other() or not ns.Settings.Get("gsLines") then
    if line then
      line:Hide()
    end
    return
  end
  if not line then
    line = CreateFrame("Frame", nil, slots)
    line:SetHeight(20)
    line:SetPoint("BOTTOM", ...)
    local strip = line:CreateTexture(nil, "BACKGROUND")
    strip:SetAllPoints()
    strip:SetColorTexture(0, 0, 0, 0.65)
    line.text = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    line.text:SetPoint("CENTER")
    lines[slots] = line
  end
  line.text:SetText(("GearScore %s |cff9a9fa8\194\183 iLvl %d|r"):format(colored(entry.score), entry.ilvl))
  line:SetWidth(line.text:GetStringWidth() + 16)
  line:Show()
end

-- the character window's weapon slots stand 30 above the model's foot and are 37 high; with the ammo slot they are not
-- centred, so the line is placed from the model
local function characterLine()
  local model = _G.CharacterModelScene
  if model and model:IsVisible() then
    windowLine(_G.PaperDollItemsFrame, Live.Entry("player"), model, "BOTTOM", 0, 77)
  end
end

-- the inspect window's three are centred: the line stands on the middle one
local function inspectLine()
  local slot = _G.InspectSecondaryHandSlot
  if slot then
    local unit = InspectFrame and InspectFrame:IsShown() and InspectFrame.unit
    windowLine(_G.InspectPaperDollItemsFrame, unit and Live.Entry(unit), slot, "TOP", 0, 10)
  end
end

local function onEvent(_, event, guid)
  if event == "INSPECT_READY" then
    if hidden(guid) then
      return
    end
    local shown = InspectFrame and InspectFrame:IsShown() and InspectFrame.unit
    local shownGuid = shown and UnitGUID(shown)
    if waiting and waiting.guid == guid then
      local w = waiting
      local unit = tokenOf(guid, w.unit)
      if w.reading then
        inspectLine()
        return -- someone else asked for the same player: the read under way sees it
      end
      w.reading = true
      if unit then
        store(unit, guid, function(empty)
          finish(w, empty)
        end)
      else
        finish(w, false)
      end
    elseif shownGuid and not hidden(shownGuid) and shownGuid == guid then -- the inspect window: read its player
      store(shown, guid)
    end
    inspectLine() -- someone else in the window: the last player's line goes until theirs is read
  elseif event == "PLAYER_EQUIPMENT_CHANGED" then
    updateBroker()
    characterLine()
    notify(UnitGUID("player"), Live.Entry("player"))
  elseif event == "GROUP_ROSTER_UPDATE" then
    for _, m in ipairs(Live.Group()) do
      wantMember(m.unit)
    end
  end
end

-- Lines(): the lines on the character and inspect windows again (a setting changed)
function Live.Lines()
  characterLine()
  inspectLine()
end

function Live.Install()
  local frame = CreateFrame("Frame")
  frame:SetScript("OnEvent", onEvent)
  frame:RegisterEvent("INSPECT_READY")
  frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  frame:RegisterEvent("GROUP_ROSTER_UPDATE")
  if PaperDollFrame then
    PaperDollFrame:HookScript("OnShow", characterLine)
  end
  listeners[#listeners + 1] = function(guid, entry)
    inspectLine()
    onRead(guid, entry)
  end
  GameTooltip:HookScript("OnTooltipCleared", function()
    pendingTip = nil
  end)
  C_Timer.NewTicker(THROTTLE, function()
    if waiting and not waiting.reading and GetTime() - lastInspect > 5 then
      waiting = nil -- the server never answered: move on
    end
    pump()
  end)
  if TooltipDataProcessor then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, onUnit)
  end
  local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
  if ldb then
    broker = ldb:NewDataObject("LOLA", {
      type = "data source",
      label = "LOLA",
      icon = "Interface\\AddOns\\LeagueOfLootAllocation\\media\\Icon",
      text = "GS",
      OnClick = function(_, button)
        if button == "RightButton" then
          ns.Window:ShowTab("settings")
        else
          ns.Window:Toggle()
        end
      end,
      OnTooltipShow = Live.GroupTip,
    })
    Live.broker = broker
  end
  updateBroker()
end

-- the API other addons read, on the global LeagueOfLootAllocation:
--   .GearScore(unit or GUID) -> score, r, g, b, item level; nil when the player is not read yet (the call asks for it)
--   .OnGearScore(fn): fn(guid, { score, ilvl, name, class, spec }) on each new score
_G.LeagueOfLootAllocation = _G.LeagueOfLootAllocation or {}
function _G.LeagueOfLootAllocation.GearScore(who)
  local e = Live.Entry(who)
  if not e then
    if who and not who:find("^Player%-") then
      Live.Want(who)
    end
    return nil
  end
  local r, g, b = GS.Color(e.score)
  return e.score, r, g, b, e.ilvl
end

function _G.LeagueOfLootAllocation.OnGearScore(fn)
  listeners[#listeners + 1] = fn
end

-- Print(): /lola gs
function Live.Print()
  local me = Live.Entry("player")
  print(("|cff4fb477LOLA|r GearScore %s, item level %d"):format(colored(me.score), me.ilvl))
  for _, m in ipairs(Live.Group()) do
    local e = m.entry
    print(
      ("  %s %s"):format(
        UnitName(m.unit) or "?",
        e and (colored(e.score) .. ", item level " .. e.ilvl) or "not read yet"
      )
    )
    if not e then
      wantMember(m.unit)
    end
  end
end
