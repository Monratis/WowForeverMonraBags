# Cross-Addon Integrations, Conflicts, Locales & Testing

## 1. Companion Addon Ecosystem (`src/Integrations.lua`, `src/Companions.lua`, `src/Upgrades.lua`)

`MonraBagSystem` has **no `## Dependencies`** on any other addon (only `## OptionalDeps` in `MonraBagSystem.toc`). All cross-addon calls happen at runtime inside `pcall` and fall back silently if a companion is missing or throws.

### Published API: `_G.MonraBagSystemAPI` (`version = 2`, `conflictProtocol = 1`)
- `SellsJunk()`, `Repairs()` → booleans (used by `QuestTrackerPro` so it yields auto-sell/auto-repair).
- `IsItemPinned(itemIDOrLink)`, `IsJunk(itemIDOrLink, quality)` → booleans.
- `GetBankCounts()` → copy of `{ [itemID] = count }` from `bankSnapshot`, or `nil`.
- `GetFreeSlots()` → `free, total` over general bags `0..4` only (excludes specialty bags and reagent bag `5`).
- `GetItemCounts(itemIDOrLink)` → `bags, bank` (cached per bag update in `_bagCounts` via `Integrations.ForgetBagCounts()`).
- `ShowsBankCountTooltip()` → boolean (true when MBS or a chosen external addon renders bank counts in item tooltips).
- `GetTheme()` → `{ accent = { r, g, b, 1 } }` and `OnThemeChanged(fn)` (notifies only on actual accent/theme key changes).
- `ToggleBags()`, `ToggleBank()`, `ToggleGuildBank()`, `ToggleKeyring()`, `OpenOptions()`.
- `GetHandledConflicts()` → returns `ns.Conflicts.Entries()` array of `{ feature, owner, off, auto, note }`.

### Consumed External Addons
1. **`QuestTrackerProAPI` (`Companions.lua`, `Merchant.lua`):**
   - `QuestState(itemID)` → `"needed"` | `"starts"` | `nil` (cached in `_questState`, refreshed on `OnQuestLogChanged` with a `0.5s` burst settle that only redraws windows if a visible item's state or native quest flag changed).
   - `IsObsolete(itemID)` → only queries items with `classID == Enum.ItemClass.Questitem (12)`, never marks an item obsolete if `QuestState(itemID) ~= nil`.
   - `OpenCleanup()` → `"Clean up"` button on `Quest Items` and `Junk` section headers.
2. **`WhoWonThatAPI` (`Companions.lua`, `GearSell.lua`, `FullBags.lua`):**
   - `ItemValue(link)` → `value, source` cached `300s` (`10s` retry on `nil`, bounded at `2000` entries).
   - `ContainerValue("bags" | "bank")` → cached & throttled (`TOTAL_GAP = 2s`), pushes late update via `win.UpdateValue()`.
   - `IsSuggestedJunk(link)` → `< 5000` copper (`50s`) in Junk Mark Mode.
3. **`Pawn` & `GearQuestForever` (`Upgrades.lua`, `Integrations.lua`):**
   - `Integrations.RegisterPawn()` registers `RefreshAll` callback with `PawnRegisterThirdPartyBag`.
   - `Upgrades.HookGearQuest()` hooks `GearQuest.Indicator.ScheduleRebuildCache` and `ApplyArrowVisibility` (`1s` coalesced refresh).
   - `Upgrades.Check(link)` respects Pawn/GearQuest arrow visibility settings; `Upgrades.IsSureUpgrade(link)` ignores arrow visibility settings for safe selling.
4. **`Auctionator` (`GearSell.lua`):**
   - Reads `Auctionator.SavedState` (or `AUCTIONATOR_SAVEDVARS`) scan timestamps (`TimeOfLastReplicateScan`, `TimeOfLastBrowseScan`, `TimeOfLastGetAllScan`) and `Auctionator.API.v1.GetAuctionAgeByItemLink`.

---

### Sections in the crafting window (`modules/MonraUICharacter/CraftWindow.lua`)

Another addon adds its own lines under "Where to get it" with one function in a global table. Load order does not
matter; the window reads the table each time it draws.

```lua
MonraCraftSections = MonraCraftSections or {}
MonraCraftSections["My Addon"] = function(recipeID, outputItemID)
    return { "a line", { text = "a line to click", onClick = function() end } }
end
```

Up to 10 lines per addon; a function that errors is reported and skipped. `MonraCraftFrame:Refresh()` redraws after
the addon's data changes (the frame exists once the window module has loaded).

## 2. Conflict Handling & Canonical Shared Library

### Sibling Automatic Hand-Over vs External Choice (`src/Conflicts.lua`)
- **Sibling addons** (`QuestTrackerPro`, `WhoWonThat`): never prompt the user. Owners are fixed by `D:\ai\INTEGRATION_CONTRACT.md`:
  - `MonraBagSystem` owns `vendor.autoSell`, `vendor.autoRepair`, `tooltip.bankCount`, `bank.snapshot`.
  - `QuestTrackerPro` owns `tooltip.questItemNeed`, `tooltip.partyQuestProgress`.
- **External addons** (`EXTERNAL` table in `src/Conflicts.lua`, covering `EllesmereUIQoL`, `EllesmereUIBags`, `Leatrix_Plus`, `ElvUI`, `Tukui`, `NDui`, `Scrap`, `Vendor`, `Dejunk`, `Peddler`, `Syndicator`, `BagSync`, `Altoholic`, `Baganator`, `Bagnon`, `Combuctor`, `AdiBags`, `ArkInventory`, `BetterBags`):
  - Never disable an external addon automatically without asking. Present choices in the shared `"Who does what"` window (`MonraConflictCenter`).
  - Choices persist per character (`ns.db.conflictChoices[id] = "us" | "them"`), and any overwritten external live setting (`EllesmereUIDB`) is saved in `ns.accountDB.conflictRestore` so reverting to `"them"` or resetting restores it.
  - Whole-addon externals (`whole = true`, e.g., `Bagnon`, `Baganator`, `EllesmereUIBags`) pass `offFolder` so `MonraConflictCenter` disables them per character via `C_AddOns.DisableAddOn(folder, UnitGUID("player"))`.
  - When `Conflicts.Yields("bags.window")` is true, `BagWindow`, `BankWindow`, `GuildBankWindow`, `BagRouter`, `BagSorter`, and `BagBar` step aside (`/eb` still opens MBS manually).

### Critical Rule for `libs/MonraConflictCenter.lua`
- **NEVER edit `libs/MonraConflictCenter.lua` inside this repository.**
- Its canonical source lives at `D:\ai\shared\MonraConflictCenter.lua` (see `D:\ai\INTEGRATION_CONTRACT.md`).
- Changes must be made in the canonical file, bumping `MINOR`, and copied byte-identically into all three addons (`MonraBagSystem`, `QuestTrackerPro`, `WhoWonThat`).

---

## 3. Localization (`src/Locale.lua`, `src/locales/*.lua`, `tools/checklocales.lua`)

- Usage: `L("key")` or `L("key", arg1, arg2)`. `Locale.lua` wraps `string.format` in `pcall` with integer rounding fallback.
- Supported locales (`MonraBagSystem.toc` order): `enUS` (base), `plPL`, `deDE`, `frFR`, `esES` (also handles `esMX`), `itIT`, `ptBR`, `ruRU`, `koKR`, `zhCN`, `zhTW` (`enGB` maps to `enUS`).
- **Rule enforced by `tools/checklocales.lua`:** Every key in `enUS.lua` must exist with the exact same type and exact same `%s` / `%d` format specifier sequence in **all 10** other locale files, and no extra/orphaned keys may exist outside `enUS.lua`.
- Note: Non-ASCII characters in `Locale.lua` and locale files use UTF-8 or decimal escapes (`\195\167`), and must always remain valid Lua 5.1 string literals.

---

## 4. Verification Suite (`check.ps1`) & Simulator (`tools/sim/`)

Run from repo root before any build or deploy:
```powershell
powershell -ExecutionPolicy Bypass -File check.ps1
```

### What `check.ps1` Verifies (must exit `0`)
1. **Syntax (`luac -p`):** Compiles every `.lua` file listed in `MonraBagSystem.toc`.
2. **Game Lua (`lua tools/checklua.lua`):** Rejects Lua 5.3+ syntax/escapes, unguarded non-Forever stdlib functions/libs, and any function exceeding **60 upvalues** (`luac -l -l -p`).
3. **Luacheck (`luacheck src modules --formatter plain`):** Matches CI lint rules in `.luacheckrc` (zero warnings allowed). Update `.luacheckrc` whenever referencing new WoW globals.
4. **Cross-file import check:** Parses top-level `local` names across all `.toc` files and inspects `luac -l -l -p` `_ENV` reads to catch missing `local X = ns.X` imports or missing exports.
5. **Load test (`lua tools/loadtest.lua`):** Loads all `.toc` files in exact order with a permissive stub `_G` (keeping `MonraConflictCenter` unstubbed) and verifies no `local X = ns.X` evaluates to `nil`.
6. **Locale check (`lua tools/checklocales.lua`):** Checks all 10 translations against `enUS.lua`.
7. **Simulator scenarios (`lua tools/sim/run.lua`):** Runs all 36 scenarios under `tools/scenarios/`.

### Running Targeted Scenarios & Writing New Ones
Run a single scenario (substring match on filename):
```powershell
lua tools/sim/run.lua 30_settings
```

`tools/sim/wow.lua` (`Wow.new(opts)`) simulates a WoW Forever `16001` client with widgets, frames, events, timers, containers, item catalog, equipment sets, currencies, merchant, bank, tooltip hooks, and `Settings`.
- **Key client methods & fields:**
  - `c.load(".")`: loads `.toc` files in order, fires `ADDON_LOADED` ("MonraBagSystem") and `PLAYER_LOGIN`.
  - `c.setItem(bag, slot, itemID, extra)`: seeds bag/bank slot (`bag` `0..5`, bank tabs `101..109`).
  - `c.fire(event, ...)`: dispatches event to registered frames.
  - `c.advance(dt)`: advances `c.now` and executes due `C_Timer.After` timers (`c.advance(0)` flushes next-frame `After(0)` callbacks!).
  - `c.slash(cmd)`: invokes `/eb <cmd>`.
  - `c.tooltipFor(itemID)`: invokes registered `TooltipDataProcessor.AddTooltipPostCall`.
  - `c.frames`: tracks every created widget (`#c.frames` is used by scenario `30_event_coalescing_and_pools.lua` to assert zero widget allocations on warm refreshes).
  - Pre-seed SavedVariables via `opts.accountDB` / `opts.charDB` (tip: pass `accountDB = { setupRev = 3 }` if you don't want the setup guide timer firing during unrelated tests).

---

## 5. Build, CI, Versioning & Local Deployment

### Local Build & Deploy
1. **Check & Package:**
   ```powershell
   powershell -ExecutionPolicy Bypass -File build.ps1 -Check
   ```
   Produces `dist/MonraBagSystem-v<version>.zip` and `dist/MonraBagSystem.zip`, and verifies every `.toc` entry is present in the ZIP. (Add `-Strict` to fail if `CHANGELOG.md` lacks `## <version>`.)
2. **Deploy to WoW Forever:**
   Replace **only** `G:\World of Warcraft\_forever_\Interface\AddOns\MonraBagSystem` with the extracted contents of `dist\MonraBagSystem.zip` (cleaning stale files inside `MonraBagSystem\` only; never touch sibling addon folders or `WTF`).
3. **In-game test:** Tell the user to `/reload` (or restart the game client if `MonraBagSystem.toc` or `Bindings.xml` changed).

### File Sync Rules
- Adding/renaming `.lua` files → update `MonraBagSystem.toc`.
- Adding non-addon repo files/folders (like docs or helper scripts) → keep `.pkgmeta` `ignore:` updated so BigWigsMods packager excludes them from CurseForge releases.
- Adding packaged root assets → update `$filesToInclude` in `build.ps1` and check `.github/workflows/package-and-release.yml`.
- **Git hooks:** `.githooks/pre-commit` and `.githooks/pre-push` run `check.ps1` automatically (`git config core.hooksPath .githooks`).

### CI & Release Metadata (`.github/workflows/package-and-release.yml`)
- **Jobs:** `lint` (Lua 5.4 syntax, `checklua.lua`, `loadtest.lua`, `checklocales.lua`, `.toc` vs `CHANGELOG.md` version check, `tools/sim/run.lua`, `luacheck src modules`), `lua51` (`luac 5.1 -p` on every file), `package` (`BigWigsMods/packager@v2` + ZIP `.toc`/`Bindings.xml` check).
- **Versioning rule:** Only bump versions/tags when asked:
  - Update `## Version:` in `MonraBagSystem.toc` and add matching `## <version>` section in `CHANGELOG.md`.
  - Small increments use 4-part versions (e.g., `0.2.1.35`); tag `v<version>` must equal `.toc` `## Version:` exactly.
  - Never commit, push, tag, or publish to CurseForge unless explicitly instructed by the user.
