-- Settings: defaults and saved values (AME_DB.settings). Not UI: the scan pipeline, pricing and sync read them too.
-- The Settings tab (UI/SettingsView.lua) edits them; UI/Launcher.lua has the minimap button and the game options page.
local _, ns = ...

local Settings = {}
ns.Settings = Settings

Settings.DEFAULTS = {
  tooltip = true,
  tooltipAvgDays = 7, -- average period shown in tooltips, the screener and the item page: 3 / 7 / 14 / 30
  tooltipDetail = false, -- full tooltip without holding Shift
  chartStyle = "line", -- "line" | "candles"
  theme = "auto", -- window colours: "auto" (follow the viewed market) | "Horde" | "Alliance" | "Neutral"
  -- open an item's chart with a modified click on items and links: "none" | "alt" | "altshift" | "ctrlalt". Off by
  -- default: loot and raid addons (Gargul, AHDB...) use modified clicks on items and item links.
  clickModifier = "none",
  announceScans = true,
  openWithAH = false, -- open the AME window when the auction house opens
  dockToAH = true, -- place AME beside the auction house window when there's room
  windowScale = 1, -- AME's own scale (0.7-1.2), on top of the game's UI scale
  colorBlind = false, -- blue / orange instead of green / red for gains, losses and signals
  sellSwitchesTab = true, -- putting an item up for sale switches an open AME window to the Item tab for it
  alertSound = true,
  cutFaction = 5, -- seller's cut in % at faction auction houses
  cutNeutral = 15, -- and at goblin (neutral) auction houses
  listingHours = 24, -- listing length used for deposits and posting prices (2 / 8 / 24)
  outlierFactor = 4, -- ignore days priced more than this many times off their neighbours (false = off)
  -- the Market tab's Overview (indexes and totals for the whole AH): off by default, since it adds work to every
  -- market index build
  marketOverview = false,
  -- a guild bank's trades kept apart from your own (Core/Accounts.lua): for a guild's banker, off for everyone else
  guildAccounts = false,
  syncGuild = true,
  syncTrusted = true,
  buyWarnPct = 5, -- buying a commodity: warn when the game's price is this many % over the listings shown (0: off)
  scanMode = "detailed", -- AME's full scan: "detailed" (every listing, once per 15 min) or "fast" (cheapest only)
  shareRecipes = true, -- what your characters can craft goes out with sync (guildmates' "who can make it")
  syncProtocol = 2, -- 2: guild fan-out (Core/SyncV2.lua); 1: the lighter original
  baganator = true, -- Baganator: AME's corners and worth sort (Core/UI/Baganator.lua)
  baganatorAllSignals = false, -- the signal corner shows HOLD and WAIT too (otherwise BUY and SELL only)
  baganatorSellTip = false, -- the tip corner marks items to sell too (most of a bag: off, it shows the exceptions)
  baganatorValue = "stack", -- the value corner: "stack" (all of it) or "each" (one)
  ahMode = "ame", -- at the auction house: "ame" (AME takes over) | "game" (the game's window, AME beside it)
  professionMode = "ame", -- opening a profession: "ame" (the Crafting tab) | "game" (the game's window and AME's frame)
  queueTracker = true, -- the queue's missing reagents in the objectives tracker
  fontText = "", -- LibSharedMedia picks ("" = AME's own)
  fontHeading = "",
  barTexture = "",
  notifySound = "", -- the notification sound ("" = AME's default)
  soundRequest = true, -- play it when a craft request arrives
  soundAuction = false, -- and when an auction sells or is undercut
  pendingMark = true, -- mark the minimap button and data broker when something waits
  cooldownAlerts = true, -- tell me when a profession cooldown is ready
  autoSearch = true, -- at the auction house, Sell and the Item page search the item on screen (off: Search does)
  sellRange = "7D", -- the Sell page's chart span (2D, 7D, 30D, 90D, 1Y, All), as last picked
  -- the new window's Market mode when it opens (overview, screener, arbitrage, lists), as last used
  appMarketMode = "overview",
  -- the previous window instead of the redesigned one (/ame old; /ame new comes back). A new key, so everyone starts
  -- on the new window, whatever the preview's newWindow said
  oldWindow = false,
  minimap = { hide = false },
}

function Settings:Init()
  AME_DB.settings = AME_DB.settings or {}
  -- price checks (!pc) were removed: the game no longer lets addons answer in chat
  for _, k in ipairs({ "priceCheck", "priceCheckWhisper", "priceCheckCooldown" }) do
    AME_DB.settings[k] = nil
  end
  if AME_DB.stats then
    AME_DB.stats.priceCheckLog, AME_DB.stats.priceChecks = nil, nil
  end
  AME_DB.priceCheckPrompt = nil -- the popup's position (an unreleased build)
  for k, v in pairs(Settings.DEFAULTS) do
    if AME_DB.settings[k] == nil and type(v) == "table" then
      AME_DB.settings[k] = { hide = v.hide }
    end
  end
  if ns.Launcher then
    ns.Launcher:Init()
  end
  if ns.Widgets and ns.Widgets.ApplyPalette then
    ns.Widgets.ApplyPalette() -- tooltips and chat lines use it before the window exists
  end
end

function Settings:Get(key)
  local s = AME_DB.settings
  if s[key] == nil then
    return Settings.DEFAULTS[key]
  end
  return s[key]
end

function Settings:Set(key, value)
  AME_DB.settings[key] = value
end

-- a saved table setting (created empty): column choices, saved views
function Settings:Table(key)
  local t = AME_DB.settings[key]
  if type(t) ~= "table" then
    t = {}
    AME_DB.settings[key] = t
  end
  return t
end

-- seller's cut (fraction) at a house: Alliance / Horde / Neutral
function Settings:AuctionCut(house)
  local pct = house == "Neutral" and self:Get("cutNeutral") or self:Get("cutFaction")
  return (tonumber(pct) or 0) / 100
end

-- does the current modifier state match the configured chart-click modifier?
function Settings:ClickModifierDown()
  local mode = self:Get("clickModifier")
  if mode == "alt" then
    return IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown()
  elseif mode == "altshift" then
    return IsAltKeyDown() and IsShiftKeyDown() and not IsControlKeyDown()
  elseif mode == "ctrlalt" then
    return IsAltKeyDown() and IsControlKeyDown() and not IsShiftKeyDown()
  end
  return false
end

-- /ame config: the Settings tab of the AME window
function Settings:Open()
  if ns.UI then
    ns.UI:Create()
    ns.UI.frame:Show()
    ns.UI:ShowTab("settings")
  end
end
