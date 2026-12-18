-- Caps under the game's character window (board "Caps on the character window"): the gear you wear against the
-- active set's scale, talents and race in; a shield tank also sees crushing blows. Hidden for healers (no caps), on
-- other tabs of the window, and with the setting off. Kitted's own frame, anchored under CharacterFrame.
local _, ns = ...

local CharCaps = {}
ns.CharCaps = CharCaps

local frame, renderer

local function worn()
  for _, ctx in ipairs(ns.State.Contexts()) do
    if ctx.worn then
      return ctx
    end
  end
end

-- Refresh(): drawn again, or hidden (gear, talents or the setting changed, or the window opened)
function CharCaps.Refresh()
  local paper = _G.PaperDollFrame
  local ctx = paper and paper:IsVisible() and ns.Settings.Get("capsSheet") and worn()
  local rows = ctx and ns.Caps.Status(ctx.scale, ctx.gear, ctx.bonuses) or {}
  if #rows == 0 then
    if frame then
      frame:Hide()
    end
    return
  end
  rows[#rows + 1] = ns.Window.Crushing(ctx)
  if not frame then
    local parent = _G.CharacterFrame or paper
    frame = CreateFrame("Frame", "KittedCharCaps", parent)
    frame:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", 0, -2)
    frame:SetPoint("TOPRIGHT", parent, "BOTTOMRIGHT", 0, -2)
    renderer = ns.Layout.Renderer(frame, ns.Layout.Context({}, { window = frame }))
  end
  local tree = ns.Caps.Box("charcaps", rows, "Kitted \194\183 caps", ns.Specs.Name(ctx.spec))
  frame:SetHeight(tree.meta.h)
  frame:Show()
  renderer:Render(tree)
end

-- Install(): follows the character tab and the gear
function CharCaps.Install()
  local paper = _G.PaperDollFrame
  if not paper then
    return
  end
  paper:HookScript("OnShow", CharCaps.Refresh)
  paper:HookScript("OnHide", CharCaps.Refresh)
end
