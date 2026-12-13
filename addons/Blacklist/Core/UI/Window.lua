-- The window (boards "The list", "Editing a note", "Settings", "Guide", "Outside a guild"). Its layout is data
-- (Window.Tree), drawn by the layout renderer; the handlers below are its actions.
--
--   Window.Build(input) -> what the tree shows (pure)      Window.Tree(state) -> layout tree (pure)
--   Window:Host(frame, embedded) -> host    another place the same tree is drawn (the Guild & Communities tab)
--   Window:Toggle(), Window:Show(), Window:Hide(), Window:Refresh(), Window:Prefill(name)
local _, ns = ...
local L = ns.L
local Kit, Layout, List = ns.Kit, ns.Layout, ns.List

local Window = { W = 640, H = 474, ROW = 26, HEAD = 24, ROWS = 10 }
ns.Window = Window

Window.tab, Window.search, Window.offset = "list", "", 0
Window.draft = { name = "", note = "" }

local DAY = 86400

-- when an entry was added: "Today", "3 d ago", then the date
function Window.When(at, now)
  local days = math.floor(now / DAY) - math.floor(at / DAY)
  if days <= 0 then
    return L["Today"]
  elseif days < 7 then
    return L["%d d ago"]:format(days)
  end
  return date("%Y-%m-%d", at)
end

-- ------------------------------------------------------------------------------------------------ the list tab

local function header()
  local function label(id, text, w, justify)
    return {
      id = "head." .. id,
      type = "text",
      props = { text = text, size = 11, color = "dim", justify = justify },
      meta = w and { w = w } or { grow = 1 },
    }
  end
  return {
    id = "head",
    type = "listrow",
    props = { gap = 8, padX = 8, line = "bottom" },
    meta = { h = Window.HEAD },
    children = {
      label("ignore", L["Ignore"], 40, "CENTER"),
      label("player", L["Player"], 110),
      label("why", L["Why"]),
      label("by", L["Added by"], 80),
      label("when", L["When"], 62),
      label("edit", "", 28),
      label("remove", "", 18),
    },
  }
end

local function row(r)
  local id = "row." .. r.key
  local why
  if r.editing then
    why = {
      id = id .. ".note",
      type = "field",
      props = {
        value = r.note,
        max = List.NOTE_MAX,
        focus = true,
        action = "note",
        cancel = "editCancel",
        payload = r.key,
      },
      meta = { grow = 1, h = 20 },
    }
  else
    why = {
      id = id .. ".why",
      type = "text",
      props = { text = r.note, color = r.ignore and "soft" or "dim" },
      meta = { grow = 1, h = 18 },
    }
  end
  return {
    id = id,
    type = "listrow",
    props = { gap = 8, padX = 8, align = "center", line = "top" },
    meta = { h = Window.ROW },
    children = {
      {
        id = id .. ".ignore",
        type = "check",
        props = {
          checked = r.ignore,
          action = "ignore",
          payload = r.key,
          center = true,
          tip = L["Unticked: you keep hearing this player. Only you see that."],
        },
        meta = { w = 40, h = 18 },
      },
      {
        id = id .. ".player",
        type = "text",
        props = { text = r.name, color = r.ignore and "text" or "dim" },
        meta = { w = 110, h = 18 },
      },
      why,
      { id = id .. ".by", type = "text", props = { text = r.by, color = "dim" }, meta = { w = 80, h = 18 } },
      { id = id .. ".when", type = "text", props = { text = r.when, color = "dim" }, meta = { w = 62, h = 18 } },
      {
        id = id .. ".edit",
        type = "button",
        props = {
          label = L["Edit"],
          action = "edit",
          payload = r.key,
          variant = "ghost",
          off = not r.mine,
          tip = r.mine and L["Edit the note"] or r.why,
        },
        meta = { w = 28, h = 18 },
      },
      {
        id = id .. ".remove",
        type = "button",
        props = {
          label = "×",
          action = "remove",
          payload = r.key,
          variant = "ghost",
          size = 14,
          off = not r.mine,
          tip = r.mine and L["Remove from the list"] or r.why,
        },
        meta = { w = 18, h = 18 },
      },
    },
  }
end

local function listTab(state)
  local list = { header() }
  for _, r in ipairs(state.rows) do
    list[#list + 1] = row(r)
  end
  if state.empty then
    list[#list + 1] = {
      id = "empty",
      type = "text",
      props = { text = state.empty, color = "dim", wrap = true, justify = "CENTER" },
      meta = { grow = 1 },
    }
  end
  local off = not state.guild
  return {
    {
      id = "tools",
      type = "row",
      props = { gap = 8 },
      meta = { h = 28 },
      children = {
        {
          id = "search",
          type = "field",
          props = { value = state.search, placeholder = L["Search players and notes"], change = "search" },
          meta = { grow = 1 },
        },
        {
          id = "import",
          type = "button",
          props = { label = L["Import"], action = "import", off = off },
          meta = { h = 28 },
        },
        {
          id = "sync",
          type = "button",
          props = { label = L["Sync now"], action = "sync", off = off },
          meta = { h = 28 },
        },
      },
    },
    {
      id = "add",
      type = "row",
      props = { gap = 8 },
      meta = { h = 28 },
      children = {
        {
          id = "add.name",
          type = "field",
          props = {
            value = state.draft.name,
            placeholder = L["Player name"],
            max = List.NAME_MAX,
            change = "draftName",
            focus = state.focusName or nil,
            payload = state.focusName and state.draft.name or nil,
          },
          meta = { w = 150 },
        },
        {
          id = "add.note",
          type = "field",
          props = {
            value = state.draft.note,
            placeholder = L["Why (everyone in the guild reads this)"],
            max = List.NOTE_MAX,
            change = "draftNote",
            action = "addEnter",
          },
          meta = { grow = 1 },
        },
        {
          id = "add.go",
          type = "button",
          props = { label = L["Add"], action = "add", variant = "primary", off = off },
          meta = { h = 28 },
        },
      },
    },
    { id = "list", type = "box", props = { wheel = "scroll" }, meta = { grow = 1 }, children = list },
  }
end

-- ------------------------------------------------------------------------------------------------ import

-- players from somewhere else, to put on the guild's list: the game's own ignore list, or pasted lines
-- (boards "Importing your ignore list", "Pasting a list")
local function importTab(state)
  local im = state.import
  local top = {
    id = "im.source",
    type = "tabs",
    props = {
      tabs = {
        { id = "ignores", label = L["My ignore list"] },
        { id = "paste", label = L["Paste a list"] },
      },
      active = im.source,
      action = "importSource",
    },
    meta = { h = 28 },
  }
  local cancel =
    { id = "im.cancel", type = "button", props = { label = L["Cancel"], action = "importCancel" }, meta = { h = 28 } }
  if im.stage == "paste" then
    return {
      top,
      {
        id = "im.paste",
        type = "row",
        props = { gap = 8, align = "center" },
        meta = { h = 28 },
        children = {
          {
            id = "im.hint",
            type = "text",
            props = {
              text = L["One player per line: Name, reason. From a spreadsheet, a CSV file or Discord."],
              color = "soft",
            },
            meta = { grow = 1, h = 16 },
          },
          {
            id = "im.read",
            type = "button",
            props = { label = L["Read the list"], action = "importRead", variant = "primary", off = im.text == "" },
            meta = { h = 28 },
          },
          cancel,
        },
      },
      { id = "im.text", type = "textbox", props = { value = im.text, change = "importText" }, meta = { grow = 1 } },
    }
  end
  local function label(id, text, w, justify)
    return {
      id = "head.im." .. id,
      type = "text",
      props = { text = text, size = 11, color = "dim", justify = justify },
      meta = w and { w = w } or { grow = 1 },
    }
  end
  local list = {
    {
      id = "head",
      type = "listrow",
      props = { gap = 8, padX = 8, line = "bottom" },
      meta = { h = Window.HEAD },
      children = { label("add", L["Add"], 40, "CENTER"), label("player", L["Player"], 150), label("why", L["Why"]) },
    },
  }
  for _, r in ipairs(im.rows) do
    local id = "im." .. r.name
    local color = r.checked and "text" or "dim"
    list[#list + 1] = {
      id = id,
      type = "listrow",
      props = { gap = 8, padX = 8, align = "center", line = "top" },
      meta = { h = Window.ROW },
      children = {
        {
          id = id .. ".tick",
          type = "check",
          props = { checked = r.checked, action = "importTick", payload = r.name, center = true },
          meta = { w = 40, h = 18 },
        },
        { id = id .. ".player", type = "text", props = { text = r.name, color = color }, meta = { w = 150, h = 18 } },
        {
          id = id .. ".why",
          type = "text",
          props = { text = r.note, color = r.checked and "soft" or "dim" },
          meta = { grow = 1, h = 18 },
        },
      },
    }
  end
  if im.empty then
    list[#list + 1] = {
      id = "im.empty",
      type = "text",
      props = { text = im.empty, color = "dim", wrap = true, justify = "CENTER" },
      meta = { grow = 1 },
    }
  end
  return {
    top,
    {
      id = "im.tools",
      type = "row",
      props = { gap = 8 },
      meta = { h = 28 },
      children = {
        {
          id = "im.note",
          type = "field",
          props = {
            value = im.note,
            placeholder = L["Why, for players without a note of their own"],
            max = List.NOTE_MAX,
            change = "importNote",
            action = "importEnter",
          },
          meta = { grow = 1 },
        },
        {
          id = "im.go",
          type = "button",
          props = { label = im.go, action = "importGo", variant = "primary", off = im.count == 0 },
          meta = { h = 28 },
        },
        cancel,
      },
    },
    { id = "im.list", type = "box", props = { wheel = "scroll" }, meta = { grow = 1 }, children = list },
  }
end

-- ------------------------------------------------------------------------------------------------ settings

local function panel(id, title, children, meta, gap)
  table.insert(children, 1, {
    id = id .. ".title",
    type = "text",
    props = { text = title, color = "heading", bold = true },
    meta = { h = 16 },
  })
  return {
    id = id,
    type = "box",
    props = { gap = gap or 8, padX = 12, padY = 10 },
    meta = meta,
    children = children,
  }
end

local function setting(key, label, s)
  return {
    id = "set." .. key,
    type = "check",
    props = { label = label, checked = s[key] and true or false, action = "setting", payload = key },
    meta = { h = 15 },
  }
end

local function info(id, text, color)
  return { id = "guild." .. id, type = "text", props = { text = text, color = color or "soft" }, meta = { h = 16 } }
end

local function settingsTab(state)
  local s = state.settings
  local guild
  if state.guild then
    guild = {
      info("name", L["Guild %s"]:format(Kit.Color("text", state.guild))),
      info(
        "officers",
        L["Officers %s (the top %d ranks)"]:format(Kit.Color("text", state.officerRanks), state.officers)
      ),
      info("rule", L["Officers can remove any entry and edit any note. Everyone else: their own."], "dim"),
      info(
        "how",
        L["To change it, an officer adds a line to the guild information: %s"]:format(
          Kit.Color("text", "Blacklist officers: 3")
        ),
        "dim"
      ),
    }
  else
    guild = { info("none", L["You are not in a guild."], "dim") }
  end
  -- one panel of settings, so the tab also fits the Guild & Communities window's height
  return {
    panel("players", L["Players on the list"], {
      setting("chat", L["Hide their chat and whispers"], s),
      setting("invites", L["Decline their group invites"], s),
      setting("trade", L["Cancel their trades and duels"], s),
      setting("warn", L["Warn me when I am grouped with one"], s),
      setting("tell", L["Tell the group why, in party or raid chat"], s),
      setting("announce", L["Tell me in chat when someone adds or removes a player"], s),
    }, { h = 176 }),
    panel("guild", L["Your guild"], guild, { grow = 1 }, 6),
  }
end

-- ------------------------------------------------------------------------------------------------ guide

-- short lists, never paragraphs; the limits of the game are explained here and not in the window
Window.GUIDE = {
  {
    L["One list for the whole guild"],
    L["Add a player and say why. Every guild member running Blacklist ignores them too."],
    L["Add from the List tab, a player's right-click menu, or /blacklist add Name why."],
    L["Untick Ignore on a row to keep hearing that player yourself. Nobody else sees that."],
  },
  {
    L["Who can change what"],
    L["Anyone in the guild adds."],
    L["Removing an entry or editing its note: whoever added it, or an officer."],
    L["Entries stay when the member who added them leaves the guild."],
  },
  {
    L["What is blocked"],
    L["Whispers, say, yell, emotes and channel chat. Group invites, trades and duels."],
    L["Never guild, party or raid chat. If one joins your group, the group is told why."],
  },
  {
    L["What it cannot do"],
    L["In instances the game hides who is talking from addons, so chat is not filtered there."],
    L["Speech bubbles and mail are out of reach. An invite or trade can flash before it closes."],
    L["Members only get changes while online; the rest arrives within a minute of logging in."],
    L["The list trusts guild members: a tampered copy of Blacklist could pass on a false entry."],
  },
}

local function guideTab()
  local sections = {}
  for i, section in ipairs(Window.GUIDE) do
    local kids = {
      {
        id = "guide." .. i,
        type = "text",
        props = { text = section[1], color = "heading", bold = true },
        meta = { h = 16 },
      },
    }
    for j = 2, #section do
      kids[#kids + 1] = {
        id = "guide." .. i .. "." .. j,
        type = "text",
        props = { text = Kit.Color("accent", "·") .. "  " .. section[j], color = "soft" },
        meta = { h = 16 },
      }
    end
    sections[i] = {
      id = "guide.s" .. i,
      type = "column",
      props = { gap = 2 },
      meta = { h = 16 + (#section - 1) * 18 },
      children = kids,
    }
  end
  return {
    {
      id = "guide",
      type = "box",
      props = { gap = 6, padX = 12, padY = 10 },
      meta = { grow = 1 },
      children = sections,
    },
  }
end

-- ------------------------------------------------------------------------------------------------ the tree

function Window.Tree(state)
  local body
  if state.tab == "settings" then
    body = settingsTab(state)
  elseif state.tab == "guide" then
    body = guideTab()
  elseif state.import then
    body = importTab(state)
  else
    body = listTab(state)
  end
  local tree = {
    id = "window",
    type = "column",
    children = {
      { id = "title", type = "titlebar", props = { title = "Blacklist", action = "close" }, meta = { h = 36 } },
      {
        id = "tabs",
        type = "tabs",
        props = {
          tabs = {
            { id = "list", label = L["List"] },
            { id = "settings", label = L["Settings"] },
            { id = "guide", label = L["Guide"] },
          },
          active = state.tab,
          action = "tab",
        },
        meta = { h = 28 },
      },
      {
        id = "body." .. (state.import and state.tab == "list" and "import" or state.tab),
        type = "column",
        props = { gap = 10, pad = 10 },
        meta = { grow = 1 },
        children = body,
      },
      {
        id = "status",
        type = "statusbar",
        props = { left = state.left, right = state.right, tip = state.peersTip },
        meta = { h = 26 },
      },
    },
  }
  if state.embedded then -- inside the Guild & Communities window the game's own title bar is above
    table.remove(tree.children, 1)
  end
  return tree
end

local function matches(e, search)
  if search == "" then
    return true
  end
  local hay = (e.name .. " " .. (e.note or "") .. " " .. (e.by or "")):lower()
  return hay:find(search:lower(), 1, true) ~= nil
end

-- pure: the tree's state. input = { live (List:Live(), nil outside a guild), guild, now, tab, search, offset,
-- editing, draft, focusName, optedOut(key), canChange(entry) -> ok, why, peers, newest, version, settings,
-- officers, officerRanks }
function Window.Build(input)
  local found, lifted = {}, 0
  for _, item in ipairs(input.live or {}) do
    if input.optedOut(item.key) then
      lifted = lifted + 1
    end
    if matches(item.entry, input.search or "") then
      found[#found + 1] = item
    end
  end
  local total = #(input.live or {})
  local visible = input.rows or Window.ROWS
  local importing = input.guild and input.importing or nil
  local picking = importing and importing.stage ~= "paste"
  local shown = importing and (picking and #importing.rows or 0) or #found
  local offset = math.max(0, math.min(input.offset or 0, shown - visible))
  local import
  if importing then
    local all, skip = importing.rows or {}, importing.skip or {}
    local count = 0
    for _, r in ipairs(all) do
      if not skip[r.name] then
        count = count + 1
      end
    end
    local empty
    if #all == 0 then
      empty = importing.source == "paste" and L["No new player found in what you pasted."]
        or L["Nobody to import: your ignore list is empty, or everyone on it is on the guild list already."]
    end
    import = {
      source = importing.source or "ignores",
      stage = picking and "pick" or "paste",
      text = importing.text or "",
      rows = {},
      count = count,
      note = importing.note or "",
      go = (count == 1 and L["Add %d player"] or L["Add %d players"]):format(count),
      empty = empty,
    }
    if picking then
      for i = offset + 1, math.min(#all, offset + visible) do
        import.rows[#import.rows + 1] =
          { name = all[i].name, note = all[i].note or "", checked = not skip[all[i].name] }
      end
    end
    found = {}
  end
  local rows = {}
  for i = offset + 1, math.min(#found, offset + visible) do
    local key, e = found[i].key, found[i].entry
    local mine, why = input.canChange(e)
    rows[#rows + 1] = {
      key = key,
      name = e.name,
      note = e.note or "",
      by = e.by or "",
      when = Window.When(e.at or e.t, input.now),
      ignore = not input.optedOut(key),
      mine = mine and true or false,
      why = why,
      editing = input.editing == key and mine or false,
    }
  end
  local empty
  if not input.guild then
    empty =
      L["You are not in a guild. Blacklist is a guild's shared list: it starts when you join one.\nA list you had in a guild you left is kept, and comes back if you rejoin."]
  elseif total == 0 then
    empty = L["Nobody is on the list. Add a player above and say why."]
  elseif #found == 0 then
    empty = L["No player or note matches."]
  end
  local left, right, tip = L["No guild"], "", nil
  if input.guild then
    left = (total == 1 and L["%s player"] or L["%s players"]):format(Kit.Color("text", total))
    if lifted > 0 then
      left = left .. " · " .. L["%d lifted for you"]:format(lifted)
    end
    local peers = input.peers or 0
    if peers == 0 then
      right = L["No other member with Blacklist online"]
    elseif peers == 1 then
      right = L["1 guild member with Blacklist online"]
    else
      right = L["%d guild members with Blacklist online"]:format(peers)
    end
    if peers > 0 and input.who then
      local lines = { L["With Blacklist, heard in the last half hour:"] }
      for _, peer in ipairs(input.who) do
        local name = List.Display(peer.name, input.realm)
        lines[#lines + 1] = peer.version and (name .. "  " .. Kit.Color("dim", peer.version)) or name
      end
      tip = table.concat(lines, "\n")
    end
    if input.newest and ns.Protocol.CompareVersions(input.newest, input.version or "0") > 0 then
      right = right .. " · " .. L["version %s is out"]:format(input.newest)
    end
  end
  return {
    tab = input.tab or "list",
    embedded = input.embedded or false,
    rows = rows,
    import = import,
    empty = empty,
    offset = offset,
    search = input.search or "",
    draft = input.draft or { name = "", note = "" },
    focusName = input.focusName,
    guild = input.guild,
    settings = input.settings or {},
    officers = input.officers or 2,
    officerRanks = input.officerRanks or "",
    left = left,
    right = right,
    peersTip = tip,
  }
end

function Window.State(host)
  local Guild = ns.Guild
  local list = Guild:List()
  local peers, newest, who = ns.sync:Peers()
  local ranks = Guild:OfficerRanks()
  local state = Window.Build({
    live = list and list:Live() or nil,
    guild = list and Guild.Name() or nil,
    now = ns.Now(),
    tab = Window.tab,
    embedded = host and host.embedded or false,
    rows = host and host.rows or nil,
    search = Window.search,
    offset = Window.offset,
    editing = Window.editing,
    importing = Window.importing,
    draft = Window.draft,
    focusName = Window.focusName,
    optedOut = function(key)
      return Guild:IsOptedOut(key)
    end,
    canChange = function(e)
      return Guild:CanChange(e)
    end,
    peers = peers,
    who = who,
    realm = ns.Realm(),
    newest = newest,
    version = ns.Version(),
    settings = ns.db.settings,
    officers = Guild.officers,
    officerRanks = #ranks > 0 and table.concat(ranks, ", ") or L["the guild master's and the next"],
  })
  Window.offset = state.offset
  return state
end

-- ------------------------------------------------------------------------------------------------ in game

local function unfocus()
  local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
  if focus and focus.ClearFocus then
    focus:ClearFocus()
  end
end

local function add()
  unfocus()
  if ns.Guild:Add(Window.draft.name, Window.draft.note) then
    Window.draft = { name = "", note = "" }
    Window.search, Window.offset = "", 0
  end
  Window:Refresh()
end

local function importGo()
  unfocus()
  local im = Window.importing
  if not im or im.stage == "paste" then
    return
  end
  local rows = {}
  for _, r in ipairs(im.rows) do
    if not im.skip[r.name] then
      rows[#rows + 1] = r
    end
  end
  Window.importing, Window.offset = nil, 0
  ns.Guild:Import(rows, im.note)
  Window:Refresh()
end

-- what an import shows: the rows that could go on the list
local function importFrom(source, rows, skipped)
  local im = Window.importing or { text = "", note = "" }
  local over
  im.rows, over = ns.Guild:Importable(rows)
  im.source, im.stage, im.skip = source, "pick", {}
  Window.importing, Window.offset = im, 0
  if skipped and skipped > 0 then
    ns.Print(L["%d lines were not a player and were left out."]:format(skipped))
  end
  if over and over > 0 then
    ns.Print(L["Only the first %d players are taken at a time; %d are left for the next round."]:format(#im.rows, over))
  end
end

local function importIgnores()
  local rows = {}
  for _, name in ipairs(ns.Guild.Ignores()) do
    rows[#rows + 1] = { name = name, note = "" }
  end
  importFrom("ignores", rows)
end

local handlers = {
  import = function()
    unfocus()
    Window.tab, Window.editing, Window.importing = "list", nil, nil
    importIgnores()
    Window:Refresh()
  end,
  importSource = function(id)
    unfocus()
    if not Window.importing then
      return
    end
    if id == "paste" then
      Window.importing.source, Window.importing.stage, Window.offset = "paste", "paste", 0
    else
      importIgnores()
    end
    Window:Refresh()
  end,
  importText = function(p)
    if Window.importing then
      Window.importing.text = p.text
      if (p.text == "") ~= (Window.importing.empty == true) then -- the Read button turns on with the first text
        Window.importing.empty = p.text == ""
        Window:Refresh()
      end
    end
  end,
  importRead = function()
    unfocus()
    local im = Window.importing
    if im and im.text ~= "" then
      importFrom("paste", List.Parse(im.text))
      Window:Refresh()
    end
  end,
  importTick = function(p)
    if Window.importing then
      Window.importing.skip[p.payload] = not p.checked or nil
      Window:Refresh()
    end
  end,
  importNote = function(p)
    if Window.importing then
      Window.importing.note = p.text
    end
  end,
  importEnter = function(p)
    if p.entered then
      importGo()
    end
  end,
  importGo = importGo,
  importCancel = function()
    unfocus()
    Window.importing, Window.offset = nil, 0
    Window:Refresh()
  end,
  close = function()
    Window:Hide()
  end,
  moved = function()
    local point, _, to, x, y = Window.frame:GetPoint(1)
    ns.db.window = { point = point, to = to, x = x, y = y }
  end,
  tab = function(id)
    unfocus()
    Window.tab, Window.editing, Window.importing = id, nil, nil
    Window:Refresh()
  end,
  search = function(p)
    Window.search, Window.offset = p.text, 0
    Window:Refresh()
  end,
  draftName = function(p)
    Window.draft.name = p.text
  end,
  draftNote = function(p)
    Window.draft.note = p.text
  end,
  addEnter = function(p)
    if p.entered then
      add()
    end
  end,
  add = add,
  sync = function()
    if ns.sync:SyncNow() then
      ns.Print(L["asking the guild for changes."])
    end
  end,
  ignore = function(p)
    ns.Guild:OptOut(p.payload, not p.checked)
  end,
  edit = function(key)
    Window.editing = key
    Window:Refresh()
  end,
  editCancel = function()
    Window.editing = nil
    Window:Refresh()
  end,
  note = function(p)
    Window.editing = nil
    if not ns.Guild:SetNote(p.payload, p.text) then
      Window:Refresh()
    end
  end,
  remove = function(key)
    ns.Guild:Remove(key)
  end,
  setting = function(p)
    ns.db.settings[p.payload] = p.checked
    ns.Fire("BLACKLIST_CHANGED")
  end,
  scroll = function(p)
    Window.offset = Window.offset - p.delta
    Window:Refresh()
  end,
}

function Window:Create()
  local f = CreateFrame("Frame", "BlacklistWindow", UIParent, "BackdropTemplate")
  Kit.Box(f, "bg", "frame")
  f:SetSize(Window.W, Window.H)
  local at = ns.db.window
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
  -- a click on the window's own background ends typing in a field
  f:SetScript("OnMouseDown", unfocus)
  if UISpecialFrames then
    table.insert(UISpecialFrames, "BlacklistWindow") -- Escape closes it
  end
  local root = CreateFrame("Frame", nil, f)
  root:SetPoint("TOPLEFT", 1, -1)
  root:SetPoint("BOTTOMRIGHT", -1, 1)
  self.ctx = Layout.Context(handlers, { window = f })
  self.frame = f
  self:Host(root, false, f)
  return f
end

-- A place the tree is drawn: the window itself, and the panel in the Guild & Communities window. Each has
-- its own frames; what they show is the same state.
function Window:Host(root, embedded, owner)
  self.hosts = self.hosts or {}
  local ctx = embedded and Layout.Context(handlers, {}) or self.ctx
  local host = { root = root, owner = owner or root, embedded = embedded, renderer = Layout.Renderer(root, ctx) }
  self.hosts[#self.hosts + 1] = host
  return host
end

-- how many rows fit a host of this height (the window: ten)
function Window.RowsFor(height)
  -- tabs 28, body pads 20, tools and add rows 28 + 10 each, the list's frame 2 and header, the status row 26
  local fixed = 28 + 20 + 38 + 38 + 2 + Window.HEAD + 26
  return math.max(1, math.floor((height - fixed) / Window.ROW))
end

function Window:Refresh()
  for _, host in ipairs(self.hosts or {}) do
    if host.owner:IsShown() then
      host.rows = host.embedded and Window.RowsFor(host.root:GetHeight()) or Window.ROWS
      host.renderer:Render(Window.Tree(Window.State(host)))
    end
  end
  Window.focusName = nil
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

function Window:Toggle()
  if self.frame and self.frame:IsShown() then
    self:Hide()
  else
    self:Show()
  end
end

-- open on the List tab with a player's name in the add row (the right-click menu)
function Window:Prefill(name)
  Window.tab, Window.editing = "list", nil
  Window.draft = { name = List.Display(name, ns.Realm()), note = "" }
  Window.focusName = true
  self:Show()
end

ns.On("BLACKLIST_CHANGED", function()
  Window:Refresh()
end)

-- ------------------------------------------------------------------------------------------------ commands

local function unquote(s)
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  return s:match('^"(.*)"$') or s
end

-- "Name why" or '"Two Names" why' -> name, note. Characters on Forever can have two names, so a name with a
-- space goes in quotes; quotes around the note are dropped.
function Window.ParseAdd(rest)
  rest = tostring(rest or ""):gsub("^%s+", "")
  local name, note = rest:match('^"([^"]+)"%s*(.*)$')
  if not name then
    name, note = rest:match("^(%S+)%s*(.*)$")
  end
  if not name or name:gsub("%s+", "") == "" then
    return nil
  end
  return name, unquote(note)
end

SLASH_BLACKLIST1 = "/blacklist"
SLASH_BLACKLIST2 = "/bl"
-- never assign the game's SlashCmdList itself: an addon writing that global taints it, and with it everything typed
-- in the chat box (the game then fails on "a secret number value ... tainted by Blacklist")
SlashCmdList.BLACKLIST = function(text)
  if not ns.db then
    return
  end
  text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = text:match("^(%S+)%s*(.*)$")
  cmd = cmd and cmd:lower()
  if text:sub(1, 1) == '"' then -- /bl "Two Names" why, without the word add
    cmd, rest = "add", text
  end
  if cmd == "add" then
    local name, note = Window.ParseAdd(rest)
    if name then
      ns.Guild:Add(name, note)
    else
      ns.Print(L['/blacklist add Name why, or /blacklist add "Two Names" why'])
    end
  elseif cmd == "remove" then
    local list = ns.Guild:List()
    local e, key = nil, nil
    if list then
      rest = unquote(rest)
      e, key = list:Listed(rest)
    end
    if e and ns.Guild:Remove(key) then
      ns.Print(L["%s is off the list."]:format(e.name))
    elseif not e then
      ns.Print(L["%s is not on the list."]:format(rest))
    end
  elseif cmd == "sync" then
    handlers.sync()
  elseif cmd == "import" then
    Window:Show()
    handlers.import()
  else
    Window:Toggle()
  end
end

-- the game's addon list button (the toc's AddonCompartmentFunc)
function _G.Blacklist_OnAddonCompartmentClick()
  if ns.db then
    Window:Toggle()
  end
end
