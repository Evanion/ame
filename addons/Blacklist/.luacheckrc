-- luacheck config. WoW runs Lua 5.1.
std = "lua51"
max_line_length = 120
max_string_line_length = false
max_code_line_length = false
codes = true

exclude_files = { "Libs/**", ".release/**", ".cache/**" }

ignore = {
  "212/self", -- unused self argument (method style)
  "432/self", -- shadowing self in nested script handlers
  "21./_.+", -- unused, named so on purpose
}

read_globals = {
  "strtrim", "wipe", "date", "time", "print", "CreateFrame", "C_Timer", "UIParent", "GameTooltip", "CreateColor",
  "GetLocale", "GetTime", "GetServerTime", "C_ChatInfo", "C_GuildInfo", "C_AddOns", "ChatFrameUtil",
  "DEFAULT_CHAT_FRAME", "UISpecialFrames", "InCombatLockdown", "IsInInstance", "IsInGuild", "IsInGroup", "IsInRaid",
  "GetGuildInfo", "GetNumGuildMembers", "GetGuildRosterInfo", "GuildControlGetRankName", "GetNumGroupMembers",
  "UnitName", "UnitExists", "GetUnitName", "GetRealmName", "GetNormalizedRealmName", "GetCurrentKeyBoardFocus",
  "C_FriendList", "GetNumIgnores", "GetIgnoreName", "UNKNOWN", "DeclineGroup", "CancelDuel", "CancelTrade", "CloseTrade", "StaticPopup_Hide", "Menu", "hooksecurefunc",
}

globals = { "SlashCmdList", "SLASH_BLACKLIST1", "SLASH_BLACKLIST2", "BlacklistDB", "_G" }

files["spec/**"] = { std = "+busted" }
