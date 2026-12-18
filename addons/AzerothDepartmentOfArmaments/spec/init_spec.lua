describe("Init", function()
  it("adds only its own slash command to the game's table", function()
    local game = { Other = true }
    _G.SlashCmdList = game
    local ns = {}
    assert(loadfile("Core/Init.lua"))("ADA", ns)
    assert.equals(game, _G.SlashCmdList)
    assert.is_function(game.ADA)
    assert.is_true(game.Other)
    assert.equals("/ada", _G.SLASH_ADA1)
    assert.equals("ADA", ns.name)
  end)
end)
