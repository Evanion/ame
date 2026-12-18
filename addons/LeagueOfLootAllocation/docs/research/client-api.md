# WoW Forever client API research (read-only)

## Sources and method
- Blizzard UI source, forever branch, local clone: `wow-ui-source-forever\Interface\AddOns\` (version.txt 1.60.1.71346; 349 Blizzard_* addons; a second partial clone sits in `...\Temp\wowui_g1\`).
  API docs: `...\Blizzard_APIDocumentationGenerated\*.lua` (644 files). These are the shared retail-style docs: they say what the engine *can* have, not what Forever enables.
- Forever's game type in TOC macros is `camelot` (e.g. `[Game]\X.lua [AllowLoadGameType camelot]`); Forever-only overrides live in `*/Camelot/` folders.
- Runtime evidence: `C:\Games\World of Warcraft\_forever_\Wow.exe` string scan (a name present in the exe = registered Lua API or at least known to the client) plus how installed, Forever-targeted addons call the API (Pawn 2.14.12, GearQuestForever, Gearscore_Forever, TalentsForeverBook, ForeverDungeonJournal, FojjiCore_BiS, AtlasLootClassic_BiS) under `...\_forever_\Interface\AddOns\`.
- Caveat: no live game session was run. "Confirmed" = in API docs AND in Wow.exe AND used by a Forever-aware addon or Blizzard camelot code. Otherwise "unverified".
- Pawn: `PawnCore.IsForever = BuildNumber > 16000 and < 20000`, and `SecretRestrictions = IsMidnightOrLater or IsForever` -> Forever has the secret-value restrictions (docs mark most item APIs `SecretArguments = "AllowedWhenUntainted"`; do not call them with secret values, e.g. from combat data).

## 1. Item info (ItemDocumentation.lua)
All of these are in docs and Wow.exe. Used by Pawn on Forever: C_Item.GetItemInfo, GetItemInfoInstant, GetDetailedItemLevelInfo, GetItemStats, GetItemIconByID.
- `C_Item.GetItemInfo(itemInfo)` -> itemName, itemLink, itemQuality, itemLevel, itemMinLevel, itemType, itemSubType, itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType, expansionID, setID(nilable), isCraftingReagent, itemDescription. MayReturnNothing (cache); use RequestLoadItemDataByID / IsItemDataCachedByID / Item mixin.
- `C_Item.GetItemInfoInstant(itemInfo)` -> itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID.
- `C_Item.GetItemStats(itemLink[, tbl])` -> table with keys like ITEM_MOD_STRENGTH_SHORT (Pawn calls `C_Item.GetItemStats(ItemLink, Stats)`). Global `GetItemStats` also in exe. Key strings = confirmed by Pawn usage on Forever; exact key list unverified.
- `C_Item.GetItemStatDelta(link1, link2)` -> table (in docs/exe).
- `C_Item.GetItemSpell(itemInfo)` -> spellName, spellID. `C_Item.GetItemSpecInfo(itemInfo)` -> table of spec IDs (docs/exe; meaning on Forever unverified).
- Item set: `C_Item.GetItemSetInfo(setID)` -> name only (doc says single cstring result). setID is the 17th return of GetItemInfo. AtlasLootClassic and ForeverAuras call `C_Item.GetItemSetInfo(setID)` -> name. Set piece list: `C_LootJournal.GetItemSets/GetItemSetItems` (LootJournalDocumentation.lua) exist in the exe but are retail loot-journal APIs; unverified on Forever. `GetSetBonusesForSpecializationByItemID` is in docs/exe (unverified). Best reliable set data = tooltip lines (below) or static data.
- `C_Item.GetItemInventoryTypeByID(itemInfo)` -> inventoryType (nilable). Also `C_Item.GetItemInventorySlotInfo`.
- `C_Item.IsEquippableItem(itemInfo)`, `C_Item.IsEquippedItem`, `C_Item.DoesItemExist(ItemLocation)`, `C_Item.GetCurrentItemLevel(ItemLocation)`, `C_Item.GetDetailedItemLevelInfo(itemInfo)`, `C_Item.GetItemUpgradeInfo`, `C_Item.GetItemUniqueness`, `C_Item.GetItemGem`, `C_Item.IsBound`, `C_Item.GetItemLink(ItemLocation)`, `C_Item.GetItemGUID`, `C_Item.GetItemID` all in docs + exe; IsItemDataCachedByID/RequestLoadItemDataByID/DoesItemExist/GetItemGUID are widely used by Forever addons.
- Globals: `GetInventoryItemLink(unit, slot)`, `GetInventoryItemID`, `GetInventorySlotInfo(slotName)` (-> invSlot, slotTexture, checkRelic; PaperDollInfoDocumentation.lua) all in exe. Pawn uses GetInventoryItemLink on Forever.
- `ItemLocation` mixin: used in docs/Blizzard code; present in shared code (verify `ItemLocation:CreateFromBagAndSlot` at runtime; unverified).
- Note: Pawn's "item upgrade" concept = own scoring; Blizzard has no built-in "is upgrade" API in Lua (no `IsContainerItemAnUpgrade` anywhere in the source). Blizzard's Camelot EquipmentFlyout shows `isUpgrade` from `EquipmentManager_GetItemInfoByLocation` (engine-supplied 14th return; `Blizzard_FrameXML/Camelot/EquipmentFlyout.lua:544-545`) - an engine upgrade flag exists for flyout items but its Lua API for bags is not documented.

## 2. Tooltips (TooltipInfoDocumentation.lua, TooltipInfoSharedDocumentation.lua)
- `C_TooltipInfo.GetHyperlink(hyperlink[, optionalArg1, optionalArg2, hideVendorPrice])`, `GetBagItem(bagIndex, slotIndex)`, `GetInventoryItem(unit, slot[, hideUselessStats])`, `GetItemByID`, `GetSpellByID`, `GetUnit`, `GetGuildBankItem`, `GetInboxItem`, `GetItemKey` -> TooltipData. All in docs + exe; GetItemByID/GetHyperlink/GetBagItem/GetInventoryItem used by Forever-era addons (Syndicator, Baganator, etc.).
- `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn(tooltip, data))` - defined in `Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua:199`; used heavily by Forever addons (27 call sites in the scanned set). Confirmed present.
- Enum.TooltipDataType: Item=0, Spell=1, Unit=2, Corpse=3, Object=4, Currency=5, ...
- Enum.TooltipDataLineType (0-51): None, Blank, GemSocket=3, SellPrice=11, ItemEnchantmentPermanent=15, ItemBinding=20, EquipSlot=21, ItemName=22, GemSocketEnchantment=30, ItemLevel=31, ItemUpgradeLevel=32, SpellPassive=33, SpellDescription=34, ItemQuality=35, FlavorText=37, ItemSpellTriggerLearn=38, UsageRequirement=43, ItemSpellTriggerOnUse=44, ItemSpellTriggerOnEquip=45, ItemSpellTriggerOnProc=46, ...
- There is NO set-bonus line type. Set name/pieces/bonuses are plain lines (type None); parse text (Pawn TooltipParsing.lua does text parsing on Forever). Equip/Use/Chance-on-hit effects have their own line types (44/45/46) - useful for proc-text detection.
- Pawn on Forever also hooks classic GameTooltip:SetBagItem / SetInventoryItem / SetHyperlink etc. with hooksecurefunc (Pawn.lua 260-322), so old-style hooks still fire.

## 3. Bags (Forever = camelot game type)
- `Blizzard_UIPanels_Game.toc`: `[Game]\ContainerFrame.lua [AllowLoadGameType camelot]` -> `Camelot/ContainerFrame.lua` only overrides `ContainerFrameItemButtonMixin:ShouldUseBagIconForEmptySlot`; the rest is the retail-style (Mainline) container frame with `ContainerFrameMixin`, `ContainerFrameCombinedBags`, `ContainerFrameItemButtonMixin`.
- Item buttons have `UpgradeIcon` texture (atlas `bags-greenarrow`, hidden by default, TOPLEFT): `Blizzard_UIPanels_Game/Mainline/ContainerFrame.xml:104`. Blizzard Lua never toggles it for bags; addons do.
- Pawn does it on Forever (PawnBags.lua): `hooksecurefunc(ContainerFrameMixin, "UpdateItems", fn)` + `hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", fn)` + each `ContainerFrame1..NUM_TOTAL_BAG_FRAMES`; fn iterates `self:EnumerateValidItems()` and sets `button.UpgradeIcon:SetShown(isUpgrade)`; bag/slot via `button:GetBagID()`/`button:GetID()`; item via `C_Container.GetContainerItemInfo(bag, slot).hyperlink`. Confirmed pattern (Pawn 2.14.12 ships for Forever).
- `C_Container` in docs + exe: GetContainerItemInfo (returns table with hyperlink, stackCount...), GetContainerItemLink, GetContainerNumSlots, GetContainerItemID, GetContainerItemQuestInfo, PickupContainerItem, UseContainerItem, etc.
- Third-party bag addons (Baganator, Syndicator) are installed; they replace the frames, so an upgrade-arrow feature should also support them (Pawn exposes `PawnIsAThirdPartyBagRegistered`).

## 4. Encounter Journal
- Blizzard_EncounterJournal TOC (`Blizzard_EncounterJournal.toc`) has NO `camelot` entry: bootstrap/UI files are only for vanilla/tbc/wrath/cata/mists/mainline. The Blizzard journal UI does not load on Forever (exe even has string `EncounterJournalDisabled`). `LoadAddOn("Blizzard_EncounterJournal")` is therefore not a path.
- Data APIs exist in Wow.exe: EJ_GetInstanceByIndex, EJ_SelectInstance, EJ_GetEncounterInfo/ByIndex, EJ_GetCreatureInfo, EJ_GetNumLoot, EJ_SetLootFilter, EJ_GetNumTiers/SelectTier/GetTierInfo, EJ_GetInstanceForMap, EJ_SetDifficulty, plus `C_EncounterJournal` with GetLootInfoByIndex/GetLootInfo (docs EncounterJournalDocumentation.lua lines 90/105). `EJ_GetLootInfoByIndex` as a global is NOT in the exe (use `C_EncounterJournal.GetLootInfoByIndex(index)`).
- ForeverDungeonJournal (installed addon) successfully enumerates instances/encounters/creatures via EJ_GetInstanceByIndex + EJ_SelectInstance + EJ_GetEncounterInfoByIndex + EJ_GetCreatureInfo (`Core/Journal.lua:3192+`) but ships its own loot data - a hint that EJ loot on Forever is incomplete or unreliable. Loot via journal = unverified; test in game before relying on it. Safer: static drop tables (AtlasLootClassic_Data, FojjiCore_BiS data are examples).

## 5. Spells
- `C_Spell.GetSpellInfo`, `GetSpellName`, `GetSpellTexture`, `GetSpellLink`, `GetSpellDescription(spellID)`, `GetSpellSubtext`, `IsSpellDataCached`, `RequestLoadSpellData` - docs (SpellDocumentation.lua lines 345/416/518/869/1012) + exe. C_Spell.GetSpellName/GetSpellTexture/GetSpellInfo/GetSpellDescription/RequestLoadSpellData used by Forever addons. Description may need RequestLoadSpellData first (async). Confirmed present.

## 6. Specs / talents (important)
- Forever has a retail-style talent system: C_Traits (GetConfigInfo, GetTreeNodes, GetNodeInfo, GetEntryInfo, GetDefinitionInfo, GetTreeCurrencyInfo, PurchaseRank, RefundRank, CommitConfig...) + `C_ClassTalents.GetActiveConfigID`. TalentsForeverBook (`Game.lua`) reads it live on Forever. Camelot UI: `Blizzard_PlayerSpells/Camelot/ClassTalents/*` (class tree + the three classic-style "Legacy" 51-point trees as trait trees, per TalentsForeverBook `RefreshLegacy`; tree IDs live in its Data.lua).
- Classic API `GetTalentTabInfo`, `GetNumTalentTabs`, `GetPrimaryTalentTree`, `GetNumTalents` are ABSENT from Wow.exe (0 matches). `GetTalentInfo` string exists (4 hits, probably retail C_SpecializationInfo-style). GearQuestForever guards all of these with `if GetX then` and falls back; Pawn treats Forever as `SpecsExist=false` (Pawn picks the spec via `PawnCore.SpecsExist`, only mists/draenor+ have specs).
- Spec APIs present in exe/docs: `C_SpecializationInfo.GetSpecialization()`, `.GetSpecializationInfo(index, isInspect, isPet, inspectTarget, sex)`, `.IsSpecSelectionEnabled(classID)`, `.GetActiveSpecGroup()`, `GetInspectSpecialization`, `GetSpecializationRole`. Blizzard's own Camelot code calls them: `Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:493-499` shows spec name only if `IsSpecSelectionEnabled(classID)` - so on Forever spec selection may be disabled for classes (specialization visuals in `Blizzard_PlayerSpells/Camelot/ClassTalents/Blizzard_ClassTalentUtil.lua` list one specID per class, 1482-1491, i.e. a single class-wide "spec"). Returned values at runtime = unverified.
- Recommended detection: count ranks per Legacy tree via C_Traits (as TalentsForeverBook does: `ConfigFor(treeID)`, `GetTreeNodes`, `GetNodeInfo(cfg,node).activeRank/currentRank`), then map largest tab to the classic spec (tab order WARRIOR arms/fury/prot, PALADIN holy/prot/ret, HUNTER BM/MM/SV, ROGUE assa/combat/sub, PRIEST disc/holy/shadow, SHAMAN ele/enh/resto, MAGE arcane/fire/frost, WARLOCK affl/demo/destro, DRUID balance/feral/resto). Offer a manual override like GearQuestForever's CustomSpec.lua (it also supports hybrid presets such as shockadin, bear tank).
- No Death Knight/Monk/DH/Evoker (Pawn: DeathKnightsExist false for Forever; ClassVisuals lacks class 6).

## 7. Equipment sets / compare
- `C_EquipmentSet`: GetEquipmentSetIDs, GetEquipmentSetInfo(setID), GetItemIDs(setID), GetItemLocations, UseEquipmentSet, GetEquipmentSetAssignedSpec, GetIgnoredSlots - in docs + exe; used by Forever addons (GetEquipmentSetIDs/GetItemIDs) and by Camelot PaperDollFrame (`C_EquipmentSet.*IgnoredSlots`). Pawn reports `EquipmentSetsExist=false` for Forever (its own heuristic, may be stale) - treat as probably present, runtime unverified.
- Comparison: `C_Item.GetItemStatDelta`, TooltipComparisonDocumentation.lua (shopping tooltips). `GetInventorySlotInfo(slotName)` confirmed.

## Status table
| API | Status |
|---|---|
| C_Item.GetItemInfo / GetItemInfoInstant / GetDetailedItemLevelInfo / GetItemStats | confirmed-present |
| C_Item.GetItemSpell, GetItemInventoryTypeByID, IsEquippableItem, DoesItemExist, RequestLoadItemDataByID | confirmed-present (docs+exe+addon use) |
| C_Item.GetItemSetInfo(setID) -> name | confirmed-present; piece lists/bonuses via API unverified |
| ItemLocation mixin | unverified |
| C_TooltipInfo.GetHyperlink/GetBagItem/GetInventoryItem/GetItemByID | confirmed-present |
| TooltipDataProcessor.AddTooltipPostCall + Enum.TooltipDataType.Item | confirmed-present |
| Set-bonus tooltip line type | absent (parse text) |
| ContainerFrameMixin:UpdateItems hook + button.UpgradeIcon | confirmed-present (Pawn) |
| Blizzard built-in upgrade-arrow API (IsContainerItemAnUpgrade) | absent |
| Blizzard_EncounterJournal UI | absent (no camelot TOC entry) |
| EJ_* instance/encounter functions, C_EncounterJournal.GetLootInfoByIndex | present in exe; loot results unverified |
| C_Spell.GetSpellInfo / GetSpellDescription | confirmed-present |
| GetTalentTabInfo / GetNumTalentTabs / GetPrimaryTalentTree | absent |
| C_Traits / C_ClassTalents trees | confirmed-present |
| C_SpecializationInfo.GetSpecialization etc. | present in exe, meaningful result unverified (spec selection likely disabled) |
| C_EquipmentSet | present in exe/docs, unverified at runtime |
| GetInventorySlotInfo / GetInventoryItemLink | confirmed-present |
