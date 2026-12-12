# Design

The boards are on the design canvas: https://claude.ai/artifact/McLpoX2cZyP9Y9iHRiLJ4B ("Blacklist: design").
`canvas/` holds a copy of the canvas's files as last published from here; `scripts/design-boards.py` writes them
(`wsl python3 scripts/design-boards.py`), so every board draws the window from the same pieces.

The rules are AME's: a UI change starts on the canvas and the code follows it; a board uses only what the game can
draw (flat fills, 1 px lines, two-stop gradients, square corners, the shipped fonts); colours and fonts come from
`Core/UI/Tokens.lua` on both sides; a surface is done when an in-game screenshot matches its board.

| Board | Stories |
|---|---|
| The list | B1, B2, B7 |
| Editing a note; entries you may not change | B5 |
| Settings | B3, B4, B8 |
| Guide | all, and the limits of the game |
| Outside a guild | B9 |
| Chat lines and the right-click menu | B1, B3, B4, B8 |
| The tab in Guild & Communities | B10 |

The palette is AME's (dark flat content, warm chrome, gold headings) with one accent of Blacklist's own, red
`#e0584a`. Player names are plain text: the game does not tell an addon the class of a player who is not nearby.
Limits of the game are explained in the Guide tab, never as labels in the window.
