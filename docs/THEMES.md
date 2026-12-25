# Monra themes: requirements

One theme = one file, `Libs/Themes/<id>.lua`. A theme is **colours only**: the same flat windows in every addon.

**Every theme must also be cool**: the audience is WoW players. Each one has a recognisable WoW identity (a class,
a place, a mood) carried by its accent, title and lines; the spread limits below hold for backgrounds only.

## Rejected by the owner: do not bring back
- Ornate frames from game art, surface textures (stone, leather), vignettes, glossy or raised buttons, tinted banners.
- Whole windows washed in a colour (brown, navy, green). The result was called muddy and ugly.
- Heavy Blizzard widgets (red buttons, metal frames, parchment).

## The look
The reference is `monra`: flat, near-black, thin 1px lines, one accent colour. Another theme differs by its **accent**
and a **barely visible tint** of the dark base. It must look clean and modern, not decorated.

## Limits (checked by `tools/themecheck.lua <id>`)
| role | rule |
|---|---|
| bg, bar, field, panel | every channel at most 0.16; strongest minus weakest channel at most 0.06 |
| panelHi | every channel at most 0.22; spread at most 0.08 |
| field / bg / panel / panelHi | field darkest, then bg, then panel, then panelHi |
| border, sep, edge | quiet lines: contrast with bg 1.3 to 3.5 (black: up to 14); edge not darker than border |
| text | contrast at least 7 on bg, panel, panelHi and field |
| muted | at least 5.5 |
| dim, title, accent | at least 4.5 |

`accent` and `title` are the only saturated colours. All 13 roles stay, the alpha values stay near the current ones,
the theme's `name` does not change.

## Each theme's identity
| id | accent | base |
|---|---|---|
| dark | teal (hue about 170) | cool near-black; it is EasyBags' own Dark |
| midnight | clear blue (hue about 215) | a hint of blue |
| slate | soft steel blue, low saturation | neutral cool grey, the lightest base of all |
| minimal | off-white, no hue | the most see-through window, the quietest lines |
| classic | the game's gold (hue about 46) | a hint of warm |
| rustic | muted copper (hue about 22), not neon orange | a hint of warm, never brown |
| emerald | leaf green (hue about 135), clearly not dark's teal | a hint of green |
| black | bright yellow (hue about 55) | pure black, light lines: the high-contrast theme |
