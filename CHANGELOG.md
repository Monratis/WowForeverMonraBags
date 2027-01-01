# Changelog

## 0.2.1.139

- Bag bar: hide Blizzard tutorial pointers and `HelpTip` popups anchored to stock bag frames (such as the stuck reagent bag notification) while `MonraUIBags` owns the bags, leaving other tips untouched and respecting `YieldsWindow()`.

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
