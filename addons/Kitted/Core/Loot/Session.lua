-- A loot session (boards "Want" and "Council"): the items the loot master offers at the end of the raid, each
-- raider's Want or Pass with their upgrade report, the officers' votes and the awards. Every client in the raid
-- keeps the same session from the messages it gets (Game/Loot.lua). Pure.
--
-- session = { id, owner, t, closes, items = { item, ... } }
-- item    = { n, id, gp, boss?, answers = { [player] = answer }, votes = { [officer] = player }, award? }
-- answer  = { a = "want" | "pass", via = "kitted" | "chat", report? }
-- report  = { d = upgrade in loot points, r = the item it replaces (id), s = spec, tr = talent tree,
--             k = kills in that tree, of = kills, lv = LootScales.VERSION }   worked out by the raider's Kitted
-- award   = { p = player, gp, entry = the log entry's id, traded? }
local _, ns = ...

local Session = {}
ns.Session = Session

Session.ANSWER_TIME = 90 -- seconds raiders have to answer, from the offer

-- New(owner, t, items, answerTime?) -> a session; items = { { id, gp, boss? } } in the order offered
function Session.New(owner, t, items, answerTime)
  local s =
    { id = owner .. "-" .. t, owner = owner, t = t, closes = t + (answerTime or Session.ANSWER_TIME), items = {} }
  for n, it in ipairs(items) do
    s.items[n] = { n = n, id = it.id, gp = it.gp, boss = it.boss, answers = {}, votes = {} }
  end
  return s
end

-- Wire(s) -> the offer as it is sent: no answers, votes or awards
function Session.Wire(s)
  local items = {}
  for n, it in ipairs(s.items) do
    items[n] = { id = it.id, gp = it.gp, boss = it.boss }
  end
  return { id = s.id, owner = s.owner, t = s.t, closes = s.closes, items = items }
end

-- FromWire(w) -> a session, or nil when the offer is not well formed
function Session.FromWire(w)
  if type(w) ~= "table" or type(w.id) ~= "string" or type(w.owner) ~= "string" or type(w.items) ~= "table" then
    return nil
  end
  if type(w.t) ~= "number" or type(w.closes) ~= "number" then
    return nil
  end
  local s = { id = w.id, owner = w.owner, t = w.t, closes = w.closes, items = {} }
  for n, it in ipairs(w.items) do
    if type(it) ~= "table" or type(it.id) ~= "number" or type(it.gp) ~= "number" then
      return nil
    end
    s.items[n] = { n = n, id = it.id, gp = it.gp, boss = it.boss, answers = {}, votes = {} }
  end
  return s
end

-- Answer(s, n, player, a, report?, via?) -> whether it took: an awarded item takes no more answers
function Session.Answer(s, n, player, a, report, via)
  local it = s.items[n]
  if not it or it.award or (a ~= "want" and a ~= "pass") then
    return false
  end
  local old = it.answers[player]
  if via == "chat" and old and old.report and a == old.a then
    return true -- a typed answer does not wipe the report Kitted sent
  end
  it.answers[player] = { a = a, via = via or "kitted", report = report or (old and old.report) }
  return true
end

-- Vote(s, n, officer, player?) -> whether it took; player nil takes the vote back
function Session.Vote(s, n, officer, player)
  local it = s.items[n]
  if not it or it.award then
    return false
  end
  if player and not (it.answers[player] and it.answers[player].a == "want") then
    return false
  end
  it.votes[officer] = player
  return true
end

-- Award(s, n, player, gp, entry) / Unaward(s, n)
function Session.Award(s, n, player, gp, entry)
  local it = s.items[n]
  if not it then
    return false
  end
  it.award = { p = player, gp = gp, entry = entry }
  return true
end

function Session.Unaward(s, n)
  local it = s.items[n]
  if it then
    it.award = nil
  end
end

-- Votes(it) -> { [player] = count }, { [player] = { officer, ... } }
function Session.Votes(it)
  local count, who = {}, {}
  for officer, player in pairs(it.votes) do
    count[player] = (count[player] or 0) + 1
    who[player] = who[player] or {}
    table.insert(who[player], officer)
  end
  for _, list in pairs(who) do
    table.sort(list)
  end
  return count, who
end

-- Counts(it, raid) -> want, pass, waiting; raid = { player, ... } (waiting: in the raid, no answer)
function Session.Counts(it, raid)
  local want, pass, waiting = 0, 0, 0
  for _, ans in pairs(it.answers) do
    if ans.a == "want" then
      want = want + 1
    else
      pass = pass + 1
    end
  end
  for _, p in ipairs(raid or {}) do
    if not it.answers[p] then
      waiting = waiting + 1
    end
  end
  return want, pass, waiting
end

-- Wanters(it, standings, base?) -> rows, highest priority first:
-- { player, ep, gp, pr, report?, via, votes, voters }
function Session.Wanters(it, standings, base)
  local count, who = Session.Votes(it)
  local rows = {}
  for player, ans in pairs(it.answers) do
    if ans.a == "want" then
      local st = ns.Ledger.Of(standings, player, base)
      rows[#rows + 1] = {
        player = player,
        ep = st.ep,
        gp = st.gp,
        pr = st.pr,
        report = ans.report,
        via = ans.via,
        votes = count[player] or 0,
        voters = who[player] or {},
      }
    end
  end
  table.sort(rows, function(a, b)
    if a.pr ~= b.pr then
      return a.pr > b.pr
    end
    return a.player < b.player
  end)
  return rows
end

-- Open(s, now) -> whether raiders can still answer
function Session.Open(s, now)
  return now < s.closes
end
