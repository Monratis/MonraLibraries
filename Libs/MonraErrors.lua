-- Lua errors and blocked actions of all the Monra addons, in a window with the text selected for Ctrl+C (/mlib errors).
-- Loaded first, so errors raised while the other files load are caught too. No StaticPopup: see Hub.lua.
local ADDON = "MonraLibraries"
local TITLE = "Monra addons - Lua errors"
-- ours besides the Monra* folders; their modules (QuestTrackerPro_Nav_EK) count too
local OTHERS = { QuestTrackerPro = true, WhoWonThat = true, PrivateFriendsList = true }
local errors, byKey = {}, {}
local win
-- every frame of a stack: with its default counts debugstack leaves the middle out ("...")
local FRAMES = 1000

MonraErrors = {}

-- Two worlds: WoW Forever is the Midnight client (project CAMELOT, build 16xxx).
local function IsForever()
    local build = GetBuildInfo and select(4, GetBuildInfo())
    build = tonumber(build) or 0
    return (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT) or (build >= 16000 and build < 17000)
end

-- Esc closes a window. Elsewhere through UISpecialFrames; on WoW Forever with a handler of its own, because
-- Forever's protected Group Finder starts from the same UISpecialFrames close stack, and an addon frame there taints
-- it (C_LFGList.Search stops working). One stack for every Monra window on Forever: only the top window takes the
-- keyboard, so one Esc closes just that one and with none shown the keys stay the game's.
local escapeFrames, escapeShown = {}, {}
local escapeClosing, escapeCombat

local function inCombat()
    return InCombatLockdown and InCombatLockdown() and true or false
end

local function forgetEscape(frame)
    for i = #escapeShown, 1, -1 do
        if escapeShown[i] == frame then table.remove(escapeShown, i) end
    end
end

local function rememberEscape(frame)
    forgetEscape(frame)
    escapeShown[#escapeShown + 1] = frame
end

local function topEscape()
    for i = #escapeShown, 1, -1 do
        if not escapeShown[i]:IsShown() then table.remove(escapeShown, i) end
    end
    -- a window shown without the hook running (a test double) still joins the stack
    for _, frame in ipairs(escapeFrames) do
        if frame:IsShown() then
            local known = false
            for _, other in ipairs(escapeShown) do
                if other == frame then known = true break end
            end
            if not known then escapeShown[#escapeShown + 1] = frame end
        end
    end
    return escapeShown[#escapeShown]
end

local function syncEscape()
    local top = topEscape()
    local free = not inCombat()
    for _, frame in ipairs(escapeFrames) do
        local on = free and frame == top
        if free then frame:SetPropagateKeyboardInput(true) end
        frame:EnableKeyboard(on)
    end
end

local function watchEscapeCombat()
    if escapeCombat or type(CreateFrame) ~= "function" then return end
    local frame = CreateFrame("Frame")
    if not (frame and frame.RegisterEvent and frame.SetScript) then return end
    escapeCombat = frame
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            for _, window in ipairs(escapeFrames) do window:EnableKeyboard(false) end
        else
            syncEscape()
        end
    end)
end

local function CloseOnEscape(frame, name)
    name = name or (frame.GetName and frame:GetName())
    if not IsForever() then
        if type(UISpecialFrames) == "table" and name then
            local found = false
            for _, other in ipairs(UISpecialFrames) do
                if other == name then found = true break end
            end
            if not found then table.insert(UISpecialFrames, name) end
        end
        return
    end
    if not (frame.EnableKeyboard and frame.SetPropagateKeyboardInput) then return end
    for _, other in ipairs(escapeFrames) do
        if other == frame then return end
    end
    escapeFrames[#escapeFrames + 1] = frame
    watchEscapeCombat()
    -- hooks, so the window's own OnShow and OnKeyDown handling stays
    frame:HookScript("OnShow", function(self)
        rememberEscape(self)
        syncEscape()
    end)
    frame:HookScript("OnHide", function(self)
        forgetEscape(self)
        if escapeClosing then
            if not inCombat() then self:EnableKeyboard(false) end
        else
            syncEscape()
        end
    end)
    frame:HookScript("OnKeyDown", function(self, key)
        if inCombat() then return end
        if key ~= "ESCAPE" then
            if topEscape() == self then self:SetPropagateKeyboardInput(true) end
            return
        end
        if not self:IsShown() or topEscape() ~= self then
            self:SetPropagateKeyboardInput(true)
            return
        end
        self:SetPropagateKeyboardInput(false)
        escapeClosing = true
        self:Hide()
        escapeClosing = false
        forgetEscape(self)
        self:EnableKeyboard(false)
        if C_Timer and C_Timer.After then
            C_Timer.After(0, syncEscape)
        else
            syncEscape()
        end
    end)
    if frame:IsShown() then rememberEscape(frame) end
    syncEscape()
end

MonraErrors.CloseOnEscape = CloseOnEscape
MonraErrors.IsForever = IsForever

-- a text the game keeps secret can be neither searched nor compared
local function open_(value, instead)
    if issecretvalue and issecretvalue(value) then return instead end
    return tostring(value)
end

local function ours(folder)
    folder = tostring(folder)
    return folder:find("^Monra") ~= nil or OTHERS[folder:match("^[^_]+")] == true
end

-- the addon a message or stack line points into: ours if any does, else nil and whether another's was named
local function addonIn(text)
    local named = false
    for folder in text:gmatch("AddOns[/\\]([^/\\:]+)") do
        if ours(folder) then return folder end
        named = true
    end
    return nil, named
end

function MonraErrors.Text()
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = meta and meta(ADDON, "Version") or "?"
    local build, toc = "?", "?"
    if GetBuildInfo then
        local _, b, _, t = GetBuildInfo()
        build, toc = b, t
    end
    local out = { ("Monra - Libraries %s - client %s (%s)"):format(tostring(version), tostring(build), tostring(toc)) }
    for _, e in ipairs(errors) do
        out[#out + 1] = ""
        out[#out + 1] = ("[%dx] %s"):format(e.count, e.msg)
        if e.stack ~= "" then out[#out + 1] = e.stack end
    end
    if #errors == 0 then out[#out + 1] = "\nNo errors." end
    return table.concat(out, "\n")
end

local function refresh()
    win.text = MonraErrors.Text()
    win.edit:SetText(win.text)
end

local function makeWindow()
    local w = CreateFrame("Frame", "MonraLibrariesErrors", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    w:SetSize(560, 320)
    w:SetPoint("CENTER")
    w:SetFrameStrata("DIALOG")
    w:SetClampedToScreen(true)
    w:SetMovable(true)
    w:EnableMouse(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", w.StopMovingOrSizing)
    if MonraScale then MonraScale.Register(w, { fit = true }) end
    if w.SetBackdrop then
        w:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        w:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
        w:SetBackdropBorderColor(0.85, 0.3, 0.3, 1)
    end
    local title = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -9)
    title:SetText(TITLE)
    local hint = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", title, "RIGHT", 10, 0)
    hint:SetText("Ctrl+A, then Ctrl+C to copy")
    local close = CreateFrame("Button", nil, w)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -4, -4)
    local cross = close:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    cross:SetPoint("CENTER")
    cross:SetText("\195\151")
    close:SetScript("OnClick", function() w:Hide() end)
    local clear = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
    clear:SetSize(80, 22)
    clear:SetPoint("BOTTOMRIGHT", -10, 8)
    clear:SetText("Clear")
    local scroll = CreateFrame("ScrollFrame", nil, w, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -30)
    scroll:SetPoint("BOTTOMRIGHT", -30, 36)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetMaxLetters(0) -- no limit: a report is copied whole
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(510)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() w:Hide() end)
    -- read only: typing puts the report back (selecting and copying still work)
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput then self:SetText(w.text or "") end
    end)
    scroll:SetScrollChild(edit)
    w.edit = edit
    clear:SetScript("OnClick", function()
        errors, byKey = {}, {}
        refresh()
    end)
    w:Hide()
    CloseOnEscape(w, "MonraLibrariesErrors")
    win = w -- only once fully built, so a failure part-way tries again next time
end

-- focus: asked for by the player. A window that opens by itself must not take the keyboard from the game.
local function show(focus)
    if not win then pcall(makeWindow) end
    if not win then return end
    refresh()
    win:Show()
    if focus then
        win.edit:SetFocus()
        win.edit:HighlightText()
    end
end

-- never raises: an error of the error window would only call it again
function MonraErrors.Show(focus)
    local ok, err = pcall(show, focus)
    if not ok then print("|cffff5050Monra:|r the error window failed: " .. open_(err, "<secret>")) end
end

-- in a fight nothing pops up: the window waits for its end
local waiting
local function showDeferred()
    if InCombatLockdown and InCombatLockdown() then
        waiting = true
    else
        MonraErrors.Show()
    end
end
local function open(defer)
    if InCombatLockdown and InCombatLockdown() then
        waiting = true
    elseif defer and C_Timer and C_Timer.After then
        C_Timer.After(0, showDeferred)
    else
        MonraErrors.Show()
    end
end

local drawn = 0 -- when a repeat last redrew the window

-- one entry per message (repeats are counted); the window opens on each new one
local function report(msg, stack, defer)
    msg = open_(msg, "<secret message>")
    stack = stack and open_(stack, "") or ""
    local key = msg .. "\n" .. stack -- the same message from another place keeps its own stack
    local e = byKey[key]
    if e then
        e.count = e.count + 1
        -- not under the fingers of a player who is copying, and at most once a second: an error in an OnUpdate
        -- comes every frame, and the whole report is drawn again each time
        local now = GetTime and GetTime() or 0
        if win and win:IsShown() and not win.edit:HasFocus() and now - drawn >= 1 then
            drawn = now
            refresh()
        end
        return
    end
    if #errors >= 100 then return end
    e = { msg = msg, stack = stack, count = 1 }
    byKey[key] = e
    errors[#errors + 1] = e
    print("|cffff5050Monra: Lua error|r " .. msg .. "  |cff8f949e(/mlib errors)|r")
    open(defer)
end

-- never raises: it runs inside the error handler
function MonraErrors.Report(msg, stack, defer)
    pcall(report, msg, stack, defer)
end

-- chained in front of the handler that was there, which still runs. It sees every error in the game, so one that
-- names another addon's file is skipped at once and the stack of the rest is read at most 5 times a second.
if geterrorhandler and seterrorhandler then
    local previous = geterrorhandler()
    local budget, budgetAt = 0, -1
    local function handleError(msg)
        local text = open_(msg, "<secret message>")
        local folder, named = addonIn(text)
        if folder then
            MonraErrors.Report(text, debugstack and debugstack(4, FRAMES, 0), true)
            return
        end
        if named or not debugstack then return end
        local now = GetTime and GetTime() or 0
        if now - budgetAt >= 1 then budget, budgetAt = 5, now end
        if budget <= 0 then return end
        budget = budget - 1
        local stack = open_(debugstack(4, FRAMES, 0) or "", "")
        if addonIn(stack) then MonraErrors.Report(text, stack, true) end
    end
    seterrorhandler(function(msg, ...)
        pcall(handleError, msg)
        if previous then return previous(msg, ...) end
    end)
end

-- "<addon> has been blocked from an action": the game's popup does not name the action, this does
if CreateFrame then
    local events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_ACTION_BLOCKED")
    events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(_, event, addon, action)
        if event == "PLAYER_REGEN_ENABLED" then
            if waiting then
                waiting = nil
                MonraErrors.Show()
            end
        elseif not (issecretvalue and issecretvalue(addon)) and ours(addon) then
            local act = (issecretvalue and issecretvalue(action)) and "<secret>" or tostring(action)
            MonraErrors.Report(event .. " (" .. tostring(addon) .. "): " .. act, debugstack and debugstack(2, FRAMES, 0),
                true) -- a frame later: this runs inside the blocked call
        end
    end)
end
