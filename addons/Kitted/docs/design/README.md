# Design

The canvas is not made yet. Kitted uses AME's design and components: the same tokens, Kit, Layout and Widgets, and
AME's board rules (a UI change starts on the canvas; a board uses only what the game can draw; colours and fonts
come from `Core/UI/Tokens.lua` on both sides; a surface is done when an in-game screenshot matches its board).
Every item name is a link: quality colour, icon, tooltip, Shift-click.

| Board | Stories |
|---|---|
| Tooltip lines (score, change, set, proc, BiS) | G1, G4, G5, G7 |
| Upgrade arrow on bag items | G2 |
| Scales: editor and Pawn import | G3 |
| BiS window | G6 |
| Comparison view and the WoWSims export button | G9, G10 |
| Guide | G8 |
