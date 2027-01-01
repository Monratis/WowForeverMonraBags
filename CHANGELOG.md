# Changelog

## 0.2.1.138

- Character window: guard `SetCurrentTitle()` against `InCombatLockdown()` in the Titles flyout so switching or clearing a title during combat shows `ERR_NOT_IN_COMBAT` instead of triggering `ADDON_ACTION_BLOCKED`.

## 0.2.1.137

- Nameplates: in dungeons, `Name only` uses the game's name-only mode with class colors and an outlined readable font (`Plates.lua`, `HubPage.lua`).
- Aggro: tank detection respects healer pick and does not override explicit DPS/healer roles with a tank aura or stance.
- Group Finder: `Fresh` filter applies only to raids, and ready check / role poll buttons check group lead or assistant permissions.
- World map: added/updated Monra map panel and quest focus sync with Quest Buddy (`MapData.lua`, `MapPanel.lua`, `MapWindow.lua`, `WorldMap.lua`).
- Gossip: in controller mode, keeps the painted look while skipping layout mutations that can break gamepad ScrollBox navigation.
- Trainer: defensive icon restore for selected skill rows and window polish.

## 0.2.1.136

- Controller looting: out of combat, targeting a dead enemy mob (`[@target,harm,dead]`) lets `X` yield to the game to
  loot even before `softinteract` picks up the corpse, and the cross bar shows the loot icon for a targeted dead
  lootable mob too. Dead friendly players are unaffected.

## 0.2.1.135

- Controller buttons: when a saved spell ID is no longer known (e.g. an older rank replaced by a higher one such as
  Claw `1082` -> `3029`), cast the spell by name so the button uses your current rank instead of failing silently.
  Known spell IDs keep their exact rank.
- Changelog trimmed to recent entries so GitHub releases stay within the body size limit.

## 0.2.1.134

- Controller ground-target items (Cozy Sleeping Bag, campfire kits, campsite items, bombs and grenades) cast in one
  press at your feet (`[@player]`) or at the crosshair (`[@cursor]`) from pad face buttons, LB/RB layers, L3/R3,
  Quick Items, paddles, Smart quest item macro, and open bags (`X`). Beside a bank, vendor, mail, trade or auction
  house window, `X` in bags stays a normal right-click. Placing these items on game bar slots (D-pad / triggers) is
  refused with a clear message instead of storing a broken raw item.
- Nameplates (`Name only`): shows both first name and surname for WoW Forever players, uses a larger outlined readable
  font (`15 px`, `OUTLINE`, shadow, wider width) and brighter friendly color, and keeps the game's gamepad interact
  icon (`SoftTargetFrame`) visible above Flight Masters and other NPCs while Monra nameplates are active.
- Controller taint fixes: removed method hooks on `GamepadSharedUtility.InputBindingManager`,
  `GamepadMainActionBarFrame`, `AuctionHouseFrame`, and Blizzard sell frames (replaced with lightweight polling and
  a safe global `StaticPopup_OnClick` hook) to prevent `SetPreferredGamepadInteractTarget` blocked actions.
- Auction house watcher: avoids hijacking back to Buy on the first empty search read and tolerates scale rounding
  when keeping the game's window tucked away.
- Controller binding screen opened from the spellbook/macro window hides the source window cleanly and restores it
  after closing (never restoring into combat).
- Smart buff reminder: smaller medallion with larger outlined text (`UI.ReadableFont()`), bigger RB/RT glyphs, and
  ignores friendly NPC targets.
- Chat: defaults to the readable font (`Clear (all letters)`, `ARIALN.TTF` for Latin/Cyrillic and game fonts for CJK)
  with Polish letters, migrating previous default `"game"` once.
- Setup: blocks `ReloadUI()` during combat with a message instead of triggering a blocked action error.
- Additional fixes across bags, bank, auction buying, mail, crafting leveler, inspect, talent plan, aim/auto-target
  CVars, OpenGroup relay handling, death recap rounding, unit frames layout, flight timer saving, and build cleanup.
