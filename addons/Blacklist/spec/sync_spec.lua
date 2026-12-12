local load = require("spec.helpers.load")

-- A guild of clients on one channel: what one sends, every other hears (unless the channel loses it) a moment
-- later. Time is simulated; timers run in order.
local function guild(names, opts)
  opts = opts or {}
  local ns = load("Core/List.lua", "Core/Protocol.lua", "Core/Sync.lua")
  local List, Sync = ns.List, ns.Sync
  local G = { now = 0, timers = {}, seq = 0, clients = {}, sent = 0, ns = ns, base = 1800000000 }
  local seed = opts.seed or 1
  local function random()
    seed = (seed * 1103515245 + 12345) % 2147483648
    return seed / 2147483648
  end
  G.random = random

  function G.after(seconds, fn)
    G.seq = G.seq + 1
    G.timers[#G.timers + 1] = { at = G.now + seconds, seq = G.seq, fn = fn }
  end

  function G.run(seconds)
    local stop = G.now + seconds
    while true do
      local best
      for i, t in ipairs(G.timers) do
        if
          t.at <= stop
          and (not best or t.at < G.timers[best].at or (t.at == G.timers[best].at and t.seq < G.timers[best].seq))
        then
          best = i
        end
      end
      if not best then
        break
      end
      local t = table.remove(G.timers, best)
      G.now = t.at
      t.fn()
    end
    G.now = stop
  end

  function G.clock()
    return G.base + math.floor(G.now)
  end

  function G.join(name, store)
    local c = { name = name, online = true, changes = {} }
    c.list = List.New(store or {}, "Stormwind")
    c.sync = Sync.New({
      list = function()
        return c.online and c.list or nil
      end,
      send = function(text)
        assert(#text <= 255, "message too long")
        G.sent = G.sent + 1
        for _, other in pairs(G.clients) do
          if other ~= c and other.online and random() >= (opts.loss or 0) then
            G.after(0.05 + random() * 0.2, function()
              if other.online then
                other.sync:OnMessage(text, name)
              end
            end)
          end
        end
        return true
      end,
      now = function()
        return G.now
      end,
      clock = G.clock,
      after = G.after,
      random = random,
      isMe = function(sender)
        return sender == name
      end,
      version = "0.1.0",
      allowed = function(old, e)
        return List.Allowed(old, e, function(who)
          return who == "Olof"
        end, "Stormwind")
      end,
      changed = function(key, e)
        c.changes[#c.changes + 1] = { key = key, entry = e }
      end,
    })
    G.clients[name] = c
    c.sync:Start()
    return c
  end

  function G.equal()
    local first
    for _, c in pairs(G.clients) do
      if c.online then
        local sums = table.concat(c.list:Sums(), ",")
        first = first or sums
        if sums ~= first then
          return false
        end
      end
    end
    return true
  end

  for _, name in ipairs(names) do
    G.join(name)
  end
  return G
end

describe("the sync", function()
  it("a new entry reaches everyone online at once", function()
    local G = guild({ "Anna", "Cecilia", "David" })
    local anna = G.clients.Anna
    local e = anna.list:Add("Bertil", "ninja looted", "Anna", G.clock())
    anna.sync:Changed(e)
    G.run(2)
    for _, name in ipairs({ "Cecilia", "David" }) do
      local got = G.clients[name].list:Listed("Bertil")
      assert.is_truthy(got, name)
      assert.equal("ninja looted", got.note)
      assert.equal("Anna", got.by)
      assert.equal(1, #G.clients[name].changes)
    end
    assert.equal(1, G.sent)
  end)

  it("a removal and an edit reach everyone too", function()
    local G = guild({ "Anna", "Cecilia" })
    local anna, cecilia = G.clients.Anna, G.clients.Cecilia
    local e, key = anna.list:Add("Bertil", "ninja", "Anna", G.clock())
    anna.sync:Changed(e)
    G.run(5)
    anna.sync:Changed(anna.list:SetNote(key, "ninja, twice", "Anna", G.clock()))
    G.run(5)
    assert.equal("ninja, twice", cecilia.list:Listed("Bertil").note)
    anna.sync:Changed(anna.list:Remove(key, "Anna", G.clock()))
    G.run(5)
    assert.is_nil(cecilia.list:Listed("Bertil"))
    assert.is_true(G.equal())
  end)

  it("someone who was offline catches up after logging in, removals included", function()
    local G = guild({ "Anna", "Cecilia" })
    local anna, cecilia = G.clients.Anna, G.clients.Cecilia
    for i = 1, 5 do
      anna.sync:Changed(anna.list:Add("Player" .. i, "note " .. i, "Anna", G.clock()))
    end
    G.run(30)
    assert.equal(5, cecilia.list:Count())
    -- Cecilia logs off; Anna removes one and adds another
    cecilia.online = false
    anna.sync:Changed(anna.list:Remove("player2", "Anna", G.clock()))
    anna.sync:Changed(anna.list:Add("Erik", "scammer", "Anna", G.clock()))
    G.run(3600)
    -- Cecilia is back with her old copy
    cecilia.online = true
    cecilia.sync = nil
    local back = G.join("Cecilia", cecilia.list.store)
    G.run(90)
    assert.is_nil(back.list:Listed("Player2"))
    assert.is_truthy(back.list:Listed("Erik"))
    assert.is_truthy(anna.list:Get("player2").del) -- and her old copy did not bring the player back
    assert.is_true(G.equal())
  end)

  it("a fresh install is given the whole list, by few more messages than entries", function()
    local G = guild({ "Anna", "Cecilia", "David", "Erik", "Frida" })
    local anna = G.clients.Anna
    for i = 1, 40 do
      anna.list:Add("Player" .. i, "note " .. i, "Anna", G.clock() - i)
    end
    for _, name in ipairs({ "Cecilia", "David", "Erik", "Frida" }) do
      for key, e in pairs(anna.list.entries) do
        G.clients[name].list.entries[key] = e
      end
    end
    G.run(120)
    assert.is_true(G.equal())
    local before = G.sent
    local new = G.join("Gustav")
    G.run(180)
    assert.equal(40, new.list:Count())
    assert.is_true(G.equal())
    -- 40 entries, an index per bucket from the newcomer and one from a holder, a few doubles: not 4 holders x 40
    assert.is_true(G.sent - before < 110, "sent " .. (G.sent - before))
  end)

  it("two clients that each hold something the other lacks end up with both", function()
    local G = guild({ "Anna", "Cecilia" })
    G.clients.Anna.list:Add("Bertil", "a", "Anna", G.clock())
    G.clients.Cecilia.list:Add("David", "c", "Cecilia", G.clock())
    G.run(120)
    assert.is_truthy(G.clients.Anna.list:Listed("David"))
    assert.is_truthy(G.clients.Cecilia.list:Listed("Bertil"))
    assert.is_true(G.equal())
  end)

  it("a change its author had no right to is refused on arrival", function()
    local G = guild({ "Anna", "Cecilia", "David", "Olof" })
    local anna, david, olof = G.clients.Anna, G.clients.David, G.clients.Olof
    anna.sync:Changed(anna.list:Add("Bertil", "ninja", "Anna", G.clock()))
    G.run(5)
    -- David (not the adder, not an officer) removes it on a client that let him
    david.sync:Changed(david.list:Remove("bertil", "David", G.clock()))
    G.run(5)
    assert.is_truthy(anna.list:Listed("Bertil"))
    assert.equal(1, anna.sync.stats.refused)
    -- Olof, an officer, may
    olof.sync:Changed(olof.list:Remove("bertil", "Olof", G.clock() + 2))
    G.run(5)
    assert.is_nil(anna.list:Listed("Bertil"))
  end)

  it("stays quiet when everyone already agrees", function()
    local G = guild({ "Anna", "Cecilia", "David", "Erik" })
    G.run(3 * 3600)
    -- manifests only, and about one per round, not one per client
    assert.is_true(G.sent <= 4 + 18 + 4, "sent " .. G.sent)
  end)

  it("sends nothing outside a guild", function()
    local G = guild({ "Anna", "Cecilia" })
    local anna = G.clients.Anna
    local e = anna.list:Add("Bertil", "", "Anna", G.clock())
    anna.online = false
    anna.sync:Changed(e)
    anna.sync:SyncNow()
    G.run(100)
    assert.equal(0, anna.sync.stats.sent)
  end)

  it("ends up equal over a channel that loses messages", function()
    for seed = 1, 40 do
      local names = { "Anna", "Cecilia", "David", "Erik", "Frida", "Gustav" }
      local G = guild(names, { loss = 0.3, seed = seed })
      for round = 1, 12 do
        local c = G.clients[names[1 + math.floor(G.random() * #names)]]
        local live = c.list:Live()
        local roll = G.random()
        local e
        if #live == 0 or roll < 0.6 then
          e = c.list:Add("Player" .. math.floor(G.random() * 30), "note " .. round, c.name, G.clock())
        elseif roll < 0.8 then
          e = c.list:Remove(live[1].key, c.name, G.clock())
        else
          e = c.list:SetNote(live[1].key, "edited " .. round, c.name, G.clock())
        end
        if e then
          c.sync:Changed(e)
        end
        G.run(G.random() * 120)
      end
      G.run(4 * 3600)
      assert.is_true(G.equal(), "seed " .. seed)
    end
  end)
end)
