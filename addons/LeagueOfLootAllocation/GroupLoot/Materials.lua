-- Who gets the materials of an item that went to the group's disenchanter: everyone who clicked Disenchant does a
-- visible /roll, every client reads the rolls from chat, and the highest takes them. The disenchanter's client
-- keeps the list of what is owed (LOLA_DB.groupLoot.owed). docs/group-loot.md D11, D12.
local _, addon = ...
local ns = addon.GroupLoot

local Materials = { pending = {}, mine = {} }
ns.Materials = Materials

local WAIT = 15 -- seconds to collect an item's rolls before settling with the ones that came
local SPACING = 0.4 -- between your own rolls, when several items finish together
-- The range of a materials roll. Not 1-100: that is what people type, and what other loot addons read, so a roll
-- for something else is never taken for this one.
local LOW, HIGH = 1, 1000
Materials.LOW, Materials.HIGH = LOW, HIGH

-- "%s rolls %d (%d-%d)" as a pattern
local function pattern()
  local text = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
  text = text:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
  return "^" .. text:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
end

local function settle(entry)
  for i, other in ipairs(Materials.pending) do
    if other == entry then
      table.remove(Materials.pending, i)
      break
    end
  end
  local to, best = nil, nil
  for _, name in ipairs(entry.order) do -- in the order the rolls came: a tie goes to the first
    if not best or entry.got[name] > best then
      to, best = name, entry.got[name]
    end
  end
  to = to or entry.disenchanter -- nobody's roll arrived: the disenchanter keeps them
  entry.materials.to, entry.materials.roll = to, best
  if entry.disenchanter == ns.Comm.Me() and to ~= entry.disenchanter then
    local db = ns.DB()
    db.owed = db.owed or {}
    db.owed[#db.owed + 1] = { to = to, link = entry.link, name = entry.name, roll = best, at = time() }
    if ns.Lists then
      ns.Lists:Update()
    end
  end
  entry.done(to, best)
end

-- rollers: the names who clicked Disenchant; done(to, roll) is called once it is settled.
-- Returns the table the result is written into ({ to, roll }), for the card.
function Materials:Begin(item, disenchanter, rollers, done)
  local entry = {
    link = item.link,
    name = item.name,
    disenchanter = disenchanter,
    rollers = {},
    got = {},
    order = {},
    count = #rollers,
    materials = {},
    done = done,
    deadline = GetTime() + WAIT,
  }
  for _, name in ipairs(rollers) do
    entry.rollers[name] = true
  end
  self.pending[#self.pending + 1] = entry
  if entry.count <= 1 then
    settle(entry) -- a lone click: theirs, no roll
    return entry.materials
  end
  if entry.rollers[ns.Comm.Me()] then
    -- one /roll per item, a moment apart, in the order the items finished: every client matches a player's n-th
    -- roll to that player's n-th waiting item
    local after = math.max(0, (self.nextRoll or 0) - GetTime())
    self.nextRoll = GetTime() + after + SPACING
    C_Timer.After(after, function()
      local ok, err = pcall(RandomRoll, LOW, HIGH)
      if not ok then
        ns.Log("roll", "/roll failed: " .. tostring(err))
        ns.Say(
          ("could not /roll for you: type /roll %d-%d for the materials of %s"):format(
            LOW,
            HIGH,
            tostring(entry.link or entry.name)
          )
        )
      end
    end)
  end
  return entry.materials
end

-- a system chat line: someone's /roll 1-1000 counts for their first waiting item, and no other range does
function Materials:Chat(text)
  if #self.pending == 0 or type(text) ~= "string" then
    return
  end
  local name, roll, low, high = text:match(pattern())
  if not name or tonumber(low) ~= LOW or tonumber(high) ~= HIGH then
    return
  end
  for _, entry in ipairs(self.pending) do
    if entry.rollers[name] and not entry.got[name] then
      entry.got[name] = tonumber(roll)
      entry.order[#entry.order + 1] = name
      if #entry.order >= entry.count then
        settle(entry)
      end
      return
    end
  end
end

function Materials:Tick()
  local now = GetTime()
  for i = #self.pending, 1, -1 do
    local entry = self.pending[i]
    if now >= entry.deadline then
      settle(entry)
    end
  end
end

-- what the disenchanter owes, by player: { { to = name, items = { owed entry, ... } }, ... }
function Materials.Owed()
  local out, byName = {}, {}
  for index, entry in ipairs(ns.DB().owed or {}) do
    local group = byName[entry.to]
    if not group then
      group = { to = entry.to, items = {} }
      byName[entry.to] = group
      out[#out + 1] = group
    end
    entry.index = index
    group.items[#group.items + 1] = entry
  end
  return out
end

-- handed over: off the list
function Materials.Given(entry)
  for i, other in ipairs(ns.DB().owed or {}) do
    if other == entry then
      table.remove(ns.DB().owed, i)
      break
    end
  end
  if ns.Lists then
    ns.Lists:Update()
  end
end

function Materials.Clear()
  ns.DB().owed = {}
  if ns.Lists then
    ns.Lists:Update()
  end
end
