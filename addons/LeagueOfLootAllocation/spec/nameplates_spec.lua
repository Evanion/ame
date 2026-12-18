-- The GearScore beside a read player's health bar, on Plater's nameplates or the game's
local load = require("spec.helpers.load")

describe("Nameplates", function()
  local ns, plates, events, made, last

  local function healthBar()
    return {
      CreateFontString = function()
        made = made + 1
        local fs = { shown = false }
        function fs.SetPoint() end
        function fs.SetText(_, t)
          fs.text = t
        end
        function fs.SetTextColor() end
        function fs.Show()
          fs.shown = true
        end
        function fs.Hide()
          fs.shown = false
        end
        last = fs
        return fs
      end,
    }
  end

  before_each(function()
    made = 0
    _G.ADA_DB = {}
    plates = {
      nameplate1 = { namePlateUnitToken = "nameplate1", unitFrame = { healthBar = healthBar() } }, -- Plater's
      nameplate2 = { namePlateUnitToken = "nameplate2", UnitFrame = { healthBar = healthBar() } }, -- the game's
    }
    _G.C_NamePlate = {
      GetNamePlateForUnit = function(unit)
        return plates[unit]
      end,
      GetNamePlates = function()
        return { plates.nameplate1, plates.nameplate2 }
      end,
    }
    _G.C_Timer = {
      After = function(_, fn)
        fn()
      end,
    }
    _G.UnitIsPlayer = function()
      return true
    end
    _G.UnitIsUnit = function()
      return false
    end
    _G.CreateFrame = function()
      return {
        RegisterEvent = function() end,
        SetScript = function(_, _, fn)
          events = fn
        end,
      }
    end
    _G.AzerothDepartmentOfArmaments = { OnGearScore = function() end }
    ns = load({ "Core/Settings.lua", "Core/GearScore.lua", "Game/Nameplates.lua" })
    ns.GearScoreLive = {
      Entry = function(unit)
        return unit == "nameplate1" and { score = 912 } or nil -- nameplate2's player is not read yet
      end,
    }
    ns.Nameplates.Install()
  end)

  it("shows a read player's score, and nothing for one not read", function()
    events(nil, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    events(nil, "NAME_PLATE_UNIT_ADDED", "nameplate2")
    assert.equals(1, made)
    assert.equals(912, last.text)
    assert.is_true(last.shown)
  end)

  it("hides it with the setting off", function()
    events(nil, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    ns.Settings.Set("plates", false)
    ns.Nameplates.Refresh()
    assert.is_false(last.shown)
    ns.Settings.Set("plates", true)
    ns.Nameplates.Refresh()
    assert.is_true(last.shown)
    assert.equals(1, made) -- the same text, shown again: none made twice
  end)
end)
