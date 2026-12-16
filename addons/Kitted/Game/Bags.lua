-- The upgrade arrow every bag button already has (UpgradeIcon), shown on items that beat what the character wears
-- or any equipment set (the Bags board). With Baganator, Kitted is one of its upgrade sources instead.
local _, ns = ...

local Bags = {}
ns.Bags = Bags

local frames = {}

-- IsUpgrade(id, link) -> true / false, or nil when it cannot be told yet
function Bags.IsUpgrade(id, link)
  local item, rows = ns.State.Evaluate(id, link)
  if not item then
    return item
  end
  return rows[1] ~= nil and rows[1].delta > 0.05
end

local function update(frame)
  local on = ns.Settings.Get("bagArrows")
  for _, button in frame:EnumerateValidItems() do
    if button.UpgradeIcon then
      local info = on and C_Container.GetContainerItemInfo(button:GetBagID(), button:GetID())
      local up = info and info.itemID and Bags.IsUpgrade(info.itemID, info.hyperlink)
      button.UpgradeIcon:SetShown(up == true)
    end
  end
end

-- Refresh() -> redraw the arrows on open bags, after the gear or the sets changed
function Bags.Refresh()
  for frame in pairs(frames) do
    if frame:IsShown() then
      update(frame)
    end
  end
  local B = _G.Baganator
  if B and B.API and B.API.RequestItemButtonsRefresh then
    B.API.RequestItemButtonsRefresh()
  end
end

function Bags.Install()
  for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
    if not frames[frame] and frame.UpdateItems then
      frames[frame] = true
      hooksecurefunc(frame, "UpdateItems", update)
    end
  end
  local B = _G.Baganator
  if B and B.API and B.API.RegisterUpgradePlugin then
    B.API.RegisterUpgradePlugin("Kitted", "kitted", function(link)
      local id = link and C_Item.GetItemInfoInstant(link)
      if not id or not ns.Settings.Get("bagArrows") then
        return nil
      end
      return Bags.IsUpgrade(id, link)
    end)
  end
end
