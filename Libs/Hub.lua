-- Monra Addons: the hub of Monratis' addons. A button in the Esc menu opens one window, made for mouse and keyboard
-- first: the addons' emblems on top; for the picked one its painted page (a few main switches, its own window, what
-- happened last), and behind "All settings" its pages as tabs with a tooltip for each line. A controller walks the
-- same window and gets its buttons drawn on it. An addon fills its pages with MonraHub:Register (see
-- HubSettings.lua); one that did not (an older version) gets its description and a button to its own settings.
local NAME = "Monra Addons"

local ADDONS = {
    { folder = "QuestTrackerPro", quick = { "QTP_ENABLED", "QTP_AUTOACCEPT", "QTP_AUTOTURNIN" }, title = "Quest Buddy", section = "Gameplay", slash = "QUESTTRACKERPRO", arg = "",
        command = "/qb", window = "up", open = "Upgrades",
        about = "Quest tracker with routes, map markers, party progress and dungeon reminders.", slug = "qtp", repo = "QuestTrackerPro" },
    { folder = "WhoWonThat", quick = { "WWT_ROLLWINDOW", "WWT_ROLLBUTTONS", "WWT_AUTOJUNK" }, title = "Who Won That", section = "Gameplay", slash = "WHOWONTHAT", arg = "options",
        command = "/wwt", window = "book", open = "Loot book",
        about = "Every loot roll live, who won it, auto rolls and a dungeon loot summary.", slug = "who-won-that", repo = "WhowonThat" },
    { folder = "MonraUI", quick = { "MUI_easybags", "MUI_experimental", "MUI_gamepad" }, title = "Monra UI", section = "Gameplay", slash = "MONRAUI", arg = "", command = "/mui",
        window = "", open = "Open",
        about = "Our own interface in modules. The bags are finished; the rest is experimental, one by one in All settings.",
        slug = "monra-ui-replacement", repo = "WowForeverMonraBags" },
    { folder = "MonraUIBags", quick = { "MONRABAG_autoSellJunk", "MONRABAG_autoRepair", "MONRABAG_hideBagSlots" }, title = "Bags", section = "Gameplay", slash = "MONRABAGSYSTEM",
        arg = "options", command = "/eb", window = "", open = "Open bags",
        about = "Bags and bank in one window: categories, auto-sell junk and auto-repair.",
        slug = "monra-ui-replacement", repo = "WowForeverMonraBags" },
    { folder = "MonraUtilities", quick = { "MU_mount", "MU_pad" }, private = true, title = "Utilities", section = "Tools & Social", slash = "MONRAUTILITIES", arg = "",
        command = "/mu", window = "", open = "Open tools",
        about = "Mount trinkets, disenchanting by price, tailoring and hunter helpers." },
    { folder = "PrivateFriendsList", quick = { "PFL_opt_toasts", "PFL_opt_sound", "PFL_opt_withfriends" }, private = true, title = "Private Friends List", section = "Tools & Social",
        slash = "PRIVATEFRIENDSLIST", arg = "options", command = "/pfl", window = "", open = "Friend list",
        about = "Your own friend list: who is online, on which character and where." },
}

-- there in the AddOns folder, loaded or not
local function installed(folder)
    local exists = C_AddOns and C_AddOns.DoesAddOnExist
    if exists then return exists(folder) and true or false end
    local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    return get and get(folder, "Title") ~= nil or false
end

-- the private addons are listed only for who has them
for i = #ADDONS, 1, -1 do
    if ADDONS[i].private and not installed(ADDONS[i].folder) then table.remove(ADDONS, i) end
end

-- the settings every Monra addon follows: last in the list, its own button below the addon's page instead of an emblem
local TILES = #ADDONS
ADDONS[#ADDONS + 1] = { folder = "MonraLibraries", shared = true, title = "All addons", section = "Settings",
    command = "/mlib size", about = "" }

-- [folder] = { into =, page = }: an addon whose settings are a page of another's, so it has no tab of its own
local folded = {}

local CURSE = "https://www.curseforge.com/wow/addons/"
local GITHUB = "https://github.com/Monratis/" -- CurseForge has no comments on addon pages: reports go to the issues

local Hub = { addons = ADDONS, builders = {}, models = {}, pageOf = {}, info = {} }
MonraHub = Hub

local WIDTH, HEIGHT = 1160, 780
local LEFT = 32 -- where the content starts
local BODY = WIDTH - 2 * LEFT - 20 -- the lines of a page: the whole window, the help is a tooltip
local WIDE = BODY -- the most a page an addon draws itself can take
local ROW = 44
local HEAD = 54 -- the title, search and close
local TOP = 114 -- with the row of addons under them
local FOOT, RIBBON = 52, 48 -- the buttons at the bottom; the news above them on an addon's page
local BANNER = 84 -- the painted strip over the settings
local TAB, TAB_GAP = 34, 4
local TITLE_FONT = "QuestFont_Super_Huge" -- the game's own fonts, so every language of the client reads
local Theme = MonraTheme
local STYLE = Theme.STYLE
local CloseOnEscape = MonraErrors and MonraErrors.CloseOnEscape
-- the word "Monra" is in the colour of the character's class wherever the name is written
local TITLE = NAME
do
    local r, g, b = Theme.ClassColor()
    if r then
        TITLE = ("|cff%02x%02x%02xMonra|r Addons"):format(
            math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
    end
end
local DIM = STYLE.muted -- the hub's secondary text: brighter than the shared one, to read at a glance
local GOLD, GOLD_TEXT = STYLE.trim, STYLE.heading -- the lines and headings: gold under Monra, else the theme's
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local LOGO = "Interface\\AddOns\\MonraLibraries\\icon.tga"
local MEDIA = "Interface\\AddOns\\MonraLibraries\\Media\\" -- icons of the public addons, for who lacks them
-- the game's own loading screens behind each addon (as on the Loot Book's cards): the painting between their title
-- and loading bar, a little over two units wide for one high
local SCREEN = "Interface\\Glues\\LoadingScreens\\LoadScreen"
local ART = { QuestTrackerPro = SCREEN .. "WailingCaverns", WhoWonThat = SCREEN .. "ZulFarrak",
    MonraUIBags = SCREEN .. "DeadMines", MonraUI = SCREEN .. "Stratholme", MonraUtilities = SCREEN .. "Gnomeregan",
    PrivateFriendsList = SCREEN .. "DireMaul", MonraLibraries = SCREEN .. "Maraudon" }
local ART_SHAPE, ART_TOP, ART_BOTTOM = 2.26, 0.23, 0.82

-- One addon's error costs its own line, not the window: it goes to the error handler. Returns whether it ran, then
-- what it returned.
local function try(fn, ...)
    local ok, value = pcall(fn, ...)
    if not ok and geterrorhandler then geterrorhandler()(value) end
    return ok, value
end

local function metadata(folder, field)
    local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    return get and get(folder, field)
end

local function isLoaded(folder)
    if folder == "MonraLibraries" then return true end -- this very code
    local check = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return check and check(folder) and true or false
end

local function fill(texture, color, alpha)
    Theme.Fill(texture, color, alpha)
end

local function background(frame, color, alpha)
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    fill(texture, color, alpha)
    return texture
end

local function rect(parent, layer, color, alpha, x, y, width, height)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetPoint("TOPLEFT", x, -y)
    texture:SetSize(width, height)
    fill(texture, color, alpha)
    return texture
end

-- a soft fade of one color; games without gradients get it flat and faint
local fades = setmetatable({}, { __mode = "k" })
local function fade(texture, color, fromAlpha, toAlpha, direction)
    fades[texture] = { color, fromAlpha, toAlpha, direction }
    texture:SetColorTexture(1, 1, 1, 1)
    if texture.SetGradient and CreateColor then
        texture:SetGradient(direction or "VERTICAL", CreateColor(color[1], color[2], color[3], fromAlpha),
            CreateColor(color[1], color[2], color[3], toAlpha))
    else
        texture:SetColorTexture(color[1], color[2], color[3], (fromAlpha + toAlpha) / 2)
    end
end
Theme.OnChanged(function()
    for texture, at in pairs(fades) do fade(texture, at[1], at[2], at[3], at[4]) end
end)

-- the 1 unit lines, kept at one screen pixel or more when the windows are scaled down
local lines = setmetatable({}, { __mode = "k" })
local function thickness(line, frame, upright)
    local px = MonraScale.Get() < 1 and math.max(1, MonraScale.Pixel(frame, 1)) or 1
    if upright then line:SetWidth(px) else line:SetHeight(px) end
end
MonraScale.OnChanged(function()
    for line, at in pairs(lines) do thickness(line, at[1], at[2]) end
end)

local function outline(frame, color, alpha)
    for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = frame:CreateTexture(nil, "BORDER")
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        lines[line] = { frame, not edge[3] }
        thickness(line, frame, not edge[3])
        fill(line, color, alpha)
    end
end

-- every text of the hub a size up: the game's small fonts are too small for a page to be read
local function bigger(region)
    local path, size, flags = region:GetFont()
    if path and size then
        region:SetFont(path, size <= 10 and 13 or size <= 13 and 15 or size + 2, flags or "")
    end
end

local function text(parent, font, color)
    local line = parent:CreateFontString(nil, "OVERLAY", font)
    bigger(line)
    line:SetJustifyH("LEFT")
    Theme.Text(line, color, 1)
    return line
end

-- look: nil (quiet), "primary" (filled: the main action), "accent" (outlined in the class colour)
-- or "flat" (a line of a list: no box)
local function button(parent, label, width, height, onClick, centered, look)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.bg = background(b, STYLE.panel)
    if look ~= "flat" then
        outline(b, look and STYLE.accent or STYLE.border, look == "primary" and 1 or look and 0.7)
    end
    b.label = text(b, "GameFontHighlight", look == "accent" and STYLE.accent or look == "primary" and { 1, 1, 1 } or STYLE.text)
    b.label:SetPoint("LEFT", 10, 0)
    b.label:SetPoint("RIGHT", -8, 0)
    b.label:SetWordWrap(false)
    if centered then b.label:SetJustifyH("CENTER") end
    b.label:SetText(label)
    local function rest()
        if look == "primary" then fill(b.bg, STYLE.strong, 1) else fill(b.bg, STYLE.panel) end
    end
    rest()
    b:SetScript("OnEnter", function(self)
        if look == "primary" then
            fill(self.bg, STYLE.strongHi, 1)
        elseif look then
            fill(self.bg, STYLE.accent, 0.18) -- "accent" and "flat"
        else
            fill(self.bg, STYLE.panelHi)
        end
    end)
    b:SetScript("OnLeave", rest)
    b:SetScript("OnClick", onClick)
    return b
end

-- the icon of a listed addon: its own when loaded, ours for a public one that is not, else the library's logo
local function addonIcon(addon)
    if not addon then return LOGO end
    local own = isLoaded(addon.folder) and metadata(addon.folder, "IconTexture")
    return own or (addon.slug and MEDIA .. addon.folder .. ".tga") or LOGO
end

local function setIcon(texture, addon)
    local there = not addon or isLoaded(addon.folder)
    texture:SetTexture(addonIcon(addon))
    texture:SetDesaturated(not there)
    texture:SetAlpha(there and 1 or 0.5)
end

function Hub:Icon(addon) return addonIcon(addon) end

-- Small, an emblem's "Monra" and ribbon turn to mud: the header shows just the picture in its middle
local EMBLEM = { QuestTrackerPro = true, WhoWonThat = true, MonraUIBags = true, MonraLibraries = true }
local function closeUp(texture, folder)
    if EMBLEM[folder] then texture:SetTexCoord(0.275, 0.725, 0.3, 0.75) end
end

-- Takes `folder`'s tab away: its settings are the page `page` of `into`. For an addon that is a part of another, to
-- call while loading (the window's tabs are made when it first opens).
function Hub:Fold(folder, into, page)
    if self.frame or folded[folder] then return end
    for i = 1, TILES do
        if ADDONS[i].folder == folder then
            table.remove(ADDONS, i)
            TILES = TILES - 1
            folded[folder] = { into = into, page = page }
            return
        end
    end
end

-- `build(api)` records the addon's pages; it runs the first time the addon's tab is opened.
function Hub:Register(folder, build)
    self.builders[folder] = build
    self.models[folder] = nil
end

function Hub:Model(folder)
    local build = self.builders[folder]
    if not build then return end
    if not self.models[folder] then
        local api = MonraHubNewAPI()
        local ok, err = pcall(build, api)
        if not ok then
            geterrorhandler()(err)
            return
        end
        self.models[folder] = api
    end
    return self.models[folder]
end

-- what a line of a page does, in a tooltip above it
local function help(widget, title, body)
    widget:HookScript("OnEnter", function() Hub:Help(title, body, widget) end)
    widget:HookScript("OnLeave", function() Hub:Help() end)
end

-- Without arguments, or for a line with nothing to say: the tooltip of the last one goes away.
function Hub:Help(title, body, owner)
    if not GameTooltip then return end
    if owner and title and body and body ~= "" then
        self.helping = owner
        GameTooltip:SetOwner(owner, "ANCHOR_TOP")
        GameTooltip:SetText(title, GOLD_TEXT[1], GOLD_TEXT[2], GOLD_TEXT[3])
        GameTooltip:AddLine(body, 1, 1, 1, true)
        GameTooltip:Show()
    elseif self.helping then
        if GameTooltip:IsOwned(self.helping) then GameTooltip:Hide() end
        self.helping = nil
    end
end

-- The list of a dropdown: one frame, shared by all of them.
function Hub:ShowMenu(owner, choices, current, pick)
    local menu = self.menu
    if not menu then
        menu = CreateFrame("Frame", nil, self.frame)
        menu:SetFrameStrata("DIALOG")
        menu:EnableMouse(true)
        background(menu, STYLE.panel)
        outline(menu, STYLE.accent, 0.5)
        menu.buttons = {}
        self.menu = menu
    elseif menu:IsShown() and menu.owner == owner then
        menu:Hide()
        return
    end
    menu.owner = owner
    if #choices == 0 then
        menu:Hide()
        return
    end
    local columns = math.ceil(#choices / 14)
    local rows = math.ceil(#choices / columns)
    menu:SetSize(columns * 240 + 2, rows * 26 + 2)
    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
    for i, choice in ipairs(choices) do
        local b = menu.buttons[i]
        if not b then
            b = button(menu, "", 240, 26, function(self) menu:Hide() self.pick() end, false, "flat")
            menu.buttons[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 1 + math.floor((i - 1) / rows) * 240, -1 - ((i - 1) % rows) * 26)
        b.label:SetText(choice.label)
        local color = choice.value == current and STYLE.accent or STYLE.text
        Theme.Text(b.label, color, 1)
        b.pick = function() pick(choice.value) end
        b:Show()
    end
    for i = #choices + 1, #menu.buttons do menu.buttons[i]:Hide() end
    menu:Show()
end

-- One widget per kind of row; each gets `refresh` (value and greyed state) and `height`.
local BUILD = {}

-- the text of a description without the game's color and texture codes
local function plain(value)
    return (tostring(value or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("\n+", " "))
end

-- A change of a setting that needs a reload (row.reload, or the word in its description) brings up the button.
local function noteReload(row, before)
    if row.setting:GetValue() == before then return end
    if row.reload == false then return end -- (its words mention a reload, the change needs none)
    if row.reload or plain(row.tooltip):lower():find("reload", 1, true) then Hub:NeedReload() end
end

local function change(row, value)
    local before = row.setting:GetValue()
    row.setting:SetValue(value)
    noteReload(row, before)
end

-- one line of a page: the name on the left, the control on the right; what it does is in the tooltip
local function cell(parent, row, width)
    local indent = row.applies and 36 or 14
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, ROW)
    f:EnableMouse(true)
    f.bg = background(f, STYLE.text, 0.03)
    f.shade = 0.03
    f:SetScript("OnEnter", function() fill(f.bg, STYLE.accent, 0.08) end)
    f:SetScript("OnLeave", function() fill(f.bg, STYLE.text, f.shade) end)
    f.label = text(f, "GameFontHighlight", STYLE.text)
    f.label:SetPoint("LEFT", indent, 0)
    f.label:SetWidth(width - indent - (row.preview and 310 or 270)) -- (a sound has its speaker beside the list)
    f.label:SetWordWrap(false)
    f.label:SetText(row.name)
    if row.applies then rect(f, "ARTWORK", STYLE.accent, 0.5, 18, 7, 2, ROW - 14) end
    help(f, row.name, row.tooltip)
    f.height = ROW
    return f
end

function BUILD.header(parent, row)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(BODY, 44)
    local label = text(f, "GameFontNormalLarge", STYLE.accent)
    label:SetPoint("BOTTOMLEFT", 2, 12)
    label:SetText(row.name)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("BOTTOMLEFT", 0, 5)
    rule:SetSize(BODY, 1)
    fade(rule, STYLE.accent, 0.7, 0, "HORIZONTAL")
    f.height = 44
    return f
end

local function circle(parent, layer, size)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(CIRCLE)
    t:SetSize(size, size)
    return t
end

-- an on/off switch at the right end of a line; returns it and how to paint it
local function toggle(f, onClick)
    local box = CreateFrame("Button", nil, f)
    box:SetSize(40, 20)
    box:SetPoint("RIGHT", -12, 0)
    local left, right = circle(box, "BACKGROUND", 20), circle(box, "BACKGROUND", 20)
    left:SetPoint("LEFT")
    right:SetPoint("RIGHT")
    local middle = box:CreateTexture(nil, "BACKGROUND")
    middle:SetPoint("LEFT", 10, 0)
    middle:SetSize(20, 20)
    local knob = circle(box, "ARTWORK", 16)
    local word = text(box, "GameFontHighlightSmall", DIM)
    word:SetPoint("RIGHT", box, "LEFT", -10, 0)
    word:SetJustifyH("RIGHT")
    box:SetScript("OnClick", onClick)
    return box, function(on)
        word:SetText(on and "On" or "Off")
        Theme.Text(word, on and { 1, 1, 1 } or DIM, 1)
        local color = on and STYLE.accent or STYLE.border
        Theme.Vertex(left, color, 1)
        Theme.Vertex(right, color, 1)
        fill(middle, color)
        local dot = on and STYLE.bg or DIM
        Theme.Vertex(knob, dot, 1)
        knob:ClearAllPoints()
        knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    end
end

function BUILD.checkbox(parent, row, width)
    local f = cell(parent, row, width)
    local box, paint = toggle(f, function()
        change(row, not row.setting:GetValue())
        Hub:Refresh()
    end)
    help(box, row.name, row.tooltip)
    f.control = box
    f.refresh = function() paint(row.setting:GetValue() and true or false) end
    return f
end

-- a module's line: a click folds and unfolds it, the switch turns everything in it on or off
function BUILD.module(parent, row, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 42)
    f.bg = background(f, STYLE.text, 0.07)
    f.shade = 0.07
    local head = CreateFrame("Button", nil, f)
    head:SetPoint("TOPLEFT")
    head:SetSize(width - 64, 42)
    head:SetScript("OnClick", function()
        row.open = not row.open
        Hub:Refresh()
    end)
    head:SetScript("OnEnter", function() fill(f.bg, STYLE.accent, 0.12) end)
    head:SetScript("OnLeave", function() fill(f.bg, STYLE.text, f.shade) end)
    help(head, row.name, row.tooltip)
    local arrow = text(head, "GameFontHighlight", STYLE.accent)
    arrow:SetPoint("LEFT", 14, 0)
    local label = text(head, "GameFontNormalLarge", STYLE.text)
    label:SetPoint("LEFT", 34, 0)
    label:SetText(row.name)
    local count = text(head, "GameFontHighlightSmall", DIM)
    count:SetPoint("RIGHT", -52, 0) -- clear of the switch and its word
    local box, paint = toggle(f, function()
        local before = {}
        for i, member in ipairs(row:Switches()) do before[i] = member.setting:GetValue() end
        row:SetOn(row:CountOn() == 0)
        for i, member in ipairs(row:Switches()) do noteReload(member, before[i]) end
        Hub:Refresh()
    end)
    f.control, f.switch = head, box
    f.refresh = function()
        local on, all = row:CountOn()
        arrow:SetText(row.open and "v" or ">")
        local hint = all > 1 and on .. " of " .. all .. " on" or ""
        if all > 0 and MonraGamepad and MonraGamepad.IsGamepadStyle() then
            hint = hint .. "   D-pad left / right: off / on"
        end
        count:SetText(hint)
        box:SetShown(all > 0)
        paint(on > 0)
    end
    f.height = 42
    return f
end

function BUILD.dropdown(parent, row, width)
    local f = cell(parent, row, width)
    local b
    b = button(f, "", 250, 30, function()
        Hub:ShowMenu(b, row.options(), row.setting:GetValue(), function(value)
            change(row, value)
            Hub:Refresh()
        end)
    end)
    b:SetPoint("RIGHT", -12, 0)
    help(b, row.name, row.tooltip) -- (a control takes the mouse from its line: it says the same)
    local arrow = text(b, "GameFontHighlightSmall", STYLE.accent)
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetText("v")
    b.label:SetPoint("RIGHT", -22, 0)
    f.control = b
    -- row.preview (a sound setting): a speaker beside the list plays the choice that is set
    if row.preview then
        local play = button(f, "", 30, 26, row.preview)
        play:SetPoint("RIGHT", b, "LEFT", -6, 0)
        local icon = play:CreateTexture(nil, "ARTWORK")
        icon:SetTexture("Interface\\Common\\VoiceChat-Speaker")
        icon:SetSize(16, 16)
        icon:SetPoint("CENTER")
        help(play, row.name, row.tooltip)
        f.preview = play
    end
    f.refresh = function()
        local value, shown = row.setting:GetValue(), ""
        for _, choice in ipairs(row.options()) do
            if choice.value == value then shown = choice.label end
        end
        b.label:SetText(shown)
    end
    return f
end

local function slide(f, range, onValue)
    local slider = CreateFrame("Slider", nil, f)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(120, 16)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetSize(120, 4)
    fill(track, STYLE.border)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(CIRCLE)
    thumb:SetSize(14, 14)
    Theme.Vertex(thumb, STYLE.accent, 1)
    slider:SetThumbTexture(thumb)
    slider:SetMinMaxValues(range.min, range.max)
    slider:SetValueStep(range.step)
    slider:SetObeyStepOnDrag(true)
    -- (range.onRelease: applied when the mouse lets go, for a value that resizes the window under the cursor)
    local pending
    slider:SetScript("OnValueChanged", function(_, value, byUser)
        if not byUser then return end
        value = range.min + math.floor((value - range.min) / range.step + 0.5) * range.step
        if not range.onRelease then return onValue(value) end
        pending = value
        if range.preview then range.preview(value) end
    end)
    slider:SetScript("OnMouseUp", function()
        local value = pending
        pending = nil
        if value then onValue(value) end
    end)
    return slider
end

function BUILD.slider(parent, row, width)
    local f = cell(parent, row, width)
    local range = row.range
    local number = text(f, "GameFontHighlight", STYLE.text)
    number:SetJustifyH("RIGHT")
    number:SetPoint("RIGHT", -12, 0)
    number:SetWidth(46)
    local function show(value)
        number:SetText(range.format and range.format(value) or tostring(value))
    end
    if range.onRelease then range.preview = show end
    local slider = slide(f, range, function(value)
        change(row, value)
        show(value)
    end)
    slider:SetPoint("RIGHT", -62, 0)
    help(slider, row.name, row.tooltip)
    f.control = slider
    f.refresh = function()
        local value = tonumber(row.setting:GetValue()) or range.min
        slider:SetValue(value)
        show(value)
    end
    return f
end

function BUILD.button(parent, row, width)
    local f = cell(parent, row, width)
    local b = button(f, row.text == row.name and "Run" or row.text, 170, 26, function()
        Hub:Run(row.onClick)
        Hub:Refresh()
    end, true)
    b:SetPoint("RIGHT", -12, 0)
    help(b, row.name, row.tooltip)
    f.control = b
    return f
end

function BUILD.edit(parent, row, width)
    local f = cell(parent, row, width)
    local box = CreateFrame("EditBox", nil, f)
    box.monraField = true -- the pad keyboard may fill it
    box:SetSize(170, 26)
    box:SetPoint("RIGHT", -12, 0)
    background(box, STYLE.panel)
    outline(box, STYLE.border)
    box:SetFontObject("GameFontHighlight")
    bigger(box)
    box:SetTextInsets(8, 8, 0, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function(self) row.set(self:GetText()) end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(row.get() or "")
        self:ClearFocus()
    end)
    help(box, row.name, row.tooltip)
    f.control = box
    f.refresh = function() box:SetText(row.get() or "") end
    return f
end

-- A wide picture of what the settings above do (api.CreatePreviewInitializer): a small caption over a framed stage,
-- the addon's drawing centred in it.
local STAGE_PAD, STAGE_TOP = 14, 26
function BUILD.preview(parent, row, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 1)
    local caption = text(f, "GameFontHighlightSmall", DIM)
    caption:SetPoint("TOPLEFT", 14, -8)
    caption:SetText(row.name)
    local stage = CreateFrame("Frame", nil, f)
    stage:SetPoint("TOPLEFT", 12, -STAGE_TOP)
    stage:SetPoint("BOTTOMRIGHT", -12, 8)
    background(stage, STYLE.text, 0.03)
    outline(stage, STYLE.border)
    local inner = width - 24 - 2 * STAGE_PAD
    local picture = CreateFrame("Frame", nil, stage)
    picture:SetPoint("TOP", 0, -STAGE_PAD)
    picture:SetSize(inner, 1)
    local ok, height, repaint = pcall(row.build, picture, inner)
    if not ok then
        geterrorhandler()(height)
        height, repaint = 1, nil
    end
    local function fit(tall)
        picture:SetHeight(tall)
        f.height = STAGE_TOP + tall + 2 * STAGE_PAD + 8
        f:SetHeight(f.height)
    end
    fit(height or 1)
    f.refresh = function()
        if not repaint then return end
        local fine, new = pcall(repaint)
        if not fine then
            geterrorhandler()(new)
        elseif type(new) == "number" then
            fit(new)
        end
    end
    return f
end

-- A setting picked from pictures (see HubSettings.lua): its name, then one card per choice side by side, each with
-- what the addon draws in it, its label and a short note. The chosen card wears the accent colour; a click picks one.
local CARD_GAP, CARD_PAD = 12, 10

local function drawCard(card, chosen, hovered)
    local color = chosen and STYLE.accent or hovered and DIM or STYLE.border
    for _, edge in ipairs(card.edges) do fill(edge, color, chosen and 1 or 0.8) end
    for _, edge in ipairs(card.inner) do
        edge:SetShown(chosen)
        fill(edge, color, 1)
    end
    fill(card.bg, chosen and STYLE.accent or STYLE.text, chosen and 0.10 or hovered and 0.05 or 0.02)
    local ring = chosen and STYLE.accent or DIM
    Theme.Vertex(card.ring, ring, 1)
    card.dot:SetShown(chosen)
    local text = chosen and STYLE.text or DIM
    Theme.Text(card.label, text, 1)
end

-- the four sides of a 1 pixel frame, `inset` pixels in
local function sides(frame, inset)
    local out = {}
    for _, s in ipairs({ { "TOPLEFT", "TOPRIGHT", true, 1, -1, -1, -1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", true, 1, 1, -1, 1 },
        { "TOPLEFT", "BOTTOMLEFT", false, 1, -1, 1, 1 }, { "TOPRIGHT", "BOTTOMRIGHT", false, -1, -1, -1, 1 } }) do
        local line = frame:CreateTexture(nil, "BORDER")
        line:SetPoint(s[1], s[4] * inset, s[5] * inset)
        line:SetPoint(s[2], s[6] * inset, s[7] * inset)
        if s[3] then line:SetHeight(1) else line:SetWidth(1) end
        out[#out + 1] = line
    end
    return out
end

function BUILD.picture(parent, row, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 1)
    f.bg = background(f, STYLE.text, 0.03)
    f.shade = 0.03
    local title = text(f, "GameFontHighlight", STYLE.text)
    title:SetPoint("TOPLEFT", row.applies and 36 or 14, -10)
    title:SetText(row.name)
    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT")
    head:SetSize(width, 32)
    head:EnableMouse(true)
    help(head, row.name, row.tooltip)

    local function pick(value)
        if value == row.setting:GetValue() then return end
        change(row, value)
        Hub:Refresh()
    end

    -- four side by side at most; more wrap to further lines
    local count, across = #row.choices, math.min(#row.choices, 4)
    local cardWidth = math.floor((width - 24 - (across - 1) * CARD_GAP) / across)
    local cards = {}
    for i, choice in ipairs(row.choices) do
        local card = CreateFrame("Button", nil, f)
        card:SetSize(cardWidth, 100)
        card.bg = background(card, STYLE.text, 0.02)
        card.edges, card.inner = sides(card, 0), sides(card, 1)
        card.picture = CreateFrame("Frame", nil, card)
        card.picture:SetPoint("TOPLEFT", CARD_PAD, -CARD_PAD)
        card.picture:SetSize(cardWidth - 2 * CARD_PAD, 1)
        local ok, height, repaint = pcall(choice.build, card.picture, cardWidth - 2 * CARD_PAD)
        if not ok then
            geterrorhandler()(height)
            height, repaint = 1, nil
        end
        card.height, card.repaint = height or 1, repaint
        card.ring = circle(card, "ARTWORK", 14)
        card.dot = circle(card, "OVERLAY", 6)
        card.dot:SetPoint("CENTER", card.ring)
        Theme.Vertex(card.dot, STYLE.bg, 1)
        card.label = text(card, "GameFontHighlight", STYLE.text)
        card.label:SetText(choice.label)
        card.label:SetWordWrap(false)
        card.label:SetWidth(cardWidth - 44)
        card.note = text(card, "GameFontHighlightSmall", DIM)
        card.note:SetWidth(cardWidth - 44)
        card.note:SetWordWrap(true)
        card.note:SetText(choice.note or "")
        card.value = choice.value
        card:SetScript("OnClick", function() pick(card.value) end)
        card:SetScript("OnEnter", function()
            drawCard(card, row.setting:GetValue() == card.value, true)
            Hub:Help(row.name, row.tooltip, card)
        end)
        card:SetScript("OnLeave", function()
            drawCard(card, row.setting:GetValue() == card.value)
            Hub:Help()
        end)
        cards[i] = card
    end

    -- every card as tall as the tallest picture, so the labels line up
    local function arrange()
        local picture, note = 0, 0
        for i, card in ipairs(cards) do
            card.picture:SetHeight(card.height)
            picture = math.max(picture, card.height)
            if (row.choices[i].note or "") ~= "" then
                note = math.max(note, math.ceil(card.note:GetStringHeight() or 0), 12)
            end
        end
        local tall = CARD_PAD + picture + 12 + 16 + (note > 0 and note + 4 or 0) + CARD_PAD
        for i, card in ipairs(cards) do
            local line = math.floor((i - 1) / across)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", 12 + ((i - 1) % across) * (cardWidth + CARD_GAP), -34 - line * (tall + CARD_GAP))
            local y = CARD_PAD + picture + 12
            -- a shorter picture sits in the middle of the room the tallest one takes
            card.picture:ClearAllPoints()
            card.picture:SetPoint("TOPLEFT", CARD_PAD, -CARD_PAD - math.floor((picture - card.height) / 2))
            card:SetHeight(tall)
            card.ring:ClearAllPoints()
            card.ring:SetPoint("TOPLEFT", CARD_PAD + 2, -y - 1)
            card.label:ClearAllPoints()
            card.label:SetPoint("TOPLEFT", CARD_PAD + 24, -y)
            card.note:ClearAllPoints()
            card.note:SetPoint("TOPLEFT", CARD_PAD + 24, -y - 19)
        end
        local lines = math.ceil(count / across)
        f.height = 34 + lines * tall + (lines - 1) * CARD_GAP + 12
        f:SetHeight(f.height)
    end

    f.refresh = function()
        local value = row.setting:GetValue()
        for _, card in ipairs(cards) do
            if card.repaint then
                local fine, new = pcall(card.repaint)
                if not fine then
                    geterrorhandler()(new)
                elseif type(new) == "number" then
                    card.height = new
                end
            end
            drawCard(card, card.value == value)
        end
        arrange()
    end

    local function chosen()
        for i, card in ipairs(cards) do
            if card.value == row.setting:GetValue() then return i end
        end
        return 1
    end
    -- controller: left / right walk the cards, A takes the next one
    f.step = function(delta)
        local card = cards[chosen() + delta]
        if not card then return false end
        pick(card.value)
        return true
    end
    f.control = CreateFrame("Button", nil, f)
    f.control:SetScript("OnClick", function() pick(cards[chosen() % #cards + 1].value) end)
    f.cards = cards
    f.refresh()
    return f
end

-- The frame of one page, built once.
function Hub:PageFrame(page)
    if page.frame then return page.frame end
    local frame = CreateFrame("Frame", nil, self.frame.scroll)
    page.frame, page.widgets = frame, {}
    frame:SetWidth(BODY)
    if page.canvas then
        local canvas = page.canvas
        canvas:SetParent(frame)
        canvas:ClearAllPoints()
        canvas:SetPoint("TOPLEFT")
        local height = canvas:GetHeight()
        if not height or height < 100 then height = 440 end
        -- (a canvas wider than the lines keeps its width, up to the whole window)
        local width = math.min(WIDE, math.max(BODY, canvas:GetWidth() or 0))
        canvas:SetSize(width, height)
        canvas:Show()
        frame:SetSize(width, height)
        return frame
    end
    for _, row in ipairs(page.rows) do
        local ok, widget = try(BUILD[row.kind], frame, row, BODY)
        if ok then
            widget.row = row
            page.widgets[#page.widgets + 1] = widget
        end
    end
    self:Layout(page)
    return frame
end

-- places the lines that apply now, one under the other
function Hub:Layout(page)
    local y, shade = 4, 0
    for _, widget in ipairs(page.widgets) do
        local row = widget.row
        local shown = not row.module or row.module.open
        if shown and row.applies then
            local ok, applies = try(row.applies)
            shown = not ok or (applies and true or false)
        end
        widget:SetShown(shown)
        if shown then
            widget.y = y
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT", 0, -y)
            if row.kind == "header" or row.kind == "module" then
                y, shade = y + widget.height + 4, 0
            elseif row.kind == "picture" or row.kind == "preview" then
                y = y + widget.height + 4
            else
                -- every other line a little lighter
                widget.shade = shade % 2 == 0 and 0.045 or 0.015
                fill(widget.bg, STYLE.text, widget.shade)
                y, shade = y + widget.height + 2, shade + 1
            end
        end
    end
    page.frame:SetHeight(math.max(y, 1))
end

function Hub:Refresh()
    local page = self.page
    if not page then return end
    for _, widget in ipairs(page.widgets) do
        if widget.refresh then try(widget.refresh) end
    end
    if not page.canvas then
        self:Layout(page)
        self:PlaceThumb()
    end
end

function Hub:ShowPage(number)
    local frame = self.frame
    local addon = ADDONS[self.selected]
    local model = addon and isLoaded(addon.folder) and self:Model(addon.folder)
    local page = model and model.pages[number]
    if self.menu then self.menu:Hide() end
    if self.page and self.page.frame then self.page.frame:Hide() end
    self.page = page
    frame.reset.sure = false
    frame.reset.label:SetText(Hub:ResetText())
    self:Help()
    for i, tab in ipairs(frame.pageTabs) do
        local on = i == number
        local color = on and GOLD_TEXT or DIM
        Theme.Text(tab.label, color, 1)
        fill(tab.bg, STYLE.accent, on and 0.14 or 0)
        tab.line:SetShown(on)
    end
    self:SyncFooter()
    if not page then return end
    self.pageOf[self.selected] = number
    if frame.results then frame.results:Hide() end
    local body = self:PageFrame(page)
    frame.scroll:SetPoint("BOTTOMRIGHT", -(WIDTH - LEFT - (page.canvas and body:GetWidth() or BODY)), FOOT + 8)
    frame.scroll:SetScrollChild(body)
    frame.scroll:SetVerticalScroll(0)
    body:Show()
    self:Refresh()
    self:PlaceThumb()
end

function Hub:PlaceThumb()
    local scroll, thumb = self.frame.scroll, self.frame.thumb
    local body = self.page and self.page.frame
    local view, total = scroll:GetHeight() or 0, body and body:GetHeight() or 0
    local long = view > 0 and total > view
    thumb:SetShown(long)
    self.frame.track:SetShown(long)
    self.frame.more:SetShown(long and scroll:GetVerticalScroll() < total - view - 2)
    if view <= 0 or total <= view then return end
    local height = math.max(20, view * view / total)
    thumb:SetHeight(height)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 8, -(view - height) * scroll:GetVerticalScroll() / (total - view))
end

-- The tabs of the addon's pages: a row of buttons under the header, wrapped to as many lines as they
-- need; returns the height they take.
function Hub:LayTabs(pages)
    local frame = self.frame
    local x, y = 0, 0
    for i, page in ipairs(pages) do
        local tab = frame.pageTabs[i]
        if not tab then
            tab = CreateFrame("Button", nil, frame)
            tab.bg = background(tab, STYLE.panel, 0)
            local hover = tab:CreateTexture(nil, "HIGHLIGHT")
            hover:SetAllPoints()
            fill(hover, STYLE.text, 0.1)
            tab.label = text(tab, "GameFontHighlight", DIM)
            tab.label:SetPoint("CENTER")
            tab.line = tab:CreateTexture(nil, "ARTWORK")
            tab.line:SetPoint("BOTTOMLEFT", 0, 0)
            tab.line:SetPoint("BOTTOMRIGHT", 0, 0)
            tab.line:SetHeight(2)
            fill(tab.line, GOLD)
            tab:SetScript("OnClick", function() Hub:ShowPage(i) end)
            frame.pageTabs[i] = tab
        end
        tab.label:SetText(page.title)
        local width = math.max(80, math.ceil(tab.label:GetStringWidth()) + 32)
        if x > 0 and x + width > WIDTH - 2 * LEFT then x, y = 0, y + TAB + TAB_GAP end
        tab:SetSize(width, TAB)
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", LEFT + x, -(TOP + BANNER + 6) - y)
        tab:Show()
        x = x + width + TAB_GAP
    end
    for i = #pages + 1, #frame.pageTabs do frame.pageTabs[i]:Hide() end
    frame.tabRule:SetShown(#pages > 0)
    frame.tabRule:ClearAllPoints()
    frame.tabRule:SetPoint("TOPLEFT", LEFT, -(TOP + BANNER + 6) - y - TAB)
    return #pages > 0 and y + TAB + 6 or 0
end

-- The game cannot open a browser: the address is shown selected, to be copied. The window behind is dimmed.
function Hub:ShowLink(addon, url)
    local scrim = self.linkScrim
    if not scrim then
        scrim = CreateFrame("Frame", nil, self.frame)
        self.linkScrim = scrim
        scrim:SetAllPoints()
        scrim:SetFrameStrata("DIALOG")
        scrim:SetFrameLevel(self.frame:GetFrameLevel() + 50) -- over the tiles and their buttons
        scrim:EnableMouse(true)
        background(scrim, STYLE.bg, 0.82)
        scrim:SetScript("OnMouseDown", function() scrim:Hide() end)
        local box = CreateFrame("Frame", nil, scrim)
        self.linkBox = box
        box:SetSize(500, 190)
        box:SetPoint("CENTER")
        box:EnableMouse(true)
        background(box, STYLE.panel, 1)
        outline(box, STYLE.border)
        rect(box, "ARTWORK", STYLE.accent, 1, 0, 0, 500, 2)
        box.icon = box:CreateTexture(nil, "ARTWORK")
        box.icon:SetSize(40, 40)
        box.icon:SetPoint("TOPLEFT", 20, -20)
        box.title = text(box, "GameFontNormalLarge", STYLE.text)
        box.title:SetPoint("TOPLEFT", 72, -23)
        local hint = text(box, "GameFontHighlightSmall", DIM)
        hint:SetPoint("TOPLEFT", 72, -44)
        hint:SetWidth(408)
        hint:SetWordWrap(true)
        box.hint = hint
        local edit = CreateFrame("EditBox", nil, box)
        box.edit = edit
        edit:SetSize(460, 32)
        edit:SetPoint("TOP", 0, -80)
        background(edit, STYLE.bg, 1)
        outline(edit, STYLE.accent, 0.6)
        edit:SetFontObject("GameFontHighlight")
    bigger(edit)
        edit:SetTextInsets(10, 10, 0, 0)
        edit:SetAutoFocus(false)
        -- typing over it puts the address back
        edit:SetScript("OnTextChanged", function(self, byUser)
            if byUser then
                self:SetText(box.url)
                self:HighlightText()
            end
        end)
        edit:SetScript("OnEscapePressed", function() scrim:Hide() end)
        local close = button(box, "Done", 140, 30, function() scrim:Hide() end, true)
        close:SetPoint("BOTTOM", 0, 20)
        box.done = close
    end
    local box = self.linkBox
    box.url = url or CURSE .. addon.slug
    box.icon:SetTexture(addonIcon(addon))
    box.title:SetText(addon.title)
    box.edit:SetText(box.url)
    local pad = MonraGamepad and MonraGamepad.IsGamepadStyle()
    box.hint:SetText(pad and "Type this address on your phone or computer."
        or "Press Ctrl+C, then paste it in your browser.")
    if MonraGamepad and MonraGamepad.MarkButton then
        MonraGamepad.MarkButton(box.done, pad and "PAD2" or nil, { point = "LEFT", x = 16, y = 0, size = 22 })
    end
    scrim:Show()
    -- (with a controller there is nothing to copy, and a box that has the keyboard would raise one on screen)
    if not pad then box.edit:SetFocus() end
    box.edit:HighlightText()
end

-- where a player reports a bug or an idea: a new issue in the addon's repository
function Hub:FeedbackLink(addon)
    self:ShowLink(addon, GITHUB .. addon.repo .. "/issues/new")
end

-- "Get it on CurseForge", for an addon that is not installed
function Hub:StoreButton(parent, addon, width, height)
    local b
    b = button(parent, "Get it on CurseForge", width, height, function() Hub:ShowLink(b.addon) end, true, "accent")
    b.addon = addon
    return b
end

-- the painting of an addon, cut to fill the frame without being stretched
local function paint(texture, folder, width, height)
    local art = ART[folder]
    texture:SetShown(art and true or false)
    if not art then return end
    texture:SetTexture(art)
    local shape = width / height
    if shape > ART_SHAPE then
        local cut = (ART_BOTTOM - ART_TOP) * (1 - ART_SHAPE / shape) / 2
        texture:SetTexCoord(0, 1, ART_TOP + cut, ART_BOTTOM - cut)
    else
        texture:SetTexCoord(1 - shape / ART_SHAPE, 1, ART_TOP, ART_BOTTOM)
    end
end

local function money(copper)
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

-- The card on an addon's page: what happened last. `fn` returns a title and up to three lines { left, sub, right },
-- or nothing when there is nothing to say yet. Only real values: no card is better than a made-up one.
function Hub:SetInfo(folder, fn)
    self.info[folder] = fn
end

Hub:SetInfo("MonraUIBags", function()
    local free = C_Container and C_Container.GetContainerNumFreeSlots
    local slots = C_Container and C_Container.GetContainerNumSlots
    if not (free and slots) then return end
    local open, all = 0, 0
    for bag = 0, 4 do
        open = open + (free(bag) or 0)
        all = all + (slots(bag) or 0)
    end
    if all == 0 then return end
    local lines = { { "Free bag slots", nil, open .. " of " .. all } }
    if GetMoney then lines[2] = { "Money", nil, money(GetMoney()) } end
    return "Your bags", lines
end)

local function setting(model, id)
    for _, page in ipairs(model and model.pages or {}) do
        for _, row in ipairs(page.rows) do
            if row.kind == "checkbox" and row.setting and row.setting.id == id then return row end
        end
    end
end

-- a main switch on an addon's page: the same setting as the line in its settings
local function quickRow(parent, index)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(440, 44)
    f:SetPoint("TOPLEFT", LEFT + 8, -190 - (index - 1) * 48)
    f:EnableMouse(true)
    f.bg = background(f, STYLE.panel, 0.9)
    outline(f, STYLE.border, 0.8)
    f.label = text(f, "GameFontHighlightMedium", STYLE.text)
    f.label:SetPoint("LEFT", 14, 0)
    f.label:SetWidth(320)
    f.label:SetWordWrap(false)
    local function flip()
        change(f.row, not f.row.setting:GetValue())
        f.refresh()
    end
    local box, draw = toggle(f, flip)
    f.control = box
    f.refresh = function() draw(f.row.setting:GetValue() and true or false) end
    local function enter(self)
        fill(f.bg, STYLE.panelHi, 0.95)
        if not (f.row.tooltip and f.row.tooltip ~= "") then return end
        GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
        GameTooltip:SetText(f.row.name, GOLD_TEXT[1], GOLD_TEXT[2], GOLD_TEXT[3])
        GameTooltip:AddLine(f.row.tooltip, 1, 1, 1, true)
        GameTooltip:Show()
    end
    local function leave()
        fill(f.bg, STYLE.panel, 0.9)
        GameTooltip:Hide()
    end
    for _, part in ipairs({ f, box }) do
        part:SetScript("OnEnter", enter)
        part:SetScript("OnLeave", leave)
    end
    f:SetScript("OnMouseUp", function(self, click)
        if click == "LeftButton" and self:IsMouseOver() then flip() end
    end)
    return f
end

-- the parts of an addon's page, shared by all of them and filled by ShowHome
function Hub:BuildHome()
    local frame = self.frame
    local home = CreateFrame("Frame", nil, frame)
    local height = HEIGHT - TOP - FOOT - RIBBON
    home:SetPoint("TOPLEFT", 2, -TOP)
    home:SetSize(WIDTH - 4, height)
    frame.home, home.height = home, height

    home.art = home:CreateTexture(nil, "BACKGROUND")
    home.art:SetAllPoints()
    local solid = home:CreateTexture(nil, "BORDER")
    solid:SetPoint("TOPLEFT")
    solid:SetSize(220, height)
    fill(solid, STYLE.bg, 0.85)
    local veil = home:CreateTexture(nil, "BORDER")
    veil:SetPoint("TOPLEFT", 220, 0)
    veil:SetSize(500, height)
    fade(veil, STYLE.bg, 0.85, 0, "HORIZONTAL")
    home.icon = home:CreateTexture(nil, "ARTWORK")
    home.icon:SetSize(240, 240)
    home.icon:SetPoint("CENTER", 240, 0)

    home.title = text(home, TITLE_FONT, GOLD_TEXT)
    home.title:SetFont("Fonts\\MORPHEUS.TTF", 46) -- the game's quest titles; addon names are Latin
    home.title:SetShadowColor(0, 0, 0, 1)
    home.title:SetShadowOffset(2, -2)
    home.title:SetPoint("TOPLEFT", LEFT + 8, -48)
    home.about = text(home, "GameFontHighlightMedium", STYLE.text)
    home.about:SetPoint("TOPLEFT", LEFT + 8, -96)
    home.about:SetWidth(440)
    home.about:SetWordWrap(true)
    home.version = text(home, "GameFontHighlightSmall", DIM)
    home.version:SetPoint("TOPLEFT", LEFT + 8, -160)
    home.rows = {}
    for i = 1, 6 do home.rows[i] = quickRow(home, i) end

    home.open = button(home, "Open", 280, 50, function() Hub:OpenAddon(Hub.selected) end, true, "primary")
    home.open.label:SetFontObject("GameFontNormalLarge")
    home.open.label:SetTextColor(1, 1, 1)
    home.settings = button(home, "All settings", 148, 50, function() Hub:Select(Hub.selected, "settings") end, true)
    frame.store = self:StoreButton(home, ADDONS[1], 280, 50)
    home.off = text(home, "GameFontHighlight", DIM)
    home.off:SetText("Turn it on in the AddOns list, then reload.")

    local card = CreateFrame("Frame", nil, home)
    card:SetSize(340, 80)
    card:SetPoint("BOTTOMRIGHT", -LEFT, 20)
    background(card, STYLE.bg, 0.92)
    outline(card, GOLD, 0.8)
    card.title = text(card, "GameFontNormalLarge", GOLD_TEXT)
    card.title:SetPoint("TOPLEFT", 16, -14)
    card.lines = {}
    for i = 1, 3 do
        local y = 42 + (i - 1) * 40
        local line = {}
        line.left = text(card, "GameFontHighlight", STYLE.text)
        line.left:SetPoint("TOPLEFT", 16, -y)
        line.left:SetWidth(200)
        line.left:SetWordWrap(false)
        line.sub = text(card, "GameFontHighlightSmall", DIM)
        line.sub:SetPoint("TOPLEFT", 16, -y - 17)
        line.sub:SetWidth(240)
        line.sub:SetWordWrap(false)
        line.right = text(card, "GameFontHighlightLarge", STYLE.text)
        line.right:SetJustifyH("RIGHT")
        line.right:SetPoint("TOPRIGHT", -16, -y - 4)
        card.lines[i] = line
    end
    home.card = card
end

function Hub:ShowCard(folder)
    local card = self.frame.home.card
    local fn = folder and self.info[folder]
    local ok, title, lines = false, nil, nil
    if fn then
        ok, title, lines = pcall(fn)
        if not ok then geterrorhandler()(title) end
    end
    local shown = ok and title and lines and #lines > 0
    card:SetShown(shown and true or false)
    if not shown then return end
    card.title:SetText(title)
    for i, line in ipairs(card.lines) do
        local values = lines[i]
        line.left:SetText(values and values[1] or "")
        line.sub:SetText(values and values[2] or "")
        line.right:SetText(values and values[3] or "")
    end
    card:SetHeight(46 + math.min(#lines, 3) * 40)
end

function Hub:ShowHome(index)
    local frame, addon = self.frame, ADDONS[index]
    local home = frame.home
    local loaded = isLoaded(addon.folder)
    local absent = not loaded and addon.slug and not installed(addon.folder) and true or false
    local model = loaded and self:Model(addon.folder) or nil
    paint(home.art, addon.folder, WIDTH - 4, home.height)
    home.art:SetDesaturated(not loaded)
    home.icon:SetShown(ART[addon.folder] == nil)
    setIcon(home.icon, addon)
    home.title:SetText(addon.title)
    home.about:SetText(addon.about)
    local version = loaded and metadata(addon.folder, "Version")
    home.version:SetText(version and ("Version " .. version .. "   " .. addon.command)
        or absent and "Not installed" or loaded and addon.command or "Disabled")

    local shown = 0
    for _, id in ipairs(addon.quick or {}) do
        local row = setting(model, id)
        if row and shown < 6 then
            shown = shown + 1
            local line = home.rows[shown]
            line.row = row
            line.label:SetText((row.name:gsub("%s*%b()$", ""))) -- the tooltip says the rest
            line:SetShown((try(line.refresh)))
        end
    end
    for i = shown + 1, 6 do home.rows[i]:Hide() end
    -- an older version of the addon has no lines here: its notes, and a way to its own settings
    local notes = loaded and not model and metadata(addon.folder, "Notes")
    if notes then home.about:SetText(notes) end

    local y = -200 - math.max(shown, 0) * 48
    home.open:ClearAllPoints()
    home.open:SetPoint("TOPLEFT", LEFT + 8, y)
    home.open:SetShown(loaded)
    home.open.label:SetText(model and addon.open or "Open settings")
    home.settings:ClearAllPoints()
    home.settings:SetPoint("TOPLEFT", LEFT + 300, y)
    home.settings:SetShown(model and true or false)
    frame.store.addon = addon
    frame.store:ClearAllPoints()
    frame.store:SetPoint("TOPLEFT", LEFT + 8, y)
    frame.store:SetShown(absent)
    home.off:ClearAllPoints()
    home.off:SetPoint("TOPLEFT", LEFT + 8, y - 8)
    home.off:SetShown(not loaded and not absent)
    self:ShowCard(loaded and addon.folder or nil)
end

-- the line under an addon's page: how old the auction prices are, and questions waiting in "Who does what"
function Hub:ShowRibbon()
    local ribbon = self.frame.ribbon
    ribbon.prices:SetText(self:PriceLine(false))
    local ok, ask = false, nil
    if MonraConflictCenter and MonraConflictCenter.Collect then
        ok, ask = pcall(MonraConflictCenter.Collect, MonraConflictCenter)
    end
    local waiting = ok and ask and #ask or 0
    ribbon.warning:SetShown(waiting > 0)
    ribbon.choose:SetShown(waiting > 0)
    ribbon.warning:SetText(waiting == 1 and "1 job is done by two addons"
        or waiting .. " jobs are done by two addons")
end

function Hub:PriceLine(short)
    if not MonraAHData then return "" end
    local prices, at, from = MonraAHData.Prices()
    if not prices then
        local none = "none for your realm, or older than 14 days. Update the addon."
        return short and "No prices: " .. none or "Auction prices: " .. none
    end
    local hours = math.floor((time() - at) / 3600 + 0.5)
    local age = hours < 1 and "under an hour ago" or hours == 1 and "1 hour ago" or (hours .. " hours ago")
    local source = from == "scan" and "your own scan"
        or from == "merged" and "your scan and Blizzard Entertainment" or "Blizzard Entertainment"
    if short then return "Updated " .. age .. "\nSource: " .. source end
    return "Auction prices from " .. age .. " (source: " .. source .. ")."
end

-- the first addon there is something to show for
local function firstAddon()
    for i = 1, TILES do
        if isLoaded(ADDONS[i].folder) then return i end
    end
    return 1
end

-- `view`: "home" (the addon's page, the default) or "settings"
function Hub:Select(index, view)
    local frame = self.frame
    if not ADDONS[index] then index = firstAddon() end
    local addon = ADDONS[index]
    local loaded = isLoaded(addon.folder)
    local model = loaded and self:Model(addon.folder) or nil
    if addon.shared then view = "settings" elseif view ~= "settings" or not model then view = "home" end
    self.selected, self.view = index, view
    if self.menu then self.menu:Hide() end
    if frame.results then frame.results:Hide() end
    if self.linkScrim then self.linkScrim:Hide() end

    for i = 1, TILES do
        local tab, on = frame.tabs[i], i == index
        local size = on and 50 or 44
        tab.icon:SetSize(size, size)
        tab.icon:SetAlpha(not isLoaded(ADDONS[i].folder) and 0.4 or on and 1 or 0.92)
        for _, edge in ipairs(tab.edges) do edge:SetShown(on) end
        local color = on and GOLD_TEXT or isLoaded(ADDONS[i].folder) and STYLE.text or DIM
        Theme.Text(tab.label, color, 1)
    end

    local home = view == "home"
    frame.home:SetShown(home)
    frame.ribbon:SetShown(home)
    frame.banner:SetShown(not home)
    frame.scroll:SetShown(not home)
    if home then
        self:ShowHome(index)
        self:ShowRibbon()
    end

    local version = loaded and metadata(addon.folder, "Version")
    frame.title:SetText(addon.title)
    frame.version:SetText(addon.shared and "What every Monra addon follows."
        or version and ("Version " .. version .. "   " .. addon.command) or "")
    paint(frame.banner.art, addon.folder, WIDTH - 4, BANNER)
    frame.open:SetShown(not home and not addon.shared)
    frame.open.label:SetText(addon.open or "Open")
    frame.back:SetShown(not home and not addon.shared)

    -- not for a private addon (no page to report to) or a missing one
    local absent = not loaded and addon.slug and not installed(addon.folder)
    frame.feedback:SetShown(addon.repo ~= nil and not absent)
    frame.feedback:ClearAllPoints()
    if home then
        frame.feedback:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -LEFT, -TOP - 16)
    elseif addon.shared then
        frame.feedback:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -LEFT, -TOP - 18)
    else
        frame.feedback:SetPoint("RIGHT", frame.back, "LEFT", -10, 0)
    end

    local below = TOP + BANNER + self:LayTabs(not home and model and model.pages or {})
    frame.scroll:SetPoint("TOPLEFT", LEFT, -below - 10)
    if home then
        if self.page and self.page.frame then self.page.frame:Hide() end
        self.page = nil
        self:Help()
        frame.thumb:Hide()
        frame.track:Hide()
        frame.more:Hide()
        frame.tabRule:Hide()
        self:SyncFooter()
    else
        self:ShowPage(self.pageOf[index] or 1)
    end
end

-- The buttons at the bottom. With a controller the ones that have a pad button (or no way to reach them) make room
-- for the hints. Edit UI has no button of its own on the pad, so it stays on the front page, where the D-pad gets to it.
function Hub:SyncFooter()
    local f = self.frame
    if not (f and f.done) then return end
    local pad = MonraGamepad and MonraGamepad.IsGamepadStyle() and true or false
    local home, page = self.view == "home", self.page
    f.hint:SetShown(not pad and home)
    f.conflicts:SetShown(not pad)
    f.edit:SetShown(not pad or home)
    f.reset:SetShown(not home and page ~= nil and not page.canvas)
    f.done:SetShown(not pad)
    f.conflicts:ClearAllPoints()
    if home then
        f.conflicts:SetPoint("RIGHT", f.done, "LEFT", -10, 0)
    else
        f.conflicts:SetPoint("BOTTOMLEFT", LEFT, 10)
    end
    f.edit:ClearAllPoints()
    if pad then
        f.edit:SetPoint("BOTTOMRIGHT", -LEFT, 10)
    elseif home then
        f.edit:SetPoint("RIGHT", f.conflicts, "LEFT", -10, 0)
    else
        f.edit:SetPoint("LEFT", f.conflicts, "RIGHT", 10, 0)
    end
    f.reset:ClearAllPoints()
    if pad then
        f.reset:SetPoint("BOTTOMRIGHT", -LEFT, 10) -- the hints have the left
    else
        f.reset:SetPoint("LEFT", f.edit, "RIGHT", 10, 0)
    end
    f.reload:ClearAllPoints()
    if pad and f.reset:IsShown() then
        f.reload:SetPoint("RIGHT", f.reset, "LEFT", -10, 0)
    elseif pad and home then
        f.reload:SetPoint("RIGHT", f.edit, "LEFT", -10, 0)
    elseif pad then
        f.reload:SetPoint("BOTTOMRIGHT", -LEFT, 10)
    elseif home then
        f.reload:SetPoint("RIGHT", f.edit, "LEFT", -10, 0)
    elseif f.reset:IsShown() then
        f.reload:SetPoint("LEFT", f.reset, "RIGHT", 10, 0)
    else
        f.reload:SetPoint("LEFT", f.edit, "RIGHT", 10, 0)
    end
    self:MarkPad(pad)
end

-- the pad's buttons drawn on what they press
function Hub:MarkPad(pad)
    local f = self.frame
    if not (MonraGamepad and MonraGamepad.MarkButton) then return end
    local at = { point = "LEFT", x = 24, y = 0, size = 26 }
    MonraGamepad.MarkButton(f.home.open, pad and "PAD4" or nil, at)
    MonraGamepad.MarkButton(f.open, pad and "PAD4" or nil, { point = "LEFT", x = 16, y = 0, size = 22 })
    MonraGamepad.MarkButton(f.ribbon.choose, pad and "PAD3" or nil, { point = "LEFT", x = 14, y = 0, size = 20 })
    for _, shoulder in ipairs(f.shoulders) do
        shoulder:SetShown(pad)
        if pad then shoulder:SetText((MonraGamepad.ButtonGlyph(shoulder.key, 24))) end
    end
end

-- Every setting of every loaded addon whose name or description holds the typed words.
function Hub:Find(query)
    local found = {}
    query = (query or ""):lower()
    if #query < 2 then return found end
    for i, addon in ipairs(ADDONS) do
        local model = isLoaded(addon.folder) and self:Model(addon.folder)
        for number, page in ipairs(model and model.pages or {}) do
            for position, row in ipairs(page.rows) do
                if row.kind ~= "header" and row.kind ~= "preview" and ((row.name or "") .. " " .. (row.tooltip or "")):lower()
                    :find(query, 1, true) then
                    found[#found + 1] = { addon = i, page = number, row = position, label = row.name,
                        where = addon.title .. " > " .. page.title }
                end
            end
        end
    end
    return found
end

function Hub:Jump(result)
    self.pageOf[result.addon] = result.page
    self:Select(result.addon, "settings")
    local row = self.page and self.page.rows[result.row]
    if not row then return end
    -- a line that does not apply now: the nearest parent that does stands for it
    while row.applies and not row.applies() and row.parent do row = row.parent end
    if row.module and not row.module.open then
        row.module.open = true
        self:Refresh()
    end
    local widget
    for _, other in ipairs(self.page.widgets) do
        if other.row == row then widget = other end
    end
    if not widget or (row.applies and not row.applies()) then return end
    local limit = math.max(0, self.page.frame:GetHeight() - (self.frame.scroll:GetHeight() or 0))
    self.frame.scroll:SetVerticalScroll(math.min(limit, math.max(0, widget.y - ROW)))
    self:PlaceThumb()
    fill(widget.bg, STYLE.accent, 0.25)
    self:Help(row.name, row.tooltip, widget)
end

-- the name with the typed words in the accent colour
local function marked(label, query)
    label = label or ""
    local from, to = label:lower():find(query:lower(), 1, true)
    if not from or label:find("|", 1, true) then return label end
    local a = STYLE.accent
    return ("%s|cff%02x%02x%02x%s|r%s"):format(label:sub(1, from - 1), math.floor(a[1] * 255 + 0.5),
        math.floor(a[2] * 255 + 0.5), math.floor(a[3] * 255 + 0.5), label:sub(from, to), label:sub(to + 1))
end

function Hub:ShowResults(query)
    local list = self.frame.results
    local found = self:Find(query)
    if self.menu then self.menu:Hide() end
    for i = 1, 10 do
        local b, result = list.buttons[i], found[i]
        if result then
            if not b then
                b = button(list, "", 420, 50, function(self)
                    list:Hide()
                    Hub:Jump(self.result)
                end, false, "flat")
                b:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 50)
                b.label:SetPoint("LEFT", 12, 10)
                b.label:SetPoint("RIGHT", -8, 10)
                b.where = text(b, "GameFontHighlightSmall", DIM)
                b.where:SetPoint("BOTTOMLEFT", 12, 8)
                list.buttons[i] = b
            end
            b.result = result
            b.label:SetText(marked(result.label, query))
            b.where:SetText(result.where)
            b:Show()
        elseif b then
            b:Hide()
        end
    end
    list.note:SetText(#found == 0 and "No setting matches."
        or #found > 10 and ((#found - 10) .. " more: type more of the name.") or "")
    local extra = (#found == 0 or #found > 10) and 26 or 0
    list:SetSize(422, math.min(#found, 10) * 50 + 2 + extra)
    list:SetShown(#(query or "") >= 2)
end

-- other addons' frames can answer with secret values, which may not be compared or tested
local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function bigWindows()
    local shown = {}
    for _, child in ipairs({ UIParent:GetChildren() }) do
        if child ~= Hub.frame and not (child.IsForbidden and child:IsForbidden()) and readable(child:IsShown())
            and (readable(child:GetWidth()) or 0) > 200 and (readable(child:GetHeight()) or 0) > 150 then
            shown[child] = true
        end
    end
    return shown
end

local hookedWindows = setmetatable({}, { __mode = "k" })
local backHookedWindows = setmetatable({}, { __mode = "k" })

function Hub:Run(action)
    local before = bigWindows()
    action()
    for window in pairs(bigWindows()) do
        local strata = readable(window:GetFrameStrata())
        if not before[window] and strata ~= "DIALOG" and strata ~= "FULLSCREEN" and strata ~= "FULLSCREEN_DIALOG" then
            self:MakeWay()
            self.waiting = window
            if not hookedWindows[window] then
                hookedWindows[window] = true
                window:HookScript("OnHide", function(closed)
                    if Hub.waiting == closed then
                        Hub.waiting = nil
                        Hub.frame:Show()
                    end
                end)
            end
            return
        end
    end
end

-- out of the way of another window of ours
function Hub:MakeWay()
    if not self.frame then return end
    self.moving = true
    self.frame:Hide()
    self.moving = nil
end

-- "Who does what" takes the window's place; closing it brings Monra Addons back.
function Hub:OpenConflicts()
    self:MakeWay()
    MonraConflictCenter:Open()
    local window = MonraConflictCenter.frame
    if not (window and window.HookScript) then return end
    self.fromConflicts = true
    if backHookedWindows[window] then return end
    backHookedWindows[window] = true
    window:HookScript("OnHide", function(closed)
        -- (still shown: all of the UI was hidden, not this window)
        if not Hub.fromConflicts or closed:IsShown() then return end
        Hub.fromConflicts = nil
        -- a frame later: the Esc that closed it must not close this one too
        C_Timer.After(0, function() Hub:Open() end)
    end)
end

local function reloadUI()
    if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end
end

-- Asked once, when the window is closed with a change waiting: never in the middle of switching things.
-- our own window, not a StaticPopup: showing one from addon code can taint what the game's Esc key runs through
local function reloadWindow()
    local w = CreateFrame("Frame", "MonraReloadFrame", UIParent)
    w:SetSize(440, 120)
    w:SetPoint("TOP", 0, -160)
    w:SetFrameStrata("DIALOG")
    w:EnableMouse(true)
    background(w, STYLE.bg, 0.96)
    outline(w, GOLD, 0.8)
    local ask = text(w, "GameFontHighlight", STYLE.text)
    ask:SetPoint("TOP", 0, -22)
    ask:SetWidth(400)
    ask:SetWordWrap(true)
    ask:SetText("Monra Addons: reload the interface to apply your changes?")
    button(w, "Reload", 180, 32, reloadUI, true, "primary"):SetPoint("BOTTOMLEFT", 30, 18)
    button(w, "Later", 180, 32, function() w:Hide() end, true):SetPoint("BOTTOMRIGHT", -30, 18)
    w:Hide()
    if MonraScale then MonraScale.Register(w) end
    if MonraGamepad and MonraGamepad.AttachNav then
        try(MonraGamepad.AttachNav, w, { auto = true, question = true, onCancel = function() w:Hide() end })
    end
    if CloseOnEscape then
        CloseOnEscape(w, "MonraReloadFrame") -- Esc is "Later"
    elseif UISpecialFrames then
        table.insert(UISpecialFrames, "MonraReloadFrame")
    end
    return w
end

function Hub:AskReload()
    -- (moving: the window only makes way for another of ours; it is asked when the player closes it)
    if not self.pendingReload or self.moving or self.frame:IsShown() then return end
    self.pendingReload = nil
    self.reloadWindow = self.reloadWindow or reloadWindow()
    self.reloadWindow:Show()
end

function Hub:NeedReload()
    self.pendingReload = true
    self.frame.reload:Show()
    self:SyncFooter()
end

-- (a page of modules: the folded ones are reset too, so the button says so)
function Hub:ResetText()
    return self.page and self.page.module and "Reset all modules" or "Reset this page"
end

-- Every setting of the shown page back to what the addon ships with.
function Hub:ResetPage()
    local page = self.page
    if not page then return end
    for _, row in ipairs(page.rows) do
        if row.setting and row.setting.default ~= nil then change(row, row.setting.default) end
    end
    self.frame.reset.sure = false
    self.frame.reset.label:SetText(self:ResetText())
    self:Refresh()
end

function Hub:OpenAddon(index)
    local addon = ADDONS[index]
    local run = isLoaded(addon.folder) and SlashCmdList[addon.slash]
    if not run then return end
    self:MakeWay()
    -- with its settings here, the addon's own command opens its window; an older version only has its settings
    run(self:Model(addon.folder) and addon.window or addon.arg)
end

-- the window shrinks to fit a small screen, whatever the chosen size
function Hub:ApplyScale()
    MonraScale.Update(self.frame)
end

-- The page "All addons".
Hub:Register("MonraLibraries", function(api)
    local S = api.Settings
    local category, layout = S.RegisterVerticalLayoutCategory()
    local setting = S.RegisterProxySetting(category, "MONRA_WINDOW_SIZE", S.VarType.Number, "Window size", 100,
        function() return math.floor(MonraScale.Get() * 100 + 0.5) end,
        function(value) MonraScale.Set(value / 100) end)
    local range = S.CreateSliderOptions(MonraScale.MIN * 100, MonraScale.MAX * 100, MonraScale.STEP * 100)
    range:SetLabelFormatter(nil, function(value) return value .. "%" end)
    range.onRelease = true
    S.CreateSlider(category, setting, range,
        "Size of every Monra window and panel, on top of each addon's own size. Windows never grow past the screen.")
    S.CreateDropdown(category, S.RegisterProxySetting(category, "MONRA_THEME", S.VarType.String, "Theme",
        Theme.ORDER[1], Theme.Get, Theme.Set), function()
            local list = S.CreateControlTextContainer()
            for _, id in ipairs(Theme.ORDER) do list:Add(id, Theme.THEMES[id].name) end
            return list:GetData()
        end, "The colours of this window. Every Monra addon has its own theme choice; those left on the same as Monra Addons follow this one.")
    S.CreateDropdown(category, S.RegisterProxySetting(category, "MONRA_THEME_ACCENT", S.VarType.String,
        "Accent colour", "auto", Theme.GetAccent, Theme.SetAccent), function()
            local list = S.CreateControlTextContainer()
            list:Add("auto", "As the theme (Monra: class)")
            list:Add("class", "Class colour")
            list:Add("theme", "The theme's own")
            return list:GetData()
        end, "The highlight colour: your character's class, or the one the theme comes with.")
    layout:AddInitializer(api.CreateSettingsButtonInitializer("Frames on screen", "Edit UI", function()
        MonraHub:MakeWay()
        MonraEditMode.Open()
    end, "Every Monra addon's frames on one screen: drag and resize them, with the mouse, the keys or a controller."))
    if MonraKeyboard then
        layout:AddInitializer(api.CreateSettingsButtonInitializer("Chat keyboard", "Open keyboard", function()
            MonraHub:MakeWay()
            MonraKeyboard.Open()
        end, "An on-screen keyboard: type with the controller or the mouse."))
        S.CreateCheckbox(category, S.RegisterProxySetting(category, "MONRA_KEYBOARD_AUTO", S.VarType.Boolean,
            "Keyboard opens by itself (controller)", true, MonraKeyboard.Auto, MonraKeyboard.SetAuto),
            "Under the Gamepad UI, the chat, the mail's fields and Monra windows' own fields (prices, amounts, searches, macros) bring the on-screen keyboard up.")
        S.CreateDropdown(category, S.RegisterProxySetting(category, "MONRA_KEYBOARD_LANGUAGE", S.VarType.String,
            "Keyboard letters", "auto", MonraKeyboard.LanguageChoice, MonraKeyboard.SetLanguage), function()
                local list = S.CreateControlTextContainer()
                for _, language in ipairs(MonraKeyboard.LANGUAGES) do list:Add(language[1], language[2]) end
                return list:GetData()
            end, "The letters on the on-screen keyboard. As the game: after the language of your client (an English one keeps Polish letters, while suggestions and quick phrases stay in English).")
        S.CreateCheckbox(category, S.RegisterProxySetting(category, "MONRA_KEYBOARD_LEARN", S.VarType.Boolean,
            "Keyboard learns my words", true, MonraKeyboard.Learns, MonraKeyboard.SetLearns),
            "Words you send from the on-screen keyboard come up as suggestions. Whispers and officer chat are never learned from. Stored only on this computer.")
        layout:AddInitializer(api.CreateSettingsButtonInitializer("Learned words", "Forget", MonraKeyboard.ForgetWords,
            "Removes every word the on-screen keyboard has learned."))
    end
    if MonraGamepad and MonraGamepad.SetOff then
        S.CreateCheckbox(category, S.RegisterProxySetting(category, "MONRA_GAMEPAD", S.VarType.Boolean,
            "Gamepad support", true, function() return not MonraGamepad.IsOff() end,
            function(on) MonraGamepad.SetOff(not on) end),
            "Off: no Monra addon handles the controller, so the game's own gamepad interface or another controller addon has it. Takes a reload.")
    end
    -- (until now only /mlib auctionator and /mlib wheel)
    local function db()
        MonraLibrariesDB = MonraLibrariesDB or {}
        return MonraLibrariesDB
    end
    S.CreateCheckbox(category, S.RegisterProxySetting(category, "MONRA_FEED_AUCTIONATOR", S.VarType.Boolean,
        "Write scan prices to Auctionator", true,
        function() return not (MonraLibrariesDB and MonraLibrariesDB.feedAuctionator == false) end,
        function(value) db().feedAuctionator = value end),
        "Prices from a scan made by a Monra addon are also written to Auctionator's database.")
    if PlatformIsHandheld and PlatformIsHandheld() and not (MonraLibrariesDB and MonraLibrariesDB.windowScale) then
        layout:AddInitializer(api.CreateSettingsButtonInitializer("Handheld screen", "Use 125%",
            function() MonraScale.Set(1.25) end, "A small screen: everything a quarter bigger."))
    end
end)

local function ownScale()
    return MonraLibrariesDB and MonraLibrariesDB.scale or 1
end

-- A position saved by an older version is in the units of the shrunk window: put into the window's own ones, once.
local function migratePosition()
    local db = MonraLibrariesDB
    if not db or db.positionUnits then return end
    local saved = db.position
    local width, height = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    if saved and width > 0 and height > 0 then
        local own = ownScale()
        local k = math.min(own, width / WIDTH, height / HEIGHT) / own
        saved[3], saved[4] = (saved[3] or 0) * k, (saved[4] or 0) * k
    end
    if width > 0 then db.positionUnits = 1 end
end

-- Controller navigation: the emblems on top ("top"), what an addon's page offers ("home") or the lines of its
-- settings ("page"), and over them the list of a dropdown while one is open.
function Hub:BuildGamepad(f)
    -- the hints follow what has the focus: one bar for each set of them, made when first needed
    local padBar = CreateFrame("Frame", nil, f)
    padBar:SetSize(10, 24)
    if padBar.SetScale then padBar:SetScale(1.3) end -- the shared bar's text is small for a window this size
    padBar:SetPoint("BOTTOMLEFT", LEFT / 1.3, 10) -- (offsets grow with the scale)
    f.padBar = padBar
    local bars, shownBar = {}, nil
    local function showHints(prompts)
        local words = {}
        for i, prompt in ipairs(prompts) do words[i] = prompt.key .. " " .. prompt.label end
        local id = table.concat(words, "|")
        local bar = bars[id]
        if not bar then
            bar = MonraGamepad.CreatePromptBar(padBar, prompts, { text = STYLE.text, dim = DIM, height = 24 })
            if not bar then return end
            bar:SetPoint("LEFT", padBar, "LEFT")
            bars[id] = bar
        end
        if shownBar and shownBar ~= bar then shownBar:Hide() end
        shownBar, f.padHints = bar, id
        bar:Show()
    end

    local navZone, pageIdx = "top", 1
    local nav
    local function setZone(zone)
        navZone = zone
        f.gamepadZone = zone
    end
    setZone("top")

    local function openMenu()
        local menu = Hub.menu
        return menu and menu:IsShown() and menu or nil
    end

    local function scrollToRow(rowWidget)
        -- a page an addon draws itself (a canvas) has no lines of ours: its own widgets
        if rowWidget and not rowWidget.row and Hub.page and Hub.page.canvas then
            MonraGamepad.ScrollIntoView(rowWidget, f)
            Hub:PlaceThumb()
            return
        end
        if not (rowWidget and rowWidget.y) then return end
        local body = Hub.page and Hub.page.frame
        local viewH = f.scroll:GetHeight() or 0
        local totalH = (body and body:GetHeight()) or 0
        if viewH <= 0 or totalH <= viewH then return end
        local curY = f.scroll:GetVerticalScroll() or 0
        local top = rowWidget.y
        local bot = top + (rowWidget.height or ROW) + 12
        local nextY = curY
        if top < curY + 8 then
            nextY = math.max(0, top - 16)
        elseif bot > curY + viewH - 28 then
            nextY = math.min(totalH - viewH, bot - viewH + 28)
        end
        if nextY ~= curY then
            f.scroll:SetVerticalScroll(nextY)
            Hub:PlaceThumb()
        end
    end

    local function popup()
        local scrim = Hub.linkScrim
        return scrim and scrim:IsShown() and Hub.linkBox.done or nil
    end

    local function pageRows()
        local page = Hub.page
        if page and page.canvas then
            local found = MonraGamepad.Collect(page.canvas)
            if #found > 0 and f.reload:IsShown() then found[#found + 1] = f.reload end
            return found
        end
        if not (page and type(page.widgets) == "table") then return {} end
        local out = {}
        for _, w in ipairs(page.widgets) do
            if w.row and w.row.kind ~= "header" and w.control and w:IsShown() then out[#out + 1] = w end
        end
        if #out > 0 then
            if f.reset:IsShown() then out[#out + 1] = f.reset end
            if f.reload:IsShown() then out[#out + 1] = f.reload end
        end
        return out
    end

    -- the front page as it stands on screen: a list of lines, each with what is side by side on it
    local function homeLines()
        local lines = {}
        local function line(...)
            local shown = {}
            for i = 1, select("#", ...) do
                local b = select(i, ...)
                if b and b:IsShown() then shown[#shown + 1] = b end
            end
            if #shown > 0 then lines[#lines + 1] = shown end
        end
        local home = f.home
        line(f.feedback) -- at the top right, over the lines
        for _, row in ipairs(home.rows) do line(row) end
        line(home.open, home.settings, f.store)
        line(f.ribbon.choose, f.ribbon.all)
        -- (with the mouse Edit UI is in the footer too, but only the pad needs to walk to it)
        line(f.reload, MonraGamepad.IsGamepadStyle() and f.edit or nil)
        return lines
    end

    local function homeItems()
        local out = {}
        for _, line in ipairs(homeLines()) do
            for _, b in ipairs(line) do out[#out + 1] = b end
        end
        return out
    end

    local function contentItems()
        if Hub.view == "home" then return homeItems(), "home" end
        return pageRows(), "page"
    end

    local function currentItems()
        local done = popup()
        if done then return { done } end
        local menu = openMenu()
        if menu then return menu.buttons end
        if navZone ~= "top" then
            local rows = contentItems()
            if #rows > 0 then return rows end
            setZone("top")
        end
        local list = {}
        for i = 1, TILES do list[#list + 1] = f.tabs[i] end
        return list
    end

    local function toContent()
        local items, zone = contentItems()
        if #items == 0 then return false end
        setZone(zone)
        pageIdx = 1
        -- the front page is entered on its first line, not on the report button above it
        nav.SetIndex(zone == "home" and items[1] == f.feedback and #items > 1 and 2 or 1)
        return true
    end

    local function toTop()
        if f.gamepadEdit then f.gamepadEdit:ClearFocus() f.gamepadEdit = nil end
        if ADDONS[Hub.selected].shared then Hub:Select(1) end
        setZone("top")
        nav.SetIndex(Hub.selected)
    end

    local function adjustSlider(rw, delta)
        local row = rw and rw.row
        if not (row and row.kind == "slider" and row.range and row.setting) then return false end
        local r = row.range
        local step = tonumber(r.step) or 1
        local cur = tonumber(row.setting:GetValue()) or r.min
        local nextVal = math.floor((cur + delta * step - r.min) / step + 0.5) * step + r.min
        change(row, math.max(r.min, math.min(r.max, nextVal)))
        if rw.refresh then rw.refresh() end
        return true
    end

    -- the focused slider wears the pictures of the D-pad that moves it, one at each end
    local marked
    local function markSlider(item)
        if marked then
            marked.padLeft:Hide()
            marked.padRight:Hide()
            marked = nil
        end
        local control = item and item.row and item.row.kind == "slider" and item.control
        if not (control and MonraGamepad.IsGamepadStyle()) then return end
        if not control.padLeft then
            control.padLeft = text(control, "GameFontHighlight", STYLE.text)
            control.padLeft:SetPoint("RIGHT", control, "LEFT", -6, 0)
            control.padRight = text(control, "GameFontHighlight", STYLE.text)
            control.padRight:SetPoint("LEFT", control, "RIGHT", 0, 0)
        end
        control.padLeft:SetText((MonraGamepad.ButtonGlyph("PADDLEFT", 18)))
        control.padRight:SetText((MonraGamepad.ButtonGlyph("PADDRIGHT", 18)))
        control.padLeft:Show()
        control.padRight:Show()
        marked = control
    end

    -- a switch or a module's line: D-pad left turns it off, right turns it on
    local function switchTo(item, on)
        local row = item and item.row
        if not row then return false end
        if row.kind == "module" then
            local count, all = row:CountOn()
            if all > 0 and (count > 0) ~= on then item.switch:Click("LeftButton") end
        elseif row.kind == "checkbox" then
            if (row.setting:GetValue() and true or false) ~= on then item.control:Click("LeftButton") end
        else
            return false
        end
        return true
    end

    local function syncHints()
        -- back on the mouse the buttons take the foot again: the hints leave it
        local onPad = MonraGamepad.IsGamepadStyle() and true or false
        padBar:SetShown(onPad)
        if not (nav and f:IsShown() and onPad) then return end
        local prompts = {}
        local function add(key, label) prompts[#prompts + 1] = { key = key, label = label } end
        if popup() then
            add("A", "Close")
            add("B", "Close")
            return showHints(prompts)
        end
        if openMenu() then
            add("A", "Select")
            add("B", "Back")
            return showHints(prompts)
        end
        local item = navZone ~= "top" and currentItems()[nav.GetIndex()] or nil
        local kind = item and item.row and item.row.kind
        local tabs = 0
        for _, tab in ipairs(f.pageTabs) do
            if tab:IsShown() then tabs = tabs + 1 end
        end
        add("LB/RB", navZone == "page" and tabs > 1 and "Tab" or "Addon")
        local body = Hub.view == "settings" and Hub.page and Hub.page.frame
        if body and (body:GetHeight() or 0) > (f.scroll:GetHeight() or 0) then add("LT/RT", "Scroll") end
        if kind == "checkbox" or kind == "module" then
            add("D-Pad", "Off / On")
        elseif kind == "slider" then
            add("D-Pad", "Change")
        end
        add("A", kind == "module" and "Unfold / fold" or kind == "checkbox" and "Switch" or "Select")
        add("B", navZone == "top" and "Close" or "Back")
        add("X", "Who does what")
        local addon = ADDONS[Hub.selected or 1]
        if addon and not addon.shared and isLoaded(addon.folder) and SlashCmdList[addon.slash] then
            add("Y", addon.open or "Open")
        end
        showHints(prompts)
    end

    nav = MonraGamepad.AttachNav(f, {
        promptBar = padBar,
        ringColor = STYLE.accent,
        getItems = currentItems,
        canRepeat = function(item)
            return navZone == "page" and item ~= nil and item.row ~= nil and item.row.kind == "slider"
        end,
        startIndex = function()
            if Hub.menu then Hub.menu:Hide() end
            setZone("top")
            return math.min(Hub.selected or 1, TILES)
        end,
        onMove = function(dir)
            if popup() then return true end
            local menu = openMenu()
            if menu then
                -- left and right jump between the columns of a long list
                if dir == "UP" or dir == "DOWN" then return false end
                local count = 0
                for _, b in ipairs(menu.buttons) do
                    if b:IsShown() then count = count + 1 end
                end
                if count == 0 then return true end
                local rows = math.ceil(count / math.ceil(count / 14))
                local nextIdx = nav.GetIndex() + (dir == "RIGHT" and rows or -rows)
                if nextIdx >= 1 and nextIdx <= count then nav.SetIndex(nextIdx) end
                return true
            end
            if navZone == "top" then
                if dir == "DOWN" then return toContent() end
                return dir == "UP" -- AttachNav walks the emblems left and right
            end
            if navZone == "home" then
                local lines, at, index = homeLines(), nav.GetIndex(), 0
                for n, line in ipairs(lines) do
                    for column, item in ipairs(line) do
                        if index + column == at then
                            if dir == "LEFT" or dir == "RIGHT" then
                                local to = column + (dir == "RIGHT" and 1 or -1)
                                if not switchTo(item, dir == "RIGHT") and line[to] then
                                    nav.SetIndex(index + to)
                                end
                            elseif dir == "UP" and n == 1 then
                                toTop()
                            elseif dir == "UP" then
                                nav.SetIndex(index - #lines[n - 1] + 1)
                            elseif lines[n + 1] then
                                nav.SetIndex(index + #line + 1)
                            end
                            return true
                        end
                    end
                    index = index + #line
                end
                return false
            end
            if dir == "UP" and nav.GetIndex() == 1 then
                toTop()
                return true
            end
            local item = pageRows()[nav.GetIndex()]
            if item and not item.row and item.GetObjectType and item:GetObjectType() == "Slider"
                and (dir == "LEFT" or dir == "RIGHT") then
                local step = item:GetValueStep()
                item:SetValue(item:GetValue() + (dir == "RIGHT" and 1 or -1) * ((step and step > 0) and step or 1))
                return true
            end
            if item and item.step and (dir == "LEFT" or dir == "RIGHT") then
                item.step(dir == "LEFT" and -1 or 1)
                return true
            end
            if (dir == "LEFT" or dir == "RIGHT") and switchTo(item, dir == "RIGHT") then return true end
            if dir == "LEFT" then
                adjustSlider(item, -1)
                return true
            elseif dir == "RIGHT" then
                adjustSlider(item, 1)
                return true
            end
            return false
        end,
        onFocus = function(item, idx)
            markSlider(item)
            syncHints()
            if openMenu() or popup() then return end
            -- moved off the reset button: it asks again the next time
            if item ~= f.reset and f.reset.sure then
                f.reset.sure = false
                f.reset.label:SetText(Hub:ResetText())
            end
            if navZone ~= "page" then Hub:Help() end -- off the lines: their tooltip goes
            if navZone == "page" then
                pageIdx = idx
                scrollToRow(item)
                -- the tooltip follows the controller as it follows the mouse
                if item.row then Hub:Help(item.row.name, item.row.tooltip, item) else Hub:Help() end
            elseif navZone == "top" and Hub.selected ~= idx then
                Hub:Select(idx)
            end
        end,
        onConfirm = function(item)
            if popup() or openMenu() then
                item:Click("LeftButton")
            elseif navZone == "top" then
                toContent()
            elseif navZone == "home" then
                if item.row then
                    item.control:Click("LeftButton")
                else
                    MonraGamepad.Press(item, "LeftButton")
                    -- "All settings" and "Settings for all addons" lead to lines: stand on the first
                    if Hub.view == "settings" then toContent() end
                end
            elseif not item.row then
                MonraGamepad.Press(item, "LeftButton") -- "Reload to apply", or a widget of a canvas page
            elseif item.row.kind == "slider" then
                adjustSlider(item, 1)
            elseif item.row.kind == "edit" then
                f.gamepadEdit = item.control
                item.control:SetFocus()
            else
                item.control:Click("LeftButton")
            end
        end,
        onTab = function(delta)
            if popup() then return end
            if openMenu() then Hub.menu:Hide() end
            local tabs = 0
            for _, tab in ipairs(f.pageTabs) do
                if tab:IsShown() then tabs = tabs + 1 end
            end
            if navZone == "page" and tabs > 1 then
                local cur = Hub.pageOf[Hub.selected] or 1
                Hub:ShowPage(((cur - 1 + delta) % tabs) + 1)
                if not toContent() then toTop() end
                return
            end
            local zone = navZone
            local target = (((Hub.selected or 1) - 1 + delta) % TILES) + 1
            -- (the settings of all addons stand outside the row: the bumpers go to its ends)
            if ADDONS[Hub.selected or 1].shared then target = delta > 0 and 1 or TILES end
            Hub:Select(target)
            if zone ~= "top" and not toContent() then toTop() end
        end,
        onPage = function(delta)
            if openMenu() or popup() then return end
            local body = Hub.page and Hub.page.frame
            local limit = math.max(0, (body and body:GetHeight() or 0) - f.scroll:GetHeight())
            local nextY = math.max(0, math.min(limit, f.scroll:GetVerticalScroll() + delta * ROW * 4))
            f.scroll:SetVerticalScroll(nextY)
            Hub:PlaceThumb()
            if navZone ~= "page" then return end
            -- the focus follows, so it never points at a line scrolled out of view
            for i, w in ipairs(pageRows()) do
                if w.y and w.y >= nextY then
                    nav.SetIndex(i)
                    return
                end
            end
        end,
        onX = function()
            if not popup() then Hub:OpenConflicts() end
        end,
        onY = function()
            if Hub.selected and not popup() then Hub:OpenAddon(Hub.selected) end
        end,
        onCancel = function()
            -- inside an unfolded module: B folds it first and stands on its line
            local item = navZone == "page" and not openMenu() and pageRows()[nav.GetIndex()]
            local row = item and item.row
            local module = row and (row.kind == "module" and row or row.module)
            if Hub.linkScrim and Hub.linkScrim:IsShown() then
                Hub.linkScrim:Hide()
            elseif openMenu() then
                Hub.menu:Hide()
            elseif f.results and f.results:IsShown() then
                f.results:Hide()
            elseif module and module.open then
                module.open = false
                Hub:Refresh()
                for i, w in ipairs(pageRows()) do
                    if w.row == module then nav.SetIndex(i) end
                end
            elseif navZone == "page" and not ADDONS[Hub.selected].shared then
                Hub:Select(Hub.selected, "home")
                toContent()
            elseif navZone ~= "top" then
                toTop()
            else
                f:Hide()
            end
        end,
    })
    f.gamepadNav = nav

    -- what has the focus changes in many ways (a click, a fold, a popup, a page change): update hints on events
    local linkFrom
    hooksecurefunc(Hub, "ShowLink", function()
        local scrim = Hub.linkScrim
        if not scrim.gamepadHooked then
            scrim.gamepadHooked = true
            scrim:HookScript("OnHide", function()
                nav.SetIndex(linkFrom or 1)
                syncHints()
            end)
        end
        linkFrom = nav.GetIndex()
        nav.SetIndex(1)
        syncHints()
    end)

    MonraGamepad.OnStyleChanged(function()
        Hub:Help()
        Hub:SyncFooter()
        padBar:SetShown(MonraGamepad.IsGamepadStyle() and true or false)
        if f:IsShown() then
            Hub:Refresh() -- the module lines say what the pad does
            syncHints()
        end
    end)
    f:HookScript("OnShow", function()
        Hub:SyncFooter()
        syncHints()
    end)
    -- a click with the mouse, a search result or another addon opening its page: the focus follows
    hooksecurefunc(Hub, "Select", function()
        -- on lines of settings the pad starts on them; an addon's page starts on its emblem
        if Hub.view == "settings" and #pageRows() > 0 then
            setZone("page")
            nav.SetIndex(1)
        else
            setZone("top")
            nav.SetIndex(Hub.selected)
        end
        syncHints()
    end)
    hooksecurefunc(Hub, "ShowPage", function() syncHints() end)
    hooksecurefunc(Hub, "ShowMenu", function(_, _, choices, current)
        local menu = openMenu()
        if not menu then
            syncHints()
            return
        end
        if not menu.gamepadHooked then
            menu.gamepadHooked = true
            menu:HookScript("OnHide", function()
                nav.SetIndex(pageIdx)
                syncHints()
            end)
        end
        local at = 1
        for i, choice in ipairs(choices) do
            if choice.value == current then at = i end
        end
        nav.SetIndex(at)
        syncHints()
    end)
end

function Hub:Build()
    local f = CreateFrame("Frame", "MonraHubFrame", UIParent)
    self.frame = f
    f:SetSize(WIDTH, HEIGHT)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        x, y = MonraScale.ToSaved(self, x, y)
        MonraLibrariesDB = MonraLibrariesDB or {}
        MonraLibrariesDB.position = { point, relative, x, y }
    end)
    migratePosition()
    local function place()
        local saved = MonraLibrariesDB and MonraLibrariesDB.position
        if not saved then return end
        local x, y = MonraScale.FromSaved(f, saved[3], saved[4])
        f:ClearAllPoints()
        f:SetPoint(saved[1], UIParent, saved[2], x, y)
    end
    place()
    f:SetScript("OnShow", function() Hub:Refresh() end)
    MonraScale.Register(f, { own = ownScale, fit = true, place = place })
    background(f, STYLE.bg, 1) -- solid: a window open behind would show through the text
    outline(f, GOLD, 1)
    f:Hide()
    f:HookScript("OnHide", function()
        Hub:Help()
        Hub:AskReload()
    end)

    -- the header in two rows: the name with search and close, then the addons as tabs, as games lay out their menus
    -- flat and neutral, as on the addons' own windows: the tabs stand on the lighter strip
    rect(f, "BORDER", STYLE.panel, 1, 2, HEAD, WIDTH - 4, TOP - HEAD - 2)
    rect(f, "ARTWORK", STYLE.border, 0.8, 2, HEAD - 1, WIDTH - 4, 1)
    rect(f, "ARTWORK", GOLD, 1, 1, TOP - 2, WIDTH - 2, 2)

    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(LOGO)
    closeUp(logo, "MonraLibraries")
    logo:SetSize(40, 40)
    logo:SetPoint("TOPLEFT", 18, -7)
    local head = text(f, "QuestFont_Huge", GOLD_TEXT)
    head:SetPoint("LEFT", logo, "RIGHT", 12, 0)
    head:SetWordWrap(false)
    head:SetText(TITLE)

    local close = button(f, "X", 34, 34, function() f:Hide() end, true)
    close:SetPoint("TOPRIGHT", -14, -10)
    local search = CreateFrame("EditBox", nil, f)
    search.monraField = true -- the pad keyboard may fill it
    search:SetSize(260, 34)
    search:SetPoint("RIGHT", close, "LEFT", -8, 0)
    background(search, STYLE.bg)
    outline(search, STYLE.border)
    search:SetFontObject("GameFontHighlight")
    bigger(search)
    search:SetTextInsets(10, 10, 0, 0)
    search:SetAutoFocus(false)
    local hint = text(search, "GameFontHighlight", DIM)
    hint:SetPoint("LEFT", 10, 0)
    hint:SetText("Search settings...")
    search:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        Hub:ShowResults(self:GetText())
    end)
    search:SetScript("OnEnterPressed", function(self)
        local first = Hub:Find(self:GetText())[1]
        if not first then return end
        f.results:Hide()
        self:ClearFocus()
        Hub:Jump(first)
    end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    f.search = search
    f.results = CreateFrame("Frame", nil, f)
    f.results:SetFrameStrata("DIALOG")
    f.results:SetPoint("TOPRIGHT", close, "BOTTOMRIGHT", 0, -6)
    f.results:EnableMouse(true)
    background(f.results, STYLE.panel, 1)
    outline(f.results, GOLD, 0.8)
    f.results.buttons = {}
    f.results.note = text(f.results, "GameFontHighlightSmall", STYLE.text)
    f.results.note:SetPoint("BOTTOMLEFT", 10, 8)
    f.results:Hide()

    f.tabs, f.pageTabs = {}, {}
    local from = 48 -- the shoulder buttons' pictures stand outside the tabs
    local slot = math.floor((WIDTH - 2 * from) / math.max(TILES, 1))
    local high = TOP - HEAD - 2
    for i = 1, TILES do
        local addon = ADDONS[i]
        local tab = CreateFrame("Button", nil, f)
        tab:SetSize(slot - 4, high)
        tab:SetPoint("TOPLEFT", from + (i - 1) * slot + 2, -HEAD)
        local hover = tab:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        fill(hover, STYLE.text, 0.07)
        -- the emblem and the name side by side, centred as one
        tab.label = text(tab, "GameFontHighlight", STYLE.text)
        tab.label:SetWordWrap(false)
        tab.label:SetText(addon.title)
        local words = math.min(math.ceil(tab.label:GetStringWidth() or 0), slot - 68)
        tab.label:SetWidth(words + 2)
        tab.label:SetPoint("LEFT", tab, "CENTER", 30 - words / 2, 0)
        tab.icon = tab:CreateTexture(nil, "ARTWORK")
        tab.icon:SetPoint("CENTER", tab, "CENTER", -(words / 2) - 6, 0)
        tab.icon:SetSize(44, 44)
        setIcon(tab.icon, addon)
        closeUp(tab.icon, addon.folder)
        for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
            { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local line = tab:CreateTexture(nil, "OVERLAY")
            line:SetPoint(side[1], tab.icon, side[1])
            line:SetPoint(side[2], tab.icon, side[2])
            if side[3] then line:SetHeight(1) else line:SetWidth(1) end
            fill(line, GOLD, 0.85)
        end
        -- the picked one: lit from below, over a gold bar
        local light = tab:CreateTexture(nil, "BACKGROUND")
        light:SetPoint("BOTTOMLEFT")
        light:SetPoint("BOTTOMRIGHT")
        light:SetHeight(high - 6)
        fade(light, GOLD, 0.3, 0)
        local bar = tab:CreateTexture(nil, "OVERLAY")
        bar:SetPoint("BOTTOMLEFT", 6, 0)
        bar:SetPoint("BOTTOMRIGHT", -6, 0)
        bar:SetHeight(4)
        fill(bar, GOLD_TEXT, 1)
        tab.edges = { light, bar }
        tab:SetScript("OnClick", function() Hub:Select(i) end)
        f.tabs[i] = tab
    end
    f.shoulders = {}
    for n, key in ipairs({ "PADLSHOULDER", "PADRSHOULDER" }) do
        local mark = text(f, "GameFontHighlight", STYLE.text)
        mark.key = key
        mark:SetPoint("CENTER", f, "TOPLEFT", n == 1 and from / 2 or WIDTH - from / 2, -HEAD - high / 2)
        mark:Hide()
        f.shoulders[n] = mark
    end

    self:BuildHome()

    -- the strip over the settings
    local banner = CreateFrame("Frame", nil, f)
    banner:SetPoint("TOPLEFT", 2, -TOP)
    banner:SetSize(WIDTH - 4, BANNER)
    f.banner = banner
    banner.art = banner:CreateTexture(nil, "BACKGROUND")
    banner.art:SetAllPoints()
    local shadow = banner:CreateTexture(nil, "BORDER")
    shadow:SetAllPoints()
    shadow:ClearAllPoints()
    shadow:SetPoint("TOPLEFT")
    shadow:SetSize(600, BANNER)
    fade(shadow, STYLE.bg, 0.92, 0, "HORIZONTAL")
    rect(banner, "ARTWORK", GOLD, 0.7, 0, BANNER - 1, WIDTH - 4, 1)
    f.title = text(banner, TITLE_FONT, GOLD_TEXT)
    f.title:SetFont("Fonts\\MORPHEUS.TTF", 36)
    f.title:SetPoint("TOPLEFT", LEFT, -14)
    f.version = text(banner, "GameFontHighlightSmall", DIM)
    f.version:SetPoint("TOPLEFT", LEFT, -58)
    f.open = button(banner, "Open", 190, 34, function() Hub:OpenAddon(Hub.selected) end, true, "primary")
    f.open:SetPoint("TOPRIGHT", -LEFT + 2, -25)
    f.back = button(banner, "< Back", 90, 34, function() Hub:Select(Hub.selected, "home") end, true)
    f.back:SetPoint("RIGHT", f.open, "LEFT", -10, 0)

    f.feedback = button(f, "Report a bug / idea", 180, 34, function() Hub:FeedbackLink(ADDONS[Hub.selected]) end,
        true, "accent")
    f.feedback:SetFrameLevel(f:GetFrameLevel() + 30) -- over the painted page
    f.feedback:Hide()

    f.scroll = CreateFrame("ScrollFrame", nil, f)
    f.scroll:SetPoint("TOPLEFT", LEFT, -TOP - BANNER - TAB - 16)
    f.scroll:SetPoint("BOTTOMRIGHT", -(WIDTH - LEFT - BODY), FOOT + 8)
    f.scroll:EnableMouseWheel(true)
    f.scroll:SetScript("OnMouseWheel", function(self, delta)
        if Hub.menu then Hub.menu:Hide() end
        Hub:Help() -- (the line under a tooltip moves away)
        local body = Hub.page and Hub.page.frame
        local limit = math.max(0, (body and body:GetHeight() or 0) - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(limit, self:GetVerticalScroll() - delta * ROW * 2)))
        Hub:PlaceThumb()
    end)
    f.track = f:CreateTexture(nil, "ARTWORK")
    f.track:SetPoint("TOPLEFT", f.scroll, "TOPRIGHT", 8, 0)
    f.track:SetPoint("BOTTOMLEFT", f.scroll, "BOTTOMRIGHT", 8, 0)
    f.track:SetWidth(4)
    fill(f.track, STYLE.text, 0.05)
    f.more = CreateFrame("Frame", nil, f)
    f.more:SetPoint("BOTTOMLEFT", f.scroll, "BOTTOMLEFT")
    f.more:SetSize(BODY, 36)
    f.more:SetFrameLevel(f:GetFrameLevel() + 20) -- over the lines of the page
    local veil = f.more:CreateTexture(nil, "OVERLAY")
    veil:SetAllPoints()
    fade(veil, STYLE.bg, 1, 0)
    f.tabRule = f:CreateTexture(nil, "ARTWORK")
    f.tabRule:SetSize(WIDTH - 2 * LEFT, 1)
    fill(f.tabRule, STYLE.border)
    f.thumb = f:CreateTexture(nil, "OVERLAY")
    f.thumb:SetWidth(4)
    fill(f.thumb, STYLE.accent, 0.6)

    -- the news under an addon's page
    local ribbon = CreateFrame("Frame", nil, f)
    ribbon:SetPoint("BOTTOMLEFT", 2, FOOT)
    ribbon:SetSize(WIDTH - 4, RIBBON)
    background(ribbon, STYLE.panel, 1)
    rect(ribbon, "ARTWORK", GOLD, 1, 0, 0, WIDTH - 4, 2)
    f.ribbon = ribbon
    ribbon.prices = text(ribbon, "GameFontHighlightSmall", STYLE.text)
    ribbon.prices:SetPoint("LEFT", LEFT, 0)
    ribbon.prices:SetWidth(520)
    ribbon.prices:SetWordWrap(true)
    ribbon.warning = text(ribbon, "GameFontNormal", { 1, 0.7, 0.36 })
    ribbon.warning:SetPoint("LEFT", ribbon.prices, "RIGHT", 16, 0)
    ribbon.choose = button(ribbon, "Choose", 100, 30, function() Hub:OpenConflicts() end, true, "accent")
    ribbon.choose:SetPoint("LEFT", ribbon.warning, "RIGHT", 12, 0)
    ribbon.all = button(ribbon, "Settings for all addons", 200, 30, function() Hub:Select(#ADDONS) end, true)
    ribbon.all:SetPoint("RIGHT", -LEFT, 0)
    f.tabs[#ADDONS] = ribbon.all

    rect(f, "BORDER", GOLD, 0.35, 1, HEIGHT - FOOT, WIDTH - 2, 1)
    local conflicts = button(f, "Who does what", 160, 32, function() Hub:OpenConflicts() end, true)
    f.conflicts = conflicts
    f.edit = button(f, "Edit UI", 130, 32, function()
        f:Hide()
        MonraEditMode.Open()
    end, true)
    conflicts:SetPoint("BOTTOMLEFT", LEFT, 10)
    f.hint = text(f, "GameFontHighlightSmall", DIM)
    f.hint:SetPoint("BOTTOMLEFT", LEFT, 20)
    f.hint:SetText("/monraaddons opens this window, Esc closes it. Drag it to move it.")
    local reset
    reset = button(f, "Reset this page", 160, 32, function()
        if not reset.sure then
            reset.sure = true
            reset.label:SetText("Click again to reset")
            return
        end
        Hub:ResetPage()
    end, true)
    reset:SetPoint("LEFT", conflicts, "RIGHT", 10, 0)
    Theme.Text(reset.label, DIM, 1) -- rarely wanted
    f.reset = reset
    f.reload = button(f, "Reload to apply", 160, 32, reloadUI, true)
    f.reload:SetPoint("LEFT", reset, "RIGHT", 10, 0)
    Theme.Text(f.reload.label, STYLE.accent, 1)
    f.reload:Hide()
    local done = button(f, "Close", 130, 32, function() f:Hide() end, true)
    done:SetPoint("BOTTOMRIGHT", -LEFT, 10)
    f.done = done

    if MonraGamepad and MonraGamepad.AttachNav then try(Hub.BuildGamepad, Hub, f) end
    if CloseOnEscape then
        CloseOnEscape(f, "MonraHubFrame") -- Esc closes it
    elseif UISpecialFrames then
        table.insert(UISpecialFrames, "MonraHubFrame")
    end
end

function Hub:Open(selectIndex, selectView)
    if not self.frame then self:Build() end
    self.waiting, self.fromConflicts = nil, nil
    self:ApplyScale()
    self:Select(selectIndex or self.selected, selectView or self.view)
    self.frame:Show()
end

-- an addon asking for its settings (its slash command, its minimap button) gets them, not its front page
function Hub:OpenAt(folder)
    local inside = folded[folder]
    if inside then
        self:OpenAt(inside.into)
        local model = self:Model(inside.into)
        for i, page in ipairs(model and model.pages or {}) do
            if page.title == inside.page then self:ShowPage(i) end
        end
        return true
    end
    for i, addon in ipairs(ADDONS) do
        if addon.folder == folder then
            self:Open(i, "settings")
            return true
        end
    end
    self:Open()
    return true
end

function Hub:AddOptionsEntry()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local page = CreateFrame("Frame")
    local title = text(page, "GameFontNormalHuge", STYLE.text)
    title:SetPoint("TOP", 0, -60)
    title:SetText(TITLE)
    local sub = text(page, "GameFontHighlight", STYLE.text)
    sub:SetPoint("TOP", title, "BOTTOM", 0, -10)
    sub:SetText("All settings of the Monra addons are in one window.")
    local open = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    open:SetSize(220, 34)
    open:SetPoint("TOP", sub, "BOTTOM", 0, -24)
    open:SetText("Open Monra Addons")
    open:SetScript("OnClick", function()
        -- (the game's settings are not closed from our code: that taints them. Ours opens over them)
        Hub:Open()
        if Hub.frame then Hub.frame:Raise() end
    end)
    local category = Settings.RegisterCanvasLayoutCategory(page, NAME)
    Settings.RegisterAddOnCategory(category)
    self.category = category
end

function Hub:Toggle()
    if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Open() end
end

-- The Esc menu button. It goes under the last button and makes the menu that much taller. It is placed from the
-- top, so another addon adding its own button at the bottom afterwards lands below it.
-- the Blizzard buttons of the menu: the one ours goes under (Shop, else Options)
local function anchorButton(menu)
    local anchor
    if menu.buttonPool then
        for button in menu.buttonPool:EnumerateActive() do
            local label = button:GetText()
            if label == BLIZZARD_STORE then return button end
            if label == GAMEMENU_OPTIONS then anchor = button end
        end
    end
    return anchor
end

-- the last of the buttons other addons have already hung under it, so ours does not cover them
local function lowest(menu, anchor, own)
    local children = { menu:GetChildren() }
    local last, found = anchor, true
    while found do
        found = false
        for _, child in ipairs(children) do
            if child ~= own and child ~= last and not (child.IsForbidden and child:IsForbidden())
                and child:IsShown() and child:GetNumPoints() > 0 then
                local point, to, toPoint = child:GetPoint(1)
                if point == "TOP" and to == last and toPoint == "BOTTOM" then
                    last, found = child, true
                    break
                end
            end
        end
    end
    return last
end

-- has a skin taken the game's art off this button?
local function stripped(button)
    local art = button and button.Center
    if not art then return false end
    return not art:IsShown() or art:GetAlpha() == 0 or not (art:GetAtlas() or art:GetTexture())
end

-- for a skin we do not know: a plain dark button, close to any flat UI
local function flatten(button)
    for _, key in ipairs({ "Left", "Center", "Right" }) do
        if button[key] then button[key]:SetAlpha(0) end
    end
    local highlight = button:GetHighlightTexture()
    if highlight then highlight:SetAlpha(0) end
    local edge = button:CreateTexture(nil, "BACKGROUND", nil, -2)
    edge:SetPoint("TOPLEFT", 2, -2)
    edge:SetPoint("BOTTOMRIGHT", -2, 2)
    edge:SetColorTexture(0.3, 0.3, 0.3, 1)
    local face = button:CreateTexture(nil, "BACKGROUND", nil, -1)
    face:SetPoint("TOPLEFT", 3, -3)
    face:SetPoint("BOTTOMRIGHT", -3, 3)
    face:SetColorTexture(0.08, 0.08, 0.08, 1)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(face)
    hover:SetColorTexture(1, 1, 1, 0.08)
end

-- A button of our own never joins the menu's pool (an addon's entry there taints Shop, Edit Mode and the others),
-- so skins do not see it by themselves: take the neighbour's font, and ask the skins that can dress one button.
local function dress(button, anchor)
    local font, theirs = button:GetFontString(), anchor and anchor:GetFontString()
    if font and theirs then
        local file, size, flags = theirs:GetFont()
        if file then font:SetFont(file, size, flags) end
    end
    if button.dressed then return end
    pcall(function()
        if EllesmereUI and EllesmereUI._StyleGameMenuButton then
            EllesmereUI._StyleGameMenuButton(button)
            button.dressed = true
            return
        end
        local E = ElvUI and ElvUI[1]
        local look = E and E.private and E.private.skins and E.private.skins.blizzard
        if look and look.enable and look.misc then
            E:GetModule("Skins"):HandleButton(button)
            button.dressed = true
        end
    end)
    if not button.dressed and stripped(anchor) then
        button.dressed = true
        flatten(button)
    end
end

-- HideUIPanel called from an addon leaves taint behind in the game's panel bookkeeping, and the game menu's Exit Game
-- is then blocked and blamed on us. The game's own restricted code hides the window instead. The handler only holds a
-- reference to it: made a child of the window it would turn that window protected. Out of a fight only.
local hider
local function hideSecurely(frame)
    hider = hider or CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    SecureHandlerSetFrameRef(hider, "theirs", frame)
    SecureHandlerExecute(hider, [[self:GetFrameRef("theirs"):Hide()]])
end

-- A hidden menu keeps its "center" slot, and the game then refuses to open the bags. Showing any panel empties the
-- slots of hidden frames first, in the game's own code: this one hides itself at once.
local nudge
local function repairPanels()
    if not ShowUIPanel then return end
    if not nudge then
        nudge = CreateFrame("Frame", nil, UIParent)
        nudge:Hide()
        nudge:SetAttribute("UIPanelLayout-defined", true)
        nudge:SetAttribute("UIPanelLayout-area", "left")
        nudge:SetAttribute("UIPanelLayout-whileDead", 1)
        nudge:SetScript("OnShow", nudge.Hide)
    end
    ShowUIPanel(nudge)
end

-- With the gamepad UI only HideUIPanel gives the D-pad and face buttons back, so there the taint is put up with.
local function closeMenu(menu)
    if InCombatLockdown and InCombatLockdown() then return end
    local pad = MonraGamepad
    if pad and (pad.IsPadInterface or pad.IsGamepadStyle)() then
        if HideUIPanel then HideUIPanel(menu) end
        return
    end
    hideSecurely(menu)
    repairPanels()
end

-- the same button as the menu's own, under Shop (and under other addons' buttons there)
function Hub:AddMenuButton(menu)
    if not menu or self.menuButton then return end
    local b = CreateFrame("Button", nil, menu, "MainMenuFrameButtonTemplate")
    self.menuButton = b
    b:SetSize(200, 35)
    b:SetScript("OnClick", function()
        closeMenu(menu)
        Hub:Open()
    end)
    local baseHeight
    local function place()
        -- in a fight the game's menu is protected: resizing it or moving its buttons is blocked and blamed on us,
        -- so ours goes under it and nothing of the menu's is touched
        if InCombatLockdown and InCombatLockdown() then
            b:ClearAllPoints()
            b:SetText(TITLE)
            dress(b, anchorButton(menu))
            b:SetPoint("TOP", menu, "BOTTOM", 0, -4)
            return
        end
        local height = menu:GetHeight()
        if not menu.Layout then
            if baseHeight and math.abs(height - baseHeight) < 0.5 then return end
            baseHeight = height
        end
        local anchor = anchorButton(menu)
        b:ClearAllPoints()
        b:SetText(TITLE)
        dress(b, anchor)
        if not anchor then -- an unknown menu: at the bottom
            b:SetPoint("TOP", menu, "TOP", 0, -(height - 14))
            local targetH = height + 40
            menu:SetHeight(targetH)
            if not menu.Layout then baseHeight = targetH end
            return
        end
        local width, tall = anchor:GetWidth(), anchor:GetHeight()
        b:SetSize(width, tall)
        local last = lowest(menu, anchor, b)
        local gap = last == anchor and 12 or 4
        b:SetPoint("TOP", last, "BOTTOM", 0, -gap)
        local extra = tall + gap
        if anchor.layoutIndex then
            for button in menu.buttonPool:EnumerateActive() do
                if button.layoutIndex and button.layoutIndex > anchor.layoutIndex then
                    local point, to, toPoint, x, y = button:GetPoint(1)
                    if point then
                        button:ClearAllPoints()
                        button:SetPoint(point, to, toPoint, x, (y or 0) - extra)
                    end
                end
            end
        end
        local targetH = height + extra
        menu:SetHeight(targetH)
        if not menu.Layout then baseHeight = targetH end
    end
    if menu.Layout then -- the menu sizes itself again on every layout
        hooksecurefunc(menu, "Layout", place)
    else
        menu:HookScript("OnShow", place)
    end
end

SLASH_MONRAHUB1 = "/monraaddons"
SlashCmdList.MONRAHUB = function() Hub:Toggle() end

-- once everyone else has hooked the menu, so that ours runs last and sees their buttons
local starter = CreateFrame("Frame")
starter:RegisterEvent("PLAYER_ENTERING_WORLD")
starter:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    C_Timer.After(0, function() Hub:AddMenuButton(GameMenuFrame) end)
end)
Hub:AddOptionsEntry()
