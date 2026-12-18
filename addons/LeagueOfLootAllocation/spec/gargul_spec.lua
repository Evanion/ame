-- Rolls shared with Gargul: its message form written and read, and the bridge in game against a stand-in raid.
local load = require("spec.helpers.load")
local libs = {
  deflate = dofile("Libs/LibDeflate/LibDeflate.lua"),
  serialize = dofile("Libs/LibSerialize/LibSerialize.lua"),
}
local MS_OS = { { "MS", 1, 100, 2, false, false }, { "OS", 1, 99, 3, true, false } }

describe("Gargul's messages", function()
  local ns = load({ "Core/Loot/Rolls.lua", "Core/Loot/Gargul.lua" })
  local Gargul = ns.Gargul

  it("writes a roll the way Gargul reads one", function()
    local m = Gargul.Unpack(Gargul.Pack(Gargul.Start({ id = 22710, secs = 20, note = "Hi" }), libs), libs)
    assert.are.equal(10, m.a)
    assert.are.same({ item = "item:22710", time = 20, note = "Hi", SupportedRolls = MS_OS, lola = true }, m.b)
    assert.is_nil(m.r)
    assert.are.equal("Wren Alder", Gargul.Start({ id = 1, secs = 20 }, "Wren Alder").r)
    assert.are.equal(11, Gargul.Stop().a)
    assert.is_nil(Gargul.Unpack("not a message", libs))
  end)

  it("cuts and joins messages as AceComm does", function()
    local at = 0
    local j = Gargul.Joiner(function()
      return at
    end)
    assert.are.same({ "abc" }, Gargul.Split("abc"))
    assert.are.same({ "\4\2bc" }, Gargul.Split("\2bc")) -- a text that starts like a mark
    assert.are.equal("\2bc", j:Add("Wren", "\4\2bc"))
    for _, n in ipairs({ 255, 256, 508, 509, 1000 }) do
      local text = ("x"):rep(n - 1) .. "y"
      local whole
      for _, chunk in ipairs(Gargul.Split(text)) do
        assert.is_true(#chunk <= 255)
        assert.is_nil(whole)
        whole = j:Add("Wren", chunk)
      end
      assert.are.equal(text, whole)
    end
    -- two senders at once; a last chunk without its first
    assert.is_nil(j:Add("Wren", "\1a"))
    assert.is_nil(j:Add("Selka", "\1b"))
    assert.are.equal("ac", j:Add("Wren", "\3c"))
    assert.are.equal("bd", j:Add("Selka", "\3d"))
    assert.is_nil(j:Add("Ravi", "\3d"))
    -- an unfinished one is dropped in time, and one far longer than a roll is never kept
    j:Add("Wren", "\1a")
    at = 100
    assert.is_nil(j:Add("Wren", "\3b"))
    j:Add("Wren", "\1a")
    for _ = 1, 40 do
      j:Add("Wren", "\2" .. ("x"):rep(254))
    end
    assert.is_nil(j:Add("Wren", "\3b"))
  end)

  local function read(message, me, cache)
    return Gargul.Read(message, me or "Wren Alder", "Dornhelm Ashby", cache or {})
  end

  it("reads a roll started in Gargul, with the loot master's buttons", function()
    local r = read({
      a = 10,
      b = {
        item = "item:22710::::::::60",
        time = 15,
        note = "|cffff0000Melee|r",
        SupportedRolls = { { "SR", 101, 200, 1 }, { "MS", 1, 100, 2 }, { "", 1, 2 }, { "Bad", 5, 2 } },
      },
    })
    assert.are.equal("start", r.kind)
    assert.are.equal(22710, r.id)
    assert.are.equal(15, r.secs)
    assert.are.equal("||cffff0000Melee||r", r.note) -- shown as text, not as a colour
    assert.are.same({ { label = "SR", lo = 101, hi = 200 }, { label = "MS", lo = 1, hi = 100 } }, r.buttons)
    assert.are.same({ kind = "stop" }, read({ a = 11 }))
  end)

  it("leaves what is not a roll for this player", function()
    local b = { item = "item:22710", time = 15, SupportedRolls = MS_OS }
    assert.is_nil(read({ a = 10, b = b, r = "Selka Dunn" }))
    assert.truthy(read({ a = 10, b = b, r = "wren-alder" }))
    assert.is_nil(read(Gargul.Start({ id = 22710, secs = 20 }))) -- LOLA's own: told by LOLA already
    assert.is_nil(read({ a = 26, b = {} }))
    assert.is_nil(read({ a = 10, b = { item = "item:22710" } }))
    assert.is_nil(read({ a = 10, b = { time = 15 } }))
    assert.is_nil(read({ a = 10 }))
  end)

  it("adds the player's bonus roll, and keeps the ranges until they change", function()
    local cache = {}
    local function roll(bonus)
      return read({ a = 10, b = { item = "item:1", time = 15, SupportedRolls = MS_OS, b = bonus } }, nil, cache)
    end
    local r = roll({ i = "BR", h = 7, R = { ["wren alder"] = "20-120", ["selka dunn"] = "1-101" } })
    assert.are.same({ label = "BR", lo = 20, hi = 120 }, r.buttons[3])
    r = roll({ i = "BR", h = 7 })
    assert.are.same({ label = "BR", lo = 20, hi = 120 }, r.buttons[3])
    r = roll({ i = "BR", h = 8 })
    assert.are.equal("unknown", r.bonus)
    assert.is_nil(r.buttons[3])
    r = roll({ i = "BR", h = 9, R = { ["selka dunn"] = "1-101" } }) -- none for this player
    assert.is_nil(r.bonus)
    assert.is_nil(r.buttons[3])
  end)
end)

describe("The Gargul bridge", function()
  local ns, Bridge, sent, receive, shown, stopped, at, loaded, setting, printed
  local saved = {}
  local NAMES = {
    "C_ChatInfo",
    "C_Timer",
    "CreateFrame",
    "IsInRaid",
    "IsInGroup",
    "GetTime",
    "GetServerTime",
    "C_AddOns",
    "LibStub",
    "strtrim",
    "print",
  }

  before_each(function()
    for _, name in ipairs(NAMES) do
      saved[name] = _G[name]
    end
    sent, shown, stopped, at, loaded, setting, printed = {}, nil, nil, 1000, false, true, 0
    _G.C_ChatInfo = {
      SendAddonMessage = function(prefix, text, channel)
        sent[#sent + 1] = { prefix = prefix, text = text, channel = channel }
      end,
      RegisterAddonMessagePrefix = function() end,
    }
    _G.C_Timer = {
      After = function(_, fn)
        fn()
      end,
    }
    _G.CreateFrame = function()
      return {
        RegisterEvent = function() end,
        SetScript = function(_, _, fn)
          receive = function(...)
            fn(nil, "CHAT_MSG_ADDON", ...)
          end
        end,
      }
    end
    _G.IsInRaid = function()
      return true
    end
    _G.IsInGroup = _G.IsInRaid
    _G.GetTime = function()
      return at
    end
    _G.GetServerTime = _G.GetTime
    _G.C_AddOns = {
      IsAddOnLoaded = function(name)
        return name == "Gargul" and loaded
      end,
    }
    _G.LibStub = function(name)
      return name == "LibSerialize" and libs.serialize or libs.deflate
    end
    _G.strtrim = function(s)
      return (s:match("^%s*(.-)%s*$"))
    end
    _G.print = function()
      printed = printed + 1
    end
    ns = load({ "Core/Loot/Codec.lua", "Core/Loot/Rolls.lua", "Core/Loot/Gargul.lua", "Game/Comm.lua" })
    local db = {}
    ns.Loot = {
      Me = function()
        return "Wren Alder"
      end,
      DB = function()
        return db
      end,
    }
    ns.Settings = {
      Get = function()
        return setting
      end,
    }
    ns.LootWindow = {
      RollFor = function(r)
        shown = r
      end,
      RollForStopped = function(from)
        stopped = from
      end,
    }
    assert(loadfile("Game/Gargul.lua"))("LOLA", ns)
    Bridge = ns.GargulBridge
    Bridge.Install()
  end)

  after_each(function()
    for _, name in ipairs(NAMES) do
      _G[name] = saved[name]
    end
  end)

  local function messages()
    local out = {}
    for i, m in ipairs(sent) do
      assert.are.equal("GargulComm2", m.prefix)
      assert.are.equal("RAID", m.channel)
      out[i] = ns.Gargul.Unpack(ns.Gargul.Joiner():Add("x", m.text), libs)
    end
    return out
  end

  it("sends a roll, and its stop only when it closes early", function()
    assert.is_true(Bridge.Ready())
    Bridge.Start({ id = 5, closes = 1020, reserved = { "Selka Dunn" } })
    at = 1010
    Bridge.Stop()
    Bridge.Stop()
    local m = messages()
    assert.are.equal(2, #m)
    assert.are.equal(20, m[1].b.time)
    assert.are.equal("Soft reserved by Selka Dunn: they roll first", m[1].b.note)
    assert.are.equal(11, m[2].a)
    Bridge.Start({ id = 5, closes = 1030, reserved = {} })
    at = 1030
    Bridge.Stop()
    assert.are.equal(3, #sent)
  end)

  it("stops the roll before it, when that one is still open", function()
    Bridge.Start({ id = 5, closes = 1020, reserved = {} })
    Bridge.Start({ id = 5, closes = 1025, reserved = {} })
    local m = messages()
    assert.are.same({ 10, 11, 10 }, { m[1].a, m[2].a, m[3].a })
  end)

  it("sends a roll-off to the tied only, but not to the loot master", function()
    Bridge.Start({ id = 5, closes = 1020, reserved = {}, only = { "Wren Alder", "Selka Dunn", "Ravi Moss" } })
    local m = messages()
    assert.are.same({ "Selka Dunn", "Ravi Moss" }, { m[1].r, m[2].r })
    assert.are.equal(2, #m)
  end)

  it("sends nothing with Gargul on here, and says so once, or when turned off", function()
    loaded = true
    assert.is_false(Bridge.Ready())
    assert.is_false(Bridge.Ready())
    assert.are.equal(1, printed)
    loaded, setting = false, false
    assert.is_false(Bridge.Ready())
  end)

  local function fromGargul(message, sender, channel)
    for _, chunk in ipairs(ns.Gargul.Split(ns.Gargul.Pack(message, libs))) do
      receive("GargulComm2", chunk, channel or "RAID", sender or "Dornhelm-Ashby")
    end
  end
  local ROLL = { a = 10, b = { item = "item:22710", time = 15, SupportedRolls = MS_OS } }

  it("opens LOLA's window for a roll started in Gargul, and closes it when it stops", function()
    fromGargul(ROLL)
    assert.are.equal(22710, shown.id)
    assert.are.equal(1015, shown.closes)
    assert.are.equal("Dornhelm Ashby", shown.from)
    assert.are.equal(2, #shown.buttons)
    fromGargul({ a = 11 })
    assert.are.equal("Dornhelm Ashby", stopped)
  end)

  it("leaves it to Gargul when that is on too, and takes no roll by whisper or from itself", function()
    fromGargul(ROLL, "Wren-Alder")
    fromGargul(ROLL, nil, "WHISPER")
    loaded = true
    fromGargul(ROLL)
    loaded, setting = false, false
    fromGargul(ROLL)
    assert.is_nil(shown)
  end)

  it("still carries LOLA's own messages", function()
    local got
    ns.Comm.On("R", function(v, sender)
      got = { v.id, sender }
    end)
    ns.Comm.Send("R", { id = 7 }, "RAID")
    assert.are.equal("LeagueOfLootRaid", sent[1].prefix)
    receive("LeagueOfLootRaid", sent[1].text, "RAID", "Selka-Dunn")
    assert.are.same({ 7, "Selka Dunn" }, got)
  end)
end)
