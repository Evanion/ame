-- The UI's files, as Kitted.toc lists them (Core/UI and its Parts and Screens), in its order: the specs load the
-- screens the way the game does, so moving or adding a UI file needs no change here.
return function()
  local files = {}
  for line in io.lines("Kitted.toc") do
    local file = line:gsub("\r", ""):gsub("\\", "/")
    if file:match("^Core/UI/") then
      files[#files + 1] = file
    end
  end
  return files
end
