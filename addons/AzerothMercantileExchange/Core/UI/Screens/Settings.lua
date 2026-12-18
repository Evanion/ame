-- Settings, behind the cog (board Settings): the sections on the left (General, Tooltips & charts, Selling, Data, and
-- Sharing, which is the Guild tab's page), the picked section's cards on the right (the settingscard widget,
-- Core/UI/Parts/Settings.lua), scrolling when taller than the window. Every row reads and writes ns.Settings; what a
-- change does besides being saved is in S.EFFECTS.
--
--   SettingsScreen.Get(key)                      a setting, with the defaults of the keys this screen adds
--   SettingsScreen.Cards(section, env) -> { { title, rows }, ... }   env: what the game says (see gatherEnv)
--   SettingsScreen.Apply(key, value) -> bool     save a change and do what it does
--   SettingsScreen.FontPath(which) -> path?      the picked LibSharedMedia font ("text" | "heading"), nil: AME's own
--   SettingsScreen.BarTexture() -> path?         the picked bar texture, nil: AME's flat one
local _, ns = ...
local L = ns.L

local App = ns.App

local S = {}
ns.SettingsScreen = S

-- keys this screen adds (Core/Settings.lua's DEFAULTS are shared: they belong there at the cut-over)
S.DEFAULTS = {
  ahMode = "ame", -- at the auction house: "ame" (AME's window takes over) | "game" (the game's window, AME beside it)
  professionMode = "ame", -- opening a profession: "ame" (the Crafting tab) | "game" (the game's window and a frame)
  queueTracker = true, -- the queue's missing reagents in the game's objectives tracker
  fontText = "", -- LibSharedMedia font names; "": AME's own
  fontHeading = "",
  barTexture = "", -- LibSharedMedia statusbar name; "": AME's flat bar
  notifySound = "", -- LibSharedMedia sound name; "": AME's default (Core/Sound.lua)
  soundRequest = true, -- the sound plays when a craft request arrives
  soundAuction = false, -- and when an auction sells or is undercut
  pendingMark = true, -- mark the minimap button and the data broker when something is waiting
  toastActions = true, -- toasts (Core/UI/Screens/Toasts.lua): what a click did
  toastEvents = true, -- and what happens
  toastHideChat = false, -- the game's chat line for a sold or expired auction goes when the toast shows it
}

S.SECTIONS = {
  { "general", L["General"] },
  { "display", L["Tooltips & charts"] },
  { "selling", L["Selling"] },
  { "data", L["Data"] },
  { "sharing", L["Sharing"] },
}

function S.Get(key)
  local v = ns.Settings and ns.Settings:Get(key)
  if v == nil then
    v = S.DEFAULTS[key]
  end
  return v
end

local function opt(value, label)
  return { value = value, label = label }
end

local function lsm()
  local stub = _G.LibStub
  return stub and stub("LibSharedMedia-3.0", true) or nil
end

-- a LibSharedMedia list, AME's own first
local function mediaOptions(kind, own)
  local out = { opt("", own) }
  local media = lsm()
  local ok, list = false, nil
  if media and media.List then
    ok, list = pcall(media.List, media, kind)
  end
  -- AME's own are registered there too (Kit.RegisterFonts); they're the first entry already
  local ours = {}
  for _, n in pairs(ns.Kit and ns.Kit.FONT_NAMES or {}) do
    ours[n] = true
  end
  for _, name in ipairs(ok and type(list) == "table" and list or {}) do
    if not ours[name] then
      out[#out + 1] = opt(name, name)
    end
  end
  if kind == "statusbar" then -- each texture drawn beside its name (Kit.WHITE: AME's flat bar)
    for i, o in ipairs(out) do
      o.texture = i == 1 and (ns.Kit and ns.Kit.WHITE)
        or (media and media.Fetch and media:Fetch("statusbar", o.value, true))
        or nil
    end
  end
  return out
end

function S.FontPath(which)
  local name = S.Get(which == "heading" and "fontHeading" or "fontText")
  local media = lsm()
  if name and name ~= "" and media and media.Fetch then
    return media:Fetch("font", name, true)
  end
end

function S.BarTexture()
  local name = S.Get("barTexture")
  local media = lsm()
  if name and name ~= "" and media and media.Fetch then
    return media:Fetch("statusbar", name, true)
  end
end

-- ------------------------------------------------------------------------------------------------ the cards

local function check(label, key, extra)
  local r = { check = label, key = key, checked = S.Get(key) and true or false }
  for k, v in pairs(extra or {}) do
    r[k] = v
  end
  return r
end

local function field(label, key, options, extra)
  local r = { field = label, key = key, value = S.Get(key), options = options }
  for k, v in pairs(extra or {}) do
    r[k] = v
  end
  return r
end

local function general(env)
  local scales = {}
  for pct = 70, 120, 10 do
    scales[#scales + 1] = opt(pct / 100, ("%d%%"):format(pct))
  end
  local where = { opt("ame", L["The AME window"]), opt("game", L["The game's window"]) }
  local minimap = {
    check = L["Show minimap button"],
    key = "minimap",
    checked = env.minimapLib and not env.minimapHidden or false,
  }
  if not env.minimapLib then
    minimap.check = L["Show minimap button"] .. " " .. L["(needs LibDBIcon; included in releases)"]
    minimap.off = true
  end
  local sounds = {}
  for i, name in ipairs(env.sounds or {}) do
    sounds[i] = opt(name, name)
  end
  local bagOff = not S.Get("baganator")
  return {
    {
      title = L["Window"],
      rows = {
        field(L["Scale"], "windowScale", scales),
        field(L["At the auction house"], "ahMode", where),
        check(
          L["With the game's window: open AME beside it"],
          "openWithAH",
          { indent = true, off = S.Get("ahMode") ~= "game" }
        ),
        check(
          L["With the game's window: keep AME against it"],
          "dockBesideAH",
          { indent = true, off = S.Get("ahMode") ~= "game" }
        ),
        check(L["Search the auction house for the item on screen"], "autoSearch", { indent = true }),
        field(L["Opening a profession"], "professionMode", where),
        check(L["Show the queue's missing reagents in the objectives tracker"], "queueTracker"),
        field(L["Colours"], "theme", {
          opt("auto", L["Follow market"]),
          opt("Horde", L["Horde red"]),
          opt("Alliance", L["Alliance blue"]),
          opt("Neutral", L["Goblin gold"]),
        }),
        check(L["Colour-blind friendly palette"], "colorBlind"),
        minimap,
        check(L["Build market statistics for the Overview"], "marketOverview"),
      },
    },
    {
      title = L["Fonts and bars"],
      rows = {
        field(L["Text font"], "fontText", mediaOptions("font", L["Inter (AME)"])),
        field(L["Heading font"], "fontHeading", mediaOptions("font", L["Marcellus (AME)"])),
        field(L["Bar texture"], "barTexture", mediaOptions("statusbar", L["Flat (AME)"]), { bar = true }),
        {
          text = L["From LibSharedMedia: fonts and bar textures from your other addons' media packs are listed here too. Korean and Chinese text uses the game's own font."],
        },
      },
    },
    {
      title = L["Notifications"],
      rows = {
        { field = L["Sound"], key = "notifySound", value = env.sound, options = sounds },
        check(L["when a price alert fires"], "alertSound", { indent = true }),
        check(L["when a craft request arrives"], "soundRequest", { indent = true }),
        check(L["when an auction sells"], "soundAuction", { indent = true }),
        check(L["Show a toast for what I do"], "toastActions"),
        check(L["Show a toast for what happens"], "toastEvents"),
        check(L["Hide the game's chat line when an auction sells or expires"], "toastHideChat", { indent = true }),
        check(L["Mark the minimap button and the data broker when something is waiting"], "pendingMark"),
        check(L["Tell me in my chat window when a full scan is read"], "announceScans"),
      },
    },
    {
      title = L["Guild bank"],
      rows = {
        check(L["Keep a guild bank's trades apart from mine"], "guildAccounts"),
        {
          text = L["Off: everything you trade is your own, and the guild bank's contents count as yours to use."],
        },
      },
    },
    {
      title = L["Other addons"],
      rows = {
        check(L["Baganator: AME's corners and worth sort"], "baganator"),
        check(L["Signal corner: show HOLD and WAIT too"], "baganatorAllSignals", { indent = true, off = bagOff }),
        check(L["Tip corner: mark items to sell too"], "baganatorSellTip", { indent = true, off = bagOff }),
        field(L["Value corner shows"], "baganatorValue", {
          opt("stack", L["The whole stack"]),
          opt("each", L["One item"]),
        }, { off = bagOff }),
        {
          text = L["Place the corners under Icons, and pick the worth sort as the sort, in Baganator's settings. The tip marks a slot; it never moves anything (junk is Baganator's own)."]
            .. " "
            .. (
              env.baganator and L["Turned off, Baganator lists them until a /reload, but they show nothing."]
              or L["Baganator isn't installed: nothing to do."]
            ),
        },
      },
    },
  }
end

local function display(env)
  local days = {}
  for _, d in ipairs({ 3, 7, 14, 30 }) do
    days[#days + 1] = opt(d, L["%d days"]:format(d))
  end
  local hidden = env.hidden or 0
  return {
    {
      title = L["Tooltips"],
      rows = {
        check(L["Show prices in item tooltips"], "tooltip"),
        field(L["Average period"], "tooltipAvgDays", days),
        check(L["Always show details (otherwise hold Shift)"], "tooltipDetail"),
      },
    },
    {
      title = L["Charts"],
      rows = {
        field(L["Open charts with"], "clickModifier", {
          opt("none", L["Off"]),
          opt("alt", L["Alt-click"]),
          opt("altshift", L["Alt+Shift-click"]),
          opt("ctrlalt", L["Ctrl+Alt-click"]),
        }),
        {
          text = L["Off by default: loot addons use modified clicks. Without one, Shift-click an item while AME shows its Item tab."],
        },
      },
    },
    {
      title = L["Hidden items"],
      rows = {
        {
          text = hidden > 0
              and L["%d items are hidden from the Market, Arbitrage and Portfolio lists. AME still records their prices."]:format(
                hidden
              )
            or L["Nothing hidden. Right-click an item in the Market, Arbitrage or Portfolio list to hide it."],
        },
        {
          buttons = {
            { label = L["Show them"], action = "showHidden", off = hidden == 0 },
            { label = L["Unhide all"], action = "unhideAll", off = hidden == 0 },
          },
        },
      },
    },
  }
end

local function selling()
  local function cut(label, key)
    return {
      input = "",
      label = label,
      key = key,
      value = tostring(S.Get(key) or ""),
      suffix = "%",
      numeric = true,
      width = 44,
    }
  end
  local hours = {}
  for _, h in ipairs({ 2, 8, 24 }) do
    hours[#hours + 1] = opt(h, L["%d h"]:format(h))
  end
  local warns = { opt(0, L["Off"]) }
  for _, pct in ipairs({ 5, 10, 20, 50 }) do
    warns[#warns + 1] = opt(pct, L["%d%% over"]:format(pct))
  end
  return {
    {
      title = L["Selling"],
      rows = {
        cut(L["Faction AH cut"], "cutFaction"),
        cut(L["Goblin AH cut"], "cutNeutral"),
        field(L["Listing length"], "listingHours", hours),
      },
    },
    {
      title = L["Buying"],
      rows = {
        field(L["Warn when the price goes up"], "buyWarnPct", warns),
        {
          text = L["Buying in bulk: when the game's price for the order is this much over what the listings showed, AME says so and the button reads Confirm anyway."],
        },
      },
    },
  }
end

local function data(env)
  local factors = { opt(false, L["Off"]) }
  for _, x in ipairs({ 3, 4, 6, 10 }) do
    factors[#factors + 1] = opt(x, L["%dx off usual"]:format(x))
  end
  local rows = {
    field(L["Full scans"], "scanMode", {
      opt("detailed", L["Detailed: every listing"]),
      opt("fast", L["Fast: cheapest per item"]),
    }),
    {
      text = L["Detailed reads every listing - the most accurate prices - and the game allows one every 15 minutes. Fast reads only each item's cheapest listing, any time; its market prices come from how far above the cheapest each item usually sells, learned from detailed scans and searches. For the Full scan button and /ame scan."],
    },
  }
  if env.summary and env.summary ~= "" then
    rows[#rows + 1] = { text = env.summary }
  end
  rows[#rows + 1] = {
    buttons = {
      { label = L["Import from Auctionator"], action = "importAuctionator" },
      { label = L["Rebuild market data"], action = "rebuild" },
      { label = L["Run self-test"], action = "selftest" },
    },
  }
  rows[#rows + 1] = field(L["Ignore outrageous prices"], "outlierFactor", factors)
  rows[#rows + 1] = {
    text = L["Days where an item's price is this many times above (or below) its neighbouring days are left out of the screener, signals, alerts and charts - typically one listing at a 1000% markup in a thin market."],
  }
  return { { title = L["Data"], rows = rows } }
end

local function sharing()
  return {
    {
      title = L["Sharing"],
      rows = {
        { text = L["Sharing prices with your guild and trusted players is on the Guild tab."] },
        { buttons = { { label = L["Open Sharing"], action = "goSharing" } } },
      },
    },
  }
end

-- what each setting does, shown in the game's tooltip on hover (by setting key, or a button's action)
S.TIPS = {
  guildAccounts = L["For a guild's banker. Adds a For switch to the title bar: what you buy and post while it says the guild is the guild's, and Portfolio shows each account on its own. AME also follows what you take out of and put into the guild bank."],
  windowScale = L["How big the AME window draws, apart from the game's UI scale."],
  ahMode = L["What opens when you talk to an auctioneer: the AME window, which buys, sells and shows your auctions, or the game's own auction house window. The button on each swaps to the other, and AME remembers the last one you used."],
  openWithAH = L["When the game's auction house window opens, AME's window opens next to it."],
  dockBesideAH = L["With the game's auction house window, AME's window sits against its right edge while there is room on screen. It goes back to its own place when the auction house closes."],
  autoSearch = L["At the auction house, Sell and the Item page look up what's on sale for the item you're on, to price it. Off: they wait until you press Search. Full scans only ever start from Full scan."],
  professionMode = L["What opens with a profession: AME's Crafting tab, with its recipe list and Create, or the game's own profession window with AME's bar under it and your queue beside it."],
  queueTracker = L["Lists what your craft queue still needs in the game's objectives tracker, counting up as you gather or buy, the way the game's Track Recipe does for one recipe."],
  theme = L["AME's accent colour. Follow market takes the colour of the auction house you're looking at: red for Horde, blue for Alliance, gold for the goblin houses."],
  colorBlind = L["Draws rises and falls, and good and bad numbers, in blue and orange instead of green and red."],
  minimap = L["AME's button on the minimap. Left-click opens AME, right-click opens Settings."],
  marketOverview = L["The Market tab's Overview shows a market index, listed value, turnover and categories for the whole auction house. Market data takes a little longer to update while this is on."],
  fontText = L["The font for all of AME's text. Inter is AME's own; fonts from your other addons are listed too."],
  fontHeading = L["The font for titles, tabs and headings. Marcellus is AME's own."],
  barTexture = L["How filled bars look, such as the skill bar on Crafting. Each texture in the list is drawn beside its name. Flat is AME's own."],
  notifySound = L["The sound AME plays when something waits on you; pick when below. Picking one plays it."],
  alertSound = L["When an item crosses an alert price you set on a watchlist."],
  soundRequest = L["When someone in your guild asks you to craft, answers your request or agrees to make it."],
  soundAuction = L["When the game tells you one of your auctions sold."],
  toastActions = L["A note on screen when a click adds to a shopping list or the craft queue. Move the toasts in the game's Edit Mode."],
  toastEvents = L["A note on screen when a price alert fires, a craft request comes in, or an auction sells or expires. They are in the bell either way."],
  toastHideChat = L["The toast and the bell say it instead."],
  pendingMark = L["A count on the minimap button and the data broker while alerts, requests or sold auctions wait for you. Opening the notifications clears it."],
  announceScans = L["A line in your own chat window when a full scan starts reading and when it's saved. Only you see it; nothing is sent to anyone. Sharing scans with your guild is on the Guild tab."],
  baganator = L["With Baganator, AME adds corners to its bag slots (signal, tip and value) and a sort by worth. Pick them in Baganator's settings."],
  baganatorAllSignals = L["The signal corner shows BUY and SELL; with this on it shows HOLD and WAIT too."],
  baganatorSellTip = L["The tip corner marks items to craft, disenchant or vendor; with this on it marks items to sell on the auction house too."],
  baganatorValue = L["What the value corner shows: the whole stack's worth, or one item's."],
  tooltip = L["Adds AME's prices, signal and what you hold to the game's item tooltips."],
  tooltipAvgDays = L["How many days the average price in tooltips covers."],
  tooltipDetail = L["Shows the tooltip's full block every time. Off: hold Shift to see it."],
  clickModifier = L["The modified click that opens an item's chart from your bags, chat links and the auction house."],
  showHidden = L["Lists the items you've hidden, on Market."],
  unhideAll = L["Brings every hidden item back into the Market, Arbitrage and Portfolio lists."],
  cutFaction = L["The share the faction auction house keeps from each sale. AME takes it off every sale price it shows."],
  cutNeutral = L["The share the goblin auction houses keep from each sale. AME takes it off every sale price it shows there."],
  listingHours = L["How long AME posts auctions for. A longer listing costs a bigger deposit."],
  buyWarnPct = L["When buying in bulk, AME warns you if the game's price for the order is this much over what the listings showed."],
  scanMode = L["Detailed reads every listing, once every 15 minutes (the game's limit). Fast reads each item's cheapest listing, any time."],
  importAuctionator = L["Brings in the price history Auctionator has saved for this realm, so AME's charts and averages start with it."],
  rebuild = L["Works out prices, signals and averages again from every saved scan. Use it if numbers look wrong after an update."],
  selftest = L["Checks every part of AME in game and saves the timings, then offers a reload so the results are written to disk."],
  outlierFactor = L["Leaves out days where an item's price is this many times above or below the days around it."],
  goSharing = L["Opens Guild · Sharing: who you share prices with, and their requests."],
}

local function withTips(cards)
  for _, card in ipairs(cards) do
    for _, r in ipairs(card.rows or {}) do
      r.tip = r.tip or S.TIPS[r.key]
      for _, b in ipairs(r.buttons or {}) do
        if type(b) == "table" then
          b.tip = b.tip or S.TIPS[b.action]
        end
      end
    end
  end
  return cards
end

function S.Cards(section, env)
  return withTips(S.CardsFor(section, env))
end

function S.CardsFor(section, env)
  env = env or {}
  if section == "display" then
    return display(env)
  elseif section == "selling" then
    return selling()
  elseif section == "data" then
    return data(env)
  elseif section == "sharing" then
    return sharing()
  end
  return general(env)
end

local function kb(bytes)
  return bytes >= 1024 * 1024 and ("%.1f MB"):format(bytes / 1024 / 1024) or ("%.0f KB"):format(bytes / 1024)
end

local function count(t)
  local n = 0
  for _ in pairs(t or {}) do
    n = n + 1
  end
  return n
end

-- Settings, Data: what AME holds, one paragraph per market (the one you're on first), then the totals
local function dataSummaryText()
  local W = ns.Widgets
  local AME = ns.AME
  local lines = {}
  if not AME:HistoryLoaded() then
    lines[#lines + 1] = L["History not loaded yet."]
  else
    local now, me = GetServerTime(), UnitName("player")
    local here = AME:CurrentShard()
    local shards = {}
    for shard in pairs(AME.history.shards) do
      shards[#shards + 1] = shard
    end
    table.sort(shards, function(a, b)
      if (a == here) ~= (b == here) then
        return a == here
      end
      return tostring(a) < tostring(b)
    end)
    local total = 0
    for _, shard in ipairs(shards) do
      local sum = ns.Store.Summary(AME.history.shards[shard], now, me)
      total = total + sum.bytes
      local head = W.Color("white", ns.ShardLabel(shard)) .. (shard == here and W.Dim(" " .. L["(this market)"]) or "")
      local parts = {}
      if sum.from then
        parts[#parts + 1] = L["history from %s (%d days by day, %d weeks by week)"]:format(
          date("%b %d, %Y", sum.from * 86400),
          sum.days,
          sum.weeks
        )
      else
        parts[#parts + 1] = L["no daily history yet"]
      end
      parts[#parts + 1] = L["hourly prices for %d of the last %d hours"]:format(sum.hours, sum.hoursOf)
      parts[#parts + 1] = L["%d full scans and %d searches kept in full (%d yours, %d from others)"]:format(
        sum.full,
        sum.partial,
        sum.mine,
        sum.full + sum.partial - sum.mine
      )
      if sum.newest then
        parts[#parts + 1] = L["newest full scan %s"]:format(W.Ago(sum.newest, now))
      end
      local index = AME.indexes and AME.indexes[shard]
      if index and index.count then
        parts[#parts + 1] = L["%s items"]:format(W.Thousands(index.count))
      end
      local outcomes = count(AME_DB.sellThrough and AME_DB.sellThrough[shard])
      if outcomes > 0 then
        parts[#parts + 1] = L["your listing outcomes for %s items"]:format(W.Thousands(outcomes))
      end
      parts[#parts + 1] = kb(sum.bytes)
      lines[#lines + 1] = head .. "\n" .. table.concat(parts, "  ·  ")
    end
    lines[#lines + 1] = L["All markets: %s of price history."]:format(kb(total))
  end
  local ledger = AME.ledger and AME.ledger.db and AME.ledger.db.entries
  local f = AME_DB.stats.lastFull
  lines[#lines + 1] = table.concat({
    L["Ledger: %s entries"]:format(W.Thousands(ledger and #ledger or 0)),
    f and L["last full scan %s"]:format(W.Ago(f.at, GetServerTime())) or L["No full scan recorded yet."],
  }, "  ·  ")
  return table.concat(lines, "\n\n")
end

-- ------------------------------------------------------------------------------------------------ changes

local function try(fn, ...)
  if type(fn) == "function" then
    ns.Shield(fn, ...) -- its error goes to the game's handler (BugSack)
  end
end

local function redrawBags()
  local bag = ns.Baganator
  if bag and bag.SettingChanged then
    pcall(bag.SettingChanged, bag, S.Get("baganator") ~= false)
  end
end

-- what a change does besides being saved
local function fontsChanged()
  if ns.Kit and ns.Kit.ApplyFonts then
    ns.Kit.ApplyFonts()
  end
  if ns.App and ns.App.Redraw then
    ns.App:Redraw() -- text widths changed: lay it out again
  end
end

S.EFFECTS = {
  fontText = fontsChanged,
  fontHeading = fontsChanged,
  barTexture = fontsChanged,
  windowScale = function(value)
    if ns.App and ns.App.frame and ns.App.frame.SetScale then
      ns.App.frame:SetScale(value)
    end
  end,
  -- AME's widgets on the game's windows (the auction house tabs, the profession frame) take the accent too
  theme = function()
    try(ns.UI and ns.UI.ApplyTheme)
  end,
  colorBlind = function()
    try(ns.UI and ns.UI.ApplyTheme) -- the palette, and what's tinted with it
  end,
  dockBesideAH = function(on)
    local T = ns.AHTakeover
    if T then
      try(on and T.Dock or T.Undock)
    end
  end,
  -- market statistics ride on the market index: on, every index is built again with them; off, they are dropped
  marketOverview = function(on)
    local AME = ns.AME
    if not AME then
      return
    end
    for shard, index in pairs(AME.indexes or {}) do
      if on then
        try(AME.RefreshIndex, AME, shard)
      else
        index.stats = nil
      end
    end
    try(ns.App and ns.App.DataChanged, ns.App)
  end,
  baganator = function(on)
    local bag = ns.Baganator
    if bag and bag.SettingChanged then
      pcall(bag.SettingChanged, bag, on)
    end
  end,
  baganatorAllSignals = redrawBags,
  baganatorSellTip = redrawBags,
  baganatorValue = redrawBags,
  cutFaction = function()
    local AME = ns.AME
    try(AME and AME.InvalidateIndexLater, AME, nil, 2)
  end,
  cutNeutral = function()
    local AME = ns.AME
    try(AME and AME.InvalidateIndexLater, AME, nil, 2)
  end,
  listingHours = function()
    local AME = ns.AME
    try(AME and AME.InvalidateIndex, AME)
  end,
  scanMode = function()
    local B = ns.ScanButton
    try(B and B.Refresh, B)
  end,
  outlierFactor = function()
    local AME = ns.AME
    try(AME and AME.InvalidateIndex, AME)
    try(AME and AME.RebuildIndex, AME)
  end,
  notifySound = function(value)
    if ns.Sound then
      ns.Sound.Preview(value) -- picking one plays it
    end
  end,
  pendingMark = function()
    if ns.Pending then
      try(ns.Pending.Update)
    end
  end,
}

-- values a key accepts (a number box can be typed into)
local function clean(key, value)
  if key == "cutFaction" or key == "cutNeutral" then
    local n = tonumber(value)
    if not n or n < 0 or n > 100 then
      return nil
    end
    return n
  end
  if key == "notifySound" and value == (ns.Sound and ns.Sound.DEFAULT) then
    return ""
  end
  return value
end

function S.Apply(key, value)
  if type(key) ~= "string" then
    return false
  end
  if key == "minimap" then
    local Launcher = ns.Launcher
    if Launcher and Launcher.HasMinimapLibrary and Launcher:HasMinimapLibrary() then
      Launcher:SetMinimap(value and true or false)
      return true
    end
    return false
  end
  local v = clean(key, value)
  if v == nil and value ~= nil then
    return false
  end
  ns.Settings:Set(key, v)
  local effect = S.EFFECTS[key]
  if effect then
    pcall(effect, v)
  end
  return true
end

-- ------------------------------------------------------------------------------------------------ the screen

local function gatherEnv()
  local env = {}
  local Launcher = ns.Launcher
  env.minimapLib = Launcher and Launcher.HasMinimapLibrary and Launcher:HasMinimapLibrary() or false
  local mm = AME_DB and AME_DB.settings and AME_DB.settings.minimap
  env.minimapHidden = mm and mm.hide or false
  env.baganator = ns.Baganator and ns.Baganator.Present and ns.Baganator.Present() or false
  env.sounds = ns.Sound and ns.Sound.List() or {}
  env.sound = ns.Sound and ns.Sound.Chosen() or nil
  local watch = ns.AME and ns.AME.watch
  env.hidden = watch and watch.HiddenCount and watch:HiddenCount() or 0
  local ok, text = pcall(dataSummaryText)
  env.summary = ok and text or nil
  return env
end
S.GatherEnv = gatherEnv

local SIDEBAR_W = 190

local function build(app, params)
  local section = params.section or "general"
  local entries = {}
  for i, sec in ipairs(S.SECTIONS) do
    entries[i] = { key = sec[1], label = sec[2], selected = sec[1] == section }
  end
  local w = app.frame and app.frame:GetWidth() or App.W
  local cardW = math.min(560, math.max(300, (w or App.W) - 24 - SIDEBAR_W - 10 - 8))
  local cards = {}
  for i, c in ipairs(S.Cards(section, gatherEnv())) do
    cards[i] = {
      id = "settings.card" .. i,
      type = "settingscard",
      props = { title = c.title, rows = c.rows, width = cardW },
      meta = { w = cardW },
    }
  end
  return {
    id = "settings",
    type = "row",
    props = { gap = 10 },
    children = {
      {
        id = "settings.nav",
        type = "sidebar",
        props = { entries = entries, action = "section" },
        meta = { w = SIDEBAR_W },
      },
      { id = "settings.cards", type = "scrollcolumn", props = { gap = 10 }, meta = { grow = 1 }, children = cards },
    },
  }
end

App.Screen("settings", {
  Build = build,
  Title = function()
    return L["Settings"]
  end,
  Status = function()
    return L["Settings are saved per account"]
  end,
  actions = {
    section = function(app, p)
      if not p or not p.key then
        return
      end
      if p.key == "sharing" and App.screens.sharing then
        app:Go("sharing")
      else
        app:Go("settings", { section = p.key }, true)
      end
    end,
    setting = function(app, p)
      if p and S.Apply(p.key, p.value) then
        app:Render()
      end
    end,
    showHidden = function(app)
      app:Go("market", { view = "hidden" })
    end,
    unhideAll = function(app)
      local watch = ns.AME and ns.AME.watch
      if watch and watch.UnhideAll then
        watch:UnhideAll()
      end
      local UI = ns.UI
      if UI and UI.SetHidden then
        pcall(UI.SetHidden, UI, nil, false)
      end
      app:Render()
    end,
    importAuctionator = function()
      local AME = ns.AME
      try(AME and AME.Backfill, AME, true)
    end,
    rebuild = function()
      local AME = ns.AME
      try(AME and AME.RebuildIndex, AME)
    end,
    selftest = function()
      if ns.SelfTest and ns.SelfTest.Run then
        pcall(ns.SelfTest.Run, ns.AME)
      end
    end,
    goSharing = function(app)
      app:Go(App.screens.sharing and "sharing" or app:TabScreen("guild"))
    end,
  },
})
