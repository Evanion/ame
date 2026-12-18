# Nuisance and Offender Registry of Azeroth (NORA)

A World of Warcraft addon for WoW Forever (Interface 16001): a guild-wide ignore list.

- **Add a player with a note.** Every guild member running NORA ignores that player too, and can read why.
- **Blocked for everyone**: whispers, say, yell, emotes and channel chat hidden; group invites declined; trades and
  duels cancelled. Each kind has its own setting.
- **In a group with one**: you are told, and why. A setting (off by default) posts the note in party or raid chat, once.
- **Rights**: anyone in the guild adds. Removing an entry or editing its note: whoever added it, or an officer
  (the top two ranks; `NORA officers: 3` on a line of the guild information changes that).
- **Your own exception**: untick Ignore on a row to keep hearing that player. Nobody else sees that.
- **Leaving the guild** stops the list; the copy is kept and comes back if you rejoin.

Open it with `/nora`, the game's addon list, or the NORA tab in the Guild & Communities
window. Add from the window, a player's right-click menu, or `/nora add Name why`
(a two-word name goes in quotes: `/nora add "Two Names" why`). Import on the List tab puts players
from your own ignore list on the guild's, or from pasted lines of `Name, reason` (a CSV file, a spreadsheet,
a Discord post).

The list syncs between guild members over the guild's addon channel, the way Azeroth Mercantile Exchange's guild
sync does (same design, own prefix); it needs no other addon. Members who were offline catch up within about a
minute of logging in, removals included.

## Development

`docs/spec.md` is the spec (stories, the entry, rights, the sync messages, what is still to check in game); the
design boards are on the canvas linked from `docs/design/README.md`. A UI change starts on the canvas.

```
bash scripts/fetch-libs.sh
luacheck . && busted && stylua --check .
```

To test in game, link the folder into the client: a directory junction named `NuisanceAndOffenderRegistryOfAzeroth` in
`_forever_\Interface\AddOns` that points at this folder; `/reload` picks up edits. Syncing needs two guild members
online with the addon.

Commits are conventional commits (`commitlint.config.mjs`); changes go through pull requests, never straight to
`main`.

## Licence

LGPL-3.0-or-later (COPYING, COPYING.LESSER). Parts come from Azeroth Mercantile Exchange by the same author. The fonts
in `media/Fonts` (Inter, Marcellus) are under the SIL Open Font License; their licences are beside them.
