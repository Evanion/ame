-- Market index glue: building, caching and rebuilding each auction house's 30-day summary (MarketIndex.lua),
-- and the watchlist alerts checked against each fresh index.
local _, ns = ...
local L = ns.L

local AME = ns.AME
local say, money = AME.Say, AME.Money

-- Watchlist alerts: checked against each fresh market index (after scans, sync merges and at login).
local ALERT_TEXT = {
  below = L["dropped to %s (alert at %s)"],
  above = L["rose to %s (alert at %s)"],
  buy = L["BUY signal at %s"],
  sell = L["SELL signal at %s"],
}

function AME:CheckAlerts(index)
  if not self.watch then
    return
  end
  local fired = self.watch:Check(index.items)
  for _, a in ipairs(fired) do
    local link = ns.ItemCache.Link(a.itemID)
    local what = ALERT_TEXT[a.kind]:format(money(a.market), a.threshold and money(a.threshold) or "")
    say(ns.Color("warn", L["Alert:"]) .. " %s %s", link or ("item:" .. a.itemID), what)
    if UIErrorsFrame then
      UIErrorsFrame:AddMessage(L["AME alert: %s %s"]:format(link or a.itemID, what), 1, 0.82, 0)
    end
    if self.notices then -- kept for the notification center
      self.notices:Add({ kind = "alert", text = what, itemID = a.itemID }, GetServerTime())
    end
  end
  if #fired > 0 and ns.Sound then
    ns.Sound.Play("alert")
  elseif #fired > 0 and ns.Settings:Get("alertSound") and PlaySound and SOUNDKIT then
    PlaySound(SOUNDKIT.RAID_WARNING or SOUNDKIT.TELL_MESSAGE or 3081)
  end
end

AME.INDEX_DAYS = 30

-- Build a shard's market index inside a store job. The auction house you're at gets rebuilt after every scan, so it
-- keeps its segments decompressed between builds (Store:KeepTexts); other houses' are freed.
function AME:BuildIndex(store, shard, job)
  local current = shard == self:CurrentShard()
  if current then
    for key, other in pairs(self.stores) do
      if key ~= shard then
        other:KeepTexts(false)
      end
    end
  end
  -- VENDOR where selling on this house nets less than a vendor (one listing at your usual length)
  local _, house = ns.SplitShard(shard)
  local cut, hours = ns.Settings:AuctionCut(house), ns.Settings:Get("listingHours")
  -- sell-through from real auction outcomes (yours and your guildmates'): corrects the scans' sales rate, the value
  -- and what a listing nets
  local through = ns.Posting and ns.Posting:SellThroughTotals(shard) or {}
  -- items nobody has listed: only the market's share of the scans' rate counts as sold (SellThrough.Prior)
  local prior = ns.SellThrough.Prior(through)
  local factor = ns.Settings:Get("outlierFactor")
  local function vendorCheck(s)
    local vendor = ns.ItemCache.Get(s.itemID).sellPrice
    if through[s.itemID] then
      ns.SellThrough.Apply(s, through[s.itemID], vendor, prior)
    else
      ns.SellThrough.Estimate(s, prior)
    end
    -- the derived numbers every view shows (Quote): units sold a day, what listing one nets
    s.soldPerDay = ns.Quote.UnitsPerDay(s)
    s.net = ns.Quote.Net(s, cut, vendor and ns.Arbitrage.Deposit(vendor, house, hours) or 0, factor)
    if vendor and vendor > 0 then
      s.vendorPrice = vendor -- kept with the index (saved at logout), so a restored index has it without the client
      ns.Analytics.VendorCheck(s, vendor, cut, ns.Arbitrage.Deposit(vendor, house, hours))
    end
  end
  local index = ns.MarketIndex.Build(
    store,
    ns.Today(GetServerTime()),
    AME.INDEX_DAYS,
    function()
      job:Checkpoint()
    end,
    ns.Settings:Get("outlierFactor"),
    current,
    vendorCheck,
    ns.Settings:Get("marketOverview") and AME.ItemClass or nil
  )
  AME.DisenchantSignals(index, shard, house, cut, hours, function()
    job:Checkpoint()
  end)
  return index
end

-- DE: gear worth more disenchanted than listed (Analytics.DisenchantCheck). After the build, so the materials are
-- priced from the same fresh index (Quote:Disenchant, as the tooltip and Leveling value it). Gear the client hasn't
-- cached yet is skipped (checked again next build).
function AME.DisenchantSignals(index, shard, house, cut, hours, checkpoint)
  if not ns.Disenchant then
    return
  end
  local q = ns.Quote.For(shard, index, { house = house, fresh = false })
  local n = 0
  for id, s in pairs(index.items) do
    if s.market then
      local de = q:Disenchant(id)
      if de then
        local vendor = ns.ItemCache.Get(id).sellPrice
        ns.Analytics.DisenchantCheck(s, de.value, cut, vendor and ns.Arbitrage.Deposit(vendor, house, hours) or 0)
      end
    end
    -- (every 500 items made 20-40 ms frames on a big house: gear's disenchant prices are a few tables each)
    n = n + 1
    if checkpoint and n % 8 == 0 then
      checkpoint()
    end
  end
end

-- an item's class (category), for the market statistics (Market Overview, when switched on); nil when the client
-- doesn't know the item
function AME.ItemClass(itemID)
  return ns.ItemCache.Get(itemID).classID
end

-- Market indexes, one per auction house, built in the background. An index is never dropped while a new one is built:
-- the old one stays in use (stale but shown; the footer says data is updating) and is swapped when the new one is
-- ready, which also refreshes the open tab. Indexes are saved at logout and restored at login, so the screener and
-- tooltips have data right away; a shard is rebuilt only when its history changed since (Store rev) or the day moved.
AME.indexes = {}
AME.indexWaiters = {}
AME.indexBuilding = {} -- [shard] = true while a build runs
AME.indexAgain = {} -- [shard] = true: rebuild once more after the running build (new data arrived meanwhile)
AME.indexStarted = {} -- [shard] = true once the queued build has begun reading history
AME.INDEX_LOW_BUDGET = 3 -- ms per frame for rebuilds while an older index is shown (normal jobs: 8)

-- a shard's market index if there is one (nil otherwise; nothing is started)
function AME:CachedIndex(shard)
  if shard == self.indexShard and self.index then
    return self.index
  end
  return self.indexes[shard]
end

function AME:IndexBusy()
  return next(self.indexBuilding) ~= nil
end

-- Build a fresh index for a shard in the background (low priority when an older one is shown meanwhile).
function AME:RefreshIndex(shard)
  shard = shard or self:CurrentShard()
  if self.indexBuilding[shard] then
    -- a build that hasn't started yet will see the new data anyway
    if self.indexStarted[shard] then
      self.indexAgain[shard] = true
    end
    return
  end
  if not self:LoadHistory() or not self.history.shards[shard] then
    return
  end
  local shown = self:CachedIndex(shard) ~= nil
  self.indexBuilding[shard] = true
  local t0 = debugprofilestop()
  local job = self:WithStore("index-" .. shard, shard, function(store, job)
    AME.indexStarted[shard] = true
    local rev = store.data.rev or 0
    local index = AME:BuildIndex(store, shard, job)
    index.rev = rev
    return index
  end, function(ok, index)
    self.indexBuilding[shard], self.indexStarted[shard] = nil, nil
    if ok and index then
      self:SetIndex(shard, index)
      if shard == self:CurrentShard() then
        AME_DB.stats.indexBuild = { ms = math.floor(debugprofilestop() - t0), items = index.count }
      end
    elseif not ok then
      self:ReportError("market index", index)
    end
    local cbs = self.indexWaiters[shard] or {}
    self.indexWaiters[shard] = nil
    for _, cb in ipairs(cbs) do
      cb(ok and index or nil)
    end
    if self.indexAgain[shard] then
      self.indexAgain[shard] = nil
      self:RefreshIndex(shard)
    end
  end, shown and AME.INDEX_LOW_BUDGET or nil)
  -- a market with no index yet: building it is reading what AME has (in a dungeon, in combat too); a newer one for
  -- a market already shown waits
  if job and not shown then
    job.reads = true
  end
end

-- put an index in use (built, or restored at login) and tell whoever shows it
function AME:SetIndex(shard, index)
  self.indexes[shard] = index
  -- its saved form, ready before logout (an index doesn't change once it's built)
  if not index.savedText and self.jobs then
    self:EncodeIndexLater(shard, index)
  end
  if shard == self:CurrentShard() then
    self.index, self.indexShard = index, shard
    self:CheckAlerts(index)
  end
  ns.Events.Fire("IndexReady", shard)
end

-- cb(index or nil): right away when there is one (a stale one is refreshed in the background), else once built
function AME:IndexFor(shard, cb)
  local cached = self:CachedIndex(shard)
  if cached then
    return cb(cached)
  end
  if not self:OpenHistory() or not self.history.shards[shard] then
    return cb(nil)
  end
  local waiting = self.indexWaiters[shard] or {}
  self.indexWaiters[shard] = waiting
  waiting[#waiting + 1] = cb
  if not self.restoring then -- else the restore answers, or builds it
    self:RefreshIndex(shard)
  end
end

-- Your faction's auction house index (the market you trade in): tooltips and the portfolio value things here, never
-- at the goblin or other faction's house. Built in the background when missing (nil until then).
-- your faction's auction house (the market tooltips quote)
function AME:FactionShard()
  local house = UnitFactionGroup("player")
  if house ~= "Horde" and house ~= "Alliance" then
    house = self:CurrentHouse()
  end
  return ns.ShardKey(self:MarketRealmName(), house)
end

function AME:FactionIndex()
  local shard = self:FactionShard()
  local cached = self:CachedIndex(shard)
  if not cached and self:HistoryLoaded() and self:HasData(shard) then
    self:IndexFor(shard, function() end)
  end
  return cached
end

-- latest order book for an item at an auction house (from a search there), if fresher than maxAge seconds
function AME:BookFor(shard, itemID, maxAge)
  if not self:HistoryLoaded() or not self.history.shards[shard] then
    return nil
  end
  return self:Store(shard):Book(itemID, maxAge)
end

-- New data for a shard (nil: every shard, e.g. a changed outlier setting): rebuild in the background, keeping the
-- current index in use meanwhile.
function AME:InvalidateIndex(shard)
  if shard then
    if self:CachedIndex(shard) or self.indexWaiters[shard] then
      self:RefreshIndex(shard)
    end
    return
  end
  for key in pairs(self.indexes) do
    self:RefreshIndex(key)
  end
end

-- Searches and browsing add a little data at a time: refresh the index once they've been quiet for a while instead
-- of rebuilding it after each one (a rebuild is seconds of background work).
AME.INDEX_QUIET = 60
AME.indexLater = {}
-- shard nil: every house; delay: seconds of quiet (INDEX_QUIET by default)
function AME:InvalidateIndexLater(shard, delay)
  local key = shard or "*"
  local gen = (self.indexLater[key] or 0) + 1
  self.indexLater[key] = gen
  C_Timer.After(delay or AME.INDEX_QUIET, function()
    if self.indexLater[key] == gen then
      self:InvalidateIndex(shard)
    end
  end)
end

-- the index of the auction house you're at
function AME:RebuildIndex()
  self:RefreshIndex(self:CurrentShard())
end

-- Saved indexes: written at logout, read back at login (MarketIndex.Encode / Decode). Encoding a big index takes
-- seconds, too long for the logout frame: an index restored at login keeps the text it came from, and a newly built
-- one is encoded by a low-priority background job (EncodeIndexLater). Logout encodes only an index that job didn't
-- finish.
AME.INDEX_SAVE_BUDGET_MS = 3
function AME:EncodeIndexLater(shard, index)
  local name = "save-index-" .. tostring(shard) -- not "index-": the status row reads that as updating
  self.jobs:Cancel(name)
  self.jobs:Add(name, function(job)
    return ns.MarketIndex.Encode(index, function()
      job:Checkpoint()
    end)
  end, function(ok, text)
    if ok and type(text) == "string" then
      index.savedText = text
    end
  end, AME.INDEX_SAVE_BUDGET_MS)
end

function AME:SaveIndexes()
  local saved = {}
  for shard, index in pairs(self.indexes) do
    local ok, text = true, index.savedText
    if not text then
      ok, text = pcall(ns.MarketIndex.Encode, index)
    end
    if ok then
      -- the market statistics are small plain tables (30 days of totals): saved as they are
      saved[shard] = { rev = index.rev or 0, v = ns.MarketIndex.SAVE_VERSION, s = text, st = index.stats }
    end
  end
  AME_DB.indexCache = saved
end

-- Login: put the saved indexes in use, then rebuild (low priority) those whose history changed or day moved on, and
-- build the ones with history but nothing saved.
function AME:RestoreIndexes()
  local saved = AME_DB.indexCache or {}
  AME_DB.indexCache = nil -- in memory now; written again at logout
  local today = ns.Today(GetServerTime())
  self.restoring = true
  local job = self:WithStore("index-restore", self:CurrentShard(), function(_, job)
    local restored = {}
    local function checkpoint()
      job:Checkpoint()
    end
    for shard, entry in pairs(saved) do
      if self.history.shards[shard] then
        -- decoded in steps (a big index took 1.4 s in one frame): no pcall around it, since WoW's Lua can't yield
        -- across one - a broken save fails the job, and every index is rebuilt instead
        local index = type(entry.s) == "string" and ns.MarketIndex.Decode(entry.s, checkpoint) or nil
        if index then
          index.rev, index.saveVersion = entry.rev, entry.v or 1 -- saves before versioning: 1
          index.stats = type(entry.st) == "table" and entry.st or nil
          -- saved again as it came (it re-encodes to the same text), unless it was saved in an older format
          if index.saveVersion == ns.MarketIndex.SAVE_VERSION then
            index.savedText = entry.s
          end
          restored[shard] = index
        end
        job:Checkpoint()
      end
    end
    return restored
  end, function(ok, restored)
    for shard, index in pairs(ok and restored or {}) do
      self:SetIndex(shard, index)
    end
    for shard, data in pairs(self.history.shards) do
      local index = self.indexes[shard]
      local outdated = index and index.saveVersion and index.saveVersion ~= ns.MarketIndex.SAVE_VERSION
      if not index or outdated or index.rev ~= (data.rev or 0) or index.day ~= today then
        if index or shard == self:CurrentShard() or self:HasData(shard) or self.indexWaiters[shard] then
          self:RefreshIndex(shard)
        end
      end
    end
    -- whoever asked meanwhile, for a market that's restored and current (the others hear from its build)
    self.restoring = nil
    for shard, cbs in pairs(self.indexWaiters) do
      if not self.indexBuilding[shard] then
        self.indexWaiters[shard] = nil
        for _, cb in ipairs(cbs) do
          cb(self:CachedIndex(shard))
        end
      end
    end
  end)
  if job then
    job.reads = true -- last session's market data: the tooltip needs it in a dungeon and in combat too
  else
    self.restoring = nil
  end
end

-- ItemCache facts (class, name, quality) for every item in the index, a few per frame, so the first Market screen
-- doesn't look them all up at once. Run a few seconds after login and whenever an index is built or restored.
function AME:WarmItemFacts()
  self.factsWarming = true -- from the first call on (after login's rush), each new index is warmed too
  local index = self:CachedIndex(self:CurrentShard())
  if not index or self.factsWarmed == index then
    return
  end
  -- not while the saved variant names are still unpacking: the first variant looked up would unpack the rest at
  -- once (a 96 ms frame after login)
  if ns.Packed and ns.Packed.tasks and next(ns.Packed.tasks) then
    return C_Timer.After(1, function()
      self:WarmItemFacts()
    end)
  end
  self.factsWarmed = index
  self.jobs:Add("item-facts", function(job)
    for id in pairs(index.items) do
      ns.ItemCache.Get(id)
      job:Checkpoint() -- after each: one item can cost a few ms (the game's item data), so 100 at once made 300 ms
    end
  end)
end
ns.Events.On("IndexReady", function()
  if AME.factsWarming then
    AME:WarmItemFacts()
  end
end)
