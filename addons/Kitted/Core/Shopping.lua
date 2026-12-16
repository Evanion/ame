-- A loadout's missing items as a shopping list: what you don't own and could buy, sent to a shopping-list addon
-- (AME's public API, from its version 2, or Auctionator's). Pure: the game's calls come in as arguments.
--   Shopping.Missing(slots, owned, bind) -> item ids, by slot order, each once
--     slots: { [slot] = { id } }; owned(id) -> true when you have it; bind(id) -> the game's bind type or nil
--   Shopping.Targets(env) -> { { key, label } } the addons that can take a list; env = _G
--   Shopping.Send(env, key, listName, ids, nameOf) -> the count sent, or nil
--   Shopping.Open(env, key, listName): show the list (AME's Market tab; from a click)
local _, ns = ...

local Shopping = {}
ns.Shopping = Shopping

local BOP, QUEST = 1, 4 -- the game's bind types that never reach the auction house

function Shopping.Missing(slots, owned, bind)
  local order = {}
  for slot in pairs(slots) do
    order[#order + 1] = slot
  end
  table.sort(order)
  local out, seen = {}, {}
  for _, slot in ipairs(order) do
    local id = slots[slot].id
    local b = id and bind(id)
    if id and not seen[id] and not owned(id) and b ~= BOP and b ~= QUEST then
      seen[id] = true
      out[#out + 1] = id
    end
  end
  return out
end

local function auctionator(env)
  local api = env.Auctionator and env.Auctionator.API and env.Auctionator.API.v1
  return api and api.CreateShoppingList and api.ConvertToSearchString and api
end

local function ame(env)
  local a = env.AzerothMercantileExchange
  local api = a and a.API and a.API.v1
  return api and api.SetShoppingList and api
end

function Shopping.Targets(env)
  local out = {}
  if ame(env) then
    out[#out + 1] = { key = "ame", label = "AME" }
  end
  if auctionator(env) then
    out[#out + 1] = { key = "auctionator", label = "Auctionator" }
  end
  return out
end

-- nameOf(id) -> the item's name, or nil while the game has not sent it
function Shopping.Send(env, key, listName, ids, nameOf)
  if key == "ame" then
    local api = ame(env)
    if not api then
      return nil
    end
    local items = {}
    for i, id in ipairs(ids) do
      items[i] = { item = id, need = 1 }
    end
    return api.SetShoppingList(listName, items) and #items or nil
  elseif key == "auctionator" then
    local api = auctionator(env)
    if not api then
      return nil
    end
    local terms = {}
    for _, id in ipairs(ids) do
      local name = nameOf(id)
      if name then
        terms[#terms + 1] = api.ConvertToSearchString("Kitted", { searchString = name, isExact = true })
      end
    end
    api.CreateShoppingList("Kitted", listName, terms)
    return #terms
  end
end

function Shopping.Open(env, key, listName)
  local api = key == "ame" and ame(env)
  if api and api.OpenShoppingList then
    api.OpenShoppingList(listName)
  end
end
