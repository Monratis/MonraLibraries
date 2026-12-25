-- Monra theme: canvas. Rules: docs/THEMES.md.
-- The look of Monra UI's own windows: neutral charcoal, gold headings and lines, no side colour.
MonraThemes = MonraThemes or {}
MonraThemes.canvas = { name = "Canvas", colors = {
    bg = { 0.055, 0.062, 0.082, 0.98 }, bar = { 0.07, 0.076, 0.096, 1 }, field = { 0.03, 0.034, 0.047, 1 },
    panel = { 0.09, 0.096, 0.116, 1 }, panelHi = { 0.135, 0.14, 0.16, 1 }, border = { 0.24, 0.22, 0.17, 1 },
    edge = { 0.42, 0.36, 0.24, 1 }, sep = { 0.34, 0.3, 0.22, 1 }, accent = { 0.89, 0.75, 0.47, 1 },
    title = { 1, 0.87, 0.56, 1 }, text = { 0.93, 0.92, 0.9, 1 }, muted = { 0.74, 0.73, 0.72, 1 },
    dim = { 0.62, 0.61, 0.61, 1 },
} }
