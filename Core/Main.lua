-- WoW glue: events, scan hooks, load-on-demand history, background jobs. The market index is in Index.lua, slash
-- commands in Commands.lua. Logic lives in the pure modules (Stats, Codec, Store, Ingest, Backfill); this file only
-- wires them to the client.
local ADDON, ns = ...
local L = ns.L

local AME = {}
ns.AME = AME

local HISTORY_ADDON = ADDON .. "_History"
local GetServerTime, debugprofilestop = GetServerTime, debugprofilestop

local function say(fmt, ...)
  local msg = select("#", ...) > 0 and fmt:format(...) or fmt
  DEFAULT_CHAT_FRAME:AddMessage(ns.Color("brand", "AME") .. " " .. msg)
end
AME.Say = say

-- A code error somewhere the UI carries on without the result (a suggestion, a chart, a background pass): saved for
-- /ame status and said in chat once per context and session, instead of passing for "no data".
AME.reported = {}
function AME:ReportError(context, err)
  AME_DB.stats.lastError = { context = context, error = tostring(err), at = GetServerTime() }
  if not self.reported[context] then
    self.reported[context] = true
    say("%s %s", ns.Color("bad", context .. ":"), tostring(err))
  end
end

-- money for chat lines (coin icons)
function AME.Money(copper)
  if not copper then
    return "-"
  end
  return GetCoinTextureString and GetCoinTextureString(copper) or tostring(copper)
end

---------------------------------------------------------------------------------------------------------------------
-- background jobs

AME.jobs = ns.Jobs.New({ budgetMs = 8, clock = debugprofilestop })
AME.JOB_BUDGET, AME.COMBAT_JOB_BUDGET = 8, 2

-- in a dungeon, a raid, a battleground, an arena or a scenario
function ns.InInstance()
  if not _G.IsInInstance then
    return false
  end
  local inside, kind = _G.IsInInstance()
  return inside and kind ~= "none" or false
end

-- In combat or an instance, AME's own work waits: every millisecond counts there. Returns true and why ("combat" or
-- "instance"), or false.
function ns.Quiet()
  if InCombatLockdown and InCombatLockdown() then
    return true, "combat"
  end
  if ns.InInstance() then
    return true, "instance"
  end
  return false
end

-- Background work (rebuilding market data, storing a scan received from the guild...) waits while ns.Quiet(). With
-- AME's window open you asked for something, so it carries on: on a smaller budget in combat.
function AME:JobsMayRun()
  local quiet, why = ns.Quiet()
  if not quiet then
    self.jobs.budgetMs = AME.JOB_BUDGET
    return true
  end
  local old, new = ns.UI and ns.UI.frame, ns.App and ns.App.frame -- either of AME's windows
  if (old and old:IsShown()) or (new and new:IsShown()) then
    self.jobs.budgetMs = why == "combat" and AME.COMBAT_JOB_BUDGET or AME.JOB_BUDGET
    return true
  end
  return false
end
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function()
  if AME.jobs:Busy() and AME:JobsMayRun() then
    AME.jobs:Tick()
  end
end)

---------------------------------------------------------------------------------------------------------------------
-- history (load on demand)

-- does a shard hold any scans or history? (an empty table can exist from an index build)
function AME:HasData(shard)
  local d = self.history and self.history.shards[shard]
  return d ~= nil and (next(d.raw or {}) ~= nil or next(d.days or {}) ~= nil or next(d.weeks or {}) ~= nil)
end

function AME:HistoryLoaded()
  return self.history ~= nil
end

function AME:LoadHistory()
  if self.history then
    return true
  end
  local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  local t0 = debugprofilestop()
  local loaded, reason = load(HISTORY_ADDON)
  if not loaded then
    say(L["could not load %s: %s"], HISTORY_ADDON, tostring(reason))
    return false
  end
  AME_HistoryDB = AME_HistoryDB or {}
  AME_HistoryDB.v = AME_HistoryDB.v or 1
  AME_HistoryDB.shards = AME_HistoryDB.shards or {}
  self.history = AME_HistoryDB
  self:MigrateShardKeys()
  AME_DB.stats.historyLoadMs = math.floor(debugprofilestop() - t0)
  return true
end

-- The item charts' recent scans, split by item bucket ahead of time (Store:WarmSplit), once per session for your
-- faction's auction house: a low-priority background job, so opening an item doesn't wait for it.
AME.WARM_BUDGET_MS = 3
function AME:WarmCharts()
  local shard = self:FactionShard()
  self.warmed = self.warmed or {}
  if not shard or self.warmed[shard] or not self:HistoryLoaded() or not self.history.shards[shard] then
    return
  end
  self.warmed[shard] = true
  self:WithStore("charts-warm", shard, function(store)
    return store:WarmSplit(GetServerTime() - 7 * ns.DAY)
  end, nil, AME.WARM_BUDGET_MS)
end

-- Shard keys used to carry the full realm name; on Forever they're now the ruleset ("PvP|Horde"). Rename old keys,
-- leaving a shard alone if the new key already has data.
function AME:MigrateShardKeys()
  local function migrate(t)
    local moves = {}
    for key in pairs(t) do
      local realm, house = ns.SplitShard(key)
      if realm and ns.HOUSES[house] then
        local newKey = ns.ShardKey(ns.MarketRealm(realm), house)
        if newKey ~= key and t[newKey] == nil then
          moves[key] = newKey
        end
      end
    end
    for old, new in pairs(moves) do
      t[new], t[old] = t[old], nil
    end
  end
  migrate(self.history.shards)
  migrate(AME_DB.backfilled)
end

function AME:CurrentHouse()
  return self.house or AME_DB.lastHouse or UnitFactionGroup("player") or "Neutral"
end

-- Forever (regionally unique names): one economy per ruleset, read from the game's rules like Auctionator does.
-- Elsewhere: the realm name.
local function rulesetFromGameRules()
  if not (RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()) then
    return nil
  end
  local rules, enum = C_GameRules, Enum and Enum.GameRule
  if not (rules and rules.IsGameRuleActive and enum) then
    return nil
  end
  local function on(rule)
    return rule ~= nil and rules.IsGameRuleActive(rule)
  end
  local pvp, rp = on(enum.PvPRuleset), on(enum.RPRuleset)
  if pvp and rp then
    return "RPPvP"
  elseif pvp then
    return "PvP"
  elseif rp then
    return "RP"
  elseif on(enum.HardcoreRuleset) then
    return "HC"
  end
  return "PvE"
end

AME.RulesetFromGameRules = rulesetFromGameRules -- (sync diagnostics show it)

function AME:MarketRealmName()
  local ok, rules = pcall(rulesetFromGameRules)
  return ns.MarketRealm(GetNormalizedRealmName(), ok and rules or nil)
end

function AME:CurrentShard()
  return ns.ShardKey(self:MarketRealmName(), self:CurrentHouse())
end

AME.stores = {}
function AME:Store(shardKey)
  shardKey = shardKey or self:CurrentShard()
  if not self:LoadHistory() then
    return nil
  end
  local store = self.stores[shardKey]
  if not store then
    self.history.shards[shardKey] = self.history.shards[shardKey] or {}
    store = ns.Store.New(self.history.shards[shardKey], {
      compressor = self.compressor,
      now = GetServerTime,
      -- yield for whichever job is running: jobs on the same store can now interleave (normal before low priority)
      yield = function()
        local job = AME.jobs.current
        if job then
          job:Checkpoint()
        end
      end,
    })
    self.stores[shardKey] = store
  end
  return store
end

-- run fn(store) as a background job with time slicing inside the store
-- budgetMs (optional): time per frame for low-priority jobs (see Jobs:Add)
function AME:WithStore(name, shardKey, fn, onDone, budgetMs)
  local store = self:Store(shardKey)
  if not store then
    return
  end
  -- No pcall in here: WoW's Lua 5.1 can't yield across pcall; coroutine.resume already catches errors. The store
  -- yields for whichever job is running (AME:Store).
  self.jobs:Add(name, function(job)
    return fn(store, job)
  end, function(ok, result)
    if onDone then
      onDone(ok, result)
    end
  end, budgetMs)
end

---------------------------------------------------------------------------------------------------------------------
-- ingestion

-- scan pipeline counters, saved so they can be read after a reload
function AME:ScanDiag()
  AME_DB.stats.scan = AME_DB.stats.scan or {}
  return AME_DB.stats.scan
end

function AME:OnSnapshot(snap, t, kind, info)
  if kind == "full" then
    local d = self:ScanDiag()
    d.readDoneAt, d.readItems = GetServerTime(), #snap.ids
  end
  if kind == "error" then
    say(ns.Color("bad", L["scan read failed:"]) .. " %s", tostring(info and info.error))
    return
  end
  local shard = self:CurrentShard()
  local src = UnitName("player") or "?"
  local started = self.scanRequestedAt
  -- a summary scan (cheapest price only): its market from each item's spread; a scan that saw every listing teaches
  -- the spread
  ns.Spread.Take(shard, snap, (info and info.source == "browse") or false)
  ns.Posting:OnSnapshot(shard, snap, t) -- the pricing model learns each item's market from consecutive scans
  self:WithStore("store-" .. kind, shard, function(store)
    local added = store:AddScan(snap, t, src, kind)
    if info and info.books then
      store:SetBooks(info.books)
    end
    return added
  end, function(ok, added)
    if not ok then
      say("%s %s", ns.Color("bad", L["storing %s scan failed:"]:format(kind)), tostring(added))
      return
    end
    if kind ~= "full" then
      -- a search or browse: fold it into the index once searching quiets down, not after every search
      self:InvalidateIndexLater(shard)
    end
    if ns.UI and ns.UI.frame and ns.UI.frame:IsShown() then
      ns.UI:RefreshViewOptions()
    end
    if kind == "partial" and ns.UI and ns.UI.OnItemListings then
      ns.UI:OnItemListings(snap.ids) -- fresh listings: the posting price for those items can update
      if ns.UI.current == "crafting" and ns.UI.frame and ns.UI.frame:IsShown() then
        ns.UI:RefreshCrafting() -- searched items are priced at their listings right away
      end
    end
    if kind == "full" then
      local ms = started and math.floor(debugprofilestop() - started) or nil
      AME_DB.stats.lastFull = {
        at = t,
        shard = shard,
        items = #snap.ids,
        rows = info and info.rows,
        skipped = info and info.skipped,
        msSinceRequest = ms,
        added = added,
      }
      if ns.Settings:Get("announceScans") then
        say(
          L["recorded full scan: %d items from %d listings (%s)"],
          #snap.ids,
          info and info.rows or 0,
          ns.ShardLabel(shard)
        )
      end
      self:RebuildIndex()
      ns.SyncService:PushScan(shard, t)
      ns.SyncService:Announce()
    else
      AME_DB.stats.partials = (AME_DB.stats.partials or 0) + 1
    end
  end)
end

AME.ingest = ns.Ingest.New({
  api = C_AuctionHouse,
  jobs = AME.jobs,
  now = GetServerTime,
  after = function(seconds, fn)
    C_Timer.After(seconds, fn)
  end,
  onSnapshot = function(...)
    AME:OnSnapshot(...)
  end,
  onReadStart = function(rows)
    local d = AME:ScanDiag()
    d.readStartedAt, d.readRows = GetServerTime(), rows
    if ns.Settings:Get("announceScans") then
      say(L["reading full scan (%d listings) in the background..."], rows or 0)
    end
  end,
  -- legacy AH globals, looked up at call time (only used after a QueryAuctionItems hook fires)
  legacy = {
    GetNumAuctionItems = function(...)
      return GetNumAuctionItems(...)
    end,
    GetAuctionItemInfo = function(...)
      return GetAuctionItemInfo(...)
    end,
    GetAuctionItemLink = function(...)
      return GetAuctionItemLink and GetAuctionItemLink(...)
    end,
  },
  learn = function(link)
    return ns.ItemCache.Learn(link)
  end,
  pair = function(link, itemID, suffix)
    return ns.ItemCache.Pair(link, itemID, suffix)
  end,
})

---------------------------------------------------------------------------------------------------------------------
-- What to search the auction house for: the item's full name - a random-suffix item's includes its suffix
-- ("Archer's Gloves of Defense"), which the server matches - searched exactly. A suffix item whose full name AME
-- hasn't seen yet falls back to its base name, searched loosely (every suffix of it).
local function searchTerm(key)
  if not ns.IsVariant(key) then
    return ns.ItemCache.Name(key), true
  end
  local full = ns.ItemCache.variants[key] -- learned from a link (Name() falls back to the base name until then)
  if full then
    return full, true
  end
  return ns.ItemCache.Name(ns.BaseID(key)), false
end

-- Auctionator's shopping search for items (keys). Returns true when a search started.
function AME:AuctionatorSearch(keys)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not api then
    return false
  end
  local terms, loose = {}, false
  for _, key in ipairs(keys) do
    local name, exact = searchTerm(key)
    if name then
      terms[#terms + 1] = { name = name, exact = exact }
      loose = loose or not exact
    end
  end
  if #terms == 0 then
    return false
  end
  if api.MultiSearchAdvanced then -- each term exact or not
    local adv = {}
    for i, t in ipairs(terms) do
      adv[i] = { searchString = t.name, isExact = t.exact }
    end
    if pcall(api.MultiSearchAdvanced, ADDON, adv) then
      return true
    end
  end
  local names = {}
  for i, t in ipairs(terms) do
    names[i] = t.name
  end
  local search = loose and api.MultiSearch or api.MultiSearchExact
  return search ~= nil and pcall(search, ADDON, names) or false
end

-- Search the open auction house for an item, to buy it: Auctionator's shopping search when Auctionator is
-- installed (its public API), otherwise the default auction house window. Returns true when a search started.
function AME:SearchAuctionHouse(itemID)
  if not self.ahOpen then
    say(L["open the auction house first"])
    return false
  end
  local name = itemID and searchTerm(itemID)
  if not name then
    say(L["item not loaded yet - try again in a moment"])
    return false
  end
  if self:AuctionatorSearch({ itemID }) then
    return true
  end
  local shop = ns.AHShopping
  if shop and shop.tab then -- AME's Shopping tab (no Auctionator): search there, not on the game's Buy tab
    shop:SearchItem(itemID, name)
    return true
  end
  local frame = AuctionHouseFrame
  if frame and frame:IsShown() and frame.SearchBar then
    if AuctionHouseFrameDisplayMode and frame.SetDisplayMode then
      pcall(frame.SetDisplayMode, frame, AuctionHouseFrameDisplayMode.Buy)
    end
    local ok = pcall(function()
      frame.SearchBar:SetSearchText(name)
      frame.SearchBar:StartSearch()
    end)
    if ok then
      return true
    end
  end
  if AuctionFrame and AuctionFrame:IsShown() and BrowseName and AuctionFrameBrowse_Search then -- classic AH
    BrowseName:SetText(name)
    return pcall(AuctionFrameBrowse_Search)
  end
  say(L["couldn't start an auction house search for %s"], name)
  return false
end

---------------------------------------------------------------------------------------------------------------------
-- Auctionator backfill (reads Auctionator internals; guarded)

function AME:Backfill(force)
  local shard = self:CurrentShard()
  if AME_DB.backfilled[shard] and not force then
    return
  end
  -- Auctionator's database mixes every auction house of the realm (faction and goblin). Import it into the
  -- faction AH only, so the goblin AH's history stays clean for cross-AH comparisons.
  if self:CurrentHouse() == "Neutral" then
    if force then
      say(
        L["history import from Auctionator is only done at your faction's auction house (its data mixes all houses)."]
      )
    end
    return
  end
  local atr = Auctionator
  local db = atr and atr.Database and atr.Database.db
  local day0 = atr and atr.Constants and atr.Constants.SCAN_DAY_0
  if type(db) ~= "table" or type(day0) ~= "number" then
    return
  end
  -- read in the job, a few hundred items per frame (a big Auctionator database took ~0.4 s in one frame). No pcall
  -- in there (no yielding across it); errors end the job and are reported below.
  self:WithStore("backfill", shard, function(store, job)
    local days = ns.Backfill.FromAuctionator(db, day0, function()
      job:Checkpoint()
    end)
    local n = 0
    for day, rows in pairs(days) do
      if store:ImportDay(day, rows, "auctionator") then
        n = n + 1
      end
      job:Checkpoint()
    end
    return n
  end, function(okDone, n)
    if okDone then
      AME_DB.backfilled[shard] = GetServerTime()
      if (n or 0) > 0 then
        say(L["imported %d days of price history from Auctionator into %s"], n, ns.ShardLabel(shard))
        self:RebuildIndex()
      end
    else
      say(L["history import from Auctionator failed: %s"], tostring(n))
    end
  end)
end

---------------------------------------------------------------------------------------------------------------------
-- events

local events = CreateFrame("Frame")
local handlers = {}
AME.handlers = handlers -- event name -> handler (the dev profiler times them)

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then
    return
  end
  AME_DB = AME_DB or {}
  AME_DB.v = AME_DB.v or 1
  AME_DB.stats = AME_DB.stats or {}
  AME_DB.backfilled = AME_DB.backfilled or {}
  -- random-suffix variants: names, how links name each suffix, and their item strings (see ns.ItemKey)
  AME_DB.variants = AME_DB.variants or {}
  AME_DB.suffixMap = AME_DB.suffixMap or {}
  AME_DB.variantStrings = AME_DB.variantStrings or {}
  ns.ItemCache.Init(AME_DB.variants, AME_DB.suffixMap, AME_DB.variantStrings)
  -- the big ones are saved packed and unpacked after login (Core/Packed.lua): a quicker loading screen
  ns.ItemCache.UnpackLater(AME_DB.variantsPacked, AME_DB.variantStringsPacked)
  AME_DB.variantsPacked, AME_DB.variantStringsPacked = nil, nil
  AME.compressor = ns.Compress.New(LibStub("LibDeflate"))
  AME_DB.notices = AME_DB.notices or {}
  AME.notices = ns.Notices.New(AME_DB.notices) -- before Settings: the broker feed (Launcher) shows it
  ns.Settings:Init()
  AME_DB.watch = AME_DB.watch or {}
  AME.watch = ns.Watch.New(AME_DB.watch)
  AME_DB.shopping = AME_DB.shopping or {}
  AME.shopping = ns.Shopping.New(AME_DB.shopping)
  ns.Trading:Init()
  ns.Posting:Init()
end

-- save the market indexes so the next login has data right away (AME:RestoreIndexes)
function handlers.PLAYER_LOGOUT()
  ns.SyncService:SaveV2()
  if AME:HistoryLoaded() then
    AME:SaveIndexes()
  end
  -- big tables of small entries go out packed: one string each, the one read at login or packed in the background
  -- when nothing changed since (Core/Packed.lua)
  ns.Posting:PackForSave()
  AME_DB.variantsPacked, AME_DB.variantStringsPacked = ns.ItemCache.PackForSave()
  AME_DB.variants, AME_DB.variantStrings = nil, nil
end

function handlers.PLAYER_LOGIN()
  ns.Packed.Start()
  -- an auction posted, by AME or any other window: a guild's pays its listing deposit (Core/Accounts.lua)
  for _, name in ipairs({ "PostItem", "PostCommodity" }) do
    if C_AuctionHouse and C_AuctionHouse[name] then
      hooksecurefunc(C_AuctionHouse, name, function(itemLocation)
        ns.Trading:Posted(itemLocation)
      end)
    end
  end
  -- gold into and out of the guild bank (Core/Accounts.lua): the calls say how much, PLAYER_MONEY that it moved
  for kind, name in pairs({ ["in"] = "DepositGuildBankMoney", out = "WithdrawGuildBankMoney" }) do
    if _G[name] then
      hooksecurefunc(name, function(amount)
        ns.Trading:GuildGold(kind, amount)
      end)
    end
  end
  C_Timer.After(2, function()
    ns.Trading:ScanBags()
  end)
  if C_AuctionHouse and C_AuctionHouse.ReplicateItems then
    hooksecurefunc(C_AuctionHouse, "ReplicateItems", function()
      AME.scanRequestedAt = debugprofilestop()
      local d = AME:ScanDiag()
      d.requests, d.lastRequestAt, d.eventsSinceRequest = (d.requests or 0) + 1, GetServerTime(), 0
      d.lastReplicateAt = GetServerTime() -- the game allows one every 15 minutes (ScanButton)
      AME.ingest:OnReplicateRequested()
    end)
  end
  -- browse summary scan (Auctionator's default full scan): an unfiltered browse query paged to the end
  if C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
    hooksecurefunc(C_AuctionHouse, "SendBrowseQuery", function(query)
      AME.ingest:OnBrowseQuery(query)
      local text = type(query) == "table" and query.searchString
      AME.browseText = text and text:match("^%s*(.-)%s*$") ~= "" and text:match("^%s*(.-)%s*$") or nil
      if AME.ingest.browseRequested then
        AME.scanRequestedAt = debugprofilestop()
        local d = AME:ScanDiag()
        d.requests, d.browseRequests = (d.requests or 0) + 1, (d.browseRequests or 0) + 1
        d.lastRequestAt, d.eventsSinceRequest = GetServerTime(), 0
      end
    end)
  end
  -- legacy AH API (classic flavours): a getAll query is a full scan; any other query is a search, recorded once
  -- all its pages are in
  if QueryAuctionItems then
    hooksecurefunc(
      "QueryAuctionItems",
      function(name, minLevel, maxLevel, page, isUsable, quality, getAll, exact, filterData)
        if getAll then
          AME.scanRequestedAt = debugprofilestop()
          local d = AME:ScanDiag()
          d.requests, d.getAllRequests = (d.requests or 0) + 1, (d.getAllRequests or 0) + 1
          d.lastRequestAt, d.eventsSinceRequest = GetServerTime(), 0
          AME.ingest:OnGetAllRequested()
        else
          AME.ingest:OnLegacyQuery(name, minLevel, maxLevel, page, isUsable, quality, exact, filterData)
        end
      end
    )
  end
  for _, e in ipairs({
    "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED",
    "REPLICATE_ITEM_LIST_UPDATE",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    "GUILD_ROSTER_UPDATE",
    "PLAYER_GUILD_UPDATE",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_ENTERING_WORLD",
    "MAIL_INBOX_UPDATE",
    "CHAT_MSG_SYSTEM",
    "BAG_UPDATE_DELAYED",
    "PLAYER_MONEY",
    "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED",
    "PLAYERBANKSLOTS_CHANGED",
    "GUILDBANKFRAME_OPENED",
    "GUILDBANKFRAME_CLOSED",
    "GUILDBANK_UPDATE_MONEY",
    "GUILDBANKBAGSLOTS_CHANGED",
    "OWNED_AUCTIONS_UPDATED",
    "AUCTION_CANCELED",
    "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "COMMODITY_SEARCH_RESULTS_UPDATED",
    "ITEM_SEARCH_RESULTS_UPDATED",
    "AUCTION_ITEM_LIST_UPDATE",
    "PLAYER_LOGOUT",
  }) do
    pcall(events.RegisterEvent, events, e) -- tolerate events a client flavour doesn't have
  end
  if ns.Tooltip then
    ns.Tooltip:Install()
  end
  if ns.Baganator then
    ns.Baganator:Install() -- Baganator's icon corners and junk plugin, when it's installed
  end
  -- load history shortly after login (not during it, nor in combat or an instance) so tooltips have market data;
  -- anything that needs it sooner loads it then (LoadHistory)
  local function loadHistory()
    if ns.Quiet() and not AME:HistoryLoaded() then
      C_Timer.After(2, loadHistory)
      return
    end
    if AME:LoadHistory() and not AME.indexesRestored then
      AME.indexesRestored = true
      -- last session's market indexes right away; rebuilt in the background where the history changed since
      AME:RestoreIndexes()
      AME:WarmCharts() -- queued after the indexes, at a low priority
    end
  end
  C_Timer.After(3, loadHistory)
  -- build the AME window in idle moments, so opening it the first time doesn't stutter
  C_Timer.After(6, function()
    if ns.UI and ns.UI.Prebuild then
      ns.UI:Prebuild()
    end
  end)
  ns.Professions:Start()
  if ns.Legacy then
    ns.Legacy:Start()
  end
  if ns.ProfessionBar then
    ns.ProfessionBar:Start()
  end
  if ns.RecipeSources then
    ns.RecipeSources:Start()
  end
  if ns.SyncService:Init(AME, AME.syncTransport) then
    -- hide "No player named X is currently playing" when X logged off while AME was whispering them
    local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or _G.ChatFrame_AddMessageEventFilter
    if addFilter then
      addFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
        return ns.SyncService:ChatFilter(msg)
      end)
    end
    ns.SyncService:Start()
  end
end

-- The AH searched one item (you picked it to sell or buy - in the game's window or an addon's, like Auctionator's
-- sell tab): the Item tab shows it right away. Debounced, so a shopping list searching item after item doesn't flick
-- through them all.
local followGen = 0
local function followSearch(itemID)
  if not (itemID and ns.UI and ns.UI.FollowAuctionItem) then
    return
  end
  if ns.AHSearch and ns.AHSearch:Busy() then
    return -- AME's own searches (the shopping tab) don't pull the window along
  end
  followGen = followGen + 1
  local gen = followGen
  C_Timer.After(0.25, function()
    if gen == followGen then
      ns.UI:FollowAuctionItem(itemID)
    end
  end)
end

-- the game's sell tabs: an item put in the sell slot (dragged, or right-clicked from the bags) is followed even when
-- the game runs no search for it
local sellHooked = false
local function hookSellSlots()
  local ah = AuctionHouseFrame
  if sellHooked or not ah then
    return
  end
  sellHooked = true
  for _, key in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
    local f = rawget(ah, key)
    if type(f) == "table" and f.SetItem then
      hooksecurefunc(f, "SetItem", function(_, location)
        local id = location and C_Item and C_Item.GetItemID and select(2, pcall(C_Item.GetItemID, location))
        if type(id) == "number" then
          followSearch(id)
        end
      end)
    end
  end
end

function handlers.AUCTION_HOUSE_SHOW()
  AME.ahOpen = true
  -- the window stays open after the auction house closes only when it was open before it opened
  AME.openBeforeAH = ns.UI and ns.UI.frame and ns.UI.frame:IsShown() or false
  hookSellSlots()
  C_Timer.After(0.5, hookSellSlots) -- the game's window may load after this event reaches AME
  AME.house = UnitFactionGroup("npc") or "Neutral"
  AME_DB.lastHouse = AME.house
  if ns.UI then
    ns.UI.viewHouse = nil -- follow the auction house you're at (also when the window opens later)
  end
  if ns.UI and ns.UI.frame and ns.UI.frame:IsShown() then
    ns.UI:ViewChanged()
    ns.UI:ApplyTheme()
  end
  -- the new window (/ame new) takes over the auction house, or sits beside the game's (Core/UI/AHTakeover.lua)
  local tookOver = ns.AHTakeover and ns.AHTakeover.OnShow()
  -- once the auction house window is up (next frame): an open AME window docks beside it, or takes its "with the
  -- auction house" place
  C_Timer.After(0, function()
    if ns.UI and ns.UI.frame and ns.UI.frame:IsShown() then
      ns.UI:ApplyPlacement()
    end
  end)
  if not tookOver and ns.Settings:Get("openWithAH") and ns.UI and not (ns.UI.frame and ns.UI.frame:IsShown()) then
    ns.UI:Toggle()
  end
  if AME:LoadHistory() then
    AME:Backfill(false)
    AME:WarmCharts()
  end
  ns.Trading:QueryAuctions()
  -- AME's shopping tab on the game's window (once it's there), last: whatever goes wrong adding it is reported, and
  -- the auction house works on (the house, the history, a scan's recording)
  if ns.AHShopping then
    local function attach()
      xpcall(function()
        ns.AHShopping:Attach()
      end, _G.geterrorhandler and _G.geterrorhandler() or print)
    end
    attach()
    C_Timer.After(0.5, attach)
  end
end

function handlers.GUILD_ROSTER_UPDATE()
  if ns.SyncService.trust then
    ns.SyncService:GuildRosterChanged()
  end
end
handlers.PLAYER_GUILD_UPDATE = handlers.GUILD_ROSTER_UPDATE

-- out of combat, or out of an instance: the guild information can be read again
function handlers.PLAYER_REGEN_ENABLED()
  ns.SyncService:RetryGuildBlocklist()
end
handlers.PLAYER_ENTERING_WORLD = handlers.PLAYER_REGEN_ENABLED

-- portfolio: auction mail, bags, bank, own auctions
function handlers.CHAT_MSG_SYSTEM(msg)
  ns.Trading:OnSystemMessage(msg)
  if ns.SyncService.enabled then
    ns.SyncService:OnSystemMessage(msg)
  end
end

-- the new window: drawn again if what its screen shows changed (App:DataChanged)
local function dataChanged()
  if ns.App and ns.App.DataChanged then
    ns.App:DataChanged()
  end
end

function handlers.MAIL_INBOX_UPDATE()
  ns.Trading:ScanMail()
  ns.Trading:ScanMailItems() -- what's waiting there now (won auctions taken out leave it)
  dataChanged()
end

-- your gold, for Home's net worth
function handlers.PLAYER_MONEY()
  ns.Trading:ScanMoney()
  dataChanged()
end

function handlers.BAG_UPDATE_DELAYED()
  ns.Trading:ScanBags()
  if ns.Trading.bankOpen then -- the bank's tabs can fill in after it opens, and items move to and from it
    ns.Trading:ScanBank()
  end
  -- a shopping list on screen counts what you hold
  local ui = ns.UI
  if ui and ui.marketView and ui.marketView:IsShown() and ui.ShoppingSelected and ui:ShoppingSelected() then
    ui:RenderMarket()
  end
  dataChanged()
end

function handlers.BANKFRAME_OPENED()
  ns.Trading.bankOpen = true
  ns.Trading:ScanBank()
end
-- (the game also sends this away from the bank, at login: the bank reads empty then, and what was recorded stays)
function handlers.PLAYERBANKSLOTS_CHANGED()
  if ns.Trading.bankOpen then
    ns.Trading:ScanBank()
  end
end
function handlers.BANKFRAME_CLOSED()
  ns.Trading.bankOpen = nil
end

-- the guild bank: every tab is asked for on opening; what arrives (and each change) is counted again
function handlers.GUILDBANKFRAME_OPENED()
  ns.Trading:ScanBags() -- the bags as they are now: what changes while the bank is open went in or came out
  ns.Trading.guildBankOpen = true
  ns.Trading:ScanGuildBank(true)
end
function handlers.GUILDBANKFRAME_CLOSED()
  ns.Trading.guildBankOpen = nil
end
function handlers.GUILDBANK_UPDATE_MONEY()
  ns.Trading:ScanGuildBank()
  dataChanged()
end
local guildBankPending
function handlers.GUILDBANKBAGSLOTS_CHANGED()
  if guildBankPending then -- it comes in bursts (a tab arriving, each move): count once they settle
    return
  end
  guildBankPending = true
  C_Timer.After(0.3, function()
    guildBankPending = nil
    ns.Trading:ScanGuildBank()
  end)
end

function handlers.OWNED_AUCTIONS_UPDATED()
  ns.Trading:ScanAuctions()
  dataChanged() -- the Auctions screen: a cancelled auction leaves it
end

-- a cancel went through: ask for your auctions again, so the list (and the Auctions screen) loses it
function handlers.AUCTION_CANCELED()
  ns.Trading:QueryAuctions()
end

function handlers.AUCTION_HOUSE_CLOSED()
  AME.ahOpen = false
  if ns.AHTakeover then
    ns.AHTakeover.OnClosed()
  end
  -- opened while at the auction house (with it, or by hand): it closes with it
  if not AME.openBeforeAH and ns.UI and ns.UI.frame and ns.UI.frame:IsShown() then
    ns.UI.frame:Hide()
  end
  AME.openBeforeAH = nil
  if ns.UI and ns.UI.frame and ns.UI.frame:IsShown() then
    ns.UI:ApplyPlacement() -- back to where it sits without the auction house
  end
  if ns.UI and ns.UI.RenderArbitrage then
    ns.UI:RenderArbitrage()
  end
  local ingest = AME.ingest
  if ingest.reading or ingest.requested then
    -- the scan is over: the button stops saying "Scanning..." and counts down the game's 15 minutes instead
    AME:ScanDiag().abortedAt = GetServerTime()
  end
  if ns.ScanButton then
    ns.ScanButton.fast = nil -- a fast scan's paging stops with the auction house: another can go next visit
  end
  if ingest.reading then
    local d = AME:ScanDiag()
    d.aborted = (d.aborted or 0) + 1
    say(
      ns.Color("warn", L["the AH closed before AME finished reading the full scan; it wasn't recorded."])
        .. " "
        .. L['Keep the AH open until AME says "recorded full scan".']
    )
  end
  AME.ingest:OnAuctionHouseClosed()
end

function handlers.REPLICATE_ITEM_LIST_UPDATE()
  local d = AME:ScanDiag()
  d.events = (d.events or 0) + 1
  d.eventsSinceRequest = (d.eventsSinceRequest or 0) + 1
  AME.ingest:OnReplicateUpdate()
end

-- A name typed into the auction house's search box (the game's Buy tab): the list it shows names no single item, so
-- the Item tab follows the row named exactly what you typed, or the only item listed. Once per search.
function AME:FollowBrowseText()
  local text = self.browseText
  local api = C_AuctionHouse
  if not (text and api and api.GetBrowseResults) then
    return nil
  end
  local results = api.GetBrowseResults() or {}
  local want, only, ids = text:lower(), nil, {}
  for _, row in ipairs(results) do
    local key = row.itemKey
    local id = key and key.itemID
    if id then
      local item = ns.ItemKey(id, key.itemSuffix)
      if not ids[item] then
        ids[item], only = true, only == nil and item or false
      end
      local name = ns.ItemCache.Name(item)
      if name and name:lower() == want then
        self.browseText = nil
        return item
      end
    end
  end
  if only then
    self.browseText = nil
    return only
  end
  return nil
end

function handlers.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED()
  local d = AME:ScanDiag()
  d.events = (d.events or 0) + 1
  d.eventsSinceRequest = (d.eventsSinceRequest or 0) + 1
  AME.ingest:OnBrowseResults()
  AME.followBrowse()
end
handlers.AUCTION_HOUSE_BROWSE_RESULTS_ADDED = handlers.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED

AME.followBrowse = function()
  local item = AME:FollowBrowseText()
  if item then
    followSearch(item)
  end
end

function handlers.COMMODITY_SEARCH_RESULTS_UPDATED(itemID)
  AME.ingest:OnCommodityResults(itemID)
  followSearch(itemID)
end

-- a page of a legacy search (classic AH window, Auctionator's legacy searches)
function handlers.AUCTION_ITEM_LIST_UPDATE()
  AME.ingest:OnLegacyListUpdate()
end

function handlers.ITEM_SEARCH_RESULTS_UPDATED(itemKey)
  AME.ingest:OnItemResults(itemKey)
  followSearch(type(itemKey) == "table" and ns.ItemKey(itemKey.itemID, itemKey.itemSuffix) or nil)
end

events:SetScript("OnEvent", function(_, event, ...)
  local h = handlers[event]
  if h then
    h(...)
  end
end)
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
