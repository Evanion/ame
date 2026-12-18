-- The loot windows (boards "Want", "Council", "Prices", "Log"): the raiders' Want or Pass, and the officers' council
-- with its prices and log. The states are built here from Game/Loot.lua; the trees come from Core/UI/LootUI.lua.
local _, ns = ...

local Kit, Layout, LootUI, Loot = ns.Kit, ns.Layout, ns.LootUI, ns.Loot

local LootWindow = { tab = "council", logOffset = 0, standOffset = 0, reports = {} }
ns.LootWindow = LootWindow

local MAX_LOG, MAX_STAND = 12, 12

local function now()
  return GetServerTime and GetServerTime() or time()
end

local function classColor(class)
  local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
  return c and { c.r, c.g, c.b, 1 } or "text"
end

local function slotName(id)
  local equipLoc = C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(id))
  local name = equipLoc and _G[equipLoc]
  return type(name) == "string" and name ~= "" and name or "Item"
end

local function itemText(id)
  return ns.ItemInfo.Text(id)
end

-- ------------------------------------------------------------------------------------------------------ frames

local function makeFrame(name, w, h, handlers)
  local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  Kit.Box(f, "bg", "frame")
  f:SetSize(w, h)
  f:SetPoint("CENTER")
  f:SetFrameStrata("HIGH")
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:Hide()
  if UISpecialFrames then
    table.insert(UISpecialFrames, name)
  end
  local root = CreateFrame("Frame", nil, f)
  root:SetPoint("TOPLEFT", 1, -1)
  root:SetPoint("BOTTOMRIGHT", -1, 1)
  local ctx = Layout.Context(handlers, { window = f })
  return f, Layout.Renderer(root, ctx)
end

-- ------------------------------------------------------------------------------------------------------ Want

local want = {}
LootWindow.wantHandlers = want

local function clock(seconds)
  seconds = math.max(0, math.floor(seconds))
  return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- WantState(s) -> the Want window's state for a session, or nil when it has nothing the player can use
function LootWindow.WantState(s)
  local rows, open = {}, 0
  for n, it in ipairs(s.items) do
    if Loot.Usable(it.id) then
      local ans = it.answers[Loot.Me()]
      local cache = LootWindow.reports
      if cache[it.id] == nil then
        cache[it.id] = Loot.Report(it.id) or false
      end
      local report = cache[it.id] or nil
      local sub = { it.boss or "?", slotName(it.id) }
      sub[#sub + 1] = "replaces " .. (report and report.r and itemText(report.r) or "nothing")
      rows[#rows + 1] = {
        n = n,
        id = it.id,
        gp = it.gp,
        up = report and report.d,
        sub = table.concat(sub, " \194\183 "),
        answer = it.award and (it.award.p == Loot.Me() and "want" or "pass") or (ans and ans.a),
      }
      if not ans and not it.award then
        open = open + 1
      end
    end
  end
  if #rows == 0 then
    return nil
  end
  local zone = GetRealZoneText and GetRealZoneText() or ""
  local st = ns.Ledger.Of(Loot.Standings(), Loot.Me(), Loot.DB().prices.base)
  local left = s.closes - now()
  return {
    header = ("End of raid \194\183 %s \194\183 %d items, %d for you to answer"):format(zone, #rows, open),
    closes = left > 0 and clock(left) or nil,
    rows = rows,
    foot = ("Your priority %s (%d EP / %d GP). You pay an item's GP only if an officer gives it to you."):format(
      Kit.Color("text", ("%.2f"):format(st.pr)),
      st.ep,
      st.gp
    ),
  }
end

function LootWindow.RenderWant()
  local f = LootWindow.wantFrame
  local s = LootWindow.wantSession and Loot.Session(LootWindow.wantSession)
  if not (f and f:IsShown() and s) then
    return
  end
  local state = LootWindow.WantState(s)
  if not state then
    f:Hide()
    return
  end
  f:SetHeight(LootUI.WantHeight(#state.rows))
  LootWindow.wantRenderer:Render(LootUI.Want(state))
end

-- Offered(s): a new offer: the Want window opens when it lists something the player can use
function LootWindow.Offered(s)
  if not LootWindow.wantFrame then
    LootWindow.wantFrame, LootWindow.wantRenderer = makeFrame("KittedLootWant", LootUI.WANT_W, 300, want)
    LootWindow.wantFrame:SetPoint("CENTER", 0, 120)
    LootWindow.wantFrame:SetScript("OnUpdate", function(self, elapsed)
      self.tick = (self.tick or 0) + elapsed
      if self.tick > 1 then
        self.tick = 0
        LootWindow.RenderWant() -- the clock
      end
    end)
  end
  LootWindow.wantSession, LootWindow.reports = s.id, {}
  if LootWindow.WantState(s) then
    LootWindow.wantFrame:Show()
    LootWindow.RenderWant()
  else
    print(("|cff4fb477Kitted|r %s offers %d items; none of them is one you can use."):format(s.owner, #s.items))
  end
end

function want.close()
  LootWindow.wantFrame:Hide()
end

function want.moved() end

function want.want(n)
  Loot.Answer(LootWindow.wantSession, n, "want")
end

function want.pass(n)
  Loot.Answer(LootWindow.wantSession, n, "pass")
end

function want.wantChange(n)
  local s = Loot.Session(LootWindow.wantSession)
  if s and s.items[n] and not s.items[n].award then
    s.items[n].answers[Loot.Me()] = nil
    LootWindow.RenderWant()
  end
end

-- ------------------------------------------------------------------------------------------------------ Council

local council = {}
LootWindow.councilHandlers = council

local function pickedItem()
  local key = LootWindow.picked
  if not key then
    return nil
  end
  local sid, n = key:match("^(.+)#(%d+)$")
  local s = sid and Loot.Session(sid)
  return s, s and s.items[tonumber(n)], tonumber(n)
end

local function wantersRows(it)
  local db = Loot.DB()
  local standings = Loot.Standings()
  local picks = ns.Ledger.SpecPicks(db.log.entries)
  local rows = {}
  for i, w in ipairs(ns.Session.Wanters(it, standings, db.prices.base)) do
    local class = Loot.ClassOf(w.player)
    local r = w.report
    local spec = "\226\128\148"
    if picks[w.player] and picks[w.player].tree then
      spec = ns.Specs.TreeName(class, picks[w.player].tree) .. Kit.Color("dim", " \194\183 officers")
    elseif r and r.tr then
      spec = ns.Specs.TreeName(class, r.tr)
        .. (r.k and Kit.Color("dim", (" %d of %d"):format(r.k, r.of or r.k)) or Kit.Color("dim", " talents now"))
    end
    rows[i] = {
      player = w.player,
      color = classColor(class),
      spec = spec,
      priority = Kit.Color("text", ("%.2f"):format(w.pr)) .. ("  %d / %d"):format(w.ep, w.gp),
      upgrade = r and (r.d > 0 and ("+" .. r.d) or tostring(r.d)) or "\226\128\148",
      upgradeColor = r and r.d > 0 and "up" or "dim",
      replaces = r and r.r,
      report = r,
      -- typed in chat: Kitted knows nothing of their gear; their Kitted without a report: it cannot score the item
      -- kill gear: measured against what they wore at a boss kill this week, better than what they wear now
      checked = r and (r.kg and "kill gear" or "their Kitted") or (w.via == "chat" and "typed in chat" or "not scored"),
      checkedColor = r and r.kg and "text" or ((r or w.via ~= "chat") and "dim" or "down"),
      votes = w.votes,
      voters = w.voters,
      mine = it.votes[Loot.Me()] == w.player,
      picked = LootWindow.pickedPlayer == w.player,
    }
  end
  return rows
end

local function councilState()
  local db = Loot.DB()
  local me = Loot.Me()
  local officer = Loot.IsCouncil()
  local s = Loot.Latest()
  local c = { tab = LootWindow.tab, officer = officer, add = LootWindow.addText or "" }
  -- the left column: the latest session's items by boss, then what the player holds and has not offered
  local groups, byBoss = {}, {}
  local function group(boss)
    if not byBoss[boss] then
      byBoss[boss] = { boss = boss, items = {} }
      groups[#groups + 1] = byBoss[boss]
    end
    return byBoss[boss]
  end
  local count = 0
  if s then
    for n, it in ipairs(s.items) do
      local key = s.id .. "#" .. n
      local sub
      if it.award then
        sub = ("%d GP \194\183 %s"):format(
          it.gp,
          Kit.Color("text", it.award.p .. (it.award.traded and " \194\183 traded" or ""))
        )
        if not it.award.traded and s.owner == me then
          local left = Loot.TradeLeft(it.id)
          sub = sub .. (left and (" \194\183 trade " .. left .. " left") or "")
        end
      else
        local wanted = ns.Session.Counts(it, {})
        sub = ("%d GP \194\183 %d want it"):format(it.gp, wanted)
      end
      table.insert(group(it.boss or "?").items, { key = key, id = it.id, sub = sub, picked = LootWindow.picked == key })
      count = count + 1
    end
  end
  local held = Loot.Held()
  for i, h in ipairs(held) do
    local key = "held#" .. i
    table.insert(group("Not offered yet").items, {
      key = key,
      id = h.id,
      sub = (h.boss or "?"),
      picked = LootWindow.picked == key,
    })
    count = count + 1
  end
  -- at most eight items fit: the rest are counted
  local shown, kept = 0, {}
  for _, g in ipairs(groups) do
    local items = {}
    for _, it in ipairs(g.items) do
      if shown < 8 then
        items[#items + 1] = it
        shown = shown + 1
      end
    end
    if #items > 0 then
      kept[#kept + 1] = { boss = g.boss, items = items }
    end
  end
  c.left = {
    title = s and s.owner ~= me and ("Offered by %s \194\183 %d items"):format(s.owner, count)
      or ("In your bags \194\183 %d items"):format(count),
    groups = kept,
    more = count > shown and ("%d more"):format(count - shown) or nil,
  }
  c.canOffer = officer
  c.offerOff = #held == 0
  c.offerTip = #held == 0 and "Nothing to offer: Kitted lists the epics you loot from bosses in a raid." or nil
  c.againOff = not (s and s.owner == me)
  if s and s.owner == me and s.closes > now() then
    c.closes = Kit.Color("text", clock(s.closes - now()))
  end
  local _, it = pickedItem()
  if it then
    local wants, pass, waiting = ns.Session.Counts(it, (Loot.Raid(true)))
    local voted = 0
    for _ in pairs(it.votes) do
      voted = voted + 1
    end
    c.sel = {
      id = it.id,
      info = ("%s \194\183 %d GP \194\183 %d want it, %d passed, %d have not answered \194\183 %d voted"):format(
        slotName(it.id),
        it.gp,
        wants,
        pass,
        waiting,
        voted
      ),
    }
    c.rows = wantersRows(it)
    if it.award then
      c.sel.info = ("%s \194\183 given to %s for %d GP"):format(slotName(it.id), it.award.p, it.award.gp)
    elseif officer and LootWindow.pickedPlayer then
      for _, r in ipairs(c.rows) do
        if r.player == LootWindow.pickedPlayer then
          local st = ns.Ledger.Of(Loot.Standings(), r.player, db.prices.base)
          local after = st.ep / (st.gp + it.gp)
          local list = {}
          for _, v in ipairs(r.voters) do
            list[#list + 1] = v == me and "you" or v
          end
          local voters = #list > 0 and (" \194\183 Votes: " .. table.concat(list, ", ")) or ""
          c.confirm = {
            id = it.id,
            text = (" to %s for %s? %s"):format(
              Kit.Color(r.color, r.player),
              Kit.Color("heading", it.gp .. " GP"),
              Kit.Color("dim", ("Priority %.2f \226\134\146 %.2f%s"):format(st.pr, after, voters))
            ),
          }
        end
      end
    end
  elseif LootWindow.picked and LootWindow.picked:match("^held#") then
    c.empty = "Not offered yet. Offer all to the raid sends every item you hold for Want or Pass, and lists "
      .. "them in raid chat for players without Kitted."
  else
    c.empty = s and "Pick an item on the left."
      or "No loot yet. In a raid, Kitted lists the epics you loot from "
        .. "bosses here; at the end, offer them to the raid."
  end
  local n2 = #db.log.entries
  c.statusLeft = "Upgrade in loot points (Raid BiS from Pre-raid BiS = 1000) \194\183 loot scales v"
    .. ns.LootScales.VERSION
  c.statusRight = ("EP/GP log: %d entries"):format(n2)
  if not officer then
    local rank = Loot.RankOf()
    c.statusRight = rank
        and ("Not on the loot council: your rank is %d, the council ranks 0 to %d"):format(
          rank,
          db.prices.council or ns.Prices.COUNCIL_RANK
        )
      or "Not on the loot council: not in a guild"
  end
  if c.tab == "prices" then
    c.prices = LootWindow.PricesState()
    c.statusLeft = db.prices.v > 0 and ("Prices saved by %s, %s"):format(db.prices.by, date("%Y-%m-%d", db.prices.v))
      or "Prices: Kitted's defaults"
  elseif c.tab == "log" then
    c.log = LootWindow.LogState()
    c.statusLeft = ("%d entries"):format(n2)
    c.statusRight = "Base GP " .. (db.prices.base or ns.Ledger.BASE_GP)
  end
  return c
end

-- ---------------------------------------------------------------------------------------------- Prices state

local function draft()
  if not LootWindow.draft then
    local p = Loot.DB().prices
    local d = {
      types = {},
      items = {},
      council = p.council,
      base = p.base,
      answer = p.answer,
      countdown = p.countdown,
    }
    for k, v in pairs(p.types) do
      d.types[k] = v
    end
    for k, v in pairs(p.items) do
      d.items[k] = v
    end
    LootWindow.draft = d
  end
  return LootWindow.draft
end

function LootWindow.PricesState()
  local d = draft()
  local officer = Loot.IsCouncil()
  local types = {}
  for i, t in ipairs(ns.Prices.TYPES) do
    types[i] = { key = t.key, label = t.label, value = tostring(d.types[t.key] or t.gp) }
  end
  local items = {}
  for id, gp in pairs(d.items) do
    local equipLoc = C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(id))
    local key = ns.Prices.TypeOf(equipLoc)
    items[#items + 1] = { id = id, value = tostring(gp), type = ("type %d GP"):format(d.types[key] or 0) }
  end
  table.sort(items, function(a, b)
    return a.id < b.id
  end)
  local ranks, options, label = Loot.GuildRanks(), {}, "Rank " .. (d.council or 1)
  for _, r in ipairs(ranks) do
    options[#options + 1] = { key = tostring(r.index), label = r.name .. (r.index == 0 and "" or " and above") }
    if r.index == (d.council or ns.Prices.COUNCIL_RANK) then
      label = options[#options].label
    end
  end
  return {
    types = types,
    items = items,
    add = LootWindow.priceAdd or "",
    council = { label = label, options = options },
    base = tostring(d.base or ns.Ledger.BASE_GP),
    answer = tostring(d.answer or ns.Prices.ANSWER),
    countdown = tostring(d.countdown or ns.Prices.COUNTDOWN),
    note = officer
        and "Only officers can change prices. Saving sends them to the officers online; the loot master " .. "sends them with each offer."
      or "Only officers can change prices.",
    canSave = officer and LootWindow.dirty or false,
  }
end

-- ------------------------------------------------------------------------------------------------- Log state

local function describe(e, ids)
  if e.k == "gp" then
    return ("%s, %d GP"):format(e.p, e.v), e.item
  elseif e.k == "ep" then
    return ("%d EP to %d%s"):format(e.v, #e.p, e.note and (": " .. e.note) or "")
  elseif e.k == "decay" then
    return ("Decay %d%%"):format(e.v)
  elseif e.k == "spec" then
    local class = Loot.ClassOf(e.p)
    return e.tree and ("%s's raid spec: %s"):format(e.p, ns.Specs.TreeName(class, e.tree))
      or ("%s's raid spec: from kills"):format(e.p)
  elseif e.k == "undo" then
    local ref = ids[e.ref]
    return "Undo: " .. (ref and (ref.k == "gp" and (ref.p .. "'s award") or ref.k) or "an entry")
  end
  return e.k
end

function LootWindow.LogState()
  local db = Loot.DB()
  local officer = Loot.IsCouncil()
  local standings = Loot.Standings()
  local picks = ns.Ledger.SpecPicks(db.log.entries)
  local names = {}
  for p in pairs(standings) do
    names[#names + 1] = p
  end
  table.sort(names, function(a, b)
    return standings[a].pr > standings[b].pr
  end)
  local stand = {}
  for i = LootWindow.standOffset + 1, math.min(#names, LootWindow.standOffset + MAX_STAND) do
    local p = names[i]
    local st = standings[p]
    local class = Loot.ClassOf(p)
    local options = { { key = p .. "#0", label = "From kills" } }
    for tree, name in ipairs(ns.Specs.TREE_NAMES[class or ""] or {}) do
      options[#options + 1] = { key = p .. "#" .. tree, label = name }
    end
    local pick = picks[p]
    stand[#stand + 1] = {
      player = p,
      color = classColor(class),
      ep = tostring(math.floor(st.ep + 0.5)),
      gp = tostring(math.floor(st.gp + 0.5)),
      pr = ("%.2f"):format(st.pr),
      spec = {
        label = pick and pick.tree and (ns.Specs.TreeName(class, pick.tree) .. " \194\183 officers") or "From kills",
        options = officer and options or {},
      },
    }
  end
  local undone = ns.Ledger.Undone(db.log.entries)
  local sorted = {}
  for i, e in ipairs(db.log.entries) do
    sorted[i] = e
  end
  table.sort(sorted, function(a, b)
    if a.t ~= b.t then
      return a.t > b.t
    end
    return a.id > b.id
  end)
  local entries = {}
  for i = LootWindow.logOffset + 1, math.min(#sorted, LootWindow.logOffset + MAX_LOG) do
    local e = sorted[i]
    local what, itemId = describe(e, db.log.ids)
    entries[#entries + 1] = {
      id = e.id,
      when = date("%a %H:%M", e.t),
      by = e.by,
      what = what,
      itemId = itemId,
      undone = undone[e.id] or false,
      canUndo = officer and not undone[e.id] and e.k ~= "undo",
    }
  end
  local export
  if LootWindow.export then
    local lines = { "Player,EP,GP,Priority" }
    for _, p in ipairs(names) do
      local st = standings[p]
      lines[#lines + 1] = ("%s,%d,%d,%.2f"):format(p, st.ep + 0.5, st.gp + 0.5, st.pr)
    end
    export = table.concat(lines, "\n")
  end
  return {
    ep = LootWindow.epAmount or "10",
    note = LootWindow.epNote or "",
    decay = LootWindow.decayAmount or "10",
    giveOff = not officer or not IsInGroup(),
    giveTip = not officer and "Only officers give EP."
      or (not IsInGroup() and "EP goes to the players in your raid.")
      or nil,
    standings = stand,
    entries = entries,
    export = export,
  }
end

-- ------------------------------------------------------------------------------------------------- council

function LootWindow.Refresh()
  LootWindow.RenderWant()
  local f = LootWindow.councilFrame
  if f and f:IsShown() then
    LootWindow.councilRenderer:Render(LootUI.Council(councilState()))
  end
end

function LootWindow.Toggle()
  if not LootWindow.councilFrame then
    LootWindow.councilFrame, LootWindow.councilRenderer =
      makeFrame("KittedLootCouncil", LootUI.COUNCIL_W, LootUI.COUNCIL_H, council)
  end
  local f = LootWindow.councilFrame
  if f:IsShown() then
    f:Hide()
  else
    LootWindow.HookLinks()
    f:SetScript("OnUpdate", function(self, elapsed)
      self.tick = (self.tick or 0) + elapsed
      if self.tick > 1 then -- the time left on the loot master's offer
        self.tick = 0
        local s = Loot.Latest()
        if s and s.owner == Loot.Me() and s.closes + 1 >= now() then
          LootWindow.Refresh()
        end
      end
    end)
    f:Show()
    LootWindow.Refresh()
  end
end

-- ShowCouncil(): the council window open (an officer when the loot master offers items)
function LootWindow.ShowCouncil()
  if not (LootWindow.councilFrame and LootWindow.councilFrame:IsShown()) then
    LootWindow.Toggle()
  end
end

-- ------------------------------------------------------------------------------------------------------ Trade

local trade = {}

function trade.tradePut()
  Loot.TradePut()
end

-- RefreshTrade(): the strip under the game's trade window, while awarded items are left for the trade partner
function LootWindow.RefreshTrade()
  local nextIt = Loot.TradePartner() and Loot.TradeNext()
  local tf = _G.TradeFrame
  if not nextIt or not tf or not tf:IsShown() then
    if LootWindow.tradeFrame then
      LootWindow.tradeFrame:Hide()
    end
    return
  end
  if not LootWindow.tradeFrame then
    local f = CreateFrame("Frame", "KittedLootTrade", tf)
    f:SetHeight(LootUI.TRADE_H)
    f:SetPoint("TOPLEFT", tf, "BOTTOMLEFT", 0, -4)
    f:SetPoint("TOPRIGHT", tf, "BOTTOMRIGHT", 0, -4)
    LootWindow.tradeFrame, LootWindow.tradeRenderer = f, Layout.Renderer(f, Layout.Context(trade, { window = f }))
  end
  LootWindow.tradeFrame:Show()
  LootWindow.tradeRenderer:Render(LootUI.TradeStrip({ id = nextIt.id }))
end

function council.closeNow()
  Loot.CloseNow()
end

function council.close()
  LootWindow.councilFrame:Hide()
end

function council.moved() end

function council.tab(id)
  LootWindow.tab = id
  LootWindow.Refresh()
end

function council.pickItem(key)
  LootWindow.picked, LootWindow.pickedPlayer = key, nil
  LootWindow.Refresh()
end

function council.pickPlayer(player)
  LootWindow.pickedPlayer = LootWindow.pickedPlayer ~= player and player or nil
  LootWindow.Refresh()
end

function council.cancelPick()
  LootWindow.pickedPlayer = nil
  LootWindow.Refresh()
end

function council.vote(player)
  local s, _, n = pickedItem()
  if s then
    Loot.Vote(s.id, n, player)
  end
end

function council.award()
  local s, it, n = pickedItem()
  if s and it and LootWindow.pickedPlayer then
    Loot.Award(s.id, n, LootWindow.pickedPlayer)
    LootWindow.pickedPlayer = nil
  end
end

function council.offer()
  local s = Loot.Offer()
  if s then
    LootWindow.picked = s.id .. "#1"
    LootWindow.Refresh()
  end
end

function council.offerAgain()
  Loot.OfferAgain()
end

function council.addHeldText(p)
  LootWindow.addText = p.text
end

function council.addHeld(p)
  if Loot.AddHeld(p.text) then
    LootWindow.addText = ""
  end
  LootWindow.Refresh()
end

-- prices
local function number(text)
  local n = tonumber(text)
  return n and n >= 0 and math.floor(n) or nil
end

-- a changed number marks the prices changed; the first change draws the window again, so Save lights up
local function edited()
  if not LootWindow.dirty then
    LootWindow.dirty = true
    LootWindow.Refresh()
  end
end

function council.priceType(p)
  local n = number(p.text)
  if n and n ~= draft().types[p.payload] then
    draft().types[p.payload] = n
    edited()
  end
end

function council.priceItem(p)
  local n = number(p.text)
  if n and n ~= draft().items[p.payload] then
    draft().items[p.payload] = n
    edited()
  end
end

function council.priceRemove(id)
  draft().items[id] = nil
  LootWindow.dirty = true
  LootWindow.Refresh()
end

function council.priceAddText(p)
  LootWindow.priceAdd = p.text
end

function council.priceAdd()
  local id = tonumber((LootWindow.priceAdd or ""):match("item:(%d+)") or LootWindow.priceAdd)
  if id then
    local d = draft()
    local equipLoc = C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(id))
    d.items[id] = d.items[id] or d.types[ns.Prices.TypeOf(equipLoc)] or 50
    LootWindow.priceAdd, LootWindow.dirty = "", true
  end
  LootWindow.Refresh()
end

function council.councilRank(p)
  draft().council = tonumber(p.key)
  LootWindow.dirty = true
  LootWindow.Refresh()
end

function council.baseGP(p)
  local n = number(p.text)
  if n and n > 0 and n ~= draft().base then
    draft().base = n
    edited()
  end
end

-- the time raiders have to answer, 15 s at the least; the countdown at its end, 0 for none
function council.answerTime(p)
  local n = number(p.text)
  if n and n >= 15 and n ~= draft().answer then
    draft().answer = n
    edited()
  end
end

function council.countdownTime(p)
  local n = number(p.text)
  if n and n >= 0 and n ~= draft().countdown then
    draft().countdown = n
    edited()
  end
end

function council.priceSave()
  local d = draft()
  Loot.SavePrices({
    types = d.types,
    items = d.items,
    council = d.council,
    base = d.base,
    answer = d.answer,
    countdown = d.countdown,
  })
  LootWindow.draft, LootWindow.dirty = nil, false
  LootWindow.Refresh()
end

-- log
function council.epAmount(p)
  LootWindow.epAmount = p.text
end

function council.epNote(p)
  LootWindow.epNote = p.text
end

function council.decayAmount(p)
  LootWindow.decayAmount = p.text
end

function council.giveEP()
  Loot.GiveEP(tonumber(LootWindow.epAmount or "10"), LootWindow.epNote or "")
  LootWindow.epNote = ""
  LootWindow.Refresh()
end

function council.decay()
  Loot.Decay(tonumber(LootWindow.decayAmount or "10"))
end

function council.undo(id)
  Loot.Undo(id)
end

function council.specPick(p)
  local player, tree = tostring(p.key):match("^(.+)#(%d+)$")
  if player then
    tree = tonumber(tree)
    Loot.SetSpec(player, tree ~= 0 and tree or nil)
  end
end

function council.export()
  LootWindow.export = not LootWindow.export
  LootWindow.Refresh()
end

local function scroll(field, max, delta, total)
  LootWindow[field] = math.max(0, math.min(math.max(0, total - max), LootWindow[field] - delta * 3))
  LootWindow.Refresh()
end

function council.logScroll(p)
  scroll("logOffset", MAX_LOG, p.delta, #Loot.DB().log.entries)
end

function council.standScroll(p)
  local n = 0
  for _ in pairs(Loot.Standings()) do
    n = n + 1
  end
  scroll("standOffset", MAX_STAND, p.delta, n)
end

-- Shift-click on an item while a field of the council window has the keyboard: the link goes into the field
-- (Prices: an item with its own price; Council: an item to add). Forever's chat code names the insert function
-- differently from one version to the next, and loads after Kitted: every name is hooked, when the window first
-- opens, and a link that comes through two of them goes in once.
local lastLink, lastAt
local function insert(link)
  local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
  local window = LootWindow.councilFrame
  if not (focus and window and focus.Insert and type(link) == "string" and link:find("item:", 1, true)) then
    return
  end
  local f = focus
  while f and f ~= window do
    f = f:GetParent()
  end
  if f ~= window or (lastLink == link and GetTime() - (lastAt or 0) < 0.2) then
    return
  end
  lastLink, lastAt = link, GetTime()
  focus:Insert(link)
end

local hooked = {}
function LootWindow.HookLinks()
  local function hook(owner, name)
    local key = tostring(owner) .. name
    if not hooked[key] and owner and type(owner[name]) == "function" then
      hooked[key] = true
      hooksecurefunc(owner, name, function(...)
        local a, b = ...
        insert(type(a) == "string" and a or b) -- (link) or (self, link)
      end)
    end
  end
  hook(_G, "ChatEdit_InsertLink")
  hook(_G, "HandleModifiedItemClick")
  if _G.ChatFrameUtil then
    hook(_G.ChatFrameUtil, "InsertLink")
  end
end
