-- "Add to guild blacklist" in a player's right-click menu. The menu is the game's own; this adds one line, which
-- opens the window with the name filled in.
local _, ns = ...
local L = ns.L
local List = ns.List

local TAGS = {
  "MENU_UNIT_PLAYER",
  "MENU_UNIT_PARTY",
  "MENU_UNIT_RAID_PLAYER",
  "MENU_UNIT_ENEMY_PLAYER",
  "MENU_UNIT_FRIEND",
  "MENU_UNIT_CHAT_ROSTER",
  "MENU_UNIT_COMMUNITIES_WOW_MEMBER",
}

-- the name a menu is about, with its realm when it has one
local function nameOf(context)
  if type(context) ~= "table" or type(context.name) ~= "string" or context.name == "" then
    return nil
  end
  if type(context.server) == "string" and context.server ~= "" then
    return context.name .. "-" .. context.server
  end
  return context.name
end
ns.MenuName = nameOf

local function extend(_, root, context)
  local name = nameOf(context)
  local realm = ns.Realm()
  if not name or not ns.Guild:List() or List.Key(name, realm) == List.Key(ns.Me(), realm) then
    return
  end
  if ns.Guild:List():Listed(name) then
    return
  end
  root:CreateDivider()
  root:CreateButton(L["Add to guild blacklist"], function()
    ns.Window:Prefill(name)
  end)
end

ns.On("PLAYER_LOGIN", function()
  if Menu and Menu.ModifyMenu then
    for _, tag in ipairs(TAGS) do
      pcall(Menu.ModifyMenu, tag, extend)
    end
  end
end)
