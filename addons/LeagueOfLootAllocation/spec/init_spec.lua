describe("Init", function()
  it("adds only its own slash command to the game's table", function()
    local game = { Other = true }
    _G.SlashCmdList = game
    local ns = {}
    assert(loadfile("Core/Init.lua"))("LOLA", ns)
    assert.equals(game, _G.SlashCmdList)
    assert.is_function(game.LOLA)
    assert.is_true(game.Other)
    assert.equals("/lola", _G.SLASH_LOLA1)
    assert.equals("LOLA", ns.name)
  end)
end)
