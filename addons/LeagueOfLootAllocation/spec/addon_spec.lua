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
