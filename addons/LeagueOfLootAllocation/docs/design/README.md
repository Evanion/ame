# Design

The boards are on the design canvas: https://claude.ai/artifact/DgfF9BWW95JpA6F3Sm4y5Z ("LOLA: design").
`canvas/` holds a copy of the canvas's files as last published from here; `scripts/design-boards.py` writes them, so
every board draws a roll card from the same pieces.

The rules are AME's: a UI change starts on the canvas and the code follows it; a board uses only what the game can
draw (flat fills, 1 px lines, square corners, the shipped fonts); colours and fonts come from `GroupLoot/UI/Tokens.lua` on
both sides; a surface is done when an in-game screenshot matches its board.

| Board | Stories |
|---|---|
| A roll, everyone runs LOLA | D1, D2, D4, D6 |
| Someone lacks LOLA; binds on pickup | D1, D7 |
| Off spec, held | D6 |
| After you chose, and the result | D3 |
| Hovering the counts | D2 |
| In Edit Mode | D5 |

The palette is AME's (dark flat content, bronze frame, gold headings) with no accent of its own: each card's accent
(the timer bar) is its item's quality colour, so a card never looks rarer than what is being rolled
on. The roll buttons all look alike, and none ever takes
the quality colour; the one you picked is a little lighter (`#2e323c`, white label). None is
made to stand out, so nothing nudges anyone towards Need. In the counts Need is green, Off spec teal `#4dd9c8`, Greed gold, Pass grey, everywhere.
