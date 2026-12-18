-- The last seconds of a roll or an offer: the game's own countdown on everyone's screen (the one a pull timer uses).
-- The game refuses it from a player who does not lead the group, and says so only by returning false: then the last
-- numbers are said in raid or party chat.
local _, ns = ...

local Countdown = {}
ns.Countdown = Countdown

local SPOKEN = { 5, 3, 2, 1 }
local screenUntil = 0 -- when the one LOLA put on the screens ends

local function game(secs)
  if not (C_PartyInfo and C_PartyInfo.DoCountdown) then
    return false
  end
  local ok, shown = pcall(C_PartyInfo.DoCountdown, secs)
  return ok and shown and true or false
end

-- Start(secs, running): running() -> whether it still counts (not closed, awarded or started again)
function Countdown.Start(secs, running)
  if game(secs) then
    screenUntil = GetTime() + secs
    return
  end
  for _, left in ipairs(SPOKEN) do
    if left < secs then
      C_Timer.After(secs - left, function()
        if running() then
          ns.Loot.Say(tostring(left))
        end
      end)
    end
  end
end

-- Stop(): closed before its time. Only LOLA's own countdown is taken off the screens, never someone's pull timer
function Countdown.Stop()
  if GetTime() < screenUntil then
    game(0)
  end
  screenUntil = 0
end
