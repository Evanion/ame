-- Loads Kitted's files into one fresh namespace, in the TOC's order, the way the game does.
return function(files)
  local ns = {}
  _G.SlashCmdList = _G.SlashCmdList or {}
  for _, file in ipairs(files) do
    assert(loadfile(file))("Kitted", ns)
  end
  return ns
end
