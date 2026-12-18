local game = require("spec.helpers.game")

local ROSTER = { { "Gunnar", 0 }, { "Olof", 1 }, { "Vera", 2 }, { "Anna", 3 }, { "Cecilia", 3 }, { "David", 3 } }

local function said(client, text)
  for _, line in ipairs(client.chat) do
    if line:find(text, 1, true) then
      return true
    end
  end
  return false
end

describe("two guild members", function()
  local anna, cecilia

  before_each(function()
    game.setup({ roster = ROSTER })
    anna = game.client("Anna")
    cecilia = game.client("Cecilia")
    game.advance(1)
  end)

  it("one adds a player with a note: the other has it, is told, and is spared that player", function()
    game.use(anna)
    assert.is_truthy(anna.ns.Guild:Add("Bertil", "ninja looted the Onyxia bag"))
    game.advance(2)

    game.use(cecilia)
    local e = cecilia.ns.Guild:List():Listed("Bertil")
    assert.equal("ninja looted the Onyxia bag", e.note)
    assert.equal("Anna", e.by)
    assert.is_true(said(cecilia, "NORA: Anna added Bertil: ninja looted the Onyxia bag"))

    assert.is_true(game.hidden("CHAT_MSG_WHISPER", "hi", "Bertil-Stormwind"))
    assert.is_true(game.hidden("CHAT_MSG_CHANNEL", "WTS", "Bertil"))
    assert.is_false(game.hidden("CHAT_MSG_WHISPER", "hi", "Vera-Stormwind"))
    assert.is_nil(cecilia.filters.CHAT_MSG_GUILD) -- guild, party and raid chat are never filtered
    assert.is_nil(cecilia.filters.CHAT_MSG_PARTY)

    game.fire("PARTY_INVITE_REQUEST", "Bertil")
    assert.equal(1, game.called("DeclineGroup"))
    assert.is_true(said(cecilia, "declined a group invite from Bertil (ninja looted the Onyxia bag)"))
    game.fire("TRADE_REQUEST", "Bertil")
    assert.equal(1, game.called("CancelTrade"))
    game.fire("DUEL_REQUESTED", "Bertil")
    assert.equal(1, game.called("CancelDuel"))
    game.fire("PARTY_INVITE_REQUEST", "Vera")
    assert.equal(1, game.called("DeclineGroup"))
  end)

  it("a removal and an edited note arrive too", function()
    game.use(anna)
    anna.ns.Guild:Add("Bertil", "ninja")
    game.advance(2)
    game.use(anna)
    anna.ns.Guild:SetNote("bertil", "ninja, twice")
    game.advance(2)
    game.use(cecilia)
    assert.equal("ninja, twice", cecilia.ns.Guild:List():Listed("Bertil").note)
    assert.is_true(said(cecilia, "Anna changed the note on Bertil: ninja, twice"))

    game.use(anna)
    anna.ns.Guild:Remove("bertil")
    game.advance(2)
    game.use(cecilia)
    assert.is_nil(cecilia.ns.Guild:List():Listed("Bertil"))
    assert.is_false(game.hidden("CHAT_MSG_WHISPER", "hi", "Bertil"))
    assert.is_true(said(cecilia, "Anna took Bertil off the list."))
  end)

  it("each setting switches its own kind of blocking off", function()
    game.use(anna)
    anna.ns.Guild:Add("Bertil", "ninja")
    anna.ns.db.settings.chat = false
    assert.is_false(game.hidden("CHAT_MSG_WHISPER", "hi", "Bertil"))
    anna.ns.db.settings.invites = false
    game.fire("PARTY_INVITE_REQUEST", "Bertil")
    assert.equal(0, game.called("DeclineGroup"))
    game.fire("TRADE_REQUEST", "Bertil")
    assert.equal(1, game.called("CancelTrade"))
  end)

  it("only the adder or an officer removes an entry or edits its note", function()
    game.use(anna)
    anna.ns.Guild:Add("Bertil", "ninja")
    game.advance(2)

    game.use(cecilia)
    assert.is_nil(cecilia.ns.Guild:Remove("bertil"))
    assert.is_nil(cecilia.ns.Guild:SetNote("bertil", "nice person"))
    assert.is_true(said(cecilia, "Only Anna, who added this, or an officer can change it."))
    game.advance(2)
    game.use(anna)
    assert.equal("ninja", anna.ns.Guild:List():Listed("Bertil").note)

    local olof = game.client("Olof")
    game.advance(120)
    game.use(olof)
    assert.is_truthy(olof.ns.Guild:Remove("bertil"))
    game.advance(2)
    game.use(anna)
    assert.is_nil(anna.ns.Guild:List():Listed("Bertil"))
  end)

  it("the guild information can make more ranks officers", function()
    game.info = "Raids on Thursdays\nNORA officers: 3\n"
    local vera = game.client("Vera") -- rank 2: the third from the top
    game.use(anna)
    anna.ns.Guild:Add("Bertil", "ninja")
    game.advance(120)
    game.use(vera)
    assert.is_true(vera.ns.Guild:IsOfficer("Vera"))
    assert.is_truthy(vera.ns.Guild:Remove("bertil"))
    assert.equal(3, vera.ns.Guild.ParseOfficers("x\n  blacklist Officers : 3 \ny"))
    assert.equal(4, vera.ns.Guild.ParseOfficers("nora Officers: 4"))
    assert.is_nil(vera.ns.Guild.ParseOfficers("NORA officers: many"))
    assert.is_nil(vera.ns.Guild.ParseOfficers("Raid officers: 3"))
    assert.is_nil(vera.ns.Guild.ParseOfficers(nil))
  end)

  it("an opt-out lifts an entry for that member only", function()
    game.use(anna)
    anna.ns.Guild:Add("Bertil", "ninja")
    game.advance(2)
    game.use(cecilia)
    cecilia.ns.Guild:OptOut("bertil", true)
    assert.is_false(game.hidden("CHAT_MSG_WHISPER", "hi", "Bertil"))
    game.advance(700) -- nothing of it is sent
    game.use(anna)
    assert.is_true(game.hidden("CHAT_MSG_WHISPER", "hi", "Bertil"))
  end)

  it("someone logging in later is given the list, and what was removed while they were away stays removed", function()
    game.use(anna)
    anna.ns.Guild:Add("Bertil", "ninja")
    anna.ns.Guild:Add("Erik", "scammer")
    game.advance(5)
    local saved = game.logout(cecilia)
    game.use(anna)
    anna.ns.Guild:Remove("erik")
    anna.ns.Guild:Add("Frida", "gold seller")
    game.advance(3600)

    local back = game.client("Cecilia", { db = saved })
    assert.is_truthy(back.ns.Guild:List():Listed("Erik")) -- her old copy
    game.advance(120)
    game.use(back)
    assert.is_nil(back.ns.Guild:List():Listed("Erik"))
    assert.is_truthy(back.ns.Guild:List():Listed("Frida"))
    game.use(anna)
    assert.is_nil(anna.ns.Guild:List():Listed("Erik"))

    local david = game.client("David") -- a fresh install
    game.advance(120)
    game.use(david)
    assert.equal(2, david.ns.Guild:List():Count())
  end)

  it("leaving the guild stops the list; the copy is kept and comes back on rejoining", function()
    game.use(anna)
    anna.ns.Guild:Add("Bertil", "ninja")
    game.advance(2)
    game.use(cecilia)
    cecilia.guild = nil
    game.fire("PLAYER_GUILD_UPDATE")
    assert.is_nil(cecilia.ns.Guild:List())
    assert.is_false(game.hidden("CHAT_MSG_WHISPER", "hi", "Bertil"))
    assert.is_nil(cecilia.ns.Guild:Add("Erik", "x"))
    local before = #game.wire
    game.advance(1300)
    for i = before + 1, #game.wire do
      assert.are_not.equal(cecilia, game.wire[i].sender)
    end

    game.use(cecilia)
    cecilia.guild = game.guild
    game.fire("PLAYER_GUILD_UPDATE")
    assert.is_true(game.hidden("CHAT_MSG_WHISPER", "hi", "Bertil"))
  end)

  it("a listed player in the group: the group is told why, once, by one of them", function()
    anna.ns.db.settings.tell = true
    cecilia.ns.db.settings.tell = true
    game.use(anna)
    anna.ns.Guild:Add("Bertil", "ninja looted the Onyxia bag")
    game.advance(2)
    game.group = { "Anna", "Cecilia", "Bertil", "Vera" }
    game.use(anna)
    game.fire("GROUP_ROSTER_UPDATE")
    game.use(cecilia)
    game.fire("GROUP_ROSTER_UPDATE")
    game.advance(10)
    assert.equal(1, #game.groupChat)
    assert.equal("PARTY", game.groupChat[1].channel)
    assert.equal(
      "[NORA] Bertil is on the blacklist of <Stormwind Trading Company>: ninja looted the Onyxia bag"
        .. " (added by Anna, "
        .. os.date("%Y-%m-%d", 1800000000)
        .. ")",
      game.groupChat[1].text
    )
    -- more roster updates do not repeat it
    game.use(anna)
    game.fire("GROUP_ROSTER_UPDATE")
    game.advance(10)
    assert.equal(1, #game.groupChat)
  end)

  it("the group is not told unless I turn that on: only I am warned", function()
    game.use(anna)
    assert.is_false(anna.ns.db.settings.tell)
    anna.ns.Guild:Add("Bertil", "ninja")
    game.group = { "Anna", "Bertil" }
    game.fire("GROUP_ROSTER_UPDATE")
    game.advance(10)
    assert.equal(0, #game.groupChat)
    assert.is_true(said(anna, "Bertil is in your group. ninja (Anna, "))
  end)

  it("the right-click menu adds one line, which opens the window with the name filled in", function()
    game.use(anna)
    local added = {}
    local root = {
      CreateDivider = function() end,
      CreateButton = function(_, label, fn)
        added[#added + 1] = { label = label, fn = fn }
      end,
    }
    anna.menus.MENU_UNIT_PLAYER(nil, root, { name = "Bertil", server = "Ironforge" })
    assert.equal("Add to guild blacklist", added[1].label)
    added[1].fn()
    assert.equal("Bertil-Ironforge", anna.ns.Window.draft.name)
    assert.is_true(anna.ns.Window.frame:IsShown())
    -- not for yourself, nor for someone already listed
    anna.menus.MENU_UNIT_PLAYER(nil, root, { name = "Anna" })
    anna.ns.Guild:Add("Bertil-Ironforge", "x")
    anna.menus.MENU_UNIT_PLAYER(nil, root, { name = "Bertil", server = "Ironforge" })
    assert.equal(1, #added)
  end)

  it("the commands add and remove", function()
    game.use(cecilia) -- the commands belong to the client loaded last
    SlashCmdList.NORA("add Bertil ninja looted")
    assert.equal("ninja looted", cecilia.ns.Guild:List():Listed("Bertil").note)
    SlashCmdList.NORA("add Bertil again")
    assert.is_true(said(cecilia, "Bertil is on the list already."))
    SlashCmdList.NORA('"Dag Jr" "ninja loot, no control"')
    local dag = cecilia.ns.Guild:List():Listed("dag jr")
    assert.equal("Dag Jr", dag.name)
    assert.equal("ninja loot, no control", dag.note)
    SlashCmdList.NORA("remove bertil")
    assert.is_nil(cecilia.ns.Guild:List():Listed("Bertil"))
    SlashCmdList.NORA("")
    assert.is_true(cecilia.ns.Window.frame:IsShown())
  end)
end)

describe("outside a guild", function()
  it("nothing is listed, sent or blocked", function()
    game.setup({ roster = ROSTER })
    local solo = game.client("Hilda", { guild = false })
    game.advance(1300)
    assert.is_nil(solo.ns.Guild:List())
    assert.is_nil(solo.ns.Guild:Add("Bertil", "x"))
    assert.is_true(said(solo, "You are not in a guild."))
    assert.equal(0, #game.wire)
    assert.is_false(game.hidden("CHAT_MSG_WHISPER", "hi", "Bertil"))
  end)
end)

describe("the tab in the Guild & Communities window", function()
  local anna, frame, hooks, tabs

  -- the game's window, as far as the tab touches it: five side tabs, the communities list, two hooks
  local function communities(guildShown)
    local f = CreateFrame("Frame")
    f.CommunitiesList = CreateFrame("Frame")
    tabs = {}
    for _, key in ipairs({ "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }) do
      local tab = CreateFrame("CheckButton")
      tab.SetChecked = function(self, on)
        self.checked = on
      end
      f[key] = tab
      tabs[key] = tab
    end
    f.GuildInfoTab.shown = guildShown
    f.GuildPreferredPlaySettingsTab.shown = false
    f.UpdateCommunitiesTabs = function() end
    return f
  end

  before_each(function()
    game.setup({ roster = ROSTER })
    hooks = {}
    _G.hooksecurefunc = function(_, name, fn)
      hooks[name] = fn
    end
    game.use({ listeners = {}, timers = {}, chat = {}, calls = {}, filters = {}, menus = {}, prefixes = {} })
    frame = communities(true)
    _G.CommunitiesFrame = frame
    anna = game.client("Anna")
    anna.ns.GuildTab.tab.SetChecked = function(self, on)
      self.checked = on
    end
  end)

  after_each(function()
    _G.CommunitiesFrame, _G.hooksecurefunc = nil, nil
  end)

  it("sits under the game's tabs while the guild is shown, and opens the list inside the window", function()
    local T = anna.ns.GuildTab
    assert.is_true(T.tab:IsShown())
    assert.equal("NORA", T.tab.tooltip)
    anna.ns.Guild:Add("Bertil", "ninja")
    T.tab.scripts.OnClick(T.tab)
    assert.is_true(T.panel:IsShown())
    assert.is_true(T.tab.checked)
    assert.is_false(tabs.ChatTab.checked)
    assert.is_true(T.host.embedded)
    -- the same list, without a title bar of its own
    local tree = T.host.renderer.tree
    assert.is_nil(anna.ns.Layout.Find(tree, "title"))
    assert.is_truthy(anna.ns.Layout.Find(tree, "row.bertil"))
    assert.same({}, anna.ns.Layout.Validate(tree))
  end)

  it("takes a two-word name in quotes on the command line", function()
    local W = anna.ns.Window
    assert.same({ "Bertil", "ninja looted" }, { W.ParseAdd("Bertil ninja looted") })
    assert.same({ "Bertil Jr", "ninja looted" }, { W.ParseAdd('"Bertil Jr" ninja looted') })
    assert.same({ "Bertil Jr", "ninja looted, no control" }, { W.ParseAdd('"Bertil Jr" "ninja looted, no control"') })
    assert.same({ "Bertil Jr", "" }, { W.ParseAdd('"Bertil Jr"') })
    assert.is_nil(W.ParseAdd(""))
    local List = anna.ns.List
    assert.equal("bertil jr", List.Key('"Bertil  Jr"', "Realm"))
    assert.equal("Bertil Jr", List.Display('"Bertil Jr"', "Realm"))
  end)

  it("draws its panel a layer above the game's window, so nothing of the window shows through", function()
    local T = anna.ns.GuildTab
    assert.equal("HIGH", T.Above("MEDIUM"))
    assert.equal("DIALOG", T.Above("HIGH"))
    assert.equal("DIALOG", T.Above("DIALOG"))
    assert.equal("HIGH", T.Above(nil))
  end)

  it("one of the game's tabs, or closing the window, puts it away", function()
    local T = anna.ns.GuildTab
    T.tab.scripts.OnClick(T.tab)
    tabs.RosterTab.scripts.OnClick(tabs.RosterTab)
    assert.is_false(T.panel:IsShown())
    assert.is_false(T.tab.checked)
    assert.is_true(tabs.RosterTab.checked)
    T.tab.scripts.OnClick(T.tab)
    frame.scripts.OnHide(frame)
    assert.is_false(T.panel:IsShown())
  end)

  it("is not there for another community, or outside a guild", function()
    local T = anna.ns.GuildTab
    T.tab.scripts.OnClick(T.tab)
    frame.GuildInfoTab.shown = false -- another community selected
    hooks.UpdateCommunitiesTabs()
    assert.is_false(T.tab:IsShown())
    assert.is_false(T.panel:IsShown())
    frame.GuildInfoTab.shown = true
    hooks.UpdateCommunitiesTabs()
    assert.is_true(T.tab:IsShown())
    anna.guild = nil
    game.fire("PLAYER_GUILD_UPDATE")
    assert.is_false(T.tab:IsShown())
  end)

  it("fits eight rows in the game's window, and every tab's content", function()
    local W = anna.ns.Window
    assert.equal(8, W.RowsFor(396))
    assert.equal(10, W.RowsFor(474 - 2 - 36))
    -- the body inside the game's window: 396 less the tabs, the status row and the pads
    local body = 396 - 28 - 26 - 20
    assert.is_true(176 + 10 + 2 + 20 + 16 + 4 * (6 + 16) <= body) -- settings: the checks, then the guild
    local guide = 2 + 20 + 3 * 6
    for _, section in ipairs(W.GUIDE) do
      guide = guide + 16 + (#section - 1) * 18
    end
    assert.is_true(guide <= body)
  end)
end)
