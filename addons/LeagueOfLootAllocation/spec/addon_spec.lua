-- The addon as a whole: the TOC's files together, the one slash command, and who may touch the game's roll frames.
local wow = require("spec.grouploot.helpers.wow")

local function tocFiles()
  local files = {}
  for line in io.lines("LeagueOfLootAllocation.toc") do
    local file = line:gsub("\r", ""):gsub("\\", "/")
    if file:match("%.lua$") then
      files[#files + 1] = file
    end
  end
  return files
end

local function read(file)
  local f = assert(io.open(file, "rb"))
  local text = f:read("*a")
  f:close()
  return text
end

describe("LOLA", function()
  local ns, names

  before_each(function()
    wow.install()
    names = {}
    local create = _G.CreateFrame
    _G.CreateFrame = function(kind, name, ...)
      if name then
        assert.is_nil(names[name], "two frames named " .. name)
        names[name] = true
      end
      return create(kind, name, ...)
    end
    _G.GetRealmName = _G.GetRealmName or function()
      return "Realm"
    end
    _G.hooksecurefunc = _G.hooksecurefunc or function() end
    ns = {}
    for _, file in ipairs(tocFiles()) do
      assert(loadfile(file))("LeagueOfLootAllocation", ns)
    end
  end)

  it("loads every file its TOC lists, with the roll cards in their own table", function()
    assert.is_table(ns.GroupLoot.Rolls)
    assert.is_table(ns.Window)
    assert.are_not.equal(ns.Rolls, ns.GroupLoot.Rolls) -- raid rolls by /roll, and the roll cards
    assert.are_not.equal(ns.Comm, ns.GroupLoot.Comm)
    assert.are_not.equal(ns.Comm.PREFIX, ns.GroupLoot.Protocol.PREFIX)
    assert.is_true(#ns.Comm.PREFIX <= 16 and #ns.GroupLoot.Protocol.PREFIX <= 16) -- the game's limit
  end)

  it("has one /lola: the cards' commands go to the cards, the rest to the window", function()
    local opened, looted = 0, 0
    ns.Window.Toggle = function()
      opened = opened + 1
    end
    ns.LootWindow.Toggle = function()
      looted = looted + 1
    end
    wow.fire("PLAYER_LOGIN")
    assert.equal("/lola", _G.SLASH_LOLA1)
    _G.SlashCmdList.LOLA("")
    assert.equal(1, opened)
    _G.SlashCmdList.LOLA(" Loot ")
    assert.equal(1, looted)
    _G.SlashCmdList.LOLA("off")
    assert.is_false(ns.GroupLoot.Rolls:Active())
    _G.SlashCmdList.LOLA("on")
    assert.is_true(ns.GroupLoot.Rolls:Active())
    wow.said = {}
    _G.SlashCmdList.LOLA("status")
    assert.truthy(wow.said[1]:find("Roll cards on.", 1, true))
    assert.equal(1, opened)
  end)

  it("keeps the rest of LOLA working when the roll cards fail or never loaded", function()
    local opened, printed, real = 0, {}, _G.print
    ns.Window.Toggle = function()
      opened = opened + 1
    end
    ns.GroupLoot.Command = function()
      error("boom")
    end
    _G.print = function(text)
      printed[#printed + 1] = text
    end
    local ok, err = pcall(_G.SlashCmdList.LOLA, "de")
    _G.print = real
    assert(ok, err)
    assert.truthy(printed[1]:find("boom", 1, true))
    ns.GroupLoot.Command, ns.GroupLoot.Rolls = nil, nil
    _G.SlashCmdList.LOLA("")
    assert.equal(1, opened)
    ns.Launcher.Install()
    assert.is_false(ns.Settings.Get("rollCards"))
    ns.Settings.Set("rollCards", true)
    assert.is_false(ns.Settings.Get("rollCards"))
  end)

  it("offers gear by what your class can wear without LOLA Data", function()
    _G.LOLA_Data = nil
    local plate = false
    _G.C_Item = {
      GetItemInfoInstant = function(id)
        return id, "Armor", "", "INVTYPE_CHEST", 1, 4, plate and 4 or 2
      end,
    }
    ns.State.Character = function()
      return { class = "DRUID", level = 60 }
    end
    assert.is_true(ns.Loot.Usable(1))
    plate = true
    assert.is_false(ns.Loot.Usable(1))
  end)

  it("opens every roll window in one place above the loot window, and takes your own away when you roll", function()
    local W, shown, points, strata = ns.LootWindow, nil, {}, nil
    _G.RandomRoll = function() end
    W.RenderRollFor = function() end
    local create = _G.CreateFrame
    _G.CreateFrame = function(kind, name, ...)
      local f = create(kind, name, ...)
      if name == "LOLARollFor" then
        function f.Show()
          shown = true
        end
        function f.Hide()
          shown = false
        end
        function f.SetPoint(_, ...)
          points[#points + 1] = { ... }
        end
        function f.SetFrameStrata(_, s)
          strata = s
        end
      end
      return f
    end
    W.RollFor({ key = "a", id = 1, closes = 0, from = "Me", own = true })
    assert.same({ "CENTER", 0, 160 }, points[#points])
    assert.equal("DIALOG", strata) -- the loot window's is HIGH
    local placed = #points
    W.rollForHandlers.rollMS()
    assert.is_false(shown)
    W.RollFor({ key = "b", id = 1, closes = 0, from = "Me", own = true })
    W.RollForEnded("a")
    assert.is_true(shown)
    W.RollForEnded("b")
    assert.is_false(shown)
    W.RollFor({ key = "c", id = 1, closes = 0, from = "Wren" })
    W.rollForHandlers.rollMS()
    assert.is_true(shown) -- a raider's says what they did
    assert.equal(placed, #points) -- one dragged elsewhere stays there
  end)

  it("draws the loot window once more when a roll's time is up, and then rests", function()
    local W, open, drawn, tick = ns.LootWindow, {}, 0, nil
    ns.LootRolls.Open = function()
      return open
    end
    ns.Loot.Latest = function() end
    W.HookLinks = function() end
    W.councilFrame = {
      IsShown = function()
        return false
      end,
      Show = function() end,
      SetScript = function(_, _, fn)
        tick = fn
      end,
    }
    W.Toggle()
    W.Refresh = function()
      drawn = drawn + 1
    end
    tick(W.councilFrame, 1.1)
    assert.equal(1, drawn)
    open = nil -- the closing second passes
    tick(W.councilFrame, 1.1)
    assert.equal(2, drawn)
    tick(W.councilFrame, 1.1)
    assert.equal(2, drawn)
    -- a council offer the same way
    _G.GetServerTime = function()
      return 1000
    end
    local offer = { owner = ns.Loot.Me(), closes = GetServerTime() + 60, t = GetServerTime() }
    ns.Loot.Latest = function()
      return offer
    end
    tick(W.councilFrame, 1.1)
    offer.closes = GetServerTime() - 5
    tick(W.councilFrame, 1.1)
    assert.equal(4, drawn)
    tick(W.councilFrame, 1.1)
    assert.equal(4, drawn)
  end)

  it("readies the Rolls tab for the next step when a roll's time is up", function()
    local W, LR, now = ns.LootWindow, ns.LootRolls, 1000
    local shown
    _G.GetServerTime = function()
      return now
    end
    _G.C_Item = _G.C_Item or {}
    _G.LOLA_DB = {}
    local roll = { key = "a", id = 1, t = 1000, closes = 1020, rolls = {}, reserved = {}, boss = "B" }
    local db = LR.DB()
    db.rolls = { roll }
    ns.Loot.Held = function()
      return { { key = "b", id = 2, boss = "B" } }
    end
    ns.Loot.Raid = function()
      return { "Kaelith" }
    end
    ns.Loot.ClassOf = function() end
    db.disenchanter = "Kaelith"
    LR.Mode = function()
      return "rolls"
    end
    W.councilFrame = {
      IsShown = function()
        return true
      end,
    }
    W.councilRenderer = { Render = function() end }
    local layout = ns.LootUI.Council
    ns.LootUI.Council = function(c)
      shown = c.rolls
      assert.same({}, ns.Layout.Validate(layout(c)))
    end
    W.tab, W.picked = "rolls", "a"
    W.Refresh()
    assert.equal("0:20", shown.closes)
    assert.is_true(shown.startOff and not shown.closeOff)
    assert.truthy(shown.deOff)
    now = 1021
    W.Refresh()
    assert.is_nil(shown.closes)
    assert.is_true(shown.closeOff and shown.again)
    assert.is_false(shown.startOff) -- Roll again
    assert.falsy(shown.deOff)
    W.picked = "b"
    W.Refresh()
    assert.is_false(shown.again) -- Roll
    assert.is_false(shown.startOff)
    W.picked = nil
    W.Refresh()
    assert.is_true(shown.startOff and shown.deOff)
  end)

  it("says what is missing on the three tabs that need LOLA Data, and scores nothing without it", function()
    _G.LOLA_Data, ns.GearScoreLive = nil, nil
    for _, tab in ipairs({ "bis", "compare", "scales" }) do
      ns.Window.tab = tab
      local tree = ns.Window.Tree()
      assert.same({}, ns.Layout.Validate(tree))
      assert.equal("nodata", tree.children[3].children[1].id)
      assert.equal("LOLA Data: not installed", tree.children[4].props.right)
    end
    for _, tab in ipairs({ "guide", "settings" }) do
      ns.Window.tab = tab
      assert.are_not.equal("nodata", ns.Window.Tree().children[3].children[1].id)
    end
    assert.is_false(ns.State.Evaluate(1))
    assert.is_false(ns.Bags.IsUpgrade(1))
  end)
end)

describe("Settings", function()
  it("turns the roll cards on and off with the cards' own switch", function()
    local ns = {}
    assert(loadfile("Core/Settings.lua"))("LOLA", ns)
    local on, heard = true, {}
    _G.LOLA_DB = {}
    ns.Settings.OnChange(function(key, value)
      heard[#heard + 1] = key .. "=" .. tostring(value)
    end)
    assert.is_true(ns.Settings.Get("rollCards"))
    ns.Settings.Bind("rollCards", function()
      return on
    end, function(value)
      on = value
    end)
    ns.Settings.Set("rollCards", false)
    assert.is_false(on)
    assert.is_false(ns.Settings.Get("rollCards"))
    assert.same({ "rollCards=false" }, heard)
    assert.is_nil(_G.LOLA_DB.settings and _G.LOLA_DB.settings.rollCards) -- kept in LOLA_DB.groupLoot.off alone
  end)
end)

describe("item names", function()
  it("are rare and epic in the same lighter colours on the cards, in the window and in LOLA's tooltip lines", function()
    local addon = {}
    for _, file in ipairs({ "GroupLoot/Log.lua", "GroupLoot/UI/Tokens.lua", "Core/UI/Tokens.lua", "Core/Lines.lua" }) do
      assert(loadfile(file))("LOLA", addon)
    end
    for q = 0, 5 do
      assert.equal(addon.GroupLoot.Tokens.quality[q], addon.Tokens.color["q" .. q])
    end
    local rest = "|Hitem:1|h[X]|h|r"
    for q, codes in pairs({ [3] = { "|cff0070dd", "|cnIQ3:" }, [4] = { "|cffa335ee", "|cnIQ4:" } }) do
      local want = "|cff" .. addon.Tokens.color["q" .. q]:sub(2) .. rest
      for _, code in ipairs(codes) do
        assert.equal(want, addon.Lines.Link(code .. rest))
      end
    end
    assert.equal("|cff1eff00" .. rest, addon.Lines.Link("|cff1eff00" .. rest))
    assert.equal("item 5", addon.Lines.Link("item 5"))
  end)
end)

describe("the addon's files", function()
  it("leave the game's roll frames to the roll cards", function()
    for _, file in ipairs(tocFiles()) do
      if not file:match("^GroupLoot/") then
        local text = read(file)
        assert.is_nil(text:find("GroupLootContainer", 1, true), file)
        assert.is_nil(text:find("GroupLootFrame", 1, true), file)
      end
    end
  end)
end)
