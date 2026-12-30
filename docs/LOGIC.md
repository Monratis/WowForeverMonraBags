# Monra UI: how it works

## Addons
One core and modules, each an addon of its own. All ship from this repo and one CurseForge project
(`.pkgmeta` `move-folders`, `build.ps1`).

| Addon folder | Source | What it draws |
|---|---|---|
| `MonraUI` | `modules/MonraUI` | core: saved settings, module switches, settings window, hub page, "Who does what" |
| `MonraBagSystem` | repo root | EasyBags (folder and saved variables kept from before) |
| `MonraUIUnitFrames` | `modules/MonraUIUnitFrames` | player, target, target of target, pet, focus, cast bars, auras, power block |
| `MonraUIRaidFrames` | `modules/MonraUIRaidFrames` | party column, raid header |
| `MonraUIHealer` | `modules/MonraUIHealer` | click casting, tank frames, healing with a controller |
| `MonraUIBuffs` | `modules/MonraUIBuffs` | missing buffs on the left click |
| `MonraUINameplates` | `modules/MonraUINameplates` | nameplates over the game's own (left unseen, so clicks work): threat, casts, debuffs, quest progress; `db.ui.nameplates` |
| `MonraUIActionBars` | `modules/MonraUIActionBars` | 8 action bars, pet and stance bars, XP, gamepad cross bar |

Every module depends on `MonraUI` (which depends on `MonraLibraries`) and has `## Group: MonraUI`.

## How a module plugs in
The core sets the global `MonraUI` (`UI`, `say`, `InitDB`, `Ready`). A module does `local F = MonraUI`, puts its
table on `F.UI` (`UI.Units`, `UI.Bars`, `UI.Pad`) and calls `UI.Module(key, build)` with `key` = `units`, `group` or
`bars`. The unit button shared by unit and raid frames lives in the core (`Frames.lua`, `UI.Frames`), so either frame
module works without the other.

## On and off
- The player switches by clicking: the Monra UI page in Monra Addons (Esc menu) or the General page of the settings
  window (which also has the per-bar settings, portraits and "Reset places"). Chat commands are extras.
- A module is **on** when its addon is enabled for the character and its flag in `db.ui` is set (EasyBags has no flag).
- Switching off disables the whole addon for the character (the game names it by GUID) and clears the flag;
  switching on enables it and sets the flag. A popup offers the reload that applies it.
- EasyBags depends on the core: switching `MonraUI` off stops the bags too.
- Frame modules start off (`units`, `group`, `bars` = false), so a new install changes nothing on screen.
- Earlier builds had a master switch `db.ui.enabled`; `UI.DB()` folds it into the three flags once. A controller
  player who had the frames on keeps the cross bar (`bars` is set).

## Build
At `PLAYER_LOGIN`, or when that fight ends if login was in combat (secure frames cannot be made in one), `Init.lua`
calls the builders whose flag is set; a failing builder does not stop the others. Under the Gamepad UI the Action Bars
module builds the cross bar instead of the keyboard bars, and only if both `bars` and `pad` are on.

## Saved settings
`MonraUIDB` per character, key `ui`: flags (`units`, `group`, `bars`), `pad`, `portraits`, `frames[unit]`,
`barSettings[n]`, `look`, `pos`, `conflicts`. On the first run `MonraUtilitiesDB.ui` is copied if Monra Utilities is
loaded then (the first builds lived there).

## Healer
Depends on the raid frames and draws on their buttons (`UI.GroupButtons`); switching it on switches them on.
- **Clicks:** a grid of left, right, wheel click, wheel up, wheel down, buttons 4 and 5, each plain or with Shift,
  Ctrl or Alt. `db.heal.clicks["<mod><button>"]` holds a choice: a spell (highest rank: cast by name; a picked rank:
  cast by its spell id), an item, a macro, target or menu. Written as secure attributes on party, raid and tank
  buttons; the wheel is bound only while the cursor is on a frame. Unbound left click targets, unbound right click
  opens the menu.
- **Keys:** `db.heal.keys[i] = { key, spell }`. While the cursor is on a group or tank frame the keys are bound to it
  (a wrapped OnEnter/OnLeave), as clicks named `hover<i>`; elsewhere they keep their normal job.
- **Tank:** the picked name (`db.heal.tank`), else members with the TANK role or raid main tank; up to two frames.
- **Pad:** `db.heal.pad` (`hold` and four sets of four choices: plain, with each of the two back buttons that are not
  `hold`, and with both; they work like Shift and Ctrl with the mouse). Holding `hold` binds the D-pad, the left bumper
  and the face buttons for that time only, in a restricted snippet: the highlight starts on the tank, up and down
  walk, left and right jump five in a raid, the bumper returns to the tank. Bound only under the Gamepad UI.
- Spells, units and the tank change only out of combat; a change in a fight waits for its end.
- Health cannot be compared by addon code, so nothing picks the most injured.

## Picking with a controller
`modules/MonraUI/Selector.lua`, used by the healer and the buffs, each working without the other. No button is the
hold button until the player picks one (a held button is taken away from the game). Holding the hold
button (`db.heal.pad.hold`) walks a highlight over tank and group frames, alone over the unit frames. The face buttons
cast the healer's spells; out of combat a unit that is missing buffs gets those on A, B, X, Y instead, in the order of
its icons. With only the buffs on, the hold button is given back to the game during a fight.

## Buffs
A module of its own for every class with a buff; needs no healer. Out of combat, a group or tank frame whose player lacks a buff the class has, knows, can use and reach shows its icon and the
plain left click casts it, with the icon beside the frame (a speck in the corner of a raid button). The player,
target, focus and pet frames show none: the player's buffs are by the map. A paladin: for warriors, hunters, druids, shamans and paladins, who may want different
blessings, the frame shows each missing one as an icon and the player clicks it; rogues and casters get the obvious one
on the left click. Only the paladin's own blessing counts as already there. The click's own job comes back as combat starts. Self buffs only on the player. Thorns goes to the player and to tanks unless switched off. One-of-a-kind self buffs (mage and warlock
armor, hunter aspects) show every known variant to pick from. Aspects are off by default: hunters swap them all the time. With a controller, the player's own missing buffs are on a held button (`db.buffSettings.selfPad`, off until the player picks a
trigger or the right bumper: the gamepad keeps its buttons): nothing shows until it is held, the face buttons cast, and it is bound only out of combat and only
while something is missing. Without that button: when neither the player frame nor a group frame shows the player, their own
missing buffs are a small movable bar (`MonraUI_SelfBuffs`). With several missing, the left
click gives the first and each has an icon. Switches on
the "Buffs" page (`db.buffSettings`).

## Another addon doing the same
`Conflicts.lua` registers with MonraConflicts (folder `MonraUI`) only when a module of ours and the matching
EllesmereUI module are both loaded. Picking ours disables theirs for the character; picking theirs clears our flag
(our addon stays loaded). Only EllesmereUI's unit frames, raid frames and action bars are covered, not ElvUI,
Bartender or Dominos.

## Releasing
The Monra UI page in the Esc menu comes from MonraLibraries (`Libs/Hub.lua`): release it together, or players with an
older library get no page.

## Combat and secret values
Health, power, names and cast times may be hidden from addons in a fight: they only go straight into widgets, never
into comparisons or arithmetic (`UI.Secret`; the raid marker is only checked for presence). No protected frame
changes in combat.

## Checking
`luajit tools/checklua.lua`, `tools/loadtest.lua`, `tools/checklocales.lua`, `tools/sim/run.lua` cover EasyBags. The
frames are only checked in wow-ui-sim (scenes in `wow-ui-sim/monra/scenes/ui*.lua`), not in the real game. CI only
compiles `modules/`; it does not lint or load them.
