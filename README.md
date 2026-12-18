# WoW Forever addons

Addons for World of Warcraft: Forever, one folder each under `addons/`.

| Addon | What it does |
|---|---|
| [Azeroth Mercantile Exchange](addons/AzerothMercantileExchange) (AME) | Auction house prices over time, with charts, signals, crafting and a ledger |
| [Kitted](addons/Kitted) | Gear scores, best-in-slot lists and loot for raids |
| [Restock](addons/Restock) | Keeps reagents and consumables stocked from vendors and the bank |
| [Blacklist](addons/Blacklist) | An ignore list the whole guild shares, with notes |
| [Dibs](addons/Dibs) | A clearer frame for group loot rolls |

## Development

Each addon is worked on from its own folder, with its own tests and settings (Lua 5.1, luacheck, busted, StyLua):

```bash
cd addons/Restock
bash scripts/fetch-libs.sh
luacheck . && busted && stylua --check .
```

- **In the game:** link the addon's folder into `World of Warcraft\_forever_\Interface\AddOns\` with a directory
  junction, then `/reload`.
- **A zip to share:** `bash tools/package.sh Restock 0.1.0` builds `addons/Restock/dist/Restock-0.1.0.zip`.
- **CI** checks and packages the addons a pull request touches, and all of them when shared files change.
- **Releases:** see [RELEASING.md](RELEASING.md).

## Licence

Each addon carries its own licence files. Data folders and standalone libraries carry their own `LICENSE`.
