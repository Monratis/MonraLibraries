-- Run from the repository root: lua tests/test_gamepad.lua
local failed = 0
local function check(name, got, want)
    if got ~= want then
        failed = failed + 1
        print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want)))
    end
end

-- Helper to reset WoW globals between cases
local function clearGlobals()
    _G.C_InputInterfaceStyle = nil
    _G.Enum = nil
    _G.IsUsingGamepad = nil
    _G.C_GamePad = nil
    _G.CreateFrame = nil
end

clearGlobals()
SlashCmdList = {}
dofile("Libs/MonraGamepad.lua")
dofile("Core.lua")

local gp = MonraGamepad

-- 1. Missing APIs: safe defaults
check("no api style", gp.GetStyle(), "unknown")
check("no api isGamepadStyle", gp.IsGamepadStyle(), false)
check("no api isGamepadEnabled", gp.IsGamepadEnabled(), false)
check("no api hasMappedGamepad", gp.HasMappedGamepad(), false)

-- 2. C_InputInterfaceStyle Mkb vs Gamepad
local currentStyle = 0
_G.Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
_G.C_InputInterfaceStyle = { GetCurrentStyle = function() return currentStyle end }
check("mkb style", gp.GetStyle(), "mkb")
check("mkb isGamepadStyle", gp.IsGamepadStyle(), false)
currentStyle = 1
check("gamepad style", gp.GetStyle(), "gamepad")
check("gamepad isGamepadStyle", gp.IsGamepadStyle(), true)

-- 3. C_GamePad.IsEnabled independence from active style
currentStyle = 0
_G.C_GamePad = { IsEnabled = function() return true end }
check("enabled but mkb style", gp.IsGamepadStyle(), false)
check("enabled reports true", gp.IsGamepadEnabled(), true)

-- 4. Fallback to IsUsingGamepad when C_InputInterfaceStyle is absent
_G.C_InputInterfaceStyle = nil
local usingPad = true
_G.IsUsingGamepad = function() return usingPad end
check("fallback gamepad", gp.GetStyle(), "gamepad")
check("fallback isGamepadStyle", gp.IsGamepadStyle(), true)
usingPad = false
check("fallback mkb", gp.GetStyle(), "mkb")
check("fallback mkb isGamepadStyle", gp.IsGamepadStyle(), false)

-- 5. HasMappedGamepad
_G.C_GamePad.GetDeviceMappedState = function() return nil end
check("mapped nil", gp.HasMappedGamepad(), false)
_G.C_GamePad.GetDeviceMappedState = function() return { stickCount = 0, sticks = {} } end
check("mapped empty", gp.HasMappedGamepad(), false)
_G.C_GamePad.GetDeviceMappedState = function() return { stickCount = 2, sticks = { { len = 0 }, { len = 0 } } } end
check("mapped 2 sticks", gp.HasMappedGamepad(), true)

-- 6. Erroring stubs safely caught
_G.C_InputInterfaceStyle = { GetCurrentStyle = function() error("boom") end }
_G.IsUsingGamepad = function() error("boom") end
_G.C_GamePad = {
    IsEnabled = function() error("boom") end,
    GetDeviceMappedState = function() error("boom") end,
}
check("error style", gp.GetStyle(), "unknown")
check("error isGamepadStyle", gp.IsGamepadStyle(), false)
check("error isGamepadEnabled", gp.IsGamepadEnabled(), false)
check("error hasMappedGamepad", gp.HasMappedGamepad(), false)

-- 7. INPUT_DEVICE_INTERFACE_TRANSITION callbacks, dedup & unsubscribe
clearGlobals()
gp._ResetForTest()
currentStyle = 0
_G.Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
_G.C_InputInterfaceStyle = { GetCurrentStyle = function() return currentStyle end }
local registered, handler = {}, nil
_G.CreateFrame = function()
    return {
        RegisterEvent = function(_, ev) registered[ev] = true end,
        SetScript = function(_, name, fn) if name == "OnEvent" then handler = fn end end,
    }
end
local calls = {}
local unsub = gp.OnStyleChanged(function(isPad, wasPad, newS, oldS)
    calls[#calls + 1] = { isPad, wasPad, newS, oldS }
end)
check("event registered", registered.INPUT_DEVICE_INTERFACE_TRANSITION, true)
-- Transition Mkb -> Gamepad
currentStyle = 1
handler(nil, "INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0)
check("first call count", #calls, 1)
check("first call isPad", calls[1][1], true)
check("first call wasPad", calls[1][2], false)
-- Duplicate Gamepad -> Gamepad ignored
handler(nil, "INPUT_DEVICE_INTERFACE_TRANSITION", 1, 1)
check("dedup count", #calls, 1)
-- Unsubscribe stops further calls
unsub()
currentStyle = 0
handler(nil, "INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
check("unsub count", #calls, 1)

-- 8. AttachNav: D-pad navigation, A confirm, B cancel, LB/RB tabs, LT/RT page, Mkb disables pad input
do
    clearGlobals()
    gp._ResetForTest()
    currentStyle = 1
    _G.Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
    _G.C_InputInterfaceStyle = { GetCurrentStyle = function() return currentStyle end }
    local function mkWidget(name)
        local w = { name = name, shown = true, padEnabled = false, clicked = 0, scripts = {} }
        return setmetatable(w, { __index = {
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            SetShown = function(self, v) self.shown = v == true end,
            IsShown = function(self) return self.shown end,
            EnableGamePadButton = function(self, v) self.padEnabled = v == true end,
            EnableMouse = function() end,
            SetPoint = function() end,
            ClearAllPoints = function() end,
            SetHeight = function() end,
            SetWidth = function() end,
            SetSize = function() end,
            SetFrameStrata = function() end,
            SetFrameLevel = function() end,
            GetFrameStrata = function() return "HIGH" end,
            GetFrameLevel = function() return 10 end,
            GetStringWidth = function() return 30 end,
            SetText = function() end,
            SetTextColor = function() end,
            CreateTexture = function() return mkWidget("tex") end,
            CreateFontString = function() return mkWidget("fs") end,
            SetColorTexture = function() end,
            HookScript = function(self, ev, fn) self.scripts[ev] = fn end,
            SetScript = function(self, ev, fn) self.scripts[ev] = fn end,
            RegisterEvent = function() end,
            Click = function(self) self.clicked = self.clicked + 1 end,
        } })
    end
    _G.CreateFrame = function() return mkWidget("frame") end
    local win = mkWidget("win")
    local items = { mkWidget("item1"), mkWidget("item2"), mkWidget("item3") }
    local log = {}
    local nav = gp.AttachNav(win, {
        getItems = function() return items end,
        onTab = function(d) log[#log + 1] = "tab:" .. d end,
        onPage = function(d) log[#log + 1] = "page:" .. d end,
        onCancel = function() log[#log + 1] = "cancel" end,
    })
    check("nav enabled in gamepad", win.padEnabled, true)
    check("nav initial idx", nav.GetIndex(), 1)
    nav.HandleButton("PADDDOWN")
    check("nav down idx", nav.GetIndex(), 2)
    nav.HandleButton("PAD1")
    check("nav A clicks item2", items[2].clicked, 1)
    nav.HandleButton("PADDUP")
    nav.HandleButton("PADDUP")
    check("nav up wraps to 3", nav.GetIndex(), 3)
    nav.HandleButton("PADRSHOULDER")
    nav.HandleButton("PADLTRIGGER")
    nav.HandleButton("PAD2")
    check("nav RB logged", log[1], "tab:1")
    check("nav LT logged", log[2], "page:-1")
    check("nav B cancel logged", log[3], "cancel")
    nav.Destroy()
    check("nav destroy disables pad", win.padEnabled, false)
end

-- 8b. It must not get in the player's way: unused buttons reach the game, nothing is taken in combat or while
-- a menu of the game has the controller, and a held D-pad direction repeats
do
    gp._ResetForTest()
    currentStyle = 1
    local made = {}
    local function frame()
        local f = { shown = true, scripts = {} }
        function f:IsShown() return self.shown end
        function f:EnableGamePadButton(v) self.pad = v end
        function f:SetPropagateKeyboardInput(v) self.propagate = v end
        function f:HookScript(name, fn) self.scripts[name] = fn end
        function f:SetScript(name, fn) self.scripts[name] = fn end
        function f:RegisterEvent() end
        function f:Hide() self.shown = false end
        function f:CreateTexture() return setmetatable({}, { __index = function() return function() end end }) end
        function f:EnableMouse() end
        function f:ClearAllPoints() end
        function f:SetPoint() end
        function f:Show() self.shown = true end
        return f
    end
    _G.CreateFrame = function(_, _, parent)
        local f = frame()
        if not parent then made[#made + 1] = f end
        return f
    end
    local win = frame()
    local items = { frame(), frame(), frame() }
    local nav = gp.AttachNav(win, { getItems = function() return items end, startIndex = function() return 2 end })
    local helper = made[1] -- AttachNav's own frame: combat events and the held D-pad
    local down, up = win.scripts.OnGamePadButtonDown, win.scripts.OnGamePadButtonUp

    win.scripts.OnShow(win)
    check("show starts where asked", nav.GetIndex(), 2)
    down(win, "PADFORWARD")
    check("unused button reaches the game", win.propagate, true)
    down(win, "PADLSHOULDER")
    check("shoulder without tabs reaches the game", win.propagate, true)
    down(win, "PADDDOWN")
    check("used button stays", win.propagate, false)

    helper.scripts.OnUpdate(helper, 0.3)
    check("no repeat before the delay", nav.GetIndex(), 3)
    helper.scripts.OnUpdate(helper, 0.2)
    check("held direction repeats", nav.GetIndex(), 1)
    up(win, "PADDDOWN")
    check("release ends the repeat", helper.scripts.OnUpdate, nil)

    down(win, "PADDRIGHT")
    check("a held right does not repeat on a switch", helper.scripts.OnUpdate, nil)

    helper.scripts.OnEvent(helper, "PLAYER_REGEN_DISABLED")
    check("no pad in combat", win.pad, false)
    check("no button taken in combat", nav.HandleButton("PAD2"), false)
    check("window stays in combat", win.shown, true)
    helper.scripts.OnEvent(helper, "PLAYER_REGEN_ENABLED")
    check("pad back after combat", win.pad, true)

    _G.GameMenuFrame = { IsShown = function() return true end }
    check("game menu keeps its buttons", nav.HandleButton("PAD2"), false)
    _G.GameMenuFrame = nil
    local panel = { IsShown = function() return true end }
    _G.GamepadMode = { FrameControlsManager = { isUIFocused = true, GetActiveFrame = function() return panel end } }
    check("game panel keeps its buttons", nav.HandleButton("PADDUP"), false)
    _G.GamepadMode = nil

    items = {}
    check("A with nothing to press reaches the game", nav.HandleButton("PAD1"), false)
    check("B still closes", nav.HandleButton("PAD2"), true)
    check("closed", win.shown, false)
    nav.Destroy()
end

-- 9. /mlib gamepad runs cleanly
SlashCmdList.MONRALIBRARIES("gamepad")

if failed > 0 then
    print("FAILURES: " .. failed)
    os.exit(1)
end
print("OK test_gamepad.lua")
