local load = require("spec.helpers.load")

describe("the messages", function()
  local List, P
  local NOW = 1800000000

  before_each(function()
    local ns = load("Core/List.lua", "Core/Protocol.lua")
    List, P = ns.List, ns.Protocol
  end)

  it("base 36 there and back", function()
    for _, n in ipairs({ 0, 1, 35, 36, NOW, 16777215 }) do
      assert.equal(n, P.From36(P.To36(n)))
    end
    assert.is_nil(P.From36("A!"))
  end)

  it("an entry there and back, live and removed", function()
    local e =
      { name = "Bertil", t = NOW + 7, who = "Olof", at = NOW, by = "Anna", note = "ninja: took the bag, 2 times" }
    local back = P.Decode(P.Entry(e))
    assert.equal("entry", back.type)
    assert.same(e, back.entry)
    e.del = true
    assert.is_true(P.Decode(P.Entry(e)).entry.del)
  end)

  it("the longest entry fits one message", function()
    local long = ("x"):rep(60)
    local text = P.Entry({ name = long, t = NOW, who = long, at = NOW, by = long, note = ("n"):rep(300), del = true })
    assert.is_true(#text <= P.MAX)
    assert.is_truthy(P.Decode(text))
  end)

  it("a manifest there and back", function()
    local list = List.New({}, "S")
    list:Add("Bertil", "", "Anna", NOW)
    local back = P.Decode(P.Manifest("0.1.0", list:Sums()))
    assert.equal("manifest", back.type)
    assert.equal("0.1.0", back.version)
    assert.same(list:Sums(), back.sums)
  end)

  it("an index is cut into pages that cover every key once", function()
    local index = {}
    for i = 1, 60 do
      index[i] = { key = ("player%02d-somerealm"):format(i), t = NOW + i, check = i }
    end
    local pages = P.Index(3, 12345, index)
    assert.is_true(#pages > 1)
    local seen, after = 0, ""
    for n, page in ipairs(pages) do
      assert.is_true(#page <= P.MAX)
      local msg = P.Decode(page)
      assert.equal("index", msg.type)
      assert.equal(3, msg.bucket)
      assert.equal(12345, msg.sum)
      assert.equal(after, msg.after)
      for key, item in pairs(msg.items) do
        seen = seen + 1
        assert.is_true(key > msg.after and (msg.upto == "" or key <= msg.upto))
        assert.is_true(item.t > NOW)
      end
      after = msg.upto
      assert.equal(n == #pages, msg.upto == "")
    end
    assert.equal(60, seen)
  end)

  it("an empty bucket is one page", function()
    local pages = P.Index(0, 0, {})
    assert.equal(1, #pages)
    local msg = P.Decode(pages[1])
    assert.equal("", msg.after)
    assert.equal("", msg.upto)
    assert.is_nil(next(msg.items))
  end)

  it("turns down what is not a message of ours", function()
    for _, text in ipairs({
      "",
      "hello",
      "2|E|+|1|1|a|b|c|d",
      "1|E|?|1|1|a|b|c|d",
      "1|E|+|1|1||b|c|d",
      "1|M|v|1,2",
      "1|I|zz|1|||",
      "1|I|1|1|||a:b",
      "1|X|1",
      ("x"):rep(300),
    }) do
      assert.is_nil(P.Decode(text), text)
    end
    assert.is_nil(P.Decode(nil))
  end)

  it("compares versions by number", function()
    assert.equal(1, P.CompareVersions("0.10.0", "0.9.3"))
    assert.equal(0, P.CompareVersions("1.0", "1.0.0"))
    assert.equal(-1, P.CompareVersions("0.1.0", "0.1.1"))
  end)
end)
