-- The upgrade arrow on vendor and loot item buttons
local load = require("spec.helpers.load")

describe("Arrows", function()
  local ns, hooks, shown
  local function button()
    return {
      CreateTexture = function()
        return {
          SetAtlas = function() end,
          SetPoint = function() end,
          SetShown = function(_, on)
            shown = on
          end,
        }
      end,
    }
  end

  before_each(function()
    hooks = {}
    _G.hooksecurefunc = function(name, fn)
      hooks[name] = fn
    end
    _G.MerchantFrame_UpdateMerchantInfo = function() end
    _G.MerchantFrame = {
      page = 1,
      selectedTab = 1,
      IsShown = function()
        return true
      end,
    }
    _G.GetMerchantItemLink = function(i)
      return i == 1 and "item:3" or nil
    end
    _G.C_Item = {
      GetItemInfoInstant = function(link)
        return tonumber(link:match("item:(%d+)"))
      end,
    }
    _G.CreateFrame = function()
      return { RegisterEvent = function() end, SetScript = function() end }
    end
    for i = 1, 10 do
      _G["MerchantItem" .. i .. "ItemButton"] = button()
    end
    _G.KittedDB = {}
    ns = load({ "Core/Settings.lua", "Game/Arrows.lua" })
    ns.Bags = {
      IsUpgrade = function(id)
        return id == 3
      end,
    }
    ns.Arrows.Install()
  end)

  it("marks a vendor's upgrade", function()
    hooks.MerchantFrame_UpdateMerchantInfo()
    assert.is_true(shown)
    assert.is_truthy(_G.MerchantItem1ItemButton.KittedArrow)
    assert.is_nil(_G.MerchantItem2ItemButton.KittedArrow) -- no arrow made where none is needed
  end)

  it("hides it with the setting off", function()
    hooks.MerchantFrame_UpdateMerchantInfo()
    ns.Settings.Set("shopArrows", false)
    hooks.MerchantFrame_UpdateMerchantInfo()
    assert.is_false(shown)
  end)
end)
