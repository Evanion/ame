-- luacheck config. WoW runs Lua 5.1.
std = "lua51"
max_line_length = 120
max_string_line_length = false
max_code_line_length = false
codes = true

exclude_files = { "Libs/**", ".release/**", ".cache/**", "Kitted_Data/Generated/**" }

ignore = {
  "212/self", -- unused self argument (method style)
  "432/self", -- shadowing self in nested script handlers
  "21./_.+", -- unused, named so on purpose
}

read_globals = {
  "SlashCmdList", "print", "issecretvalue", "IsPlayerSpell", "UnitRace", "UnitTokenFromGUID", "CreateFrame", "C_Timer", "UIParent", "GameTooltip", "hooksecurefunc",
  "C_Item", "C_TooltipInfo", "TooltipDataProcessor", "C_Container", "NUM_BAG_SLOTS", "NUM_BANKBAGSLOTS", "GetRealmName", "C_Spell", "C_Traits", "C_AddOns", "Enum",
  "GetItemSpell", "GetInventoryItemLink", "GetInventorySlotInfo", "UnitClass", "UnitFactionGroup", "InCombatLockdown",
  "GetInventoryItemID", "UnitLevel", "GetProfessions", "GetProfessionInfo", "C_SkillInfo", "C_EquipmentSet",
  "C_SpecializationInfo", "GetNumSpecGroups", "ItemRefTooltip", "ContainerFrameUtil_EnumerateContainerFrames",
  "CreateColor", "GetLocale", "UISpecialFrames", "MenuUtil", "IsModifiedClick", "HandleModifiedItemClick",
  "GetCursorPosition", "GetCurrentKeyBoardFocus", "unpack", "strtrim", "wipe", "date", "time", "GetTime",
  "UnitGUID", "UnitName", "UnitIsPlayer", "UnitIsUnit", "UnitExists", "UnitIsConnected", "CanInspect", "NotifyInspect",
  "ClearInspectPlayer", "InspectFrame", "IsInRaid", "GetNumGroupMembers", "GetNumSubgroupMembers",
  "GetInspectSpecialization", "GetSpecializationInfoByID", "RAID_CLASS_COLORS", "LibStub",
  "MerchantFrame", "MERCHANT_ITEMS_PER_PAGE", "GetMerchantItemLink", "MerchantFrame_UpdateMerchantInfo",
  "GetLootSlotLink", "ScrollUtil", "PaperDollFrame", "C_NamePlate", "UnitStat",
  -- the loot council
  "GetServerTime", "Ambiguate", "GetLootMethod", "IsAltKeyDown", "IsShiftKeyDown", "IsControlKeyDown",
  "GiveMasterLoot",
  "GetMasterLootCandidate",
  "RandomRoll", "C_ChatInfo", "C_GuildInfo", "GetNumGuildMembers", "GetGuildRosterInfo",
  "GuildControlGetNumRanks", "GuildControlGetRankName", "GetRaidRosterInfo", "UnitIsGroupLeader", "IsInGroup",
  "IsInGuild", "IsInInstance", "GetInstanceInfo", "GetNumLootItems", "GetLootSlotInfo", "ClickTradeButton",
  "SendChatMessage", "GetRealZoneText", "GetGuildInfo", "ClearCursor", "C_PartyInfo", "UnitIsGroupAssistant", "GetDodgeChance", "GetParryChance", "GetBlockChance", "UnitDefense", "InitiateTrade", "CheckInteractDistance", "UnitFullName", "GetPlayerInfoByGUID", "GetUnitName", "GetRealmName", "GetNormalizedRealmName", "NUM_REAGENTBAG_SLOTS",
}

-- our own globals only; SlashCmdList is the game's: we add one field to it, never assign the table
globals = { "SLASH_KITTED1", "Kitted", "KittedDB", "KittedData", "SlashCmdList.KITTED", "_G" }

files["spec/**"] = { std = "+busted" }

-- the in-game test addon (not packaged): its own globals and the guild API it tests
files["scripts/KittedProbe/**"] = {
  globals = { "KittedProbeDB", "SLASH_KITTEDPROBE1", "SlashCmdList.KITTEDPROBE" },
  read_globals = {
    "C_GuildInfo", "GuildRoster", "GetNumGuildMembers", "GetGuildRosterInfo", "CanEditOfficerNote", "CanEditGuildInfo",
    "GuildRosterSetOfficerNote", "IsInGuild", "SetGuildInfoText", "GetGuildInfoText", "IsInInstance",
    "UnitAffectingCombat", "C_ChatInfo", "IsInGroup", "UnitGUID", "GuildRosterSetPublicNote",
  },
}
