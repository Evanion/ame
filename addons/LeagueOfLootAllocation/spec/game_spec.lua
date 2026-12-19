-- The game layer against a stand-in for the game's API: a resto druid wearing the Resto set, with the Bear set's
-- shoulders in the bank (the user's own case).
local load = require("spec.helpers.load")

local FILES = {
  "Core/Init.lua",
  "Core/Stats.lua",
  "Core/Raids.lua",
  "Core/Pawn.lua",
  "Core/Scales.lua",
  "Core/Items.lua",
  "Core/Procs.lua",
  "Core/Talents.lua",
  "Core/Gear.lua",
  "Core/Caps.lua",
  "Core/Suggest.lua",
  "Core/Usable.lua",
  "Core/Recommend.lua",
  "Core/Enchants.lua",
  "Core/Specs.lua",
  "Core/Upgrade.lua",
  "Core/Lines.lua",
  "Core/Sources.lua",
  "Core/Loadouts.lua",
  "Core/GearScore.lua",
  "Core/Settings.lua",
  "Core/Shopping.lua",
  "@UI",
  "Game/State.lua",
  "Game/Window.lua",
  "Game/GearScore.lua",
}
for i, file in ipairs(FILES) do
  if file == "@UI" then -- the UI's files, from the TOC
    table.remove(FILES, i)
    for j, ui in ipairs(require("spec.helpers.ui")()) do
      table.insert(FILES, i + j - 1, ui)
    end
    break
  end
end

local function stubGame()
  _G.LOLA_DB = {}
  _G.LOLA_Data = {
    items = {
      [1] = { t = 3, q = 3, l = 60, a = 2, st = { [4] = 30 } }, -- resto shoulders: 30 healing
      [2] = { t = 3, q = 3, l = 60, a = 2, st = { [2] = 10 } }, -- bear shoulders: 10 stamina
      [3] = { t = 3, q = 4, l = 60, a = 2, st = { [2] = 20 } }, -- a better tank piece: 20 stamina
      [4] = { t = 3, q = 4, l = 60, a = 3, st = { [2] = 40 } }, -- mail: a druid cannot wear it
      [5] = { t = 13, h = 1, q = 3, l = 60, w = 4, st = { [4] = 20 } }, -- a one-hand mace in the bank
    },
    scales = { ["druid/feralbear/Bear"] = { spec = 3, name = "Bear", w = { [2] = 1 } } },
    enchants = {
      [50] = { t = 3, spell = 500, st = { [4] = 10 } }, -- shoulders: 10 healing
      [51] = { t = 3, spell = 510, st = { [2] = 10 } }, -- shoulders: 10 stamina
    },
    zones = {},
    npcs = {},
    factions = {},
  }
  _G.C_Container = {
    GetContainerNumSlots = function()
      return 0
    end,
  }
  _G.GetRealmName = function()
    return "Forever"
  end
  _G.UnitFactionGroup = function()
    return "Horde"
  end
  _G.UnitClass = function()
    return "Druid", "DRUID"
  end
  _G.UnitLevel = function()
    return 60
  end
  _G.UnitName = function()
    return "Thistlewren"
  end
  _G.UnitGUID = function()
    return "Player-1-0001"
  end
  _G.GetProfessions = function() end
  _G.GetProfessionInfo = function() end
  _G.C_SpecializationInfo = {
    GetSpecialization = function()
      return 1 -- the game's pick; the points say Restoration
    end,
    GetActiveSpecGroup = function()
      return 2 -- dual talents: the secondary group is the active one
    end,
    GetSpecializationInfo = function(index, _, _, _, _, group)
      local points = group == 2 and ({ 7, 0, 44 })[index] or ({ 0, 51, 0 })[index]
      return 0, "", "", 0, "", 0, points
    end,
  }
  _G.C_SkillInfo = {
    GetSkillLineInfoByID = function()
      return {}
    end,
  }
  _G.GetInventoryItemID = function(_, slot)
    return slot == 3 and 1 or nil
  end
  _G.GetInventoryItemLink = function() end
  _G.C_Item = {
    GetItemInfoInstant = function()
      return nil
    end,
    GetItemStats = function()
      return nil
    end,
    GetItemCount = function(id)
      return id == 2 and 0 or 1 -- the bear shoulders are in the bank
    end,
    GetItemInfo = function() end,
  }
  local sets = {
    [10] = { name = "Resto", equipped = true, items = { [3] = 1 } }, -- Forever: no tree assigned
    [11] = { name = "Tank", equipped = false, items = { [3] = 2 } },
    [12] = { name = "Fishing", equipped = false, items = {} },
  }
  _G.C_EquipmentSet = {
    GetEquipmentSetIDs = function()
      return { 10, 11, 12 }
    end,
    GetEquipmentSetInfo = function(id)
      return sets[id].name, 0, id, sets[id].equipped
    end,
    GetEquipmentSetAssignedSpec = function(id)
      return sets[id].tree
    end,
    GetItemIDs = function(id)
      return sets[id].items
    end,
  }
end

describe("the game layer", function()
  local ns
  before_each(function()
    stubGame()
    ns = load(FILES)
  end)

  it("compares with each set that has a spec, under its own scale", function()
    local contexts = ns.State.Contexts()
    assert.equals(2, #contexts) -- Fishing has no spec
    assert.equals(4, contexts[1].spec)
    assert.equals("Resto Druid Forever P1", contexts[1].scale.name)
    assert.equals(3, contexts[2].spec)
    assert.equals("LOLA Bear (survival)", contexts[2].scale.name)
    assert.is_true(contexts[2].away[3])
  end)

  it("calls a tank piece an upgrade while wearing resto, the bear set in the bank", function()
    local item, rows = ns.State.Evaluate(3)
    assert.equals(3, item.id)
    assert.equals("Tank", rows[1].context.name)
    assert.equals(10, rows[1].delta)
  end)

  it("remembers the bank when it is open, and pairs an off hand with a main hand from it", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == -1 and 1 or 0
      end,
      GetContainerItemLink = function(bag)
        return bag == -1 and "|cff0070dd|Hitem:5::::::::60:::::|h[Mace]|h|r" or nil
      end,
    }
    ns.State.ScanBank()
    assert.same({ "|cff0070dd|Hitem:5::::::::60:::::|h[Mace]|h|r" }, ns.State.Bank())
    _G.C_Container.GetContainerNumSlots = function()
      return 0 -- the bank closed: LOLA keeps what it saw
    end
    local mains = ns.State.Mains({}, {})
    assert.equals(5, mains[1].id)
  end)

  it("says false for an item the character cannot wear", function()
    assert.is_false(ns.State.Evaluate(4))
  end)

  it("goes by the game's item types for gear that is not in LOLA Data", function()
    local kind, level, stats
    _G.C_Item.GetItemInfoInstant = function(id)
      return id, "", "", kind[1], 0, kind[2], kind[3]
    end
    _G.C_Item.GetItemInfo = function()
      if level then
        return "Item", "", 2, 10, level
      end
    end
    _G.C_Item.GetItemStats = function()
      return stats
    end
    _G.UnitClass = function()
      return "Priest", "PRIEST"
    end
    _G.C_EquipmentSet.GetEquipmentSetIDs = function()
      return {}
    end
    _G.UnitLevel = function()
      return 12
    end
    local id = 1500
    -- an item of its own each time: with a link (bags, tooltips), and by its id alone (a roll, an offer)
    local function usable(equipLoc, classID, subclassID)
      id, kind = id + 1, { equipLoc, classID, subclassID }
      local linked = ns.State.Evaluate(id, ("|Hitem:%d::::::::12:::::|h[Item]|h"):format(id))
      local bare = ns.State.Evaluate(id)
      assert.equal(linked == false, bare == false)
      return linked ~= false
    end
    level = 8
    for _, loaded in ipairs({ true, false }) do
      stats = loaded and { ITEM_MOD_INTELLECT_SHORT = 2 } or nil
      assert.is_false(usable("INVTYPE_LEGS", 4, 2)) -- leather
      assert.is_false(usable("INVTYPE_LEGS", 4, 3)) -- mail
      assert.is_false(usable("INVTYPE_LEGS", 4, 4)) -- plate
      assert.is_false(usable("INVTYPE_WEAPON", 2, 7)) -- a sword
      assert.is_false(usable("INVTYPE_2HWEAPON", 2, 5)) -- a two-handed mace
      assert.is_false(usable("INVTYPE_RANGED", 2, 2)) -- a bow
      assert.is_false(usable("INVTYPE_SHIELD", 4, 6))
      assert.is_true(usable("INVTYPE_LEGS", 4, 1)) -- cloth
      assert.is_true(usable("INVTYPE_CLOAK", 4, 1))
      assert.is_true(usable("INVTYPE_FINGER", 4, 0))
      assert.is_true(usable("INVTYPE_HOLDABLE", 4, 0))
      assert.is_true(usable("INVTYPE_WEAPON", 2, 4)) -- a mace
      assert.is_true(usable("INVTYPE_2HWEAPON", 2, 10)) -- a staff
      assert.is_true(usable("INVTYPE_RANGEDRIGHT", 2, 19)) -- a wand
    end
    level, stats = 13, { ITEM_MOD_INTELLECT_SHORT = 2 }
    assert.is_false(usable("INVTYPE_LEGS", 4, 1)) -- cloth for a level they have not reached
    level = nil -- the game has not loaded it: asked again, not remembered without its level
    id, kind = id + 1, { "INVTYPE_LEGS", 4, 1 }
    local link = ("|Hitem:%d::::::::12:::::|h[Item]|h"):format(id)
    assert.is_nil(ns.State.Evaluate(id, link))
    level = 13
    assert.is_false(ns.State.Evaluate(id, link))
  end)

  it("asks the game for the type of a data item that has none", function()
    _G.LOLA_Data.items[6] = { t = 7, q = 1, l = 1, st = { [2] = 5 } }
    _G.C_Item.GetItemInfoInstant = function(id)
      return id, "", "", "INVTYPE_HAND", 0, 4, 4
    end
    assert.is_false(ns.State.Evaluate(6))
  end)

  it("keeps a data item's own types when its random suffix takes the stats from the game", function()
    _G.C_Item.GetItemInfoInstant = function(id)
      return id, "", "", "INVTYPE_SHOULDER", 0, 4, 1
    end
    _G.C_Item.GetItemStats = function()
      return { ITEM_MOD_INTELLECT_SHORT = 2 }
    end
    local link = "|Hitem:4::::::1484::60:::::|h[Mail of the Owl]|h"
    assert.equal(3, ns.State.Item(4, link).armorType)
    assert.is_false(ns.State.Evaluate(4, link))
  end)

  it("says false for an item that is not gear, without asking for its stats", function()
    _G.C_Item.GetItemInfoInstant = function(id)
      return id, "Consumable", "Other", "INVTYPE_NON_EQUIP_IGNORE"
    end
    _G.C_Item.GetItemStats = function()
      error("asked for a consumable's stats")
    end
    assert.is_false(ns.State.Evaluate(275688, "|Hitem:275688::::::::60:1484::11:::::::|h[Power Recycler]|h"))
  end)

  it("uses the player's pick for a set, spec and own scale, over the guess", function()
    _G.LOLA_DB.ownScales = { Dreamstate = { name = "Dreamstate", weights = { intellect = 1 } } }
    _G.LOLA_DB.setSpecs = { Resto = { spec = 3 }, Tank = { scale = "Dreamstate" } }
    local contexts = ns.State.Contexts()
    assert.equals(3, contexts[1].spec) -- Resto picked as bear: scored with the Bear scale
    assert.equals("LOLA Bear (survival)", contexts[1].scale.name)
    assert.equals("Dreamstate", contexts[2].scale.name)
  end)

  it("uses the pick for the active talent group without sets", function()
    _G.C_EquipmentSet.GetEquipmentSetIDs = function()
      return {}
    end
    _G.LOLA_DB.groupSpecs = { [2] = { spec = 3 } }
    assert.equals(3, ns.State.Contexts()[1].spec)
  end)

  it("falls back to what is worn under the talents' spec without sets", function()
    _G.C_EquipmentSet.GetEquipmentSetIDs = function()
      return {}
    end
    local contexts = ns.State.Contexts()
    assert.equals(1, #contexts)
    assert.equals(4, contexts[1].spec)
    assert.is_true(contexts[1].worn)
  end)

  it("builds the window: the Resto set's raid loadout, a slot's choices, the set's own gear", function()
    local W = ns.Window
    W.tab = "bis"
    assert.same({}, ns.Layout.Validate(W.Tree()))
    local body = W.Tree().children[3].children
    assert.equals("Set: Resto \194\183 Restoration", body[1].children[1].props.label)
    assert.equals(1, body[2].children[1].children[3].props.id) -- the resto shoulders: the best the data has
    W.picked = 3
    local t = W.Tree()
    assert.same({}, ns.Layout.Validate(t))
    assert.equals("pick", t.children[3].children[2].children[2].id)
    W.picked, W.mode, W.set = nil, "mine", "Tank"
    t = W.Tree()
    assert.same({}, ns.Layout.Validate(t))
    assert.equals(2, t.children[3].children[2].children[1].children[3].props.id)
  end)

  it("lists a slot's enchants, tries one on, and picks again for an item tried on", function()
    local W = ns.Window
    local h = W.handlers
    W.Refresh = function() end
    W.tab = "bis"
    local function shoulders()
      return W.Tree().children[3].children[2].children[1].children[3].props
    end
    assert.equals(50, shoulders().enchant) -- Resto: healing
    h.enchant(3)
    local t = W.Tree()
    assert.same({}, ns.Layout.Validate(t))
    assert.equals("enchantchoice", t.children[3].children[2].children[2].children[2].type)
    assert.is_true(shoulders().enchPicked)
    h.choose(2) -- the stamina one
    assert.equals(51, shoulders().enchant)
    h.back()
    W.Tree()
    W.picked = 3
    W.Tree()
    for i, ch in ipairs(W.choiceRows) do
      if ch.items[1].id == 3 then
        h.choose(i) -- the tank piece tried on: its own best enchant, not the one picked for the other
      end
    end
    assert.equals(3, shoulders().id)
    assert.equals(50, shoulders().enchant)
  end)

  it("keeps loadouts of your own: new from the set, a pick changes it, rename, WoWSims export and import", function()
    local W = ns.Window
    local h = W.handlers
    W.Refresh = function() end
    W.tab, W.set = "bis", "Tank" -- Tank: its shoulders are item 2 (1 is the game's ignored slot)
    W.Tree()
    h.loadout({ key = "act:new" })
    assert.same({}, ns.Layout.Validate(W.Tree()))
    h.editKeep({ text = "Goal" })
    assert.equals("yours:Goal", W.loadout)
    assert.equals(2, _G.LOLA_DB.loadouts.Tank.Goal.slots[3].id)
    W.Tree()
    W.picked = 3
    W.Tree()
    h.choose(1)
    assert.is_number(_G.LOLA_DB.loadouts.Tank.Goal.slots[3].id)
    h.loadout({ key = "act:rename" })
    h.editKeep({ text = "Raid goal" })
    assert.is_nil(_G.LOLA_DB.loadouts.Tank.Goal)
    W.Tree()
    h.loadout({ key = "act:export" })
    local json = W.editing.text
    h.editCancel()
    h.loadout({ key = "act:import" })
    h.editKeep({ text = json })
    assert.equals("yours:Imported", W.loadout)
    assert.same(_G.LOLA_DB.loadouts.Tank["Raid goal"].slots, _G.LOLA_DB.loadouts.Tank.Imported.slots)
    h.loadout({ key = "act:import" })
    h.editKeep({ text = "nonsense" })
    assert.equals("import", W.editing.kind) -- still asking
  end)

  it("shows your GearScore in the title unless another GearScore addon does", function()
    local W = ns.Window
    W.Refresh = function() end
    W.tab = "guide"
    local title = W.Tree().children[1]
    assert.matches("GS", title.props.right)
    _G.C_AddOns = {
      IsAddOnLoaded = function(name)
        return name == "TacoTip"
      end,
    }
    assert.is_nil(W.Tree().children[1].props.right)
    _G.C_AddOns = nil
  end)

  it("opens Compare with an item from a tooltip, tried in its slot", function()
    local W = ns.Window
    W.Show = function() end
    _G.C_Item.GetItemInfoInstant = function()
      return 3, "Armor", "Leather", "INVTYPE_SHOULDER"
    end
    W:CompareItem("item:3")
    assert.equals("compare", W.tab)
    assert.equals(3, W.cmpSlot)
    assert.equals(3, W.tried[3])
  end)

  it("sends the loadout's missing items to Auctionator's shopping list", function()
    local W = ns.Window
    W.Refresh = function() end
    local made
    _G.Auctionator = {
      API = {
        v1 = {
          ConvertToSearchString = function(_, term)
            return term.searchString
          end,
          CreateShoppingList = function(_, name, terms)
            made = { name = name, terms = terms }
          end,
        },
      },
    }
    _G.C_Item.GetItemInfo = function(id)
      return "Item " .. id
    end
    W.tab, W.set = "bis", "Tank"
    local s = W.Tree() and assert(W.loadoutNow)
    assert.truthy(s)
    W.handlers.loadout({ key = "act:shop" })
    _G.Auctionator = nil
    assert.equals("LOLA: " .. W.loadoutNow.name, made.name)
    assert.truthy(W.notice:find("Auctionator"))
  end)

  it("draws the Settings tab, and a check turns its setting off and back on", function()
    local W = ns.Window
    W.Refresh = function() end
    W.tab = "settings"
    assert.same({}, ns.Layout.Validate(W.Tree()))
    local seen = {}
    ns.Settings.OnChange(function(key, on)
      seen[#seen + 1] = key .. "=" .. tostring(on)
    end)
    assert.is_true(ns.Settings.Get("bagArrows"))
    assert.is_false(ns.Settings.Get("minimap"))
    W.handlers.setting({ payload = "bagArrows", checked = false })
    assert.is_false(ns.Settings.Get("bagArrows"))
    assert.is_false(_G.LOLA_DB.settings.bagArrows)
    W.handlers.setting({ payload = "bagArrows", checked = true })
    assert.is_true(ns.Settings.Get("bagArrows"))
    assert.same({ "bagArrows=false", "bagArrows=true" }, seen)
  end)

  it("offers both Bear scales: LOLA's survival one, the default, and WoWSims' threat one", function()
    local bear = {}
    for _, r in ipairs(ns.State.ScaleRefs("DRUID")) do
      if r.spec == 3 then
        bear[#bear + 1] = r.ref
      end
    end
    assert.same({ "preset:3", "wowsims:druid/feralbear/Bear" }, bear)
    assert.equals("preset:3", ns.State.DefaultRef(3))
  end)

  it("works without LOLA Data: the sets and their caps, no scores, every tab drawn", function()
    _G.LOLA_Data = nil
    local contexts = ns.State.Contexts()
    assert.is_true(#contexts > 0)
    assert.is_table(ns.Caps.Status(contexts[1].scale, contexts[1].gear, contexts[1].bonuses))
    assert.is_table(ns.State.ScaleRefs("DRUID"))
    assert.is_false(ns.State.Evaluate(1))
    for _, tab in ipairs({ "bis", "compare", "scales", "guide", "settings" }) do
      ns.Window.tab = tab
      assert.same({}, ns.Layout.Validate(ns.Window.Tree()))
    end
  end)

  it("draws the Guide", function()
    ns.Window.tab = "guide"
    assert.same({}, ns.Layout.Validate(ns.Window.Tree()))
  end)

  it("lists who uses which scale, and keeps a pick", function()
    _G.GetNumSpecGroups = function()
      return 2
    end
    local W = ns.Window
    W.tab = "scales"
    local t = W.Tree()
    assert.same({}, ns.Layout.Validate(t))
    local users = ns.State.Users()
    assert.equals(5, #users) -- three sets, two talent groups
    assert.equals("set:Tank", users[2].key)
    assert.equals(3, users[2].spec)
    assert.equals("preset:3", users[2].scale)
    assert.is_true(users[2].guessed)
    assert.equals("Secondary", users[5].who)
    assert.equals(4, users[5].spec)
    ns.State.Pick("group:2", 2, nil)
    assert.equals(2, ns.State.Users()[5].spec)
    assert.is_false(ns.State.Users()[5].guessed)
  end)

  -- what a tree's column needs: fixed heights and gaps, its growing child counted by its own children
  local function needs(node)
    local sum, n = 0, 0
    for _, c in ipairs(node.children or {}) do
      local meta = c.meta or {}
      sum, n = sum + (meta.h or (c.children and c.type ~= "row" and needs(c)) or 0), n + 1
    end
    return sum + (node.props and node.props.gap or 0) * math.max(0, n - 1)
  end

  it("keeps the Scales tab inside the window, whatever is shown on it", function()
    local tab = ns.ScalesTab
    local function state(users, extra)
      local s = { users = {}, list = {}, rows = {}, own = true, note = "yours", h = 530, selected = "own:1" }
      s.scale = { name = "Mine", weights = {} }
      for i = 1, users do
        s.users[i] = { key = "set:" .. i, who = "Set " .. i, kind = "equipment set", specName = "", scaleName = "" }
      end
      for i = 1, 12 do
        s.list[i] = { ref = "own:" .. i, name = "Scale " .. i, note = "yours" }
      end
      for i = 1, 40 do
        s.rows[i] = { stat = "stat" .. i, label = "Stat " .. i, weight = 0 }
      end
      for k, v in pairs(extra) do
        s[k] = v
      end
      return s
    end
    local full = { suggest = { text = "t", label = "l", n = 1, of = 1 }, export = "x", talents = "y" }
    for users = 0, 12 do
      for _, extra in ipairs({ {}, { suggest = full.suggest }, { export = "x" }, { talents = "y" }, full }) do
        local s = state(users, extra)
        local body = tab.Tree(s)
        local main = table.remove(body)
        local above = needs({ props = { gap = 10 }, children = body }) + 10
        assert.is_true(above + needs(main.children[1]) <= s.h, users .. " users: the scales")
        assert.is_true(above + needs(main.children[2]) <= s.h, users .. " users: the weights")
      end
    end
    assert.equals(7, tab.Fit(state(6, {})).weights)
  end)

  it("scrolls the Scales tab's lists to their ends, and to a scale just made", function()
    local W = ns.Window
    W.Refresh = function() end
    W.tab, W.selected = "scales", "preset:4"
    for _ = 1, 8 do
      W.handlers.newScale()
    end
    local function selectedShown()
      local found = false
      local function find(node)
        found = found or (node.type == "scaleitem" and node.props.on) or false
        for _, c in ipairs(node.children or {}) do
          find(c)
        end
      end
      find(W.Tree())
      return found
    end
    assert.is_true(selectedShown())
    W.handlers.weightScroll({ delta = -100 })
    W.handlers.listScroll({ delta = -100 })
    W.handlers.userScroll({ delta = -100 })
    W.Tree()
    local weights, list = W.wOffset, W.listOffset
    assert.is_true(weights > 0 and weights < 100 and list > 0 and list < 100)
    W.handlers.weightScroll({ delta = 1 })
    W.handlers.listScroll({ delta = 1 })
    W.Tree()
    assert.equals(weights - 3, W.wOffset)
    assert.equals(list - 1, W.listOffset)
  end)

  it("adds the active talents' weight: Bloom with Nature's Splendor makes spirit worth more", function()
    _G.GetNumSpecGroups = function()
      return 2
    end
    _G.IsPlayerSpell = function(id)
      return id == ns.Talents.BLOOM or id == ns.Talents.SPLENDOR
    end
    local scale = ns.State.Contexts()[1].scale
    assert.near(1.4 + 0.76, scale.weights.spirit, 0.01)
    assert.equals("Bloom, with Nature's Splendor's longer HoTs", scale.talents[1].why)
    local W = ns.Window
    W.tab = "scales"
    W.selected = nil
    local found
    local function find(node)
      if node.id == "sc.talents" then
        found = node.props.text
      end
      for _, c in ipairs(node.children or {}) do
        find(c)
      end
    end
    find(W.Tree())
    assert.truthy(found and found:find("Your Secondary talents and race", 1, true))
    _G.IsPlayerSpell = nil
  end)

  it("copies a read-only scale to your own, edits a weight, and imports a Pawn string", function()
    local W = ns.Window
    local h = W.handlers
    W.Refresh = function() end -- no frame in the specs
    W.tab, W.selected = "scales", "preset:4"
    h.copyScale()
    assert.equals("own:Resto Druid Forever P1, my weights", W.selected)
    h.weight({ text = "2.5", payload = "spirit" })
    assert.equals(2.5, _G.LOLA_DB.ownScales["Resto Druid Forever P1, my weights"].weights.spirit)
    h.importScale()
    h.importText({ text = '( Pawn: v1: "Bear": Class=Druid, Stamina=1, Armor=0.12, Wobble=3 )' })
    local t = W.Tree()
    assert.same({}, ns.Layout.Validate(t))
    assert.matches("Wobble=3", t.children[3].children[5].children[1].props.text)
    h.importAdd()
    assert.equals(1, _G.LOLA_DB.ownScales.Bear.weights.stamina)
    assert.same({}, ns.Layout.Validate(W.Tree()))
  end)

  it("compares the loadout's shoulders with the Tank set's, and exports the set for WoWSims", function()
    local W = ns.Window
    W.tab, W.set, W.mode, W.cmpSlot, W.exported = "compare", "Tank", "loadout", 3, true
    local t = W.Tree()
    assert.same({}, ns.Layout.Validate(t))
    local body = t.children[3].children
    assert.equals(2, body[1].children[3].props.id) -- the Tank set's shoulders
    assert.matches('"items":%[{},{},{"id":%d+}', body[3].props.value)
    W.against = "*"
    t = W.Tree()
    assert.same({}, ns.Layout.Validate(t))
    local rows = t.children[3].children[2].props.rows -- the every-set table
    assert.equals("Resto", rows[1].cells[1].text)
    assert.equals("Tank", rows[2].cells[1].text)
    assert.equals(2, rows[2].cells[3].item) -- it would replace the bear shoulders
    assert.equals("up", rows[2].cells[4].color)
    assert.matches("in your bank", rows[2].cells[4].text)
    assert.equals("Fishing", rows[3].cells[1].text) -- a set with no scale is listed, not scored
    assert.equals("not scored", rows[3].cells[4].text)
  end)
end)

describe("Sources and game stats", function()
  local ns = load({ "Core/Stats.lua", "Core/Sources.lua" })

  it("names where an item comes from", function()
    local data =
      { zones = { [230] = { n = "Blackrock Depths" } }, npcs = { [9019] = { n = "Emperor" } }, factions = {} }
    assert.equals("Blackrock Depths · Emperor", ns.Sources.Text({ "d", 9019, 230, 1 }, data))
    assert.equals("Tailoring · crafted", ns.Sources.Text({ "c", 11, 1 }, data))
  end)

  it("reads the game's stat names", function()
    assert.same(
      { intellect = 7, crit = 1, healing = 22 },
      ns.Stats.FromGame({
        ITEM_MOD_INTELLECT_SHORT = 7,
        ITEM_MOD_CRIT_SPELL_RATING_SHORT = 1,
        ITEM_MOD_SPELL_HEALING_DONE_SHORT = 22,
        X = 1,
      })
    )
  end)
end)
