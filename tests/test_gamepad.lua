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
    -- Hidden parent: IsShown=true, IsVisible=false -> does NOT block
    panel.IsVisible = function() return false end
    check("hidden-parent panel does not block", nav.HandleButton("PADDUP"), true)
    -- Forbidden panel: safely ignored
    panel.IsForbidden = function() return true end
    panel.IsVisible = function() return true end
    check("forbidden panel safely ignored", nav.HandleButton("PADDUP"), true)
    _G.GamepadMode = nil

    -- GamepadRadial (Start menu) is not in FrameControlsManager but still owns the controller
    _G.GamepadRadial = { IsShown = function() return true end, IsVisible = function() return true end }
    check("GamepadRadial keeps its buttons", nav.HandleButton("PAD2"), false)
    _G.GamepadRadial = nil

    -- InputBindingManager.bindingSetStack: live set blocks, stale sets do not
    _G.GamepadSharedUtility = { InputBindingManager = { bindingSetStack = { { name = "LootFrame_1" } } } }
    check("active game binding set keeps its buttons", nav.HandleButton("PAD2"), false)
    _G.GamepadSharedUtility = { InputBindingManager = { bindingSetStack = {
        { name = "CompactRaidFrameManagerExpand_12", treatBindsAsCore = true } } } }
    check("a core-like set (raid manager in a group) does not block", nav.HandleButton("PADDUP"), true)
    _G.GamepadSharedUtility = { InputBindingManager = { bindingSetStack = { { name = "SmartNavigationBindings_3" } } } }
    _G.SmartNavigation = { activeInfo = { frame = { IsVisible = function() return false end } } }
    check("stale SmartNavigationBindings does not block", nav.HandleButton("PADDUP"), true)
    _G.SmartNavigation = nil
    _G.GamepadSharedUtility = { InputBindingManager = { bindingSetStack = { { name = "FrameControlsManagerFallthroughCatcherBindings" } } } }
    _G.GamepadMode = { FrameControlsManager = { focusedFrame = { IsVisible = function() return false end } } }
    check("stale FrameControlsManager set does not block", nav.HandleButton("PADDUP"), true)
    _G.GamepadSharedUtility = { InputBindingManager = { bindingSetStack = { { name = "GamepadPopupHandlerBindings_1" } } } }
    _G.GamepadMode = { PopupHandler = { activePopup = { IsVisible = function() return false end } } }
    check("stale GamepadPopupHandlerBindings does not block", nav.HandleButton("PADDUP"), true)
    _G.GamepadMode = nil
    _G.GamepadSharedUtility = nil

    items = {}
    check("A with nothing to press reaches the game", nav.HandleButton("PAD1"), false)
    check("B still closes", nav.HandleButton("PAD2"), true)
    check("closed", win.shown, false)
    nav.Destroy()
end

-- 9. /mlib gamepad runs cleanly
SlashCmdList.MONRALIBRARIES("gamepad")

-- 9. opts.auto: the window's own widgets are found, walked by position, clicked and scrolled to
do
    gp._ResetForTest()
    currentStyle = 1
    _G.InCombatLockdown = nil
    local hovers = {}
    local function node(kind, x, y, scripts, children)
        local n = { kind = kind, x = x, y = y, scripts = scripts or {}, children = children or {}, shown = true,
            clicks = {} }
        for _, c in ipairs(n.children) do c.parent = n end
        function n:GetObjectType() return self.kind end
        function n:IsShown() return self.shown end
        function n:GetCenter() return self.x, self.y end
        function n:GetScript(name) return self.scripts[name] end
        function n:GetParent() return self.parent end
        function n:GetChildren() local unp = table.unpack or unpack; return unp(self.children) end
        function n:Click(mouse) self.clicks[#self.clicks + 1] = mouse end
        function n:HookScript(name, fn) self.scripts[name] = fn end
        function n:SetScript(name, fn) self.scripts[name] = fn end
        function n:EnableGamePadButton() end
        function n:CreateTexture() return setmetatable({}, { __index = function() return function() end end }) end
        function n:EnableMouse() end
        function n:ClearAllPoints() end
        function n:SetPoint() end
        function n:Show() self.shown = true end
        function n:Hide() self.shown = false end
        function n:RegisterEvent() end
        function n:SetHeight() end
        function n:SetWidth() end
        function n:SetSize() end
        function n:SetShown(v) self.shown = v == true end
        function n:CreateFontString()
            return setmetatable({}, { __index = function() return function() end end })
        end
        return n
    end
    _G.CreateFrame = function() return node("Frame") end
    local function button(x, y)
        local b = node("Button", x, y, { OnClick = function() end })
        b.scripts.OnEnter = function() hovers[#hovers + 1] = b end
        return b
    end
    local topLeft, topRight, low = button(10, 100), button(200, 100), button(12, 40)
    local hidden, skipped = button(10, 70), button(300, 100)
    hidden.shown, skipped.padSkip = false, true
    local value = 2
    local slider = node("Slider", 10, 10)
    function slider:GetMinMaxValues() return 0, 10 end
    function slider:GetValue() return value end
    function slider:SetValue(v) value = v end
    function slider:GetValueStep() return 1 end
    local group = node("Frame", 100, 50, {}, { low, hidden, slider })
    local win = node("Frame", 100, 50, {}, { group, topRight, topLeft, skipped })

    local found = gp.Collect(win)
    check("auto count", #found, 4)
    check("auto reading order", found[1] == topLeft and found[2] == topRight and found[3] == low, true)

    local nav = gp.AttachNav(win, { auto = true })
    check("auto starts top left with a tooltip", hovers[#hovers] == topLeft, true)
    nav.HandleButton("PADDRIGHT")
    check("auto right", nav.GetIndex(), 2)
    nav.HandleButton("PADDDOWN")
    check("auto down to the nearest below", nav.GetIndex(), 3)
    nav.HandleButton("PAD1")
    check("auto A clicks", low.clicks[1], "LeftButton")
    nav.HandleButton("PAD3")
    check("auto X right-clicks", low.clicks[2], "RightButton")
    nav.HandleButton("PADDDOWN")
    nav.HandleButton("PADDRIGHT")
    check("auto right moves a slider", value, 3)
    -- the list is drawn anew: the focus stays on its widget
    nav.HandleButton("PADDUP")
    hidden.shown = true
    nav.HandleButton("PAD1")
    check("auto focus survives a redraw", #low.clicks, 3)
    nav.Destroy()

    -- columns that do not line up: left and right still cross, to the nearest height, and a full-width row is
    -- never left sideways for a button under it
    local function sized(x, y, width)
        local w = button(x, y)
        function w:GetWidth() return width end
        return w
    end
    local slotHigh, slotLow, stat = sized(10, 200, 40), sized(10, 130, 40), sized(400, 165, 260)
    local under = sized(420, 0, 100)
    local page = node("Frame", 200, 100, {}, { slotHigh, stat, slotLow, under })
    nav = gp.AttachNav(page, { auto = true })
    nav.SetIndex(2)
    nav.HandleButton("PADDLEFT")
    local at = gp.Collect(page)[nav.GetIndex()]
    check("left reaches a column that stands at other heights", at == slotHigh or at == slotLow, true)
    nav.HandleButton("PADDRIGHT")
    check("and right comes back", gp.Collect(page)[nav.GetIndex()] == stat, true)
    nav.Destroy()
    local row, corner = sized(200, 100, 300), sized(330, 40, 60)
    local single = node("Frame", 200, 70, {}, { row, corner })
    nav = gp.AttachNav(single, { auto = true })
    nav.HandleButton("PADDRIGHT")
    check("a wide row is not left sideways for what is under it", nav.GetIndex(), 1)
    nav.Destroy()

    -- where a window starts: never on a text box, and on what it marked as its main list
    local box, tool, entry = node("EditBox", 10, 200), button(10, 150), button(10, 100)
    local search = node("Frame", 50, 100, {}, { box, tool, entry })
    nav = gp.AttachNav(search, { auto = true })
    check("does not start on a text box", nav.GetIndex(), 2)
    entry.padStart = true
    nav.SetIndex(1)
    check("starts on the marked row", nav.GetIndex(), 3)
    nav.HandleButton("PADDUP")
    check("the player then moves freely", nav.GetIndex(), 2)
    nav.Refresh()
    check("a redraw does not pull the focus back", nav.GetIndex(), 2)
    search.scripts.OnShow(search)
    check("opened again it starts on the marked row", nav.GetIndex(), 3)
    nav.Destroy()

    -- a list: its next line comes before a nearer button under the list
    local first, far = button(10, 100), button(10, -200)
    local list = node("ScrollFrame", 50, 50, {}, { first, far })
    local under = button(10, 60)
    local listed = node("Frame", 50, 50, {}, { list, under })
    local inList = gp.AttachNav(listed, { auto = true })
    inList.HandleButton("PADDDOWN")
    inList.HandleButton("PAD1")
    check("auto stays in the list", far.clicks[1], "LeftButton")
    inList.HandleButton("PADDDOWN")
    inList.HandleButton("PAD1")
    check("auto leaves the list at its end", under.clicks[1], nil)
    inList.Destroy()

    -- pop-ups and side panels: nothing is taken until PassPad, which hands the pad on and back
    local one, two = button(10, 10), button(10, 10)
    local popA, popB = node("Frame", 0, 0, {}, { one }), node("Frame", 0, 0, {}, { two })
    local a = gp.AttachNav(popA, { auto = true, beside = true })
    local b = gp.AttachNav(popB, { auto = true, beside = true })
    check("beside takes no A until asked", a.HandleButton("PAD1"), false)
    check("beside takes no B until asked", a.HandleButton("PAD2"), false)
    check("View stays the game's", a.HandleButton("PADBACK"), false)
    check("PassPad finds a panel", gp.PassPad(), true)
    a.HandleButton("PAD1")
    check("PassPad hands the pad to the first", one.clicks[1], "LeftButton")
    gp.PassPad()
    b.HandleButton("PAD1")
    check("PassPad again: the second", two.clicks[1], "LeftButton")
    check("and not the first", a.HandleButton("PAD1"), false)
    b.HandleButton("PAD2")
    check("B hands the pad back", b.HandleButton("PAD1"), false)
    a.Destroy()
    b.Destroy()

    -- handed over by a shortcut: B closing a question stays ours (true from onCancel), the next goes to the game
    local asking = true
    local pop = node("Frame", 0, 0, {}, { button(10, 10) })
    local c = gp.AttachNav(pop, { auto = true, beside = true, hint = false,
        onCancel = function() if asking then asking = false return true end end })
    gp.GivePad(pop)
    check("B on a question is kept from the game", c.HandleButton("PAD2"), true)
    check("and the pad stays", gp.HasPad(pop), true)
    check("the next B reaches the game", c.HandleButton("PAD2"), false)
    check("and lets the pad go", gp.HasPad(pop), false)
    c.Destroy()

    local card = button(5, 5)
    check("a card is its own widget", #gp.Collect(card, true), 1)
end

-- A secure button cannot be clicked by an addon: while a panel has the pad its button is bound to it
do
    clearGlobals()
    gp._ResetForTest()
    _G.Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
    _G.C_InputInterfaceStyle = { GetCurrentStyle = function() return 1 end }
    local combat, bindings, frames = false, {}, {}
    _G.InCombatLockdown = function() return combat end
    _G.SetOverrideBindingClick = function(owner, _, key, name) bindings[owner] = key .. ":" .. name end
    _G.ClearOverrideBindings = function(owner) bindings[owner] = nil end
    _G.CreateFrame = function()
        local f = { scripts = {}, shown = true }
        frames[#frames + 1] = f
        return setmetatable(f, { __index = function(_, key)
            if key == "CreateTexture" or key == "CreateFontString" then return function() return _G.CreateFrame() end end
            if key == "IsShown" or key == "IsVisible" then return function(self) return self.shown end end
            if key == "SetScript" or key == "HookScript" then return function(self, n, fn) self.scripts[n] = fn end end
            return function() end
        end })
    end
    local function bound() local _, v = next(bindings) return v end

    local panel = _G.CreateFrame()
    local use = { IsShown = function(self) return self.shown end, GetName = function() return "UseIt" end, shown = true }
    local nav = gp.AttachNav(panel, { beside = true, hint = false, secureButton = function() return use end })
    check("not before the pad is handed over", bound(), nil)
    check("a panel with only a secure button takes the pad", gp.PassPad(), true)
    check("bound to A", bound(), "PAD1:UseIt")
    check("A goes on to the binding", nav.HandleButton("PAD1"), false)
    local function tick()
        for _, f in ipairs(frames) do
            if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.1) end
        end
    end
    use.shown = false
    tick()
    check("hidden button is let go", bound(), nil)
    use.shown = true
    tick()
    check("and taken again when it is back", bound(), "PAD1:UseIt")
    _G.GameMenuFrame = { IsShown = function() return true end }
    tick()
    check("A is the game menu's", bound(), nil)
    check("and so is the rest of the pad", nav.HandleButton("PAD2"), false)
    _G.GameMenuFrame = nil
    for _, name in ipairs({ "StaticPopup3", "ReadyCheckFrame", "GuildInviteFrame" }) do
        _G[name] = { IsShown = function() return true end }
        tick()
        check("A is " .. name .. "'s", bound(), nil)
        check("B too: " .. name, nav.HandleButton("PAD2"), false)
        _G[name] = nil
    end
    tick()
    for _, f in ipairs(frames) do
        if f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_REGEN_DISABLED") end
    end
    check("let go as a fight starts", bound(), nil)
    for _, f in ipairs(frames) do
        if f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_REGEN_ENABLED") end
    end
    check("bound again after it", bound(), "PAD1:UseIt")
    nav.HandleButton("PAD2")
    check("B gives the pad and the button back", bound(), nil)
    gp.PassPad()
    panel.scripts.OnHide(panel)
    check("closing the panel lets go", bound(), nil)
    nav.Destroy()
    _G.InCombatLockdown, _G.SetOverrideBindingClick, _G.ClearOverrideBindings = nil, nil, nil
end

-- Button pictures: the game's for the pad in use, else the button's name
do
    _G.InputIconTextureSetUtility = nil
    local text, picture = gp.ButtonGlyph("PAD1", 20)
    check("no pictures: the name", text, "A")
    check("no pictures: not a picture", picture, false)
    _G.InputIconTextureSetUtility = { GetNormalActiveInputIconButtonTexture = function(key)
        assert(key == "PAD1")
        return "gamepad-ps-cross"
    end }
    text, picture = gp.ButtonGlyph("PAD1", 20)
    check("picture markup", text, "|A:gamepad-ps-cross:20:20|a")
    check("is a picture", picture, true)
    check("a button the game has no picture of", (gp.ButtonGlyph("PADBACK", 20)), "View")
    _G.InputIconTextureSetUtility = nil
end

-- View held hands the pad to a panel; a tap does not
do
    clearGlobals()
    local timers, watch = {}, nil
    local function frame()
        local f = { scripts = {}, shown = true }
        return setmetatable(f, { __index = function(_, k)
            if k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
            if k == "IsVisible" or k == "IsShown" then return function(self) return self.shown end end
            if k == "SetPropagateKeyboardInput" then return function(self, v) self.propagate = v end end
            if k:find("^Get") then return function() return nil end end
            return function() return frame() end
        end })
    end
    _G.CreateFrame = function()
        local f = frame()
        local set = f.SetPropagateKeyboardInput
        f.SetPropagateKeyboardInput = function(self, v) watch = watch or self set(self, v) end
        return f
    end
    _G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    _G.IsUsingGamepad = function() return true end
    dofile("Libs/MonraGamepad.lua")
    local pad = MonraGamepad
    pad._ResetForTest()
    local passed = 0
    local real = pad.PassPad
    pad.PassPad = function() passed = passed + 1 return real() end
    local panel = frame()
    pad.AttachNav(panel, { beside = true, hint = false, getItems = function() return { frame() } end })
    check("the watch lets the game have the press", watch and watch.propagate, true)
    local function run() local t = timers timers = {} for _, fn in ipairs(t) do fn() end end
    watch.scripts.OnGamePadButtonDown(watch, "PADBACK")
    watch.scripts.OnGamePadButtonUp(watch, "PADBACK")
    run()
    check("a tap of View passes nothing", passed, 0)
    watch.scripts.OnGamePadButtonDown(watch, "PADBACK")
    run()
    check("View held passes the pad", passed, 1)
    check("a panel without the hint line is no pop-up", pad.PopupWaiting(), false)
    local popup = frame()
    pad.AttachNav(popup, { beside = true, getItems = function() return { frame() } end })
    check("a pop-up waits", pad.PopupWaiting(), true)
    _G.WorldMapFrame = { IsShown = function() return true end }
    watch.scripts.OnGamePadButtonDown(watch, "PADBACK")
    run()
    check("not away from the map View has opened", passed, 1)
    _G.WorldMapFrame = nil
    pad.GivePad(popup)
    passed = 0
    check("the pop-up has the pad", pad.HasPad(popup), true)
    _G.GetBindingAction = function() return "CLICK WhoWonThatPadPADBACK:LeftButton" end
    watch.scripts.OnGamePadButtonDown(watch, "PADBACK")
    check("View bound by another addon takes the pad off our panel", pad.HasPad(popup), false)
    run()
    check("and held it passes nothing", passed, 0)
    _G.GetBindingAction = nil
    _G.C_Timer, _G.IsUsingGamepad = nil, nil
end

if failed > 0 then
    print("FAILURES: " .. failed)
    os.exit(1)
end
print("OK test_gamepad.lua")
