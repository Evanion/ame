"""The roll cards for group loot: their pieces and boards. design-boards.py writes them with the others.
The pieces are the ones LOLA's boards were drawn from; colours: the cards' own Tokens.lua."""

# colours: GroupLoot/UI/Tokens.lua
BG, PANEL, CONTROL = "#0f1014", "#15171c", "#1d2027"
LINE, CONTROL_LINE, FRAME = "#262930", "#3a3d44", "#5a4a2e"
TEXT, SOFT, DIM, OFF = "#e6e4df", "#cfcdc7", "#9a9fa8", "#6b6f78"
HEADING, HELD = "#ffd100", "#4dd9c8"
NEED, GREED, PASS = "#4dd973", "#ffd100", "#9a9fa8"
# where a drop came from: (border, strip background, strip text)
SOURCE = {"boss": ("#c9a227", "#2b2412", "#ffd100"), "rare": ("#aab0bc", "#23262d", "#d5dae3")}
SOURCE_LABEL = {"boss": "Boss", "rare": "Rare"}
Q = {1: "#ffffff", 2: "#1eff00", 3: "#3d9bff", 4: "#b866ff"}

CLASS = {"Anna": "#f48cba", "Bertil": "#c69b6d", "Cecilia": "#3fc7eb", "David": "#aad372", "Erik": "#ffffff"}


# AME's signal after the price: what to do with the item (colours: GroupLoot/UI/Tokens.lua, AME's own)
SIGNAL = {"sell": ("Sell", "#ffffff"), "vendor": ("Vendor", "#c8a272"), "disenchant": ("DE", "#b49cff")}


def signal(kind):
    label, ink = SIGNAL[kind]
    return f' <span style="margin-left: 6px; font-weight: 600; color: {ink}">{label}</span>'


def money(g=0, s=0, c=0):
    parts = []
    if g:
        parts.append(f'{g}<span style="color: #ffd100">g</span>')
    if s:
        parts.append(f'{s}<span style="color: #c7c7cf">s</span>')
    if c:
        parts.append(f'{c}<span style="color: #eda55f">c</span>')
    return " ".join(parts)


def icon(size, quality):
    return (
        f'<i style="flex: none; display: block; width: {size}px; height: {size}px; box-sizing: border-box; '
        f'background: #2a2e38; border: 1px solid {Q[quality]}"></i>'
    )


def counts(need, greed, passed, waiting, held=None):
    def one(label, n, color):
        return f'<span><span style="color: {color}">{label}</span> {n}</span>'

    items = [one("Need", need, NEED)]
    if held is not None:
        items.append(one("Off spec", held, HELD))
    items += [one("Greed", greed, GREED), one("Pass", passed, PASS), one("Waiting", waiting, TEXT)]
    return (
        f'<div style="display: flex; gap: 12px; height: 16px; font-size: 11px; line-height: 16px; color: {TEXT}; '
        f'white-space: nowrap">' + "".join(items) + "</div>"
    )


def button(label, kind="plain", quality=1):
    look = {
        "plain": f"background: {CONTROL}; border: 1px solid {CONTROL_LINE}; color: {SOFT}",
        "picked": "background: #2e323c; border: 1px solid #7d828c; color: #ffffff",
        "off": f"background: {PANEL}; border: 1px solid {LINE}; color: {OFF}",
    }[kind]
    disabled = " disabled" if kind == "off" else ""
    return f'<button{disabled} style="flex: 1; height: 24px; padding: 0; {look}">{label}</button>'


def bar(percent, quality):
    return (
        f'<div style="height: 3px; background: {CONTROL}"><div style="width: {percent}%; height: 3px; '
        f'background: {Q[quality]}"></div></div>'
    )


def source_strip(source):
    kind, who_ = source
    line, back, ink = SOURCE[kind]
    return (
        f'<div style="height: 18px; box-sizing: border-box; padding: 0 8px; display: flex; align-items: center; '
        f'gap: 6px; background: {back}; border-bottom: 1px solid {line}; font-size: 11px; line-height: 14px; '
        f'white-space: nowrap; overflow: hidden">'
        f'<span style="font-weight: 600; color: {ink}">{SOURCE_LABEL[kind]}</span>'
        f'<span style="color: {TEXT}; overflow: hidden; text-overflow: ellipsis">{who_}</span></div>'
    )


def card(name, quality, sub, time, percent, tally, buttons, status=None, count=None, source=None):
    edge = SOURCE[source[0]][0] if source else FRAME
    strip = source_strip(source) if source else ""
    stack = f' <span style="color: {TEXT}">×{count}</span>' if count else ""
    status_line = (
        f'<div style="height: 16px; font-size: 11px; line-height: 16px; color: {HELD}; white-space: nowrap">'
        f"{status}</div>"
        if status
        else ""
    )
    return (
        f'<div style="width: 320px; box-sizing: border-box; display: flex; flex-direction: column; '
        f'background: {PANEL}; border: 1px solid {edge}">'
        + strip
        + '<div style="padding: 8px; display: flex; flex-direction: column; gap: 6px">'
        '<div style="display: flex; gap: 8px; height: 32px">'
        + icon(32, quality)
        + '<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; justify-content: space-between">'
        f'<span style="font-size: 13px; line-height: 16px; font-weight: 600; color: {Q[quality]}; '
        f'white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{name}{stack}</span>'
        f'<span style="font-size: 11px; line-height: 14px; color: {DIM}; white-space: nowrap">{sub}</span>'
        "</div>"
        f'<span style="flex: none; font-size: 13px; line-height: 16px; color: {TEXT}">{time}</span>'
        "</div>"
        + tally
        + status_line
        + '<div style="display: flex; gap: 6px; height: 24px">'
        + "".join(button(label, kind, quality) for label, kind in buttons)
        + "</div></div>"
        + bar(percent, quality)
        + "</div>"
    )


def compact(name, quality, mine, time, percent, second, source=None):
    edge = SOURCE[source][0] if source else FRAME
    return (
        f'<div style="width: 320px; box-sizing: border-box; display: flex; flex-direction: column; '
        f'background: {PANEL}; border: 1px solid {edge}">'
        '<div style="padding: 6px 8px; display: flex; flex-direction: column; gap: 4px">'
        '<div style="display: flex; align-items: center; gap: 6px; height: 20px">'
        + icon(20, quality)
        + f'<span style="flex: 1; min-width: 0; font-size: 13px; line-height: 16px; font-weight: 600; '
        f'color: {Q[quality]}; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{name}</span>'
        f'<span style="flex: none; font-size: 11px; line-height: 16px; color: {DIM}; white-space: nowrap">{mine}</span>'
        f'<span style="flex: none; width: 30px; text-align: right; font-size: 13px; line-height: 16px; '
        f'color: {TEXT}">{time}</span>'
        "</div>"
        + second
        + "</div>"
        + bar(percent, quality)
        + "</div>"
    )


def who(name):
    return f'<span style="color: {CLASS[name]}">{name}</span>'


def tooltip(width, lines):
    rows = "".join(
        f'<div style="font-size: {size}px; line-height: 16px; color: {color}; white-space: nowrap">{text}</div>'
        for text, color, size in lines
    )
    return (
        f'<div style="width: {width}px; box-sizing: border-box; padding: 8px; display: flex; flex-direction: column; '
        f'gap: 2px; background: {BG}; border: 1px solid {CONTROL_LINE}">{rows}</div>'
    )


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
</style>
</helmet>
<div style="width: {w}px; height: {h}px; box-sizing: border-box; padding: 10px; display: flex; gap: 8px; font-family: Inter, system-ui, sans-serif; font-size: 12px; color: {TEXT}; background: {BG}">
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


def column(*parts, gap=8):
    return f'<div style="display: flex; flex-direction: column; gap: {gap}px">' + "".join(parts) + "</div>"


def de_counts(need, de, passed, waiting):
    def one(label, n, color):
        return f'<span><span style="color: {color}">{label}</span> {n}</span>'

    items = [one("Need", need, NEED), one("Disenchant", de, "#b49cff"), one("Pass", passed, PASS),
             one("Waiting", waiting, TEXT)]
    return (
        f'<div style="display: flex; gap: 12px; height: 16px; font-size: 11px; line-height: 16px; color: {TEXT}; '
        f'white-space: nowrap">' + "".join(items) + "</div>"
    )


def link(name, quality, count=None):
    times = f'{count}× ' if count else ""
    return (
        '<span style="display: inline-flex; align-items: center; gap: 4px; white-space: nowrap">'
        + icon(14, quality)
        + f'<span style="color: {TEXT}">{times}</span><span style="color: {Q[quality]}">{name}</span></span>'
    )


def owed(name, rows):
    lines = "".join(
        '<div style="display: flex; align-items: center; gap: 6px; height: 18px; font-size: 11px">'
        f'<i style="flex: none; width: 10px; height: 10px; box-sizing: border-box; background: {CONTROL}; '
        f'border: 1px solid {CONTROL_LINE}"></i>'
        + material
        + f'<span style="color: {DIM}; overflow: hidden; text-overflow: ellipsis; white-space: nowrap">from {source}</span>'
        "</div>"
        for material, source in rows
    )
    return (
        f'<div style="display: flex; flex-direction: column; gap: 2px; padding: 6px 8px; border-top: 1px solid {LINE}">'
        f'<div style="font-size: 12px; line-height: 16px; font-weight: 600">{who(name)}</div>{lines}</div>'
    )


def picker(rows):
    return (
        f'<div style="width: 320px; box-sizing: border-box; display: flex; flex-direction: column; '
        f'background: {PANEL}; border: 1px solid {FRAME}">'
        f'<div style="display: flex; align-items: center; height: 26px; padding: 0 8px; font-size: 12px; '
        f'font-weight: 600; color: {HEADING}"><span style="flex: 1">Disenchanter for group loot</span>'
        f'<span style="color: {DIM}">x</span></div>'
        + "".join(
            f'<div style="display: flex; align-items: center; height: 24px; padding: 0 8px; font-size: 12px; '
            f'border-top: 1px solid {LINE}; background: {"#2e323c" if picked else PANEL}">'
            f'<span style="flex: 1">{who(name)}</span>'
            f'<span style="color: {DIM}; font-size: 11px">Enchanting {skill}'
            f'{" · disenchants for the group" if picked else ""}</span></div>'
            for name, skill, picked in rows
        )
        + f'<div style="padding: 4px 8px 6px; font-size: 11px; line-height: 14px; color: {DIM}; '
        f'border-top: 1px solid {LINE}">Only the group leader can pick. Click the picked one to end it.</div>'
        + "</div>"
    )


def caption(text):
    return f'<div style="width: 320px; font-size: 11px; line-height: 14px; color: {DIM}">{text}</div>'


BOARDS = {}

MS_OS = [("Main spec", "plain"), ("Off spec", "plain"), ("Greed", "plain"), ("Pass", "plain")]

BOARDS["CardRoll.dc.html"] = (
    "Roll cards: a group loot roll, everyone has the cards (D1, D2, D4, D6)",
    340,
    125,
    card("Krol Blade", 4, "Market " + money(61, 20) + signal("sell"), "0:42", 70, counts(1, 1, 0, 3), MS_OS),
)

BOARDS["CardMissing.dc.html"] = (
    "Roll cards: someone has no cards, or turned them off (D1, D7)",
    340,
    221,
    column(
        card(
            "Drakestone of Shadow Wrath",
            3,
            "Binds when picked up",
            "0:51",
            85,
            counts(0, 0, 1, 4),
            [("Need", "plain"), ("Off spec", "off"), ("Greed", "plain"), ("Pass", "plain")],
        ),
        '<div style="margin-left: 86px">'
        + tooltip(
            234,
            [
                ("Off spec", HEADING, 12),
                ("Needs everyone in the group to run LOLA", TEXT, 11),
                ("with its roll cards turned on.", TEXT, 11),
                ("Without them: " + who("Bertil") + ", " + who("Erik"), DIM, 11),
            ],
        )
        + "</div>",
    ),
)

BOARDS["CardHeld.dc.html"] = (
    "Roll cards: Off spec, held (D6)",
    340,
    147,
    card(
        "Krol Blade",
        4,
        "Market " + money(61, 20),
        "0:27",
        45,
        counts(0, 1, 1, 1, held=2),
        [("Main spec", "plain"), ("Off spec", "picked"), ("Greed", "plain"), ("Pass", "plain")],
        status="Off spec held: you Need it if nobody rolls main spec",
    ),
)

BOARDS["CardAfter.dc.html"] = (
    "Roll cards: after you chose, and the result (D3)",
    340,
    139,
    column(
        compact("Silk Cloth ×4", 2, "You: Greed", "0:19", 32, counts(0, 3, 1, 1)),
        compact(
            "Krol Blade",
            4,
            "You: Off spec",
            "",
            0,
            f'<div style="height: 16px; font-size: 11px; line-height: 16px; color: {TEXT}; white-space: nowrap">'
            f'Won by {who("Cecilia")} <span style="color: {DIM}">with</span> '
            f'<span style="color: {NEED}">Need</span> 87</div>',
        ),
        gap=4,
    ),
)

BOARDS["CardNames.dc.html"] = (
    "Roll cards: hovering the counts (D2)",
    260,
    146,
    tooltip(
        240,
        [
            ("Krol Blade", Q[4], 12),
            (f'<span style="color: {NEED}">Need</span> ' + who("Anna"), TEXT, 11),
            (f'<span style="color: {HELD}">Off spec</span> ' + who("Cecilia") + ", " + who("David"), TEXT, 11),
            (f'<span style="color: {GREED}">Greed</span> ' + who("Bertil"), TEXT, 11),
            (f'<span style="color: {PASS}">Pass</span> <span style="color: {DIM}">nobody</span>', TEXT, 11),
            ("Waiting " + who("Erik"), TEXT, 11),
        ],
    ),
)

BOARDS["CardSource.dc.html"] = (
    "Roll cards: boss and rare drops stand out",
    340,
    347,
    column(
        card(
            "Dal'Rend's Tribal Guardian",
            3,
            "Binds when picked up" + signal("disenchant"),
            "2:41",
            89,
            counts(0, 2, 0, 3),
            MS_OS,
            source=("boss", "Warchief Rend Blackhand"),
        ),
        card(
            "Briarwood Reed",
            3,
            "Binds when picked up" + signal("vendor"),
            "0:52",
            87,
            counts(1, 0, 0, 4),
            MS_OS,
            source=("rare", "Jed Runewatcher"),
        ),
        compact("Dal'Rend's Tribal Guardian", 3, "You: Greed", "2:30", 83, counts(0, 3, 0, 2), source="boss"),
    ),
)

BOARDS["CardPicker.dc.html"] = (
    "Roll cards: the group leader names the disenchanter, /lola de (D9)",
    340,
    340,
    column(
        caption("The leader types /lola de. The list shows every member whose LOLA reported Enchanting:"),
        picker([("Anna", 300, False), ("David", 215, False)]),
        caption("A click on Anna names her. Everyone's chat: “LOLA: Anna disenchants for the group.”"),
        picker([("Anna", 300, True), ("David", 215, False)]),
    ),
)

BOARDS["CardDisenchant.dc.html"] = (
    "Roll cards: with a disenchanter: the roll, the result, what is owed (D10-D12)",
    340,
    430,
    column(
        card(
            "Dal'Rend's Tribal Guardian",
            3,
            "Binds when picked up" + signal("disenchant"),
            "2:41",
            89,
            de_counts(0, 2, 0, 3),
            [("Main spec", "plain"), ("Off spec", "plain"), ("Disenchant", "plain"), ("Pass", "plain")],
            source=("boss", "Warchief Rend Blackhand"),
        ),
        compact(
            "Dal'Rend's Tribal Guardian",
            3,
            "You: Disenchant",
            "",
            0,
            f'<div style="height: 16px; font-size: 11px; line-height: 16px; color: {TEXT}; white-space: nowrap">'
            f'To {who("Anna")} <span style="color: {DIM}">to disenchant, materials to</span> {who("Cecilia")} 874</div>',
            source="boss",
        ),
        f'<div style="width: 320px; box-sizing: border-box; display: flex; flex-direction: column; '
        f'background: {PANEL}; border: 1px solid {FRAME}">'
        f'<div style="display: flex; align-items: center; height: 26px; padding: 0 8px; font-size: 12px; '
        f'font-weight: 600; color: {HEADING}"><span style="flex: 1">Materials owed</span>'
        + '<span style="width: 60px; display: flex">' + button("Clear") + "</span></div>"
        + owed("Cecilia", [(link("Large Brilliant Shard", 3), "Dal'Rend's Tribal Guardian"),
                           (link("Illusion Dust", 1, 3), "Shadowcraft Tunic")])
        + owed("Bertil", [(link("Small Brilliant Shard", 3), "Brigam Girdle")])
        + owed("David", [(f'<span style="flex: none; color: {DIM}">not disenchanted yet:</span> '
                          + link("Tome of the Lost", 3), "The Beast")])
        + "</div>",
    ),
)

SAMPLE = [
    card("Sample item", 4, "Market " + money(12, 40), "0:45", 75, counts(1, 1, 0, 3), MS_OS),
    card("Sample item", 3, "Binds when picked up", "0:38", 63, counts(0, 2, 1, 2), MS_OS),
    card("Sample item", 2, "Market " + money(0, 85), "0:30", 50, counts(0, 0, 0, 5), MS_OS),
]
BOARDS["CardEditMode.dc.html"] = (
    "Roll cards: in Edit Mode, the game's selection box and settings (D5)",
    610,
    343,
    '<div style="position: relative; width: 320px; height: 323px; flex: none">'
    + column(*SAMPLE, gap=4)
    + '<div style="position: absolute; left: 0; top: 0; width: 320px; height: 323px; box-sizing: border-box; '
    'display: flex; align-items: center; justify-content: center; background: rgba(255, 209, 0, 0.22); '
    'border: 2px solid #ffd100"><span style="padding: 2px 8px; font-size: 14px; line-height: 20px; '
    'color: #ffffff; background: rgba(15, 16, 20, 0.8)">LOLA roll cards</span></div>'
    "</div>"
    + f'<div style="margin-left: 12px; width: 250px; height: 160px; box-sizing: border-box; padding: 12px; '
    f'display: flex; flex-direction: column; gap: 12px; background: #1a1a1a; border: 1px solid #7f7f7f">'
    f'<div style="font-size: 14px; line-height: 20px; color: {HEADING}; text-align: center">LOLA roll cards</div>'
    f'<label style="display: flex; align-items: center; gap: 8px; font-size: 12px; line-height: 20px; '
    f'color: {TEXT}"><input type="checkbox" checked style="margin: 0; width: 16px; height: 16px">Stack upwards</label>'
    f'<button style="height: 26px; background: #5c1210; border: 1px solid #a8322a; color: {HEADING}">'
    "Reset position</button>"
    f'<div style="font-size: 11px; line-height: 14px; color: {DIM}">This box is the game\'s own; LOLA only fills it.</div>'
    "</div>",
)


def said(text, color="#ffff00"):
    return f'<div style="line-height: 18px; color: {color}">{text}</div>'


def say(text):
    return said(f'<span style="color: {HEADING}">LOLA</span>: ' + text, WHITE)


WHITE = "#ffffff"
BOARDS["CardChat.dc.html"] = (
    "Roll cards in chat: /lola status, the disenchanter, the rolls for materials",
    620,
    330,
    f'<div style="flex: 1; display: flex; flex-direction: column; gap: 2px; padding: 8px 12px; font-size: 13px; '
    'background: rgba(0, 0, 0, 0.55)">'
    + caption("/lola status, with the cards on").replace("width: 320px; ", "")
    + say("version 0.1.0. Roll cards on: 3 of 4 others in your group have them too.")
    + caption("/lola status, with the cards off").replace("width: 320px; ", "margin-top: 8px; ")
    + say("version 0.1.0. Roll cards off: the game's own roll frames are used. /lola on turns them on.")
    + caption("/lola status, after an error").replace("width: 320px; ", "margin-top: 8px; ")
    + say("version 0.1.0. Roll cards stopped after an error: the game's own roll frames are back. /lola on starts the cards again.")
    + caption("The group leader names a disenchanter; then an item goes to be disenchanted").replace(
        "width: 320px; ", "margin-top: 8px; ")
    + say("Anna disenchants for the group.")
    + said("Cecilia rolls 874 (1-1000)")
    + said("Anna rolls 310 (1-1000)")
    + said("David rolls 55 (1-1000)")
    + caption("The rolls for materials are 1-1000, so they are never taken for main spec (1-100) or off spec "
              "(1-99).").replace("width: 320px; ", "margin-top: 8px; ")
    + "</div>",
)
