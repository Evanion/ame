-- Kitted's lines on item tooltips (the Tooltip board): added after the game builds the tooltip, on the game's own
-- tooltip and the one a clicked link opens.
local _, ns = ...

local Tooltip = {}
ns.Tooltip = Tooltip

local function rgb(hex)
  return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

local function linkOf(item)
  return item.link or select(2, C_Item.GetItemInfo(item.id)) or ("item " .. item.id)
end

local function setName(setId)
  return C_Item.GetItemSetInfo and C_Item.GetItemSetInfo(setId) or nil
end

local function onItem(tooltip, data)
  if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
    return
  end
  local id = data and data.id
  if not id then
    return
  end
  local _, link = tooltip:GetItem()
  local item, rows = ns.State.Evaluate(id, link)
  if not item or #rows == 0 then
    return
  end
  local lines = ns.Lines.Build(item, rows, {
    linkOf = linkOf,
    setName = setName,
    source = KittedData and ns.Sources.First(item, KittedData),
  })
  for _, line in ipairs(lines) do
    local r, g, b = rgb(line.leftColor)
    if line.right then
      local r2, g2, b2 = rgb(line.rightColor)
      tooltip:AddDoubleLine(line.left, line.right, r, g, b, r2, g2, b2)
    else
      tooltip:AddLine(line.left, r, g, b)
    end
  end
end

function Tooltip.Install()
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItem)
end
