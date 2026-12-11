-- Portfolio (board Portfolio): what you hold, the ledger, who you trade with. Views Positions, Ledger, Customers,
-- Suppliers here; Auctions and (at the auction house) Sell are screens of their own (Auctions.lua, Sell.lua) behind
-- the same segmented control. Scope (all characters on this market / this one), range, Export CSV; five KPI cards
-- and the view's table. The rows come from Core/PortfolioPage.lua.
local _, ns = ...
local L = ns.L

local App, P = ns.App, ns.PortfolioPage

P.CACHE = 2 -- seconds a gather is reused (Build and Status in one draw, a burst of events)

local function clock()
  return GetTime and GetTime() or os.time()
end

-- the facts for a scope and range, gathered at most every P.CACHE seconds
function P.Facts(scope, range, fresh, account)
  local key = tostring(scope) .. "|" .. tostring(range) .. "|" .. tostring(account)
  local c = P.cached
  if not fresh and c and c.key == key and clock() - c.at < P.CACHE then
    return c.facts
  end
  if ns.Trading and ns.Trading.ScanBags then
    pcall(ns.Trading.ScanBags, ns.Trading)
  end
  local f = P.Gather(scope, range, account)
  P.cached = { key = key, at = clock(), facts = f }
  return f
end

-- undercut auctions, as the Auctions screen counts them
function P.Undercut(f)
  local books = ns.AHSearch and ns.AHSearch.results or {}
  local _, sum = P.AuctionRows(f.auctions, books, { me = UnitName and UnitName("player"), scanMin = P.ScanMin() })
  return sum.undercut
end

local function params(p)
  p.view = p.view or "positions"
  p.scope = p.scope or "all"
  p.range = p.range or "7"
  -- the account picked, while there are accounts to pick from (Settings: a guild bank's trades apart)
  local accounts = P.Accounts()
  local known = false
  for _, a in ipairs(accounts or {}) do
    known = known or a[1] == p.account
  end
  p.account = known and p.account or "all"
  return p, accounts
end

-- the views control, shared by Portfolio, Sell and Auctions: the segmented control, or a menu in the narrow window
function P.ViewControl(app, id, selected)
  local views = P.Views(app:AtAH())
  if app.compact then
    local label = selected
    for _, v in ipairs(views) do
      if v[1] == selected then
        label = v[2]
      end
    end
    return {
      id = id,
      type = "menubutton",
      props = { label = label, options = views, selected = selected, action = "view" },
    }
  end
  return { id = id, type = "segmented", props = { options = views, selected = selected, action = "view" } }
end

-- a view picked: Sell and Auctions are their own screens
function P.GoView(app, key)
  if key == "sell" then
    app:Go("sell")
  elseif key == "auctions" then
    app:Go("auctions")
  else
    local id, cur = app:Current()
    if id == "portfolio" then
      app:Go("portfolio", { view = key, scope = cur.scope, range = cur.range, account = cur.account })
    else
      app:Go("portfolio", { view = key })
    end
  end
end

local ASSIGN_NOTE =
  L["Click a row to open the item; right-click it to say how many are a guild's. Where: bags, bank, mail and auctions, across your characters on this market."]

local NOTES = {
  positions = L["Click a row to open the item. Where: bags, bank, mail and auctions, across your characters on this market."],
  ledger = L["Sales and purchases, from auction mail. Click a row to open the item."],
  customers = L["The players who bought from you, from auction mail."],
  suppliers = L["The players you bought from, from auction mail."],
}

local EMPTY = {
  positions = L["Nothing held with a market price yet."],
  ledger = L["No sales or purchases in this range yet."],
  customers = L["No customers named in this range."],
  suppliers = L["No suppliers named in this range."],
}

function P.Rows(view, f)
  if view == "ledger" then
    return P.LedgerRows(f)
  elseif view == "customers" then
    return P.CounterpartyRows(f.customers)
  elseif view == "suppliers" then
    return P.CounterpartyRows(f.suppliers)
  end
  return P.PositionRows(f)
end

-- Right-click a position (Settings: a guild bank's trades apart): mark what you hold of the item as a guild's, all
-- of it or a number you type, or take the guild's back as your own
function P.AssignMenu(app, accounts, itemID)
  local A, W = ns.Accounts, ns.Widgets
  local db = AME_DB or {}
  local held = ns.Holdings.Map(db.holdings, { "bags", "bank", "mail", "auctions" }, ns.Holdings.Keep("market"))[itemID]
  local chars = held and held.chars or {}
  local function done()
    P.cached = nil
    app:Render()
  end
  local entries = { { item = itemID } }
  for k = 3, #accounts do
    local account, name = accounts[k][1], accounts[k][2]
    local free, carried = A.Assignable(account, chars, itemID)
    if free > 0 then
      entries[#entries + 1] = {
        text = L["Assign all %d to %s"]:format(free, name),
        func = function()
          A.Assign(account, chars, itemID, free)
          done()
        end,
      }
    end
    if free > 1 then
      entries[#entries + 1] = {
        text = L["Assign some to %s..."]:format(name),
        func = function()
          W.Prompt("AME_ASSIGN", L["How many are %s's? (1 to %d)"]:format(name, free), function(text)
            if A.Assign(account, chars, itemID, math.min(free, tonumber(text) or 0)) > 0 then
              done()
            end
          end)
        end,
      }
    end
    if carried > 0 then
      entries[#entries + 1] = {
        text = L["Take %d back from %s"]:format(carried, name),
        func = function()
          A.Unassign(account, itemID)
          done()
        end,
      }
    end
  end
  if #entries > 1 then
    W.Menu(app.frame or UIParent, entries, { cursor = true })
  end
end

local function accountLabel(accounts, key)
  for _, a in ipairs(accounts) do
    if a[1] == key then
      return a[2]
    end
  end
  return ""
end

-- a guild's account is picked
local function guildPicked(p)
  return p.account ~= "all" and p.account ~= "me"
end

local function body(app, p)
  local accounts
  p, accounts = params(p)
  local f = P.Facts(p.scope, p.range, nil, p.account)
  local rows = P.Rows(p.view, f)
  app:Source("portfolio.rows", rows)
  -- the Listed card's hover: what it adds up, and each character's auctions
  app:Source("portfolio.listedTip", function(tip)
    ns.Widgets.TipText(
      tip,
      L["Listed on the auction house now"],
      L["Your active auctions on all characters, as of the last time each opened the auction house."]
    )
    local sections = P.ListedSections(f.listed)
    if #sections > 0 and ns.Tooltip and ns.Tooltip.AddRows then
      tip:AddLine(" ")
      ns.Tooltip.AddRows(tip, sections)
    end
  end)
  local kpis = {}
  for i, k in ipairs(P.Kpis(f, P.RangeLabel(p.range), P.Undercut(f))) do
    kpis[i] = { id = "pf.kpi" .. i, type = "kpi", props = k }
  end
  local scope, range, account
  if accounts and app.compact then
    account = {
      id = "pf.account",
      type = "menubutton",
      props = {
        label = accountLabel(accounts, p.account),
        options = accounts,
        selected = p.account,
        action = "account",
      },
    }
  elseif accounts then
    account = {
      id = "pf.account",
      type = "segmented",
      props = { options = accounts, selected = p.account, action = "account" },
    }
  end
  if app.compact then
    scope = {
      id = "pf.scope",
      type = "menubutton",
      props = {
        label = P.SCOPES[p.scope == "char" and 2 or 1][2],
        options = P.SCOPES,
        selected = p.scope,
        action = "scope",
      },
    }
    range = {
      id = "pf.range",
      type = "menubutton",
      props = { label = P.RangeLabel(p.range), options = P.RANGES, selected = p.range, action = "range" },
    }
  else
    scope =
      { id = "pf.scope", type = "segmented", props = { options = P.SCOPES, selected = p.scope, action = "scope" } }
    range =
      { id = "pf.range", type = "segmented", props = { options = P.RANGES, selected = p.range, action = "range" } }
  end
  local bar = {
    P.ViewControl(app, "pf.views", p.view),
    { id = "pf.barGap", type = "spacer", meta = { grow = 1 } },
  }
  if account then
    bar[#bar + 1] = account
  end
  bar[#bar + 1] = scope
  bar[#bar + 1] = { id = "pf.barGap2", type = "spacer", meta = { w = 8 } }
  bar[#bar + 1] = range
  if accounts and guildPicked(p) then -- the guild's figures as text, for the officers
    bar[#bar + 1] =
      { id = "pf.report", type = "button", props = { label = L["Report"], action = "report" }, meta = { w = 60 } }
  end
  bar[#bar + 1] =
    { id = "pf.export", type = "button", props = { label = L["Export CSV"], action = "export" }, meta = { w = 80 } }
  local note = NOTES[p.view]
  if accounts and p.view == "positions" then
    note = ASSIGN_NOTE
  elseif accounts and p.view == "ledger" then
    note =
      L["Sales and purchases, from auction mail; the guild bank's from what you moved. Right-click a sale or purchase to move it to another account."]
  end
  return {
    id = "portfolio",
    type = "column",
    props = { gap = 8 },
    children = {
      { id = "pf.bar", type = "row", props = { gap = 6, align = "center" }, meta = { h = 24 }, children = bar },
      { id = "pf.kpis", type = "grid", props = { cols = 5, gap = 8, rowH = 52 }, meta = { h = 52 }, children = kpis },
      {
        id = "pf.table",
        type = "table",
        props = {
          source = "portfolio.rows",
          columns = P.Columns(p.view, accounts ~= nil),
          sort = P.SORT[p.view],
          action = "openRow",
          note = note,
          empty = EMPTY[p.view],
          flex = (p.view == "customers" or p.view == "suppliers") and "player" or nil,
        },
        meta = { grow = 1 },
      },
    },
  }
end

local VIEW_TITLE =
  { positions = L["Positions"], ledger = L["Ledger"], customers = L["Customers"], suppliers = L["Suppliers"] }

App.Screen("portfolio", {
  tab = "portfolio",
  Build = body,
  Title = function(_, p)
    return VIEW_TITLE[p.view or "positions"] or L["Portfolio"]
  end,
  Status = function(_app, p)
    p = params(p)
    local f = P.Facts(p.scope, p.range, nil, p.account)
    return P.Status(p.view, f, P.Rows(p.view, f))
  end,
  actions = {
    view = function(app, pl)
      P.GoView(app, pl.key)
    end,
    scope = function(app, pl)
      app:Set({ scope = pl.key })
    end,
    range = function(app, pl)
      app:Set({ range = pl.key })
    end,
    account = function(app, pl)
      app:Set({ account = pl.key })
    end,
    -- the guild's figures over the range, as text to copy
    report = function(app)
      local _, p = app:Current()
      local accounts
      p, accounts = params(p)
      if not (accounts and guildPicked(p)) then
        return
      end
      local A, W = ns.Accounts, ns.Widgets
      local totals = A.Totals(p.account, P.Since(p.range, GetServerTime()), ns.AME.ledger)
      local text = A.Report(p.account, P.RangeLabel(p.range), totals, function(copper)
        return W.Plain(W.Money(copper))
      end)
      W.ExportBox(L["Report: %s"]:format(A.Name(p.account)), text)
    end,
    openRow = function(app, pl)
      -- right-click a sale or purchase: move it to another account
      if pl.button == "RightButton" then
        local _, p = app:Current()
        local accounts
        p, accounts = params(p)
        if p.view == "positions" and accounts and pl.item then
          P.AssignMenu(app, accounts, pl.item)
          return
        end
        local i = p.view == "ledger" and accounts and tonumber(tostring(pl.key):match("^l(%d+)$"))
        local e = i and P.Facts(p.scope, p.range, nil, p.account).ledger[i]
        if e and e.kind ~= "pending" then
          local entries = {}
          for k = 2, #accounts do
            local key = accounts[k][1]
            if (e.account or "me") ~= key then
              entries[#entries + 1] = {
                text = L["Move to %s"]:format(accounts[k][2]),
                func = function()
                  ns.Accounts.Move(e, key)
                  P.cached = nil
                  app:Render()
                end,
              }
            end
          end
          ns.Widgets.Menu(app.frame or UIParent, entries, { cursor = true })
        end
        return
      end
      if pl.item then
        app:Go("item", { item = pl.item })
      end
    end,
    export = function(app)
      local _, p = app:Current()
      local fr = app.renderer and app.renderer:Frame("pf.table")
      local dt = fr and fr.dt
      if dt and ns.Widgets and ns.Widgets.ExportBox then
        ns.Widgets.ExportBox(L["Export: %s"]:format(VIEW_TITLE[p.view or "positions"] or ""), function(format)
          return dt:ExportText(format or "csv")
        end)
      end
    end,
  },
})
