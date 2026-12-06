# Changelog

## 0.2.0.1

- Release tooling: the simulator test runner now also works on Linux, so the GitHub release workflow can run it. Two luacheck warnings are fixed so the lint step passes.
- Build checks: CI now compiles every file with the real Lua 5.1 compiler (the version WoW parses), and the local check rejects functions over the 5.1 limit of 60 upvalues.

## 0.2.0

- Theme engine: six color themes (Dark, Midnight, Graphite, Forest, Crimson, Violet) selectable in Settings. Header, footer, sidebar, slots, search box, buttons and borders are recolored live; the accent can follow the theme.
- Options to hide Blizzard bag buttons 1-4, the reagent bag button and the bag bar expand arrow separately, keeping the main backpack button.
- Custom window background color (with reset) and a bar opacity slider for the header, footer and sidebar.
- Quest items: the big "!" over the icon and the oversized glow are replaced by a small quest badge in the top-right corner, a gold border, and a thin pulsing gold frame for quest items with an on-use effect.
- Item borders are configurable: colored quality border starts from a chosen quality (default uncommon, so white items stay plain), and quest and unusable borders can be toggled. Borders are thinner and softer.
- Junk icons now lose 70% of their color by default (adjustable slider) instead of being fully grey; existing profiles are switched on once.
- Fixed bank (and bag) scrolling: item buttons now sit under the scroll frame, so they are clipped and the mouse wheel works over them. Added a Bank columns setting.
- Fixed an error in Sell Junk at vendors: the refund check called `GetContainerItemPurchaseInfo` without its required third argument and read its result wrongly.
- Bank tab bar shows each purchased tab with its own icon and name, and "Purchase Bank Bag Slot" now asks for confirmation (showing the cost) before buying, and reports failures in chat.
- MonraBagSystem logo: new addon list icon and a small logo in the bag and bank window headers (can be turned off in Settings).
- Bank window: new "Deposit Reagents" button in the footer, and the colored outline around the window is gone. The header search box is shorter in both the bag and bank windows.
- Fixed the accent color dropdown in Settings, which read the wrong fields of the accent list.

## 0.1.1

- Unusable items are now marked by a soft red tint on the icon itself and a milder red border, instead of a red overlay that covered item level, bind and stack badges.
- Fixed unusable-item check caching a wrong "usable" result when item tooltip data was not loaded yet.
- Removed unused repair-tracking state and the `PLAYER_MONEY` merchant hook.

## 0.1.0

- Initial release of MonraBagSystem for WoW Forever (Interface `16001`).
- Dark Grid bag and bank frames with All Items categorized view, OneBag, and MultiBag.
- Item pinning via middle-click, `+` drag/click tile, and Pin Selection Mode, with upgrade-track-aware pin keys and protection from vendor selling.
- Junk Marker mode in the header coin button (plus drag-to-Junk, previous category restore on unmark, desaturation/coin badges, and safe Sell Junk sweep).
- Built-in merchant automation: Auto-Sell Trash (grey items + Junk Marker items) and Auto-Repair (personal or guild bank funds).
- Reworked Bank window with shared categories/search/Junk Marker plus an always-available single-character Bank Snapshot view (`/mbs bank` or Bank entry in the sidebar) and optional bank item count in tooltips.
- Native WoW Settings panel (`Esc > Options > AddOns > MonraBagSystem`) with no minimap icon.
