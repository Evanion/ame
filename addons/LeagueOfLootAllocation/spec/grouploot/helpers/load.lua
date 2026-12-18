-- Loads the cards' files the way the game does: each file is called with the addon's name and its shared table. The
-- cards keep their own table inside it, which is what the specs get.
return function(...)
  local addon = { GroupLoot = {} }
  for _, path in ipairs({ ... }) do
    assert(loadfile(path))("LeagueOfLootAllocation", addon)
  end
  return addon.GroupLoot
end
