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
  "strtrim", "wipe", "date", "time", "CreateFrame", "C_Timer", "UIParent", "GameTooltip", "CreateFont", "CreateColor",
  "GetLocale", "GetMoney", "GetTime", "LibStub", "C_Container", "C_Item", "C_Map", "C_MerchantFrame", "Item",
  "GetMerchantNumItems", "GetMerchantItemID", "GetMerchantItemMaxStack", "BuyMerchantItem", "GetCursorInfo",
  "ClearCursor", "IsModifiedClick", "HandleModifiedItemClick", "ChatEdit_GetActiveWindow", "hooksecurefunc",
  "RaidNotice_AddMessage", "RaidWarningFrame", "ChatTypeInfo", "UIErrorsFrame", "UISpecialFrames", "MerchantFrame",
  "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "NUM_BAG_SLOTS", "Enum", "PlaySound", "SOUNDKIT", "DEFAULT_CHAT_FRAME",
  "InCombatLockdown", "UnitName", "GetCurrentKeyBoardFocus",
}

globals = { "SlashCmdList", "SLASH_RESTOCK1", "RestockDB", "RestockCharDB" }

files["spec/**"] = { std = "+busted", globals = { "_G" } }
