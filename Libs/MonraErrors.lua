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
    if type(UISpecialFrames) == "table" then
        local found = false
        for _, name in ipairs(UISpecialFrames) do
            if name == "MonraLibrariesErrors" then found = true break end
        end
        if not found then tinsert(UISpecialFrames, "MonraLibrariesErrors") end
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
