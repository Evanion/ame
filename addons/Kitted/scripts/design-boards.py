#!/usr/bin/env python3
"""Writes the design canvas boards (docs/design/canvas/*.dc.html and canvas.json) from shared pieces, so every
board draws the window the same way. The look is AME's (Core/UI/Tokens.lua there and here); Kitted's own accent
is green. Run: python scripts/design-boards.py"""
import json
import os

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
# the game's item quality colours
Q = {"common": "#ffffff", "uncommon": "#1eff00", "rare": "#0070dd", "epic": "#a335ee"}
# the game's tooltip
TIP_BG, TIP_EDGE = "#090b16", "#6f7380"

W, H = 840, 520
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


def button(label, kind="normal", w=None, h=24):
    look = {
        "normal": f"background: {CONTROL}; border: 1px solid {CONTROL_LINE}; color: {SOFT}",
        "primary": f"background: {PRIMARY}; border: 1px solid {ACCENT_HEX}; color: {WHITE}",
    }[kind]
    width = f"width: {w}px; padding: 0" if w else "padding: 0 11px"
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


TABS = ("Best in slot", "Compare", "Scales", "Guide")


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
        f'box-shadow: inset 4px 0 0 {ACCENT_HEX}">'
        f'<span style="font-family: Marcellus, Georgia, serif; font-size: 15px; color: {HEADING}">Kitted</span>'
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
STATUS_L = f'Scale <span style="color: {TEXT}">Fury</span> · Warrior, from your talents'
STATUS_R = "Item data: WoWSims Forever, 2026-12-15"


def table(head, rows):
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
# sources and scores are illustrative. The real lists come from Kitted_Data.
DOLL_H = 640
OWNED = f'<span style="color: {ACCENT_HEX}">Owned</span> · '

# slot, item, quality, source, owned, enchant (None: the slot takes none)
LEFT = [
    ("Head", "Lionheart Helm", "epic", "Blacksmithing", True, "Lesser Arcanum of Voracity"),
    ("Neck", "Onyxia Tooth Pendant", "epic", "Onyxia's Lair · quest", False, None),
    ("Shoulder", "Black Dragonscale Shoulders", "rare", "Leatherworking", False, ""),
    ("Back", "Cape of the Black Baron", "epic", "Stratholme · Baron Rivendare", True, "Lesser Agility"),
    ("Chest", "Savage Gladiator Chain", "epic", "Blackrock Depths · Gorosh", True, "Greater Stats"),
    ("Shirt", None, None, None, False, None),
    ("Tabard", None, None, None, False, None),
    ("Wrist", "Imperial Plate Bracers", "rare", "Blacksmithing", False, "Superior Strength"),
]
RIGHT = [
    ("Hands", "Devilsaur Gauntlets", "rare", "Leatherworking", False, "Greater Strength"),
    ("Waist", "Brigam Girdle", "rare", "Dire Maul · tribute", False, None),
    ("Legs", "Devilsaur Leggings", "rare", "Leatherworking", True, "Lesser Arcanum of Voracity"),
    ("Feet", "Black Dragonscale Boots", "rare", "Leatherworking", False, "Greater Agility"),
    ("Finger", "Tarnished Elven Ring", "rare", "Dire Maul · tribute", False, None),
    ("Finger", "Magni's Will", "rare", "Blackrock Depths · quest", True, None),
    ("Trinket", "Hand of Justice", "rare", "Blackrock Depths · trash", False, None),
    ("Trinket", "Blackhand's Breadth", "epic", "Upper Blackrock Spire · Drakkisath", True, None),
]
WEAPONS = [
    ("Main hand", "Dal'Rend's Sacred Charge", "rare", "Upper Blackrock Spire · Rend", True, "Crusader"),
    ("Off hand", "Dal'Rend's Tribal Guardian", "rare", "Upper Blackrock Spire · Rend", False, "Crusader"),
    ("Ranged", "Satyr's Bow", "rare", "Dire Maul · Zevrim Thornhoof", False, "Sniper Scope"),
]


def big_slot(slot, quality, picked=False):
    if not quality:
        return (
            f'<div title="{slot}" style="width: 37px; height: 37px; flex: none; box-sizing: border-box; '
            f'background: #151515; border: 1px solid #2c2c2c; opacity: 0.6"></div>'
        )
    ring = f"; box-shadow: 0 0 0 2px {ACCENT_HEX}" if picked else ""
    return (
        f'<a href="#" aria-label="{slot}" style="width: 37px; height: 37px; flex: none; box-sizing: border-box; '
        f"display: block; background: linear-gradient(180deg, #3b3f48, #1b1d22); "
        f'border: 1px solid {Q[quality]}{ring}"></a>'
    )


def enchant_slot(enchant):
    """The small slot: the enchant's icon; empty and dashed when the list names none; absent if the slot takes none."""
    if enchant is None:
        return '<span style="width: 18px; flex: none"></span>'
    if enchant == "":
        return (
            f'<span title="No enchant in this list" style="width: 18px; height: 18px; flex: none; box-sizing: '
            f'border-box; border: 1px dashed {CONTROL_LINE}"></span>'
        )
    return (
        f'<a href="#" aria-label="Enchant: {enchant}" title="{enchant}" style="width: 18px; height: 18px; flex: none; '
        f"box-sizing: border-box; display: block; background: linear-gradient(180deg, #4a4f5a, #22252b); "
        f'border: 1px solid {Q["uncommon"]}"></a>'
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


def doll_slot(slot, name, quality, source, owned, enchant, right=False, picked=False, w=250):
    parts = [big_slot(slot, quality, picked), enchant_slot(enchant), slot_text(name, quality, source, owned, enchant, right)]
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


def doll(picked=None, centre=None):
    def col(rows, right):
        return (
            '<div style="width: 250px; flex: none; display: flex; flex-direction: column; justify-content: '
            'space-between">'
            + "".join(doll_slot(*r, right=right, picked=(r[1] == picked)) for r in rows)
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
        + model(centre)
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
        + dropdown("Warrior · Fury", 140)
        + dropdown("Phase 1 · Dungeons", 190)
        + segmented(("Loadout", "What I wear"), "Loadout")
        + '<span style="flex: 1"></span>'
        + f'<span style="color: {DIM}">Score</span><span style="color: {TEXT}">482.0</span>'
        + f'<span style="color: {DIM}">· yours 371.5 (77%)</span>'
        + "</div>"
    )


# the loadout menu, open: each spec's loadouts; WoWSims' are read-only, a copy is yours to change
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


LOADOUT_MENU = (
    f'<div style="position: absolute; left: 160px; top: 100px; width: 300px; box-sizing: border-box; '
    f'padding: 6px 0; background: {PANEL}; border: 1px solid {CONTROL_LINE}; box-shadow: 0 6px 18px #000000">'
    + menu_head("Fury")
    + menu_row("Phase 1 · Dungeons", "WoWSims", True)
    + menu_row("Phase 2 · Onyxia", "WoWSims")
    + menu_row("My raid set", "yours")
    + menu_row("Pre-raid on a budget", "yours")
    + menu_head("Protection")
    + menu_row("Phase 1 · Dungeons", "WoWSims")
    + menu_row("Tank set", "yours")
    + menu_head("Equipment sets (the game's)")
    + menu_row("Fury DPS", "Fury scale")
    + menu_row("Tank", "Protection scale")
    + f'<div style="margin: 6px 0 0; padding: 8px 10px 2px; display: flex; flex-wrap: wrap; gap: 6px; '
    f'border-top: 1px solid {LINE}">'
    + button("New")
    + button("Copy")
    + button("Rename")
    + button("Delete")
    + button("Import")
    + button("Export")
    + button("Save as equipment set")
    + "</div>"
    + f'<div style="padding: 6px 10px 2px; font-size: 11px; line-height: 14px; color: {DIM}">WoWSims\' loadouts '
    "are read-only: Copy one to change it. In your own, click a slot and pick any item and enchant. Your "
    "equipment sets come from the game's Equipment Manager; Copy one to start a loadout from it.</div>"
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
        f'<span style="color: {TEXT}">7</span> of 17 owned · click a slot for every choice',
        "List: WoWSims preset, ranked by your Fury scale",
        h=DOLL_H,
    ),
)

ALTS = [
    ("Onyxia Tooth Pendant", "epic", "Onyxia's Lair · quest", "21.0", False, True),
    ("Mark of Fordring", "rare", "Eastern Plaguelands · quest", "19.6", False, False),
    ("Barbed Choker", "rare", "Lower Blackrock Spire · Wyrmthalak", "18.1", True, False),
    ("Imperial Jewel", "rare", "Blackrock Depths · Princess Moira", "15.3", False, False),
    ("Amulet of the Moon", "uncommon", "World drop", "11.2", False, False),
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


PICKER = (
    f'<div style="flex: none; height: 30px; box-sizing: border-box; display: flex; align-items: center; '
    f'justify-content: space-between; padding: 0 8px; border-bottom: 1px solid {LINE}">'
    f'<span style="font-weight: 600; color: {HEADING}">Neck · every choice</span>'
    f'<span style="font-size: 11px; color: {DIM}">by your Fury score</span></div>'
    + "".join(choice(i + 1, *a) for i, a in enumerate(ALTS))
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
        doll_tools() + doll(picked="Onyxia Tooth Pendant", centre=PICKER),
        f'<span style="color: {TEXT}">7</span> of 17 owned · click a slot for every choice',
        "List: WoWSims preset, ranked by your Fury scale",
        h=DOLL_H,
    ),
)

BOARDS["Loadouts.dc.html"] = (
    "Loadouts per spec: WoWSims' and yours (G11)",
    W,
    DOLL_H,
    '<div style="position: relative; flex: none">'
    + window(
        "Best in slot",
        doll_tools() + doll(),
        f'<span style="color: {TEXT}">7</span> of 17 owned · click a slot for every choice',
        "List: WoWSims preset, ranked by your Fury scale",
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


def game_tip(name, quality, kitted, w=300):
    """The game's own tooltip, sketched; its own lines are summarised, Kitted's lines are drawn exactly."""
    return (
        f'<div style="width: {w}px; flex: none; align-self: flex-start; box-sizing: border-box; padding: 8px 10px; '
        f'font-size: 12px; background: {TIP_BG}; border: 1px solid {TIP_EDGE}; border-radius: 4px">'
        f'<div style="font-size: 14px; line-height: 18px; color: {Q[quality]}">{name}</div>'
        f'<div style="margin: 4px 0 6px; padding: 6px 8px; line-height: 16px; color: {DIM}; '
        f'border: 1px dashed #3a3d50">The game\'s own lines: binding, slot, stats, effects, set, durability</div>'
        + kitted
        + "</div>"
    )


def kitted_head(scale):
    return tip_line(
        f'<span><span style="color: {ACCENT_HEX}">Kitted</span> · {scale}</span>', "", WHITE
    )


TIP_UPGRADE = game_tip(
    "Dal'Rend's Tribal Guardian",
    "rare",
    kitted_head("Fury")
    + tip_line("Score", "31.2", SOFT, WHITE)
    + tip_line(
        f'<span>Set Fury DPS: <span style="color: {Q["uncommon"]}">[Thrash Blade]</span></span>',
        "▲ +6.8 (28%)",
        SOFT,
        UP,
    )
    + tip_line("Completes Dal'Rend's Arms (2/2)", "+2.5", SOFT, UP)
    + tip_line("Set Tank (Protection)", "▼ −14.2", SOFT, DOWN)
    + tip_line("Best in slot for Fury", "Off hand #1", SOFT, HEADING)
    + tip_line("Upper Blackrock Spire · Warchief Rend Blackhand", "", DIM),
)

TIP_PROC = game_tip(
    "Hand of Justice",
    "rare",
    kitted_head("Fury")
    + tip_line("Score", "22.4", SOFT, WHITE)
    + tip_line("of which the extra attack, estimated", "4.1", SOFT, DIM)
    + tip_line(
        f'<span>Against <span style="color: {Q["rare"]}">[Blackhand\'s Breadth]</span></span>',
        "▲ +2.4",
        SOFT,
        UP,
    )
    + tip_line("Best in slot for Fury", "Trinket #1", SOFT, HEADING)
    + tip_line("Blackrock Depths · any trash · 0.1%", "", DIM),
)

TIP_WORSE = game_tip(
    "Lifeforce Dirk",
    "rare",
    kitted_head("Fury")
    + tip_line("Score", "12.9", SOFT, WHITE)
    + tip_line(
        f'<span>Against <span style="color: {Q["rare"]}">[Dal\'Rend\'s Sacred Charge]</span></span>',
        "▼ −22.8",
        SOFT,
        DOWN,
    )
    + tip_line("Breaks Dal'Rend's Arms (1/2)", "−2.5", SOFT, DOWN)
    + tip_line("Its healing effect is not scored", "", DIM),
)

TIP_OTHER_SET = game_tip(
    "Draconian Deflector",
    "epic",
    tip_line(f'<span><span style="color: {ACCENT_HEX}">Kitted</span> · your equipment sets</span>', "", WHITE)
    + tip_line(
        f'<span>Set Tank: <span style="color: {Q["epic"]}">[Skullflame Shield]</span></span>',
        "▲ +9.3",
        SOFT,
        UP,
    )
    + tip_line("Its Skullflame Shield is in your bank", "", DIM)
    + tip_line("Set Fury DPS: no shield in this set", "", DIM)
    + tip_line("Wearing now: Fury DPS. The Tank set counts anyway.", "", DIM),
)

BOARDS["Tooltip.dc.html"] = (
    "Tooltip lines: score, change, sets, proc, BiS (G1, G4, G5, G7, G12)",
    4 * 300 + 5 * 16,
    280,
    '<div style="display: flex; gap: 16px; padding: 16px">'
    + TIP_UPGRADE
    + TIP_PROC
    + TIP_WORSE
    + TIP_OTHER_SET
    + "</div>",
)


# --- Bags (G2) ------------------------------------------------------------------------------------------------------
def arrow():
    return (
        '<svg aria-label="An upgrade for Fury" role="img" width="14" height="16" viewBox="0 0 14 16" '
        'style="position: absolute; left: 2px; top: 2px">'
        f'<path d="M7 1 13 8H9.5V15H4.5V8H1Z" fill="{UP}" stroke="#0b2a10" stroke-width="1"></path></svg>'
    )


def slot(quality=None, up=False):
    edge = Q[quality] if quality and quality != "common" else "#3a3a3a"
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

BOARDS["Bags.dc.html"] = (
    "Upgrade arrows in the bags (G2, G12)",
    520,
    340,
    '<div style="display: flex; gap: 24px; padding: 16px">'
    '<div style="flex: none; padding: 8px; background: #1b1b1b; border: 1px solid #666666">'
    f'<div style="height: 20px; line-height: 20px; color: {HEADING}; font-size: 12px">Backpack</div>'
    '<div style="display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 4px">'
    + "".join(slot(q, u) for q, u in BAG)
    + "</div></div>"
    f'<div style="flex: 1; display: flex; flex-direction: column; gap: 8px; line-height: 16px; color: {SOFT}">'
    f'<div style="font-weight: 600; color: {HEADING}">The arrow</div>'
    "<div>The bag is the game's own. Kitted shows the arrow each bag button already has, on items that beat what "
    "you wear, or any of your equipment sets, each scored with its own scale.</div>"
    "<div>A tank piece shows the arrow while you wear your healing set, even with the Tank set in the bank.</div>"
    "<div>The same arrow in Baganator's bags, and on loot, vendor and auction rows where the game shows an item "
    "button.</div>"
    f'<div style="color: {DIM}">Rings, trinkets and weapons count both slots: an item is an upgrade if it beats '
    "the weaker of the two.</div>"
    "</div></div>",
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
    + dropdown("Off hand", 100)
    + dropdown("Against: Fury DPS", 170)
    + item("Thrash Blade", "uncommon")
    + f'<span style="color: {DIM}">→ trying</span>'
    + item("Dal'Rend's Tribal Guardian", "rare")
    + "</div>"
    + table(
        cell(0, "", DIM, grow=True)
        + cell(110, "Fury DPS", DIM, "right")
        + cell(110, "Trying", DIM, "right")
        + cell(90, "Change", DIM, "right"),
        [
            section("Stats"),
            cmp_row("Strength", "—", "+4", "+4", True),
            cmp_row("Agility", "+5", "—", "−5", False),
            cmp_row("Critical strike", "—", "1%", "+1%", True),
            cmp_row("Weapon damage per second", "47.2", "48.6", "+1.4", True),
            section("Set bonuses"),
            cmp_row("Dal'Rend's Arms (2/2): +50 attack power", "1/2", "2/2", "+2.5", True),
            section("Effects"),
            cmp_row("Thrash Blade: extra attack, estimated", "3.0", "—", "−3.0", False),
            section("Score, Fury"),
            cmp_row("Score", "24.4", "31.2", "▲ +6.8", True),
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
    + dropdown("Off hand", 100)
    + dropdown("Against: every set", 170)
    + f'<span style="color: {DIM}">→ trying</span>'
    + item("Dal'Rend's Tribal Guardian", "rare")
    + "</div>"
    + table(
        cell(130, "Equipment set", DIM)
        + cell(110, "Scored with", DIM)
        + cell(0, "It would replace", DIM, grow=True)
        + cell(110, "Change", DIM, "right"),
        [
            set_row("Fury DPS", "Fury", "Thrash Blade", "uncommon", "▲ +6.8", True),
            set_row("Fury, Onyxia", "Fury", "Dal'Rend's Tribal Guardian", "rare", "same item", None),
            set_row("Tank", "Protection", "Skullflame Shield", "epic", "▼ −14.2 · in your bank", False),
            set_row("Fishing", "no scale", "", "common", "not scored", None),
            "<div style=\"flex: 1\"></div>",
            f'<div style="flex: none; padding: 8px; line-height: 16px; color: {DIM}; border-top: 1px solid {LINE}">'
            "Sets are the game's own, from the Equipment Manager in the character window. Each is scored with the "
            "scale you give it: click Scored with to change it. Pick a set above for the stat by stat "
            "comparison.</div>",
        ],
    )
    + '<div style="display: flex; gap: 8px; flex: none; height: 24px; align-items: center">'
    + '<span style="flex: 1"></span>'
    + button("Put it in Fury DPS", "primary")
    + "</div>"
)

BOARDS["Sets.dc.html"] = (
    "Compare against your equipment sets (G12)",
    W,
    H,
    window("Compare", SETS, STATUS_L, STATUS_R),
)

BOARDS["Compare.dc.html"] = (
    "Compare before you equip, and the WoWSims export (G9, G10)",
    W,
    H,
    window("Compare", COMPARE, STATUS_L, STATUS_R),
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


SCALES = (
    '<div style="flex: 1; min-height: 0; display: flex; gap: 10px">'
    f'<div style="width: 200px; flex: none; display: flex; flex-direction: column; background: {PANEL}; '
    f'border: 1px solid {LINE}">'
    + scale_item("Fury", "Warrior · from WoWSims", True)
    + scale_item("Fury, my weights", "Warrior · yours")
    + scale_item("Arms", "Warrior · from WoWSims")
    + scale_item("Protection", "Warrior · from WoWSims")
    + scale_item("Tank set, imported", "Warrior · Pawn string")
    + '<span style="flex: 1"></span>'
    + '<div style="display: flex; gap: 6px; padding: 8px">'
    + button("New")
    + button("Import")
    + "</div></div>"
    + '<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 10px">'
    + '<div style="display: flex; gap: 8px; align-items: center; height: 24px; flex: none">'
    + f'<span style="flex: 1; font-weight: 600; color: {HEADING}">Fury</span>'
    + f'<label style="display: flex; align-items: center; gap: 6px; color: {SOFT}">'
    '<input type="checkbox" defaultChecked> Active for Fury</label>'
    + button("Export")
    + button("Reset")
    + "</div>"
    + table(
        cell(0, "Stat", DIM, grow=True) + cell(64, "Weight", DIM, "right") + cell(70, "", DIM),
        [
            weight("Strength", "1.00"),
            weight("Agility", "0.92"),
            weight("Attack power", "0.45"),
            weight("Hit", "14.20", True),
            weight("Critical strike", "12.60"),
            weight("Weapon skill (swords)", "4.80"),
            weight("Main hand damage per second", "6.10"),
            weight("Off hand damage per second", "3.40"),
            weight("Stamina", "0.10"),
            weight("Armor", "0.01"),
        ],
    )
    + "</div></div>"
)

BOARDS["Scales.dc.html"] = (
    "Scales: the weights, and yours (G3)",
    W,
    H,
    window("Scales", SCALES, STATUS_L, STATUS_R),
)

PAWN = '( Pawn: v1: "Tank set": Class=Warrior, Stamina=1, Armor=0.12, DefenseRating=1.4, Dodge=0.9, Parry=0.8 )'
IMPORT = (
    f'<div style="font-weight: 600; color: {HEADING}; flex: none">Import a scale</div>'
    f'<div style="color: {SOFT}; flex: none">Paste a Pawn scale string, or one exported from Kitted.</div>'
    f'<div style="height: 64px; flex: none; box-sizing: border-box; padding: 6px 8px; line-height: 16px; '
    f'color: {TEXT}; background: {BG}; border: 1px solid {ACCENT_HEX}; word-break: break-all">{PAWN}</div>'
    + table(
        cell(0, "Read", DIM, grow=True) + cell(80, "Weight", DIM, "right"),
        [
            f'<div style="height: 22px; {COLS}; border-top: 1px solid {LINE_SOFT}">'
            + cell(0, s, SOFT, grow=True)
            + cell(80, v, TEXT, "right")
            + "</div>"
            for s, v in [("Stamina", "1.00"), ("Armor", "0.12"), ("Defense", "1.40"), ("Dodge", "0.90"),
                         ("Parry", "0.80")]
        ],
    )
    + '<div style="display: flex; gap: 8px; flex: none; align-items: center">'
    + f'<span style="flex: 1; color: {DIM}">Named "Tank set", for Warrior. Stats Kitted does not know are '
    "listed and skipped.</span>"
    + button("Add scale", "primary")
    + button("Cancel")
    + "</div>"
)

BOARDS["Import.dc.html"] = (
    "Importing a Pawn string (G3)",
    W,
    H,
    window("Scales", IMPORT, STATUS_L, STATUS_R),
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
                "An item's score is each stat times its weight in your scale, added up.",
                "Your scale follows your talents: the tree with the most points. Pick another on the Scales tab.",
                "Weights come from WoWSims. Edit them, or paste a Pawn scale string under Import.",
            ],
        )
        + guide(
            "Loadouts",
            [
                "A loadout is a full set of gear and enchants for one spec. The model shows you wearing it.",
                "WoWSims' loadouts per spec and phase are read-only. Copy one, then click a slot to change it.",
            ],
        )
        + guide(
            "Equipment sets",
            [
                "An item is compared with each set from the game's Equipment Manager, scored with that set's scale, "
                "even a set whose items are in your bank.",
            ],
        )
        + guide(
            "Set bonuses",
            [
                "Kitted counts the pieces you wear, with the new item in its slot.",
                "A bonus it would complete adds to the score; one it would break takes away.",
            ],
        )
        + guide(
            "Procs and on-use effects",
            [
                "A proc that gives stats is valued as how often it is up, times those stats. Marked estimated.",
                "An on-use effect: its length over its cooldown, as if used whenever ready.",
                "Damage, healing and other effects are not scored. The tooltip says so.",
            ],
        )
        + guide(
            "For a real answer",
            [
                "Compare, then Copy for WoWSims, and paste on the WoWSims site to sim both sets.",
            ],
        )
        + guide(
            "Where the data comes from",
            [
                "Items, drop sources, sets and procs: the WoWSims Forever database, and the game's own data.",
                "Best-in-slot lists: WoWSims' presets, ranked by your scale. Drop chances are as WoWSims has them.",
            ],
        )
        + "</div>",
        STATUS_L,
        STATUS_R,
        h=DOLL_H,
    ),
)

LAYOUT = {
    "Main.dc.html": (0, 0),
    "Slot.dc.html": (920, 0),
    "Loadouts.dc.html": (1840, 0),
    "Tooltip.dc.html": (0, 760),
    "Bags.dc.html": (1360, 760),
    "Compare.dc.html": (0, 1140),
    "Scales.dc.html": (920, 1140),
    "Import.dc.html": (1840, 1140),
    "Sets.dc.html": (920, 1780),
    "Guide.dc.html": (0, 1780),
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
    "createdOnFiles": {"v": 1, "at": "2026-12-16T12:00:00Z"},
    "title": "Kitted: design",
    "launch": {"view": "canvas"},
    "pages": [],
    "boards": boards,
    "order": list(BOARDS),
    "notes": {
        "title": {"x": 0, "y": -300, "text": "Kitted", "kind": "title1", "maxW": 2680},
        "about": {
            "x": 2760,
            "y": 0,
            "w": 320,
            "text": "AME's look and components; Kitted's accent is green. Item names are links (quality colour, "
            "icon, tooltip, Shift-click). Items are real classic ones used as examples; scores and drop chances "
            "are illustrative.",
        },
    },
    "designSystems": [],
}
with open(os.path.join(OUT, "canvas.json"), "w", encoding="utf-8", newline="\n") as f:
    json.dump(index, f, separators=(",", ":"))
print("wrote", len(BOARDS), "boards to", os.path.normpath(OUT), "primary", PRIMARY)
