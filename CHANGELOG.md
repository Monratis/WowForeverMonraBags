# Changelog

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

## 0.2.1.133

- Hunters: switching the aspect off also switches off the one cast in a fight, unless you picked that one yourself.
- A picked armor or aspect you have not learnt yet no longer silences the reminder; it offers what you have.
- Mages: with any armor wanted, the frames show both to choose from again; the list no longer says it twice.

## 0.2.1.132

- Buffs page: pick which armor or aspect you are reminded of, and set every buff separately for dungeons and raids.
- Hunters: Aspect of the Cheetah out of combat (Hawk in dungeons and raids), and the Smart buff key casts Aspect of
  the Hawk in a fight. Change any of it on the Buffs page.

## 0.2.1.131

- Smart buff reminder: no longer asks you to renew a buff that is still fresh. It shows for a missing buff, or one
  with less than two minutes left. The Smart buff key still renews your own buff on a friendly target you picked.
- A new look for the reminder: a round medallion with a gold ring, the name of who needs the buff under it, then
  how to cast it.

## 0.2.1.130

- Trainer window: the game's own list lies inside ours, so clicks on skills work; flat rows, no second frame around it.
- Smart buff reminder: a proper button look (gold-edged plate, hover and press), with the way to cast it under it.
- Smart buff: Thorns go to the tank, and to you only while nobody else tanks (the same tank the frames mark); a buff
  somebody else already has on a player is left alone, only your own is renewed, on a friendly target you picked.

## 0.2.1.129

- The Smart buff reminder now starts just right of the middle, clear of the controller crosshair and your character.

## 0.2.1.128

- The Smart buff reminder starts in the middle of the screen; where you moved it in Edit UI, it stays.

## 0.2.1.127

- Controller: out of a fight, hold RB and press RT to cast Smart buff. In a fight RT is the game's as before. While
  somebody lacks a buff, its icon with "RB + RT" is on screen (movable in Edit UI); a click on it casts, with mouse
  and keyboard too.
- Buffs settings: a switch for that reminder and an optional key for Smart buff.
- Smart buff: the main buff reaches everyone before the next one is started; Thorns are not spent on you while somebody
  else tanks, Divine Spirit goes to mana users only; only a friendly target picked by hand gets a buff renewed; a druid
  in a form leaves it first (out of a fight and stealth).
- Controller: a spell on A / B / X / Y no longer takes over LT, RT and LT + RT with that button: with a trigger held
  the press casts what is in that layer's slot again (of the page the bar showed when the fight began).
- Healer frames: in a party the tank has their own frame only, and the party column closes the gap.

## 0.2.1.126

- Controller: two ready actions on the binding screen, first in the Macros list: "Smart buff" and "Use quest item".
  Smart buff casts what your friendly target is missing, else what you are, else what the next one in the group is:
  press it again and again to buff everybody. They are game macros, so they go on any button, the LT + RT slots too.
- Controller: both are put on LT + RT + B (quest item) and LT + RT + X (buff) by themselves, once a character, into an
  empty place only; the chat says where. Not with Controller Forever loaded.
- The map is the same painted window with Gamepad UI as with mouse and keyboard, also with OpenMap's controller view.
- The map opens on the quest list; Next steps and Party are a tab away.
- The auction house, the class and profession trainers and pet training have the same windows with a controller as with
  mouse and keyboard. At a trainer the pad works the game's buttons under the window; hold View for ours.
- The professions key (K) closes the crafting window on the second press, also with Gamepad UI.
- With Gamepad UI the group finder no longer comes back the moment it is closed.
- In the auction window B on a question or a menu closes only that.

## 0.2.1.125

- Windows the game opens no longer come back the moment they are closed.
- The "open options" key closes the settings window when it is open.
- Monra UI's big windows (character, spellbook, macros, crafting, trainer, social and the rest) close as a fight
  starts.
- Controller: A / B / X / Y can have a second spell for a hold (about half a second), on the binding screen's "Hold"
  page. A button with one acts when you let go.
- Class and profession trainers have a new painted window: the list with what is missing in red, and beside it the picked skill, its price and the money left after it. The game's window is one button away, and stays as it is with a controller.
- Attack on a face button or an LB / RB layer picks the enemy in front when you have none, never switches itself off, and the button
  holding it never stops the swing.
- A face button with a spell on it casts it all the time, in and out of a fight, as in Controller Forever. Out of a
  fight and with no living enemy targeted, A jumps instead and shows the jump picture. The old ways are on the controller page: "Face buttons activate".
- A face button that casts now is lit with a red ring; one that still jumps, talks or cancels is grey.
- Out of a fight, X goes back to the game while there is something to loot, talk to or use, and shows it.
- Gamepad UI: enemy nameplates are on from the start, and switching them on for a fight works with "always show" off.

- Controller: the spellbook and macro window now use the same binding screen as the settings (/mui binds), with forms, the LB / RB layers, L3 / R3 and talent sets. A on a spell opens it with the spell in hand; holding LT / RT and pressing a button still puts it there at once.
- Controller: healer and buffs no longer take the left trigger by default. LT does what the game has there again; pick a button on the Healer or Buffs page to walk the frames with the controller.
- Controller: the crosshair has four fantasy looks to pick from (golden compass, runic circle, corner fittings, ground crescent); the ground crescent is the default.
- Controller: the binding screen can show each of the three pages of the game's bar.

## 0.2.1.124

- Mail: the tip on a letter's box says where each of the two buttons is.

## 0.2.1.123

- Mail: an Open all button between the page arrows, also with the controller; with letters picked it opens those.
- Mail: the page arrows show only when there is a page to go to.
- Controller: druids, warriors, rogues and priests have a set of face buttons and LB / RB layers for every form, edited on /mui binds. A form keeps your common buttons until you change something in it, then it has its own. The spell list shows what the picked form can cast.
- Controller: each talent set (dual spec) has its own face buttons, layers, back buttons and L3 / R3.
- Controller: L3 and R3 can be given a spell, item, macro or game action (/mui binds).
- Controller: one button puts all pad buttons back to default, with an undo.
- Controller: a crosshair in the middle of the screen, spells go to what is under the crosshair, a marker over the enemy an attack would take, and melee classes pick only nearby enemies (four switches in the controller settings).

## 0.2.1.122

- Nameplates: no more error when the game keeps a plate's visibility secret.
- Nameplates: enemy plates that are switched off come on for a fight and go off after it (on by default, a switch on the Nameplates page).
- Controller: LB, RB and LB + RB can be layers of their own (spells, items, macros and game actions on the D-pad and X / Y / B / A), in a fight too. Off until turned on; a shoulder that is a layer no longer targets.
- Controller: one screen for every button on every layer, with lists of spells, items, macros and actions (/mui binds).
- Controller: in a group View still opens the world map; the party tools are LT + View. Both buttons can be changed in the controller settings.
- Group tools: the closed drawer's arrow is a slim painted tab instead of the game's framed block.
- Gamepad bar: ready layouts (cross, halves apart, one row, cross hotbar), round or square buttons, and every button moved and sized by mouse or controller.

## 0.2.1.121

- Controller: in the spell assigning window a bare B assigns the spell like X, Y and A; View closes the window.
- Controller: no more error when the missing buffs change while the buff walk is on screen.

## 0.2.1.120

- Controller: windows that already show the game's own LB / RB pictures no longer get a second pair from us.
- Controller: our windows' text fields take the on-screen keyboard (needs Monra - Libraries 1.4.1.43).
- Controller: the game's gold glow, shaped for its own frames, is gone from the painted windows.
- Mail: the postage no longer sits under the RB picture beside the tabs.
- Mail: "Your characters" lists your other characters when the game names no realm.

## 0.2.1.119

- Controller: with Automatic Gamepad UI on, pressing buttons on the pad switches to the Gamepad UI again (the game never says a button was let go, and the switch waited for that).

## 0.2.1.118

- Mail: "Your characters" stayed empty, and recent recipients were not remembered. Each character is listed once you log in on it.

## 0.2.1.117

- Tooltips: with GearQuest Forever, its recommended enchant is no longer written a second time under the "Equipped" comparison card, which also stops that card from flickering.

## 0.2.1.116

- Bags: better controller handling in the addon's own windows and guild tab editor (which has our own close cross); the controller hints follow the window's mode.
- Bags: keyring count, footer order, worn gear in the full view, category reordering past fixed ones, "or"/"and" inside quoted searches and several settings saved per character are fixed.
- Bags: the repair message says who really paid.
- Bags: they stand aside for ControllerForever and Controller Companion bag addons (needs a game restart).
- Messages sent to other players are always in English (group finder, raid planner).
- No more blocked-action or "secret value" errors in a few places: chat send during a lockdown, listing comments, controller cross in combat.
- Esc and controller B close the small pop-up windows (messages, icon picker, auction menus) before the window under them; controller B closes the enchant picker first; own close crosses.
- Healer lock and HoT icons no longer catch the mouse; extra chat windows get the same line treatment; craft cooldowns are not lost before the name has loaded.
- The debuff icon on group frames is a little smaller and says what it is when you hover it; keys, wheel and clicks still reach the frame.
- Deleting a shopping list asks first.

## 0.2.1.115

- Group finder: click a column header to sort by it. Right-click a listing for a menu (whisper, invite without a message, hide, report); Ctrl+click hides it until you log out.
- Group finder: talks with players met there are kept, in a panel of their own ("Talk").
- Group finder: drag the lower right corner to resize; it now works with a controller, with the game's window one button away.
- Group finder: raids tell which bosses are already down, and can show only fresh ones. New raid planner: eight groups, roles, what is missing, saved plans, shared as chat lines.
- Group finder: a List / Unlist button in the lower right corner lists you for the ticked places.
- Group finder: who wants to join your group is one list (role, name, level, way to the entrance) with all of it in a window of its own; tick classes to put them on top, then the higher level; a class you already have is dimmed.
- Group finder: how far a player is from the entrance is shown before you invite or ask.
- Group finder: a tighter layout, the class table folds away, and it speaks 11 more languages (pick one under "Messages").
- Minimap: the biomes of the place you are in show as small pictures under the zone name. A green gem marks a biome one of your worn items works in; point at one for its name and your items. Day or night stands beside them, lit when a worn item is stronger then. Biome tables from Lay of the Land by Ninsew (MIT). Restart the game after this update: it adds new files.

## 0.2.1.114

- Controller: while a Monra pop-up waits for the pad, View does not open the World Map: hold View to get to the pop-up (with Monra - Libraries 1.4.1.41).

## 0.2.1.113

- Disenchant: hold Alt over an item in the bags and click it. With a controller: the right stick on a green item, or Y and then Disenchant. The enchanting window says so.
- Enchanting: the list of targets is a window the controller can walk, and it offers the other player's item in the trade window.
- Controller: the game's LB + LT and RB + RT slots (forms, pets) are shown again with our gamepad bar.
- Controller: the X, Y, B and A buttons can hold different spells in each form; hold B to put a spell on B.
- Controller: new setting "Show every layer of the gamepad bar".
- Controller: the bags take over with separate (not combined) bags too.
- Mail: the Inbox and Send Mail tabs take clicks, and (with the mouse) an open letter no longer lies over the page being written.
- Minimap: a map left in the game's corner stands right in the corner.
- Fixed Lua errors: the chat block missing when the game lays out its Edit Mode, and "Invalid relative frame handle" when picking a unit with a controller.
- Nameplates: the chat says when something else draws a second nameplate over ours.
- Restart the game after this update: it adds new files. Update Monra Libraries too.

## 0.2.1.112

- Healer: Holy Shock shows its healing numbers.
- Healer: Lightwell and Mana Tide Totem are offered for the buttons, and so is every known healer spell the game does not mark as helpful.

## 0.2.1.111

- Healer: the spell window is new: spells grouped by what they are for, only those cast on allies, and your worn on-use trinkets.
- Healer: healing spells show health per second (green) and health healed per point of mana (blue), explained on the page (English clients).
- Healer: group frames show Weakened Soul and Forbearance you caused, with a red rim: not yet again.
- "Fill in my heals" no longer adds a spell that is already on another button.
- Restart the game after this update: it adds a new file.

## 0.2.1.110

- Healer: "Fill in my heals" puts your class's healing spells on the empty mouse and controller buttons in one click.
- Healer: group frames show your heals over time and shields with the time left, how much health is missing, and Dead, Offline or Rez coming.
- Healer: point at a group frame to see which click casts what. Pick the tank from a list. Hints and tooltips on the settings page.
- Healer with a controller: bigger spell pictures beside the picked frame, and a switch to keep your heals on the buttons when someone lacks a buff.
- One "Gamepad support" switch: off, the controller is left to the game or another addon.
- Settings tidied: bags live under Monra UI, one switch for all experimental modules, all controller options on one page.
- Restart the game after this update: it adds a new file. Update Monra Libraries too.

## 0.2.1.109

- Controller: switching from keyboard to the controller works again (broken since 0.2.1.101).
- Controller: windows start on their main list instead of a search box, and LB / RB turn pages when reading a book.
- Group finder: "Messages to you" tells apart who wants to join, who declines and who just chats, and suggests only those who want in.
- Group finder: the game's small window has "Ask to join", and "Offer group" for a lone player (right-click to write the message yourself).
- Fixed small problems in the auction window (stale results, errors after a new search or a new item to sell).
- Fixed the crafting window closing when switching professions in combat.

## 0.2.1.108

- Fixed the bags moving things over and over into a quiver or another special bag: a spare quiver or bag is no longer taken for something that goes inside.
- A move the game keeps sending back is given up after three tries.
- Right-clicking a bigger quiver or ammo pouch with all bag slots taken now swaps it in, like other bags.

## 0.2.1.107

- Conversation and quest windows repainted: the NPC's face in a ring with the place under the name, each choice on a stroke of ink under Quests or Talk, quest rewards on ink.
- Fixed a cause of Exit Game being blocked until a reload after opening some of our windows.
- Restart the game after this update: it adds a new file.

## 0.2.1.106

- Our windows now offer what the game's own ones do, so you rarely have to switch back.
- Social: a new Group page for party and raid (groups, moving players, roles, assistants, leader, main tank and assist, loot rules, ready and role check, reset and saved instances). Notes, ignore list and guild ranks can be handled from the window.
- Character: a Pet page, the game's own numbers on the sheet, items with a use work with a right click, and a profession can be unlearned or linked.
- Spellbook: right click casts, or turns a pet spell's auto-cast on and off; passive spells and ranks follow the game's settings.
- Macros: choose a name and picture, undo typing, shift-click a spell or item into the text. Edits made in a fight are saved when it ends.
- Enchants: pick the item to enchant from a list.
- Inspect: turn and zoom the figure, guild, honor and a dressing room button. Pet stable: drag pets between slots, turn and zoom them, loyalty, mood and experience.
- Loot: the loot master's menu works with our window. Auction: favourite searches. Books: pictures and centred text show.
- Mail: Inbox and Send Mail tabs moved over the list, and an opened letter is no longer hidden under the window.
- The game's group manager on the left edge is painted and can be dragged.
- Talent plan: points are saved the way the game's own window saves them, so auto-learn should no longer fail.
- Restart the game after this update: it adds new files.

## 0.2.1.105

- A running tauren (Horde) or gnome (Alliance) leads the flight bar, and flight times no longer carry a "~".
- NPC talk: a long text no longer cuts off the answers below it.
- Pet training: our window now lies over the trainer's own, so Train works without an "action blocked" error. The skills stand in the game's order, under its filters.
- Pet bar: skills can be dragged off and rearranged again, and right click turns auto-cast on and off.
- Party and raid frames no longer show effects of 30 minutes or more (the bonus experience one among them), and the mark on party frames is smaller.
- The "you will be removed from the instance" box is a small card with the countdown at the bottom.
- Painted: the controller windows, ready check, stack split, colour picker, loot rolls, raid info, role poll, cinematic close and quick keybind.
- With Who Won That on, its roll windows are left alone.
- Restart the game after this update: it adds new files.

## 0.2.1.104

- New Social window: narrow like the game's friends window, with the message of the day, last online, ready check, your own status and a side drawer for details.
- New Inspect, Pet stable, Flight master, Book and Loot windows in the painted style.
- Flight master: every flight point of the continent is listed, and one you cannot fly to says why. Open the flight map once on each continent so yours are read.
- Hunters: a new pet training window: what you can teach now, where to tame the missing ranks, how to spend the points, and the best beasts for your level. A tracked beast shows in the quest tracker.
- Restart the game after this update: it adds new files.

## 0.2.1.103

- Flight times are far more accurate: counted along the real path of every hop the flight makes, not a straight line. Times learned the old way are forgotten.
- Group finder: only the roles your class can take are offered, shown and sent. Places outside your level are left off the list.
- Group finder: the eye looks around while your group is listed, and it sits by the minimap while you are listed or queued.
- Group finder: somebody answering your own request is not taken for a player who wants in, each player is suggested for an invite once, and their words get two lines.
- Group finder: with LFG Forever installed, "Who does what" asks which of the two you want.
- Minimap: the zone's level range shows again.
- Unit frames: combo points and a druid's mana hang under your own frame, with smaller orbs. If you had moved them, move them again.
- Map window: nothing sticks out past its edges any more, the tabs moved into the header and the close button is bigger, in the corner.
- Restart the game after this update: it adds a new file.

## 0.2.1.102

- Bags: pinned items show an "x" to unpin them. A middle-click pins or unpins without using or equipping the item, and with a gamepad A / X pin in pin mode.
- Professions: a recipe whose materials you have can be made even where the game counts none (Mooncloth).
- Professions: under "Needs and where to get it" each tool and place a recipe asks for has its own line, leading to the nearest one, a vendor or the recipe that makes it. What is missing is named over the buttons.
- Professions: timed crafts show their cooldown, and you are told when one is ready again.
- Professions: trainers, vendors, quests and drops come with the addon; SkillUp Forever and QuestieDB are no longer used. The "Game window" button is gone.
- Action bars: teleport and portal flyouts work (they ended in a "blocked action" error).
- Action bars: the pet bar shows which abilities are on auto cast.
- Unit frames: player, target and pet are a little narrower (a width you set yourself stays).
- Game menu: our look is there as soon as the menu opens.
- The game's Options window keeps the game's own look, and our separate quest log window is gone.
- Restart the game after this update: it adds new files.

## 0.2.1.101

- Controller: the "Bags are full" window works with the pad as soon as it shows: X twice destroys, B keeps, left / right shows another item; A stays with the loot window, to pick the item up. Quick repeated presses of X do nothing, so "Loot All" cannot destroy an item.
- Controller: View / Back now opens the World Map. It is on by default; turn it off in the controller settings or with /mui paddle viewmap off.
- Controller: the back paddles L4 / R4 and L5 / R5 are now in the order of the real hardware (check yours), and they work while a trigger is held. Learning a paddle key takes two presses, and more keys and mouse buttons 3-5 can be used.
- Controller: X / Y / B / A without a trigger can hold spells, items and macros, used in a fight or with a hostile target ("Face buttons activate").
- Controller: new option "Disable gamepad auto-targeting" (off by default).
- Controller: switching to the Gamepad UI takes two presses, and the game's gamepad support is no longer switched back on behind your back.
- Controller: the quick wheel shows potions and bandages first, uses a bandage on a friendly target, keeps A from making you jump right after using an item, and closes when a game window takes the pad.
- Controller: tap / hold buttons no longer also do the game's own action.
- Controller: the pad bar and spell assigning follow your stance, form or stealth bar.
- Chat: with a gamepad the chat moves up, so the button hints under the typing line are not cut off.
- Nameplates: mailboxes and other objects you can click keep the game's plate.
- Mail: a click anywhere on a letter in the list opens it, and the open one is lit. The letter has our look as in a mail program (actions on top, then subject, sender and days left, no parchment), and unread letters carry a gold bar. The Copy and Forward buttons are gone.
- Minimap: the level range of the zone you are in stands left of its name, in the same colour the world map uses.
- Professions: every recipe shows its skill-up bar (where it turns orange, yellow, green and grey, with a mark at your skill) and the tools and places it needs, the missing ones in red.
- Professions: searching by name finds a recipe even when a filter or a closed category would hide it.
- Professions: Season of Discovery recipes are gone from the list and the levelling route; WoW Forever does not have them.
- Auction house: the search field has a visible box and no longer sits under the Browse and Lists buttons.

## 0.2.1.100

- Controller: put a spell on the gamepad bar straight from our spellbook: hold the triggers and press the button that should cast it. "Move gamepad icons" rearranges what is already on the bar. Restart the game after this update: it adds new files.
- Controller: our character and social windows no longer cause "blocked from an action" errors (SetPreferredGamepadInteractTarget), and the radial menu opens ours instead of the game's.
- Controller: the automatic switch between keyboard and gamepad now runs from its key.
- Controller: our bags stay over the game's bags unless you close them with their own button.
- Spellbook: "Highest rank" is on, so a spell taken to the bar is its highest rank you know; its button switches that off.
- Chat: a corner grip resizes it outside Edit UI, and the side icons shrink to fit a low chat.
- Crafting window: a "Change profession" button and list, also when the window is opened without a profession.
- Unit frames: your level is shown, and a sleeping icon while you are resting.
- Nameplates: the arrows beside the target's nameplate are gone.
- Minimap: the zone name and clock strips change places with Edit Mode's "Header Underneath".
- Mail: an opened letter stays on the right half of the window.
- Minimap: addon buttons that moved themselves back onto the map return to the tray, and the game's addon compartment button is hidden.
- Unit frames: "Dead" and "Offline" are centred on the health bar.

## 0.2.1.99

- The Canvas theme of the bags and the bank has a painted look: a torn canvas with no frame, the bag in a ring beside the title, gold brush strokes under the title and the section headings, rounded slots and search box.
- In it the categories are ink tabs standing out of the window's left edge; a category's name shows under the mouse. Category groups are not listed there; switch the theme to rename or disband one.
- Other themes look as before. After choosing Canvas, type /reload. Restart the game after this update: it adds new files.
- Stance bar: pressing the active form again, by click or key, returns a druid to caster form, as on the game's own bar.

## 0.2.1.98

- Crafting window: a Levelling page with the cheapest or most profitable route to the next rank, from current prices and the materials in your bags and bank; a material cheaper made than bought is made.
- Shopping lists of the materials of a route, a step or a recipe, showing what you still miss and what was bought but waits in the mail.
- Buy a list in our auction window: pick a material and it is searched with the missing amount filled in. With Auctionator instead, the list is handed over to it; with neither, materials are searched in the game's auction house.
- Trainer skills and fees are written down at every trainer visit; until then they come from CMaNGOS classic-db.

## 0.2.1.97

- Crafting window: a click on the trainer line leads to the nearest trainer of the profession even when no trainer's title says it teaches that far, and the next click is instant.
- Crafting window: sorting and filtering by profit no longer prices every recipe again on each keystroke.

## 0.2.1.96

- New crafting window: categories, search, filters and sorting; the profit of every craft at a vendor and at the auction house; where a recipe comes from, with a waypoint to the trainer, vendor, quest or monster; a place for other addons. The profession no longer shows twice.
- Shift-click a material while the auction house is open to search for it there.
- Controller: back paddles, long-press shortcuts (off by default) and a quick wheel for marks, party and items (`/mui wheel`).
- A check for action buttons that hold an old spell rank (`/mui ranks`).
- The minimap frame and its buttons are restyled and fixed.
- The auction house has new tabs, round item icons and panel backgrounds.
- The controller button for your own buffs is now off by default.
- The level badge on unit frames follows its setting, also in the preview.
- Addons that do the same job with a controller are recognised.
- Restart the game after this update: it adds new files.

## 0.2.1.95

- Action bars, the pet bar and the stance bar can be rotated and put in reverse order (Edit UI, or the Action bars page).
- The chat can be resized: drag its corner in Edit UI, or use the D-pad with a controller (needs the newest Monra - Libraries). A size set this way replaces the game's own; right click "Size" in the chat options to go back.
- Missing-buff icons no longer cover the player, target, focus and pet frames; party, tank and raid frames keep them, out of the way of their bars.

## 0.2.1.94

- Fewer blocked actions: the game's popups are closed for you only when no other popup is up.
- Opening a profession in a fight now says so instead of causing a blocked action.

## 0.2.1.93

- Fewer blocked actions: questions are in windows of our own (needs the newest Monra - Libraries), and the game's map and panels are no longer opened or closed where that broke things.
- The Esc menu is no longer rearranged during a fight.
- The quest log's Map button names the zone; open the map with M.

## 0.2.1.92

- Collections (New look: character windows) painted like our other windows: the pages as words under the title, quiet rows, no brown boards or painted backdrops behind the models.
- Toys and heirlooms show what you point at, large, on the right; what can be worn is shown on your character.
- Death recap (New look: menus): the blow that killed you large, and the hits before it with a bar of the health each one took.

## 0.2.1.91

- Talent window (New look) painted like our other windows: each tree under its own head, clear rims and ranks on every talent, a padlock on a second spec you have not unlocked.
- Talent planner in Monra UI (from Quest Buddy): press Plan, click talents in the order you want them, and a column beside the window lists the path with levels. Presets per talent group and "Learn next".
- "Spend planned points by itself" at the foot of the talent window: off until you tick it.
- Plans saved by Quest Buddy are taken over once its own planner is gone.
- In plan mode the window moves aside, and shrinks a little only when the column would not fit the screen.
- Bags, bank and vendor: internal clean-up. The full-bags helper no longer sells an item whose refund time the game hides.

## 0.2.1.90

- New auction house window (New look: trading windows): categories and filters on the left, what is on sale in the middle, the picked item with its offers on the right. Buying, bidding and cancelling always ask first.
- Sell page: our bag window opens beside it and greys everything that cannot be auctioned.
- My auctions and My bids on one page.
- Other addons keep their place: their tabs (Auctionator, Quest Tracker Pro) stand in the header and open the game's auction window, "Game window" leads there too, and "Monra view" brings you back.
- With a controller on, the game's auction window stays as before.

## 0.2.1.89

- Group finder, other layers: no more short stutter when the recent chat lines are sent to a player who just logged in, and a little less work passing them on.

## 0.2.1.88

- Group finder, other layers: switched off and on again, your own listed group is shown to others at once, also after a reload everyone is greeted again, and posts held through a long fight are no longer lost when nobody else passes them on.

## 0.2.1.87

- Group finder: groups from other layers, over the network of the OpenGroup addon (https://github.com/openmap-world/opengroup, MIT). Their players and ours see each other's listed groups and LookingForGroup posts.
- While it is on, your name, level and layer go to those players (and to players you meet, to find more of them), your class and roles when you list a group, and your game helps pass Trade and LookingForGroup lines between layers.
- It is on by default and says so once in chat. A hidden hello goes to your guild, group, friends and players you meet, to find others who run it.
- Switches under "Other layers" at the bottom of the window: all of it, sharing your search results, sharing Trade and LookingForGroup posts. With OpenGroup installed Monra UI sends nothing and shows OpenGroup's lists.
- Group finder: no longer opens or closes the game's windows itself (that could break them). List your group and Who: right-click the Group Finder button on the menu bar.
- Group finder: the right walk time for a leader whose zone is unknown, and much lighter redraws.

## 0.2.1.86

- Group finder window: smaller (at most three quarters of the screen's height), with round, brush-worn edges.

## 0.2.1.85

- New large Group Finder window (New look), opened by the group finder key; /mgf opens it too. "List my group" and "Who" still lead to the game's own pages.
- Group finder: every listing with its group and roles, where the leader is and how long the walk to the dungeon takes (Quest Buddy 1.0.0.240 or newer; without it, how many zones away).
- Group finder: ask to join, whisper or invite with one click; the messages are yours to change.
- Group finder: one table of roles and classes to filter by, and to cross a class out of a role for good.
- Group finder, collecting a group: the empty places, who wrote to you, and "Invite next" for whoever fits.
- Group finder: the groups you have already written to are marked.
- New role icons for tank, healer and damage; brush strokes no longer end in a straight cut.

## 0.2.1.84

- Group finder (New look: friends, guild and communities) repainted like the game menu: a torn canvas, the title on a stroke of gold, the three pages as tabs under it.
- Group finder: the categories are paintings on strokes of ink, and the roles are lit when picked.
- Group finder, picking dungeons and other places: each on its own stroke of ink, round gold marks to tick, the comment and voice chat in the same style.
- Group finder, browsing: every group on its own stroke with the place in large letters, the leader in the class colour and how many tanks, healers and damage dealers it has.
- Group finder, Who: every player on their own stroke, the name in the class colour, a plain Invite button.

## 0.2.1.83

- Game menu (Esc) in a new painted look: a torn canvas, the title on a stroke of gold, every entry on a stroke of ink, gold under the one you point at.
- Raid frames are much more compact (forty take about half the screen space they did).
- Party frames: the role (tank, healer, damage) as a picture before the name, and names sit a little higher.
- Party frames: names in the colour of the class (raid frames too with dark health bars).
- Party frames: the class picture beside each frame is gone.
- Party and raid frames: a light on allies who have aggro and are not tanks, faint while they are about to pull (can be turned off).
- Controller vibration when an enemy turns on you, with its strength; off until turned on, only with the Gamepad UI, in a group, not while tanking.
- Nameplates: your aggro is a light round the plate instead of words and percents, in any colour you pick. Full light means the enemy is on you; it grows as damage and healers close on pulling. Tanks see held enemies only faintly lit, so the ones getting away stand out. A percent stays only where the game hides the number.
- Unit frames, party, raid and nameplates with a bar: healing on its way shows after the health (light green), and healing that will be swallowed eats into it (dark red). Shields were there already.
- Nameplates: quest progress sits on its own tab at the right end of the bar instead of over the health.
- Bag settings open much faster: the theme is picked from a list instead of a drawn bag window for every theme.
- Nameplates: aggro colours are always automatic, by your role and stance. The "Threat colours" choice (Off / Automatic / I tank / Damage or heal) is gone.
- Nameplates: an enemy on you (damage and healers) is now cyan instead of purple, so it no longer blends with the purple part your DoTs will take.
- Experience bar tooltip shows shares instead of raw numbers: this level, to the next one, rested and the levels to the highest one.
- Loot window (New look: trading windows): with auto loot on, everything is taken at once and the window only opens for what is left (full bags, a roll, a bind question).
- Nameplates and target frame: your debuffs and damage over time show as icons with their time again, also in a fight. The game no longer lets addons read them there, so its own aura display draws them, dressed like ours. On by default.
- Target frame: with portraits off, the level stays next to the name also when the game hides the name.
- Nameplates and unit frames: level colours follow the game's own nameplate rule (green from 3 levels under you, not from 5), friendly units on nameplates are gold, and the colours are redrawn when you level up.
- Nameplates: the level moved off the health bar to stand before the name, crowd control shows beside the plate instead of on top of it, and the times on effect icons are larger (on the target frame too).

## 0.2.1.82

- Unit frames: enemy level badges (and inline levels when portraits are off) now show quest difficulty (con) colors, including red for boss/skull (`??`) targets.
- Look and theme: added a **Show portraits** toggle to turn all unit frame portrait circles off or on in one click.
- Action bars / Nameplates & Target frame: fixed missing player debuffs/DoTs by adding `INCLUDE_NAME_PLATE_ONLY` and preferring `C_UnitAuras.GetUnitAuras` (matching WoW Forever 16001), and stopped hiding nameplate auras when `UnitCanAttack` is secret in combat.

## 0.2.1.81

- Pinned items work again and stay after a restart: the bags load your saved settings at login when the game does not report the addon as loaded.
- Gamepad: every button goes back to the game when a fight starts.
- Guild bank: tab descriptions can be edited, the withdraw limit is shown right and the log is translated.
- The full bags prompt never destroys a pinned item; collapsed sections follow their category after reordering.
- Fixes in chat, healer, mail, nameplates, social and macro windows.
- "Who does what" also asks about EllesmereUI Friends and Group Finder.
- Action bars: fixed `ADDON_ACTION_BLOCKED (MonraUIActionBars): MicroMenuContainer:SetSize()` in combat by leaving Blizzard's `MicroMenu` layout fields untouched, and re-adopt the micro menu after combat if the game reset its position during a fight.

## 0.2.1.80

- Controller: "Destroy" in the bag menu can no longer destroy another item when the bags change while the menu is open.
- Macro window: Save, Pick up and Delete stay with the macro you see, also when another addon adds one meanwhile.
- More stable: an error in one part of Monra UI no longer stops the rest, and values the game hides in combat no longer cause Lua errors.

## 0.2.1.79

- Effects on enemies are told apart by where they stand and their size: crowd control large on top, your debuffs on the left, the enemy's buffs small on the right (lit when they can be removed).
- Nameplates: lighter in big fights (the game's hidden plates stop reading events, and health, auras and threat are redrawn once a frame). Threat in words beside the plate: how close you are to pulling, AGGRO, and for tanks LOSING, OFF (another tank has it) or the name of whoever a lost enemy turned on. The quest count sits inside the health bar.
- Effects on enemies no longer stop appearing in combat (a hidden stack count broke the list).
- Health bars repainted, and the confirmation boxes got the painted window look.
- Much less work in the background: game windows open lighter, action buttons are no longer redrawn at every cooldown, and buffs, raid frames, effects and power are redrawn only when something changed.
- Chat conversations keep their scroll place, and nameplates follow a unit that turns friendly or hostile.
- Pinned items are saved per character again, and pinning works on items whose link has not loaded yet.

## 0.2.1.78

- Flight master: the game's own flight map functions are restored correctly.

## 0.2.1.77

- Unit frames: enemies and pets are painted with their own brush strokes, and the target frame and nameplates show the same effects (crowd control, your debuffs, buffs to purge, damage over time still to come). On the target frame and the current target's nameplate they are the same row of icons with the seconds left.
- Loot window and quest list: a cleaner look.
- Flight master: estimated flight times from the first visit, prices for routes with stops, and places with no route from here listed apart.
- Conversations: the NPC's face by the name, options as plates and a window only as tall as the talk.
- Unit frames: a much shorter player cast bar, the pet hangs under your frame as a small copy of it until you place it, and the experience bar shows with unit frames too.
- All Monra UI settings are in Monra Addons (Esc menu); the separate /mui window is gone and /mui opens them there.
- Talents: a new look with a painted column per tree, the points spent in each head and framed icons with their rank.
- Group finder: opens in the middle and can be dragged by its header (right click the header to reset).
- Chat: the time on lines has its own "Clock" setting, 24-hour or 12-hour with AM/PM (Chat, Lines), which the minimap clock follows. "Time on lines"
  now picks only off, minutes or seconds.
- Flight master: how long each flight takes (measured on your flights, guessed with a "~" for new routes), a countdown bar while you fly, reachable places grouped apart and the whole continent in view with flight master, zeppelin, ship and tram icons for your faction.
- Social, spellbook, flight master and game menu: flat buttons, hairline lists, friends grouped online / offline, a Talents button under the windows and in the spellbook, and tidier talent tree heads.
- New module Monra UI: Nameplates (experimental, off until switched on): bars in the style of the other Monra bars
  with threat colours, cast bar with interrupt state, your debuffs and enemy buffs, quest progress, combo points,
  target highlight and a finisher line. Focus and mouseover highlight, larger crowd control icons, a mark on buffs
  you can remove, shields on the bar and who interrupted a cast. Settings in Monra Addons, with pictures: the
  common ones first, everything else under "All options".
- Action bars light up what works on the target now: interrupts and stuns during a cast, purges, dispels and ways
  out of fear or a root.
- Party and raid frames show a fear, stun or root, or a debuff the group can remove, in the middle of the frame.
- New look, group finder after Guild Wars 2: a header with the eye in a ring above the window, the side tabs on a
  strip down its left edge, and the categories as the game's paintings in thin frames.
- Fixed: an error repeating while the Looking For Group window was open, which left the who list half in the old look.
- Fixed: a window that loads late could keep the game's own buttons, menus and check boxes (the group finder did).
- New look, map and quest log after Guild Wars 2: one painted window with a header, a footer with the next step,
  quest count and your position, and tabs on its side (Quest Buddy, Quests, Party). Quest Buddy is a page of the
  window instead of a column beside it; click a step to be led there, right-click to skip it. Without Quest Buddy
  the steps come from your quest log. With OpenMap the window has a search field and a switch in OpenMap's menu.
  GW2 UI's textures are used when it is installed. Without OpenMap, drag the title bar to move the window; right-click it to put
  it back.
- New look, tooltips after Guild Wars 2: the icon of an item or spell beside a larger name, a compact card with a bar in the
  colour of the quality or class, player names in class colour, and no health bar under a unit's tooltip.
- Chat: the row of buttons at the side no longer disappears when you pick another chat tab (Party, Guild, your own windows).
- New look: the tabs under every game window hang from it as one piece; the picked one is lit in the accent colour.
- New look, auction house: the title in the middle, a "Categories" sidebar with icons that runs to the foot of the window, quiet column headers, result rows without grey slabs, and flat buttons, boxes and check box in one style.
  grey slabs, a Filter button as tall as Search, and the money in a footer.
- New look, mail and auction house: a painted canvas, the title top left, the tabs in a row under it, gold main buttons. The mailbox is wide: letters on the left and the open one beside them; when writing, your characters and friends on the left.
- Fixed: the game's own look showing for a moment when a window opened or a page changed.
- New look, merchants: the title in the middle, the number of items over two columns of flat cards, and one footer for the repair and junk buttons, the last sold item and your money.
- The social window shows your Battle.net friends, not only character friends, and asks the game for a fresh friend list when it opens.
- The social window has a "Private" tab with your list from Private Friends List.
- The buttons other addons put round the minimap are gathered in a tray: the lowest tab on the map's left side opens it.
- The minimap after Guild Wars 2, painted like the health bars: a soft shadow and a gold line round the map, the zone's name, the clock and your coordinates on strokes of ink. Tracking, calendar and the addon tray sit on tabs grown out of the frame's left side. Made for the game's own minimap: turn off other minimap addons.
- Buffs in the corner have a thin black edge instead of the gold line.
- The micro menu is packed tighter on a lower panel, and the bag button beside it is smaller and shows the ordinary backpack.
- Shields (absorbs) show as a pale stretch over the health on unit and group frames.
- Your damage over time on the target: the health it is still going to take is marked purple on the health bar; when the whole fill is purple, it finishes the target off ("DoT KILL" where the game lets it be read).
- On the target only your own debuffs are shown, larger and with the seconds left.
- The chat, and the micro menu together with the bag button, can be moved in Move Frames.
- Your buffs are no longer repeated over your own frame (debuffs still are).
- The experience bar is painted like the health and mana bars: ink stroke behind, painted fill, brighter colours. The level sits on a badge at its left end and the percentage, larger, at its right; the rested share is shown only as the blue stretch and in the tooltip.
- The player and target frames are narrower (210 instead of 260). A width you set yourself stays.

## 0.2.1.76

- Fixed a repeating Lua error from the buff skin when an aura icon is not a plain picture.
- Chat: the game's own window background no longer shows up behind the panel under the pointer.
- Chat: channel names are shortened by default ("T", "TS", "Gen", "LFG"); point at one to see the full name. The form is picked in Lines > Channel names.
- Chat: WTS, WTB, WTT, LF, LFM, LFG, LFW and prices (480g, 30s, 1g50s) stand out in their own colours.
- Chat: the typing line now looks like the bottom of the chat panel: same width, ground and border.
- Chat: fixed the tabs after Combat Log (Party, Guild and your own windows) being all but invisible behind the panel.

## 0.2.1.75

- EasyBags is now part of Monra UI by name: the bags addon folder is MonraUIBags. Settings start fresh: set your bags up once more.
- Setup guide: a last step asks whether to try an experimental module; after the reload it opens the settings of each one you picked.
- "Who does what" now covers every Monra UI module against EllesmereUI, ElvUI, GW2 UI, HealKit, Posty and the Controller Forever window skins.
- "Who does what" can switch off the matching ElvUI, GW2 UI and Tukui modules.

## 0.2.1.74

- Fixed: an error at login with "New look: world windows" switched on.

## 0.2.1.73

- Monra UI settings: everything except the bags is now on an Experimental page. Those modules are not finished - use them at your own risk. They stay off until you switch them on.

## 0.2.1.72

- Lighter in play: action bars, gamepad bar, chat, buffs, minimap and buff corner do far less work when nothing changes; party and raid frames no longer redraw on every change of target.
- Fixed: an error every frame of the gamepad bar before the game's own bar existed; the character figure no longer reloads on every buff or stat change.

## 0.2.1.71

- New buttons and tabs: a gold-rimmed button of our own on every dressed window; conversation choices and merchant goods without the grey bars.

## 0.2.1.70

- Merchant, trainer, mail, conversations and quest offers are the game's own windows again, in Monra UI's look, so other addons work with them. Monra UI's own windows for these are gone.
- Dressed windows no longer have the portrait and sketch band in their header.

## 0.2.1.69

- Takes back 0.2.1.68: the game's windows no longer keep running behind Monra UI's.

## 0.2.1.67

- Every window of the game that Monra UI dresses now has the character page's header, large title, brush-stroke section names and buttons; ready check, colour picker, stack split, loot rolls, raid info and other dialogs are dressed too.
- Monra UI's own loot window (with "New look: trading windows"): names beside icons, "Take all", gamepad.

## 0.2.1.66

- Unit, party and cast bars repainted: a stroke of ink behind each frame with the name on it, painted bars, health in the colour of friend or foe (class colours are a setting), hand-painted portrait rings with the level.
- Section headings in our windows are a brush stroke with a thin gold line.
- EasyBags, "Canvas" theme: the header, surface and headings of the character page on the compact grid; no crest.

## 0.2.1.65

- Monra UI: our windows are neutral charcoal; the faction colour and crest belong to the character page only.
- EasyBags: the shared "Canvas" theme, with the brush strokes of Monra UI's windows.

## 0.2.1.64

- Monra UI, more of our own windows: the flight master with a map of the region, books and letters (with "New look: world windows"); crafting and the hunter's stable (with "New look: character windows"); the mailbox, inbox and writing (with "Mail: new look and helpers").
- Monra UI: the faction crest stands only behind the figure on the character page.

## 0.2.1.63

- Monra UI, more of our own windows: talking to people and taking or handing in quests (with "New look: world windows"), the merchant (buy, sell, buy back, repair, sell junk) and the trainer (same setting); macros and inspecting another player (with "New look: character windows").
- Monra UI, our windows: who search and your party or raid in the social window; show a quest on the map; titles, equipment sets and resistances on the character window.
- Monra UI, the map: Quest Buddy's column in the new style; the side tabs of the game's windows without grey boxes.

## 0.2.1.62

- Monra UI, our own windows in one style: the character window now has every page (reputation, skills, PvP, currency, statistics); a quest log (key L) with Quest Buddy's route when it is installed; a spellbook to drag spells from (key P); friends and guild (keys O and J). Buttons under each of our windows open the others (mouse and pad).
- Monra UI, the game's other windows: the same painted canvas in your faction's colour, with its crest.

## 0.2.1.61

- Monra UI, character windows: our own character window (with "New look: character windows"): painted canvas in your faction's colour, the model over its crest, gear with item names, stats, a list of bag items for a slot, take off by right click, full gamepad control. Reputation, skills and the other pages still open the game's window.

## 0.2.1.60

- Monra UI, character window: your faction's crest and colour stand behind the figure, painted brush strokes, stat sections on a stroke and every stat on its own bar, one heading for name and level.

## 0.2.1.59

- Monra UI, new look of the game's windows: clear levels (window with a stone texture and shadow, sunken lists, cards, buttons), a painted band with a portrait on the NPC windows, one look for buttons, tabs, side tabs, check boxes, sliders and dropdowns, coins in their own colours, and no more brown or metal art in the group finder and other windows.
- Monra UI: with Quest Buddy installed, a column beside the world map shows the next step of its route (Lead me / Skip), the steps after it, quests ready to hand in and the party's progress. The "<" button hides it, "Quest Buddy >" brings it back.

## 0.2.1.56

- New module Monra UI: Automatic Gamepad UI, moved here from Monra Utilities and off by default (Monra Addons > Monra UI > Automatic Gamepad UI, then Reload). The first controller button now turns the Gamepad UI on at once, with no countdown; three movement or action keys turn it off again. The interface reloads on a switch; never in combat.

## 0.2.1.55

- New module Monra UI: Chat (off by default; Monra UI settings > General > Module: Chat). The game's chat with all it does, in a flat look, with a row of buttons at the side (copy the chat text, friends, guild, chat menu, channels, settings, newest line), web addresses that open a box to copy them from, Alt+click on an item link to copy its name, lines and typed messages kept over a reload, and its own settings page. "New look: chat, minimap and buffs" is now "minimap and buffs".
- Monra UI Chat: the tab names are readable (they were drawn under the panel), and the text stands on a darker ground, a size larger, with space between lines; narrow clear letters by default (a setting), long messages indented.
- Monra UI Chat, much more to set, in pages of its own: when the chat is seen and dimming, background colour and texture, border, letters and typing line, short channel names, time on every line, names in class colours in the text, tabs (letters, colours, background, size), side buttons (friends and guild online, gear durability, order, colour, size, free placing), and a sound and a note for whispers.
- Monra UI Chat: eight background patterns of our own (linen, brushed metal, carbon, leather, stone, dark wood, stripes, studs) with a strength setting.
- Monra UI Chat: a page for the chat windows and channels (Chat settings > Windows): what each window shows with a colour for each kind, new, rename and close a window, join and leave channels. The game's own chat settings and channel windows take the flat look.
- Monra UI, social windows: the friends window has flat rows, tabs with a line and a flat menu button.

## 0.2.1.54

- Hiding the Blizzard bag bar no longer leaves its empty frame and dividers behind.
- Monra UI Action Bars: a new look for the bars (a panel under each, lit and pressed slots), and keyboard skills can be copied to the gamepad with a preview and Undo (Monra Addons > Monra UI, or in the game's gamepad bar editor).
- Monra UI frames: names and health percent are easier to read (larger, a shadow instead of an outline, bright class colours toned down).
- Monra UI Unit Frames: after mana is spent a spark runs along the mana bar for the five seconds until spirit restores mana again.
- Monra UI Action Bars: the micro menu in our flat look, with the bag button beside it.
- Monra UI: a new experience bar with level, percent and rested experience; the edit mode moves it and makes it shorter or longer (Monra - Libraries 1.4.1.14).
- Monra UI Unit Frames: the second power bar in the middle is gone. Combo points are five star orbs, and a druid in a form sees their mana under them.
- Monra UI Action Bars: the game's bag bar is replaced by one bag button with the free slot count. Move it in the edit mode.

## 0.2.1.53

- Themes: EasyBags and Monra UI each pick their own, from the themes the Monra addons share (Monra - Libraries 1.4.1.10) or EasyBags' two looks. The frames now shrink to fit a screen with a large UI scale instead of leaving it.
- Monra UI: the addon is now a core (`MonraUI`) with modules, each an addon of its own that can be switched off whole. EasyBags is the first; its settings and `/eb` are unchanged.
- Moving Monra UI's frames now uses the edit mode of Monra - Libraries 1.4.1.11: grid, snapping, keyboard and controller, Save and Cancel.
- New modules: Unit Frames, Raid Frames, Healer (click casting, a tank frame, healing with a controller), Buffs (missing buffs on the left click) and Action Bars (with a gamepad cross bar). Switch them on in Monra Addons (Esc menu). Still early.

## 0.2.1.52

- First published build of 0.2.1.51: its tests follow the new defaults.

## 0.2.1.51

- Selling green and blue gear by price is now off unless you turn it on.
- In Monra Addons: sort to bottom, and resetting window positions and categories. The client sorter stays in the sort button's menu.
- Selling gear: the options under a switch belong to it; margins read in silver.

## 0.2.1.50

- Bags, bank and the other windows follow the shared Monra window size (Monra - Libraries 1.4.1.3) on top of the bag scale, and never grow past the screen.

## 0.2.1.49

- Controller: the "bags are full" pop-up and the /eb gearcheck report can be driven with the pad.
- Controller: the bag window opened by /eb, its key or "Open bags" takes the pad too (B closes it).

## 0.2.1.48

- Controller Forever: its bag window stands down while the EasyBags controller window is on, so the two no longer open together.

## 0.2.1.47

- Controller: a D-pad press held while the pad moved to another window (or the action bar screen) no longer keeps repeating on its own.
- Controller: the item actions pop-up closes when a fight starts instead of hanging on screen with nothing driving it.
- Controller: the secure fight header is made when the window opens, never at the first hit of a fight.
- Controller: item actions check that the game's API they use is there before offering it; "open and take all" always switches auto-loot back.

## 0.2.1.46

- Setup guide: more room for two-line captions under the pictures.
- A new player sees the Monra addons' setup guides one at a time (with Monra - Libraries 1.4.0).

## 0.2.1.45

- Settings (Monra Addons hub): the default bag view and the theme are picked from pictures.
- Controller: Y opens the item actions (pin, split any amount, open and take all, link in chat, feed to pet, bind to the action bar, destroy), the keyring and the category menus can be walked, LB / RB jump between sections, View goes to the search box.
- Fixed: opening the bags from the controller radial menu could show nothing.

## 0.2.1.44

- Controller (new, first version): in the Gamepad interface style your EasyBags window opens instead of the game's bags. D-pad moves, A picks up, X uses / equips / sells, Y pins, B closes. Beside a merchant, mail, bank or trade window: RT to the bags, LT back. Bags that are open when a fight starts stay usable. It can be turned off with "Controller: use this window".
- The setup guide works with a controller.
- Settings: fewer options at once - grouped into modules under Monra Addons, and custom colors are picked from a list.

## 0.2.1.43

- The bank, guild bank and bank snapshot windows never cover the bags any more. When there is no room beside them, the bags step aside (and both windows shrink on a narrow screen) until the other window is closed.
- Buying a guild bank tab works, and editing a tab no longer replaces its icon.
- Guild bank gold amounts accept `1g 50s 20c`; before, `50s` moved 50 gold.
- The delayed repair after selling junk works again.
- Pin, junk mark and lock modes close when a fight starts, so they cannot hold the keyboard in combat.

## 0.2.1.42

- Monra - Libraries is now a required dependency (install it from CurseForge); the addon's own copy of the "who does what" conflict handling is gone, the shared one is used.

## 0.2.1.41

- New commands: **/eb** (or **/easybags**) replace /mbs and /monrabagsystem, for example `/eb bank` and `/eb options`.

## 0.2.1.40

- New name and logo: **Monra - EasyBags**. Settings, commands and saved data stay as they were.
- With Monra - Libraries installed and without Who Won That, bags are valued by its auction prices.

## 0.2.1.39

- **Upgrade arrows by Quest Tracker Pro**: while Quest Tracker Pro's own stat weights (QTP) are the ones scoring, the arrow on gear follows them.

## 0.2.1.38

- **Hidden Blizzard bag buttons stay hidden after logging in**: the buttons are checked again for a few seconds after a login, reload or zone change, and when Edit Mode applies its layout.
- **Faster bank deposits**: putting an item into the bank no longer redraws the bags and the bank an extra time on top of the game's own update.

## 0.2.1.37

- **Empty bank slots are visible**: the All Items view of the bank and of the bank snapshot now ends with a **Free slots** block showing every empty slot. In the open bank you can drop an item straight onto one.

## 0.2.1.36

- **Your second set stays**: gear you wore lately is never put in Junk or sold automatically, so a tank, healing or damage set carried in the bags is safe even when it is not saved as an equipment set. The last three pieces per equipment slot are remembered for each character; to sell one, mark it as junk yourself.

## 0.2.1.35

- **Trinkets, unique items and on-use items are never auto-sold**: trinkets of any quality (including quest rewards), items with an active `Use:` effect and `Unique` / `Unique-Equipped` items (including localized tags) are kept out of auto-junk and price-based gear selling.
- **Safer merchant auto-sell & repair**: equipment set items and quest starters stay protected even if manually marked as junk; partial guild bank repairs now check actual guild bank funds so they no longer report a full repair when short; delayed pending-item sales now re-try top-up repair; secret container/tooltip/refund values fail closed; `/mbs gearcheck` rejects lootable containers and displays disenchant values.
- **Bank window fixes**: fixed the missing `showPinned` bug so pinned items move cleanly into the bank's **Pinned Items** section and update source category counts; guarded Blizzard's secure bank purchase buttons during combat; kept bank snapshots updating even when yielding the window to another bag addon; restored `BankFrame` anchors on close and cleared cached scans; aligned offline snapshot column/height limits; guarded bank snapshot capture against secret values.
- **Resizing no longer stutters**: dragging the corner of the bag, bank or guild bank window now only moves the items instead of drawing each one again for every new column.
- **Smoother search**: typing in the search box of the bags, bank, guild bank or bank snapshot dims and moves the items without rescanning and redrawing them on every letter.

## 0.2.1.34

- **Auto-sell is automatic again**: the "Sell these?" window is gone. White junk, green and blue gear offered by price and leftover quest items are sold together with the rest as soon as the merchant opens, and named in chat.

## 0.2.1.33

- **Only a clear upgrade is kept**: gray and white gear is now junk unless Pawn or GearQuest Forever actually says it is an upgrade. Before, an item they could not judge stayed out of Junk and was never sold. The same applies to green and blue gear offered for sale by price.

## 0.2.1.32

- **You confirm before gear is sold**: only gray items and items you marked as junk are sold on their own. White junk, green and blue gear offered by price and leftover quest items now appear in a list at the merchant; click an item to keep it, then sell the rest with one button.
- **Every sale from the list can be bought back**: one click sells at most the 12 items the vendor remembers.
- **Upgrades are protected even with arrows off**: Pawn and GearQuest Forever are asked whether an item is an upgrade even when their arrows are hidden, and an item they cannot judge is kept.
- **Containers with loot stay**: an unopened item with loot inside is never sold, gray ones included.

## 0.2.1.31

- **Sell Junk always answers**: when there is nothing to sell (usually because auto-sell already did it as the vendor opened), the button, the right-click on the coin and `/mbs sell` now say so in chat instead of doing nothing visible.
- **Tools and thrown weapons are safe**: profession tools (such as a Skinning Knife, which is a dagger) and stacks of thrown weapons are no longer treated as junk.
- **Buyback keeps your gear**: gear sold by price now goes after the junk, so it is among the last sales the vendor remembers.
- **Old auction prices do not sell**: green and blue gear is kept when Auctionator has not seen that item on the auction house for more than a day, however fresh the last scan is.

## 0.2.1.30

- **Auto-sell settings reset once, for everyone**: junk selling and price-based selling of green and blue gear are now on, and gear is sold to the vendor when the auction house would not pay at least 30 silver more (needs Who Won That and a fresh Auctionator scan). Soulbound gear is kept. Change any of it again under `/mbs` and it stays your way.
- **Junk selling is not held up**: an error while pricing green or blue gear no longer stops the rest of the junk from being sold.

## 0.2.1.29

- **Bag fill on the bag bar**: every bag on the bag bar and the bank bags bar now shows its used slots and its size, such as 9/16 (the bank bar showed free slots before).

## 0.2.1.28

- **Emblems can be hidden**: two new settings turn off the faction emblem and the guild emblem on the window corners, each on its own.

## 0.2.1.27

- **Right-click to upgrade a bag**: with all four bag slots taken, right-clicking a bigger bag in the bag window puts it on in place of the smallest one of the same kind. The old bag's items are moved to free slots first, and the old bag ends up where the new one was.
- **Bags button stands out**: the header button that opens the equipped bags is now a full-color backpack in a framed plate, first in the row next to the search box.
- **Bag bar attached to the window**: the equipped-bags bar (and the bank bags bar) now opens on the top edge of its window, between the crests.
- **Keyring attached to the window**: the keyring now opens flush against the left side of the bag window.
- **Clearer header buttons**: keyring, clean up, junk and the guild bank buttons are full-color icons on framed plates, like the bags button.
- **Free slots have a heading**: the empty slots under the categories now sit under "Free slots", which also folds them away.
- **Setup guide captions**: captions under the pictures wrap into even lines.
- **Setup guide once more**: the guide opens once again for everyone after this update.

## 0.2.1.26

- **Live pictures in the setup guide**: the pictures are now drawn in the game from your own bags and bank, in your theme and language. A new character with almost empty bags sees sample items.

## 0.2.1.25

- **One-screen setup guide**: the first-login guide is now a single screen instead of five steps: pictures of the real windows show junk selling, pinning, the bank and the layouts, followed by theme, vendor chores and auto-open, then **Finish**. Everyone sees it once after this update, so it can be checked and closed in one go.
- **Bag buttons stay hidden**: the stock bag buttons no longer come back after mounting, changing form or when the action bar changes.
- **Gear-sell margin slider**: the green and blue "least auction gain" sliders now go up to 3 gold (300 silver) in steps of 5 silver, so they are easy to set.
- **`/mbs gearcheck`**: opens a window with a copyable report of the gear-sell rules: the settings, the price sources and, for every green and blue piece in the bags, whether it would be sold and why not.

## 0.2.1.24

- **"Bags are full" keeps your tools**: the window no longer offers profession tools for destruction: Mining Pick, Blacksmith Hammer, Skinning Knife, Arclight Spanner, Gyromatic Micro-Adjustor, Philosopher's Stone, Alchemist's Stone, Salt Shaker, Jeweler's Kit, Gnomish Army Knife, all runed enchanting rods, fishing poles, profession equipment and keys.

## 0.2.1.23

- **Upgrade arrows follow Pawn's tooltip**: when Pawn's tooltip calls a piece an upgrade, the arrow now shows on its tile in the bags and the bank, also for gear of a later level and for items in Junk.
- **Fresh upgrade arrows**: Pawn's answers are asked again whenever the bags open and after gear is swapped, so an arrow no longer stays missing after a swap in combat or right after login.
- **New characters without bags**: an empty bag slot is no longer taken for a special (profession) bag or a reagent bag.
- **Help for a first bag**: a character without any bag yet sees the bags button and the first empty bag slot light up, and the bag bar explains, in place of the empty slots, that a bag bought from a merchant goes there.

## 0.2.1.22

- **Upgrade arrows on gray and white gear**: a gray or white weapon or armor piece that Pawn or GearQuest Forever calls an upgrade is no longer counted as junk, so it shows its upgrade arrow, stays in its own category and is never auto-sold. While Pawn is still working out its answer the piece is kept out of Junk too.
- **Polish translation**: the disenchant value source now reads "Odczarowanie" instead of a word that meant "disappointment".

## 0.2.1.21

- **No gap on the bag bar**: the stock keyring button is now hidden the same way as the other bag bar buttons, so it no longer leaves an empty slot and a divider line behind.
- **Hiding Blizzard bags after combat**: when the stock bag windows could not be hidden because you were in combat (for example after a `/reload` in combat), they are now hidden as soon as combat ends instead of staying visible.
- **Giving the bags to another bag addon**: when you pick another bag addon in the "Who does what" window, Blizzard's bag windows and keyring button come back right away, so that addon and the keyring keep working without a `/reload`.
- **"Bags are full" window follows the theme**: the buttons, arrows and texts now use the addon's theme instead of Blizzard's ready-check icons and the yellow arrow. The "Junk" label no longer covers the price, the vendor price is not repeated when it equals the shown worth, and you can step back to the previous item as well as forward.

## 0.2.1.20

- **Blizzard bags stay hidden**: the stock bag windows were only hidden once at login, so the game or another addon could bring them back. They are now hidden again every time the bags or the keyring open.
- **Keyring**: the stock keyring button on the bag bar is hidden, and the keyring keybind opens our keyring window instead of Blizzard's. Use the key button in the bag window header.

## 0.2.1.19

- **Sell green and blue gear by price** (new settings page "Selling gear", everything off by default): at a merchant, green and/or blue weapons and armor are sold when Who Won That's prices say the auction house would bring less than the chosen margin over the vendor price (after the 5% auction cut), including pieces the vendor pays as much for. The margin is set per quality (default 10 silver).
- Only with current prices: nothing is sold by price unless the last Auctionator scan is younger than the chosen age (default 10 hours). Items without an auction price are kept.
- Always kept: upgrades (Pawn or GearQuest Forever, also while Pawn is still loading), items worth more as disenchant materials, pinned items, equipment sets, quest items, items assigned to a category by hand, refundable purchases, special and reagent bags. Soulbound pieces are only sold when "Also sell soulbound gear" is on.
- Every piece sold this way is named in chat, so a surprise can still be bought back.
- **Lower header**: the slot count ("38 / 80") moved from the header to the footer's bottom-right corner, next to the money. The header is now one row: the search box on the left, the action buttons on the right.

## 0.2.1.18

- **White items as junk**: Common-quality weapons, armor, and `Miscellaneous > Junk` items are now sorted into the Junk category and automatically sold at merchants, while keeping consumables, trade goods, reagents, recipes, bags, profession tools, fishing poles, shirts, tabards, totems, and camp items out of Junk.
- **Safety rules**: white and grey junk detection fails closed on uncached or higher-quality item data and skips reagent and special bags, quest items, battle pets, equipment sets, pinned items, items manually assigned to another category, zero-value or openable items, and refundable vendor purchases. Uncached items refresh and retry briefly at merchants once their data loads.

## 0.2.1.17

- **Upgrade arrows on gear**: with Pawn, its green upgrade arrow now shows in the top-right corner of gear that beats what you wear, in the bags, the bank, the bank snapshot and the guild bank. Pawn's own bag arrows were already switched off for our windows, so until now none were shown at all.
- **GearQuest Forever arrows too**: when GearQuest Forever rates a piece higher than what you wear in its slot (the green "+N" in its tooltip), its arrow shows on the tile, next to Pawn's when both agree. Gear your class cannot wear, junk and simulation mode get no arrow.
- Each addon keeps its own switch: Pawn's "bag upgrade advisor" option and GearQuest's "Hide upgrade arrows" setting turn their arrow off here as well. GearQuest Forever is listed on the Integrations page.

## 0.2.1.16

- **"Who does what" window: one section per addon**: Monra Bag System, Quest Tracker Pro, Who Won That and EllesmereUI each get their own section with their questions and answers, open questions first. A section with several rows has a "<addon> for all" button that gives that addon every one of its jobs. The old "All: ours" / "All: theirs" buttons are gone.
- **The window opens by itself at login for every new conflict**: also for one that went away and came back (for example a module turned off and on again). Before, a question shown once never opened the window again. The first login with this version opens it once if any question is still unanswered.
- **Conflicts are found during play too**: the window looks again when an addon loads, after combat and every 10 seconds out of combat, so a conflict that starts mid-session (a setting turned on in another addon's options) opens it right away.
- **Fixed: picked addons and EllesmereUI modules were not really turned off**: the game's AddOns list names a character by its GUID, and the old call with the character's name did nothing. Picks saved that way are applied once at the next login, and the window offers the UI reload.
- **Fixed: EllesmereUI Bags (and other bag addons) stayed on after picking Monra Bag System**: turned off now; a pick made with an older version takes effect at the next login. The window's texts no longer talk about "our addons": the subtitle says "When two addons do the same job, pick which one does it." and the automatic section is "Settled automatically".

## 0.2.1.15

- **"Who does what" window reworked** (shared by Monra Bag System, Quest Tracker Pro and Who Won That): each feature is one line, even when two of the addons report the same hand-over, so nothing is listed twice. Every question has a two-sided switch naming both addons; with several questions open, "All: ours" and "All: theirs" answer them at once. An answer stays where you clicked it instead of jumping to another section. Automatic hand-overs are short lines: who does it, and instead of whom. The window fits its content and the screen, and longer lists get a scroll bar.
- **Whole addons and EllesmereUI modules are turned off properly**: when an EllesmereUI module and an addon made for the same job are both on (EllesmereUI Nameplates and Plater, Damage Meters and Details!, Unit or Raid Frames and Cell / Grid2 / VuhDo, Action Bars and Bartender4 / Dominos, Chat, Minimap, Quest Tracker and Kaliel's Tracker, Bags and Bagnon / Baganator, Group Finder), the window asks which one you want. The one you do not pick is turned off for this character, the way EllesmereUI's own module switch does it, and the window offers the UI reload. "Ask again" before the reload turns it back on.
- Picking Monra Bag System over a whole bag addon (EllesmereUI Bags, Bagnon, Baganator, AdiBags, ArkInventory, BetterBags, Combuctor) or a junk seller (Dejunk, Peddler) now turns that addon off for this character. Before, both kept running and you were only told to switch it off yourself.
- **No duplicate Bank entry**: The Bank row in the bag sidebar is gone; it did the same thing as the Bank button at the bottom of the bag window, which stays.
- **One '+' per section**: Pinned Items and custom categories showed a '+' in the section caption next to their '+' tile, and both did the same. Only the tile is left there (it also takes a dragged item); built-in categories keep the caption '+', as they have no tile.
- **Menus fit their text**: Right-click menus (category, sort) measured their longest entry against the width left over from the last menu and left out their own padding, so long entries such as "Assign an item to this category" or "Use custom client sorter" were cut off. They now grow to fit.
- **Labels keep their alignment**: Giving a label its font also reset it to centred, so menu entries drifted away from their check boxes, and a theme change could re-centre left-aligned text. The alignment is now kept.
- **Same slot count everywhere**: Bag sections in MultiBag and the tab sections of the live bank showed free / total, while the count above the grid and the bank snapshot show used / total. All of them show used / total now.
- **Translations**: Theme and color settings, Deposit Reagents and Open Bank Slots were still in English in nine languages; they are translated now. The setup guide no longer points to the removed sidebar Bank entry, and 16 unused texts were removed.
- **Title in a narrow window**: With the faction and guild ribbons on both sides, a narrow bag window squeezed its title into a column of single letters. When the title does not fit, the ribbons are left out and only the crests stay.

## 0.2.1.14

- **Cheaper item cooldowns**: The game reports a bag cooldown change on nearly every spell cast. The bag and bank windows now only update the cooldown timers then (locks have their own event, and opening a trade redraws the window), and leave the timer of an item with no cooldown alone instead of clearing it again on every cast: less than half the work per cast, and far fewer calls into the game's UI.
- **Lighter bag refresh**: When the bag window lays out again, the item buttons it takes straight back stay on screen instead of being hidden with all their badges and glows and shown again a moment later; only the buttons the new layout does not use are hidden.

## 0.2.1.13

- **Faster special bag routing**: Moving herbs, ammo, shards and crafting reagents into their bags checked every item in the general bags against every slot of a full special bag after each bag change. Each special bag is now read once per check, every item is looked at once per check, and an item's bag family and reagent flag are remembered for the session.
- **Lighter sidebar refresh**: The category sidebar no longer makes new click, tooltip and drag handlers for every row on each bag refresh; the rows reuse one set made when they are created.
- **Faster category sorting**: While the bags are sorted into categories, items of the same type or ID reuse the category found for the first one instead of walking the whole category list again, and custom categories with a search rule are collected once per refresh.
- **Less memory churn**: A bag or bank refresh no longer makes a new options table for every tile, a new selection entry for every tile, or a new drop handler for every empty plate; they are reused, so the game has less garbage to clean up while looting.

## 0.2.1.12

- **Smoother after combat**: An open bag window no longer rebuilds its whole layout after every fight; it only does so when the bags changed during combat or combat tiles have to be swapped back. With the bank open, the bank window was rebuilt twice after each fight; it is now rebuilt at most once.
- **Fewer full refreshes**: Events the game often sends several times in one frame (transmog collection updates when looting or logging in, spell changes, equipment set changes, level up) now cause one window refresh on the next frame instead of one per event. Item cooldowns are also updated once per frame.
- **Cheaper spell changes**: A spell change (which the game sends often, for example on shapeshift or talent changes) now only re-checks which items your character can use, instead of throwing away the cached item names, item levels and tooltip text and scanning every item again.
- **Selection modes**: In Pin, Junk and Sort Lock mode the hover box is only moved and repainted when the item under the cursor changes, instead of every frame.

## 0.2.1.11

- **Same bag layout in combat**: The separate combat grid from 0.2.1.9 is gone. In a fight the bag keeps your normal layout (categories, pinned strip, OneBag, MultiBag, columns and tile size) and every item stays usable. Each item button now sits in its own plain frame, and combat can move and show that frame, so the window re-sorts as items are looted or used. The buttons are all made before combat (one per bag slot, topped up when a bigger bag is equipped), because a button made during combat would be blocked from using items.

## 0.2.1.10

- **Two themes**: The theme list is down to **Monra Bag System** (the textured default, formerly "Rustic") and **Dark**, so both can be polished fully. Midnight, Graphite, Forest, Crimson and Violet are gone; a window saved with one of them opens in Dark.
- **Theme polish**: Borders, dividers and the empty-slot tile are easier to see in both themes (stronger edge colors). Dark's window texture is dimmer, so it reads as near-black instead of grey. The bank snapshot window now uses the theme's text colors instead of fixed blue-grey ones, and highlighted (search or selected) slots use the accent color.
- **Guild bank fixes**: The live guild bank always showed "Locked" because the tab's view flag was dropped when read; tabs now open and show their items. The tab edit popup is solid (the tiles behind no longer ghost through) and its name and description boxes have a proper field background and left-aligned text.
- **Window details**: The keyring and icon picker close with the same icon as the other windows instead of a letter "x". Collapsible groups in the category sidebar show a real arrow instead of a "v" or ">" letter before the name. The pin / junk / assign mode banner widens to fit long hints instead of letting the text spill out of the frame.
- **Real check boxes in menus**: The Sort menu no longer shows "[x]" / "[ ]" before its toggles. Each toggle has a small box in the theme and accent colors (outlined when off, accent-filled with a check mark when on), reacting to hover and press, and every entry of the menu keeps one aligned label column. The search box clear button is the close icon instead of a letter "x".
- **Custom colors stay readable**: When you pick a window, bar, text or edge color, text is nudged toward black or white until it keeps its contrast with the background (and the picked bar), and borders and dividers never melt into it; the theme's own colors are not touched. The crest ribbon caption turns dark on a very light ribbon, the menu hover and delete colors follow the background, the Apply button text and check marks use black or white depending on the accent, and full-color header icons (junk coin, guild bank buttons) are no longer tinted black by a dark text pick.

- **Special bag free slots**: The All Items grid no longer fills with dozens of empty plates for the free space of ammo, herb and other special bags (or the reagent bag). Only the general bags show free-slot plates; the Special Bags and Reagent Bag section headers say how many slots are free (for example "Special Bags (1) - 28 free"). The section count now matches the tiles drawn (merged stacks count once).

- **Companion addons in the setup guide**: the last step now lists Quest Tracker Pro and Who Won That with whether each is detected, what it adds here, and a CurseForge button that opens a box with the link ready to copy.

- **Integrations page**: a new Integrations page under the addon's settings lists the addons Monra Bag System works with (Quest Tracker Pro, Who Won That, Pawn, and the bag and UI addons it steps aside for), what each adds, whether it is active, and a CurseForge link with a copy box. It also shows how many duplicate features are handled and opens the Who does what window.

- **Redesigned setup guide**: Five steps behind a progress rail. The new **Theme** step shows a small drawing of the real window for every theme (palette, texture, crest, accent) and picking one restyles your open bag and the guide at once; the list is built from the theme list, so new themes appear on their own. **Layout** draws each view inside a small window, then come the vendor chores and when the bags open (one page). The bag window opens beside the guide, every choice is saved the moment it is made, and Back, Next, Skip and the close button all keep it.

- **Tidier settings**: The settings went from about 85 controls on one long page to one short page with **8 controls and the setup guide button**, plus two subpages. The main page (**Esc > Options > AddOns > MonraBagSystem**, or `/mbs options`) has no section headers and holds only what players change in their first week: Default bag view (All Items / OneBag / Plain bag / MultiBag), Theme, Window scale, **Hide the Blizzard bag bar**, Open bags automatically, Auto-sell trash, Auto-repair and Language. The subpages are **Categories** (one switch per built-in category, Recent Items included) and **Custom colors** (a picker for each part of the windows). The More options and Integrations pages are gone. Everything else is fixed to the value most players had: the accent color always follows the theme; the window texture belongs to the theme and the background opacity is fixed; item borders, faction and guild emblems and the item level are always on; the BoE / WuE tag on the tiles is gone (it was off by default and crowded the item level; BoE and BoA still work in the search box); the slot size is fixed; the help when the bags are full is always on; bags are never closed automatically; equipment sets stay in one Item Set Gear category. The grid columns follow the window: drag the corner grip to resize it, and the size is remembered. Rare chores are slash commands now: `/mbs reset` (window positions and sizes), `/mbs reset categories` and `/mbs clear` (forget the bank snapshot); `/mbs conflicts` opens the "Who does what" window. The Blizzard bag bar is now hidden by default for new profiles (the addon's window replaces it); existing profiles keep what they have. Switches that belonged together became one choice: **Open bags automatically** (Never / vendor, mail, auctions, guild bank and sockets / also crafting and the character panel) and the default bag view with Plain bag. Also hard-wired: pinned items strip shown, empty categories hidden, identical stacks merged, bags sorted once on first open, items routed to special bags, the reagent bag slot in the general grid, the layout never held after a sort, grey-faded junk without a coin badge, the Junk Marker button always shown, new-item glow and uncollected-appearance marks on, guild bank repairs first, sales and repairs reported in chat, the bank opening the bags with it, bank counts in item tooltips, the bank and snapshot starting grouped by category, every Quest Tracker Pro and Who Won That companion feature on (junk suggestions below 50 silver), the unusable tint, empty-slot colors, Alt-click find, darker window edges, ornate titles, texture strength, slot spacing, pins kept per character and extra tooltip counts. Gone as well: bar opacity, junk fade strength, slot count format, the separate bag bar button switches, bag / sort / keyring header icons (always shown), totem rune borders, quest "use" glow, trade highlight in dungeons, separate unusable border, pinned strip in OneBag (Plain bag has none), tooltip anti-taint switch, and following another addon's accent. Saved settings move over once: old switches are mapped onto the new choices, a profile that had Recent Items off keeps that category off, a custom accent or texture falls back to the theme's, and the removed keys are dropped. The setup guide asks only about what is left.

- **Readable crest captions on Dark**: The captions on the silver crest ribbons are dark instead of white (about 6:1 instead of 3:1 contrast); the choice follows the color you actually see, also for picked ribbon colors.

- **Bank and guild bank events settle once per frame**: The game sends one event per changed bank slot (a bank sort or stack split sends dozens in one frame) and several guild bank events for every opening or tab switch. Each one redrew the whole window and rescanned the bank, and the bank snapshot was saved twice per event; the guild bank rescanned all tabs (up to 6 x 98 slots) each time. Now a burst is handled once, one frame later: for 50 bank events 50 redraws and 100 snapshots became 1 and 1, for the nine events of a guild bank opening 9 rescans became 1.

## 0.2.1.9

- **Usable bags in combat**: Combat blocks the game from creating, moving or hiding bag slots, so the bag used to show a read-only preview you could not click. The bag now keeps a ready button for every bag slot and, when combat starts, switches to a plain grid in bag order where items can be used (potions, food, trinkets), also when the window is opened in the middle of a fight. Loot, used items and search keep updating inside the fight, and the category grid returns when combat ends.
- **Usable items stand out in combat**: In that combat grid, items without a "Use:" effect are dimmed a little so potions, food and other usable items are easy to find.
- **Close button in the corner without emblems**: With **Show emblems** off, the window's close button sits in the top right corner instead of beside the title.

## 0.2.1.8

- **Setup guide for new players**: The first login with MonraBagSystem opens a short guide in the addon's own look: pick the layout (All Items, OneBag, Plain bag or MultiBag, each with a small drawing), the theme and window texture, what the slots show (with a sample row that follows the switches), vendor chores and when the bags open and close. Every choice applies at once; Skip or the close button end it. Players who already use the addon do not see it, but anyone can open it again with `/mbs setup` or the **Open setup guide** button in `/mbs`.
- **Help when the bags are full**: When looting, taking a quest reward or buying fails because the bags are full, a small window offers an item from the general bags to destroy to make room: your cheapest junk first, otherwise your cheapest other item (whole stack). It shows what the item is worth: with Who Won That loaded that is its auction, disenchant or vendor value (and the vendor price beside it), otherwise the vendor price. The green check destroys it, the red cross keeps everything and keeps the window away for a minute; the arrow steps through the next cheapest items. Pinned, equipment set, quest and refundable items, and items worth nothing anywhere, are never offered. Toggle: **Help when the bags are full** in `/mbs`.
- **Plain OneBag**: New option **Plain OneBag (no sections)**: OneBag shows every bag as one grid in bag order, quivers and profession bags included, without the Pinned bar or any section header.
- **Slot count without ammo bags**: The free / total slot count no longer includes quivers and ammo pouches, which only hold ammo and made the bags look roomier than they are.
- **Visible free slots on dark themes**: Empty slots now sit on a plate in the theme's button color with a stronger outline, so on Dark and other near-black themes a free slot (for example right after an item leaves it) reads as a slot instead of a hole in the window.

## 0.2.1.7

- **Distinct border for crafting materials**: Common-quality crafting materials and reagents (Trade Goods and Reagent items) now get a warm bronze border with reinforced brass corner brackets instead of blending into plain grey borders; Uncommon and higher materials keep their rarity colors. Toggle: **Crafting material border** in `/mbs`.
- **Recolor the windows**: The new **Colors** page in `/mbs` has a color picker for each part of the bag, bank and guild bank windows: window background, bars (header, footer and sidebar with their buttons and search box), borders, text, crest rings and crest ribbons, plus the accent. Each color works on top of any theme and brings its matching shades along (dimmer labels, lighter borders, darker fields); the ribbon caption takes a dark shade of the ribbon so it stays readable. Changes show at once while the picker is open, Cancel undoes them, and **Reset colors** goes back to the theme. The window background picker moved here from the main page.
- **Themes color the crests**: Every theme except Rustic now gives the faction and guild crest rings and their ribbons its own color (silver for Dark and Graphite, blue for Midnight, green for Forest, red for Crimson, violet for Violet). Rustic keeps the game's gold and parchment.
- **Window texture follows the theme**: With any theme but Rustic, or with your own background color, the window texture and the soft light at the top of the window take the background's hue instead of staying warm brown.
- **Readable crest captions on tinted ribbons**: On a recolored ribbon the battle cry and guild name are light text with a dark shadow instead of dark ink, which sank into the darker ribbon. Rustic keeps dark ink on parchment.
- **Sharper settings gear**: The settings button at the foot of the sidebar uses the game's crisp gear icon (with its lit hover state) instead of the blurry 16px button art.

## 0.2.1.6

- **Search keeps the window size**: Searching in the bag window no longer shrinks it when only a few items (or none) match; the window keeps the size it had when the search started. Dragging the resize grip during a search still sizes it by hand.

## 0.2.1.5

- **Search clears on close**: Closing the bag, bank, guild bank or Bank Snapshot window now empties its search box, so the next opening always shows all items.

## 0.2.1.4

- **Snappier bag window**: Gold and currency changes (looting, selling, quest rewards, honor ticks) now only update the footer instead of rescanning the bags and redrawing the whole grid. The faction and guild crests are laid out again only when the window width or the emblem setting changes, not on every bag update, and each bag change counts the bags once instead of twice for the new-item and recent marks.
- **Cleaner transmog badge**: Items with an appearance you have not collected now show a small violet gem in the top-left corner instead of Blizzard's cosmetic frame squeezed into a badge, which left stray pink corner marks on the icon.

## 0.2.1.3

- **New default look "Rustic"**: Warm leather browns with WoW gold, translucent bars, and the windows tiled with the game's own Rock texture. Profiles still on the old default Dark theme switch over once; any other chosen theme is kept.
- **New inventory layout**: A large centred title (WoW's Morpheus font) with a larger close button right beside it on the first row, the slot count with the small buttons on the second, then a full-width search box. The sidebar is a darker column down the whole left edge with a settings button at its foot; the footer is a darker strip with a Bank button framed like a slot on the left (opens the bank at a banker, otherwise the Bank Snapshot) and the currencies right-aligned with thin dividers. The Junk Marker button sits in the header, just right of Sort. Applies to the bag, bank and guild bank windows.
- **Faction and guild crests**: Your faction's crest sits over the top-left corner of the windows and your guild's tabard emblem (in its emblem color) over the top-right one, both on black in WoW's gold ring. Each rests on a parchment ribbon along the top edge with "For the Horde!" / "For the Alliance!" (localized) or the guild name; both ribbons share one width that fits guild names up to the 24-letter limit. Toggle: **Faction and guild emblems** in `/mbs`.
- **Quieter category grid**: Smaller, muted section captions with a faint line, tighter spacing between sections, and the free bag slots shown as a block of empty plates after the last section in All Items, so the window reads as one inventory grid. Dropping an item on a plate puts it in that slot.
- **Slot details**: Stack counts sit in the top-right corner, item level in the bottom-right, status badges (junk, quest, transmog) in the top-left; quality borders are crisp and fully opaque; free slots are translucent plates with a faint light outline.
- **Almost borderless windows**: The bright frame line is replaced by a dark seam, and the outer shadow is smaller and only drawn around the main windows (no longer around popups and menus).
- **Narrow icon sidebar by default**: The category sidebar starts collapsed to icons in the bag and bank windows; the arrow still expands it.
- **New appearance options**: Window texture (None, Rock, Marble, Wooden planks, Dark oak, Leather, Dark dialog, Stone tile), texture strength, darker window edges, and ornate window titles. They work with every theme.
- **Translucent windows by default**: The window background is translucent by default, so the world shows faintly through the window body while slots, text and borders stay fully solid. Profiles still on the old default 95% move over once; any other chosen value is kept.
- **Finer window craft**: Fading separator lines, a soft shadow behind the title row, sidebar and footer, a faint warm light at the top, borderless header buttons that light up on hover or when active, arrow toggles on section headers, and darker slot plates for cleaner quality borders. Item icons sit in a soft inner shadow, empty slots form a clearer grid, and windows cast a soft outer shadow so they stand off the world behind them.
- **Shorter category list**: Only the basic categories are on by default (Pinned, Recent, Item Set Gear, Weapons / Trinkets, Armor, Consumables, Trade Goods, Quest Items, Miscellaneous, Junk, plus the reagent and special bag sections). Potions, Food & Drink, Elixirs & Flasks, Totems, Gear Enhancements, Camp Items, Class Reagents and Professions can be turned on in the new **Categories** page of `/mbs`. A turned-off category disappears from the sidebar and its items join the broader category that fits (Potions go to Consumables, Totems to Armor, Recipes and Gems to Trade Goods) instead of Miscellaneous. Existing profiles switch once only if you never turned categories off, reordered them, or renamed or assigned items to them; Reset categories restores the basic set.
- **New items stand out**: Items you got since you last closed the bags get a warm golden glow and a small star, pulse twice when you open the bags, and stay marked until you hover them or close the bags. A stack that grew counts as new; items you only moved or sorted do not. The marks survive /reload. Toggle: **Highlight new items** in `/mbs`.
- **Tighter grid, more see-through windows**: Slots sit 3 px apart (was 4) and the window background opacity defaults to 60% (was 80%). Profiles still on the old defaults move over once; any other chosen value is kept.
- **Hunter ammo tile**: Hunters get a small slot-framed tile in the hunter class color at the left of the bag footer, showing the ammo in use and how much is left (red below 200, greyed when out). Hover it for the item tooltip.
- **Keyring button**: The keyring header button now uses a flat key glyph that matches the other header buttons.
- **Stronger window texture**: The window texture shows more by default (strength 80, was 50). Profiles still on the old default move over once; any other chosen value is kept.
- **Same icon size in and out of combat**: All tiles show the whole item icon, so icons no longer change size when combat starts.
- **No more half-cut rows when scrolling**: The mouse wheel now moves the bag, bank, guild bank and bank snapshot grids one whole row (or section caption) at a time, and a row that would only half fit above the footer is hidden, so the top and bottom edges always show complete rows.

## 0.2.1.2

- **Banker can be clicked again right after closing**: Closing the bank or guild bank window now really ends the interaction with the NPC (Forever has no global `CloseBankFrame`/`CloseGuildBankFrame`), so you no longer have to walk out of range before reopening it.
- **Right-click on the bag bar / bank tab bar**: Hiding a bag or bank tab with right-click no longer throws a Lua error.

## 0.2.1.1

- **No sorting during a trade**: The client sorter (used when slots are locked) no longer moves items while the trade window is open; it still works at the bank.

## 0.2.1

- **Guild Bank window & single-character snapshot**: Live Guild Bank replacement (`MonraGuildBankFrame`) plus `/mbs guild` offline snapshot, left tab rail, remaining withdrawal counter, Tab/Category view toggle, Item/Money transaction logs, gold Deposit/Withdraw popups, buy tab prompt, and leader/officer tab editor (`Name`, `Icon`, `Description`).
- **Advanced Search syntax & Search Focus Guard**: Added query operators (`&`, `|`, `!`, `""`, `<`, `>`, `=`, `:`, `~`) covering quality, item level (`ilvl:`), required level, type/slot, bind (`boe`/`boa`/`bop`/`bou`), quest, set items (`set`, `set:<name>`), transmog (`collected`/`uncollected`), tooltip text (`tt:`), plus auto-rules on custom categories via the sidebar menu. Clicking outside the search box (into the game world, empty/item slots, headers, sidebar rows, or entering combat) now drops search focus automatically so keybinds never get trapped while bags stay open.
- **Client-side Sorter & Slot Locking**: Right-clicking Sort opens a menu for `Lock Slots from Sorting` (or switching to the client-side sorter); locked slots stay pinned in place across sorts.
- **Item indicators & interactions**: Equipment set border (`setBorder`), uncollected transmog badge (`showUncollected`), Blizzard new-item glow (`showNewItemGlow`, cleared on hover), bag-family colored empty slots (`colorEmptySlots`), `Alt+Left-Click` Flash Find across open windows, bag-bar hover highlight & right-click hide bag/bank tab, and `Shift+Left-Click` on an equipment set section header/sidebar row to equip the set.
- **Tooltips, Currencies, Auto-Open/Close & Bindings**: Expanded currency bar up to 12 tracked tokens with real Blizzard tooltips and click actions; added taint-safe text `SellPrice` rendering (`antiMoneyTaint`), Equipped/Mail/Guild Bank item counts in tooltips, extended Auto-Open/Auto-Close triggers (Guild Bank, Crafting, Socketing/Transmog/Upgrade, Character Info, Combat, Vehicle, World Map), `AddonCompartmentFrame` entry, native `Bindings.xml` keybinds, and `/mbs guild`.
- **Bag and bank value**: With Who Won That, the bag footer value counts only the bags and the bank window shows its own value for the bank tabs; the gold amount now sits at the same height as the value and slot count.
- **Forever-only code**: Removed fallbacks and branches for other WoW clients (old global container/item APIs, legacy tooltip hooks, client detection, Warband-only bind text); the addon targets WoW Forever only.

## 0.2.0.14

- **Sort fills the backpack first**: Sort (and the first-open auto-sort) now packs items into the backpack and then the following bags, leaving the free slots at the end of the last bag; new loot goes there too. The "Sort to bottom" option still reverses this.

## 0.2.0.13

- **Smooth window resizing**: the bag and bank window edge now follows the cursor pixel by pixel while the grid reflows only when a whole column is gained or lost; on release the width snaps to the nearest column.
- **No jump when grabbing the grip**: a drag starts from the columns shown on screen (the fitted bag window can show fewer than saved), and the width you leave stays until the window closes.
- **No stutter while dragging**: during a drag the bags and bank are only laid out again, not rescanned; one full refresh runs on release.

## 0.2.0.12

- **Bag window fits its content**: the bag window narrows to the widest row it actually draws (never below 8 columns), so a few small categories no longer leave a wide empty band on the right. While the window is open the width only grows, so it never pulls its edge in under the cursor; it fits again on the next open.
- **Resize grip snaps to whole columns**: dragging the grip of the bag or bank window now reflows the grid live, one column at a time, so the width you let go at is exactly the width that gets saved. Bag columns stay within the settings slider's 6-18 range (bank 6-20); an older saved value above that is clamped.

## 0.2.0.11

- **Bank Snapshot and Keyring never cover the bag window**: when one of these windows would overlap the bag window (on opening, after being dragged onto it, or when the bag window is moved, resized or opened over it), it moves beside the bag window: left side first, then right, below or above, whichever has room. The Bank Snapshot remembers its new position.

## 0.2.0.10

- **Pinned items always in view**: pinned items now live in a fixed strip above the scrolling grid (All Items, OneBag and MultiBag), never scroll away or collapse, and the window grows so the whole strip fits. Strip tiles are 4 px larger than grid tiles.
- **Larger item tiles**: the default slot size grows from 34 to 38 px in the bag, bank and keyring windows (profiles still on the old default switch over once; a custom size is kept).
- **Trade offers on top**: while a dungeon/raid trade is open, highlighted conjured water/food (Mage) or Healthstones (Warlock) move into a **For Trade** section at the very top of the fixed strip, above pinned items.
- **Faster trade open/close**: the trade event, the TradeFrame hook and the interaction-manager event now cause a single bag redraw on the next frame instead of up to three; trade-offer checks are skipped entirely when no trade is open.
- **Items go to the bag made for them**: after looting (and when combat ends) herbs, ore, ammo, soul shards and other family items move from the general bags into a matching profession, ammo or soul bag, and crafting reagents into the reagent bag when one is equipped (class spell reagents stay in the general bags: the game does not allow them in the reagent bag). One item at a time, never in combat, during a sort, while trading/mailing/at a vendor or while the mouse is over the bags; a drop the game refuses goes back to its slot and is not retried. Toggle: **Move items into matching bags** in `/mbs`. The **Sort** button runs this first (even with the mouse over the bags) and then sorts.
- **Class Reagents category**: spell reagents and class-only materials of your class (e.g. Arcane Powder and Runes for Mages, candles for Priests, Symbols for Paladins, seeds and herbs for Druids, Ankhs for Shamans, Soul Shards for Warlocks, powders and poison materials for Rogues) get their own category.
- **Very long pinned lists** are clipped so at least one grid row always stays visible instead of the strip running over the footer.

- **WoW Forever trade highlight reliability**: added `PLAYER_INTERACTION_MANAGER_FRAME_SHOW`/`HIDE` (`TradePartner`), `TradeFrame` hook/visibility fallback, `GetInstanceInfo` dungeon/raid fallback, custom conjured consumable tooltip fallback (`subClassID` 0 or 5), and raised overlay/glow frame levels so the pulse stays visible over slot layers.
- **Shaman Totems category & runic border**: added a dedicated **Totems** category covering the four classic Shaman bag totems (Earth, Fire, Water, Air) and equippable Relic Totems, with a custom carved runic border tinted by element on bag totems and Shamanic blue on Relic Totems (`totemRuneBorder` toggle in `/mbs`).
- **Consumables split**: separated **Food & Drink**, **Potions**, and **Elixirs & Flasks** into their own categories inside *Adventure Prep* alongside remaining **Consumables**, including one-time migration for existing saved category orders.

## 0.2.0.9

- **Dungeon & raid trade highlight**: while trading inside a dungeon or raid, Mages get a pulsing blue frame on conjured water and food in their bags, and Warlocks get a pulsing green frame on tradeable Healthstones (can be toggled under Appearance & Grid in `/mbs`).

## 0.2.0.8

- **Smoother auto-sort on first open**: opening the bags or bank now draws the window once instead of twice, first-open auto-sort waits briefly after the window appears and skips Blizzard's full sort in All Items when nothing needs moving into special/reagent bags or consolidating, and intermediate bag updates during a sort merge into one final redraw.
- **Faster bag and bank refreshes**: slot lock events update only the affected slot using cached junk state, pooled item buttons keep their bag parent and overlay fonts across refreshes instead of re-parenting and re-styling every tile, item sort fields are cached across scans, and closed bank tabs are no longer scanned for equipment sets on bag refreshes.

## 0.2.0.7

- **One "Who does what" window** for Monra Bag System, Quest Tracker Pro and Who Won That: every feature two addons both do is listed in one place with one look. Questions about other addons (which addon sells junk, repairs, shows the bank count or opens the bags) are answered there with two buttons, and "Ask again" brings a question back.
- The window opens by itself after login only when there is a new question, and one chat line sums up what our addons settled between themselves. The one-at-a-time popups and MonraBagSystem's own conflict chat lines are gone.
- `/mbs conflicts` opens the window, `/mbs conflicts list` prints the list in chat, `/mbs conflicts reset` still forgets your answers.
- The Integrations page shows a short summary (settled automatically, your choices, waiting) and a "Who does what..." button instead of the long list.
- Giving the bag window to another bag addon asks for a UI reload.

## 0.2.0.6

- **Bank line never doubled**: when you give the tooltip bank count to another addon, Who Won That's Loot Book still leaves out its own bank line, because that addon already shows one. Quest Tracker Pro now uses the MonraBagSystem bank snapshot instead of saving a second copy of your bank.
- The Integrations page links to Quest Tracker Pro's real CurseForge page (the old link was broken).
- **No feature runs twice.** When another addon also sells junk, repairs, adds a bank count to item tooltips or replaces the bags (EllesmereUI, ElvUI, Leatrix Plus, Scrap, Vendor, Dejunk, Peddler, Syndicator, BagSync, Altoholic, Baganator, Bagnon, Combuctor, AdiBags, ArkInventory, BetterBags, Tukui, NDui), MonraBagSystem asks you once per character which addon should do it. Until you answer, nothing changes. If you pick the other addon, ours steps aside (and comes back by itself when that addon or its option is gone); if you pick MonraBagSystem, EllesmereUI's matching option is turned off for you and given back if you change your mind.
- The bag window is never turned off without your answer; given to another bag addon, `/mbs` still opens it by hand.
- With Quest Tracker Pro and Who Won That nothing is asked: they leave auto-sell, auto-repair and the bank count line to MonraBagSystem by themselves. You get one chat line per character when that happens.
- New `/mbs conflicts` lists every handled conflict (`/mbs conflicts reset` forgets your answers and asks again), and the Integrations page has a "Handled conflicts" section with buttons to change who does what.
- For other addons and conflict-checking tools: `MonraBagSystemAPI.GetHandledConflicts()` and `conflictProtocol = 1`, plus `X-Conflict-Handling` and `X-Handles-Conflicts-With` in the .toc file.

## 0.2.0.5

- Fixed: the red "unusable" tint and border no longer show up on items you can use (bags, trinkets, ammo). Only real requirements count now: level, class, race, profession skill, reputation, specialization, an already known recipe, or armor and weapon types you cannot wear; any other red tooltip line is ignored.

## 0.2.0.4

- Companion addons can now tell whether the "In Bank: X" tooltip line is on, so Who Won That no longer adds a second bank line to its Loot Book tooltips.
- **Works with Quest Tracker Pro**: with Quest Tracker Pro installed, auto sell keeps an item marked as junk while a quest in your log still needs it (or it starts a quest you can still take). Quest Tracker Pro leaves vendor selling and repairs to the bags while those options are on here, never sells items you pinned, and reads the bank snapshot for its bank reminders. Every addon still works fully on its own.
- The sort button in OneBag and MultiBag sorts right away, without the "uses Blizzard's sort" confirmation popup.
- **Quest badges** (with Quest Tracker Pro): a gold ! on items that start a quest you can take, a blue ! on items a quest in your log needs, in the bags, the bank and the Bank Snapshot.
- **Quest Items category** (with Quest Tracker Pro): items a quest in your log needs move to Quest Items, whatever their item type, and go back to their own category once the quest is done. Can be turned off.
- **Bank glow** (with Quest Tracker Pro): in the bank and the Bank Snapshot, items a quest in your log needs pulse with a gold frame.
- **Quest item clean-up** (with Quest Tracker Pro): a Clean up button in the Quest Items and Junk headers opens Quest Tracker Pro's clean-up window. Quest items no quest needs any more (leftovers after a quest) get an **RP** badge and move to Junk; an item a quest in your log needs, or one that starts a quest, never does.
- **Bag value** (with Who Won That): the footer shows what your bags are worth; hover it for the breakdown by source and the most valuable items.
- **Suggested junk** (with Who Won That): in Junk Mark Mode, cheap items that are not junk yet get an orange frame (the limit in silver is a setting).
- **Shared accent**: new accent choices "Match Quest Tracker Pro" and "Match Who Won That", listed when that addon is installed and updated live when its colors change.
- **Integrations page** under Esc > Options > AddOns > MonraBagSystem: every supported addon with its status (active, turned off, not installed), what it adds and a link to copy.
- The options of each companion addon appear in a new Integrations section only when that addon is installed.
- Faster with Quest Tracker Pro: only quest items are checked for the clean-up junk check (that check scans the bags and the quest log), and the open windows are redrawn after quest log updates only when a quest badge, category, glow or RP badge actually changed.
- Faster with a shared accent: a theme notice from Quest Tracker Pro or Who Won That redraws the windows only when its accent color really changed.
- Faster with Who Won That: the "In bags" counts its Loot Book asks for come from one bag scan, kept until the bags change.
- Less memory churn on every bag redraw: item slots reuse their theme and font records instead of creating new ones.

## 0.2.0.3

- Fixed category/group input popups, Escape key closing for all windows, saved window position restoration, Bank Snapshot age and tooltip count colors, Settings percentage sliders (`bgOpacity` / scale / opacity), and guild-bank repair / selection-mode / combat-lockdown edge cases.
- Bags opened automatically by a vendor, mailbox, auction house or the bank now close again with that panel, and stay open if you had opened them yourself.
- OneBag and MultiBag show pinned items in their own strip at the top; the bank window now has the Pinned category and respects disabled categories.
- Item cooldowns and locked (picked-up) items update live without a full redraw; tooltip scans, cooldowns and events are safe against secret values.
- Fixed the Settings window scale slider showing the wrong value for scales above 100%.
- Closing the bags or bank during combat no longer loses item buttons, which could leave stale tiles over the window afterwards.

## 0.2.0.2

- OneBag always shows quivers, ammo pouches and profession bags as their own sections (with the bag name), instead of mixing them into the grid.
- Auto sort: the first time the bags open after login (not in combat, not at a vendor, bank, mail or trade) the addon runs Blizzard's bag sort once, which puts ammo into quivers, herbs into herb bags and reagents into the reagent bag. Can be turned off with "Sort bags on first open".
- Removed the lock/unlock window button (and the lock state) from the bag and bank headers; windows can always be moved and resized.
- The header's bags button now stays highlighted while its bag bar is open.
- Removed the addon logo from the bag and bank window headers, and its "Show logo" option.
- Bank: the bags button now opens a row of bank bag slots: each slot shows the icon of the bag placed in it (with its free-slot count and the bag tooltip), click or drag to pick up or swap a bag, and the next slot can be bought through Blizzard's own secure purchase button. A fresh bank offers its free first tab with an "Open Bank Slots" button.
- Fixed the sort confirmation (OneBag / MultiBag) and the delete-category confirmation, which showed an empty popup and did nothing. The "don't show again" checkbox of the sort prompt is gone with this.
- OneBag now merges identical non-gear stacks (materials, potions, ...) into one tile with the total count, like All Items. The absorbed slots disappear from the grid; the "Merge duplicate stacks" option controls both views.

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
