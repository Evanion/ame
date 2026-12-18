-- What a roll card shows, worked out from a roll's state: the texts, the counts, each button's look. Pure: the
-- card (GroupLoot/UI/Card.lua) only draws it. docs/group-loot.md D1-D7; the boards in docs/design.
local _, addon = ...
local ns = addon.GroupLoot
local View = {}
ns.View = View

local L = {
  NEED = "Need",
  MS = "Main spec",
  OS = "Off spec",
  GREED = "Greed",
  PASS = "Pass",
  WAITING = "Waiting",
  DE = "Disenchant",
  DE_TIP = "Passes the item to %s to disenchant. Everyone who clicks this rolls for the materials.",
  DE_TIP_MINE = "You take the item to disenchant it. Everyone who clicks this rolls for the materials.",
  DE_RESULT = "To %s to disenchant, materials to %s %d",
  DE_RESULT_PLAIN = "To %s to disenchant, materials to %s",
  DE_RESULT_SELF = "To %s to disenchant, who keeps the materials",
  DE_ROLLING = "To %s to disenchant: rolling for the materials",
  SIGNAL = { sell = "Sell", vendor = "Vendor", disenchant = "DE" },
  BOSS = "Boss",
  RARE = "Rare",
  NOBODY = "nobody",
  BOP = "Binds when picked up",
  MARKET = "Market %s",
  MARKET_STACK = "Market %s for %d",
  HELD = "Off spec held: you Need it if nobody rolls main spec",
  YOU = "You: %s",
  WON = "Won by %s with %s %d",
  WON_PLAIN = "Won by %s",
  ALL_PASSED = "Everyone passed",
  OS_TIP = "Rolls Need for you at the end, unless someone needs it for main spec.",
  OS_TIP_BOP = "This item binds when picked up: clicking Off spec agrees to that.",
  OS_NEEDS_ALL = "Needs everyone in the group to run LOLA.",
  OS_MISSING = "Missing it: %s",
  OS_MISMATCH = "On a different version of LOLA: %s",
  CANT_NEED = "You cannot roll Need on this item.",
  CANT_GREED = "You cannot roll Greed on this item.",
  YIELDED = "You: Off spec, passed to main spec",
  CLICK_NEED = "Nobody needs it for main spec: click Need now",
  CLICK_PASS = "Someone needs it for main spec: click Pass",
}
ns.L = L

local CHOICE = { ms = "MS", os = "OS", greed = "GREED", pass = "PASS", de = "DE" }
local RESULT = { need = "NEED", greed = "GREED" }

-- seconds as "0:42"
function View.Time(seconds)
  seconds = math.max(0, math.ceil(seconds or 0))
  return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function subline(roll)
  if roll.bop then
    return L.BOP
  end
  if not roll.price then
    return nil
  end
  local count = roll.count or 1
  if count > 1 then
    return L.MARKET_STACK:format(ns.Money(roll.price * count), count)
  end
  return L.MARKET:format(ns.Money(roll.price))
end

local function buttons(roll)
  local offered, canNeed, canGreed = roll.offered, roll.canNeed ~= false, roll.canGreed ~= false
  local function state(key, usable)
    if not usable then
      return "off"
    end
    return roll.mine == key and "picked" or "plain"
  end
  local need = { key = "ms", label = offered and L.MS or L.NEED, state = state("ms", canNeed) }
  if not canNeed then
    need.tip = { L.CANT_NEED }
  end
  local os = { key = "os", label = L.OS, state = state("os", offered and canNeed), tip = {} }
  if not canNeed then
    os.tip[1] = L.CANT_NEED
  elseif not offered then
    os.tip[1] = L.OS_NEEDS_ALL
    if roll.missing and #roll.missing > 0 then
      os.tip[#os.tip + 1] = { L.OS_MISSING, roll.missing }
    end
    if roll.mismatched and #roll.mismatched > 0 then
      os.tip[#os.tip + 1] = { L.OS_MISMATCH, roll.mismatched }
    end
  else
    os.tip[1] = L.OS_TIP
    if roll.bop then
      os.tip[2] = L.OS_TIP_BOP
    end
  end
  local greed = { key = "greed", label = L.GREED, state = state("greed", canGreed) }
  if roll.de then
    -- a disenchanter is named and the item is worth disenchanting: Greed's place is Disenchant's
    local tip = roll.disenchanter == roll.me and L.DE_TIP_MINE or L.DE_TIP:format(roll.disenchanter or "?")
    greed = { key = "de", label = L.DE, state = state("de", canGreed), tip = { tip } }
  end
  if not canGreed then
    greed.tip = { L.CANT_GREED }
  end
  return { need, os, greed, { key = "pass", label = L.PASS, state = state("pass", true) } }
end

local function result(r)
  if r.allPassed then
    return { text = L.ALL_PASSED }
  end
  if r.materials then
    -- the disenchanter won it; who gets the materials is rolled for in chat
    local m = r.materials
    if not m.to then
      return { text = L.DE_ROLLING, winner = r.winner, plain = true }
    elseif m.to == r.winner then
      return { text = L.DE_RESULT_SELF, winner = r.winner, plain = true }
    elseif not m.roll then
      return { text = L.DE_RESULT_PLAIN, winner = r.winner, to = m.to }
    end
    return { text = L.DE_RESULT, winner = r.winner, to = m.to, roll = m.roll }
  end
  if RESULT[r.kind] and r.roll then
    -- the card colours the winner by class and the roll type by its count colour
    return { text = L.WON, winner = r.winner, kind = r.kind, label = L[RESULT[r.kind]], roll = r.roll }
  end
  return { text = L.WON_PLAIN, winner = r.winner }
end

-- roll: { link, name, quality, texture, count, bop, canNeed, canGreed, timeLeft, duration, players, game, held,
--         de (Disenchant is offered), disenchanter (who it would go to), me, dis (name -> true: said
--         Disenchant),
--         signal ("sell" | "vendor" | "disenchant" | nil: AME's advice),
--         source ({ kind = "boss" | "rare", name } | nil: where it dropped),
--         mine ("ms" | "os" | "greed" | "pass" | nil), resolved (a held Off spec has rolled), yielded (it passed
--         to a main spec roll), pending (the game has not confirmed the choice yet), done (the game has your
--         roll, or the roll ended), notice (a line asking for a click), offered, missing, mismatched,
--         price (copper for one, or nil), result ({ winner, kind, roll, materials } |
--         { allPassed = true } | nil; materials: { to, roll } once the disenchanter's item is rolled for) }
function View.Build(roll)
  local counts, names = ns.Tally.Count(roll.players or {}, roll.game, roll.held, roll.dis)
  local showDe = roll.de == true or counts.de > 0
  local held = roll.mine == "os" and not roll.resolved
  local view = {
    link = roll.link,
    name = roll.name,
    quality = roll.quality or 1,
    texture = roll.texture,
    count = (roll.count or 1) > 1 and roll.count or nil,
    counts = counts,
    names = names,
    showHeld = counts.held > 0,
    -- which counts the card lists: Off spec and Disenchant only when in play, and Greed makes way for Disenchant
    shown = {
      need = true,
      held = counts.held > 0,
      de = showDe,
      greed = not showDe or counts.greed > 0,
      pass = true,
      none = true,
    },
    source = roll.source,
    compact = roll.result ~= nil or roll.done == true or (roll.mine ~= nil and not held and not roll.pending),
    time = roll.result and "" or View.Time(roll.timeLeft),
    fraction = (roll.result or not roll.duration or roll.duration <= 0) and 0
      or math.max(0, math.min(1, (roll.timeLeft or 0) / roll.duration)),
  }
  if view.compact then
    view.mine = roll.yielded and L.YIELDED or roll.mine and L.YOU:format(L[CHOICE[roll.mine]]) or nil
    view.result = roll.result and result(roll.result) or nil
  else
    view.sub = subline(roll)
    view.signal = roll.signal and L.SIGNAL[roll.signal] and { key = roll.signal, label = L.SIGNAL[roll.signal] } or nil
    view.status = roll.notice or held and L.HELD or nil
    view.buttons = buttons(roll)
  end
  return view
end
