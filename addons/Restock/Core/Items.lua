-- What the game knows of an item, by ID. Names arrive late for items the client has not seen this session:
-- Items.OnLoad(id, fn) runs fn once they are in.
--
--   Items.Info(id) -> { name, link, quality, icon, maxStack, classID, subclassID } (name and link may be nil)
--   Items.Link(id) -> the game's item link (a plain "[item 123]" link until the name is in)
--   Items.Name(id) -> the name in its quality colour (no brackets), for text in Restock's own frames
--   Items.OnLoad(id, fn)
local _, ns = ...

local Items = {}
ns.Items = Items

function Items.Info(id)
  local out = {}
  local get = C_Item and C_Item.GetItemInfo
  if get then
    local name, link, quality, _, _, _, _, maxStack, _, icon, _, classID, subclassID = get(id)
    out.name, out.link, out.quality, out.maxStack = name, link, quality, maxStack
    out.icon, out.classID, out.subclassID = icon, classID, subclassID
  end
  local instant = C_Item and C_Item.GetItemInfoInstant
  if instant and not out.icon then
    local _, _, _, _, icon, classID, subclassID = instant(id)
    out.icon, out.classID, out.subclassID = icon, classID, subclassID
  end
  if not out.maxStack and C_Item and C_Item.GetItemMaxStackSizeByID then
    out.maxStack = C_Item.GetItemMaxStackSizeByID(id)
  end
  return out
end

function Items.Link(id)
  local info = Items.Info(id)
  return info.link or ("|cffffffff|Hitem:%d::::::::::::|h[item %d]|h|r"):format(id, id)
end

function Items.Name(id)
  local info = Items.Info(id)
  local color = ns.Kit and ns.Kit.Hex("q" .. (info.quality or 1)) or "ffffff"
  return "|cff" .. color .. (info.name or ("item " .. id)) .. "|r", info.name ~= nil
end

function Items.OnLoad(id, fn)
  if Item and Item.CreateFromItemID then
    local item = Item:CreateFromItemID(id)
    if item and not item:IsItemEmpty() then
      item:ContinueOnItemLoad(fn)
      return
    end
  end
  if C_Item and C_Item.RequestLoadItemDataByID then
    C_Item.RequestLoadItemDataByID(id)
  end
  ns.After(0.5, fn)
end
