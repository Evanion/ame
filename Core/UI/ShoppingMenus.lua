-- Shopping lists outside the list itself: "Add to shopping list" on any item's right-click menu, the popups that
-- ask for a list's name and a quantity, "Add reagents" from the recipe picked in the profession window, and the
-- columns a list is shown with on the auction house's Shopping tab. See Core/Shopping.lua.
local _, ns = ...
local L = ns.L

local W = ns.Widgets
local UI = ns.UI

local function shopping()
  return ns.AME.shopping
end

local COLS = {
  { key = "name", label = L["Item"], width = 220, item = true, ascendingFirst = true },
  { key = "need", label = L["Need"], width = 54, format = "count" },
  {
    key = "have",
    label = L["Have"],
    width = 54,
    text = function(r)
      return r.have >= r.need and W.Color("good", W.Count(r.held)) or W.Count(r.held)
    end,
  },
  {
    key = "missing",
    label = L["To buy"],
    width = 60,
    text = function(r)
      return r.missing > 0 and W.Count(r.missing) or W.Color("good", L["done"])
    end,
  },
  {
    key = "market",
    label = L["Market"],
    width = 90,
    money = true, -- exported as gold
    text = function(r)
      local m = W.Money(r.market, true)
      if r.cheap then
        m = m .. " " .. W.Color("good", "*") -- at or under your top price
      end
      return m
    end,
  },
  {
    key = "max",
    label = L["Top price"],
    width = 86,
    drop = 2,
    format = "money",
  },
  {
    key = "cost",
    label = L["Cost"],
    width = 96,
    money = true,
    text = function(r) -- nothing left to buy: nothing to pay
      return r.missing > 0 and W.Money(r.cost, true) or W.NONE
    end,
  },
}

UI.SHOPPING_COLUMNS = COLS -- the auction house's Shopping tab shows lists with these too

-- The profession window's selected recipe, through the classic trade skill / craft API (whichever window is open).
local function recipeApi()
  if CraftFrame and CraftFrame:IsShown() and GetCraftSelectionIndex then
    return {
      selected = GetCraftSelectionIndex,
      numReagents = GetCraftNumReagents,
      reagentLink = GetCraftReagentItemLink,
      reagentCount = function(i, r)
        return select(3, GetCraftReagentInfo(i, r))
      end,
      name = function(i)
        return (GetCraftInfo(i))
      end,
      product = function(i) -- what it makes (an enchant makes no item)
        return GetCraftItemLink and ns.ItemIDFrom(GetCraftItemLink(i) or "")
      end,
    }
  end
  if GetTradeSkillSelectionIndex and GetTradeSkillNumReagents then
    return {
      selected = GetTradeSkillSelectionIndex,
      numReagents = GetTradeSkillNumReagents,
      reagentLink = GetTradeSkillReagentItemLink,
      reagentCount = function(i, r)
        return select(3, GetTradeSkillReagentInfo(i, r))
      end,
      name = function(i)
        return (GetTradeSkillInfo(i))
      end,
      product = function(i)
        return GetTradeSkillItemLink and ns.ItemIDFrom(GetTradeSkillItemLink(i) or "")
      end,
    }
  end
  return nil
end

function UI:AddRecipeReagents(listIndex)
  local api = recipeApi()
  local ok, recipe = pcall(ns.Shopping.Recipe, api)
  local product
  if ok and recipe and api.product then
    local got, key = pcall(api.product, api.selected())
    product = got and key or nil
  end
  -- the modern profession window (WoW Forever, retail): the recipe picked in it
  local picked = ns.ProfessionBar and ns.ProfessionBar:SelectedRecipe()
  if (not (ok and recipe)) and picked and #picked.reagents > 0 then
    ok, recipe = true, { name = ns.ItemCache.Name(picked.product), reagents = picked.reagents }
    product = picked.product
  end
  if not (ok and recipe) then
    ns.AME.Say(L["open your profession window and select a recipe first"])
    return
  end
  local what = product and W.LinkText(product) or recipe.name or "?"
  W.Prompt("AME_SHOP_CRAFT", L["How many %s will you craft?"]:format(what), function(text)
    local times = math.floor(tonumber(text) or 1)
    if times < 1 then
      return
    end
    local i = listIndex
    if not i then -- no list yet: one named after the recipe
      i = shopping():AddList(recipe.name or L["Shopping list"]) or #shopping():Lists()
    end
    for _, r in ipairs(recipe.reagents) do
      shopping():AddItem(i, r[1], r[2] * times)
    end
    UI:ShoppingChanged(i)
  end)
  UI.PromptLinks("AME_SHOP_CRAFT")
end

-- The game's popup shows the item's name as a link: its tooltip on hover, Shift-click links it. The popup frames are
-- the game's own, shared by every popup, so the hover and clicks only act while one of AME's is shown.
function UI.PromptLinks(id)
  local dialog = StaticPopup_FindVisible and StaticPopup_FindVisible(id)
  if not dialog or dialog.ameLinks then
    return
  end
  dialog.ameLinks = true
  if dialog.SetHyperlinksEnabled then
    dialog:SetHyperlinksEnabled(true)
  end
  local function ours(self)
    return type(self.which) == "string" and self.which:find("^AME_") ~= nil
  end
  dialog:HookScript("OnHyperlinkEnter", function(self, link)
    local key = ours(self) and W.LinkKey(link)
    if key then
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      W.SetItemTip(GameTooltip, key)
      GameTooltip:Show()
    end
  end)
  dialog:HookScript("OnHyperlinkLeave", function(self)
    if ours(self) then
      GameTooltip:Hide()
    end
  end)
  dialog:HookScript("OnHyperlinkClick", function(self, link)
    local key = ours(self) and W.LinkKey(link)
    if key then
      W.ItemLinkClicked(key)
    end
  end)
end

-- after a change to a list: shared lists go out again (what shows the lists hears Events "ShoppingChanged")
function UI:ShoppingChanged()
  local any = false
  for _, l in ipairs(shopping():Lists()) do
    any = any or l.shared
  end
  if any and ns.SyncService.QueueShare then
    ns.SyncService:QueueShare()
  end
end

function UI:PromptNewShoppingList(key)
  W.Prompt("AME_NEW_SHOP", L["Name for the new shopping list (what it's for):"], function(name, data)
    local i, why = shopping():AddList(name)
    if not i then
      if why then
        ns.AME.Say("%s", why)
      end
      return
    end
    if data then
      UI:PromptQuantity(i, data)
    end
    UI:ShoppingChanged(i)
  end, key)
end

function UI:PromptQuantity(i, key)
  local l = shopping():Lists()[i]
  local cur = l and l.items[key]
  W.Prompt("AME_SHOP_QTY", L["How many do you need?"], function(text)
    shopping():SetItem(i, key, tonumber(text) or 0)
    UI:ShoppingChanged()
  end)
  if cur and StaticPopup_FindVisible then
    local dialog = StaticPopup_FindVisible("AME_SHOP_QTY")
    local box = dialog and (dialog.editBox or dialog.EditBox)
    if box then
      box:SetText(tostring(cur.need))
      box:HighlightText()
    end
  end
end

-- "Add to shopping list...": your lists, then a new one
function UI:ShoppingAddMenu(anchor, key)
  local entries = {}
  for i, l in ipairs(shopping():Lists()) do
    entries[#entries + 1] = {
      text = l.name,
      checked = l.items[key] ~= nil,
      func = function()
        UI:PromptQuantity(i, key)
      end,
    }
  end
  entries[#entries + 1] = {
    text = W.Dim(L["New shopping list..."]),
    func = function()
      UI:PromptNewShoppingList(key)
    end,
  }
  W.Menu(anchor, entries, { cursor = true })
end
