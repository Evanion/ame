describe("Init", function()
  it("adds only its own slash command to the game's table", function()
    local game = { Other = true }
    _G.SlashCmdList = game
    local ns = {}
    assert(loadfile("Core/Init.lua"))("Kitted", ns)
    assert.equals(game, _G.SlashCmdList)
    assert.is_function(game.KITTED)
    assert.is_true(game.Other)
    assert.equals("/kitted", _G.SLASH_KITTED1)
    assert.equals("Kitted", ns.name)
  end)
end)
