-- ns.L[<English text>] gives the text in the client's language. The English text is the key; a text with no
-- translation (all of them, for now) comes back as it is. Translations go in ns.Translations[<locale>].
local _, ns = ...

ns.Translations = ns.Translations or {}
local known = ns.Translations[GetLocale and GetLocale() or "enUS"] or {}
ns.L = setmetatable({}, {
  __index = function(_, key)
    return known[key] or key
  end,
})
