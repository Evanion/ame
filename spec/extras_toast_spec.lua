-- Toasts (Core/UI/Screens/Toasts.lua): what a click did and what just happened, stacked over the window.
local wow = require("spec.helpers.wow")
local addon = require("spec.helpers.addon")

describe("toasts", function()
  local env, ns, Toast, App, notices, now

  before_each(function()
    env = wow.install()
    ns = addon.load({
      "Core/Init.lua",
      "Core/Settings.lua",
      "Core/ItemCache.lua",
      "Core/Notices.lua",
      "Core/UI/Tokens.lua",
      "Core/UI/Kit.lua",
      "Core/UI/Layout.lua",
      "Core/UI/Widgets.lua",
      "Core/UI/Help.lua",
      "Core/UI/DataTable.lua",
      "Core/UI/Parts/Primitives.lua",
      "Core/UI/Parts/Chrome.lua",
      "Core/UI/Parts/Composites.lua",
      "Core/UI/Parts/Settings.lua",
      "Core/Sound.lua",
      "Core/UI/App.lua",
      "Core/UI/Screens/Notifications.lua",
      "Core/UI/Screens/Toasts.lua",
    })
    _G.AME_DB = { settings = {} }
    Toast, App = ns.Toast, ns.App
    notices = ns.Notices.New({})
    ns.AME = {
      ahOpen = false,
      notices = notices,
      shopping = {
        Lists = function()
          return { { name = "Crate run" } }
        end,
      },
      CurrentHouse = function()
        return "Horde"
      end,
      MarketRealmName = function()
        return "Forever"
      end,
      HasData = function()
        return true
      end,
    }
    ns.ShardKey = ns.ShardKey or function(r, h)
      return r .. "|" .. h
    end
    now = 100
    _G.GetTime = function()
      return now
    end
  end)

  after_each(function()
    env:restore()
    _G.LibStub = nil
  end)

  it("says what went on a shopping list, what was left out, and where it went", function()
    Toast.Added(1, { { 4233, 2 }, { 2589, 4 } }, "you hold the crate")
    local t = Toast.list[1]
    assert.equals("ADDED", t.pill)
    assert.equals(4233, t.title[1].item)
    assert.equals(2, t.title[1].count)
    assert.equals(" and 1 more", t.title[2])
    assert.equals("To Crate run · you hold the crate", t.sub)
    assert.equals("market", t.screen)
    assert.same({ mode = "lists", list = "shop:1" }, t.params)
    assert.same({}, ns.Layout.Validate(Toast.Tree(now)))
  end)

  it("a timed toast fades and goes; a sticky one stays", function()
    Toast.Show({ pill = "A", title = "timed" })
    Toast.Show({ pill = "B", title = "sticky", sticky = true })
    assert.equals(1, Toast.Alpha(Toast.list[1], now))
    now = now + Toast.LIFE - Toast.FADE / 2
    assert.is_true(Toast.Tick(now))
    assert.is_true(Toast.Alpha(Toast.list[1], now) < 1)
    now = now + 1
    Toast.Tick(now)
    assert.equals(1, #Toast.list)
    assert.equals("B", Toast.list[1].pill)
    assert.is_false(Toast.Tick(now + 1000))
    assert.equals(1, #Toast.list)
  end)

  it("holds three at most, and the same key replaces its toast", function()
    Toast.Show({ pill = "S", title = "sticky", sticky = true })
    for i = 1, 4 do
      Toast.Show({ pill = tostring(i), title = "t" })
    end
    assert.equals(3, #Toast.list)
    assert.equals("S", Toast.list[1].pill) -- the timed ones made room first
    assert.equals("4", Toast.list[3].pill)
    Toast.Clear()
    Toast.Queued(11451, 2, "Major Mana Potion")
    Toast.Queued(11451, 5, "Major Mana Potion")
    assert.equals(1, #Toast.list)
    assert.equals("5 × Major Mana Potion", Toast.list[1].title)
  end)

  it("the link opens what it is about and the toast goes; x just closes it", function()
    local went, params
    App.Go = function(_, id, p)
      went, params = id, p
    end
    App.Show = function() end
    local key = Toast.Added(1, { { 4233, 2 } })
    App.actions.toastOpen(App, { key = key })
    assert.equals("market", went)
    assert.equals("shop:1", params.list)
    assert.equals(0, #Toast.list)
    key = Toast.Show({ pill = "A", title = "x" })
    App.actions.toastClose(App, { key = key })
    assert.equals(0, #Toast.list)
  end)

  it("a notice that comes in while the window is open becomes a sticky toast", function()
    App:Create()
    notices:Add({ kind = "alert", text = "dropped to 62g", itemID = 13468 }, 500)
    assert.equals(0, #Toast.list) -- the window is closed: the bell and the minimap button have it
    App.frame:Show()
    notices:Add({ kind = "craft", who = "Zakzu", text = "asks for 5", itemID = 13444 }, 600)
    assert.equals(1, #Toast.list)
    assert.equals("REQUEST", Toast.list[1].pill)
    assert.is_nil(Toast.list[1].expires)
    assert.equals("requests", Toast.list[1].screen)
  end)
end)
