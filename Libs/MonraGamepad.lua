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
--   MonraGamepad.IsGamepadStyle()    -- boolean: the gamepad is in use AND our controller handling is on
--   MonraGamepad.IsPadInterface()    -- boolean: the game shows its gamepad interface, whatever the switch says
--   MonraGamepad.IsOff()             -- boolean: the player left the controller to the game or another addon
--   MonraGamepad.SetOff(off)         -- takes a reload
--   MonraGamepad.IsGamepadEnabled()  -- boolean (CVar GamePadEnable capability)
--   MonraGamepad.HasMappedGamepad()  -- boolean (mapped device snapshot present)
--   MonraGamepad.OnStyleChanged(fn)  -- fn(isGamepad, oldIsGamepad, newStyle, oldStyle) -> unsubscribe()
--   MonraGamepad.GetStatus()         -- diagnostic table for /mlib gamepad
--   MonraGamepad.ButtonGlyph(key, size) -> text, isPicture -- the button's picture for the pad in your hands
--   MonraGamepad.MarkButton(widget, key, opts) -- writes what to press on a button of ours; key nil takes it off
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

-- An addon's own function: its error goes to the error handler and stops nothing here. Returns whether it ran, then
-- what it returned.
local function Try(fn, ...)
    local ok, a = pcall(fn, ...)
    if ok then return true, a end
    if type(_G.geterrorhandler) == "function" then _G.geterrorhandler()(a) end
    return false
end

-- the game keeps some values secret from addons: they may be neither compared nor counted with
local function Secret(value)
    return type(_G.issecretvalue) == "function" and _G.issecretvalue(value) or false
end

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

-- The player's switch: off, no Monra addon reads, binds or draws anything for the controller. Saved for the account.
function G.IsOff()
    local db = _G.MonraLibrariesDB
    return type(db) == "table" and db.padOff == true
end

function G.SetOff(off)
    _G.MonraLibrariesDB = _G.MonraLibrariesDB or {}
    _G.MonraLibrariesDB.padOff = off and true or nil
end

-- For layout and for staying out of the game's way (taint): true also with our controller handling off.
function G.IsPadInterface()
    return G.GetStyle() == "gamepad"
end

function G.IsGamepadStyle()
    return not G.IsOff() and G.IsPadInterface()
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
    return G.IsPadInterface()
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
            local on = not G.IsOff()
            Try(fn, on and isPad, on and wasPad, newStyle, oldStyle)
        end
    end
end

local function EnsureEventFrame()
    if eventFrame or type(_G.CreateFrame) ~= "function" then return end
    local ok, f = pcall(_G.CreateFrame, "Frame")
    if not ok or type(f) ~= "table" then return end
    eventFrame = f
    lastIsGamepad = G.IsPadInterface()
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
        if type(widget) ~= "table" or (type(widget.IsForbidden) == "function" and widget:IsForbidden()) then
            if type(self.SetParent) == "function" and not (type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown()
                and type(self.GetParent) == "function" and self:GetParent() ~= parent) then
                self:SetParent(parent)
            end
            self:Hide()
            return
        end
        -- a child of what it marks: it scrolls, clips and hides with it (never reparent onto protected frames in combat)
        local inCombat = type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown()
        local isProtected = type(widget.IsProtected) == "function" and widget:IsProtected()
        if type(self.SetParent) == "function" then
            if not (inCombat and isProtected) then
                self:SetParent(widget)
            elseif type(self.GetParent) == "function" and self:GetParent() ~= parent then
                self:SetParent(parent)
            end
        end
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

    function ring:ResetParent()
        if type(self.SetParent) == "function" and type(self.GetParent) == "function" and self:GetParent() ~= parent then
            if not (type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown()) then
                self:SetParent(parent)
            end
        end
    end

    return ring
end

local BUTTON_NAMES = { PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADBACK = "View", PADFORWARD = "Menu",
    PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLTRIGGER = "LT", PADRTRIGGER = "RT",
    PADDLEFT = "<", PADDRIGHT = ">" }
local KEY_OF_NAME = {}
for key, name in pairs(BUTTON_NAMES) do KEY_OF_NAME[name] = key end

-- The game's own picture of a pad button for the controller in use (Xbox letters, PlayStation shapes, Switch), as
-- text markup; the button's name where the game gives none. The second result says it is a picture.
function G.ButtonGlyph(key, size)
    local icons = _G.InputIconTextureSetUtility
    if type(icons) == "table" then
        local ok, atlas = pcall(icons.GetNormalActiveInputIconButtonTexture, key)
        if ok and type(atlas) == "string" then
            return ("|A:%s:%d:%d|a"):format(atlas, size or 20, size or 20), true
        end
    end
    return BUTTON_NAMES[key] or key, false
end

-- The face buttons of a lettered pad are written by us, big and in their colours: the game's pictures of them are
-- grey on grey at this size. PlayStation shapes and the other buttons stay the game's.
local FACE = { PAD1 = { "A", 0.45, 0.90, 0.35 }, PAD2 = { "B", 1.00, 0.36, 0.30 }, PAD3 = { "X", 0.40, 0.70, 1.00 },
    PAD4 = { "Y", 1.00, 0.84, 0.20 } }
local SWITCH = { PAD1 = "B", PAD2 = "A", PAD3 = "Y", PAD4 = "X" } -- the same places, other letters

local function FaceLetter(key)
    local face = FACE[key]
    if not face then return nil end
    local manager, set = _G.InputDeviceIconSetManager, nil
    if type(manager) == "table" then
        local ok, value = pcall(manager.GetActiveInputDeviceIconSet, manager)
        if ok then set = value end
    end
    if set == "Shapes" then return nil end
    return set == "Reverse" and SWITCH[key] or face[1], face[2], face[3], face[4]
end

-- What to press, on a button of ours: on its lower right corner, so its icon stays in sight, on a black disc so it
-- reads over anything. opts.point, opts.x, opts.y move the middle of the mark, opts.size sizes it; without them it
-- follows the button's height, so it sits the same on small and big buttons. A nil key takes the mark off.
function G.MarkButton(widget, key, opts)
    if type(widget) ~= "table" or type(widget.CreateFontString) ~= "function" then return end
    local mark = widget.monraPadMark
    if not key then
        if mark then
            mark.text:Hide()
            mark.disc:Hide()
        end
        return
    end
    opts = opts or {}
    local size = opts.size
    if not size then
        local height = type(widget.GetHeight) == "function" and widget:GetHeight()
        size = 38
        if type(height) == "number" and height > 0 then size = math.max(18, math.min(38, math.floor(height * 0.85))) end
    end
    if not mark then
        mark = { disc = widget:CreateTexture(nil, "OVERLAY"),
            text = widget:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge") }
        -- a flat colour cut round by a mask
        mark.disc:SetColorTexture(0.02, 0.02, 0.03, 0.95)
        mark.disc:SetPoint("CENTER", mark.text, "CENTER", 0, 0)
        if type(widget.CreateMaskTexture) == "function" then
            local mask = widget:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
                "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(mark.disc)
            mark.disc:AddMaskTexture(mask)
        end
        if type(mark.text.SetDrawLayer) == "function" then mark.text:SetDrawLayer("OVERLAY", 7) end
        if type(mark.text.SetShadowOffset) == "function" then mark.text:SetShadowOffset(0, 0) end
        if type(mark.text.SetJustifyH) == "function" then
            mark.text:SetJustifyH("CENTER")
            mark.text:SetJustifyV("MIDDLE")
        end
        widget.monraPadMark = mark
    end
    local point = opts.point or "BOTTOMRIGHT"
    local ox = opts.x or -math.floor(size * 0.21 + 0.5)
    local oy = opts.y or math.floor(size * 0.18 + 0.5)
    if mark.point ~= point or mark.ox ~= ox or mark.oy ~= oy then
        mark.point, mark.ox, mark.oy = point, ox, oy
        if type(mark.text.ClearAllPoints) == "function" then mark.text:ClearAllPoints() end
        mark.text:SetPoint("CENTER", widget, point, ox, oy)
    end
    if mark.size ~= size then
        mark.size = size
        -- an even size, so the middle falls on a whole pixel
        local round = 2 * math.floor(size * 0.34 + 0.5)
        mark.disc:SetSize(round, round)
        if type(mark.text.GetFont) == "function" then
            local font = mark.text:GetFont()
            -- no outline and no shadow: both push the letter off the middle of the disc, which gives the contrast
            if font then mark.text:SetFont(font, math.floor(size * 0.55 + 0.5), "") end
        end
    end
    local letter, r, g, b = FaceLetter(key)
    if letter then
        mark.text:SetText(letter)
        mark.text:SetTextColor(r, g, b, 1)
    else
        -- the game's pictures have a wide empty rim: the full size fills the disc
        if type(mark.text.SetTextColor) == "function" then mark.text:SetTextColor(1, 1, 1, 1) end
        mark.text:SetText((G.ButtonGlyph(key, size)))
    end
    mark.text:Show()
    mark.disc:Show()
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
        local glyph, picture = key, false
        if KEY_OF_NAME[key] then glyph, picture = G.ButtonGlyph(KEY_OF_NAME[key], 18) end

        local badgeW = picture and 20 or math.max(20, #key * 7 + 10)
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
        kt:SetText(picture and glyph or key)
        if picture then
            bg:Hide()
            bTop:Hide()
            bBot:Hide()
        end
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

-- The game menu and the game's questions are answered with the pad, whatever of ours has it.
local ASKING = { "GameMenuFrame", "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4",
    "ReadyCheckFrame", "GuildInviteFrame", "MonraKeyboardFrame", "QuestTrackerProAsk" }
local function GameAsks(frame)
    for _, name in ipairs(ASKING) do
        local window = _G[name]
        if window and window ~= frame and window.IsShown and window:IsShown() then return true end
    end
    -- our own questions too; one question never yields to another (neither could be answered)
    local popup = _G.MonraPopup
    -- (Quest Buddy's box does not yield to them either, or with both up neither could be answered)
    local own = frame and (frame.which or (frame.GetName and frame:GetName() == "QuestTrackerProAsk"))
    if popup and popup.Asking and not own then return popup.Asking() end
    return false
end

-- True when a Blizzard panel or binding set (excluding stale sets left behind by hidden windows) currently owns
-- the controller. Shared by AttachNav, Paddles (PADBACK -> World Map), and QuickWheel.
local function IsVisibleSafe(obj)
    if type(obj) ~= "table" then return false end
    if type(obj.IsForbidden) == "function" then
        local okF, forbidden = pcall(obj.IsForbidden, obj)
        if not okF or forbidden then return false end
    end
    if type(obj.IsVisible) == "function" then
        local okV, vis = pcall(obj.IsVisible, obj)
        return okV and vis == true
    end
    if type(obj.IsShown) == "function" then
        local okS, shown = pcall(obj.IsShown, obj)
        return okS and shown == true
    end
    return false
end

local function IsStaleBindingSet(set)
    if type(set) ~= "table" or type(set.name) ~= "string" then return false end
    if set.name:find("^GamepadPopupHandlerBindings") then
        local mode = _G.GamepadMode
        local popups = type(mode) == "table" and mode.PopupHandler
        local active = type(popups) == "table" and popups.activePopup
        return not IsVisibleSafe(active)
    end
    if set.name:find("^FrameControlsManager") then
        local controls = _G.GamepadMode and _G.GamepadMode.FrameControlsManager
        return type(controls) ~= "table" or not IsVisibleSafe(controls.focusedFrame)
    end
    if set.name:find("^CompactRaidFrameManager_%d") then
        return not IsVisibleSafe(_G.CompactRaidFrameManager)
    end
    if set.name:find("^SmartNavigationBindings") then
        local nav = _G.SmartNavigation
        local info = type(nav) == "table" and nav.activeInfo
        return type(info) ~= "table" or not IsVisibleSafe(info.frame)
    end
    return false
end

local function HasActiveGameBindingSet()
    local shared = _G.GamepadSharedUtility
    local manager = type(shared) == "table" and shared.InputBindingManager
    local stack = type(manager) == "table" and manager.bindingSetStack
    if type(stack) ~= "table" then return false end
    for i = 1, #stack do
        -- sets the game treats as core live beside its ordinary buttons (in a group the raid manager keeps one up)
        local set = stack[i]
        if type(set) == "table" and not set.treatBindsAsCore and not IsStaleBindingSet(set) then return true end
    end
    return false
end

-- True while one of the game's own menus or panels has the controller: ours must not take its buttons.
-- handed: the player passed the pad to a panel of ours, so another window of the game having it does not count;
-- the game menu and its questions still do.
local function GameHasController(frame, handed)
    local ok, taken = pcall(function()
        if GameAsks(frame) then return true end
        if handed then return false end
        if IsVisibleSafe(_G.GamepadRadial) then return true end
        local controls = _G.GamepadMode and _G.GamepadMode.FrameControlsManager
        if controls and controls.isUIFocused then
            local active = controls:GetActiveFrame()
            if active ~= nil and active ~= frame and IsVisibleSafe(active) then return true end
        end
        if HasActiveGameBindingSet() then return true end
        return false
    end)
    return ok and taken == true
end

G.IsGameUIFocused = GameHasController
G.IsVisibleSafe = IsVisibleSafe

-- ---- opts.auto: find the window's own buttons, sliders and boxes, so a window needs no list of them ----

local function Call(widget, method, ...)
    local fn = widget and widget[method]
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, widget, ...)
    if not ok or Secret(a) or Secret(b) then return nil end
    return a, b
end

-- The frames in a frame; none of one that addons may not touch.
local function ChildrenOf(parent)
    if type(parent.GetChildren) ~= "function" then return {} end
    local got = { pcall(parent.GetChildren, parent) }
    if not table.remove(got, 1) then return {} end
    return got
end

local function ScriptOf(widget, name)
    local fn = Call(widget, "GetScript", name)
    return type(fn) == "function" and fn or nil
end

local function Focusable(w)
    -- protected (secure) buttons cannot be clicked by an addon: they need key bindings of their own
    if w.padSkip or Call(w, "IsProtected") then return false end
    if Call(w, "IsMouseEnabled") == false then return false end
    local kind = Call(w, "GetObjectType")
    if kind == "Slider" or kind == "EditBox" or kind == "CheckButton" then
        return Call(w, "IsEnabled") ~= false
    end
    if kind == "Button" or kind == "DropdownButton" then
        if Call(w, "IsEnabled") == false then return false end
        return kind == "DropdownButton" or ScriptOf(w, "OnClick") ~= nil or ScriptOf(w, "OnMouseUp") ~= nil
            or ScriptOf(w, "OnEnter") ~= nil
    end
    return ScriptOf(w, "OnMouseUp") ~= nil
end

-- Position on screen: centre x, centre y (whatever scale the widget has).
local function Centre(w)
    local x, y = Call(w, "GetCenter")
    if not (x and y) then return nil end
    local scale = Call(w, "GetEffectiveScale") or 1
    return x * scale, y * scale
end

local function Walk(parent, out)
    local children = ChildrenOf(parent)
    for i = 1, #children do
        local child = children[i]
        if Call(child, "IsShown") ~= false then
            local x, y = Centre(child)
            if x and Focusable(child) then
                out[#out + 1] = { widget = child, x = x, y = y, order = #out + 1 }
            end
            Walk(child, out)
        end
    end
end

-- Every focusable widget under root, in reading order: top to bottom, then left to right. withRoot: the root
-- too, when it takes clicks itself (a pop-up card).
function G.Collect(root, withRoot)
    local found = {}
    if type(root) == "table" then
        Walk(root, found)
        local x, y = Centre(root)
        if withRoot and x and Focusable(root) then
            found[#found + 1] = { widget = root, x = x, y = y, order = #found + 1 }
        end
    end
    -- First by height alone, then line by line. (One sort that takes heights 6 apart for equal has no order: a = b
    -- and b = c, but a > c. On buttons that stand on a slope the pad then jumped up and down the window.)
    table.sort(found, function(a, b)
        if a.y ~= b.y then return a.y > b.y end
        return a.order < b.order
    end)
    local line, top = 0, nil
    for i = 1, #found do
        if not top or top - found[i].y > 6 then line, top = line + 1, found[i].y end
        found[i].line = line
    end
    table.sort(found, function(a, b)
        if a.line ~= b.line then return a.line < b.line end
        if a.x ~= b.x then return a.x < b.x end
        return a.order < b.order
    end)
    local out = {}
    for i = 1, #found do out[i] = found[i].widget end
    return out
end

-- The scroll frame a widget is listed in; nil outside one.
local function ScrollOf(widget)
    local p = Call(widget, "GetParent")
    while p do
        if Call(p, "GetObjectType") == "ScrollFrame" then return p end
        p = Call(p, "GetParent")
    end
    return nil
end

-- The widget that lies in direction dir from items[from]; nil when there is none. keep(widget) narrows the choice.
local function Nearest(items, from, dir, keep, x, y)
    if not x then return nil end
    local best, bestCost
    for i = 1, #items do
        local ix, iy = Centre(items[i])
        if i ~= from and ix and (not keep or keep(items[i])) then
            local dx, dy = ix - x, iy - y
            local ahead, aside
            if dir == "UP" then ahead, aside = dy, math.abs(dx)
            elseif dir == "DOWN" then ahead, aside = -dy, math.abs(dx)
            elseif dir == "LEFT" then ahead, aside = -dx, math.abs(dy)
            else ahead, aside = dx, math.abs(dy) end
            -- sideways means the same line; up and down may drift to the nearest column
            local sideways = dir == "LEFT" or dir == "RIGHT"
            if ahead > 2 and not (sideways and aside > 14) then
                local cost = ahead + aside * (sideways and 1 or 0.3)
                if not bestCost or cost < bestCost then best, bestCost = i, cost end
            end
        end
    end
    return best
end

-- In a list the rest of the list comes first, even when its next line is out of sight and a button below the
-- list is closer.
local function Neighbour(items, from, dir)
    local scroll = ScrollOf(items[from])
    if scroll then
        local x, y = Centre(items[from])
        local inside = Nearest(items, from, dir, function(w) return ScrollOf(w) == scroll end, x, y)
        if inside then return inside end
        -- out of the list: from the edge of what is seen of it, not from where the scrolled line happens to be
        local scale = Call(scroll, "GetEffectiveScale") or 1
        local top, bottom = Call(scroll, "GetTop"), Call(scroll, "GetBottom")
        if x and dir == "DOWN" and bottom then y = bottom * scale end
        if x and dir == "UP" and top then y = top * scale end
        return Nearest(items, from, dir, function(w) return ScrollOf(w) ~= scroll end, x, y)
    end
    local x, y = Centre(items[from])
    return Nearest(items, from, dir, nil, x, y)
end

-- Half the width of a widget on screen.
local function HalfWidth(w)
    return (Call(w, "GetWidth") or 0) * (Call(w, "GetEffectiveScale") or 1) / 2
end

local BESIDE_DRIFT = 400 -- how far up or down a column beside may be reached, in screen units

-- Nothing on the same line that way: a column beside is still reached, at its nearest height. Only what stands
-- wholly to that side counts, so a full-width row is never left sideways for a button under it.
local function Beside(items, from, dir)
    local x, y = Centre(items[from])
    if not x then return nil end
    local half = HalfWidth(items[from])
    local best, bestCost
    for i = 1, #items do
        local ix, iy = Centre(items[i])
        if i ~= from and ix then
            local ahead = dir == "RIGHT" and ix - x or x - ix
            local aside = math.abs(iy - y)
            if ahead >= half + HalfWidth(items[i]) - 2 and aside <= BESIDE_DRIFT then
                local cost = ahead + aside * 2
                if not bestCost or cost < bestCost then best, bestCost = i, cost end
            end
        end
    end
    return best
end

-- Where a window starts: on what it marked as its main list (widget.padStart), and never on a text box, which a
-- pad alone cannot type into.
local function StartIndex(items, index)
    for i = 1, #items do
        if items[i].padStart then return i end
    end
    local at = math.max(1, math.min(index, #items))
    if Call(items[at], "GetObjectType") ~= "EditBox" then return at end
    for i = 1, #items do
        if Call(items[i], "GetObjectType") ~= "EditBox" then return i end
    end
    return at
end

-- Scrolls every scroll frame between the window and the widget so that the widget can be seen.
local function ScrollIntoView(widget, window)
    local p = Call(widget, "GetParent")
    while p and p ~= window do
        if Call(p, "GetObjectType") == "ScrollFrame" then
            local top, bottom = Call(widget, "GetTop"), Call(widget, "GetBottom")
            local viewTop, viewBottom = Call(p, "GetTop"), Call(p, "GetBottom")
            if top and bottom and viewTop and viewBottom then
                local at = Call(p, "GetVerticalScroll") or 0
                local to = at
                if top > viewTop then
                    to = at - (top - viewTop) - 4
                elseif bottom < viewBottom then
                    to = at + (viewBottom - bottom) + 4
                end
                local range = Call(p, "GetVerticalScrollRange")
                if range then to = math.min(to, range) end
                to = math.max(0, to)
                if to ~= at then
                    -- a list that keeps its own scroll position (and scroll bar) moves itself
                    if type(p.padScroll) == "function" then Call(p, "padScroll", to)
                    else Call(p, "SetVerticalScroll", to) end
                end
            end
        end
        p = Call(p, "GetParent")
    end
end

local function FindScroll(root)
    local children = ChildrenOf(root)
    for i = 1, #children do
        local child = children[i]
        if Call(child, "IsShown") ~= false then
            if Call(child, "GetObjectType") == "ScrollFrame" then return child end
            local inner = FindScroll(child)
            if inner then return inner end
        end
    end
    return nil
end

-- Windows that are not the player's to drive at once: pop-ups, HUD panels, and panels beside a window of the game
-- that has the controller. They take nothing until the player asks (G.PassPad: View held, a key binding, or
-- /mlib pad in a macro), which hands the pad to the next of them in turn and then back. View is only listened to:
-- a short press does what it always did, and so does the start of a hold.
local besides = {} -- entries { frame, isBeside(), refresh() }, in the order attached
local holder      -- the entry that has the pad now

-- (over a copy: one of them may go away meanwhile)
local function RefreshBesides()
    local all = {}
    for i = 1, #besides do all[i] = besides[i] end
    for i = 1, #all do all[i].refresh() end
end

function G.PassPad()
    local list, at = {}, 0
    -- pop-ups first: what has just come up is reached before a panel that is always there (a quest tracker)
    for _, popups in ipairs({ true, false }) do
        for i = 1, #besides do
            local e = besides[i]
            -- an empty holder of pop-ups, on screen all the time, is passed over
            if (e.popup == true) == popups and e.isBeside()
                and (type(e.frame.IsVisible) ~= "function" or e.frame:IsVisible()) and e.hasItems() then
                list[#list + 1] = e
                if e == holder then at = #list end
            end
        end
    end
    holder = list[at + 1]
    if holder then holder.given = nil end
    RefreshBesides()
    return holder ~= nil
end

-- A pop-up (a panel with the line saying how to use it, unlike the ones always on screen) is up and can be taken
-- to. Who has something else on View (Monra UI's World Map) gives it up for that long.
function G.PopupWaiting()
    for i = 1, #besides do
        local e = besides[i]
        if e.popup and e.isBeside() and (type(e.frame.IsVisible) ~= "function" or e.frame:IsVisible())
            and e.hasItems() then
            return true
        end
    end
    return false
end

local popupListeners = {}
function G.OnPopupChanged(fn)
    popupListeners[#popupListeners + 1] = fn
end

-- (a frame later: what a pop-up holds is filled in by then)
local function PopupChanged()
    if not (_G.C_Timer and _G.C_Timer.After) then return end
    _G.C_Timer.After(0, function()
        for i = 1, #popupListeners do pcall(popupListeners[i]) end
    end)
end

local VIEW_HOLD = 0.5 -- seconds
local viewWatch, afterFight

-- A button of another addon's is bound to View just now (the roll pick of Who Won That): that press is its own.
local function ViewClaimed()
    local action = _G.GetBindingAction and _G.GetBindingAction("PADBACK", true)
    return type(action) == "string" and action:sub(1, 6) == "CLICK "
end

-- View means something of its own there: held in one of these it must not move the pad as well.
local function ViewTaken()
    if ViewClaimed() then return true end
    local edit = _G.MonraEditMode
    if edit and edit.IsOpen and edit.IsOpen() then return true end
    local map = _G.WorldMapFrame -- View may have just opened it: the pad is not to be taken away from it
    if map and map.IsShown and map:IsShown() then return true end
    local ui = _G.MonraUI and _G.MonraUI.UI
    local paddles = ui and ui.Paddles
    if paddles and paddles.Uses and paddles.Uses("PADBACK") then return true end
    local bags = _G.MonraBagFrame -- View opens their search
    if bags and bags.IsShown and bags:IsShown() then return true end
    local smart = ui and ui.SmartTriggers
    if not (smart and smart.Enabled and smart.Enabled() and smart.Slot) then return false end
    local slot = smart.Slot("PADBACK")
    return slot ~= nil and slot.hold ~= nil and slot.hold ~= "none"
end

-- (made out of a fight: letting the game have the press too is a protected call, set once and never again)
local WatchViewHold
function WatchViewHold()
    if viewWatch or type(_G.CreateFrame) ~= "function" or not (_G.C_Timer and _G.C_Timer.After) then return end
    if _G.InCombatLockdown and _G.InCombatLockdown() then
        -- the first panel came in a fight: made when it ends
        if not afterFight then
            afterFight = _G.CreateFrame("Frame")
            if afterFight.RegisterEvent then
                afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
                afterFight:SetScript("OnEvent", function(self)
                    self:UnregisterAllEvents()
                    WatchViewHold()
                end)
            end
        end
        return
    end
    local watch = _G.CreateFrame("Frame", nil, _G.UIParent)
    if not (watch and watch.EnableGamePadButton and watch.SetPropagateKeyboardInput) then return end
    viewWatch = watch
    if watch.SetFrameStrata then watch:SetFrameStrata("TOOLTIP") end
    watch:EnableGamePadButton(true)
    watch:SetPropagateKeyboardInput(true)
    local press = 0
    watch:SetScript("OnGamePadButtonDown", function(_, button)
        if button ~= "PADBACK" then return end
        press = press + 1
        local mine = press
        -- (and a panel of ours that has the pad lets go of it: it would eat the D-pad and A meant for that button)
        if holder and ViewClaimed() and not (_G.InCombatLockdown and _G.InCombatLockdown()) then
            holder = nil
            RefreshBesides()
        end
        _G.C_Timer.After(VIEW_HOLD, function()
            if mine ~= press or not G.IsGamepadStyle() or ViewTaken() then return end
            if _G.InCombatLockdown and _G.InCombatLockdown() then return end
            G.PassPad()
        end)
    end)
    watch:SetScript("OnGamePadButtonUp", function(_, button)
        if button == "PADBACK" then press = press + 1 end
    end)
end

-- Hands the pad to one of those windows by name (the player asked for it some other way, e.g. a shortcut of the
-- game's). False when it is not one of them, is not on screen or has nothing to press.
function G.GivePad(frame)
    for i = 1, #besides do
        local e = besides[i]
        if e.frame == frame and e.isBeside() and (type(frame.IsVisible) ~= "function" or frame:IsVisible())
            and e.hasItems() then
            holder, e.given = e, true
            RefreshBesides()
            return true
        end
    end
    return false
end

-- Whether this window has the pad now.
function G.HasPad(frame)
    return holder ~= nil and holder.frame == frame
end

-- The widget of this window the pad stands on, when it has the pad.
function G.Focused(frame)
    if not G.HasPad(frame) or not holder.current then return nil end
    return holder.current()
end

-- The way back: the pad is let go, when this window has it.
function G.DropPad(frame)
    if not holder or holder.frame ~= frame then return false end
    holder = nil
    RefreshBesides()
    return true
end

-- A press on a widget, the way the mouse would do it.
local function Press(widget, mouse)
    local kind = Call(widget, "GetObjectType")
    if kind == "EditBox" then
        Call(widget, "SetFocus")
    elseif kind == "DropdownButton" and type(widget.OpenMenu) == "function" then
        Call(widget, "OpenMenu")
    elseif (kind == "Button" or kind == "CheckButton") and type(widget.Click) == "function" then
        if ScriptOf(widget, "OnClick") or kind == "CheckButton" then
            widget:Click(mouse)
        else
            local up = ScriptOf(widget, "OnMouseUp")
            if up then up(widget, mouse) end
        end
    else
        local up = ScriptOf(widget, "OnMouseUp")
        if up then up(widget, mouse) end
    end
end

G.Press, G.ScrollIntoView = Press, ScrollIntoView -- for a window with navigation of its own (the hub)

local function StepSlider(slider, delta)
    local low, high = Call(slider, "GetMinMaxValues")
    local value = Call(slider, "GetValue")
    if not (low and high and value) then return end
    local step = Call(slider, "GetValueStep")
    if not step or step <= 0 then step = (high - low) / 20 end
    Call(slider, "SetValue", math.max(low, math.min(high, value + delta * step)))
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
--   beside -> true, or function() -> boolean: a pop-up, a HUD panel or a panel next to a window of the game. It
--     takes the pad only after G.PassPad; B then hands it back (and runs onCancel first, when given; true from it
--     keeps the pad and the press).
--     hint = false leaves out the line under it that says how (a panel that is always on screen).
--   secureButton -> only with beside: function() -> a named secure button (use an item, cast a spell) or nil. An
--     addon cannot click one, so while the panel has the pad its button is bound to it: the press is the player's.
--     secureKey -> that pad button, "PAD1" by default. The button may come and go while the panel has the pad; it
--     is let go while the game menu or one of the game's questions is open.
-- While the window is open it takes only the buttons it uses; the rest still reach the game. In combat it
-- takes none, so the controller always fights.
--   ringColor -> optional { r, g, b }
--   auto -> true: no getItems needed. The window's own buttons, check boxes, sliders and edit boxes are found on
--     every press; the D-pad moves between them by where they are, A clicks, X right-clicks, LT / RT scroll, and
--     the focused widget shows its tooltip. widget.padSkip = true leaves one out (a close X: B does that).
--     A scroll frame that keeps its own position gives scroll.padScroll = function(scroll, offset).
--   (frame.padHosted = true, then Refresh: the frame stands inside another window, its own navigation stays out)
--   withRoot -> with auto: the frame itself is a widget too, when it takes clicks
--   getRoot() -> with auto: the frame to search instead (an open drop-down list of the window)
function G.AttachNav(frame, opts)
    if type(frame) ~= "table" then return nil end
    opts = opts or {}
    local ring = G.CreateFocusRing(frame, opts.ringColor)
    local focusIdx = 1
    local alive = true
    local fighting = type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() and true or false

    local auto = opts.auto == true
    local entry = { frame = frame }
    function entry.isBeside()
        if type(opts.beside) == "function" then
            local ok, yes = pcall(opts.beside)
            return ok and yes == true
        end
        return opts.beside == true
    end
    local function Waiting() return entry.isBeside() and holder ~= entry end
    local hint = opts.beside and opts.hint ~= false
        and G.CreatePromptBar(frame, { { key = "View", label = "Hold to use" } },
        { height = 20, below = true })
    local focused, hovered -- auto: the widget that has the focus, and the one showing its tooltip
    local fresh = true -- auto: just opened or turned to another page, and the pad has not been pressed yet
    function entry.current() return focused end
    local helper = type(_G.CreateFrame) == "function" and _G.CreateFrame("Frame") or nil
    local secureKey = opts.secureKey or "PAD1"
    local bound -- the secure button's name while secureKey is bound to it
    local watch = opts.secureButton and type(_G.CreateFrame) == "function" and _G.CreateFrame("Frame") or nil

    -- The secure button, when there is one to press now.
    local function SecureButton()
        if type(opts.secureButton) ~= "function" or not entry.isBeside() then return nil end
        local ok, button = pcall(opts.secureButton)
        if not ok or type(button) ~= "table" or Call(button, "IsShown") == false then return nil end
        return Call(button, "GetName") and button or nil
    end

    -- Bindings cannot change in combat; PLAYER_REGEN_DISABLED is the last moment to give the button back.
    local function BindSecure()
        if not (helper and _G.SetOverrideBindingClick and _G.ClearOverrideBindings) then return end
        if type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() then return end
        local button = alive and not fighting and holder == entry and G.IsGamepadStyle()
            and (type(frame.IsShown) ~= "function" or frame:IsShown()) and not GameAsks(frame) and SecureButton()
        local name = button and button:GetName() or nil
        if name == bound then return end
        _G.ClearOverrideBindings(helper)
        bound = name
        if name then _G.SetOverrideBindingClick(helper, true, secureKey, name, "LeftButton") end
    end

    -- While the panel has the pad its button comes and goes by itself: poll gently, and only then.
    local watchSince = 0
    local function WatchTick(_, elapsed)
        watchSince = watchSince + (elapsed or 0)
        if watchSince < 0.1 then return end
        watchSince = 0
        BindSecure()
    end
    local function WatchSecure()
        if watch then
            watchSince = 0
            watch:SetScript("OnUpdate", holder == entry and WatchTick or nil)
        end
    end

    local function Hover(widget)
        if hovered == widget then return end
        local old = hovered
        hovered = widget
        local leave = old and ScriptOf(old, "OnLeave")
        if leave then pcall(leave, old) end
        local enter = widget and ScriptOf(widget, "OnEnter")
        if enter then pcall(enter, widget) end
    end

    local function HideRing()
        if ring then
            ring:Hide()
            if ring.ResetParent then ring:ResetParent() end
        end
        Hover(nil)
    end

    local function Root()
        if type(opts.getRoot) == "function" then
            local ok, root = Try(opts.getRoot)
            if ok and type(root) == "table" then return root end
        end
        return frame
    end

    local function GetVisibleItems()
        if auto and type(opts.getItems) ~= "function" then
            local list = G.Collect(Root(), opts.withRoot)
            -- the list is drawn anew at will: the focus stays on its widget, not on its number
            for i = 1, #list do
                if list[i] == focused then focusIdx = i break end
            end
            return list
        end
        if type(opts.getItems) ~= "function" then return {} end
        local ok, list = Try(opts.getItems)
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
        if not alive or fighting or Waiting() or not G.IsGamepadStyle()
            or not (type(frame.IsShown) ~= "function" or frame:IsShown()) then
            HideRing()
            return nil
        end
        items = items or GetVisibleItems()
        if #items == 0 then
            HideRing()
            return nil
        end
        if focusIdx < 1 then focusIdx = 1 end
        if focusIdx > #items then focusIdx = #items end
        if auto and fresh then focusIdx = StartIndex(items, focusIdx) end
        local target = items[focusIdx]
        if auto then
            focused = target
            ScrollIntoView(target, frame)
        end
        -- first the caller scrolls or switches to it, then the ring goes on
        if type(opts.onFocus) == "function" then
            Try(opts.onFocus, target, focusIdx)
        end
        if ring then ring:FocusWidget(target) end
        if auto then Hover(target) end
        return target
    end

    local function Refresh()
        if not alive then return end
        -- drawn inside another window for now (frame.padHosted): that window walks its buttons itself
        if frame.padHosted == true then
            if holder == entry then holder = nil end
            SafeSetPadEnabled(frame, false)
            if opts.promptBar and type(opts.promptBar.Hide) == "function" then opts.promptBar:Hide() end
            if hint then hint:Hide() end
            HideRing()
            return
        end
        local isPad = G.IsGamepadStyle() and not fighting
        local shown = (type(frame.IsShown) ~= "function" or frame:IsShown())
        SafeSetPadEnabled(frame, isPad and shown)
        if opts.promptBar and type(opts.promptBar.SetShown) == "function" then
            opts.promptBar:SetShown(isPad and not Waiting())
        end
        if hint then hint:SetShown(isPad and entry.isBeside() and holder ~= entry) end
        BindSecure()
        WatchSecure()
        if isPad and shown then
            ApplyFocus()
        else
            HideRing()
        end
    end

    local function HandleButton(button)
        if not alive or fighting or frame.padHosted == true or not G.IsGamepadStyle() then return false end
        local beside = entry.isBeside()
        if beside and holder ~= entry then return false end
        -- handed over by the player, the pad is ours (and a list opened from that panel's) even while a window of
        -- the game is open
        -- (a question the player's own press brought up is answered over a window of the game, as its own are)
        if GameHasController(frame, holder ~= nil or opts.question == true
            or (frame.GetName and frame:GetName() == "QuestTrackerProAsk")) then
            HideRing()
            return false
        end
        if button == secureKey and bound then return false end -- the binding presses the secure button
        local items = GetVisibleItems()
        if auto and fresh then
            -- act on what the ring shows; from here on the player moves it
            if #items > 0 then
                focusIdx = StartIndex(items, focusIdx)
                focused = items[focusIdx]
            end
            fresh = false
        end
        local cur = items[focusIdx]

        if button == "PADDUP" or button == "PADDDOWN" or button == "PADDLEFT" or button == "PADDRIGHT" then
            local dir = (button == "PADDUP" and "UP")
                or (button == "PADDDOWN" and "DOWN")
                or (button == "PADDLEFT" and "LEFT")
                or "RIGHT"
            if type(opts.onMove) == "function" then
                local ok, handled = Try(opts.onMove, dir)
                if ok and handled then return true end
            end
            if auto and #items > 0 then
                if not cur then
                    focusIdx = 1
                elseif (dir == "LEFT" or dir == "RIGHT") and Call(cur, "GetObjectType") == "Slider" then
                    StepSlider(cur, dir == "RIGHT" and 1 or -1)
                    return true
                else
                    focusIdx = Neighbour(items, focusIdx, dir)
                        or ((dir == "LEFT" or dir == "RIGHT") and Beside(items, focusIdx, dir))
                        or focusIdx
                end
                focused = items[focusIdx]
                ApplyFocus(items)
                return true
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
                Try(opts.onConfirm, cur, focusIdx)
            elseif auto then
                Hover(nil)
                Try(Press, cur, "LeftButton")
                -- the press may have drawn the window anew: the ring follows on the next frame
                if _G.C_Timer and _G.C_Timer.After then _G.C_Timer.After(0, function() ApplyFocus() end) end
            else
                ClickWidget(cur)
            end
            return true
        elseif button == "PAD2" then
            if beside then
                holder = nil
                if type(opts.onCancel) == "function" then
                    -- true from it: only a question or a menu was closed, the pad stays here
                    local ok, stay = Try(opts.onCancel)
                    if ok and stay == true then
                        holder = entry
                        Refresh()
                        return true
                    end
                end
                Refresh()
                -- handed over by the game's own shortcut: B goes on to the game, which closes its side of it
                if entry.given then
                    entry.given = nil
                    return false
                end
            elseif type(opts.onCancel) == "function" then
                Try(opts.onCancel)
            elseif type(frame.Hide) == "function" then
                frame:Hide()
            end
            return true
        elseif button == "PAD3" and type(opts.onX) == "function" then
            Try(opts.onX, cur, focusIdx)
            return true
        elseif button == "PAD4" and type(opts.onY) == "function" then
            Try(opts.onY, cur, focusIdx)
            return true
        elseif button == "PAD3" and auto and cur then
            Try(Press, cur, "RightButton")
            return true
        elseif button == "PADLSHOULDER" and type(opts.onTab) == "function" then
            Try(opts.onTab, -1)
            return true
        elseif button == "PADRSHOULDER" and type(opts.onTab) == "function" then
            Try(opts.onTab, 1)
            return true
        elseif button == "PADLTRIGGER" and type(opts.onPage) == "function" then
            Try(opts.onPage, -1)
            return true
        elseif button == "PADRTRIGGER" and type(opts.onPage) == "function" then
            Try(opts.onPage, 1)
            return true
        elseif auto and (button == "PADLTRIGGER" or button == "PADRTRIGGER") then
            local scroll = FindScroll(Root())
            if not scroll then return false end
            local delta = button == "PADRTRIGGER" and 1 or -1
            local wheel = ScriptOf(scroll, "OnMouseWheel")
            if wheel then
                pcall(wheel, scroll, -delta * 4)
            else
                local at, range = Call(scroll, "GetVerticalScroll") or 0, Call(scroll, "GetVerticalScrollRange") or 0
                Call(scroll, "SetVerticalScroll", math.max(0, math.min(range, at + delta * 120)))
            end
            return true
        end
        -- Handed over by the game's shortcut, its own window is still focused out of sight: the face buttons we do
        -- not use must not work it (the one bound to our secure button goes on, to press it).
        if entry.given and (button == "PAD3" or button == "PAD4") and not (bound and button == secureKey) then
            return true
        end
        return false
    end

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
            local ok, yes = Try(opts.canRepeat, GetVisibleItems()[focusIdx])
            repeats = ok and yes == true
        elseif not repeats and DPAD[button] and auto then
            repeats = Call(GetVisibleItems()[focusIdx], "GetObjectType") == "Slider"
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
        if not alive then return end
        focused, fresh = nil, true
        if type(opts.startIndex) == "function" then
            local ok, i = Try(opts.startIndex)
            if ok and type(i) == "number" then focusIdx = i end
        end
        Refresh()
    end

    if type(frame.HookScript) == "function" then
        pcall(frame.HookScript, frame, "OnShow", OnShow)
        pcall(frame.HookScript, frame, "OnHide", function()
            if not alive then return end
            StopRepeat()
            if holder == entry then holder = nil end
            BindSecure()
            WatchSecure()
            SafeSetPadEnabled(frame, false)
            HideRing()
        end)
        pcall(frame.HookScript, frame, "OnGamePadButtonDown", OnButton)
        pcall(frame.HookScript, frame, "OnGamePadButtonUp", function(_, button)
            if button == held then StopRepeat() end
        end)
    end

    entry.refresh = Refresh
    function entry.hasItems() return frame.padHosted ~= true and (#GetVisibleItems() > 0 or SecureButton() ~= nil) end
    if opts.beside then
        entry.popup = opts.hint ~= false
        if entry.popup and type(frame.HookScript) == "function" then
            pcall(frame.HookScript, frame, "OnShow", PopupChanged)
            pcall(frame.HookScript, frame, "OnHide", PopupChanged)
            PopupChanged()
        end
        besides[#besides + 1] = entry
        WatchViewHold()
    end

    local unsub = G.OnStyleChanged(Refresh)
    Refresh()

    return {
        Refresh = Refresh,
        HandleButton = HandleButton,
        SetIndex = function(i)
            focused = nil -- by number: the widget focused before does not pull it back
            focusIdx = i or 1
            fresh = focusIdx == 1
            ApplyFocus()
        end,
        GetIndex = function() return focusIdx end,
        ClearFocus = function()
            HideRing()
        end,
        Destroy = function()
            alive = false
            if holder == entry then holder = nil end
            BindSecure()
            WatchSecure()
            for i = #besides, 1, -1 do
                if besides[i] == entry then table.remove(besides, i) end
            end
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
