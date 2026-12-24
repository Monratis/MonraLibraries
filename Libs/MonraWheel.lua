-- The Monra addons on the game's Start menu (Forever's radial, "GamepadRadial"), in the free places of its third page.
--
-- Off unless the player asks (/mlib wheel on, then a reload). The game has no API for this: the entries go into the
-- Start menu's own table. From the first visit to that page the menu's Lua runs as an addon's, and closing it writes
-- the controller's focus, so the client may block actions until a reload. Not verified in the game.
local PAGE = 3

local ENTRIES = {
    { folder = "MonraLibraries", label = "Monra Addons", open = function() MonraHub:Open() end },
    { folder = "WhoWonThat", label = "Loot book", slash = "WHOWONTHAT", arg = "book" },
    { folder = "QuestTrackerPro", label = "Quest Buddy", slash = "QUESTTRACKERPRO", arg = "up" },
    { folder = "PrivateFriendsList", label = "Friend list", slash = "PRIVATEFRIENDSLIST", arg = "" },
    { folder = "MonraUtilities", label = "Utilities", slash = "MONRAUTILITIES", arg = "" },
}

local Wheel = {}
MonraWheel = Wheel

local added = false

local function IconOf(folder)
    for _, addon in ipairs(MonraHub.addons) do
        if addon.folder == folder then return MonraHub:Icon(addon) end
    end
    return MonraHub:Icon(nil)
end

local function Opener(entry)
    if entry.open then return entry.open end
    local run = SlashCmdList and SlashCmdList[entry.slash]
    return run and function() run(entry.arg) end or nil
end

-- True when the entries went in.
function Wheel.Add()
    if added or not (MonraLibrariesDB and MonraLibrariesDB.wheel == true) then return false end
    local radial = _G.GamepadRadial
    local page = radial and radial.mainMenuPages and radial.mainMenuPages[PAGE]
    local bags = radial and radial.segmentOptions and radial.segmentOptions.bags
    -- the game's own segment behaviour: its entries carry it as their metatable
    local meta = bags and getmetatable(bags)
    local base = meta and meta.__index
    if not (page and page.buttons and type(base) == "table") then return false end
    local place = 1
    for _, entry in ipairs(ENTRIES) do
        local open = Opener(entry)
        if open then
            while place <= 8 and page.buttons[place] ~= nil do place = place + 1 end
            if place > 8 then break end
            local file = IconOf(entry.folder)
            page.buttons[place] = setmetatable({
                monra = entry.folder,
                label = entry.label,
                -- a function: a string would be read as the name of one of the game's atlases
                icon = function(texture) texture:SetTexture(file) end,
                action = function()
                    -- a frame later: the Start menu has closed and given the pad back
                    C_Timer.After(0, open)
                end,
            }, { __index = base })
            added = true
        end
    end
    return added
end

local starter = CreateFrame("Frame")
starter:RegisterEvent("PLAYER_LOGIN") -- every addon's slash command is there by now
starter:SetScript("OnEvent", Wheel.Add)
