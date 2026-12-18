-- Asking for recipes (Core/RecipeAsk.lua): the message, the popup the asked player sees, and what Send does - read
-- an unread profession first (one a click), then whisper the recipes back.
local wow = require("spec.helpers.wow")
local addon = require("spec.helpers.addon")

describe("RecipeAsk", function()
  local env, ns, RA, sent, popups, unread, recorded

  before_each(function()
    env = wow.install()
    ns = addon.load({ "Core/Init.lua", "Core/Codec.lua", "Core/Sync.lua", "Core/Trust.lua", "Core/RecipeAsk.lua" })
    RA = ns.RecipeAsk
    sent, popups, unread, recorded = {}, {}, {}, 0
    ns.SyncService = {
      transport = {},
      AskRecipes = function(_, who)
        sent[#sent + 1] = { ask = who }
      end,
      SendRecipesTo = function(_, who)
        sent[#sent + 1] = { to = who }
        return 1
      end,
    }
    ns.Widgets = {
      Confirm = function(id, _, accept, onAccept, text)
        popups[#popups + 1] = { id = id, accept = accept, text = text, click = onAccept }
      end,
    }
    ns.Professions = {
      Unread = function()
        return unread
      end,
      RecordNext = function(self)
        recorded = recorded + 1
        table.remove(unread, 1)
        self.scanning = true
        return true
      end,
      ScanDone = function(self)
        self.scanning = nil
        local after = self.afterScan
        self.afterScan = nil
        if after then
          after()
        end
      end,
    }
    ns.GuildPage = {
      ProfessionName = function(line)
        return ({ [197] = "Tailoring", [333] = "Enchanting" })[line] or ""
      end,
    }
    ns.AME = { Say = function() end }
  end)

  after_each(function()
    env:restore()
  end)

  it("the ask travels as its own message", function()
    local m = ns.Sync.Decode(ns.Sync.EncodeAskRecipes("Forever|Horde"))
    assert.equals("askRecipes", m.type)
    assert.equals("Forever|Horde", m.shard)
  end)

  it("Ask whispers the player and remembers it for a while", function()
    assert.is_true(RA.Ask("Sela"))
    assert.same({ { ask = "Sela" } }, sent)
    assert.truthy(RA.AskedAt("Sela"))
    assert.is_nil(RA.AskedAt("Sela", env.now + RA.ASKED_FOR + 1))
  end)

  it("asked: the popup once in 10 minutes; Send whispers the recipes back", function()
    assert.is_true(RA.Incoming("Sela"))
    assert.equals(1, #popups)
    assert.equals("Send", popups[1].accept)
    assert.truthy(popups[1].text:find("Sela asks for your recipes", 1, true))
    assert.is_false(RA.Incoming("Sela")) -- again too soon: nothing
    assert.equals(1, #popups)
    popups[1].click()
    assert.same({ { to = "Sela" } }, sent)
  end)

  it("with professions unread, Send reads one a click and sends once it's read", function()
    unread = { 197, 333 }
    RA.Incoming("Sela")
    assert.equals("Read and send", popups[1].accept)
    assert.truthy(popups[1].text:find("your Tailoring yet", 1, true))
    popups[1].click()
    assert.equals(1, recorded)
    assert.same({}, sent) -- nothing until it's read
    ns.Professions:ScanDone()
    assert.same({ { to = "Sela" } }, sent)
    assert.equals(2, #popups) -- back for Enchanting
    assert.truthy(popups[2].text:find("your Enchanting yet", 1, true))
    popups[2].click()
    ns.Professions:ScanDone()
    assert.equals(2, #sent)
    assert.equals(2, #popups) -- all read: no more popups
  end)

  it("in combat the popup waits until after", function()
    _G.InCombatLockdown = function()
      return true
    end
    RA.Incoming("Sela")
    assert.equals(0, #popups)
    _G.InCombatLockdown = function()
      return false
    end
    env:fire("PLAYER_REGEN_ENABLED")
    assert.equals(1, #popups)
  end)
end)
