-- The shared window size of the Monra addons, and windows that always fit the screen.
--   actual scale = the window's own scale x the shared size, never past what fits (opts.fit)
-- Saved positions stay in the units of the window's OWN scale, so what is saved today keeps its meaning:
--   save: x, y = MonraScale.ToSaved(frame, x, y)     place: x, y = MonraScale.FromSaved(frame, x, y)
--
-- MonraScale.Register(frame, opts) after the frame's own SetScript calls; opts (all optional):
--   own()        the window's own scale (1)
--   fit          shrink to the screen; reserve = height in UI units kept free above and below the window
--   place()      puts the saved position back after the scale changed
--   after(scale) redraw, re-snap borders
--   apply(scale) the addon sets the scale itself
local S = MonraScale or {}
MonraScale = S
S.PROTOCOL = 1
S.MIN, S.MAX, S.STEP = 0.7, 1.5, 0.05

local frames = S.frames or setmetatable({}, { __mode = "k" }) -- frame -> { opts, factor }
S.frames = frames
local order = S.order or {} -- weak-valued { frame } wrappers so frames can be collected
S.order = order
local listeners = S.listeners or {}
S.listeners = listeners
local hooked = S.hooked or setmetatable({}, { __mode = "k" }) -- frame -> { show, size }
S.hooked = hooked

local function clamp(value)
    value = tonumber(value) or 1
    value = math.floor(value / S.STEP + 0.5) * S.STEP
    return math.max(S.MIN, math.min(S.MAX, value))
end

function S.Get()
    local db = MonraLibrariesDB
    return db and db.windowScale and clamp(db.windowScale) or 1
end

local function inCombat()
    return InCombatLockdown and InCombatLockdown() and true or false
end

-- The scale for a window of this size (in its own units).
function S.Factor(own, width, height, reserve)
    local scale = (own or 1) * S.Get()
    local screenW, screenH = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    screenH = screenH - (reserve or 0)
    if width and width > 0 and screenW > 0 then scale = math.min(scale, screenW / width) end
    if height and height > 0 and screenH > 0 then scale = math.min(scale, screenH / height) end
    return scale
end

-- The screen's size in the units of a frame that stands on UIParent.
function S.Screen(frame)
    local scale = frame and frame:GetScale() or 1
    return (UIParent:GetWidth() or 0) / scale, (UIParent:GetHeight() or 0) / scale
end

local function applyNow(frame, entry)
    local opts = entry.opts
    if inCombat() and (opts.hasProtectedChildren or (frame.IsProtected and frame:IsProtected())) then
        S.pending = true
        return
    end
    local own = tonumber(opts.own and opts.own()) or 1
    if own <= 0 then own = 1 end -- (a broken saved value: no window can be shown at it)
    local scale
    if opts.fit then
        scale = S.Factor(own, frame:GetWidth(), frame:GetHeight(), opts.reserve)
    else
        scale = own * S.Get()
    end
    local changed = math.abs((frame:GetScale() or 1) - scale) > 0.0001
    entry.factor = scale / own
    if opts.apply then
        opts.apply(scale)
        return
    end
    if not changed then return end
    frame:SetScale(scale)
    if opts.place then opts.place() end
    if opts.after then opts.after(scale) end
end

-- one addon's error must not stop the others, nor the window that is just being built or shown
local function safely(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and geterrorhandler then geterrorhandler()(err) end
end

local DEEPEST = 4 -- after() may resize the window, which comes back here: enough to settle, never without end
local function apply(frame)
    local entry = frames[frame]
    if not entry or (entry.depth or 0) >= DEEPEST then return end
    entry.depth = (entry.depth or 0) + 1
    safely(applyNow, frame, entry)
    entry.depth = entry.depth - 1
end

function S.Update(frame)
    if frame then return apply(frame) end
    S.pending = inCombat()
    for i = #order, 1, -1 do
        local ref = order[i]
        local f = type(ref) == "table" and ref[1] or ref
        if not f or not frames[f] then
            table.remove(order, i)
        end
    end
    -- (over copies: a callback may register or remove one)
    local all, told = {}, {}
    for i, ref in ipairs(order) do all[i] = type(ref) == "table" and ref[1] or ref end
    for i, fn in ipairs(listeners) do told[i] = fn end
    for _, f in pairs(all) do apply(f) end
    for _, fn in ipairs(told) do safely(fn, S.Get()) end
end

function S.Unregister(frame)
    frames[frame] = nil
    for i = #order, 1, -1 do
        local ref = order[i]
        local f = type(ref) == "table" and ref[1] or ref
        if not f or f == frame then table.remove(order, i) end
    end
end

function S.Register(frame, opts)
    opts = opts or {}
    if not frames[frame] then
        order[#order + 1] = setmetatable({ frame }, { __mode = "v" })
    end
    frames[frame] = { opts = opts, factor = 1 }
    if frame.HookScript then
        local h = hooked[frame]
        if not h then
            h = {}
            hooked[frame] = h
        end
        local needShow = not h.show
        local needSize = opts.fit and not h.size
        if needShow or needSize then
            if needShow then h.show = true end
            if needSize then h.size = true end
            -- hooked a moment later: a SetScript further down the caller would drop the hook
            local function hook()
                if needShow then
                    frame:HookScript("OnShow", function() apply(frame) end)
                end
                if needSize then
                    frame:HookScript("OnSizeChanged", function()
                        if not frame._resizing then apply(frame) end
                    end)
                end
            end
            if C_Timer and C_Timer.After then C_Timer.After(0, hook) else hook() end
        end
    end
    apply(frame)
end

-- How far the window's scale is from its own one (1 = as before this setting).
function S.FactorOf(frame)
    local entry = frames[frame]
    return entry and entry.factor or 1
end

function S.ToSaved(frame, x, y)
    local k = S.FactorOf(frame)
    return x and x * k, y and y * k
end

function S.FromSaved(frame, x, y)
    local k = S.FactorOf(frame)
    return x and x / k, y and y / k
end

-- n screen-independent units rounded to whole pixels, never under one: thin borders stay visible.
function S.Pixel(frame, n)
    if PixelUtil and PixelUtil.GetNearestPixelSize and frame and frame.GetEffectiveScale then
        return PixelUtil.GetNearestPixelSize(n, frame:GetEffectiveScale(), 1)
    end
    return n
end

-- fn(shared) runs after every update; returns a function that removes it.
function S.OnChanged(fn)
    listeners[#listeners + 1] = fn
    return function()
        for i, other in ipairs(listeners) do
            if other == fn then table.remove(listeners, i) return end
        end
    end
end

function S.Set(value)
    MonraLibrariesDB = MonraLibrariesDB or {}
    MonraLibrariesDB.windowScale = value and clamp(value) or nil
    S.Update()
end

-- The screen or the UI scale changed; several of these arrive together while the game window is dragged.
local queued
local function schedule()
    if queued then return end
    if not (C_Timer and C_Timer.After) then return S.Update() end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        S.Update()
    end)
end

if CreateFrame and not S.watcher then
    local watcher = CreateFrame("Frame")
    S.watcher = watcher
    for _, event in ipairs({ "PLAYER_LOGIN", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "PLAYER_REGEN_ENABLED" }) do
        watcher:RegisterEvent(event)
    end
    watcher:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" and not S.pending then return end
        schedule()
    end)
    -- other addons set UIParent's scale without an event: a frame as big as UIParent sees it
    if UIParent then
        local probe = CreateFrame("Frame", nil, UIParent)
        probe:SetAllPoints(UIParent)
        probe:SetScript("OnSizeChanged", schedule)
    end
end
