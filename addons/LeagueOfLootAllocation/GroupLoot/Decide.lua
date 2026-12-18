-- Main spec / off spec: whether Off spec is offered on a roll, and what a held Off spec does. Pure: knows nothing
-- of the game. docs/group-loot.md, "Main spec / off spec".
local _, addon = ...
local ns = addon.GroupLoot
local Decide = {}
ns.Decide = Decide

-- a held Off spec rolls Need this many seconds before the roll ends, whoever is still undecided
Decide.DEADLINE = 2

-- What a held Off spec does now: "pass", "need" or "wait".
-- others: the state of every other eligible player: "need", "greed", "pass", "held", "none" or "offline".
function Decide.Held(others, timeLeft, deadline)
  local undecided = false
  for _, state in ipairs(others) do
    if state == "need" then
      return "pass" -- someone needs it for main spec
    elseif state == "none" then
      undecided = true
    end
  end
  if not undecided then
    return "need" -- everyone else has chosen, and nobody took it for main spec
  end
  if timeLeft <= (deadline or Decide.DEADLINE) then
    return "need"
  end
  return "wait"
end

-- Whether Off spec is offered on a roll: every other eligible player must be a peer on our protocol.
-- eligible: names; peers: name -> protocol number (nil: never said hello).
-- Returns true, or false with the names lacking LOLA and the names on another protocol.
function Decide.Offered(eligible, me, peers, protocol)
  local missing, mismatched = {}, {}
  for _, name in ipairs(eligible) do
    if name ~= me then
      local theirs = peers[name]
      if theirs == nil then
        missing[#missing + 1] = name
      elseif theirs ~= protocol then
        mismatched[#mismatched + 1] = name
      end
    end
  end
  return #missing == 0 and #mismatched == 0, missing, mismatched
end
