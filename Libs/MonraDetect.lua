-- Monra - Detect: which addons draw a part of the game's UI in its place, addons nobody listed included. To draw
-- its own, an addon has to take the game's frame away, and the code doing that says whose folder it is. Nothing is
-- scanned: a few calls on a few frames are watched while the UI is being built, then the watching stops.
if _G.MonraDetect then return end
local D = {}
_G.MonraDetect = D

local OPEN_FOR = 30 -- seconds after entering the world; later a hidden frame is a dialog or a cutscene at work

-- job (a label key of the conflict window): the game's frames an addon takes away to do it
D.JOBS = {
    { id = "unitframes", frames = { "PlayerFrame", "TargetFrame", "FocusFrame" } },
    { id = "raidframes", frames = { "PartyFrame", "CompactPartyFrame", "CompactRaidFrameContainer" } },
    { id = "actionbars", frames = { "MainActionBar", "MainMenuBar" } },
    { id = "buffs", frames = { "BuffFrame" } },
    { id = "minimap", frames = { "MinimapCluster" } },
    { id = "tracker", frames = { "ObjectiveTrackerFrame", "WatchFrame" } },
}
-- the bags have no one frame: whoever replaced the game's "open the bags" is who draws them
local BAG_CALLS = { "ToggleAllBags", "OpenAllBags" }

local found = {} -- job -> { folder = true }
local watched = {} -- frame -> job
local closed = false

-- The addon whose code made the call: the first Lua file on the stack that is not this one. nil for the game's own.
function D.Caller(stack)
    local first, second
    for line in tostring(stack or ""):gmatch("[^\n]+") do
        local folder = line:match("AddOns[/\\]([^/\\%]\"]+)")
        if folder and not line:find("MonraDetect", 1, true) then
            if folder:find("^Blizzard_") then break end
            if not first then
                first = folder
            elseif folder ~= first then
                second = folder
                break
            end
        end
    end
    -- our shared code hides a frame for the module that asked it to
    if (first == "MonraUI" or first == "MonraLibraries") and second and second:find("^MonraUI") then return second end
    return first
end

local function Note(job, folder)
    if not folder then return end
    found[job] = found[job] or {}
    found[job][folder] = true
end

local function Seen(frame)
    if closed or not watched[frame] or (InCombatLockdown and InCombatLockdown()) then return end
    Note(watched[frame], D.Caller(debugstack(2)))
end

local function Watch()
    for _, job in ipairs(D.JOBS) do
        for _, name in ipairs(job.frames) do
            local frame = _G[name]
            if type(frame) == "table" and not watched[frame] then
                watched[frame] = job.id
                for _, method in ipairs({ "SetParent", "UnregisterAllEvents" }) do
                    if type(frame[method]) == "function" then hooksecurefunc(frame, method, Seen) end
                end
            end
        end
    end
end

-- A new table: job -> the folders that took its frames, sorted.
function D.Owners()
    local bags = {}
    if issecurevariable then
        for _, name in ipairs(BAG_CALLS) do
            local secure, folder = issecurevariable(name)
            if not secure and folder and folder ~= "" then bags[folder] = true end
        end
    end
    local out = {}
    local function add(job, set)
        local list = {}
        for folder in pairs(set) do list[#list + 1] = folder end
        table.sort(list)
        if #list > 0 then out[job] = list end
    end
    for job, set in pairs(found) do add(job, set) end
    add("bags", bags)
    return out
end

if hooksecurefunc and CreateFrame then
    Watch()
    if RegisterStateDriver then
        hooksecurefunc("RegisterStateDriver", function(frame, state, value)
            if state == "visibility" and value == "hide" then Seen(frame) end
        end)
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED") -- (frames the game builds late)
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", function(self, event)
        if event == "ADDON_LOADED" then return Watch() end
        self:UnregisterAllEvents()
        Watch()
        if C_Timer then C_Timer.After(OPEN_FOR, function() closed = true end) end
    end)
end
