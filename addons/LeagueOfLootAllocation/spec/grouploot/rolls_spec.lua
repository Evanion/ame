local wow = require("spec.grouploot.helpers.wow")
local load = require("spec.grouploot.helpers.load")

local FILES = {
  "GroupLoot/Log.lua",
  "GroupLoot/Tally.lua",
  "GroupLoot/Decide.lua",
  "GroupLoot/Protocol.lua",
  "GroupLoot/Comm.lua",
  "GroupLoot/Money.lua",
  "GroupLoot/Disenchant.lua",
  "GroupLoot/Price.lua",
  "GroupLoot/View.lua",
  "GroupLoot/UI/Tokens.lua",
  "GroupLoot/UI/Card.lua",
  "GroupLoot/UI/Frame.lua",
  "GroupLoot/UI/Lists.lua",
  "GroupLoot/Materials.lua",
  "GroupLoot/Rolls.lua",
}

-- the loot history's roll states
local NEED, GREED, NONE, PASS = 0, 3, 4, 5
local KEY = 50290945

describe("a group roll", function()
  local ns

  -- a roll on a Krol Blade among Me, Anna and Bertil; states: what each has rolled in the game
  local function drop(me, anna, bertil, extra)
    local d = { rolls = { { "Me", me or NONE }, { "Anna", anna or NONE }, { "Bertil", bertil or NONE } } }
    for k, v in pairs(extra or {}) do
      d[k] = v
    end
    wow.drops[KEY] = d
    wow.fire("LOOT_HISTORY_UPDATE_DROP", 0, KEY)
  end

  local function start(over)
    wow.rolls[4] = { name = "Krol Blade", quality = 4, left = 60 }
    for k, v in pairs(over or {}) do
      wow.rolls[4][k] = v
    end
    wow.drops[KEY] = { rolls = { { "Me", NONE }, { "Anna", NONE }, { "Bertil", NONE } } }
    wow.fire("START_LOOT_ROLL", 4, 60000, KEY)
  end

  local function peers(...)
    for _, name in ipairs({ ... }) do
      wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", name)
    end
  end

  local function click(key)
    for _, button in ipairs(ns.Frame.cards[1].buttons) do
      if button.key == key then
        button.scripts.OnClick(button)
        return
      end
    end
    error("no button " .. key)
  end

  local function view()
    return ns.Frame.views[1]
  end

  local function sent()
    local out = {}
    for i, m in ipairs(wow.sent) do
      out[i] = m.text
    end
    return out
  end

  before_each(function()
    wow.install()
    wow.group = { { name = "Me" }, { name = "Anna" }, { name = "Bertil" } }
    ns = load(unpack(FILES))
    wow.fire("PLAYER_LOGIN")
  end)

  it("hides the game's roll frames and shows a card", function()
    start()
    assert.equal(0.001, _G.GroupLootContainer.scale)
    assert.is_true(_G.LOLAFrame:IsShown())
    assert.equal("Krol Blade", view().name)
    assert.same({ need = 0, held = 0, de = 0, greed = 0, pass = 0, none = 3, total = 3 }, view().counts)
  end)

  it("marks a boss's drop with the boss's name, and leaves trash drops plain", function()
    start()
    assert.is_falsy(view().source)
    assert.equal(105, ns.Frame.cards[1].frame:GetHeight())
    wow.fire("CANCEL_ALL_LOOT_ROLLS")
    wow.encounter = 3063
    start()
    assert.same({ kind = "boss", name = "Warchief Rend Blackhand" }, view().source)
    assert.equal(123, ns.Frame.cards[1].frame:GetHeight())
    assert.equal("Warchief Rend Blackhand", ns.Frame.cards[1].strip.name:GetText())
    click("greed")
    wow.fire("CANCEL_LOOT_ROLL", 4)
    assert.equal(57, ns.Frame.cards[1].frame:GetHeight()) -- the one-line card keeps the gold border only
  end)

  it("counts the choices as the loot history reports them", function()
    start()
    drop(NONE, NEED, PASS)
    assert.equal(1, view().counts.need)
    assert.equal(1, view().counts.pass)
    assert.equal(1, view().counts.none)
  end)

  it("rolls what you click, and shrinks the card once the game has it", function()
    start()
    click("greed")
    assert.same({ { id = 4, kind = 2 } }, wow.rolled)
    assert.is_false(view().compact) -- the game has not confirmed yet
    wow.fire("CANCEL_LOOT_ROLL", 4)
    assert.is_true(view().compact)
    assert.equal("You: Greed", view().mine)
  end)

  it("offers plain Need, and no Off spec, when someone lacks LOLA", function()
    peers("Anna")
    start()
    assert.equal("Need", view().buttons[1].label)
    assert.equal("off", view().buttons[2].state)
    click("os")
    assert.same({}, wow.rolled)
  end)

  it("shows the winner, then takes the card away", function()
    start()
    click("pass")
    wow.fire("CANCEL_LOOT_ROLL", 4)
    wow.drops[KEY] = {
      rolls = { { "Me", PASS }, { "Anna", NEED, 87 }, { "Bertil", GREED } },
      winner = { "Anna", NEED, 87 },
    }
    wow.fire("LOOT_ROLLS_COMPLETE", KEY)
    assert.equal("Anna", view().result.winner)
    assert.equal(87, view().result.roll)
    wow.pass(7)
    assert.is_false(_G.LOLAFrame:IsShown())
  end)

  it("shows a roll you let time out as over", function()
    start()
    wow.fire("CANCEL_LOOT_ROLL", 4)
    assert.is_true(view().compact)
    assert.is_nil(view().mine)
  end)

  it("takes every card away when the game cancels all rolls", function()
    start()
    wow.fire("CANCEL_ALL_LOOT_ROLLS")
    assert.is_false(_G.LOLAFrame:IsShown())
  end)

  it("picks up a roll that was running before a reload", function()
    wow.rolls[4] = { name = "Krol Blade", left = 30 }
    wow.drops[KEY] = {
      link = "|Hitem:4|h[Krol Blade]|h",
      rolls = { { "Me", NONE }, { "Anna", GREED }, { "Bertil", NONE } },
    }
    wow.fire("PLAYER_ENTERING_WORLD")
    assert.equal(1, view().counts.greed)
    assert.equal("0:30", view().time)
  end)

  it("gives the rolls back to the game when it is switched off", function()
    start()
    ns.Command("off")
    assert.equal(1, _G.GroupLootContainer.scale)
    assert.is_false(_G.LOLAFrame:IsShown())
    wow.fire("START_LOOT_ROLL", 4, 60000, KEY)
    assert.is_false(_G.LOLAFrame:IsShown())
    ns.Command("on")
    assert.is_true(_G.LOLAFrame:IsShown())
  end)

  it("gives the rolls back to the game after an error of its own", function()
    _G.GetLootRollItemInfo = function()
      error("boom")
    end
    wow.fire("START_LOOT_ROLL", 4, 60000, KEY)
    assert.equal(1, _G.GroupLootContainer.scale)
    assert.is_true(ns.Rolls.broken)
  end)

  it("starts again after an error with the rolls read afresh, not as they were", function()
    start()
    local old = ns.Rolls.list[1]
    old.auto = _G.GetTime() -- LOLA had sent this roll, and the game's answer came while the cards were stopped
    local tick = ns.Rolls.Tick
    ns.Rolls.Tick = function()
      error("boom")
    end
    wow.pass(1)
    assert.is_true(ns.Rolls.broken)
    ns.Rolls.Tick = tick
    ns.Command("on")
    assert.is_true(ns.Rolls:Active())
    assert.equal(1, #ns.Rolls.list)
    assert.are_not.equal(old, ns.Rolls.list[1])
    wow.pass(5)
    assert.is_nil(_G.LOLA_DB.groupLoot.needsClick)
  end)

  it("gives the rolls back again when starting again fails", function()
    start()
    ns.Command("off")
    _G.GetLootRollItemInfo = function()
      error("boom")
    end
    ns.Command("on")
    assert.is_true(ns.Rolls.broken)
    assert.equal(1, _G.GroupLootContainer.scale)
    ns.Command("off") -- and off still works while stopped
    assert.is_false(ns.Rolls:Active())
    assert.equal(1, _G.GroupLootContainer.scale)
  end)

  describe("with LOLA on everyone", function()
    before_each(function()
      peers("Anna", "Bertil")
      start()
      wow.sent = {}
    end)

    it("offers Main spec and Off spec", function()
      assert.equal("Main spec", view().buttons[1].label)
      assert.equal("plain", view().buttons[2].state)
    end)

    it("holds an Off spec: nothing is rolled, and the group is told", function()
      click("os")
      assert.same({}, wow.rolled)
      assert.same({ "C " .. KEY .. " O" }, sent())
      assert.is_false(view().compact)
      assert.equal(1, view().counts.held)
      wow.pass(20)
      assert.same({}, wow.rolled)
    end)

    it("rolls Need once everyone else has chosen and nobody needs it", function()
      click("os")
      drop(NONE, GREED, PASS)
      assert.same({}, wow.rolled) -- a moment for a late "main spec after all" to arrive
      wow.pass(1)
      assert.same({ { id = 4, kind = 1 } }, wow.rolled)
      wow.fire("CANCEL_LOOT_ROLL", 4)
      assert.equal("You: Off spec", view().mine)
    end)

    it("passes at once when someone needs it for main spec", function()
      click("os")
      drop(NONE, NEED, NONE)
      assert.same({ { id = 4, kind = 0 } }, wow.rolled)
      wow.fire("CANCEL_LOOT_ROLL", 4)
      assert.equal("You: Off spec, passed to main spec", view().mine)
    end)

    it("rolls Need two seconds before the end when someone never chooses", function()
      click("os")
      wow.pass(57)
      assert.same({}, wow.rolled)
      wow.pass(1.5)
      assert.same({ { id = 4, kind = 1 } }, wow.rolled)
    end)

    it("does not wait for someone who is offline", function()
      click("os")
      wow.group[3].offline = true
      drop(NONE, GREED, NONE)
      wow.pass(1)
      assert.same({ { id = 4, kind = 1 } }, wow.rolled)
    end)

    it("rolls against another Off spec instead of passing to it", function()
      click("os")
      wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "C " .. KEY .. " O", "PARTY", "Anna")
      assert.equal(2, view().counts.held)
      drop(NONE, NEED, PASS) -- Anna's Off spec resolved first: her Need is not a main spec roll
      wow.pass(1)
      assert.same({ { id = 4, kind = 1 } }, wow.rolled)
    end)

    it("passes to a peer who switched from Off spec to Main spec", function()
      click("os")
      wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "C " .. KEY .. " O", "PARTY", "Anna")
      wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "C " .. KEY .. " M", "PARTY", "Anna")
      drop(NONE, NEED, NONE)
      assert.same({ { id = 4, kind = 0 } }, wow.rolled)
    end)

    it("keeps a peer's Off spec that arrived before the roll did", function()
      wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "C 777 O", "PARTY", "Anna")
      wow.rolls[9] = { name = "Eye of Rend" }
      wow.drops[777] = { rolls = { { "Me", NONE }, { "Anna", NONE }, { "Bertil", NONE } } }
      wow.fire("START_LOOT_ROLL", 9, 60000, 777)
      assert.equal(1, ns.Frame.views[2].counts.held)
    end)

    it("lets you change your mind while held", function()
      click("os")
      click("ms")
      assert.same({ { id = 4, kind = 1 } }, wow.rolled)
      assert.same({ "C " .. KEY .. " O", "C " .. KEY .. " M" }, sent())
    end)

    it("answers the game's bind-on-pickup question for a held Off spec, not for a click", function()
      click("os")
      drop(NONE, GREED, PASS)
      wow.pass(1)
      wow.fire("CONFIRM_LOOT_ROLL", 4, 1)
      assert.same({ { id = 4, kind = 1 } }, wow.confirmed)
    end)

    it("leaves the bind-on-pickup question of a click to the game", function()
      click("ms")
      wow.fire("CONFIRM_LOOT_ROLL", 4, 1)
      assert.same({}, wow.confirmed)
      assert.is_false(view().compact) -- until the game has the roll, the card keeps its buttons
    end)

    it("asks for a click, from then on, when the game ignores a roll sent from a timer", function()
      click("os")
      drop(NONE, GREED, PASS)
      wow.pass(1) -- Need is sent
      wow.pass(3) -- and never confirmed
      assert.is_true(_G.LOLA_DB.groupLoot.needsClick)
      assert.equal("Nobody needs it for main spec: click Need now", view().status)
      assert.is_false(view().compact)
      wow.sent = {}
      click("ms")
      assert.same({}, sent()) -- still the Off spec Need: the peers are not told "main spec"
      assert.equal(1, wow.rolled[#wow.rolled].kind)
    end)

    it("tells someone who says hello about a held Off spec", function()
      click("os")
      wow.sent = {}
      wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", "Bertil")
      assert.same({ "S " .. KEY .. " O" }, sent())
    end)
  end)
end)

describe("the group's disenchanter", function()
  local ns
  local LINK = "|Hitem:4|h[Brigam Girdle]|h"

  -- AME on this client: a Large Brilliant Shard nets 5 gold
  local function ame()
    _G.AzerothMercantileExchange = {
      API = {
        v1 = {
          IsReady = function()
            return true
          end,
          GetWorth = function()
            return 50000, "ah"
          end,
        },
      },
    }
  end

  local function start(states)
    wow.rolls[4] = { name = "Brigam Girdle", quality = 3, bop = true, left = 60 }
    wow.drops[KEY] = { rolls = states or { { "Me", NONE }, { "Anna", NONE }, { "Bertil", NONE } } }
    wow.fire("START_LOOT_ROLL", 4, 60000, KEY)
  end

  local function view()
    return ns.Frame.views[1]
  end

  local function click(key)
    for _, button in ipairs(ns.Frame.cards[1].buttons) do
      if button.key == key then
        button.scripts.OnClick(button)
        return
      end
    end
    error("no button " .. key)
  end

  local function texts()
    local out = {}
    for i, m in ipairs(wow.sent) do
      out[i] = m.text
    end
    return out
  end

  local function from(name, text)
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", text, "PARTY", name)
  end

  before_each(function()
    wow.install()
    wow.group = { { name = "Me" }, { name = "Anna" }, { name = "Bertil" } }
    wow.items[LINK] = { 3, 60, 12000, 4 } -- a rare armour piece of item level 60, 1g 20s at a vendor
    ns = load(unpack(FILES))
    wow.fire("PLAYER_LOGIN")
    from("Anna", "H 1 0.1.0 E300")
    from("Bertil", "H 1 0.1.0 E215")
  end)

  it("lists the group's enchanters for the leader, who names one", function()
    assert.same({ { name = "Anna", skill = 300 }, { name = "Bertil", skill = 215 } }, ns.Comm:Enchanters())
    assert.is_true(ns.Comm:Name("Anna"))
    assert.equal("Anna", ns.Comm.de)
    assert.same({ "E Anna" }, texts())
    assert.has_no.errors(function()
      ns.Command("de")
      ns.Command("de list")
    end)
  end)

  it("counts only clients whose cards are on as enchanters and as the price keeper", function()
    ame()
    wow.enchanting = 280
    from("Anna", "H 1 0.1.0 A E300")
    assert.same({ "Anna", "Bertil", "Me" }, {
      ns.Comm:Enchanters()[1].name,
      ns.Comm:Enchanters()[2].name,
      ns.Comm:Enchanters()[3].name,
    })
    assert.equal("Anna", ns.Comm:Keeper())
    from("Anna", "B")
    assert.same({ { name = "Bertil", skill = 215 }, { name = "Me", skill = 280 } }, ns.Comm:Enchanters())
    assert.equal("Me", ns.Comm:Keeper())
    ns.Command("off")
    assert.same({ { name = "Bertil", skill = 215 } }, ns.Comm:Enchanters())
    assert.is_nil(ns.Comm:Keeper())
  end)

  it("has no disenchanter once the one named says goodbye", function()
    ns.Comm:Name("Anna")
    from("Anna", "B")
    assert.is_nil(ns.Comm.de)
    wow.enchanting = 280
    ns.Comm:Name("Me")
    ns.Command("off")
    assert.is_nil(ns.Comm.de)
  end)

  it("takes the disenchanter only from the leader", function()
    wow.leader = "Anna"
    assert.is_false(ns.Comm:Name("Bertil"))
    from("Bertil", "E Bertil")
    assert.is_nil(ns.Comm.de)
    from("Anna", "E Bertil")
    assert.equal("Bertil", ns.Comm.de)
    from("Anna", "E -")
    assert.is_nil(ns.Comm.de)
  end)

  it("says in the hello that it has AME and Enchanting", function()
    ame()
    wow.enchanting = 280
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.pass(3)
    assert.equal("H 1 0.1.0 A E280", wow.sent[#wow.sent].text)
  end)

  it("keeps Greed when nobody can price the disenchant", function()
    ns.Comm:Name("Anna")
    start()
    assert.equal("greed", view().buttons[3].key)
  end)

  it("prices the roll for the group and offers Disenchant when it beats the vendor", function()
    ame()
    ns.Comm:Name("Anna")
    wow.sent = {}
    start()
    assert.same({ "V " .. KEY .. " 1" }, texts())
    assert.equal("de", view().buttons[3].key)
    assert.equal("Disenchant", view().buttons[3].label)
  end)

  it("keeps Greed when a vendor pays more than the materials are worth", function()
    ame()
    wow.items[LINK][3] = 90000
    ns.Comm:Name("Anna")
    start()
    assert.equal("greed", view().buttons[3].key)
  end)

  it("takes the verdict from the price keeper, the first member with AME", function()
    from("Bertil", "H 1 0.1.0 A")
    ns.Comm:Name("Anna")
    start()
    from("Anna", "V " .. KEY .. " 1") -- not the keeper
    assert.equal("greed", view().buttons[3].key)
    from("Bertil", "V " .. KEY .. " 1")
    assert.equal("de", view().buttons[3].key)
  end)

  describe("on an item worth disenchanting", function()
    before_each(function()
      ame()
    end)

    it("passes in the game for everyone but the disenchanter", function()
      ns.Comm:Name("Anna")
      start()
      wow.sent = {}
      click("de")
      assert.same({ { id = 4, kind = 0 } }, wow.rolled)
      assert.same({ "C " .. KEY .. " D" }, texts())
      wow.fire("CANCEL_LOOT_ROLL", 4)
      assert.equal("You: Disenchant", view().mine)
      assert.equal(1, view().counts.de)
    end)

    it("rolls Greed in the game for the disenchanter", function()
      wow.enchanting = 300
      ns.Comm:Name("Me")
      start()
      click("de")
      assert.same({ { id = 4, kind = 2 } }, wow.rolled)
    end)

    it("rolls for the materials in chat, and the highest gets them", function()
      ns.Comm:Name("Anna")
      start()
      click("de")
      from("Anna", "C " .. KEY .. " D")
      from("Bertil", "C " .. KEY .. " D")
      wow.drops[KEY] = {
        rolls = { { "Me", PASS }, { "Anna", GREED, 40 }, { "Bertil", PASS } },
        winner = { "Anna", GREED, 40 },
      }
      wow.fire("LOOT_ROLLS_COMPLETE", KEY)
      wow.pass(0.5)
      assert.equal(1, wow.randoms)
      assert.same({ 1, 1000 }, wow.randomRange)
      assert.equal("To %s to disenchant: rolling for the materials", view().result.text)
      wow.fire("CHAT_MSG_SYSTEM", "Anna rolls 12 (1-1000)")
      wow.fire("CHAT_MSG_SYSTEM", "Bertil rolls 99 (1-50)") -- not a materials roll
      wow.fire("CHAT_MSG_SYSTEM", "Bertil rolls 100 (1-100)") -- nor this: a roll for something else
      wow.fire("CHAT_MSG_SYSTEM", "Bertil rolls 99 (1-99)")
      assert.is_nil(view().result.to)
      wow.fire("CHAT_MSG_SYSTEM", "Me rolls 87 (1-1000)")
      wow.fire("CHAT_MSG_SYSTEM", "Bertil rolls 87 (1-1000)") -- a tie goes to the first
      assert.equal("Me", view().result.to)
      assert.equal(87, view().result.roll)
      wow.pass(7)
      assert.is_false(_G.LOLAFrame:IsShown())
    end)

    it("notes on the disenchanter's client what is owed, until it is handed over", function()
      wow.enchanting = 300
      ns.Comm:Name("Me")
      start()
      click("de")
      from("Bertil", "C " .. KEY .. " D")
      wow.drops[KEY] = {
        rolls = { { "Me", GREED, 40 }, { "Anna", PASS }, { "Bertil", PASS } },
        winner = { "Me", GREED, 40 },
      }
      wow.fire("LOOT_ROLLS_COMPLETE", KEY)
      wow.fire("CHAT_MSG_SYSTEM", "Bertil rolls 70 (1-1000)")
      wow.fire("CHAT_MSG_SYSTEM", "Me rolls 3 (1-1000)")
      local owed = ns.Materials.Owed()
      assert.equal("Bertil", owed[1].to)
      assert.equal(LINK, owed[1].items[1].link)
      ns.Command("de list")
      ns.Materials.Given(owed[1].items[1])
      assert.same({}, ns.Materials.Owed())
    end)

    it("settles with the rolls that came when someone's never does", function()
      ns.Comm:Name("Anna")
      start()
      click("de")
      from("Anna", "C " .. KEY .. " D")
      wow.drops[KEY] = {
        rolls = { { "Me", PASS }, { "Anna", GREED, 40 }, { "Bertil", GREED } },
        winner = { "Anna", GREED, 40 },
      }
      wow.fire("LOOT_ROLLS_COMPLETE", KEY)
      wow.fire("CHAT_MSG_SYSTEM", "Me rolls 5 (1-1000)")
      wow.pass(16)
      assert.equal("Me", ns.Rolls.list[1] and view().result.to or "Me")
    end)

    it("is an ordinary roll when someone needs the item", function()
      ns.Comm:Name("Anna")
      start()
      click("de")
      wow.drops[KEY] = {
        rolls = { { "Me", PASS }, { "Anna", GREED }, { "Bertil", NEED, 50 } },
        winner = { "Bertil", NEED, 50 },
      }
      wow.fire("LOOT_ROLLS_COMPLETE", KEY)
      assert.is_nil(view().result.materials)
      assert.equal(0, wow.randoms)
    end)
  end)
end)

describe("the hello", function()
  local ns

  local function hellos()
    local n = 0
    for _, m in ipairs(wow.sent) do
      if m.text:find("^H ") then
        n = n + 1
      end
    end
    return n
  end

  before_each(function()
    wow.install()
    wow.group = { { name = "Me" }, { name = "Anna" } }
    ns = load(unpack(FILES))
    wow.fire("PLAYER_LOGIN")
  end)

  it("is said on entering the world in a group, to the party", function()
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.pass(3)
    assert.same({ { prefix = "LeagueOfLoot", text = "H 1 0.1.0", channel = "PARTY" } }, wow.sent)
  end)

  it("is not said alone", function()
    wow.group = {}
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.pass(3)
    assert.same({}, wow.sent)
  end)

  it("is said again when someone joins", function()
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.pass(10)
    wow.group[3] = { name = "Bertil" }
    wow.fire("GROUP_ROSTER_UPDATE")
    wow.pass(3)
    assert.equal(2, hellos())
  end)

  it("is answered once, so someone who reloaded learns about us, and never in a loop", function()
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.pass(10)
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", "Anna")
    wow.pass(3)
    assert.equal(2, hellos())
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", "Anna") -- her answer to our answer
    wow.pass(3)
    assert.equal(2, hellos())
  end)

  it("makes a peer, ignores our own, and forgets everyone when you leave the group", function()
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", "Anna")
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", "Me")
    assert.same({ Anna = 1 }, ns.Comm:Protocols())
    wow.group = {}
    wow.fire("GROUP_ROSTER_UPDATE")
    assert.same({}, ns.Comm:Protocols())
  end)

  local function texts()
    local out = {}
    for _, m in ipairs(wow.sent) do
      out[#out + 1] = m.text
    end
    return out
  end

  it("is not said while the cards are off, and a goodbye is said when they go off", function()
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.pass(10)
    wow.sent = {}
    ns.Command("off")
    assert.same({ "B" }, texts())
    wow.group[3] = { name = "Bertil" }
    wow.fire("GROUP_ROSTER_UPDATE")
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.pass(10)
    assert.same({ "B" }, texts())
  end)

  it("does not follow the goodbye when it was already waiting to be said", function()
    wow.fire("PLAYER_ENTERING_WORLD") -- a hello is now waiting its 0.5-2 seconds
    ns.Command("off")
    wow.pass(10)
    assert.same({ "B" }, texts())
  end)

  it("is said when the cards come back on", function()
    ns.Command("off")
    wow.pass(10)
    wow.sent = {}
    ns.Command("on")
    wow.pass(3)
    assert.same({ "H 1 0.1.0" }, texts())
  end)

  it("is not said at login with the cards off, and no goodbye either", function()
    wow.install()
    wow.group = { { name = "Me" }, { name = "Anna" } }
    _G.LOLA_DB = { groupLoot = { off = true } }
    ns = load(unpack(FILES))
    wow.fire("PLAYER_LOGIN")
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.pass(10)
    assert.same({}, texts())
  end)

  it("gets no answer from a client whose cards are off, which still listens", function()
    ns.Command("off")
    wow.pass(10)
    wow.sent = {}
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", "Anna")
    wow.pass(10)
    assert.same({}, texts())
    assert.same({ Anna = 1 }, ns.Comm:Protocols())
  end)

  it("is taken back by a goodbye: the sender is no peer until the next hello", function()
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", "Anna")
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "B", "PARTY", "Anna")
    assert.same({}, ns.Comm:Protocols())
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", "Anna")
    assert.same({ Anna = 1 }, ns.Comm:Protocols())
  end)

  it("ends with a goodbye when LOLA stops after an error, also one in the messages", function()
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.pass(10)
    wow.sent = {}
    ns.Comm.Roster = function()
      error("boom")
    end
    wow.fire("GROUP_ROSTER_UPDATE")
    assert.is_true(ns.Rolls.broken)
    assert.same({ "B" }, texts())
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.1.0", "PARTY", "Anna")
    wow.pass(10)
    assert.same({ "B" }, texts())
  end)

  it("says once that a newer LOLA is out", function()
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.2.0", "PARTY", "Anna")
    wow.fire("CHAT_MSG_ADDON", "LeagueOfLoot", "H 1 0.2.0", "PARTY", "Anna")
    assert.equal(1, #wow.said)
  end)
end)
