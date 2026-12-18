-- A loadout's missing items, sent to a shopping-list addon
local load = require("spec.helpers.load")

describe("Shopping", function()
  local S
  before_each(function()
    S = load({ "Core/Shopping.lua" }).Shopping
  end)

  it("lists what you don't own and could buy, each once", function()
    local slots = { [1] = { id = 10 }, [3] = { id = 11 }, [11] = { id = 12 }, [12] = { id = 12 }, [5] = { id = 13 } }
    local ids = S.Missing(slots, function(id)
      return id == 11
    end, function(id)
      return id == 13 and 1 or 2 -- 13 binds on pickup
    end)
    assert.same({ 10, 12 }, ids)
  end)

  it("makes an Auctionator list of exact searches", function()
    local made
    local env = {
      Auctionator = {
        API = {
          v1 = {
            ConvertToSearchString = function(caller, term)
              assert.equals("Kitted", caller)
              return '"' .. term.searchString .. '"'
            end,
            CreateShoppingList = function(caller, name, terms)
              made = { caller = caller, name = name, terms = terms }
            end,
          },
        },
      },
    }
    assert.same({ { key = "auctionator", label = "Auctionator" } }, S.Targets(env))
    local n = S.Send(env, "auctionator", "Kitted: Raid BiS", { 10, 12, 99 }, function(id)
      return ({ [10] = "Wildheart Belt", [12] = "Royal Seal of Eldre'Thalas" })[id]
    end)
    assert.equals(2, n)
    assert.same({ '"Wildheart Belt"', '"Royal Seal of Eldre\'Thalas"' }, made.terms)
    assert.equals("Kitted: Raid BiS", made.name)
  end)

  it("prefers AME's list, and opens it", function()
    local set, opened
    local env = {
      Auctionator = { API = { v1 = { ConvertToSearchString = tostring, CreateShoppingList = tostring } } },
      AzerothMercantileExchange = {
        API = {
          v1 = {
            SetShoppingList = function(name, items)
              set = { name = name, items = items }
              return true
            end,
            OpenShoppingList = function(name)
              opened = name
              return true
            end,
          },
        },
      },
    }
    assert.equals("ame", S.Targets(env)[1].key)
    assert.equals(2, S.Send(env, "ame", "Kitted: Raid BiS", { 10, 12 }, function() end))
    assert.same({ { item = 10, need = 1 }, { item = 12, need = 1 } }, set.items)
    S.Open(env, "ame", "Kitted: Raid BiS")
    assert.equals("Kitted: Raid BiS", opened)
  end)

  it("has no target without a shopping-list addon", function()
    assert.same({}, S.Targets({}))
  end)
end)
