local load = require("spec.helpers.load")

describe("the Best in slot tab", function()
  local ns = load({
    "Core/UI/Tokens.lua",
    "Core/UI/Kit.lua",
    "Core/UI/Layout.lua",
    "Core/UI/Widgets.lua",
    "Core/UI/Parts.lua",
    "Core/UI/Bis.lua",
  })

  local function state(over)
    local s = {
      sets = { { key = "Resto", label = "Resto · Restoration" } },
      set = "Resto",
      setLabel = "Set: Resto · Restoration",
      loadouts = { { head = true, key = "head.kitted", label = "Kitted" }, { key = "kitted:raid", label = "Raid BiS" } },
      loadout = "kitted:raid",
      loadoutLabel = "Loadout: Raid BiS",
      mode = "loadout",
      slots = { [1] = { id = 100, source = "Stratholme", owned = true }, [16] = { id = 200, enchant = 5 } },
      modelSlots = { [1] = 100, [16] = 200 },
      choices = {},
      score = "Score 10.0",
    }
    for k, v in pairs(over or {}) do
      s[k] = v
    end
    return s
  end

  local function tree(s)
    return { id = "body", type = "column", children = ns.Bis.Tree(s) }
  end

  it("lays out every slot of the character screen, the model between", function()
    local t = tree(state())
    assert.same({}, ns.Layout.Validate(t))
    local doll = t.children[2].children
    assert.equals(8, #doll[1].children)
    assert.equals("model", doll[2].type)
    assert.equals(8, #doll[3].children)
    assert.is_true(doll[3].children[1].props.right)
  end)

  it("puts a slot's ranked list in place of the model, the weapons as one list", function()
    local choices = {}
    for i = 1, 20 do
      choices[i] = { ids = { i, i + 100 }, note = "Dire Maul", score = tostring(30 - i) }
    end
    local t = tree(state({ picked = 16, choices = choices, offset = 5, title = "Weapons", subtitle = "both hands" }))
    assert.same({}, ns.Layout.Validate(t))
    local doll = t.children[2].children
    assert.equals("pick", doll[2].id)
    local rows = {}
    for _, kid in ipairs(doll[2].children) do
      if kid.type == "choice" then
        rows[#rows + 1] = kid
      end
    end
    assert.equals(ns.Bis.ROWS, #rows)
    assert.equals(6, rows[1].props.rank)
    local weapons = t.children[3].children
    assert.is_true(weapons[1].props.picked) -- main hand and off hand are both marked
    assert.is_true(weapons[3].props.picked)
  end)

  it("offers no enchant slot on your own set's items", function()
    local t = tree(state({ mode = "mine" }))
    assert.is_nil(t.children[2].children[1].children[1].props.enchantable)
  end)
end)
