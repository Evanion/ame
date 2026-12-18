# League of Loot Allocation (LOLA)

A World of Warcraft addon for WoW Forever (Interface 16001): roll cards for group loot, gear scores and upgrades, and
loot council or rolls for raids.

- **Roll cards** (`GroupLoot/`): who rolled what and who is still to roll, main spec and off spec when the whole group
  has them, and disenchants shared out. They can be turned off, which gives the game's own roll frames back.
- **Gear**: scores on item tooltips, upgrade arrows, stat weights per spec (Pawn strings in and out), best-in-slot
  lists with where each item drops, and GearScore.
- **Raid loot**: a loot council with EP/GP, or soft reserves and MS/OS rolls, together with Gargul if the raid runs it.

`LeagueOfLootAllocation_Data` (LoadOnDemand, its own CurseForge project) holds the items, sources, sets and procs,
generated from the WoWSims "forever" database (MIT) and the game's data tables. Without it the roll cards, raid loot and
GearScore still work.

## Development

`docs/spec.md` is the spec of the gear and raid loot parts, `docs/group-loot.md` the roll cards';
`docs/design/README.md` links the design canvas. A UI change starts on the canvas.

```
bash scripts/fetch-libs.sh
luacheck . && busted && stylua --check .
```

- `GroupLoot/`: the roll cards, in their own table (`addon.GroupLoot`). Only they touch the game's roll frames.
- `Core/`: pure code, and the window's screens as layout data. `Game/`: what reads and hooks the game.
