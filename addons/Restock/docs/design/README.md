# Design

The boards are on the design canvas: https://claude.ai/artifact/UM7RfPi9tFq5SuanbAMdjP ("Restock: design").
`canvas/` holds a copy of the canvas's files as last published from here.

The rules are AME's: a UI change starts on the canvas and the code follows it; a board uses only what the game can
draw (flat fills, 1 px lines, two-stop gradients, square corners, the shipped fonts, a round texture for the minimap
button and its badge); colours and fonts come from `Core/UI/Tokens.lua` on both sides; a surface is done when an
in-game screenshot matches its board.

| Board | Stories |
|---|---|
| The window | S1-S4, S9, S10 |
| Ask before buying | S6 |
| Minimap button and tooltip | S1, S9 |
| In your bags | S2 |
| Capital notice and chat reports | S5, S7, S8 |

The palette is AME's (dark flat content, warm chrome, gold headings) with one accent of Restock's own, teal `#4dd9c8`.
