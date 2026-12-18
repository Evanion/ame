-- Loot by rolls: soft reserves read from softres.it, the order of rolls, +1s and the loot report.
local load = require("spec.helpers.load")

describe("Loot by rolls", function()
  local ns = load({ "Core/Loot/SoftRes.lua", "Core/Loot/Rolls.lua" })
  local SoftRes, Rolls = ns.SoftRes, ns.Rolls
  local LibDeflate = dofile("Libs/LibDeflate/LibDeflate.lua")

  local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local function base64(s)
    local out = {}
    for i = 1, #s, 3 do
      local a, b, c = s:byte(i, i + 2)
      local n = a * 65536 + (b or 0) * 256 + (c or 0)
      local chars = {}
      for k = 3, 0, -1 do
        local v = math.floor(n / 64 ^ k) % 64
        chars[#chars + 1] = B64:sub(v + 1, v + 1)
      end
      if not b then
        chars[3], chars[4] = "=", "="
      elseif not c then
        chars[4] = "="
      end
      out[#out + 1] = table.concat(chars)
    end
    return table.concat(out)
  end
  local function inflate(bytes)
    return LibDeflate:DecompressZlib(bytes)
  end

  local JSON = [[{"metadata":{"id":"abc12","url":"https:\/\/softres.it\/raid\/abc12","instances":["hyjalsummit"],
    "updated_at":1797566624,"note":null},"softreserves":[
    {"name":"Brannoc Vale","class":"priest","note":null,"items":[{"id":22710,"note":"","order":0}]},
    {"name":"Orwyn Hale","class":"paladin","plusOnes":2,"items":[{"id":22710},{"id":22721},{"id":22721}]}],
    "hardreserves":[{"id":19019,"for":"Guild bank","note":""}],"bonusrolls":[]}]]

  describe("SoftRes", function()
    it("decodes base64 and reads JSON", function()
      assert.are.equal("Kitted", SoftRes.Base64(base64("Kitted")))
      assert.are.equal("Ki", SoftRes.Base64(base64("Ki")))
      assert.is_nil(SoftRes.Base64("not base64!"))
      local v = SoftRes.Json([[{"a":[1,2.5,-3e2],"b":"x\"y\/z\u00e9","c":true,"d":null}]])
      assert.are.same({ 1, 2.5, -300 }, v.a)
      assert.are.equal('x"y/z\195\169', v.b)
      assert.is_true(v.c)
      assert.is_nil(v.d)
      assert.is_nil(SoftRes.Json("{"))
      assert.is_nil(SoftRes.Json('{"a":1} x'))
    end)

    it("reads softres.it's Gargul export: base64, zlib, JSON", function()
      local block = base64(LibDeflate:CompressZlib(JSON))
      local sr = assert(SoftRes.Read(block, inflate))
      assert.are.equal("abc12", sr.id)
      assert.are.equal("https://softres.it/raid/abc12", sr.url)
      assert.are.equal(4, sr.count)
      assert.are.equal(2, sr.players)
      assert.are.same({ "Brannoc Vale", "Orwyn Hale" }, SoftRes.Who(sr, 22710))
      assert.are.equal(2, SoftRes.Has(sr, "orwyn hale", 22721)) -- reserved twice
      assert.are.same({ { id = 22710, times = 1 }, { id = 22721, times = 2 } }, SoftRes.Of(sr, "Orwyn Hale"))
      assert.are.equal("Guild bank", sr.hard[19019]["for"])
      assert.are.equal(2, sr.plus["Orwyn Hale"])
      assert.are.equal("PALADIN", sr.class["Orwyn Hale"])
      assert.are.same({ "Selka Dunn" }, SoftRes.Missing(sr, { "Brannoc Vale", "Selka Dunn", "Orwyn Hale" }))
    end)

    it("reads the plain JSON, and a CSV by its header", function()
      assert.are.equal(4, assert(SoftRes.Read(JSON)).count)
      local csv = "ID,Item,Boss,Attendee,Class,Specialization,Comment,Date\n"
        .. "22710,Seed of Eternity,Anara,Brannoc Vale,Priest,Holy,,2026-12-18\n"
        .. '22721,"Leggings, Moonwoven",Elder,Orwyn Hale,Paladin,Holy,,2026-12-18\n'
        .. ",,,,,,,\n"
      local sr = assert(SoftRes.Read(csv))
      assert.are.equal(2, sr.count)
      assert.are.equal(1, sr.skipped)
      assert.are.same({ "Orwyn Hale" }, SoftRes.Who(sr, 22721))
    end)

    it("says why when it cannot read it", function()
      local sr, why = SoftRes.Read("eNpt", inflate)
      assert.is_nil(sr)
      assert.truthy(why:find("Gargul export"))
      assert.is_nil((SoftRes.Read("")))
    end)

    it("rebuilds the list another Kitted shares", function()
      local sr = SoftRes.FromBy({ ["Brannoc Vale"] = { [22710] = 1 } }, "abc12", "https://softres.it/raid/abc12")
      assert.are.same({ "Brannoc Vale" }, SoftRes.Who(sr, 22710))
    end)
  end)

  describe("Rolls", function()
    it("reads the game's roll line", function()
      local p = Rolls.Pattern("%s rolls %d (%d-%d)")
      assert.are.same({ "Brannoc Vale", 64, 1, 100 }, { Rolls.Parse("Brannoc Vale rolls 64 (1-100)", p) })
      assert.is_nil(Rolls.Parse("Brannoc Vale says hi", p))
    end)

    it("counts MS and OS rolls, the first only", function()
      local r = Rolls.New("k", 1, 0, 20, {})
      assert.are.equal("ms", Rolls.Add(r, "A", 50, 1, 100))
      assert.are.equal("os", Rolls.Add(r, "B", 90, 1, 99))
      assert.is_nil(Rolls.Add(r, "C", 5, 1, 50)) -- not a loot roll
      assert.is_nil(Rolls.Add(r, "A", 99, 1, 100)) -- again: the first counts
      assert.are.equal(50, r.rolls.A.v)
      assert.are.equal(1, r.rolls.A.again)
    end)

    it("orders: reserves only, MS before OS, fewer +1s, then the roll", function()
      local r = Rolls.New("k", 1, 0, 20, {})
      Rolls.Add(r, "High", 99, 1, 100)
      Rolls.Add(r, "Low", 10, 1, 100)
      Rolls.Add(r, "Off", 100, 1, 99)
      local rows = Rolls.Order(r, { High = 1 })
      assert.are.same({ "Low", "High", "Off" }, { rows[1].player, rows[2].player, rows[3].player })
      r.reserved = { "Off" }
      rows = Rolls.Order(r, {})
      assert.are.equal("Off", rows[1].player)
      assert.is_true(rows[1].sr)
      assert.are.equal("not reserved", rows[2].out)
    end)

    it("keeps the rolls after a take-back: the next in line moves up", function()
      local r = Rolls.New("k", 22710, 0, 20, {})
      Rolls.Add(r, "Brannoc Vale", 64, 1, 100)
      Rolls.Add(r, "Orwyn Hale", 31, 1, 100)
      assert.are.equal("Brannoc Vale", Rolls.Order(r)[1].player)
      r.back = { ["Brannoc Vale"] = true }
      local order = Rolls.Order(r)
      assert.are.equal("Orwyn Hale", order[1].player)
      assert.are.equal("taken back", order[2].out)
    end)

    it("falls back to MS and OS when no reserver rolls, or the item is opened to all", function()
      local r = Rolls.New("k", 22710, 0, 20, { "Brannoc Vale" })
      Rolls.Add(r, "Orwyn Hale", 31, 1, 100)
      Rolls.Add(r, "Velise Thorn", 97, 1, 99)
      assert.is_false(Rolls.Reserved(r))
      assert.are.equal("Orwyn Hale", Rolls.Order(r)[1].player)
      assert.is_nil(Rolls.Order(r)[1].out)
      Rolls.Pass(r, "Brannoc Vale")
      assert.is_false(Rolls.Reserved(r))
      local order = Rolls.Order(r)
      assert.are.equal("passed", order[3].out)
      assert.are.equal("free", Rolls.AwardFor(order[3]).how)
      Rolls.Add(r, "Brannoc Vale", 12, 1, 100) -- passed, then rolled after all
      assert.is_true(Rolls.Reserved(r))
      assert.are.equal("Brannoc Vale", Rolls.Order(r)[1].player)
      assert.are.equal("sr", Rolls.AwardFor(Rolls.Order(r)[1], true).how)
      r.open = true
      assert.is_false(Rolls.Reserved(r))
      local top = Rolls.Order(r)[1]
      assert.are.equal("Orwyn Hale", top.player)
      assert.are.equal("ms", Rolls.AwardFor(Rolls.Order(r)[2], false).how)
    end)

    it("finds a tie at the top, and lets only the tied roll again", function()
      local r = Rolls.New("k", 22710, 0, 20, {})
      Rolls.Add(r, "Brannoc Vale", 64, 1, 100)
      Rolls.Add(r, "Orwyn Hale", 64, 1, 100)
      Rolls.Add(r, "Velise Thorn", 64, 1, 99)
      Rolls.Add(r, "Kaelith Dawnmere", 64, 1, 100)
      local tied = Rolls.Tie(Rolls.Order(r, { ["Kaelith Dawnmere"] = 1 }))
      assert.are.same({ "Brannoc Vale", "Orwyn Hale" }, tied)
      Rolls.RollOff(r, tied, "ms", 30, 50)
      Rolls.Add(r, "Orwyn Hale", 80, 1, 100)
      Rolls.Add(r, "Brannoc Vale", 12, 1, 99) -- a roll-off counts as the spec they tied in
      Rolls.Add(r, "Velise Thorn", 99, 1, 100)
      local order = Rolls.Order(r)
      assert.are.equal("Orwyn Hale", order[1].player)
      assert.are.equal("ms", order[2].kind)
      assert.are.equal("not in the tie", order[3].out)
      assert.is_nil(Rolls.Tie(order))
      assert.is_table(r.first["Kaelith Dawnmere"])
    end)

    it("finds the disenchanter in the raid by name or first name", function()
      local raid = { "Kaelith Dawnmere", "Kael Stone", "Orwyn Hale" }
      assert.are.equal("Kaelith Dawnmere", Rolls.Disenchanter(" kaelith ", raid))
      assert.are.equal("Kael Stone", Rolls.Disenchanter("Kael", raid))
      assert.are.equal("Orwyn Hale", Rolls.Disenchanter("Orwyn Hale", raid))
      assert.is_nil(Rolls.Disenchanter("Velise", raid))
      assert.is_nil(Rolls.Disenchanter("", raid))
      assert.is_nil(Rolls.Disenchanter("Ka", raid))
      assert.are.equal("disenchant", Rolls.How({ how = "de" }))
    end)

    it("adds a +1 for an MS win only", function()
      assert.are.equal(1, Rolls.AwardFor({ player = "A", kind = "ms", v = 50 }).plus)
      assert.is_nil(Rolls.AwardFor({ player = "A", kind = "os", v = 50 }).plus)
      local sr = Rolls.AwardFor({ player = "A", kind = "ms", v = 64, sr = true })
      assert.is_nil(sr.plus)
      assert.are.equal("soft reserve, MS 64", Rolls.How(sr))
      assert.are.equal("loot council, 50 GP", Rolls.How({ how = "council", gp = 50 }))
    end)

    it("writes the loot report in RCLootCouncil's CSV layout", function()
      local csv = Rolls.Csv({
        { t = 1, p = "Brannoc Vale", id = 22710, how = "sr", v = 64 },
        { t = 2, p = "Orwyn Hale", id = 22721, how = "council", gp = 50 },
      }, {
        date = function(t)
          return "2026/12/18", "22:41:0" .. t
        end,
        item = function(id)
          return id == 22710 and "[Seed of Eternity]" or "[Leggings, Moonwoven]", "Cloth", "INVTYPE_LEGS"
        end,
        class = function(p)
          return p == "Orwyn Hale" and "PALADIN" or "PRIEST"
        end,
      })
      local lines = {}
      for line in csv:gmatch("[^\n]+") do
        lines[#lines + 1] = line
      end
      assert.are.equal(3, #lines)
      assert.truthy(lines[1]:find("^player,date,time,id,item,itemID,itemString,response,votes,class,"))
      assert.are.equal(
        "Brannoc Vale,2026/12/18,22:41:01,1-22710,[Seed of Eternity],22710,item:22710,Soft reserve,0,PRIEST,"
          .. ',,,,,,,1,false,Cloth,INVTYPE_LEGS,"soft reserve, MS 64",',
        lines[2]
      )
      assert.truthy(lines[3]:find('^Orwyn Hale,2026/12/18,22:41:02,2%-22721,"%[Leggings, Moonwoven%]",22721,'))
      assert.truthy(lines[3]:find(',Loot council,0,PALADIN,.*"loot council, 50 GP",$'))
    end)
  end)
end)
