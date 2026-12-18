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
  "strtrim", "wipe", "time", "CreateFrame", "C_Timer", "UIParent", "GameTooltip", "GetTime", "LibStub", "C_ChatInfo",
  "C_Loot", "C_LootHistory", "C_EditMode", "C_PartyInfo", "Enum", "GetLocale", "GetBuildInfo", "IsInGroup",
  "IsInRaid", "IsInInstance", "IsEncounterInProgress", "InCombatLockdown", "GetNumGroupMembers", "RollOnLoot",
  "ConfirmLootRoll", "GetLootRollItemInfo", "GetLootRollItemLink", "GetLootRollTimeLeft", "GetActiveLootRollIDs",
  "GetLootMethod", "GetLootThreshold", "GetFramesRegisteredForEvent", "GroupLootFrame1", "AzerothMercantileExchange",
  "RAID_CLASS_COLORS", "HandleModifiedItemClick", "date", "print", "C_AddOns", "UnitName", "UnitExists",
  "UnitIsConnected", "GetUnitName", "LE_PARTY_CATEGORY_INSTANCE", "GroupLootContainer", "NUM_GROUP_LOOT_FRAMES", "PlaySound", "SOUNDKIT",
  "StaticPopup_Hide", "GetProfessions", "GetProfessionInfo", "UnitIsGroupLeader", "RandomRoll",
  "RANDOM_ROLL_RESULT", "C_Item", "UISpecialFrames", "IsModifiedClick",
}

globals = { "SlashCmdList", "SLASH_LOLA1", "LOLA_DB" }

files["spec/**"] = { std = "+busted", globals = { "_G" } }
