-- Loot by rolls in game (the Guide's Loot; boards "Rolls", "Soft reserves", "Awards", "Loot in chat"): the loot
-- master's toggle between the loot council and rolls, soft reserves pasted from softres.it (shared with the raid's
-- Kitted for tooltips, !sr answered in whispers, a reminder for who has not reserved), one roll at a time read from
-- /roll in chat, +1s, every award kept for the loot report, Alt-click in the bags to add an item, and what is said in
-- raid chat. Core/Loot/Rolls.lua and Core/Loot/SoftRes.lua do the sums.
--
-- KittedDB.loot: mode = "council" | "rolls", rolls = { roll }, plus = { [player] = n }, sr, rollTime,
--   awards = { { t, p, id, how, gp?, v?, plus?, key? (a roll's), entry? (the council's log entry), undone? } }
local _, ns = ...

local LootRolls = {}
ns.LootRolls = LootRolls

local Loot, Comm, SoftRes, Rolls = ns.Loot, ns.Comm, ns.SoftRes, ns.Rolls
local KEEP_AWARDS = 90 * 24 * 3600

local function now()
  return GetServerTime and GetServerTime() or time()
end

local function changed()
  if ns.LootWindow then
    ns.LootWindow.Refresh()
  end
end

local function link(id)
  local _, l = C_Item.GetItemInfo(id)
  return l or ("item:" .. id)
end

function LootRolls.DB()
  local db = Loot.DB()
  db.mode = db.mode == "rolls" and "rolls" or "council"
  db.rolls = db.rolls or {}
  db.plus = db.plus or {}
  db.awards = db.awards or {}
  db.rollTime = db.rollTime or Rolls.TIME
  db.disenchanter = type(db.disenchanter) == "string" and db.disenchanter or ""
  return db
end

function LootRolls.Mode()
  return LootRolls.DB().mode
end

function LootRolls.SetMode(mode)
  LootRolls.DB().mode = mode == "rolls" and "rolls" or "council"
  changed()
end

-- ------------------------------------------------------------------------------------------------- awards

-- Record(award): an award for the loot report (Awards tab); the council's awards come from Game/Loot.lua
function LootRolls.Record(a)
  local db = LootRolls.DB()
  a.t = a.t or now()
  local kept = {}
  for _, old in ipairs(db.awards) do
    if now() - old.t < KEEP_AWARDS then
      kept[#kept + 1] = old
    end
  end
  kept[#kept + 1] = a
  db.awards = kept
end

-- Undone(entry): a council award taken back in the log
-- Undone(entry, say?): a council award taken back in the log (said in raid chat by the officer who took it back)
function LootRolls.Undone(entry, say)
  for _, a in ipairs(LootRolls.DB().awards) do
    if a.entry == entry and not a.undone then
      a.undone = true
      if say then
        Loot.Tell(("Taken back: %s from %s."):format(link(a.id), a.p))
      end
    end
  end
end

-- Awards(days?) -> the awards of the last days (nil: all), newest first
function LootRolls.Awards(days)
  local out = {}
  for _, a in ipairs(LootRolls.DB().awards) do
    if not days or now() - a.t < days * 24 * 3600 then
      out[#out + 1] = a
    end
  end
  table.sort(out, function(x, y)
    return x.t > y.t
  end)
  return out
end

-- Report(days?) -> the loot report: the awards not taken back, oldest first, as CSV
function LootRolls.Report(days)
  local list = {}
  for _, a in ipairs(LootRolls.Awards(days)) do
    if not a.undone then
      table.insert(list, 1, a)
    end
  end
  local sr = LootRolls.DB().sr
  return Rolls.Csv(list, {
    date = function(t)
      return date("%Y/%m/%d", t), date("%H:%M:%S", t)
    end,
    item = function(id)
      local _, itemLink, _, _, _, _, subType, _, equipLoc = C_Item.GetItemInfo(id)
      return itemLink, subType, equipLoc
    end,
    class = function(p)
      return Loot.ClassOf(p) or (sr and sr.class and sr.class[p])
    end,
  })
end

function LootRolls.ClearPlus()
  wipe(LootRolls.DB().plus)
  changed()
end

-- ------------------------------------------------------------------------------------------------- soft reserves

local function inflate(bytes)
  local LibDeflate = LibStub and LibStub("LibDeflate", true)
  if LibDeflate then
    return LibDeflate:DecompressZlib(bytes)
  end
end

local lastShared = 0
local function share()
  local sr = LootRolls.DB().sr
  if sr and sr.mine and IsInGroup() then
    lastShared = GetTime()
    Comm.Send(
      "S",
      { id = sr.id, url = sr.url, by = sr.by, hard = sr.hard, class = sr.class },
      IsInRaid() and "RAID" or "PARTY"
    )
  end
end

-- Import(text) -> ok, note: soft reserves pasted on the Soft reserves tab replace the old
function LootRolls.Import(text)
  local sr, why = SoftRes.Read(text, inflate)
  if not sr then
    return false, why
  end
  sr.mine, sr.at = true, now()
  local db = LootRolls.DB()
  db.sr = sr
  for player, n in pairs(sr.plus) do -- +1s softres.it keeps: the larger counts
    db.plus[player] = math.max(db.plus[player] or 0, n)
  end
  share()
  changed()
  return true
end

function LootRolls.ClearSR()
  LootRolls.DB().sr = nil
  changed()
end

function LootRolls.SR()
  return LootRolls.DB().sr
end

Comm.On("S", function(v, sender)
  if sender == Loot.Me() or type(v) ~= "table" or type(v.by) ~= "table" then
    return
  end
  local db = LootRolls.DB()
  if db.sr and db.sr.mine and now() - (db.sr.at or 0) < 12 * 3600 then
    return -- the loot master's own list stands
  end
  db.sr = SoftRes.FromBy(v.by, v.id, v.url, v.hard)
  db.sr.class = type(v.class) == "table" and v.class or {}
  db.sr.from, db.sr.at = sender, now()
  changed()
end)

-- TipLine(id) -> "Soft reserved by A, B" for an item's tooltip, in a group with soft reserves
function LootRolls.TipLine(id)
  local sr = LootRolls.DB().sr
  if not (sr and IsInGroup() and id) then
    return nil
  end
  local hard = sr.hard[id]
  if hard then
    return "hard reserved" .. (hard["for"] and hard["for"] ~= "" and (" for " .. hard["for"]) or "")
  end
  local who = SoftRes.Who(sr, id)
  if #who == 0 then
    return nil
  end
  local names = {}
  for i, p in ipairs(who) do
    -- the raid's class first; softres.it's as the reserver typed it otherwise
    local class = Loot.ClassOf(p) or (sr.class and sr.class[p])
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    names[i] = c and ("|c%s%s|r"):format(c.colorStr or "ffffffff", p) or p
  end
  return "soft reserved by " .. table.concat(names, ", ")
end

local WHISPER = { ["!sr"] = true, ["!softres"] = true, ["!softreserve"] = true }

-- Whispered(text, sender) -> whether it was !sr: the player is told what they reserved
function LootRolls.Whispered(text, sender)
  local word = type(text) == "string" and text:lower():match("^%s*(!%a+)")
  local sr = LootRolls.DB().sr
  if not (word and WHISPER[word] and sr and sr.mine) then
    return false
  end
  local player = Comm.Name(sender)
  local list = {}
  for _, r in ipairs(SoftRes.Of(sr, player)) do
    list[#list + 1] = link(r.id) .. (r.times > 1 and (" (" .. r.times .. "x)") or "")
  end
  local reply = #list > 0 and ("Kitted: you reserved " .. table.concat(list, ", ") .. ".")
    or ("Kitted: you have not reserved anything" .. (sr.url and (". Reserve at " .. sr.url) or "") .. ".")
  pcall(SendChatMessage, reply:sub(1, 255), "WHISPER", nil, sender)
  return true
end

-- Remind(): who in the raid has not reserved, the page, and !sr, in raid chat (lines under the game's limit)
function LootRolls.Remind()
  local sr = LootRolls.DB().sr
  if not sr then
    return
  end
  local missing = SoftRes.Missing(sr, (Loot.Raid()))
  local tail = (sr.url and (" Reserve at " .. sr.url .. ",") or "") .. " or whisper me !sr to see yours."
  if #missing == 0 then
    Loot.Say("Everyone in the raid has soft reserved." .. (sr.url and (" The list: " .. sr.url) or ""))
    return
  end
  local lines, line = {}, "Not reserved yet: "
  for i, p in ipairs(missing) do
    local piece = p .. (i < #missing and ", " or ".")
    if #line + #piece > 240 then
      lines[#lines + 1] = line
      line = ""
    end
    line = line .. piece
  end
  lines[#lines + 1] = line .. tail
  for i, l in ipairs(lines) do
    C_Timer.After((i - 1) * 0.2, function()
      Loot.Say(l)
    end)
  end
end

-- ------------------------------------------------------------------------------------------------- rolls

function LootRolls.Roll(key)
  for _, r in ipairs(LootRolls.DB().rolls) do
    if r.key == key then
      return r
    end
  end
end

-- Open() -> the roll players are rolling for, if any
function LootRolls.Open()
  local best
  for _, r in ipairs(LootRolls.DB().rolls) do
    if not r.award and now() <= r.closes and (not best or r.t > best.t) then
      best = r
    end
  end
  return best
end

-- Keys() -> { [held key] = true } the held items that have a roll (Loot.Held leaves them out)
function LootRolls.Keys()
  local out = {}
  for _, r in ipairs(LootRolls.DB().rolls) do
    out[r.key] = true
  end
  return out
end

local function reserversInRaid(id)
  local sr = LootRolls.DB().sr
  local raid = {}
  for _, p in ipairs((Loot.Raid())) do
    raid[p:lower()] = true
  end
  local out = {}
  for _, p in ipairs(SoftRes.Who(sr, id)) do
    if raid[p:lower()] then
      out[#out + 1] = p
    end
  end
  return out
end

local function countdown(r)
  local closes, secs = r.closes, math.min(5, LootRolls.DB().rollTime)
  C_Timer.After(math.max(0, closes - now() - secs), function()
    if r.closes == closes and not r.award then
      Loot.Say(("Rolls for %s close in %d seconds."):format(link(r.id), secs))
      if C_PartyInfo and C_PartyInfo.DoCountdown then
        pcall(C_PartyInfo.DoCountdown, secs)
      end
    end
  end)
  C_Timer.After(math.max(0, closes - now()), function()
    if r.closes == closes and not r.award then
      local top = Rolls.Order(r, LootRolls.DB().plus)[1]
      local who = top and not top.out and (" Highest: %s, %s."):format(top.player, Rolls.How(Rolls.AwardFor(top)))
        or " Nobody rolled."
      Loot.Say(("Rolls for %s are closed.%s"):format(link(r.id), who))
      changed()
    end
  end)
end

local function announce(r)
  local secs = r.closes - r.t
  local how = ("/roll for MS, /roll 99 for OS. %d seconds."):format(secs)
  local text
  if #r.reserved > 0 then
    text = ("Roll for %s: soft reserved by %s: only they roll. %s"):format(
      link(r.id),
      table.concat(r.reserved, ", "),
      how
    )
  else
    text = ("Roll for %s: %s"):format(link(r.id), how)
  end
  Loot.Say(text, true)
end

-- Start(key): a roll for a held item (key: Loot.Held's), or the same item again (its rolls start over)
function LootRolls.Start(key)
  local db = LootRolls.DB()
  local r = LootRolls.Roll(key)
  local t = now()
  if r then
    if r.award then
      return
    end
    r.rolls, r.t, r.closes = {}, t, t + db.rollTime
    r.reserved = reserversInRaid(r.id)
  else
    local held
    for _, h in ipairs(Loot.Held()) do
      if h.key == key then
        held = h
      end
    end
    if not held then
      return
    end
    r = Rolls.New(key, held.id, t, t + db.rollTime, reserversInRaid(held.id), held.boss)
    db.rolls[#db.rolls + 1] = r
  end
  announce(r)
  countdown(r)
  changed()
  return r
end

function LootRolls.CloseNow()
  local r = LootRolls.Open()
  if r then
    r.closes = now() - 1
    if C_PartyInfo and C_PartyInfo.DoCountdown then
      pcall(C_PartyInfo.DoCountdown, 0)
    end
    local top = Rolls.Order(r, LootRolls.DB().plus)[1]
    Loot.Say(
      ("Rolls for %s are closed.%s"):format(
        link(r.id),
        top and not top.out and (" Highest: %s."):format(top.player) or " Nobody rolled."
      )
    )
    changed()
  end
end

function LootRolls.SetTime(secs)
  secs = tonumber(secs)
  if secs and secs >= 5 and secs <= 120 then
    LootRolls.DB().rollTime = math.floor(secs)
  end
end

local pattern
local function onSystem(text)
  if issecretvalue and issecretvalue(text) then
    return
  end
  pattern = pattern or Rolls.Pattern(_G.RANDOM_ROLL_RESULT)
  local player, v, lo, hi = Rolls.Parse(text, pattern)
  local r = player and LootRolls.Open()
  if r then
    player = Comm.Name(player)
    for _, p in ipairs((Loot.Raid())) do -- the name as the raid gives it (a roll may give the first name only)
      if p == player or p:match("^(%S+)") == player then
        player = p
        break
      end
    end
    Rolls.Add(r, player, v, lo, hi)
    changed()
  end
end

-- Award(key, player): the item of a roll to a player; their roll decides how (a reserve, MS, OS), else it is given
-- SetDisenchanter(text): who gets the items nobody wants, to disenchant (the Disenchanter field)
function LootRolls.SetDisenchanter(text)
  LootRolls.DB().disenchanter = type(text) == "string" and text or ""
end

-- Disenchanter() -> the raid member named in the Disenchanter field, if they are in the raid
function LootRolls.Disenchanter()
  return Rolls.Disenchanter(LootRolls.DB().disenchanter, (Loot.Raid()))
end

-- a held item's roll, made without announcing it when it was never rolled for (given to the disenchanter)
local function rollFor(key)
  local r = LootRolls.Roll(key)
  if r then
    return r
  end
  for _, h in ipairs(Loot.Held()) do
    if h.key == key then
      local t = now()
      r = Rolls.New(key, h.id, t, t, {}, h.boss)
      table.insert(LootRolls.DB().rolls, r)
      return r
    end
  end
end

-- Award(key, player, disenchant?): a roll's item to a player, or to the disenchanter
function LootRolls.Award(key, player, disenchant)
  local db = LootRolls.DB()
  local r = disenchant and rollFor(key) or LootRolls.Roll(key)
  if not r or r.award or not player then
    return
  end
  local award = { p = player, how = disenchant and "de" or "free" }
  for _, row in ipairs(disenchant and {} or Rolls.Order(r, db.plus)) do
    if row.player == player then
      award = Rolls.AwardFor(row)
    end
  end
  if award.plus then
    db.plus[player] = (db.plus[player] or 0) + 1
  end
  r.award = award
  r.closes = math.min(r.closes, now())
  LootRolls.Record({ p = player, id = r.id, how = award.how, v = award.v, plus = award.plus, key = key })
  local how = Rolls.How(award)
  Loot.Tell(
    ("%s goes to %s: %s%s."):format(link(r.id), player, how, award.plus and (", now +" .. db.plus[player]) or "")
  )
  Loot.HandOver(
    player,
    disenchant and ("Kitted: %s is yours to disenchant."):format(link(r.id))
      or ("Kitted: %s is yours (%s)."):format(link(r.id), how),
    true
  )
  changed()
end

-- TakeBack(award): an award from the Awards tab; a roll's item can be rolled for or given again
function LootRolls.TakeBack(a)
  if not a or a.undone then
    return
  end
  if a.entry then
    Loot.Undo(a.entry) -- the council's: the log takes it back (and says so, LootRolls.Undone)
    return
  end
  local db = LootRolls.DB()
  a.undone = true
  if a.plus and (db.plus[a.p] or 0) > 0 then
    db.plus[a.p] = db.plus[a.p] - 1
  end
  local r = a.key and LootRolls.Roll(a.key)
  if r and r.award and r.award.p == a.p then
    -- the rolls stay: the one taken back drops to the bottom, so the next in line can be given it
    r.award = nil
    r.back = r.back or {}
    r.back[a.p] = true
  end
  Loot.Tell(("Taken back: %s from %s."):format(link(a.id), a.p))
  changed()
end

-- Traded(it): an awarded item that went in a trade (Game/Loot.lua): said in raid chat
function LootRolls.Traded(it)
  Loot.Tell(("Traded %s to %s."):format(link(it.id), it.award.p))
end

-- ------------------------------------------------------------------------------------------------- Alt-click

-- CanAdd() -> whether the player hands out loot: leads the raid, assists, is the loot master or on the council
function LootRolls.CanAdd()
  if not IsInGroup() then
    return false
  end
  if UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") or Loot.IsCouncil() then
    return true
  end
  local ok, method, partyID = pcall(function()
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
      return C_PartyInfo.GetLootMethod()
    end
    return GetLootMethod and GetLootMethod()
  end)
  return ok and (method == "master" or method == 2) and partyID == 0
end

local lastAlt, lastAltAt
local function onModifiedClick(itemLink)
  if not (IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown()) then
    return
  end
  if type(itemLink) ~= "string" or not itemLink:find("item:", 1, true) then
    return
  end
  if not ns.Settings.Get("lootAltClick") or not LootRolls.CanAdd() then
    return
  end
  if lastAlt == itemLink and GetTime() - (lastAltAt or 0) < 0.3 then
    return
  end
  lastAlt, lastAltAt = itemLink, GetTime()
  if Loot.AddHeld(itemLink) then
    print(("|cff4fb477Kitted|r %s added to the loot. /kitted loot to hand it out."):format(itemLink))
  end
end

-- ------------------------------------------------------------------------------------------------- events

local frame = CreateFrame("Frame")
local rosterAt = 0
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_SYSTEM" then
    onSystem(...)
  elseif event == "GROUP_ROSTER_UPDATE" then
    -- someone joined: the soft reserves again, at most once in 20 seconds
    if GetTime() - rosterAt > 20 and GetTime() - lastShared > 20 then
      rosterAt = GetTime()
      C_Timer.After(5, share)
    end
  end
end)

function LootRolls.Install()
  LootRolls.DB()
  frame:RegisterEvent("CHAT_MSG_SYSTEM")
  frame:RegisterEvent("GROUP_ROSTER_UPDATE")
  if type(_G.HandleModifiedItemClick) == "function" then
    hooksecurefunc("HandleModifiedItemClick", onModifiedClick)
  end
end
