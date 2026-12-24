## 1.4.1.7-202612241932

- Auction house prices updated (2026-12-24 19:32 UTC).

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
