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

## Opus must approve every release (user rule)

- **No release without Opus's approval**: before creating or pushing a version tag, publishing to CurseForge or running
  the release workflow, a separate review agent on the Opus model (`model: "opus"`, read-only) reviews everything that
  has changed since the last release and says it is safe to release.
- "Do not release" means: fix the findings and ask Opus again. Any code change after its approval needs a new look.
- No second review for code Opus has only just seen (user rule, 2026-12-26): when its recent review covers the code
  being released, release on that; a version bump or changelog line does not count as a change.
- This does not replace the user's own request: release only when the user asks, and only after Opus agrees.
- If Opus cannot be run, do not release; tell the user.
