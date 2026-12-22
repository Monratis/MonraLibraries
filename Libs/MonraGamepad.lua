-- MonraGamepad: shared gamepad / input-style detection for Monra addons.
--
-- Why this exists (WoW Forever 1.60.1 / Interface 16001):
--   * C_InputInterfaceStyle.GetCurrentStyle() returns Enum.InputDeviceInterfaceType
--     (Mkb = 0, Gamepad = 1). This is the PRIMARY signal for whether the player is
--     actively using the Gamepad UI style.
--   * IsUsingGamepad() mirrors the current style on WoW Forever; on Retail 12.1.5+
--     it tracks recent gamepad input instead. Used as fallback when
--     C_InputInterfaceStyle is absent.
--   * INPUT_DEVICE_INTERFACE_TRANSITION(newStyle, oldStyle) fires when the player
--     switches between Mkb and Gamepad at runtime.
--   * C_GamePad.IsEnabled() reads the GamePadEnable CVar ("1"/"0"). It indicates
--     CAPABILITY only, NOT active gamepad UI usage — do NOT use it alone to yield UI.
--   * C_GamePad.GetDeviceMappedState() returns nil when no mapped controller snapshot
--     is available, or a table with stickCount / sticks.
--
-- Public API:
--   MonraGamepad.PROTOCOL            -- integer API version (1)
--   MonraGamepad.GetStyle()          -- "gamepad" | "mkb" | "unknown"
--   MonraGamepad.IsGamepadStyle()    -- boolean (primary UI adaptation check)
--   MonraGamepad.IsGamepadEnabled()  -- boolean (CVar GamePadEnable capability)
--   MonraGamepad.HasMappedGamepad()  -- boolean (mapped device snapshot present)
--   MonraGamepad.OnStyleChanged(fn)  -- fn(isGamepad, oldIsGamepad, newStyle, oldStyle) -> unsubscribe()
--   MonraGamepad.GetStatus()         -- diagnostic table for /mlib gamepad
--   MonraGamepad.CreateFocusRing(parent, color)
--   MonraGamepad.CreatePromptBar(parent, prompts, style)
--   MonraGamepad.AttachNav(frame, opts) -- D-pad + A/B/X/Y + LB/RB + LT/RT navigation controller
--
-- Compatibility: pure Lua 5.1 syntax + trimmed Lua 5.4 stdlib (no bitwise ops, no goto, no unguarded unpack).

local G = {}
MonraGamepad = G
G.PROTOCOL = 1

local listeners = {}
local listenerCount = 0
local lastIsGamepad = nil
local eventFrame = nil

local function CallBool(fn)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn)
    if ok and type(value) == "boolean" then return value end
    return nil
end

local function ReadInputInterfaceStyle()
    local style = _G.C_InputInterfaceStyle
    local types = _G.Enum and _G.Enum.InputDeviceInterfaceType
    if type(style) ~= "table" or type(style.GetCurrentStyle) ~= "function" or type(types) ~= "table" then
        return nil
    end
    local ok, current = pcall(style.GetCurrentStyle)
    if not ok or current == nil then return nil end
    if types.Gamepad ~= nil and current == types.Gamepad then
        return "gamepad"
    end
    if types.Mkb ~= nil and current == types.Mkb then
        return "mkb"
    end
    return nil
end

function G.GetStyle()
    local fromStyle = ReadInputInterfaceStyle()
    if fromStyle then return fromStyle end
    local usingPad = CallBool(_G.IsUsingGamepad)
    if usingPad == true then return "gamepad" end
    if usingPad == false then return "mkb" end
    return "unknown"
end

function G.IsGamepadStyle()
    return G.GetStyle() == "gamepad"
end

function G.IsGamepadEnabled()
    local gp = _G.C_GamePad
    if type(gp) ~= "table" then return false end
    return CallBool(gp.IsEnabled) == true
end

function G.HasMappedGamepad()
    local gp = _G.C_GamePad
    if type(gp) ~= "table" or type(gp.GetDeviceMappedState) ~= "function" then
        return false
    end
    local ok, state = pcall(gp.GetDeviceMappedState)
    if not ok or type(state) ~= "table" then return false end
    if type(state.stickCount) == "number" and state.stickCount > 0 then
        return true
    end
    if type(state.sticks) == "table" and #state.sticks > 0 then
        return true
    end
    return false
end

local function StyleArgToBool(styleVal)
    local types = _G.Enum and _G.Enum.InputDeviceInterfaceType
    if styleVal ~= nil and type(types) == "table" then
        if types.Gamepad ~= nil and styleVal == types.Gamepad then return true end
        if types.Mkb ~= nil and styleVal == types.Mkb then return false end
    end
    return G.IsGamepadStyle()
end

local function Notify(newStyle, oldStyle)
    local isPad = StyleArgToBool(newStyle)
    local wasPad = lastIsGamepad
    if oldStyle ~= nil then
        wasPad = StyleArgToBool(oldStyle)
    end
    if lastIsGamepad ~= nil and isPad == lastIsGamepad then
        return
    end
    lastIsGamepad = isPad
    -- Iterate over a snapshot in case a callback unsubscribes itself.
    local snapshot = {}
    for i = 1, #listeners do
        snapshot[i] = listeners[i]
    end
    for i = 1, #snapshot do
        local fn = snapshot[i]
        if fn then
            pcall(fn, isPad, wasPad, newStyle, oldStyle)
        end
    end
end

local function EnsureEventFrame()
    if eventFrame or type(_G.CreateFrame) ~= "function" then return end
    local ok, f = pcall(_G.CreateFrame, "Frame")
    if not ok or type(f) ~= "table" then return end
    eventFrame = f
    lastIsGamepad = G.IsGamepadStyle()
    if type(f.RegisterEvent) == "function" then
        pcall(f.RegisterEvent, f, "INPUT_DEVICE_INTERFACE_TRANSITION")
    end
    if type(f.SetScript) == "function" then
        f:SetScript("OnEvent", function(_, event, newStyle, oldStyle)
            if event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
                Notify(newStyle, oldStyle)
            end
        end)
    end
end

function G.OnStyleChanged(fn)
    if type(fn) ~= "function" then
        return function() end
    end
    EnsureEventFrame()
    listeners[#listeners + 1] = fn
    listenerCount = listenerCount + 1
    local removed = false
    return function()
        if removed then return end
        removed = true
        for i = 1, #listeners do
            if listeners[i] == fn then
                table.remove(listeners, i)
                listenerCount = listenerCount - 1
                break
            end
        end
    end
end

function G.GetStatus()
    local style = _G.C_InputInterfaceStyle
    local gp = _G.C_GamePad
    return {
        style = G.GetStyle(),
        isGamepadStyle = G.IsGamepadStyle(),
        isGamepadEnabled = G.IsGamepadEnabled(),
        hasMappedGamepad = G.HasMappedGamepad(),
        apiAvailable = {
            inputInterfaceStyle = type(style) == "table" and type(style.GetCurrentStyle) == "function",
            isUsingGamepad = type(_G.IsUsingGamepad) == "function",
            gamePadIsEnabled = type(gp) == "table" and type(gp.IsEnabled) == "function",
            deviceMappedState = type(gp) == "table" and type(gp.GetDeviceMappedState) == "function",
        },
        listeners = listenerCount,
    }
end

-- ---------------------------------------------------------------------------
-- Reusable Gamepad Navigation UI Helpers (Focus Ring, Prompt Bar, AttachNav)
-- ---------------------------------------------------------------------------

local DEFAULT_ACCENT = { 0.90, 0.72, 0.30 }
local BADGE_COLORS = {
    A = { 0.28, 0.78, 0.38 },
    B = { 0.86, 0.30, 0.30 },
    X = { 0.28, 0.58, 0.92 },
    Y = { 0.92, 0.76, 0.24 },
}

local function SetSolidTexture(tex, r, g, b, a)
    if type(tex.SetColorTexture) == "function" then
        tex:SetColorTexture(r, g, b, a or 1)
    elseif type(tex.SetTexture) == "function" then
        tex:SetTexture(r, g, b, a or 1)
    end
end

local function SafeSetPadEnabled(frame, on)
    if type(frame) ~= "table" or type(frame.EnableGamePadButton) ~= "function" then
        return
    end
    if type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown()
        and type(frame.IsProtected) == "function" and frame:IsProtected() then
        return
    end
    pcall(frame.EnableGamePadButton, frame, on == true)
end

-- Draws a crisp 2px focus border around whichever widget is currently focused by the controller.
function G.CreateFocusRing(parent, color)
    if type(_G.CreateFrame) ~= "function" or type(parent) ~= "table" then
        return nil
    end
    local c = color or DEFAULT_ACCENT
    local ok, ring = pcall(_G.CreateFrame, "Frame", nil, parent)
    if not ok or type(ring) ~= "table" then return nil end
    ring:Hide()
    if type(ring.EnableMouse) == "function" then ring:EnableMouse(false) end

    local edges = {}
    for i = 1, 4 do
        local t = ring:CreateTexture(nil, "OVERLAY")
        SetSolidTexture(t, c[1], c[2], c[3], 0.95)
        edges[i] = t
    end
    -- top, bottom, left, right; inside the widget, so a scroll frame cannot cut them off
    edges[1]:SetPoint("TOPLEFT", ring, "TOPLEFT", 0, 0)
    edges[1]:SetPoint("TOPRIGHT", ring, "TOPRIGHT", 0, 0)
    edges[1]:SetHeight(2)
    edges[2]:SetPoint("BOTTOMLEFT", ring, "BOTTOMLEFT", 0, 0)
    edges[2]:SetPoint("BOTTOMRIGHT", ring, "BOTTOMRIGHT", 0, 0)
    edges[2]:SetHeight(2)
    edges[3]:SetPoint("TOPLEFT", ring, "TOPLEFT", 0, 0)
    edges[3]:SetPoint("BOTTOMLEFT", ring, "BOTTOMLEFT", 0, 0)
    edges[3]:SetWidth(2)
    edges[4]:SetPoint("TOPRIGHT", ring, "TOPRIGHT", 0, 0)
    edges[4]:SetPoint("BOTTOMRIGHT", ring, "BOTTOMRIGHT", 0, 0)
    edges[4]:SetWidth(2)

    local glow = ring:CreateTexture(nil, "BACKGROUND")
    glow:SetPoint("TOPLEFT", ring, "TOPLEFT", -1, 1)
    glow:SetPoint("BOTTOMRIGHT", ring, "BOTTOMRIGHT", 1, -1)
    SetSolidTexture(glow, c[1], c[2], c[3], 0.14)

    function ring:FocusWidget(widget)
        if type(widget) ~= "table" then
            self:Hide()
            return
        end
        -- a child of what it marks: it scrolls, clips and hides with it
        if type(self.SetParent) == "function" then self:SetParent(widget) end
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", widget, "TOPLEFT", 0, 0)
        self:SetPoint("BOTTOMRIGHT", widget, "BOTTOMRIGHT", 0, 0)
        -- the widget's own strata: a dropdown list sits above its window
        local owner = type(widget.GetFrameStrata) == "function" and widget or parent
        if type(owner.GetFrameStrata) == "function" and type(self.SetFrameStrata) == "function" then
            self:SetFrameStrata(owner:GetFrameStrata())
        end
        if type(widget.GetFrameLevel) == "function" and type(self.SetFrameLevel) == "function" then
            self:SetFrameLevel((widget:GetFrameLevel() or 1) + 10)
        end
        self:Show()
    end

    return ring
end

-- Renders a horizontal bar of controller button hints (e.g. { { key = "A", label = "Select" }, ... }).
-- Automatically shows only when MonraGamepad.IsGamepadStyle() is true.
-- style.below hangs the bar, on its own dark strip, under the window: small windows have no free footer.
function G.CreatePromptBar(parent, prompts, style)
    if type(_G.CreateFrame) ~= "function" or type(parent) ~= "table" or type(prompts) ~= "table" then
        return nil
    end
    local ok, bar = pcall(_G.CreateFrame, "Frame", nil, parent)
    if not ok or type(bar) ~= "table" then return nil end
    local textColor = (style and style.text) or { 0.90, 0.90, 0.90 }
    local dimColor = (style and style.dim) or { 0.65, 0.65, 0.65 }
    local barH = (style and style.height) or 24
    bar:SetHeight(barH)

    local below = style and style.below
    local x = below and 8 or 0
    if below then
        local back = bar:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        SetSolidTexture(back, 0.06, 0.06, 0.07, 0.92)
        bar:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", 0, -4)
    end
    for i = 1, #prompts do
        local p = prompts[i]
        local key = tostring(p.key or "")
        local lbl = tostring(p.label or "")
        local col = BADGE_COLORS[key] or dimColor

        local badgeW = math.max(20, #key * 7 + 10)
        local badge = _G.CreateFrame("Frame", nil, bar)
        badge:SetSize(badgeW, 18)
        badge:SetPoint("LEFT", bar, "LEFT", x, 0)
        local bg = badge:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        SetSolidTexture(bg, col[1], col[2], col[3], 0.22)
        local bTop = badge:CreateTexture(nil, "BORDER")
        bTop:SetPoint("TOPLEFT")
        bTop:SetPoint("TOPRIGHT")
        bTop:SetHeight(1)
        SetSolidTexture(bTop, col[1], col[2], col[3], 0.85)
        local bBot = badge:CreateTexture(nil, "BORDER")
        bBot:SetPoint("BOTTOMLEFT")
        bBot:SetPoint("BOTTOMRIGHT")
        bBot:SetHeight(1)
        SetSolidTexture(bBot, col[1], col[2], col[3], 0.85)

        local kt = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        kt:SetPoint("CENTER", badge, "CENTER", 0, 0)
        kt:SetText(key)
        if type(kt.SetTextColor) == "function" then
            kt:SetTextColor(col[1], col[2], col[3], 1)
        end
        x = x + badgeW + 6

        local lt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lt:SetPoint("LEFT", bar, "LEFT", x, 0)
        lt:SetText(lbl)
        if type(lt.SetTextColor) == "function" then
            lt:SetTextColor(textColor[1], textColor[2], textColor[3], 1)
        end
        local lw = (type(lt.GetStringWidth) == "function" and lt:GetStringWidth()) or (#lbl * 6)
        x = x + math.max(30, lw) + 14
    end
    bar:SetWidth(math.max(40, x))
    bar:SetShown(G.IsGamepadStyle())
    return bar
end

local function ClickWidget(widget)
    if type(widget) ~= "table" then return end
    if type(widget.Click) == "function" then
        widget:Click("LeftButton")
    elseif type(widget.GetScript) == "function" then
        local onClick = widget:GetScript("OnClick")
        if type(onClick) == "function" then onClick(widget, "LeftButton") end
    end
end

-- True while one of the game's own menus or panels has the controller: ours must not take its buttons.
local function GameHasController(frame)
    local ok, taken = pcall(function()
        local menu = _G.GameMenuFrame
        if menu and menu ~= frame and menu:IsShown() then return true end
        local controls = _G.GamepadMode and _G.GamepadMode.FrameControlsManager
        if not (controls and controls.isUIFocused) then return false end
        local active = controls:GetActiveFrame()
        return active ~= nil and active ~= frame and active:IsShown() and true or false
    end)
    return ok and taken == true
end

local REPEAT_AFTER, REPEAT_EVERY = 0.4, 0.12 -- a held D-pad direction, in seconds
local DPAD = { PADDUP = true, PADDDOWN = true, PADDLEFT = true, PADDRIGHT = true }

-- Attaches standard controller navigation to a window frame.
-- opts:
--   getItems() -> array of focusable widgets (optional if onMove provided)
--   onMove(dir) -> custom movement handler for "UP"|"DOWN"|"LEFT"|"RIGHT"
--   onFocus(item, index) -> called when focus moves
--   onConfirm(item, index) -> defaults to ClickWidget(item)
--   onCancel() -> defaults to frame:Hide()
--   onX(item, index), onY(item, index), onTab(delta), onPage(delta)
--   promptBar -> optional frame shown only in Gamepad mode
--   startIndex() -> focused item each time the window is shown
--   canRepeat(item) -> true when a held LEFT / RIGHT may repeat (a slider); UP / DOWN always do. A switch
--     must not flip back and forth while the direction is held.
-- While the window is open it takes only the buttons it uses; the rest still reach the game. In combat it
-- takes none, so the controller always fights.
--   ringColor -> optional { r, g, b }
function G.AttachNav(frame, opts)
    if type(frame) ~= "table" then return nil end
    opts = opts or {}
    local ring = G.CreateFocusRing(frame, opts.ringColor)
    local focusIdx = 1
    local alive = true
    local fighting = type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() and true or false

    local function GetVisibleItems()
        if type(opts.getItems) ~= "function" then return {} end
        local ok, list = pcall(opts.getItems)
        if not ok or type(list) ~= "table" then return {} end
        local out = {}
        for i = 1, #list do
            local w = list[i]
            if type(w) == "table" and (type(w.IsShown) ~= "function" or w:IsShown()) then
                out[#out + 1] = w
            end
        end
        return out
    end

    local function ApplyFocus(items)
        if fighting or not G.IsGamepadStyle() or not (type(frame.IsShown) ~= "function" or frame:IsShown()) then
            if ring then ring:Hide() end
            return nil
        end
        items = items or GetVisibleItems()
        if #items == 0 then
            if ring then ring:Hide() end
            return nil
        end
        if focusIdx < 1 then focusIdx = 1 end
        if focusIdx > #items then focusIdx = #items end
        local target = items[focusIdx]
        -- first the caller scrolls or switches to it, then the ring goes on
        if type(opts.onFocus) == "function" then
            pcall(opts.onFocus, target, focusIdx)
        end
        if ring then ring:FocusWidget(target) end
        return target
    end

    local function Refresh()
        if not alive then return end
        local isPad = G.IsGamepadStyle() and not fighting
        local shown = (type(frame.IsShown) ~= "function" or frame:IsShown())
        SafeSetPadEnabled(frame, isPad and shown)
        if opts.promptBar and type(opts.promptBar.SetShown) == "function" then
            opts.promptBar:SetShown(isPad)
        end
        if isPad and shown then
            ApplyFocus()
        elseif ring then
            ring:Hide()
        end
    end

    local function HandleButton(button)
        if not alive or fighting or not G.IsGamepadStyle() then return false end
        if GameHasController(frame) then
            if ring then ring:Hide() end
            return false
        end
        local items = GetVisibleItems()
        local cur = items[focusIdx]

        if button == "PADDUP" or button == "PADDDOWN" or button == "PADDLEFT" or button == "PADDRIGHT" then
            local dir = (button == "PADDUP" and "UP")
                or (button == "PADDDOWN" and "DOWN")
                or (button == "PADDLEFT" and "LEFT")
                or "RIGHT"
            if type(opts.onMove) == "function" then
                local ok, handled = pcall(opts.onMove, dir)
                if ok and handled then return true end
            end
            if #items > 0 then
                local delta = (dir == "DOWN" or dir == "RIGHT") and 1 or -1
                focusIdx = ((focusIdx - 1 + delta) % #items) + 1
                ApplyFocus(items)
                return true
            end
            return false
        elseif button == "PAD1" then
            if not cur then return false end -- nothing to press: A stays the game's
            if type(opts.onConfirm) == "function" then
                pcall(opts.onConfirm, cur, focusIdx)
            else
                ClickWidget(cur)
            end
            return true
        elseif button == "PAD2" then
            if type(opts.onCancel) == "function" then
                pcall(opts.onCancel)
            elseif type(frame.Hide) == "function" then
                frame:Hide()
            end
            return true
        elseif button == "PAD3" and type(opts.onX) == "function" then
            pcall(opts.onX, cur, focusIdx)
            return true
        elseif button == "PAD4" and type(opts.onY) == "function" then
            pcall(opts.onY, cur, focusIdx)
            return true
        elseif button == "PADLSHOULDER" and type(opts.onTab) == "function" then
            pcall(opts.onTab, -1)
            return true
        elseif button == "PADRSHOULDER" and type(opts.onTab) == "function" then
            pcall(opts.onTab, 1)
            return true
        elseif button == "PADLTRIGGER" and type(opts.onPage) == "function" then
            pcall(opts.onPage, -1)
            return true
        elseif button == "PADRTRIGGER" and type(opts.onPage) == "function" then
            pcall(opts.onPage, 1)
            return true
        end
        return false
    end

    local helper = type(_G.CreateFrame) == "function" and _G.CreateFrame("Frame") or nil
    local held, wait
    local function StopRepeat()
        held = nil
        if helper and type(helper.SetScript) == "function" then helper:SetScript("OnUpdate", nil) end
    end
    local function Repeat(_, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        wait = REPEAT_EVERY
        if not (held and HandleButton(held)) then StopRepeat() end
    end

    -- A button the window has no use for goes on to the game.
    local function OnButton(_, button)
        -- asked before the press: it may move the focus somewhere else
        local repeats = button == "PADDUP" or button == "PADDDOWN"
        if not repeats and DPAD[button] and type(opts.canRepeat) == "function" then
            local ok, yes = pcall(opts.canRepeat, GetVisibleItems()[focusIdx])
            repeats = ok and yes == true
        end
        local handled = HandleButton(button)
        if handled and repeats and helper and type(helper.SetScript) == "function" then
            held, wait = button, REPEAT_AFTER
            helper:SetScript("OnUpdate", Repeat)
        end
        if type(frame.SetPropagateKeyboardInput) == "function"
            and not (type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown()) then
            pcall(frame.SetPropagateKeyboardInput, frame, not handled)
        end
    end

    if helper and type(helper.RegisterEvent) == "function" and type(helper.SetScript) == "function" then
        pcall(helper.RegisterEvent, helper, "PLAYER_REGEN_DISABLED")
        pcall(helper.RegisterEvent, helper, "PLAYER_REGEN_ENABLED")
        helper:SetScript("OnEvent", function(_, event)
            fighting = event == "PLAYER_REGEN_DISABLED"
            StopRepeat()
            Refresh()
        end)
    end

    local function OnShow()
        if type(opts.startIndex) == "function" then
            local ok, i = pcall(opts.startIndex)
            if ok and type(i) == "number" then focusIdx = i end
        end
        Refresh()
    end

    if type(frame.HookScript) == "function" then
        pcall(frame.HookScript, frame, "OnShow", OnShow)
        pcall(frame.HookScript, frame, "OnHide", function()
            StopRepeat()
            SafeSetPadEnabled(frame, false)
            if ring then ring:Hide() end
        end)
        pcall(frame.HookScript, frame, "OnGamePadButtonDown", OnButton)
        pcall(frame.HookScript, frame, "OnGamePadButtonUp", function(_, button)
            if button == held then StopRepeat() end
        end)
    end

    local unsub = G.OnStyleChanged(Refresh)
    Refresh()

    return {
        Refresh = Refresh,
        HandleButton = HandleButton,
        SetIndex = function(i)
            focusIdx = i or 1
            ApplyFocus()
        end,
        GetIndex = function() return focusIdx end,
        ClearFocus = function()
            if ring then ring:Hide() end
        end,
        Destroy = function()
            alive = false
            SafeSetPadEnabled(frame, false)
            if ring then ring:Hide() end
            StopRepeat()
            if helper and type(helper.UnregisterAllEvents) == "function" then helper:UnregisterAllEvents() end
            unsub()
        end,
    }
end

-- Exposed for unit tests only: lets tests simulate transitions without creating WoW frames.
G._NotifyForTest = Notify
G._ResetForTest = function()
    listeners = {}
    listenerCount = 0
    lastIsGamepad = nil
    eventFrame = nil
end
