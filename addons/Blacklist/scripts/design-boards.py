#!/usr/bin/env python3
"""Writes the design canvas boards (docs/design/canvas/*.dc.html and canvas.json) from shared pieces, so every
board draws the window the same way. Run: wsl python3 scripts/design-boards.py"""
import json
import os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "design", "canvas")

# colours: Core/UI/Tokens.lua
BG, PANEL, CONTROL = "#0f1014", "#15171c", "#1d2027"
CHROME_TOP, CHROME_BOTTOM = "#241e15", "#16130e"
LINE, LINE_SOFT, CONTROL_LINE = "#262930", "#1e2127", "#3a3d44"
FRAME, FRAME_LIT = "#5a4a2e", "#6b5a3a"
TEXT, SOFT, DIM = "#e6e4df", "#cfcdc7", "#9a9fa8"
HEADING, TAB, WHITE = "#ffd100", "#c9b68c", "#ffffff"
ACCENT = (224, 88, 74)
ACCENT_HEX = "#%02x%02x%02x" % ACCENT

W, H = 640, 474
ROW, HEAD, ROWS = 26, 24, 10


def shade(rgb, ratio):
    """Kit.Primary: the accent darkened until white text on it reaches the contrast."""

    def lin(v):
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4

    for step in range(100, -1, -1):
        c = [v / 255 * step / 100 for v in rgb]
        lum = 0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2])
        if 1.05 / (lum + 0.05) >= ratio:
            return "#%02x%02x%02x" % tuple(int(v * 255 + 0.5) for v in c)
    return "#000000"


PRIMARY = shade(ACCENT, 7)


def board(title, w, h, body):
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter:wght@400;600&family=Marcellus&display=swap">
<style>
body{{margin:0}}
a{{color:#8bb8ff}}a:hover{{color:#ffffff}}
button{{font:11px/14px Inter,system-ui,sans-serif;cursor:pointer}}
input[type=checkbox]{{appearance:none;width:14px;height:14px;margin:0;flex:none;background:{CONTROL};border:1px solid {CONTROL_LINE}}}
input[type=checkbox]:checked{{border-color:{ACCENT_HEX};box-shadow:inset 0 0 0 3px {CONTROL};background:{ACCENT_HEX}}}
input[type=text]{{height:28px;box-sizing:border-box;padding:0 8px;font:12px Inter,system-ui,sans-serif;color:{TEXT};background:{BG};border:1px solid {CONTROL_LINE}}}
input[type=text]::placeholder{{color:{DIM}}}
</style>
</helmet>
<div style="width: {w}px; height: {h}px; box-sizing: border-box; display: flex; gap: 12px; font-family: Inter, system-ui, sans-serif; font-size: 12px; color: {TEXT}; background: {BG}">
{body}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":{w},"height":{h}}}}}'>
class Component extends DCLogic {{
renderVals() {{
return {{}};
}}
}}
</script>
</body>
</html>
"""


def button(label, kind="normal", w=None, h=24):
    look = {
        "normal": f"background: {CONTROL}; border: 1px solid {CONTROL_LINE}; color: {SOFT}",
        "primary": f"background: {PRIMARY}; border: 1px solid {ACCENT_HEX}; color: {WHITE}",
        "off": f"background: {CONTROL}; border: 1px solid {CONTROL_LINE}; color: {SOFT}; opacity: 0.45",
    }[kind]
    width = f"width: {w}px; padding: 0" if w else "padding: 0 11px"
    disabled = " disabled" if kind == "off" else ""
    return f'<button{disabled} style="flex: none; height: {h}px; {width}; {look}">{label}</button>'


def ghost(label, aria, w=18, size=14, off=False):
    fade = "; opacity: 0.45" if off else ""
    disabled = " disabled" if off else ""
    return (
        f'<button{disabled} aria-label="{aria}" style="flex: none; width: {w}px; height: 18px; padding: 0; '
        f'background: none; border: 0; color: {DIM}; font-size: {size}px{fade}">{label}</button>'
    )


def field(placeholder, aria, value="", w=None, focus=False):
    size = f"width: {w}px; flex: none" if w else "flex: 1; min-width: 0"
    edge = f"; border-color: {ACCENT_HEX}" if focus else ""
    val = f' defaultValue="{value}"' if value else ""
    return f'<input type="text" aria-label="{aria}" placeholder="{placeholder}"{val} style="{size}{edge}">'


def tabs(active):
    out = []
    for name in ("List", "Settings", "Guide"):
        on = name == active
        out.append(
            f'<button style="height: 28px; box-sizing: border-box; padding: 0 12px; background: none; border: 0; '
            f'border-bottom: 2px solid {ACCENT_HEX if on else "transparent"}; font-size: 12px; '
            f'color: {HEADING if on else DIM}">{name}</button>'
        )
    return (
        f'<div style="height: 28px; flex: none; box-sizing: border-box; display: flex; gap: 2px; padding: 0 8px; '
        f'border-bottom: 1px solid {LINE}">' + "".join(out) + "</div>"
    )


def window(tab, body, left, right, embedded=False, w=W, h=H):
    return (
        f'<div style="width: {w}px; height: {h}px; flex: none; box-sizing: border-box; display: flex; '
        f'flex-direction: column; background: {BG}; border: 1px solid {FRAME}">'
        + ("" if embedded else f'<div style="height: 36px; flex: none; box-sizing: border-box; display: flex; align-items: center; '
        f'justify-content: space-between; padding: 0 8px 0 14px; '
        f'background: linear-gradient(180deg, {CHROME_TOP}, {CHROME_BOTTOM}); border-bottom: 1px solid {FRAME_LIT}; '
        f'box-shadow: inset 4px 0 0 {ACCENT_HEX}">'
        f'<span style="font-family: Marcellus, Georgia, serif; font-size: 15px; color: {HEADING}">Blacklist</span>'
        f'<button aria-label="Close" style="width: 24px; height: 24px; padding: 0; background: none; border: 0; '
        f'color: {TAB}; font-size: 16px">×</button></div>')
        + tabs(tab)
        + '<div style="flex: 1; min-height: 0; box-sizing: border-box; display: flex; flex-direction: column; '
        'gap: 10px; padding: 10px">' + body + "</div>"
        f'<div style="height: 26px; flex: none; box-sizing: border-box; display: flex; align-items: center; '
        f'justify-content: space-between; padding: 0 12px; font-size: 11px; color: {DIM}; '
        f'background: {CHROME_BOTTOM}; border-top: 1px solid {FRAME}"><span>{left}</span><span>{right}</span></div>'
        "</div>"
    )


COLS = "display: flex; align-items: center; gap: 8px; padding: 0 8px; box-sizing: border-box; flex: none"


def header():
    return (
        f'<div style="height: {HEAD}px; {COLS}; font-size: 11px; color: {DIM}; border-bottom: 1px solid {LINE}">'
        '<span style="width: 40px; text-align: center">Ignore</span>'
        '<span style="width: 110px">Player</span>'
        '<span style="flex: 1">Why</span>'
        '<span style="width: 80px">Added by</span>'
        '<span style="width: 62px">When</span>'
        '<span style="width: 28px"></span><span style="width: 18px"></span></div>'
    )


def row(name, note, by, when, ignore=True, mine=True, editing=False):
    tick = " defaultChecked" if ignore else ""
    name_color = TEXT if ignore else DIM
    if editing:
        why = (
            f'<input type="text" aria-label="Why {name} is listed" defaultValue="{note}" '
            f'style="flex: 1; min-width: 0; height: 20px; padding: 0 5px; border-color: {ACCENT_HEX}">'
        )
    else:
        why = (
            f'<span style="flex: 1; min-width: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; '
            f'color: {SOFT if ignore else DIM}">{note}</span>'
        )
    return (
        f'<div style="height: {ROW}px; {COLS}; border-top: 1px solid {LINE_SOFT}">'
        f'<span style="width: 40px; display: flex; justify-content: center">'
        f'<input type="checkbox"{tick} aria-label="Ignore {name}"></span>'
        f'<span style="width: 110px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; '
        f'color: {name_color}">{name}</span>'
        + why
        + f'<span style="width: 80px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; '
        f'color: {DIM}">{by}</span>'
        f'<span style="width: 62px; white-space: nowrap; color: {DIM}">{when}</span>'
        + ghost("Edit", f"Edit the note on {name}", w=28, size=11, off=not mine)
        + ghost("×", f"Remove {name}", off=not mine)
        + "</div>"
    )


def listbox(rows, empty=None):
    inner = header() + "".join(rows)
    if empty:
        inner += (
            f'<div style="flex: 1; display: flex; align-items: center; justify-content: center; padding: 0 40px; '
            f'text-align: center; line-height: 18px; color: {DIM}">{empty}</div>'
        )
    return (
        f'<div style="flex: 1; min-height: 0; display: flex; flex-direction: column; background: {PANEL}; '
        f'border: 1px solid {LINE}">' + inner + "</div>"
    )


def tools(search="", off=False):
    kind = "off" if off else "normal"
    return (
        '<div style="display: flex; gap: 8px; flex: none; height: 28px">'
        + field("Search players and notes", "Search", value=search)
        + button("Import", kind, h=28)
        + button("Sync now", kind, h=28)
        + "</div>"
    )


def addrow(name="", note="", off=False):
    return (
        '<div style="display: flex; gap: 8px; flex: none; height: 28px">'
        + field("Player name", "Player name", value=name, w=150)
        + field("Why (everyone in the guild reads this)", "Why", value=note)
        + button("Add", "off" if off else "primary", h=28)
        + "</div>"
    )


# made-up players; you are Anna, a member (not an officer)
ENTRIES = [
    ("Bertil", "Ninja looted the Onyxia bag, then left the raid", "Anna", "Today", True, True),
    ("Grimbold", "Sells boosts in guild recruitment whispers", "Cecilia", "Today", True, False),
    ("Hasse", "Took a 40g crafting fee and never delivered", "David", "2 d ago", True, False),
    ("Ylva-Ironforge", "Pulls extra packs on purpose, wiped us four times", "Anna", "5 d ago", True, True),
    ("Sigge", "Gold seller", "Erik", "2026-12-01", True, False),
    ("Torkel", "Harasses new members in whispers", "Cecilia", "2026-11-28", True, False),
    ("Malva", "Undercuts and reports guild members' auctions", "Frida", "2026-11-20", False, False),
    ("Runar", "Left mid-boss after the tank trinket dropped", "David", "2026-11-14", True, False),
    ("Osvald", "Scam trade: swapped the item before accepting", "Erik", "2026-11-02", True, False),
    ("Disa", "Kept rolling Need for off spec after being asked", "Anna", "2026-10-25", True, True),
]

STATUS_L = '<span style="color: #e6e4df">14</span> players · 1 lifted for you'
STATUS_R = "6 guild members with Blacklist online"


def tooltip(text, left, top, w=250):
    return (
        f'<div style="position: absolute; left: {left}px; top: {top}px; width: {w}px; box-sizing: border-box; '
        f'padding: 8px 10px; line-height: 16px; color: {WHITE}; background: {BG}; border: 1px solid {CONTROL_LINE}">'
        f"{text}</div>"
    )


BOARDS = {}

BOARDS["Main.dc.html"] = (
    "The list (B1, B2, B7)",
    W,
    H,
    '<div style="position: relative; flex: none">'
    + window(
        "List",
        tools() + addrow() + listbox([row(*e) for e in ENTRIES]),
        STATUS_L,
        STATUS_R,
    )
    # the mouse is over the status row
    + tooltip(
        "With Blacklist, heard in the last half hour:<br>"
        + "<br>".join(f'{n}  <span style="color: {DIM}">0.1.0</span>'
                      for n in ("Cecilia", "David", "Erik", "Frida", "Gunnar", "Olof")),
        374,
        322,
        w=258,
    )
    + "</div>",
)

edit_rows = [row(*e, editing=(i == 0)) for i, e in enumerate(ENTRIES)]
BOARDS["Edit.dc.html"] = (
    "Editing a note; entries you may not change (B5)",
    W,
    H,
    '<div style="position: relative; flex: none">'
    + window(
        "List",
        tools() + addrow("Vidar", "Spams the trade channel with gambling") + listbox(edit_rows),
        STATUS_L,
        STATUS_R,
    )
    + tooltip("Only Cecilia, who added this, or an officer can remove it.", 376, 222)
    + "</div>",
)


def check(label, checked=True, note=None):
    tick = " defaultChecked" if checked else ""
    extra = f'<span style="color: {DIM}; font-size: 11px">{note}</span>' if note else ""
    return (
        f'<label style="display: flex; align-items: center; gap: 8px; height: 15px">'
        f'<input type="checkbox"{tick}><span>{label}</span>{extra}</label>'
    )


def panel(title, inner, grow=False, gap=8):
    size = "flex: 1; min-height: 0" if grow else "flex: none"
    return (
        f'<div style="{size}; box-sizing: border-box; display: flex; flex-direction: column; gap: {gap}px; '
        f'padding: 10px 12px; background: {PANEL}; border: 1px solid {LINE}">'
        f'<div style="height: 16px; font-size: 12px; font-weight: 600; color: {HEADING}">{title}</div>'
        + inner
        + "</div>"
    )


def line(text, color=SOFT):
    return f'<div style="height: 16px; line-height: 16px; white-space: nowrap; color: {color}">{text}</div>'


BOARDS["Settings.dc.html"] = (
    "Settings (B3, B4, B8)",
    W,
    H,
    window(
        "Settings",
        panel(
            "Players on the list",
            check("Hide their chat and whispers")
            + check("Decline their group invites")
            + check("Cancel their trades and duels")
            + check("Warn me when I am grouped with one")
            + check("Tell the group why, in party or raid chat")
            + check("Tell me in chat when someone adds or removes a player"),
        )
        + panel(
            "Your guild",
            line(f'Guild <span style="color: {TEXT}">Stormwind Trading Company</span>')
            + line(f'Officers <span style="color: {TEXT}">Guild Master, Officer</span> (the top 2 ranks)')
            + line("Officers can remove any entry and edit any note. Everyone else: their own.", DIM)
            + line(
                f'To change it, an officer adds a line to the guild information: '
                f'<span style="color: {TEXT}">Blacklist officers: 3</span>',
                DIM,
            ),
            grow=True,
            gap=6,
        ),
        STATUS_L,
        STATUS_R,
    ),
)


def guide(title, points):
    items = "".join(
        f'<div style="display: flex; gap: 6px; line-height: 16px; color: {SOFT}">'
        f'<span style="color: {ACCENT_HEX}">·</span><span>{p}</span></div>'
        for p in points
    )
    return (
        '<div style="display: flex; flex-direction: column; gap: 2px">'
        f'<div style="height: 16px; font-size: 12px; font-weight: 600; color: {HEADING}">{title}</div>{items}</div>'
    )


BOARDS["Guide.dc.html"] = (
    "Guide",
    W,
    H,
    window(
        "Guide",
        f'<div style="flex: 1; min-height: 0; box-sizing: border-box; display: flex; flex-direction: column; '
        f'gap: 6px; padding: 10px 12px; background: {PANEL}; border: 1px solid {LINE}">'
        + guide(
            "One list for the whole guild",
            [
                "Add a player and say why. Every guild member running Blacklist ignores them too.",
                "Add from the List tab, a player's right-click menu, or /blacklist add Name why.",
                "Untick Ignore on a row to keep hearing that player yourself. Nobody else sees that.",
            ],
        )
        + guide(
            "Who can change what",
            [
                "Anyone in the guild adds.",
                "Removing an entry or editing its note: whoever added it, or an officer.",
                "Entries stay when the member who added them leaves the guild.",
            ],
        )
        + guide(
            "What is blocked",
            [
                "Whispers, say, yell, emotes and channel chat. Group invites, trades and duels.",
                "Never guild, party or raid chat. If one joins your group, the group is told why.",
            ],
        )
        + guide(
            "What it cannot do",
            [
                "In instances the game hides who is talking from addons, so chat is not filtered there.",
                "Speech bubbles and mail are out of reach. An invite or trade can flash before it closes.",
                "Members only get changes while online; the rest arrives within a minute of logging in.",
                "The list trusts guild members: a tampered copy of Blacklist could pass on a false entry.",
            ],
        )
        + "</div>",
        STATUS_L,
        STATUS_R,
    ),
)

BOARDS["Empty.dc.html"] = (
    "Outside a guild (B9)",
    W,
    H,
    window(
        "List",
        tools(off=True)
        + addrow(off=True)
        + listbox([], "You are not in a guild. Blacklist is a guild's shared list: it starts when you join one.<br>"
                  "A list you had in a guild you left is kept, and comes back if you rejoin."),
        "No guild",
        "",
    ),
)


# made-up names on the game's own ignore list; one unticked
IGNORED = [("Alrik", True), ("Bodil", True), ("Dagny", True), ("Folke", False), ("Gerd", True), ("Ivar", True),
           ("Jorunn", True)]
PASTED = [
    ("Alrik", "Gold seller"),
    ("Bodil Jr", "Ninja looted BoP he cannot use"),
    ("Dagny", "Scammed a guild member on a crafting order"),
    ("Folke", ""),
    ("Gerd-Ironforge", "Griefs world bosses"),
]


def subtabs(active):
    out = []
    for name in ("My ignore list", "Paste a list"):
        on = name == active
        out.append(
            f'<button style="height: 28px; box-sizing: border-box; padding: 0 12px; background: none; border: 0; '
            f'border-bottom: 2px solid {ACCENT_HEX if on else "transparent"}; font-size: 12px; '
            f'color: {HEADING if on else DIM}">{name}</button>'
        )
    return (
        f'<div style="height: 28px; flex: none; box-sizing: border-box; display: flex; gap: 2px; '
        f'border-bottom: 1px solid {LINE}">' + "".join(out) + "</div>"
    )


def import_row(name, note, ticked=True):
    tick = " defaultChecked" if ticked else ""
    return (
        f'<div style="height: {ROW}px; {COLS}; border-top: 1px solid {LINE_SOFT}">'
        f'<span style="width: 40px; display: flex; justify-content: center">'
        f'<input type="checkbox"{tick} aria-label="Add {name}"></span>'
        f'<span style="width: 150px; color: {TEXT if ticked else DIM}">{name}</span>'
        f'<span style="flex: 1; min-width: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; '
        f'color: {SOFT if ticked else DIM}">{note}</span></div>'
    )


def import_pick(source, rows, note, go):
    return (
        subtabs(source)
        + '<div style="display: flex; gap: 8px; flex: none; height: 28px">'
        + field("Why, for players without a note of their own", "Why", value=note)
        + button(go, "primary", h=28)
        + button("Cancel", h=28)
        + "</div>"
        + f'<div style="flex: 1; min-height: 0; display: flex; flex-direction: column; background: {PANEL}; '
        f'border: 1px solid {LINE}">'
        f'<div style="height: {HEAD}px; {COLS}; font-size: 11px; color: {DIM}; border-bottom: 1px solid {LINE}">'
        '<span style="width: 40px; text-align: center">Add</span><span style="width: 150px">Player</span>'
        '<span style="flex: 1">Why</span></div>'
        + "".join(rows)
        + "</div>"
    )


BOARDS["Import.dc.html"] = (
    "Importing your ignore list (B11)",
    W,
    H,
    window(
        "List",
        import_pick("My ignore list", [import_row(n, "", t) for n, t in IGNORED], "Gold sellers and spam", "Add 6 players"),
        STATUS_L,
        STATUS_R,
    ),
)

PASTE_TEXT = "<br>".join(
    ["Name, Reason"] + [f"{n}, {r}" if r else n for n, r in PASTED]
)
BOARDS["Paste.dc.html"] = (
    "Pasting a list: the text, then what was read (B12)",
    W * 2 + 12,
    H,
    window(
        "List",
        subtabs("Paste a list")
        + '<div style="display: flex; gap: 8px; flex: none; height: 28px; align-items: center">'
        + f'<span style="flex: 1; color: {SOFT}">'
        + "One player per line: Name, reason. From a spreadsheet, a CSV file or Discord."
        + "</span>"
        + button("Read the list", "primary", h=28)
        + button("Cancel", h=28)
        + "</div>"
        + f'<div style="flex: 1; min-height: 0; box-sizing: border-box; padding: 6px 8px; line-height: 16px; '
        f'color: {TEXT}; background: {BG}; border: 1px solid {ACCENT_HEX}">{PASTE_TEXT}</div>',
        STATUS_L,
        STATUS_R,
    )
    + window(
        "List",
        import_pick("Paste a list", [import_row(n, r) for n, r in PASTED], "", "Add 5 players"),
        STATUS_L,
        STATUS_R,
    ),
)


def chat(text):
    return (
        f'<div style="line-height: 17px; font-size: 13px; color: {TEXT}">'
        f'<span style="color: {ACCENT_HEX}">Blacklist:</span> {text}</div>'
    )


def menu_item(label, color=WHITE):
    return f'<div style="height: 18px; line-height: 18px; padding: 0 12px; color: {color}">{label}</div>'


BOARDS["Chat.dc.html"] = (
    "Chat lines and the right-click menu (B1, B3, B4, B8)",
    W + 220,
    230,
    f'<div style="flex: 1; box-sizing: border-box; display: flex; flex-direction: column; gap: 4px; padding: 14px; '
    f'background: rgba(0, 0, 0, 0.55)">'
    + chat(f'Cecilia added <span style="color: {WHITE}">Grimbold</span>: Sells boosts in guild recruitment whispers')
    + chat(f'David took <span style="color: {WHITE}">Olle</span> off the list.')
    + chat(f'declined a group invite from <span style="color: {WHITE}">Bertil</span> '
           f'<span style="color: {DIM}">(Ninja looted the Onyxia bag, then left the raid)</span>')
    + chat(f'cancelled a trade with <span style="color: {WHITE}">Osvald</span> '
           f'<span style="color: {DIM}">(Scam trade: swapped the item before accepting)</span>')
    + f'<div style="line-height: 17px; font-size: 13px; color: #aaaaff">[Party] [Anna]: [Blacklist] Runar is on the '
    "blacklist of &lt;Stormwind Trading Company&gt;: Left mid-boss after the tank trinket dropped (added by David, "
    "2026-11-14)</div>"
    + chat(f'<span style="color: #ffcc33">Runar is in your group.</span> '
           f'<span style="color: {DIM}">Left mid-boss after the tank trinket dropped (David, 2026-11-14)</span>')
    + chat("Only Cecilia, who added Grimbold, or an officer can remove that entry.")
    + "</div>"
    f'<div style="width: 200px; flex: none; align-self: flex-start; margin: 14px 14px 0 0; padding: 8px 0; '
    f'background: #1a1a1a; border: 1px solid #7f7f7f; font-size: 12px">'
    + menu_item("Vidar", HEADING)
    + menu_item("Whisper")
    + menu_item("Invite")
    + menu_item("Add Friend")
    + menu_item("Ignore")
    + menu_item("Add to guild blacklist")
    + menu_item("Cancel")
    + f'<div style="padding: 6px 12px 0; font-size: 11px; line-height: 14px; color: {DIM}">The menu is the game\'s '
    "own; Blacklist adds one line. It opens the window with the name filled in.</div>"
    "</div>",
)


def side_tab(top, label, on=False):
    edge = ACCENT_HEX if on else "#555555"
    glow = f"; box-shadow: 0 0 0 1px {ACCENT_HEX}" if on else ""
    return (
        f'<div title="{label}" style="position: absolute; left: 814px; top: {top}px; width: 32px; height: 32px; '
        f'box-sizing: border-box; display: flex; align-items: center; justify-content: center; font-size: 9px; '
        f'color: {DIM}; background: #2a2a2a; border: 1px solid {edge}{glow}">{label}</div>'
    )


def community(name, on=False):
    back = "#3a3324" if on else "#222222"
    return (
        f'<div style="height: 40px; box-sizing: border-box; display: flex; align-items: center; padding: 0 8px; '
        f'font-size: 11px; line-height: 14px; color: {HEADING if on else SOFT}; background: {back}; '
        f'border: 1px solid #3a3a3a">{name}</div>'
    )


EMBED_W, EMBED_H = 616, 398
BOARDS["Tab.dc.html"] = (
    "The tab in Guild & Communities (B10)",
    866,
    426,
    '<div style="position: relative; width: 866px; height: 426px; flex: none">'
    # the game's own window, sketched: 814 x 426, the communities list on the left, its tabs down the right side
    '<div style="position: absolute; left: 0; top: 0; width: 814px; height: 426px; box-sizing: border-box; '
    'background: #1b1b1b; border: 1px solid #666666">'
    f'<div style="height: 22px; line-height: 22px; text-align: center; font-size: 12px; color: {HEADING}; '
    'background: #2b2b2b; border-bottom: 1px solid #555555">Guild &amp; Communities</div>'
    '<div style="position: absolute; left: 4px; top: 26px; width: 162px; display: flex; flex-direction: column; '
    'gap: 4px">'
    + community("Stormwind Trading Company", True)
    + community("Friday Dungeons")
    + community("Join or create a community")
    + "</div></div>"
    + side_tab(36, "Chat")
    + side_tab(88, "Roster")
    + side_tab(140, "Perks")
    + side_tab(192, "Info")
    + side_tab(244, "Play")
    + side_tab(296, "BL", True)
    + f'<div style="position: absolute; left: 192px; top: 23px">'
    + window(
        "List",
        tools() + addrow() + listbox([row(*e) for e in ENTRIES[:8]]),
        STATUS_L,
        STATUS_R,
        embedded=True,
        w=EMBED_W,
        h=EMBED_H,
    )
    + "</div>"
    f'<div style="position: absolute; left: 822px; top: 336px; width: 44px; font-size: 10px; line-height: 12px; '
    f'color: {DIM}">The window and its tabs are the game\'s own. Blacklist adds the last tab.</div>'
    "</div>",
)

LAYOUT = {
    "Main.dc.html": (0, 0),
    "Edit.dc.html": (720, 0),
    "Settings.dc.html": (1440, 0),
    "Guide.dc.html": (0, 594),
    "Empty.dc.html": (720, 594),
    "Chat.dc.html": (1440, 594),
    "Tab.dc.html": (0, 1188),
    "Import.dc.html": (940, 1188),
    "Paste.dc.html": (0, 1700),
}

os.makedirs(OUT, exist_ok=True)
boards = {}
for name, (title, w, h, body) in BOARDS.items():
    with open(os.path.join(OUT, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(board(title, w, h, body))
    x, y = LAYOUT[name]
    boards[name] = {"x": x, "y": y, "w": w, "h": h, "title": title}

index = {
    "v": 3,
    "createdOnFiles": {"v": 1, "at": "2026-12-12T18:00:00Z"},
    "title": "Blacklist: design",
    "launch": {"view": "canvas"},
    "pages": [],
    "boards": boards,
    "order": list(BOARDS),
    "notes": {"title": {"x": 0, "y": -300, "text": "Blacklist", "kind": "title1", "maxW": 2300}},
    "designSystems": [],
}
with open(os.path.join(OUT, "canvas.json"), "w", encoding="utf-8", newline="\n") as f:
    json.dump(index, f, separators=(",", ":"))
print("wrote", len(BOARDS), "boards to", os.path.normpath(OUT), "primary", PRIMARY)
