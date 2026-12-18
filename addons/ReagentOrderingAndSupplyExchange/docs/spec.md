# ROSE: the spec

ROSE is the Reagent Ordering and Supply Exchange. It was called Restock until 2026-12-18, a name in use on CurseForge.

Status: **built, waiting for its in-game check** (2026-12-08). Steps 1-7 are done and the checks pass; step 8 (S1-S10
confirmed in game) is open.

ROSE keeps a character's reagents and consumables stocked. You list the items and how many to carry; ROSE buys
them when you open a vendor that sells them, takes them out of the bank when you open it, and tells you what is
running low when you walk into a capital. It is its own addon for WoW Forever (Interface 16001) and needs no other
addon.

## Stories

IDs are stable: plans, commits and the design boards refer to them.

| ID | As a player I... | Done when |
|---|---|---|
| S1 | open ROSE from a minimap button (or `/rose`) | left-click toggles the window; right-click switches "buy without asking" on or off; the tooltip lists what is low |
| S2 | add an item to my list without typing an ID | dragging it from the bags onto the window, Shift-clicking it while the window is open, or picking it from "In your bags" adds it |
| S3 | set how many of it to carry, and when it counts as low | each row has Keep and Low at, edited in place |
| S4 | choose per item whether a vendor and the bank may fill it | each row has a Buy and a Bank tick |
| S5 | open a vendor and leave with full stock | whatever the vendor sells of my list is bought up to Keep, and chat says what was bought and for how much |
| S6 | would rather confirm a purchase first | with "Ask before buying" on, a small box beside the vendor lists the items and the total; one click buys |
| S7 | open the bank and leave with full stock | what the bank holds of my list moves to the bags up to Keep, and chat says what moved |
| S8 | get told in a capital what I am low on | on entering a capital with something under its Low at: one line on screen and in chat with the items as links, once per visit |
| S9 | see at a glance what is short | the list shows carried / Keep per row, low rows marked; the minimap button's tooltip lists them |
| S10 | remove an item, or pause it | a row's × removes it; unticking Buy and Bank leaves it as a reminder only |

## Stocking rules

All of this is pure Lua (`Core/Stock.lua`), covered by specs, and knows nothing of the game.

An entry: `{ id, keep, low, buy, bank }`. `have` is what the **bags** hold (the bank does not count: you cannot cast
from it).

- **Short**: `max(0, keep - have)`.
- **Low**: `have < low`. `low` starts at a quarter of `keep` (rounded up) and can be changed; `low = 0` never warns.
- **At a vendor** (`Stock.Purchases(entries, have, offers, money)`): for each offer the vendor sells for gold alone
  (no tokens or other currency) whose entry has `buy` on and is short:
  - the vendor sells in bundles of `stack` (Arcane Powder by 1, some goods by 5 or 20): buy the fewest bundles that
    reach Keep, so the bags may end slightly over it, never under;
  - a limited stock caps it at what the vendor has;
  - it buys in list order, and an item that the gold does not cover is bought as far as the gold goes (whole
    bundles), and the report says so;
  - each purchase is split into calls of at most the vendor's maximum stack per call;
  - an order is sent once. If the vendor does not deliver it, the report says so and nothing is bought again on a
    guess.
- **At the bank** (`Stock.Withdrawals(entries, have, bankSlots, freeSlots)`): for each entry with `bank` on that is
  short, take `min(short, in the bank)`, smallest bank stacks first (it tidies the bank), splitting the last stack
  when only part of it is needed. It stops when the bags are full and says so.
- **Bank before vendor, both in one city**: each fills only what is still short when its window opens, so the order
  you visit them in decides; nothing is bought twice.
- **In a capital** (`Stock.Low(entries, have)`): the entries that are low, lowest share of Keep first.

Not in this version: putting surplus back into the bank, the guild bank, account-wide lists, buying from the auction
house, mail.

## Surfaces

Designed on the canvas first (docs/design/README.md); the game follows the boards 1:1. Two known differences, to be
settled at the in-game check: the minimap button is LibDBIcon's own round button with ROSE's logo (the board draws a
glyph), and its tooltip is the game's tooltip frame with the board's lines in it. The ask-first box sits under the
merchant window. A list longer than 12 rows scrolls with the mouse wheel.

1. **The window** (S1-S4, S9, S10): title bar; the list (item link, carried / Keep, Keep, Low at, Buy, Bank, ×); an
   add row (drop target and "In your bags" picker); settings under it (Buy at vendors without asking, Take from the bank when it opens, Tell me in
   a capital when something is low, Minimap button); a status row with what a full restock would cost at the last vendor prices seen.
2. **The ask-first box** (S6): beside the merchant window: item links, how many, cost, the total, Buy.
3. **The capital notice** (S8): one line in the game's raid-warning position and the same in chat.
4. **The minimap button and its tooltip** (S1, S9), also a LibDataBroker source ("ROSE 2" when two are low).
5. **Chat reports** (S5, S7): "ROSE: bought 17 × [Arcane Powder] for 17s", "took 5 × [Major Mana Potion] from the
   bank".

Every item name is an item link: quality colour, icon, tooltip on hover, Shift-click links it in chat. Every amount
of money goes through one helper (`Kit.Money`).

## The client: what was checked

Probed in game on 2026-12-08 (build 1.60.1, Interface 16001) with a read-only probe, since removed; the rest is read
in AME, which runs on this client. Nothing here is assumed from retail or Classic documentation.

| Question | Answer | How it is known |
|---|---|---|
| Vendor's goods | `GetMerchantNumItems`, `GetMerchantItemID(i)`, `C_MerchantFrame.GetItemInfo(i)` (price, stackCount, numAvailable, hasExtendedCost), `GetMerchantItemMaxStack(i)`. There is no `GetMerchantItemInfo`. | probe |
| Item data at a vendor | the first time a vendor is opened in a session, items the client has not loaded have no name and a max stack of 1; a moment later they read right. ROSE reads the offers again (up to 6 times, 0.3 s apart) until they are loaded. | probe (two visits to the same vendor) |
| Buying | `BuyMerchantItem(index, units)`, at most the max stack per call | AME `Core/UI/VendorPanel.lua` |
| Many purchases at once | the vendor can refuse one of several calls sent together. ROSE sends one call and waits until the bags hold what it bought (up to 4 s) before the next. It never sends an order twice: the first build did, on a bag change that had nothing to do with the purchase, and bought double (seen in game 2026-12-08). What does not arrive is reported as missing. | in-game test; the refusal itself is another addon's note for this client |
| Bags | containers 0-4 and a reagent bag, 5; `C_Container` only (no global container functions, no `GetItemInfo`, no `GetItemCount`: `C_Item`) | probe |
| Bank | `BANKFRAME_OPENED` / `BANKFRAME_CLOSED`; the bank is `Enum.BagIndex.CharacterBankTab_1` to `_6` (containers 6-11; the first has 48 slots), readable as soon as the event fires | probe |
| Moving bank to bags | pick up the bank slot (`C_Container.PickupContainerItem`, or `SplitContainerItem` for part of a stack) and put it down on a bag slot | **to be confirmed in the first in-game test** |
| Resting | `IsResting()` answers a boolean here | probe |
| A capital | no API says "capital"; the player's map (`C_Map.GetBestMapForUnit("player")`) is compared with the capitals' map IDs. Orgrimmar is 1454: the Classic IDs, so 1453 Stormwind, 1455 Ironforge, 1456 Thunder Bluff, 1457 Darnassus, 1458 Undercity. `ZONE_CHANGED_NEW_AREA` fires on entering with the new map in place. | probe (Orgrimmar); **the other five are the Classic IDs, not visited** |

## Data

- `ROSE_CharDB` (per character): `{ version = 1, items = { { id, keep, low, buy, bank }, ... } }` in list order.
- `ROSE_DB` (account): `{ version = 1, settings = { autoBuy = true, autoBank = true, warnCapital = true, minimap = { hide = false } },
  prices = { [itemID] = copper per unit, as last seen at a vendor } }`.

## How it is built

```
ReagentOrderingAndSupplyExchange.toc
Core/Locale.lua        L["text"] with the English text as the key
Core/Stock.lua         pure: Short, IsLow, Low, Purchases, Withdrawals, Cost
Core/Init.lua          the namespace, saved variables and their defaults, events, chat output
Core/List.lua          every change to the list and the settings
Core/Items.lua         an item's name, link, icon and stack size
Core/Bags.lua          what the bags and the open bank hold, slot by slot
Core/Report.lua        the chat lines
Core/Merchant.lua      MERCHANT_SHOW: offers -> Stock.Purchases -> paced BuyMerchantItem -> report
Core/Bank.lua          BANKFRAME_OPENED: slots -> Stock.Withdrawals -> paced moves -> report
Core/Capital.lua       zone changes: in a capital and something low -> the notice, once per visit
Core/UI/Tokens.lua     colours and fonts: the one source for the boards and the game
Core/UI/Kit.lua        colour, text, box, line, and Kit.Money
Core/UI/Layout.lua     layouts as data: { id, type, props, meta, children } drawn by registered widgets
Core/UI/Widgets.lua    text, button, check, input, itemlink, dropzone, box, listrow, titlebar, statusbar
Core/UI/Window.lua     the window's layout tree and its actions; /rose
Core/UI/Picker.lua     "In your bags"
Core/UI/BuyBox.lua     the ask-first box
Core/UI/Launcher.lua   LibDataBroker source and LibDBIcon minimap button
spec/                  busted: the stocking rules; the vendor, the bank, the capital notice, the layouts and the
                       saved data against a stand-in for the game (spec/helpers/game.lua)
docs/spec.md, docs/design/ (README, a copy of the canvas's boards)
scripts/fetch-libs.sh
.luacheckrc, .stylua.toml, .busted, .pkgmeta, README.md, COPYING, COPYING.LESSER (LGPL-3.0-or-later)
```

Taken from AME (same author, same licence): `Core/UI/Layout.lua` (whole, with padX / padY added), `Core/UI/Tokens.lua`
and `Core/UI/Kit.lua` cut down (one accent, no themes), the money formatter, the launcher's shape, the vendor's offer
reading and call splitting (`Core/UI/VendorPanel.lua`), the bank container list (`Core/Trading.lua`), the fonts
(Inter and Marcellus, SIL OFL), the idea of the spec stand-in, `scripts/fetch-libs.sh`, and the lint, format and test
configuration. Nothing is loaded from AME at run time.

Checks, as in AME: `bash scripts/fetch-libs.sh`, then `luacheck . && busted && stylua --check .`. Commits are
conventional commits. Nothing is pushed or published without the owner's word.

## Steps

1. **Probe**: done; the table above has its answers.
2. **Design**: the boards for the five surfaces; go-ahead on them and on the rules above.
3. `Core/Stock.lua` and its specs.
4. Tokens, Kit, Layout, Widgets; the window from its board; the launcher.
5. Merchant, then the ask-first box.
6. Bank.
7. Capital notice.
8. README (done); the probe is removed (done); in-game check of S1-S10 through the junction (**open**).
