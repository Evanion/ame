# AtlasLoot Forever research

Base: C:\Games\World of Warcraft\_forever_\Interface\AddOns\ (abbrev AO\)

## 1. Licences
- AtlasLootClassic: AO\AtlasLootClassic\LICENSE = GNU GPL v2 (June 1991). Upstream github.com/Hoizame/AtlasLootClassic master LICENSE is also GPLv2 (fetched). No per-file headers or README in the installed copy.
- The installed copy is a FORK: "AtlasLoot Forever", Author: sliccer, Version v1.7.0 (core) / "Forever 1.60.1" (modules); X-Curse-Project-ID 1422985. It carries the upstream GPLv2 LICENSE file; the TOCs do not state a licence. Treat the fork's changes (Forever data) as GPLv2-derived.
- Data modules (_Data, _DungeonsAndRaids, _BiS, _Crafting, _Factions, _PvP, _Collections): no LICENSE files, no licence in TOC. They are plugins of the GPL core, so assume GPLv2 (same repo upstream for the Classic parts).
- AtlasBIStooltips: no LICENSE/README; TOC has no Author line; Lua headers only ASCII "AtlasLootTBC" banner and "PROJECT: AtlasBiS Integration Module". Bundles LibExtraTip (LGPL 2.1+), LibStub, AceAddon. Same author tag (global `sliccNote`, SavedVariables slcDB) as the Forever fork. => unlicensed in practice = all rights reserved by default; no explicit grant.
- Legal read: item IDs / boss->item facts are facts, but the curated tables are GPLv2 creative arrangement. If we copy or mechanically convert AtlasLoot files, our result is a derivative and must be GPLv2 (source offered, notices kept). Safe route: ship our addon GPLv2-compatible, or regenerate data from independent sources (game API, wowhead/DB dumps, own BiS curation). BiS lists (sliccer, no licence) and Forever custom data (author sliccer, covered only by the GPL of the fork) are the riskiest to copy; ask the author or recreate. Not legal advice.

## 2. Data format
Loot modules call `AtlasLoot.ItemDB:Add(addonname, 1, VERSION)` then `data["InstanceKey"] = { ... }`.
Per instance: name, MapID, InstanceID, AtlasMapFile, ContentType (DUNGEON/RAID20/RAID40/Forever*), LoadDifficulty, items = list of boss tables; per boss: name, npcID, Level, DisplayIDs, AtlasMapBossID, and `[DIFF] = { {slot,itemID}, ... }`. Difficulties: NORMAL, 20RAID, 40RAID, Alliance/Horde. No heroic in the Classic data; TBC data has Normal/Heroic in places (BiS module declares both).
Excerpt (AO\AtlasLootClassic_DungeonsAndRaids\data.lua ~line 380 area, MoltenCore):
```
data["MoltenCore"] = { MapID = 2717, InstanceID = 409, ContentType = RAID40_CONTENT, LoadDifficulty = RAID40_DIFF,
  items = { { name = AL["Lucifron"], npcID = 12118, [NORMAL_DIFF] = {
      { 1, 16800 }, -- Arcanist Boots
      { 16, 18870 }, -- Helm of the Lifegiver
```
Slot numbers are the display grid positions (not equipment slots); 0-entries are headers.
Drop chances: separate file AO\AtlasLootClassic_DungeonsAndRaids\droprate.lua, `[npcID_or_tableID] = { [itemID] = percent }` e.g. `[639] = { [2874] = 56.07, [5191] = 15.7 }`; ~2148 entries (classic-era, from crowd data). Not per difficulty.
Phases/content tiers: AO\AtlasLootClassic\Data\ContentPhase.lua `PHASE_ITEMS[itemID] = phase` (Classic phases 1-6, BC, Wrath), 103 KB. Requirements.lua (229 KB), Token.lua, VendorPrice.lua, Recipe.lua, Profession.lua, ClassFilter.lua, AutoSelect.lua also in Core\Data.
Reverse lookup (item -> source): AO\AtlasLootClassic_Data\source.lua, source-tbc.lua, source-wrath.lua: `SOURCE_DATA.ItemData[itemID] = { [3]=typeID, [4]=sourceID }` (sparse tuples) plus `AtlasLootIDs` list of instance keys. source-wrath.lua is 247 KB; it contains Forever custom IDs like 900136.
Game versions: all TOCs say Interface 16001. DungeonsAndRaids ships data.lua (Classic, 44 instance tables), data-tbc.lua (TBC, 26 tables: all TBC dungeons, Karazhan, ZA, Gruul, Mag, SSC, TK, Hyjal, BT, Sunwell), data-sod.lua (Season of Discovery, skipped unless season 2). No Wrath dungeon/raid data in D&R (Wrath files exist only in Crafting/Factions/PvP/Data source). Which files load: `*_Forever.toc` for D&R lists data.lua, data-tbc.lua, droprate.lua (forever.lua is not listed; the plain .toc lists data.lua, data-sod.lua, droprate.lua). Forever.lua appears to be loaded via other means or is unused; verify before relying on it (data.lua also holds "Forever Dungeons/Raids" content types).
Forever-specific content (yes, much):
- AO\AtlasLootClassic_DungeonsAndRaids\forever.lua (9 KB): custom instances TheHallOfThanes, TheRuinsOfLordaeron, ExcavationSiteWetlands, CityOfDalaran, TheDrownedCity, KroldokStronghold, AlcazPrison, BlackmawHold, ShapersTerrace, MountHyjal, BarrowDeepsRaid, OnyxiasLairNew. Custom item IDs in 27xxxx/28xxxx range (e.g. 270227 Ephemeral Choker).
```
data["TheHallOfThanes"] = { name = "Hall of Thanes"..LTNX, ContentType = FOREVER_DUNGEON_CONTENT, LevelRange = {10,13,18},
  items = { { name = "Faldrim Anvilmar", [NORMAL_DIFF] = { { 1, 270227 }, -- Ephemeral Choker
```
- AO\AtlasLootClassic_Collections\data.lua: ForeverTier1Sets (items 280986-281003 "Grovekeeper ..." per spec), ForeverLegendaries.
- BiS and ItemSet contain Forever IDs (226xxx, 252xxx, 27xxxx, 28xxxx).

## 3. Item sets
Yes. AO\AtlasLootClassic\Data\ItemSet.lua (368 KB): 
`ITEM_SET_DATA_RAW.CLASSIC[setID] = { {itemIDs}, armorTypeID, qualityID, itemLevelAvg, allowableClassesMask, { {numPieces, bonusSpellID}, ... } }`
e.g. `[41] = { { 12940, 12939 }, 0, 3, 63, 0, { { 2, 14056 } } } -- Dal'Rend's Arms`. Sections CLASSIC, (BC, WRATH keys by game version). Bonus text is read from spell IDs at runtime (C_Spell.GetSpellDescription); names via C_Item.GetItemSetInfo. A comment says "Forever re-uses setids so those will be overwritten". Set browsing lists reference set IDs: AO\AtlasLootClassic_Collections\data.lua TierSets `{ 1, 203 }` (Warlock T1). Collections also has DungeonSets, ZGSets, AQSets, MiscSets, Mounts, Companions, Tabards, Legendarys, WorldEpics, holiday events (data-tbc.lua, data-sod.lua too).

## 4. BiS
A) AO\AtlasLootClassic_BiS\bisDB.lua (57 KB, ~1996 `{n, itemID}` entries, written as long minified lines). TOC: Author sliccer, v1.0.1, LoadOnDemand, Notes "AtlasLootTBC". 24 spec tables, ALL named "(Phase 0)": Rogue Combat, Hunter BM/MM/SV, Druid Balance/Tank/Feral/Resto, Warrior Arms/Fury/Tank, Paladin Holy/Tank/Ret, Priest Holy/Shadow, Shaman Ele/Enh/Resto, Mage Arcane/Frost (Fire only in tooltips addon), Warlock Aff/Demo/Destro. Format: per slot a ranked list (index 1 = best), difficulty NORMAL:
```
data["Rogue"] = { name = AL["Rogue Combat BiS (Phase 0)"], ContentType = SET_CONTENT, items = {
 { name = format(AL["Head"], "1"), [NORMAL_DIFF] = { { 1, 226829 }, { 2, 13404 }, { 3, 12587 }, { 4, 16707 } } },
```
Includes Forever IDs (226829, 252483, 27xxxx, 28xxxx). Translation tables in bis_trans\ (10 locales). No source/author attribution of the lists beyond sliccer (the Forever fork author); no mention of external guide sources. No Rogue Assassination/Sub, no Death Knight, no phases beyond 0.
B) AO\AtlasBIStooltips\ClassDataBase\*.lua (28 files, 3-4.5 KB each): per class/spec registration `sliccNote:RegisterBIS(class, spec)` and a "_P0" variant (phase 0), then `sliccNote:RECslot(tbl, "itemID", "rank")` repeated (rank 1-6 per slot, in slot order; slot not stored explicitly). Same ~1996 items. Shows BiS rank in item tooltip via LibExtraTip. Ships class icons (media\*.tga). Author sliccer, no credits.

## 5. Sizes (AO\)
- AtlasLootClassic 3.1 MB (174 files); _Data 507 KB; _DungeonsAndRaids 1.12 MB (data 305 KB, tbc 177 KB, sod 265 KB, droprate 47 KB, forever 9 KB); _BiS 91 KB; _Crafting 383 KB; _Factions 216 KB; _PvP 226 KB; _Collections 216 KB; AtlasBIStooltips 376 KB (incl. libs).
- Item-ID entries in D&R: data.lua ~4044, data-tbc.lua ~2261, data-sod.lua ~3544 `{slot,id}` rows. Droprate ~2148 rows. BiS ~1996 rows. Data module ItemSet 368 KB; ContentPhase 104 KB; Requirements 229 KB.
