local load = require("spec.helpers.load")

describe("loadouts", function()
  local ns = load({ "Core/Loadouts.lua" })

  it("turns WoWSims' slot order into the game's inventory slots", function()
    local data = {
      loadouts = {
        ["druid/x/a"] = {
          spec = 2,
          name = "Cat",
          slots = { [4] = { id = 9, e = 1 }, [15] = { id = 7 }, [17] = { id = 5 } },
        },
        ["druid/x/b"] = { spec = 3, name = "Bear", slots = {} },
      },
    }
    local list = ns.Loadouts.WoWSims(2, data)
    assert.equals(1, #list)
    assert.same({ [15] = { id = 9, e = 1 }, [16] = { id = 7 }, [18] = { id = 5 } }, list[1].slots)
  end)
end)
