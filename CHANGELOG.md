# Changelog

## [0.6.0](https://github.com/Evanion/ame/compare/v0.6.0-beta.3...v0.6.0) (2026-12-06)


### Fixes

* a profession link clicked with AME open shows the game's window in front of AME ([b235359](https://github.com/Evanion/ame/commit/b23535986a979c2026c250449e1def982c2a932d))
* a search at the auction house looks in the category picked on the left ([c75d1e7](https://github.com/Evanion/ame/commit/c75d1e720f140ba6c9bf39190032344ca0ea7688))
* Craft next says what to fetch first when nothing in the queue can be crafted yet ([c9a99a9](https://github.com/Evanion/ame/commit/c9a99a9b44a471325ac1f3d49d9b9c952771d9d2))
* Filters at the auction house has no category list of its own, the sidebar is the category ([3c66cfc](https://github.com/Evanion/ame/commit/3c66cfc61bafd78f68f6332f14f0c6a312ac1fc3))
* what you open in AME's window loads in combat and in instances again ([2d4baff](https://github.com/Evanion/ame/commit/2d4baffc68f07df97b0f8b5a1c6d20c07b8bf186))

## [0.6.0-beta.3](https://github.com/Evanion/ame/compare/v0.6.0-beta.2...v0.6.0-beta.3) (2026-12-05)


### New

* /amedev sync says what recipes you share and whether they went out ([1b7e858](https://github.com/Evanion/ame/commit/1b7e858aff5d7a33bb4169e293842aa6d3bede71))
* Guild Crafters shows each crafter's cooldown on recipes that have one ([f9ef17c](https://github.com/Evanion/ame/commit/f9ef17cac296b3be0400b6bf7684cbbdd824033e))
* the Market's signal filter is one dropdown beside quality ([921f140](https://github.com/Evanion/ame/commit/921f1400569487c96183595f53657e9fa2d52f08))


### Fixes

* a profession link from chat opens in the game's window, not an empty AME one ([09dd5d0](https://github.com/Evanion/ame/commit/09dd5d032fded83a4a33fa5b329163687f229b8d))
* an error in Craft next is shown, and /amedev craft says what it sees ([96155ec](https://github.com/Evanion/ame/commit/96155ec5f83618fd299b7cb22beaf90a9a395e2e))
* Craft next, Create and Create all open the profession first when its window is closed ([0da12aa](https://github.com/Evanion/ame/commit/0da12aaea613673592f502fc087eac4288fee7ef))
* Create all makes what the recipe's row says is ready when the game gives no count ([77da50b](https://github.com/Evanion/ame/commit/77da50bcd9bc6dc5da520c57d7be3d10f86e4876))
* Guild Crafters names Skinning, Herbalism and Fishing ([9a7c7c1](https://github.com/Evanion/ame/commit/9a7c7c180fda9292a8f0c6e5a19f8817b1930647))
* Home's lists no longer spill over the cards under them while AME updates ([c0bad89](https://github.com/Evanion/ame/commit/c0bad8998b11f6b6b580fe94bc9f8ff60f0e08f8))
* sharing recipes no longer fails on a cooldown that ends on a fraction of a second ([fe845af](https://github.com/Evanion/ame/commit/fe845afeda679b2113b9fe1d98dd95548759cc60))
* sorting Crafting by Skill puts orange first, and sorted lists stop reshuffling ([102b0e4](https://github.com/Evanion/ame/commit/102b0e4e70cc8a89e1ad4f91d229552816cd95c1))
* the Craft queue shopping list follows the queue ([ed70076](https://github.com/Evanion/ame/commit/ed7007634b500aaa8345ab176d14d76c32b3b0bd))

## [0.6.0-beta.2](https://github.com/Evanion/ame/compare/v0.6.0-beta.1...v0.6.0-beta.2) (2026-12-02)


### New

* crafting profits and Leveling count your Professions Legacy Tree perks ([7cc091f](https://github.com/Evanion/ame/commit/7cc091f3252c66d3c7076c9286240f18f9f4e2a5))
* Guild Crafters opens by profession, and Guildmates asks players for their recipes ([012e160](https://github.com/Evanion/ame/commit/012e160bb823eab36dd87709ae53fa7f6d9fd86e))
* Record reads the professions AME hasn't, one a click, from Your professions and Home ([e4e332d](https://github.com/Evanion/ame/commit/e4e332d079f88e1b95ac6e7d1072e9d7ea63018f))


### Fixes

* Crafting and Leveling show your professions at the skill of the character you're on ([c4e7715](https://github.com/Evanion/ame/commit/c4e7715bbf4d40f62ed013e98f32d45798760e50))

## [0.6.0-beta.1](https://github.com/Evanion/ame/compare/v0.5.0-beta.1...v0.6.0-beta.1) (2026-12-02)


### New

* a shopping list at the auction house searches itself and buys from a bar you can't miss ([adc50d5](https://github.com/Evanion/ame/commit/adc50d5fde94f0ba3a4e92064d953d1b016863c6))
* AME learns which consumables each character uses up ([7156d9c](https://github.com/Evanion/ame/commit/7156d9cfee13b517ceefc881268bde772bc9dbee))
* AME's background work waits in dungeons, raids, battlegrounds and arenas ([d44fd82](https://github.com/Evanion/ame/commit/d44fd8244020a1e5203968870b93a947e60d535c))
* Auctions (was Screener) filters by required level, item level and usable by you ([205a094](https://github.com/Evanion/ame/commit/205a094a5e8ee56fb947d01c809f972291b68610))
* Baganator's AME: worth sort sorts the bank too ([8aa791a](https://github.com/Evanion/ame/commit/8aa791aea0f6af4a26b052f386d76509f955a2e9))
* Home suggests stocking up on the consumables you use while they're cheap ([e255dc7](https://github.com/Evanion/ame/commit/e255dc7af061ad15c66048a8cbbdc6d2b9036cd2))
* Home's gold line adapts to the history: hourly 1D and 2D, then 7D and 30D ([550c47f](https://github.com/Evanion/ame/commit/550c47ffbd3240ff42e82bf5dad58b779ea28e63))
* searches through Auctionator's classic auction house window are recorded too ([a9c1823](https://github.com/Evanion/ame/commit/a9c18231cf3945fe43b7d7e3ac071fa73734944a)), closes [#7](https://github.com/Evanion/ame/issues/7)
* the new window is the default; /ame old swaps to the previous one ([a7beead](https://github.com/Evanion/ame/commit/a7beead467f0e80ce78e894ffad35ac1939c6cf6))
* the title bar's scan button stands out, and after a scan says "Rescan in" ([15acda4](https://github.com/Evanion/ame/commit/15acda4e0a2e2b4de935c3e90e021058a4162806))
* watchlists ignore the filters; double-click the search box to clear everything ([e7c6a08](https://github.com/Evanion/ame/commit/e7c6a088135c98cead2b6f2c9746f69b451cb35d))


### Fixes

* a profession opened in combat no longer trips the game's blocked-action error ([7db3a3d](https://github.com/Evanion/ame/commit/7db3a3d90f87d2be5ee7cf2d26a95708e9f17989))
* a soulbound tool you have counts as yours ([a938412](https://github.com/Evanion/ame/commit/a938412eae9dd33fe3ac9bea20fdd1078eda9217))
* a table sized to its rows fits the last one at any UI scale ([5fb3bf3](https://github.com/Evanion/ame/commit/5fb3bf3a605ac171613693dde5430353b797aa5d))
* clear every luacheck warning so CI's lint gate can pass ([a0f7df5](https://github.com/Evanion/ame/commit/a0f7df5794a864bbae716d6c7bc7e2858789d465))
* closing the auction house mid-scan no longer breaks its window or blocks the scan button ([6a85eb7](https://github.com/Evanion/ame/commit/6a85eb7a7625a5cf58e5620887c5c482a88d6029))
* Create all opens a closed profession window first, as Create does ([c0e5de0](https://github.com/Evanion/ame/commit/c0e5de0a39868a9a2a02a148bead0f27f9531beb))
* Home's carry routes name the other auction house alone ("to the Goblin AH") ([a5a4c83](https://github.com/Evanion/ame/commit/a5a4c83ec0f33a3592ee4ca363463e883ef1071e))
* Home's craft suggestions skip a recipe on a cooldown until it's ready ([3d7216d](https://github.com/Evanion/ame/commit/3d7216d5fbc3d88589084bfe8d388acb6856030e))
* Missing here no longer reads like an hour-long wait ([f32e470](https://github.com/Evanion/ame/commit/f32e4707bba24d91a74cabbf9b15d146f715b839))
* reagent and material tables show every row without a scroll bar ([6f94d48](https://github.com/Evanion/ame/commit/6f94d48824ceeeb1c3c9b4eb5e0c76ee731fa268))
* sold auctions stay on the Auctions screen until their gold arrives by mail ([fdba829](https://github.com/Evanion/ame/commit/fdba8295fff9003ffc5150987d8722bad8d9670d))
* the Crafting tab shows when a recipe is on cooldown ([64cb665](https://github.com/Evanion/ame/commit/64cb665c1899d94ed56c3898f62585dd24b2e5b6))
* the game's AH window opens without border errors after a scan in AME's window ([9f0e237](https://github.com/Evanion/ame/commit/9f0e2370c6b0816c1a9891dbab83ed85f24c1d89))
* the Market overview's risers and fallers show only items that trade ([996229d](https://github.com/Evanion/ame/commit/996229dc96b33713c28f628e78f689575c82ee75))
* the Portfolio's status line says only what changes ([f4b4c21](https://github.com/Evanion/ame/commit/f4b4c21b8fe2d39184233315908f1d6f5eec2889))
* the recipe's reagent table shows every reagent, not one with a scroll bar ([ff2fb52](https://github.com/Evanion/ame/commit/ff2fb524257287ac10f6be399876ae453d86e7d5))
* watching an item stars its row in the new Market window at once ([06b5c65](https://github.com/Evanion/ame/commit/06b5c65b8eabb555f476e5ff7fa2d9ff0175b720))


### Faster

* item charts with a long history open faster, and reopen or refresh after a scan at once ([a328127](https://github.com/Evanion/ame/commit/a32812711351de0662a9918b9ca22e5a9cd1a99e))


### CI

* start the 0.6 line at 0.6.0-beta.1 ([1f8e06d](https://github.com/Evanion/ame/commit/1f8e06d090502254547781ef83314dfc84499e78))
