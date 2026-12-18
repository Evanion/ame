-- A small stand-in for the game, enough to load ROSE's files and drive it: frames that take any call, events,
-- timers moved by hand, bags and a bank made of slots, the cursor, a vendor, chat. After Azeroth Mercantile
-- Exchange's spec/helpers/wow.lua, cut down to what ROSE touches.
local M = {}

local function readToc(path)
  local files = {}
  for line in io.lines(path) do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") and not line:match("^Libs") then
      files[#files + 1] = (line:gsub("\\", "/"))
    end
  end
  return files
end

local function newObject()
  local o = { scripts = {}, shown = true, w = 100, h = 20, text = "" }
  local methods = {
    SetScript = function(self, name, fn)
      self.scripts[name] = fn
    end,
    HookScript = function(self, name, fn)
      local old = self.scripts[name]
      self.scripts[name] = function(...)
        if old then
          old(...)
        end
        fn(...)
      end
    end,
    RegisterEvent = function(self, e)
      M.listeners[e] = M.listeners[e] or {}
      M.listeners[e][self] = true
    end,
    Show = function(self)
      self.shown = true
    end,
    Hide = function(self)
      self.shown = false
    end,
    SetShown = function(self, v)
      self.shown = not not v
    end,
    IsShown = function(self)
      return self.shown
    end,
    SetSize = function(self, w, h)
      self.w, self.h = w, h
    end,
    SetWidth = function(self, w)
      self.w = w
    end,
    SetHeight = function(self, h)
      self.h = h
    end,
    GetWidth = function(self)
      return self.w
    end,
    GetHeight = function(self)
      return self.h
    end,
    SetText = function(self, t)
      self.text = t
    end,
    GetText = function(self)
      return self.text
    end,
    GetStringWidth = function(self)
      return #tostring(self.text or "") * 6
    end,
    GetParent = function(self)
      return self.parent
    end,
    SetParent = function(self, p)
      self.parent = p
    end,
    HasFocus = function()
      return false
    end,
    IsMovable = function()
      return true
    end,
    GetFrameLevel = function()
      return 1
    end,
    GetPoint = function()
      return "CENTER", nil, "CENTER", 0, 0
    end,
    CreateFontString = function(self)
      local fs = newObject()
      fs.parent = self
      return fs
    end,
    CreateTexture = function(self)
      local t = newObject()
      t.parent = self
      return t
    end,
    CreateMaskTexture = function()
      return newObject()
    end,
  }
  return setmetatable(o, {
    __index = function(_, key)
      return methods[key] or function() end
    end,
  })
end

-- Sets up the globals. opts: bags { [bag] = { size = n, [slot] = { id, count } } }, bank (the same, bags 6...),
-- money, stack { [id] = max stack }, names { [id] = name }, map
function M.setup(opts)
  opts = opts or {}
  M.listeners, M.timers, M.now, M.chat, M.notices = {}, {}, 0, {}, {}
  M.containers = {}
  for bag = 0, 5 do
    M.containers[bag] = { size = bag == 0 and 16 or 0 }
  end
  for bag = 6, 11 do
    M.containers[bag] = { size = 0 }
  end
  for bag, slots in pairs(opts.bags or {}) do
    M.containers[bag] = slots
  end
  M.money = opts.money or 0
  M.stack, M.names = opts.stack or {}, opts.names or {}
  M.map = opts.map or 1411
  M.cursor = nil
  M.merchant = nil
  M.lag, M.busy = nil, nil
  M.bought = {}

  _G.ROSE_DB, _G.ROSE_CharDB = nil, nil
  _G.CreateFrame = function(_, _, parent)
    local f = newObject()
    f.parent = parent
    return f
  end
  _G.UIParent = newObject()
  _G.GameTooltip = newObject()
  _G.DEFAULT_CHAT_FRAME = newObject()
  _G.DEFAULT_CHAT_FRAME.AddMessage = function(_, text)
    M.chat[#M.chat + 1] = text
  end
  _G.RaidWarningFrame = newObject()
  _G.ChatTypeInfo = { RAID_WARNING = {} }
  _G.RaidNotice_AddMessage = function(_, text)
    M.notices[#M.notices + 1] = text
  end
  _G.UISpecialFrames = {}
  _G.SlashCmdList = {}
  _G.GetLocale = function()
    return "enUS"
  end
  _G.NUM_BAG_SLOTS, _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4, 5
  _G.Enum = { BagIndex = {} }
  for i = 1, 6 do
    _G.Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i
  end
  _G.GetMoney = function()
    return M.money
  end
  _G.C_Timer = {
    After = function(seconds, fn)
      M.timers[#M.timers + 1] = { at = M.now + seconds, fn = fn }
    end,
  }
  _G.C_Map = {
    GetBestMapForUnit = function()
      return M.map
    end,
  }
  _G.C_Item = {
    GetItemInfo = function(id)
      local name = M.names[id]
      if name == false then
        return nil
      end
      name = name or ("Item " .. id)
      return name,
        "|cffffffff|Hitem:" .. id .. "|h[" .. name .. "]|h|r",
        1,
        1,
        1,
        "",
        "",
        M.stack[id] or 20,
        "",
        134400,
        0,
        0,
        0
    end,
    GetItemInfoInstant = function(id)
      return id, "", "", "", 134400, 0, 0
    end,
    GetItemMaxStackSizeByID = function(id)
      if M.names[id] == false then
        return nil
      end
      return M.stack[id] or 20
    end,
    RequestLoadItemDataByID = function(id)
      M.names[id] = nil -- loaded by the next look
    end,
  }
  local function slotOf(bag, slot)
    local c = M.containers[bag]
    return c and c[slot]
  end
  _G.C_Container = {
    GetContainerNumSlots = function(bag)
      return M.containers[bag] and M.containers[bag].size or 0
    end,
    GetContainerItemInfo = function(bag, slot)
      local s = slotOf(bag, slot)
      if not s then
        return nil
      end
      return { itemID = s.id, stackCount = s.count, isLocked = s.locked or false }
    end,
    GetContainerNumFreeSlots = function(bag)
      local c, free = M.containers[bag], 0
      for slot = 1, c and c.size or 0 do
        free = free + (c[slot] and 0 or 1)
      end
      return free, bag == 5 and 1 or 0
    end,
    -- pick up a slot's stack, or put the cursor's down (onto an empty slot or a stack of the same item)
    PickupContainerItem = function(bag, slot)
      local c = M.containers[bag]
      if not c or slot > c.size then
        return
      end
      if not M.cursor then
        local s = c[slot]
        if s then
          M.cursor = { id = s.id, count = s.count, from = { bag, slot }, all = true }
        end
        return
      end
      local cur, s = M.cursor, c[slot]
      local max = M.stack[cur.id] or 20
      if s and (s.id ~= cur.id or s.count + cur.count > max) then
        return -- would swap or overflow: the spec's game refuses
      end
      local src = M.containers[cur.from[1]]
      local from = src[cur.from[2]]
      from.count = from.count - cur.count
      if from.count <= 0 then
        src[cur.from[2]] = nil
      end
      if s then
        s.count = s.count + cur.count
      else
        c[slot] = { id = cur.id, count = cur.count }
      end
      M.cursor = nil
      M.dirty = true
    end,
    SplitContainerItem = function(bag, slot, count)
      local s = slotOf(bag, slot)
      if s and not M.cursor and count < s.count then
        M.cursor = { id = s.id, count = count, from = { bag, slot } }
      end
    end,
  }
  _G.GetCursorInfo = function()
    if M.cursor then
      return "item", M.cursor.id
    end
  end
  _G.ClearCursor = function()
    M.cursor = nil
  end
  _G.InCombatLockdown = function()
    return false
  end

  -- the vendor: M.merchant = { { id, price, stack, available, extended } }; M.busy = n refuses the next n calls
  _G.GetMerchantNumItems = function()
    return M.merchant and #M.merchant or 0
  end
  _G.GetMerchantItemID = function(i)
    return M.merchant[i] and M.merchant[i].id
  end
  _G.GetMerchantItemMaxStack = function(i)
    local id = M.merchant[i].id
    return M.names[id] == false and 1 or (M.stack[id] or 20)
  end
  _G.C_MerchantFrame = {
    GetItemInfo = function(i)
      local m = M.merchant[i]
      return {
        name = M.names[m.id] ~= false and (M.names[m.id] or ("Item " .. m.id)) or nil,
        price = m.price,
        stackCount = m.stack or 1,
        numAvailable = m.available or -1,
        hasExtendedCost = m.extended or false,
      }
    end,
  }
  _G.BuyMerchantItem = function(i, units)
    local m = M.merchant[i]
    M.bought[#M.bought + 1] = { id = m.id, units = units }
    if (M.busy or 0) > 0 then
      M.busy = M.busy - 1
      return
    end
    local cost = units / (m.stack or 1) * m.price
    if cost > M.money or units > (M.stack[m.id] or 20) then
      return
    end
    -- M.lag: the items arrive that many seconds later, the gold a moment after them
    local function arrive()
      M.give(m.id, units)
      M.dirty = true
      M.timers[#M.timers + 1] = {
        at = M.now + 0.1,
        fn = function()
          M.money = M.money - cost
        end,
      }
    end
    if M.lag then
      M.timers[#M.timers + 1] = { at = M.now + M.lag, fn = arrive }
    else
      arrive()
    end
  end
end

-- put units of an item into the bags, as the game does: started stacks first, then empty slots
function M.give(id, units)
  local max = M.stack[id] or 20
  for pass = 1, 2 do
    for bag = 0, 4 do
      local c = M.containers[bag]
      for slot = 1, c.size do
        local s = c[slot]
        if units > 0 and pass == 1 and s and s.id == id and s.count < max then
          local n = math.min(units, max - s.count)
          s.count, units = s.count + n, units - n
        elseif units > 0 and pass == 2 and not s then
          local n = math.min(units, max)
          c[slot] = { id = id, count = n }
          units = units - n
        end
      end
    end
  end
end

function M.count(id, first, last)
  local n = 0
  for bag = first or 0, last or 5 do
    local c = M.containers[bag]
    for slot = 1, c.size do
      if c[slot] and c[slot].id == id then
        n = n + c[slot].count
      end
    end
  end
  return n
end

function M.fire(event, ...)
  local listeners = {}
  for frame in pairs(M.listeners[event] or {}) do
    listeners[#listeners + 1] = frame
  end
  for _, frame in ipairs(listeners) do
    local fn = frame.scripts.OnEvent
    if fn then
      fn(frame, event, ...)
    end
  end
end

-- let time pass: timers run in order; a change to the bags is followed by BAG_UPDATE_DELAYED
function M.advance(seconds)
  local stop = M.now + seconds
  while true do
    if M.dirty then
      M.dirty = false
      M.fire("BAG_UPDATE_DELAYED")
    end
    local next
    for i, t in ipairs(M.timers) do
      if t.at <= stop and (not next or t.at < M.timers[next].at) then
        next = i
      end
    end
    if not next then
      break
    end
    local t = table.remove(M.timers, next)
    M.now = t.at
    t.fn()
  end
  M.now = stop
end

-- load the addon as the client does (the TOC's files, without the libraries) and log in
function M.load()
  local ns = {}
  for _, path in ipairs(readToc("ReagentOrderingAndSupplyExchange.toc")) do
    assert(loadfile(path))("ReagentOrderingAndSupplyExchange", ns)
  end
  M.fire("ADDON_LOADED", "ReagentOrderingAndSupplyExchange")
  return ns
end

-- the chat lines without colour codes and link markup
function M.said()
  local out = {}
  for i, line in ipairs(M.chat) do
    out[i] = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
  end
  return out
end

return M
