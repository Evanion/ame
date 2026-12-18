-- Watchlists and the item menu: the star and Watch menus, the right-click menu of an item row, the new list popup,
-- hiding an item from the lists.
local _, ns = ...
local L = ns.L

local W = ns.Widgets
local UI = ns.UI

---------------------------------------------------------------------------------------------------------------------
-- Watchlists

-- menu of lists with checkmarks for an item, plus "New list..."
function UI:WatchMenu(anchor, itemID)
  if not itemID then
    return
  end
  local watch = ns.AME.watch
  local entries = {}
  for i, l in ipairs(watch:Lists()) do
    entries[#entries + 1] = {
      text = l.name,
      checked = watch:Has(i, itemID),
      func = function()
        watch:Toggle(i, itemID)
        UI:WatchChanged()
      end,
    }
  end
  entries[#entries + 1] = {
    text = W.Dim(L["New list..."]),
    func = function()
      UI:PromptNewList(itemID)
    end,
  }
  W.Menu(anchor, entries)
end

-- star click: with one list toggle directly, otherwise choose from the menu
function UI:StarClicked(anchor, itemID)
  local watch = ns.AME.watch
  if #watch:Lists() == 1 then
    watch:Toggle(1, itemID)
    self:WatchChanged()
  else
    self:WatchMenu(anchor, itemID)
  end
end

---------------------------------------------------------------------------------------------------------------------
-- the item menu: right-click an item row in any table. opts.hide: offer Hide / Unhide. opts.extra(key): more
-- entries, before Hide

function UI:ItemMenu(anchor, key, opts)
  opts = opts or {}
  local watch = ns.AME.watch
  -- grouped as the design has them: the item (a link), looking at it, keeping track of it, sharing or hiding it
  local entries = {
    { item = key },
    {
      text = L["Open chart"],
      func = function()
        ns.App:Go("item", { item = key })
      end,
    },
  }
  if ns.AME.ahOpen then
    entries[#entries + 1] = {
      text = L["Search the AH"],
      func = function()
        ns.AME:SearchAuctionHouse(key)
      end,
    }
  end
  entries[#entries + 1] = { separator = true }
  if #watch:Lists() == 1 then
    local on = watch:Has(1, key)
    entries[#entries + 1] = {
      text = on and L["Remove from watchlist"] or L["Add to watchlist"],
      func = function()
        watch:Toggle(1, key)
        UI:WatchChanged()
      end,
    }
  else
    entries[#entries + 1] = {
      text = L["Watchlists..."],
      submenu = true,
      func = function()
        UI:WatchMenu(anchor, key)
      end,
    }
  end
  entries[#entries + 1] = {
    text = L["Add to shopping list..."],
    submenu = true,
    func = function()
      UI:ShoppingAddMenu(anchor, key)
    end,
  }
  entries[#entries + 1] = {
    text = L["Who can make it"],
    func = function()
      -- Guild, Crafters, searched for the item
      ns.App:Go(ns.App:TabScreen("guild"), { search = ns.ItemCache.Name(key) or "" })
    end,
  }
  entries[#entries + 1] = {
    text = L["Set an alert..."],
    func = function()
      ns.App:Go("item", { item = key }) -- the item's page, where Set an alert is
    end,
  }
  entries[#entries + 1] = { separator = true }
  entries[#entries + 1] = {
    text = L["Link in chat"],
    func = function()
      local link = ns.ItemCache.Link(key)
      if not link then
        return
      end
      if not (ChatEdit_InsertLink and ChatEdit_InsertLink(link)) and ChatFrame_OpenChat then
        ChatFrame_OpenChat(link)
      end
    end,
  }
  for _, e in ipairs(opts.extra and opts.extra(key) or {}) do
    entries[#entries + 1] = e
  end
  if opts.hide then
    local hidden = watch:IsHidden(key)
    entries[#entries + 1] = {
      text = hidden and L["Unhide"] or L["Hide from lists"],
      func = function()
        UI:SetHidden(key, not hidden)
      end,
    }
  end
  W.Menu(anchor, entries, { cursor = true })
end

-- hide or unhide an item: out of the Market and Portfolio lists and their counts (it's still recorded). After
-- watch:UnhideAll(), key nil redraws for all of them.
function UI:SetHidden(key, on)
  local watch = ns.AME.watch
  watch:SetHidden(key, on)
  self:WatchChanged()
  if ns.AHSelling and ns.AHSelling.HiddenChanged then
    ns.AHSelling:HiddenChanged() -- the auction house's Selling tab lists your bags without hidden items
  end
end

function UI:PromptNewList(itemID)
  W.Prompt("AME_NEW_LIST", L["Name for the new watchlist:"], function(name, data)
    local i = ns.AME.watch:AddList(name)
    if i and data then
      ns.AME.watch:Toggle(i, data)
    end
    UI:WatchChanged()
  end, itemID)
end

-- after any watchlist change: shared lists go out again, and AME's window is drawn again
function UI:WatchChanged()
  if #ns.AME.watch:SharedLists() > 0 and ns.SyncService.QueueShare then
    ns.SyncService:QueueShare()
  end
  -- the screener's rows (a shown watchlist's items) worked out again, the stars drawn again
  if ns.MarketScreen then
    ns.MarketScreen.cache = {}
  end
  if ns.App and ns.App.Redraw then
    ns.App:Redraw()
  end
end
