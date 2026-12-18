# Azeroth Department of Armaments (ADA)

A World of Warcraft addon for WoW Forever (Interface 16001): gear scores, upgrade arrows and best-in-slot lists.

- **Scores** on item tooltips for your spec, and the change against what you wear.
- **Upgrade arrows** on bag items that beat your gear.
- **Stat weights** per spec, editable, with Pawn scale strings imported and exported.
- **Set bonuses** counted from the pieces you wear; **procs** valued by estimated uptime where the data allows.
- **Best-in-slot lists** per spec and phase, with where each item drops.

`AzerothDepartmentOfArmaments_Data` (LoadOnDemand) holds the items, sources, sets and procs, generated from the WoWSims "forever" database
(MIT) and the game's data tables.

## Development

`docs/spec.md` is the spec and plan; `docs/design/README.md` links the design canvas. A UI change starts on the
canvas.

```
bash scripts/fetch-libs.sh
luacheck . && busted && stylua --check .
```
