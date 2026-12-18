-- A stubbed game, enough to load the UI files and draw cards: frames, textures and font strings that accept any
-- call and remember what the specs look at (shown, text, height, scripts, events).
local M = {}

local function object()
  local o = { scripts = {}, events = {}, shown = true, height = 0, width = 0 }
  local methods = {
    SetScript = function(self, name, fn)
      self.scripts[name] = fn
    end,
    GetScript = function(self, name)
      return self.scripts[name]
    end,
    RegisterEvent = function(self, event)
      if not next(self.events) then
        M.listeners[#M.listeners + 1] = self
      end
      self.events[event] = true
    end,
    Show = function(self)
      self.shown = true
    end,
    Hide = function(self)
      self.shown = false
    end,
    SetShown = function(self, v)
      self.shown = v and true or false
    end,
    IsShown = function(self)
      return self.shown
    end,
    SetText = function(self, t)
      self.text = t
    end,
    GetText = function(self)
      return self.text
    end,
    GetStringWidth = function(self)
      return #(self.text or "") * 6
    end,
    SetHeight = function(self, h)
      self.height = h
    end,
    GetHeight = function(self)
      return self.height
    end,
    SetWidth = function(self, w)
      self.width = w
    end,
    SetSize = function(self, w, h)
      self.width, self.height = w, h
    end,
    CreateTexture = function()
      return object()
    end,
    CreateFontString = function()
      return object()
    end,
  }
  return setmetatable(o, {
    __index = function(_, key)
      return methods[key] or function() end
    end,
  })
end

function M.install()
  M.listeners = {}
  M.frames = {}
  _G.CreateFrame = function(_, name)
    local f = object()
    if name then
      _G[name] = f
    end
    M.frames[#M.frames + 1] = f
    return f
  end
  _G.UIParent = object()
  _G.GameTooltip = object()
  _G.LOLA_DB = nil
  _G.LibStub = nil
  _G.RAID_CLASS_COLORS = nil
  _G.AzerothMercantileExchange = nil
  M.game()
end

-- The game's side of a group roll: a clock, timers, the group, addon messages, rolls and the loot history. The
-- specs set M.now, M.rolls, M.drops and M.group, and read M.sent and M.rolled.
function M.game()
  M.now, M.timers, M.sent, M.rolled, M.confirmed = 1000, {}, {}, {}, {}
  M.rolls, M.drops, M.group, M.said, M.encounter = {}, {}, {}, {}, nil
  _G.GetTime = function()
    return M.now
  end
  _G.print = function(text)
    M.said[#M.said + 1] = text
  end
  _G.strtrim = function(text)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
  end
  _G.C_Timer = {
    After = function(seconds, fn)
      M.timers[#M.timers + 1] = { at = M.now + seconds, fn = fn }
    end,
  }
  _G.C_AddOns = {
    GetAddOnMetadata = function()
      return "0.1.0"
    end,
  }
  _G.UnitName = function(unit)
    if unit == "player" then
      return "Me"
    end
    local member = M.group[tonumber(unit:match("%d+"))]
    return member and member.name
  end
  _G.UnitExists = function(unit)
    return M.group[tonumber(unit:match("%d+"))] ~= nil
  end
  _G.UnitIsConnected = function(unit)
    return not M.group[tonumber(unit:match("%d+"))].offline
  end
  _G.IsInGroup = function()
    return #M.group > 0
  end
  _G.IsInRaid = function()
    return #M.group > 5
  end
  _G.GetNumGroupMembers = function()
    return #M.group
  end
  _G.C_ChatInfo = {
    RegisterAddonMessagePrefix = function() end,
    SendAddonMessage = function(prefix, text, channel)
      M.sent[#M.sent + 1] = { prefix = prefix, text = text, channel = channel }
      return 0
    end,
  }
  _G.Enum = nil
  M.leader, M.enchanting, M.items, M.randoms = "Me", nil, {}, 0
  _G.UnitIsGroupLeader = function(unit)
    return (unit == "player" and "Me" or _G.UnitName(unit)) == M.leader
  end
  _G.GetProfessions = function()
    return M.enchanting and 1 or nil
  end
  _G.GetProfessionInfo = function()
    return "Enchanting", 0, M.enchanting, 300, 0, 0, 333
  end
  _G.RandomRoll = function(low, high)
    M.randoms = M.randoms + 1
    M.randomRange = { low, high }
  end
  _G.RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
  _G.time = os.time
  _G.UISpecialFrames = {}
  -- M.items[link] = { quality, level, vendor, classID }
  _G.C_Item = {
    GetItemInfo = function(link)
      local i = M.items[link]
      if i then
        return "x", link, i[1], i[2], 0, "", "", 1, "", 0, i[3], i[4]
      end
    end,
  }
  _G.GroupLootContainer = object()
  _G.GroupLootContainer.SetScale = function(self, scale)
    self.scale = scale
  end
  _G.SlashCmdList = {}
  _G.GetLootRollItemInfo = function(id)
    local r = M.rolls[id]
    if r then
      return 134400, r.name, r.count or 1, r.quality or 3, r.bop or false, r.canNeed ~= false, r.canGreed ~= false
    end
  end
  _G.GetLootRollItemLink = function(id)
    return M.rolls[id] and ("|Hitem:" .. id .. "|h[" .. M.rolls[id].name .. "]|h")
  end
  _G.GetLootRollTimeLeft = function(id)
    return M.rolls[id] and (M.rolls[id].left or 60) * 1000
  end
  _G.GetActiveLootRollIDs = function()
    local ids = {}
    for id in pairs(M.rolls) do
      ids[#ids + 1] = id
    end
    return ids
  end
  _G.RollOnLoot = function(id, kind)
    M.rolled[#M.rolled + 1] = { id = id, kind = kind }
  end
  _G.ConfirmLootRoll = function(id, kind)
    M.confirmed[#M.confirmed + 1] = { id = id, kind = kind }
  end
  -- M.drops[key] = { rolls = { { "Anna", 3 }, ... }, winner = { "Anna", 0, 87 }, allPassed = false }
  local function drop(key)
    local d = M.drops[key]
    if not d then
      return nil
    end
    local function info(r)
      return { playerName = r[1], state = r[2], roll = r[3], playerClass = "MAGE", isSelf = r[1] == "Me" }
    end
    local out =
      { lootListKey = key, itemHyperlink = d.link, playerRollState = 4, allPassed = d.allPassed, rollInfos = {} }
    for i, r in ipairs(d.rolls) do
      out.rollInfos[i] = info(r)
      if r[1] == "Me" then
        out.playerRollState = r[2]
      end
    end
    out.winner = d.winner and info(d.winner) or nil
    return out
  end
  _G.C_LootHistory = {
    GetAllEncounterInfos = function()
      return { { encounterID = M.encounter or 0 } }
    end,
    GetInfoForEncounter = function(id)
      return { encounterID = id, encounterName = "Warchief Rend Blackhand" }
    end,
    GetSortedDropsForEncounter = function()
      local out = {}
      for key in pairs(M.drops) do
        out[#out + 1] = drop(key)
      end
      return out
    end,
    GetSortedInfoForDrop = function(_, key)
      return drop(key)
    end,
  }
end

-- let seconds pass: due timers run, and every frame with an OnUpdate gets a tick each 0.1 s
function M.pass(seconds)
  local steps = math.floor(seconds / 0.1 + 0.5)
  for _ = 1, steps do
    M.now = M.now + 0.1
    local due = {}
    for i = #M.timers, 1, -1 do
      if M.timers[i].at <= M.now + 1e-9 then
        due[#due + 1] = table.remove(M.timers, i)
      end
    end
    for _, t in ipairs(due) do
      t.fn()
    end
    for _, f in ipairs(M.frames) do
      if f.scripts.OnUpdate then
        f.scripts.OnUpdate(f, 0.1)
      end
    end
  end
end

function M.fire(event, ...)
  for _, f in ipairs(M.listeners) do
    if f.events[event] and f.scripts.OnEvent then
      f.scripts.OnEvent(f, event, ...)
    end
  end
end

return M
