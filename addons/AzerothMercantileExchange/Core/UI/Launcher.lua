-- The minimap / broker button, and AME's page in the game's Options > AddOns: a short intro and a button to AME's
-- own Settings tab, where every setting lives (one place to keep them).
local ADDON, ns = ...
local L = ns.L

local W = ns.Widgets

local Launcher = {}
ns.Launcher = Launcher

local TITLE = W.Color("brand", "Azeroth") .. " " .. W.Color("gold", "Mercantile Exchange")

function Launcher:Init()
  self:RegisterOptionsPage()
  self:CreateLauncher()
  self:CreateNoticeFeed()
  if ns.Pending then -- the redesigned window: the minimap and data broker mark what waits on you
    ns.Pending.Attach()
  end
  if ns.Toast then -- notices show as toasts, and the toasts join Edit Mode
    ns.Toast.Start()
  end
end

function Launcher:RegisterOptionsPage()
  local page = CreateFrame("Frame")
  page.name = "Azeroth Mercantile Exchange"
  local title = W.Text(page, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText(TITLE)
  local intro = W.Text(page, "GameFontHighlight")
  intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
  intro:SetWidth(560)
  intro:SetJustifyH("LEFT")
  intro:SetText(
    L["Records auction house prices from every scan and search you run (native APIs; works with any scanning addon), per realm and auction house."]
      .. "\n\n"
      .. L["All of AME's settings are in its own window: %s, Settings tab."]:format(W.Color("brand", "/ame"))
  )
  local open = W.Button(page, L["Open AME settings"], 200, 24, function()
    -- close the game's options first (both the current and the older options window)
    local panel = SettingsPanel or InterfaceOptionsFrame
    if panel and panel:IsShown() then
      pcall(HideUIPanel, panel)
    end
    ns.Settings:Open()
  end)
  open:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -16)
  self.page = page

  local Blizzard = _G.Settings -- the game's options API (not ns.Settings)
  if Blizzard and Blizzard.RegisterCanvasLayoutCategory and Blizzard.RegisterAddOnCategory then
    Blizzard.RegisterAddOnCategory(Blizzard.RegisterCanvasLayoutCategory(page, page.name))
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(page)
  end
end

function Launcher:SetMinimap(show)
  AME_DB.settings.minimap.hide = not show
  local icon = LibStub("LibDBIcon-1.0", true)
  if icon then
    if show then
      icon:Show(ADDON)
    else
      icon:Hide(ADDON)
    end
  end
end

function Launcher:HasMinimapLibrary()
  return LibStub("LibDBIcon-1.0", true) ~= nil
end

-- left-click: the window; right-click: settings (the minimap button, info bars, the addon compartment)
function Launcher.Click(button)
  local app = ns.App
  if button == "RightButton" then
    app:Show()
    app:Go("settings")
  else
    app:Toggle() -- where you left it (Pending opens it on what waits, when something does)
  end
end

-- the launcher's tooltip: the title, where you are, the last scan, and the top buy signals as item names in their
-- quality colours
function Launcher.FillTooltip(tt)
  local rows = { { TITLE }, { W.Dim(ns.ShardLabel(ns.AME:CurrentShard())) } }
  local last = AME_DB.stats.lastFull
  if last then
    rows[#rows + 1] = { L["Last full scan"], date("%b %d %H:%M", last.at) }
  end
  local index = ns.AME.index
  if index then
    rows[#rows + 1] = { L["Items tracked"], W.Count(index.count or 0) }
    local hidden = ns.AME.watch and ns.AME.watch:Hidden() or {}
    local top = ns.MarketIndex.Rank(index, "score", function(s)
      return s.signal == "buy" and not hidden[s.itemID]
    end)
    if #top > 0 then
      rows[#rows + 1] = { " " }
      rows[#rows + 1] = { W.Color("gold", L["Top buy signals"]) }
      for i = 1, math.min(3, #top) do
        local s = top[i]
        rows[#rows + 1] = { ns.Tooltip.Bits({ item = s.itemID }), W.Money(s.market) .. "  " .. W.Percent(s.change7) }
      end
    end
  end
  rows[#rows + 1] = { " " }
  rows[#rows + 1] = { W.Dim(L["Left-click: window   Right-click: settings"]) }
  ns.Tooltip.AddRows(tt, rows)
end

-- LibDataBroker launcher (+ LibDBIcon minimap button when that library is available)
function Launcher:CreateLauncher()
  local LDB = LibStub("LibDataBroker-1.1", true)
  if not LDB then
    return
  end
  local launcher = LDB:NewDataObject(ADDON, {
    type = "data source", -- a data source shows text in info bars: "AME", or "AME 3" when something waits
    text = "AME",
    label = "AME",
    icon = ns.ICON,
    OnClick = function(_, button)
      Launcher.Click(button)
    end,
    OnTooltipShow = Launcher.FillTooltip,
  })
  local icon = LibStub("LibDBIcon-1.0", true)
  if icon and launcher then
    icon:Register(ADDON, launcher, AME_DB.settings.minimap)
  end
end

-- Notifications on info bars (Titan Panel, ChocolateBar, Bazooka...): a LibDataBroker data source, "AME
-- Notifications", whose text says how many notices you haven't seen ("2 new"; nothing new: no text, just the bell).
-- Hover: the newest few. Click: AME's window with the notification center open.
Launcher.FEED = ADDON .. "_Notifications"
Launcher.FEED_TIP = 5

function Launcher.FeedText(unread)
  return unread > 0 and W.Color("bad", L["%d new"]:format(unread)) or ""
end

-- what a notice says, in one line
local function noticeLine(e)
  if e.kind == "alert" then
    local link = e.itemID and ns.ItemCache.Link(e.itemID)
    return (link or ("item:" .. tostring(e.itemID))) .. " " .. (e.text or "")
  elseif e.kind == "request" then
    return L["%s wants to share auction prices with you"]:format(e.who or "?")
  elseif e.kind == "update" then
    return L["A newer version is out: %s (%s has it). Update from CurseForge or your addon manager."]:format(
      e.text or "?",
      e.who or "?"
    )
  end
  return e.text or ""
end

function Launcher:CreateNoticeFeed()
  local LDB = LibStub("LibDataBroker-1.1", true)
  local notices = ns.AME and ns.AME.notices
  if not (LDB and notices) then
    return
  end
  local feed = LDB:NewDataObject(Launcher.FEED, {
    type = "data source",
    label = L["Notifications"],
    text = "",
    icon = "Interface\\Icons\\INV_Misc_Bell_01",
    OnClick = function()
      ns.App:Go("notifications") -- the bell's panel
    end,
    OnTooltipShow = function(tt)
      local rows = { { TITLE } }
      local list, now = notices:List(), GetServerTime()
      if #list == 0 then
        rows[#rows + 1] = { W.Dim(L["No notifications."]) }
      end
      for i = 1, math.min(Launcher.FEED_TIP, #list) do
        local e = list[i]
        rows[#rows + 1] = { W.Color("white", noticeLine(e)), W.Dim(W.Ago(e.at, now)) }
      end
      if #list > Launcher.FEED_TIP then
        rows[#rows + 1] = { W.Dim(L["+ %d older"]:format(#list - Launcher.FEED_TIP)) }
      end
      rows[#rows + 1] = { " " }
      rows[#rows + 1] = { W.Dim(L["Click: open the notifications"]) }
      ns.Tooltip.AddRows(tt, rows)
    end,
  })
  if not feed then
    return
  end
  self.feed = feed
  local function update()
    feed.text = Launcher.FeedText(notices:Unread())
  end
  notices:OnChange(update)
  update()
end

-- The game's addon compartment (retail's addon menu by the minimap), from the TOC's AddonCompartmentFunc lines
function AzerothMercantileExchange_OnAddonCompartmentClick(_, button)
  Launcher.Click(button)
end

function AzerothMercantileExchange_OnAddonCompartmentEnter(_, frame)
  GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
  Launcher.FillTooltip(GameTooltip)
  GameTooltip:Show()
end

function AzerothMercantileExchange_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end
