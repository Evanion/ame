-- Money as text: each unit in its coin's colour, number and letter together ("12g" gold, "34s" silver, "5c"
-- copper), zero units left out. Every amount LOLA shows goes through here.
local _, addon = ...
local ns = addon.GroupLoot

local HEX = { g = "ffd100", s = "c7c7cf", c = "eda55f" }
local function coin(n, unit)
  return "|cff" .. HEX[unit] .. n .. unit .. "|r"
end

local function commas(n)
  local s = tostring(n)
  while true do
    local out, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
    s = out
    if k == 0 then
      return s
    end
  end
end

function ns.Money(copper)
  if not copper then
    return nil
  end
  copper = math.floor(copper + 0.5)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  if g >= 1000 then
    return coin(commas(math.floor(copper / 10000 + 0.5)), "g")
  elseif g > 0 then
    return s == 0 and coin(commas(g), "g") or (coin(commas(g), "g") .. " " .. coin(s, "s"))
  elseif s > 0 then
    return c == 0 and coin(s, "s") or (coin(s, "s") .. " " .. coin(c, "c"))
  end
  return coin(c, "c")
end
