-- Guards the translations: every translation must translate a key the code uses, and a translated format string must
-- take the same arguments (a missing or extra %d errors in game). The English keys come from the L["..."] calls in
-- the code (scripts/locale-keys.lua --out, as the release package makes Locales/enUS.lua); the repo has no enUS file.
local LOCALES = { "deDE", "frFR", "esES", "ruRU", "ptBR", "itIT", "koKR", "zhCN", "zhTW" }

-- Load a locale file with a stub AceLocale that records what it assigns.
local function loadPath(path)
  local recorded = {}
  local stub = {
    NewLocale = function()
      return recorded
    end,
  }
  local saved = _G.LibStub
  _G.LibStub = function()
    return stub
  end
  local chunk = assert(loadfile(path))
  local ok, err = pcall(chunk, "AzerothMercantileExchange", {})
  _G.LibStub = saved
  assert(ok, err)
  return recorded
end

local function load(code)
  return loadPath("Locales/" .. code .. ".lua")
end

-- The enUS locale as the release package generates it.
local function generatedEnglish()
  local path = os.tmpname()
  local ok = os.execute(("lua5.1 scripts/locale-keys.lua --out %q >/dev/null"):format(path))
  assert(ok == 0 or ok == true, "scripts/locale-keys.lua --out failed")
  local english = loadPath(path)
  os.remove(path)
  return english
end

-- format specifiers in order ("%d", "%.1f", "%+d"); a plain "%" in prose ("5% at") is not one
local function specifiers(s)
  local out = {}
  for spec in s:gsub("%%%%", ""):gmatch("%%[-+#0]*%d*%.?%d*[%a]") do
    out[#out + 1] = spec
  end
  return table.concat(out, " ")
end

describe("locales", function()
  local english = generatedEnglish()

  it("no translation of a key the code no longer uses (run lua5.1 scripts/locale-keys.lua)", function()
    local ok = os.execute("lua5.1 scripts/locale-keys.lua --check >/dev/null 2>&1")
    assert.is_true(ok == 0 or ok == true)
  end)

  it("the generated enUS is not empty", function()
    assert.is_truthy(next(english))
  end)

  -- Core/Locale.lua registers enUS as the silent default before the translations load: an untranslated key reads as
  -- itself with no warning, and a translation still wins.
  describe("runtime fallback", function()
    local function loadAddon(gameLocale)
      local env = setmetatable({}, { __index = _G })
      env.GetLocale = function()
        return gameLocale
      end
      local warnings = {}
      env.geterrorhandler = function()
        return function(msg)
          warnings[#warnings + 1] = msg
        end
      end
      local libs = {}
      env.LibStub = setmetatable({
        NewLibrary = function(_, name)
          libs[name] = libs[name] or {}
          return libs[name]
        end,
      }, {
        __call = function(_, name)
          return libs[name]
        end,
      })
      local ace = loadfile("Libs/Ace3/AceLocale-3.0/AceLocale-3.0.lua")
      if not ace then
        return nil -- Libs not fetched (scripts/fetch-libs.sh)
      end
      setfenv(ace, env)()
      local ns = {}
      for _, path in ipairs({ "Core/Locale.lua", "Locales/deDE.lua" }) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env)("AzerothMercantileExchange", ns)
      end
      return ns.L, warnings
    end

    for _, gameLocale in ipairs({ "enUS", "deDE" }) do
      it("on a " .. gameLocale .. " client, without an enUS file", function()
        local L, warnings = loadAddon(gameLocale)
        if not L then
          pending("Libs/Ace3 not fetched (bash scripts/fetch-libs.sh)")
          return
        end
        assert.are.equal("No such text, anywhere", L["No such text, anywhere"])
        assert.are.equal(gameLocale == "deDE" and "%d davor" or "%d ahead", L["%d ahead"])
        assert.are.same({}, warnings)
      end)
    end
  end)

  for _, code in ipairs(LOCALES) do
    describe(code, function()
      local strings = load(code)

      it("only translates keys the code uses", function()
        local unknown = {}
        for key in pairs(strings) do
          if not english[key] then
            unknown[#unknown + 1] = key
          end
        end
        table.sort(unknown)
        assert.are.same({}, unknown)
      end)

      it("keeps the format specifiers of every key", function()
        local bad = {}
        for key, text in pairs(strings) do
          assert.are.equal("string", type(text), key)
          if specifiers(key) ~= specifiers(text) then
            bad[#bad + 1] = key .. " -> " .. text
          end
        end
        table.sort(bad)
        assert.are.same({}, bad)
      end)

      it("keeps WoW escape codes balanced (|c needs |r)", function()
        local bad = {}
        for key, text in pairs(strings) do
          local _, kc = key:gsub("|c", "")
          local _, tc = text:gsub("|c", "")
          local _, kr = key:gsub("|r", "")
          local _, tr = text:gsub("|r", "")
          if kc ~= tc or kr ~= tr then
            bad[#bad + 1] = key
          end
        end
        assert.are.same({}, bad)
      end)
    end)
  end
end)
