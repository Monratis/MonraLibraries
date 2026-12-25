# AGENTS.md - working rules for Monra addons and Monra - Libraries

## Settings that change how something looks must show it

Whenever a setting changes what the player sees (layout, size, colours, position, animation), offer it with a
visualisation, so the player sees what they are choosing before they choose it.

- Use the hub's picture cards: `api.CreatePictureChoiceInitializer(setting, choices, tooltip)` in
  `Libs/HubSettings.lua`, one card per choice, each with a label, a short note and a picture.
- A picture always shows the addon's real window: its own frames, rows and styling, built by the same code the game
  runs (scaled down, with sample data). Never draw a simplified mock-up of a window that exists. If the drawing code
  only works on the live window, change it so it can draw into a copy as well.
- Show every choice, the current default included, not only the new one.
- With an older library that has no picture cards, fall back to a checkbox or dropdown.
- This applies to every Monra addon that registers its settings with the hub.
