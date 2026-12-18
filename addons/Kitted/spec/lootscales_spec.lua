-- Loot scales: every spec has one, fixed, and its Pre-raid BiS to Raid BiS is worth 1000 points.
local load = require("spec.helpers.load")

local function loadData()
  _G.KittedData = {}
  local toc = assert(io.open("Kitted_Data/Kitted_Data.toc")):read("*a")
  for file in toc:gmatch("\n([%w_\\]+%.lua)") do
    assert(loadfile("Kitted_Data/" .. file:gsub("\\", "/")))("Kitted_Data", {})
  end
  return _G.KittedData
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
      local scale = ns.LootScales.For(spec, D)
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
    for _, spec in ipairs({ 4, 6, 16 }) do
      local scale = ns.LootScales.For(spec, D)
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
      assert.near(1000, raid - pre, 1, "spec " .. spec)
    end
  end)

  it("leaves the spec's own default scale as it is", function()
    local loot = ns.LootScales.For(4, D)
    assert.near(ns.Scales.Default(4).weights.healing * ns.LootScales.SPECS[4].factor, loot.weights.healing, 1e-9)
    assert.equals(1, ns.Scales.Default(4).weights.healing)
  end)
end)
