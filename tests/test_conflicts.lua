-- MonraConflicts against the real window data (MonraConflictCenter). Run by tests/test.lua.
local check = ...

local loaded = {}
C_AddOns = { IsAddOnLoaded = function(f) return loaded[f] == true end, GetAddOnMetadata = function() end }
CreateFrame, MonraConflictCenter, MonraBagSystemAPI, QuestTrackerProAPI = nil, nil, nil, nil
dofile("Libs/MonraConflictCenter.lua")
dofile("Libs/MonraConflicts.lua")
local center, E = MonraConflictCenter, MonraConflicts

local db, account, ours, theirs, shared = {}, {}, { autoSell = true }, {}, {}
local quiet = {}
local bags = E:New({
    folder = "MonraUIBags", title = "Bags", command = "/eb conflicts",
    store = function() return db end,
    accountStore = function() return account end,
    features = {
        ["vendor.autoSell"] = { label = "Sell", on = function() return ours.autoSell end,
            set = function(on) ours.autoSell = on end },
        ["bags.window"] = { label = "Bags", core = true },
    },
    rules = {
        { feature = "vendor.autoSell", addon = "ElvUI", name = "ElvUI",
            profile = function() return theirs end,
            on = function(p) return p.sell ~= false end,
            save = function(p) return p.sell end,
            off = function(p) p.sell = false end,
            restore = function(p, v) p.sell = v end },
        { feature = "vendor.autoSell", addon = "Leatrix_Plus", name = "Leatrix", manual = true },
        { id = "bagnon", feature = "bags.window", addon = "Bagnon", name = "Bagnon", whole = true },
        { id = "shared", feature = "vendor.autoSell", addon = "Scrap", account = true,
            profile = function() return shared end,
            on = function(p) return p.on end,
            save = function(p) return p.on end,
            off = function(p) p.on = false end,
            restore = function(p, v) p.on = v end },
    },
})
local elv = "vendor.autoSell@ElvUI"

check("nothing loaded", #bags:Rows(), 0)
loaded.ElvUI = true
local row = bags:Rows()[1]
check("asks", row and row.id, elv)
check("not asked yet", row.asked, false)
check("both run before the answer", bags:Yields("vendor.autoSell"), false)
check("nothing handled yet", #bags:Handled(), 0)
check("window sees one question", #(center:Collect()), 1)
bags:MarkAsked(elv)
check("marked", bags:Rows()[1].asked, true)

-- picking us turns theirs off and keeps the unset value; picking them gives exactly that back
bags:Choose(elv, "us")
check("theirs off", theirs.sell, false)
check("handled, ours", bags:Handled()[1].owner, "MonraUIBags")
check("ours runs", bags:Yields("vendor.autoSell"), false)
bags:Choose(elv, "them")
check("unset given back as unset", theirs.sell, nil)
check("our setting follows", ours.autoSell, false)
check("we yield", bags:Yields("vendor.autoSell"), true)
check("handled, theirs", bags:Handled()[1].off, "MonraUIBags")
theirs.sell = false
check("theirs switched off by hand: ours is back", bags:Yields("vendor.autoSell"), false)
theirs.sell = nil
check("ticking our box takes it back", bags:OurSettingOn("vendor.autoSell"), false)
check("theirs off again", theirs.sell, false)
check("our setting on", ours.autoSell, true)
bags:Choose(elv, nil)
check("ask again restores", theirs.sell, nil)
check("ask again forgets", bags:Rows()[1].asked, false)

-- their switch cannot be reached: still both, with a hint
loaded.ElvUI, loaded.Leatrix_Plus = false, true
bags:Choose("vendor.autoSell@Leatrix_Plus", "us")
check("manual: nothing handled", #bags:Handled(), 0)
check("manual hint", bags:Rows()[1].hint ~= nil, true)
loaded.Leatrix_Plus = false

-- a whole addon: the window gets the folder; a core feature asks for a reload
loaded.Bagnon = true
check("off folder", bags:Rows()[1].offFolder, "Bagnon")
check("core needs reload", bags:Choose("bagnon", "them"), true)
check("same pick again", bags:Choose("bagnon", "them"), false)
check("we yield the window", bags:Yields("bags.window"), true)
loaded.Bagnon = false
check("gone: ours is back", bags:Yields("bags.window"), false)

-- account-wide settings: the old value is kept account-wide and another character gives it back
loaded.Scrap, shared.on = true, true
bags:Choose("shared", "us")
check("kept account-wide", account.marks.shared.value, true)
db = {}
bags:Apply()
check("other character restores", shared.on, true)
check("mark dropped", account.marks.shared, nil)
loaded.Scrap = false

check("unknown id", bags:Choose("nope", "us"), false)
local ready = db
db = nil
check("no store: no rows", #bags:Rows(), 0)
check("no store: no yield", bags:Yields("vendor.autoSell"), false)
db = ready

-- siblings: the owner does it, the other steps aside and never touches the outside addon
local qdb, qtheirs = {}, { sell = true }
local quest = E:New({
    folder = "QuestTrackerPro", title = "Quest", store = function() return qdb end,
    features = { ["vendor.autoSell"] = { label = "Sell" }, ["quest.autoAccept"] = { label = "Accept" } },
    rules = {
        { feature = "vendor.autoSell", addon = "ElvUI", profile = function() return qtheirs end,
            on = function(p) return p.sell end, off = function(p) p.sell = false end,
            save = function(p) return p.sell end,
            restore = function(p, v) p.sell = v end },
        { id = "questie", feature = "quest.autoAccept", addon = "Questie", undecided = "yield" },
    },
})
local sells = true
MonraBagSystemAPI = { SellsJunk = function() return sells end }
loaded.QuestTrackerPro, loaded.MonraUIBags, loaded.ElvUI = true, true, true
check("sibling owns", quest:Yields("vendor.autoSell"), true)
check("no question about it", #quest:Rows(), 1)
check("automatic row", quest:Rows()[1].auto, true)
qdb.choices = { ["vendor.autoSell@ElvUI"] = "us" }
quest:Apply()
check("settled rule leaves theirs alone", qtheirs.sell, true)
check("told once", #quest:NewNotes(), 1)
check("not twice", #quest:NewNotes(), 0)
local handed = bags:Handled()[1]
check("owner reports the hand-over too", handed.off, "QuestTrackerPro")
check("owner is us", handed.owner, "MonraUIBags")
db.choices = { [elv] = "them" }
check("owner gave it away: reports who does it", bags:Handled()[1].owner, "ElvUI")
db.choices = {}
local _, _, auto = center:Collect()
check("one line for both reports", #auto, 1)
sells = false
check("owner's option off: back", quest:Yields("vendor.autoSell"), false)
quest:Apply()
check("our pick applies again", qtheirs.sell, false)

-- "yield" until answered
loaded.Questie = true
check("default yields", quest:Yields("quest.autoAccept"), true)
local found
for _, h in ipairs(quest:Handled()) do
    if h.feature == "quest.autoAccept" then found = h end
end
check("default is automatic", found and found.auto, true)
quest:Choose("questie", "us")
check("picked us", quest:Mine("quest.autoAccept"), true)
check("and we run", quest:Yields("quest.autoAccept"), false)
quest:Print(function(line) quiet[#quiet + 1] = line end)
check("list printed", #quiet > 0, true)
quest:Reset()
check("reset gives theirs back", qtheirs.sell, true)
check("reset forgets", quest:Mine("quest.autoAccept"), false)

-- a value an old version saved bare is given back; a failed restore keeps the mark
local raw = { sell = false }
qdb.choices, qtheirs = {}, raw
qdb.marks = nil
local marks = { ["vendor.autoSell@ElvUI"] = true }
quest.byId["vendor.autoSell@ElvUI"].marks = function() return marks end
quest:Apply()
check("bare mark given back", raw.sell, true)
check("bare mark dropped", next(marks), nil)
local elvRule = quest.byId["vendor.autoSell@ElvUI"]
local restore = elvRule.restore
elvRule.restore = function() error("boom") end
marks["vendor.autoSell@ElvUI"] = { monra = true, value = true }
quest:Apply()
check("failed restore keeps the mark", marks["vendor.autoSell@ElvUI"] ~= nil, true)
elvRule.restore = restore
quest:Apply()

-- a sibling takes the feature over: our pick lets their setting go
qdb.choices = { ["vendor.autoSell@ElvUI"] = "us" }
quest:Apply()
check("off for us", raw.sell, false)
sells = true
quest:Apply()
check("settled: given back", raw.sell, true)
sells = false

-- our copy off: a pick of us no longer holds theirs off; reset turns our setting on again
db = { choices = {} }
loaded.ElvUI, theirs.sell, ours.autoSell = true, true, true
bags:Choose(elv, "us")
ours.autoSell = false
bags:Apply()
check("ours off: theirs back", theirs.sell, true)
bags:Choose(elv, "them")
bags:Reset()
check("reset turns ours on", ours.autoSell, true)

-- a rule over a list of features asks like a rule over one: State still tells that theirs runs
do
    local saved, on = {}, true
    loaded.Questie = true
    local q = E:New({ folder = "Q", title = "Quests", store = function() return saved end,
        features = {
            ["quest.arrow"] = { label = "Arrow", on = function() return on end },
            ["quest.icons"] = { label = "Icons", on = function() return on end },
        },
        rules = { { id = "questie", feature = { "quest.arrow", "quest.icons" }, addon = "Questie",
            undecided = "yield" } } })
    local state, theirsRuns = q:State(q.byId.questie)
    check("list: asks", state, "ask")
    check("list: theirs runs", theirsRuns, true)
    check("list: both features handled", #q:Handled(), 2)
    q.byId.questie.undecided = nil
    check("list: named in the list", #q:Lines(), 1)
    on = false
    check("list: nothing of ours on, no question", q:State(q.byId.questie), nil)
    loaded.Questie = false
end

-- answers of an old version are moved once
local moved = 0
local old = { saved = {} }
local m = E:New({ folder = "X", title = "X", store = function() return old.saved end,
    migrate = function(store) moved = moved + 1 store.choices = { a = "us" } end })
m:Store()
m:Store()
check("migrated once", moved, 1)

-- MonraSuites: a whole interface's part is turned off and given back
dofile("Libs/MonraSuites.lua")
local eui = { private = { actionbar = { enable = true }, auras = { enable = true, disableBlizzard = true },
    general = { minimap = { enable = false } } }, db = { general = {}, unitframe = { units = {} } } }
ElvUI = { eui }
local bars = MonraSuites.Rule("ElvUI", "bars")
check("suite: ElvUI bars are on", (bars.profile() ~= nil and bars.on() == true) and true or false, true)
local saved = bars.save()
bars.off()
check("suite: bars off", (eui.private.actionbar.enable == false and bars.on() == false) and true or false, true)
bars.restore(nil, saved)
check("suite: bars given back", (eui.private.actionbar.enable == true) and true or false, true)
local hud = MonraSuites.Rule("ElvUI", "hud")
saved = hud.save()
hud.off()
check("suite: hud off", (eui.private.auras.disableBlizzard == false and hud.on() == false) and true or false, true)
hud.restore(nil, saved)
check("suite: hud given back as it was", (eui.private.general.minimap.enable == false and eui.private.auras.disableBlizzard == true) and true or false, true)
check("suite: no table, no question", (MonraSuites.Rule("ElvUI", "group").profile() == nil) and true or false, true)
check("suite: no such part", (MonraSuites.Rule("ElvUI", "tracker") == nil) and true or false, true)
ElvUI = nil

-- with the Gamepad interface nothing opens by itself: one chat line per question
local chat, opened, pad = {}, 0, true
local kept = { providers = center.providers, open = center.Open, pad = MonraGamepad, frame = DEFAULT_CHAT_FRAME }
DEFAULT_CHAT_FRAME = { AddMessage = function(_, line) chat[#chat + 1] = line end }
MonraGamepad = { IsGamepadStyle = function() return pad end }
local questions = { { id = "a", label = "A", them = "X" } }
center.providers, center.ready, center.frame, center.sessionStore = {}, true, nil, nil
center.Open = function() opened = opened + 1 end
center:Register({ folder = "Test", Rows = function() return questions end })
center:Recheck()
center:Recheck()
check("pad: a line in chat, once", opened .. "/" .. #chat, "0/1")
questions[2] = { id = "b", label = "B", them = "Y" }
center:Recheck()
check("pad: a new question is told", opened .. "/" .. #chat, "0/2")
pad = false
center:Recheck()
check("mouse: the window opens", opened, 1)
center.providers, center.Open, MonraGamepad, DEFAULT_CHAT_FRAME = kept.providers, kept.open, kept.pad, kept.frame

-- two addons of others doing one job are asked about too; one of them off ends the question
local kept, on = C_AddOns, { Plater = true, Platynator = true, PremadeGroupsFilter = true, LFGForever = true }
C_AddOns = { IsAddOnLoaded = function(folder) return on[folder] == true end }
local function pairIds()
    local ids = {}
    for _, p in ipairs(center.providers) do
        if p.folder == "~Modules" then
            for _, row in ipairs(p.Rows()) do ids[#ids + 1] = row.id end
        end
    end
    return table.concat(ids, " ")
end
check("pairs: between two others", pairIds(), "nameplates:Plater+Platynator")
on.EllesmereUINameplates = true
check("pairs: and each against the module", pairIds(),
    "nameplates:Plater nameplates:Platynator nameplates:Plater+Platynator")
on = { Auctionator = true, AuctionMaster = true }
check("pairs: auction addons", pairIds(), "auctions:Auctionator+AuctionMaster")
C_AddOns = kept

-- addons nobody listed: found by who took the game's frame, asked about, never twice
dofile("Libs/MonraDetect.lua")
local D = MonraDetect
check("detect: caller", D.Caller('[Interface/AddOns/MonraLibraries/Libs/MonraDetect.lua]:1: x\n[C]: ?\n'
    .. '[Interface/AddOns/SomeFrames/a.lua]:2: in main chunk'), "SomeFrames")
check("detect: the game's own", D.Caller("Interface/AddOns/Blizzard_EditMode/a.lua:2: x"), nil)
check("detect: our shared code", D.Caller("Interface/AddOns/MonraUI/Style.lua:2: x\n"
    .. "Interface/AddOns/MonraUIUnitFrames/UnitFrames.lua:3: y"), "MonraUIUnitFrames")
local owners = D.Owners
D.Owners = function() return { unitframes = { "MonraUIUnitFrames", "SomeFrames" }, buffs = { "Plater" } } end
kept = C_AddOns
C_AddOns = { IsAddOnLoaded = function() return true end }
local detected
for _, p in ipairs(center.providers) do
    if p.folder == "~Detected" then detected = p end
end
local rows = detected.Rows()
check("detect: asked about the unknown one", #rows == 1 and rows[1].offFolder .. " " .. rows[1].us, "SomeFrames Monra UI")
D.Owners, C_AddOns = owners, kept
