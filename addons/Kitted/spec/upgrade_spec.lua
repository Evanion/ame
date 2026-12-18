local load = require("spec.helpers.load")

local CORE = {
  "Core/Stats.lua",
  "Core/Raids.lua",
  "Core/Pawn.lua",
  "Core/Scales.lua",
  "Core/Items.lua",
  "Core/Procs.lua",
  "Core/Talents.lua",
  "Core/Gear.lua",
  "Core/Usable.lua",
  "Core/Recommend.lua",
  "Core/Specs.lua",
  "Core/Upgrade.lua",
  "Core/Lines.lua",
}

local function item(id, equipLoc, stats, extra)
  local out = { id = id, equipLoc = equipLoc, stats = stats or {} }
  for k, v in pairs(extra or {}) do
    out[k] = v
  end
  return out
end

local function plain(text)
  return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

describe("Specs", function()
  local ns = load(CORE)

  it("reads a set's spec from its name, before any tree, and a talent group's from its tree", function()
    assert.equals(4, ns.Specs.For("DRUID", nil, "Resto"))
    assert.equals(3, ns.Specs.For("DRUID", nil, "Tank"))
    assert.equals(3, ns.Specs.For("DRUID", 2, "Bear"))
    assert.equals(2, ns.Specs.For("DRUID", nil, "Cat"))
    assert.equals(4, ns.Specs.For("DRUID", 3, "My gear")) -- no word: the assigned tree
    assert.is_nil(ns.Specs.For("DRUID", nil, "Fishing"))
    assert.equals(2, ns.Specs.For("DRUID", nil, "Bear", 2)) -- the player's pick wins
    assert.equals(2, ns.Specs.For("DRUID", 2)) -- a talent group: Feral counts as cat
    assert.equals(11, ns.Specs.For("ROGUE", nil, "Fishing")) -- one spec: every set
  end)
end)

describe("Upgrade", function()
  local ns = load(CORE)
  local healer = { weights = { healing = 1 } }
  local tank = { weights = { stamina = 1 } }
  local resto = {
    name = "Resto",
    spec = 4,
    scale = healer,
    worn = true,
    gear = { [3] = item(1, "INVTYPE_SHOULDER", { healing = 20 }) },
  }
  local bear = {
    name = "Bear",
    spec = 3,
    scale = tank,
    gear = { [3] = item(2, "INVTYPE_SHOULDER", { stamina = 10 }) },
    away = { [3] = true },
  }

  it("compares with every set under its own scale, the best change first", function()
    local tankPiece = item(3, "INVTYPE_SHOULDER", { stamina = 19 })
    local rows = ns.Upgrade.Evaluate(tankPiece, { resto, bear })
    assert.equals("Bear", rows[1].context.name)
    assert.equals(9, rows[1].delta)
    assert.equals(90, rows[1].pct)
    assert.equals(-20, rows[2].delta)
    assert.is_true(ns.Upgrade.IsUpgrade(tankPiece, { resto, bear }))
  end)

  it("leaves out a set that already holds the item, and says nil for an item with no slot", function()
    assert.equals(1, #ns.Upgrade.Evaluate(resto.gear[3], { resto, bear }))
    assert.is_nil(ns.Upgrade.IsUpgrade(item(9, "INVTYPE_BAG"), { resto, bear }))
  end)

  it("writes the tooltip lines: head, each set's change, a bank note", function()
    local tankPiece = item(3, "INVTYPE_SHOULDER", { stamina = 19 })
    local rows = ns.Upgrade.Evaluate(tankPiece, { resto, bear })
    local lines = ns.Lines.Build(tankPiece, rows, {
      linkOf = function(it)
        return "[item " .. it.id .. "]"
      end,
    })
    local text = {}
    for _, line in ipairs(lines) do
      text[#text + 1] = plain(line.left) .. (line.right and (" | " .. line.right) or "")
    end
    assert.same({
      "Kitted · your equipment sets",
      "Set Bear: [item 2] | |A:bags-greenarrow:12:12|a +9.0 (90%)",
      "Its [item 2] is in your bank",
      "Set Resto: [item 1] | -20.0",
    }, text)
  end)

  it("shows one scale's score, and an empty off hand for a one-hander against a staff", function()
    local staff = item(1, "INVTYPE_2HWEAPON", { healing = 40 })
    local context = { name = "", spec = 4, scale = healer, worn = true, gear = { [16] = staff } }
    local dirk = item(2, "INVTYPE_WEAPON", { healing = 17 }, { effects = { { on = "proc", chance = 0.05 } } })
    local lines = ns.Lines.Build(dirk, ns.Upgrade.Evaluate(dirk, { context }), {
      linkOf = function(it)
        return "[item " .. it.id .. "]"
      end,
    })
    local text = {}
    for _, line in ipairs(lines) do
      text[#text + 1] = plain(line.left) .. (line.right and (" | " .. line.right) or "")
    end
    assert.same({
      "Kitted · Restoration",
      "Score | 17.0",
      "Wearing: [item 1] | -23.0",
      "With an empty off hand",
      "Its effect is not scored",
    }, text)
  end)

  it("puts an off hand against a two-hander with the best main hand owned, or says it needs one", function()
    local staff = item(1, "INVTYPE_2HWEAPON", { healing = 40 })
    local rose = item(2, "INVTYPE_HOLDABLE", { healing = 22 })
    local mace = item(3, "INVTYPE_WEAPON", { healing = 30 })
    local wand = item(4, "INVTYPE_WEAPONMAINHAND", { healing = 10 })
    local function show(mains)
      local context = { name = "Resto", spec = 4, scale = healer, gear = { [16] = staff }, mains = mains }
      local lines = ns.Lines.Build(rose, ns.Upgrade.Evaluate(rose, { context }), {
        linkOf = function(it)
          return "[item " .. it.id .. "]"
        end,
      })
      local text = {}
      for _, line in ipairs(lines) do
        text[#text + 1] = plain(line.left) .. (line.right and (" | " .. line.right) or "")
      end
      return text
    end
    assert.same({
      "Kitted · Restoration",
      "Score | 22.0",
      "Set Resto: [item 1] | " .. plain(ns.Lines.UP_MARK) .. " +12.0 (30%)",
      "With your [item 3] in the main hand",
    }, show({ wand, mace }))
    assert.same({
      "Kitted · Restoration",
      "Score | 22.0",
      "Set Resto: [item 1] | needs a main hand",
    }, show({}))
  end)
end)
