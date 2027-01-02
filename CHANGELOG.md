## 1.4.1.46-202701020049

- Auction house prices updated (2027-01-02 00:49 UTC).

## 1.4.1.18

- Settings pages can show a wide preview under a setting.

## 1.4.1.19

- Knows the bags by their new addon folder, MonraUIBags (Monra UI).

## 1.4.1.20

- "Who does what" has a new look: one card per other addon, "Ours for all", and a button that turns the whole addon off (or back on).
- For ElvUI, GW2 UI and Tukui, picking ours now switches their matching module off and picking theirs gives it back (after a reload).

## 1.4.1.21

- Fixed a Lua error ("attempt to compare a secret number value") when pressing a button in an addon's settings.
- Removed two likely causes of "MonraLibraries has been blocked from an action" when pressing Esc; the reload question is now a window of our own.
- Lua errors and blocked actions of all Monra addons now open a window with the text ready to copy (/mlib errors).

## 1.4.1.22

- Monra Edit Mode: a much smaller bar. X and Y of the chosen block can be typed in (Enter puts it there); the arrow keys still move it by 1, with Shift by 10. Grid, snap, attach and size buttons are behind "More".

## 1.4.1.17

- Theme colours painted again and again no longer make new memory each time.

## 1.4.1.15

## 1.4.1.16

- A new shared theme, "Canvas": neutral charcoal with gold, the look of Monra UI's windows.

- Switching something that needs a reload no longer asks at once: the question comes when you close the window, and "Reload to apply" stays on it.

## 1.4.1.14

- Edit mode: blocks that allow it get Shorter / Longer buttons (minus and equals keys; with a controller Back, then D-pad left and right).

## 1.4.1.13

- On-screen chat keyboard for the controller (and the mouse), with letters for the language of your game (Polish on an English client) or one you pick. Under the Gamepad UI it opens with the game's chat; also from Monra Addons, "All addons", "Open keyboard", or a key binding.

## 1.4.1.12

- "Who does what" opens at login with a controller too when it has a new question.

## 1.4.1.11

- Edit mode for every Monra addon: move all their blocks on one screen, with a grid and snapping, by mouse, keyboard or controller. A block can be attached to another, or take its width or height. Open it with "Move frames" in Monra Addons or `/mlib edit`. The blocks can also be dragged while the game's own Edit Mode is open.

## 1.4.1.10

- Themes for the Monra addons (Monra, Midnight, Rustic, Emerald, Black), with the class colour or the theme's own as the accent. Picked in Monra Addons under "All addons"; every addon also has a choice of its own.

## 1.4.1.9

- Monra Addons lists Monra UI, the core of the EasyBags and unit frames modules.

## 1.4.1.8

- A window beside the game can be handed the controller directly (used by Quest Buddy for the game's quest shortcut).

## 1.4.1.7

- With a controller, closing "Who does what" goes back to Monra Addons.
- D-pad left turns a switch off and right turns it on, on an addon's page and in its settings.
- D-pad up and down follow the page as it is laid out.
- The address window no longer asks a controller player to press Ctrl+C.
- The hints at the bottom show only what the buttons do where you are.
- "Reset this page" can be used with a controller.

## 1.4.1.6

- "Who does what" with a controller: D-pad up and down move line by line, left and right pick the addon, A switches, X gives an addon all its jobs, Y asks again, LB / RB jump between sections. The buttons are drawn on what they press.

## 1.4.1.5

- Monra Addons has a slimmer top: the name and search in one row, the addons as tabs under it, with close-ups of their emblems.
- Monra Addons reads better: larger text, taller lines, every switch says On or Off, the help has wider line spacing.
- With a controller the help panel follows the focus, B closes the link box, RB on "All addons" goes to the first addon.
- Monra Addons has a new look, made for mouse and keyboard first: the addons' emblems on top, a painted page for each with its main switches, and all its settings behind "All settings", with the help for a setting beside the list. A controller works on the same window.
- "All addons" now also holds writing scan prices to Auctionator (until now a chat command only).

## 1.4.1.4

- Sounds for Monra addons: a shared list of win and no-win sounds from the game, with an "Off" choice and a speaker button to hear the pick (used by Who Won That 4.29.19.3).

## 1.4.1.3

- Window size: one setting for all Monra addons (70-150%), in the hub under "All addons" or with /mlib size 120. Windows no longer grow past the screen.

## 1.4.1.2

- Controller, experimental and off by default: /mlib wheel on (then /reload) puts the Monra addons on the third page of the Start menu wheel.

## 1.4.1.1

- Controller: hint bars and the Monra addons' buttons show the game's pictures for the pad in your hands (Xbox, PlayStation, Switch).

## 1.4.1

- Hub: "Report a bug / idea" on every public addon's page shows the address for a new GitHub issue, ready to copy.

## 1.4.0

- A new player sees the Monra addons' setup guides one at a time, not on top of each other.
- Controller: a panel or pop-up can have its use-item or cast button pressed with the pad, once you hand it the pad (the shared helper's `secureButton` option).
- Controller: the game menu, the game's questions, ready checks and guild invites keep the controller even after you handed the pad to a panel.

## 1.3.1

- Conflict window: logging in or reloading in combat no longer stops its checks for the rest of the session; "Ask again" turns our own addon back on in every case; answers are remembered when no other Monra addon is installed; all languages have the newer texts.
- Auction prices: the price list holds every price after your own scan (the `/mlib` count was wrong), an older scan no longer replaces a newer one, item IDs given as numbers no longer cause an error, and prices from your scan are no longer credited to Blizzard alone.
- Hub: "Reload to apply" appears for every kind of setting that needs it; jumping to a search result no longer fails on a hidden setting; folded modules remember their state per character and realm.
- Data is published only when every faction auction house has prices.

## 1.3.0

- Controller: pages an addon draws itself (such as Integrations) can be walked in the hub, and pop-ups and panels next to game windows take the pad after View.
- Controller: the shared helper can walk every button, check box, slider and edit box of a window by itself, so the Monra addons' own windows are now usable with a gamepad.
- Hub: settings can be picked from pictures, side by side, so you see what you are choosing (mouse or controller).
- Hub: a module's switch also turns off the picture settings in it.

## 1.2.0

- Controller support (new): the hub and the conflict window can be driven with a gamepad, and the Monra addons get a shared helper for it (`/mlib gamepad` shows what is detected).
- Hub: settings can be grouped into modules that start folded, each with a switch that turns the whole module off.

## 1.1.1

- Monra addons that scan the auction house can hand their prices over (`MonraAHData.Submit`): they are kept between sessions, answered by `MonraAHData.Price` when newer than the published data, and written to Auctionator's database, so SkillUp and other addons that read Auctionator see them. `/mlib auctionator off` stops the last part.

## 1.1.0

- Hub first page: bigger art, readable descriptions, clickable tiles, the slash command under the name, and a card with the price age and "who does what" in the empty place.
- The hub window is no longer see-through.
- Hub: cleaner tabs, lighter search results and dropdown lists (Enter takes the first result), settings fade out where there is more to scroll, and a readable slider value.
- In the hub, a missing Monra addon is greyed out with a "Get it on CurseForge" link.
- One shared engine for "who does what" (`MonraConflicts`); the addons move to it in later versions.
- The hub and the word "Monra" take the colour of your class.
- Esc > Options > AddOns has one "Monra Addons" entry with a button to the hub instead of a panel per addon.
- Monra Addons hub: a button in the Esc menu (or `/mlib hub`) opens one window with all Monra addons on the left, their settings pages as tabs and every option inside.
- The addon list groups this addon under "Monra Addons".

## 1.0.1

- Only /mlib opens this addon (/mau is gone), and the shared "Who does what" window is up to date.

## 1.0.0

- First version: auction house prices (EU and US) for Monratis' addons, and the shared "Who does what" window.
- `/mlib` shows which data is in use.

## 1.4.1.23

- MonraActionGlow: buttons an addon hands over light up for what works on the target now (interrupt, stun, purge,
  dispel, breaking out of fear or a root).

- A settings page an addon draws itself may be wider than the text pages (up to the whole window).

## 1.4.1.24

- War Stomp and melee interrupts and stuns light up only when a swing reaches the target: a character standing at range is no longer told to use them.
- Melee interrupts stay dark out of reach even when the game hides whether the cast can be stopped.
- "Who does what" and the login notice list conflicts that cover several features again (Quest Buddy).

## 1.4.1.26

- More stable: an error in one addon's page, window, button light or listener no longer stops the others; each is reported once in the error window (/mlib errors).
- Values the game hides in combat are recognised before they are used, which removes a group of Lua errors.

## 1.4.1.25

- A shared profiler for the Monra addons (time, garbage and long frames), used by Quest Buddy's /qb perf.

## 1.4.1.27

- "Who does what" also finds addons it did not know: two that took over the same part of the game's screen are asked about, and nothing is turned off without your choice.
- Two other addons doing the same job (nameplates, auction house and more) are asked about too.
- With the Gamepad interface the "Who does what" window never opens by itself; a chat line says a question is waiting.

## 1.4.1.28

- Your own auction scan is no longer ignored in favour of older published prices: the prices now carry the time Blizzard read the auction house.
- A data release with a missing or incomplete auction house is no longer published.

## 1.4.1.29

- Internal code cleanup.

## 1.4.1.30

- Opening the game menu in a fight no longer causes a blocked action: the Monra Addons button goes under the menu then.
- The Lua error window keeps the whole stack of every error.

## 1.4.1.31

- Monra addons now ask their questions in windows of our own instead of the game's, which caused blocked actions (Esc, gamepad, action bar).
- Opening Monra's settings from the game's no longer closes the game's settings for it.

## 1.4.1.32

- Edit mode: blocks can offer their own buttons (rotate, reverse order) and be resized by dragging a corner or with a controller.

## 1.4.1.33

- The on-screen keyboard suggests words and has quick phrases. It learns the words you use; the hub can switch that off and forget them.
- "Who does what" knows about controller addons.

## 1.4.1.34

- Edit mode: a window that lies high on the screen layers, such as Who Won That's "You won" message, can be dragged again, also in the game's Edit Mode.
- The settings use the whole width of the window: the Help panel is gone, and a setting's description shows in a tooltip.

## 1.4.1.35

- The on-screen keyboard no longer pops up when the chat is opened from a real keyboard, and closes when you type.
- Controller: Edit UI can be reached from the front page of Monra Addons.

## 1.4.1.36

- Controller: Monra windows leave the pad to the game while a game panel, the radial menu or a game popup has it, and hidden leftovers no longer block them.
- The on-screen keyboard opens above the chat and stays where you drag it (until a reload).
- On an English client the keyboard suggests English words and quick phrases; the Polish letters stay.

## 1.4.1.37

- Fixed a cause of Exit Game being blocked until a reload after using the Monra Addons button in the game menu (mouse and keyboard).

## 1.4.1.38

- Controller: windows start on their main list and never on a text box, and left / right reach a column standing beside.

## 1.4.1.39

- "Gamepad support" switch for all Monra addons: off, the controller is left to the game or another addon (takes a reload).
- Monra UI's bag settings are a page of Monra UI, without a tab of their own.
- The CurseForge link of Monra UI leads to its new address.

## 1.4.1.40

- Monra Addons window: going back from the controller to the mouse no longer leaves the button hints over the buttons.

## 1.4.1.41

- Controller: hold View / Select to take the pad to a panel or pop-up of a Monra addon; hold again for the next one, B gives it back. Nothing to type any more.

## 1.4.1.42

- A pop-up that comes up by itself (a friend invite) no longer takes Esc away from the window you are in.
- Edit UI: right-clicking a block while the game's Edit Mode is open no longer puts the handles back over its settings; resizing a block moves what hangs on it.
- The reload question takes a controller and no longer appears over another Monra window you have just opened from Monra Addons.
- Error window: our own close cross; a repeating error redraws it at most once a second; blocked actions are reported a frame later.
- Monra Addons window: B closes the search results first; three places where long texts could overlap have more room.

## 1.4.1.43

- Controller: picking a mail field, or a text field of a Monra UI window (prices, amounts, searches, macros), brings the on-screen keyboard up beside it; Done leaves the text in the field, and in the mail LB / RB go from field to field.
- Keyboard: a new look; the right stick click takes the first suggestion.
- Keyboard: Polish letters are typed by holding A (or right-clicking) on a, c, e, l, n, o, s, x, z.
- Keyboard: an English client now gets the English keyboard; pick Polish under Keyboard letters.

## 1.4.1.44

- Controller: the on-screen keyboard also fills the text fields of question boxes, Monra Addons and Edit UI.
- Controller: holding View reaches a pop-up that just came up before a panel that is always there.
- Controller: B on a question inside a window closes only the question.

## 1.4.1.45

- Controller: while another addon has a button on View (the roll pick of Who Won That), View is its own: holding it
  does not move the pad, and a panel that had the pad lets go of it.

## 1.4.1.46

- WoW Forever: shared `MonraErrors.CloseOnEscape` stack for Hub, Reload prompt, and Conflict Center so Esc closes
  only the top Monra window without touching `UISpecialFrames` (avoids Group Finder taint).
- Updated `CURSEFORGE.md` summary and description.
