-- The guild side: which guild's list is in use, who is an officer, and the changes a member makes.
--
--   Guild.Key() -> "<guild>-<realm>" or nil            Guild:List() -> the list in use, or nil outside a guild
--   Guild:IsOfficer(name) -> true | false | nil (the roster cannot say)
--   Guild:CanChange(entry) -> true, or false and why    removing an entry, editing its note
--   Guild:Add(name, note), Guild:Remove(key), Guild:SetNote(key, note) -> entry or nil (the reason is printed)
--   Guild:OptOut(key, on), Guild:IsOptedOut(key)
--   Guild:Blocked(name) -> the entry that blocks this player for me, or nil
local _, ns = ...
local L = ns.L
local List = ns.List

local Guild = { ranks = {}, officers = 2 }
ns.Guild = Guild

Guild.OFFICERS = 2 -- how many ranks from the top are officers, unless the guild information says otherwise
Guild.ROSTER_EVERY = 30 -- seconds between reads of the roster (updates fire whenever anyone logs on or off)

-- "NORA officers: 3" on a line of the guild information (only officers can edit it) -> 3. "Blacklist officers: 3",
-- from before the addon was named NORA, counts too
function Guild.ParseOfficers(text)
  if type(text) ~= "string" then
    return nil
  end
  for line in (text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    local name, n = line:lower():match("^%s*(%a+)%s+officers%s*:%s*(%d+)%s*$")
    n = (name == "nora" or name == "blacklist") and tonumber(n) or nil
    if n and n >= 1 and n <= 10 then
      return n
    end
  end
  return nil
end

function Guild.Key()
  if not (IsInGuild and IsInGuild() and GetGuildInfo) then
    return nil
  end
  local name, _, _, realm = GetGuildInfo("player")
  if type(name) ~= "string" or name == "" then
    return nil
  end
  return name .. "-" .. ((realm and realm ~= "") and realm or ns.Realm())
end

function Guild.Name()
  local name = GetGuildInfo and IsInGuild and IsInGuild() and GetGuildInfo("player")
  return type(name) == "string" and name or nil
end

-- the guild changed (login, joined, left): switch lists. A list left behind is kept, unused.
function Guild:Update()
  if not ns.db then
    return
  end
  local key = Guild.Key()
  if key == self.key then
    return
  end
  self.key = key
  self.list = nil
  self.ranks, self.loaded = {}, false
  if ns.sync then
    ns.sync:Reset()
  end
  if key then
    local store = ns.db.guilds[key] or {}
    ns.db.guilds[key] = store
    self.list = List.New(store, ns.Realm())
    self.list:DropStale(ns.Now(), ns.Me())
    self.list:Prune(ns.Now())
    store.seen = ns.Now()
    self:AskRoster()
  end
  ns.Fire("NORA_CHANGED")
end

function Guild:List()
  return self.list
end

-- ------------------------------------------------------------------------------------------------ roster

function Guild:AskRoster()
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    pcall(C_GuildInfo.GuildRoster)
  elseif _G.GuildRoster then
    pcall(_G.GuildRoster)
  end
end

-- The game blocks reading the guild information in combat and in instances: wait for later.
local function infoBlocked()
  if InCombatLockdown and InCombatLockdown() then
    return true
  end
  if IsInInstance then
    local inside, kind = IsInInstance()
    return inside and kind ~= "none" or false
  end
  return false
end

function Guild:ReadRoster()
  if not self.key or not (GetNumGuildMembers and GetGuildRosterInfo) then
    return
  end
  local ranks, n = {}, 0
  for i = 1, GetNumGuildMembers() or 0 do
    local ok, name, _, rank = pcall(GetGuildRosterInfo, i)
    local key = ok and type(name) == "string" and type(rank) == "number" and List.Key(name, ns.Realm())
    if key then
      ranks[key] = rank
      n = n + 1
    end
  end
  if n > 0 then
    self.ranks, self.loaded = ranks, true
  end
  if not infoBlocked() then
    local read = (C_GuildInfo and C_GuildInfo.GetInfoText) or _G.GetGuildInfoText
    local ok, text = pcall(read or function() end)
    self.officers = ok and Guild.ParseOfficers(text) or Guild.OFFICERS
  end
  self.readAt = GetTime and GetTime() or 0
end

function Guild:RosterChanged()
  local now = GetTime and GetTime() or 0
  local wait = self.readAt and self.readAt + Guild.ROSTER_EVERY - now or 0
  if wait <= 0 then
    self:ReadRoster()
    ns.Fire("NORA_CHANGED")
  elseif not self.timer then
    self.timer = true
    ns.After(wait, function()
      self.timer = nil
      self:ReadRoster()
      ns.Fire("NORA_CHANGED")
    end)
  end
end

-- my own rank comes with the guild itself, so it is known before the roster is
local function myRank()
  if GetGuildInfo then
    local _, _, rank = GetGuildInfo("player")
    return type(rank) == "number" and rank or nil
  end
end

function Guild:IsOfficer(name)
  local key = List.Key(name, ns.Realm())
  local rank
  if key and key == List.Key(ns.Me(), ns.Realm()) then
    rank = myRank()
  end
  rank = rank or (key and self.ranks[key])
  if rank == nil then
    return nil
  end
  return rank < (self.officers or Guild.OFFICERS)
end

-- the names of the officer ranks, for the Settings tab
function Guild:OfficerRanks()
  local out = {}
  for i = 1, self.officers or Guild.OFFICERS do
    local name = GuildControlGetRankName and GuildControlGetRankName(i)
    if type(name) == "string" and name ~= "" then
      out[#out + 1] = name
    end
  end
  return out
end

-- ------------------------------------------------------------------------------------------------ changes

function Guild:CanChange(entry)
  local realm = ns.Realm()
  if List.Key(entry.by, realm) == List.Key(ns.Me(), realm) or self:IsOfficer(ns.Me()) then
    return true
  end
  return false, L["Only %s, who added this, or an officer can change it."]:format(entry.by)
end

local function done(self, e)
  if e and ns.sync then
    ns.sync:Changed(e)
  end
  ns.Fire("NORA_CHANGED")
  return e
end

function Guild:Add(name, note)
  local list = self.list
  if not list then
    ns.Print(L["You are not in a guild."])
    return nil
  end
  local e, why = list:Add(name, note, ns.Me(), ns.Now())
  if not e then
    if why == "listed" then
      ns.Print(L["%s is on the list already."]:format(list:Listed(name).name))
    elseif why == "self" then
      ns.Print(L["You cannot list yourself."])
    else
      ns.Print(L["Type a player's name."])
    end
    return nil
  end
  return done(self, e)
end

-- the game's own ignore list: names
function Guild.Ignores()
  local F = C_FriendList
  local count = F and F.GetNumIgnores or GetNumIgnores
  local nameAt = F and F.GetIgnoreName or GetIgnoreName
  local out = {}
  if not (count and nameAt) then
    return out
  end
  for i = 1, count() or 0 do
    local name = nameAt(i)
    if type(name) == "string" and name ~= "" and name ~= UNKNOWN then
      out[#out + 1] = name
    end
  end
  return out
end

-- which of these { name, note } rows could go on the guild's list: not there yet, not me, each once; sorted.
-- At most IMPORT_MAX at a time (one message a second goes out): also returns how many were left out.
Guild.IMPORT_MAX = 200

function Guild:Importable(rows)
  local list, out, seen = self.list, {}, {}
  if not list then
    return out, 0
  end
  local me = list:KeyOf(ns.Me())
  for _, r in ipairs(rows or {}) do
    local key = list:KeyOf(r.name)
    if key and key ~= me and not seen[key] and not list:Listed(r.name) then
      seen[key] = true
      out[#out + 1] = { name = List.Display(r.name, list.realm), note = List.Clean(r.note, List.NOTE_MAX) }
    end
  end
  table.sort(out, function(a, b)
    return a.name:lower() < b.name:lower()
  end)
  local over = math.max(0, #out - Guild.IMPORT_MAX)
  for i = #out, Guild.IMPORT_MAX + 1, -1 do
    out[i] = nil
  end
  return out, over
end

-- several players at once; `note` is for the rows without one of their own. Returns how many went on.
function Guild:Import(rows, note)
  local list = self.list
  if not list then
    ns.Print(L["You are not in a guild."])
    return 0
  end
  local count = 0
  for _, r in ipairs(rows) do
    local e = list:Add(r.name, (r.note and r.note ~= "") and r.note or note, ns.Me(), ns.Now())
    if e then
      count = count + 1
      if ns.sync then
        ns.sync:Changed(e)
      end
    end
  end
  if count > 0 then
    ns.Print((count == 1 and L["%d player added to the list."] or L["%d players added to the list."]):format(count))
    ns.Fire("NORA_CHANGED")
  end
  return count
end

function Guild:Remove(key)
  local list = self.list
  local old = list and list:Get(key)
  if not old or old.del then
    return nil
  end
  local ok, why = self:CanChange(old)
  if not ok then
    ns.Print(why)
    return nil
  end
  return done(self, (list:Remove(key, ns.Me(), ns.Now())))
end

function Guild:SetNote(key, note)
  local list = self.list
  local old = list and list:Get(key)
  if not old or old.del then
    return nil
  end
  local ok, why = self:CanChange(old)
  if not ok then
    ns.Print(why)
    return nil
  end
  local e = list:SetNote(key, note, ns.Me(), ns.Now())
  return e and done(self, e) or nil
end

function Guild:IsOptedOut(key)
  local set = self.key and ns.db.optOut[self.key]
  return set and set[key] and true or false
end

function Guild:OptOut(key, on)
  if not self.key then
    return
  end
  local set = ns.db.optOut[self.key] or {}
  ns.db.optOut[self.key] = set
  set[key] = on and true or nil
  ns.Fire("NORA_CHANGED")
end

function Guild:Blocked(name)
  local list = self.list
  if not list or type(name) ~= "string" then
    return nil
  end
  local e, key = list:Listed(name)
  if not e or self:IsOptedOut(key) or key == list:KeyOf(ns.Me()) then
    return nil
  end
  return e, key
end

-- a change that arrived: say so in chat (a setting)
function Guild:Arrived(_, e, old)
  if ns.db.settings.announce then
    if e.del then
      ns.Print(L["%s took %s off the list."]:format(e.who, "|cffffffff" .. e.name .. "|r"))
    elseif old and not old.del then
      ns.Print(L["%s changed the note on %s: %s"]:format(e.who, "|cffffffff" .. e.name .. "|r", e.note))
    else
      ns.Print(L["%s added %s: %s"]:format(e.by, "|cffffffff" .. e.name .. "|r", e.note))
    end
  end
  ns.Fire("NORA_CHANGED")
end

ns.On("NORA_READY", function()
  Guild:Update()
end)
ns.On("PLAYER_ENTERING_WORLD", function()
  Guild:Update()
end)
ns.On("PLAYER_GUILD_UPDATE", function()
  Guild:Update()
end)
ns.On("GUILD_ROSTER_UPDATE", function()
  Guild:Update()
  Guild:RosterChanged()
end)
ns.On("PLAYER_REGEN_ENABLED", function()
  if Guild.key and Guild.loaded then
    Guild:RosterChanged()
  end
end)
