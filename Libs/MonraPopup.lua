-- The Monra addons' own question boxes. Never a StaticPopup: one shown from addon code taints the game's dialogs,
-- and what the game runs through them later (Esc, the gamepad's buttons, the action bar) is blocked and blamed on
-- the addon.
--
--   MonraPopup.Dialogs[key] = { text, button1, button2, hasEditBox, copy, maxLetters, editBoxWidth, OnShow, OnAccept,
--                               OnCancel, OnHide, EditBoxOnEnterPressed, EditBoxOnEscapePressed,
--                               EditBoxOnTextChanged, unprompted }
--   MonraPopup.Show(key, arg1, arg2, data) -> the box (.data, :GetEditBox()), or nil
--   MonraPopup.Hide(key)
--
-- The fields mean what they do in StaticPopupDialogs. unprompted: the box comes up by itself, so it takes neither
-- the keyboard nor the controller.
local Popup = { Dialogs = {} }
MonraPopup = Popup

-- from the middle of the screen down: the game's own dialogs stack from the top, and ours must not cover them
local WIDTH, TOP, GAP = 420, -40, 8
local boxes = {} -- key -> its frame

-- never raises into the caller: a mistake in one dialog must not take the box with it
local function run(fn, ...)
    if not fn then return end
    local ok, result = pcall(fn, ...)
    if not ok then
        if geterrorhandler then geterrorhandler()(result) end
        return
    end
    return result
end

-- the highest place no other box of ours takes
local function place(box)
    local taken = {}
    for _, other in pairs(boxes) do
        if other ~= box and other:IsShown() and other.top then
            taken[#taken + 1] = { other.top, other.top - (other:GetHeight() or 0) - GAP }
        end
    end
    table.sort(taken, function(a, b) return a[1] > b[1] end)
    local y, tall = TOP, (box:GetHeight() or 0) + GAP
    for _, span in ipairs(taken) do
        if y - tall >= span[1] then break end -- fits above this one
        y = math.min(y, span[2])
    end
    box.top = y
    box:ClearAllPoints()
    box:SetPoint("TOP", UIParent, "CENTER", 0, y)
end

local function inCombat() return InCombatLockdown and InCombatLockdown() and true or false end

-- Esc answers the box on top and nothing else: listed in UISpecialFrames it would close every window with it.
-- The keyboard is taken out of a fight only: which keys go on to the game cannot be changed during one.
local function listen(box)
    -- a box that came up by itself takes no keys at all: Esc stays the window's under it
    local on = not inCombat() and not box.unprompted
    if on then box:SetPropagateKeyboardInput(true) end
    box:EnableKeyboard(on)
end

local function build(key, info)
    local name = "MonraPopup_" .. key
    local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f.which = key
    f.shows = 0
    f:SetSize(WIDTH, 120)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        f:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
        f:SetBackdropBorderColor(1, 0.82, 0, 0.8)
    end
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOP", 0, -18)
    f.text:SetWidth(WIDTH - 40)
    f.text:SetWordWrap(true)

    local edit = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    edit.monraField = not info.copy -- the pad keyboard may fill it, unless it is a box to copy from
    edit:SetSize(info.editBoxWidth or 240, 20)
    edit:SetPoint("BOTTOM", 0, 48)
    edit:SetAutoFocus(false)
    edit:SetScript("OnEnterPressed", function(self)
        local def = Popup.Dialogs[key]
        if def.EditBoxOnEnterPressed then
            run(def.EditBoxOnEnterPressed, self, f.data)
        else
            f.button1:Click()
        end
    end)
    edit:SetScript("OnEscapePressed", function(self)
        local def = Popup.Dialogs[key]
        if def.EditBoxOnEscapePressed then run(def.EditBoxOnEscapePressed, self, f.data) else f:Hide() end
    end)
    edit:SetScript("OnTextChanged", function(self, userInput)
        run(Popup.Dialogs[key].EditBoxOnTextChanged, self, userInput)
    end)
    f.editBox, f.EditBox = edit, edit
    f.GetEditBox = function() return edit end

    f.button1 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.button1:SetSize(160, 24)
    f.button1:SetScript("OnClick", function()
        -- (true from OnAccept keeps the box up, as the game's does)
        -- (an answer that asks the next question under the same key leaves that one up)
        local asked = f.shows
        if not run(Popup.Dialogs[key].OnAccept, f, f.data) and f.shows == asked then f:Hide() end
    end)
    f.button2 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.button2:SetSize(160, 24)
    f.button2:SetScript("OnClick", function()
        local asked = f.shows
        run(Popup.Dialogs[key].OnCancel, f, f.data, "clicked")
        if f.shows == asked then f:Hide() end
    end)
    f.GetButton1 = function() return f.button1 end
    f.GetButton2 = function() return f.button2 end

    f:SetScript("OnHide", function() run(Popup.Dialogs[key].OnHide, f, f.data) end)
    f:Hide()
    f:SetScript("OnKeyDown", function(self, pressed)
        if inCombat() then return end
        self:SetPropagateKeyboardInput(pressed ~= "ESCAPE")
        if pressed ~= "ESCAPE" then return end
        -- as the game's dialogs do: Esc is the second button's answer
        local asked = self.shows
        run(Popup.Dialogs[key].OnCancel, self, self.data, "clicked")
        if self.shows == asked then self:Hide() end
    end)
    f.unprompted = info.unprompted and true or false
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then self:EnableKeyboard(false) else listen(self) end
    end)
    if MonraGamepad and MonraGamepad.AttachNav then
        pcall(function()
            f.gamepadNav = MonraGamepad.AttachNav(f, { auto = true, beside = info.unprompted or nil,
                question = not info.unprompted })
        end)
    end
    return f
end

function Popup.Show(key, arg1, arg2, data)
    local info = Popup.Dialogs[key]
    if not info then return nil end
    local f = boxes[key]
    if not f then
        f = build(key, info)
        boxes[key] = f
    elseif f:IsShown() then
        f:Hide()
    end
    f.data = data
    f.shows = (f.shows or 0) + 1
    local text = info.text or ""
    local ok, formatted = pcall(string.format, text, arg1, arg2)
    f.text:SetText(ok and formatted or text)
    f.button1:ClearAllPoints()
    f.button2:ClearAllPoints()
    f.button1:SetShown(info.button1 ~= nil)
    f.button2:SetShown(info.button2 ~= nil)
    f.button1:SetText(info.button1 or "")
    f.button2:SetText(info.button2 or "")
    if info.button1 and info.button2 then
        f.button1:SetPoint("BOTTOMLEFT", 30, 16)
        f.button2:SetPoint("BOTTOMRIGHT", -30, 16)
    else
        (info.button1 and f.button1 or f.button2):SetPoint("BOTTOM", 0, 16)
    end
    f.editBox:SetShown(info.hasEditBox and true or false)
    f.editBox:SetMaxLetters(info.maxLetters or 0)
    f.editBox:SetText("")
    local tall = f.text.GetStringHeight and tonumber(f.text:GetStringHeight()) or 0
    f:SetHeight(math.max(info.hasEditBox and 150 or 120, tall + (info.hasEditBox and 110 or 76)))
    place(f)
    listen(f)
    f:Show()
    if info.hasEditBox and not info.unprompted then f.editBox:SetFocus() end
    run(info.OnShow, f, data)
    return f
end

-- True while a question the player brought up is on screen: the pad's buttons are its.
function Popup.Asking()
    for key, box in pairs(boxes) do
        if box:IsShown() and not Popup.Dialogs[key].unprompted then return true end
    end
    return false
end

function Popup.Hide(key)
    local f = boxes[key]
    if f then f:Hide() end
end
