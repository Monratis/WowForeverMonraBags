# WoW Forever Engine, Lua Compatibility, Taint & Safety Rules

## 1. Dual Lua Constraints (Lua 5.1 Parser + Trimmed Lua 5.4 Runtime)

Every file in `MonraBagSystem.toc` is tested against **both** compilers/rules (`tools/checklua.lua` and CI job `lua51` running `luac 5.1 -p`):

- **Syntax MUST be pure Lua 5.1:**
  - Forbidden: `goto`, `::label::`, floor division `//`, bitwise operators `& | ~ << >>`, `\z`, `\u{...}`, `\x..` escapes, `<const>` / `<close>` attributes.
  - Use `ns.HasBitOverlap(a, b)` (plain `% 2` / `math.floor(x / 2)` arithmetic in `src/Core.lua`) instead of `bit` / `bit32` / `&`.
- **Upvalue limit = 60 per function:**
  - Lua 5.1 fails to load any file containing a function with **> 60 upvalues** (`tools/checklua.lua` counts them via `luac -l -l -p`, subtracting `_ENV`).
  - Watch out in large UI builders (`Panel.lua`, `BagWindow.lua`, `BankWindow.lua`, `GuildBankWindow.lua`, `Categories.lua`, `Slots.lua`): extract section builders into file-scope helpers receiving a `ctx` table or arguments instead of closing over dozens of locals.
- **Trimmed Standard Library (`tools/checklua.lua` `SAFE` table):**
  - Only unguarded stdlib functions allowed:
    - `string`: `byte char find format gmatch gsub len lower match rep reverse sub upper`
    - `table`: `concat insert remove sort` (note: **no `table.unpack` without fallback!** Use `local unpackArgs = table.unpack or unpack`)
    - `math`: `abs acos asin atan ceil cos deg exp floor fmod huge log max min modf pi rad random randomseed sin sqrt tan`
    - `coroutine`: `create resume running status wrap yield` (no `coroutine.isyieldable`)
    - `os`: `clock date difftime time`
  - Guarded libs/globals (`utf8`, `bit`, `bit32`, `debug`, `io`, `package`, `unpack`, `loadstring`, `getfenv`, `setfenv`, `load`, `loadfile`, `dofile`, `require`, `rawlen`, `module`, `_ENV`) MUST be guarded with an `or` / `if` fallback (`IsGuardUse` in `tools/checklua.lua`) if ever referenced. `Search.lua` uses zero `loadstring`.

---

## 2. WoW Forever (`Interface: 16001`) API Quirks

1. **Money formatting:** WoW Forever lacks global `GetCoinTextureString`. Always use `ns.FormatMoney(copper)` → `C_CurrencyInfo.GetCoinTextureString(copper)` (or `GetMoneyString` where available).
2. **Closing Bank / Guild Bank on server:** Forever lacks global `CloseBankFrame` and `CloseGuildBankFrame` — hiding our UI alone leaves the NPC interaction stuck as "busy":
   - Bank (`BankWindow.lua`): call `C_Bank.CloseBankFrame()` with fallback to `_G.CloseBankFrame`.
   - Guild Bank (`GuildBankWindow.lua`): call `C_PlayerInteractionManager.ClearInteraction(Enum.PlayerInteractionType.GuildBanker)` with fallback to `_G.CloseGuildBankFrame`.
3. **Refundable purchase check:** `C_Container.GetContainerItemPurchaseInfo(bag, slot, isEquipped)` **requires** the boolean 3rd argument (`false` for bag items; `tools/sim/wow.lua` asserts `type(isEquipped) == "boolean"`).
4. **Bank tabs (`Offline.lua`):** `Enum.BankType.Account` (Warband Bank) is not supported; MBS uses `Enum.BagIndex.CharacterBankTab_1..9` and `C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character)` (falling back to `-1` and `6..12` if enum keys are absent).
5. **Worn gear and equipment sets (`Categories.lua`):** `charDB.wornGear` keeps the last 3 item IDs worn per equipment slot, and those are never auto-junked or auto-sold. Item locations from `C_EquipmentSet` are unreliable on Forever, so `BuildSetGearLookup` matches set membership by `itemID` across bags (and bank when open/read-only), plus `C_Container.GetContainerItemEquipmentSetInfo(bag, slot)` in `IsExcludedSlotOrProtected`.
6. **Disabling conflicting addons (`MonraConflictCenter.lua`):** Forever indexes per-character addon enable states by player GUID (`C_AddOns.DisableAddOn(folder, UnitGUID("player"))` + `C_AddOns.SaveAddOns()`), not character name.
7. **Secret values (`issecretvalue`):** Midnight/Forever APIs can return secret values from events (`ADDON_LOADED`, `ITEM_LOCK_CHANGED`, `GET_ITEM_INFO_RECEIVED`, `UI_ERROR_MESSAGE`, `PLAYER_INTERACTION_MANAGER_FRAME_*`), tooltips (`C_TooltipInfo`, `GameTooltip` text/colors), quest info, cooldowns, item counts/links, and `Auctionator`/`UnitClass`.
   - Always check `ns.IsSecret(val)` before comparing, indexing, or concatenating external/API values.
   - **Fail closed** on protections (`Merchant`, `GearSell`, `Categories`, `FullBags`, `Upgrades`): if quest/refund/quality/link data is secret or missing, keep the item rather than marking it junk or selling/destroying it.

---

## 3. Combat Lockdown & Taint Engineering

### Secure Item Button Wrapper Pattern (`src/Slots.lua`)
`ContainerFrameItemButtonTemplate` buttons are protected (`btn:IsProtected() == true`) in combat: calling `SetParent`, `ClearAllPoints`, `SetPoint`, `Show`, `Hide`, or `SetFrameLevel` on them during `InCombatLockdown()` causes blocked-action errors and taint.

- **How MBS solves it:**
  - `CreateSecureItemButton(parent)` creates a plain `Frame` (`wrapper`) and parents `MonraBagItemBtn<N>` (`ItemButton`, `ContainerFrameItemButtonTemplate`) inside `wrapper` with `btn:SetAllPoints(wrapper)` and `btn:Show()` permanently.
  - `wrapper:SetID(bagID)` supplies the bag ID (which Blizzard's template reads from `self:GetParent():GetID()`), while `btn:SetID(slotID)` supplies the slot ID.
  - All layout calls (`PlaceButton`, `SetSize`, `Show`, `Hide`, `ClearAllPoints`) operate on `Outer(btn)` (the **plain `wrapper`**), so moving, hiding, and reflowing grids work safely even during combat!
  - Window bag carriers (`_bagParents[bag]`, `_stickyParents[bag]`, `_bankParents[bag]`) exist solely to hold `bagID` when acquiring buttons.
  - Never mutate `btn:SetFrameLevel` during combat (`if not (wrapper and inCombat)`).
- **Pre-warming & Combat Preview Fallback:**
  - Out of combat, `Slots.PreWarmItemButtons(Data.ButtonPoolTarget(), _frame)` pre-creates `math.max(140, totalBagSlots + 40)` secure buttons.
  - If `Slots.AcquireItemButton` runs out during combat, it queues `_pendingPreWarm` and returns `nil`. Callers (`BagWindow`, `BankWindow`, `Keyring`) fall back to `Slots.AcquireDisplayButton` (non-protected, read-only) and keep `_dirty = true`.
  - When `HasLockedButtons()` is true in combat (`InCombatLockdown()` with active protected buttons), `BankWindow`/`Keyring` update counts/cooldowns/locks in place (`Slots.UpdateButtonCombatState` dims empty protected slots to `alpha = 0.18` instead of hiding them) and defer full rebuilds until `PLAYER_REGEN_ENABLED`.
  - On `PLAYER_REGEN_ENABLED`, `Main.lua` flushes pre-warm, rebuilds dirty/preview windows (`OnCombatEnded`), restores deferred Blizzard bag parking (`OnCombatEndedSync`), and queues `BagRouter`.

### Weak Metadata (`Slots.Meta(btn)`)
- **Never attach custom addon properties directly onto Blizzard item buttons** (e.g., `btn._myField = ...`), which taints Blizzard's container/tooltip/action handlers.
- Store all per-button state in `_meta = setmetatable({}, { __mode = "k" })` via `Slots.Meta(btn)`.

### Stashing Stock Blizzard Frames (Never `:Hide()`)
- Calling `:Hide()` on Blizzard's `ContainerFrameCombinedBags` / `ContainerFrame1..13`, `BankFrame`, or `GuildBankFrame` taints them and Blizzard re-shows them anyway.
- Instead:
  - `BagWindow`: reparents stock containers to hidden `_blizzHidden` (`ParkBlizzardContainers()`, deferred via `_syncPending` in combat, restored via `RestoreBlizzardContainers()` if yielding to another bag addon).
  - `BankWindow`: reparents `BankFrame` to hidden `_blizzStash` on open and restores `_origBankParent` on close.
  - `GuildBankWindow`: reparents `GuildBankFrame` to `_blizzStash` with `SetAlpha(0)` and `EnableMouse(false)` (re-checked via `C_Timer.After(0, StashBlizzardGuildBank)` in case `Blizzard_GuildBankUI` load-on-demand finishes after the event).
  - `BagBar`: conceals `CharacterBag0..3Slot`, `CharacterReagentBag0Slot`, `BagBarExpandToggle`, and `KeyRingButton` via `hooksecurefunc` on `Show`/`SetShown` and `OnShow`, retrying after combat if protected (`needsRetry`).

### ScrollSnap & Combat
- `ScrollSnap.lua` guards `content:SetHeight` / `scroll:SetHeight` with `CanResize(frame)` (skips resizing protected frames in combat while still allowing wheel scrolling).

### Anti-Money-Taint (`src/Offline.lua`)
- In `Offline.InitTooltipHook()`, `TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.SellPrice, ...)` renders vendor sell prices as plain text lines and returns `true`, preventing Blizzard's tooltip from embedding `MoneyFrame` widgets that taint bags and action bars.

### Guild Bank Tab ID Collision (`src/GuildBankWindow.lua`)
- Guild Bank tabs are numbered `1..8`, which **collide with player bag IDs `1..5`**.
- **Rule:** `GuildBankWindow.PlaceGuildSlotTile` MUST ALWAYS call `Slots.UpdateItemSlot` and `Search.Matches` with `isReadOnly = true` (`READ_ONLY`), even while the Guild Bank is open live! Live interactions (tooltip, click/split, drag, drop) are attached via `m.customOnEnter`, `m.customOnClick`, `m.customOnDrag`, `m.customOnReceiveDrag` on `Slots.AcquireDisplayButton`.
- **Snapshot preservation (`Offline.CaptureGuildSnapshot`):** Non-selected guild tabs return empty slot data until `QueryGuildBankTab(tab)` populates them. Only overwrite a tab's cached `entry.items` when `tab == currentTab or found > 0 or not prev`.

### Search Focus Guard (`src/Header.lua`)
- Every search `EditBox` (`BagWindow`, `BankWindow`, `OfflineView`, `GuildBankWindow`) must use `Header.RegisterSearchFocusGuard(searchBox, searchWrap, ownerFrame)`:
  - `SetAutoFocus(false)`, `OnEnterPressed` / `OnEscapePressed` / `OnHide` clear focus.
  - Singleton `_guardFrame` listens to `GLOBAL_MOUSE_DOWN` (clears focus if cursor is outside `searchBox` & `searchWrap`) and `PLAYER_REGEN_DISABLED` (drops focus immediately on combat entry).
  - `WorldFrame:HookScript("OnMouseDown")`, slot clicks, empty slot clicks, section headers, and sidebar clicks call `Header.ClearActiveSearchFocus(...)` so gameplay movement/ability keys are never eaten by the search box.

---

## 4. Automation & Destructive Action Safety

### Merchant Auto-Sell & Auto-Repair (`src/Merchant.lua`, `src/GearSell.lua`, `src/Upgrades.lua`)
- **Guards:**
  - `Merchant.SellJunk` refuses to run unless `_merchantOpen == true` (calling `UseContainerItem` away from a merchant would equip/use items).
  - Never touches items in specialty bags (`SpecialBags()`) or the reagent bag (`bag == 5 and FifthSlotFamily() ~= 0`).
  - `Judge()` protects: locked slots, pinned items (`Data.IsItemPinned`), equipment sets (`setGear`), `hasNoValue`, unopened lootable containers (`hasLoot`), quest needs (`QuestNeedsItem`), refundable vendor purchases (`IsRefundable`), profession tools (`PROFESSION_TOOL_IDS`), battle pets, and zero-price items.
  - **2-Tier Buyback Protection:** `Merchant.Scan()` splits sales into `sure` (grey items + manual `"Junk"` marks) and `unsure` (white junk, price-sold green/blue gear, obsolete quest items). `sure` items sell **first**; `unsure` items sell **last** and are printed by name (`sold_list`) so the vendor's 12-slot buyback tab keeps anything a rule sold.
  - **Upgrades (`Upgrades.lua`):** Both `Pawn` (`PawnShouldItemLinkHaveUpgradeArrow(link, false)`) and `GearQuestForever` (`GearScoreArrowDelta`) are queried regardless of whether their visual bag arrows are turned off. An explicit error or unready answer from Pawn is NOT treated as an upgrade for junk/gear selling (`IsSureUpgrade`), whereas secret links fail closed (`return true`).
  - **Price-based gear selling (`GearSell.lua`):** Requires `WhoWonThatAPI.GetItemValue` + recent `Auctionator` scan (`<= gearPriceMaxAge` hours) + per-item `Auctionator.API.v1.GetAuctionAgeByItemLink <= 1` day. Keeps items if `source == "disenchant"`, if bound when `sellBoundGear == false`, or if `math.floor(auction * 0.95) - vendor >= margin * 100`. Wrapped in `pcall` inside `Merchant.lua` so an external pricing error never aborts regular junk selling.
  - **Auto-Repair order:** Attempts Guild Bank repair first (respecting `CanGuildBankRepair`, `GetGuildBankWithdrawMoney`, `GetGuildBankMoney`, plus a `0.2s` personal follow-up if guild funds only partially covered repair), falls back to personal gold, or schedules `_pendingTopUpRepair` (`0.3s` after junk sales arrive) if gold was short before selling junk.

### Bag Routing, Sorting, Bag Swapping & Full-Bag Prompt
- **`BagRouter.lua`:** Moves one item per `0.15s` step out of general bags `0..4` into specialty bags (`1..4` via `ns.HasBitOverlap`) or reagent bag `5` (`isReagent` via `GetItemInfo` 17th return, caching `_refused[itemID]` if the reagent bag rejects it). Paused during combat, cursor held, any item panel open (`Data.IsAnyItemPanelOpen()`), active sort, `conflicts.Yields("bags.window")`, or `Data.Hold.active`.
- **`BagSorter.lua`:** Throttled client-side sorter (`0.06s` step, `MAX_STEPS = 250`) used when `useClientSorter` is on or `Data.HasLockedSlots()` is true. Never runs in combat, with cursor held, or during an open trade (`Data.IsItemPanelOpen("trade")`). Skips `Data.IsSlotLocked(bag, slot)`, consolidates matching stacks (only when `isBound` matches), places specialty/reagent items first, supports `sortToBottom`, and blacklists refused `(src, dst)` pairs in `run.blocked` after `ClearCursor()`.
- **`BagSwap.lua`:** On `RightButton` `PreClick` on a `Container` item when all 4 bag slots (`1..4`) are occupied and no vendor/mail/trade/bank/AH/guildbank/selection mode is active, holds the bag on cursor to suppress Blizzard's click, then in `PostClick` moves all items from the smallest same-family equipped bag (tracking the new bag if it was stored inside that bag!) into free general slots, polls until empty (`0.2s` x `25`), and equips via `PutItemInBag`.
- **`FullBags.lua`:** Listens to `UI_ERROR_MESSAGE` (`LE_GAME_ERR_INV_FULL` / `ERR_INV_FULL`) and offers the cheapest non-protected general-bag item (`value > 0`, never pinned, set, quest, refundable, profession tool, or key). Clicking `Keep` mutes prompts for `60s`.
