-- The counts on a roll card: who rolled what, who is holding an Off spec, who is still to roll. Pure: knows
-- nothing of the game. docs/group-loot.md, "Counts".
local _, addon = ...
local ns = addon.GroupLoot
local Tally = {}
ns.Tally = Tally

Tally.ORDER = { "need", "held", "de", "greed", "pass", "none" }
local ROLLED = { need = true, greed = true, pass = true }

-- One player's state. game: name -> "need" | "greed" | "pass" (what the game reports); held: name -> true (a LOLA
-- message said Off spec). The game's word wins: a held player the game shows a roll for counts under that roll.
-- de: name -> true (a LOLA message said Disenchant: in the game that is a pass, or the disenchanter's greed).
function Tally.State(name, game, held, de)
  local rolled = game and game[name]
  if de and de[name] and rolled ~= "need" then
    return "de"
  end
  if ROLLED[rolled] then
    return rolled
  end
  if held and held[name] then
    return "held"
  end
  return "none"
end

-- players: the eligible names, in display order. Returns the counts per state (they sum to #players), and the names
-- per state in the order given.
function Tally.Count(players, game, held, de)
  local counts = { need = 0, held = 0, de = 0, greed = 0, pass = 0, none = 0, total = #players }
  local names = { need = {}, held = {}, de = {}, greed = {}, pass = {}, none = {} }
  for _, name in ipairs(players) do
    local state = Tally.State(name, game, held, de)
    counts[state] = counts[state] + 1
    names[state][#names[state] + 1] = name
  end
  return counts, names
end
