# NORA: the spec

Status: **built, not yet run in game** (2026-12-12). The list, the sync and the blocking pass their specs; nothing
has been tried between two clients yet (see "To check in game").

NORA is a guild-wide ignore list. A guild member adds a player with a note saying why; every guild member
running NORA then ignores that player too, and can read the note. It is its own addon for WoW Forever
(Interface 16001) and needs no other addon. The sync is AME's guild sync design under its own prefix.

## Stories

IDs are stable: commits and the design boards refer to them.

| ID | As a guild member I... | Done when |
|---|---|---|
| B1 | add a player with a note | the window's add row, `/nora add Name note` (a two-word name in quotes), or the player's right-click menu puts them on the list; everyone online with NORA has the entry within seconds |
| B2 | see who is listed and why | the window lists each player with the note, who added them and when; a search box narrows it |
| B3 | am spared the listed players | their whispers, say, yell, emotes and channel chat are hidden; their group invites are declined; their trade and duel requests are cancelled; each kind has its own setting |
| B4 | have my group told when one joins it | when a listed player is in my party or raid, the note is posted in party or raid chat, once, by one NORA user, when I turn that setting on (off by default); otherwise only I get a chat line |
| B10 | open the list from the guild window | a NORA tab in the game's Guild & Communities window opens it |
| B11 | import my own ignore list | Import (or `/nora import`) shows who on the game's ignore list is not on the guild's yet; the ticked ones go on with one shared note |
| B12 | import a list from elsewhere | Import, Paste a list: lines of `Name, reason` pasted from a spreadsheet, a CSV file or Discord are read into the same tick list, each with its own note. An addon cannot open files or reach Discord, so the text is pasted. At most 200 players at a time |
| B5 | take a player off, or fix a note | the member who added the entry, or an officer, removes it or edits its note; it changes for everyone |
| B6 | catch up after being offline | within about a minute of logging in my list matches the guild's, removals included |
| B7 | keep talking to someone on the list | "Ignore" unticked on a row lifts the entry for me only; nobody else sees that |
| B8 | know when the list changes | a chat line when someone adds or removes a player (a setting) |
| B9 | leave the guild | the list stops applying at once; the copy is kept and comes back, then catches up, if I rejoin |

## Decisions (the user's, 2026-12-12)

- **Name**: NORA, the Nuisance and Offender Registry of Azeroth (`/nora`; saved data `NORA_DB`). It was called
  Blacklist until 2026-12-18, a name taken on CurseForge; the sync prefix `BLKLST` stayed.
- **Rights**: any member adds. Removing an entry or editing its note: the member who added it, or an officer.
- **Officers** are the top ranks of the guild: two by default (the guild master and the next rank). A line in the
  guild information text, which only officers can edit, changes it for everyone: `NORA officers: 3` (`Blacklist officers: 3` still counts).
- **Leaving the guild**: the list stops applying; the copy is kept, inactive, per guild. Entries a member added
  stay on the list after they leave.
- **Blocking** is NORA's own, not the game's ignore list (which is short and per character). Every kind
  (chat, group invites, trade and duels, my own group warning) is on by default.
- **In a group** with a listed player, the addon tells me why. A setting posts the note in party or raid chat too, so
  the rest of the group knows; off by default since 2026-12-18, as it names a player in front of others.
- **A tab in the game's Guild & Communities window** opens the list.
- **A personal opt-out** per entry, saved per account, never shared.

## An entry (`Core/List.lua`, pure)

| Field | Means |
|---|---|
| name | the player, as typed or as the game gave it; `Name-Realm` only for another realm |
| by, at | who added it, and when (server time) |
| note | why; one line, at most 100 bytes |
| t, who | when it last changed, and who changed it |
| del | set on a removed entry (a tombstone) |

- The list is keyed by the name in lower case. One entry per player.
- **Newest wins.** Of two versions of an entry, the one with the later `t` is kept; a tie is broken the same way
  on every client (by `who`, then removed over live, then the rest), so two clients never settle differently.
- **Removal is an entry too** (`del`), so a client that was offline cannot bring the player back with its old copy.
  Removed entries are kept 180 days. A client that has not synced for longer than that drops what it holds of
  other members' entries before it syncs, and is given the list afresh.
- Adding a player who was removed makes a new entry (new `by`, `at`, note).
- A time more than five minutes ahead of the server's is refused.
- Not allowed on the list: yourself, and an empty name.

## Rights (`List.Allowed`, checked twice)

- **In the window**: the buttons a member may not use are disabled, with the reason in the tooltip.
- **On arrival**: a change that comes straight from the member who made it, within five minutes of being made, is
  checked against the guild roster, and refused if they had no right to it.
- Copies passed on later (catch-up) are trusted, as AME trusts guild members' data: an addon message carries no
  proof of who wrote an entry first. This limit is explained in the Guide.

## Sync (`Core/Protocol.lua`, `Core/Sync.lua`, pure; `Core/Comm.lua` the game side)

AME's design (docs/plans/sync-v2.md in AME): everything goes to the guild channel under one prefix, so one send
reaches everyone; a client asks only for what differs; whoever holds it answers after a random moment and stays
quiet when another answered first; one message per 1.05 s. Entries are small, so one entry is one message and
there are no blocks.

Prefix `BLKLST`. Fields are separated by `|`; numbers are base 36.

| Message | Text | Means |
|---|---|---|
| entry | `1\|E\|<+ or ->\|<t>\|<at>\|<name>\|<who>\|<by>\|<note>` | one entry, live or removed |
| manifest | `1\|M\|<version>\|<16 sums>` | what I hold: a checksum per bucket (entries fall in 16 buckets by name) |
| index | `1\|I\|<bucket>\|<sum>\|<after>\|<upto>\|<key:t:check,...>` | "send me what is newer than this": my entries of one bucket, for the names after `after` up to `upto` |

- **A change** (add, remove, note) goes out as an entry at once.
- **A manifest** goes out 20 to 40 s after login, then every 10 minutes (skipped when someone just sent the
  same one), and on "Sync now".
- **Hearing a manifest** whose bucket differs from mine: I send my index of that bucket after 0 to 4 s, unless
  someone whose bucket equals mine did first.
- **Hearing an index**: I send each entry I hold that is newer than the index says, or missing from it, after
  0 to 3 s in random order, unless someone else sent it first. If the index holds something newer than mine, I
  send my own index of that bucket, which brings it to me.
- A lost message is repaired by the next manifest.

`spec/sync_spec.lua` runs a guild of clients over a channel that loses messages, and checks they end up equal.

## Blocking (`Core/Filter.lua`)

A player is **blocked for me** when my guild's list has a live entry for them, I have not opted out of it, and
they are not me.

| Kind | How | Setting |
|---|---|---|
| Chat | a chat filter on whisper, say, yell, emote, text emote and channel messages | "Hide their chat and whispers" |
| Group invites | `PARTY_INVITE_REQUEST`: decline, hide the popup, one chat line | "Decline their group invites" |
| Trade | `TRADE_REQUEST` (and `TRADE_SHOW`): cancel, hide the popup, one chat line | "Cancel their trades and duels" |
| Duels | `DUEL_REQUESTED`: cancel, hide the popup, one chat line | same |
| Group | `GROUP_ROSTER_UPDATE`: once per listed player per group, the note goes to party or raid chat: `[NORA] Name is on the blacklist of <Guild>: note (added by X, date)` | "Tell the group why, in party or raid chat" |
| Group warning | the same moment, with telling off (or when the post fails): one chat line for me only | "Warn me when I am grouped with one" |

Guild, officer, party, raid and instance chat are never hidden.

Only one member posts: each waits a random 0.5 to 3 s, and the first sends `1|W|<key>` on the group's addon channel
(same prefix) before posting; the others hear it and stay quiet. An entry I opted out of is not posted by me.

Limits of the client (explained in the Guide, not labelled in the window):

- In dungeons, raids and battlegrounds the game hides who is talking from addons, so chat is not filtered there.
- Chat bubbles over a character's head and mail are outside an addon's reach.
- A declined invite or cancelled trade can flash its popup for a moment.

## Saved data

`NORA_DB` (account): `settings`; `guilds[<guild>-<realm>] = { entries, seen }`; `optOut[<guild>-<realm>][key]`;
`window`.

## The window (boards on the design canvas, `docs/design/README.md`)

Tabs **List**, **Settings**, **Guide**. The list: search, the add row (name, note, Add), then one row per entry
(Ignore tick, player, note, added by, when, edit, remove), newest first. The status row: how many players, how
many guild members seen with NORA, "Sync now".

## To check in game

Nothing below is covered by the specs.

- Two clients in one guild: add, edit and remove arriving; catching up after login.
- The sender's name in `CHAT_MSG_ADDON` and in the guild roster (with or without a realm) matching.
- `DeclineGroup`, `CancelTrade`, `CancelDuel` and `StaticPopup_Hide` being allowed from an addon.
- The right-click menu entry (`Menu.ModifyMenu`).
- Posting to party and raid chat from an addon, and only one member posting.
- The tab in the Guild & Communities window.
- Reading the game's ignore list (`C_FriendList.GetNumIgnores`, `GetIgnoreName`), and how it spells names.
- Reading the guild information text, and the ranks from `GetGuildRosterInfo`.
