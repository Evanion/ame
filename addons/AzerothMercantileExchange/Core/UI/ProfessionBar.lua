-- The profession window (the game's Professions frame on WoW Forever and retail): AME adds
--   - a profit figure on each recipe in the list (what it sells for after the AH cut, minus reagents at market), "no
--     price" where the product or a reagent has none, the breakdown on hover, and a footnote under the list
-- and works out what the frame beside the window (Core/UI/Screens/CraftingSidecar.lua) and the Crafting tab show:
--   - the selected recipe's numbers (PB.Summary): cost to craft, what it sells for, profit, Sells/day, its signal,
--     and what a batch still has to buy
--   - the craft queue's plan (PB.Plan), its next step (PB:NextStep) and Craft next (PB:CraftNext), the Craft queue
--     shopping list, and the words for a to-do line and a material's sources
-- It draws nothing of its own besides the row figures. Someone else's recipes in the game's window (a profession
-- link, a guildmate's, a crafting NPC's) get the row figures and nothing else: the frame beside it stays away.
-- Recipes come from the open window (C_TradeSkillUI), and from what your characters' windows recorded
-- (Professions: the catalog, and who knows what) for parts and for queued crafts of another profession.
local _, ns = ...
local L = ns.L
local W = ns.Widgets

local PB = {}
ns.ProfessionBar = PB

PB.ROW_PROFIT = true -- the profit figure on recipe rows
PB.QUEUE_W = 420

---------------------------------------------------------------------------------------------------------------------
-- data

-- recipes by ID and what makes an item: Core/Recipes.lua; prices as every view crafts with: CraftModel.Craft
local function recipeOf(id)
  return ns.Recipes.Get(id)
end

-- one recipe's numbers for count crafts: { cost (each craft, reagents at market), sells (what a craft's items sell
-- for after the cut), profit (each craft), made (items a craft), toBuy (what's missing, at market, for all count),
-- missing = { { itemID, qty } }, sellRate (the product's units sold a day), signal (its market signal, "none"
-- without one) } - pure given craft (Crafting), held(itemID) -> units you have, and quote (Quote, optional)
function PB.Summary(recipe, craft, count, held, quote)
  local out = { made = recipe.made or 1, missing = {}, toBuy = 0 }
  local e = craft:Evaluate(recipe)
  out.cost, out.sells, out.profit = e.cost, e.revenue, e.profit
  out.sellRate = recipe.product and craft:SalesPerDay(recipe.product)
  local s = quote and recipe.product and quote:Summary(recipe.product)
  out.signal = s and s.signal or "none"
  for _, g in ipairs(recipe.reagents or {}) do
    local short = g[2] * count - (held and held(g[1]) or 0)
    if short > 0 then
      out.missing[#out.missing + 1] = { g[1], short }
      local p = craft:Price(g[1])
      if p then
        out.toBuy = out.toBuy + p * short
      end
    end
  end
  return out
end

local function queue()
  AME_DB.craftQueue = AME_DB.craftQueue or {}
  PB.queue = PB.queue and PB.queue.db == AME_DB.craftQueue and PB.queue or ns.CraftQueue.New(AME_DB.craftQueue)
  return PB.queue
end
PB.Queue = queue

local function heldTotal(itemID)
  local h = ns.Trading.Held(itemID)
  return h.bags + h.bank + (h.mail or 0) + h.guildBank -- what's on the auction house is for sale, not at hand
end

-- what you have that the queue doesn't already use: the bar's batch is crafted after the queue, so its "to buy"
-- draws from the same stock (Holdings.Reserve) -> fn(itemID) -> units
local CLAIMED = { carried = true, bank = true, mail = true, alt = true, guild = true }
function PB.Unclaimed()
  local stock = ns.Holdings.Reserve(heldTotal)
  if #queue().db.items > 0 then
    for _, m in ipairs(PB.Plan().materials) do
      for _, src in ipairs(m.sources) do
        if CLAIMED[src.kind] then
          stock:Take(m.item, src.qty)
        end
      end
    end
  end
  return function(id)
    return stock:Left(id)
  end
end

function PB.Plan()
  return ns.CraftQueue.Plan(queue().db, {
    recipe = recipeOf,
    producers = ns.Recipes.Producers,
    held = function(id)
      return ns.Trading.Held(id)
    end,
    me = ns.Trading.CharKey(),
    craft = ns.CraftModel.Craft(),
    vendorBuy = function(id)
      local data = ns.CraftingData
      return data and data.VendorPrice and data:VendorPrice(id)
    end,
  })
end

local function name(id)
  return W.ItemLabel(id)
end

-- an item's name as a link (quality colour, its tooltip, Shift-click) in a line whose frame has links switched on;
-- while the client hasn't loaded it, what shows the line redraws once it has
local function redrawQueue()
  PB:Refresh()
end
local function itemText(id)
  return W.LinkText(id, nil, redrawQueue)
end

local function charName(key)
  return key and (key:gsub("^[^:]*:", "")) or "?"
end

---------------------------------------------------------------------------------------------------------------------
-- actions

-- the shopping list the queue (or a recipe) fills: one named "Craft queue", made when missing (unless existing)
local function craftList(existing)
  local shop = ns.AME.shopping
  if not shop then
    return nil
  end
  local listName = L["Craft queue"]
  for i, l in ipairs(shop:Lists()) do
    if l.name == listName then
      return i, shop
    end
  end
  if existing then
    return nil
  end
  return shop:AddList(listName), shop
end

-- the queue's auction house buys, as the "Craft queue" shopping list (replacing what it held)
function PB:QueueToShopping()
  if PB.FillQueueList(false) then
    ns.AME.Say(L["the craft queue's missing materials are on the %s shopping list"], L["Craft queue"])
  end
end

-- The Craft queue shopping list follows the queue: once it exists (Missing to shopping list made it), every change
-- to the queue - a craft queued, taken off, made, the queue cleared - fills it again, so it never lists what an
-- earlier queue needed. Changes come in bursts (Clear, then Add): filled once they settle.
function PB.QueueChanged()
  if PB.fillPending then
    return
  end
  PB.fillPending = true
  local function fill()
    PB.fillPending = false
    PB.FillQueueList(true)
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0, fill)
  else
    fill()
  end
end
ns.Events.On("QueueChanged", PB.QueueChanged)

-- existing: only a list that is there already (never makes one) -> true when a list was filled
function PB.FillQueueList(existing)
  local i, shop = craftList(existing)
  if not i then
    return false
  end
  local plan = PB.Plan()
  for key in pairs(shop:Lists()[i].items) do
    shop:SetItem(i, key, 0)
  end
  -- what has to be bought, on the AH or from a vendor (the vendor panel buys those): the list counts down from what
  -- you hold, so it asks for the whole need of it
  for _, m in ipairs(plan.materials) do
    local buy = 0
    for _, src in ipairs(m.sources) do
      if src.kind == "ah" or src.kind == "vendor" then
        buy = buy + src.qty
      end
    end
    if buy > 0 then
      shop:SetItem(i, m.item, buy + heldTotal(m.item))
    end
  end
  if ns.UI.ShoppingChanged then
    ns.UI:ShoppingChanged(i)
  end
  return true
end

-- the selected recipe's reagents (for count crafts) onto a shopping list (picked from a menu, or a new one)
function PB:RecipeToShopping(recipe, count, anchor)
  local shop = ns.AME.shopping
  if not (shop and recipe) then
    return
  end
  local function fill(i)
    local items = {}
    for _, g in ipairs(recipe.reagents) do
      shop:AddItem(i, g[1], g[2] * count)
      items[#items + 1] = { g[1], g[2] * count }
    end
    if ns.UI.ShoppingChanged then
      ns.UI:ShoppingChanged(i)
    end
    if ns.Toast then
      ns.Toast.Added(i, items)
    end
  end
  local entries = {}
  for i, l in ipairs(shop:Lists()) do
    entries[#entries + 1] = {
      text = l.name,
      func = function()
        fill(i)
      end,
    }
  end
  entries[#entries + 1] = {
    text = L["New list"],
    func = function()
      local i = shop:AddList(name(recipe.product))
      if i then
        fill(i)
      end
    end,
  }
  W.Menu(anchor, entries)
end

-- search the open auction house for the crafted item and every reagent
function PB:Search(recipe)
  if not recipe then
    return
  end
  local keys = { recipe.product }
  for _, g in ipairs(recipe.reagents) do
    keys[#keys + 1] = g[1]
  end
  if ns.AME:AuctionatorSearch(keys) then
    return
  end
  if ns.UI.SearchItems then
    ns.UI:SearchItems(keys, name(recipe.product))
  else
    ns.AME:SearchAuctionHouse(recipe.product)
  end
end

-- can this character craft a step now? (the open window knows the recipe and says how many can be made)
-- Pure: crafts the reagents in your bags make (bags: { [itemID] = count })
function PB.CraftsFromBags(recipe, bags)
  local n
  for _, g in ipairs(recipe and recipe.reagents or {}) do
    local each = math.floor((bags[g[1]] or 0) / math.max(1, g[2]))
    n = n and math.min(n, each) or each
  end
  return n or 0
end

-- how many of a step this character can craft now: the game's count when its window has the recipe open, else
-- what the reagents in your bags make (the game's count lags behind your bags, and knows only the open profession)
local function available(step)
  local info = C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(step.recipe)
  local game = info and info.learned and (info.numAvailable or 0) or 0
  local h = AME_DB and AME_DB.holdings and AME_DB.holdings[ns.Trading.CharKey()]
  local bags = PB.CraftsFromBags(recipeOf(step.recipe), h and h.bags or {})
  return math.max(game, bags)
end

-- the next step this character can craft now (it knows it and has what it takes): step, or nil
function PB:NextStep(plan)
  return ns.CraftQueue.Next(plan or PB.Plan(), function(s)
    return available(s) > 0
  end)
end

-- show a recipe in the game's window (the window picks its top recipe when it opens; the queue's next step is
-- what you're about to craft)
function PB:ShowRecipe(recipeID)
  local frame = _G.ProfessionsFrame
  local page = frame and rawget(frame, "CraftingPage")
  local info = recipeID and C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(recipeID)
  if page and page.SelectRecipe and info and info.learned and PB.selected ~= recipeID then
    pcall(page.SelectRecipe, page, info)
  end
end

-- does the character you're on know a recipe of this profession (skill line), as its window last recorded?
function PB.KnowsHere(skillLine, recipeID)
  local chars = AME_DB and AME_DB.crafting and AME_DB.crafting.chars
  local char = chars and chars[ns.Trading.CharKey()]
  local p = char and char.professions and char.professions[skillLine]
  return (p and p.learned and p.learned[recipeID]) and true or false
end

-- a profession window Craft next opened has its recipes in: show the step it was opened for
function PB:ShowPending()
  local id = self.pendingRecipe
  local info = id and C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(id)
  if info and info.learned then
    self.pendingRecipe = nil
    self:ShowRecipe(id)
  end
end

function PB:CraftNext()
  local plan = PB.Plan()
  local step = self:NextStep(plan)
  if not step then
    -- what stands in the way: the first thing to fetch or buy (materials in the mailbox or bank don't count as held)
    local me = ns.Trading.CharKey()
    for _, t in ipairs(plan.todo or {}) do
      local text = t.kind ~= "craft" and PB.TodoText(t, me)
      if text then
        ns.AME.Say(L["nothing in the queue can be crafted here yet. First: %s"], text)
        return
      end
    end
    ns.AME.Say(L["nothing in the queue can be crafted here yet"])
    return
  end
  local n = math.min(step.count, available(step))
  -- the game crafts only from the profession window that's open: another one is, say which to open
  local info = C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(step.recipe)
  -- (the game says a recipe is learned with no window open: the window has to be on its profession too)
  local here = not ns.CraftingUI or ns.CraftingUI.WindowHas(step.recipe)
  if not (info and info.learned and here) then
    local profession, line
    for skillLine, c in pairs(AME_DB.crafting and AME_DB.crafting.catalog or {}) do
      if c.recipes and c.recipes[step.recipe] then
        local get = C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID
        local ok, info2 = pcall(get or error, skillLine)
        profession = ok and info2 and info2.professionName or c.name
        line = skillLine
      end
    end
    -- this character knows it: open that profession's window (the game allows it on a click, like this one); its
    -- recipes load a moment later, so the step is shown then and the next click crafts it
    local open = C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill
    if line and open and PB.KnowsHere(line, step.recipe) and pcall(open, line) then
      self.pendingRecipe = step.recipe
      ns.AME.Say(L["opening %s: click Craft next again to craft %s"], profession, name(step.item))
      return
    end
    ns.AME.Say(L["open %s to craft %s"], profession or L["its profession"], name(step.item))
    return
  end
  self:ShowRecipe(step.recipe) -- the window shows what's being crafted
  if C_TradeSkillUI and C_TradeSkillUI.CraftRecipe then
    C_TradeSkillUI.CraftRecipe(step.recipe, n)
  end
end

-- /amedev craft: what Craft next sees for each step of the queue, for when a click on it makes nothing
function PB.CraftDiagnostics()
  local lines = {}
  local function yes(v)
    return v == nil and "?" or tostring(v)
  end
  local ui = C_TradeSkillUI
  local function ask(fn, ...)
    if not (ui and ui[fn]) then
      return nil
    end
    local ok, v = pcall(ui[fn], ...)
    if not ok then
      return "error: " .. tostring(v)
    end
    return v
  end
  local pf = _G.ProfessionsFrame
  local base = ask("GetBaseProfessionInfo")
  lines[#lines + 1] = ("window: shown %s · ready %s · linked %s · profession %s"):format(
    yes(pf and pf:IsShown() or false),
    tostring(ask("IsTradeSkillReady")),
    tostring(ask("IsTradeSkillLinked")),
    type(base) == "table" and tostring(base.professionID) or yes(base)
  )
  local plan = PB.Plan()
  local h = AME_DB and AME_DB.holdings and AME_DB.holdings[ns.Trading.CharKey()]
  for i, s in ipairs(plan.steps) do
    local info = ask("GetRecipeInfo", s.recipe)
    local known = type(info) == "table"
    lines[#lines + 1] = ("%d. recipe %s x%s · mine %s · game: learned %s, craftable %s, can make %s · bags make %d"):format(
      i,
      tostring(s.recipe),
      tostring(s.count),
      yes(s.mine),
      known and yes(info.learned) or yes(info),
      known and yes(info.craftable) or "?",
      known and yes(info.numAvailable) or "?",
      PB.CraftsFromBags(recipeOf(s.recipe), h and h.bags or {})
    )
  end
  if #plan.steps == 0 then
    lines[#lines + 1] = "the queue has no steps"
  end
  local nextStep = PB:NextStep(plan)
  lines[#lines + 1] = "Craft next would make: " .. (nextStep and tostring(nextStep.recipe) or "nothing")
  return lines
end

-- a finished craft (the recipe's spell went off): count it off the queue
function PB:OnCrafted(spellID)
  if queue():Crafted(spellID, 1) then
    self:Refresh()
  end
end

---------------------------------------------------------------------------------------------------------------------
-- the bar

local money = W.Money
local function signed(c)
  return W.SignedMoney(c, { full = true })
end

-- Pure: units sold a day as a number for the "Sells/day" label ("0.8", "12", "32k"; "-" without a rate)
function PB.RateText(perDay)
  if not perDay then
    return W.NONE
  end
  if perDay >= 1000 then
    return W.Count(perDay)
  end
  if perDay >= 10 or perDay < 0.05 then
    return tostring(math.floor(perDay + 0.5))
  end
  return ("%.1f"):format(perDay)
end

function PB:SelectedRecipe()
  return self.selected and recipeOf(self.selected)
end

-- The picked recipe, or what you hold, changed. Nothing is drawn here: the frame beside the game's window
-- (Core/UI/Screens/CraftingSidecar.lua) follows this call and redraws itself.
function PB:RenderBar() end

---------------------------------------------------------------------------------------------------------------------
-- the queue panel

local SOURCE = {
  carried = function()
    return L["your bags"]
  end,
  bank = function()
    return L["bank"]
  end,
  mail = function()
    return L["mailbox"]
  end,
  alt = function(s)
    return L["%s's bags or bank"]:format(s.char or "?")
  end,
  guild = function(s)
    return L["<%s> guild bank"]:format(s.char or "?")
  end,
  vendor = function()
    return L["a vendor"]
  end,
  made = function()
    return L["made in the queue"]
  end,
  ah = function()
    return L["buy on the AH"]
  end,
}

-- Pure: a to-do line (plan.todo) in words. me: this character's key
function PB.TodoText(t, me)
  local what = ("%d %s"):format(t.qty or 0, itemText(t.item))
  if t.kind == "buy" then
    return L["Buy %s"]:format(what) .. (t.cost and W.Dim("  " .. money(t.cost)) or "")
  elseif t.kind == "vendor" then
    return L["Buy %s from a vendor"]:format(what)
  elseif t.kind == "bank" then
    return L["Take %s from the bank"]:format(what)
  elseif t.kind == "mail" then
    return L["Take %s from the mailbox"]:format(what)
  elseif t.kind == "alt" then
    return L["Get %s from %s"]:format(what, t.char or "?")
  elseif t.kind == "guild" then
    return L["Take %s from the <%s> guild bank"]:format(what, t.char or "?")
  elseif t.kind == "craft" then
    if t.char and t.char ~= me then
      return L["On %s: craft %s"]:format(charName(t.char), what)
    end
    return L["Craft %s"]:format(what)
  end
  return nil -- already in your bags: nothing to do
end

-- a material's sources as tags: { text, kind } ("4 · bank", "5 · buy on the AH 5g 10s"); what's in your bags
-- needs no tag (that's where it should be)
function PB.SourceTags(m)
  local out = {}
  for _, src in ipairs(m.sources) do
    local where = SOURCE[src.kind] and SOURCE[src.kind](src) or src.kind
    if src.kind == "carried" then
      where = nil
    end
    local text = where and ("%d · %s"):format(src.qty, where)
    if src.kind == "ah" and src.cost then
      text = text .. " " .. money(src.cost)
    end
    if text then
      out[#out + 1] = { text = text, kind = src.kind }
    end
  end
  return out
end

-- a material's sources in words: "3 your bags, 5 buy on the AH 5g 10s"
function PB.SourcesText(m)
  local parts = {}
  for _, src in ipairs(m.sources) do
    local where = SOURCE[src.kind] and SOURCE[src.kind](src) or src.kind
    local text = ("%d %s"):format(src.qty, where)
    if src.kind == "ah" then
      text = W.Color("warn", text .. (src.cost and (" " .. money(src.cost)) or ""))
    elseif src.kind == "carried" then
      text = W.Color("good", text)
    end
    parts[#parts + 1] = text
  end
  return table.concat(parts, W.Dim(", "))
end

-- beside the profession window, clear of whatever sticks out of its right edge (its side tabs, other addons' buttons)
function PB.PlaceQueue(p, host)
  local right, edge = host.GetRight and host:GetRight(), 0
  if type(right) == "number" and host.GetChildren then
    for _, child in ipairs({ host:GetChildren() }) do
      local r = child ~= p and child.IsShown and child:IsShown() and child.GetRight and child:GetRight()
      if type(r) == "number" and r > right and r - right < 120 then
        edge = math.max(edge, r - right)
      end
    end
  end
  p:ClearAllPoints()
  p:SetPoint("TOPLEFT", host, "TOPRIGHT", edge + 4, 0)
  p:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", edge + 4, 0)
end

-- prices, the queue or what you hold changed: the frame beside the window redraws (it follows RenderBar)
function PB:Refresh()
  self:RenderBar()
end

---------------------------------------------------------------------------------------------------------------------
-- profit on the recipe list's rows

local rowEval = {} -- [recipeID] = the recipe's Crafting:Evaluate (for this market index), cleared when prices change
local evalIndex

-- a recipe in the list, priced: its evaluation (cost, revenue, profit, sellRate), false for one that makes no item
-- (an enchant), nil before there's a market index
local function evalFor(recipeID)
  local index = ns.AME and ns.AME:FactionIndex()
  if index ~= evalIndex then
    rowEval, evalIndex = {}, index
  end
  if not index then
    return nil
  end
  local v = rowEval[recipeID]
  if v == nil then
    local recipe, craft = recipeOf(recipeID), ns.CraftModel.Craft()
    v = recipe and recipe.product and craft and craft:Evaluate(recipe) or false
    rowEval[recipeID] = v
  end
  return v
end

-- Pure: a recipe row's figure from its evaluation: the signed profit, "no price" when the product or a reagent has
-- none, nothing for an enchant (e false) or before there's a market index (e nil)
function PB.RowText(e)
  if not e then
    return ""
  end
  if e.profit then
    return signed(e.profit)
  end
  return W.Dim(L["no price"])
end

-- hovering a recipe row: the breakdown behind its figure
function PB.RowTip(tip, frame)
  local id = rawget(frame, "ameRecipe")
  local e = PB.ROW_PROFIT and id and evalFor(id)
  if not e then
    return false
  end
  W.TipPair(tip, L["Cost to craft"], money(e.cost))
  W.TipPair(tip, L["Sells for"], money(e.revenue))
  W.TipPair(tip, L["Profit"], e.profit and signed(e.profit) or W.Dim(L["no price"]))
  W.TipPair(tip, L["Sells/day"], PB.RateText(e.sellRate))
  tip:AddLine(L["Profit after the AH cut, reagents at market."], nil, nil, nil, true)
end

local function decorateRow(frame, node)
  local data = node and node.GetData and node:GetData()
  local info = data and data.recipeInfo
  local fs = rawget(frame, "ameProfit")
  if not fs then
    fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("RIGHT", -6, 0)
    frame.ameProfit = fs
    if frame.HookScript then
      W.Tooltip(frame, PB.RowTip)
    end
  end
  local id = info and info.recipeID
  frame.ameRecipe = id or false
  fs:SetText(PB.ROW_PROFIT and id and PB.RowText(evalFor(id)) or "")
end

-- under the recipe list: what its figures are
function PB:AttachListNote(page)
  local list = page and rawget(page, "RecipeList")
  if self.listNote or not (list and list.CreateFontString) then
    return
  end
  local fs = W.Text(list, "GameFontDisableSmall")
  fs:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 8, -2)
  fs:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", -8, -2)
  fs:SetWordWrap(true)
  fs:SetText(L["Profit after the AH cut, reagents at market. Hover for the breakdown."])
  fs:SetShown(PB.ROW_PROFIT)
  self.listNote = fs
end

---------------------------------------------------------------------------------------------------------------------
-- hooking into the game's window

local function selectedFrom(info)
  local id = type(info) == "table" and info.recipeID
  if id and id ~= PB.selected then
    PB.selected = id
    PB:RenderBar()
  end
end

function PB:Attach()
  local frame = _G.ProfessionsFrame
  if self.attached or not frame then
    return
  end
  self.attached = true
  local page = rawget(frame, "CraftingPage")
  if page and page.SelectRecipe then
    hooksecurefunc(page, "SelectRecipe", function(_, info)
      selectedFrom(info)
    end)
  end
  local form = page and rawget(page, "SchematicForm")
  if form and form.Init then
    hooksecurefunc(form, "Init", function(_, info)
      selectedFrom(info)
    end)
  end
  local events = _G.EventRegistry
  if events and events.RegisterCallback then
    pcall(events.RegisterCallback, events, "ProfessionsRecipeListMixin.Event.OnRecipeSelected", function(_, info)
      selectedFrom(info)
    end, PB)
  end
  -- the recipe list's rows: a profit figure on each (rows are made as the list scrolls)
  local mixin = _G.ProfessionsRecipeListRecipeMixin
  if mixin and mixin.Init then
    hooksecurefunc(mixin, "Init", decorateRow)
  end
  self:AttachListNote(page)
  frame:HookScript("OnShow", function()
    PB:Refresh()
    if not queue():Empty() then
      -- the window opens on its top recipe: show the queue's next step instead, once its list is in
      C_Timer.After(0.3, function()
        local step = PB:NextStep()
        if step then
          PB:ShowRecipe(step.recipe)
        end
      end)
    end
  end)
end

function PB:Start()
  if self.frame then
    return
  end
  local f = CreateFrame("Frame")
  self.frame = f
  f:RegisterEvent("ADDON_LOADED")
  pcall(f.RegisterEvent, f, "UNIT_SPELLCAST_SUCCEEDED")
  pcall(f.RegisterEvent, f, "TRADE_SKILL_LIST_UPDATE") -- the window Craft next opened has its recipes
  f:SetScript("OnEvent", function(_, event, a, _, spellID)
    if event == "ADDON_LOADED" then
      if a == "Blizzard_Professions" then
        PB:Attach()
      end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
      if a == "player" and spellID then
        PB:OnCrafted(spellID)
      end
    elseif PB.pendingRecipe then
      PB:ShowPending()
    end
  end)
  self:Attach() -- already loaded
end
