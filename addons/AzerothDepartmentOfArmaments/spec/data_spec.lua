-- ADA Data loads in Lua 5.1 the way the game loads it (its TOC's files in order), and its tables hold
-- together: every id one table names is in the table it points into.
local function loadData()
  _G.ADA_Data = nil
  local toc = assert(io.open("AzerothDepartmentOfArmaments_Data/AzerothDepartmentOfArmaments_Data.toc")):read("*a")
  for file in toc:gmatch("\n([%w_\\]+%.lua)") do
    assert(loadfile("AzerothDepartmentOfArmaments_Data/" .. file:gsub("\\", "/")))()
  end
  return _G.ADA_Data
end

describe("AzerothDepartmentOfArmaments_Data", function()
  local D = loadData()

  it("loads every generated table", function()
    for _, field in ipairs({
      "meta",
      "items",
      "enchants",
      "npcs",
      "zones",
      "factions",
      "setProcs",
      "loadouts",
      "scales",
    }) do
      assert.is_table(D[field], field)
    end
    assert.truthy(D.meta.ref:match("^%x+$"))
  end)

  it("has every item a WoWSims loadout names, and its enchants", function()
    local n = 0
    for key, loadout in pairs(D.loadouts) do
      assert.is_number(loadout.spec, key)
      for slot, spec in pairs(loadout.slots) do
        assert.is_true(slot >= 1 and slot <= 17, key)
        assert.is_table(D.items[spec.id], key .. " item " .. spec.id)
        if spec.e then
          assert.is_table(D.enchants[spec.e], key .. " enchant " .. spec.e)
        end
        n = n + 1
      end
    end
    assert.is_true(n > 500)
  end)

  it("gives each item a slot type, a quality and a level", function()
    local count = 0
    for id, item in pairs(D.items) do
      assert.is_true(item.t >= 0 and item.t <= 14, "type of " .. id)
      assert.is_number(item.q, "quality of " .. id)
      assert.is_number(item.l, "level of " .. id)
      count = count + 1
    end
    assert.is_true(count > 10000)
  end)

  it("names the zone of most drops", function()
    local drops, known = 0, 0
    for _, item in pairs(D.items) do
      for _, src in ipairs(item.src or {}) do
        if src[1] == "d" and src[3] ~= 0 then
          drops = drops + 1
          if D.zones[src[3]] then
            known = known + 1
          end
        end
      end
    end
    assert.is_true(drops > 1000)
    assert.is_true(known / drops > 0.95, known .. " of " .. drops)
  end)

  it("marks what needs a raid: T1 crafts, Onyxia's head rewards, quests inside raids", function()
    assert.is_true(D.items[273891].raid) -- Grovekeeper Sandals: a T1 pattern
    assert.is_true(D.items[18404].raid) -- Onyxia Tooth Pendant
    assert.is_nil(D.items[12553].raid) -- Swiftwalker Boots: Blackrock Depths
    local inRaid = 0
    for _, item in pairs(D.items) do
      inRaid = inRaid + (item.raid and 1 or 0)
    end
    assert.is_true(inRaid > 200)
  end)

  it("keeps effects in seconds, with a trigger", function()
    local hoj = D.items[11815] -- Hand of Justice: a 2 s internal cooldown in WoWSims' data
    assert.equals("proc", hoj.fx[1].on)
    assert.equals(2, hoj.fx[1].icd)
  end)

  it("scores every tier 1 set's bonuses", function()
    for set = 2098, 2115 do
      local rows = D.setBonuses[set]
      assert.is_table(rows and rows[2] and rows[2].st, "set " .. set .. " 2")
      assert.is_table(rows[4] and rows[4].st, "set " .. set .. " 4")
      assert.is_nil(rows[5] and rows[5].x, "set " .. set .. " 5 is estimated or counts nothing")
    end
  end)

  it("knows the phase's raid bosses' creature types", function()
    local fights = 0
    for _, raid in pairs(D.raids) do
      fights = fights + #raid.b
    end
    assert.equals(22, fights) -- Onyxia, Hyjal Summit's 13, Barrow Deeps' 8 of 9 (Umbrinoth's type unknown)
  end)
end)
