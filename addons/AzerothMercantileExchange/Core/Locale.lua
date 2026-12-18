-- Localization: ns.L[<English text>] gives the text in the client's language (AceLocale-3.0, the community standard).
-- The English text is the key, so code stays readable. This file loads before Locales\*.lua and registers enUS as the
-- silent default locale with no entries: a key nobody translated (every key, on an English client) reads as the key
-- itself, with no "Missing entry" warning. So no list of English keys is needed - the repo has none; the release
-- package adds a generated Locales\enUS.lua (scripts/locale-keys.lua --out), which changes nothing at runtime.
-- The translations (Locales\deDE.lua, ...) write into the same table, so ns.L sees them though they load after it.
-- Without AceLocale (specs, a broken install) L returns the key too.
local ADDON, ns = ...

local AceLocale = LibStub and LibStub("AceLocale-3.0", true)
if AceLocale then
  AceLocale:NewLocale(ADDON, "enUS", true, true) -- default + silent: must be the first locale this addon registers
end
local L = AceLocale and AceLocale:GetLocale(ADDON, true)
ns.L = L or setmetatable({}, {
  __index = function(_, key)
    return key
  end,
})
