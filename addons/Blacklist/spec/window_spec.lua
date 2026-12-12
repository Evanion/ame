local game = require("spec.helpers.game")

describe("the window", function()
  local anna, ns, Window
  local NOW = 1800000000

  before_each(function()
    game.setup({ roster = { { "Gunnar", 0 }, { "Olof", 1 }, { "Anna", 3 }, { "Cecilia", 3 } } })
    anna = game.client("Anna")
    ns, Window = anna.ns, anna.ns.Window
  end)

  local function input(over)
    local live = {
      { key = "bertil", entry = { name = "Bertil", note = "ninja looted", by = "Anna", at = NOW, t = NOW } },
      {
        key = "sigge",
        entry = { name = "Sigge", note = "gold seller", by = "Cecilia", at = NOW - 3 * 86400, t = NOW },
      },
      { key = "malva", entry = { name = "Malva", note = "undercuts", by = "Olof", at = NOW - 40 * 86400, t = NOW } },
    }
    local base = {
      live = live,
      guild = "Stormwind Trading Company",
      now = NOW,
      tab = "list",
      search = "",
      offset = 0,
      optedOut = function(key)
        return key == "malva"
      end,
      canChange = function(e)
        if e.by == "Anna" then
          return true
        end
        return false, "Only " .. e.by .. ", who added this, or an officer can change it."
      end,
      peers = 6,
      version = "0.1.0",
      settings = ns.DEFAULTS,
      officers = 2,
      officerRanks = "Guild Master, Officer",
    }
    for k, v in pairs(over or {}) do
      base[k] = v
    end
    return base
  end

  it("shows each entry with its note, who added it and when", function()
    local state = Window.Build(input())
    assert.equal(3, #state.rows)
    local r = state.rows[1]
    assert.equal("Bertil", r.name)
    assert.equal("ninja looted", r.note)
    assert.equal("Anna", r.by)
    assert.equal("Today", r.when)
    assert.is_true(r.mine)
    assert.equal("3 d ago", state.rows[2].when)
    assert.is_false(state.rows[2].mine)
    assert.equal("Only Cecilia, who added this, or an officer can change it.", state.rows[2].why)
    assert.equal(os.date("%Y-%m-%d", NOW - 40 * 86400), state.rows[3].when)
    assert.is_false(state.rows[3].ignore) -- opted out
    assert.is_truthy(state.left:find("players · 1 lifted for you", 1, true))
    assert.equal("6 guild members with Blacklist online", state.right)
    assert.is_nil(state.peersTip)
    local named = Window.Build(input({
      realm = "Stormwind",
      who = { { name = "Cecilia-Stormwind", version = "0.1.0" }, { name = "Olof" } },
    }))
    assert.is_truthy(named.peersTip:find("half hour:\nCecilia  ", 1, true))
    assert.is_truthy(named.peersTip:find("\nOlof$"))
  end)

  it("search narrows the list by player, note or adder", function()
    assert.equal(1, #Window.Build(input({ search = "GOLD" })).rows)
    assert.equal(1, #Window.Build(input({ search = "olof" })).rows)
    local none = Window.Build(input({ search = "zzz" }))
    assert.equal(0, #none.rows)
    assert.equal("No player or note matches.", none.empty)
  end)

  it("says so when the list is empty, and outside a guild", function()
    assert.equal("Nobody is on the list. Add a player above and say why.", Window.Build(input({ live = {} })).empty)
    local out = Window.Build(input({ live = false, guild = false }))
    assert.is_truthy(out.empty:find("You are not in a guild.", 1, true))
    assert.equal("No guild", out.left)
  end)

  it("only an entry I may change can be edited", function()
    assert.is_true(Window.Build(input({ editing = "bertil" })).rows[1].editing)
    assert.is_false(Window.Build(input({ editing = "sigge" })).rows[2].editing)
  end)

  it("scrolls ten rows at a time through a long list", function()
    local live = {}
    for i = 1, 25 do
      live[i] = { key = "p" .. i, entry = { name = "P" .. i, note = "", by = "Anna", at = NOW - i, t = NOW } }
    end
    local state = Window.Build(input({ live = live, offset = 99 }))
    assert.equal(10, #state.rows)
    assert.equal(15, state.offset)
    assert.equal("P25", state.rows[10].name)
  end)

  it("mentions a newer version a guild member runs", function()
    assert.is_truthy(Window.Build(input({ newest = "0.2.0" })).right:find("version 0.2.0 is out", 1, true))
    assert.is_nil(Window.Build(input({ newest = "0.1.0" })).right:find("is out", 1, true))
  end)

  it("every tab is a valid layout, in a guild and outside one", function()
    for _, tab in ipairs({ "list", "settings", "guide" }) do
      for _, over in ipairs({
        { tab = tab },
        { tab = tab, live = false, guild = false },
        { tab = tab, editing = "bertil" },
      }) do
        local tree = Window.Tree(Window.Build(input(over)))
        assert.same({}, ns.Layout.Validate(tree))
      end
    end
  end)

  it("a row I may not change has its buttons off, with the reason", function()
    local tree = Window.Tree(Window.Build(input()))
    local remove = ns.Layout.Find(tree, "row.sigge.remove")
    assert.is_true(remove.props.off)
    assert.equal("Only Cecilia, who added this, or an officer can change it.", remove.props.tip)
    assert.is_false(ns.Layout.Find(tree, "row.bertil.remove").props.off)
  end)

  it("the guide is short lists, one line each", function()
    for _, section in ipairs(Window.GUIDE) do
      assert.is_true(#section >= 3 and #section <= 5)
      for i = 2, #section do
        assert.is_true(#section[i] <= 90, section[i])
      end
    end
  end)

  it("imports the game's ignore list: who is not listed yet, minus the unticked, with one note", function()
    game.use(anna)
    local ignored = { "Bodil", "Alrik", "Anna", "Bertil", "Folke Jr" }
    _G.C_FriendList = {
      GetNumIgnores = function()
        return #ignored
      end,
      GetIgnoreName = function(i)
        return ignored[i]
      end,
    }
    ns.Guild:Add("Bertil", "ninja looted")
    Window:Show()
    local ctx = Window.ctx
    local function names()
      local out = {}
      for i, r in ipairs(Window.importing.rows) do
        out[i] = r.name
      end
      return out
    end
    ctx:Dispatch("import")
    assert.same({ "Alrik", "Bodil", "Folke Jr" }, names()) -- not me, not Bertil
    local state = Window.State()
    assert.same({}, ns.Layout.Validate(Window.Tree(state)))
    assert.equal("Add 3 players", state.import.go)
    ctx:Dispatch("importTick", { payload = "Bodil", checked = false })
    assert.equal("Add 2 players", Window.State().import.go)
    ctx:Dispatch("importNote", { text = "gold sellers" })
    ctx:Dispatch("importGo")
    assert.is_nil(Window.importing)
    local list = ns.Guild:List()
    assert.equal("gold sellers", list:Listed("Alrik").note)
    assert.equal("gold sellers", list:Listed("folke jr").note)
    assert.is_nil(list:Listed("Bodil"))
    ctx:Dispatch("import")
    assert.same({ "Bodil" }, names())
    ctx:Dispatch("importCancel")
    assert.is_nil(Window.importing)
    _G.C_FriendList = {
      GetNumIgnores = function()
        return 0
      end,
    }
    ctx:Dispatch("import")
    assert.is_truthy(Window.State().import.empty)
    ctx:Dispatch("tab", "guide")
    assert.is_nil(Window.importing)
    _G.C_FriendList = nil
  end)

  it("imports pasted lines, each with its own note", function()
    game.use(anna)
    ns.Guild:Add("Bertil", "ninja looted")
    Window:Show()
    local ctx = Window.ctx
    ctx:Dispatch("import")
    ctx:Dispatch("importSource", "paste")
    local state = Window.State()
    assert.equal("paste", state.import.stage)
    assert.same({}, ns.Layout.Validate(Window.Tree(state)))
    ctx:Dispatch(
      "importText",
      { text = 'Name,Reason\nSigge,Gold seller\n"Dag Jr","Ninja loot, no control"\nBertil,again\nMalva\n' }
    )
    ctx:Dispatch("importRead")
    state = Window.State()
    assert.equal("pick", state.import.stage)
    assert.equal("Add 3 players", state.import.go)
    assert.same({}, ns.Layout.Validate(Window.Tree(state)))
    ctx:Dispatch("importNote", { text = "from the server list" })
    ctx:Dispatch("importGo")
    local list = ns.Guild:List()
    assert.equal("Gold seller", list:Listed("Sigge").note)
    assert.equal("Ninja loot, no control", list:Listed("dag jr").note)
    assert.equal("from the server list", list:Listed("Malva").note)
    assert.equal("ninja looted", list:Listed("Bertil").note)
  end)

  it("draws, and its actions change the list", function()
    game.use(anna)
    Window:Show()
    local ctx = Window.ctx
    ctx:Dispatch("draftName", { text = "Bertil" })
    ctx:Dispatch("draftNote", { text = "ninja looted" })
    ctx:Dispatch("add")
    assert.equal("ninja looted", ns.Guild:List():Listed("Bertil").note)
    assert.equal("", Window.draft.name)
    ctx:Dispatch("ignore", { payload = "bertil", checked = false })
    assert.is_nil(ns.Guild:Blocked("Bertil"))
    ctx:Dispatch("ignore", { payload = "bertil", checked = true })
    assert.is_truthy(ns.Guild:Blocked("Bertil"))
    ctx:Dispatch("edit", "bertil")
    ctx:Dispatch("note", { payload = "bertil", text = "ninja looted twice", entered = true })
    assert.equal("ninja looted twice", ns.Guild:List():Listed("Bertil").note)
    ctx:Dispatch("setting", { payload = "chat", checked = false })
    assert.is_false(ns.db.settings.chat)
    for _, tab in ipairs({ "settings", "guide", "list" }) do
      ctx:Dispatch("tab", tab)
    end
    ctx:Dispatch("remove", "bertil")
    assert.is_nil(ns.Guild:List():Listed("Bertil"))
    ctx:Dispatch("close")
    assert.is_false(Window.frame:IsShown())
  end)
end)

-- the boards are written by scripts/design-boards.py: what the window says must be what the boards say
describe("the design boards", function()
  it("carry the window's texts word for word", function()
    game.setup({ roster = { { "Anna", 3 } } })
    local ns = game.client("Anna").ns
    local f = assert(io.open("scripts/design-boards.py", "r"))
    local boards = f:read("*a")
    f:close()
    local texts = {}
    for _, section in ipairs(ns.Window.GUIDE) do
      for _, line in ipairs(section) do
        texts[#texts + 1] = line
      end
    end
    local state = ns.Window.Build({
      live = {},
      guild = "Stormwind Trading Company",
      now = 1800000000,
      tab = "settings",
      optedOut = function() end,
      canChange = function()
        return true
      end,
      settings = ns.DEFAULTS,
    })
    ns.Layout.Each(ns.Window.Tree(state), function(item)
      if item.type == "check" and item.props.label then
        texts[#texts + 1] = item.props.label
      end
    end)
    state.tab = "list"
    ns.Layout.Each(ns.Window.Tree(state), function(item)
      if item.type == "field" and item.props.placeholder then
        texts[#texts + 1] = item.props.placeholder
      elseif item.id:find("^head%.") and item.props.text ~= "" then
        texts[#texts + 1] = item.props.text
      end
    end)
    local function gather(importing)
      local st = ns.Window.Build({
        live = {},
        guild = "Stormwind Trading Company",
        now = 1800000000,
        tab = "list",
        importing = importing,
        optedOut = function() end,
        canChange = function()
          return true
        end,
        settings = ns.DEFAULTS,
      })
      ns.Layout.Each(ns.Window.Tree(st), function(item)
        if item.type == "field" then
          texts[#texts + 1] = item.props.placeholder
        elseif item.type == "button" then
          texts[#texts + 1] = item.props.label
        elseif item.type == "tabs" then
          for _, t in ipairs(item.props.tabs) do
            texts[#texts + 1] = t.label
          end
        elseif item.id:find("^head%.") or item.id == "im.hint" then
          texts[#texts + 1] = item.props.text
        end
      end)
    end
    local rows = {}
    for _, name in ipairs({ "Alrik", "Bodil", "Dagny", "Folke", "Gerd", "Ivar", "Jorunn" }) do
      rows[#rows + 1] = { name = name, note = "" }
    end
    gather({ source = "ignores", stage = "pick", rows = rows, skip = { Folke = true } })
    gather({ source = "paste", stage = "paste", rows = {}, text = "x" })
    assert.is_true(#texts > 40)
    for _, text in ipairs(texts) do
      assert.is_truthy(boards:find(text, 1, true), "not on the boards: " .. text)
    end
  end)
end)
