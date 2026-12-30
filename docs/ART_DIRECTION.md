# Monra UI art direction (dressed Blizzard windows)

The starting point for any agent restyling a window in `modules/`. It was worked out on the Map & Quest Log window
(`modules/MonraUIWorld`: `MapArt.lua`, `MapPanel.lua`, `MapWindow.lua`, `WorldMap.lua`). That code is the reference;
this page says why it looks the way it does.

The direction is still being refined with the user. Treat it as the current baseline, not as a finished spec, and
update this page when the user accepts or rejects something.

## The look in one paragraph

GW2-style: dark painted surfaces, warm gold headings, soft light coming from the left, thin hairlines instead of
boxes. Content is calm and flat; nothing wooden, parchment or storybook from the game's own art shows through.

## Process the user expects

1. Show a mockup before building a new window or a rework, and wait for approval.
2. The game result has to look like the approved mockup, not merely closer to it.
3. Check every visual change with a simulator render (see `AGENTS.md`), using long texts, many rows, full reward
   lists and both collapsed and expanded states. Short sample data hides overlaps and clipping.
4. Say what the render could not show. The simulator has other fonts and none of the other addons' additions.

## Colours

| Use | Value |
|---|---|
| Headings, lit names, active bar | `Art.LIGHT` = `1, 0.93, 0.73` |
| Gold: glows, rules, zone names, edges | `Art.GOLD` (`Kit.GOLD`) |
| Body text | `UI.STYLE.text` |
| Secondary text, objectives | `UI.STYLE.dim` |
| Opaque ground over scrolling content | `0.045, 0.043, 0.048` |
| Flat button | ground `0.11, 0.105, 0.11`, 1 px top edge gold at 0.55 |

Quest titles in the game's own list keep their difficulty colour: it carries information.

## Type

GW2 UI's `headlines.ttf` (headings) and `menomonia.ttf` (body) when GW2 UI is on disk, else `STANDARD_TEXT_FONT`.
Always set them inside `pcall` with a fallback (`Art.Text`). GW2 UI's files are referenced, never shipped, and the
window must look right without them.

| Role | Size |
|---|---|
| Section caption | 15-17, headline face |
| Row name | 13.5-14 |
| Body text, row detail | 12 (3 px line spacing in long text) |
| Zone name | 12-13, gold, body face |

## Building blocks

- **Section caption** (`caption()` in `MapPanel.lua`, `band()` in `WorldMap.lua`): soft gold glow from the left
  (`Art.Glow`, alpha about 0.3) and a painted separator line under it. For the few top-level sections only.
- **Zone heading:** gold words followed by a thin gold rule (alpha 0.30). Lighter than a caption; use it for groups
  inside a list. A list of full caption bands looks heavy and was rejected.
- **Row:** mark in a left column, name on top, dim detail under it starting at the same x, hairline below from the
  text column (`1, 1, 1, 0.07`). No alternating bands, no boxes.
- **Selected / tracked row:** gold glow plus a 2 px `Art.LIGHT` bar at the left edge.
- **Mark** (`Art.Badge`): dark disc in a coloured ring with a number or ellipsis; a quest ready to hand in shows the
  game's gold `?` without the disc.
- **Buttons:** flat plate with a gold top edge.
- **Reward / item:** icon plus a flat plate (`1, 1, 1, 0.06`), name left-aligned. No wooden name frames.
- **Cut content:** fade into the ground colour, never a hard cut through an item. Anything laid over scrolling text
  needs an opaque ground.

## Rules of restraint

- No extra action buttons where a click on the row can do it (left click: act, right click: skip), with a tooltip
  that says so. "Lead me" / "Skip" buttons were rejected.
- No large hero cards: the "Next step" card had to shrink to the size of a slightly taller row.
- Do not add a number or label that another addon already writes in the same place (Quest Buddy writes its chain
  count on the right of a quest title).
- Integrate companion features into the window itself; no separate column beside it.

## Dressing without breaking the game

- Never replace Blizzard frames; restyle them, so other addons' calls and hooks keep working.
- Companions (Quest Buddy, OpenMap, GW2 UI) are optional: the window works without any of them.
- No `OnShow` scripts on children of game frames; drive redraws from our own clock or `hooksecurefunc`.
- Frames from pools are reused: keep our parts in a side table (`made[frame]`), and hide what no longer applies.
- After changing fonts in a game list, recompute row heights and call the list's `Layout()`, the way
  `spaceRows()` does.
- Register our textures in `UI.Skin.Ours`, or the common dressing strips them.

## Game menu (accepted as a mockup 2026-12-26, "ink")

- No frame and no boxes: torn canvas (`popup.tga`), title on `wash.tga`, each entry centred on a stroke of `ink.tga`, `stroke.tga` in gold under the one pointed at. Code: `modules/MonraUISystem/GameMenu.lua`.
- The user chooses from rendered mockups made of the addon's own textures, and expects the game to match the chosen one 1:1.
- Rejected for this menu: medallions with icons beside each entry, a canvas strip down the side of the screen.

## Bags and quest tracker (accepted 2026-12-27, mockups in `D:\ai\visuals\painted-theme`)

- Accepted: variant B, the Canvas theme of both addons.
- Bags: torn canvas with no seam, the bag in a ring beside the title, a gold stroke under the title and under each
  section heading (as long as its word), categories as ink tabs standing out of the window's left edge, rounded
  outlines for the search box, the tools and the slots. Code: `src/Painted.lua`.
- Quest Buddy: no window behind the tracker; each block on its own stroke of ink, the world shows between them;
  quest levels in rings of their difficulty colour, a finished quest with "?" and a gold stroke.

## Still open

- The quest list and quest page have not been accepted by the user in game yet.
- OpenMap's stitched map did not show in the user's game; the cause is unknown.

## Nameplates: aggro (accepted 2026-12-26)

- Aggro is a light round the plate, never a word or a percent. Damage and healers: full light with a rim = the enemy is on the player, weaker = close to pulling. Tank: faint while held, bright when getting away. The player picks its colour.
- Party and raid frames use the same light, inside the frame, on non-tanks only.
- The role is always detected, never a setting.
- Aggro colours must not look like the purple DoT piece on the bar.
- Quest progress is a tab on the right end of the bar.
- Aggro signals inform and never nag: nothing blinks or repeats, the vibration is one short tap, off by default.

## Group finder window (user's verdicts, 2026-12-26)

- Rejected: a strong gold band on the clicked row. The click is barely marked; what stands out (green line and
  "asked ... ago") is who has been written to or invited.
- Rejected: a brush stroke that ends in a straight cut. Both ends of `stroke.tga` are torn.
- Rejected: the game's role atlases on our paint. Tank, heal and damage are our own `role_*.tga`.
- Our large window is the default group finder.
- Rejected: exclusions on a separate page, and flat black / red boxes as the cells of a table. Accepted direction:
  the roles-and-classes table in the left column, role icons straight on the paint, a brushed red cross (`ban.tga`)
  over the one left out.
- Rejected: a window with near-square corners. The group finder has its own canvas (`canvas_wide.tga`), round and
  worn at the rim, reaching past the window so that nothing written lies on the rim. Height at most 75% of the screen.

## Auction house (mockups in `D:\ai\visuals\auction-house`, 2026-12-26)

- Rejected buttons: the bevelled `button.tga` plates, torn brush-stroke plates, bare words with a stroke under the main action, flat plates, pale GW2 UI plates with dark lettering.
- Accepted direction (`v5.py`): thin rounded outline on a dark translucent ground, soft gold light from the left on the main action. The user requires readable text on hover: the light stays at the left edge and ends before the word, a brighter 2 px outline and white lettering mark the button.
- The user wants room for more, other add-ons' pages included.
- Layout: the user chose A, the three columns (`all_screens.py`). Page names as bare words on the paint were rejected (they do not look clickable); proposal in `tabs.py`, awaiting a verdict: outlined tabs standing on the header rule, the open one taller and lit from below.

Built in 0.2.1.90 (`modules/MonraUITrade/Auction*.lua`): layout A with these buttons and tabs. Differences from the mockups that came from reading it in the game renderer: lettering has a soft shadow instead of an outline (the outline ran the letters together), quality colours are lifted towards white, and a "Game window" link stands above the tabs for other addons.

## Talent window and planner (mockups in `D:\ai\visuals\talent-plan`, 2026-12-26)

- Accepted: layout A (`a_painted.png`), one canvas for the trees and the path column on the right.
- Rejected: the planner on flat boxed columns; small dark talents without a rank; kind of square pictures inside a round ring (tree icons are round); gold lettering on a gold stroke and small grey print (unreadable).
- The column must not cost legibility: the window slides left first and shrinks only when it still cannot fit.

## Social window (mockups in `D:\ai\visuals\social`, accepted 2026-12-27)

- The user wanted our brush style and a shape close to the game's friends window: narrow and tall, the icon in a ring,
  status and BattleTag bar, two lines a row with "+" to invite, two buttons under the list, the pages as ink tabs
  hanging under the window, details and the rarer actions in a drawer beside it.
- Replaced: the wide window with a list on the left and a fixed column of buttons on the right.
- Code: `modules/MonraUISocial/SocialLook.lua` (pieces) and `SocialWindow.lua` (pages).

## Pet training (mockup `D:\ai\visuals\windows\pettrain.png`, built 2026-12-27, awaiting the in-game verdict)

- The painted frame with the paw, free training points large in the top right corner.
- The look is the first painted one (list left, three panels right, Teach bottom right); the user rejected the game
window showing inside ours ("as close to the previous version as possible", 2026-12-27). The game's window lies under
ours at alpha 0 and takes the clicks on its rows, filter and Train button; `PetGameWindow.lua` paints on top without
the mouse. There is no other way: the game refuses `BuyTrainerService` from an addon.
With a controller only the game's window shows: it holds the pad's focus.
- "Best beasts" page (added at the user's request, not mocked up first): the list by level on the left (S / A by
  attack speed; Forever's secret cat Ta'shkal is added by hand in the generator), one panel on the right with how to get the beast.
- Code: `modules/MonraUICharacter/PetWindow.lua`, `PetBeasts.lua`, `PetTraining.lua`; data via `tools/gen_pet_data.py`.

## Class and profession trainer (mockup accepted 2026-12-30)

- Two panels on the painted frame: the game's list on the left (categories as strokes), the picked skill on the right
  with its requirements, price and the money left after it. Profession: the rank bar across the top.
- The game's window lies under ours (`modules/MonraUI/TrainerDock.lua`, shared with pet training); with a controller
  only the game's window shows. Code: `modules/MonraUITrade/TrainerWindow.lua`.

## Inspect, stable, flight master, book, loot

Accepted as mockups (2026-12-27). All share the painted frame in `modules/MonraUI/Shell.lua`: torn canvas, a picture
in a ring, the title on a gold stroke, thin outline buttons.

- Inspect: the game's paper doll (figure in the middle, slots on both sides, weapons under it), the average item level
  in the header. Not a long table of slots.
- Stable: one narrow column; the pet's figure above, "With you" and "In the stable" under it, portraits in rings.
- Flight master: the map fills the window, the list lies over its left edge, a small card stands beside the pin.
  The whole continent is shown. Every flight point of it is listed and pinned, and one that cannot be flown to says
  why (not unlocked, no connection from here, not enough money); nothing to fly to at all is said over the map.
- Book: one narrow page like the game's, larger letters, short lines, page buttons at the bottom.
- Loot: a small torn canvas, each thing on a stroke of ink.
