-- A player's GearScore beside the health bar on their nameplate, in its colour (board "GearScore", Nameplates):
-- Plater's nameplates or the game's. Only players already read (the group, the hovered, the inspected): nameplates
-- never ask for an inspect. ADA keeps its text in its own table, never on the nameplate's frames.
local _, ns = ...

local Plates = {}
ns.Nameplates = Plates

local texts = {} -- health bar -> ADA's font string

local function bar(plate)
  local uf = plate and (plate.unitFrame or plate.UnitFrame) -- Plater's, or the game's
  return uf and uf.healthBar
end

local function draw(unit)
  local plate = C_NamePlate.GetNamePlateForUnit(unit)
  local hb = bar(plate)
  if not hb then
    return
  end
  local fs = texts[hb]
  local e = ns.Settings.Get("plates")
    and UnitIsPlayer(unit)
    and not UnitIsUnit(unit, "player")
    and ns.GearScoreLive.Entry(unit)
  if not e then
    if fs then
      fs:Hide()
    end
    return
  end
  if not fs then
    fs = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("LEFT", hb, "RIGHT", 4, 0)
    texts[hb] = fs
  end
  fs:SetText(e.score)
  fs:SetTextColor(ns.GearScore.Color(e.score))
  fs:Show()
end

local function hide(unit)
  local hb = bar(C_NamePlate.GetNamePlateForUnit(unit))
  if hb and texts[hb] then
    texts[hb]:Hide()
  end
end

-- Refresh(): every nameplate on screen again (a setting changed, a score came in)
function Plates.Refresh()
  for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
    local unit = plate.namePlateUnitToken
    if unit then
      draw(unit)
    end
  end
end

function Plates.Install()
  local f = CreateFrame("Frame")
  f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
  f:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
  f:SetScript("OnEvent", function(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
      C_Timer.After(0, function() -- after Plater has set up its frame for this unit
        draw(unit)
      end)
    else
      hide(unit)
    end
  end)
  _G.AzerothDepartmentOfArmaments.OnGearScore(Plates.Refresh)
end
