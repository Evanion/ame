local load = require("spec.helpers.load")

describe("the list", function()
  local List
  local NOW = 1800000000

  before_each(function()
    List = load("Core/List.lua").List
  end)

  it("keys a player by name, leaving out our own realm", function()
    assert.equal("anna", List.Key("Anna", "Stormwind"))
    assert.equal("anna", List.Key(" Anna-Stormwind ", "Stormwind"))
    assert.equal("anna-ironforge", List.Key("Anna-Ironforge", "Stormwind"))
    assert.is_nil(List.Key("  ", "Stormwind"))
    assert.is_nil(List.Key(nil))
  end)

  it("adds, edits and removes", function()
    local list = List.New({}, "Stormwind")
    local e, key = list:Add("Bertil", "ninja looted the Onyxia bag", "Anna", NOW)
    assert.equal("bertil", key)
    assert.equal("Anna", e.by)
    assert.equal(1, list:Count())
    assert.is_truthy(list:Listed("bertil-Stormwind"))
    local _, why = list:Add("Bertil", "again", "Cecilia", NOW + 1)
    assert.equal("listed", why)
    _, why = list:Add("Anna", "me", "Anna", NOW)
    assert.equal("self", why)

    local edited = list:SetNote(key, "ninja looted twice", "Anna", NOW + 5)
    assert.equal("ninja looted twice", edited.note)
    assert.equal(NOW, edited.at)

    local gone = list:Remove(key, "Anna", NOW + 9)
    assert.is_true(gone.del)
    assert.equal(0, list:Count())
    assert.is_nil(list:Listed("Bertil"))
    assert.is_truthy(list:Get(key)) -- the tombstone stays
  end)

  it("gives a change of mine a later time than what it replaces", function()
    local list = List.New({}, "Stormwind")
    local _, key = list:Add("Bertil", "", "Anna", NOW)
    local gone = list:Remove(key, "Anna", NOW) -- the same second
    assert.equal(NOW + 1, gone.t)
  end)

  it("keeps the newest version, whatever order they arrive in", function()
    local add = { name = "Bertil", t = NOW, who = "Anna", at = NOW, by = "Anna", note = "a" }
    local del = { name = "Bertil", t = NOW + 10, who = "Anna", at = NOW, by = "Anna", note = "a", del = true }
    local one, two = List.New({}, "S"), List.New({}, "S")
    assert.equal("new", one:Merge(add, NOW + 20))
    assert.equal("new", one:Merge(del, NOW + 20))
    assert.equal("new", two:Merge(del, NOW + 20))
    assert.equal("old", two:Merge(add, NOW + 20)) -- an old copy cannot bring the player back
    assert.equal("same", two:Merge(del, NOW + 20))
    assert.same(one:Sums(), two:Sums())
    assert.equal(0, two:Count())
  end)

  it("breaks a tie the same way on both sides", function()
    local a = { name = "Bertil", t = NOW, who = "Anna", at = NOW, by = "Anna", note = "from Anna" }
    local b = { name = "Bertil", t = NOW, who = "Cecilia", at = NOW, by = "Cecilia", note = "from Cecilia" }
    local one, two = List.New({}, "S"), List.New({}, "S")
    one:Merge(a, NOW)
    one:Merge(b, NOW)
    two:Merge(b, NOW)
    two:Merge(a, NOW)
    assert.equal("from Cecilia", one:Get("bertil").note)
    assert.same(one:Sums(), two:Sums())
  end)

  it("refuses bad entries and times from the future", function()
    local list = List.New({}, "S")
    assert.equal("bad", list:Merge({ name = "", t = NOW, who = "Anna" }, NOW))
    assert.equal("bad", list:Merge({ name = "Bertil", t = NOW + 3600, who = "Anna" }, NOW))
    assert.equal("bad", list:Merge({ name = "Bertil", t = "x", who = "Anna" }, NOW))
    assert.equal("bad", list:Merge("nonsense", NOW))
    assert.equal(0, list:Count())
  end)

  it("cleans a note: one line, no separators, at most 100 bytes, whole characters", function()
    local note = List.Clean("spammer|r\nin trade " .. ("å"):rep(80), List.NOTE_MAX)
    assert.is_nil(note:find("[|\n]"))
    assert.is_true(#note <= 100)
    assert.is_true(note:byte(#note) < 128 or note:sub(-2) == "å")
  end)

  it("says who may change an entry", function()
    local old = { name = "Bertil", t = NOW, who = "Anna", at = NOW, by = "Anna", note = "a" }
    local function change(who, del, note)
      return { name = "Bertil", t = NOW + 1, who = who, at = NOW, by = "Anna", note = note or "a", del = del }
    end
    local function officer(name)
      return name == "Olof"
    end
    assert.is_true(List.Allowed(nil, change("David"), officer)) -- adding is anyone's
    assert.is_true(List.Allowed(old, change("Anna", true), officer)) -- the adder
    assert.is_true(List.Allowed(old, change("Olof", true), officer)) -- an officer
    assert.is_false(List.Allowed(old, change("David", true), officer))
    assert.is_false(List.Allowed(old, change("David", nil, "other"), officer))
    assert.is_true(List.Allowed(old, change("David", true), function() end)) -- the roster cannot say
    local gone = { name = "Bertil", t = NOW, who = "Anna", at = NOW, by = "Anna", note = "a", del = true }
    assert.is_true(List.Allowed(gone, change("David"), officer)) -- adding a removed player again
  end)

  it("drops removed entries after 180 days, and refuses them after that", function()
    local list = List.New({}, "S")
    local _, key = list:Add("Bertil", "", "Anna", NOW)
    local gone = list:Remove(key, "Anna", NOW + 1)
    list:Prune(NOW + 100 * 86400)
    assert.is_truthy(list:Get(key))
    list:Prune(NOW + 182 * 86400)
    assert.is_nil(list:Get(key))
    assert.equal("old", list:Merge(gone, NOW + 182 * 86400))
  end)

  it("a copy unsynced for longer than that keeps only what I added", function()
    local store = { seen = NOW }
    local list = List.New(store, "S")
    list:Add("Bertil", "", "Anna", NOW)
    list:Add("David", "", "Cecilia", NOW)
    assert.is_false(list:DropStale(NOW + 10 * 86400, "Anna"))
    assert.is_true(list:DropStale(NOW + 200 * 86400, "Anna"))
    assert.is_truthy(list:Listed("Bertil"))
    assert.is_nil(list:Listed("David"))
  end)

  it("lists newest first", function()
    local list = List.New({}, "S")
    list:Add("Bertil", "", "Anna", NOW)
    list:Add("David", "", "Anna", NOW + 5)
    local live = list:Live()
    assert.equal("david", live[1].key)
    assert.equal("bertil", live[2].key)
  end)
end)

describe("pasted lists", function()
  local List = require("spec.helpers.load")("Core/List.lua").List

  it("reads a CSV file, with or without quotes and a title line", function()
    local rows, skipped =
      List.Parse('Player,Note\r\nSigge,Gold seller\r\n"Dag Jr","Ninja loot, ""twice"""\r\n\r\nMalva\r\n')
    assert.same({
      { name = "Sigge", note = "Gold seller" },
      { name = "Dag Jr", note = 'Ninja loot, "twice"' },
      { name = "Malva", note = "" },
    }, rows)
    assert.equal(0, skipped)
  end)

  it("reads what Discord and spreadsheets give: bullets, numbers, bold, tabs, dashes, colons", function()
    local rows = List.Parse(
      "- **Sigge** - gold seller\n2. Dag Jr: ninja loot\nMalva\tundercuts\n* `Ylva-Ironforge`; pulls extra packs\n"
    )
    assert.same({
      { name = "Sigge", note = "gold seller" },
      { name = "Dag Jr", note = "ninja loot" },
      { name = "Malva", note = "undercuts" },
      { name = "Ylva-Ironforge", note = "pulls extra packs" },
    }, rows)
  end)

  it("leaves out a line that is not a player, and cuts a long note", function()
    local rows, skipped =
      List.Parse("This is the list of players our server has agreed to avoid\nSigge, " .. ("x"):rep(300))
    assert.equal(1, #rows)
    assert.equal(1, skipped)
    assert.equal(List.NOTE_MAX, #rows[1].note)
  end)
end)
