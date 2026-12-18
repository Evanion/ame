# WoW Forever addons

Addons for World of Warcraft: Forever, one folder each under `addons/`.

| Addon | What it does |
|---|---|
| [Azeroth Mercantile Exchange](addons/AzerothMercantileExchange) (AME) | Auction house prices over time, with charts, signals, crafting and a ledger |
| [Azeroth Department of Armaments](addons/AzerothDepartmentOfArmaments) (ADA) | Gear scores, best-in-slot lists and loot for raids |
| [Reagent Ordering and Supply Exchange](addons/ReagentOrderingAndSupplyExchange) (ROSE) | Keeps reagents and consumables stocked from vendors and the bank |
| [Nuisance and Offender Registry of Azeroth](addons/NuisanceAndOffenderRegistryOfAzeroth) (NORA) | An ignore list the whole guild shares, with notes |
| [League of Loot Allocation](addons/LeagueOfLootAllocation) (LOLA) | A clearer frame for group loot rolls |

## Development

Each addon is worked on from its own folder, with its own tests and settings (Lua 5.1, luacheck, busted, StyLua):

```bash
cd addons/ReagentOrderingAndSupplyExchange
bash scripts/fetch-libs.sh
luacheck . && busted && stylua --check .
```

- **In the game:** link the addon's folder into `World of Warcraft\_forever_\Interface\AddOns\` with a directory
  junction, then `/reload`.
- **A zip to share:** `bash tools/package.sh ReagentOrderingAndSupplyExchange 0.1.0` builds it in that
  addon's `dist/` folder.
- **CI** checks and packages the addons a pull request touches, and all of them when shared files change.
- **Releases:** see [RELEASING.md](RELEASING.md).

## Licence

Each addon carries its own licence files. Data folders and standalone libraries carry their own `LICENSE`.
