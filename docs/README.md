# MonraBagSystem — AI Maintainer Start Here

Read this first before inspecting or editing code. It gives you the project's hard constraints, full module map, and exact pointers so you do not have to rediscover invariants by trial and error.

## 1. Project Identity & Target Runtime

- **Addon:** `MonraBagSystem` (`## Interface: 16001`, **WoW Forever**, Midnight engine).
- **Zero external dependencies:** No Ace3, LibStub, Sushi, or LibDataBroker. Everything is plain WoW API + `ns` namespace modules.
- **Single-character focus:** Bank, Guild Bank, and Mail snapshots are stored per character in `MonraBagSystemCharDB`. There is no multi-character dropdown switcher and no Warband/Account Bank (`Enum.BankType.Account` is unavailable on Forever `16001`).
- **Dual Lua constraint (critical):**
  - The game client runs a **trimmed Lua 5.4** standard library (no `bit`, `utf8`, `debug`, `io`, `package`, `coroutine.isyieldable`, and some globals differ from retail), **AND**
  - Every file MUST also compile with the **real Lua 5.1 compiler** (`luac 5.1 -p` runs in CI, `tools/checklua.lua` enforces syntax/stdlib rules and the **60-upvalue-per-function** limit).

---

## 2. Top 10 Invariants (Break These and Things Silently Fail)

1. **`.toc` load order is strict:** `MonraBagSystem.toc` defines load order. All modules start with `local _, ns = ...`. Top-level imports (`local Foo = ns.Foo`) only work if `Foo` was exported by an *earlier* `.toc` file (`check.ps1` enforces this with `tools/loadtest.lua` and its global/import scan). Shared mutable references like `ns.db` and `ns.accountDB` are populated in `ADDON_LOADED` — never cache `ns.db` into a file-level `local` at load time.
2. **Every `DEFAULTS` key is gated by tests:** `tools/scenarios/30_settings_structure.lua` asserts that *every* key in `ns.DEFAULTS` (`src/Core.lua`) either has a real UI control in `src/Panel.lua` OR is explicitly listed in `STATE_KEYS` in that test. It also asserts that none of `GONE_KEYS` are referenced anywhere in `src/*.lua` (except `src/Main.lua` migrations and `src/locales/`).
3. **Never touch secure item buttons in combat:** `ContainerFrameItemButtonTemplate` buttons are wrapped inside plain `Frame` wrappers (`Slots.Meta(btn).wrapper`). Move/show/hide the **wrapper**, never re-parent or create secure buttons during `InCombatLockdown()`. Pre-warm buttons outside combat (`Slots.PreWarmItemButtons`), fall back to read-only `Slots.AcquireDisplayButton` in combat, and rebuild on `PLAYER_REGEN_ENABLED`.
4. **Never write fields onto Blizzard item buttons or call `:Hide()` on stock frames:** Store all button metadata in `Slots.Meta(btn)` (weak table `_meta`). Hide Blizzard bag/bank/guildbank frames by reparenting them to a hidden stash frame (`_blizzHidden` / `_blizzStash`) out of combat — never call `:Hide()` on `ContainerFrame*`.
5. **Guild Bank tab IDs (`1..8`) collide with player bag IDs (`1..5`):** In `src/GuildBankWindow.lua`, always pass `isReadOnly = true` (`READ_ONLY`) to `Slots.UpdateItemSlot` and `Search.Matches` even when the guild bank is live, and drive live actions via `customOnEnter`/`customOnClick`/`customOnDrag`/`customOnReceiveDrag`.
6. **Warm refreshes must create zero widgets:** `tools/scenarios/30_event_coalescing_and_pools.lua` asserts `#c.frames` does not grow across refreshes, searches, theme restyles, and close/reopen cycles. Reuse `Data.AcquireSlotTable(scope)` and `Slots` pools (`AcquireItemButton`, `AcquireEmptySlot`, `AcquireDisplayButton`, `HideStaleButtons`).
7. **Every search `EditBox` needs `Header.RegisterSearchFocusGuard`:** Never leave focus trapped in a search box when the player clicks the world, slots, headers, or enters combat (`PLAYER_REGEN_DISABLED`).
8. **Never edit `libs/MonraConflictCenter.lua` locally:** That file is a byte-identical shared library across `MonraBagSystem`, `QuestTrackerPro`, and `WhoWonThat` (canonical source: `D:\ai\shared\MonraConflictCenter.lua`, governed by `D:\ai\INTEGRATION_CONTRACT.md`).
9. **Every `L("key")` must exist in all 11 locale files:** `tools/checklocales.lua` verifies that `plPL`, `deDE`, `frFR`, `esES`, `itIT`, `ptBR`, `ruRU`, `koKR`, `zhCN`, and `zhTW` match `src/locales/enUS.lua` keys, types, and `%s`/`%d` format specifiers exactly.
10. **Run `check.ps1` and `build.ps1 -Check` after every edit:** Nothing is valid unless `check.ps1` exits `0` (includes `luac`, `checklua.lua`, `luacheck`, import check, `loadtest.lua`, `checklocales.lua`, and all 36 simulator scenarios).

---

## 3. Documentation Map

| Document | Read When You Need To… |
|---|---|
| [`docs/ART_DIRECTION.md`](ART_DIRECTION.md) | Restyle or build any Monra UI window (`modules/`): the look, building blocks and what the user rejected. |
| [`docs/ARCHITECTURE.md`](ARCHITECTURE.md) | Understand `ADDON_LOADED`/`PLAYER_LOGIN` lifecycle, `MonraBagSystemDB` / `MonraBagSystemCharDB` schemas, `settingsRev` migrations, category classification order, `ScrollSnap`, UI layout, pooling, and event coalescing. |
| [`docs/WOW_ENGINE_AND_SAFETY.md`](WOW_ENGINE_AND_SAFETY.md) | Write Lua that passes both `luac 5.1` and Forever `16001`, avoid taint and combat lockdown bugs, guard `issecretvalue`, or modify merchant auto-sell/gear-sell, bag routing, sorting, or bag swapping. |
| [`docs/INTEGRATIONS_AND_TESTING.md`](INTEGRATIONS_AND_TESTING.md) | Touch `MonraBagSystemAPI`, `QuestTrackerPro`/`WhoWonThat`/`Pawn`/`GearQuestForever`/`Auctionator` links, `Conflicts.lua`, locales, simulator tests (`tools/sim/wow.lua`), CI, or packaging/deployment. |

---

## 4. `.toc` Load Order & Module Map

Files load in the exact order listed in [`MonraBagSystem.toc`](../MonraBagSystem.toc):

| # | File | Exports (`ns.*` / `_G.*`) | Responsibility |
|---:|---|---|---|
| 1 | `libs/MonraConflictCenter.lua` | `_G.MonraConflictCenter` | Shared conflict dialog/coordinator (`MINOR = 4`). Do not edit here. |
| 2 | `src/Locale.lua` | `ns.locales`, `ns.L`, `ns.LANGUAGES` | `L(id, ...)` callable table with locale selection & `string.format` fallback. |
| 3–13 | `src/locales/*.lua` | `ns.locales.<lang>` | `enUS` base + 10 translations (`plPL`, `deDE`, `frFR`, `esES`, `itIT`, `ptBR`, `ruRU`, `koKR`, `zhCN`, `zhTW`). |
| 14 | `src/Palette.lua` | `ns.COLORS`, `ns.CODES`, `ns.RGB`, `ns.HexOf`, `ns.ParseHex`, `ns.THEMES`, `ns.THEME_ORDER`, `ns.BACKDROPS`, `ns.BACKDROP_WARM`, `ns.TITLE_FONT`, `ns.TEXTURE_STRENGTH` | Theme color tables (`rustic`, `dark`), chat hex codes, backdrop definitions. |
| 15 | `src/Core.lua` | `ns.ADDON`, `ns.DEFAULTS`, `ns.IsSecret`, `ns.HasBitOverlap`, `ns.IsAmmoBagFamily`, `ns.Print`, `ns.FormatMoney`, `ns.QualityColor`, `ns.SpecialBags`, `ns.FifthSlotFamily`, `ns.SplitTargetBags`, `ns.Snap`, border/anchor/companion/tooltip/escape/popup/item-link helpers | Core defaults, Forever helpers, 1px borders, corner anchoring, companion avoidance, StaticPopup helpers. |
| 16 | `src/Theme.lua` | `ns.Theme` | Live repaint registry (`Paint`, `PaintText`, `PaintBorder`, `OnRestyle`, `Restyle`, custom part colors, fonts, crests/ribbons). |
| 17 | `src/Categories.lua` | `ns.CategoryManager` | Built-in & custom categories, groups, `offByDefault`/`foldInto`, `ClassifyAll`/`ClassifyItem`, `IsJunk`/`IsProtectedFromSale`, `junkPrev`, equipment set lookup, shaman totems & class reagents. |
| 18 | `src/Data.lua` | `ns.Data`, `ns.Hold`, `ns.PinnedItems`, `ns.IsItemPinned`, `ns.TogglePin` | Layout constants, `GetSetting`, `Hold`, `SetItemPanelOpen`, upgrade-track pin keys, recent/new item tracking, tooltip scanning (`IsItemUnusable`, `IsItemUncollected`, `GetTooltipLines`, `GetBindTypeText`), trade highlight, pooled slot tables, sort cache, `MergeDuplicates`, `ScanBags`, `ButtonPoolTarget`. |
| 19 | `src/Upgrades.lua` | `ns.Upgrades` | Upgrade checks via `Pawn` and `GearQuestForever` (`Check`, `IsSureUpgrade`, `Forget`, `HookGearQuest`). |
| 20 | `src/ScrollSnap.lua` | `ns.ScrollSnap` | Whole-row / section-caption wheel scroll snapping (`Snap` wrapper for `ScrollFrame`). |
| 21 | `src/Search.lua` | `ns.Search` | Pure-Lua search query compiler & evaluator (`&`, `\|`, `!`, quotes, `ilvl`, `q:`, `t:`, `b:`, `e:`, `tt:`, `set:`, etc.). Zero `loadstring`. |
| 22 | `src/Companions.lua` | `ns.Companions` | Runtime bridges to `QuestTrackerProAPI` and `WhoWonThatAPI` with caching & throttling. |
| 23 | `src/GearSell.lua` | `ns.GearSell` | Price-based green/blue gear selling (`Auctionator` scan age + `WhoWonThatAPI` + `Upgrades`) and `/eb gearcheck` report builder. |
| 24 | `src/Slots.lua` | `ns.Slots` | Secure `ContainerFrameItemButtonTemplate` wrapper pool, display button pool, empty slot pool, weak `_meta`, overlay badges/glows, `BroadcastFlashFind`, `HideStaleButtons`. |
| 25 | `src/Select.lua` | `ns.Select` | Interactive overlay modes: `"pin"`, `"junk"`, `"assign"`, `"sortlock"`, plus `+` tile pool and cursor drop-on-category. |
| 26 | `src/Sidebar.lua` | `ns.Sidebar` | Collapsible view/category rail, drag-and-drop category reorder/grouping, `ShowContextMenu`, `ShowIconPicker`. |
| 27 | `src/Header.lua` | `ns.Header` | Window header bar, search box + `RegisterSearchFocusGuard`, faction/guild crests, action icon buttons (`MakeIconButton`). |
| 28 | `src/Footer.lua` | `ns.Footer` | Window footer: money, up to 12 currencies, slot count, bag/bank value tooltip, resize grip, docked slot button, hunter ammo tile. |
| 29 | `src/Keyring.lua` | `ns.Keyring` | Standalone Keyring window (`MonraBagKeyringFrame`, bag `-2` / `-1`). |
| 30 | `src/BagRouter.lua` | `ns.BagRouter` | Auto-moves compatible items from general bags into specialty/reagent bags (`RunNow`, `Queue`). |
| 31 | `src/BagSorter.lua` | `ns.BagSorter` | Throttled client-side bag & bank sorter (`SortBags`, `SortBank`, `ShowSortMenu`) supporting locked slots & `sortToBottom`. |
| 32 | `src/Offline.lua` | `ns.Offline` | Bank tab discovery (`CharacterBankTab_1..9`), Bank/Mail/Guild snapshots, equipped count, tooltip count hook & anti-money-taint `SellPrice` pre-call. |
| 33 | `src/OfflineView.lua` | `ns.OfflineView` | Read-only saved Bank Snapshot window (`MonraBankSnapshotFrame`). |
| 34 | `src/BagWindow.lua` | `ns.BagWindow` | Main Bag window (`MonraBagFrame`), All Items / OneBag / MultiBag rendering, sticky strip (Trade + Pinned), equipped bag bar, first-open auto-sort, Blizzard bag frame parking & toggle hooks. |
| 35 | `src/BankWindow.lua` | `ns.BankWindow` | Live Bank window (`MonraBankFrame`), Blizzard `BankFrame` stashing, tab purchase/management bar, reagent deposit, bank right-click deposit. |
| 36 | `src/GuildBankWindow.lua` | `ns.GuildBankWindow` | Live & snapshot Guild Bank window (`MonraGuildBankFrame`), tab rail, logs, gold deposit/withdraw, tab edit popup. |
| 37 | `src/Merchant.lua` | `ns.Merchant` | Safe `SellJunk` (2-tier buyback order: `sure` then `unsure`), `AutoRepair` (guild bank then personal + top-up after junk sales). |
| 38 | `src/BagBar.lua` | `ns.BagBar` | Conceals Blizzard's extra bag slot buttons (`CharacterBag0..3Slot`, `CharacterReagentBag0Slot`, `BagBarExpandToggle`) and `KeyRingButton`. |
| 39 | `src/Slash.lua` | `ns.Slash`, `SLASH_MONRABAGSYSTEM*`, `BINDING_*` | `/eb` & `/easybags` commands and localized keybind labels. |
| 40 | `src/Conflicts.lua` | `ns.Conflicts` | External addon detection & `MonraConflictCenter` provider registration. |
| 41 | `src/Integrations.lua` | `ns.Integrations`, `_G.MonraBagSystemAPI` | Public API v2 (`conflictProtocol = 1`), Pawn registration, auto-open/close panel hooks (`Mail`, `AH`, `Trade`, `GuildBank`, `Crafting`, `Socketing`, `Character`). |
| 42 | `src/Dialog.lua` | `ns.Dialog` | Themed dialog primitives (`NewWindow`, `Card`, `Button`, `Tile`, `Check`, `ItemIcon`). |
| 43 | `src/FullBags.lua` | `ns.FullBags` | `UI_ERROR_MESSAGE` inventory-full prompt offering cheapest safe item to destroy (`MonraBagFullPrompt`). |
| 44 | `src/BagSwap.lua` | `ns.BagSwap` | Right-click bag item in bags when all 4 bag slots are full: empties smallest matching bag and equips the bigger one. |
| 45 | `src/GearReport.lua` | `ns.GearReport` | `/eb gearcheck` copyable report dialog (`MonraBagSystemGearReport`). |
| 46 | `src/SetupPreview.lua` | `ns.SetupPreview` | Live miniature bag/bank previews rendered inside the Setup Guide. |
| 47 | `src/Setup.lua` | `ns.Setup` | One-screen first-run Setup Guide (`MonraBagSetup`, `REV = 3`) + copy-link popup. |
| 48 | `src/IntegrationsPage.lua` | `ns.RegisterIntegrationsPage` | Settings > Integrations subcategory showing companion/external addon status & conflict center trigger. |
| 49 | `src/Panel.lua` | `ns.Panel` | Native WoW Settings category (`Esc > Options > AddOns > MonraBagSystem`) + `Categories`, `Custom colors`, `Selling gear`, and `Integrations` subpages. |
| 50 | `src/Main.lua` | `ns.eventFrame`, `ns.db`, `ns.accountDB` | `InitDatabases()`, `settingsRev` migrations, central event dispatcher, Addon Compartment registration. |

---

## 5. Task-to-File Quick Routing

- **Add/change a setting:** `src/Core.lua` (`DEFAULTS`) → `src/Panel.lua` (or `STATE_KEYS` in `tools/scenarios/30_settings_structure.lua`) → `src/Main.lua` (if migrating/resetting via `settingsRev`) → all 11 `src/locales/*.lua`.
- **Add/change a built-in category or junk rule:** `src/Categories.lua` (`DEFAULT_CATEGORIES`, `IsWhiteJunkClass`, `IsAutoQualityJunk`, `ClassifyItem`) → `src/locales/*.lua` → `tools/scenarios/24_*` / `32_*`.
- **Change bag/bank rendering or slot visuals:** `src/Slots.lua` (badges/borders/pools), `src/BagWindow.lua`, `src/BankWindow.lua`, `src/OfflineView.lua`, `src/GuildBankWindow.lua`, `src/ScrollSnap.lua`.
- **Change vendor selling or gear-sell pricing:** `src/Merchant.lua`, `src/GearSell.lua`, `src/Upgrades.lua`, `src/Categories.lua` (`IsProtectedFromSale`).
- **Change theme or colors:** `src/Palette.lua`, `src/Theme.lua`, `src/Panel.lua` (`COLOR_PART_BUTTONS`).
- **Change search syntax:** `src/Search.lua` + `search_tip` in `src/locales/*.lua`.
- **Change slash commands or bindings:** `src/Slash.lua`, `Bindings.xml`, `.luacheckrc`.
