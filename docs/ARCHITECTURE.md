# Architecture & Runtime Reference

## 1. Namespace, Imports & Load-Time Rules

Every `.lua` file listed in `MonraBagSystem.toc` receives `(addonName, ns)` via `local _, ns = ...`.

- **Shared namespace (`ns`):** Modules attach public tables/functions to `ns` (e.g., `ns.Data = Data`, `ns.CategoryManager = CategoryManager`).
- **Load-time vs run-time imports:**
  - `local Foo = ns.Foo` at file top is ONLY valid if the defining file loads *earlier* in `MonraBagSystem.toc`.
  - Forward calls across modules (e.g., `Core.lua` checking `ns.BagWindow`, or `Header.lua` calling `ns.Merchant` / `ns.Keyring`) MUST go through `ns.<Module>` at run time inside functions, never captured as top-level locals before that module loads.
  - `check.ps1` step 2 parses top-level `local` definitions across all `.toc` files and fails if any file reads an unimported top-level local from another file as a global. `tools/loadtest.lua` fails on any `local X = ns.X` whose RHS evaluates to `nil` at load time.
- **Reassigned shared state:** `ns.db`, `ns.accountDB`, and `ns.eventFrame` are assigned after file load (in `Main.lua`). Never copy `ns.db` into a module-level `local db = ns.db` at load time — always read `ns.db` (or `Data.GetSetting(key)`).
- **Intended globals (keep `.luacheckrc` synced):**
  - `MonraBagSystemDB`, `MonraBagSystemCharDB` (SavedVariables)
  - `MonraBagSystemAPI` (`src/Integrations.lua`)
  - `MonraConflictCenter` (`libs/MonraConflictCenter.lua`)
  - `SLASH_MONRABAGSYSTEM1`, `SLASH_MONRABAGSYSTEM2`, `SlashCmdList.MONRABAGSYSTEM` (`src/Slash.lua`)
  - `BINDING_HEADER_MONRABAGSYSTEM`, `BINDING_NAME_MONRABAGSYSTEM_*` (`src/Slash.lua` + `Bindings.xml`)
  - Named UI frames created via `CreateFrame(..., "Monra...", ...)` for `UISpecialFrames` Escape closing or WoW frame references (`MonraBagFrame`, `MonraBankFrame`, `MonraGuildBankFrame`, `MonraBankSnapshotFrame`, `MonraBagKeyringFrame`, `MonraBagSetup`, `MonraBagFullPrompt`, `MonraBagSystemGearReport`, `MonraBagSystemScanTooltip`, etc.).

---

## 2. Startup & Event Lifecycle (`src/Main.lua`)

1. **File load (`.toc` order 1–50):**
   - Modules build their local state and register callbacks (`Theme.OnRestyle`, `MonraConflictCenter:Register`).
   - `Main.lua` creates `ns.eventFrame` and registers core + `pcall`-guarded optional events (`PLAYER_REGEN_DISABLED`, `MAIL_INBOX_UPDATE`, `TRADE_SKILL_*`, `SOCKET_INFO_*`, `GUILDBANK*`, `TRANSMOG_COLLECTION_UPDATED`, `PLAYER_INTERACTION_MANAGER_FRAME_*`).
   - `BagBar.lua`, `FullBags.lua`, `Setup.lua`, and `MonraConflictCenter.lua` each also own small specialized event frames for bar concealment, `UI_ERROR_MESSAGE`, `PLAYER_LOGOUT`, and conflict rechecks.
2. **`ADDON_LOADED` (`arg1 == "MonraBagSystem"`):**
   - `InitDatabases()` initializes `MonraBagSystemDB` (`ns.accountDB`) and `MonraBagSystemCharDB` (`ns.db`), applies `charTemplate` (excluding `CHAR_ONLY_KEYS`), fills missing `DEFAULTS`, and runs `settingsRev` migrations (`1 -> 3 -> 7 -> 8 -> 9 -> 10 -> 11`).
   - `Categories:InitCategories()` runs category migrations, builds `self._categories`, and populates `CLASS_REAGENT_SET` from `UnitClass("player")`.
   - `Theme.Restyle()` applies initial theme palette/fonts.
   - `Offline.InitTooltipHook()` hooks `TooltipDataProcessor.AddLinePreCall` (`SellPrice`) and `AddTooltipPostCall` (`Item`).
   - Note: `ADDON_LOADED` also watches `"Pawn"` and `"GearQuestForever"` in case either loads after MBS.
3. **`PLAYER_LOGIN`:**
   - `Companions.Init()` hooks `QuestTrackerProAPI.OnQuestLogChanged`.
   - `Categories:SetPendingJunkCallback(SyncPendingItemInfoWatch)` wires dynamic `GET_ITEM_INFO_RECEIVED` watching.
   - `BagWindow.Init()` installs stock bag hooks (`InstallBagHooks`), creates `MonraBagFrame`, pre-warms secure buttons (`Slots.PreWarmItemButtons(Data.ButtonPoolTarget(), _frame)`), takes `Data.TakeRecentBaseline()`, and wires `Data.Hold.OnRelease`.
   - `Panel.Init()`, `Slash.Init()`, `Integrations.RegisterPawn()`, `Upgrades.HookGearQuest()`, `Integrations.InitTradeHooks()`, `Integrations.InitExtendedPanelHooks()`, `RegisterAddonCompartment()`, `Conflicts.OnLogin()`, `Theme.Restyle()`.
   - `if ns.Setup.IsDue() then ns.Setup.ShowSoon() end` (`LOGIN_DELAY = 4s`).
4. **Runtime Event Flow:**
   - `BAG_UPDATE_DELAYED` → `Companions.OnBagsChanged()` → `Integrations.ForgetBagCounts()` → `BagWindow.OnBagsUpdated()` (updates recent/new item marks, refreshes if shown or settles active sort) → `BagRouter.Queue()` → `BankWindow.QueueSync()`.
   - Burst events (`EQUIPMENT_SETS_CHANGED`, `SPELLS_CHANGED`, `PLAYER_LEVEL_UP`, `PLAYER_EQUIPMENT_CHANGED`, `TRANSMOG_COLLECTION_UPDATED`, `GET_ITEM_INFO_RECEIVED`) call `QueueWindowRefresh()` (coalesced once via `C_Timer.After(0, RefreshWindows)`).
   - `BAG_UPDATE_COOLDOWN` calls `QueueCooldownUpdate()` (updates cooldowns only, no grid rebuild).
   - `ITEM_LOCK_CHANGED` calls targeted `BagWindow.UpdateButtonLock(bag, slot)` / `BankWindow.UpdateButtonLock(bag, slot)`.
   - `PLAYER_MONEY` / `CURRENCY_DISPLAY_UPDATE` update only the bag footer without rescanning bags.
   - `PLAYER_REGEN_ENABLED` flushes deferred button pre-warms (`Slots.FlushPendingPreWarm`), swaps out combat preview tiles (`BagWindow.OnCombatEnded`, `BankWindow.OnCombatEnded`, `Keyring.OnCombatEnded`), completes deferred Blizzard bag parking (`BagWindow.OnCombatEndedSync`), and queues `BagRouter`.
   - `PLAYER_REGEN_DISABLED` drops active search focus (`Header.ClearActiveSearchFocus(false)`) and stops any running `BagSorter`.
5. **`PLAYER_LOGOUT`:**
   - Captures bank snapshot if bank is open, persists `Categories:SaveState()`, and saves `ns.accountDB.charTemplate` via `SaveCharTemplate()` (all non-`CHAR_ONLY_KEYS` settings from `ns.db`).

---

## 3. SavedVariables Schema & Settings Discipline

### `MonraBagSystemDB` (`ns.accountDB` — Account-wide)

- **Category state & migrations:**
  - `categoryOrder`: ordered array of `_defaultName` keys (`"Pinned Items"`, ..., `"Custom_1"`, ..., `"Junk"`).
  - `categoryState`: `[key] = { rename, groupName (or false to override defaultGroupName), groupNameCustom, icon }`.
  - `userCategories`: `{ { key = "Custom_N", name, icon, rule }, ... }` (pruned when empty).
  - `disabledCategories`: `{ [key] = true }` (which built-in toggleable categories are off).
  - `itemAssignments`: `{ [itemID] = categoryKey }` (`"Junk"` marks manual junk).
  - `junkPrev`: `{ [itemID] = previousCategoryKey }` (remembered when marking Junk so unmarking restores manual assignment).
  - `pinnedItems`: legacy/fallback account pin table (migrated on write into per-character `ns.db.pinnedItems`).
  - `hiddenInAllItems`: legacy hidden map (cleaned on custom category removal).
  - Migration flags: `questOrderMigrated`, `totemConsumablesMigrated`, `classReagentsMigrated`, `basicCategoriesMigrated`.
- **Profile & Onboarding:**
  - `charTemplate`: copied to new characters on first `ADDON_LOADED` for non-`CHAR_ONLY_KEYS` keys.
  - `setupRev`: integer (`REV = 3` in `Setup.lua`).
  - `conflictRestore`: `{ [extId] = { value = <previousExternalSetting> } }`.

### `MonraBagSystemCharDB` (`ns.db` — Per-character)

Contains all settings defined in `ns.DEFAULTS` (`src/Core.lua`), `settingsRev` (currently `11`), optional `colors` table (`Theme.lua` custom part hexes `{ bar, edge, text, metal, ribbon }`), plus `CHAR_ONLY_KEYS` (never copied into `charTemplate`):

| Key | Purpose |
|---|---|
| `bankSnapshot` | `{ timestamp, tabs = { { bagID, tabIndex, name, numSlots, freeSlots, items = { [slot] = ... } } }, itemCounts, totalSlots, usedSlots }` |
| `mailSnapshot` | `{ timestamp, itemCounts = { [itemID] = count } }` |
| `guildSnapshot` | `{ guildName, timestamp, money, tabs = { [tab] = { tabIndex, name, icon, isViewable, items } }, itemCounts }` |
| `pinnedItems` | `{ ["p<itemID>" or "p<itemID>:<sortedBonuses>"] = true }` |
| `visualOrder` | `{ [catKeyOrGroupName] = { itemID1, itemID2, ... } }` (cleared on manual Sort in All Items view) |
| `lockedSlots` | `{ [bag * 1000 + slot] = true }` (excluded by `BagSorter`) |
| `hiddenBags` | `{ [bagID] = true }` (hidden in BagWindow/BankWindow grid views) |
| `bagPos`, `bankPos`, `bankSnapshotPos`, `guildPos` | `{ point, relativePoint, x, y, corner }` |
| `conflictChoices`, `conflictAsked`, `conflictSignature`, `centerStore` | Per-character conflict decisions & `MonraConflictCenter` storage |
| `newItemsSeen` | `{ [itemID] = count }` at last bag close (drives New Item glow & star) |

### Settings Pruning & Migration Rule (`Main.lua` + `30_settings_structure.lua`)

The addon deliberately exposes a minimal Settings UI (`Panel.lua`):
- **Top page:** 10 settings (`defaultBagView`, `theme`, `bagScale`, `showFactionCrest`, `showGuildCrest`, `hideBagSlots`, `autoOpen`, `autoSellJunk`, `autoRepair`, `language`) + 1 button (`Open setup guide`). Note: `"Plain bag"` in the view dropdown stores `defaultBagView = "onebag"` + `oneBagPlain = true`.
- **Subpages:** `Categories` (dynamic checkboxes for toggleable categories), `Custom colors` (6 part color pickers + reset), `Selling gear` (6 controls: `sellGreenGear`, `greenSellMargin`, `sellBlueGear`, `blueSellMargin`, `gearPriceMaxAge`, `sellBoundGear`), `Integrations` (canvas page).
- **Mandatory gate:** `tools/scenarios/30_settings_structure.lua` enforces:
  1. Every key in `ns.DEFAULTS` MUST have a control in `Panel.lua` OR appear in `STATE_KEYS` inside `30_settings_structure.lua`.
  2. No key in `GONE_KEYS` may appear in `DEFAULTS` or be read in `src/*.lua` (except `Main.lua` migration tables and `locales/`).
  3. Whenever removing/merging settings, bump `settingsRev` in `Main.lua` so both existing `cdb` and `adb.charTemplate` are migrated cleanly.

---

## 4. Item Classification, Pinning & Stacking Pipeline

### Pin Keys (`src/Data.lua`)
- `Data.NormalizePinKey(itemLink, itemID)` extracts bonus IDs (`parts[14]` = `numBonus`, followed by `b1..bN`), sorts them numerically, and produces `"p<itemID>:<b1>,<b2>"` (or `"p<itemID>"` when no bonus IDs exist).
- `Data.IsItemPinned` checks exact normalized key first, then falls back to plain `"p<itemID>"` or numeric `itemID`. `TogglePin` clears all three forms when unpinning.

### Category Classification Precedence (`Categories:ClassifyItem`)
When `Categories:ClassifyAll(items, separateReagentBag, skipQuestContainerQuery)` runs, `ClassifyItem` assigns each item to the **first** matching rule:
1. **Class Reagents** (`CLASS_REAGENT_SET[itemID]`), unless the item has a manual `itemAssignments[itemID]` or `"Class Reagents"` is turned off. Keeps class reagents out of the generic Reagent Bag category even when stored in bag `5`.
2. **Reagent Bag** (`bag == 5` and `(separateReagentBag or FifthSlotFamily() ~= 0)`).
3. **Special Bags** (equipped specialty bags `1..4` with `family ~= 0`).
4. **Manual Assignment** (`ns.accountDB.itemAssignments[itemID]`), if that category is enabled.
5. **Item-ID Categories** (`Totems`, `Camp Items`) — if disabled, routes to `cat.foldInto` (`"Armor"` or `"Consumables"`).
6. **Obsolete Quest Items** (`Categories:IsObsoleteQuestItem` via `QuestTrackerProAPI.IsObsoleteQuestItem`, guarded by `not SlotStartsQuest(bag, slot)`) → `"Junk"`.
7. **Quest Log Needed Items** (`QuestTrackerProAPI` `neededBySelf` non-empty) → `"Quest Items"`.
8. **Custom Category Search Auto-Rules** (`cat.isUserCreated and cat.rule`, evaluated via `ns.Search.Matches`).
9. **Type Overrides** (`ITEM_TYPE_OVERRIDES`, e.g., `180653` → `IC_MISC`).
10. **Live Quest Container Query** (`C_Container.GetContainerItemQuestInfo`, skipped when `skipQuestContainerQuery == true` such as read-only snapshots) or `classID == IC_QUEST` → `"Quest Items"`.
11. **Auto Quality Junk** (`IsAutoQualityJunk` for quality `0` Grey and eligible quality `1` White items) → `"Junk"`.
12. **Item Set Gear** (`_setGearLookup[bag * 1000 + slot]` for Armor/Weapon).
13. **Type Match (`TypeCategoryIndex`)**:
    - First pass (`relaxed = false`): exact `types`/`equipSlots`/`subClasses` honoring `excludeSubClasses` and `excludeEquipSlots`.
    - Second pass (`relaxed = true`): matches broader categories (`foldTypes`, drops exclusions) when a narrower category (e.g., `Potions`, `Food & Drink`, `Gear Enhancements`, `Professions`) is turned off (`offByDefault = true`).
14. **Catch-all** (`Miscellaneous`).

### Stack Merging & Item Panels (`src/Data.lua`)
- `Data.MergeDuplicates(items, scope)` merges identical non-gear stacks (using `Data.GetItemMergeKey(link)` which strips `:Player-...` instance suffixes from links) **only when `not Data.IsAnyItemPanelOpen()`** and not explicitly split (`_unmergedLinks`).
- Panels that call `Data.SetItemPanelOpen(panelKey, true)` (`merchant`, `mail`, `ah`, `bank`, `trade`, `guildbank`, `socketing`) immediately force stacks to unmerge on refresh so the player can sell, mail, auction, trade, or split exact slot stacks. `crafting` and `character` deliberately pass `markItemPanel = false`.

### Recent Items vs New Items (`src/Data.lua`)
- **Recent Items** (session-only, `offByDefault` category): `_recentItems[itemID]` and cumulative `_recentGained[itemID]` track increases over `_prevCounts` since `PLAYER_LOGIN`. Displays green `+N` stack text.
- **New Items** (persisted per character in `ns.db.newItemsSeen`): tracks items whose count exceeds `newItemsSeen[itemID]` since the bags were last closed. Draws a pulsing border (`_pulsed` ensures one pulse per bag opening) + star badge; cleared individually on `OnEnter` (`Data.MarkItemSeen` + `C_NewItems.RemoveNewItem`) or all at once on `BagWindow` `OnHide` (`Data.MarkAllItemsSeen`).

---

## 5. UI Layout, Scrolling, Windows & Pooling

### Shared Layout & Window Composition (`BagWindow`, `BankWindow`, `GuildBankWindow`, `OfflineView`)
- **Constants (`Data.lua`):** `TITLE_ROW_H = 34`, `HEADER_H = 65`, `FOOTER_H = 34`, `SLOT_SIZE = 38`, `SLOT_SPACING = 3`, `SIDEBAR_W_EXPANDED = 172`, `SIDEBAR_W_COLLAPSED = 40`.
- **Components:**
  - `Header.Create`: title row (centered title, close button, optional faction crest top-left & guild tabard crest top-right), action row (search box with `RegisterSearchFocusGuard`, right-to-left buttons: Junk coin, Sort broom, conditional `Sell Junk`, Keyring, `extraButtons`, Bags bar toggle).
  - `Sidebar.Create`: collapsible rail switching views (`All Items`, `OneBag`, `MultiBag`, or Bank equivalents), category selection, drag-and-drop reorder/grouping, right-click context menu & icon picker, bottom Settings gear button.
  - `ScrollSnap.Create`: wraps `ScrollFrame` + `viewport` + `content`. Layout calls `:Begin()`, `:Mark(y)` on section headers, `:MarkRows(y, rows, step)`, and `:Finish(contentH, fallbackH)`. Mouse wheel moves by exactly one stop, and scroll height clips cleanly above the first row that wouldn't fit whole.
  - `Footer.Create`: slot counts (`used / total` + reagent bag count), `WhoWonThat` bag/bank total value tooltip, up to 12 collision-budgeted tracked currencies, gold display, resize grip (`_resizing` skips rescan during drag and snaps to columns on release), optional docked slot button (`Bank` button in BagWindow), and Hunter ammo tile (`EnableAmmo`).
- **BagWindow Sticky Strip (`_sticky`):** Fixed non-scrolling area above `_snap.viewport` showing `Trade Offers` (in dungeon/raid with trade open for Mage/Warlock) and `Pinned Items` (with `+` pin tile in All Items view, omitted in Plain OneBag).
- **BagWindow Auto-Fit Width (`_fit`):** Narrows window width to the widest drawn row down to `FIT_MIN_COLS = 8` without shrinking while open or during active search (`_searchSize` remembers pre-search dimensions until search clears or window closes).
- **Theme Engine (`Theme.lua` + `Palette.lua`):** Elements register via `Theme.Paint*` / `Theme.SetFont` / `Theme.OnRestyle`. Changing theme (`rustic` / `dark`) or custom part colors (`bgCustom`, `colors.{bar, edge, text, metal, ribbon}`) calls `Theme.Restyle()`, repainting all registered widgets in place without recreating frames.

### Zero-Allocation Pooling & Deferred Hiding Contracts
1. **Data table pool (`Data.lua`):** `ScanBags`, `BankWindow`, `OfflineView`, `GuildBankWindow`, and `BagSorter` allocate slot tables from `Data.AcquireSlotTable(scope)` and recycle them with `Data.ReleaseAllSlotTables(scope)` (`"bags"`, `"bank"`, `"offline"`, `"guildbank"`, `"sorter"`).
2. **Slot button pools (`Slots.lua`):**
   - Secure buttons: `_itemPoolByParent[bagParent]` (keyed weakly by parent frame so warm refreshes reuse buttons already under the right `bagID` carrier without `SetParent` churn).
   - Non-secure plates: `_emptyPool` (empty slots) and `_displayPool` (read-only snapshot/guild/combat-preview buttons).
   - `Select.lua` pools `_freeEntries` (hit-test registry) and `_plusPool` (`+` tiles).
   - Windows pool `_sectionHeaders` / `_stickyHeaders` and hide unused headers rather than destroying them.
3. **Deferred hiding (`Slots.HideStaleButtons`):** `BagWindow.Refresh` passes `keepShown = true` to `Slots.ReleaseItemButtons(_buttons, nil, true)` so buttons immediately re-acquired during the same refresh stay visible without hiding/re-showing ~20 overlay subframes, and `Slots.HideStaleButtons()` runs right after layout to hide only un-reclaimed buttons.
4. **Hover hold (`Data.Hold`):** `BagWindow` and `BankWindow` call `Data.Hold.Set` on `OnEnter` and `Data.Hold.Release()` on `OnLeave` / `OnHide`, deferring automatic `BagRouter` moves and refreshes while the pointer rests on the window.
