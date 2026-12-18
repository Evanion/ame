local ns = require("spec.grouploot.helpers.load")("GroupLoot/Protocol.lua")
local Protocol = ns.Protocol

describe("Protocol messages", function()
  it("round-trips a hello", function()
    assert.same({ type = "hello", protocol = 1, version = "0.1.0" }, Protocol.Decode(Protocol.Hello("0.1.0")))
  end)

  it("round-trips every choice", function()
    for _, choice in ipairs({ "ms", "os", "greed", "pass" }) do
      assert.same({ type = "choice", roll = "12:3", choice = choice }, Protocol.Decode(Protocol.Choice("12:3", choice)))
    end
  end)

  it("round-trips a sync of several rolls", function()
    local text = Protocol.Sync({ { "12:3", "os" }, { "12:4", "greed" } })
    assert.equal("S 12:3 O 12:4 G", text)
    assert.same({
      type = "sync",
      choices = { { roll = "12:3", choice = "os" }, { roll = "12:4", choice = "greed" } },
    }, Protocol.Decode(text))
  end)

  it("has nothing to sync without rolls", function()
    assert.is_nil(Protocol.Sync({}))
  end)

  it("refuses an unknown choice", function()
    assert.has_error(function()
      Protocol.Choice("1", "need")
    end)
  end)

  it("ignores anything malformed", function()
    for _, text in ipairs({
      "",
      "H",
      "H x 1.0",
      "H 0 1.0",
      "H 1.5 1.0",
      "C 12 X",
      "C 12",
      "S 12",
      "S 12 O 13",
      "Z 1 2",
      "C 1 M extra",
      "S 1 O 2 Q",
    }) do
      assert.is_nil(Protocol.Decode(text), text)
    end
    assert.is_nil(Protocol.Decode(nil))
    assert.is_nil(Protocol.Decode(42))
  end)

  it("picks the group's channel", function()
    assert.equal("PARTY", Protocol.Channel(false, false))
    assert.equal("RAID", Protocol.Channel(true, false))
    assert.equal("INSTANCE_CHAT", Protocol.Channel(true, true))
  end)

  it("compares versions by number, not text", function()
    assert.equal(1, Protocol.CompareVersions("0.10.0", "0.9.5"))
    assert.equal(-1, Protocol.CompareVersions("0.1", "0.1.1"))
    assert.equal(0, Protocol.CompareVersions("1.0", "1.0.0"))
  end)
end)

describe("Protocol peers", function()
  it("remembers hellos and forgets who left the group", function()
    local peers = Protocol.NewPeers()
    peers:Hello("Anna", 1, "0.1.0")
    peers:Hello("Bertil", 2, "0.3.0")
    assert.same({ Anna = 1, Bertil = 2 }, peers:Protocols())
    peers:Keep({ Anna = true })
    assert.same({ Anna = 1 }, peers:Protocols())
  end)

  it("forgets someone who says goodbye", function()
    local peers = Protocol.NewPeers()
    peers:Hello("Anna", 1, "0.1.0")
    peers:Hello("Bertil", 1, "0.1.0")
    peers:Bye("Anna")
    assert.same({ Bertil = 1 }, peers:Protocols())
    assert.same({ type = "bye" }, Protocol.Decode(Protocol.Bye()))
    assert.is_nil(Protocol.Decode("B 1"))
  end)

  it("notices a newer LOLA in the group", function()
    local peers = Protocol.NewPeers()
    peers:Hello("Anna", 1, "0.1.0")
    assert.is_false(peers:Newer("0.1.0"))
    peers:Hello("Bertil", 1, "0.2.0")
    assert.is_true(peers:Newer("0.1.0"))
  end)
end)
