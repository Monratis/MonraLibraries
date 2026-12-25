-- Checks a theme's own colours against docs/THEMES.md:  luajit tools/themecheck.lua <id>   (run in MonraLibraries)
local id = arg[1] or error("usage: luajit tools/themecheck.lua <id>")
dofile("Libs/Themes/" .. id .. ".lua")
local c, bad = MonraThemes[id].colors, 0
local function fail(s) bad = bad + 1 print("FAIL " .. s) end
local function lin(x) return x <= 0.03928 and x / 12.92 or ((x + 0.055) / 1.055) ^ 2.4 end
local function lum(v) return 0.2126 * lin(v[1]) + 0.7152 * lin(v[2]) + 0.0722 * lin(v[3]) end
local function ratio(a, b) local x, y = lum(a), lum(b) if x < y then x, y = y, x end return (x + 0.05) / (y + 0.05) end
for _, r in ipairs({ "bg", "bar", "field", "panel", "panelHi", "border", "edge", "sep", "accent", "title", "text",
    "muted", "dim" }) do
    if not c[r] then error("missing role " .. r) end
end
for _, r in ipairs({ "bg", "bar", "field", "panel", "panelHi" }) do
    local v = c[r]
    local hi, lo = math.max(v[1], v[2], v[3]), math.min(v[1], v[2], v[3])
    local maxv, spread = 0.16, 0.06
    if r == "panelHi" then maxv, spread = 0.22, 0.08 end
    if hi > maxv + 1e-6 then fail(("%s too light: %.3f"):format(r, hi)) end
    if hi - lo > spread + 1e-6 then fail(("%s too coloured: spread %.3f"):format(r, hi - lo)) end
end
if not (lum(c.field) <= lum(c.bg) and lum(c.bg) <= lum(c.panel) and lum(c.panel) <= lum(c.panelHi)) then
    fail("order must be field <= bg <= panel <= panelHi")
end
for _, r in ipairs({ "border", "sep", "edge" }) do
    local k, top = ratio(c[r], c.bg), id == "black" and 14 or 3.5
    if k < 1.3 or k > top then fail(("%s contrast with bg %.2f (1.3 to %g)"):format(r, k, top)) end
end
if lum(c.edge) < lum(c.border) then fail("edge darker than border") end
for r, least in pairs({ text = 7, muted = 5.5, dim = 4.5, title = 4.5, accent = 4.5 }) do
    local worst = 21
    for _, b in ipairs({ "bg", "panel", "panelHi", "field" }) do worst = math.min(worst, ratio(c[r], c[b])) end
    print(("%-7s worst contrast %.2f (needs %g)"):format(r, worst, least))
    if worst < least then fail(r .. " not readable") end
end
print(bad == 0 and "THEME OK: " .. id or ("THEME FAILED: %d problem(s)"):format(bad))
os.exit(bad == 0 and 0 or 1)
