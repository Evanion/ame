# LOLA: the spec

Status: **scaffold** (2026-12-16). Spec and plan approved by the user; nothing beyond the repository set-up is
built.

LOLA replaces Pawn (gear scores, upgrade arrows) and Fojji's BiS manager (best-in-slot lists per class and spec,
and where each item drops) on WoW Forever (Interface 16001). Research notes: `docs/research/`.

## 1. What the research found

### WoW Forever itself
- Official Blizzard "Classic+" (launched 2026-11-04, build 1.60.1, game type `camelot` in TOC macros). Level 60,
  pre-Molten Core start, **custom content**: new dungeons (Hall of Thanes, Drowned City, ...), new raids (Barrow
  Deeps, Hyjal Summit, Onyxia from Dec 9; more in spring and summer 2027), reworked talents, custom item IDs
  (25xxxx-28xxxx). Classic item data alone is not enough.
- Retail engine underneath: secret-value restrictions in combat, `TooltipDataProcessor`, retail bag frames.

### Data sources and whether we may use them

| Source | What it has | Licence | Use? |
|---|---|---|---|
| **wowsims/forever** `assets/database/db.json` (3.3 MB) | every item: stats, quality, phase, sources (drop / quest / crafted / vendor), set id, **proc data (ppm, chance, ICD)**; per-spec stat weights and preset BiS gear in the UI files | **MIT**, link back asked | **Yes: the base.** Convert to Lua with a script. (It merges AtlasLoot and Questie data, both GPL: a caveat to check.) |
| wowsims `tools/db2tool` / game DB2 tables (ItemSet, ItemSetSpell, SpellEffect, SpellAuraOptions, SpellProcsPerMinute) | set pieces and bonus spells, proc rates, aura stat values | game data | **Yes**, for set bonuses (wowsims has only set id/name). wago.tools blocked our fetches (403), so run db2tool against the CDN/local client. |
| AtlasLoot Forever (sliccer's fork, installed) | loot tables per instance/boss with drop %, Forever custom instances, `ItemSet.lua` (pieces + bonus spell ids), BiS "Phase 0" for 24 specs | **GPLv2** (data modules unlicensed) | Only if the data addon is GPLv2 too. Fallback / cross-check, not the base. |
| Fojji's BiS (FojjiCore_*) | BiS, journal | **All rights reserved**; its `AGENTS.md` asks AI tools not to use it as a reference | **No.** Not read, not copied. |
| Pawn 2.14 | 155 curated Forever scales (HawsJon), scale-string format | **CC BY-NC-ND** (no derivatives) | Re-implement the scale **string format** for import only; ship no Pawn code or scales. |
| GearQuestForever, Gearscore_Forever, ForeverDungeonJournal, AtlasBIStooltips | levelling picks, custom-dungeon loot | no licence = all rights reserved | No (ask the authors if wanted). |
| Wowhead / Icy Veins BiS guides | curated lists | scraping forbidden (Wowhead staff); ToS text not retrievable | Read and checked against, never copied or scraped. A list may cite a guide as its source, entered by hand. |

### What the client gives us at runtime (from Gethe/wow-ui-source `forever` + Wow.exe + installed addons)
- **Present**: `C_Item.GetItemInfo` (17th value = setID), `GetItemInfoInstant`, `GetItemStats` (ITEM_MOD_* keys),
  `GetItemSpell`, `GetDetailedItemLevelInfo`, `GetItemSetInfo` (name only), `C_TooltipInfo.*`,
  `TooltipDataProcessor.AddTooltipPostCall(Item)` (read the item from `data`, not `tooltip:GetItem()`),
  `C_Spell.GetSpellDescription`, `C_Container.*`, `C_Traits`.
- **Bags**: retail `ContainerFrameMixin`; every button has an unused `UpgradeIcon`. Hook `UpdateItems` with
  `hooksecurefunc` (as Pawn does) and only toggle our own icon. Baganator: LOLA registers through `Baganator.API` (as AME does), as an upgrade plugin
  (`RegisterUpgradePlugin`: Baganator draws the arrow, the player picks the source) and a corner widget for the score
  change; no LibDataBroker, which is for minimap and broker text, not bag buttons. Other bag addons are not
  covered at first.
- **Equipment Manager**: Forever's own character window (Blizzard_UIPanels_Game/Camelot/PaperDollFrame) has the
  Equipment Manager pane and uses `C_EquipmentSet` (GetEquipmentSetIDs, GetItemIDs, GetItemLocations,
  UseEquipmentSet). Pawn assumes Forever has none: check in game.
- **Absent**: classic talent-tab API, a built-in "is upgrade" API, the Encounter Journal UI (journal loot calls exist
  but are unreliable). So drop sources must ship in our data addon.
- **Spec**: no usable spec API. Detect by summing points per Legacy tree via `C_Traits` (as TalentsForeverBook
  does), with a manual override per character.

### What the data has (`scripts/build-data.py`, WoWSims forever at a pinned commit)

- **Items** (11 581, Forever's own included): slot, quality, level, stats, weapon damage and speed, set id, class
  and profession limits, sources, effects. **Sources**: drops (NPC, zone, dungeon or raid), quests, vendors,
  crafting, reputation, PvP. NPC, zone and faction names ship in English (no API names them); item, spell and quest
  names come from the game.
- **Effects**: procs (PPM, or chance and internal cooldown), on-use (cooldown), duration and the stats they give.
- **Enchants** (230): slot type and stats. **Set proc rates** for the set bonuses that proc.
- **Loadouts**: WoWSims' 48 gear sets with enchants.
- **Not in it**, so LOLA works around it:
  - drop chances: not shown (AtlasLoot has them, but under GPL);
  - set bonus effects: read from the set item's tooltip in game, and remembered per set;
  - loadouts for Restoration and Balance druids, Shadow priests, and Enhancement and Restoration shamans:
    none in WoWSims, so these specs start with an empty loadout to fill;
  - stat weights: read from WoWSims' spec presets (24 scales: most specs); none for Restoration druid, Feral
    cat, Mage, Holy and Protection paladins, Restoration shaman, Warlock. LOLA ships its own defaults for those
    (Core/Scales.lua), starting with Restoration druid.

## 2. Draft spec

**LOLA** (`/lola`). Two addons, built like AME:
- **LOLA**: scoring, tooltips, bag arrows, BiS window, Guide. LGPL like the siblings.
- **LeagueOfLootAllocation_Data** (LoadOnDemand, MIT-compatible data): items (id, slot, stats, set id, effects), sources
  (instance, boss, drop %, vendor, quest, craft), sets (pieces, threshold -> bonus), procs, default weights, BiS
  lists. **IDs only; names, icons and links come from the client at runtime** (every item name is a link).
  Generated by `scripts/build-data.py` from wowsims db.json + DB2; never hand-edited; fixes go in an
  `OVERRIDES` table (as AME's `CraftingData.OVERRIDES`).

### Stories

| ID | As a player I... | Done when |
|---|---|---|
| G1 | see how good an item is for my spec | the item tooltip shows a score per active scale and the change against what I wear (both rings/trinkets, 2H vs 1H+OH considered) |
| G2 | spot upgrades in my bags | a green arrow on bag items that beat my equipped gear for the active scale; also on loot, vendor and AH rows where the game shows an item button |
| G3 | use my own weights | each class/spec ships default weights (from wowsims); I can edit them, add scales, and import/export **Pawn strings** `( Pawn: v1: "Name": Stat=val, ... )` |
| G4 | have set bonuses counted | an item's score includes the set bonus it would complete or break, counting my equipped pieces (the item replacing the one in its slot) |
| G5 | have procs and on-use effects counted | where the data has a rate (PPM, chance + ICD) and the effect is a stat aura, the score adds uptime x stat value; the tooltip marks such a value "estimated", and says "not scored" for effects we cannot model (e.g. damage procs, healing, mechanics) |
| G6 | see my BiS loadout | the main tab is laid out like the game's character window: each slot shows the loadout's item (a link) with where it drops and whether I own it, and a small slot beside it holds the enchant; the centre is my character's model wearing the loadout (the game's model, every item tried on). Clicking a slot lists every choice for it, ranked by my score: only items I can use at my level, or could with a weapon skill I can still learn (said, with where to learn it); weapons are ranked as what fills both hands, a two-hander against each main hand + off hand pair; "What I wear" switches the slots to my gear |
| G11 | keep loadouts for each of my equipment sets | the main tab picks one of my equipment sets (the game's Equipment Manager); the set decides the spec and scale (Resto scores as Restoration, Bear as Feral (bear)). Each set has loadouts to aim for: WoWSims' per phase for its spec (read-only) and my own (New, Copy, Rename, Delete, Import, Export; in my own, picking a slot's item or enchant changes it). "My set" shows the set as it is, items in bags or bank included, against the loadout. The spec and scale are mine to pick, for each set and each talent group (Primary, Secondary): builds mix trees, so the points only make the first guess (a set: its name, e.g. Resto, Tank or Bear, Cat, since Forever's Equipment Manager cannot give a set a spec; a talent group: its tree with the most points, Feral as cat; one talent group can serve two sets, as bear and cat). A hybrid gets a scale of its own (built or imported), put on the group or set. Without sets the active talent group's pick is used. Any class and spec can be viewed |
| G12 | compare against my equipment sets | every set in the game's Equipment Manager is scored with the scale I give it (guessed from its name, changeable). A tooltip shows the change against each set the item fits; the bag and loot arrow shows when an item beats what I wear or any set, even a set whose items are in my bank (the game keeps each set's item IDs; LOLA remembers the full item, enchant included, when it last saw it). The Compare tab compares against a chosen set or every set. Loadouts can be copied from, or saved as, an equipment set |
| G13 | get a loadout without building one | each equipment set gets three loadouts built from its scale: **Raid BiS** (everything in the current phase), **Pre-raid BiS** (no raid drops), **Low effort** (quest rewards, 5-man dungeon drops, vendors such as the Booty Bay badge vendor, crafting). Only items I can use at my level, or could after training a weapon skill (said). A crafted item that binds on pickup is left out unless I have its profession. PvP rewards are left out unless I ask. Weapons fill both hands: a two-hander against the best main hand + off hand pair |
| G14 | know my GearScore and other players' when joining PuGs |  a GearScore-style number, spec-blind (item level, slot and quality), on another player's tooltip and inspect window, a total for my group or raid, and on my own gear (character window and LOLA's toolbar). LOLA's own formula from the published idea, never the GearScore addon's code. LOLA's spec scores still drive upgrades and BiS. Mine is always in reach (character window, LOLA's toolbar, a slash command to say it in chat); others' on their tooltip, in inspect and per group or raid member. Others' gear is read by inspecting (target, mouseover, group members; throttled and in range) and cached by player. Other addons get it too: a LibDataBroker feed with my GearScore (Titan Panel, ElvUI data texts, Bazooka...), and a public API, `LeagueOfLootAllocation.GearScore(unit or GUID)` -> score and colour, with a callback when one changes, so other addons can show it. On nameplates LOLA draws it itself, beside each read player's health bar, on Plater's nameplates or the game's (a setting). The numbers should match what PuGs see in GearScore (Forever), which has no public API (its functions are private, no licence): checked side by side in game, never copied. The score is GearScoreLite's formula (item level, quality and slot; hunters' ranged weapon counts more), written from its published description, so the numbers match GearScore (Forever)'s. Its colours are fixed, never personal: Classic's scale of 200 per colour (grey, white, green, blue, purple, orange), so a full set of raid epics is purple and "epic geared" means the same to everyone (a full set of level 60 rares is blue, of greens green). When another GearScore addon is installed (GearScore (Forever), TacoTip, GearScoreLite), LOLA shows no score of its own in tooltips, the character window or inspect, so no score is shown twice; its score still feeds the nameplates, the broker feed, the API and the group list. Decided 2026-12-16: both others and own, fixed colours, quiet beside another GearScore addon; built after the window |
| G7 | know where an item drops | the tooltip shows "BiS for <spec> (rank N)" and its source |
| G8 | read how it works | a Guide: scales and Pawn import, how sets and procs are valued and what is not, where the data comes from |
| G9 | see what changes before I equip an item | a comparison view (from the tooltip or the BiS window) shows the new item against what it would replace: each stat up or down, the score change, a set bonus it completes or breaks, procs and on-use effects marked "estimated"; both rings and both trinkets offered, a two-hander weighed against main hand + off hand |
| G10 | get a real sim of the change | a button copies my gear, with the new item swapped in, as a WoWSims import string to paste on the WoWSims site, which sims both setups. LOLA runs no combat sim itself |

Not planned: a combat sim inside the addon. It would need a rotation and formulas per class and spec (Forever
reworked every class's talents), would go stale with each balance patch, and cannot run long in game; WoWSims
already does it (G10).

### Scoring rules
- Score = sum(stat x weight) + socket/enchant values (later) + set delta + proc estimate.
- Proc estimate: uptime = 1 - e^(-rate x duration) (rate from PPM x weapon speed or chance x hit rate, capped by
  ICD); value = uptime x stat amount x weight. Use effects: duration / cooldown. Always shown as a separate line.
- Set delta = value of bonuses active with the item - without it, at the piece count it would produce.

### Decisions (the user's, 2026-12-16)
1. Name: **LOLA**, the League of Loot Allocation (2026-12-18). This part was Kitted, then ADA, until it was joined with
   LOLA's roll cards (`docs/group-loot.md`) under LOLA's name.
2. Data: wowsims/forever (MIT) + the game's DB2 tables. AtlasLoot (GPLv2) only to cross-check, never copied.
3. BiS lists: seeded from wowsims' preset gear per spec, ranked by our own score per phase; users can add lists
   that cite their source. Fojji's and Wowhead's lists are not copied.
4. Upgrade arrows: an item gets the arrow when it beats what I wear or any of my equipment sets, each scored
   with its own scale (changed 2026-12-16, G12: a tank piece is an upgrade while wearing the healing set).
6. Default weights: WoWSims' where it has them; LOLA's own for the rest. Restoration druid ships the
   user's "Resto Druid Forever P1" Pawn string (Core/Scales.lua).
5. UI: AME's design and components: its tokens (`Core/UI/Tokens.lua`), Kit, data-driven Layout and Widgets, copied
   from AME as NORA does (same author and licence), and AME's board conventions on the design canvas.

## 3. Plan (each step a PR, design board before any UI)

0. (done) Folder `Documents\projects\Kitted`, own repo, AME conventions (luacheck, busted, stylua, commitlint,
   `scripts/fetch-libs.sh`, CLAUDE.md, spec, design canvas, game junction).
1. (done, `feat/data-pipeline`) **Data pipeline**: verify the wowsims db.json licence and contents for Forever's custom items; `build-data.py` ->
   `LeagueOfLootAllocation_Data` (items, sources, sets via db2tool, procs, weights). Specs on the generator. Size check.
2. (in progress, `feat/core-scales`) **Core (pure, tested)**: stat parsing from `GetItemStats`, scale model, Pawn-string import/export, slot
   comparison, set counting, proc estimate.
3. **Design board**: tooltip lines, bag arrow, scale editor, BiS window, Guide.
4. **Tooltip + bag arrows** (TooltipDataProcessor, ContainerFrame hooks, Baganator plug-in), spec detection.
5. **Scale editor** and Pawn import.
6. **BiS window** with sources and ownership.
7. **Comparison view** (G9) and **equipment sets** (G12): sets scored per scale, items remembered from the bank.
8. **WoWSims export** (G10): first check WoWSims Forever's import format and whether it models Forever's talents.
9. **Guide**.
10. In-game probe: spec detection via C_Traits, tooltip in compare frames, combat secrets.
