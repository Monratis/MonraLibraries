-- Run from the repository root: lua tests/test_keyboard.lua
local failed = 0
local function check(name, got, want)
    if got ~= want then
        failed = failed + 1
        print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want)))
    end
end

-- a widget that accepts anything and remembers what matters here
local function widget(kind, name)
    local w = { shown = true, scripts = {}, name = name, hooks = {} }
    -- (only methods, which start with a capital: a data field not set stays nil)
    local quiet = { __index = function(_, key)
        if tostring(key):match("^%u") then return function() return widget() end end
    end }
    function w.Show(self) self.shown = true end
    function w.Hide(self)
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function w.IsShown(self) return self.shown end
    function w.GetName(self) return self.name end
    function w.GetFrameLevel() return 1 end
    function w.SetScript(self, script, fn) self.scripts[script] = fn end
    function w.HookScript(self, script, fn) self.hooks[script] = fn end
    function w.SetText(self, value) self.value_ = value end
    setmetatable(w, quiet)
    if name then _G[name] = w end
    return w
end

local bindings, combat, pad, sent, events = {}, false, true, {}, nil
GetLocale = function() return "enUS" end
UIParent = widget()
CreateFrame = function(kind, name)
    local w = widget(kind, name)
    w.RegisterEvent = function(self, event) if event == "CHAT_MSG_WHISPER" then events = self end end
    return w
end
InCombatLockdown = function() return combat end
SetOverrideBindingClick = function(_, _, key, button) bindings[key] = "CLICK " .. button .. ":LeftButton" end
ClearOverrideBindings = function() bindings = {} end
GetBindingAction = function(key) return bindings[key] or "" end
IsInGroup = function() return true end
IsInRaid = function() return false end
IsInGuild = function() return true end
UnitIsPlayer = function() return false end
GetChannelList = function() return 1, "General", false, 2, "Trade", true end
GetChannelName = function(id) return id, "General" end
C_ChatInfo = { SendChatMessage = function(msg, kind, _, target) sent[#sent + 1] = { msg, kind, target } end }
C_Timer = { After = function(_, fn) fn() end }
NUM_CHAT_WINDOWS = 1
local box = widget()
box.GetChatType = function() return "PARTY" end
box.HasFocus = function() return true end
ChatFrame1EditBox = box
print = print
MonraTheme = { STYLE = setmetatable({}, { __index = function() return { 1, 1, 1, 1 } end }),
    Fill = function() end, Text = function() end }
MonraGamepad = { IsGamepadStyle = function() return pad end, MarkButton = function() end }

dofile("Libs/MonraKeyboard.lua")
local K = MonraKeyboard
events.scripts.OnEvent(events, "PLAYER_LOGIN")

box.hooks.OnEditFocusGained(box)
check("opens with the chat box", K.IsOpen(), true)
check("takes the box's channel", K.Channel().type, "PARTY")
check("A is bound", bindings.PAD1, "CLICK MonraKeyboardPadtype:LeftButton")
check("B is bound", bindings.PAD2, "CLICK MonraKeyboardPadclose:LeftButton")

K.SetLanguage("pl") -- chosen in the options: its letters are held for
-- the highlight starts on q
K.Press("type")
K.Press("shift")
K.Move("RIGHT")
K.Press("type")
K.Press("space")
K.Move("LEFT")
K.Move("DOWN")
K.Move("DOWN") -- z, which holds a Polish letter
K.Press("shift")
K.Press("alt")
check("typed, one capital each shift", K.Text(), "qW Ż")
K.Press("back")
check("delete takes a whole Polish letter", K.Text(), "qW ")
do -- A held on a key types its corner letter; let go, nothing more is typed
    local a = MonraKeyboardPadtype.scripts.OnClick
    a(MonraKeyboardPadtype, "LeftButton", true)
    MonraKeyboardFrame.scripts.OnUpdate(MonraKeyboardFrame, 0.5)
    a(MonraKeyboardPadtype, "LeftButton", false)
    check("held A types the corner letter once", K.Text(), "qW ż")
    K.Press("back")
end

K.Move("DOWN")
check("down reaches the bottom row", K.Focused().id, "shift")
K.Move("UP")
K.Move("UP")

K.Press("send")
check("sent once", #sent, 1)
check("sent trimmed", sent[1] and sent[1][1], "qW")
check("sent to party", sent[1] and sent[1][2], "PARTY")
check("closes after sending", K.IsOpen(), false)
check("lets the pad go", next(bindings), nil)

events.scripts.OnEvent(events, "CHAT_MSG_WHISPER", "hi", "Jaina-Realm")
K.Open()
local names = {}
for _, entry in ipairs(K.Channels()) do names[#names + 1] = entry.label end
check("channels", table.concat(names, ", "), "Say, Party, Guild, Whisper: Jaina-Realm, Yell, Emote, 1. General")
K.Press("next")
K.Press("next")
check("shoulders walk the channels", K.Channel().label, "Whisper: Jaina-Realm")
K.Press("type")
K.Press("send")
check("whisper target", sent[2] and sent[2][3], "Jaina-Realm")

K.Open()
K.Press("type")
events.scripts.OnEvent(events, "PLAYER_REGEN_DISABLED")
check("a fight closes it", K.IsOpen(), false)
check("and frees the pad", next(bindings), nil)
combat = true
check("no pad open in a fight", K.Open(), false)
combat = false
K.Open()
check("the draft stays", K.Text() ~= "", true)

K.Press("close")
K.SetAuto(false)
box.hooks.OnEditFocusGained(box)
check("auto off", K.IsOpen(), false)
K.SetAuto(true)
pad = false
box.hooks.OnEditFocusGained(box)
check("not with keyboard and mouse", K.IsOpen(), false)

-- a real keyboard in use: ours is not needed
pad = true
local keysDown = {}
IsKeyDown = function(key) return keysDown[key] == true end
GetBindingKey = function(command)
    if command == "REPLY" then return "SHIFT-R", "PADDUP" end
end
for _, key in ipairs({ "ENTER", "R" }) do
    keysDown = { [key] = true }
    box.hooks.OnEditFocusGained(box)
    check("chat opened with " .. key, K.IsOpen(), false)
end
keysDown = { PADDUP = true }
box.hooks.OnEditFocusGained(box)
check("chat opened with a pad button", K.IsOpen(), true)
box.hooks.OnChar(box, "a")
check("typing on the real keyboard closes ours", K.IsOpen(), false)
check("and frees the pad", next(bindings), nil)
keysDown = {}
local later
C_Timer.After = function(_, fn) later = fn end
box.hooks.OnEditFocusGained(box)
box.hooks.OnChar(box, "a")
later()
check("typed before ours came up", K.IsOpen(), false)
C_Timer.After = function(_, fn) fn() end
IsKeyDown, GetBindingKey = nil, nil

-- the letters follow the client's language, unless the player picks one
pad = true
local function type_(keys) for _, key in ipairs(keys) do K.Press(key) end end
local function keyAt(language)
    K.SetLanguage(language)
    K.Close()
    K.Open()
    return K.Focused() and K.Focused().value
end
K.SetLanguage("auto")
GetLocale = function() return "deDE" end
check("as the game: German", K.Language(), "de")
GetLocale = function() return "enGB" end
check("an English client gets the plain English keyboard", K.Language(), "en")
K.SetLanguage("auto")
check("auto on English client uses English quick phrases", K.Suggestions("")[1] and K.Suggestions("")[1].text, "Thanks!")
local autoEn = K.Suggestions("th")
check("auto on English client predicts English words", autoEn[1] and autoEn[1].kind, "word")
check("auto on English client matches English word first", autoEn[1] and autoEn[1].text:lower():sub(1, 2), "th")
local autoPl = K.Suggestions("dzi")
check("auto on English client does not suggest Polish dict words", #autoPl, 0)
GetLocale = function() return "koKR" end
check("Korean gets English letters", K.Language(), "en")
for _, language in ipairs(K.LANGUAGES) do
    K.SetLanguage(language[1])
    K.Close()
    K.Open()
    for _ = 1, 7 do
        K.Press("DOWN")
        K.Press("LEFT")
        check(language[1] .. " has a key under the highlight", K.Focused() ~= nil, true)
    end
end
K.SetLanguage("ru")
while K.Text() ~= "" do K.Press("back") end
K.Close()
K.Open()
-- walk the rows until the key is under the highlight (bounded: a missing key fails, never loops)
for _ = 1, 10 do
    for _ = 1, 14 do
        if K.Focused().value == "й" then break end
        K.Press("LEFT")
    end
    if K.Focused().value == "й" then break end
    K.Press("DOWN")
end
type_({ "shift", "type", "type" })
check("Cyrillic, with its capital", K.Text(), "Йй")
type_({ "symbols" })
check("Russian has a Latin page", K.Focused().value, "q")
-- Word prediction & quick phrases
K.SetLanguage("en")
local emptyPhrases = K.Suggestions("")
check("empty line shows 4 quick phrases", #emptyPhrases, 4)
check("empty line returns phrase entries", emptyPhrases[1] and emptyPhrases[1].kind, "phrase")

local dictMatch = K.Suggestions("th")
check("prefix 'th' returns word suggestion", dictMatch[1] and dictMatch[1].kind, "word")
check("suggestion matches prefix 'th'", dictMatch[1] and dictMatch[1].text:lower():sub(1, 2), "th")

K.LearnWords("Thunderbluff! http://example.com a")
local learned = K.Suggestions("Thun")
check("learned word count", #learned, 1)
check("learned word prioritized and stripped", learned[1] and learned[1].text, "Thunderbluff")
local noUrl = K.Suggestions("http")
check("URLs are not learned", #noUrl, 0)

-- Polish vocabulary
K.SetLanguage("pl")
local plPhrases = K.Suggestions("")
check("Polish quick phrases", plPhrases[1] and plPhrases[1].text, "Dzięki!")
local plWords = K.Suggestions("dzi")
local foundDzieki = false
for _, entry in ipairs(plWords) do
    if entry.text:lower():sub(1, 3) == "dzi" then foundDzieki = true end
end
check("Polish word prediction finds 'dzi'", foundDzieki, true)

-- UTF-8 Polish lowercase matching and deduplication
K.SetLanguage("pl")
K.LearnWords("Świetnie")
K.LearnWords("świetnie")
local swMatches = K.Suggestions("św")
check("UTF-8 Polish prefix 'św' matches learned 'świetnie'", swMatches[1] and swMatches[1].text, "świetnie")
local swCount = 0
for _, entry in ipairs(swMatches) do
    if entry.text == "Świetnie" or entry.text == "świetnie" then swCount = swCount + 1 end
end
check("UTF-8 Polish case variants deduplicated", swCount, 1)

-- AcceptSuggestion replaces trailing prefix or fills a quick phrase
K.SetLanguage("en")
K.Open({ type = "SAY" })
for _ = 1, 20 do
    if K.Text() == "" then break end
    K.Press("back")
end
check("accepting quick phrase succeeds", K.AcceptSuggestion(1), true)
check("quick phrase fills text directly", K.Text(), "Thanks!")
for _ = 1, 20 do
    if K.Text() == "" then break end
    K.Press("back")
end
K.LearnWords("Zeppelin")
K.Close()
local zMatch = K.Suggestions("go to zep")
check("matches only last word in sentence", zMatch[1] and zMatch[1].text, "Zeppelin")

-- the highlight follows when the suggestion row disappears under it
K.Open({ type = "SAY" })
while K.Text() ~= "" do K.Press("back") end
K.Press("type")
K.LearnWords("Zeppelin")
local marked
MonraGamepad.MarkButton = function(widget, key) if key then marked = widget elseif marked == widget then marked = nil end end
pad = true
while K.Text() ~= "" do K.Press("back") end
K.Press("type")
K.Press("UP")
for _ = 1, 4 do
    if K.Focused().suggestIndex then break end
    K.Press("UP")
end
K.Press("space")
check("the mark follows the highlight when suggestions go", marked, K.Focused())
pad = false
K.LearnWords("someone@mail.com")
K.LearnWords("hunter2secret")
check("a word with a digit is not learned", #K.Suggestions("hunter"), 0)
K.SetLearns(false)
K.LearnWords("Quokka")
check("learning off: nothing learned or shown", #K.Suggestions("Quokk") + #K.Suggestions("Zeppeli"), 0)
K.SetLearns(true)
check("nothing was learned while off", #K.Suggestions("Quokk"), 0)
K.ForgetWords()
check("forgotten", #K.Suggestions("Zeppeli"), 0)
K.LearnWords("Zeppelin")
while K.Text() ~= "" do K.Press("back") end
K.Press("UP")
for _ = 1, 6 do
    if K.Focused().suggestIndex then break end
    K.Press("UP")
end
K.Press("type")
check("after a suggestion the highlight waits on space", K.Focused().id, "space")
check("an address is not learned", #K.Suggestions("someon"), 0)
K.Close()

-- Anchors above the chat frame when coordinates are available
do
    local savedPoint
    local oldGetPoint = MonraKeyboardFrame.SetPoint
    local oldSetPoint = MonraKeyboardFrame.SetPoint
    MonraKeyboardFrame.SetPoint = function(self, ...)
        savedPoint = { ... }
        return oldSetPoint(self, ...)
    end
    MonraKeyboardFrame.GetWidth = function() return 520 end
    MonraKeyboardFrame.GetHeight = function() return 330 end
    MonraKeyboardFrame.GetEffectiveScale = function() return 1 end
    UIParent.GetWidth = function() return 1920 end
    UIParent.GetHeight = function() return 1080 end
    UIParent.GetEffectiveScale = function() return 1 end
    local chat = widget("ScrollingMessageFrame", "ChatFrame1")
    chat.GetLeft = function() return 12 end
    chat.GetTop = function() return 240 end
    chat.GetEffectiveScale = function() return 1 end
    DEFAULT_CHAT_FRAME = chat
    SELECTED_CHAT_FRAME = chat
    K.Close()
    K.Open({ type = "SAY" })
    check("keyboard anchors BOTTOMLEFT above chat", savedPoint and savedPoint[1], "BOTTOMLEFT")
    check("keyboard x matches chat left", savedPoint and savedPoint[4], 12)
    check("keyboard y sits above chat top", savedPoint and savedPoint[5], 250)
    -- Tab above chat lifts keyboard higher
    local tab = widget("Button", "ChatFrame1Tab")
    tab.GetLeft = function() return 12 end
    tab.GetTop = function() return 270 end
    tab.GetEffectiveScale = function() return 1 end
    K.Close()
    K.Open({ type = "SAY" })
    check("keyboard clears chat tab bar", savedPoint and savedPoint[5], 280)
    MonraKeyboardFrame.SetPoint = oldGetPoint
    K.Close()
    ChatFrame1, ChatFrame1Tab, DEFAULT_CHAT_FRAME, SELECTED_CHAT_FRAME = nil, nil, nil, nil
end

-- filling another window's field: typed text goes into it, the chat draft stays
do
    local K = MonraKeyboard
    combat, pad = false, true
    K.Close()
    K.Open({ type = "SAY" })
    K.Press("shift")
    local draft = K.Text()
    K.Close()
    local mail = widget("EditBox", "TestMailBox")
    mail.value_ = "Bo"
    mail.GetText = function(self) return self.value_ end
    mail.HasFocus = function() return true end
    mail.IsForbidden = function() return false end
    mail.IsNumeric = function() return false end
    mail.GetParent = function() end
    local stepped
    SendMailSubjectEditBox = { SetFocus = function() stepped = 1 end }
    mail.name, _G.SendMailNameEditBox = "SendMailNameEditBox", mail
    MonraUIMail = { Recipients = { Collect = function()
        return { { target = "Bony Silverhand", enabled = true }, { target = "Frodo", enabled = true } }
    end } }
    GetCurrentKeyBoardFocus = function() return mail end
    K.Watch()
    check("a field opens the keyboard", K.IsOpen(), true)
    check("it starts with the field's text", K.Text(), "Bo")
    K.Press("space")
    check("typing shows in the field", mail.value_, "Bo ")
    K.Press("back")
    check("deleting too", mail.value_, "Bo")
    check("known names are offered", K.Suggestions("Bo")[1].text, "Bony Silverhand")
    K.Press("next")
    check("RB goes to the next field", stepped, 1)
    local lines = #sent
    K.Press("send")
    check("Done closes", K.IsOpen(), false)
    check("and sends no chat", #sent, lines)
    check("the chat draft is back", K.Text(), draft)

    -- a Monra window's own box is told the player typed; its number is replaced; other boxes are left alone
    local price = widget("EditBox", "TestPriceBox")
    local told
    price.value_ = "12"
    price.GetText = function(self) return self.value_ end
    price.HasFocus = function() return true end
    price.IsForbidden = function() return false end
    price.IsNumeric = function() return true end
    price.GetParent = function() end
    price.GetScript = function() return function(self, byPlayer) if byPlayer then told = self.value_ end end end
    GetCurrentKeyBoardFocus = function() return price end
    K.Watch()
    check("a box that did not ask for the keyboard gets none", K.IsOpen(), false)
    GetCurrentKeyBoardFocus = function() end
    K.Watch()
    price.monraField = true
    GetCurrentKeyBoardFocus = function() return price end
    K.Watch()
    check("a Monra box opens it", K.IsOpen(), true)
    for _ = 1, 6 do if not (K.Focused().value or ""):match("^%d$") then K.Move("UP") end end
    K.Press("type")
    check("the first digit replaces the number", price.value_:len(), 1)
    check("and the window hears it as typed", told, price.value_)
    price.value_ = "70"
    K.Press("back")
    check("a change made elsewhere is kept", price.value_, "7")
    local entered = 0
    price.GetScript = function(_, name) if name == "OnEnterPressed" then return function() entered = entered + 1 end end end
    K.Press("send")
    check("Done on a plain field presses no Enter", entered, 0)
    price.monraEnterCommits = true
    GetCurrentKeyBoardFocus = function() end
    K.Watch()
    GetCurrentKeyBoardFocus = function() return price end
    K.Watch()
    K.Press("send")
    check("a field that takes its text on Enter gets it on Done", entered, 1)
    GetCurrentKeyBoardFocus = nil
end

K.SetLanguage("auto")

if failed > 0 then os.exit(1) end
print("OK test_keyboard.lua")
