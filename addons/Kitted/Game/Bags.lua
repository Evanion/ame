-- The upgrade arrow every bag button already has (UpgradeIcon), shown on items that beat what the character wears
-- or any equipment set (the Bags board). With Baganator, the arrow is a Baganator corner icon, and Kitted its upgrade
-- source for searches.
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
  local function judge(link) -- true / false, or nil when it cannot be told yet (Baganator asks again)
    local id = link and C_Item.GetItemInfoInstant(link)
    if not id then
      return nil
    end
    return ns.Settings.Get("bagArrows") and Bags.IsUpgrade(id, link)
  end
  if B and B.API and B.API.RegisterUpgradePlugin then
    B.API.RegisterUpgradePlugin("Kitted", "kitted", judge) -- searches and categories ("is:upgrade")
  end
  if B and B.API and B.API.RegisterCornerWidget then
    B.API.RegisterCornerWidget("Kitted upgrade", "kitted", function(_, details)
      return judge(details.itemLink)
    end, function(button)
      local t = button:CreateTexture(nil, "OVERLAY")
      t:SetAtlas("bags-greenarrow", true)
      return t
    end, { corner = "top_left", priority = 1 })
  end
end
