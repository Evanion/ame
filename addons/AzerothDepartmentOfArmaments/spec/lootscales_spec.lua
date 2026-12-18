-- Loot scales: every spec has one, fixed, and its Pre-raid BiS to Raid BiS is worth 1000 points.
local load = require("spec.helpers.load")

local function loadData()
  _G.ADA_Data = {}
  local toc = assert(io.open("AzerothDepartmentOfArmaments_Data/AzerothDepartmentOfArmaments_Data.toc")):read("*a")
  for file in toc:gmatch("\n([%w_\\]+%.lua)") do
    assert(loadfile("AzerothDepartmentOfArmaments_Data/" .. file:gsub("\\", "/")))(
      "AzerothDepartmentOfArmaments_Data",
      {}
    )
  end
  return _G.ADA_Data
end

describe("LootScales", function()
  local D = loadData()
  local ns = load({
    "Core/Stats.lua",
    "Core/Raids.lua",
    "Core/Pawn.lua",
    "Core/Scales.lua",
    "Core/LootScales.lua",
    "Core/Items.lua",
    "Core/Procs.lua",
    "Core/Gear.lua",
    "Core/Usable.lua",
    "Core/Recommend.lua",
  })

  it("has a loot scale for every spec", function()
    for spec in pairs(ns.Scales.SPECS) do
      local scale = ns.LootScales.For(spec, nil, D)
      assert.is_table(scale, "spec " .. spec)
      assert.equals(ns.LootScales.VERSION, scale.loot)
    end
  end)

  it("makes Pre-raid BiS to Raid BiS worth 1000 points (run scripts/loot-scales.lua when this fails)", function()
    local items = {}
    for id, row in pairs(D.items) do
      items[#items + 1] = ns.Items.FromData(id, row)
    end
    table.sort(items, function(a, b)
      return a.id < b.id
    end)
    local bonuses = ns.Gear.Bonuses(D)
    for _, c in ipairs({ { 4 }, { 6, 2 }, { 11, 2 }, { 16 } }) do
      local spec = c[1]
      local scale = ns.LootScales.For(spec, c[2], D)
      local opts = {
        class = ns.Scales.SPECS[spec].class,
        level = 60,
        phase = ns.Raids.PHASE,
        bonuses = bonuses,
        isBoP = function()
          return true
        end,
        professions = {},
      }
      local pre = ns.Gear.Score(scale, ns.Recommend.Build(scale, items, "preRaid", opts), bonuses)
      local raid = ns.Gear.Score(scale, ns.Recommend.Build(scale, items, "raid", opts), bonuses)
      assert.near(1000, raid - pre, 1, scale.ref)
    end
  end)

  it("follows the character's talent tree, not what a raid tends to run", function()
    assert.equals("wowsims:rogue/dps/Combat Sinister", ns.LootScales.For(11, 2, D).ref)
    assert.equals("wowsims:rogue/dps/Subtlety", ns.LootScales.For(11, nil, D).ref)
    assert.equals("ada:6:fire", ns.LootScales.For(6, 2, D).ref)
    assert.equals("wowsims:priest/healer/Disc Raid Healing", ns.LootScales.For(18, 1, D).ref)
    assert.equals("wowsims:hunter/dps/Melee", ns.LootScales.For(5, 3, D).ref)
  end)

  it("leaves the spec's own default scale as it is", function()
    local loot = ns.LootScales.For(4, nil, D)
    local factor = ns.LootScales.SCALES["ada:4"].factor
    assert.near(ns.Scales.Default(4).weights.healing * factor, loot.weights.healing, 1e-9)
    assert.equals(1, ns.Scales.Default(4).weights.healing)
  end)
end)
