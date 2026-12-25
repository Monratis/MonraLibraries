-- One addon's error, a damaged save or a value the game keeps secret must not stop the shared code.
-- Run from the addon's root: lua tests/test_robust.lua
local failed = 0
local function check(name, got, want)
    if got ~= want then
        failed = failed + 1
        print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want)))
    end
end
-- a step that must not raise
local function runs(name, fn, ...)
    local ok, err = pcall(fn, ...)
    check(name .. " raises nothing" .. (ok and "" or " (" .. tostring(err) .. ")"), ok, true)
    return ok and err or nil
end

local told = 0
geterrorhandler = function() return function() told = told + 1 end end
local function errorsTold() local n = told told = 0 return n end

-- a secret value: whatever is done with it raises, as in the game
local function refuse() error("attempt to use a secret value") end
local SECRET = setmetatable({}, { __eq = refuse, __lt = refuse, __le = refuse, __add = refuse, __sub = refuse,
    __mul = refuse, __div = refuse, __concat = refuse, __index = refuse, __tostring = refuse })
issecretvalue = function(value) return rawequal(value, SECRET) end

---------------------------------------------------------------------------
-- frames that answer every method; x, y: the middle
---------------------------------------------------------------------------
local combat, now, timers = false, 0, {}
local handlers = {}
InCombatLockdown = function() return combat end
IsShiftKeyDown = function() return false end
GetTime = function() return now end
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function runTimers()
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
end
STANDARD_TEXT_FONT = "font"
local methods = {}
local function new(x, y, w, h)
    local f = { x = x or 0, y = y or 0, w = w or 100, h = h or 40, shown = true, scripts = {}, kids = {}, scale = 1 }
    return setmetatable(f, { __index = function(_, key)
        return methods[key] or (type(key) == "string" and key:match("^%u") and function() end) or nil
    end })
end
function methods.GetCenter(f) return f.x, f.y end
function methods.GetWidth(f) return f.w end
function methods.GetHeight(f) return f.h end
function methods.SetSize(f, w, h) f.w, f.h = w, h end
function methods.GetScale(f) return f.scale end
function methods.SetScale(f, s) f.scale = s end
function methods.GetEffectiveScale() return 1 end
function methods.GetNumPoints() return 1 end
function methods.IsShown(f) return f.shown end
function methods.Show(f) f.shown = true end
function methods.Hide(f) f.shown = false end
function methods.SetShown(f, on) f.shown = on and true or false end
function methods.HasFocus() return false end
function methods.SetText(f, text) f.said = text end
function methods.GetText(f) return f.said end
function methods.CreateTexture() return new() end
function methods.CreateFontString() return new() end
function methods.SetScript(f, name, fn) f.scripts[name] = fn end
function methods.GetScript(f, name) return f.scripts[name] end
function methods.HookScript(f, name, fn) f.scripts[name] = fn end
function methods.GetChildren(f) return (table.unpack or unpack)(f.kids) end
function methods.IsMouseEnabled() return true end
function methods.GetObjectType(f) return f.kind or "Frame" end
function methods.RegisterEvent(f, event) handlers[event] = f end
CreateFrame = function(_, name)
    local f = new()
    if name then _G[name] = f end
    return f
end
UIParent = new(500, 400, 1000, 800)
local function event(name) handlers[name].scripts.OnEvent(nil, name) end
SlashCmdList = {}

---------------------------------------------------------------------------
-- the error window
---------------------------------------------------------------------------
do
    local handler
    local chat = {}
    local say = print
    seterrorhandler = function(fn) handler = fn end
    dofile("Libs/MonraErrors.lua")
    MonraErrors.Show = function() end
    print = function(text) chat[#chat + 1] = text end
    debugstack = function() return "Interface/AddOns/MonraUI/Plates.lua:5: in function" end
    handler(SECRET)
    debugstack = function() return SECRET end
    MonraErrors.Report("plain", SECRET)
    print = say
    check("a secret message is kept, as such", MonraErrors.Text():find("<secret message>", 1, true) ~= nil, true)
    check("an error with a secret stack is kept", MonraErrors.Text():find("plain", 1, true) ~= nil, true)
    check("both told in chat", #chat, 2)
    errorsTold()
    debugstack, seterrorhandler = nil, nil
end

---------------------------------------------------------------------------
-- the window size
---------------------------------------------------------------------------
dofile("Libs/MonraScale.lua")
do
    local S = MonraScale
    local bad, good = new(), new()
    runs("a window whose place() fails", S.Register, bad, { own = function() return 2 end,
        place = function() error("place") end })
    check("told", errorsTold(), 1)
    S.Register(good, {})
    S.Set(1.2)
    check("the next window still gets the size", math.abs(good.scale - 1.2) < 0.001, true)
    local zero = new()
    S.Register(zero, { own = function() return 0 end })
    check("an own size of nothing counts as 1", math.abs(zero.scale - 1.2) < 0.001, true)
    -- after() that resizes the window every time comes back without end
    local loop, times = new(), 0
    S.Register(loop, { own = function() return times % 2 == 0 and 1 or 0.5 end, after = function()
        times = times + 1
        if times < 500 then S.Update(loop) end
    end })
    check("a size that never settles is given up", times < 20, true)
    local heard = 0
    local off
    off = S.OnChanged(function() off() end)
    S.OnChanged(function() heard = heard + 1 end)
    S.Set(1)
    check("a listener that removes itself hides no other", heard, 1)
    S.Unregister(bad)
    errorsTold()
end

---------------------------------------------------------------------------
-- the pad: reading order
---------------------------------------------------------------------------
dofile("Libs/MonraGamepad.lua")
do
    local root = new()
    -- a slope of buttons, each 4 lower than the last: neighbours count as one line, the ends do not
    local seed = 7
    for i = 1, 120 do
        seed = (seed * 1103 + 12345) % 65536
        local b = new(seed % 400, 1000 - i * 4)
        b.kind = "Button"
        b.scripts.OnClick = function() end
        b.n = i
        root.kids[#root.kids + 1] = b
    end
    -- (shuffled: the order they were made in helps no sort)
    for i = #root.kids, 2, -1 do
        seed = (seed * 1103 + 12345) % 65536
        local j = seed % i + 1
        root.kids[i], root.kids[j] = root.kids[j], root.kids[i]
    end
    local list = runs("a slope of buttons", MonraGamepad.Collect, root) or {}
    check("all found", #list, 120)
    local fine, lowest = true, math.huge
    for i = 1, #list do
        -- never back up by more than one line
        if list[i].y - lowest > 6 then fine = false end
        lowest = math.min(lowest, list[i].y)
    end
    check("top to bottom", fine, true)

    local hidden = new()
    hidden.kind, hidden.scripts.OnClick, hidden.x = "Button", function() end, SECRET
    root.kids[#root.kids + 1] = hidden
    list = runs("a button in a secret place", MonraGamepad.Collect, root) or {}
    check("is left out", #list, 120)
    local closed = new()
    closed.GetChildren = function() error("forbidden") end
    root.kids[#root.kids + 1] = closed
    list = runs("a frame that lists no children", MonraGamepad.Collect, root) or {}
    check("costs nothing else", #list, 120)
    errorsTold()

    C_InputInterfaceStyle = { GetCurrentStyle = function() return 1 end }
    Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
    local item = new()
    local nav = MonraGamepad.AttachNav(new(), { getItems = function() return { item } end,
        onConfirm = function() error("press") end })
    check("a press that fails is still ours", nav.HandleButton("PAD1"), true)
    check("and is told", errorsTold(), 1)
    nav.Destroy()
    C_InputInterfaceStyle, Enum = nil, nil
end

---------------------------------------------------------------------------
-- the edit mode
---------------------------------------------------------------------------
MonraThemes = nil
for _, name in ipairs({ "monra", "dark", "midnight", "slate", "minimal", "classic", "rustic", "emerald", "black",
    "canvas" }) do dofile("Libs/Themes/" .. name .. ".lua") end
dofile("Libs/MonraTheme.lua")
MonraLibrariesCharDB = { anchors = { x = "damaged", y = { to = "b" }, z = { to = "b", side = "LEFT", gap = 1 } } }
dofile("Libs/MonraEditMode.lua")
do
    local E = MonraEditMode
    -- a block at x, y from the middle of the screen, which keeps its own place
    local function block(key, x, y, more)
        local b = { key = key, group = "G", label = key, frame = new(500 + x, 400 + y) }
        b.at = { x, y }
        b.load = function() return b.at[1], b.at[2] end
        b.save = function(nx, ny)
            b.at = { nx, ny }
            b.frame.x, b.frame.y = 500 + (nx or 0), 400 + (ny or 0)
        end
        for k, v in pairs(more or {}) do b[k] = v end
        E.Register(b)
        return b
    end
    local a = block("a", 0, 0)
    local b = block("b", 200, 0)
    event("PLAYER_LOGIN")
    runs("damaged attachments", runTimers)
    check("damaged ones let go", next(MonraLibrariesCharDB.anchors), nil)

    -- blocks whose addon fails, in every callback
    local boom = function() error("boom") end
    local broken = { block("c", -200, 0, { load = boom, save = boom }), block("d", 0, 200, { shown = boom }),
        block("e", 0, -200, { placed = boom }), block("f", 0, 100, { width = { get = boom, set = boom, step = 5 } }) }
    check("four broken blocks", #broken, 4)
    errorsTold()
    runs("opening", E.Open)
    check("the screen is open", E.IsOpen(), true)
    check("the errors are told", errorsTold() > 0, true)
    a.save(50, 60)
    b.save(-70, 80)
    a.frame.w = 130
    -- registered anew while the screen is open
    local again = { key = "a", group = "G", label = "a", frame = a.frame, load = a.load, save = a.save }
    runs("a block registered anew", E.Register, again)
    a.save(90, 90)
    runs("cancelling", E.Cancel)
    check("the screen is closed", E.IsOpen(), false)
    check("nothing is left restoring", E.restoring, nil)
    check("a is back", a.at[1] .. "," .. a.at[2], "0,0")
    check("b is back", b.at[1] .. "," .. b.at[2], "200,0")

    -- a block that vanished while it is chosen
    runs("opening again", E.Open)
    a.frame.handle = nil
    again.handle.scripts.OnMouseDown(nil, "LeftButton")
    local x = a.frame.x
    a.frame.x = nil
    runs("a key for a block with no place", MonraEditModeBar.scripts.OnKeyDown, MonraEditModeBar, "LEFT")
    a.frame.x = SECRET
    runs("a key for a block in a secret place", MonraEditModeBar.scripts.OnKeyDown, MonraEditModeBar, "LEFT")
    runs("redrawing it", E.Refresh)
    a.frame.x = x
    E.Close()

    -- an attached block in a fight: it catches up afterwards
    check("attached", E.Attach("b", "a"), true)
    a.save(0, 100)
    combat = true
    event("UI_SCALE_CHANGED")
    runTimers()
    check("left alone in the fight", b.at[2], 0)
    combat = false
    event("PLAYER_REGEN_ENABLED")
    check("follows after it", b.at[2], 100)
end

---------------------------------------------------------------------------
-- the lights on the buttons
---------------------------------------------------------------------------
dofile("Libs/MonraActionGlow.lua")
do
    local G = MonraActionGlow
    local asked, broken = 0, 0
    G.Register("bad", { buttons = function() broken = broken + 1 error("buttons") end })
    G.Register("good", { buttons = function() asked = asked + 1 return {} end })
    errorsTold()
    for _ = 1, 10 do runs("an update", G.Update) end
    check("the other addon's buttons are looked at", asked, 10)
    check("the broken one rests", broken, 1)
    check("and is told once", errorsTold(), 1)
    now = now + 6
    G.Update()
    check("then it is asked again", broken, 2)
end

if failed > 0 then print(failed .. " failed") os.exit(1) end
print("OK test_robust.lua")
