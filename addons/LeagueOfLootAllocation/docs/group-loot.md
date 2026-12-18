# The roll cards for group loot: the spec

The roll cards were an addon of their own (Dibs, then LOLA) until they were joined with the gear and raid loot parts
(`docs/spec.md`) on 2026-12-18. Here "LOLA" means the cards: someone who has LOLA with the cards off does not count as
running it.

Status: **built, waiting for the test in a group** (2026-12-08). The in-game probe has run (see the end); the
frame, the counts and Main spec / Off spec are written and pass their specs, and have not yet run in a group.

LOLA replaces the game's loot roll popups (Need / Greed / Pass on group loot). Its frame shows who has rolled what
and who is still to roll, the item's market price when AME is installed, and, when the whole group runs LOLA, lets
you roll for main spec or off spec. The cards need nothing from the rest of the addon.

## Stories

IDs are stable: plans, commits and the design boards refer to them.

| ID | As a player I... | Done when |
|---|---|---|
| D1 | roll on an item in LOLA's frame instead of the game's | each item being rolled on gets a card, accented in the item's quality colour (the timer bar only); the roll buttons all look alike, and the one you picked is a little lighter: the item as a link (icon, quality colour, tooltip, Shift-click links it), a stack count, "Binds when picked up" when it does, the time left as a bar and a number, and the roll buttons; the game's own roll frames stay hidden |
| D2 | see how the roll is going | each card shows Need, Greed, Pass and Waiting as counts, live; hovering them lists the names |
| D3 | keep watching after I have chosen | the card shrinks to one line (item, my choice, the counts, the timer) and stays until the roll ends, then shows who won for a few seconds |
| D4 | see what the item is worth | with AME installed and the item not bind on pickup, the card shows AME's market price; otherwise that line is absent |
| D5 | put the frame where I want it | in the game's Edit Mode LOLA shows as a movable box like the game's own; its position is kept per Edit Mode layout; its settings box has "Stack upwards" and "Reset position" |
| D6 | roll main spec or off spec | when everyone in the group runs LOLA, Need is replaced by Main spec and Off spec; Off spec is held back and resolved by the rules below |
| D7 | understand why Off spec is unavailable | when someone lacks LOLA, Off spec is shown disabled and its tooltip names who is missing it |
| D8 | am never left without a roll | if LOLA fails to show a card, the game's own frame handles that roll; a held Off spec is always resolved before the timer runs out |

## Counts (`GroupLoot/Tally.lua`, pure)

A roll has a set of **eligible** players (the game's list for that roll; the connected group members when the game
gives none) and, per player, one state:

| State | Means | Counted as |
|---|---|---|
| need | rolled Need in the game (with LOLA: Main spec, or a resolved Off spec) | Need |
| greed | rolled Greed (or Disenchant, where the item offers it) | Greed |
| pass | passed | Pass |
| held | told the group "Off spec" through LOLA and has not rolled in the game yet | Off spec |
| none | nothing yet | Waiting |

- What the game reports always wins over what a LOLA message said: once the game shows a roll for a held player,
  they count under that roll.
- **Off spec** appears as a fifth count only while at least one player is held.
- The four (or five) counts always sum to the number of eligible players.
- A player who goes offline with no roll counts as Waiting until the game resolves them.

## Main spec / off spec

**Main spec** is a Need, rolled at once. **Off spec** is a promise to Need only if nobody needs it for main spec.
The game decides the winner as always: Need beats Greed, highest roll wins. LOLA only chooses *what* a held player
rolls and *when*.

### When Off spec is offered

Per roll, decided when it starts: every eligible player other than you is a **peer**: has said hello with the same
protocol number. If not: the button reads "Need" instead of "Main spec", and Off spec is disabled with the reason
("Missing LOLA: Anna, Bertil", or "Bertil runs a different version of LOLA").

### Resolving a held Off spec (`GroupLoot/Decide.lua`, pure)

`Decide.Held(others, timeLeft)` gives `"pass"`, `"need"` or `"wait"`, evaluated on every change and every half
second. A peer who said "Off spec" and whom the game then shows a Need for still counts as **held**, not need: that
Need is their Off spec resolving, and the held players roll against each other. Only a peer who says "Main spec"
afterwards counts as need.

1. Any other eligible player has **need** → **Pass**, at once. Main spec wins.
2. Otherwise, every other eligible player is greed, pass, held or offline → **Need**, once that has held for half
   a second (a peer's "Main spec after all" message may still be on its way). All held players reach this at the
   same moment and the game rolls between them.
3. Otherwise, time left is 2 seconds or less → **Need**.
4. Otherwise → wait.

While held you can change your mind: the card keeps Main spec, Greed and Pass available.

Known limit: someone who clicks Main spec in the last 2 seconds, after the held players have already rolled Need,
rolls against them as equals. The game offers no way to take a roll back.

Bind on pickup: where the game asks for a confirmation, a click on Main spec or Greed gets the game's own question
(the card keeps its buttons until the game has the roll, so cancelling the question leaves you free to choose
again). Clicking Off spec on such an item is the confirmation (the button's tooltip says so); LOLA answers the
game's question itself when the held roll resolves.

A held Off spec that passed shows "You: Off spec, passed to main spec" on the card.

If the game does not take a roll LOLA sent by itself within 2 seconds, LOLA hands the choice back (a line on the
card and a sound: "Nobody needs it for main spec: click Need now"), remembers that rolls need a click here
(`LOLA_DB.groupLoot.needsClick`), and from then on asks for that click 10 seconds before the end instead of rolling.

### Messages (`GroupLoot/Protocol.lua`, pure encode / decode)

Addon messages with the prefix `LeagueOfLoot`, to `RAID` in a raid, otherwise `PARTY` (`INSTANCE_CHAT` in an instance
group). Plain text, one line each:

| Message | Sent | Meaning |
|---|---|---|
| `H <protocol> <version>` | on entering the world in a group; when the group gains a member; in answer to someone else's hello, unless you said it in the last 5 seconds (always after a random 0.5-2 s) | "I run LOLA, and my cards are on". Protocol is an integer, 1 for now. A client whose cards are off says no hello and answers none; it still listens, and says hello when they come back on |
| `C <roll> <choice>` | when you choose or change your mind (not when a held roll resolves: that Need must not read as main spec) | choice: `M` main spec, `O` off spec (held), `G` greed, `P` pass |
| `S <roll> <choice> ...` | in answer to a hello, when you hold an Off spec | your held Off specs, so someone who reloaded or joined sees them |
| `B` | when your cards are switched off (`/lola off`) or stop after an error | "my cards are off": everyone forgets you as a peer until your next hello. If you were the disenchanter, nobody is |

- `<roll>` is the roll's key in the loot history: the third value of `START_LOOT_ROLL`, the same number as in the
  chat link `|HlootHistory:<key>|h` the server sends everyone. (The roll ID, 1, 2, 3..., is each client's own
  count.) A choice that arrives before the roll does is kept for it.
- Peers are forgotten when you leave the group. A different protocol number means "not a peer". A higher version
  seen prints one chat line per session that a newer LOLA exists.
- Messages only add information: rules 1 and 2 read the game's own roll data. A lost message delays a resolution
  to rule 3 (the timer), with one exception: if a peer's "Off spec" never arrived and their held roll resolves
  first, their Need looks like main spec and you pass. If the game refuses addon messages where you are, Off spec
  keeps working on the timer alone.

### Edge cases

| Case | What happens |
|---|---|
| A player without LOLA joins while a roll runs | that roll keeps its buttons; a held Off spec still resolves by the rules (their Need counts as main spec). New rolls get Need and a disabled Off spec |
| A peer disconnects mid-roll | they count as "offline" for rule 2: nobody waits for them |
| You reload or log back in mid-roll | the cards come back undecided (a held choice is not remembered), matched to the loot history by item; peers answer your hello with `S` |
| LOLA raises an error | the game's own roll frames come back, with the running rolls, until the cards are switched on again (`/lola on`, or the Settings tab) or the game is reloaded (D8). Switched on again, the cards read the running rolls afresh, undecided |
| You join the group mid-roll | you are not eligible for rolls that started before; nothing is shown for them |
| The timer is about to run out and data is missing | rule 3: Need at 2 seconds, unless rule 1 already said Pass |
| Master loot, or any roll the game does not ask you about | LOLA shows nothing; it only replaces the roll popups |
| The game's Loot Rolls window (`/loot`) | untouched: LOLA reads the same loot history and replaces only the roll popups |
| The loot history has an item without its name (the `/loot` window shows such rows) | the card takes the item from the roll itself (`GetLootRollItemLink`), never from the history; the history only supplies who rolled what |

## The disenchanter (D9-D12): built, not yet run in a group

From the user's request, 2026-12-08; a visible `/roll` is the user's choice, the points marked "default" are the
session's. Built except for noting which materials each disenchant gave (D12 lists the items instead).
Like Off spec, all of it needs every eligible player to run LOLA.

| ID | As a player I... | Done when |
|---|---|---|
| D9 | name the group's disenchanter | every client tells the group whether its character has Enchanting, and at what skill (in the hello). The group leader's `/lola de` opens a small list of the members who have it; clicking one names them, clicking them again ends it. Every client is told and prints one line; a new member learns it with the hello. Only the leader can name one (user, 2026-12-08: the addons report to the leader, who designates) |
| D10 | send an item nobody needs to the disenchanter | on a bind-on-pickup item whose materials are worth more than a vendor pays for the item, Greed is replaced by **Disenchant** (default: replaces, no fifth button). Clicking it passes in the game for everyone but the disenchanter, whose client rolls Greed, so the item goes to them unless someone rolls Need. The card counts Disenchant like Off spec, as its own count |
| D11 | get my share of the materials | when the disenchanter wins such an item, every client that clicked Disenchant does a `/roll 1-1000` (default: visible in chat, the disenchanter rolls too); every client records the rolls and the highest gets that item's materials. The card's result line names them |
| D12 | (as the disenchanter) know what to hand to whom | LOLA notes which materials each of those items gave when disenchanted, and a list (`/lola de list`) shows, per player, the materials owed, each as an item link, until ticked off or cleared |

**Is it worth disenchanting?** The user's rule: only when the materials are worth more than the item's vendor price.
AME keeps its disenchant rules private, so LOLA carries a copy of them (`GroupLoot/Disenchant.lua`, from AME's file of
the same name) and prices the expected materials through AME's public `GetWorth`: what selling them nets, as AME's
own DE signal counts them. (A `v1.GetDisenchantValue` in AME would replace the copy; proposal in the shared notes,
`dibs-ame-api-proposal.md`.) One member with AME is enough (user, 2026-12-08): the hello
says who has it (a flag after the version: `A` for AME, `E<skill>` for Enchanting, as in `H 1 0.2.0 A E300`), the
alphabetically first member with AME is the **price keeper**, and
their client sends the verdict for every bind-on-pickup roll. With no AME in the group, or no verdict, the card
keeps Greed.

Messages added: `E <name>` or `E -` (the disenchanter, from the leader; repeated in answer to a hello),
`V <roll> <1|0>` (the price keeper's verdict), and the choice letter `D` in `C`.

Rules:

- Disenchant is offered on a roll only when: a disenchanter is named and is eligible for that roll, everyone
  eligible is a peer, the item binds when picked up, and the verdict is 1. The verdict arrives a moment after the
  roll starts; a Greed clicked before it stands as a normal Greed.
- Each client that clicked Disenchant does one `/roll 1-1000` per item, in the order the items finished, 0.4 seconds
  apart. Every client gives a player's n-th `/roll 1-1000` to that player's n-th waiting item, so two items
  finishing together cannot mix. Only that range counts: a `/roll` (1-100) for anything else, typed or done by
  another addon, is never taken for a materials roll. The one overlap is a raid roll through Gargul whose button is
  set to 1-1000, done while an item still waits for your materials roll: it would count for that item. An item's rolls are collected until everyone who clicked Disenchant has one, or
  15 seconds. Highest wins; a tie goes to whoever of them rolled first. A lone Disenchant click needs no roll.
- The owed list lives on the disenchanter's client (`LOLA_DB.groupLoot.owed`), since only it sees the materials.

Still to verify in game: whether an addon may `/roll` (`RandomRoll`) without a click (if not, LOLA asks you to
type `/roll 1-1000`), and how to tie a disenchant's materials to the item (the item locked by the Disenchant cast, then
the loot that follows). Until the second is known, the owed list names the item whose materials are owed, not the
materials.

## AME's price (D4)

`OptionalDeps: AzerothMercantileExchange`, so AME loads first when present. The call is nil-safe:

```lua
local ame = AzerothMercantileExchange and AzerothMercantileExchange.API and AzerothMercantileExchange.API.v1
local price = ame and ame.IsReady() and ame.GetMarketPrice(link)
```

`GetMarketPrice` exists in AME's public API today (copper, or nil when AME has not seen the item); AME needs no
change. The line reads `Market 12g 40s`, or `Market 1g 5s for 5` for a stack, through LOLA's one money formatter
(`UI.Money`: each unit in its coin's colour, zero units left out). No line when the item binds on pickup, AME is
absent or not ready, or it has no price.

## Edit Mode (D5)

The game's Edit Mode only knows its own built-in systems, so LOLA embeds **LibEditMode** (p3lim; decided
2026-12-08): it draws the
same selection box and settings dialog as the game's frames and reports the position per layout. Its licence allows
shipping it unmodified inside an addon and nothing else, so it is fetched by `scripts/fetch-libs.sh` and the
packager, never committed or changed. Positions are saved in `LOLA_DB.groupLoot.layouts[layoutName]`.

While Edit Mode is open, LOLA shows three sample cards so there is something to move.

## What is verified

Checked against the client's own UI source (build 1.60.1.71309):

- `START_LOOT_ROLL`, `CANCEL_LOOT_ROLL`, `CANCEL_ALL_LOOT_ROLLS`, `CONFIRM_LOOT_ROLL`, `MAIN_SPEC_NEED_ROLL`,
  `GetLootRollItemInfo`, `GetLootRollItemLink`, `GetLootRollTimeLeft`, `GetActiveLootRollIDs`,
  `C_Loot.GetLootRollDuration` and `RollOnLoot(rollID, 0 pass / 1 need / 2 greed)` are what the game's own
  `GroupLootFrame` uses.
- `C_LootHistory.GetSortedInfoForDrop` returns, per drop, every eligible player with a state (need main spec, need
  off spec, greed, pass, no roll) and fires `LOOT_HISTORY_UPDATE_DROP` on changes: the source for D2.
- `C_ChatInfo.SendAddonMessage` returns a result code, including throttled and "addon message lockdown".
- LibEditMode lists Interface 16001 and this game type as supported.

What the probe run settled (Upper Blackrock Spire, a raid of 10, 15 rolls, 2026-12-08):

| Question | Answer |
|---|---|
| Does the loot history update while a roll runs? | Yes: `LOOT_HISTORY_UPDATE_DROP` fires for every player's choice, within the same instant as the chat line, for boss and trash drops alike. It lists every eligible player from the start |
| Which identifier matches a roll to its loot history drop? | `START_LOOT_ROLL` carries it as a third value, and the chat link carries the same number |
| Are addon messages delivered in a dungeon, in combat? | Yes, all 43 sent came back, to `RAID`. Not yet seen: during a boss fight, and between two clients |
| How long is a roll? | 60 seconds for trash drops, 180 for boss drops; it ends early once everyone has chosen |
| Does the game ask to confirm a bind-on-pickup roll? | Not for Greed (no `CONFIRM_LOOT_ROLL` in 15 rolls). Need was not tried |
| Does `RollOnLoot` work from a timer, with no click? | The probe's own record of it fell out of its log. No "action blocked" event fired, and the game's own key binding code calls `RollOnLoot` the same way, so LOLA assumes yes and checks every time (see "Bind on pickup" above for what happens when it does not) |

How the game's roll frames are hidden: its dispatcher calls `GroupLootContainer_AddRoll` for every roll, and there
is nothing to unregister. LOLA shrinks `GroupLootContainer` to nothing (scale 0.001, alpha 0) and touches no code
or table of the game's, so nothing is tainted and giving the rolls back is setting the scale to 1.

## Files

```
GroupLoot/Tally.lua        counts (pure)
GroupLoot/Decide.lua       resolving a held Off spec (pure)
GroupLoot/Protocol.lua     messages: encode, decode, the peer table (pure)
GroupLoot/Rolls.lua        the game glue: events, loot history, timers, RollOnLoot, the /lola commands
GroupLoot/Comm.lua         sending and receiving addon messages, the hello
GroupLoot/Log.lua          a short diary in LOLA_DB.groupLoot.log: what LOLA rolled by itself, and errors
GroupLoot/View.lua         what a card shows, worked out from a roll (pure)
GroupLoot/Materials.lua    the /roll for a disenchanted item's materials, and what the disenchanter owes
GroupLoot/Disenchant.lua   what a disenchant gives (pure; a copy of AME's)
GroupLoot/UI/Lists.lua     the enchanter picker and the owed list
GroupLoot/Money.lua        the one money formatter (pure)
GroupLoot/Price.lua        AME's market price, nil-safe
GroupLoot/UI/Tokens.lua    colours and fonts (shared with the design boards)
GroupLoot/UI/Card.lua      one roll card
GroupLoot/UI/Frame.lua     the stack of cards, Edit Mode
spec/grouploot/       busted specs for the pure files, with a stubbed game for Rolls
```

Checks: `luacheck . && busted && stylua --check .`, after `bash scripts/fetch-libs.sh`.
