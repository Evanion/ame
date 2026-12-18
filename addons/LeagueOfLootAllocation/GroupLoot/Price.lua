-- The item's market price from Azeroth Mercantile Exchange, when it is installed. AME is optional: without it, or
-- before its market index is ready, or for an item it has not seen, there is no price.
local _, addon = ...
local ns = addon.GroupLoot

local function api()
  return AzerothMercantileExchange and AzerothMercantileExchange.API and AzerothMercantileExchange.API.v1
end

-- What AME would do with the item: "vendor" or "disenchant" (its signal), "sell" (listing it beats a vendor; never
-- for an item that binds when picked up), or nil.
function ns.Signal(link, bop)
  local ame = api()
  if not (ame and link and ame.IsReady and ame.GetSignal) then
    return nil
  end
  local ok, ready = pcall(ame.IsReady)
  if not (ok and ready) then
    return nil
  end
  local found, signal = pcall(ame.GetSignal, link)
  if found and (signal == "vendor" or signal == "disenchant") then
    return signal
  end
  if bop or not ame.GetWorth then
    return nil
  end
  local worth, _, where = pcall(ame.GetWorth, link)
  return worth and where == "ah" and "sell" or nil
end

-- whether this client can say what a disenchant is worth
function ns.CanPriceDisenchant()
  local ame = api()
  return ame ~= nil and ame.GetWorth ~= nil and ns.Disenchant ~= nil
end

-- Is the item worth more disenchanted than a vendor pays for it? true / false, or nil when that cannot be said
-- (no AME, its index not ready, the item not cached, or a material without a price). The materials count at what
-- selling them nets, as AME's own DE signal counts them.
function ns.WorthDisenchanting(link)
  local ame = api()
  if not (link and ns.CanPriceDisenchant() and C_Item and C_Item.GetItemInfo) then
    return nil
  end
  local ok, ready = pcall(ame.IsReady)
  if not (ok and ready) then
    return nil
  end
  local _, _, quality, level, _, _, _, _, _, _, vendor, classID = C_Item.GetItemInfo(link)
  if not quality then
    return nil
  end
  local value = ns.Disenchant.Value(level, quality, classID, function(id)
    local found, worth = pcall(ame.GetWorth, id)
    return found and worth or nil
  end)
  if not value then
    return nil
  end
  return value > (vendor or 0)
end

-- copper for one of the item, or nil
function ns.Price(link)
  local ame = AzerothMercantileExchange and AzerothMercantileExchange.API and AzerothMercantileExchange.API.v1
  if not (ame and link and ame.IsReady and ame.GetMarketPrice) then
    return nil
  end
  local ok, ready = pcall(ame.IsReady)
  if not (ok and ready) then
    return nil
  end
  local found, price = pcall(ame.GetMarketPrice, link)
  if found and type(price) == "number" and price > 0 then
    return price
  end
  return nil
end
