The **League of Loot Allocation**, or just **LOLA**, shows what the game's Need and Greed popups leave out: how the roll is actually going. Each item gets a card with live counts of who needs, who's greedy, who passed and who everyone is waiting for. It's made for WoW Forever and needs no other addon.

## On every roll

- **Live counts** for Need, Greed, Pass and Waiting. Hover over them to see the names.
- **It stays after you choose.** The card shrinks to one line, follows the roll to the end and then shows who won.
- **The item at a glance:** a full tooltip, whether it binds when picked up, and the time left.
- **Its market price**, if you have Azeroth Mercantile Exchange installed and the item can be traded.

## Main spec and off spec

When everyone in the group runs LOLA, Need becomes two buttons: **Main spec** and **Off spec**.

Main spec rolls Need straight away. Off spec waits to see what the others do. If someone wants the item for their main spec, you pass. If nobody does, LOLA rolls Need for you, against anyone else who chose off spec. You can change your mind while it waits.

If someone in the group doesn't have LOLA, you get the normal Need button, and the Off spec tooltip tells you who is missing it.

## Disenchanting

If the whole group runs LOLA, the leader can name a disenchanter with `/lola de`. Items that bind when picked up and are worth more as materials then get a Disenchant button in place of Greed. Those who clicked it roll for the materials, and `/lola de list` shows the disenchanter who is owed what.

At least one person in the group needs Azeroth Mercantile Exchange for this, because LOLA uses its prices.

## Getting started

Install it and join a group. The cards appear on the next group loot roll.

- Move the cards in the game's Edit Mode, where you can also make them stack upwards.
- `/lola off` brings back the game's own roll frames, and `/lola on` returns to LOLA.

## Good to know

- The game still decides every winner. LOLA only chooses when to send your roll.
- If someone picks main spec in the last two seconds, off-spec rolls may already have been sent, and they then count as equal.
- LOLA replaces the roll popups only. Master loot and the game's Loot Rolls window work as usual.
- LOLA is in beta, and disenchanting is its newest part. The addon is in English.

## Feedback and source code

Bug reports and ideas are welcome on GitHub: https://github.com/Evanion/wow-addons/issues

## License

GNU LGPL v3.0 or later. The bundled Inter font is under the SIL Open Font License.
