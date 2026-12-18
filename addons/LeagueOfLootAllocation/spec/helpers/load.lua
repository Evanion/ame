-- Loads addon files the way the game does: each file is called with the addon's name and its shared table.
return function(...)
  local ns = {}
  for _, path in ipairs({ ... }) do
    assert(loadfile(path))("LeagueOfLootAllocation", ns)
  end
  return ns
end
