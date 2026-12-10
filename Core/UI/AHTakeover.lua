-- At the auction house (Settings: At the auction house). "ame": AME's window is the auction
-- house: the game's window is put out of sight (not closed: closing it ends the visit) and AME's opens. "game": the
-- game's window, with AME's beside it when "open AME beside it" is on. "Use the game's AH" in AME's title bar and
-- "Open in AME" on the game's window swap between them, and the last one used is remembered (ahMode).
--
--   AHTakeover.OnShow()     AUCTION_HOUSE_SHOW
--   AHTakeover.OnClosed()   AUCTION_HOUSE_CLOSED
--   AHTakeover.UseGame()    swap to the game's window
--   AHTakeover.UseAME()     swap to AME's
--   AHTakeover.Dock()       with the game's window: AME's against its right edge (Undock: back to its own place)
--   AHTakeover.Follow(id)   with the game's window: AME's Item page shows the item the game's window is on
local _, ns = ...
local L = ns.L

local T = {}
ns.AHTakeover = T

local function game()
  return _G.AuctionHouseFrame
end

local function app()
  return ns.App
end

-- out of sight: invisible, a speck, and off the screen (its buttons can't catch a click); the visit stays open
local function tuck(f)
  if not f or f.ameTucked then
    return
  end
  f.ameTucked = { alpha = f:GetAlpha(), scale = f:GetScale() }
  f:SetAlpha(0)
  f:SetScale(0.001)
  if f.EnableMouse then
    f:EnableMouse(false)
  end
end

local function untuck(f, hiding)
  local saved = f and f.ameTucked
  if not saved then
    return
  end
  f.ameTucked = nil
  f:SetScale(saved.scale or 1)
  f:SetAlpha(saved.alpha or 1)
  if f.EnableMouse then
    f:EnableMouse(true)
  end
  if not hiding and _G.UpdateUIPanelPositions then
    pcall(_G.UpdateUIPanelPositions, f) -- back in its place among the game's windows
  end
  -- what sizes itself to its text on the window was left alone while it was out of sight (Widgets.Measurable)
  if ns.ScanButton and ns.ScanButton.button then
    ns.ScanButton:Refresh()
  end
end

-- however the game's window closes (the visit ends, Escape, another addon), it is back to normal size and opacity
-- before it opens again: the game draws its borders as it shows the window, and can't at a speck's scale
local function watchHide(f)
  if f and not f.ameHideHooked and f.HookScript then
    f.ameHideHooked = true
    f:HookScript("OnHide", function(self)
      untuck(self, true) -- the game is putting it away: no need to place it among its windows
    end)
  end
end

-- "Open in AME" on the game's window, left of its close button
local function swapButton(f)
  if not f or f.ameOpen then
    return
  end
  local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  b:SetSize(110, 22)
  local close = f.CloseButton or _G.AuctionHouseFrameCloseButton
  if close then
    b:SetPoint("RIGHT", close, "LEFT", -4, 0)
  else
    b:SetPoint("TOPRIGHT", -30, -1)
  end
  b:SetText(L["Open in AME"])
  b:SetScript("OnClick", function()
    T.UseAME()
  end)
  f.ameOpen = b
end

-- ------------------------------------------------------------------------------------------------ beside it
-- With the game's window (ahMode "game"), AME's window sits against its right edge while there is room on screen
-- (Settings: dockBesideAH). The place isn't saved: when the auction house closes, or AME's window takes over,
-- it is back where you last put it.

-- is there room for AME's window to the right of the game's?
function T.FitsBeside(f, w)
  local right, screen = f:GetRight(), UIParent:GetRight()
  if not (right and screen and w:GetWidth()) then
    return false
  end
  local ui = UIParent:GetEffectiveScale() or 1
  return right * (f:GetEffectiveScale() or 1) / ui + 6 + w:GetWidth() * (w:GetEffectiveScale() or 1) / ui <= screen
end

function T.Dock()
  local f, a = game(), app()
  local w = a and a.frame
  if
    not (f and w and w:IsShown() and f:IsShown())
    or f.ameTucked
    or not (ns.AME and ns.AME.ahOpen)
    or ns.Settings:Get("ahMode") ~= "game"
    or not ns.Settings:Get("dockBesideAH")
    or not T.FitsBeside(f, w)
  then
    return false
  end
  w:ClearAllPoints()
  w:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, 0)
  T.docked = true
  return true
end

function T.Undock()
  if T.docked then
    T.docked = nil
    app():Place()
  end
end

-- ------------------------------------------------------------------------------------------------ following
-- With the game's window, AME's Item page follows it: the item the game's window searched for (to buy, or to price
-- what you're selling) or has in its sell slot. Only while the Item page is the one showing, and not while you're
-- typing in AME. Debounced, so a search running through many items doesn't flick through them all.
local followGen = 0

local function typingInAME(frame)
  local get = _G.GetCurrentKeyBoardFocus
  local focus = get and get()
  while type(focus) == "table" do
    if focus == frame then
      return true
    end
    focus = focus.GetParent and focus:GetParent() or nil
  end
  return false
end

local function following()
  local a = app()
  return ns.Settings:Get("ahMode") == "game"
    and ns.AME
    and ns.AME.ahOpen
    and a
    and a.frame
    and a.frame:IsShown()
    and (a:Current()) == "item"
end

function T.ShowItem(itemID)
  if not following() then
    return false
  end
  -- a search names the plain item: when you're selling a variant of it ("of the Bear"), the sell slot knows which
  if not ns.IsVariant(itemID) and ns.SellAssist and ns.SellAssist.CurrentItem then
    local ok, selling = pcall(ns.SellAssist.CurrentItem, ns.SellAssist)
    if ok and selling and ns.BaseID(selling) == itemID then
      itemID = selling
    end
  end
  local a = app()
  local _, params = a:Current()
  if params.item == itemID or typingInAME(a.frame) then
    return false
  end
  a:Go("item", { item = itemID })
  return true
end

function T.Follow(itemID)
  if type(itemID) ~= "number" or not following() then
    return
  end
  if ns.AHSearch and ns.AHSearch.Busy and ns.AHSearch:Busy() then
    return -- AME's own searches don't pull the page along
  end
  followGen = followGen + 1
  local gen = followGen
  C_Timer.After(0.25, function()
    if gen == followGen then
      T.ShowItem(itemID)
    end
  end)
end

-- the game's sell tabs: an item put in the sell slot (dragged, or right-clicked from the bags) is followed even when
-- the game runs no search for it
local function hookSellSlots(f)
  if not f or f.ameSellHooked or not hooksecurefunc then
    return
  end
  f.ameSellHooked = true
  for _, key in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
    local slot = rawget(f, key)
    if type(slot) == "table" and slot.SetItem then
      hooksecurefunc(slot, "SetItem", function(_, location)
        local id = location and C_Item and C_Item.GetItemID and select(2, pcall(C_Item.GetItemID, location))
        if type(id) == "number" then
          T.Follow(id)
        end
      end)
    end
  end
end

function T.UseGame()
  local f, a = game(), app()
  ns.Settings:Set("ahMode", "game")
  T.swapping = true
  untuck(f)
  if a then
    a:Hide()
  end
  T.swapping = false
  swapButton(f)
end

function T.UseAME()
  local f, a = game(), app()
  ns.Settings:Set("ahMode", "ame")
  T.Undock()
  tuck(f)
  if a then
    a:Show()
  end
end

function T.OnShow()
  local a = app()
  T.openBefore = a.frame and a.frame:IsShown() or false
  -- the game's window may build itself after the event: once it's there (next frame), place both
  C_Timer.After(0, function()
    local f = game()
    watchHide(f)
    swapButton(f)
    hookSellSlots(f)
    if ns.Settings:Get("ahMode") == "game" then
      untuck(f)
      if ns.Settings:Get("openWithAH") then
        a:Show()
      end
      T.Dock() -- (an AME window that was open already)
    else
      tuck(f)
      a:Show()
    end
    a:Redraw()
  end)
  return true
end

function T.OnClosed()
  local a = app()
  untuck(game()) -- the game's window as the game left it, for the next visit
  T.Undock()
  if not T.openBefore and a.frame and a.frame:IsShown() then
    a:Hide()
  else
    a:Redraw()
  end
  T.openBefore = nil
  return true
end

-- AME's window closed while it is the auction house (its close button, Escape): the visit ends too, as closing the
-- game's window would end it
function T.WindowHidden()
  if T.swapping or not (ns.AME and ns.AME.ahOpen) then
    return
  end
  local f = game()
  if f and f.ameTucked and C_AuctionHouse and C_AuctionHouse.CloseAuctionHouse then
    C_AuctionHouse.CloseAuctionHouse()
  end
end
