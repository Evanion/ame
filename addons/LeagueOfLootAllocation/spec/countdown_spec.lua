-- The countdown at the end of a roll: on the screens when the game takes it, in chat when it refuses, and stopped with
-- the roll. The game is stubbed: time, timers, and C_PartyInfo.DoCountdown.
describe("The countdown of a roll", function()
  local ns, now, timers, asked, answer, said, saved, r

  local function set(name, value)
    saved[name] = saved[name] or { _G[name] }
    _G[name] = value
  end

  local function pass(seconds)
    for _ = 1, seconds * 2 do
      now = now + 0.5
      local due = {}
      for i = #timers, 1, -1 do
        if timers[i].at <= now then
          table.insert(due, 1, table.remove(timers, i))
        end
      end
      for _, t in ipairs(due) do
        t.fn()
      end
    end
  end

  -- the numbers said in chat
  local function numbers()
    local out = {}
    for _, text in ipairs(said) do
      out[#out + 1] = text:match("^%d$")
    end
    return table.concat(out, " ")
  end

  before_each(function()
    saved, now, timers, asked, said = {}, 1000, {}, {}, {}
    answer = function()
      return true
    end
    local function clock()
      return now
    end
    set("GetTime", clock)
    set("GetServerTime", clock)
    set("C_Timer", {
      After = function(s, fn)
        timers[#timers + 1] = { at = now + s, fn = fn }
      end,
    })
    set("C_PartyInfo", {
      DoCountdown = function(secs)
        asked[#asked + 1] = secs
        return answer()
      end,
    })
    set("C_Item", { GetItemInfo = function() end })
    set("CreateFrame", function()
      return { SetScript = function() end }
    end)
    local db, nothing = {}, function() end
    ns = require("spec.helpers.load")({ "Core/Loot/SoftRes.lua", "Core/Loot/Rolls.lua", "Game/Countdown.lua" })
    ns.Comm = { On = nothing, Send = nothing }
    ns.Loot = {
      Me = function()
        return "Me"
      end,
      DB = function()
        return db
      end,
      Usable = function()
        return false
      end,
      Held = function()
        return { { key = "a", id = 11 } }
      end,
      Raid = function()
        return {}
      end,
      Say = function(text)
        said[#said + 1] = text
      end,
      Tell = nothing,
      HandOver = nothing,
    }
    ns.GargulBridge = { Ready = nothing, Loaded = nothing, Stop = nothing }
    ns.LootWindow = { Refresh = nothing, RollFor = nothing, RollForEnded = nothing }
    assert(loadfile("Game/Rolls.lua"))("LOLA", ns)
    ns.LootRolls.DB().rollTime = 20
    r = ns.LootRolls.Start("a")
  end)

  after_each(function()
    for name, old in pairs(saved) do
      _G[name] = old[1]
    end
  end)

  it("is the game's own when it takes it, with no numbers in chat", function()
    pass(14)
    assert.same({}, asked)
    pass(8)
    assert.same({ 5 }, asked)
    assert.equal("", numbers())
  end)

  it("is said in chat when the game refuses it, fails at it, or has none", function()
    for _, case in ipairs({
      function()
        return false
      end,
      function()
        error("blocked")
      end,
      "none",
    }) do
      if case == "none" then
        set("C_PartyInfo", nil)
      else
        answer = case
      end
      said = {}
      ns.LootRolls.Start("a")
      pass(22)
      assert.equal("3 2 1", numbers())
    end
  end)

  it("stops at Close now, at an award and at Roll again, on the screens and in chat", function()
    local ends = {
      ns.LootRolls.CloseNow,
      function()
        ns.LootRolls.Start("a")
      end,
      function()
        ns.LootRolls.Award("a", "Wren")
      end,
    }
    for _, finish in ipairs(ends) do
      for _, taken in ipairs({ true, false }) do
        answer = function()
          return taken
        end
        r.award, asked, said = nil, {}, {}
        ns.LootRolls.Start("a")
        pass(16)
        finish()
        assert.same(taken and { 5, 0 } or { 5 }, asked)
        pass(6)
        assert.equal("", numbers())
        pass(20)
      end
    end
  end)

  it("leaves a pull timer alone when it closes before its own countdown", function()
    pass(5)
    ns.LootRolls.CloseNow()
    assert.same({}, asked)
  end)
end)
