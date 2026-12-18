-- The loot council in game (the Guide's Loot): what the loot master loots, the offer at the end of the raid, Want
-- and Pass with each raider's upgrade report, officers' votes and awards, the EP/GP log shared between officers,
-- prices, raid specs from boss kills, answers typed in chat, and trading the item to its winner.
--
-- LOLA_DB.loot = { log = { entries }, prices, kills = { kill }, held = { { id, boss, t } }, sessions = { session } }
local _, ns = ...

local Loot = {}
ns.Loot = Loot

local Ledger, Session, Prices, Comm = ns.Ledger, ns.Session, ns.Prices, ns.Comm

local guild = {} -- [name] = { rank, class }
local lastBoss, lastBossAt
local sentWeeks, helloAt = {}, 0
local tradeWatch

local function now()
  return GetServerTime and GetServerTime() or time()
end

function Loot.Me()
  return Comm.UnitFull("player")
end

function Loot.DB()
  LOLA_DB.loot = LOLA_DB.loot or {}
  local db = LOLA_DB.loot
  if not db.log or not db.log.ids then
    db.log = Ledger.Index(db.log or {})
  end
  if not Prices.Valid(db.prices) then
    db.prices = Prices.Default()
  end
  db.kills = db.kills or {}
  db.held = db.held or {}
  db.sessions = db.sessions or {}
  return db
end

local function changed()
  if ns.LootWindow then
    ns.LootWindow.Refresh()
  end
end

-- Say(text, warn?): a line in raid chat (party chat in a party); warn: a raid warning when the player may send one
function Loot.Say(text, warn)
  local leads = UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
  local channel = IsInRaid() and (warn and leads and "RAID_WARNING" or "RAID") or (IsInGroup() and "PARTY" or nil)
  if channel then
    pcall(SendChatMessage, text:sub(1, 255), channel)
  end
end

-- Tell(text, warn?): an award, trade or take-back, said for everyone to see unless the setting is off
function Loot.Tell(text, warn)
  if ns.Settings.Get("lootChat") then
    Loot.Say(text, warn)
  end
end

-- ------------------------------------------------------------------------------------------------- who is who

local function readGuild()
  wipe(guild)
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
    local name, _, rankIndex, _, _, _, _, _, _, _, class = GetGuildRosterInfo(i)
    if name then
      guild[Comm.Name(name)] = { rank = rankIndex, class = class }
    end
  end
end

-- UnitOf(name) -> the unit ("raid3", "party1", "player") of a player in the group, by name as LOLA keeps it.
-- Forever's names have two words: the game's functions that take a name do not always find them, a unit always.
function Loot.UnitOf(name)
  if not name then
    return nil
  end
  if name == Loot.Me() then
    return "player"
  end
  local prefix, n = "party", GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
  if IsInRaid() then
    prefix, n = "raid", GetNumGroupMembers()
  end
  for i = 1, n do
    local unit = prefix .. i
    if Comm.UnitFull(unit) == name then
      return unit
    end
  end
end

-- RankOf(name?) -> a player's guild rank index (0 the Guild Master), nil when not in the player's guild: the game's
-- own answer for the player and their group, the roster for the rest
function Loot.RankOf(name)
  local myGuild, _, myRank = GetGuildInfo("player")
  if not name or name == Loot.Me() then
    return myGuild and myRank
  end
  local g = guild[name]
  if g then
    return g.rank
  end
  local unit = Loot.UnitOf(name)
  if not unit then
    return nil
  end
  local theirGuild, _, rank = GetGuildInfo(unit)
  if myGuild and theirGuild == myGuild then
    return rank
  end
end

-- IsCouncil(name?) -> whether the player sits on the loot council: a guild rank at or above the prices' council rank
function Loot.IsCouncil(name)
  local rank = Loot.RankOf(name)
  return rank ~= nil and rank <= (Loot.DB().prices.council or Prices.COUNCIL_RANK)
end

-- Raid(online?) -> { name, ... } the raid's (or party's) players (with online, only those logged in), and
-- { [name] = class } of all of them
function Loot.Raid(online)
  local names, classes = {}, {}
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do
      local name, _, _, _, _, class, _, isOnline = GetRaidRosterInfo(i)
      if name then
        name = Comm.Name(name)
        classes[name] = class
        if isOnline or not online then
          names[#names + 1] = name
        end
      end
    end
  else
    local me = Loot.Me()
    names[1], classes[me] = me, select(2, UnitClass("player"))
    for i = 1, (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0) do
      local name = Comm.UnitFull("party" .. i)
      if name then
        classes[name] = select(2, UnitClass("party" .. i))
        if UnitIsConnected("party" .. i) or not online then
          names[#names + 1] = name
        end
      end
    end
  end
  return names, classes
end

-- ClassOf(name) -> the class file name ("PRIEST"), from the raid or the guild
function Loot.ClassOf(name)
  local _, classes = Loot.Raid()
  return classes[name] or (guild[name] and guild[name].class)
end

-- PrintNames(): every way the game names the player and their group, in chat (/lola names)
function Loot.PrintNames()
  local function show(v)
    return v == nil and "nil" or ("'" .. tostring(v) .. "'")
  end
  print(
    "|cff4fb477LOLA|r realm",
    show(GetRealmName()),
    show(GetNormalizedRealmName and GetNormalizedRealmName()),
    "full",
    show(UnitFullName and UnitFullName("player"))
  )
  local units = { "player" }
  local prefix, n = "party", GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
  if IsInRaid() then
    prefix, n = "raid", GetNumGroupMembers()
  end
  for i = 1, n do
    units[#units + 1] = prefix .. i
  end
  for i, unit in ipairs(units) do
    local name, realm = UnitName(unit)
    local fullName, fullRealm
    if UnitFullName then
      fullName, fullRealm = UnitFullName(unit)
    end
    local guid = UnitGUID(unit)
    local gName, gRealm = nil, nil
    if guid and GetPlayerInfoByGUID then
      gName, gRealm = select(6, GetPlayerInfoByGUID(guid))
    end
    local roster = prefix == "raid" and unit ~= "player" and GetRaidRosterInfo(i - 1) or nil
    print(
      ("%s: UnitName %s %s | Full %s %s | GUID %s %s | GetUnitName %s | roster %s"):format(
        unit,
        show(name),
        show(realm),
        show(fullName),
        show(fullRealm),
        show(gName),
        show(gRealm),
        show(GetUnitName and GetUnitName(unit, true)),
        show(roster)
      )
    )
  end
end

-- GuildRanks() -> { { index, name } } the guild's ranks, for the council's dropdown
function Loot.GuildRanks()
  local out = {}
  local n = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
  for i = 1, n do
    out[#out + 1] = { index = i - 1, name = GuildControlGetRankName(i) or ("Rank " .. i) }
  end
  return out
end

-- ------------------------------------------------------------------------------------------------- the log

function Loot.Standings()
  local db = Loot.DB()
  return Ledger.Standings(db.log.entries, db.prices.base)
end

-- add(e): an entry this officer makes, kept and sent to the guild
local function add(e)
  local db = Loot.DB()
  Ledger.Add(db.log, { e })
  Comm.Send("E", { e }, "GUILD")
  changed()
  return e
end

local function entry(k, fields)
  return Ledger.New(Loot.Me(), now(), k, fields)
end

function Loot.GiveEP(amount, note)
  if not Loot.IsCouncil() or not amount or amount == 0 then
    return
  end
  local names = Loot.Raid(true) -- the players logged in: an offline character earns nothing
  add(entry("ep", { p = names, v = amount, note = note ~= "" and note or nil }))
end

function Loot.Decay(pct)
  if Loot.IsCouncil() and pct and pct > 0 and pct < 100 then
    add(entry("decay", { v = pct }))
  end
end

function Loot.Undo(id)
  local db = Loot.DB()
  local e = db.log.ids[id]
  if not Loot.IsCouncil() or not e or e.k == "undo" then
    return
  end
  add(entry("undo", { ref = id }))
  ns.LootRolls.Undone(id, true)
  -- an award taken back: the item is open again in its session
  for _, s in ipairs(db.sessions) do
    for n, it in ipairs(s.items) do
      if it.award and it.award.entry == id then
        Session.Unaward(s, n)
        Comm.Send("U", { s = s.id, n = n }, "RAID")
      end
    end
  end
end

-- SetSpec(player, tree?): the officers' raid spec for a player; nil goes back to their kills
function Loot.SetSpec(player, tree)
  if not Loot.IsCouncil() then
    return
  end
  local class = Loot.ClassOf(player)
  local spec = tree and class and ns.Specs.TREES[class] and ns.Specs.TREES[class][tree]
  add(entry("spec", { p = player, v = spec, tree = tree }))
end

function Loot.SavePrices(p)
  p.v, p.by = now(), Loot.Me() -- before the check: a price list without its version is not one
  if not Loot.IsCouncil() or not Prices.Valid(p) then
    return
  end
  Loot.DB().prices = p
  Comm.Send("P", p, "GUILD")
  changed()
end

-- ------------------------------------------------------------------------------------------------- raid spec

-- SpecNow() -> the player's raid spec: the officers' pick, else the kills of four weeks, else the talents now;
-- { spec, tree, kills?, of? }
function Loot.SpecNow()
  local db = Loot.DB()
  local who = ns.State.Character()
  local pick = Ledger.SpecPicks(db.log.entries)[Loot.Me()]
  if pick and pick.tree then
    return { spec = pick.spec or ns.Specs.TREES[who.class][pick.tree], tree = pick.tree, picked = true }
  end
  local p = ns.SpecHistory.Primary(db.kills, now())
  if p then
    p.spec = p.spec or ns.Specs.TREES[who.class][p.tree]
    return p
  end
  return { spec = ns.Specs.For(who.class, who.tree), tree = who.tree }
end

-- Report(id) -> the upgrade report for an item, under the loot scale of the player's raid spec (nil when LOLA
-- cannot score it: no data, not loaded yet, not wearable)
function Loot.Report(id)
  if not LOLA_Data then
    return nil
  end
  local item = ns.State.Item(id)
  if not item then
    return nil
  end
  local rs = Loot.SpecNow()
  local scale = rs.spec and ns.LootScales.For(rs.spec, rs.tree, LOLA_Data)
  if not scale then
    return nil
  end
  -- the gear of that spec: its equipment set, else what is worn
  local base
  for _, ctx in ipairs(ns.State.Contexts()) do
    if ctx.spec == rs.spec and (not base or ctx.worn) then
      base = ctx
    end
  end
  base = base or ns.State.Contexts()[1]
  if not base then
    return nil
  end
  local ctx = {}
  for k, v in pairs(base) do
    ctx[k] = v
  end
  ctx.scale, ctx.spec = scale, rs.spec
  -- against the better of the gear now and the gear at the week's kills: a worse item put on before the loot is
  -- handed out does not make the upgrade bigger
  local past = {}
  for _, links in ipairs(ns.KillGear.Links(Loot.DB().kills, now(), rs.spec)) do
    local g = {}
    for slot, link in pairs(links) do
      g[tonumber(slot)] = ns.State.Item(tonumber(link:match("item:(%d+)")), link)
    end
    past[#past + 1] = g
  end
  local usedKill
  ctx.gear, usedKill = ns.KillGear.Baseline(base.gear, past, function(it, slot)
    return (ns.Gear.ItemScore(scale, it, slot))
  end)
  local row = ns.Upgrade.Evaluate(item, { ctx })[1]
  local replaced
  for _, it in pairs(row and row.replaced or {}) do
    replaced = replaced or it.id
  end
  return {
    d = row and math.floor(row.delta + 0.5) or 0,
    r = replaced,
    s = rs.spec,
    tr = rs.tree,
    k = rs.kills,
    of = rs.of,
    lv = ns.LootScales.VERSION,
    kg = usedKill or nil, -- measured against gear worn at a kill
  }
end

-- Usable(id) -> false when the player cannot wear the item (then it is not shown to them), else true; items that
-- are not worn are shown to everyone
function Loot.Usable(id)
  if not C_Item.GetItemInfoInstant then
    return true
  end
  local _, _, _, equip, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
  if not equip or equip == "" or equip == "INVTYPE_NON_EQUIP_IGNORE" then
    return true -- a pattern, a bag, a token: everyone may want it, LOLA has no score for it
  end
  if not LOLA_Data then -- nothing is scored, but the game knows what a class can wear
    local ok, can = pcall(function()
      return ns.Usable.Check(ns.Usable.FromGame(equip, classID, subclassID), ns.State.Character())
    end)
    return not ok or can
  end
  local ok, result = pcall(ns.State.Evaluate, id)
  return not ok or result ~= false
end

-- ------------------------------------------------------------------------------------------------- sessions

local function sessionById(sid)
  for _, s in ipairs(Loot.DB().sessions) do
    if s.id == sid then
      return s
    end
  end
end
Loot.Session = sessionById

-- Latest() -> the newest session of the last 12 hours
function Loot.Latest()
  local best
  for _, s in ipairs(Loot.DB().sessions) do
    if now() - s.t < 12 * 3600 and (not best or s.t > best.t) then
      best = s
    end
  end
  return best
end

local function keep(s)
  local db = Loot.DB()
  local out = { s }
  for _, old in ipairs(db.sessions) do
    if old.id ~= s.id and now() - old.t < 24 * 3600 then
      out[#out + 1] = old
    end
  end
  db.sessions = out
end

-- Held() -> the items the player looted in raids today that are still in their bags and not in a session yet
function Loot.Held()
  local db, out = Loot.DB(), {}
  local inSession = ns.LootRolls.Keys() -- rolled for (loot by rolls)
  for _, s in ipairs(db.sessions) do
    for _, it in ipairs(s.items) do
      inSession[it.heldKey or ""] = true
    end
  end
  local kept = {}
  for _, h in ipairs(db.held) do
    if now() - h.t < 12 * 3600 then
      kept[#kept + 1] = h
      -- in your bags, or Alt-clicked on the boss (given from there, never in your bags)
      if not inSession[h.key] and not h.given and (h.corpse or C_Item.GetItemCount(h.id) > 0) then
        out[#out + 1] = h
      end
    end
  end
  db.held = kept
  return out
end

local function holdItem(id, boss, corpse)
  local db = Loot.DB()
  local t = now()
  local key = id .. "-" .. t .. "-" .. #db.held
  db.held[#db.held + 1] = { id = id, boss = boss, t = t, key = key, corpse = corpse or nil }
  return key
end

-- LootSlot(id) -> the open loot window's slot holding the item, if any
function Loot.LootSlot(id)
  local loot = _G.LootFrame
  if not (loot and loot:IsShown() and GetNumLootItems) then
    return nil
  end
  for i = 1, GetNumLootItems() do
    local link = GetLootSlotLink(i)
    if link and tonumber(link:match("item:(%d+)")) == id then
      return i
    end
  end
end

-- AddHeld(link): an item the loot master adds by hand (Shift-click, or its number typed); only one in the bags
function Loot.AddHeld(link)
  local id = type(link) == "string" and tonumber(link:match("item:(%d+)") or link:match("^%s*(%d+)%s*$"))
  if id and Loot.LootSlot(id) then
    -- on the boss: given from its loot when awarded (a bind-on-pickup blue has no trade time)
    for _, h in ipairs(Loot.Held()) do
      if h.corpse and h.id == id then
        local _, itemLink = C_Item.GetItemInfo(id)
        print(("|cff4fb477LOLA|r %s is in the loot already."):format(itemLink or id))
        return false
      end
    end
    local key = holdItem(id, lastBoss or UnitName("target") or "?", true)
    changed()
    return key
  end
  if id and C_Item.GetItemCount(id) == 0 then
    local _, itemLink = C_Item.GetItemInfo(id)
    print(("|cff4fb477LOLA|r %s is not in your bags: only items you hold can be offered."):format(itemLink or id))
    return false
  end
  local listed = 0
  for _, h in ipairs(id and Loot.Held() or {}) do
    listed = listed + (h.id == id and 1 or 0)
  end
  if id and listed >= C_Item.GetItemCount(id) then
    local _, itemLink = C_Item.GetItemInfo(id)
    print(("|cff4fb477LOLA|r %s is in the loot already."):format(itemLink or id))
    return false
  end
  if id then
    local key = holdItem(id, lastBoss or "Added by hand")
    changed()
    return key
  end
  return false
end

local function priceOf(id)
  local equipLoc = select(9, C_Item.GetItemInfo(id))
    or (C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(id)))
  return (Prices.For(Loot.DB().prices, id, equipLoc))
end

local function announce(s)
  local items = {}
  for n, it in ipairs(s.items) do
    local _, link = C_Item.GetItemInfo(it.id)
    items[n] = { n = n, link = link or ("item:" .. it.id), gp = it.gp }
  end
  local channel = IsInRaid() and "RAID" or (IsInGroup() and "PARTY" or nil)
  if channel then
    -- a line every 0.2 s: the server drops a burst of raid chat
    for i, line in ipairs(ns.Chat.Announce(items)) do
      C_Timer.After((i - 1) * 0.2, function()
        pcall(SendChatMessage, line, channel)
      end)
    end
  end
end

-- the last ten seconds of an offer: the game's own countdown on everyone's screen (the one a pull timer uses), with
-- a raid warning saying what closes; without it, the numbers in raid chat
local function countdown(s)
  local closes = s.closes
  local secs = Loot.DB().prices.countdown or Prices.COUNTDOWN
  if secs <= 0 then
    return
  end
  C_Timer.After(math.max(0, closes - now() - secs), function()
    if s.closes ~= closes then
      return -- offered again: that offer counts down
    end
    local leads = UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
    local channel = IsInRaid() and (leads and "RAID_WARNING" or "RAID") or (IsInGroup() and "PARTY" or nil)
    if not channel then
      return
    end
    pcall(SendChatMessage, ("Loot closes in %d seconds: Want or Pass now."):format(secs), channel)
    local shown = C_PartyInfo and C_PartyInfo.DoCountdown and pcall(C_PartyInfo.DoCountdown, secs)
    if not shown then
      for _, left in ipairs({ 5, 3, 2, 1 }) do
        C_Timer.After(math.max(0, secs - left), function()
          if s.closes == closes and left < secs then
            pcall(SendChatMessage, tostring(left), IsInRaid() and "RAID" or "PARTY")
          end
        end)
      end
    end
  end)
end

-- Offer(): the held items to the raid, for Want or Pass
function Loot.Offer()
  local held = Loot.Held()
  if #held == 0 then
    return
  end
  local items = {}
  for i, h in ipairs(held) do
    items[i] = { id = h.id, gp = priceOf(h.id), boss = h.boss }
  end
  local s = Session.New(Loot.Me(), now(), items, Loot.DB().prices.answer)
  for i, h in ipairs(held) do
    s.items[i].heldKey = h.key
  end
  keep(s)
  Comm.Send("O", Session.Wire(s), "RAID")
  announce(s)
  countdown(s)
  if ns.LootWindow then
    ns.LootWindow.Offered(s) -- the loot master may want an item too
  end
  changed()
  return s
end

-- OfferAgain(): the latest session again (players who joined late, lost the window or reloaded)
function Loot.OfferAgain()
  local s = Loot.Latest()
  if s and s.owner == Loot.Me() then
    s.closes = math.max(s.closes, now() + (Loot.DB().prices.answer or Session.ANSWER_TIME))
    Comm.Send("O", Session.Wire(s), "RAID")
    announce(s)
    countdown(s)
    changed()
  end
end

-- CloseNow(): the loot master ends the time to answer early (in a rush); answers that come later still count
function Loot.CloseNow()
  local s = Loot.Latest()
  if not (s and s.owner == Loot.Me() and s.closes > now()) then
    return
  end
  s.closes = now()
  if C_PartyInfo and C_PartyInfo.DoCountdown then
    pcall(C_PartyInfo.DoCountdown, 0) -- a countdown on the screens stops
  end
  Comm.Send("O", Session.Wire(s), "RAID")
  local channel = IsInRaid() and "RAID" or (IsInGroup() and "PARTY" or nil)
  if channel then
    pcall(SendChatMessage, "Loot is closed: the officers decide now.", channel)
  end
  changed()
end

-- Answer(sid, n, a): the player's Want or Pass, with their report
function Loot.Answer(sid, n, a)
  local s = sessionById(sid)
  if not s then
    return
  end
  local it = s.items[n]
  local report = it and a == "want" and Loot.Report(it.id) or nil
  if Session.Answer(s, n, Loot.Me(), a, report, "lola") then
    Comm.Send("A", { s = sid, a = { [n] = a }, r = { [n] = report } }, "RAID")
    changed()
  end
end

function Loot.Vote(sid, n, player)
  local s = sessionById(sid)
  if not s or not Loot.IsCouncil() then
    return
  end
  local it = s.items[n]
  if it and it.votes[Loot.Me()] == player then
    player = nil -- a second click takes the vote back
  end
  if Session.Vote(s, n, Loot.Me(), player) then
    Comm.Send("V", { s = sid, n = n, p = player }, "RAID")
    changed()
  end
end

-- giveFromLoot(id, player) -> whether the item went to the player from the open loot window (master loot)
local function giveFromLoot(id, player)
  local slot = id and Loot.LootSlot(id)
  if not (slot and GiveMasterLoot and GetMasterLootCandidate) then
    return false
  end
  for i = 1, 40 do
    local name = GetMasterLootCandidate(slot, i)
    if name and Comm.Name(name) == player then
      return pcall(GiveMasterLoot, slot, i) and true or false
    end
  end
  return false
end

-- an item on the boss, awarded while its loot was closed: given when the loot master opens it again
local function giveLater(id, player)
  local db = Loot.DB()
  db.give = db.give or {}
  db.give[#db.give + 1] = { id = id, p = player, t = now() }
end

local function markGiven(id)
  for _, h in ipairs(Loot.DB().held) do
    if h.corpse and h.id == id and not h.given then
      h.given = true
      return
    end
  end
end

-- HandOver(player, text, clicked, id?): the loot master tells the winner (text: "LOLA: [item] is yours ..."):
-- an item still on the boss goes to them from its loot (now, or when the loot is opened again); one in the bags,
-- a trade at once when they stand close enough (on the click, which the game asks for), else to come and trade
function Loot.HandOver(player, text, clicked, id)
  if id and giveFromLoot(id, player) then
    markGiven(id)
    pcall(SendChatMessage, (text .. " Sent to you from the loot."):sub(1, 255), "WHISPER", nil, player)
    return
  end
  if id and C_Item.GetItemCount(id) == 0 then
    giveLater(id, player)
    pcall(SendChatMessage, (text .. " You get it from the loot."):sub(1, 255), "WHISPER", nil, player)
    return
  end
  local unit = Loot.UnitOf(player)
  local tradeOpen = _G.TradeFrame and _G.TradeFrame:IsShown()
  if clicked and unit and not tradeOpen and CheckInteractDistance(unit, 2) then
    pcall(InitiateTrade, unit)
    pcall(SendChatMessage, (text .. " Trading you now."):sub(1, 255), "WHISPER", nil, player)
  else
    pcall(SendChatMessage, (text .. " Come and trade me to get it."):sub(1, 255), "WHISPER", nil, player)
  end
end

local function handOver(it, player, gp, clicked)
  local _, link = C_Item.GetItemInfo(it.id)
  Loot.HandOver(player, ("LOLA: %s is yours, for %d GP."):format(link or ("item:" .. it.id), gp), clicked, it.id)
end

-- the council's award, kept for the loot report (Awards tab), once on each client
local function record(it, player, gp, entryId)
  for _, a in ipairs(ns.LootRolls.DB().awards) do
    if a.entry == entryId then
      return
    end
  end
  ns.LootRolls.Record({ p = player, id = it.id, how = "council", gp = gp, entry = entryId })
end

-- the council's item given to disenchant, kept for the loot report once on each client (no GP, no log entry)
local function recordDE(sid, n, it, player)
  local key = sid .. "#" .. n
  for _, a in ipairs(ns.LootRolls.DB().awards) do
    if a.de == key and not a.undone then
      return
    end
  end
  ns.LootRolls.Record({ p = player, id = it.id, how = "de", de = key, sid = sid, n = n })
end

local function deText(it)
  local _, link = C_Item.GetItemInfo(it.id)
  return ("LOLA: %s is yours to disenchant."):format(link or ("item:" .. it.id))
end

-- Disenchant(sid, n, player): an offered item nobody should have, to the disenchanter: no GP
function Loot.Disenchant(sid, n, player)
  local s = sessionById(sid)
  local it = s and s.items[n]
  if not it or it.award or not player or not Loot.IsCouncil() then
    return
  end
  Session.Award(s, n, player, 0, nil)
  it.award.de = true
  recordDE(sid, n, it, player)
  Comm.Send("W", { s = sid, n = n, p = player, gp = 0, de = true }, "RAID")
  local _, link = C_Item.GetItemInfo(it.id)
  Loot.Tell(("%s goes to %s: disenchant."):format(link or ("item:" .. it.id), player))
  if s.owner == Loot.Me() then
    Loot.HandOver(player, deText(it), true, it.id)
  end
  changed()
end

-- TakeBackDE(a): a council item given to disenchant, taken back on the Awards tab: offered again
function Loot.TakeBackDE(a, quiet)
  local s = sessionById(a.sid)
  local it = s and s.items[a.n]
  a.undone = true
  if it and it.award and it.award.de then
    Session.Unaward(s, a.n)
  end
  if not quiet then
    Comm.Send("Y", { s = a.sid, n = a.n }, "RAID")
    local _, link = C_Item.GetItemInfo(a.id)
    Loot.Tell(("Taken back: %s from %s."):format(link or ("item:" .. a.id), a.p))
  end
  changed()
end

Comm.On("Y", function(v, sender)
  if type(v) ~= "table" or not Loot.IsCouncil(sender) then
    return
  end
  for _, a in ipairs(ns.LootRolls.DB().awards) do
    if a.de == (v.s .. "#" .. v.n) and not a.undone then
      Loot.TakeBackDE(a, true)
    end
  end
end)

function Loot.Award(sid, n, player)
  local s = sessionById(sid)
  local it = s and s.items[n]
  if not it or it.award or not Loot.IsCouncil() then
    return
  end
  local e = add(entry("gp", { p = player, v = it.gp, item = it.id }))
  Session.Award(s, n, player, it.gp, e.id)
  record(it, player, it.gp, e.id)
  Comm.Send("W", { s = sid, n = n, p = player, gp = it.gp, e = e.id }, "RAID")
  local _, link = C_Item.GetItemInfo(it.id)
  Loot.Tell(("%s goes to %s for %d GP."):format(link or ("item:" .. it.id), player, it.gp))
  if s.owner == Loot.Me() then
    handOver(it, player, it.gp, true)
  end
  changed()
end

-- ------------------------------------------------------------------------------------------------- messages

Comm.On("O", function(w, sender)
  if sender == Loot.Me() then
    return
  end
  local unit = Loot.UnitOf(sender)
  if not (Loot.IsCouncil(sender) or (unit and UnitIsGroupLeader(unit))) then
    print(("|cff4fb477LOLA|r ignored %s's loot offer: not an officer of your guild or the raid leader."):format(sender))
    return
  end
  local s = Session.FromWire(w)
  if not s then
    return
  end
  s.owner = sender -- as this client names them
  local old = sessionById(s.id)
  if old then
    old.closes = s.closes -- offered again: the same answers, a new time
  else
    keep(s)
  end
  if ns.LootWindow then
    ns.LootWindow.Offered(old or s)
    if Loot.IsCouncil() then
      ns.LootWindow.ShowCouncil() -- the other officers see the answers come in, and vote
    end
  end
  changed()
end)

Comm.On("A", function(v, sender)
  local s = type(v) == "table" and sessionById(v.s)
  if not s or type(v.a) ~= "table" then
    return
  end
  local player, via = sender, "lola"
  if v.p and sender == s.owner then
    player, via = v.p, "chat" -- the loot master passes on what someone typed
  end
  for n, a in pairs(v.a) do
    local report = type(v.r) == "table" and type(v.r[n]) == "table" and v.r[n] or nil
    Session.Answer(s, n, player, a, report, via)
  end
  changed()
end)

Comm.On("V", function(v, sender)
  local s = type(v) == "table" and sessionById(v.s)
  if s and Loot.IsCouncil(sender) then
    Session.Vote(s, v.n, sender, v.p)
    changed()
  end
end)

Comm.On("W", function(v, sender)
  local s = type(v) == "table" and sessionById(v.s)
  if s and Loot.IsCouncil(sender) and s.items[v.n] and v.de then
    local it = s.items[v.n]
    local first = not it.award
    Session.Award(s, v.n, v.p, 0, nil)
    if it.award then
      it.award.de = true
    end
    recordDE(v.s, v.n, it, v.p)
    if first and sender ~= Loot.Me() and s.owner == Loot.Me() then
      Loot.HandOver(v.p, deText(it), false, it.id)
    end
    changed()
  elseif s and Loot.IsCouncil(sender) and s.items[v.n] then
    local first = not s.items[v.n].award
    Session.Award(s, v.n, v.p, v.gp, v.e)
    record(s.items[v.n], v.p, v.gp, v.e)
    if first and sender ~= Loot.Me() and s.owner == Loot.Me() then
      handOver(s.items[v.n], v.p, v.gp, false) -- another officer awarded: the loot master's LOLA whispers
    end
    if v.p == Loot.Me() then
      local _, link = C_Item.GetItemInfo(s.items[v.n].id)
      print(("|cff4fb477LOLA|r %s is yours, for %d GP."):format(link or "The item", v.gp))
    end
    changed()
  end
end)

Comm.On("U", function(v, sender)
  local s = type(v) == "table" and sessionById(v.s)
  if s and Loot.IsCouncil(sender) then
    local it = s.items[v.n]
    if it and it.award then
      ns.LootRolls.Undone(it.award.entry)
    end
    Session.Unaward(s, v.n)
    changed()
  end
end)

Comm.On("E", function(list, sender)
  if type(list) == "table" and Loot.IsCouncil(sender) then
    if Ledger.Add(Loot.DB().log, list) > 0 then
      changed()
    end
  end
end)

Comm.On("P", function(p, sender)
  local db = Loot.DB()
  if Loot.IsCouncil(sender) and Prices.Valid(p) and Prices.Newer(p, db.prices) then
    db.prices = p
    changed()
  end
end)

local function hello()
  local db = Loot.DB()
  helloAt = GetTime()
  Comm.Send("H", { w = Ledger.Weeks(db.log.entries), pv = db.prices.v, pby = db.prices.by }, "GUILD")
end

Comm.On("H", function(v, sender)
  if type(v) ~= "table" or type(v.w) ~= "table" or sender == Loot.Me() then
    return
  end
  local db = Loot.DB()
  local mine = Ledger.Weeks(db.log.entries)
  local differ = Ledger.Differ(mine, v.w)
  if Loot.IsCouncil() then
    -- send the weeks they lack or hold differently; each week once in 30 seconds, whoever asks
    local send = {}
    for _, w in ipairs(differ) do
      if mine[w] and (not sentWeeks[w] or GetTime() - sentWeeks[w] > 30) then
        sentWeeks[w] = GetTime()
        for _, e in ipairs(Ledger.InWeek(db.log.entries, w)) do
          send[#send + 1] = e
        end
      end
    end
    if #send > 0 then
      Comm.Send("E", send, "GUILD")
    end
    if Prices.Newer(db.prices, { v = v.pv or 0, by = v.pby }) and db.prices.v > 0 then
      Comm.Send("P", db.prices, "GUILD")
    end
  end
  -- they hold what this one lacks: say hello back, so their officer's LOLA sends it
  local lacks = (v.pv or 0) > db.prices.v
  for _, w in ipairs(differ) do
    lacks = lacks or not mine[w] or v.w[w] ~= mine[w]
  end
  if lacks and Loot.IsCouncil(sender) and GetTime() - helloAt > 60 then
    hello()
  end
end)

-- ------------------------------------------------------------------------------------------------- chat

local CHAT = {
  CHAT_MSG_RAID = true,
  CHAT_MSG_RAID_LEADER = true,
  CHAT_MSG_PARTY = true,
  CHAT_MSG_PARTY_LEADER = true,
  CHAT_MSG_SAY = true,
  CHAT_MSG_WHISPER = true,
}

local function onChat(text, sender)
  if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then
    return
  end
  local s = Loot.Latest()
  if not s or s.owner ~= Loot.Me() then
    return
  end
  local answers = ns.Chat.Parse(text, #s.items)
  if not answers then
    return
  end
  local player = Comm.Name(sender)
  local wanted = {}
  for n, a in pairs(answers) do
    if Session.Answer(s, n, player, a, nil, "chat") and a == "want" then
      local _, link = C_Item.GetItemInfo(s.items[n].id)
      wanted[#wanted + 1] = n .. " " .. (link or "")
    end
  end
  Comm.Send("A", { s = s.id, a = answers, p = player }, "RAID")
  local reply = #wanted > 0 and ("LOLA: you want " .. table.concat(wanted, ", ") .. ".")
    or "LOLA: you passed. Type !w and the numbers to want items."
  pcall(SendChatMessage, reply:sub(1, 255), "WHISPER", nil, sender)
  changed()
end

-- ------------------------------------------------------------------------------------------------- trade

-- the bags and the reagent bag (bag 5: herbs, cloth, ore drop there)
local LAST_BAG = math.max((NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0), 5) -- a bag a client lacks has 0 slots

-- TradeLeft(id) -> the text of the time left to trade an item ("1:42"), from its tooltip in the bags, or nil
function Loot.TradeLeft(id)
  if not (C_Container and C_TooltipInfo and C_TooltipInfo.GetBagItem) then
    return nil
  end
  for bag = 0, LAST_BAG do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      if C_Container.GetContainerItemID(bag, slot) == id then
        local data = C_TooltipInfo.GetBagItem(bag, slot)
        for _, line in ipairs(data and data.lines or {}) do
          local t = line.leftText
          if type(t) == "string" and not (issecretvalue and issecretvalue(t)) and t:find("trade this item") then
            local h = tonumber(t:match("(%d+) hour")) or 0
            local m = tonumber(t:match("(%d+) min")) or 0
            return ("%d:%02d"):format(h, m)
          end
        end
      end
    end
  end
end

local function bagSlotOf(id, watch)
  for bag = 0, LAST_BAG do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      if C_Container.GetContainerItemID(bag, slot) == id then
        local used = false
        for _, w in ipairs(watch or {}) do
          used = used or (w.bag == bag and w.slot == slot)
        end
        if not used then
          return bag, slot
        end
      end
    end
  end
end

-- the items awarded to the player the loot master trades with go into the trade window: each as if right-clicked
-- in the bags (UseContainerItem puts an item in an open trade), one every 0.3 s. One the game did not take stays
-- on the strip under the trade window (board "Trade"), for a click.

-- TradeNext() -> the next awarded item to put in this trade, or nil
function Loot.TradeNext()
  local w = tradeWatch
  while w and w.todo[w.next] do
    local it = w.todo[w.next]
    if bagSlotOf(it.id, w) and #w < 6 then
      return it
    end
    w.next = w.next + 1 -- not in the bags (traded already, or sold): the one after
    local _, link = C_Item.GetItemInfo(it.id)
    print(("|cff4fb477LOLA|r %s, awarded to %s, is not in your bags."):format(link or it.id, w.partner))
  end
end

-- TradePut(): the next awarded item into the trade window (on the strip's click, or once as the trade opens)
function Loot.TradePut()
  local it = Loot.TradeNext()
  if not it then
    return
  end
  local w = tradeWatch
  w.next = w.next + 1
  local bag, bslot = bagSlotOf(it.id, w)
  w[#w + 1] = { it = it, count = C_Item.GetItemCount(it.id), bag = bag, slot = bslot }
  pcall(C_Container.UseContainerItem, bag, bslot)
  if ns.LootWindow then
    ns.LootWindow.RefreshTrade()
  end
end

local function onTrade()
  local partner = Comm.UnitFull("NPC")
  if not partner then
    return
  end
  local todo = {}
  for _, s in ipairs(Loot.DB().sessions) do
    for _, it in ipairs(s.items) do
      if it.award and it.award.p == partner and not it.award.traded then
        todo[#todo + 1] = it
      end
    end
  end
  for _, r in ipairs(ns.LootRolls.DB().rolls) do -- loot by rolls
    if r.award and r.award.p == partner and not r.award.traded then
      todo[#todo + 1] = r
    end
  end
  local watch = { todo = todo, next = 1, partner = partner }
  tradeWatch = watch
  local function put()
    if tradeWatch == watch and Loot.TradeNext() then
      Loot.TradePut()
      C_Timer.After(0.3, put)
    end
  end
  put()
  if ns.LootWindow then
    ns.LootWindow.RefreshTrade()
  end
end

-- TradePartner() -> the name of the player in the trade, while LOLA has items for them
function Loot.TradePartner()
  return tradeWatch and tradeWatch.partner
end

local function afterTrade()
  if not tradeWatch then
    return
  end
  local watch = tradeWatch
  tradeWatch = nil
  if ns.LootWindow then
    ns.LootWindow.RefreshTrade()
  end
  C_Timer.After(1, function()
    for _, w in ipairs(watch) do
      if C_Item.GetItemCount(w.it.id) < w.count and not w.it.award.traded then
        w.it.award.traded = true
        ns.LootRolls.Traded(w.it)
      end
    end
    changed()
  end)
end

-- ------------------------------------------------------------------------------------------------- events

local function inRaidInstance()
  local inInstance, kind = IsInInstance()
  return inInstance and kind == "raid"
end

local function onEncounterEnd(_, name, _, _, success)
  if success ~= 1 or not inRaidInstance() then
    return
  end
  lastBoss, lastBossAt = name, GetTime()
  local who = ns.State.Character()
  local tree = ns.State.Tree()
  local raid = select(8, GetInstanceInfo())
  local db = Loot.DB()
  local gear = {}
  for slot = 1, 18 do
    local link = slot ~= 4 and GetInventoryItemLink("player", slot) -- the shirt counts for nothing
    if link then
      gear[slot] = link
    end
  end
  db.kills = ns.SpecHistory.Record(db.kills, {
    t = now(),
    raid = raid,
    tree = tree,
    spec = ns.Specs.For(who.class, tree),
    gear = gear, -- what was worn: upgrades are measured against it for a week (KillGear)
  }, now())
end

-- the items awarded while the boss's loot was closed
local function givePending()
  local db = Loot.DB()
  local left = {}
  for _, g in ipairs(db.give or {}) do
    if now() - g.t < 2 * 3600 then
      if giveFromLoot(g.id, g.p) then
        markGiven(g.id)
      else
        left[#left + 1] = g
      end
    end
  end
  db.give = left
end

local function onLootOpened()
  if not IsInRaid() or not inRaidInstance() then
    return
  end
  givePending()
  local new = {}
  local boss = lastBoss and GetTime() - (lastBossAt or 0) < 900 and lastBoss or UnitName("target") or "?"
  local seen = Loot.DB().lootSeen or {}
  Loot.DB().lootSeen = seen
  for i = 1, GetNumLootItems() do
    local link = GetLootSlotLink(i)
    local quality = select(5, GetLootSlotInfo(i))
    local id = link and tonumber(link:match("item:(%d+)"))
    -- epics and up, each loot window once (it opens again while the loot master hands items out)
    if id and quality and quality >= 4 then
      local key = (UnitGUID("target") or boss) .. ":" .. i .. ":" .. id
      if not seen[key] then
        seen[key] = now()
        holdItem(id, boss)
        new[#new + 1] = id
      end
    end
  end
  for key, t in pairs(seen) do
    if now() - t > 12 * 3600 then
      seen[key] = nil
    end
  end
  if #new > 0 then
    ns.LootRolls.PostLoot(boss, new)
  end
  changed()
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "GUILD_ROSTER_UPDATE" then
    readGuild()
  elseif event == "ENCOUNTER_END" then
    onEncounterEnd(...)
  elseif event == "LOOT_OPENED" then
    onLootOpened()
  elseif event == "TRADE_SHOW" then
    onTrade()
  elseif event == "TRADE_CLOSED" then
    afterTrade()
  elseif event == "CHAT_MSG_WHISPER" and ns.LootRolls.Whispered(...) then
    return -- !sr: what they soft reserved
  elseif CHAT[event] then
    onChat(...)
  end
end)

function Loot.Install()
  Comm.Install()
  Loot.DB()
  ns.LootRolls.Install()
  ns.GargulBridge.Install()
  for _, e in ipairs({
    "GUILD_ROSTER_UPDATE",
    "ENCOUNTER_END",
    "LOOT_OPENED",
    "TRADE_SHOW",
    "TRADE_CLOSED",
  }) do
    frame:RegisterEvent(e)
  end
  for e in pairs(CHAT) do
    frame:RegisterEvent(e)
  end
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    C_GuildInfo.GuildRoster()
  end
  C_Timer.After(15, hello) -- the guild's roster is in by then: who is on the council
end
