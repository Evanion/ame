-- GearScore on player tooltips (Game/GearScore.lua): who a tooltip shows, the inspect behind it, and reads that come
-- back late or empty. The game is stubbed: units, their gear, inspects and time.
describe("GearScore on a player's tooltip", function()
  local ME, ANNA, SECRET = "Player-1-ME", "Player-1-ANNA", {}
  local ns, now, timers, tickers, onEvent, post, tip, units, gear, known, inspects, cleared, saved

  -- a line LOLA puts on a window: where it stands, what it says
  local function windowFrame(parent)
    local f = { parent = parent, shown = true }
    local function nothing() end
    f.SetHeight, f.SetWidth = nothing, nothing
    function f.SetPoint(_, ...)
      f.point = { ... }
    end
    function f.Show()
      f.shown = true
    end
    function f.Hide()
      f.shown = false
    end
    function f.CreateTexture()
      return { SetAllPoints = nothing, SetColorTexture = nothing }
    end
    function f.CreateFontString()
      return {
        SetPoint = nothing,
        SetText = function(_, text)
          f.said = text
        end,
        GetStringWidth = function()
          return 100
        end,
      }
    end
    parent.line = f
    return f
  end

  -- globals stubbed here, put back after each test
  local function set(name, value)
    saved[name] = saved[name] or { _G[name] }
    _G[name] = value
  end

  local function pass(seconds)
    local to = now + seconds
    while now < to do
      now = now + 0.1
      for i = #timers, 1, -1 do
        if timers[i].at <= now then
          table.remove(timers, i).fn()
        end
      end
      for _, t in ipairs(tickers) do
        if now >= t.at then
          t.at = now + t.every
          t.fn()
        end
      end
    end
  end

  local function hover(unit, guid)
    tip.lines, tip.unit = {}, unit
    post(tip, { guid = guid })
  end

  before_each(function()
    saved, now, timers, tickers, inspects, cleared = {}, 100, {}, {}, {}, 0
    units = { player = ME, mouseover = ANNA }
    gear, known = { [ME] = { [1] = "helm" }, [ANNA] = { [1] = "helm" } }, { helm = true }
    tip = { lines = {} }
    function tip.GetUnit(t)
      return nil, t.unit
    end
    function tip.AddDoubleLine(t, left)
      t.lines[#t.lines + 1] = left
    end
    function tip.IsShown()
      return true
    end
    function tip.Show() end
    function tip.HookScript() end
    set("GameTooltip", tip)
    set("issecretvalue", function(v)
      return v == SECRET
    end)
    set("GetTime", function()
      return now
    end)
    set("C_Timer", {
      After = function(s, fn)
        timers[#timers + 1] = { at = now + s, fn = fn }
      end,
      NewTicker = function(s, fn)
        tickers[#tickers + 1] = { at = now + s, every = s, fn = fn }
      end,
    })
    set("C_Item", {
      GetItemInfo = function(link)
        if known[link] then
          return link, link, 4, 66, nil, nil, nil, nil, "INVTYPE_HEAD"
        end
      end,
    })
    set("C_AddOns", {
      IsAddOnLoaded = function()
        return false
      end,
    })
    set("GetInventoryItemLink", function(unit, slot)
      return (gear[units[unit]] or {})[slot]
    end)
    set("GetInventoryItemID", function() end)
    set("UnitGUID", function(unit)
      return units[unit]
    end)
    set("UnitTokenFromGUID", function() end)
    set("UnitExists", function(unit)
      return units[unit] ~= nil
    end)
    set("UnitIsPlayer", function(unit)
      local guid = units[unit]
      return guid == SECRET or (guid and guid:find("^Player") ~= nil) or false
    end)
    set("UnitIsUnit", function(a, b)
      return units[a] == units[b]
    end)
    set("UnitClass", function()
      return "Druid", "DRUID"
    end)
    set("UnitName", function(unit)
      return units[unit]
    end)
    set("UnitIsConnected", function()
      return true
    end)
    set("CanInspect", function()
      return true
    end)
    set("InCombatLockdown", function()
      return false
    end)
    set("NotifyInspect", function(unit)
      inspects[#inspects + 1] = units[unit]
    end)
    set("ClearInspectPlayer", function()
      cleared = cleared + 1
    end)
    set("InspectFrame", nil)
    set("GetInspectSpecialization", nil)
    set("PaperDollFrame", nil)
    set("LibStub", nil)
    set("Enum", { TooltipDataType = { Unit = 2 } })
    set("TooltipDataProcessor", {
      AddTooltipPostCall = function(_, fn)
        post = fn
      end,
    })
    set("CreateFrame", function(_, _, parent)
      if parent then
        return windowFrame(parent)
      end
      return {
        RegisterEvent = function() end,
        SetScript = function(_, _, fn)
          onEvent = fn
        end,
      }
    end)
    ns = {
      Settings = {
        Get = function()
          return true
        end,
      },
      Specs = {
        Name = function()
          return "Balance"
        end,
        For = function() end,
      },
      State = { Tree = function() end },
    }
    assert(loadfile("Core/GearScore.lua"))("LOLA", ns)
    assert(loadfile("Game/GearScore.lua"))("LOLA", ns)
    ns.GearScoreLive.Install()
  end)

  after_each(function()
    for name, old in pairs(saved) do
      _G[name] = old[1]
    end
  end)

  local LINES = { "GearScore", "Item level" }

  it("adds the lines when the inspect answers, and at once the next time", function()
    hover("mouseover", ANNA)
    assert.same({}, tip.lines)
    assert.same({ ANNA }, inspects)
    onEvent(nil, "INSPECT_READY", ANNA)
    assert.same(LINES, tip.lines)
    assert.equal(1, cleared)
    hover("mouseover", ANNA)
    assert.same(LINES, tip.lines)
    assert.equal(1, #inspects)
  end)

  it("finds the player when the tooltip's unit is missing or hidden, with or without a GUID", function()
    for _, case in ipairs({ { nil, ANNA }, { nil, nil }, { SECRET, ANNA }, { SECRET, SECRET } }) do
      inspects = {}
      hover(case[1], case[2])
      pass(2)
      assert.same({ ANNA }, inspects)
      onEvent(nil, "INSPECT_READY", ANNA)
      assert.same(LINES, tip.lines)
      now = now + 400 -- read again for the next case
    end
  end)

  it("does not take the player under the mouse for the tooltip's, and leaves creatures alone", function()
    hover(nil, "Player-1-BERTIL")
    assert.same({}, inspects)
    units.mouseover = "Creature-0-1"
    hover("mouseover", "Creature-0-1")
    hover(nil, nil)
    assert.same({}, inspects)
    assert.same({}, tip.lines)
  end)

  it("shows nothing, without an error, when the game hides who it is", function()
    units.mouseover = SECRET
    hover(SECRET, SECRET)
    onEvent(nil, "INSPECT_READY", SECRET)
    assert.same({}, tip.lines)
    assert.same({}, inspects)
  end)

  it("shows your own score on your own character in the world, with no inspect", function()
    units.mouseover = ME
    for _, case in ipairs({ { "mouseover", ME }, { nil, nil }, { "player", ME } }) do
      hover(case[1], case[2])
      assert.same(LINES, tip.lines)
    end
    assert.same({}, inspects)
  end)

  it("keeps the inspect until late item data is read", function()
    known.helm = nil
    hover("mouseover", ANNA)
    onEvent(nil, "INSPECT_READY", ANNA)
    pass(1)
    assert.equal(0, cleared)
    assert.same({}, tip.lines)
    known.helm = true
    pass(1)
    assert.same(LINES, tip.lines)
    assert.equal(1, cleared)
  end)

  it("asks again when another addon cleared the inspect, and never keeps an empty read", function()
    local worn = gear[ANNA]
    gear[ANNA] = {}
    hover("mouseover", ANNA)
    onEvent(nil, "INSPECT_READY", ANNA)
    pass(4)
    assert.is_nil(ns.GearScoreLive.Entry(ANNA))
    assert.same({ ANNA, ANNA }, inspects)
    gear[ANNA] = worn
    onEvent(nil, "INSPECT_READY", ANNA)
    assert.same(LINES, tip.lines)
    assert.is_true(ns.GearScoreLive.Entry(ANNA).score > 0)
  end)

  it("stands above the weapon slots on the character and inspect windows, and never shows the last player's", function()
    local model, sheet, slot, slots = {}, {}, {}, {}
    function model.IsVisible()
      return true
    end
    set("CharacterModelScene", model)
    set("PaperDollItemsFrame", sheet)
    set("InspectSecondaryHandSlot", slot)
    set("InspectPaperDollItemsFrame", slots)
    set("InspectFrame", {
      unit = "target",
      IsShown = function()
        return true
      end,
    })
    units.target = ANNA
    ns.GearScoreLive.Lines()
    assert.same({ "BOTTOM", model, "BOTTOM", 0, 77 }, sheet.line.point)
    assert.truthy(sheet.line.said:find("GearScore", 1, true))
    assert.is_nil(slots.line) -- not read yet
    onEvent(nil, "INSPECT_READY", ANNA)
    assert.same({ "BOTTOM", slot, "TOP", 0, 10 }, slots.line.point)
    assert.is_true(slots.line.shown)
    units.target = "Player-1-BERTIL" -- no gear given yet
    onEvent(nil, "INSPECT_READY", units.target)
    assert.is_false(slots.line.shown)
  end)

  it("leaves a player alone for a while after three empty inspects", function()
    gear[ANNA] = {}
    hover("mouseover", ANNA)
    for _ = 1, 3 do
      onEvent(nil, "INSPECT_READY", ANNA)
      pass(4)
    end
    hover("mouseover", ANNA)
    pass(4)
    assert.equal(3, #inspects)
    pass(15)
    hover("mouseover", ANNA)
    assert.equal(4, #inspects)
  end)
end)
