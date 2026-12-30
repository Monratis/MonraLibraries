-- MonraKeyboard: an on-screen chat keyboard for the controller (and the mouse).
--
-- It opens with the game's chat box under the Gamepad UI (Start menu -> Chat), from Monra Addons -> All addons ->
-- "Open keyboard", or from a key binding. The line typed is its own: the game's chat box is only watched, never
-- written to or closed, and nothing of the game's controller cursor is touched (either would taint its bindings).
-- The line goes out with SendChatMessage from the player's own press.
-- While it is up the pad's buttons are override bindings of ours. Bindings cannot change in combat, so it closes
-- when a fight starts (the draft stays) and the pad cannot open it until the fight ends.
--
--   MonraKeyboard.Open(channel)  channel: nil (the last one used) or { type, target }
--   MonraKeyboard.Close(), Toggle(), IsOpen(), Press(key), Move(direction), Send()
--
-- It also fills text fields: the mail's three, and a Monra window's own box that says `box.monraField = true`. With
-- the pad, such a field that takes the focus gets the keyboard beside its window. What is typed shows in the field at
-- once, Send becomes Done, and in the mail LB / RB go to the field before or after. Other addons' and the game's other
-- boxes are left alone: text set by an addon taints what their scripts build from it, and boxes to copy from must not
-- be written into. A `monraField` box's OnTextChanged is called as if the player had typed.

local K = {}
MonraKeyboard = K

local KEY_W, KEY_H, GAP, PAD = 46, 38, 6, 14
local COLS = 10 -- of the usual row, which sets the window's width; a row with more has narrower keys
local MOST = 12
local SUGGEST_H, SUGGEST_COUNT = 24, 4
-- from the top: the channel with LB / RB, the line, the suggestions, the keys, the row of controls
local HEAD_H, FIELD_H, APART, EXTRA_H = 24, 36, 12, 32
local FIELD_TOP = PAD + HEAD_H + 6
local SUGGEST_TOP = FIELD_TOP + FIELD_H + 8
local KEY_TOP = SUGGEST_TOP + SUGGEST_H + APART
local EXTRA_TOP = KEY_TOP + 4 * (KEY_H + GAP) + 3
local CONTROL_TOP = EXTRA_TOP + EXTRA_H + 9
local MAX_WORDS = 200
local LIMIT = 255 -- the game's longest message, in bytes
local FIELD_LIMIT = 2000 -- another field cuts to its own length
local REPEAT_AFTER, REPEAT_EVERY = 0.4, 0.09

local function split(line)
    local keys = {}
    for key in line:gmatch("%S+") do keys[#keys + 1] = key end
    return keys
end

local function page(...)
    local out = {}
    for i = 1, select("#", ...) do out[i] = split((select(i, ...))) end
    return out
end

local DIGITS = "1 2 3 4 5 6 7 8 9 0"
local QWERTY = { "q w e r t y u i o p", "a s d f g h j k l ?", "z x c v b n m , . !" }
local function qwerty(extra) return page(DIGITS, QWERTY[1], QWERTY[2], QWERTY[3], extra) end

-- The letters of each language; four or five rows each.
local LAYOUTS = {
    en = qwerty([[' " - : ; ( ) / + =]]),
    pl = page(DIGITS, QWERTY[1], QWERTY[2], QWERTY[3]), -- its own letters are held for (ALT)
    de = page(DIGITS, "q w e r t z u i o p", "a s d f g h j k l ?", "y x c v b n m , . !", "ä ö ü ß é ' - : ( )"),
    fr = page(DIGITS, "a z e r t y u i o p", "q s d f g h j k l m", "w x c v b n ' , . ?", "é è ê à â ç ù û î ô"),
    es = page(DIGITS, "q w e r t y u i o p", "a s d f g h j k l ñ", "z x c v b n m , . ?", "á é í ó ú ü ¿ ¡ ! '"),
    it = qwerty("à è é ì ò ù ' - : ;"),
    pt = qwerty("á â ã à ç é ê í ó ô õ ú"),
    ru = page(DIGITS, "й ц у к е н г ш щ з х ъ", "ф ы в а п р о л д ж э ?", "я ч с м и т ь б ю , . !", "ё - : ; ( ) \" ' + ="),
}
-- A letter held down (A on the pad, the right button of the mouse) types the second letter shown in its corner.
local ALT = { pl = { a = "ą", c = "ć", e = "ę", l = "ł", n = "ń", o = "ó", s = "ś", x = "ź", z = "ż" } }
local HOLD = 0.35
local SYMBOLS = page(DIGITS, "+ - * / = % _ ~ ^ |", "( ) [ ] { } < > @ #", [[: ; " $ & \ , . ! ?]], [[' - € £ ° § « » … •]])

K.LANGUAGES = {
    { "auto", "As the game" }, { "en", "English" }, { "pl", "Polski" }, { "de", "Deutsch" }, { "fr", "Français" },
    { "es", "Español" }, { "it", "Italiano" }, { "pt", "Português" }, { "ru", "Русский" },
}
-- An English client gets the plain English keyboard; the others are picked in the options (Keyboard letters).
local LOCALES = { enUS = "en", enGB = "en", deDE = "de", frFR = "fr", esES = "es", esMX = "es", itIT = "it",
    ptBR = "pt", ptPT = "pt", ruRU = "ru" }

function K.LanguageChoice()
    local saved = MonraLibrariesDB and MonraLibrariesDB.keyboardLanguage
    return LAYOUTS[saved] and saved or "auto"
end

-- the layout in use (Korean and Chinese are composed, which buttons cannot do: English letters there)
function K.Language()
    local choice = K.LanguageChoice()
    if choice ~= "auto" then return choice end
    return LOCALES[GetLocale and GetLocale() or ""] or "en"
end

-- Word predictions and quick phrases follow the player's explicit choice, or the client's real language on "auto"
-- (whatever letters the keyboard shows).
local SUGGEST_LOCALES = { enUS = "en", enGB = "en", deDE = "de", frFR = "fr", esES = "es", esMX = "es",
    itIT = "it", ptBR = "pt", ptPT = "pt", ruRU = "ru" }

local function suggestionLanguage()
    local choice = K.LanguageChoice()
    if choice ~= "auto" then return choice end
    return SUGGEST_LOCALES[GetLocale and GetLocale() or ""] or "en"
end

local function upper(key)
    local a, b = key:byte(1, 2)
    if not b then return key:upper() end
    -- Latin-1 (à .. þ), the Cyrillic alphabet and ё, and the Polish letters Latin-1 does not have
    if a == 195 and b >= 160 and b <= 190 and b ~= 183 then return string.char(a, b - 32) end
    if a == 208 and b >= 176 then return string.char(a, b - 32) end
    if a == 209 and b <= 143 then return string.char(208, b + 32) end
    if a == 209 and b == 145 then return string.char(208, 129) end
    local polish = { ["ą"] = "Ą", ["ć"] = "Ć", ["ę"] = "Ę", ["ł"] = "Ł", ["ń"] = "Ń", ["ś"] = "Ś", ["ź"] = "Ź",
        ["ż"] = "Ż" }
    return polish[key] or key
end

local POLISH_LOWER = { ["Ą"] = "ą", ["Ć"] = "ć", ["Ę"] = "ę", ["Ł"] = "ł", ["Ń"] = "ń", ["Ś"] = "ś", ["Ź"] = "ź",
    ["Ż"] = "ż" }
-- UTF-8 lowercase mirroring upper() so Polish, Latin-1 and Cyrillic capitals match in word prediction.
local function utf8lower(s)
    if type(s) ~= "string" then return "" end
    local out = {}
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if #ch == 1 then
            out[#out + 1] = ch:lower()
        elseif #ch == 2 then
            local a, b = ch:byte(1, 2)
            if a == 195 and b >= 128 and b <= 158 and b ~= 151 then
                out[#out + 1] = string.char(a, b + 32)
            elseif a == 208 and b >= 144 and b <= 159 then
                out[#out + 1] = string.char(208, b + 32)
            elseif a == 208 and b >= 160 and b <= 175 then
                out[#out + 1] = string.char(209, b - 32)
            elseif a == 208 and b == 129 then
                out[#out + 1] = string.char(209, 145)
            else
                out[#out + 1] = POLISH_LOWER[ch] or ch
            end
        else
            out[#out + 1] = ch
        end
    end
    return table.concat(out)
end

-- the pages RT walks: Russian also needs Latin letters, for names
local function pages()
    local id = K.Language()
    if id == "ru" then return { LAYOUTS.ru, LAYOUTS.en, SYMBOLS } end
    return { LAYOUTS[id], SYMBOLS }
end

-- the game's own chat font: it has the letters of the client's language (its title font has no Polish)
local function fontFile()
    local file = ChatFontNormal and ChatFontNormal.GetFont and ChatFontNormal:GetFont()
    return type(file) == "string" and file or "Fonts\\ARIALN.TTF"
end

-- the bottom row: id, text, columns taken, the pad button that does it
local CONTROLS = {
    { "shift", "Shift", 1.6, "PADLTRIGGER" },
    { "symbols", "#+=", 1.4, "PADRTRIGGER" },
    { "space", "Space", 2.1, "PAD4", "KEY_SPACE" },
    { "back", "Delete", 1.7, "PAD3", "DELETE" },
    { "send", "Send", 1.7, "PADFORWARD", "SEND_LABEL" },
    { "close", "Close", 1.6, "PAD2", "CLOSE" },
}
-- what the pad's buttons do while the keyboard is up; `held` ones repeat
local BINDINGS = {
    { "PADDUP", "UP", true }, { "PADDDOWN", "DOWN", true }, { "PADDLEFT", "LEFT", true },
    { "PADDRIGHT", "RIGHT", true }, { "PAD1", "type" }, { "PAD2", "close" }, { "PAD3", "back", true },
    { "PAD4", "space" }, { "PADLTRIGGER", "shift" }, { "PADRTRIGGER", "symbols" }, { "PADLSHOULDER", "previous" },
    { "PADRSHOULDER", "next" }, { "PADFORWARD", "send" }, { "PADRSTICK", "take" },
}

local whispers = {}   -- names, the latest first

-- (chat values can be secret under restrictions: those are never kept)
local function plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- Built-in vocabulary and quick phrases for word completion / empty-line shortcuts.
local DICT = {
    en = {
        "thanks", "thank", "please", "sorry", "hello", "ready", "coming", "going", "need", "have", "want", "help",
        "heal", "healer", "tank", "mana", "oom", "wait", "pull", "stop", "pulling", "wipe", "again", "brb", "afk",
        "omw", "inv", "invite", "party", "group", "dungeon", "quest", "boss", "loot", "roll", "greed",
        "trade", "gold", "silver", "sell", "buying", "selling", "looking", "lfg", "lfm", "here", "there", "left",
        "right", "north", "south", "east", "west", "inside", "outside", "summon", "portal", "buff", "buffs",
        "food", "water", "drink", "pot", "potion", "res", "rez", "revive", "good", "great", "nice", "yes", "nope",
    },
    pl = {
        "dzieki", "dzięki", "prosze", "proszę", "sory", "siema", "czesc", "cześć", "gotowy", "jade", "jadę", "idę",
        "potrzebuje", "potrzebuję", "mam", "chce", "chcę", "pomoc", "pomocy", "heal", "tank", "mana", "oom",
        "czekaj", "poczekaj", "pull", "pulluj", "stop", "jeszcze", "zaraz", "zw", "brb", "afk", "inv", "zapros",
        "zaproś", "grupa", "party", "instancja", "quest", "boss", "loot", "roll", "handel", "zloto", "złoto",
        "sprzedam", "kupie", "kupię", "szukam", "lfg", "lfm", "tutaj", "tam", "lewo", "prawo", "srodek", "środek",
        "summon", "portal", "buff", "jedzenie", "woda", "pije", "piję", "mikstura", "rez", "wskrześ", "super",
        "dobrze", "tak", "nie", "gg", "ok",
    },
}

local PHRASES = {
    en = { "Thanks!", "omw", "rdy", "inv please", "brb", "oom", "gg!", "Need heal!" },
    pl = { "Dzięki!", "Zaraz będę", "Gotowy", "Zaprosisz?", "zw", "oom", "gg!", "Daj heala!" },
}

local text, shift, at = "", false, 1 -- at: the page of keys
local field           -- the text field being filled: { box, title, step, names, numeric }; nil while writing chat
local chatDraft       -- the chat line kept while a field is filled

local function savedWords()
    MonraLibrariesDB = MonraLibrariesDB or {}
    if type(MonraLibrariesDB.keyboardWords) ~= "table" then MonraLibrariesDB.keyboardWords = {} end
    return MonraLibrariesDB.keyboardWords
end

function K.Learns()
    return not (MonraLibrariesDB and MonraLibrariesDB.keyboardLearn == false)
end

function K.SetLearns(value)
    MonraLibrariesDB = MonraLibrariesDB or {}
    MonraLibrariesDB.keyboardLearn = value and true or false
end

function K.ForgetWords()
    if MonraLibrariesDB then MonraLibrariesDB.keyboardWords = {} end
end

-- Learns plain words sent by the player so personal phrasing bubbles to the top of predictions.
-- Words with digits or "@" (addresses, codes, passwords typed by mistake) are never kept.
local function learnWords(line)
    line = plain(line)
    if type(line) ~= "string" or line == "" or not K.Learns() then return end
    local words = savedWords()
    for token in line:gmatch("%S+") do
        local w = token:gsub("^[,.;:!?\"'%(%[]+", ""):gsub("[,.;:!?\"'%)%]]+$", "")
        if #w >= 2 and #w <= 24 and not w:find("|", 1, true) and not w:find("://", 1, true)
            and not w:find("@", 1, true) and not w:find("%d") then
            local wLow = utf8lower(w)
            for i = #words, 1, -1 do
                if utf8lower(words[i]) == wLow then table.remove(words, i) end
            end
            table.insert(words, 1, w)
            while #words > MAX_WORDS do table.remove(words) end
        end
    end
end
K.LearnWords = learnWords

local function quickPhrases()
    local custom = MonraLibrariesDB and MonraLibrariesDB.quickPhrases
    if type(custom) == "table" and #custom > 0 then return custom end
    local lang = suggestionLanguage()
    return PHRASES[lang] or PHRASES.en
end
K.QuickPhrases = quickPhrases

-- Returns up to SUGGEST_COUNT entries: { text = string, kind = "word" | "phrase" }.
function K.Suggestions(current)
    local line = current
    if line == nil then line = text end
    line = plain(line) or ""
    local out, seen = {}, {}
    local function push(value, kind)
        if #out >= SUGGEST_COUNT or type(value) ~= "string" or value == "" then return end
        local key = utf8lower(value)
        if seen[key] then return end
        seen[key] = true
        out[#out + 1] = { text = value, kind = kind }
    end
    local prefix = line:match("(%S+)$")
    local trailingSpace = line:match("%s$") ~= nil
    if field and field.names then -- a name to mail: the people we can mail, the whole line replaced
        local low = utf8lower(line)
        for _, name in ipairs(field.names()) do
            if name ~= line and utf8lower(name):sub(1, #low) == low then push(name, "phrase") end
        end
        return out
    end
    if field and field.numeric then return out end
    if line:match("^%s*$") then
        if field then return out end -- the quick phrases are chat
        for _, p in ipairs(quickPhrases()) do push(p, "phrase") end
        return out
    end
    if not prefix or trailingSpace then return out end
    local low = utf8lower(prefix)
    -- 1. Learned words from the player's own messages (newest first).
    for _, w in ipairs(K.Learns() and savedWords() or {}) do
        if #w > #prefix and utf8lower(w):sub(1, #low) == low then push(w, "word") end
    end
    -- 2. Recent whispers and current target name.
    for _, name in ipairs(whispers) do
        if #name > #prefix and utf8lower(name):sub(1, #low) == low then push(name, "word") end
    end
    -- (UnitName, guarded: the realm of another player is not wanted in the line, and names can be secret)
    local tName
    if UnitIsPlayer and UnitName and plain(UnitIsPlayer("target")) then
        local ok, name = pcall(UnitName, "target")
        tName = ok and plain(name) or nil
    end
    if type(tName) == "string" and #tName > #prefix and utf8lower(tName):sub(1, #low) == low then
        push(tName, "word")
    end
    -- 3. Built-in vocabulary (suggestion language first, then English fallback).
    local lang = suggestionLanguage()
    for _, w in ipairs(DICT[lang] or DICT.en) do
        if #w > #prefix and utf8lower(w):sub(1, #low) == low then push(w, "word") end
    end
    if lang ~= "en" then
        for _, w in ipairs(DICT.en) do
            if #w > #prefix and utf8lower(w):sub(1, #low) == low then push(w, "word") end
        end
    end
    return out
end

local frame, owner, ring
local moved, anchorBox = false, nil
local CHAT_GAP = 10
local rows = {}       -- rows[r] = { button, ... }, the suggestion row is 1, key rows 2..6, bottom controls 7
local suggestBar = {} -- the 4 suggestion / quick-phrase buttons
local suggestions = {}
local clickers = {}   -- action -> the unseen button a binding clicks
local pool = {}       -- pool[r] = the key buttons of a row, shown or not
local row, col = 3, 1
local channel         -- { type, target, label }
local held, wait
local pressed         -- A is down on a key: { wait, done } until it is let go
local bound = false
local TYPE_HERE, DONE = "Type here...", "Done"

local function say(message)
    print("|cff66ccffMonra - Libraries:|r " .. message)
end

local function inCombat()
    return InCombatLockdown ~= nil and InCombatLockdown() and true or false
end

local function padStyle()
    return MonraGamepad ~= nil and MonraGamepad.IsGamepadStyle()
end

---------------------------------------------------------------------------
-- Where a line can go
---------------------------------------------------------------------------

-- (the game's own words, in the client's language)
local NAMES = { SAY = { "CHAT_MSG_SAY", "Say" }, YELL = { "CHAT_MSG_YELL", "Yell" },
    EMOTE = { "CHAT_MSG_EMOTE", "Emote" }, PARTY = { "CHAT_MSG_PARTY", "Party" }, RAID = { "CHAT_MSG_RAID", "Raid" },
    INSTANCE_CHAT = { "INSTANCE_CHAT", "Instance" }, GUILD = { "CHAT_MSG_GUILD", "Guild" },
    OFFICER = { "CHAT_MSG_OFFICER", "Officer" }, WHISPER = { "CHAT_MSG_WHISPER_INFORM", "Whisper" } }

local function word(global, fallback)
    local value = _G[global]
    return type(value) == "string" and not value:find("%%") and value or fallback
end

local function label(type_, target)
    local name = NAMES[type_] and word(NAMES[type_][1], NAMES[type_][2]) or type_
    if type_ == "WHISPER" then return word("WHISPER", name) .. ": " .. tostring(target) end
    if type_ == "CHANNEL" then
        local channelName = GetChannelName and plain(select(2, GetChannelName(target)))
        return channelName and (target .. ". " .. channelName) or ("Channel " .. tostring(target))
    end
    return name
end

function K.Channels()
    local out = {}
    local function add(type_, target)
        out[#out + 1] = { type = type_, target = target, label = label(type_, target) }
    end
    add("SAY")
    if IsInGroup and IsInGroup() then add("PARTY") end
    if IsInRaid and IsInRaid() then add("RAID") end
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then add("INSTANCE_CHAT") end
    if IsInGuild and IsInGuild() then add("GUILD") end
    local seen = {}
    for _, name in ipairs(whispers) do
        seen[name] = true
        add("WHISPER", name)
    end
    local target = UnitIsPlayer and plain(UnitIsPlayer("target")) and not plain(UnitIsUnit("target", "player"))
        and GetUnitName and plain(GetUnitName("target", true))
    if target and not seen[target] then add("WHISPER", target) end
    add("YELL")
    add("EMOTE")
    if GetChannelList then
        local list = { GetChannelList() }
        for i = 1, #list, 3 do
            if not plain(list[i + 2]) and plain(list[i]) then add("CHANNEL", list[i]) end
        end
    end
    return out
end

local function same(a, b)
    return a and b and a.type == b.type and tostring(a.target) == tostring(b.target)
end

local function remember(name)
    name = plain(name)
    if type(name) ~= "string" or name == "" then return end
    for i = #whispers, 1, -1 do
        if whispers[i] == name then table.remove(whispers, i) end
    end
    table.insert(whispers, 1, name)
    whispers[6] = nil
end
K.Remember = remember

function K.Channel() return channel end

local function choose(wanted)
    local list = K.Channels()
    for _, entry in ipairs(list) do
        if same(entry, wanted) then
            channel = entry
            return
        end
    end
    -- a whisper to someone new, or officer chat read off the game's box
    if wanted and (wanted.type == "OFFICER" or (wanted.type == "WHISPER" and wanted.target)) then
        channel = { type = wanted.type, target = wanted.target, label = label(wanted.type, wanted.target) }
        return
    end
    channel = list[1]
end

---------------------------------------------------------------------------
-- The line
---------------------------------------------------------------------------

function K.Text() return text end

-- A plate with its corners cut, so it reads as rounded with no texture of its own. In bands that do not overlap: a
-- see-through colour would otherwise add up where they cross.
local BANDS = { -- corner cut, distance from the edge, height
    { 3, 0, 1 }, { 1, 1, 2 } }
local function plate(parent, layer, sub, inset)
    local pieces = {}
    local function piece()
        local t = parent:CreateTexture(nil, layer, nil, sub)
        pieces[#pieces + 1] = t
        return t
    end
    for _, end_ in ipairs({ { "TOP", -1 }, { "BOTTOM", 1 } }) do
        for _, band in ipairs(BANDS) do
            local t = piece()
            local x, y = inset + band[1], end_[2] * (inset + band[2])
            t:SetPoint(end_[1] .. "LEFT", x, y)
            t:SetPoint(end_[1] .. "RIGHT", -x, y)
            t:SetHeight(band[3])
        end
    end
    local middle = piece()
    middle:SetPoint("TOPLEFT", inset, -inset - 3)
    middle:SetPoint("BOTTOMRIGHT", -inset, inset + 3)
    return pieces
end

local function fill(pieces, color, alpha)
    for _, t in ipairs(pieces) do MonraTheme.Fill(t, color, alpha) end
end

local WHITE, BLACK = { 1, 1, 1 }, { 0, 0, 0 }

local function strip(parent, color, alpha, point, other, y)
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetColorTexture(color[1], color[2], color[3], alpha)
    t:SetPoint(point, 3, y)
    t:SetPoint(other, -3, y)
    t:SetHeight(1)
    return t
end

-- The kinds of key: letters stand out; signs and the language's own letters step back; Done is the accent.
local function dress(b, kind)
    local style = MonraTheme.STYLE
    local accent = kind == "done" or kind == "on"
    fill(b.edge, accent and style.trim or BLACK, accent and 0.9 or 0.55)
    fill(b.bg, style.panel, 1)
    local light = (kind == "key" and 0.035) or (kind == "control" and 0.015) or (kind == "tag" and 0.01) or 0
    fill(b.light, accent and style.trim or WHITE, accent and 0.22 or light)
    b.top:SetShown(kind ~= "tag")
    MonraTheme.Text(b.text, (kind == "extra" or kind == "close") and style.dim or kind == "tag" and style.heading
        or WHITE)
end

local function button(parent, width, height, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.edge = plate(b, "BACKGROUND", -3, 0)
    b.bg = plate(b, "BACKGROUND", -2, 1)
    b.light = plate(b, "BACKGROUND", -1, 1)
    b.top = strip(b, WHITE, 0.09, "TOPLEFT", "TOPRIGHT", -1)
    local over = b:CreateTexture(nil, "HIGHLIGHT")
    over:SetPoint("TOPLEFT", 1, -1)
    over:SetPoint("BOTTOMRIGHT", -1, 1)
    over:SetColorTexture(1, 1, 1, 0.1)
    b.over = over
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    b.text:SetPoint("CENTER")
    b.text:SetFont(fontFile(), 20, "")
    b:SetScript("OnClick", onClick)
    return b
end

-- a line round a frame, `out` pixels outside it
local function outline(parent, color, alpha, out, thick, layer)
    for _, edge in ipairs({ { "TOPLEFT", -1, 1, "TOPRIGHT", 1, 1, true }, { "BOTTOMLEFT", -1, -1, "BOTTOMRIGHT", 1, -1, true },
        { "TOPLEFT", -1, 1, "BOTTOMLEFT", -1, -1 }, { "TOPRIGHT", 1, 1, "BOTTOMRIGHT", 1, -1 } }) do
        local line = parent:CreateTexture(nil, layer or "OVERLAY")
        MonraTheme.Fill(line, color, alpha)
        line:SetPoint(edge[1], edge[2] * out, edge[3] * out)
        line:SetPoint(edge[4], edge[5] * out, edge[6] * out)
        if edge[7] then line:SetHeight(thick) else line:SetWidth(thick) end
    end
end

-- puts the current page on the buttons; a row with fewer or more keys than usual has wider or narrower ones
local function layout()
    local all = pages()
    at = (at - 1) % #all + 1
    local width = COLS * KEY_W + (COLS - 1) * GAP
    local letters = ALT[K.Language()]
    for r = 1, 5 do
        local keys = all[at][r] or {}
        local each = (width - (#keys - 1) * GAP) / #keys
        rows[r + 1] = {}
        for c = 1, MOST do
            local b, key = pool[r][c], keys[c]
            b:SetShown(key ~= nil)
            if key then
                rows[r + 1][c] = b
                b.value = shift and upper(key) or key
                local alt = at == 1 and letters and letters[key]
                b.alt = alt and (shift and upper(alt) or alt) or nil
                b.hint:SetText(b.alt or "")
                b.text:SetText(b.value == "|" and "||" or b.value)
                b.left, b.width = (c - 1) * (each + GAP), each
                local extra = r == 5 and at == 1
                b:SetSize(each, r == 5 and EXTRA_H or KEY_H)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", PAD + b.left, r == 5 and -EXTRA_TOP or -KEY_TOP - (r - 1) * (KEY_H + GAP))
                b.text:SetFont(fontFile(), extra and 16 or 20, "")
                dress(b, (extra or at == 1 and r > 1 and key:match("^%p$")) and "extra" or "key")
            end
        end
    end
    local top = all[at][5] and CONTROL_TOP or CONTROL_TOP - EXTRA_H - 6
    for _, b in ipairs(rows[7]) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", PAD + b.left, -top)
    end
    frame:SetHeight(top + KEY_H + PAD)
    if row < 7 and not (rows[row] and #rows[row] > 0) then row = row - 1 end
    if rows[row] and #rows[row] > 0 then col = math.min(col, #rows[row]) end
end

local function refreshSuggestions()
    suggestions = K.Suggestions(text)
    if not frame then return end
    local width = COLS * KEY_W + (COLS - 1) * GAP
    local count = #suggestions
    local active = {}
    if count > 0 then
        local each = (width - (count - 1) * GAP) / count
        for i = 1, SUGGEST_COUNT do
            local b, entry = suggestBar[i], suggestions[i]
            b:SetShown(entry ~= nil)
            if entry then
                b.suggestIndex = i
                b.value = entry.text
                b.kind = entry.kind
                b.left, b.width = (i - 1) * (each + GAP), each
                b:SetSize(each, SUGGEST_H)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", PAD + b.left, -SUGGEST_TOP)
                b.text:SetText((entry.text:gsub("|", "||")))
                dress(b, "tag")
                if entry.kind ~= "phrase" then MonraTheme.Text(b.text, MonraTheme.STYLE.text) end
                active[#active + 1] = b
            end
        end
    else
        for i = 1, SUGGEST_COUNT do suggestBar[i]:Hide() end
    end
    rows[1] = active
    if row == 1 and #active == 0 then
        row, col = 2, 1
    elseif row == 1 then
        col = math.min(col, #active)
    end
end

local shownAt, shownLang, shownShift
local function refresh()
    if not frame then return end
    local shown = text
    if shown == "" then
        frame.line:SetText(field and TYPE_HERE or "Type a message...")
        frame.line:SetJustifyH("LEFT")
        MonraTheme.Text(frame.line, MonraTheme.STYLE.dim)
    else
        frame.line:SetText(shown:gsub("|", "||") .. "_")
        -- a long line shows its end, where the typing is
        local need = frame.line.GetStringWidth and frame.line:GetStringWidth()
        frame.line:SetJustifyH(type(need) == "number" and need > COLS * KEY_W and "RIGHT" or "LEFT")
        MonraTheme.Text(frame.line, MonraTheme.STYLE.text)
    end
    local title = field and field.title or channel and channel.label or ""
    frame.channel:SetText((title:gsub(":%s*$", "")))
    frame.send.text:SetText(field and word("DONE", DONE) or word("SEND_LABEL", "Send"))
    local lang = K.Language()
    if shownAt ~= at or shownLang ~= lang or shownShift ~= shift then
        layout()
        shownAt, shownLang, shownShift = at, lang, shift
    end
    refreshSuggestions()
    for _, b in ipairs(rows[#rows]) do
        local on = (b.id == "shift" and shift) or (b.id == "symbols" and at > 1)
        dress(b, on and "on" or b.id == "send" and "done" or b.id == "close" and "close" or "control")
    end
end

-- the field may change under us (the real keyboard, a recipient picked with the mouse): edit what it holds now
local function read()
    if not field then return end
    local now = plain(field.box:GetText())
    if type(now) == "string" then text = now end
end

-- what is typed goes into the field at once; the field may cut it to its own length
local function write()
    if not field then return end
    local box = field.box
    box:SetText(text)
    -- SetText tells the window the player did not type this: our own boxes are told again that they did
    local typed = box.monraField and box:GetScript("OnTextChanged")
    if typed then
        local ok, err = pcall(typed, box, true)
        if not ok and geterrorhandler then geterrorhandler()(err) end
    end
    read()
end

function K.AcceptSuggestion(index)
    read()
    local list = K.Suggestions(text)
    local entry = list[index]
    if not entry then return false end
    local piece
    if entry.kind == "phrase" then
        piece = entry.text
    else
        local base = text:gsub("(%S+)$", "")
        piece = base .. entry.text .. " "
    end
    if #piece > LIMIT then return false end
    text = piece
    shift = false
    if field then field.fresh = false end
    write()
    refresh()
    return true
end

local function add(piece)
    if field and field.numeric then
        if not piece:match("^%d+$") then return end
        if field.fresh then text = "" end -- the first digit replaces the number, as with the field's highlight
    end
    if field then field.fresh = false end
    if #text + #piece > (field and FIELD_LIMIT or LIMIT) then return end
    text = text .. piece
end

local function backspace()
    if field then field.fresh = false end
    text = text:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
end

function K.Send()
    if field then
        -- the field already has it; one that takes it only on Enter is told Enter was pressed
        local box = field.box
        local enter = box.monraEnterCommits and box:GetScript("OnEnterPressed")
        if enter then
            local ok, err = pcall(enter, box)
            if not ok and geterrorhandler then geterrorhandler()(err) end
        end
        return K.Close()
    end
    if not channel then return end
    local line = text:match("^%s*(.-)%s*$")
    if line == "" then return K.Close() end
    if line:sub(1, 1) == "/" then return say("slash commands do not work from this keyboard.") end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        return say("the game has locked addon chat here. Your line is kept.")
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    local ok, err = pcall(send, line, channel.type, nil, channel.target)
    if not ok then return say("could not send: " .. tostring(err)) end
    if channel.type == "WHISPER" then remember(channel.target) end
    -- private lines are not learned from: suggestions can be seen over the player's shoulder or on a stream
    if channel.type ~= "WHISPER" and channel.type ~= "OFFICER" then learnWords(line) end
    text, shift = "", false
    K.Close()
end

---------------------------------------------------------------------------
-- The highlight
---------------------------------------------------------------------------

local function focused() return rows[row] and rows[row][col] end

local function mark(widget, key, opts)
    if MonraGamepad and MonraGamepad.MarkButton then MonraGamepad.MarkButton(widget, key, opts) end
end

local markedKey
local function stand()
    if markedKey then mark(markedKey, nil) markedKey = nil end
    local b = focused()
    if not (b and padStyle()) then
        ring:Hide()
        return
    end
    ring:ClearAllPoints()
    ring:SetPoint("TOPLEFT", b, "TOPLEFT") -- on the key itself: only its glow reaches into the gap
    ring:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT")
    ring:Show()
    -- the bottom row already names its own buttons
    if row < #rows then
        mark(b, "PAD1", { size = 18, point = "BOTTOMRIGHT", x = -7, y = 8 })
        markedKey = b
    end
end

function K.Focused() return focused() end

local function middle(b) return b.left + b.width / 2 end

function K.Move(direction)
    if not K.IsOpen() or not focused() then return end
    if direction == "LEFT" or direction == "RIGHT" then
        col = (col - 1 + (direction == "LEFT" and -1 or 1)) % #rows[row] + 1
    else
        -- up and down go to the key nearest above or below, skipping an empty suggestion row
        local x = middle(focused())
        local step = direction == "UP" and -1 or 1
        for _ = 1, #rows do
            row = (row - 1 + step) % #rows + 1
            if rows[row] and #rows[row] > 0 then break end
        end
        local best, distance = 1, nil
        for i, b in ipairs(rows[row]) do
            local d = math.abs(middle(b) - x)
            if not distance or d < distance then best, distance = i, d end
        end
        col = best
    end
    stand()
end

-- A key or a control: "type" presses the highlighted one.
function K.Press(action)
    read()
    if action == "type" then
        local b = focused()
        if not b then return end
        if b.suggestIndex then
            local accepted = K.AcceptSuggestion(b.suggestIndex)
            -- a second press of A then only adds a space, never a stray digit or letter
            if accepted then
                for i, control in ipairs(rows[#rows]) do
                    if control.id == "space" then row, col = #rows, i end
                end
            end
            stand()
            return accepted
        end
        if b.id then return K.Press(b.id) end
        add(b.value)
        shift = false -- one capital, as on a phone
        write()
    elseif action == "alt" then
        local b = focused()
        if not (b and b.alt) then return end
        add(b.alt)
        shift = false
        write()
    elseif action == "take" then
        K.AcceptSuggestion(1)
        stand()
        return
    elseif action == "space" then add(" ") write()
    elseif action == "back" then backspace() write()
    elseif action == "shift" then shift = not shift
    elseif action == "symbols" then at = at + 1
    elseif action == "send" then return K.Send()
    elseif action == "close" then return K.Close()
    elseif action == "next" or action == "previous" then
        if field then
            if field.step then field.step(action == "next" and 1 or -1) end
            return
        end
        local list, at = K.Channels(), 1
        for i, entry in ipairs(list) do
            if same(entry, channel) then at = i end
        end
        channel = list[(at - 1 + (action == "next" and 1 or -1)) % #list + 1]
    elseif action == "UP" or action == "DOWN" or action == "LEFT" or action == "RIGHT" then
        return K.Move(action)
    end
    refresh()
    -- the suggestion row may have changed under the highlight
    if frame then stand() end
end

---------------------------------------------------------------------------
-- The pad
---------------------------------------------------------------------------

local function unbind()
    held, pressed = nil, nil
    if bound and not inCombat() then
        ClearOverrideBindings(owner)
        bound = false
    end
end

local function bind()
    if inCombat() or not (SetOverrideBindingClick and ClearOverrideBindings) then return end
    ClearOverrideBindings(owner)
    for _, binding in ipairs(BINDINGS) do
        SetOverrideBindingClick(owner, true, binding[1], clickers[binding[2]]:GetName())
    end
    bound = true
end

-- The game binds its own buttons again when its focus moves, which can land on top of ours.
local function overridden()
    if not (bound and GetBindingAction) then return false end
    local now = GetBindingAction("PAD1", true)
    return now ~= nil and now ~= "CLICK " .. clickers.type:GetName() .. ":LeftButton"
end

local function makeClicker(action, repeats)
    local b = CreateFrame("Button", "MonraKeyboardPad" .. action, UIParent)
    b:SetSize(1, 1)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -20, 20)
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetScript("OnClick", function(_, _, down)
        if action == "type" then
            -- a tap types on the release; held, the corner letter goes in instead (the timer below)
            if down then
                pressed = { wait = HOLD }
            else
                -- (a release with no press of ours types nothing: A may still be down from picking the field)
                local done = not pressed or pressed.done
                pressed = nil
                if not done then K.Press(action) end
            end
        elseif repeats then
            held, wait = down and action or nil, REPEAT_AFTER
            if down then K.Press(action) end
        elseif not down then
            -- (on the release: the game then never gets the other half of the press that closed us)
            K.Press(action)
        end
    end)
    clickers[action] = b
end

local function marks()
    local pad = padStyle()
    for _, b in ipairs(rows[#rows]) do
        mark(b, pad and b.pad or nil, { size = 20, point = "LEFT", x = 13, y = 0 })
        b.text:ClearAllPoints()
        b.text:SetPoint("CENTER", pad and 10 or 0, 0)
    end
    mark(frame.previous, pad and "PADLSHOULDER" or nil, { size = 26, point = "CENTER", x = 0, y = 0 })
    mark(frame.next, pad and "PADRSHOULDER" or nil, { size = 26, point = "CENTER", x = 0, y = 0 })
    mark(suggestBar[1], pad and "PADRSTICK" or nil, { size = 18, point = "LEFT", x = 11, y = 0 })
    frame.previous.text:SetText(pad and "" or "<")
    frame.next.text:SetText(pad and "" or ">")
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

-- the chat line comes back and the field lets go of the keyboard
local function endField()
    if not field then return end
    local box = field.box
    local keep = field.keepFocus
    field, text, chatDraft = nil, chatDraft or "", nil
    if not keep and box.HasFocus and box:HasFocus() then box:ClearFocus() end
end

local function build()
    local style = MonraTheme.STYLE
    local width = COLS * KEY_W + (COLS - 1) * GAP
    frame = CreateFrame("Frame", "MonraKeyboardFrame", UIParent)
    frame:Hide()
    frame:SetSize(width + 2 * PAD, CONTROL_TOP + KEY_H + PAD)
    frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        moved = true
    end)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    MonraTheme.Fill(bg, style.bg, 0.95)
    for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = frame:CreateTexture(nil, "BORDER")
        MonraTheme.Fill(line, style.trim)
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        if edge[3] then line:SetHeight(1) else line:SetWidth(1) end
    end

    -- the channel or the field's name, with LB / RB on either side
    frame.previous = button(frame, 44, HEAD_H, function() K.Press("previous") end)
    frame.previous:SetPoint("TOPLEFT", PAD, -PAD)
    frame.next = button(frame, 44, HEAD_H, function() K.Press("next") end)
    frame.next:SetPoint("TOPRIGHT", -PAD, -PAD)
    for _, side in ipairs({ frame.previous, frame.next }) do
        side.text:SetFont(fontFile(), 16, "")
        dress(side, "control")
    end
    frame.channel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.channel:SetPoint("TOP", 0, -PAD - 5)
    MonraTheme.Text(frame.channel, style.heading)

    -- the line: a sunken well with a rim of the accent
    local well = CreateFrame("Frame", nil, frame)
    well:SetPoint("TOPLEFT", PAD, -FIELD_TOP)
    well:SetSize(width, FIELD_H)
    local sunk = well:CreateTexture(nil, "BACKGROUND")
    sunk:SetAllPoints()
    MonraTheme.Fill(sunk, style.field)
    local shade = well:CreateTexture(nil, "BORDER")
    shade:SetColorTexture(0, 0, 0, 0.45)
    shade:SetPoint("TOPLEFT")
    shade:SetPoint("TOPRIGHT")
    shade:SetHeight(3)
    outline(well, style.trim, 0.55, 0, 1)
    frame.line = well:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    frame.line:SetPoint("LEFT", well, "LEFT", 10, 0)
    frame.line:SetPoint("RIGHT", well, "RIGHT", -10, 0)
    frame.line:SetFont(fontFile(), 18, "")
    frame.line:SetWordWrap(false)

    rows[1] = {}
    for i = 1, SUGGEST_COUNT do
        local b = button(frame, KEY_W, SUGGEST_H, function()
            K.AcceptSuggestion(i)
            stand()
        end)
        b.suggestIndex = i
        b.text:SetFont(fontFile(), 13, "")
        b.text:SetWordWrap(false)
        b:Hide()
        suggestBar[i] = b
    end
    for r = 1, 5 do
        pool[r], rows[r + 1] = {}, {}
        for c = 1, MOST do
            local b = button(frame, KEY_W, KEY_H, function(_, mouse)
                row, col = r + 1, c
                K.Press(mouse == "RightButton" and "alt" or "type")
                stand()
            end)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b.hint = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            b.hint:SetPoint("TOPRIGHT", -4, -2)
            b.hint:SetFont(fontFile(), 15, "")
            MonraTheme.Text(b.hint, MonraTheme.STYLE.heading)
            pool[r][c] = b
        end
    end
    local last = 7
    rows[last] = {}
    local total = 0
    for _, control in ipairs(CONTROLS) do total = total + control[3] end
    local unit, left = (width - (#CONTROLS - 1) * GAP) / total, 0
    for i, control in ipairs(CONTROLS) do
        local b = button(frame, control[3] * unit, KEY_H, function() K.Press(control[1]) end)
        b.id, b.pad = control[1], control[4]
        if b.id == "send" then frame.send = b end
        b.left, b.width = left, control[3] * unit
        b:SetPoint("TOPLEFT", PAD + left, -CONTROL_TOP)
        b.text:SetFont(fontFile(), 14, "")
        b.text:SetText(control[5] and word(control[5], control[2]) or control[2])
        if control[1] == "close" then b.over:SetColorTexture(1, 0.3, 0.25, 0.2) end
        rows[last][i] = b
        left = left + b.width + GAP
    end

    ring = CreateFrame("Frame", nil, frame)
    ring:SetFrameLevel(frame:GetFrameLevel() + 5)
    local lift = ring:CreateTexture(nil, "ARTWORK")
    lift:SetAllPoints()
    lift:SetColorTexture(1, 1, 1, 0.1)
    outline(ring, style.trim, 1, 0, 2)
    outline(ring, style.trim, 0.25, 2, 2) -- a soft glow round the line

    owner = CreateFrame("Frame")
    for _, binding in ipairs(BINDINGS) do
        if not clickers[binding[2]] then makeClicker(binding[2], binding[3]) end
    end

    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        if held then
            wait = wait - elapsed
            if wait <= 0 then
                wait = REPEAT_EVERY
                K.Press(held)
            end
        end
        if pressed and not pressed.done then
            pressed.wait = pressed.wait - elapsed
            local b = focused()
            if pressed.wait <= 0 and b and b.alt then
                pressed.done = true
                K.Press("alt")
            end
        end
        since = since + elapsed
        if since < 0.1 then return end
        since = 0
        if padStyle() then
            if not bound or overridden() then bind() end
        elseif bound then
            unbind()
            stand()
            marks()
        end
    end)
    frame:SetScript("OnHide", function()
        unbind()
        endField()
    end)
    if MonraScale then MonraScale.Register(frame) end
end

local function frameBounds(f)
    if not (f and f.IsShown and f:IsShown() and f.GetLeft and f.GetTop and f.GetEffectiveScale) then return nil end
    local l, t, s = f:GetLeft(), f:GetTop(), f:GetEffectiveScale()
    if type(l) ~= "number" or type(t) ~= "number" or type(s) ~= "number" or s <= 0 then return nil end
    return l, t, s
end

-- Anchors the keyboard above the chat frame (including its tabs, top edit box and Monra UI panel) while staying
-- on screen, converting through effective scales so MonraScale never offsets it.
local function placeAboveChat(box)
    if not (frame and UIParent and UIParent.GetEffectiveScale) then return end
    local uiScale = UIParent:GetEffectiveScale()
    local frameScale = frame:GetEffectiveScale()
    if type(uiScale) ~= "number" or uiScale <= 0 or type(frameScale) ~= "number" or frameScale <= 0 then return end
    if not (box and box.IsShown and box:IsShown()) then box = nil end
    local chat = (box and box.chatFrame) or _G.SELECTED_CHAT_FRAME or _G.DEFAULT_CHAT_FRAME or _G.ChatFrame1
    local left, top
    local function include(f)
        local l, t, s = frameBounds(f)
        if not l then return end
        local ul, ut = l * s / uiScale, t * s / uiScale
        if not left or ul < left then left = ul end
        if not top or ut > top then top = ut end
    end
    include(chat)
    local name = chat and chat.GetName and chat:GetName()
    if type(name) == "string" then
        include(_G[name .. "Tab"])
        include(_G[name .. "EditBox"])
    end
    include(box)
    if chat and (chat == _G.ChatFrame1 or chat.isDocked) then include(_G.MonraUI_ChatBlock) end
    if not (left and top) then
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190)
        return
    end
    local w, h = frame:GetWidth(), frame:GetHeight()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local x, y = left, top + CHAT_GAP
    if type(w) == "number" and type(h) == "number" and type(sw) == "number" and type(sh) == "number" then
        local fw, fh = w * frameScale / uiScale, h * frameScale / uiScale
        x = math.max(0, math.min(x, math.max(0, sw - fw)))
        y = math.max(0, math.min(y, math.max(0, sh - fh)))
    end
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x * uiScale / frameScale, y * uiScale / frameScale)
end

function K.IsOpen() return frame ~= nil and frame:IsShown() end

function K.Open(wanted, box)
    if padStyle() and inCombat() then
        say("the keyboard cannot take the controller in a fight.")
        return false
    end
    endField()
    if box ~= nil then anchorBox = box end
    if not frame then build() end
    choose(wanted or channel)
    frame:Show()
    if not moved then placeAboveChat(anchorBox) end
    if padStyle() then bind() end
    refresh()
    marks()
    stand()
    return true
end

function K.Close()
    if not frame then return end
    unbind()
    frame:Hide()
end

-- the mail's three fields: what each is called, and the order LB / RB walk
local MAIL = { "SendMailNameEditBox", "SendMailSubjectEditBox", "SendMailBodyEditBox" }
local TITLES = { SendMailNameEditBox = { "MAIL_TO_LABEL", "To" }, SendMailSubjectEditBox = { "MAIL_SUBJECT_LABEL", "Subject" },
    SendMailBodyEditBox = { "MAIL_LABEL", "Mail" } }

local function mailNames()
    local recipients = _G.MonraUIMail and _G.MonraUIMail.Recipients
    local ok, list = pcall(function() return recipients.Collect() end)
    local out = {}
    for _, entry in ipairs(ok and list or {}) do
        if entry.enabled then out[#out + 1] = entry.target end
    end
    return out
end

local function describe(box)
    local name = box.GetName and box:GetName()
    local title = name and TITLES[name]
    local found = { box = box, fresh = true, title = title and word(title[1], title[2]) or "Text",
        numeric = box.IsNumeric and box:IsNumeric() and true or false }
    for i, other in ipairs(MAIL) do
        if other == name then
            found.step = function(dir)
                local next_ = _G[MAIL[(i - 1 + dir) % #MAIL + 1]]
                if next_ then next_:SetFocus() end
            end
        end
    end
    if name == MAIL[1] then found.names = mailNames end
    return found
end

-- the chat's boxes have their own way in; a forbidden box is not ours to touch
local function fillable(box)
    if not (box and box.GetText and box.SetText) then return false end
    if box.IsForbidden and box:IsForbidden() then return false end
    local name = box.GetName and box:GetName()
    return box.monraField == true or name ~= nil and TITLES[name] ~= nil
end

-- the window the field is part of, to stand beside
local function windowOf(box)
    local f = box
    while f.GetParent and f:GetParent() and f:GetParent() ~= UIParent do f = f:GetParent() end
    return f
end

-- beside the window whose field is filled, so what is typed can be seen there
local function placeBeside(anchor)
    if not anchor then return end
    frame:ClearAllPoints()
    frame:SetPoint("LEFT", anchor, "RIGHT", CHAT_GAP, 0) -- (clamped to the screen)
end

local function openField(box)
    if not frame then build() end
    if not field then chatDraft = text end
    field = describe(box)
    local now = plain(box:GetText())
    text, shift = type(now) == "string" and now or "", false
    if not frame:IsShown() then
        frame:Show()
        if not moved then placeBeside(windowOf(box)) end
        if padStyle() then bind() end
    end
    refresh()
    marks()
    stand()
end

function K.Toggle()
    if K.IsOpen() then return K.Close() end
    return K.Open()
end

---------------------------------------------------------------------------
-- Opening with the game's chat box
---------------------------------------------------------------------------

function K.SetLanguage(id)
    MonraLibrariesDB = MonraLibrariesDB or {}
    MonraLibrariesDB.keyboardLanguage = LAYOUTS[id] and id or nil
    at = 1
    if K.IsOpen() then
        refresh()
        stand()
    end
end

function K.Auto()
    return not (MonraLibrariesDB and MonraLibrariesDB.keyboardAuto == false)
end

function K.SetAuto(on)
    MonraLibrariesDB = MonraLibrariesDB or {}
    MonraLibrariesDB.keyboardAuto = on and true or false
end

-- Where the game's box was going to send: read, never set.
local function channelOf(box)
    local ok, wanted = pcall(function()
        local type_ = box.GetChatType and box:GetChatType() or box:GetAttribute("chatType")
        type_ = plain(type_)
        if not type_ then return nil end
        if type_ == "WHISPER" then return { type = type_, target = plain(box:GetAttribute("tellTarget")) } end
        if type_ == "CHANNEL" then return { type = type_, target = plain(box:GetAttribute("channelTarget")) } end
        return { type = type_ }
    end)
    return ok and wanted or nil
end

-- A key of the real keyboard that opens the chat is down: the player is going to type there.
local function openedByKey()
    if not IsKeyDown then return false end
    local keys = { "ENTER", "NUMPADENTER" }
    if GetBindingKey then
        for _, command in ipairs({ "OPENCHAT", "OPENCHATSLASH", "REPLY", "REPLY2" }) do
            local first, second = GetBindingKey(command)
            for _, key in ipairs({ first, second }) do
                key = key:match("[^%-]+$") or key -- without SHIFT- and the like
                if not key:find("^PAD") then keys[#keys + 1] = key end
            end
        end
    end
    for _, key in ipairs(keys) do
        local ok, down = pcall(IsKeyDown, key)
        if ok and down then return true end
    end
    return false
end

local typed = 0 -- counts the characters typed on the real keyboard

-- Typed into the game's box by hand: ours is in the way. (What was typed on ours stays for the next time.)
function K.OnChatTyped()
    typed = typed + 1
    if K.IsOpen() then K.Close() end
end

---------------------------------------------------------------------------
-- Opening with any other text field
---------------------------------------------------------------------------

local focusedBox
-- The game has no event for a field taking the focus, so it is looked at: every window's fields are found this way.
function K.Watch()
    if field and K.IsOpen() then
        -- the real keyboard or the mouse took over, or the field's window closed: the focus is left where it is
        if not padStyle() then
            field.keepFocus = true
            K.Close()
        elseif field.box.IsVisible and not field.box:IsVisible() then
            K.Close()
        end
    end
    local box = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() or nil
    if box == focusedBox then return end
    focusedBox = box
    if not (box and fillable(box) and K.Auto() and padStyle()) or inCombat() then return end
    if not (field and K.IsOpen()) and openedByKey() then return end
    openField(box)
end

local since = 0
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < 0.1 then return end
    since = 0
    K.Watch()
end)

function K.OnChatFocus(box)
    if not (K.Auto() and padStyle()) or K.IsOpen() or inCombat() or openedByKey() then return end
    local before = typed
    -- a frame later: the game has then bound its own chat buttons, and ours go on top
    C_Timer.After(0.05, function()
        if typed == before and not K.IsOpen() and padStyle() and not inCombat() and box:HasFocus() then
            K.Open(channelOf(box), box)
        end
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("CHAT_MSG_WHISPER")
events:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
events:SetScript("OnEvent", function(_, event, _, sender)
    if event == "PLAYER_LOGIN" then
        for i = 1, NUM_CHAT_WINDOWS or 10 do
            local box = _G["ChatFrame" .. i .. "EditBox"]
            if box and box.HookScript then
                box:HookScript("OnEditFocusGained", K.OnChatFocus)
                box:HookScript("OnChar", K.OnChatTyped)
            end
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- the last moment bindings may change
        if K.IsOpen() then K.Close() end
    else
        remember(sender)
    end
end)
K.events = events
