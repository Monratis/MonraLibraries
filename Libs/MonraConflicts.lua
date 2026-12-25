-- MonraConflicts: the engine behind "no feature runs twice". The window that asks the player is
-- MonraConflictCenter; this file decides, turns other addons' copies off and gives their old values back.
--
-- An addon registers what it can do and whom it may collide with:
--   local conflicts = MonraConflicts:New({
--       folder = "MonraUIBags", title = "Monra UI", command = "/eb conflicts",
--       store = function() return db.conflicts end,               -- per character; nil while not loaded yet
--       accountStore = function() return accountDB.conflicts end, -- for settings all characters share
--       features = { ["vendor.autoSell"] = {
--           label = "Auto-sell junk",        -- string or function
--           on = function() return ... end,  -- is our copy switched on
--           set = function(on) ... end,      -- optional: our setting follows the player's pick
--           core = false,                    -- optional: a new pick needs a reload
--       } },
--       rules = { {
--           id = "autoSell_elvui",           -- optional, else "<feature>@<addon>"
--           feature = "vendor.autoSell",     -- or a list, when one switch of theirs covers several of ours
--           addon = "ElvUI", name = "ElvUI",
--           profile = function() return t end, -- their settings; nil = not there. Default: an empty table
--           on = function(p) return true end,  -- do they do it now; nil or missing = yes
--           save = function(p) return value end, off = function(p) end, restore = function(p, value) end,
--           marks = function(p, create) return t end, -- optional: keep the old value elsewhere (their profile)
--           tidy = function(p) end,          -- optional: after a value was given back
--           perCharacter = true,             -- their setting is this character's own (else: account-wide)
--           hint = function(state) end,      -- optional: an extra line on the window's row
--           undecided = "both",              -- before the player answers: "both" (default) or "yield"
--           whole = true,                    -- their whole addon does this job: the window turns it off
--           enforce = function(us) end,      -- instead of off/restore, when their side has no setting
--           ownSide = true,                  -- "us" is handled by our own code
--           manual = true,                   -- their switch cannot be reached from here
--           needs = function() return true end, reload = true, refresh = function() end,
--           onPick = function(choice) end,
--       } },
--       turnOnTheirs = false,                -- picking them switches their side on if it is off
--       strings = { ... },                   -- optional translations of TEXT below
--       migrate = function(store, account) end, -- once: move answers saved by the addon's old code
--       notes = function() return { ... } end,  -- optional: more lines for the login chat message
--       beforeChoose = function(id, choice) end, onChoose = function(id, choice) end, -- the window picks too
--   })
--   conflicts:Yields("vendor.autoSell")  -- should our copy stay quiet now?
--   conflicts:Handled()                  -- for GetHandledConflicts()
-- The choices are "us", "them" or nil. The store keeps choices, asked, told, marks and center; the account store
-- keeps marks. An old value is saved as { monra = true, value = v }; a bare value is one an addon saved itself.

local E = {}
MonraConflicts = E
E.PROTOCOL = 1
E.providers = {}

local function apiCall(global, fn)
    local api = _G[global]
    if type(api) ~= "table" or type(api[fn]) ~= "function" then return nil end
    local ok, value = pcall(api[fn])
    if ok then return value end
end

-- Between Monratis' own addons nothing is asked: the owner does it while `active()` is true, the others step aside.
-- A new overlap goes here before it is coded.
E.OWNERS = {
    { feature = "vendor.autoSell", owner = "MonraUIBags", others = { "QuestTrackerPro" },
        active = function() return apiCall("MonraBagSystemAPI", "SellsJunk") == true end },
    { feature = "vendor.autoRepair", owner = "MonraUIBags", others = { "QuestTrackerPro" },
        active = function() return apiCall("MonraBagSystemAPI", "Repairs") == true end },
    { feature = "tooltip.bankCount", owner = "MonraUIBags", others = { "WhoWonThat" },
        active = function() return apiCall("MonraBagSystemAPI", "ShowsBankCountTooltip") == true end },
    { feature = "bank.snapshot", owner = "MonraUIBags", others = { "QuestTrackerPro" },
        active = function() return type(apiCall("MonraBagSystemAPI", "GetBankCounts")) == "table" end },
    { feature = "tooltip.partyQuestProgress", owner = "QuestTrackerPro", others = { "WhoWonThat" },
        active = function() return type(_G.QuestTrackerProAPI) == "table" end },
    { feature = "tooltip.questItemNeed", owner = "QuestTrackerPro", others = { "WhoWonThat" },
        active = function() return type(_G.QuestTrackerProAPI) == "table" end },
}

E.NAMES = {
    MonraUIBags = "Monra UI Bags", QuestTrackerPro = "Monra - Quest Buddy", WhoWonThat = "Monra - Who Won That",
}

local TEXT = {
    autoNote = "%s does this itself.",
    newNote = "%s: %s leaves it to %s.",
    offNote = "%s's copy is off.",
    handledNote = "%s's copy is off.",
    coreNote = "Picking %s turns ours off.",
    yieldNote = "Left to %s until you pick.",
    bothNote = "Both do it now.",
    manualHint = "Switch it off in %s's own settings.",
    listHead = "Who does what:",
    listNone = "Nothing is done twice.",
    line = "%s: %s does it, %s's is off.",
    lineBoth = "%s: %s does it too.",
    lineAsk = "%s: %s does it too, pick one in the window.",
}

local function loaded(folder)
    local check = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if not check then return false end
    local ok, yes = pcall(check, folder)
    return ok and yes and true or false
end

-- a text an addon gives as a function; its error costs that text only, not the whole list
local function worded(text)
    if type(text) ~= "function" then return text end
    local ok, value = pcall(text)
    if ok then return value end
    if geterrorhandler then geterrorhandler()(value) end
end

local function first(value)
    if type(value) == "table" then return value[1] end
    return value
end

local function has(values, wanted)
    if type(values) ~= "table" then return values == wanted end
    for _, value in ipairs(values) do
        if value == wanted then return true end
    end
    return false
end

local function eachFeature(values, fn)
    if type(values) ~= "table" then return fn(values) end
    for _, value in ipairs(values) do
        local stop = fn(value)
        if stop ~= nil then return stop end
    end
end

local function sub(t, key)
    if type(t[key]) ~= "table" then t[key] = {} end
    return t[key]
end

local Provider = {}
Provider.__index = Provider

-- A string of `strings` may be a function, for a translation that takes the values in another order.
function Provider:Text(key, ...)
    local text = self.strings[key] or TEXT[key]
    if type(text) == "function" then return text(...) end
    return text:format(...)
end

-- A store made of fields the addon already saves: keys = { choices = "myChoices", ... }.
function E.View(db, keys)
    return setmetatable({}, {
        __index = function(_, key) return db[keys[key] or key] end,
        __newindex = function(_, key, value) db[keys[key] or key] = value end,
    })
end

function Provider:Name(folder)
    -- the shared names first: both addons of a hand-over must report the same ones, the window merges by them
    if E.NAMES[folder] then return E.NAMES[folder] end
    if folder == self.folder then return self.title end
    for _, rule in ipairs(self.rules) do
        if rule.addon == folder then return rule.name or folder end
    end
    return folder
end

function Provider:Label(feature)
    local mine = self.features[feature]
    return worded(mine and mine.label) or feature
end

-- The saved tables, or nil while the addon has not loaded its settings.
function Provider:Store()
    local ok, store = pcall(self.store)
    if not (ok and type(store) == "table") then return nil end
    if self.migrate and not store.migrated then
        local account = self:AccountStore()
        if account or not self.accountStore then
            store.migrated = true
            local done, err = pcall(self.migrate, store, account)
            if not done and geterrorhandler then geterrorhandler()(err) end
        end
    end
    return store
end

function Provider:AccountStore()
    if not self.accountStore then return nil end
    local ok, store = pcall(self.accountStore)
    return ok and type(store) == "table" and store or nil
end

function Provider:Choice(rule)
    local store = self:Store()
    return store and sub(store, "choices")[rule.id] or nil
end

function Provider:Profile(rule)
    if not loaded(rule.addon) then return nil end
    if not rule.profile then return {} end
    local ok, profile = pcall(rule.profile)
    return ok and type(profile) == "table" and profile or nil
end

local function theirsOn(rule, profile)
    if not rule.on then return true end
    local ok, on = pcall(rule.on, profile)
    if not ok then return false end
    return on == nil or (on and true or false)
end

local function needed(rule)
    if not rule.needs then return true end
    local ok, yes = pcall(rule.needs)
    return ok and yes and true or false
end

function Provider:OursOn(feature)
    local mine = self.features[feature]
    if not mine then return false end
    if not mine.on then return true end
    local ok, on = pcall(mine.on)
    return ok and on and true or false
end

local function ownerEntry(feature)
    for _, entry in ipairs(E.OWNERS) do
        if entry.feature == feature then return entry end
    end
end

-- The sibling that does `feature` instead of us now, or nil.
function Provider:SiblingOwner(feature)
    local entry = ownerEntry(feature)
    if not entry or not has(entry.others, self.folder) then return nil end
    local ok, active = pcall(entry.active)
    return ok and active and entry.owner or nil
end

-- A sibling does everything this rule is about: it settles it with the other addon, we leave their settings alone.
function Provider:Settled(rule)
    local res = eachFeature(rule.feature, function(feature)
        if not self:SiblingOwner(feature) then return false end
    end)
    return res ~= false
end

-- The rule whose outside addon does our feature instead of us now.
function Provider:YieldRule(feature)
    local rules = self.rulesByFeature[feature] or self.rules
    for _, rule in ipairs(rules) do
        if has(rule.feature, feature) then
            local profile = self:Profile(rule)
            if profile and theirsOn(rule, profile) then
                local choice = self:Choice(rule)
                if choice == "them" or (choice == nil and rule.undecided == "yield") then return rule end
            end
        end
    end
end

function Provider:Yields(feature)
    if not self:Store() then return false end
    return self:SiblingOwner(feature) ~= nil or self:YieldRule(feature) ~= nil
end

-- The player picked us for the feature over a loaded addon.
function Provider:Mine(feature)
    local rules = self.rulesByFeature[feature] or self.rules
    for _, rule in ipairs(rules) do
        if has(rule.feature, feature) and self:Profile(rule) and self:Choice(rule) == "us" then return true end
    end
    return false
end

function Provider:Marks(rule, profile, create)
    if rule.marks then
        local ok, marks = pcall(rule.marks, profile, create)
        return ok and type(marks) == "table" and marks or nil
    end
    local store
    if rule.perCharacter or not self.accountStore then
        store = self:Store()
    else
        store = self:AccountStore()
    end
    return store and sub(store, "marks") or nil
end

local function anyOursOn(provider, rule)
    return eachFeature(rule.feature, function(feature)
        if provider:OursOn(feature) then return true end
    end) == true
end

-- Gives their old value back; the mark stays when that fails, to be tried again.
local function release(rule, profile, marks)
    local mark = marks[rule.id]
    local value = mark
    if type(mark) == "table" and mark.monra then value = mark.value end
    if rule.restore and pcall(rule.restore, profile, value) then
        marks[rule.id] = nil
        if rule.tidy then pcall(rule.tidy, profile) end
    end
end

-- Puts their side in line with this character's choice. Returns true when it changed.
function Provider:ApplyRule(rule, profile)
    local settled, choice = self:Settled(rule), self:Choice(rule)
    if rule.enforce then
        if not settled then pcall(rule.enforce, choice == "us") end
        return false
    end
    if not rule.off then return false end
    local marks = self:Marks(rule, profile)
    local before = theirsOn(rule, profile)
    -- a pick of us holds only while our copy is on, and not while a sibling does the job: then theirs is given back
    if not settled and choice == "us" and needed(rule) and anyOursOn(self, rule) then
        if before then
            marks = marks or self:Marks(rule, profile, true)
            if not marks then return false end -- nowhere to keep the old value: leave their setting alone
            if marks[rule.id] == nil then
                local ok, value = pcall(rule.save, profile)
                if not ok then return false end
                marks[rule.id] = { monra = true, value = value }
            end
            pcall(rule.off, profile)
        end
    elseif marks and marks[rule.id] ~= nil then
        release(rule, profile, marks)
    end
    local changed = before ~= theirsOn(rule, profile)
    if changed and rule.refresh then pcall(rule.refresh) end
    return changed
end

function Provider:Apply()
    if not self:Store() then return end
    for _, rule in ipairs(self.rules) do
        local profile = self:Profile(rule)
        if profile then self:ApplyRule(rule, profile) end
    end
    if self.afterApply then pcall(self.afterApply) end
end

-- Our own setting is on only while no outside addon was picked for that feature.
function Provider:SetOurs(rule, choices)
    eachFeature(rule.feature, function(feature)
        local mine = self.features[feature]
        if mine and mine.set then
            local ours = true
            for _, other in ipairs(self.rulesByFeature[feature] or self.rules) do
                if has(other.feature, feature) and self:Profile(other) and choices[other.id] == "them" then
                    ours = false
                end
            end
            local ok, err = pcall(mine.set, ours)
            if not ok and geterrorhandler then geterrorhandler()(err) end
        end
    end)
end

-- choice: "us", "them" or nil (ask again). Returns true when a reload is needed.
function Provider:Choose(id, choice)
    local store, rule = self:Store(), self.byId[id]
    local profile = store and rule and self:Profile(rule)
    if not profile then return false end
    if choice ~= "us" and choice ~= "them" then choice = nil end
    local choices = sub(store, "choices")
    if self.beforeChoose then pcall(self.beforeChoose, id, choice) end
    local before = choices[id]
    choices[id] = choice
    if choice == nil then sub(store, "asked")[id] = nil end

    if choice or before == "them" then self:SetOurs(rule, choices) end

    local changed = self:ApplyRule(rule, profile)
    if choice == "them" and self.turnOnTheirs and rule.restore and not theirsOn(rule, profile) then
        pcall(rule.restore, profile, true)
        if rule.refresh then pcall(rule.refresh) end
        changed = true
    end
    if rule.onPick then pcall(rule.onPick, choice) end
    if self.afterApply then pcall(self.afterApply) end
    if self.onChoose then pcall(self.onChoose, id, choice) end

    if before == choice then return changed and rule.reload == true end
    local core = eachFeature(rule.feature, function(feature)
        if self.features[feature] and self.features[feature].core then return true end
    end)
    if core then return true end
    return rule.reload == true and (changed or rule.enforce ~= nil)
end

-- Our setting was ticked: the player wants our side, so every pick of another addon for it turns to us.
function Provider:OurSettingOn(feature)
    local reload = false
    for _, rule in ipairs(self.rulesByFeature[feature] or self.rules) do
        if has(rule.feature, feature) and self:Choice(rule) == "them" and self:Profile(rule) then
            if self:Choose(rule.id, "us") then reload = true end
        end
    end
    return reload
end

local function entry(feature, owner, off, auto, note)
    return { feature = feature, owner = owner, off = off, auto = auto, note = note }
end

-- Hand-overs between Monratis' addons that concern us, in effect now.
function Provider:SiblingEntries()
    local out = {}
    for _, owned in ipairs(E.OWNERS) do
        local feature = owned.feature
        -- the other addon's API is only asked about features we have
        local mine = self.features[feature] and (owned.owner == self.folder or has(owned.others, self.folder))
        local ok, active = false, false
        if mine then ok, active = pcall(owned.active) end
        if ok and active then
            if has(owned.others, self.folder) then
                out[#out + 1] = entry(feature, owned.owner, self.folder, true,
                    self:Text("autoNote", self:Name(owned.owner), self.title))
            elseif owned.owner == self.folder then
                local rule = self:YieldRule(feature)
                for _, other in ipairs(owned.others) do
                    if loaded(other) then
                        out[#out + 1] = entry(feature, rule and rule.addon or self.folder, other, true,
                            self:Text("autoNote", self:Name(rule and rule.addon or self.folder), self:Name(other)))
                    end
                end
            end
        end
    end
    return out
end

-- What stands between us and one outside addon: nil, "them", "us", "both" or "ask"; then whether theirs runs.
function Provider:State(rule)
    local profile = self:Profile(rule)
    if not profile or self:Settled(rule) then return nil end
    local choice, theirs = self:Choice(rule), theirsOn(rule, profile)
    if choice == "them" then return theirs and "them" or "idle", theirs end
    if choice == "us" then
        local marks = not rule.enforce and rule.off and self:Marks(rule, profile)
        if rule.enforce or rule.ownSide or (not theirs and (rule.manual or marks and marks[rule.id] ~= nil)) then
            return "us", theirs
        end
        return theirs and "both" or "idle", theirs
    end
    if not theirs or not needed(rule) then return nil end
    -- not returned from inside eachFeature: it passes on one value only, and theirs would be lost
    if anyOursOn(self, rule) then return "ask", theirs end
end

-- A new array of { feature, owner, off, auto, note } as GetHandledConflicts() returns it.
function Provider:Handled()
    local out = {}
    if not self:Store() then return out end
    out = self:SiblingEntries()
    for _, rule in ipairs(self.rules) do
        local state, theirs = self:State(rule)
        local owner, off, auto
        if state == "them" then
            owner, off, auto = rule.addon, self.folder, false
        elseif state == "us" then
            owner, off, auto = self.folder, rule.addon, false
        elseif state == "ask" and theirs and rule.undecided == "yield" then
            owner, off, auto = rule.addon, self.folder, true
        end
        if owner then
            eachFeature(rule.feature, function(feature)
                out[#out + 1] = entry(feature, owner, off, auto, self:Text("handledNote", self:Name(off)))
            end)
        end
    end
    return out
end

function Provider:RuleLabel(rule)
    return worded(rule.label) or self:Label(first(rule.feature))
end

-- The rows of the "Who does what" window.
function Provider:Rows()
    local rows = {}
    local store = self:Store()
    if not store then return rows end
    for _, handed in ipairs(self:SiblingEntries()) do
        rows[#rows + 1] = { id = handed.feature .. ">" .. handed.off, label = self:Label(handed.feature), auto = true,
            feature = handed.feature, owner = self:Name(handed.owner), off = self:Name(handed.off),
            note = handed.note }
    end
    local asked = sub(store, "asked")
    for _, rule in ipairs(self.rules) do
        local state = self:State(rule)
        if state then
            local name, choice = rule.name or rule.addon, self:Choice(rule)
            local row = { id = rule.id, label = self:RuleLabel(rule), us = self.title, them = name, choice = choice,
                asked = asked[rule.id] == true or choice ~= nil }
            row.folder = rule.addon -- the window offers to turn their whole addon off
            if rule.whole then row.offFolder = rule.addon end
            if state == "them" then
                row.note = self:Text("offNote", self.title)
            elseif state == "us" then
                row.note = self:Text("offNote", name)
            elseif state == "both" and not rule.whole then
                row.hint = self:Text("manualHint", name)
            elseif state == "ask" then
                local mine = self.features[first(rule.feature)]
                if mine and mine.core then
                    row.note = self:Text("coreNote", name)
                else
                    row.note = rule.undecided == "yield" and self:Text("yieldNote", name) or self:Text("bothNote")
                end
            end
            if rule.hint then
                local ok, hint = pcall(rule.hint, state)
                if ok and hint then row.hint = hint end
            end
            rows[#rows + 1] = row
        end
    end
    return rows
end

function Provider:MarkAsked(id)
    local store = self:Store()
    if store and self.byId[id] then sub(store, "asked")[id] = true end
end

-- Hand-overs that took our copy off and were not told yet on this character (marked told).
function Provider:NewNotes()
    local notes = {}
    local store = self:Store()
    if not store then return notes end
    local told = sub(store, "told")
    for _, handed in ipairs(self:SiblingEntries()) do
        local key = handed.feature .. ">" .. handed.owner
        if handed.off == self.folder and not told[key] then
            told[key] = true
            notes[#notes + 1] = self:Text("newNote", self:Label(handed.feature), self.title, self:Name(handed.owner))
        end
    end
    if self.notes then
        local ok, more = pcall(self.notes)
        for _, note in ipairs(ok and more or {}) do notes[#notes + 1] = note end
    end
    return notes
end

-- The list of /xx conflicts list.
function Provider:Lines()
    local lines = {}
    if not self:Store() then return lines end
    for _, handled in ipairs(self:Handled()) do
        lines[#lines + 1] = self:Text("line", self:Label(handled.feature), self:Name(handled.owner),
            self:Name(handled.off))
    end
    for _, rule in ipairs(self.rules) do
        local state, theirs = self:State(rule)
        local name = rule.name or rule.addon
        if state == "both" then
            lines[#lines + 1] = self:Text("lineBoth", self:RuleLabel(rule), name)
        elseif state == "ask" and theirs and rule.undecided ~= "yield" then
            lines[#lines + 1] = self:Text("lineAsk", self:RuleLabel(rule), name)
        end
    end
    return lines
end

function Provider:Print(say)
    say = say or print
    local lines = self:Lines()
    say(#lines == 0 and self:Text("listNone") or self:Text("listHead"))
    for _, line in ipairs(lines) do say("  " .. line) end
end

-- Forgets this character's answers; their settings get their old values back and the window asks again.
function Provider:Reset()
    local store = self:Store()
    if not store then return end
    local before = store.choices or {}
    store.choices, store.asked, store.told = {}, {}, {}
    for _, rule in ipairs(self.rules) do
        if before[rule.id] == "them" then self:SetOurs(rule, store.choices) end
    end
    self:Apply()
end

E.rivals = E.rivals or {}

function E:New(def)
    local p = setmetatable(def, Provider)
    p.features, p.rules, p.strings, p.byId, p.rulesByFeature = p.features or {}, p.rules or {}, p.strings or {}, {}, {}
    for _, rule in ipairs(p.rules) do
        rule.id = rule.id or (first(rule.feature) .. "@" .. rule.addon)
        assert(not p.byId[rule.id], "MonraConflicts: two rules with the id " .. rule.id)
        assert(not rule.off or (rule.save and rule.restore), "MonraConflicts: off needs save and restore: " .. rule.id)
        p.byId[rule.id] = rule
        eachFeature(rule.feature, function(feature)
            local bucket = p.rulesByFeature[feature]
            if not bucket then
                bucket = {}
                p.rulesByFeature[feature] = bucket
            end
            bucket[#bucket + 1] = rule
        end)
        if rule.addon then
            local watchers = self.rivals[rule.addon]
            if not watchers then
                watchers = {}
                self.rivals[rule.addon] = watchers
            end
            watchers[p.folder] = p
        end
    end
    self.providers[p.folder] = p
    local center = _G.MonraConflictCenter
    if type(center) == "table" and center.Register then
        center:Register({
            folder = p.folder, title = p.title, command = p.command, Busy = p.busy,
            Rows = function() return p:Rows() end,
            Choose = function(id, choice) return p:Choose(id, choice) end,
            MarkAsked = function(id) p:MarkAsked(id) end,
            NewNotes = function() return p:NewNotes() end,
            Store = function()
                local store = p:Store()
                return store and sub(store, "center") or nil
            end,
        })
    end
    return p
end

-- Other addons' settings are account-wide or swapped with their profiles: put them in line when the addon that
-- decides about them has loaded (before the others' login code), and again at every login.
local function applySafely(provider)
    local ok, err = pcall(provider.Apply, provider)
    if not ok and geterrorhandler then geterrorhandler()(err) end
end

function E:OnEvent(event, folder)
    if event == "ADDON_LOADED" then
        if self.providers[folder] then
            applySafely(self.providers[folder])
        end
        local watchers = self.rivals and self.rivals[folder]
        if watchers then
            for _, provider in pairs(watchers) do
                if provider ~= self.providers[folder] then applySafely(provider) end
            end
        end
        return
    end
    for _, provider in pairs(self.providers) do applySafely(provider) end
end

if CreateFrame then
    local events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("PLAYER_LOGIN")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", function(_, event, folder) E:OnEvent(event, folder) end)
end
