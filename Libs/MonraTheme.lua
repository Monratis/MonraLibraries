-- The themes of the Monra addons: one list of themes for all of them, and a choice of its own for each addon.
--
--   MonraTheme.ORDER, THEMES[id].name, THEMES[id].colors
--   MonraTheme.STYLE, Get(), Set(id)        the theme of Monra Addons itself (and of whatever follows it)
--   local mine = MonraTheme.Scope("MyAddon")   an addon's own choice, saved here: mine.STYLE, mine.Choice()
--                                           (nil: the same as Monra Addons), mine.Choose(id or nil), mine.Next(step),
--                                           mine.Label()
--   MonraTheme.Colors(id or nil)            a fresh copy of a theme's colours, for an addon that saves the choice
--                                           itself
--   MonraTheme.Fill(texture, STYLE.panel)   SetColorTexture that is painted again on a theme change
--   MonraTheme.Text(fontString, STYLE.dim)  SetTextColor, the same way
--   MonraTheme.Vertex(texture, STYLE.accent) SetVertexColor, the same way
--   MonraTheme.OnChanged(fn)                for whatever draws itself (returns a function that removes it)
--   MonraTheme.SetAccent("auto" | "class" | "theme") / GetAccent()
--
-- A STYLE holds the colours in effect by role, each a { r, g, b, a } table changed in place, so a kept reference
-- stays right. The choices are saved in MonraLibrariesDB, shared by the whole account.
local T = MonraTheme or {}
MonraTheme = T

-- bg: a window; bar: its header, foot and sidebar; field: inputs; panel / panelHi: buttons and cards, hovered;
-- border / edge: quiet and stronger frame lines; sep: dividers; accent: the highlight; title: window titles;
-- text / muted / dim: text from main to faint.
-- (dark, slate, minimal and classic: the looks EasyBags and Quest Tracker Pro had on their own, for all of them)
T.ORDER = { "monra", "canvas", "dark", "midnight", "slate", "minimal", "classic", "rustic", "emerald", "black" }
T.THEMES = MonraThemes -- one file per theme (Libs/Themes), loaded before this one
-- good / bad mean the same under every theme
local FIXED = { good = { 0.45, 0.82, 0.50, 1 }, bad = { 1, 0.38, 0.32, 1 } }

T.STYLE = T.STYLE or {}
local STYLE = T.STYLE
local listeners = T.listeners or {}
T.listeners = listeners
-- region -> { colour table, alpha }, one list per setter
local painted = T.painted or {}
T.painted = painted
for _, setter in ipairs({ "SetColorTexture", "SetTextColor", "SetVertexColor" }) do
    painted[setter] = painted[setter] or setmetatable({}, { __mode = "k" })
end

local function db()
    return type(MonraLibrariesDB) == "table" and MonraLibrariesDB or nil
end

function T.Get()
    local saved = db() and db().theme
    return T.THEMES[saved] and saved or T.ORDER[1]
end

-- "auto" (the default): the Monra theme wears the colour of the character's class, every other theme its own accent.
-- "class" / "theme": always the one or the other.
function T.GetAccent()
    local saved = db() and db().themeAccent
    return (saved == "class" or saved == "theme") and saved or "auto"
end

function T.ClassColor()
    local class = UnitClass and select(2, UnitClass("player"))
    local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = class and colors and colors[class]
    if c then return c.r, c.g, c.b end
end

local roles = setmetatable({}, { __mode = "k" }) -- the tables of STYLE

local function set(style, role, r, g, b, a)
    local c = style[role] or {}
    style[role] = c
    c[1], c[2], c[3], c[4] = r, g, b, a or 1
    roles[c] = true
end

---------------------------------------------------------------------------
-- Readability: whatever the theme (or the character's class) gives, text keeps its contrast with the backgrounds.
---------------------------------------------------------------------------

local function linear(c) return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4 end
local function luminance(c) return 0.2126 * linear(c[1]) + 0.7152 * linear(c[2]) + 0.0722 * linear(c[3]) end

-- the WCAG contrast ratio of two colours, 1 to 21
function T.Contrast(a, b)
    local x, y = luminance(a), luminance(b)
    if x < y then x, y = y, x end
    return (x + 0.05) / (y + 0.05)
end

-- the least a text colour keeps against the worst background it is written on
local READABLE = { text = 7, muted = 5.5, dim = 4.5, title = 4.5, accent = 4.5 }
local BACKGROUNDS = { "bg", "panel", "panelHi", "field" }

local function legible(colors)
    for role, least in pairs(READABLE) do
        local c = colors[role]
        for _ = 1, 20 do
            local worst = 21
            for _, bg in ipairs(BACKGROUNDS) do worst = math.min(worst, T.Contrast(c, colors[bg])) end
            if worst >= least then break end
            -- (every theme is dark: toward white)
            for i = 1, 3 do c[i] = c[i] + (1 - c[i]) * 0.08 end
        end
    end
end

-- the colours of one theme, the accent after the player's choice
function T.Colors(choice)
    local out = {}
    local function put(role, r, g, b, a) out[role] = { r, g, b, a or 1 } end
    local id = T.THEMES[choice] and choice or T.Get()
    for role, c in pairs(T.THEMES[id].colors) do put(role, c[1], c[2], c[3], c[4]) end
    for role, c in pairs(FIXED) do put(role, c[1], c[2], c[3], c[4]) end
    -- the lines round windows and cards, and the headings on them: Monra Addons' gold under Monra, else the theme's
    if id == T.ORDER[1] then
        put("trim", 0.83, 0.66, 0.33)
        put("heading", 1, 0.87, 0.56)
    else
        local edge, title = out.edge, out.title
        put("trim", edge[1], edge[2], edge[3])
        put("heading", title[1], title[2], title[3])
    end
    local accent = T.GetAccent()
    if accent == "class" or (accent == "auto" and id == "monra") then
        local r, g, b = T.ClassColor()
        if r then put("accent", r, g, b) end
    end
    -- the accent darkened, so white text reads on it whatever it is (white and yellow too)
    local a = out.accent
    local k = 0.55
    while k > 0.3 and T.Contrast({ 1, 1, 1 }, { a[1] * k, a[2] * k, a[3] * k }) < 4.5 do k = k - 0.03 end
    put("strong", a[1] * k, a[2] * k, a[3] * k)
    put("strongHi", a[1] * (k + 0.1), a[2] * (k + 0.1), a[3] * (k + 0.1))
    legible(out)
    return out
end

local function fill(style, choice)
    for role, c in pairs(T.Colors(choice)) do set(style, role, c[1], c[2], c[3], c[4]) end
end

local scopes = T.scopes or {}
T.scopes = scopes

local function choiceOf(key)
    local saved = db() and db().addonThemes
    local id = saved and saved[key]
    return T.THEMES[id] and id or nil
end

local function load()
    fill(STYLE)
    for key, scope in pairs(scopes) do fill(scope.STYLE, choiceOf(key)) end
end

function T.Scope(key)
    local scope = scopes[key]
    if scope then return scope end
    scope = { STYLE = {} }
    scopes[key] = scope
    function scope.Choice() return choiceOf(key) end
    function scope.Choose(id)
        MonraLibrariesDB = MonraLibrariesDB or {}
        MonraLibrariesDB.addonThemes = MonraLibrariesDB.addonThemes or {}
        MonraLibrariesDB.addonThemes[key] = T.THEMES[id] and id or nil
        T.Refresh()
    end
    -- the next one of: the same as Monra Addons, then every theme
    function scope.Next(step)
        local now, at = choiceOf(key), 0
        for i, id in ipairs(T.ORDER) do
            if id == now then at = i end
        end
        at = (at + (step or 1)) % (#T.ORDER + 1)
        scope.Choose(T.ORDER[at])
    end
    function scope.Label()
        local id = choiceOf(key)
        return id and T.THEMES[id].name or "Same as Monra Addons"
    end
    fill(scope.STYLE, choiceOf(key))
    return scope
end

local function apply(setter, region, color, alpha)
    region[setter](region, color[1], color[2], color[3], alpha or color[4] or 1)
end

local function remember(setter, region, color, alpha)
    -- only the theme's own colours are painted again; anything else takes the region off the list
    local list = painted[setter]
    if not roles[color] then
        list[region] = nil
    elseif list[region] then
        -- (painted often: the entry is written over, not made anew)
        list[region][1], list[region][2] = color, alpha
    else
        list[region] = { color, alpha }
    end
    apply(setter, region, color, alpha)
end

function T.Fill(texture, color, alpha) remember("SetColorTexture", texture, color, alpha) end
function T.Text(fontString, color, alpha) remember("SetTextColor", fontString, color, alpha) end
function T.Vertex(texture, color, alpha) remember("SetVertexColor", texture, color, alpha) end

function T.OnChanged(fn)
    listeners[#listeners + 1] = fn
    return function()
        for i, other in ipairs(listeners) do
            if other == fn then table.remove(listeners, i) return end
        end
    end
end

-- (one addon's error must not leave the others in the old colours)
local function safely(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and geterrorhandler then geterrorhandler()(err) end
end

function T.Refresh()
    load()
    for setter, list in pairs(painted) do
        for region, entry in pairs(list) do safely(apply, setter, region, entry[1], entry[2]) end
    end
    -- (over a copy: one of them may remove itself)
    local told = {}
    for i, fn in ipairs(listeners) do told[i] = fn end
    for _, fn in ipairs(told) do safely(fn, T.Get()) end
end

local function save(key, value)
    MonraLibrariesDB = MonraLibrariesDB or {}
    MonraLibrariesDB[key] = value
    T.Refresh()
end

function T.Set(id)
    if T.THEMES[id] then save("theme", id) end
end

function T.SetAccent(mode)
    save("themeAccent", (mode == "theme" or mode == "class") and mode or nil)
end

load()

-- the saved choice arrives with the library's saved variables, before any addon that depends on it
if CreateFrame and not T.watcher then
    local watcher = CreateFrame("Frame")
    T.watcher = watcher
    watcher:RegisterEvent("ADDON_LOADED")
    watcher:RegisterEvent("PLAYER_LOGIN")
    watcher:SetScript("OnEvent", function(self, event, name)
        if event == "ADDON_LOADED" and name ~= "MonraLibraries" then return end
        self:UnregisterEvent(event)
        T.Refresh()
    end)
end
