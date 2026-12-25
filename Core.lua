-- Monra - Libraries: /mlib errors shows its Lua errors to copy, /mlib auctionator on|off (whether scans made by Monra addons are written to Auctionator), /mlib hub opens Monra Addons, /mlib wheel on|off puts the Monra addons on the controller's Start menu, /mlib says which auction house data is in use, /mlib <item link> what the item costs there.
local function money(copper)
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function say(text)
    print("|cff66ccffMonra - Libraries:|r " .. text)
end

-- The names of Bindings.xml in the game's key bindings.
BINDING_HEADER_MONRALIBRARIES = "Monra"
BINDING_NAME_MONRAGAMEPAD_PASS = "Controller: use Monra panels and pop-ups"
BINDING_NAME_MONRAKEYBOARD_TOGGLE = "On-screen chat keyboard"

SLASH_MONRALIBRARIES1 = "/mlib"
SlashCmdList.MONRALIBRARIES = function(message)
    if message == "hub" then return MonraHub:Toggle() end
    if message == "errors" then return MonraErrors.Show(true) end
    if message == "edit" then return MonraEditMode.Toggle() end
    local size = message and message:match("^size%s+(%S+)")
    if size then
        local percent = tonumber((size:gsub("%%", "")))
        if not percent and size ~= "reset" then return say("/mlib size 70-150, or /mlib size reset") end
        MonraScale.Set(percent and percent / 100)
        return say(("window size: %d%%"):format(MonraScale.Get() * 100 + 0.5))
    end
    local theme = message and message:match("^theme%s*(%S*)")
    if theme then
        if theme == "auto" or theme == "class" or theme == "own" then MonraTheme.SetAccent(theme == "own" and "theme" or theme)
        elseif MonraTheme.THEMES[theme] then MonraTheme.Set(theme)
        else return say("/mlib theme " .. table.concat(MonraTheme.ORDER, " | ") .. " | auto | class | own") end
        return say("theme: " .. MonraTheme.THEMES[MonraTheme.Get()].name)
    end
    if message == "screen" then
        local w, h
        if GetPhysicalScreenSize then w, h = GetPhysicalScreenSize() end
        return say(("screen %sx%s, UI %dx%d at scale %.2f, DPI scale %s, handheld %s, window size %d%%"):format(
            tostring(w), tostring(h), UIParent:GetWidth(), UIParent:GetHeight(), UIParent:GetScale(),
            tostring(GetScreenDPIScale and GetScreenDPIScale()),
            tostring(PlatformIsHandheld and PlatformIsHandheld()), MonraScale.Get() * 100 + 0.5))
    end
    if message == "pad" and MonraGamepad then
        if not MonraGamepad.PassPad() then say("no panel or pop-up of a Monra addon to take the pad to.") end
        return
    end
    if message == "gamepad" and MonraGamepad then
        local s = MonraGamepad.GetStatus()
        return say(("gamepad: style=%s, isGamepadStyle=%s, isGamepadEnabled=%s, hasMapped=%s, listeners=%d"):format(
            tostring(s.style),
            tostring(s.isGamepadStyle),
            tostring(s.isGamepadEnabled),
            tostring(s.hasMappedGamepad),
            s.listeners or 0
        ))
    end
    local wheel = message and message:match("^wheel%s+(%a+)")
    if wheel == "on" or wheel == "off" then
        MonraLibrariesDB = MonraLibrariesDB or {}
        MonraLibrariesDB.wheel = wheel == "on"
        return say("Monra entries on the controller's Start menu: " .. wheel .. ". /reload to apply.")
    end
    local toggle = message and message:match("^auctionator%s+(%a+)")
    if toggle == "on" or toggle == "off" then
        MonraLibrariesDB = MonraLibrariesDB or {}
        MonraLibrariesDB.feedAuctionator = toggle == "on"
        return say("scan prices " .. (toggle == "on" and "are" or "are no longer") .. " written to Auctionator's database.")
    end
    local prices, at, from = MonraAHData.Prices()
    if not prices then
        say("no auction data for your realm (house " .. tostring(MonraAHData.House()) .. "), or older than 14 days.")
        return
    end
    if message and message:find("item:") then
        local price = MonraAHData.Price(message)
        say(price and (message .. " " .. money(price)) or "no price for that item.")
        return
    end
    local count = 0
    for _ in pairs(prices) do count = count + 1 end
    local source = from == "scan" and "your own scan"
        or from == "merged" and "your own scan and Blizzard Entertainment" or "Blizzard Entertainment"
    say(("house %d, %d prices, %.1f hours old. Source: %s."):format(
        MonraAHData.House(), count, (time() - at) / 3600, source))
end

-- True while a Monra addon's setup guide is on screen: the others wait, so a new player sees one at a time.
local GUIDES = { "WhoWonThatSetup", "QuestTrackerProSetup", "MonraBagSetup" }
function MonraGuideOpen()
    for _, name in ipairs(GUIDES) do
        local window = _G[name]
        if window and window:IsShown() then return true end
    end
    return false
end

-- Where the conflict window keeps what it asked (per character), when no addon lends a table of its own.
if MonraConflictCenter and MonraConflictCenter.Register then
    MonraConflictCenter:Register({
        folder = "~Library",
        Rows = function() return {} end,
        Store = function()
            MonraLibrariesDB = MonraLibrariesDB or {}
            local db = MonraLibrariesDB
            db.center = db.center or {}
            local who = UnitGUID and UnitGUID("player") or "?"
            db.center[who] = db.center[who] or {}
            return db.center[who]
        end,
    })
end
