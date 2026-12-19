-- The window: title bar, tabs, the tab's body, the status row. Its layout is data (Core/UI/Bis.lua and the other
-- tabs), drawn by the layout renderer; this file gathers what it shows from the game and handles its actions.
--
--   Window:Toggle(), Window:Show(), Window:Hide(), Window:Refresh(), Window.Clear() (after a game change)
local _, ns = ...
local Kit, Layout, Bis = ns.Kit, ns.Layout, ns.Bis

local Window = { W = 840, H = 640 }
ns.Window = Window

Window.tab, Window.mode, Window.offset = "bis", "loadout", 0
Window.tried = {} -- slot -> item id: a choice picked from a slot's list, shown until the loadout changes
Window.triedEnchant = {} -- slot -> { item, e }: an enchant picked from a slot's enchant list, for that item

local TABS = {
  { id = "bis", label = "Best in slot" },
  { id = "compare", label = "Compare" },
  { id = "scales", label = "Scales" },
  { id = "guide", label = "Guide" },
  { id = "settings", label = "Settings" },
}

local WEAPON_NAMES = {
  [1] = "Axes",
  [2] = "Daggers",
  [3] = "Fist Weapons",
  [4] = "Maces",
  [6] = "Polearms",
  [8] = "Staves",
  [9] = "Swords",
}

-- ------------------------------------------------------------------------------------------------- the data

local allItems
local function items()
  if not allItems then
    allItems = {}
    for id, row in pairs(LOLA_Data and LOLA_Data.items or {}) do
      allItems[#allItems + 1] = ns.Items.FromData(id, row)
    end
    table.sort(allItems, function(a, b)
      return a.id < b.id
    end)
  end
  return allItems
end

local function item(id)
  return ns.State.Item(id) or nil
end

-- the character's own strength, agility, stamina, intellect and spirit, for procs that raise one by a share
local BASE = { "strength", "agility", "stamina", "intellect", "spirit" }
local function ownStats()
  local out = {}
  for i, stat in ipairs(BASE) do
    out[stat] = UnitStat and select(2, UnitStat("player", i)) or nil
  end
  return out
end

local function options()
  local who = ns.State.Character()
  return {
    base = ownStats(),
    class = who.class,
    faction = who.faction,
    level = who.level,
    phase = LOLA_DB.phase or 1,
    professions = who.professions,
    knows = who.knows,
    exists = ns.ItemInfo.Exists,
    bonuses = ns.Gear.Bonuses(LOLA_Data),
    enchants = LOLA_Data.enchants,
    isBoP = function(id)
      local bind = ns.ItemInfo.Bind(id)
      return bind == nil or bind == 1 -- not known yet: as if it binds on pickup, until the game says
    end,
  }
end

-- the enchant that scores best on an item in a slot, for the set's scale and this character
local function bestEnchant(ctx, id, slot)
  local it = id and item(id)
  return it and ns.Enchants.Best(ctx.scale, LOLA_Data.enchants, it, slot, options()) or nil
end

-- slotsOf(loadout, ctx) -> { [slot] = { id, e } }: the loadout with the choices tried on. An item tried on gets
-- the enchant that scores best on it, unless one was picked for it from the enchant list.
local function slotsOf(loadout, ctx)
  local out = {}
  for slot, v in pairs(loadout.slots) do
    out[slot] = { id = v.id, e = v.e }
  end
  for slot, id in pairs(Window.tried) do
    out[slot] = id and { id = id, e = bestEnchant(ctx, id, slot) } or nil
  end
  for slot, t in pairs(Window.triedEnchant) do
    if out[slot] and out[slot].id == t.item then
      out[slot].e = t.e or nil
    end
  end
  return out
end

local built = {} -- context name .. stage -> { loadout, candidates }
function Window.Clear()
  built = {}
end

local function presetLoadout(ctx, stage)
  local key = ctx.name .. "|" .. stage
  if not built[key] then
    local loadout, c = ns.Loadouts.Preset(ctx.scale, items(), stage, options())
    built[key] = { loadout = loadout, candidates = c }
  end
  return built[key].loadout, built[key].candidates
end

local function setLabel(ctx)
  return (ctx.name ~= "" and ctx.name or "Worn gear") .. " \194\183 " .. ns.Specs.Name(ctx.spec)
end

local function loadoutsFor(ctx)
  local list = {}
  for _, stage in ipairs(ns.Recommend.STAGES) do
    list[#list + 1] = (presetLoadout(ctx, stage))
  end
  for _, l in ipairs(ns.Loadouts.WoWSims(ctx.spec, LOLA_Data or {})) do
    list[#list + 1] = l
  end
  for _, l in ipairs(ns.Loadouts.Yours(LOLA_DB.loadouts and LOLA_DB.loadouts[ctx.name])) do
    list[#list + 1] = l
  end
  return list
end

local function source(it)
  if not it then
    return nil
  end
  return ns.Sources.First(it, LOLA_Data or {}, ns.State.Character().faction)
    or "Source not in the data: likely a raid's last bosses"
end

local function owned(id)
  return id and C_Item.GetItemCount(id, true) > 0 or false
end

local function fmt(n)
  return ("%.1f"):format(n)
end

-- ---------------------------------------------------------------------------------------------- the bis tab

-- Crushing(ctx) -> the crushing-blow row for a shield tank's worn gear (the character sheet's numbers), or nil
function Window.Crushing(ctx)
  local spec = ctx.spec
  if spec ~= 8 and spec ~= 17 or not (GetDodgeChance and UnitDefense) then
    return nil
  end
  local base, mod = UnitDefense("player")
  return ns.Caps.Crushing((base or 0) + (mod or 0), GetDodgeChance() or 0, GetParryChance() or 0, GetBlockChance() or 0)
end

local function bisState()
  local contexts = ns.State.Contexts()
  local s = { mode = Window.mode, slots = {}, modelSlots = {}, choices = {}, offset = Window.offset }
  if #contexts == 0 then
    return nil, "LOLA has no scale for your spec: pick one on the Scales tab"
  end
  local ctx = contexts[1]
  s.sets = {}
  for _, c in ipairs(contexts) do
    s.sets[#s.sets + 1] = { key = c.name, label = setLabel(c) }
    if c.name == Window.set then
      ctx = c
    end
  end
  s.set, s.setLabel = ctx.name, "Set: " .. setLabel(ctx)

  local list = loadoutsFor(ctx)
  local loadout = list[1]
  s.loadouts = {}
  local lastBy
  for _, l in ipairs(list) do
    if l.by ~= lastBy then
      local head = ({ preset = "LOLA", wowsims = "WoWSims", yours = "Yours" })[l.by]
      s.loadouts[#s.loadouts + 1] = { head = true, key = "head." .. l.by, label = head }
      lastBy = l.by
    end
    s.loadouts[#s.loadouts + 1] = { key = l.key, label = l.name }
    if l.key == Window.loadout then
      loadout = l
    end
  end
  s.loadout, s.loadoutLabel = loadout.key, "Loadout: " .. loadout.name
  local actions = { { "new", "New, from my set" }, { "copy", "Copy this loadout" } }
  if loadout.by == "yours" then
    actions[#actions + 1] = { "rename", "Rename" }
    actions[#actions + 1] = { "delete", "Delete" }
  end
  actions[#actions + 1] = { "import", "Import from WoWSims" }
  actions[#actions + 1] = { "export", "Export for WoWSims" }
  local target = ns.Shopping.Targets(_G)[1]
  if target then
    actions[#actions + 1] = { "shop", "Shopping list of what's missing" }
  end
  s.loadouts[#s.loadouts + 1] = { divider = true, key = "divider" }
  for _, a in ipairs(actions) do
    s.loadouts[#s.loadouts + 1] = { button = true, key = "act:" .. a[1], label = a[2] }
  end
  s.editing = Window.editing

  -- what the slots show
  local shown, count, have = {}, 0, 0
  if Window.mode == "mine" then
    for slot, it in pairs(ctx.gear) do
      local enchant = it.link and tonumber(it.link:match("item:%d+:(%d+)"))
      shown[slot] = { id = it.id, enchant = enchant ~= 0 and enchant or nil }
    end
  else
    for slot, v in pairs(slotsOf(loadout, ctx)) do
      shown[slot] = { id = v.id, enchant = v.e }
    end
  end
  for slot, v in pairs(shown) do
    local it = item(v.id)
    v.source = source(it)
    v.owned = owned(v.id)
    s.slots[slot] = v
    s.modelSlots[slot] = v.id
    if slot ~= 4 and slot ~= 19 then
      count = count + 1
      have = have + (v.owned and 1 or 0)
    end
  end

  -- the scores: the loadout against the set
  local gear = {}
  for slot, v in pairs(shown) do
    gear[slot] = item(v.id)
  end
  local score = ns.Gear.Score(ctx.scale, gear, ctx.bonuses)
  s.caps = ns.Caps.Status(ctx.scale, Window.mode == "mine" and ctx.gear or gear, ctx.bonuses)
  if Window.mode == "mine" and ctx.worn then
    local crush = Window.Crushing(ctx)
    s.caps[#s.caps + 1] = crush
  end
  s.capsSub = Window.mode == "mine" and (ctx.name ~= "" and ("your %s set"):format(ctx.name) or "what you wear")
    or loadout.name
  local mine = ns.Gear.Score(ctx.scale, ctx.gear, ctx.bonuses)
  if Window.mode == "mine" then
    s.score = Kit.Color("dim", "Score ") .. fmt(mine)
  else
    local pct = score > 0 and math.floor(mine / score * 100 + 0.5) or 0
    s.score = Kit.Color("dim", "Score ")
      .. fmt(score)
      .. Kit.Color(
        "dim",
        (" \194\183 %s %s (%d%%)"):format(ctx.name ~= "" and ctx.name .. " set" or "worn", fmt(mine), pct)
      )
  end

  -- an enchant slot opened: every enchant for its item, ranked
  local enchSlot = Window.pickedEnchant
  local enchItem = enchSlot and shown[enchSlot] and item(shown[enchSlot].id)
  if enchItem then
    local ranked = ns.Enchants.List(ctx.scale, LOLA_Data.enchants, enchItem, enchSlot, options())
    local current = shown[enchSlot].enchant
    for i, row in ipairs(ranked) do
      local e = LOLA_Data.enchants[row.id]
      local from = ns.Sources.First({ sources = e.src }, LOLA_Data, ns.State.Character().faction)
        or (e.item and "Applied with an item" or "Source not in the data")
      local gives = ns.Enchants.Text(e, ns.Compare.StatName)
      s.choices[i] = {
        spell = e.spell,
        name = e.n,
        item = e.item,
        note = gives ~= "" and (gives .. " \194\183 " .. from) or from,
        score = row.score > 0 and fmt(row.score) or "\226\128\148", -- a dash: the scale weighs none of it
        picked = row.id == current,
      }
    end
    Window.choiceRows = ranked
    s.pickedEnchant = enchSlot
    s.title = Bis.NAMES[enchSlot] .. " enchant \194\183 every choice"
    s.subtitle = ("for %s, by your %s score"):format(
      C_Item.GetItemInfo(enchItem.id) or "this item",
      ns.Specs.Name(ctx.spec)
    )
    s.footnote = "Enchants that fit the item and your class \194\183 proc and speed enchants are not scored"
  elseif enchSlot then
    Window.pickedEnchant = nil
  end

  -- a slot opened: every choice, ranked
  if Window.picked then
    local stage = loadout.stage or "raid"
    local _, c = presetLoadout(ctx, stage)
    local weapons = Window.picked == 16 or Window.picked == 17
    local around = { gear = gear, scale = ctx.scale, bonuses = ctx.bonuses }
    local choices = ns.Recommend.Choices(c, Window.picked, 60, around)
    local names = {}
    for i, ch in ipairs(choices) do
      local ids, notes, learn = {}, {}, nil
      for j, it in ipairs(ch.items) do
        ids[j] = it.id
        notes[#notes + 1] = (owned(it.id) and Kit.Color("accent", "Owned") .. " \194\183 " or "") .. (source(it) or "")
        learn = learn or (ch.learn[j] and ("Learn %s from a weapon master"):format(WEAPON_NAMES[ch.learn[j]] or "it"))
      end
      local current = shown[Window.picked]
      s.choices[i] = {
        ids = ids,
        note = learn or table.concat(notes, ", "),
        learn = learn ~= nil,
        score = fmt(ch.score),
        picked = current ~= nil and current.id == ids[1],
      }
      names[i] = ch
    end
    Window.choiceRows = names
    s.picked = Window.picked
    s.title = (weapons and "Weapons" or Bis.NAMES[Window.picked]) .. " \194\183 every choice"
    s.subtitle = (weapons and "both hands, " or "")
      .. "by your "
      .. ns.Specs.Name(ctx.spec)
      .. " score, set bonuses counted"
    s.footnote = ("Items you can use at level %d, or learn to use \194\183 %s"):format(
      ns.State.Character().level,
      ns.Loadouts.NAMES[stage]
    )
  end

  local by = ({ preset = "LOLA's", wowsims = "WoWSims'", yours = "yours," })[loadout.by]
  local hint = loadout.by == "yours" and "to change it" or "for every choice"
  s.left = Window.mode == "mine" and "Your set, as the Equipment Manager has it"
    or (Kit.Color("text", have) .. (" of %d owned \194\183 click a slot %s"):format(count, hint))
  s.left = Window.notice or s.left
  s.right = ("Loadout: %s %s, from your %s scale"):format(by, loadout.name, ns.Specs.Name(ctx.spec))
  Window.ctx, Window.loadoutNow = ctx, loadout
  return s
end

-- ------------------------------------------------------------------------------------------------ compare tab

local function setSize(setId)
  local n = 0
  for _, row in pairs(LOLA_Data and LOLA_Data.items or {}) do
    n = n + (row.set == setId and 1 or 0)
  end
  return n
end

local function compareState()
  local s = bisState() -- the set, loadout and what each slot holds
  if not s then
    return nil
  end
  local ctx, loadout = Window.ctx, Window.loadoutNow
  local slot = Window.cmpSlot or Window.picked or 1
  local trying = Window.tried[slot] or (loadout.slots[slot] and loadout.slots[slot].id)
  local worn = ctx.gear[slot]
  local c = { set = Window.against or s.set, setName = ctx.name ~= "" and ctx.name or "Worn", slot = tostring(slot) }
  c.sets = { { key = "*", label = "every set" } }
  for _, o in ipairs(s.sets) do
    c.sets[#c.sets + 1] = o
  end
  c.slots = {}
  for _, n in ipairs(Bis.SCORED) do
    c.slots[#c.slots + 1] = { key = tostring(n), label = Bis.NAMES[n] }
  end
  c.slotLabel = Bis.NAMES[slot]
  c.worn, c.trying = worn and worn.id, trying or nil
  local pieces = ns.Gear.SetPieces(ctx.gear)
  c.rows = ns.Compare.Rows(ctx.scale, worn, trying and item(trying), slot, {
    pieces = function(id)
      return pieces[id] or 0
    end,
    setSize = setSize,
    setName = function(id)
      return C_Item.GetItemSetInfo and C_Item.GetItemSetInfo(id) or "Set"
    end,
  })
  c.canEquip = trying ~= nil and C_Item.GetItemCount(trying, false) > 0
  if Window.exported then
    local gear = {}
    for n, it in pairs(ctx.gear) do
      local enchant = it.link and tonumber(it.link:match("item:%d+:(%d+)"))
      gear[n] = { id = it.id, enchant = enchant ~= 0 and enchant or nil }
    end
    if trying then
      gear[slot] = { id = trying }
    end
    c.export = ns.Compare.Export(gear)
  end
  if Window.against == "*" then
    c.setName = "every set"
    c.every = {}
    local it = trying and item(trying)
    local scored = {}
    for _, context in ipairs(ns.State.Contexts()) do
      scored[context.name] = true
      local row = it and ns.Upgrade.Evaluate(it, { context })[1]
      local r = {
        name = context.name ~= "" and context.name or "Worn",
        scale = context.scale.name or ns.Specs.Name(context.spec),
        scored = true,
      }
      if row then
        local replaced = row.replaced[row.slot] or select(2, next(row.replaced))
        r.replaces = replaced and replaced.id
        if row.delta > 0.05 then
          r.good = true
        elseif row.delta < -0.05 then
          r.good = false
        end
        r.change = ("%s%.1f"):format(row.delta >= 0 and "+" or "", row.delta)
        if replaced and context.away and context.away[row.slot] then
          r.change = r.change .. " \194\183 in your bank"
        end
      else
        r.change = it and "has it, or it does not fit" or "nothing to try"
      end
      c.every[#c.every + 1] = r
    end
    for _, u in ipairs(ns.State.Users()) do
      if u.key:find("^set:") and not scored[u.who] then
        c.every[#c.every + 1] = { name = u.who, scale = "no scale", change = "not scored" }
      end
    end
  end
  Window.cmpTrying = trying
  return c, s
end

-- ------------------------------------------------------------------------------------------------- scales tab

Window.wOffset, Window.listOffset, Window.userOffset = 0, 0, 0

local function scalesState()
  local who = ns.State.Character()
  local refs = ns.State.ScaleRefs(who.class)
  local byRef = {}
  for _, r in ipairs(refs) do
    byRef[r.ref] = r
  end
  local specs, seen = {}, {}
  for _, spec in ipairs(ns.Specs.TREES[who.class] or {}) do
    if not seen[spec] then
      seen[spec], specs[#specs + 1] = true, spec
    end
  end
  if who.class == "DRUID" then
    specs = { 1, 2, 3, 4 } -- Feral is both cat and bear
  end
  local s = { users = {}, list = refs, h = Window.H - 110 } -- less the title, tabs, status row and padding
  for _, u in ipairs(ns.State.Users()) do
    u.specName = u.spec and ns.Specs.Name(u.spec) or "No spec"
    local r = u.scale and byRef[u.scale]
    u.scaleName = r
        and (r.name .. " \194\183 " .. (r.source == "preset" and "LOLA" or r.source == "wowsims" and "WoWSims" or "yours"))
      or "No scale"
    u.specOptions, u.scaleOptions = {}, {}
    for _, spec in ipairs(specs) do
      u.specOptions[#u.specOptions + 1] = { key = u.key .. "|" .. spec, label = ns.Specs.Name(spec) }
    end
    for _, ref in ipairs(refs) do
      u.scaleOptions[#u.scaleOptions + 1] = { key = u.key .. "|" .. ref.ref, label = ref.name, note = ref.note }
    end
    s.users[#s.users + 1] = u
  end
  Window.selected = Window.selected and byRef[Window.selected] and Window.selected
    or (s.users[1] and s.users[1].scale)
    or (refs[1] and refs[1].ref)
  s.selected = Window.selected
  local r = byRef[s.selected]
  s.scale = (r and ns.State.Scale(r.ref)) or { name = "No scale", weights = {} }
  s.own = r ~= nil and r.source == "yours"
  s.note = r
      and (r.source == "preset" and "LOLA's, read-only" or r.source == "wowsims" and "WoWSims', read-only" or "yours")
    or ""
  s.rows = ns.ScalesTab.Rows(s.scale, s.own)
  for _, u in ipairs(s.users) do -- what the talents add to this scale where a set or group uses it (Core/Talents.lua)
    local group = tonumber(u.key:match("^group:(%d+)$") or "") or (u.spec and ns.State.GroupFor(u.spec))
    if group and u.scale == s.selected and not s.talents then
      local adds = ns.Talents.Adds(s.scale, ns.State.Known(group), ns.State.Race())
      s.talents = ns.Talents.Text(adds, group == 1 and "Primary" or "Secondary", ns.ScalesTab.Label, function(part)
        return ns.Kit.Color("text", part)
      end)
    end
  end
  s.suggest = Window.Suggestions(who, s.users, byRef)
  if Window.exportScale then
    s.export = ns.Pawn.Format(s.scale)
  end
  local fit = ns.ScalesTab.Fit(s)
  if Window.reveal then -- a scale just made: scroll the list to it
    for i, ref in ipairs(refs) do
      if ref.ref == s.selected then
        Window.listOffset = math.min(math.max(Window.listOffset, i - fit.list), i - 1)
      end
    end
    Window.reveal = nil
  end
  local function clamp(offset, count, shown)
    return math.max(0, math.min(offset, count - shown))
  end
  Window.userOffset = clamp(Window.userOffset, #s.users, fit.users)
  Window.listOffset = clamp(Window.listOffset, #refs, fit.list)
  Window.wOffset = clamp(Window.wOffset, #s.rows, fit.weights)
  s.userOffset, s.listOffset, s.offset = Window.userOffset, Window.listOffset, Window.wOffset
  if Window.import then
    local im = { text = Window.import.text or "", rows = {} }
    local scale, unknown = ns.Pawn.Parse(im.text)
    if scale then
      for _, row in ipairs(ns.ScalesTab.Rows(scale, false)) do
        im.rows[#im.rows + 1] = row
      end
      im.ok = #im.rows > 0
      im.note = ('Named "%s"%s.'):format(scale.name, scale.class and (", for " .. scale.class) or "")
        .. (#unknown > 0 and (" Skipped, not known to LOLA: " .. table.concat(unknown, ", ")) or "")
      Window.import.scale = scale
    else
      im.note = im.text == "" and "" or ("LOLA cannot read it: " .. tostring(unknown))
      Window.import.scale = nil
    end
    s.import = im
  end
  local active
  for _, u in ipairs(s.users) do
    if u.kind:find("active", 1, true) then
      active = u
    end
  end
  s.left = active and ("Scale %s \194\183 from your %s talents"):format(Kit.Color("text", active.scaleName), active.who)
    or ""
  return s
end

local function uniqueName(base)
  LOLA_DB.ownScales = LOLA_DB.ownScales or {}
  local name, n = base, 2
  while LOLA_DB.ownScales[name] do
    name, n = base .. " " .. n, n + 1
  end
  return name
end

-- addOwn(scale, name, spec, from?): a scale of the player's own; from: the reference of LOLA's or WoWSims' scale it
-- copies, kept with the weights as they were, so a later change to that scale can be suggested (Core/Suggest.lua)
local function addOwn(scale, name, spec, from)
  local copy = { name = uniqueName(name), specId = spec, weights = {} }
  for k, v in pairs(scale.weights or {}) do
    copy.weights[k] = v
  end
  if from and not from:match("^own:") then
    copy.from, copy.base = from, {}
    for k, v in pairs(scale.weights or {}) do
      copy.base[k] = v
    end
  end
  LOLA_DB.ownScales[copy.name] = copy
  Window.selected = "own:" .. copy.name
  Window.wOffset, Window.reveal = 0, true
  ns.State.Clear()
  Window.Clear()
end

-- ---------------------------------------------------------------------------------------------------- the tree

local function placeholder(text) -- a tab with nothing to show yet: why
  return {
    {
      id = "soon",
      type = "text",
      props = { text = text, color = "dim", justify = "CENTER", wrap = true },
      meta = { grow = 1 },
    },
  }
end

local NEEDS_DATA = { bis = true, compare = true, scales = true }

function Window.Tree()
  local body, left, right
  if NEEDS_DATA[Window.tab] and not LOLA_Data then
    body, right = ns.NoData.Tree(), ns.NoData.STATUS
  elseif Window.tab == "bis" then
    local s, problem = bisState()
    if s then
      body, left, right = Bis.Tree(s), s.left, s.right
    else
      body = placeholder(problem)
    end
  elseif Window.tab == "compare" then
    local c, s = compareState()
    if c then
      body, left = ns.Compare.Tree(c), s.right
      right = "Score under your " .. ns.Specs.Name(Window.ctx.spec) .. " scale"
    else
      body = placeholder("LOLA has no scale for your spec: pick one on the Scales tab")
    end
  elseif Window.tab == "scales" then
    local sc = scalesState()
    body, left = ns.ScalesTab.Tree(sc), sc.left
  elseif Window.tab == "settings" then
    body = ns.SettingsTab.Tree(ns.Settings.Get)
  else
    body = ns.Guide.Tree({ offset = Window.guideOffset })
  end
  -- your GearScore in the title, unless another GearScore addon shows it
  local gsText, stripe
  if ns.GearScoreLive then
    -- the title's stripe is your GearScore's colour, always; the number only when no other addon shows it
    stripe = { ns.GearScore.Color(ns.GearScoreLive.Entry("player").score) }
  end
  if ns.GearScoreLive and not ns.GearScoreLive.Other() then
    local me = ns.GearScoreLive.Entry("player")
    gsText = ("|cff9a9fa8GS|r |cff%s%d|r |cff9a9fa8\194\183 iLvl %d|r"):format(
      ns.GearScore.Hex(me.score),
      me.score,
      me.ilvl
    )
  end
  local data = LOLA_Data and LOLA_Data.meta
  return {
    id = "window",
    type = "column",
    children = {
      {
        id = "title",
        type = "titlebar",
        props = { title = "LOLA", action = "close", right = gsText, stripe = stripe },
        meta = { h = 36 },
      },
      { id = "tabs", type = "tabs", props = { tabs = TABS, active = Window.tab, action = "tab" }, meta = { h = 28 } },
      {
        id = "body." .. Window.tab,
        type = "column",
        props = { gap = 10, pad = 10 },
        meta = { grow = 1 },
        children = body,
      },
      {
        id = "status",
        type = "statusbar",
        props = {
          left = left or "",
          right = right or (data and ("Item data: WoWSims Forever, %s"):format(data.date or "") or ""),
        },
        meta = { h = 26 },
      },
    },
  }
end

-- ------------------------------------------------------------------------------------------------- actions

local handlers = {}

-- Suggestions(who, users, byRef) -> the one suggestion to show ({ text, label, n, of }), or nil: a talent group's
-- spec or scale that no longer fits its talents, and copies of a scale LOLA has changed since (Core/Suggest.lua).
-- Dismissed ones stay hidden until what they say changes.
local function suggestLabel(stat, w, valueOnly)
  local v = ns.Stats.PawnWeight(stat, w)
  local text = math.abs(v) >= 10 and ("%g"):format(math.floor(v * 10 + 0.5) / 10) or ("%.2f"):format(v)
  return valueOnly and text or (ns.Compare.StatName(stat):gsub(" rating$", "") .. " " .. text)
end

function Window.Suggestions(who, users, byRef)
  LOLA_DB.dismissed = LOLA_DB.dismissed or {}
  local list = {}
  local function add(sug)
    if sug and not LOLA_DB.dismissed[sug.id] then
      list[#list + 1] = sug
    end
  end
  for _, u in ipairs(users) do
    if u.group then
      u.treeName = ns.Specs.TreeName(who.class, u.tree)
      add(ns.Suggest.Spec(u, ns.Specs.Name))
      local want = u.spec and ns.Scales.DefaultRef(u.spec, u.tree, LOLA_Data and LOLA_Data.scales)
      local p, w = u.pickedScale and byRef[u.pickedScale], want and byRef[want]
      add(ns.Suggest.Tree(u, want, w and w.name, p and p.name, p and p.spec, ns.Scales.BY_TREE[u.spec]))
    end
  end
  local names = {}
  for name, own in pairs(LOLA_DB.ownScales or {}) do
    if own.from then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  for _, name in ipairs(names) do
    local own = LOLA_DB.ownScales[name]
    add(ns.Suggest.Update(name, own, ns.State.Scale(own.from), suggestLabel))
  end
  Window.suggestions = list
  if #list == 0 then
    return nil
  end
  Window.suggestAt = math.min(Window.suggestAt or 1, #list)
  local sug = list[Window.suggestAt]
  return { text = sug.text, label = sug.label, n = Window.suggestAt, of = #list }
end

function handlers.applySuggest()
  local sug = Window.suggestions and Window.suggestions[Window.suggestAt or 1]
  local a = sug and sug.apply
  if not a then
    return
  end
  if a.own then
    local own = LOLA_DB.ownScales and LOLA_DB.ownScales[a.own]
    local default = own and ns.State.Scale(own.from)
    if default then
      own.weights = ns.Suggest.Merge(own.weights, own.base, default.weights)
      own.base = {}
      for k, v in pairs(default.weights) do
        own.base[k] = v
      end
    end
  else
    ns.State.Pick(a.key, a.spec, a.scale)
  end
  ns.State.Clear()
  Window.Clear()
  Window:Refresh()
end

function handlers.dismissSuggest()
  local sug = Window.suggestions and Window.suggestions[Window.suggestAt or 1]
  if sug then
    LOLA_DB.dismissed = LOLA_DB.dismissed or {}
    LOLA_DB.dismissed[sug.id] = true
  end
  Window:Refresh()
end

function handlers.nextSuggest()
  local n = #(Window.suggestions or {})
  Window.suggestAt = n > 0 and ((Window.suggestAt or 1) % n) + 1 or 1
  Window:Refresh()
end

Window.handlers = handlers -- the specs call them as the widgets would

function handlers.close()
  Window:Hide()
end

function handlers.moved()
  local f = Window.frame
  local point, _, to, x, y = f:GetPoint(1)
  LOLA_DB.window = { point = point, to = to, x = x, y = y }
end

-- a check on the Settings tab: its key, on or off
function handlers.setting(p)
  ns.Settings.Set(p.payload, p.checked)
  Window:Refresh()
end

function handlers.tab(id)
  Window.notice = nil
  Window.tab, Window.exported, Window.import, Window.exportScale = id, false, nil, false
  Window:Refresh()
end

function handlers.set(p)
  Window.set, Window.loadout, Window.picked, Window.tried, Window.editing = p.key, nil, nil, {}, nil
  Window.pickedEnchant, Window.triedEnchant = nil, {}
  Window:Refresh()
end

local function mine()
  local set = Window.ctx and Window.ctx.name or ""
  LOLA_DB.loadouts = LOLA_DB.loadouts or {}
  LOLA_DB.loadouts[set] = LOLA_DB.loadouts[set] or {}
  return LOLA_DB.loadouts[set]
end

local function freeName(base)
  local stored, name, n = mine(), base, 2
  while stored[name] do
    name, n = base .. " " .. n, n + 1
  end
  return name
end

-- the menu's plain rows: New, Copy, Rename and Import ask for a name or text in the toolbar
local ACTIONS = {
  new = function()
    Window.editing = { kind = "new", text = freeName("My set's goal"), hint = "Name your loadout" }
  end,
  copy = function()
    Window.editing = { kind = "copy", text = freeName(Window.loadoutNow.name .. ", mine"), hint = "Name your loadout" }
  end,
  rename = function()
    Window.editing = { kind = "rename", text = Window.loadoutNow.name, hint = "Name your loadout" }
  end,
  delete = function()
    mine()[Window.loadoutNow.name] = nil
    Window.loadout = nil
  end,
  import = function()
    Window.editing =
      { kind = "import", text = "", placeholder = '{"items":[{"id":...}]}', hint = "Paste WoWSims' gear JSON" }
  end,
  -- what you don't own and could buy, as a list in the shopping-list addon; the status row says how many
  shop = function()
    local target = ns.Shopping.Targets(_G)[1]
    if not target then
      return
    end
    local ids = ns.Shopping.Missing(slotsOf(Window.loadoutNow, Window.ctx), owned, function(id)
      return select(14, C_Item.GetItemInfo(id))
    end)
    local list = "LOLA: " .. Window.loadoutNow.name
    local sent = ns.Shopping.Send(_G, target.key, list, ids, function(id)
      return (C_Item.GetItemInfo(id))
    end)
    if not sent then
      Window.notice = Kit.Color("down", target.label .. " could not take the list")
      return
    end
    ns.Shopping.Open(_G, target.key, list)
    Window.notice = ("%s in %s's list %s"):format(
      Kit.Color("text", sent .. (sent == 1 and " item" or " items")),
      target.label,
      Kit.Color("text", list)
    )
    if sent < #ids then -- Auctionator searches by name: names the game has not sent yet are left out
      Window.notice = Window.notice .. (" \194\183 %d still loading: again in a moment"):format(#ids - sent)
    end
  end,
  export = function()
    local gear = {}
    for slot, v in pairs(slotsOf(Window.loadoutNow, Window.ctx)) do
      gear[slot] = { id = v.id, enchant = v.e }
    end
    Window.editing = { kind = "export", text = ns.Compare.Export(gear), hint = "Ctrl+C copies it", keep = "Done" }
  end,
}

function handlers.loadout(p)
  local act = p.key:match("^act:(%a+)$")
  Window.notice = nil
  if act then
    if ACTIONS[act] and Window.loadoutNow then
      ACTIONS[act]()
    end
  else
    Window.loadout, Window.tried, Window.offset = p.key, {}, 0
    Window.pickedEnchant, Window.triedEnchant = nil, {}
  end
  Window:Refresh()
end

function handlers.guideScroll(p)
  local last = #ns.Guide.SECTIONS - 1
  Window.guideOffset = math.max(0, math.min(last, (Window.guideOffset or 0) - p.delta))
  Window:Refresh()
end

function handlers.editText(p)
  if Window.editing then
    Window.editing.text = p.text
  end
end

function handlers.editKeep(p)
  local e = Window.editing
  if not e then
    return
  end
  local text = ((p and p.text) or e.text or ""):match("^%s*(.-)%s*$")
  local stored = mine()
  if e.kind == "export" then
    Window.editing = nil
  elseif e.kind == "import" then
    local slots = ns.Loadouts.FromWoWSims(text)
    if not slots then
      e.text, e.hint = text, Kit.Color("down", "Not WoWSims' gear JSON")
      Window:Refresh()
      return
    end
    local name = freeName("Imported")
    stored[name] = { slots = slots }
    Window.loadout, Window.editing = "yours:" .. name, nil
  elseif text ~= "" then
    if e.kind == "rename" then
      local old = Window.loadoutNow.name
      if text ~= old then
        text = freeName(text)
        stored[text], stored[old] = stored[old], nil
      end
    elseif e.kind == "new" then
      local slots = {}
      for slot, it in pairs(Window.ctx.gear) do
        slots[slot] = { id = it.id }
      end
      text = freeName(text)
      stored[text] = { slots = slots }
    else -- copy
      text = freeName(text)
      stored[text] = { slots = slotsOf(Window.loadoutNow, Window.ctx) }
    end
    Window.loadout, Window.editing, Window.tried = "yours:" .. text, nil, {}
    Window.triedEnchant = {}
  end
  Window:Refresh()
end

function handlers.editCancel()
  Window.editing = nil
  Window:Refresh()
end

function handlers.mode(p)
  Window.mode, Window.picked, Window.pickedEnchant = p.key, nil, nil
  Window:Refresh()
end

-- the small enchant slot: its enchants listed in place of the model; again, the model back
function handlers.enchant(n)
  Window.pickedEnchant = Window.pickedEnchant ~= n and n or nil
  Window.picked, Window.offset = nil, 0
  Window:Refresh()
end

function handlers.slot(n)
  Window.pickedEnchant = nil
  Window.picked = Window.picked ~= n and n or nil
  if n == 17 and Window.picked then
    Window.picked = 16 -- both hands are one list
  end
  Window.offset = 0
  Window:Refresh()
end

function handlers.cmpSlot(p)
  Window.cmpSlot, Window.exported = tonumber(p.key), false
  Window:Refresh()
end

function handlers.against(p)
  if p.key == "*" then
    Window.against = "*"
  else
    Window.against, Window.set, Window.loadout, Window.tried = nil, p.key, nil, {}
    Window.triedEnchant = {}
  end
  Window.exported = false
  Window:Refresh()
end

function handlers.export()
  Window.exported = true
  Window:Refresh()
end

function handlers.equip()
  if Window.cmpTrying and C_Item.EquipItemByName and not InCombatLockdown() then
    C_Item.EquipItemByName(Window.cmpTrying)
  end
end

-- Compare from a slot's list: what the slot shows now
-- the slot an item goes in, from its equip location (rings and trinkets: the first of the two)
local SLOT_OF = {
  INVTYPE_HEAD = 1,
  INVTYPE_NECK = 2,
  INVTYPE_SHOULDER = 3,
  INVTYPE_CHEST = 5,
  INVTYPE_ROBE = 5,
  INVTYPE_WAIST = 6,
  INVTYPE_LEGS = 7,
  INVTYPE_FEET = 8,
  INVTYPE_WRIST = 9,
  INVTYPE_HAND = 10,
  INVTYPE_FINGER = 11,
  INVTYPE_TRINKET = 13,
  INVTYPE_CLOAK = 15,
  INVTYPE_WEAPON = 16,
  INVTYPE_2HWEAPON = 16,
  INVTYPE_WEAPONMAINHAND = 16,
  INVTYPE_WEAPONOFFHAND = 17,
  INVTYPE_SHIELD = 17,
  INVTYPE_HOLDABLE = 17,
  INVTYPE_RANGED = 18,
  INVTYPE_RANGEDRIGHT = 18,
  INVTYPE_THROWN = 18,
  INVTYPE_RELIC = 18,
}

-- CompareItem(link): the Compare tab with this item tried in its slot (the key binding, from a tooltip)
function Window:CompareItem(link)
  local id, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
  local slot = SLOT_OF[equipLoc]
  if not id or not slot then
    return
  end
  Window.tried[slot] = id
  Window.cmpSlot, Window.tab, Window.exported = slot, "compare", false
  Window:Show()
end

function handlers.compare()
  Window.cmpSlot, Window.tab, Window.exported = Window.picked, "compare", false
  Window:Refresh()
end

local function split(key)
  local who, value = key:match("^(.-)|(.*)$")
  return who, value
end

function handlers.pickSpec(p)
  local who, spec = split(p.key)
  ns.State.Pick(who, tonumber(spec), nil)
  Window.Clear()
  Window:Refresh()
end

function handlers.pickScale(p)
  local who, ref = split(p.key)
  ns.State.Pick(who, nil, ref)
  Window.Clear()
  Window:Refresh()
end

function handlers.pickList(ref)
  Window.selected, Window.wOffset, Window.exportScale = ref, 0, false
  Window:Refresh()
end

-- the Scales tab's three lists; scalesState keeps the offsets within what there is to show
function handlers.userScroll(p)
  Window.userOffset = Window.userOffset - p.delta
  Window:Refresh()
end

function handlers.listScroll(p)
  Window.listOffset = Window.listOffset - p.delta
  Window:Refresh()
end

function handlers.weightScroll(p)
  Window.wOffset = Window.wOffset - p.delta * 3
  Window:Refresh()
end

function handlers.weight(p)
  local own = Window.selected and ns.State.Scale(Window.selected)
  local value = tonumber(p.text)
  if own and own.source == "yours" and value then
    own.weights[p.payload] = value ~= 0 and ns.Stats.RatingWeight(p.payload, value) or nil
    ns.State.Clear()
    Window.Clear()
  end
  Window:Refresh()
end

function handlers.copyScale()
  local scale = Window.selected and ns.State.Scale(Window.selected)
  if scale then
    addOwn(scale, scale.name .. ", my weights", scale.specId, Window.selected)
  end
  Window:Refresh()
end

function handlers.newScale()
  local scale = Window.selected and ns.State.Scale(Window.selected)
  addOwn({ weights = {} }, "New scale", scale and scale.specId)
  Window:Refresh()
end

function handlers.deleteScale()
  local name = Window.selected and Window.selected:match("^own:(.+)$")
  if name and LOLA_DB.ownScales then
    LOLA_DB.ownScales[name] = nil
    Window.selected = nil
    ns.State.Clear()
    Window.Clear()
  end
  Window:Refresh()
end

function handlers.exportScale()
  Window.exportScale = not Window.exportScale
  Window:Refresh()
end

function handlers.importScale()
  Window.import = { text = "" }
  Window:Refresh()
end

function handlers.importText(p)
  if Window.import then
    Window.import.text = p.text
    Window:Refresh()
  end
end

function handlers.importAdd()
  local im = Window.import
  if im and im.scale then
    local spec = Window.selected and ns.State.Scale(Window.selected)
    addOwn(im.scale, im.scale.name, spec and spec.specId)
  end
  Window.import = nil
  Window:Refresh()
end

function handlers.importCancel()
  Window.import = nil
  Window:Refresh()
end

function handlers.back()
  Window.picked, Window.pickedEnchant = nil, nil
  Window:Refresh()
end

function handlers.scroll(p)
  local rows = Window.choiceRows and #Window.choiceRows or 0
  Window.offset = math.max(0, math.min(math.max(0, rows - Bis.ROWS), Window.offset - p.delta * 3))
  Window:Refresh()
end

-- a choice picked: tried on in the slots and on the model, until the loadout changes
function handlers.choose(i)
  local ch = Window.choiceRows and Window.choiceRows[i]
  if not ch then
    return
  end
  local enchSlot = Window.pickedEnchant
  if enchSlot then -- an enchant picked: on your own loadout it changes it; otherwise it is tried on that item
    local own = Window.loadoutNow and Window.loadoutNow.by == "yours" and mine()[Window.loadoutNow.name]
    local now = slotsOf(Window.loadoutNow, Window.ctx)[enchSlot]
    if own and own.slots[enchSlot] then
      own.slots[enchSlot].e = ch.id
    elseif now then
      Window.triedEnchant[enchSlot] = { item = now.id, e = ch.id }
    end
    Window:Refresh()
    return
  end
  local slot = Window.picked
  local own = Window.loadoutNow and Window.loadoutNow.by == "yours" and mine()[Window.loadoutNow.name]
  if own then -- your own loadout: the pick changes it
    local ctx = Window.ctx
    if slot == 16 or slot == 17 then
      local main, off = ch.items[1].id, ch.items[2] and ch.items[2].id
      own.slots[16] = { id = main, e = bestEnchant(ctx, main, 16) }
      own.slots[17] = off and { id = off, e = bestEnchant(ctx, off, 17) } or nil
    else
      own.slots[slot] = { id = ch.items[1].id, e = bestEnchant(ctx, ch.items[1].id, slot) }
    end
    Window.mode = "loadout"
    Window:Refresh()
    return
  end
  if slot == 16 or slot == 17 then
    Window.tried[16] = ch.items[1].id
    Window.tried[17] = ch.items[2] and ch.items[2].id or false -- a two-hander empties the off hand
  else
    Window.tried[slot] = ch.items[1].id
  end
  Window.mode = "loadout"
  Window:Refresh()
end

-- ---------------------------------------------------------------------------------------------------- frame

function Window:Create()
  local f = CreateFrame("Frame", "LOLAWindow", UIParent, "BackdropTemplate")
  Kit.Box(f, "bg", "frame")
  f:SetSize(Window.W, Window.H)
  local at = LOLA_DB.window
  f:SetPoint(
    at and at.point or "CENTER",
    UIParent,
    at and (at.to or at.point) or "CENTER",
    at and at.x or 0,
    at and at.y or 0
  )
  f:SetFrameStrata("HIGH")
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:Hide()
  if UISpecialFrames then
    table.insert(UISpecialFrames, "LOLAWindow") -- Escape closes it
  end
  local root = CreateFrame("Frame", nil, f)
  root:SetPoint("TOPLEFT", 1, -1)
  root:SetPoint("BOTTOMRIGHT", -1, 1)
  self.ctx = Layout.Context(handlers, { window = f })
  self.renderer = Layout.Renderer(root, self.ctx)
  self.frame = f
  return f
end

function Window:Refresh()
  if self.frame and self.frame:IsShown() then
    self.renderer:Render(Window.Tree())
  end
end

function Window:Show()
  local f = self.frame or self:Create()
  f:Show()
  self:Refresh()
end

function Window:Hide()
  if self.frame then
    self.frame:Hide()
  end
end

-- ShowTab(id): open on this tab (the minimap button's right-click, the game's Options page)
function Window:ShowTab(id)
  Window.tab, Window.exported, Window.import, Window.exportScale = id, false, nil, false
  if self.frame and self.frame:IsShown() then
    self:Refresh()
  else
    self:Show()
  end
end

function Window:Toggle()
  if self.frame and self.frame:IsShown() then
    self:Hide()
  else
    self:Show()
  end
end
