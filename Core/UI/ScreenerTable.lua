-- The screener's table for lists of market items outside AME's window (the auction house's Shopping tab): its
-- columns, the watchlist star, confidence bars, faded stale rows, the item menu and the signal's reasons on hover.
local _, ns = ...
local L = ns.L

local W = ns.Widgets
local UI = ns.UI

local avgDays = UI.AvgDays

UI.STALE_DAYS = 3 -- rows whose data is older than this fade

-- the day the market data of the auction house you're at is from (nil before there is any)
local function today()
  local index = ns.AME and ns.AME.CachedIndex and ns.AME:CachedIndex(ns.AME:CurrentShard())
  return index and index.day
end

-- optional = shown only when switched on in the column chooser (default: off unless `on`)
local COLUMNS = {
  { key = "name", label = L["Item"], width = 190, item = true, term = "name" },
  { key = "market", label = L["Market"], width = 86, format = "money", term = "market" },
  {
    key = "avg",
    money = true,
    export = function(s)
      return s["avg" .. avgDays()]
    end,
    width = 86,
    term = "avg",
    optional = true,
    label = function()
      return L["%dd avg"]:format(avgDays())
    end,
    sortKey = function()
      return "avg" .. avgDays()
    end,
    text = function(s)
      return W.Money(s["avg" .. avgDays()], true)
    end,
  },
  {
    key = "vsAvg",
    drop = 1,
    width = 76,
    format = "pct",
    term = "vsAvg",
    label = function()
      return L["vs %d-day avg"]:format(avgDays())
    end,
  },
  { key = "min", label = L["Lowest"], width = 80, format = "money", term = "min", optional = true },
  { key = "change7", drop = 6, label = L["7d"], width = 62, format = "pct", term = "change7", optional = true },
  {
    key = "vol30",
    drop = 5,
    label = L["Volatility"],
    width = 70,
    format = "plainpct",
    term = "vol30",
    optional = true,
  },
  { key = "qty", drop = 3, label = L["Supply"], width = 52, format = "count", term = "qty" },
  { key = "soldPerDay", label = L["Sells/day"], width = 58, format = "rate", term = "sellRate" },
  {
    key = "signal",
    label = L["Signal"],
    width = 64,
    align = "LEFT",
    term = "signal",
    sortKey = "signalRank",
    ascendingFirst = true,
    format = "signal", -- a badge: the tinted pill reads at a glance down the column
  },
  { key = "score", drop = 2, label = L["Score"], width = 50, term = "score" },
  {
    key = "age",
    drop = 7,
    label = L["Age"],
    width = 50,
    optional = true,
    sortKey = "day",
    term = "age",
    text = function(s)
      local d = today() and s.day and today() - s.day
      if not d then
        return W.NONE
      end
      return d <= 0 and L["today"] or L["%dd"]:format(d)
    end,
  },
  {
    key = "phase",
    drop = 8,
    label = L["Phase"],
    width = 110,
    optional = true,
    term = "phase",
    text = function(s)
      return s.phase and ns.Analytics.PHASE_LABEL[s.phase] or W.NONE
    end,
  },
}

-- Why an item has its signal, in words (row tooltips).
function UI.SignalReasons(s, day)
  local lines = {}
  local avg = s.avg30
  if s.market and avg and avg > 0 then
    lines[#lines + 1] = L["Price %s vs its 30-day average"]:format(W.Percent(s.market / avg - 1))
  end
  local sig = s.signal
  if sig == "buy" then
    lines[#lines + 1] = L["Unusually cheap for this item, given how much its price usually moves"]
  elseif sig == "sell" then
    lines[#lines + 1] = L["Unusually expensive for this item, given how much its price usually moves"]
  elseif sig == "hold" then
    lines[#lines + 1] = L["Within its usual range"]
  elseif sig == "wait" then
    lines[#lines + 1] = L["Cheap, but sellers are dumping: wait for the bottom"]
  elseif sig == "disenchant" and s.deValue then
    lines[#lines + 1] = L["Disenchanting is worth about %s; listing nets %s after the cut and deposit"]:format(
      W.Money(s.deValue),
      W.Money(s.vendorNet or 0)
    )
  elseif sig == "vendor" and s.vendorPrice then
    lines[#lines + 1] = L["A vendor pays %s; listing nets %s after the cut and deposit"]:format(
      W.Money(s.vendorPrice),
      W.Money(s.vendorNet)
    )
  else
    lines[#lines + 1] = L["Not enough history to judge yet (%d of %d days)"]:format(s.days or 0, ns.Analytics.MIN_DAYS)
  end
  if s.phase then
    lines[#lines + 1] = L["Market phase: %s"]:format(ns.Analytics.PHASE_LABEL[s.phase])
  end
  if (s.vol30 or 0) > 0.15 then
    lines[#lines + 1] = L["Volatile: its price swings a lot from day to day"]
  end
  if day and s.day and day - s.day > UI.STALE_DAYS then
    lines[#lines + 1] = W.Color("warn", L["Data is %d days old"]:format(day - s.day))
  end
  return lines
end

---------------------------------------------------------------------------------------------------------------------
-- The screener's table, as the Market tab shows it: its columns, the watchlist star, confidence bars, faded stale
-- rows, the item menu and the signal's reasons on hover. Other lists of market items (the auction house's Shopping
-- tab) use the same, with their own click, sort and size: extra = those options.
function UI.ScreenerOpts(extra)
  local opts = {
    columns = COLUMNS,
    itemID = function(s)
      return s.itemID
    end,
    itemMenu = { hide = true },
    star = true,
    confidence = function(s)
      return ns.Analytics.Confidence(s, today())
    end,
    rowAlpha = function(s)
      local day = today()
      return (day and s.day and day - s.day > UI.STALE_DAYS) and 0.5 or 1
    end,
    tooltip = function(tip, s)
      tip:AddLine(" ")
      tip:AddLine(W.Signal(s.signal) .. "  " .. W.Dim(L["why:"]))
      for _, line in ipairs(UI.SignalReasons(s, today())) do
        tip:AddLine(line, 0.85, 0.85, 0.85, true)
      end
      if ns.AME.ahOpen then
        tip:AddLine(L["Shift-click to search the auction house"], 0.6, 0.6, 0.6)
      end
    end,
  }
  for k, v in pairs(extra or {}) do
    opts[k] = v
  end
  return opts
end

-- the columns switched off: defaults (optional ones) overridden by the chooser (Settings "marketColumns")
function UI:MarketHiddenColumns()
  return ns.DataTable.ChosenHidden(COLUMNS, "marketColumns")
end
