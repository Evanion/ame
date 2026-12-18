# Reagent Ordering and Supply Exchange (ROSE)

A World of Warcraft addon for WoW Forever (Interface 16001) that keeps a character's reagents and consumables
stocked.

- **A list per character**: the items to carry, how many (Keep), and when it counts as low (Low at).
- **At a vendor** that sells something on the list: bought up to Keep, in the vendor's stacks, as far as your gold
  goes. By itself, or after one click when "Buy at vendors without asking" is off.
- **At the bank**: what it holds of the list moves to your bags up to Keep.
- **In a capital**: one line on screen and in chat with what is low, once per visit.

Open it with the minimap button or `/rose`. Add an item by dropping it on the window, Shift-clicking it while the
window is open, picking it from "In your bags", or `/rose [item link]`. Right-click the minimap button to switch
buying without asking on or off.

Only what is in your bags counts as carried. Not in this version: putting surplus back in the bank, the guild bank,
account-wide lists.

## Development

`docs/spec.md` is the spec (stories, stocking rules, what was checked on this client); the design boards are on the
canvas linked from `docs/design/README.md`. A UI change starts on the canvas.

```
bash scripts/fetch-libs.sh
luacheck . && busted && stylua --check .
```

To test in game, link the folder into the client: a directory junction named `ReagentOrderingAndSupplyExchange` in
`_forever_\Interface\AddOns` that points at this folder; `/reload` picks up edits.

Commits are conventional commits.

## Licence

LGPL-3.0-or-later (COPYING, COPYING.LESSER). Parts come from Azeroth Mercantile Exchange by the same author. The fonts
in `media/Fonts` (Inter, Marcellus) are under the SIL Open Font License; their licences are beside them.
