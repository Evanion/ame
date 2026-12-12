-- A Blacklist tab in the game's Guild & Communities window (board "The tab in Guild & Communities"): one more
-- side tab under the game's own, shown while the guild is selected. It shows the same list, settings and guide as
-- Blacklist's window, in a panel over the window's content, to the right of the communities list.
--
-- The game's window is left to itself: its display mode is never set from here (that would run the game's panel
-- code as addon code). The panel covers the content and takes the mouse; a click on one of the game's tabs, another
-- community, or closing the window puts it away.
local _, ns = ...
local L = ns.L
local Kit = ns.Kit

local GuildTab = {}
ns.GuildTab = GuildTab

GuildTab.ICON = "Interface\\Icons\\Ability_Rogue_Disguise"
-- the game's side tabs, top to bottom (CommunitiesFrame.xml)
GuildTab.TABS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }

local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }

-- the layer above a window's own (the game's windows are MEDIUM: then HIGH), never above DIALOG
function GuildTab.Above(strata)
  for i, name in ipairs(STRATA) do
    if name == strata then
      return STRATA[math.min(i + 1, #STRATA)]
    end
  end
  return "HIGH"
end

local function host()
  return _G.CommunitiesFrame
end

-- is the guild the community shown? (the game shows its guild information tab only then)
local function guildShown(frame)
  local info = frame.GuildInfoTab
  return info ~= nil and info:IsShown() and ns.Guild:List() ~= nil
end

function GuildTab:Close()
  if self.panel and self.panel:IsShown() then
    self.panel:Hide()
  end
  if self.tab then
    self.tab:SetChecked(false)
  end
end

function GuildTab:Open()
  local frame = host()
  if not (frame and self.tab) then
    return
  end
  if not self.panel then
    local panel = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    Kit.Box(panel, "bg", "frame")
    -- from the communities list to the window's right edge, under its title bar
    panel:SetPoint("TOPLEFT", frame.CommunitiesList or frame, frame.CommunitiesList and "TOPRIGHT" or "TOPLEFT", 22, 0)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 5)
    -- Over all of the window's content: its scroll bars and chat box sit on levels of their own and showed through
    -- a panel that was only a higher level, so the panel goes one layer up.
    panel:SetFrameStrata(GuildTab.Above(frame.GetFrameStrata and frame:GetFrameStrata()))
    panel:SetFrameLevel(10)
    panel:EnableMouse(true)
    local root = CreateFrame("Frame", nil, panel)
    root:SetPoint("TOPLEFT", 1, -1)
    root:SetPoint("BOTTOMRIGHT", -1, 1)
    self.panel = panel
    self.host = ns.Window:Host(root, true, panel)
  end
  for _, key in ipairs(GuildTab.TABS) do
    if frame[key] then
      frame[key]:SetChecked(false)
    end
  end
  self.tab:SetChecked(true)
  self.panel:Show()
  ns.Window:Refresh()
end

-- under the lowest of the game's tabs that is shown; hidden when the guild is not what the window shows
function GuildTab:Place()
  local frame = host()
  if not (frame and self.tab) then
    return
  end
  if not guildShown(frame) then
    self.tab:Hide()
    self:Close()
    return
  end
  local last
  for _, key in ipairs(GuildTab.TABS) do
    if frame[key] and frame[key]:IsShown() then
      last = frame[key]
    end
  end
  self.tab:ClearAllPoints()
  if last then
    self.tab:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -20)
  else
    self.tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -36)
  end
  self.tab:Show()
  if self.panel and self.panel:IsShown() then
    -- the game has just ticked its own tab again: ours is the one open
    for _, key in ipairs(GuildTab.TABS) do
      if frame[key] then
        frame[key]:SetChecked(false)
      end
    end
    self.tab:SetChecked(true)
  end
end

function GuildTab:Create()
  local frame = host()
  if self.tab or not frame then
    return
  end
  local ok, tab = pcall(CreateFrame, "CheckButton", "BlacklistGuildTab", frame, "RightSideTabTemplate")
  if not ok or not tab then
    return
  end
  tab.tooltip = L["Blacklist"]
  if type(tab.Icon) == "table" then
    tab.Icon:SetTexture(GuildTab.ICON)
  end
  tab:SetFrameLevel((frame:GetFrameLevel() or 1) + 510)
  tab:SetScript("OnClick", function(button)
    if self.panel and self.panel:IsShown() then
      button:SetChecked(true) -- already open
    else
      self:Open()
    end
  end)
  tab:Hide()
  self.tab = tab
  -- one of the game's tabs: back to the game's content
  for _, key in ipairs(GuildTab.TABS) do
    local theirs = frame[key]
    if theirs and theirs.HookScript then
      theirs:HookScript("OnClick", function(button)
        if self.panel and self.panel:IsShown() then
          self:Close()
          button:SetChecked(true)
        end
      end)
    end
  end
  if hooksecurefunc and frame.UpdateCommunitiesTabs then
    hooksecurefunc(frame, "UpdateCommunitiesTabs", function()
      self:Place()
    end)
  end
  local events = _G.CommunitiesFrameMixin and _G.CommunitiesFrameMixin.Event
  if frame.RegisterCallback and events and events.ClubSelected then
    frame:RegisterCallback(events.ClubSelected, function()
      self:Close()
    end, self)
  end
  frame:HookScript("OnHide", function()
    self:Close()
  end)
  frame:HookScript("OnShow", function()
    self:Place()
  end)
  self:Place()
end

ns.On("PLAYER_LOGIN", function()
  GuildTab:Create()
end)
-- the window comes with the game on this client; if it ever loads later, the tab is made then
ns.On("ADDON_LOADED", function(name)
  if name == "Blizzard_Communities" then
    GuildTab:Create()
  end
end)
ns.On("BLACKLIST_CHANGED", function()
  GuildTab:Place() -- joined or left the guild
end)
