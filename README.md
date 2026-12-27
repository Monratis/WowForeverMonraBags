<p align="center"><img src="logo.webp" alt="Monra UI logo" width="280"></p>

# Monra UI

A clean, standalone bag and bank replacement addon for **WoW Forever** (Midnight engine, Interface `16001`) with a dark interface, built with zero external dependencies.

## Features

- **All Items Category Grid** - Organizes your inventory into clear sections (*Pinned Items*, *Item Set Gear*, *Armor*, *Weapons / Trinkets*, *Consumables*, *Trade Goods*, *Gear Enhancements*, *Camp Items*, *Professions*, *Quest Items*, *Special Bags*, *Miscellaneous*, and *Junk*; *Recent Items* can be switched on in the settings), plus *OneBag*, *Plain bag* and *MultiBag* views.
- **Stack Merging & Special Bags** - Identical non-gear stacks are shown as one tile with the total count in *All Items* and *OneBag* (split again at vendors, bank, mail, trade and auction house). Quivers, ammo pouches and profession bags get their own section in *OneBag*, and the first time the bags open after login the built-in bag sort runs once to fill them.
- **Category Management** - Drag and drop categories in the sidebar to reorder or group them, rename categories/groups, change icons, hide sections in *All Items*, or create custom categories (`+ Add Category`).
- **Item Pinning** - Pin important items via Middle-Click, dragging onto the `+` tile, or clicking `+` to enter *Pin Selection Mode*. Pin keys preserve upgrade tracks (`itemID + bonusIDs`) and pinned items are protected from vendor junk selling.
- **Junk Marker & Safe Sell Junk** - Click the header coin button to enter *Junk Mark Mode* (or click with an item on your cursor / drag to *Junk*), with automatic restoration to the item's previous category on unmark, faded junk icons, and safe `Sell Junk` at merchants (skips pinned items, equipment sets, special bags, zero-value items, and refundable purchases).
- **Auto-Sell Trash & Auto-Repair** - Automatically repairs gear (guild bank funds first) and sells grey + Junk Marker items when visiting a merchant. White junk and gear offered by price are sold too and named in chat.
- **Reworked Bank & Always-Ready Bank Snapshot** - Matching dark Bank window with *All Items* categories, *OneBank*, individual tabs, right-click deposit/withdraw routing, and a row of bank bag slots that shows the bag in each slot and lets you buy the next one. Your latest bank snapshot is saved automatically per character and can be viewed anytime from the **Bank** button at the bottom of the bag window or `/eb bank` (plus bank counts on item tooltips).
- **No Minimap Clutter, short settings** - One page in **Esc > Options > AddOns > Monra UI** (or `/eb options`) holds what players change in their first week: default view, theme, scale, hiding the Blizzard bag bar, auto-open, auto-sell, auto-repair and language. *Categories* and *Custom colors* subpages hold the rest; the window columns follow the window size (drag the corner grip).

## Groups from other layers (OpenGroup)

Monra UI's large group finder also shows groups from other layers. It speaks the network protocol of the
[OpenGroup](https://github.com/openmap-world/opengroup) addon: hidden addon whispers between players who run OpenGroup
or this finder. The message format is taken from OpenGroup (MIT License, Copyright (c) 2026 OpenGroup contributors, see
[OPENGROUP-LICENSE.txt](modules/MonraUISocial/OPENGROUP-LICENSE.txt)). Thank you to its authors.

While it is on, those players (and, to find more of them, players you mouse over, whisper or see posting a group,
who notice nothing unless they run it) learn your name, level and layer, and when you list your group in the game's Group Finder
also your class, roles and the places you listed for. Like OpenGroup, your client also passes other players' Trade and
LookingForGroup lines on to the next player in its network (hidden whispers; Monra UI does not show them). Nothing is ever posted in a chat anybody reads.
It also shares, as OpenGroup does, the groups your Group Finder search found and the buy, sell and group posts of your
layer; both can be switched off on their own under **Other layers**. Turn it off with
**Other layers** at the bottom of the finder window (it is on by default; a chat line says so once).

To find each other, the same hidden hello also goes to your guild, party or raid, friends and Battle.net friends, and
players who run the network learn the names and layers of other players known to run it. Passed-on chat lines carry
their authors' names and class. **Ask** on a group from another layer sends its leader your class, level and roles.
After switching off, goodbyes keep going out for a minute or two. With OpenGroup installed, Monra UI sends nothing and only shows
OpenGroup's lists.

## Pet training

Monra UI's pet training window shows which beasts teach a wild ability and where they live. That data comes from
[Tamed](https://github.com/moody/Tamed) (MIT License, Copyright (c) 2021-2026 moody, see
[TAMED-LICENSE.txt](modules/MonraUICharacter/TAMED-LICENSE.txt)). The best beasts to tame are picked by attack speed
from [BeastAndBow](https://github.com/MrDesolass/BeastAndBow) (MIT License, Copyright (c) 2025 MrDesolass, see
[BEASTANDBOW-LICENSE.txt](modules/MonraUICharacter/BEASTANDBOW-LICENSE.txt)) and placed on the map with
[pfQuest](https://github.com/shagu/pfQuest) (MIT License, Copyright (c) 2017-2021 Eric Mauser, see
[PFQUEST-LICENSE.txt](modules/MonraUICharacter/PFQUEST-LICENSE.txt)). Thank you to their authors.

## Commands

- `/eb` (or `/easybags`) - toggle your bags
- `/eb bank` - open the saved Bank Snapshot view
- `/eb options` - open WoW Settings > AddOns > Monra UI
- `/eb reset` - reset window positions and sizes (`/eb reset categories` restores the default categories)
- `/eb clear` - forget the saved Bank Snapshot
- `/eb conflicts` - the "Who does what" window: features another addon also does, and who does them (`/eb conflicts list` prints them, `/eb conflicts reset` asks again)
- `/eb help` - show available commands

## Development

- `check.ps1` runs syntax checks, Lua 5.1/5.4 game compatibility checks, import checks, load tests, locale verification, and simulator scenarios.
- `build.ps1` packages `dist/MonraUIBags-v<version>.zip` and `dist/MonraUIBags.zip`.
- Developer & AI architecture documentation: [docs/README.md](docs/README.md).

## License

[MIT](LICENSE)
