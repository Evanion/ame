-- The game glue: a card per roll the game asks you about, kept current from the loot history, and the rolling
-- itself. docs/group-loot.md. What the in-game probe settled (build 1.60.1.71309, 2026-12-08):
--   * START_LOOT_ROLL carries a third value, the roll's key in the loot history (the same number as in the chat
--     link "|HlootHistory:<key>|h"), so it is the same on every client: it names the roll in the messages.
--   * LOOT_HISTORY_UPDATE_DROP fires for every player's choice while the roll runs, bosses and trash alike.
--   * CANCEL_LOOT_ROLL fires when your own roll is in (or the roll ends); LOOT_ROLLS_COMPLETE(key) when it is over.
local _, addon = ...
local ns = addon.GroupLoot
local L, Decide, P = ns.L, ns.Decide, ns.Protocol

local Rolls = { list = {}, byID = {}, byKey = {}, early = {}, classes = {} }
ns.Rolls = Rolls

local RESULT_SECONDS = 6 -- how long the winner stays on the card
local SETTLE = 0.5 -- "everyone has chosen" must hold this long before a held Off spec rolls Need: a peer's
-- "I switched to main spec" message may still be on its way
local AUTO_CHECK = 2 -- a roll LOLA sent by itself must be confirmed by the game within this
local CLICK_DEADLINE = 10 -- rule 3's deadline when rolling needs a click
local EARLY_SECONDS = 300
local TICK = 0.1
local TYPE = { pass = 0, ms = 1, greed = 2 } -- RollOnLoot's roll types

local function states()
  local e = Enum and Enum.EncounterLootDropRollState or {}
  return {
    [e.NeedMainSpec or 0] = "need",
    [e.NeedOffSpec or 1] = "need",
    [e.Transmog or 2] = "greed",
    [e.Greed or 3] = "greed",
    [e.Pass or 5] = "pass",
  }
end

function ns.ClassOf(name)
  return Rolls.classes[name]
end

-- The game's own roll frames stay where they are, shrunk to nothing: no code of theirs is called or replaced, so
-- nothing of the game's is tainted, and giving the rolls back is one call. The container and each roll frame are
-- shrunk, and shrunk again whenever one is shown: the game or another addon may put the size back.
local hiding = false
local hooked = {}
local function shrink(frame, hidden)
  pcall(frame.SetScale, frame, hidden and 0.001 or 1)
  pcall(frame.SetAlpha, frame, hidden and 0 or 1)
end
local function native(hidden)
  if hidden == nil then
    hidden = hiding
  end
  hiding = hidden
  local frames = { GroupLootContainer }
  for i = 1, NUM_GROUP_LOOT_FRAMES or 4 do
    frames[#frames + 1] = _G["GroupLootFrame" .. i]
  end
  for _, frame in ipairs(frames) do
    if hidden and not hooked[frame] and frame.HookScript then
      hooked[frame] = true
      frame:HookScript("OnShow", function(shown)
        if hiding then
          if shown.GetScale and shown:GetScale() > 0.01 then
            ns.Log("native", (shown.GetName and shown:GetName() or "?") .. " was back at full size")
          end
          shrink(shown, true)
        end
      end)
    end
    shrink(frame, hidden)
  end
end

-- D8: never left without a roll. Any error in LOLA hands the rolls back to the game's frames until the cards are
-- switched on again or the game is reloaded.
local function guard(fn, ...)
  if Rolls.broken then
    return
  end
  local ok, err = pcall(fn, ...)
  if not ok then
    Rolls.broken = true
    ns.Log("error", err)
    native(false)
    Rolls:Announce()
    pcall(ns.Frame.Show, ns.Frame, {})
    ns.Say(
      "stopped after an error; the game's own roll frames are back. /lola on starts the cards again. " .. tostring(err)
    )
  end
end
ns.Guard = guard

-- whether the cards are on: not switched off, not stopped after an error
function Rolls:Active()
  return not self.broken and not ns.DB().off
end

-- Tells the group when the cards come on or go off: a hello, or a goodbye. Not at login, where the hello of
-- entering the world says it.
function Rolls:Announce()
  local active = self:Active()
  if self.announced ~= nil and active ~= self.announced then
    if active then
      pcall(ns.Comm.Hello, ns.Comm)
    else
      pcall(ns.Comm.Bye, ns.Comm)
    end
  end
  self.announced = active
end

local function encounterOf(key)
  for _, encounter in ipairs(C_LootHistory.GetAllEncounterInfos() or {}) do
    for _, drop in ipairs(C_LootHistory.GetSortedDropsForEncounter(encounter.encounterID) or {}) do
      if drop.lootListKey == key then
        return encounter.encounterID
      end
    end
  end
  return nil
end

-- after a reload the game no longer says which drop a running roll is: the one for this item you have not rolled on
local function keyOf(link)
  local noRoll = Enum and Enum.EncounterLootDropRollState and Enum.EncounterLootDropRollState.NoRoll or 4
  for _, encounter in ipairs(C_LootHistory.GetAllEncounterInfos() or {}) do
    for _, drop in ipairs(C_LootHistory.GetSortedDropsForEncounter(encounter.encounterID) or {}) do
      local open = drop.playerRollState == noRoll and not drop.winner and not drop.allPassed
      if open and drop.itemHyperlink == link and not Rolls.byKey[drop.lootListKey] then
        return drop.lootListKey, encounter.encounterID
      end
    end
  end
  return nil
end

-- names of group members who are offline, under every form the game gives a name in
local function offline()
  local out = {}
  local raid = IsInRaid()
  for i = 1, GetNumGroupMembers() do
    local unit = (raid and "raid" or "party") .. i
    if UnitExists(unit) and not UnitIsConnected(unit) then
      local name = UnitName(unit)
      if name then
        out[name] = true
      end
      local full = GetUnitName and GetUnitName(unit, true)
      if full then
        out[full] = true
      end
    end
  end
  return out
end

local function finish(roll, info)
  if not info then
    return
  end
  local winner = info.winner
  if info.allPassed then
    roll.result = { allPassed = true }
  elseif winner and winner.playerName then
    roll.result = { winner = winner.playerName, kind = states()[winner.state], roll = winner.roll }
  end
  if roll.result then
    roll.done, roll.pending, roll.notice = true, false, nil
    roll.removeAt = GetTime() + RESULT_SECONDS
    local rollers = {}
    for _, name in ipairs(roll.players) do
      if roll.dis[name] then
        rollers[#rollers + 1] = name
      end
    end
    if roll.de and #rollers > 0 and roll.result.winner == roll.disenchanter and roll.result.kind == "greed" then
      -- it went to the disenchanter: the card stays until the materials are rolled for
      roll.removeAt = nil
      roll.materials = true
      roll.result.materials = ns.Materials:Begin(roll, roll.disenchanter, rollers, function()
        roll.materials = nil
        roll.removeAt = GetTime() + RESULT_SECONDS
        Rolls:Refresh()
      end)
    end
  end
end

-- who may roll and what they chose, from the loot history; returns the drop
function Rolls:Read(roll)
  if not roll.key then
    return nil
  end
  roll.encounter = roll.encounter or encounterOf(roll.key)
  if not roll.encounter then
    return nil
  end
  local info = C_LootHistory.GetSortedInfoForDrop(roll.encounter, roll.key)
  if type(info) ~= "table" then
    return nil
  end
  if roll.source == nil then
    -- trash drops sit under encounter 0, "Miscellaneous"; everything else is a boss's, and has its name
    local boss = roll.encounter ~= 0 and C_LootHistory.GetInfoForEncounter(roll.encounter)
    roll.source = boss and { kind = "boss", name = boss.encounterName } or false
    ns.Log(
      "roll",
      ("%s: encounter %s %s"):format(
        tostring(roll.name),
        tostring(roll.encounter),
        boss and tostring(boss.encounterName) or ""
      )
    )
  end
  local state, game = states(), {}
  for _, r in ipairs(info.rollInfos or {}) do
    local name = r.playerName
    if name then
      if not roll.seen[name] then
        roll.seen[name] = true
        roll.players[#roll.players + 1] = name
      end
      Rolls.classes[name] = r.playerClass
      game[name] = state[r.state]
      if r.isSelf then
        roll.me, ns.me = name, name
      end
    end
  end
  roll.game = game
  local mine = roll.me and game[roll.me]
  if mine then
    -- the game has your roll, however it was made (LOLA, a key binding, another addon)
    roll.done, roll.pending, roll.auto = true, false, nil
    roll.mine = roll.mine or (mine == "need" and "ms" or mine)
  end
  if roll.offered == nil and roll.me and #roll.players > 0 then
    roll.offered, roll.missing, roll.mismatched = Decide.Offered(roll.players, roll.me, ns.Comm:Protocols(), P.VERSION)
  end
  if roll.completed and not roll.result then
    finish(roll, info)
  end
  return info
end

function Rolls:Refresh()
  local now = GetTime()
  local views = {}
  local disenchanter = ns.Comm.de
  for i, roll in ipairs(self.list) do
    roll.timeLeft = math.max(0, roll.ends - now)
    -- Disenchant takes Greed's place: everyone runs LOLA, the disenchanter may roll on this, and the item is
    -- worth more disenchanted than at a vendor. Once offered on a roll it stays, whoever is named later.
    if not roll.de and roll.offered and roll.bop and roll.worth and disenchanter and roll.seen[disenchanter] then
      roll.de, roll.disenchanter = true, disenchanter
    end
    views[i] = ns.View.Build(roll)
  end
  ns.Frame:Show(views, function(index, key)
    guard(function()
      local roll = Rolls.list[index]
      if roll then
        Rolls:Choose(roll, key)
      end
    end)
  end)
end

function Rolls:Remove(roll)
  for i, other in ipairs(self.list) do
    if other == roll then
      table.remove(self.list, i)
      break
    end
  end
  self.byID[roll.id] = nil
  if roll.key then
    self.byKey[roll.key] = nil
  end
end

function Rolls:Tell(roll, choice)
  if roll.key then
    ns.Comm:Send(P.Choice(tostring(roll.key), choice))
  end
end

function Rolls:Start(rollID, rollTime, key)
  if self.byID[rollID] or ns.DB().off then
    return
  end
  local texture, name, count, quality, bop, canNeed, canGreed = GetLootRollItemInfo(rollID)
  if not name then
    ns.Log("roll", ("roll %s has no item"):format(tostring(rollID)))
    return
  end
  local link = GetLootRollItemLink(rollID)
  local left = (GetLootRollTimeLeft(rollID) or rollTime or 0) / 1000
  local duration = (rollTime or 0) / 1000
  local encounter
  if not key then
    key, encounter = keyOf(link)
  end
  local roll = {
    id = rollID,
    key = key,
    encounter = encounter,
    link = link,
    name = name,
    quality = quality,
    texture = texture,
    count = count,
    bop = bop and true or false,
    canNeed = canNeed and true or false,
    canGreed = canGreed and true or false,
    duration = duration > 0 and duration or left,
    ends = GetTime() + left,
    players = {},
    seen = {},
    game = {},
    held = {},
    dis = {}, -- name -> true: said Disenchant
  }
  roll.price = not roll.bop and ns.Price(link) or nil
  roll.signal = ns.Signal(link, roll.bop)
  self.list[#self.list + 1] = roll
  self.byID[rollID] = roll
  if key then
    self.byKey[key] = roll
    -- choices that arrived before the game told us about the roll
    local now = GetTime()
    for k, early in pairs(self.early) do
      if k == key then
        for who, choice in pairs(early.choices) do
          roll.held[who] = choice == "os" or nil
          roll.dis[who] = choice == "de" or nil
        end
        roll.worth = early.worth
      end
      if k == key or now - early.at > EARLY_SECONDS then
        self.early[k] = nil
      end
    end
  end
  self:Read(roll)
  if roll.bop and key and ns.Comm:Keeper() == ns.Comm.Me() and IsInGroup() then
    -- this client prices disenchants for the group: is this one worth more than its vendor price?
    local worth = ns.WorthDisenchanting(link)
    if worth ~= nil then
      roll.worth = worth
      ns.Comm:Send(P.Verdict(tostring(key), worth))
    end
  end
  self:Refresh()
end

-- what the others have done, for Decide.Held. A held peer the game shows a Need for is still "held": that Need is
-- their Off spec resolving, not a main spec roll.
local function others(roll)
  local out, gone = {}, nil
  for _, name in ipairs(roll.players) do
    if name ~= roll.me then
      local game = roll.game[name]
      local state
      if game == "need" then
        state = roll.held[name] and "held" or "need"
      elseif game then
        state = game
      elseif roll.held[name] then
        state = "held"
      else
        gone = gone or offline()
        state = gone[name] and "offline" or "none"
      end
      out[#out + 1] = state
    end
  end
  return out
end

-- Rolling needs a click here, or a roll LOLA sent was refused: hand the choice back, loudly.
local function prompt(roll, what)
  roll.mine, roll.resolved, roll.auto, roll.pending, roll.done = nil, nil, nil, false, false
  roll.yielded = nil
  roll.prompted = true
  if roll.me then
    roll.held[roll.me] = nil
  end
  roll.notice = what == "pass" and L.CLICK_PASS or L.CLICK_NEED
  if PlaySound then
    PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
  end
end

function Rolls:Resolve(roll, what)
  roll.resolved, roll.settle = true, nil
  roll.yielded = what == "pass" or nil
  if ns.DB().needsClick then
    prompt(roll, what)
  else
    roll.auto = GetTime()
    local ok, err = pcall(RollOnLoot, roll.id, what == "pass" and TYPE.pass or TYPE.ms)
    ns.Log("auto", ("%s on %s: %s"):format(what, tostring(roll.name), ok and "sent" or tostring(err)))
    if not ok then
      prompt(roll, what)
    end
  end
  self:Refresh()
end

-- a held Off spec: pass, Need, or keep waiting
function Rolls:Evaluate(roll)
  if roll.mine ~= "os" or roll.resolved or roll.done or roll.result then
    return
  end
  local now = GetTime()
  local left = roll.ends - now
  local deadline = ns.DB().needsClick and CLICK_DEADLINE or Decide.DEADLINE
  local what = Decide.Held(others(roll), left, deadline)
  if what == "pass" then
    self:Resolve(roll, "pass")
  elseif what == "need" then
    roll.settle = roll.settle or now
    if left <= deadline or now - roll.settle >= SETTLE then
      self:Resolve(roll, "need")
    end
  else
    roll.settle = nil
  end
end

-- a click on a card's button
function Rolls:Choose(roll, choice)
  if roll.done or roll.result then
    return
  end
  if choice == "os" then
    if not (roll.offered and roll.canNeed) then
      return
    end
    roll.mine, roll.resolved, roll.yielded, roll.notice, roll.pending = "os", nil, nil, nil, false
    if roll.me then
      roll.held[roll.me] = true
    end
    self:Tell(roll, "os")
    self:Refresh()
    self:Evaluate(roll)
    return
  end
  local kind = TYPE[choice]
  if choice == "de" then
    if not (roll.de and roll.canGreed) then
      return
    end
    -- the disenchanter takes it with a Greed; everyone else steps aside with a Pass
    kind = roll.me == roll.disenchanter and TYPE.greed or TYPE.pass
  end
  if not kind or (choice == "ms" and not roll.canNeed) or (choice == "greed" and not roll.canGreed) then
    return
  end
  roll.mine, roll.pending, roll.resolved, roll.yielded, roll.notice = choice, true, nil, nil, nil
  if roll.me then
    roll.held[roll.me] = nil
    roll.dis[roll.me] = choice == "de" or nil
  end
  -- after a prompt the Need is still the Off spec one: the peers must not read it as main spec
  if not roll.prompted then
    self:Tell(roll, choice)
  end
  RollOnLoot(roll.id, kind)
  self:Refresh()
end

-- the price keeper's word: is this item worth disenchanting?
function Rolls:OnVerdict(sender, key, worth)
  key = tonumber(key)
  if not key or sender ~= ns.Comm:Keeper() then
    return
  end
  local roll = self.byKey[key]
  if not roll then
    local early = self.early[key] or { at = GetTime(), choices = {} }
    self.early[key] = early
    early.worth = worth
    return
  end
  roll.worth = worth
  self:Refresh()
end

-- a peer's choice. Only Off spec matters: every other choice shows up in the game's own data.
function Rolls:OnChoice(name, key, choice)
  key = tonumber(key)
  if not key then
    return
  end
  local roll = self.byKey[key]
  if not roll then
    local early = self.early[key] or { at = GetTime(), choices = {} }
    self.early[key] = early
    early.choices[name] = choice
    return
  end
  roll.held[name] = choice == "os" or nil
  roll.dis[name] = choice == "de" or nil
  self:Refresh()
  self:Evaluate(roll)
end

-- your held Off specs, for someone who just said hello
function Rolls:Held()
  local out = {}
  for _, roll in ipairs(self.list) do
    if roll.key and roll.mine == "os" and not roll.resolved then
      out[#out + 1] = { tostring(roll.key), "os" }
    end
  end
  return out
end

function Rolls:Tick()
  local now = GetTime()
  local changed = false
  self.beat = (self.beat or 0) + 1
  for i = #self.list, 1, -1 do
    local roll = self.list[i]
    if (roll.removeAt and now >= roll.removeAt) or (now > roll.ends + 10 and not roll.materials) then
      self:Remove(roll)
      changed = true
    elseif roll.auto and not roll.done and now - roll.auto > AUTO_CHECK then
      -- the game did not take the roll LOLA sent from a timer: from now on, ask for a click
      ns.DB().needsClick = true
      ns.Log("auto", ("not confirmed on %s: rolls need a click here"):format(tostring(roll.name)))
      ns.Say("could not roll for you. Choose on the card; Off spec will ask for a click from now on.")
      prompt(roll, roll.yielded and "pass" or "need")
      changed = true
    elseif self.beat % 5 == 0 then
      self:Evaluate(roll)
    end
  end
  if changed then
    self:Refresh()
    return
  end
  for i, roll in ipairs(self.list) do
    if not roll.result then
      local left = math.max(0, roll.ends - now)
      ns.Frame:SetTime(i, ns.View.Time(left), roll.duration > 0 and math.min(1, left / roll.duration) or 0)
    end
  end
end

local handlers = {}

function handlers.START_LOOT_ROLL(rollID, rollTime, key)
  native()
  Rolls:Start(rollID, rollTime, type(key) == "number" and key or nil)
end

function handlers.CANCEL_LOOT_ROLL(rollID)
  local roll = Rolls.byID[rollID]
  if not roll then
    return
  end
  roll.done, roll.pending, roll.auto, roll.notice = true, false, nil, nil
  if not roll.key then
    roll.removeAt = GetTime() + 2 -- no loot history to tell us how it ends
  end
  Rolls:Refresh()
end

function handlers.CHAT_MSG_SYSTEM(text)
  ns.Materials:Chat(text)
end

function handlers.CANCEL_ALL_LOOT_ROLLS()
  for i = #Rolls.list, 1, -1 do
    if not Rolls.list[i].result then
      Rolls:Remove(Rolls.list[i])
    end
  end
  Rolls:Refresh()
end

-- "this item binds when picked up": the game's own question stands for a click, and is answered for a held Off
-- spec, where clicking Off spec was the answer
function handlers.CONFIRM_LOOT_ROLL(rollID, rollType)
  local roll = Rolls.byID[rollID]
  if roll and roll.auto then
    ConfirmLootRoll(rollID, rollType)
    C_Timer.After(0, function()
      if StaticPopup_Hide then
        StaticPopup_Hide("CONFIRM_LOOT_ROLL")
      end
    end)
  end
end

function handlers.LOOT_HISTORY_UPDATE_DROP(encounter, key)
  local roll = Rolls.byKey[key]
  if not roll then
    return
  end
  if roll.encounter ~= encounter then
    roll.encounter, roll.source = encounter, nil
  end
  Rolls:Read(roll)
  Rolls:Refresh()
  Rolls:Evaluate(roll)
end

function handlers.LOOT_ROLLS_COMPLETE(key)
  local roll = Rolls.byKey[key]
  if not roll then
    return
  end
  roll.completed = true
  roll.done, roll.pending, roll.auto = true, false, nil
  roll.removeAt = GetTime() + 1 -- unless the history names a winner: then the result stays a while
  Rolls:Read(roll)
  Rolls:Refresh()
end

-- rolls already running: after a reload, or when LOLA is switched on
function Rolls:Adopt()
  for _, rollID in ipairs(GetActiveLootRollIDs and GetActiveLootRollIDs() or {}) do
    self:Start(rollID, C_Loot and C_Loot.GetLootRollDuration and C_Loot.GetLootRollDuration(rollID), nil)
  end
end

function Rolls:Enable(on)
  ns.DB().off = not on or nil
  if on and not self.broken then
    native(true)
    self:Adopt()
  else
    native(false)
    for i = #self.list, 1, -1 do
      self:Remove(self.list[i])
    end
    self:Refresh()
  end
  self:Announce()
end

function handlers.PLAYER_LOGIN()
  Rolls:Enable(not ns.DB().off)
end

function handlers.PLAYER_ENTERING_WORLD()
  if not ns.DB().off then
    Rolls:Adopt()
  end
end

local frame = CreateFrame("Frame")
for event in pairs(handlers) do
  frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, ...)
  guard(handlers[event], ...)
end)
local since = 0
frame:SetScript("OnUpdate", function(_, elapsed)
  since = since + elapsed
  if since >= TICK and #Rolls.list > 0 then
    since = 0
    guard(Rolls.Tick, Rolls)
    guard(ns.Materials.Tick, ns.Materials)
  end
end)

-- Switch(on): the cards on or off, as the player asks: the Settings tab's check, /lola on and /lola off. Turning them
-- on also starts them again after an error: what was known of the rolls then is stale, so they are read afresh from the
-- game. Guarded: another error on the way gives the rolls back to the game again.
function Rolls:Switch(on)
  if self.broken then
    for i = #self.list, 1, -1 do
      self:Remove(self.list[i])
    end
    self.broken = false
  end
  guard(self.Enable, self, on)
end

-- Status() -> the line /lola status prints
function Rolls:Status()
  local line = ("version %s. Roll cards "):format(ns.Comm.Version())
  if self.broken then
    return line .. "stopped after an error: the game's own roll frames are back. /lola on starts the cards again."
  elseif ns.DB().off then
    return line .. "off: the game's own roll frames are used. /lola on turns them on."
  end
  line = line .. "on"
  local rest = IsInGroup() and GetNumGroupMembers() - 1 or 0
  if rest > 0 then
    local peers = 0
    for _ in pairs(ns.Comm.peers.list) do
      peers = peers + 1
    end
    line = line .. (": %d of %d others in your group have them too"):format(peers, rest)
  end
  return line .. "." .. (ns.DB().needsClick and " Off spec asks for a click here." or "")
end

-- Command(cmd) -> whether it was one of the cards' commands: on, off, status, de, de list (Core/Init.lua has /lola)
function ns.Command(cmd)
  if cmd == "off" or cmd == "on" then
    Rolls:Switch(cmd == "on")
    if not Rolls.broken then -- an error on the way has said so itself
      ns.Say(cmd == "on" and "on: rolls show on LOLA's cards." or "off: the game's own roll frames are back.")
    end
  elseif cmd == "status" then
    ns.Say(Rolls:Status())
  elseif cmd == "de list" then
    ns.Lists:Toggle("owed")
  elseif cmd == "de" then
    ns.Lists:Toggle("picker")
  else
    return false
  end
  return true
end
