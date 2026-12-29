-- Run from the repository root: lua tests/test.lua [generated data file]
local failed = 0
local function check(name, got, want)
    if got ~= want then
        failed = failed + 1
        print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want)))
    end
end

local now, region, faction, rules = 1000000, 3, "Alliance", {}
time = function() return now end
GetCurrentRegion = function() return region end
UnitFactionGroup = function() return faction end
Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function(id) return rules[id] == true end }
SlashCmdList = {}

dofile("Libs/AHData.lua")
dofile("Core.lua")
local lib = MonraAHData

check("no data", lib.Price(123), nil)
lib.Load("us", now, { [111] = "1:1" })
lib.Load("eu", now - 10, { [111] = "123:500;123+12754:900;9+2+7:40", [114] = "123:700", [110] = "123:800" })
lib.Load("eu", now - 99, { [111] = "123:1" })
check("plain id", lib.Price(123), 500)
check("plain link", lib.Price("|Hitem:123::::::::20:::::|h[x]|h"), 500)
check("suffix", lib.Price("item:123::::::::20::::1:12754:"), 900)
check("unknown suffix", lib.Price("item:123::::::::20::::1:1:"), nil)
check("extra bonus on the link", lib.Price("item:123::::::::20::::2:5:12754:"), 900)
check("two bonuses any order", lib.Price("item:9::::::::20::::2:7:2:"), 40)
faction = "Horde"
check("horde", lib.Price(123), 700)
faction, rules = "Alliance", { [1] = true }
check("pvp house", lib.Price(123), 800)
rules = { [1] = true, [2] = true }
check("rp pvp house", lib.House(), 123)
rules = {}
region = 1
check("other region was not kept", lib.Price(1), nil)
region = 2
check("unsupported region", lib.Price(123), nil)
region = 3
now = now + 15 * 86400
check("too old", lib.Price(123), nil)
SlashCmdList.MONRALIBRARIES("")

-- the error window: only errors of our addons are kept, and the handler that was there still runs
do
    local passed, handler = 0, function() end
    geterrorhandler = function() return function() passed = passed + 1 end end
    seterrorhandler = function(fn) handler = fn end
    local shown = 0
    dofile("Libs/MonraErrors.lua")
    MonraErrors.Show = function() shown = shown + 1 end
    local say = print
    print = function() end
    handler("Interface/AddOns/MonraLibraries/Libs/Hub.lua:1: boom")
    handler("Interface/AddOns/MonraLibraries/Libs/Hub.lua:1: boom")
    handler("Interface/AddOns/Other/x.lua:1: not ours")
    handler("Interface/AddOns/WhoWonThat/src/a.lua:1: wwt")
    handler("Interface/AddOns/QuestTrackerPro_Nav_EK/a.lua:1: nav")
    handler("Interface/AddOns/MonraUIBags/a.lua:1: bags")
    print = say
    for _, word in ipairs({ "wwt", "nav", "bags" }) do
        check("our addon's error kept: " .. word, MonraErrors.Text():find(word, 1, true) ~= nil, true)
    end
    check("own error counted", MonraErrors.Text():find("[2x]", 1, true) ~= nil, true)
    check("another addon's error left out", MonraErrors.Text():find("not ours", 1, true), nil)
    check("window opened once per new error", shown, 4)
    check("the previous handler still runs", passed, 6)
    geterrorhandler, seterrorhandler = nil, nil
end

-- the hub: builds, opens an addon's settings, and adds its height to the Esc menu once per layout
do
    local function widget()
        local w = { shown = true, height = 0 }
        return setmetatable(w, { __index = function(_, key)
            if key == "SetScript" then return function(self, name, fn) rawset(self, "on" .. name, fn) end end
            if key == "Click" then return function(self) local fn = rawget(self, "onOnClick") if fn then fn(self) end end end
            if key == "CreateTexture" or key == "CreateFontString" or key == "CreateMaskTexture" then return widget end
            if key == "SetShown" then return function(self, v) self.shown = v end end
            if key == "Show" then return function(self) self.shown = true end end
            if key == "Hide" then return function(self) self.shown = false end end
            if key == "IsShown" then return function(self) return self.shown end end
            if key == "SetHeight" then return function(self, v) self.height = v end end
            if key == "GetHeight" then return function(self) return self.height end end
            if key == "GetStringWidth" or key == "GetVerticalScroll" or key == "GetFrameLevel" then return function() return 40 end end
            if key:match("^%u") then return function() end end
        end })
    end
    CreateFrame, UIParent, UISpecialFrames = widget, widget(), {}
    hooksecurefunc = function(t, name, post)
        local original = t[name]
        t[name] = function(...) original(...) post(...) end
    end
    local loaded = { WhoWonThat = true }
    C_AddOns = { DoesAddOnExist = function(f) return loaded[f] == true or f == "MonraUtilities" end, IsAddOnLoaded = function(f) return loaded[f] end, GetAddOnMetadata = function() return "1" end }
    MonraConflictCenter = { STYLE = { bg = { 0, 0, 0 }, panel = { 0, 0, 0 }, panelHi = { 0, 0, 0 },
        accent = { 0, 0, 0 }, text = { 0, 0, 0 }, dim = { 0, 0, 0 }, border = { 0, 0, 0 } } }
    GameMenuFrame = widget()
    GameMenuFrame.Layout = function(self) self.height = 300 end
    dofile("Libs/MonraGamepad.lua")
    MonraGamepad.IsGamepadStyle = function() return true end
    MonraGamepad.IsPadInterface = MonraGamepad.IsGamepadStyle
    dofile("Libs/MonraScale.lua")
for _, id in ipairs({ "monra", "dark", "midnight", "slate", "minimal", "classic", "rustic", "emerald", "black", "canvas" }) do dofile("Libs/Themes/" .. id .. ".lua") end
    dofile("Libs/MonraTheme.lua")
    dofile("Libs/HubSettings.lua")
    dofile("Libs/Hub.lua")
    -- HideUIPanel from an addon gets Exit Game blocked: the menu is hidden by the game's restricted code instead
    local panelHid, shownPanel, ref, hid
    HideUIPanel = function(f) panelHid = f end
    ShowUIPanel = function(f) shownPanel = f end
    SecureHandlerSetFrameRef = function(_, _, frame) ref = frame end
    SecureHandlerExecute = function() hid = ref end
    local made = CreateFrame
    local button
    CreateFrame = function(...)
        local f = made(...)
        if select(4, ...) == "MainMenuFrameButtonTemplate" then button = f end
        return f
    end
    MonraHub:AddMenuButton(GameMenuFrame)
    CreateFrame = made
    local combatState = InCombatLockdown
    InCombatLockdown = function() return false end
    local padStyle = MonraGamepad.IsGamepadStyle
    MonraGamepad.IsGamepadStyle = function() return false end
MonraGamepad.IsPadInterface = MonraGamepad.IsGamepadStyle
    button:Click()
    check("the menu button hides the game menu securely", hid, GameMenuFrame)
    check("not through HideUIPanel", panelHid, nil)
    check("and has the game free the menu's slot", shownPanel ~= nil, true)
    MonraGamepad.IsGamepadStyle = padStyle
MonraGamepad.IsPadInterface = padStyle
    hid = nil
    button:Click()
    check("with the gamepad UI the game's own close is used", panelHid, GameMenuFrame)
    check("and only that", hid, nil)
    InCombatLockdown = combatState
    MonraHub.frame.shown = false
    GameMenuFrame:Layout()
    GameMenuFrame:Layout()
    check("menu height", GameMenuFrame.height, 340)
    local inCombat = InCombatLockdown -- in a fight the protected menu keeps its size: blocked otherwise
    InCombatLockdown = function() return true end
    GameMenuFrame:Layout()
    check("menu untouched in combat", GameMenuFrame.height, 300)
    InCombatLockdown = inCombat
    GameMenuFrame:Layout()
    local asked
    SlashCmdList.WHOWONTHAT = function(arg) asked = arg end
    SlashCmdList.MONRALIBRARIES("hub")
    check("hub shown", MonraHub.frame.shown, true)
    local folders = {}
    for i, addon in ipairs(MonraHub.addons) do folders[addon.folder] = i end
    check("starts at the first addon there is", MonraHub.selected, folders.WhoWonThat)
    check("on its page, not its settings", MonraHub.view, "home")
    check("one emblem per addon, and the shared settings", #MonraHub.frame.tabs, #MonraHub.addons)
    MonraHub:Select(1)
    check("a missing public addon gets the store button", MonraHub.frame.store.shown, true)
    MonraHub:ShowLink(MonraHub.frame.store.addon)
    check("link", MonraHub.linkBox.url, "https://www.curseforge.com/wow/addons/qtp")
    check("no report button for a missing addon", MonraHub.frame.feedback.shown, false)
    MonraHub:Select(2)
    check("no store button on an installed one", MonraHub.frame.store.shown, false)
    check("report button on an installed one", MonraHub.frame.feedback.shown, true)
    MonraHub:FeedbackLink(MonraHub.addons[2])
    check("report link", MonraHub.linkBox.url, "https://github.com/Monratis/WhowonThat/issues/new")
    MonraHub:Select(folders.MonraUtilities)
    check("no report button for a private addon", MonraHub.frame.feedback.shown, false)
    MonraHub:Select(folders.MonraLibraries)
    check("the shared settings go straight to their lines", MonraHub.view, "settings")
    MonraHub:Select(2)
    MonraHub:OpenAddon(1)
    check("missing addon does nothing", MonraHub.frame.shown, true)
    MonraHub:OpenAddon(2)
    check("settings asked", asked, "options")
    check("hub closed", MonraHub.frame.shown, false)

    -- another frame with a secret size (comparing one is an error in the game): the button's action still runs
    local hidden = setmetatable({}, { __lt = function() error("compared a secret") end })
    local odd = widget()
    odd.GetWidth, odd.GetHeight = function() return hidden end, function() return hidden end
    UIParent.GetChildren = function() return odd end
    issecretvalue = function(v) return rawequal(v, hidden) end
    local ran = false
    check("secret sizes are skipped", (pcall(MonraHub.Run, MonraHub, function() ran = true end)), true)
    check("and the action runs", ran, true)
    UIParent.GetChildren, issecretvalue = nil, nil

    -- an addon that registers its settings gets them drawn, and they write its saved table
    local saved, told, canvas = { on = false, size = 3 }, 0, widget()
    MonraHub:Register("WhoWonThat", function(api)
        local S = api.Settings
        local main, layout = S.RegisterVerticalLayoutCategory("x")
        layout:AddInitializer(api.CreateSettingsListSectionHeaderInitializer("Head"))
        local on = S.RegisterAddOnSetting(main, "a", "on", saved, S.VarType.Boolean, "On", false)
        on:SetValueChangedCallback(function() told = told + 1 end)
        local parent = S.CreateCheckbox(main, on)
        local options = S.CreateSliderOptions(1, 9, 1)
        S.CreateSlider(main, S.RegisterAddOnSetting(main, "b", "size", saved, S.VarType.Number, "Size", 1), options)
            :SetParentInitializer(parent, function() return saved.on end)
        S.CreateDropdown(main, S.RegisterProxySetting(main, "c", S.VarType.String, "Pick", "a",
            function() return "a" end, function() end), function()
            local c = S.CreateControlTextContainer()
            c:Add("a", "A")
            return c:GetData()
        end)
        layout:AddInitializer(api.CreateSettingsButtonInitializer("B", "Go", function() end))
        S.RegisterCanvasLayoutSubcategory(main, canvas, "Canvas")
    end)
    MonraHub:Open()
    MonraHub:Select(2, "settings")
    local page = MonraHub.page
    check("rows drawn", #page.widgets, 5)
    check("child greyed", page.rows[3].applies(), false)
    local model = MonraHub:Model("WhoWonThat")
    page.rows[2].setting:SetValue(true)
    MonraHub:Refresh()
    check("saved", saved.on, true)
    check("told", told, 1)
    check("search", #MonraHub:Find("size"), 3) -- the addon's, the shared window size, and Edit UI ("resize")
    MonraHub.frame.results.buttons = {}
    MonraHub:ShowResults("si")
    check("the typed letters are coloured", MonraHub.frame.results.buttons[1].result.label, "Size")
    check("price age, short", MonraHub:PriceLine(true):find("Auction prices", 1, true), nil)
    MonraHub:SetInfo("WhoWonThat", function() return "Last loot", { { "Helm", "won", "87" } } end)
    MonraHub:Select(2)
    check("a card from the addon", MonraHub.frame.home.card.shown, true)
    check("a main switch needs its setting", MonraHub.frame.home.rows[1].shown, false)
    MonraHub:SetInfo("WhoWonThat", function() end)
    MonraHub:Select(2)
    check("nothing to say: no card", MonraHub.frame.home.card.shown, false)
    MonraHub:Jump(MonraHub:Find("size")[1])
    check("jumped", MonraHub.page, model.pages[1])
    MonraHub:ShowPage(2)
    check("canvas page", MonraHub.page, model.pages[2])
    MonraHub:OpenAddon(2)
    check("own window asked", asked, "book")
    MonraHub:Open()
    MonraHub:Select(2, "settings")
    MonraHub:ShowPage(1)
    saved.on = true
    MonraHub:ResetPage()
    check("page reset", saved.on, false)

    -- a module folds its rows and switches them together
    local db = { a = true, b = false, sub = true, marker = "star" }
    MonraHub:Register("WhoWonThat", function(api)
        local S = api.Settings
        local main, layout = S.RegisterVerticalLayoutCategory("x")
        layout:AddInitializer(api.CreateModuleInitializer("Mod", nil, "t.mod"))
        local function box(key, default)
            return S.CreateCheckbox(main, S.RegisterAddOnSetting(main, "T_" .. key, key, db, S.VarType.Boolean, key, default))
        end
        local a = box("a", true)
        box("b", false)
        box("sub", true):SetParentInitializer(a, function() return db.a end)
        local pick = S.CreateDropdown(main, S.RegisterAddOnSetting(main, "T_marker", "marker", db, S.VarType.String,
            "marker", "square"), function() return {} end)
        pick.offValue = "off"
    end)
    MonraHub:Select(2, "settings")
    local mod = MonraHub.page.rows[1]
    check("folded", MonraHub.page.widgets[2].shown, false)
    check("on count", table.concat({ mod:CountOn() }, "/"), "2/3")
    mod:SetOn(false)
    check("all off", db.a or db.b or db.marker ~= "off", false)
    check("a child is left alone", db.sub, true)
    mod:SetOn(true)
    check("restored", tostring(db.a) .. tostring(db.b) .. db.marker, "truefalsestar")
    MonraLibrariesDB.modules = nil
    db.a, db.marker = false, "off"
    mod:SetOn(true)
    check("nothing remembered: defaults", tostring(db.a) .. db.marker, "truesquare")
    check("search finds a folded row", #MonraHub:Find("marker"), 1)
    -- a row under a parent that does not apply itself: the jump stops above, without an error
    local rows = MonraHub.page.rows
    rows[4].applies = function() return false end
    rows[2].applies = function() return false end
    MonraHub:Refresh()
    check("jump to a hidden line is safe", pcall(MonraHub.Jump, MonraHub, { addon = 2, page = 1, row = 4 }), true)
    rows[4].applies, rows[2].applies = function() return db.a end, nil
    MonraHub:Refresh()
    -- a setting that needs a reload says so, whatever its kind
    rows[2].reload = true
    MonraHub.frame.reload:Hide()
    MonraHub.page.widgets[2].control:Click()
    check("a checkbox asks for a reload", MonraHub.frame.reload.shown, true)
    rows[2].reload = nil
    MonraHub.page.widgets[2].control:Click()
    MonraHub:Jump(MonraHub:Find("marker")[1])
    check("jumping to it unfolds", mod.open, true)
    do
        local nav = assert(MonraHub.frame.gamepadNav, "nav")
        db.a, db.b, db.marker = true, false, "star"
        mod.open = false
        MonraHub:Select(2, "settings")
        GameMenuFrame.shown = false
        check("on the page", MonraHub.frame.gamepadZone, "page")
        nav.HandleButton("PAD1")
        check("A unfolds", mod.open, true)
        nav.HandleButton("PADDLEFT")
        check("left switches off", tostring(db.a) .. db.marker, "falseoff")
        check("focus stays", nav.GetIndex(), 1)
        nav.HandleButton("PADDRIGHT")
        check("right switches back", tostring(db.a) .. db.marker, "truestar")
        nav.HandleButton("PADDDOWN")
        nav.HandleButton("PADDDOWN")
        nav.HandleButton("PAD2")
        check("B folds first", mod.open, false)
        check("and stands on the module", nav.GetIndex(), 1)
        check("still on the page", MonraHub.frame.gamepadZone, "page")
        nav.HandleButton("PAD2")
        check("then back to the addon's page", MonraHub.view .. MonraHub.frame.gamepadZone, "homehome")
        nav.HandleButton("PAD2")
        check("then to the emblems", MonraHub.frame.gamepadZone, "top")
        nav.HandleButton("PADDRIGHT")
        check("the D-pad walks the emblems", MonraHub.selected, 3)
        nav.HandleButton("PADDDOWN")
        check("down into the page", MonraHub.frame.gamepadZone, "home")
        nav.HandleButton("PADDUP")
        check("up to the emblems", MonraHub.frame.gamepadZone, "top")
    end
end

-- an addon's own scan: newer than the published data it wins, the rest comes from the published data, Auctionator is fed
do
    region, faction, rules = 3, "Alliance", {}
    now = 1000000
    GetRealmName = function() return "Realm" end
    local set = {}
    Auctionator = { Database = { SetPrice = function(_, key, price) set[key] = price end } }
    local frames = {}
    CreateFrame = function()
        local f = { SetScript = function(self, _, fn) self.fn = fn end }
        frames[#frames + 1] = f
        return f
    end
    check("rejects junk", lib.Submit("x", 1), false)
    check("submit", lib.Submit({ ["123"] = 450, ["77"] = 5, ["9+2+7"] = 41 }, now + 100), true)
    check("scan is newer", select(2, lib.Prices()), now + 100)
    check("scan price wins", lib.Price(123), 450)
    check("published fills the gaps", lib.Price("item:123::::::::20::::1:12754:"), 900)
    check("saved between sessions", MonraLibrariesDB.live["Realm-111"].prices["77"], 5)
    local all, _, from = lib.Prices()
    local count = 0
    for _ in pairs(all) do count = count + 1 end
    check("a walk sees every price", count, 4)
    check("says a scan is in it", from, "merged")
    check("an older scan is refused", lib.Submit({ ["123"] = 1 }, now + 50), false)
    check("and changes nothing", lib.Price(123), 450)
    frames[#frames].fn(frames[#frames])
    check("fed to Auctionator", set["123"] == 450 and set["77"] == 5, true)
    check("variants are not fed", set["9+2+7"], nil)
    check("older scan loses", (function() lib.Load("eu", now + 500, { [111] = "123:600" }) return lib.Price(123) end)(), 600)
    MonraLibrariesDB.feedAuctionator = false
    set = {}
    lib.Submit({ ["5"] = 1 }, now + 900)
    check("can be turned off", #frames == 1 or frames[#frames].fn == nil or next(set) == nil, true)
    check("numeric ids", lib.Submit({ [6] = 2 }, now + 901), true)
    check("are kept as keys", lib.Price(6), 2)
    lib.Submit({ ["6"] = 3 }, now + 400 * 86400)
    check("a scan from a wrong clock does not block", lib.Submit({ ["6"] = 4 }, now), true)
    now = now + 15 * 86400
    check("old scan is dropped", lib.Price(5), nil)

    -- a house's own snapshot time decides, not the time the file was fetched
    MonraLibrariesDB.live = nil
    lib.Load("eu", now, { [111] = "123:600", [114] = "123:700" }, { [111] = now - 3000, [114] = now - 15 * 86400 })
    check("the house's time is answered", select(2, lib.Prices()), now - 3000)
    lib.Submit({ ["123"] = 1 }, now - 3600)
    check("a scan before the snapshot loses", lib.Price(123), 600)
    lib.Submit({ ["123"] = 2 }, now - 1200)
    check("a scan after the snapshot wins", lib.Price(123), 2)
    faction = "Horde"
    check("an old house expires by its own time", lib.Price(123), nil)
    faction = "Alliance"
end

-- a generated data file parses and answers
if arg[1] then
    now = os.time()
    dofile(arg[1])
    for _, f in ipairs({ "Alliance", "Horde" }) do
        faction = f
        local prices = lib.Prices()
        local count = 0
        for _ in pairs(prices or {}) do count = count + 1 end
        check(f .. " real data", count > 1000, true)
        print(f, lib.House(), count)
    end
end

loadfile("tests/test_conflicts.lua")(check)

-- the conflict window: a login in combat still starts its checks; "ask again" with only ourFolder; the library's store
do
    local combat, timers, tickers, handler = true, {}, 0, nil
    InCombatLockdown = function() return combat end
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end,
        NewTicker = function() tickers = tickers + 1 return {} end }
    CreateFrame = function()
        return { RegisterEvent = function() end, SetScript = function(_, _, fn) handler = fn end }
    end
    MonraConflictCenter = nil
    dofile("Libs/MonraConflictCenter.lua")
    dofile("Core.lua")
    local center = MonraConflictCenter
    handler(nil, "PLAYER_LOGIN")
    timers[#timers]()
    combat = false
    handler(nil, "PLAYER_REGEN_ENABLED")
    check("ready after a login in combat", center.ready, true)
    check("with its ticker", tickers, 1)
    MonraLibrariesDB = nil
    check("the library lends a store", center:Store(), MonraLibrariesDB.center["?"])
    local calls = {}
    C_AddOns = { EnableAddOn = function(f) calls[#calls + 1] = "on " .. f end,
        DisableAddOn = function(f) calls[#calls + 1] = "off " .. f end }
    local row = { id = "x", ourFolder = "Ours" }
    center:Choose({ folder = "t" }, "x", "them", row)
    center:Choose({ folder = "t" }, "x", nil, row)
    check("ask again turns ours back on", table.concat(calls, ", "), "off Ours, on Ours")
end

check("no guide open", MonraGuideOpen(), false)
WhoWonThatSetup = { IsShown = function() return true end }
check("another addon's guide is open", MonraGuideOpen(), true)
WhoWonThatSetup = nil

print(failed == 0 and "All tests passed." or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
