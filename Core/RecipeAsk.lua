-- Asking a guildmate for their recipes (board GuildGuildmates), and being asked (board GuildRecipeAsk).
--
-- Guildmates' Ask whispers the player "please send me your recipes" (SyncService:AskRecipes). Their AME shows the
-- game's popup: who asks, and Send. Send whispers back what their characters on this market can craft (the same
-- recipes message Share my recipes sends the guild, to that player alone). A profession of the character they're on
-- that AME hasn't read yet is read first: the game opens a profession for an addon only on a click, so Send opens
-- one, and once it's read the recipes go out; with another unread, the popup comes back for it.
--
-- One popup per player every 10 minutes (asked again sooner, nothing shows); in combat it waits until after.
local _, ns = ...
local L = ns.L

local RecipeAsk = { asked = {}, shown = {} }
ns.RecipeAsk = RecipeAsk

RecipeAsk.QUIET = 600 -- seconds: the same player asking again within this shows nothing
RecipeAsk.ASKED_FOR = 600 -- seconds: Guildmates says "asked" this long after you asked

local function key(name)
  return ns.Trust and ns.Trust.Key(name) or tostring(name):lower()
end

local function now()
  return _G.GetServerTime and _G.GetServerTime() or 0
end

local function service()
  local svc = ns.SyncService
  return svc and svc.transport and svc or nil
end

-- what the popup says, and its button: unread is the name of a profession AME reads first (nil: none)
function RecipeAsk.Text(sender, unread)
  if unread then
    return L["%s asks for your recipes, to see what you can craft. AME hasn't read your %s yet: Send opens it for a moment, reads it, and sends."]:format(
      sender,
      unread
    ),
      L["Read and send"]
  end
  return L["%s asks for your recipes, to see what you can craft. Send whispers %s what your characters know."]:format(
    sender,
    sender
  ),
    L["Send"]
end

-- ------------------------------------------------------------------------------------------------ asking

-- Guildmates' Ask: whisper the player, and remember when
function RecipeAsk.Ask(who)
  local svc = service()
  if not (svc and who) then
    return false
  end
  svc:AskRecipes(who)
  RecipeAsk.asked[key(who)] = now()
  return true
end

-- when you asked this player, while it's recent (nil: not asked, or long ago)
function RecipeAsk.AskedAt(who, t)
  local at = who and RecipeAsk.asked[key(who)]
  if at and (t or now()) - at < RecipeAsk.ASKED_FOR then
    return at
  end
  return nil
end

-- ------------------------------------------------------------------------------------------------ being asked

local function professionName(line)
  local G = ns.GuildPage
  local name = G and G.ProfessionName and G.ProfessionName(line)
  if name and name ~= "" then
    return name
  end
  local info = _G.C_TradeSkillUI and _G.C_TradeSkillUI.GetTradeSkillDisplayName
  return info and info(line) or L["a profession"]
end

function RecipeAsk.Send(sender)
  local svc = service()
  if not svc then
    return
  end
  local n = svc:SendRecipesTo(sender)
  if ns.AME and ns.AME.Say then
    ns.AME.Say(
      n > 0 and L["Sent your recipes to %s."]:format(sender) or L["No recipes recorded to send %s yet."]:format(sender)
    )
  end
end

-- Send, on the popup's click: read the next unread profession first, if there is one, then send
function RecipeAsk.Accept(sender)
  local P = ns.Professions
  if P and #P:Unread() > 0 and P:RecordNext() then
    P.afterScan = function()
      RecipeAsk.Send(sender)
      if #P:Unread() > 0 then
        RecipeAsk.Show(sender)
      end
    end
    return
  end
  RecipeAsk.Send(sender)
end

function RecipeAsk.Show(sender)
  local W = ns.Widgets
  if not (W and W.Confirm) then
    return
  end
  local P = ns.Professions
  local unread = P and P:Unread()[1]
  local text, accept = RecipeAsk.Text(sender, unread and professionName(unread) or nil)
  W.Confirm(unread and "AME_RECIPE_ASK_READ" or "AME_RECIPE_ASK", "%s", accept, function()
    RecipeAsk.Accept(sender)
  end, text)
end

local waiting -- a popup held back by combat
local frame

-- a player asked for your recipes (SyncService, a whisper from a guildmate or trusted player)
function RecipeAsk.Incoming(sender)
  local k, t = key(sender), now()
  if RecipeAsk.shown[k] and t - RecipeAsk.shown[k] < RecipeAsk.QUIET then
    return false
  end
  RecipeAsk.shown[k] = t
  if _G.InCombatLockdown and _G.InCombatLockdown() and _G.CreateFrame then
    waiting = sender
    if not frame then
      frame = _G.CreateFrame("Frame")
      frame:SetScript("OnEvent", function(f)
        f:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if waiting then
          local who = waiting
          waiting = nil
          RecipeAsk.Show(who)
        end
      end)
    end
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    return true
  end
  RecipeAsk.Show(sender)
  return true
end
