# Monra Bag System

Monra Bag System is a standalone replacement for the default bag and bank windows in **WoW Forever** (Midnight engine, Interface 16001). It has no dependencies and no minimap button. It is designed for a single character and keeps the inventory sorted into clear, readable sections.

## What it does

### Bags
- **All Items** view that groups your inventory into categories: Pinned Items, Recent Items, Item Set Gear, Armor, Weapons / Trinkets, Consumables, Trade Goods, Gear Enhancements, Camp Items, Professions, Quest Items, Special Bags, Miscellaneous and Junk.
- **OneBag** view (one grid for every bag) and **MultiBag** view (one section per bag).
- **Stack merging**: identical non-gear stacks (for example five stacks of 20) are shown as one tile with the total count, in both All Items and OneBag. Stacks are split again automatically at a vendor, bank, mailbox, trade or auction house.
- **Quivers, ammo pouches and profession bags** always get a section of their own in OneBag.
- **Sort on first open**: once per login, when you first open your bags, the addon runs the built-in bag sort, which moves ammo into quivers, herbs into herb bags and reagents into the reagent bag. It can be turned off in the settings.
- Search box, adjustable columns, slot size and spacing, item level and bind-type labels, quality-colored borders, and six color themes.

### Categories and pinning
- Drag categories in the sidebar to reorder or group them, rename them, change icons, hide them, or create your own categories.
- **Pinning**: middle-click an item, drag it onto the + tile, or use Pin Selection Mode. Pins remember upgrade tracks and pinned items are never sold as junk.

### Junk and vendors
- **Junk Marker**: mark any item as junk with the coin button in the header. Unmarking restores its previous category.
- **Sell Junk** skips pinned items, equipment-set items, special bags, refundable purchases and zero-value items.
- Optional **auto-sell of trash** and **auto-repair** (including guild bank funds) when you open a vendor.

### Bank
- A matching bank window with All Items categories, OneBank and per-tab views.
- A row of **bank bag slots** that shows which bag sits in each slot, lets you swap bags, and lets you buy the next slot.
- **Bank Snapshot**: your last bank contents are saved per character and can be viewed anywhere from the Bank entry in the sidebar or with /mbs bank. Item tooltips can optionally show how many you have in the bank.

## Commands

- /mbs - toggle your bags
- /mbs bank - open the saved bank snapshot
- /mbs options - open the settings
- /mbs reset - reset window positions
- /mbs conflicts - the "Who does what" window: features another addon also does, and who does them (/mbs conflicts list prints them, /mbs conflicts reset asks again)
- /mbs help - list commands

All settings are in Esc > Options > AddOns > MonraBagSystem.

## Notes

- Made for WoW Forever. It is not tested on other game clients.
- Settings and the bank snapshot are stored per character; window and category settings are account-wide.
- The addon is open source under the MIT license.
