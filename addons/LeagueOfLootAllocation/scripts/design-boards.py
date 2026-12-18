#!/usr/bin/env python3
"""Writes the design canvas boards (docs/design/canvas/*.dc.html and canvas.json) from shared pieces, so every
board draws the window the same way. The look is AME's (Core/UI/Tokens.lua there and here); LOLA's own accent
is green. Run: python scripts/design-boards.py"""
import json
import os
import sys

import roll_cards

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "design", "canvas")

# colours: AME's Core/UI/Tokens.lua
BG, PANEL, CONTROL = "#0f1014", "#15171c", "#1d2027"
CHROME_TOP, CHROME_BOTTOM = "#241e15", "#16130e"
LINE, LINE_SOFT, CONTROL_LINE = "#262930", "#1e2127", "#3a3d44"
FRAME, FRAME_LIT = "#5a4a2e", "#6b5a3a"
TEXT, SOFT, DIM = "#e6e4df", "#cfcdc7", "#9a9fa8"
HEADING, TAB, WHITE = "#ffd100", "#c9b68c", "#ffffff"
UP, DOWN = "#5fd068", "#e0584a"  # better / worse
ACCENT = (79, 180, 119)
ACCENT_HEX = "#%02x%02x%02x" % ACCENT
# item quality, for every name LOLA draws: the roll cards' colours (rare and epic lightened to read on dark)
Q = {"common": "#ffffff", "uncommon": "#1eff00", "rare": "#3d9bff", "epic": "#b866ff"}
# the same in what the game draws itself, which an addon does not change: chat, a tooltip's title, its own windows
GAME_Q = {"common": "#ffffff", "uncommon": "#1eff00", "rare": "#0070dd", "epic": "#a335ee"}
# the game's tooltip
TIP_BG, TIP_EDGE = "#090b16", "#6f7380"

# the bag's green arrow (atlas bags-greenarrow), the game's upgrade mark: the game font has no triangles
UP_ARROW = (
    '<svg width="12" height="12" viewBox="0 0 12 12" style="vertical-align: -1px">'
    f'<path d="M6 1 L11 7 H8 V11 H4 V7 H1 Z" fill="{UP}" stroke="#0b3d12" stroke-width="1"/></svg> '
)

# GearScore (G14): fixed colours, the game's quality colours; purple from 900 (mostly raid epics), 1100 and up orange
GS_BANDS = [(0, "#9d9d9d"), (200, "#ffffff"), (400, "#1eff00"), (600, "#0070dd"), (900, "#a335ee"), (1100, "#ff8000")]


def gs_color(score):
    color = GS_BANDS[0][1]
    for floor, c in GS_BANDS:
        if score >= floor:
            color = c
    return color



MY_GS = 776  # the score the boards show as yours

W, H = 840, 520
LOOT_H = 580  # the loot window
ROW, HEAD = 28, 24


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
input[type=text]{{height:24px;box-sizing:border-box;padding:0 6px;font:12px Inter,system-ui,sans-serif;color:{TEXT};background:{BG};border:1px solid {CONTROL_LINE}}}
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


def button(label, kind="normal", w=None, h=24, off=False):
    look = {
        "normal": f"background: {CONTROL}; border: 1px solid {CONTROL_LINE}; color: {SOFT}",
        "primary": f"background: {PRIMARY}; border: 1px solid {ACCENT_HEX}; color: {WHITE}",
    }[kind]
    width = f"width: {w}px; padding: 0" if w else "padding: 0 11px"
    if off:  # as the game draws it: faded, the primary one without its green
        look = f"background: {CONTROL}; border: 1px solid {CONTROL_LINE}; color: {SOFT}; opacity: 0.45"
    return f'<button style="flex: none; height: {h}px; {width}; {look}">{label}</button>'


def dropdown(label, w):
    return (
        f'<button style="flex: none; width: {w}px; height: 24px; box-sizing: border-box; display: flex; '
        f'align-items: center; justify-content: space-between; padding: 0 8px; background: {CONTROL}; '
        f'border: 1px solid {CONTROL_LINE}; color: {TEXT}; font-size: 12px">'
        f'<span>{label}</span><span style="color: {DIM}">▾</span></button>'
    )


def icon(quality, size=16, glyph=""):
    """An item's icon: the game draws the real one; the board a square edged in the quality colour."""
    return (
        f'<span aria-hidden="true" style="width: {size}px; height: {size}px; flex: none; box-sizing: border-box; '
        f'display: inline-flex; align-items: center; justify-content: center; font-size: {size // 2}px; '
        f'color: {DIM}; background: linear-gradient(180deg, #3b3f48, #1b1d22); border: 1px solid {Q[quality]}">'
        f"{glyph}</span>"
    )


def item(name, quality, size=16, gap=6):
    """Every item name is a link: quality colour, icon, tooltip on hover, Shift-click links it in chat."""
    return (
        f'<a href="#" style="display: inline-flex; align-items: center; gap: {gap}px; min-width: 0; '
        f'text-decoration: none; color: {Q[quality]}">{icon(quality, size)}'
        f'<span style="white-space: nowrap; overflow: hidden; text-overflow: ellipsis">[{name}]</span></a>'
    )


TABS = ("Best in slot", "Compare", "Scales", "Guide", "Settings")


def tabs(active):
    out = []
    for name in TABS:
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


def window(tab, body, left, right, w=W, h=H):
    return (
        f'<div style="width: {w}px; height: {h}px; flex: none; box-sizing: border-box; display: flex; '
        f'flex-direction: column; background: {BG}; border: 1px solid {FRAME}">'
        f'<div style="height: 36px; flex: none; box-sizing: border-box; display: flex; align-items: center; '
        f"justify-content: space-between; padding: 0 8px 0 14px; "
        f"background: linear-gradient(180deg, {CHROME_TOP}, {CHROME_BOTTOM}); border-bottom: 1px solid {FRAME_LIT}; "
        f'box-shadow: inset 4px 0 0 {gs_color(MY_GS)}">'
        f'<span style="font-family: Marcellus, Georgia, serif; font-size: 15px; color: {HEADING}">LOLA</span>'
        f'<button aria-label="Close" style="width: 24px; height: 24px; padding: 0; background: none; border: 0; '
        f'color: {TAB}; font-size: 16px">×</button></div>'
        + tabs(tab)
        + '<div style="flex: 1; min-height: 0; box-sizing: border-box; display: flex; flex-direction: column; '
        'gap: 10px; padding: 10px">' + body + "</div>"
        f'<div style="height: 26px; flex: none; box-sizing: border-box; display: flex; align-items: center; '
        f"justify-content: space-between; padding: 0 12px; font-size: 11px; color: {DIM}; "
        f'background: {CHROME_BOTTOM}; border-top: 1px solid {FRAME}"><span>{left}</span><span>{right}</span></div>'
        "</div>"
    )


COLS = "display: flex; align-items: center; gap: 10px; padding: 0 8px; box-sizing: border-box; flex: none"
STATUS_L = f'Scale <span style="color: {TEXT}">Restoration</span> · from your Resto set'
STATUS_R = "Item data: WoWSims Forever, 2026-12-15"


def table(head, rows):
    """The widget datatable (Core/UI/Parts/Table.lua)"""
    return (
        f'<div style="flex: 1; min-height: 0; display: flex; flex-direction: column; background: {PANEL}; '
        f'border: 1px solid {LINE}">'
        f'<div style="height: {HEAD}px; {COLS}; font-size: 11px; color: {DIM}; border-bottom: 1px solid {LINE}">'
        + head
        + "</div>"
        + "".join(rows)
        + "</div>"
    )


def cell(w, inner, color=SOFT, align="left", grow=False):
    size = "flex: 1; min-width: 0" if grow else f"width: {w}px; flex: none"
    return (
        f'<span style="{size}; display: flex; align-items: center; justify-content: '
        f'{"flex-end" if align == "right" else "center" if align == "center" else "flex-start"}; '
        f'white-space: nowrap; overflow: hidden; color: {color}">{inner}</span>'
    )


def tick(on):
    return (
        f'<svg aria-label="{"In your bags" if on else "Not owned"}" role="img" width="12" height="12" viewBox="0 0 12 12">'
        + (
            f'<path d="M2 6.5 5 9.5 10 3" fill="none" stroke="{ACCENT_HEX}" stroke-width="2"></path>'
            if on
            else f'<circle cx="6" cy="6" r="2" fill="{CONTROL_LINE}"></circle>'
        )
        + "</svg>"
    )


# --- Best in slot: the character screen (G6, G7) -------------------------------------------------------------------
# Laid out like the game's character window: eight slots down each side, the weapons below, the model between. A
# small slot beside each enchantable slot holds the enchant. Real classic items and enchants, used as examples only;
# sources and scores are illustrative. The real lists come from LeagueOfLootAllocation_Data.
DOLL_H = 640
OWNED = f'<span style="color: {ACCENT_HEX}">Owned</span> · '

# slot, item, quality, source, owned, enchant (None: the slot takes none)
LEFT = [
    ("Head", "Wildheart Cowl", "rare", "Scholomance · Darkmaster Gandling", True, "Lesser Arcanum of Voracity"),
    ("Neck", "Animated Chain Necklace", "rare", "Stratholme", False, "Healing Power"),
    ("Shoulder", "Wildheart Spaulders", "rare", "Upper Blackrock Spire · Gyth", False, ""),
    ("Back", "Hide of the Wild", "rare", "Leatherworking", True, "Greater Resistance"),
    ("Chest", "Wildheart Vest", "rare", "Upper Blackrock Spire · Drakkisath", True, "Greater Stats"),
    ("Shirt", None, None, None, False, None),
    ("Tabard", None, None, None, False, None),
    ("Wrist", "Wildheart Bracers", "rare", "World drop", False, "Superior Spirit"),
]
RIGHT = [
    ("Hands", "Wildheart Gloves", "rare", "Scholomance", False, ""),
    ("Waist", "Wildheart Belt", "rare", "World drop", False, None),
    ("Legs", "Wildheart Kilt", "rare", "Scholomance", True, "Lesser Arcanum of Voracity"),
    ("Feet", "Wildheart Boots", "rare", "Lower Blackrock Spire · Mother Smolderweb", False, "Minor Speed"),
    ("Finger", "Maiden's Circle", "rare", "Stratholme", False, None),
    ("Finger", "Rosewine Circle", "rare", "Dire Maul", True, None),
    ("Trinket", "Royal Seal of Eldre'Thalas", "rare", "Dire Maul · class quest", True, None),
    ("Trinket", "Briarwood Reed", "rare", "Stratholme", False, None),
]
WEAPONS = [
    ("Main hand", "Rod of the Ogre Magi", "rare", "Dire Maul · King Gordok", True, "Major Intellect"),
    ("Off hand", None, None, None, False, None),
    ("Relic", "Idol of Rejuvenation", "rare", "Dire Maul · quest", False, None),
]


def big_slot(slot, quality, picked=False):
    if not quality:
        # the game's own empty-slot picture for the slot (GetInventorySlotInfo), sketched: grey slot art
        return (
            f'<div title="{slot}: the game\'s empty-slot picture" aria-label="{slot}, empty" style="width: 37px; '
            f"height: 37px; flex: none; box-sizing: border-box; display: flex; align-items: center; "
            f"justify-content: center; font-size: 9px; color: #8a8a8a; "
            f'background: radial-gradient(circle, #4a4a4a, #1e1e1e 75%); border: 1px solid #2c2c2c">{slot}</div>'
        )
    ring = f"; box-shadow: 0 0 0 2px {ACCENT_HEX}" if picked else ""
    return (
        f'<a href="#" aria-label="{slot}" style="width: 37px; height: 37px; flex: none; box-sizing: border-box; '
        f"display: block; background: linear-gradient(180deg, #3b3f48, #1b1d22); "
        f'border: 1px solid {Q[quality]}{ring}"></a>'
    )


def enchant_slot(enchant, picked=False):
    """The small slot: the enchant's icon; empty and dashed when the list names none; absent if the slot takes none.
    A click lists every enchant for the item; the opened one has the accent's ring."""
    if enchant is None:
        return '<span style="width: 18px; flex: none"></span>'
    ring = f"; box-shadow: 0 0 0 2px {ACCENT_HEX}" if picked else ""
    if enchant == "":
        return (
            f'<a href="#" title="No enchant in this list: click for every choice" style="width: 18px; height: 18px; '
            f'flex: none; box-sizing: border-box; display: block; border: 1px dashed {CONTROL_LINE}{ring}"></a>'
        )
    return (
        f'<a href="#" aria-label="Enchant: {enchant}" title="{enchant}: click for every choice" style="width: 18px; '
        f"height: 18px; flex: none; box-sizing: border-box; display: block; "
        f'background: linear-gradient(180deg, #4a4f5a, #22252b); border: 1px solid {Q["uncommon"]}{ring}"></a>'
    )


def slot_text(name, quality, source, owned, enchant, right=False):
    if not name:
        return '<span style="flex: 1; min-width: 0"></span>'
    align = "flex-end" if right else "flex-start"
    ench = f'<span style="color: {Q["uncommon"]}">{enchant}</span>' if enchant else ""
    return (
        f'<span style="flex: 1; min-width: 0; display: flex; flex-direction: column; align-items: {align}; gap: 1px; '
        f'text-align: {"right" if right else "left"}">'
        f'<a href="#" style="max-width: 100%; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; '
        f'text-decoration: none; color: {Q[quality]}">[{name}]</a>'
        f'<span style="max-width: 100%; font-size: 11px; white-space: nowrap; overflow: hidden; '
        f'text-overflow: ellipsis; color: {DIM}">{OWNED if owned else ""}{source}</span>'
        f'<span style="max-width: 100%; font-size: 11px; white-space: nowrap; overflow: hidden; '
        f'text-overflow: ellipsis">{ench}</span>'
        "</span>"
    )


def doll_slot(slot, name, quality, source, owned, enchant, right=False, picked=False, w=250, ench_picked=False):
    parts = [
        big_slot(slot, quality, picked),
        enchant_slot(enchant, ench_picked),
        slot_text(name, quality, source, owned, enchant, right),
    ]
    if right:
        parts.reverse()
    return (
        f'<div style="width: {w}px; height: 46px; flex: none; display: flex; align-items: center; gap: 6px">'
        + "".join(parts)
        + "</div>"
    )


def model(inner=None):
    if inner is None:
        inner = (
            f'<div style="margin: auto; padding: 0 16px; text-align: center; line-height: 16px; color: {DIM}">'
            "Your character in this loadout: the game's own model, every item tried on. Drag to turn, wheel to "
            "zoom.</div>"
        )
    return (
        f'<div style="flex: 1; min-width: 0; align-self: stretch; box-sizing: border-box; display: flex; '
        f"flex-direction: column; background: linear-gradient(180deg, #23252b, #101114); "
        f'border: 1px solid {LINE}">{inner}</div>'
    )


def doll(picked=None, centre=None, ench_picked=None, centre_full=None):
    def col(rows, right):
        return (
            '<div style="width: 250px; flex: none; display: flex; flex-direction: column; justify-content: '
            'space-between">'
            + "".join(
                doll_slot(*r, right=right, picked=(r[1] == picked), ench_picked=(r[1] == ench_picked)) for r in rows
            )
            + "</div>"
        )

    weapons = (
        '<div style="display: flex; justify-content: space-between; flex: none; height: 46px">'
        + "".join(doll_slot(*r, picked=(r[1] == picked), w=250) for r in WEAPONS)
        + "</div>"
    )
    return (
        '<div style="flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 10px">'
        '<div style="flex: 1; min-height: 0; display: flex; gap: 12px">'
        + col(LEFT, False)
        + (centre_full or model(centre))
        + col(RIGHT, True)
        + "</div>"
        + weapons
        + "</div>"
    )


def segmented(options, active):
    out = []
    for name in options:
        on = name == active
        out.append(
            f'<button style="height: 24px; padding: 0 10px; font-size: 12px; '
            f"background: {PRIMARY if on else CONTROL}; border: 1px solid {ACCENT_HEX if on else CONTROL_LINE}; "
            f'color: {WHITE if on else SOFT}">{name}</button>'
        )
    return '<div style="display: flex; flex: none">' + "".join(out) + "</div>"


def doll_tools():
    return (
        '<div style="display: flex; gap: 8px; flex: none; height: 24px; align-items: center">'
        + dropdown("Set: Resto · Restoration", 190)
        + dropdown("Loadout: Raid BiS · phase 2", 210)
        + segmented(("Loadout", "My set"), "Loadout")
        + '<span style="flex: 1"></span>'
        + f'<span style="color: {DIM}">Score</span><span style="color: {TEXT}">482.0</span>'
        + f'<span style="color: {DIM}">· Resto set 371.5 (77%)</span>'
        + "</div>"
    )

# the set menu, open: each equipment set with its loadouts; WoWSims' are read-only, a copy is yours to change
def menu_head(text):
    return (
        f'<div style="height: 22px; line-height: 22px; padding: 0 10px; font-size: 11px; font-weight: 600; '
        f'color: {HEADING}">{text}</div>'
    )


def menu_row(name, note, on=False):
    return (
        f'<button style="width: 100%; height: 24px; box-sizing: border-box; display: flex; align-items: center; '
        f"justify-content: space-between; gap: 8px; padding: 0 10px; border: 0; font-size: 12px; text-align: left; "
        f'background: {CONTROL if on else "transparent"}; color: {WHITE if on else TEXT}">'
        f'<span>{name}</span><span style="font-size: 11px; color: {DIM}">{note}</span></button>'
    )


def menu_action(text):
    return (
        f'<button style="width: 100%; height: 22px; box-sizing: border-box; display: block; padding: 0 10px 0 30px; '
        f'border: 0; font-size: 12px; text-align: left; background: transparent; color: {TEXT}">{text}</button>'
    )


def menu_radio(name, on=False):
    dot = (
        f'<span style="width: 12px; height: 12px; flex: none; box-sizing: border-box; border-radius: 50%; '
        f'border: 1px solid {DIM}; background: {HEADING if on else "transparent"}; '
        f'box-shadow: inset 0 0 0 2px {TIP_BG}"></span>'
    )
    return (
        f'<button style="width: 100%; height: 22px; box-sizing: border-box; display: flex; align-items: center; '
        f'gap: 8px; padding: 0 10px; border: 0; font-size: 12px; text-align: left; background: transparent; '
        f'color: {TEXT}">{dot}<span>{name}</span></button>'
    )


# The loadout menu is the game's own menu (titles, radio rows, a divider, plain rows): LOLA's three, WoWSims',
# then yours; below, what to do with them. Picking a slot's item in one of yours changes it.
LOADOUT_MENU = (
    f'<div style="position: absolute; left: 280px; top: 100px; width: 230px; box-sizing: border-box; '
    f'padding: 8px 0; background: {TIP_BG}; border: 1px solid {HEADING}; border-radius: 6px; '
    f'box-shadow: 0 6px 18px #000000">'
    + menu_head("LOLA")
    + menu_radio("Raid BiS \u00b7 phase 1", True)
    + menu_radio("Pre-raid BiS")
    + menu_radio("Low effort")
    + menu_head("WoWSims")
    + menu_radio("Pre-BiS")
    + menu_head("Yours")
    + menu_radio("My resto goal")
    + f'<div style="height: 1px; margin: 6px 10px; background: {CONTROL_LINE}"></div>'
    + menu_action("New, from my set")
    + menu_action("Copy this loadout")
    + menu_action("Rename")
    + menu_action("Delete")
    + menu_action("Import from WoWSims")
    + menu_action("Export for WoWSims")
    + menu_action("Shopping list of what's missing")
    + "</div>"
)

# Rename, New, Copy and Import ask in the toolbar, in place of the loadout menu
RENAME_TOOLS = (
    '<div style="display: flex; gap: 8px; flex: none; height: 24px; align-items: center">'
    + dropdown("Set: Resto · Restoration", 200)
    + f'<input type="text" aria-label="Loadout name" defaultValue="My resto goal" style="width: 230px; '
    f'border-color: {ACCENT_HEX}">'
    + button("Keep", "primary")
    + button("Cancel")
    + '<span style="flex: 1"></span>'
    + f'<span style="color: {DIM}">Name your loadout</span>'
    + "</div>"
)


BOARDS = {}

BOARDS["Main.dc.html"] = (
    "Best in slot, on the character screen (G6)",
    W,
    DOLL_H,
    window(
        "Best in slot",
        doll_tools() + doll(),
        f'<span style="color: {TEXT}">7</span> of 16 owned · click a slot for every choice',
        "Loadout: LOLA's raid BiS, from your Restoration scale",
        h=DOLL_H,
    ),
)

# Caps (G15): where the shown gear stands against the scale's caps, under the model; worn gear or the loadout's.
# Green when reached, red with what is short. Hit and expertise in % and rating, defense in skill.
def cap_line(label, have, note, ok):
    return (
        f'<div style="height: 20px; display: flex; align-items: center; gap: 8px; padding: 0 8px">'
        f'<span style="width: 72px; flex: none; color: {SOFT}; white-space: nowrap">{label}</span>'
        f'<span style="width: 100px; flex: none; color: {TEXT}; white-space: nowrap">{have}</span>'
        f'<span style="flex: 1; min-width: 0; text-align: right; white-space: nowrap; '
        f'color: {UP if ok else DOWN}">{note}</span></div>'
    )


def caps_box(lines, title="Caps", sub=""):
    return (
        f'<div style="flex: none; display: flex; flex-direction: column; padding: 4px 0 6px; background: {PANEL}; '
        f'border: 1px solid {LINE}">'
        f'<div style="height: 22px; display: flex; align-items: center; gap: 8px; padding: 0 8px">'
        f'<span style="font-weight: 600; color: {HEADING}">{title}</span>'
        f'<span style="flex: 1; text-align: right; font-size: 11px; color: {DIM}">{sub}</span></div>'
        + "".join(lines)
        + "</div>"
    )


BEAR_CAPS = [
    cap_line("Hit", "6.1% of 8%", "19 short", False),
    cap_line("Expertise", "7.2% of 6.5%", "reached", True),
    cap_line("Defense", "432 of 440", "8 short", False),
]

BOARDS["Caps.dc.html"] = (
    "Caps under the model: what is reached, what is short (G15)",
    W,
    DOLL_H,
    window(
        "Best in slot",
        '<div style="display: flex; gap: 8px; flex: none; height: 24px; align-items: center">'
        + dropdown("Set: Tank \u00b7 Feral (bear)", 190)
        + dropdown("Loadout: Raid BiS \u00b7 phase 1", 210)
        + segmented(("Loadout", "My set"), "My set")
        + '<span style="flex: 1"></span>'
        + f'<span style="color: {DIM}">Score</span><span style="color: {TEXT}">1840.2</span>'
        + "</div>"
        + doll(
            centre_full='<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 8px">'
            + model()
            + caps_box(BEAR_CAPS, sub="your Tank set")
            + "</div>"
        ),
        f'<span style="color: {TEXT}">9</span> of 16 owned \u00b7 click a slot for every choice',
        "My set: what you wear, scored with your Feral (bear) scale",
        h=DOLL_H,
    ),
)

# The game's character window with LOLA's caps under it: the worn gear, the active set's scale; a shield tank also
# sees crushing blows (miss, dodge, parry and block against a boss, from the character sheet).
CHAR_CAPS = [
    cap_line("Hit", "8.0% of 8%", "reached", True),
    cap_line("Expertise", "5.0% of 6.5%", "15 short", False),
    cap_line("Defense", "441 of 440", "crit immune", True),
    cap_line("Crushing", "101.2% of 102.4%", "1.2% short", False),
]

BOARDS["CharCaps.dc.html"] = (
    "Caps on the character window (G15)",
    380,
    520,
    '<div style="display: flex; flex-direction: column; padding: 16px; gap: 0">'
    '<div style="height: 380px; box-sizing: border-box; padding: 8px; display: flex; flex-direction: column; gap: 6px; '
    'background: #1b1b1b; border: 1px solid #666666">'
    f'<div style="height: 20px; line-height: 20px; text-align: center; color: {HEADING}; font-size: 12px">'
    "Character</div>"
    f'<div style="flex: 1; display: flex; align-items: center; justify-content: center; color: {DIM}; '
    'text-align: center; padding: 0 24px; line-height: 16px">'
    "The game's own character window: slots, model and stats as the game draws them.</div></div>"
    + '<div style="margin-top: 2px">'
    + caps_box(CHAR_CAPS, "LOLA \u00b7 caps", "Protection")
    + "</div>"
    + f'<div style="margin-top: 10px; line-height: 16px; color: {DIM}">Under the character window, while the '
    "character tab is open: the gear you wear against your active scale's caps, your talents and race in. "
    "Short is in rating (skill for defense, % for crushing). Hidden for healers, and in Settings.</div>"
    "</div>",
)

ALTS = [
    ("Animated Chain Necklace", "rare", "Stratholme", "21.0", False, True),
    ("Mark of Fordring", "rare", "Eastern Plaguelands · quest", "17.6", False, False),
    ("Amulet of the Moon", "uncommon", "World drop", "11.2", True, False),
]


def choice(rank, name, quality, source, score, owned, picked):
    back = f"; background: {CONTROL}" if picked else ""
    return (
        f'<div style="height: 40px; flex: none; box-sizing: border-box; display: flex; align-items: center; gap: 8px; '
        f'padding: 0 8px; border-top: 1px solid {LINE_SOFT}{back}">'
        f'<span style="width: 18px; flex: none; text-align: right; color: {DIM}">{rank}</span>'
        + icon(quality, 24)
        + '<span style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 1px">'
        f'<a href="#" style="white-space: nowrap; overflow: hidden; text-overflow: ellipsis; text-decoration: none; '
        f'color: {Q[quality]}">[{name}]</a>'
        f'<span style="font-size: 11px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: {DIM}">'
        f'{OWNED if owned else ""}{source}</span></span>'
        f'<span style="flex: none; color: {TEXT}">{score}</span>'
        "</div>"
    )


def link(name, quality):
    return (
        f'<a href="#" style="white-space: nowrap; overflow: hidden; text-overflow: ellipsis; text-decoration: none; '
        f'color: {Q[quality]}">[{name}]</a>'
    )


# Weapons are ranked as what fills both hands: a two-hander against every main hand + off hand pair. Only items
# the character can use are listed (level, armour and weapon types the class can learn); a weapon skill not yet
# trained is said, with where to learn it.
WEAPON_CHOICES = [
    ([("Rod of the Ogre Magi", "rare")], f"{OWNED}Two-hand staff · Dire Maul", "30.4", True, None),
    (
        [("Hand of Edward the Odd", "epic"), ("Ancient Cornerstone Grimoire", "epic")],
        "Main hand + off hand · Dire Maul, Scholomance",
        "33.9",
        False,
        None,
    ),
    (
        [("Lifeforce Dirk", "epic"), ("Tome of Shadow Force", "rare")],
        "Main hand + off hand · Zul'Gurub, Scholomance",
        "32.7",
        False,
        "Learn Daggers from a weapon master",
    ),
    ([("Warden Staff", "epic")], "Two-hand staff · Onyxia's Lair", "18.2", False, None),
]


def combo_choice(rank, items, source, score, picked, learn):
    back = f"; background: {CONTROL}" if picked else ""
    names = f'<span style="color: {DIM}"> + </span>'.join(link(n, q) for n, q in items)
    note = f'<span style="color: {HEADING}">{learn}</span>' if learn else source
    return (
        f'<div style="height: 40px; flex: none; box-sizing: border-box; display: flex; align-items: center; gap: 8px; '
        f'padding: 0 8px; border-top: 1px solid {LINE_SOFT}{back}">'
        f'<span style="width: 18px; flex: none; text-align: right; color: {DIM}">{rank}</span>'
        + "".join(icon(q, 24) for _, q in items)
        + '<span style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 1px">'
        f'<span style="white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{names}</span>'
        f'<span style="font-size: 11px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: {DIM}">'
        f"{note}</span></span>"
        f'<span style="flex: none; color: {TEXT}">{score}</span>'
        "</div>"
    )


PICKER = (
    f'<div style="flex: none; height: 30px; box-sizing: border-box; display: flex; align-items: center; '
    f'justify-content: space-between; padding: 0 8px; border-bottom: 1px solid {LINE}">'
    f'<span style="flex: none; font-weight: 600; color: {HEADING}">Weapons · every choice</span>'
    f'<span style="min-width: 0; margin-left: 8px; font-size: 11px; white-space: nowrap; overflow: hidden; '
    f'text-overflow: ellipsis; color: {DIM}">both hands, by your Restoration score, set bonuses counted</span></div>'
    + "".join(combo_choice(i + 1, *a) for i, a in enumerate(sorted(WEAPON_CHOICES, key=lambda c: -float(c[2]))))
    + f'<div style="padding: 6px 8px; font-size: 11px; color: {DIM}">Items you can use at level 60, '
    "or learn to use</div>"
    + f'<div style="margin-top: auto; padding: 8px; display: flex; gap: 6px; border-top: 1px solid {LINE}">'
    + button("Compare with mine")
    + button("Back")
    + "</div>"
)

BOARDS["Slot.dc.html"] = (
    "A slot opened: every choice, ranked (G6, G7)",
    W,
    DOLL_H,
    window(
        "Best in slot",
        doll_tools() + doll(picked="Rod of the Ogre Magi", centre=PICKER),
        f'<span style="color: {TEXT}">7</span> of 16 owned · click a slot for every choice',
        "Loadout: LOLA's raid BiS, from your Restoration scale",
        h=DOLL_H,
    ),
)

# An enchant slot opened: every enchant that fits the item and the class, ranked by the stats it gives under the
# scale. The enchant's own icon and name (the game's spell tooltip on hover); below, its stats and where it comes
# from. Resistances count a little when the scale gives them no weight; an enchant whose stats the scale does not
# weigh at all scores a dash.
ENCHANT_CHOICES = [
    ("Superior Spirit", "+9 Spirit · Enchanting · crafted", "12.6", True),
    ("Healing Power", "+24 Healing, +8 Spell damage · Enchanting · crafted", "12.0", False),
    ("Greater Intellect", "+7 Intellect · Enchanting · crafted", "3.1", False),
    ("Superior Stamina", "+9 Stamina · Enchanting · crafted", "1.8", False),
    ("Lesser Agility", "+3 Agility · Alterac Mountains · vendor", "—", False),
]


def enchant_choice(rank, name, source, score, picked):
    back = f"; background: {CONTROL}" if picked else ""
    return (
        f'<div style="height: 40px; flex: none; box-sizing: border-box; display: flex; align-items: center; gap: 8px; '
        f'padding: 0 8px; border-top: 1px solid {LINE_SOFT}{back}">'
        f'<span style="width: 18px; flex: none; text-align: right; color: {DIM}">{rank}</span>'
        + icon("uncommon", 24)
        + '<span style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 1px">'
        f'<a href="#" title="The enchant\'s tooltip" style="white-space: nowrap; overflow: hidden; '
        f'text-overflow: ellipsis; text-decoration: none; color: {Q["uncommon"]}">{name}</a>'
        f'<span style="font-size: 11px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: {DIM}">'
        f"{source}</span></span>"
        f'<span style="flex: none; color: {TEXT}">{score}</span>'
        "</div>"
    )


ENCHANT_PICKER = (
    f'<div style="flex: none; height: 30px; box-sizing: border-box; display: flex; align-items: center; '
    f'justify-content: space-between; padding: 0 8px; border-bottom: 1px solid {LINE}">'
    f'<span style="flex: none; font-weight: 600; color: {HEADING}">Wrist enchant · every choice</span>'
    f'<span style="min-width: 0; margin-left: 8px; font-size: 11px; white-space: nowrap; overflow: hidden; '
    f'text-overflow: ellipsis; color: {DIM}">for Wildheart Bracers, by your Restoration score</span></div>'
    + "".join(enchant_choice(i + 1, *a) for i, a in enumerate(ENCHANT_CHOICES))
    + f'<div style="padding: 6px 8px; font-size: 11px; color: {DIM}">Enchants that fit the item and your class '
    "· proc and speed enchants are not scored</div>"
    + f'<div style="margin-top: auto; padding: 8px; display: flex; gap: 6px; border-top: 1px solid {LINE}">'
    + button("Back")
    + "</div>"
)

BOARDS["Enchant.dc.html"] = (
    "An enchant slot opened: every enchant, ranked (G6)",
    W,
    DOLL_H,
    window(
        "Best in slot",
        doll_tools() + doll(ench_picked="Wildheart Bracers", centre=ENCHANT_PICKER),
        f'<span style="color: {TEXT}">7</span> of 16 owned · click a slot for every choice',
        "Loadout: LOLA's raid BiS, from your Restoration scale",
        h=DOLL_H,
    ),
)

BOARDS["Loadouts.dc.html"] = (
    "Loadouts per equipment set: LOLA's, WoWSims' and yours (G11)",
    W,
    DOLL_H,
    '<div style="position: relative; flex: none">'
    + window(
        "Best in slot",
        doll_tools() + doll(),
        f'<span style="color: {TEXT}">7</span> of 16 owned · click a slot for every choice',
        "Loadout: LOLA's raid BiS, from your Restoration scale",
        h=DOLL_H,
    )
    + LOADOUT_MENU
    + "</div>",
)


# --- Tooltips (G1, G4, G5, G7) --------------------------------------------------------------------------------------
def tip_line(left, right="", color=WHITE, rcolor=None):
    r = f'<span style="color: {rcolor or color}">{right}</span>' if right else ""
    return (
        f'<div style="display: flex; justify-content: space-between; gap: 16px; line-height: 16px; '
        f'color: {color}">{left}{r}</div>'
    )


def game_tip(name, quality, ada, w=300):
    """The game's own tooltip, sketched; its own lines are summarised, LOLA's lines are drawn exactly."""
    return (
        f'<div style="width: {w}px; flex: none; align-self: flex-start; box-sizing: border-box; padding: 8px 10px; '
        f'font-size: 12px; background: {TIP_BG}; border: 1px solid {TIP_EDGE}; border-radius: 4px">'
        f'<div style="font-size: 14px; line-height: 18px; color: {GAME_Q[quality]}">{name}</div>'
        f'<div style="margin: 4px 0 6px; padding: 6px 8px; line-height: 16px; color: {DIM}; '
        f'border: 1px dashed #3a3d50">The game\'s own lines: binding, slot, stats, effects, set, durability</div>'
        + ada
        + "</div>"
    )


def ada_head(scale):
    return tip_line(
        f'<span><span style="color: {ACCENT_HEX}">LOLA</span> · {scale}</span>', "", WHITE
    )


TIP_UPGRADE = game_tip(
    "Wildheart Spaulders",
    "rare",
    ada_head("Restoration")
    + tip_line("Score", "24.0", SOFT, WHITE)
    + tip_line(
        f'<span>Set Resto: <span style="color: {Q["uncommon"]}">[Living Shoulders]</span></span>',
        UP_ARROW + "+6.8 (28%)",
        SOFT,
        UP,
    )
    + tip_line("Wildheart Raiment, 4 of 8 with it", "+2.5", SOFT, UP)
    + tip_line("Set Cat (Feral, cat)", "-4.1", SOFT, DOWN)
    + tip_line("Best in slot for Restoration", "Shoulder #1", SOFT, HEADING)
    + tip_line("Upper Blackrock Spire · Gyth", "", DIM),
)

TIP_PROC = game_tip(
    "Hand of Justice",
    "rare",
    ada_head("Feral (cat)")
    + tip_line("Score", "22.4", SOFT, WHITE)
    + tip_line("of which the extra attack, estimated", "4.1", SOFT, DIM)
    + tip_line(
        f'<span>Set Cat: <span style="color: {Q["epic"]}">[Blackhand\'s Breadth]</span></span>',
        UP_ARROW + "+2.4",
        SOFT,
        UP,
    )
    + tip_line("Best in slot for Feral (cat)", "Trinket #1", SOFT, HEADING)
    + tip_line("Blackrock Depths · any trash", "", DIM),
)

TIP_WORSE = game_tip(
    "Lifeforce Dirk",
    "rare",
    ada_head("Restoration")
    + tip_line("Score", "12.9", SOFT, WHITE)
    + tip_line(
        f'<span>Set Resto: <span style="color: {Q["rare"]}">[Rod of the Ogre Magi]</span></span>',
        "-22.8",
        SOFT,
        DOWN,
    )
    + tip_line("With an empty off hand", "", DIM)
    + tip_line("Its healing effect is not scored", "", DIM),
)

TIP_OTHER_SET = game_tip(
    "Warden Staff",
    "epic",
    tip_line(f'<span><span style="color: {ACCENT_HEX}">LOLA</span> · your equipment sets</span>', "", WHITE)
    + tip_line(
        f'<span>Set Bear: <span style="color: {Q["rare"]}">[Staff of Jordan]</span></span>',
        UP_ARROW + "+9.3",
        SOFT,
        UP,
    )
    + tip_line("Its Staff of Jordan is in your bank", "", DIM)
    + tip_line(
        f'<span>Set Resto: <span style="color: {Q["rare"]}">[Rod of the Ogre Magi]</span></span>',
        "-11.0",
        SOFT,
        DOWN,
    )
    + tip_line("Wearing now: Resto. The Bear set counts anyway.", "", DIM),
)

TIP_OFF_HAND = game_tip(
    "Penelope's Rose",
    "rare",
    tip_line(f'<span><span style="color: {ACCENT_HEX}">LOLA</span> · your equipment sets</span>', "", WHITE)
    + tip_line(
        f'<span>Set Resto: <span style="color: {Q["rare"]}">[Rod of the Ogre Magi]</span></span>',
        UP_ARROW + "+14.2",
        SOFT,
        UP,
    )
    + tip_line(
        f'<span>With your <span style="color: {Q["rare"]}">[Lifeforce Dirk]</span> in the main hand</span>',
        "",
        DIM,
    )
    + tip_line(
        f'<span>Set Bear: <span style="color: {Q["rare"]}">[Staff of Jordan]</span></span>',
        "needs a main hand",
        SOFT,
        DIM,
    ),
)

BOARDS["Rename.dc.html"] = (
    "Naming a loadout of yours (G11)",
    W,
    DOLL_H,
    window(
        "Best in slot",
        RENAME_TOOLS + doll(),
        f'<span style="color: {TEXT}">7</span> of 16 owned · click a slot to change it',
        "Loadout: yours, My resto goal, from your Restoration scale",
        h=DOLL_H,
    ),
)

BOARDS["Tooltip.dc.html"] = (
    "Tooltip lines: score, change, sets, proc, BiS, an off hand against a two-hander (G1, G4, G5, G7, G12)",
    5 * 300 + 6 * 16,
    280,
    '<div style="display: flex; gap: 16px; padding: 16px">'
    + TIP_UPGRADE
    + TIP_PROC
    + TIP_WORSE
    + TIP_OTHER_SET
    + TIP_OFF_HAND
    + "</div>",
)


# --- Bags (G2) ------------------------------------------------------------------------------------------------------
def arrow():
    return (
        '<svg aria-label="An upgrade for one of your sets" role="img" width="14" height="16" viewBox="0 0 14 16" '
        'style="position: absolute; left: 2px; top: 2px">'
        f'<path d="M7 1 13 8H9.5V15H4.5V8H1Z" fill="{UP}" stroke="#0b2a10" stroke-width="1"></path></svg>'
    )


def slot(quality=None, up=False):
    edge = GAME_Q[quality] if quality and quality != "common" else "#3a3a3a"
    fill = "linear-gradient(180deg, #3b3f48, #1b1d22)" if quality else "#151515"
    return (
        f'<div style="position: relative; width: 37px; height: 37px; box-sizing: border-box; background: {fill}; '
        f'border: 1px solid {edge}">' + (arrow() if up else "") + "</div>"
    )


BAG = [
    ("rare", True), ("uncommon", False), ("common", False), ("common", False),
    ("epic", False), ("rare", False), (None, False), ("uncommon", True),
    ("common", False), ("common", False), ("rare", False), (None, False),
    ("common", False), (None, False), (None, False), (None, False),
]

def shop_row(name, quality, note, up=False):
    """A row of the game's vendor, loot or auction window: its item button, the arrow on it when it is an upgrade."""
    return (
        '<div style="display: flex; align-items: center; gap: 8px; height: 40px">'
        + slot(quality, up)
        + f'<div style="display: flex; flex-direction: column; min-width: 0"><span style="color: {GAME_Q[quality]}; '
        f'white-space: nowrap">{name}</span><span style="font-size: 11px; color: {DIM}">{note}</span></div></div>'
    )


def game_panel(title, rows, w=230):
    return (
        f'<div style="width: {w}px; flex: none; padding: 8px; box-sizing: border-box; display: flex; '
        f'flex-direction: column; gap: 4px; background: #1b1b1b; border: 1px solid #666666">'
        f'<div style="height: 20px; line-height: 20px; color: {HEADING}; font-size: 12px">{title}</div>'
        + rows
        + "</div>"
    )


BOARDS["Bags.dc.html"] = (
    "Upgrade arrows in the bags, at vendors, in loot and the auction house (G2, G12)",
    1040,
    340,
    '<div style="display: flex; gap: 24px; padding: 16px">'
    '<div style="flex: none; padding: 8px; background: #1b1b1b; border: 1px solid #666666">'
    f'<div style="height: 20px; line-height: 20px; color: {HEADING}; font-size: 12px">Backpack</div>'
    '<div style="display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 4px">'
    + "".join(slot(q, u) for q, u in BAG)
    + "</div></div>"
    f'<div style="flex: 1; display: flex; flex-direction: column; gap: 8px; line-height: 16px; color: {SOFT}">'
    f'<div style="font-weight: 600; color: {HEADING}">The arrow</div>'
    "<div>The bag is the game's own. LOLA shows the arrow each bag button already has, on items that beat what "
    "you wear, or any of your equipment sets, each scored with its own scale.</div>"
    "<div>A bear piece shows the arrow while you wear your resto set, even with the Bear set in the bank.</div>"
    "<div>With Baganator, the arrow is one of Baganator's corner icons (top left; move it in Baganator's "
    "settings), and LOLA is its upgrade source for searches. Without it, LOLA shows the arrow on the "
    "game's bags.</div>"
    f'<div style="color: {DIM}">Rings, trinkets and weapons count both slots: an item is an upgrade if it beats '
    "the weaker of the two.</div>"
    f'<div style="color: {DIM}">The same arrow is on item buttons in the vendor, loot and auction house '
    "windows.</div>"
    "</div>"
    + game_panel(
        "Vendor",
        shop_row("Wildheart Spaulders", "rare", "1 Badge of Justice", True)
        + shop_row("Lesser Healing Potion", "common", "25s")
        + shop_row("Grovekeeper Drape", "uncommon", "3g 12s", True),
    )
    + game_panel(
        "Loot",
        shop_row("Robes of the Exalted", "rare", "", True) + shop_row("Linen Cloth", "common", "x4"),
        180,
    )
    + "</div>",
)


# --- Compare (G9, G10) ----------------------------------------------------------------------------------------------
def cmp_row(label, worn, new, delta, good=None, dim=False):
    color = UP if good is True else DOWN if good is False else DIM
    return (
        f'<div style="height: 22px; {COLS}; border-top: 1px solid {LINE_SOFT}">'
        + cell(0, label, DIM if dim else SOFT, grow=True)
        + cell(110, worn, SOFT, "right")
        + cell(110, new, TEXT, "right")
        + cell(90, delta, color, "right")
        + "</div>"
    )


def section(title):
    return (
        f'<div style="height: 22px; {COLS}; font-size: 11px; font-weight: 600; color: {HEADING}; '
        f'border-top: 1px solid {LINE}">{title}</div>'
    )


COMPARE = (
    '<div style="display: flex; gap: 8px; flex: none; height: 24px; align-items: center">'
    + dropdown("Shoulder", 100)
    + dropdown("Against: Resto", 170)
    + item("Living Shoulders", "uncommon")
    + f'<span style="color: {DIM}">→ trying</span>'
    + item("Wildheart Spaulders", "rare")
    + "</div>"
    + table(
        cell(0, "", DIM, grow=True)
        + cell(110, "Resto", DIM, "right")
        + cell(110, "Trying", DIM, "right")
        + cell(90, "Change", DIM, "right"),
        [
            section("Stats"),
            cmp_row("Intellect", "+8", "+12", "+4", True),
            cmp_row("Spirit", "+10", "+9", "−1", False),
            cmp_row("Healing", "—", "+13", "+13", True),
            cmp_row("Armor", "120", "151", "+31", True),
            section("Set bonuses"),
            cmp_row("Wildheart Raiment: 4 of 8", "3/8", "4/8", "+2.5", True),
            section("Effects"),
            cmp_row("Living Shoulders: nature resistance, not scored", "—", "—", "not scored", None),
            section("Score, Restoration"),
            cmp_row("Score", "17.2", "24.0", UP_ARROW + "+6.8", True),
        ],
    )
    + '<div style="display: flex; gap: 8px; flex: none; height: 24px; align-items: center">'
    + f'<span style="flex: 1; color: {DIM}">For a real fight, sim both sets on the WoWSims site: '
    "the button copies your gear with this item in.</span>"
    + button("Copy for WoWSims", "primary")
    + button("Equip")
    + "</div>"
)

def set_row(name, scale, replaces, quality, change, good):
    color = UP if good is True else DOWN if good is False else DIM
    return (
        f'<div style="height: {ROW}px; {COLS}; border-top: 1px solid {LINE_SOFT}">'
        + cell(130, name, TEXT)
        + cell(110, scale, SOFT if scale != "no scale" else DIM)
        + cell(0, item(replaces, quality) if replaces else "", grow=True)
        + cell(110, change, color, "right")
        + "</div>"
    )


SETS = (
    '<div style="display: flex; gap: 8px; flex: none; height: 24px; align-items: center">'
    + dropdown("Main hand", 100)
    + dropdown("Against: every set", 170)
    + f'<span style="color: {DIM}">→ trying</span>'
    + item("Warden Staff", "epic")
    + "</div>"
    + table(
        cell(130, "Equipment set", DIM)
        + cell(110, "Scored with", DIM)
        + cell(0, "It would replace", DIM, grow=True)
        + cell(110, "Change", DIM, "right"),
        [
            set_row("Resto", "Restoration", "Rod of the Ogre Magi", "rare", "-11.0", False),
            set_row("Bear", "Feral (bear)", "Staff of Jordan", "rare", UP_ARROW + "+9.3 · in your bank", True),
            set_row("Cat", "Feral (cat)", "Staff of Jordan", "rare", UP_ARROW + "+1.2 · in your bank", True),
            set_row("Fishing", "no scale", "", "common", "not scored", None),
            "<div style=\"flex: 1\"></div>",
            f'<div style="flex: none; padding: 8px; line-height: 16px; color: {DIM}; border-top: 1px solid {LINE}">'
            "Sets are the game's own, from the Equipment Manager in the character window. Each is scored with the "
            "scale you give it on the Scales tab. Pick a set above for the stat by stat comparison.</div>",
        ],
    )
)

BOARDS["Sets.dc.html"] = (
    "Compare against your equipment sets (G12)",
    W,
    DOLL_H,
    window("Compare", SETS, STATUS_L, STATUS_R, h=DOLL_H),
)

BOARDS["Compare.dc.html"] = (
    "Compare before you equip, and the WoWSims export (G9, G10)",
    W,
    DOLL_H,
    window("Compare", COMPARE, STATUS_L, STATUS_R, h=DOLL_H),
)


# --- Scales (G3) ----------------------------------------------------------------------------------------------------
def scale_item(name, note, on=False):
    back = CONTROL if on else "transparent"
    edge = ACCENT_HEX if on else "transparent"
    return (
        f'<button style="height: 40px; box-sizing: border-box; display: flex; flex-direction: column; '
        f"align-items: flex-start; justify-content: center; gap: 2px; padding: 0 10px; text-align: left; "
        f'background: {back}; border: 0; border-left: 2px solid {edge}">'
        f'<span style="font-size: 12px; color: {HEADING if on else TEXT}">{name}</span>'
        f'<span style="font-size: 11px; color: {DIM}">{note}</span></button>'
    )


def weight(stat, value, changed=False):
    return (
        f'<div style="height: 26px; {COLS}; border-top: 1px solid {LINE_SOFT}">'
        + cell(0, stat, SOFT, grow=True)
        + f'<input type="text" aria-label="{stat} weight" defaultValue="{value}" '
        f'style="width: 64px; text-align: right{"; border-color: " + ACCENT_HEX if changed else ""}">'
        + cell(70, "edited" if changed else "", DIM, "right")
        + "</div>"
    )


# Who uses which scale: each equipment set and talent group gets a spec and a scale (G11). Builds mix trees and a
# set has no tie to talents, so LOLA only guesses (a set from its name, a group from its points) and these change it.
def user_row(who, kind, spec, scale, guessed):
    return (
        f'<div style="height: 30px; {COLS}; border-top: 1px solid {LINE_SOFT}">'
        + cell(0, f'<span style="color: {TEXT}">{who}</span> <span style="color: {DIM}">· {kind}</span>', SOFT, grow=True)
        + dropdown(spec, 150)
        + dropdown(scale, 210)
        + cell(80, "guessed" if guessed else "", DIM, "right")
        + "</div>"
    )


USERS = (
    f'<div style="flex: none; display: flex; flex-direction: column; background: {PANEL}; border: 1px solid {LINE}">'
    f'<div style="height: 26px; {COLS}; font-weight: 600; color: {HEADING}">Your sets and talents'
    f'<span style="flex: 1"></span><span style="font-size: 11px; font-weight: 400; color: {DIM}">'
    "what each is scored as</span></div>"
    + user_row("Resto", "equipment set", "Restoration", "Restoration · LOLA", False)
    + user_row("Feral", "equipment set", "Feral (cat)", "Feral (cat) · LOLA", True)
    + user_row("Tank", "equipment set", "Feral (bear)", "Feral (bear) · LOLA", True)
    + user_row("Primary", "talents, 9/32/10", "Balance", "Balance · LOLA", False)
    + user_row("Secondary", "talents, 7/0/44 · active", "Restoration", "Restoration, my weights", False)
    + "</div>"
)

# Suggestions (the Scales tab): what LOLA would change from your talents, one at a time on a row of its own; Apply
# changes it, Dismiss hides it until it changes, Next shows the one after
SUGGEST = (
    f'<div style="height: 34px; flex: none; box-sizing: border-box; {COLS}; background: {PANEL}; '
    f'border: 1px solid {ACCENT_HEX}">'
    f'<span style="flex: none; font-weight: 600; color: {HEADING}">Suggestion</span>'
    f'<span style="flex: none; font-size: 11px; color: {DIM}">1 of 2</span>'
    + cell(
        0,
        f'<span style="color: {TEXT}">Primary</span>&nbsp;is mostly Feral (9/32/10), but it is scored as Balance.',
        SOFT,
        grow=True,
    )
    + button("Use Feral (cat)", "primary")
    + button("Dismiss")
    + button("Next")
    + "</div>"
)

SCALES = (
    USERS
    + SUGGEST
    + '<div style="flex: 1; min-height: 0; display: flex; gap: 10px">'
    f'<div style="width: 200px; flex: none; display: flex; flex-direction: column; background: {PANEL}; '
    f'border: 1px solid {LINE}">'
    + scale_item("Restoration", "Druid · LOLA", True)
    + scale_item("Restoration, my weights", "Druid · yours")
    + scale_item("Feral (cat)", "Druid · LOLA")
    + scale_item("Feral (bear)", "Druid · LOLA, survival first")
    + scale_item("Bear", "Druid · WoWSims, threat first")
    + scale_item("Bear, imported", "Druid · yours, from Pawn")
    + '<span style="flex: 1"></span>'
    + '<div style="display: flex; gap: 6px; padding: 8px">'
    + button("New")
    + button("Import")
    + "</div></div>"
    + '<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 10px">'
    + '<div style="display: flex; gap: 8px; align-items: center; height: 24px; flex: none">'
    + f'<span style="flex: 1; font-weight: 600; color: {HEADING}">Restoration '
    f'<span style="font-weight: 400; font-size: 11px; color: {DIM}">LOLA\'s, read-only: Copy it to change it</span></span>'
    + button("Copy")
    + button("Export")
    + "</div>"
    + table(
        cell(0, "Stat", DIM, grow=True) + cell(64, "Weight", DIM, "right") + cell(70, "", DIM),
        [
            weight("Healing", "1.00"),
            weight("Spirit", "1.40"),
            weight("Crit, per 1%", "12.00"),
            weight("Haste, per 1%", "10.00"),
            weight("Mana per 5 sec", "0.90"),
        ],
    )
    + f'<div style="flex: none; color: {SOFT}">Your Secondary talents and race: <span style="color: {TEXT}">Spirit '
    "+0.76</span> (Bloom, with Nature's Splendor's longer HoTs), "
    f'<span style="color: {TEXT}">Intellect +10%</span> (Heart of the Wild), '
    f'<span style="color: {TEXT}">Spirit +15%</span> (Living Spirit). The weights above are without them.</div>'
    + f'<div style="flex: none; color: {SOFT}">Caps: <span style="color: {TEXT}">none</span>, healers have '
    "none. Past a cap a stat counts nothing, except hit with two weapons (a third, to 27%) and a tank's expertise "
    "(half, to 14%).</div>"
    + f'<div style="flex: none; font-size: 11px; color: {DIM}">Every other stat weighs 0. Your own scales are '
    "edited here: type a weight, Enter keeps it.</div>"
    + "</div></div>"
)

BOARDS["Scales.dc.html"] = (
    "Scales: who uses which, the weights, and yours (G3, G11)",
    W,
    DOLL_H,
    window("Scales", SCALES, STATUS_L, STATUS_R, h=DOLL_H),
)

PAWN = '( Pawn: v1: "Bear": Class=Druid, Stamina=1, Armor=0.12, Agility=0.6, DefenseRating=1.4, Dodge=0.9 )'
IMPORT = (
    f'<div style="font-weight: 600; color: {HEADING}; flex: none">Import a scale</div>'
    f'<div style="color: {SOFT}; flex: none">Paste a Pawn scale string, or one exported from LOLA.</div>'
    f'<div style="height: 64px; flex: none; box-sizing: border-box; padding: 6px 8px; line-height: 16px; '
    f'color: {TEXT}; background: {BG}; border: 1px solid {ACCENT_HEX}; word-break: break-all">{PAWN}</div>'
    + table(
        cell(0, "Read", DIM, grow=True) + cell(80, "Weight", DIM, "right"),
        [
            f'<div style="height: 22px; {COLS}; border-top: 1px solid {LINE_SOFT}">'
            + cell(0, s, SOFT, grow=True)
            + cell(80, v, TEXT, "right")
            + "</div>"
            for s, v in [("Stamina", "1.00"), ("Armor", "0.12"), ("Agility", "0.60"), ("Defense", "1.40"),
                         ("Dodge", "0.90")]
        ],
    )
    + '<div style="display: flex; gap: 8px; flex: none; align-items: center">'
    + f'<span style="flex: 1; color: {DIM}">Named "Bear", for Druid. Stats LOLA does not know are '
    "listed and skipped.</span>"
    + button("Add scale", "primary")
    + button("Cancel")
    + "</div>"
)

BOARDS["Import.dc.html"] = (
    "Importing a Pawn string (G3)",
    W,
    DOLL_H,
    window("Scales", IMPORT, STATUS_L, STATUS_R, h=DOLL_H),
)


# --- Guide (G8) -----------------------------------------------------------------------------------------------------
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
    "Guide (G8)",
    W,
    DOLL_H,
    window(
        "Guide",
        f'<div style="flex: 1; min-height: 0; box-sizing: border-box; display: flex; flex-direction: column; '
        f'gap: 8px; padding: 10px 12px; background: {PANEL}; border: 1px solid {LINE}">'
        + guide(
            "Scores",
            [
                "An item's score is each stat times its weight in the scale, added up.",
                "Each equipment set and talent group has a spec and a scale: pick them on the Scales tab. "
                "LOLA guesses a set's from its name, a talent group's from its points.",
                "Scales: LOLA's own, WoWSims', or yours. Copy one to change its weights, or Import a Pawn string.",
                "Until you pick one, a talent group gets the scale for the tree it has most points in, where a "
                "class's trees want different stats: Combat or Subtlety Rogue, Arms or Fury Warrior, Discipline or "
                "Holy Priest, ranged or Survival Hunter, and each Mage tree.",
                "Hit, crit, haste and expertise weigh per 1%, as Pawn and Forever's tooltips count them.",
                "Hit, expertise and a tank's defense count only up to the cap against a raid boss, less the hit your "
                "talents and race give.",
                "Talents and racials that change what a stat is worth are added to the scale. The Scales tab lists "
                "them under the weights.",
                "Stats against a creature type count as often as this phase's raid bosses are that type: about 44% "
                "of the fights are Humanoids.",
            ],
        )
        + guide(
            "Loadouts",
            [
                "LOLA builds three from the set's scale: Raid BiS (this phase), Pre-raid BiS (no raid loot) and "
                "Low effort (quests, dungeons, vendors, crafting). WoWSims' loadouts are listed too.",
                "Only items you can use at your level, or could after training a weapon skill. Bind-on-pickup crafts "
                "only with the profession.",
                "Only your faction's items, quests and vendors. Unique-Equipped limits hold: one Watchers' signet, "
                "two crafted tier 1 pieces.",
                "Each slot of LOLA's loadouts gets the enchant whose stats score best on its item. Enchants that "
                "only proc or give speed are left out. Click the small enchant slot for every enchant, ranked.",
                "Insight counts as the spirit it doubles: your own, up about a fifth of the time.",
                "Resistances count 0.1 a point and armor 0.02 when the scale gives them no weight, so +5 to all "
                "resistances beats +5 to one.",
                "Click a slot for every choice, ranked. Weapons rank as both hands. My set shows the set as it is.",
                "With AME or Auctionator: the loadout menu's Shopping list makes a list of what you don't own and "
                "could buy.",
            ],
        )
        + guide(
            "Equipment sets",
            [
                "An item is compared with each set from the game's Equipment Manager, scored with that set's scale, "
                "even a set whose items are in your bank.",
                "A green arrow on an item in your bags, at a vendor, in loot or the auction house: an upgrade for one "
                "of your sets.",
                "An off hand against a two-hander goes with your best one-hand main hand: worn, in a set, in your "
                "bags, or in your bank as LOLA saw it the last time you opened it.",
            ],
        )
        + f'<div style="color: {DIM}">More below: scroll</div>'
        + "</div>",
        STATUS_L,
        STATUS_R,
        h=DOLL_H,
    ),
)

BOARDS["GuideCards.dc.html"] = (
    "Guide, scrolled down: group loot, and the commands",
    W,
    DOLL_H,
    window(
        "Guide",
        f'<div style="flex: 1; min-height: 0; box-sizing: border-box; display: flex; flex-direction: column; '
        f'gap: 8px; padding: 10px 12px; background: {PANEL}; border: 1px solid {LINE}">'
        + guide(
            "Group loot: the roll cards",
            [
                "When the game asks you to roll Need, Greed or Pass, a card takes the place of its roll frame: who "
                "chose what, who is still to choose, and the time left. Hover the counts for names.",
                "With AME installed, the card shows what the item is worth, and whether to sell, vendor or disenchant it.",
                "Move the cards in the game's Edit Mode. Turn them off in Settings, Group loot, or with /lola off: the "
                "game's own roll frames come back.",
                "Raid loot, by council or /roll, is handed out by a loot master and works apart from the cards.",
            ],
        )
        + guide(
            "Main spec and off spec on the cards",
            [
                "Off spec needs everyone in the group to run LOLA with its roll cards turned on. Someone who uses LOLA "
                "for gear scores and turned the cards off does not count.",
                "If someone is missing, Off spec is grey and its tooltip names them. Need, Greed and Pass always work.",
                "Main spec rolls Need at once. Off spec waits: it passes if someone rolls main spec, else it rolls Need "
                "before the time runs out.",
                "In a raid's /roll, main spec is /roll and off spec /roll 99. That works without LOLA.",
            ],
        )
        + guide(
            "Disenchanting in group loot",
            [
                "The group leader names the disenchanter for group loot with /lola de, among members with Enchanting. The "
                "loot master's disenchanter for raid loot is picked in the loot window.",
                "Disenchant takes Greed's place when the item binds on pickup and its materials are worth more than a "
                "vendor pays. Everyone needs the cards, and someone needs AME for the prices.",
                "Those who chose Disenchant roll 1-1000 for the materials, by themselves. The highest gets them; "
                "/lola de list shows the disenchanter what they owe.",
            ],
        )
        + guide(
            "Commands",
            [
                "/lola opens this window, /lola loot the loot window. /lola gs lists your group's GearScore in chat.",
                "/lola status says whether the roll cards are on and how many in your group have them.",
                "/lola on and /lola off turn the cards on and off.",
            ],
        )
        + f'<div style="color: {DIM}">More above: scroll</div>'
        + "</div>",
        "",
        STATUS_R,
        h=DOLL_H,
    ),
)


def gs(score, size=12):
    return f'<span style="font-size: {size}px; color: {gs_color(score)}">{score}</span>'


def caption(title, text):
    return (
        f'<div style="font-size: 12px; font-weight: 600; color: {HEADING}">{title}</div>'
        f'<div style="font-size: 11px; line-height: 15px; color: {DIM}">{text}</div>'
    )


def plate(name, score, health, hostile=False):
    bar = "#c41f3b" if hostile else "#3f8a3f"
    return (
        '<div style="width: 150px; display: flex; flex-direction: column; gap: 2px; align-items: center">'
        f'<div style="font-size: 11px; color: {WHITE}; text-shadow: 0 1px 1px #000">{name}</div>'
        '<div style="display: flex; align-items: center; gap: 5px">'
        f'<div style="width: 118px; height: 10px; box-sizing: border-box; background: #111; border: 1px solid #000">'
        f'<div style="width: {health}%; height: 100%; background: {bar}"></div></div>'
        + gs(score, 11)
        + "</div></div>"
    )


def panel(inner, w):
    return (
        f'<div style="width: {w}px; flex: none; box-sizing: border-box; display: flex; flex-direction: column; '
        f'gap: 8px; padding: 12px; background: {PANEL}; border: 1px solid {LINE}">' + inner + "</div>"
    )


def group_row(name, cls, spec, score, ilvl, note=None):
    right = (
        f'<span style="color: {DIM}">{note}</span>'
        if note
        else gs(score) + f'<span style="color: {DIM}; width: 52px; text-align: right">iLvl {ilvl}</span>'
    )
    return (
        '<div style="display: flex; align-items: center; gap: 8px; line-height: 16px">'
        f'<span style="flex: 1; color: {cls}">{name}</span><span style="color: {DIM}">{spec}</span>'
        + right
        + "</div>"
    )


GROUP_TIP = (
    f'<div style="width: 300px; box-sizing: border-box; padding: 8px 10px; background: {TIP_BG}; '
    f'border: 1px solid {TIP_EDGE}; border-radius: 4px; display: flex; flex-direction: column; gap: 2px">'
    f'<div style="font-size: 14px; line-height: 18px; color: {WHITE}">LOLA · GearScore</div>'
    + tip_line("You", "", SOFT)
    + group_row("Thistlewren", "#ff7d0a", "Restoration", 776, 61)
    + f'<div style="height: 6px"></div>'
    + tip_line("Your group, 4 of 4 read", "", SOFT)
    + group_row("Brakka", "#c79c6e", "Protection", 1012, 70)
    + group_row("Sylvae", "#fff569", "Combat", 931, 67)
    + group_row("Morwen", "#9482c9", "Destruction", 588, 57)
    + group_row("Tollan", "#f58cba", "Holy", 0, 0, "out of range")
    + f'<div style="height: 6px"></div>'
    + tip_line("Average", "<span>" + gs(844) + "</span>", SOFT)
    + f'<div style="margin-top: 6px; color: {DIM}; font-size: 11px">Click: open LOLA</div>'
    + "</div>"
)

PLAYER_TIP = (
    f'<div style="width: 260px; box-sizing: border-box; padding: 8px 10px; background: {TIP_BG}; '
    f'border: 1px solid {TIP_EDGE}; border-radius: 4px">'
    f'<div style="font-size: 14px; line-height: 18px; color: #c79c6e">Brakka</div>'
    f'<div style="margin: 4px 0 6px; padding: 6px 8px; line-height: 16px; color: {DIM}; '
    f'border: 1px dashed #3a3d50">The game\'s own lines: level, race, class, guild</div>'
    + tip_line("GearScore", gs(1012), SOFT)
    + tip_line("Item level", "70", SOFT, WHITE)
    + "</div>"
)

BROKER_BAR = (
    f'<div style="width: 300px; height: 22px; box-sizing: border-box; display: flex; align-items: center; '
    f'gap: 14px; padding: 0 10px; font-size: 11px; color: {SOFT}; background: #000000cc; border: 1px solid {LINE}">'
    f'<span>Durability 94%</span><span>LOLA GS {gs(776, 11)}</span><span>Gold 412g</span></div>'
)

TITLE_GS = (
    f'<div style="width: 420px; height: 36px; box-sizing: border-box; display: flex; align-items: center; gap: 10px; '
    f"padding: 0 8px 0 14px; background: linear-gradient(180deg, {CHROME_TOP}, {CHROME_BOTTOM}); "
    f'border: 1px solid {FRAME}; box-shadow: inset 4px 0 0 {gs_color(MY_GS)}">'
    f'<span style="font-family: Marcellus, Georgia, serif; font-size: 15px; color: {HEADING}">LOLA</span>'
    '<span style="flex: 1"></span>'
    f'<span style="font-size: 11px; color: {DIM}">GS</span>{gs(776, 13)}'
    f'<span style="font-size: 11px; color: {DIM}">· iLvl 61</span>'
    f'<span style="color: {TAB}; font-size: 16px; margin-left: 6px">×</span></div>'
)

LEGEND = (
    '<div style="display: flex; gap: 2px">'
    + "".join(
        f'<div style="flex: 1; display: flex; flex-direction: column; gap: 3px">'
        f'<div style="height: 6px; background: {c}"></div>'
        f'<span style="font-size: 11px; color: {c}">{lo}{"+" if i == len(GS_BANDS) - 1 else "–" + str(GS_BANDS[i + 1][0] - 1)}'
        "</span></div>"
        for i, (lo, c) in enumerate(GS_BANDS)
    )
    + "</div>"
)

BOARDS["GearScore.dc.html"] = (
    "GearScore: yours and other players' (G14)",
    1660,
    430,
    '<div style="display: flex; gap: 12px; padding: 12px">'
    + panel(
        caption(
            "Nameplates",
            "The score beside each player's health bar, in its colour: Plater's nameplates or the game's. "
            "Players LOLA has read: your group, and players you hover or inspect. Others show nothing.",
        )
        + '<div style="flex: 1; display: flex; flex-direction: column; gap: 18px; align-items: center; '
        'justify-content: center; padding: 16px 0; background: #26302a">'
        + plate("Brakka", 1012, 100)
        + plate("Morwen", 588, 72)
        + plate("Darkvein", 931, 64, True)
        + "</div>",
        260,
    )
    + panel(
        caption(
            "Broker feed and the group",
            "Any broker display (Titan Panel, ElvUI, Bazooka) shows your score. Hovering it, or LOLA's entry in "
            "the addon menu, lists your group: read by inspecting, one player at a time.",
        )
        + BROKER_BAR
        + GROUP_TIP,
        330,
    )
    + panel(
        caption(
            "Without another GearScore addon",
            "LOLA shows your score in its window and other players' in their tooltip. With GearScore (Forever), "
            "TacoTip or GearScoreLite installed, these stay hidden: that addon shows them.",
        )
        + TITLE_GS
        + PLAYER_TIP,
        450,
    )
    + panel(
        caption(
            "Character and inspect windows",
            "Above the weapon slots, on a dark strip: the score and item level, yours on the character window, "
            "theirs when you inspect. "
            "Only without another GearScore addon.",
        )
        + '<div style="position: relative; height: 230px; box-sizing: border-box; background: '
        'linear-gradient(180deg, #2a2620, #14120f); border: 1px solid #5a4a2e">'
        f'<div style="position: absolute; left: 0; right: 0; top: 60px; text-align: center; color: {DIM}">'
        "The game's character model</div>"
        '<div style="position: absolute; left: 0; right: 0; bottom: 16px; display: flex; justify-content: center; '
        'gap: 5px">'
        + '<div style="width: 37px; height: 37px; box-sizing: border-box; background: #0f1014; '
        'border: 1px solid #5a4a2e"></div>' * 3
        + '</div><div style="position: absolute; left: 0; right: 0; bottom: 63px; display: flex; '
        'justify-content: center"><div style="height: 20px; display: flex; align-items: center; padding: 0 8px; '
        f'gap: 6px; font-size: 13px; background: #000000a6; text-shadow: 0 1px 1px #000"><span style="color: {HEADING}">GearScore</span>'
        + gs(776, 13)
        + f'<span style="color: {DIM}">· iLvl 61</span></div></div></div>',
        260,
    )
    + panel(
        caption(
            "Fixed colours",
            "The same for every player. A full set of level 60 blues is blue (about 780), of the first raids' "
            "epics purple (about 920), of Naxxramas orange (about 1150).",
        )
        + LEGEND
        + caption("Formula", "GearScoreLite's: each item's level, quality and slot. A hunter's ranged weapon "
                  "counts more, its melee weapons less. Shirt and tabard don't count."),
        290,
    )
    + "</div>",
)

def setting(label, on, note=None):
    box = f'<input type="checkbox" aria-label="{label}"{" checked" if on else ""}>'
    under = (
        f'<div style="height: 16px; padding-left: 22px; line-height: 16px; color: {DIM}">{note}</div>' if note else ""
    )
    return (
        f'<label style="height: 16px; display: flex; align-items: center; gap: 8px; color: {TEXT}">{box}{label}</label>'
        + under
    )


def settings_group(title, rows):
    return (
        f'<div style="display: flex; flex-direction: column; gap: 6px; padding: 10px 12px; background: {PANEL}; '
        f'border: 1px solid {LINE}">'
        f'<div style="height: 16px; font-size: 12px; font-weight: 600; color: {HEADING}">{title}</div>'
        + "".join(rows)
        + "</div>"
    )


SETTINGS_BODY = (
    '<div style="flex: 1; min-height: 0; display: flex; gap: 10px">'
    '<div style="flex: 1; display: flex; flex-direction: column; gap: 10px">'
    + settings_group(
        "Tooltips",
        [
            setting("LOLA's lines in item tooltips", True, "Score, the change for each set, effects, best in slot."),
            setting("GearScore in player tooltips", True, "Not while another GearScore addon is installed."),
        ],
    )
    + settings_group(
        "Upgrade arrows",
        [
            setting("In your bags", True, "The game's bags, or Baganator's."),
            setting("At vendors, in loot and the auction house", True),
        ],
    )
    + settings_group(
        "Group loot",
        [
            setting("Roll cards instead of the game's roll frames", True,
                    "Off: your group gets no Off spec or Disenchant either."),
        ],
    )
    + settings_group(
        "Caps",
        [
            setting(
                "Under your character window",
                True,
                "Hit, expertise and defense. Not for healers.",
            ),
        ],
    )
    + "</div>"
    '<div style="flex: 1; display: flex; flex-direction: column; gap: 10px">'
    + settings_group(
        "GearScore",
        [
            setting("Under your character and in the inspect window", True),
            setting("On nameplates", True, "Players LOLA has read: your group, and players you hover."),
            setting(
                "Inspect your group to read their GearScore",
                True,
                "One player at a time, out of combat.",
            ),
        ],
    )
    + settings_group(
        "Raid loot",
        [
            setting("Alt-click an item in your bags to add it to the loot", True,
                    "Leader, assistant, loot master or the council."),
            setting("Awards, trades and take-backs in raid chat", True, "Rolls and offers are always said."),
            setting("Post the loot in raid chat when you loot a boss", True,
                    "In rolls mode: each item, and who reserved it."),
            setting("Roll together with Gargul", True,
                    "Your rolls open its window, and its rolls open LOLA's."),
        ],
    )
    + settings_group(
        "Minimap",
        [setting("Minimap button", False, "Click: LOLA. Right-click: settings. Hover: GearScore.")],
    )
    + "</div></div>"
)

BOARDS["Settings.dc.html"] = (
    "Settings: what LOLA adds to the game, each one on or off",
    W,
    DOLL_H,
    window("Settings", SETTINGS_BODY, "", STATUS_R, h=DOLL_H),
)

# LOLA Data is an addon of its own and optional: without it, Best in slot, Compare and Scales show this.
BOARDS["NoData.dc.html"] = (
    "Without LOLA Data: what it adds, and what works without it (Best in slot, Compare and Scales)",
    W,
    DOLL_H,
    window(
        "Best in slot",
        '<div style="flex: 1; display: flex; flex-direction: column; gap: 10px">'
        + f'<div style="display: flex; flex-direction: column; gap: 12px; padding: 14px 16px; background: {PANEL}; '
        f'border: 1px solid {LINE}">'
        f'<div style="height: 18px; font-size: 14px; font-weight: 600; color: {HEADING}">LOLA Data is needed here</div>'
        f'<div style="line-height: 16px; color: {SOFT}">It is an addon of its own, with Forever\'s items, enchants and '
        "drops. It is not installed, or it is turned off in the game's AddOns list.</div>"
        + guide(
            "With it",
            [
                "Best-in-slot loadouts, with where each item drops",
                "Item scores in tooltips, Compare, and the upgrade arrows",
                "Your upgrade on each item, for the loot council",
            ],
        )
        + guide(
            "Without it",
            [
                "The roll cards for group loot",
                "Raid loot: rolls, soft reserves, the council and its prices",
                "GearScore, yours and other players'",
            ],
        )
        + f'<div style="line-height: 16px; color: {SOFT}">Get LOLA Data where you got LOLA, then restart the game.</div>'
        + '<div style="display: flex">' + button("Open Settings", "primary", 140) + "</div></div></div>",
        "",
        "LOLA Data: not installed",
        h=DOLL_H,
    ),
)

BOARDS["Options.dc.html"] = (
    "LOLA in the game's Options, AddOns",
    640,
    220,
    f'<div style="flex: 1; display: flex; flex-direction: column; gap: 10px; padding: 16px; '
    f'background: #000000; border: 1px solid {FRAME}">'
    '<div style="font-size: 16px; color: #ffd100">LOLA</div>'
    f'<div style="line-height: 16px; color: {WHITE}">Gear scores, upgrade arrows, best-in-slot lists, raid loot, and '
    "roll cards for group loot.</div>"
    f'<div style="line-height: 16px; color: {WHITE}">All of LOLA\'s settings are in its own window: '
    f'<span style="color: {ACCENT_HEX}">/lola</span>, Settings tab.</div>'
    '<div style="padding-top: 6px">' + button("Open LOLA settings", "primary", 200) + "</div>"
    "</div>",
)

# --- loot: the raider's Want or Pass, the officers' council and prices ---------------------------------------------
# the game's class colours (RAID_CLASS_COLORS)
CLASS = {"DRUID": "#ff7d0a", "PRIEST": "#ffffff", "MAGE": "#3fc7eb", "HUNTER": "#aad372", "ROGUE": "#fff468",
         "SHAMAN": "#0070dd", "WARLOCK": "#8788ee", "PALADIN": "#f48cba", "WARRIOR": "#c69b6d"}


def loot_window(title, tab_names, active, body, left, right, w, h, mode=None):
    """LOLA's loot window: the main window's chrome and tabs, its own title; mode: the loot master's toggle
    between the loot council and rolls, at the right of the tabs"""
    out = []
    for name in tab_names:
        on = name == active
        out.append(
            f'<button style="height: 28px; box-sizing: border-box; padding: 0 12px; background: none; border: 0; '
            f'border-bottom: 2px solid {ACCENT_HEX if on else "transparent"}; font-size: 12px; '
            f'color: {HEADING if on else DIM}">{name}</button>'
        )
    toggle = (
        '<span style="flex: 1"></span><span style="display: flex; align-items: center; gap: 8px">'
        f'<span style="font-size: 11px; color: {DIM}">Loot by</span>'
        + segmented(("Loot council", "Rolls"), mode).replace("height: 24px", "height: 22px")
        + "</span>"
    ) if mode else ""
    tabs_html = (
        f'<div style="height: 28px; flex: none; box-sizing: border-box; display: flex; align-items: center; gap: 2px; '
        f'padding: 0 8px; border-bottom: 1px solid {LINE}">' + "".join(out) + toggle + "</div>"
    ) if tab_names else ""
    return (
        f'<div style="width: {w}px; height: {h}px; flex: none; box-sizing: border-box; display: flex; '
        f'flex-direction: column; background: {BG}; border: 1px solid {FRAME}">'
        f'<div style="height: 36px; flex: none; box-sizing: border-box; display: flex; align-items: center; '
        f"justify-content: space-between; padding: 0 8px 0 14px; "
        f'background: linear-gradient(180deg, {CHROME_TOP}, {CHROME_BOTTOM}); border-bottom: 1px solid {FRAME_LIT}">'
        f'<span style="font-family: Marcellus, Georgia, serif; font-size: 15px; color: {HEADING}">{title}</span>'
        f'<button aria-label="Close" style="width: 24px; height: 24px; padding: 0; background: none; border: 0; '
        f'color: {TAB}; font-size: 16px">×</button></div>'
        + tabs_html
        + '<div style="flex: 1; min-height: 0; box-sizing: border-box; display: flex; flex-direction: column; '
        'gap: 10px; padding: 10px">' + body + "</div>"
        + (
            f'<div style="height: 26px; flex: none; box-sizing: border-box; display: flex; align-items: center; '
            f"justify-content: space-between; padding: 0 12px; font-size: 11px; color: {DIM}; "
            f'background: {CHROME_BOTTOM}; border-top: 1px solid {FRAME}"><span>{left}</span><span>{right}</span></div>'
            if left or right else ""
        )
        + "</div>"
    )


def want_row(name, quality, slot, replaces, rq, gp, answer=None, boss="", up=None):
    """One offered item: what it is, what it would replace, its price, Want and Pass"""
    if answer:
        buttons = f'<span style="width: 160px; flex: none; text-align: right; color: {ACCENT_HEX if answer == "Want" else DIM}">' \
                  f'{"You want it" if answer == "Want" else "You passed"} · <a href="#">change</a></span>'
    else:
        buttons = (
            '<span style="width: 160px; flex: none; display: flex; justify-content: flex-end; gap: 6px">'
            + button("Want", "primary", 70) + button("Pass", "normal", 70) + "</span>"
        )
    return (
        f'<div style="height: 48px; {COLS}; gap: 10px; background: {PANEL}; border: 1px solid {LINE}">'
        f'{icon(quality, 32)}'
        f'<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 3px">'
        f'<div style="display: flex">{item(name, quality, 0, 0).replace(icon(quality, 0), "")}</div>'
        f'<div style="display: flex; align-items: center; gap: 4px; font-size: 11px; color: {DIM}; white-space: nowrap; '
        f'overflow: hidden">{boss} · {slot} · replaces {item(replaces, rq, 12, 4) if replaces else "nothing"}</div></div>'
        f'<span style="width: 44px; flex: none; text-align: right; color: {UP if up else DIM}" '
        f'title="Upgrade in loot points">{("+" + str(up)) if up else "—"}</span>'
        f'<span style="width: 50px; flex: none; text-align: right; color: {HEADING}">{gp} GP</span>'
        + buttons + "</div>"
    )


WANT_BODY = (
    f'<div style="height: 16px; display: flex; justify-content: space-between; color: {DIM}">'
    f'<span>End of raid · Hyjal Summit · 9 items, 3 for you to answer</span>'
    f'<span>Closes in <span style="color: {TEXT}">1:24</span></span></div>'
    + want_row("Seed of Eternity", "epic", "Trinket", "Royal Seal of Eldre'Thalas", "rare", 50, boss="Anara Chillwind", up=64)
    + want_row("Moonwoven Leggings", "epic", "Legs", "Wildheart Kilt", "rare", 50, "Want", boss="Elder Minderel", up=31)
    + want_row("Featherstorm Longbow", "epic", "Ranged", None, None, 30, "Pass", boss="Tracker Stillwind")
    + f'<div style="height: 16px; color: {DIM}">Your priority <span style="color: {TEXT}">2.91</span> '
    "(1250 EP / 430 GP). You pay an item's GP only if an officer gives it to you.</div>"
)

BOARDS["Want.dc.html"] = (
    "Loot: Want or Pass, for each item the loot master offers",
    680,
    300,
    loot_window("LOLA · Loot", (), None, WANT_BODY, "", "", 680, 300),
)


def offered(name, quality, gp, note, on=False, done=None):
    return (
        f'<div style="height: 40px; {COLS}; gap: 8px; background: {CONTROL if on else PANEL}; '
        f'border: 1px solid {ACCENT_HEX if on else LINE}">'
        f'{icon(quality, 24)}<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px">'
        f'<div style="display: flex">{item(name, quality, 0, 0).replace(icon(quality, 0), "")}</div>'
        f'<div style="font-size: 11px; color: {DIM}; white-space: nowrap">{gp} GP · '
        + (f'<span style="color: {TEXT}">{done}</span>' if done else note)
        + "</div></div></div>"
    )


def addslot():
    """The widget addslot (Core/UI/Parts/Loot.lua): the end of the item list: where an Alt-clicked item goes"""
    return (
        f'<div style="height: 30px; flex: none; box-sizing: border-box; display: flex; align-items: center; '
        f'justify-content: center; background: {BG}; border: 1px solid {CONTROL_LINE}; font-size: 11px; color: {DIM}">'
        "Alt-click an item in your bags or a boss's loot</div>"
    )


def handout(rows, main, second):
    """The widget handout (Core/UI/Parts/Loot.lua): the loot master's controls under the item list, in one panel: its settings or state, then the main
    action across the panel, the lesser ones side by side under it; main: a label, or a button already drawn"""
    return (
        f'<div style="flex: none; box-sizing: border-box; display: flex; flex-direction: column; gap: 6px; '
        f'padding: 8px; background: {PANEL}; border: 1px solid {LINE}">'
        + "".join(rows)
        + f'<div style="height: 1px; background: {LINE_SOFT}"></div>'
        + (main if main.startswith("<") else button(main, "primary", 232))
        + '<div style="display: flex; gap: 6px">'
        + "".join(b if b.startswith("<") else button(b, "normal", 113) for b in second)
        + "</div>"
        + "</div>"
    )


def countdown(label, left, share):
    """The widget countdown (Core/UI/Parts/Loot.lua): the time left in the hand-out panel, and its bar: the council's answers, a roll"""
    return (
        hand_row(label, f'<span style="color: {TEXT}">{left}</span>').replace("height: 24px", "height: 16px")
        + f'<div style="height: 4px; background: {CONTROL}"><div style="width: {share}%; height: 4px; '
        f'background: {ACCENT_HEX}"></div></div>'
    )


def hand_row(label, control):
    """A row of the handout panel: its label, its control"""
    return (
        f'<div style="height: 24px; display: flex; align-items: center; gap: 6px">'
        f'<span style="flex: 1; color: {DIM}">{label}</span>{control}</div>'
    )


def hand_head(label):
    """A label on its own line in the handout panel, over a control as wide as the panel"""
    return f'<div style="height: 16px; line-height: 16px; color: {DIM}">{label}</div>'


def de_row(off=False):
    """The disenchanter picked, and Disenchant beside it: gives them the item picked"""
    return (
        '<div style="display: flex; gap: 6px">'
        + dropdown(f'<span style="color: {CLASS["MAGE"]}">Kaelith</span>', 138)
        + button("Disenchant", "normal", 88, off=off)
        + "</div>"
    )


def boss_head(name):
    return f'<div style="height: 16px; margin-top: 2px; font-size: 11px; color: {DIM}">{name}</div>'


def wanter(name, cls, spec, share, ep, gp, delta, replaces, rq, src, picked=False, votes=0, mine=False):
    pr = ep / gp
    src_color = {"report": DIM, "kill gear": TEXT, "inspected": DIM, "no report": DOWN, "differs": DOWN}[src]
    src = {"report": "their LOLA", "kill gear": "kill gear", "inspected": "inspected", "no report": "no report",
           "differs": "differs"}[src]
    return (
        f'<div style="height: {ROW}px; {COLS}; border-bottom: 1px solid {LINE_SOFT}; '
        f'background: {CONTROL if picked else "transparent"}; box-shadow: inset 2px 0 0 {ACCENT_HEX if picked else "transparent"}">'
        + cell(108, f'<span style="color: {CLASS[cls]}">{name}</span>')
        + cell(130, f'{spec} <span style="color: {DIM}">&nbsp;{share}</span>', TEXT)
        + cell(112, f'<span style="color: {TEXT}">{pr:.2f}</span>&nbsp;&nbsp;{ep} / {gp}', DIM)
        + cell(54, f"+{delta}" if delta is not None else "—", UP if delta else DIM, "right")
        + cell(0, item(replaces, rq, 14, 4) if replaces else "nothing", grow=True)
        + cell(80, src, src_color)
        + cell(
            104,
            f'<span style="color: {TEXT if votes else DIM}">{votes or "—"}</span>&nbsp;'
            + (
                f'<span style="height: 18px; padding: 0 6px; line-height: 18px; color: {WHITE}; background: {PRIMARY}; '
                f'border: 1px solid {ACCENT_HEX}">Your vote</span>'
                if mine
                else f'<span style="height: 18px; padding: 0 6px; line-height: 18px; color: {SOFT}; '
                f'background: {CONTROL}; border: 1px solid {CONTROL_LINE}">Vote</span>'
            ),
            align="right",
        )
        + "</div>"
    )


COUNCIL_HEAD = (
    cell(108, "Player") + cell(130, "Raid spec") + cell(112, "Priority (EP / GP)") + cell(54, "Upgrade", align="right")
    + cell(0, "Replaces", grow=True) + cell(80, "Checked") + cell(104, "Votes", align="right")
)

COUNCIL_BODY = (
    '<div style="flex: 1; min-height: 0; display: flex; gap: 10px">'
    '<div style="width: 250px; flex: none; display: flex; flex-direction: column; gap: 4px">'
    f'<div style="height: 16px; color: {TEXT}">To hand out · 9 items</div>'
    + boss_head("Anara Chillwind")
    + offered("Seed of Eternity", "epic", 50, "4 want it · trade 1:42 left", on=True)
    + boss_head("Elder Minderel")
    + offered("Moonwoven Leggings", "epic", 50, "", done="Brannoc · traded")
    + boss_head("Tracker Stillwind")
    + offered("Featherstorm Longbow", "epic", 30, "", done="Velise · to trade, 1:58 left")
    + f'<div style="height: 16px; font-size: 11px; color: {DIM}">6 more</div>'
    + addslot()
    + '<div style="flex: 1"></div>'
    + handout(
        [
            hand_head("Disenchanter for raid loot"),
            de_row(),
            countdown("Answers close in", "1:12", 80),
        ],
        "Offer all to the raid",
        ("Offer again", "Close now"),
    )
    + "</div>"
    '<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 8px">'
    f'<div style="height: 24px; display: flex; align-items: center; gap: 8px">{item("Seed of Eternity", "epic", 20)}'
    f'<span style="flex: 1; color: {DIM}">Trinket · 50 GP · 4 want it, 11 passed, 3 have not answered · '
    f'3 of 4 officers voted</span></div>'
    + table(
        COUNCIL_HEAD,
        [
            wanter("Thistlewren", "DRUID", "Restoration", "11 of 11", 1250, 430, 64, "Royal Seal of Eldre'Thalas", "rare", "report", True, 2, True),
            wanter("Brannoc", "PRIEST", "Holy", "7 of 10", 980, 310, 41, "Briarwood Reed", "rare", "kill gear", votes=1),
            wanter("Velise", "SHAMAN", "Restoration", "9 of 9", 1105, 520, 38, "Second Wind", "rare", "inspected"),
            wanter("Orwyn", "PALADIN", "Holy", "3 of 8", 860, 240, None, None, None, "no report"),
        ],
    )
    + f'<div style="height: 40px; flex: none; box-sizing: border-box; display: flex; align-items: center; gap: 10px; '
    f'padding: 0 10px; background: {PANEL}; border: 1px solid {ACCENT_HEX}">'
    f'<span style="flex: 1; color: {TEXT}">Give {item("Seed of Eternity", "epic", 14, 4)} to '
    f'<span style="color: {CLASS["DRUID"]}">Thistlewren</span> for <span style="color: {HEADING}">50 GP</span>? '
    f'<span style="color: {DIM}">&nbsp;Votes: you, Maelis · Priority 2.91 → 2.62</span></span>'
    + button("Award", "primary", 80) + button("Cancel", "normal", 70)
    + "</div></div></div>"
)

BOARDS["Council.dc.html"] = (
    "Loot council: who wants each item, their priority, upgrade and officers' votes; an officer awards it",
    W + 200,
    LOOT_H,
    loot_window("LOLA · Loot", ("Council", "Prices", "Log", "Awards"), "Council", COUNCIL_BODY,
                "Upgrade in loot points (Raid BiS from Pre-raid BiS = 1000) · loot scales v3",
                "EP/GP log: 214 entries, in step with 2 officers", W + 200, LOOT_H, "Loot council"),
)


def price_row(label, gp, note=""):
    return (
        f'<div style="height: {ROW}px; {COLS}; border-bottom: 1px solid {LINE_SOFT}">'
        + cell(0, label, TEXT, grow=True)
        + cell(160, note, DIM)
        + cell(80, f'<input type="text" aria-label="{label} GP" value="{gp}" style="width: 60px; text-align: right">', align="right")
        + "</div>"
    )


def override_row(name, quality, gp, base):
    return (
        f'<div style="height: {ROW}px; {COLS}; border-bottom: 1px solid {LINE_SOFT}">'
        + cell(0, item(name, quality, 14, 4), grow=True)
        + cell(90, f"type {base} GP", DIM)
        + cell(80, f'<input type="text" aria-label="{name} GP" value="{gp}" style="width: 60px; text-align: right">', align="right")
        + cell(24, '<button aria-label="Remove" style="width: 20px; height: 20px; padding: 0; background: none; border: 0; '
                   f'color: {DIM}; font-size: 14px">×</button>', align="right")
        + "</div>"
    )


PRICES_BODY = (
    '<div style="flex: 1; min-height: 0; display: flex; gap: 10px">'
    '<div style="flex: 1; display: flex; flex-direction: column; gap: 6px">'
    f'<div style="height: 16px; font-weight: 600; color: {HEADING}">By item type</div>'
    + table(
        cell(0, "Type", grow=True) + cell(160, "") + cell(80, "GP", align="right"),
        [
            price_row("Two-handed weapon", 100),
            price_row("One-handed, main hand", 60),
            price_row("Head, chest, legs", 50),
            price_row("Trinket", 50),
            price_row("Shoulders, hands, feet, waist", 40),
            price_row("Wrist, neck, back, ring", 30),
            price_row("Off hand, shield, ranged, relic", 30),
            price_row("Tier tokens, other items", 50),
        ],
    )
    + "</div>"
    '<div style="flex: 1; display: flex; flex-direction: column; gap: 6px">'
    f'<div style="height: 16px; font-weight: 600; color: {HEADING}">Items with their own price</div>'
    + table(
        cell(0, "Item", grow=True) + cell(90, "") + cell(80, "GP", align="right") + cell(24, ""),
        [
            override_row("Seed of Eternity", "epic", 80, 50),
            override_row("Featherstorm Longbow", "epic", 60, 30),
            override_row("Umbrinoth's Heart", "epic", 75, 30),
        ],
    )
    + '<div style="display: flex; gap: 6px"><input type="text" placeholder="Shift-click an item" '
    'aria-label="Item" style="flex: 1">' + button("Add") + "</div>"
    + f'<div style="height: 24px; display: flex; align-items: center; gap: 8px; margin-top: 6px">'
    f'<span style="color: {TEXT}">Loot council</span>' + dropdown("Officer and above", 170)
    + f'<span style="color: {DIM}">Base GP</span>'
    '<input type="text" aria-label="Base GP" value="100" style="width: 50px; text-align: right">'
    + "</div>"
    + f'<div style="height: 24px; display: flex; align-items: center; gap: 8px">'
    f'<span style="color: {TEXT}">Time to answer</span>'
    '<input type="text" aria-label="Time to answer" value="90" style="width: 40px; text-align: right">'
    f'<span style="color: {DIM}">s</span>'
    f'<span style="color: {DIM}; margin-left: 8px">Countdown</span>'
    '<input type="text" aria-label="Countdown" value="10" style="width: 40px; text-align: right">'
    f'<span style="color: {DIM}">s, on everyone\'s screen</span>'
    + "</div>"
    + "</div></div>"
    + f'<div style="height: 24px; flex: none; display: flex; align-items: center; justify-content: space-between">'
    f'<span style="color: {DIM}">Only officers can change prices. Saving sends them to the officers online; '
    "the loot master sends them with each offer.</span>"
    + button("Save", "primary", 80) + "</div>"
)

BOARDS["Prices.dc.html"] = (
    "Loot prices: GP per item type, and items with their own price (officers only)",
    W + 80,
    LOOT_H,
    loot_window("LOLA · Loot", ("Council", "Prices", "Log", "Awards"), "Prices", PRICES_BODY,
                "Prices v3 · saved by Thistlewren, 2026-12-18", "In step with 2 officers", W + 80, LOOT_H, "Loot council"),
)

def stand_row(name, cls, ep, gp, spec, share, pick=False):
    return (
        f'<div style="height: {ROW}px; {COLS}; border-bottom: 1px solid {LINE_SOFT}">'
        + cell(0, f'<span style="color: {CLASS[cls]}">{name}</span>', grow=True)
        + cell(50, f"{ep}", SOFT, "right")
        + cell(44, f"{gp}", SOFT, "right")
        + cell(54, f'{ep / gp:.2f}', TEXT, "right")
        + cell(160, dropdown(spec + (" · officers" if pick else f" · {share}"), 152), align="right")
        + "</div>"
    )


def log_row(when, who, what, undone=False):
    return (
        f'<div style="height: {ROW}px; {COLS}; border-bottom: 1px solid {LINE_SOFT}; opacity: {0.45 if undone else 1}">'
        + cell(66, when, DIM)
        + cell(80, who, DIM)
        + cell(0, what, TEXT, grow=True)
        + cell(40, "" if undone else '<a href="#">Undo</a>', align="right")
        + "</div>"
    )


LOG_BODY = (
    '<div style="height: 24px; flex: none; display: flex; align-items: center; gap: 8px">'
    f'<span style="color: {TEXT}">EP to the raid</span>'
    '<input type="text" aria-label="EP" value="10" style="width: 50px; text-align: right">'
    '<input type="text" aria-label="Note" placeholder="What for: a boss, on time" style="width: 200px">'
    + button("Give", "primary")
    + '<span style="flex: 1"></span>'
    + f'<span style="color: {TEXT}">Decay</span>'
    '<input type="text" aria-label="Decay" value="10" style="width: 40px; text-align: right">'
    f'<span style="color: {DIM}">%</span>' + button("Decay everyone")
    + button("Export")
    + "</div>"
    '<div style="flex: 1; min-height: 0; display: flex; gap: 10px">'
    '<div style="width: 470px; flex: none; display: flex; flex-direction: column; gap: 6px">'
    f'<div style="height: 16px; font-weight: 600; color: {HEADING}">Standings</div>'
    + table(
        cell(0, "Player", grow=True) + cell(50, "EP", align="right") + cell(44, "GP", align="right")
        + cell(54, "Priority", align="right") + cell(160, "Raid spec", align="right"),
        [
            stand_row("Orwyn", "PALADIN", 860, 240, "Holy", "3 of 8", True),
            stand_row("Brannoc", "PRIEST", 980, 310, "Holy", "7 of 10"),
            stand_row("Thistlewren", "DRUID", 1250, 430, "Restoration", "11 of 11"),
            stand_row("Velise", "SHAMAN", 1105, 520, "Restoration", "9 of 9"),
        ],
    )
    + "</div>"
    '<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 6px">'
    f'<div style="height: 16px; font-weight: 600; color: {HEADING}">Log</div>'
    + table(
        cell(66, "When") + cell(80, "Officer") + cell(0, "What", grow=True) + cell(40, ""),
        [
            log_row("Thu 22:41", "Thistlewren", item("Seed of Eternity", "epic", 14, 4) + "&nbsp;Brannoc, 50 GP"),
            log_row("Thu 22:40", "Maelis", item("Moonwoven Leggings", "epic", 14, 4) + "&nbsp;Velise, 50 GP", True),
            log_row("Thu 22:40", "Maelis", "Undo: Velise's award"),
            log_row("Thu 22:05", "Thistlewren", "10 EP to 25: Anara Chillwind"),
            log_row("Thu 20:00", "Thistlewren", "10 EP to 24: on time"),
            log_row("Mon 00:00", "Maelis", "Decay 10%"),
            log_row("Sun 19:12", "Maelis", "Orwyn's raid spec: Holy"),
        ],
    )
    + "</div></div>"
)

BOARDS["Log.dc.html"] = (
    "Loot log: standings, EP to the raid, decay, every entry with undo (officers)",
    W + 200,
    LOOT_H,
    loot_window("LOLA · Loot", ("Council", "Prices", "Log", "Awards"), "Log", LOG_BODY,
                "214 entries, in step with 2 officers", "Base GP 100", W + 200, LOOT_H, "Loot council"),
)



# --- loot by rolls: soft reserves, MS/OS rolls and +1s, for raids without the loot council -----------------------
ROLL_TABS = ("Rolls", "Soft reserves", "Awards")


def roll_item(name, quality, note, on=False, done=None):
    return (
        f'<div style="height: 40px; {COLS}; gap: 8px; background: {CONTROL if on else PANEL}; '
        f'border: 1px solid {ACCENT_HEX if on else LINE}">'
        f'{icon(quality, 24)}<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px">'
        f'<div style="display: flex">{item(name, quality, 0, 0).replace(icon(quality, 0), "")}</div>'
        f'<div style="font-size: 11px; color: {DIM}; white-space: nowrap">'
        + (f'<span style="color: {TEXT}">{done}</span>' if done else note)
        + "</div></div></div>"
    )


def roller(name, cls, sr, roll, plus, note="", picked=False, dim=False):
    return (
        f'<div style="height: {ROW}px; {COLS}; border-bottom: 1px solid {LINE_SOFT}; opacity: {0.5 if dim else 1}; '
        f'background: {CONTROL if picked else "transparent"}; box-shadow: inset 2px 0 0 {ACCENT_HEX if picked else "transparent"}">'
        + cell(130, f'<span style="color: {CLASS[cls]}">{name}</span>')
        + cell(70, "SR" if sr else "—", TEXT if sr else DIM)
        + cell(90, roll, TEXT)
        + cell(40, str(plus), TEXT if plus else DIM, "right")
        + cell(0, note, DIM, grow=True)
        + "</div>"
    )


TIE_ROLLS = [
    ("Brannoc", "PRIEST", True, "MS 64", 0, "tie"),
    ("Orwyn", "PALADIN", True, "MS 64", 0, "tie"),
    ("Velise", "SHAMAN", False, "MS 97", 2, "not reserved: the reserves roll first", False, True),
    ("Kaelith", "MAGE", False, "OS 88", 0, "not reserved", False, True),
    ("Thistlewren", "DRUID", False, "MS 12", 0, "rolled twice: the first roll counts", False, True),
    ("Selka", "ROGUE", False, "Passed", 0, "", False, True),
]


def rolls_body(state):
    """The Rolls tab with an item picked; state: rolling, closed (a tie) or none (closed, nobody rolled)"""
    rolling, rolls = state == "rolling", [] if state == "none" else TIE_ROLLS
    note = {
        "rolling": f'Rolling · <span style="color: {TEXT}">0:14</span> left · 6 rolled',
        "closed": "Rolls closed · 6 rolled",
        "none": "Rolls closed · 0 rolled",
    }[state]
    reserved = "" if state == "none" else "soft reserved by 2: they roll first · "
    tie = (
        f'<div style="height: 40px; flex: none; box-sizing: border-box; display: flex; align-items: center; gap: 10px; '
        f'padding: 0 10px; background: {PANEL}; border: 1px solid {ACCENT_HEX}">'
        f'<span style="flex: 1; color: {TEXT}"><span style="color: {CLASS["PRIEST"]}">Brannoc</span> and '
        f'<span style="color: {CLASS["PALADIN"]}">Orwyn</span> tie at MS 64, with no +1s. '
        f'<span style="color: {DIM}">&nbsp;Click one to award it, or let only them roll again.</span></span>'
        + button("Roll off the tie", "primary")
        + "</div>"
    )
    return (
        '<div style="flex: 1; min-height: 0; display: flex; gap: 10px">'
        '<div style="width: 250px; flex: none; display: flex; flex-direction: column; gap: 4px">'
        f'<div style="height: 16px; color: {TEXT}">To hand out · 6 items</div>'
        + boss_head("Anara Chillwind")
        + roll_item("Seed of Eternity", "epic", note, on=True)
        + boss_head("Elder Minderel")
        + roll_item("Moonwoven Leggings", "epic", "Taken back from Velise · 4 rolled")
        + boss_head("Tracker Stillwind")
        + roll_item("Stormrider's Cord", "rare", "On the boss · not rolled yet")
        + f'<div style="height: 16px; font-size: 11px; color: {DIM}">3 more</div>'
        + addslot()
        + '<div style="flex: 1"></div>'
        + handout(
            [
                hand_head("Disenchanter for raid loot"),
                de_row(off=rolling),
                hand_row("Roll time", '<input type="text" aria-label="Roll time" value="20" '
                         f'style="width: 40px; text-align: right"><span style="color: {DIM}">s</span>'),
            ]
            + ([countdown("Rolls close in", "0:14", 70)] if rolling else []),
            button("Roll again", "normal", 232, off=rolling),
            (button("Close now", "normal", 232, off=not rolling),),
        )
        + "</div>"
        '<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 8px">'
        f'<div style="height: 24px; display: flex; align-items: center; gap: 8px">{item("Seed of Eternity", "epic", 20)}'
        f'<span style="flex: 1; color: {DIM}">Trinket · {reserved}{len(rolls)} rolled</span>'
        + button("Open to all", off=state == "none") + dropdown("Give to", 90) + "</div>"
        + table(
            cell(130, "Player") + cell(70, "Reserve") + cell(90, "Roll") + cell(40, "+1", align="right")
            + cell(0, "", grow=True),
            [roller(*row) for row in rolls]
            or [f'<div style="padding: 8px; color: {DIM}">Nobody has rolled.</div>'],
        )
        + (tie if state == "closed" else "")
        + "</div></div>"
    )


ROLLFOR_BODY = (
    '<div style="height: 40px; flex: none; display: flex; align-items: center; gap: 10px">'
    + icon("epic", 32)
    + '<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 3px">'
    f'<div style="display: flex">{item("Seed of Eternity", "epic", 0, 0).replace(icon("epic", 0), "")}</div>'
    f'<div style="font-size: 11px; color: {DIM}">Trinket · Anara Chillwind</div></div>'
    f'<span style="color: {TEXT}">0:14</span></div>'
    f'<div style="height: 4px; flex: none; background: {CONTROL}"><div style="width: 70%; height: 4px; '
    f'background: {ACCENT_HEX}"></div></div>'
    f'<div style="height: 16px; flex: none; color: {ACCENT_HEX}">You reserved it: the reserves roll first.</div>'
    '<div style="height: 24px; flex: none; display: flex; gap: 6px">'
    + button("Main spec", "primary", 104) + button("Off spec", "normal", 104) + button("Pass", "normal", 104)
    + "</div>"
)

BOARDS["RollFor.dc.html"] = (
    "Loot by rolls: what a raider with LOLA sees when a roll starts; the buttons roll for them",
    360,
    190,
    loot_window("LOLA · Roll", (), None, ROLLFOR_BODY, "Main spec: /roll · Off spec: /roll 99", "", 360, 190),
)

# the loot master runs Gargul: its own buttons, three to a row, Pass last
ROLLFOR_GARGUL_BODY = (
    '<div style="height: 40px; flex: none; display: flex; align-items: center; gap: 10px">'
    + icon("epic", 32)
    + '<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 3px">'
    f'<div style="display: flex">{item("Band of Sulfuras", "epic", 0, 0).replace(icon("epic", 0), "")}</div>'
    f'<div style="font-size: 11px; color: {DIM}">Ring · from Dornhelm Ashby, with Gargul</div></div>'
    f'<span style="color: {TEXT}">0:14</span></div>'
    f'<div style="height: 4px; flex: none; background: {CONTROL}"><div style="width: 70%; height: 4px; '
    f'background: {ACCENT_HEX}"></div></div>'
    f'<div style="height: 16px; flex: none; color: {DIM}">Melee first, please</div>'
    '<div style="height: 24px; flex: none; display: flex; gap: 6px">'
    + button("SR", "primary", 104) + button("MS", "normal", 104) + button("OS", "normal", 104)
    + "</div>"
    '<div style="height: 24px; flex: none; display: flex; gap: 6px">'
    + button("Transmog", "normal", 104) + button("Pass", "normal", 104)
    + "</div>"
)

BOARDS["RollForGargul.dc.html"] = (
    "Loot by rolls: the same window when the loot master runs Gargul, with Gargul's buttons",
    360,
    232,
    loot_window("LOLA · Roll", (), None, ROLLFOR_GARGUL_BODY, "The buttons roll for you", "", 360, 232),
)

for _name, _state, _title in (
    ("Rolls", "rolling", "Loot by rolls: soft reserves first, then MS, then OS; fewer +1s first, then the roll"),
    ("RollsClosed", "closed", "Loot by rolls: the time is up: the clock goes, and award, roll again or disenchant; here a tie"),
    ("RollsNone", "none", "Loot by rolls: the time is up and nobody rolled: Disenchant, beside the disenchanter"),
):
    BOARDS[_name + ".dc.html"] = (
        _title,
        W + 200,
        LOOT_H,
        loot_window("LOLA · Loot", ROLL_TABS, "Rolls", rolls_body(_state),
                    "Order: soft reserves, MS (/roll), OS (/roll 99); fewer +1s first, then the higher roll",
                    "Soft reserves: 38 by 21 players · +1s: 6 players", W + 200, LOOT_H, "Rolls"),
    )

# the loot master's own roll, when they can use the item: where raiders get theirs, 160 above the middle of the screen,
# and on top of the loot window when that is open (here in the middle too)
BOARDS["RollForOwn.dc.html"] = (
    "Loot by rolls: the loot master rolls too, for an item they can use; it closes when they roll or pass, at Close now "
    "and at the award",
    1040,
    580,
    '<div style="position: relative; width: 1040px; height: 580px">'
    + BOARDS["Rolls.dc.html"][3]
    + '<div style="position: absolute; left: 340px; top: 35px; box-shadow: 0 4px 16px #000">'
    + BOARDS["RollFor.dc.html"][3]
    + "</div></div>",
)

SR_TEXT = "eNptkM1OwzAQhF8F7TkioUACvnFA3Pk5kSha4i0xdexiryuqKO/OprQiSBx3duz5dkYYiFEjI6gRjAYFFX49vD9+EmSQghWhZ95GVed1…"


def sr_row(name, quality, boss, who):
    return (
        f'<div style="height: {ROW}px; {COLS}; border-bottom: 1px solid {LINE_SOFT}">'
        + cell(0, item(name, quality, 14, 4), grow=True)
        + cell(150, boss, DIM)
        + cell(260, f"<span>{who}</span>", TEXT)
        + "</div>"
    )


SR_BODY = (
    '<div style="height: 24px; flex: none; display: flex; align-items: center; gap: 8px">'
    f'<span style="color: {TEXT}">Page</span>'
    f'<span style="flex: 1; color: {SOFT}">https://softres.it/raid/k3m9q</span>'
    + button("Post missing SRs")
    + "</div>"
    f'<div style="height: 16px; flex: none; color: {SOFT}">Paste the soft reserves from softres.it: its Gargul '
    "export, or its CSV. A new paste replaces the old.</div>"
    f'<div style="height: 64px; flex: none; box-sizing: border-box; padding: 6px 8px; line-height: 16px; font-size: 11px; '
    f'color: {TEXT}; background: {BG}; border: 1px solid {ACCENT_HEX}; overflow: hidden">{SR_TEXT}</div>'
    '<div style="height: 24px; flex: none; display: flex; align-items: center; gap: 8px">'
    f'<span style="flex: 1; color: {DIM}">38 reserves by 21 players, on 24 items. '
    f'Not reserved yet, in the raid: <span style="color: {TEXT}">Dornhelm, Selka, Ravi</span>.</span>'
    + button("Import", "primary") + button("Clear")
    + "</div>"
    + table(
        cell(0, "Item", grow=True) + cell(150, "Drops from") + cell(260, "Reserved by"),
        [
            sr_row("Seed of Eternity", "epic", "Anara Chillwind", f'<span style="color: {CLASS["PRIEST"]}">Brannoc</span>, '
                   f'<span style="color: {CLASS["PALADIN"]}">Orwyn</span>'),
            sr_row("Featherstorm Longbow", "epic", "Tracker Stillwind", f'<span style="color: {CLASS["MAGE"]}">Kaelith</span>'),
            sr_row("Moonwoven Leggings", "epic", "Elder Minderel", f'<span style="color: {CLASS["DRUID"]}">Thistlewren</span> '
                   f'<span style="color: {DIM}">not in the raid</span>'),
            sr_row("Band of Sulfuras", "epic", "Ragnaros", f'<span style="color: {CLASS["WARRIOR"]}">Dornhelm</span>, '
                   f'<span style="color: {CLASS["ROGUE"]}">Selka</span>, <span style="color: {CLASS["HUNTER"]}">Ravi</span>'),
        ],
    )
)

BOARDS["SoftRes.dc.html"] = (
    "Loot by rolls: soft reserves, pasted from softres.it",
    W + 200,
    LOOT_H,
    loot_window("LOLA · Loot", ROLL_TABS, "Soft reserves", SR_BODY,
                "Soft reserves: 38 by 21 players, read 19:40", "", W + 200, LOOT_H, "Rolls"),
)


def award_row(when, name, quality, who, cls, how, undone=False):
    return (
        f'<div style="height: {ROW}px; {COLS}; border-bottom: 1px solid {LINE_SOFT}; opacity: {0.45 if undone else 1}">'
        + cell(66, when, DIM)
        + cell(0, item(name, quality, 14, 4), grow=True)
        + cell(110, f'<span style="color: {CLASS[cls]}">{who}</span>')
        + cell(150, how, SOFT)
        + cell(70, "" if undone else '<a href="#">Take back</a>', align="right")
        + "</div>"
    )


def plus_row(who, cls, n):
    return (
        f'<div style="height: {ROW}px; {COLS}; border-bottom: 1px solid {LINE_SOFT}">'
        + cell(0, f'<span style="color: {CLASS[cls]}">{who}</span>', grow=True)
        + cell(30, f"+{n}", TEXT, "right")
        + f'<span style="display: flex; gap: 4px">{button("-", "normal", 22, 20)}{button("+", "normal", 22, 20)}</span>'
        + "</div>"
    )


REPORT = (
    "player,date,time,id,item,itemID,itemString,response,votes,class,instance,boss,…<br>"
    "Brannoc,2026/12/18,22:41:05,1797634865-22710,[Seed of Eternity],22710,item:22710,Soft reserve,0,PRIEST,…<br>"
    "Velise,2026/12/18,22:38:12,1797634692-22721,[Moonwoven Leggings],22721,item:22721,Main spec,0,SHAMAN,…"
)

AWARDS_BODY = (
    '<div style="height: 24px; flex: none; display: flex; align-items: center; gap: 8px">'
    + segmented(("Tonight", "7 days", "All"), "Tonight")
    + '<span style="flex: 1"></span>'
    + button("Close the report", "primary") + button("Clear +1s")
    + "</div>"
    f'<div style="height: 52px; flex: none; box-sizing: border-box; padding: 4px 8px; line-height: 14px; font-size: 11px; '
    f'color: {TEXT}; background: {BG}; border: 1px solid {ACCENT_HEX}; overflow: hidden">{REPORT}</div>'
    f'<div style="height: 14px; flex: none; font-size: 11px; color: {DIM}">Ctrl+A, Ctrl+C copies it: RCLootCouncil\'s '
    "CSV, for oxm.gg, a spreadsheet or your guild's site.</div>"
    '<div style="flex: 1; min-height: 0; display: flex; gap: 10px">'
    + '<div style="flex: 1; min-width: 0; display: flex; flex-direction: column">'
    + table(
        cell(66, "When") + cell(0, "Item", grow=True) + cell(110, "Player") + cell(150, "How") + cell(70, ""),
        [
            award_row("22:41", "Seed of Eternity", "epic", "Brannoc", "PRIEST", "soft reserve, MS 64"),
            award_row("22:38", "Moonwoven Leggings", "epic", "Velise", "SHAMAN", "MS 97 · +1 → 2"),
            award_row("22:30", "Featherstorm Longbow", "epic", "Kaelith", "MAGE", "OS 88", True),
            award_row("21:12", "Band of Sulfuras", "epic", "Dornhelm", "WARRIOR", "MS 71 · +1 → 1"),
            award_row("20:55", "Lord's Crest", "epic", "Orwyn", "PALADIN", "loot council, 50 GP"),
        ],
    )
    + "</div>"
    '<div style="width: 200px; flex: none; display: flex; flex-direction: column; gap: 6px">'
    + table(
        cell(0, "+1s", grow=True) + cell(30, "", align="right") + cell(48, ""),
        [
            plus_row("Velise", "SHAMAN", 2),
            plus_row("Dornhelm", "WARRIOR", 1),
            plus_row("Orwyn", "PALADIN", 1),
            plus_row("Kaelith", "MAGE", 0),
        ],
    )
    + "</div></div>"
)

BOARDS["Awards.dc.html"] = (
    "Loot: every award, by rolls or the council; the loot report to export; +1s",
    W + 200,
    LOOT_H,
    loot_window("LOLA · Loot", ROLL_TABS, "Awards", AWARDS_BODY,
                "An MS win adds a +1; a soft reserve or OS does not. +1s stay until you clear them.",
                "5 awards tonight", W + 200, LOOT_H, "Rolls"),
)

RW, RAID, WHISPER = "#ff4800", "#ff7f00", "#ff80ff"


def chat_line(kind, who, text):
    color = RW if kind == "Raid Warning" else WHISPER if kind in ("whispers", "To") else RAID
    if kind == "whispers":
        return f'<div style="line-height: 18px; color: {color}">[{who}] whispers: {text}</div>'
    if kind == "To":
        return f'<div style="line-height: 18px; color: {color}">To [{who}]: {text}</div>'
    return f'<div style="line-height: 18px; color: {color}">[{kind}] {who + ": " if who else ""}{text}</div>'


def chat_link(name):
    return f'<span style="color: {GAME_Q["epic"]}">[{name}]</span>'


SR_TIP = game_tip(
    "Seed of Eternity",
    "epic",
    tip_line(f'<span><span style="color: {ACCENT_HEX}">LOLA</span> · soft reserved by '
             f'<span style="color: {CLASS["PRIEST"]}">Brannoc</span>, '
             f'<span style="color: {CLASS["PALADIN"]}">Orwyn</span></span>'),
    w=280,
)

BOARDS["RaidChat.dc.html"] = (
    "Loot in chat: soft reserves, rolls, awards, trades and take-backs, for everyone to see; who reserved an item",
    W + 120,
    360,
    '<div style="flex: 1; display: flex; gap: 16px; padding: 12px">'
    + SR_TIP
    + '<div style="flex: 1; display: flex; flex-direction: column; justify-content: flex-end; gap: 0; padding: 12px 14px; '
    'background: rgba(0, 0, 0, 0.55); font-size: 13px">'
    + chat_line("Raid", "Thistlewren", "Not reserved yet: Dornhelm, Selka, Ravi. Reserve at "
                "https://softres.it/raid/k3m9q, or whisper me !sr to see yours.")
    + chat_line("whispers", "Brannoc", "!sr")
    + chat_line("To", "Brannoc", f"LOLA: you reserved {chat_link('Seed of Eternity')} (Anara Chillwind).")
    + chat_line("Raid Warning", "Thistlewren", f"Roll for {chat_link('Seed of Eternity')}: soft reserved by Brannoc, "
                "Orwyn: only they roll. /roll for MS, /roll 99 for OS. 20 seconds.")
    + chat_line("Raid", "Thistlewren", f"Loot from Anara Chillwind: {chat_link('Seed of Eternity')} (SR Brannoc, "
                f"Orwyn), {chat_link('Band of Sulfuras')}.")
    + chat_line("Raid Warning", "Thistlewren", f"Tie for {chat_link('Seed of Eternity')}: Brannoc, Orwyn: only you "
                "roll again, /roll. 20 seconds.")
    + chat_line("whispers", "Velise", "!+1")
    + chat_line("To", "Velise", "LOLA: you have +2 tonight.")
    + chat_line("Raid", "Thistlewren", f"{chat_link('Seed of Eternity')} goes to Brannoc: soft reserve, MS 64.")
    + chat_line("Raid", "Thistlewren", f"{chat_link('Moonwoven Leggings')} goes to Velise: MS 97, now +2.")
    + chat_line("Raid", "Thistlewren", f"Traded {chat_link('Moonwoven Leggings')} to Velise.")
    + chat_line("Raid", "Thistlewren", f"Taken back: {chat_link('Moonwoven Leggings')} from Velise.")
    + chat_line("Raid", "Thistlewren", f"{chat_link('Band of Sulfuras')} goes to Kaelith: disenchant.")
    + "</div></div>",
)

# rows of the canvas, left to right; each row starts below the tallest board above it, so no two boards overlap

def trade_slot(name=None, quality=None):
    inner = item(name, quality, 28) if name else ""
    return (
        f'<div style="height: 36px; display: flex; align-items: center; padding: 0 6px; background: #111111; '
        f'border: 1px solid #444444; font-size: 12px">{inner}</div>'
    )


BOARDS["Trade.dc.html"] = (
    "Loot: trading awarded items to their winner",
    600,
    360,
    '<div style="display: flex; gap: 24px; padding: 16px; align-items: flex-start">'
    '<div style="display: flex; flex-direction: column; gap: 6px; flex: none; width: 300px">'
    + game_panel(
        "Trade · Wren",
        trade_slot("Lord's Crest", "uncommon") + trade_slot() + trade_slot() + trade_slot(),
        w=300,
    )
    + f'<div style="height: 40px; box-sizing: border-box; display: flex; align-items: center; gap: 8px; '
    f'padding: 0 8px; background: {BG}; border: 1px solid {FRAME}; font-size: 12px; color: {SOFT}">'
    f'<span style="flex: 1; min-width: 0; display: flex; align-items: center; gap: 6px">'
    f'<span style="color: {DIM}">Next:</span>' + item("Stranglevine", "uncommon") + "</span>"
    + button("Put it in", "primary")
    + "</div></div>"
    f'<div style="flex: 1; display: flex; flex-direction: column; gap: 8px; line-height: 16px; color: {SOFT}; '
    'font-size: 12px">'
    f'<div style="font-weight: 600; color: {HEADING}">Under the game\'s trade window</div>'
    "<div>On Award, LOLA opens a trade with the winner when they stand close enough; else it whispers them to "
    "come and trade.</div>"
    "<div>In the trade, LOLA puts in every item awarded to them, as if you right-clicked each in your bags. An "
    "item the game does not take stays on the strip: a click puts it in.</div>"
    "<div>The strip shows while awarded items are left for this player, and closes with the trade.</div>"
    "</div></div>",
)

BOARDS.update(roll_cards.BOARDS)
ROWS = [
    ["Main.dc.html", "Slot.dc.html", "Enchant.dc.html", "Loadouts.dc.html", "Rename.dc.html", "NoData.dc.html"],
    ["Caps.dc.html", "CharCaps.dc.html"],
    ["Tooltip.dc.html", "Bags.dc.html", "Options.dc.html"],
    ["Compare.dc.html", "Sets.dc.html", "Scales.dc.html", "Import.dc.html", "Settings.dc.html"],
    ["Guide.dc.html", "GearScore.dc.html", "GuideCards.dc.html"],
    ["Want.dc.html", "Council.dc.html", "Prices.dc.html", "Log.dc.html", "Trade.dc.html"],
    ["Rolls.dc.html", "RollsClosed.dc.html", "RollsNone.dc.html", "RollForOwn.dc.html", "RollFor.dc.html", "RollForGargul.dc.html", "SoftRes.dc.html", "Awards.dc.html", "RaidChat.dc.html"],
    ["CardRoll.dc.html", "CardMissing.dc.html", "CardHeld.dc.html", "CardAfter.dc.html", "CardNames.dc.html",
     "CardSource.dc.html", "CardDisenchant.dc.html", "CardPicker.dc.html", "CardEditMode.dc.html", "CardChat.dc.html"],
]
GAP_X, GAP_Y = 80, 140  # the canvas draws each board's title above it
LAYOUT, _y = {}, 0
for _row in ROWS:
    _x = 0
    for _name in _row:
        LAYOUT[_name] = (_x, _y)
        _x += BOARDS[_name][1] + GAP_X
    _y += max(BOARDS[n][2] for n in _row) + GAP_Y
assert set(LAYOUT) == set(BOARDS), set(BOARDS) ^ set(LAYOUT)

os.makedirs(OUT, exist_ok=True)
boards = {}
for name, (title, w, h, body) in BOARDS.items():
    with open(os.path.join(OUT, name), "w", encoding="utf-8", newline="\n") as f:
        f.write((roll_cards if name in roll_cards.BOARDS else sys.modules[__name__]).board(title, w, h, body))
    x, y = LAYOUT[name]
    boards[name] = {"x": x, "y": y, "w": w, "h": h, "title": title}

index = {
    "v": 3,
    "createdOnFiles": {"v": 1, "at": "2026-12-16T12:00:00Z"},
    "title": "LOLA: design, with ADA merged in",
    "launch": {"view": "canvas"},
    "pages": [],
    "boards": boards,
    "order": list(BOARDS),
    "notes": {
        "title": {"x": 0, "y": -300, "text": "LOLA", "kind": "title1", "maxW": 2680},
        "about": {
            "x": 1200,
            "y": -260,
            "w": 520,
            "text": "AME's look and components; LOLA's accent is green; a roll card's only accent is its item's quality. Item names are links (quality colour, "
            "icon, tooltip, Shift-click). Items are real classic ones used as examples; scores and drop chances "
            "are illustrative.",
        },
    },
    "designSystems": [],
}
with open(os.path.join(OUT, "canvas.json"), "w", encoding="utf-8", newline="\n") as f:
    json.dump(index, f, separators=(",", ":"))
print("wrote", len(BOARDS), "boards to", os.path.normpath(OUT), "primary", PRIMARY)
