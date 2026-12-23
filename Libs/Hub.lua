-- Monra Addons: the hub of Monratis' addons. A button in the Esc menu opens one window: the addons on the left,
-- an addon's pages as tabs on top, all its settings below. An addon fills its pages with MonraHub:Register (see
-- HubSettings.lua); one that did not (an older version) gets its description and a button to its own settings.
local NAME, DESCRIPTION = "Monra Addons", "Settings of all Monra addons"

local ADDONS = {
    { folder = "QuestTrackerPro", title = "Quest Buddy", section = "Gameplay", slash = "QUESTTRACKERPRO", arg = "",
        command = "/qb", window = "up", open = "Upgrades",
        about = "Quest tracker with routes, map markers, party progress and dungeon reminders.", slug = "qtp", repo = "QuestTrackerPro" },
    { folder = "WhoWonThat", title = "Who Won That", section = "Gameplay", slash = "WHOWONTHAT", arg = "options",
        command = "/wwt", window = "book", open = "Loot book",
        about = "Every loot roll live, who won it, auto rolls and a dungeon loot summary.", slug = "who-won-that", repo = "WhowonThat" },
    { folder = "MonraBagSystem", title = "EasyBags", section = "Gameplay", slash = "MONRABAGSYSTEM",
        arg = "options", command = "/eb", window = "", open = "Open bags",
        about = "Bags and bank in one window: categories, auto-sell junk and auto-repair.",
        slug = "monra-bag-system", repo = "WowForeverMonraBags" },
    { folder = "MonraUtilities", private = true, title = "Utilities", section = "Tools & Social", slash = "MONRAUTILITIES", arg = "",
        command = "/mu", window = "", open = "Open tools",
        about = "Mount trinkets, disenchanting by price, tailoring and hunter helpers." },
    { folder = "PrivateFriendsList", private = true, title = "Private Friends List", section = "Tools & Social",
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

local CURSE = "https://www.curseforge.com/wow/addons/"
local GITHUB = "https://github.com/Monratis/" -- CurseForge has no comments on addon pages: reports go to the issues

local Hub = { addons = ADDONS, builders = {}, models = {}, pageOf = {} }
MonraHub = Hub

local WIDTH, HEIGHT, SIDE = 1160, 780, 270
local LEFT = SIDE + 28 -- where the content starts
local BODY = WIDTH - LEFT - 34
local COLUMN = (BODY - 12) / 2
local ROW = 34
local TOP, FOOT = 94, 64 -- the header (as high as the sidebar's), the bar below the page
local TAB, TAB_GAP = 30, 8
local STYLE = MonraConflictCenter.STYLE
-- the accent is the colour of the character's class (changed in place: the "Who does what" window shares it),
-- and so is the word "Monra" wherever the name is written
local TITLE = NAME
do
    local class = UnitClass and select(2, UnitClass("player"))
    local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = class and colors and colors[class]
    if c then
        STYLE.accent[1], STYLE.accent[2], STYLE.accent[3] = c.r, c.g, c.b
        TITLE = ("|cff%02x%02x%02xMonra|r Addons"):format(
            math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
    end
end
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local LOGO = "Interface\\AddOns\\MonraLibraries\\icon.tga"
local MEDIA = "Interface\\AddOns\\MonraLibraries\\Media\\" -- icons of the public addons, for who lacks them

local function metadata(folder, field)
    local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    return get and get(folder, field)
end

local function isLoaded(folder)
    local check = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return check and check(folder) and true or false
end

local function fill(texture, color, alpha)
    texture:SetColorTexture(color[1], color[2], color[3], alpha or color[4] or 1)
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
local function fade(texture, color, fromAlpha, toAlpha, direction)
    texture:SetColorTexture(1, 1, 1, 1)
    if texture.SetGradient and CreateColor then
        texture:SetGradient(direction or "VERTICAL", CreateColor(color[1], color[2], color[3], fromAlpha),
            CreateColor(color[1], color[2], color[3], toAlpha))
    else
        fill(texture, color, (fromAlpha + toAlpha) / 2)
    end
end

local function outline(frame, color, alpha)
    for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = frame:CreateTexture(nil, "BORDER")
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        if edge[3] then line:SetHeight(1) else line:SetWidth(1) end
        fill(line, color, alpha)
    end
end

local function text(parent, font, color)
    local line = parent:CreateFontString(nil, "OVERLAY", font)
    line:SetJustifyH("LEFT")
    line:SetTextColor(color[1], color[2], color[3])
    return line
end

-- the class colour darkened, so white text reads on it whatever the class (white and yellow too)
local function shade(factor)
    local a = STYLE.accent
    return { a[1] * factor, a[2] * factor, a[3] * factor }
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
        if look == "primary" then fill(b.bg, shade(0.55), 1) else fill(b.bg, STYLE.panel) end
    end
    rest()
    b:SetScript("OnEnter", function(self)
        if look == "primary" then
            fill(self.bg, shade(0.68), 1)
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

local function tooltip(widget, title, body)
    if not body or body == "" then return end
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, STYLE.accent[1], STYLE.accent[2], STYLE.accent[3])
        GameTooltip:AddLine(body, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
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
    local columns = math.ceil(#choices / 14)
    local rows = math.ceil(#choices / columns)
    menu:SetSize(columns * 200 + 2, rows * 22 + 2)
    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
    for i, choice in ipairs(choices) do
        local b = menu.buttons[i]
        if not b then
            b = button(menu, "", 200, 22, function(self) menu:Hide() self.pick() end, false, "flat")
            menu.buttons[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 1 + math.floor((i - 1) / rows) * 200, -1 - ((i - 1) % rows) * 22)
        b.label:SetText(choice.label)
        local color = choice.value == current and STYLE.accent or STYLE.text
        b.label:SetTextColor(color[1], color[2], color[3])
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
    f.label:SetWidth(width - indent - 240)
    f.label:SetWordWrap(false)
    f.label:SetText(row.name)
    if row.applies then rect(f, "ARTWORK", STYLE.accent, 0.5, 18, 7, 2, ROW - 14) end
    tooltip(f, row.name, row.tooltip)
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
    box:SetScript("OnClick", onClick)
    return box, function(on)
        local color = on and STYLE.accent or STYLE.border
        left:SetVertexColor(color[1], color[2], color[3])
        right:SetVertexColor(color[1], color[2], color[3])
        fill(middle, color)
        local dot = on and STYLE.bg or STYLE.dim
        knob:SetVertexColor(dot[1], dot[2], dot[3])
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
    tooltip(box, row.name, row.tooltip)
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
    tooltip(head, row.name, row.tooltip)
    local arrow = text(head, "GameFontHighlight", STYLE.accent)
    arrow:SetPoint("LEFT", 14, 0)
    local label = text(head, "GameFontNormalLarge", STYLE.text)
    label:SetPoint("LEFT", 34, 0)
    label:SetText(row.name)
    local count = text(head, "GameFontHighlightSmall", STYLE.dim)
    count:SetPoint("RIGHT", -8, 0)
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
        local hint = all > 1 and on .. " / " .. all or ""
        if all > 0 and MonraGamepad and MonraGamepad.IsGamepadStyle() then
            hint = hint .. "   D-pad right: on / off"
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
    b = button(f, "", 200, 26, function()
        Hub:ShowMenu(b, row.options(), row.setting:GetValue(), function(value)
            change(row, value)
            Hub:Refresh()
        end)
    end)
    b:SetPoint("RIGHT", -12, 0)
    local arrow = text(b, "GameFontHighlightSmall", STYLE.accent)
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetText("v")
    b.label:SetPoint("RIGHT", -22, 0)
    f.control = b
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
    thumb:SetVertexColor(STYLE.accent[1], STYLE.accent[2], STYLE.accent[3])
    slider:SetThumbTexture(thumb)
    slider:SetMinMaxValues(range.min, range.max)
    slider:SetValueStep(range.step)
    slider:SetObeyStepOnDrag(true)
    slider:SetScript("OnValueChanged", function(_, value, byUser)
        if byUser then onValue(range.min + math.floor((value - range.min) / range.step + 0.5) * range.step) end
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
    local slider = slide(f, range, function(value)
        change(row, value)
        show(value)
    end)
    slider:SetPoint("RIGHT", -62, 0)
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
    f.control = b
    return f
end

function BUILD.edit(parent, row, width)
    local f = cell(parent, row, width)
    local box = CreateFrame("EditBox", nil, f)
    box:SetSize(170, 26)
    box:SetPoint("RIGHT", -12, 0)
    background(box, STYLE.panel)
    outline(box, STYLE.border)
    box:SetFontObject("GameFontHighlight")
    box:SetTextInsets(8, 8, 0, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function(self) row.set(self:GetText()) end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(row.get() or "")
        self:ClearFocus()
    end)
    f.control = box
    f.refresh = function() box:SetText(row.get() or "") end
    return f
end

-- A setting picked from pictures (see HubSettings.lua): its name, then one card per choice side by side, each with
-- what the addon draws in it, its label and a short note. The chosen card wears the accent colour; a click picks one.
local CARD_GAP, CARD_PAD = 12, 10

local function drawCard(card, chosen, hovered)
    local color = chosen and STYLE.accent or hovered and STYLE.dim or STYLE.border
    for _, edge in ipairs(card.edges) do fill(edge, color, chosen and 1 or 0.8) end
    for _, edge in ipairs(card.inner) do
        edge:SetShown(chosen)
        fill(edge, color, 1)
    end
    fill(card.bg, chosen and STYLE.accent or STYLE.text, chosen and 0.10 or hovered and 0.05 or 0.02)
    local ring = chosen and STYLE.accent or STYLE.dim
    card.ring:SetVertexColor(ring[1], ring[2], ring[3])
    card.dot:SetShown(chosen)
    local text = chosen and STYLE.text or STYLE.dim
    card.label:SetTextColor(text[1], text[2], text[3])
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
    tooltip(head, row.name, row.tooltip)

    local function pick(value)
        if value == row.setting:GetValue() then return end
        change(row, value)
        Hub:Refresh()
    end

    local count = #row.choices
    local cardWidth = math.floor((width - 24 - (count - 1) * CARD_GAP) / count)
    local cards = {}
    for i, choice in ipairs(row.choices) do
        local card = CreateFrame("Button", nil, f)
        card:SetPoint("TOPLEFT", 12 + (i - 1) * (cardWidth + CARD_GAP), -34)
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
        card.dot:SetVertexColor(STYLE.bg[1], STYLE.bg[2], STYLE.bg[3])
        card.label = text(card, "GameFontHighlight", STYLE.text)
        card.label:SetText(choice.label)
        card.label:SetWordWrap(false)
        card.label:SetWidth(cardWidth - 44)
        card.note = text(card, "GameFontHighlightSmall", STYLE.dim)
        card.note:SetWidth(cardWidth - 44)
        card.note:SetWordWrap(true)
        card.note:SetText(choice.note or "")
        card.value = choice.value
        card:SetScript("OnClick", function() pick(card.value) end)
        card:SetScript("OnEnter", function() drawCard(card, row.setting:GetValue() == card.value, true) end)
        card:SetScript("OnLeave", function() drawCard(card, row.setting:GetValue() == card.value) end)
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
        for _, card in ipairs(cards) do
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
        f.height = 34 + tall + 12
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
        canvas:SetSize(BODY, height)
        canvas:Show()
        frame:SetHeight(height)
        return frame
    end
    for _, row in ipairs(page.rows) do
        local widget = BUILD[row.kind](frame, row, BODY)
        widget.row = row
        page.widgets[#page.widgets + 1] = widget
    end
    self:Layout(page)
    return frame
end

-- places the lines that apply now, one under the other
function Hub:Layout(page)
    local y, shade = 4, 0
    for _, widget in ipairs(page.widgets) do
        local row = widget.row
        local shown = (not row.module or row.module.open)
            and (not row.applies or (row.applies() and true or false))
        widget:SetShown(shown)
        if shown then
            widget.y = y
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT", 0, -y)
            if row.kind == "header" or row.kind == "module" then
                y, shade = y + widget.height + 4, 0
            elseif row.kind == "picture" then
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
        if widget.refresh then widget.refresh() end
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
    frame.reset.label:SetText("Reset this page")
    frame.reset:SetShown(page and not page.canvas and true or false)
    for i, tab in ipairs(frame.pageTabs) do
        local on = i == number
        local color = on and { 1, 1, 1 } or STYLE.dim
        tab.label:SetTextColor(color[1], color[2], color[3])
        fill(tab.bg, STYLE.accent, on and 0.14 or 0)
        tab.line:SetShown(on)
    end
    if not page then return end
    self.pageOf[self.selected] = number
    if frame.results then frame.results:Hide() end
    local body = self:PageFrame(page)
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
            tab.label = text(tab, "GameFontHighlight", STYLE.dim)
            tab.label:SetPoint("CENTER")
            tab.line = tab:CreateTexture(nil, "ARTWORK")
            tab.line:SetPoint("BOTTOMLEFT", 0, 0)
            tab.line:SetPoint("BOTTOMRIGHT", 0, 0)
            tab.line:SetHeight(2)
            fill(tab.line, STYLE.accent)
            tab:SetScript("OnClick", function() Hub:ShowPage(i) end)
            frame.pageTabs[i] = tab
        end
        tab.label:SetText(page.title)
        local width = math.max(80, math.ceil(tab.label:GetStringWidth()) + 32)
        if x > 0 and x + width > BODY then x, y = 0, y + TAB + TAB_GAP end
        tab:SetSize(width, TAB)
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", LEFT + x, -(TOP + 12) - y)
        tab:Show()
        x = x + width + TAB_GAP
    end
    for i = #pages + 1, #frame.pageTabs do frame.pageTabs[i]:Hide() end
    frame.tabRule:SetShown(#pages > 0)
    frame.tabRule:ClearAllPoints()
    frame.tabRule:SetPoint("TOPLEFT", LEFT, -(TOP + 12) - y - TAB)
    return #pages > 0 and y + TAB + 12 or 0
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
        local hint = text(box, "GameFontHighlightSmall", STYLE.dim)
        hint:SetPoint("TOPLEFT", 72, -44)
        hint:SetText("Press Ctrl+C, then paste it in your browser.")
        local edit = CreateFrame("EditBox", nil, box)
        box.edit = edit
        edit:SetSize(460, 32)
        edit:SetPoint("TOP", 0, -80)
        background(edit, STYLE.bg, 1)
        outline(edit, STYLE.accent, 0.6)
        edit:SetFontObject("GameFontHighlight")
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
    end
    local box = self.linkBox
    box.url = url or CURSE .. addon.slug
    box.icon:SetTexture(addonIcon(addon))
    box.title:SetText(addon.title)
    box.edit:SetText(box.url)
    scrim:Show()
    box.edit:SetFocus()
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

-- The first page: a tile per addon with what it does and a way in (or a way to get it).
local TILE_GAP = 12
local TILE_HEIGHT = math.floor((HEIGHT - TOP - FOOT - 28 - TILE_GAP) / 2) -- two rows fill the page

-- four as a square, not three and a lone one
local function columns() return #ADDONS <= 4 and 2 or 3 end

function Hub:Card(home, index, loaded)
    local across = columns()
    local width = math.floor((BODY - (across - 1) * TILE_GAP) / across)
    local card = CreateFrame("Frame", nil, home)
    card:SetSize(width, TILE_HEIGHT)
    card:SetPoint("TOPLEFT", ((index - 1) % across) * (width + TILE_GAP),
        -math.floor((index - 1) / across) * (TILE_HEIGHT + TILE_GAP))
    card:EnableMouse(true)
    local face = background(card, STYLE.text, loaded and 0.045 or 0.018)
    outline(card, loaded and STYLE.accent or STYLE.border, loaded and 0.28 or 0.55)
    if loaded then
        rect(card, "ARTWORK", STYLE.accent, 0.9, 0, 0, width, 2)
        card:SetScript("OnEnter", function() fill(face, STYLE.accent, 0.09) end)
        card:SetScript("OnLeave", function() fill(face, STYLE.text, 0.045) end)
    end
    return card, width
end

function Hub:Tile(home, addon, index)
    local loaded = isLoaded(addon.folder)
    local absent = not loaded and addon.slug and not installed(addon.folder)
    local card, TILE = self:Card(home, index, loaded)

    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetSize(104, 104)
    icon:SetPoint("TOP", 0, -16)
    setIcon(icon, addon)
    local name = text(card, "GameFontNormalLarge", loaded and STYLE.text or STYLE.dim)
    name:SetPoint("TOP", 0, -130)
    name:SetText(addon.title)
    local version = loaded and metadata(addon.folder, "Version")
    local state = text(card, "GameFontHighlightSmall", STYLE.dim)
    state:SetPoint("TOP", 0, -155)
    state:SetText(version and ("v" .. version .. "   " .. addon.command)
        or absent and "Not installed" or not loaded and "Disabled" or "")
    local about = text(card, "GameFontHighlight", loaded and STYLE.text or STYLE.dim)
    about:SetPoint("TOP", 0, -181)
    about:SetWidth(TILE - 28)
    about:SetJustifyH("CENTER")
    about:SetWordWrap(true)
    about:SetText(addon.about)

    local width = TILE - 24
    if loaded then
        local half = math.floor((width - 8) / 2)
        local open = button(card, addon.open, half, 32, function() Hub:OpenAddon(index) end, true, "primary")
        open:SetPoint("BOTTOMRIGHT", card, "BOTTOM", -4, 12)
        local settings = button(card, "Settings", half, 32, function() Hub:Select(index) end, true)
        settings:SetPoint("BOTTOMLEFT", card, "BOTTOM", 4, 12)
        card:SetScript("OnMouseUp", function(self, click)
            if click == "LeftButton" and self:IsMouseOver() then Hub:Select(index) end
        end)
    elseif absent then
        card.store = self:StoreButton(card, addon, math.min(width, 240), 32)
        card.store:SetPoint("BOTTOM", 0, 12)
    else
        local off = text(card, "GameFontHighlightSmall", STYLE.dim)
        off:SetPoint("BOTTOM", 0, 20)
        off:SetText("Turn it on in the AddOns list")
    end
    return card
end

-- the empty place left by an odd number of tiles: two small cards, the price age and who does what
function Hub:InfoCard(home, index)
    local top, width = self:Card(home, index, false)
    local half = math.floor((TILE_HEIGHT - TILE_GAP) / 2)
    top:SetSize(width, half)
    local bottom = CreateFrame("Frame", nil, home)
    bottom:SetSize(width, TILE_HEIGHT - TILE_GAP - half)
    bottom:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -TILE_GAP)
    background(bottom, STYLE.text, 0.018)
    outline(bottom, STYLE.border, 0.55)
    local function line(card, font, color, y, value)
        local t = text(card, font, color)
        t:SetPoint("TOPLEFT", 14, -y)
        t:SetWidth(width - 28)
        t:SetWordWrap(true)
        t:SetText(value)
        return t
    end
    line(top, "GameFontNormalLarge", STYLE.accent, 18, "Auction prices")
    top.prices = line(top, "GameFontHighlight", STYLE.text, 50, "")
    line(bottom, "GameFontNormalLarge", STYLE.accent, 18, "Who does what")
    line(bottom, "GameFontHighlight", STYLE.text, 46, "Two addons doing one job? Pick which.")
    local open = button(bottom, "Choose", width - 24, 32, function() Hub:OpenConflicts() end, true, "accent")
    open:SetPoint("BOTTOM", 0, 12)
    return top
end

function Hub:BuildHome()
    local frame = self.frame
    local home = CreateFrame("Frame", nil, frame)
    home:SetPoint("TOPLEFT", LEFT, -TOP - 14)
    home:SetSize(BODY, HEIGHT - TOP - FOOT - 20)
    frame.home, frame.cards = home, {}
    for i, addon in ipairs(ADDONS) do frame.cards[i] = self:Tile(home, addon, i) end
    if #ADDONS % columns() ~= 0 then frame.info = self:InfoCard(home, #ADDONS + 1) end
end

-- the page of an addon that is not installed: what it is, and where to get it
function Hub:ShowAbsent(addon)
    local frame = self.frame
    local empty = frame.absent
    if not empty then
        empty = CreateFrame("Frame", nil, frame)
        frame.absent = empty
        empty:SetPoint("TOPLEFT", LEFT, -TOP - 8)
        empty:SetSize(BODY, HEIGHT - TOP - FOOT - 16)
        empty.icon = empty:CreateTexture(nil, "ARTWORK")
        empty.icon:SetSize(96, 96)
        empty.icon:SetPoint("TOP", 0, -90)
        empty.about = text(empty, "GameFontHighlight", STYLE.dim)
        empty.about:SetPoint("TOP", 0, -210)
        empty.about:SetWidth(420)
        empty.about:SetJustifyH("CENTER")
        empty.about:SetWordWrap(true)
        frame.store = self:StoreButton(empty, addon, 240, 36)
        frame.store:SetPoint("TOP", 0, -270)
    end
    if addon then
        setIcon(empty.icon, addon)
        empty.about:SetText(addon.about)
        frame.store.addon = addon
    end
    empty:SetShown(addon and true or false)
    frame.store:SetShown(addon and true or false)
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

function Hub:Select(index) -- 0 is the first page
    local frame, addon = self.frame, ADDONS[index]
    self.selected = index
    for i = 0, #ADDONS do
        local tab, on = frame.tabs[i], i == index
        tab.glow:SetShown(on)
        tab.mark:SetShown(on)
        local color = on and STYLE.accent or ((i == 0 or isLoaded(ADDONS[i].folder)) and STYLE.text or STYLE.dim)
        tab.label:SetTextColor(color[1], color[2], color[3])
    end
    frame.home:SetShown(not addon)
    local loaded = addon and isLoaded(addon.folder)
    local version = loaded and metadata(addon.folder, "Version")
    frame.title:SetText(addon and addon.title or "Welcome")
    local absent = addon and not loaded and addon.slug and not installed(addon.folder)
    if frame.info then frame.info.prices:SetText(self:PriceLine(true)) end
    frame.conflicts:SetShown(addon ~= nil or not frame.info) -- the info card has it on the first page
    frame.hint:SetShown(not addon and frame.info ~= nil)
    frame.version:SetText(not addon and (frame.info and "Pick an addon, or search for a setting on the left." or self:PriceLine())
        or version and ("Version " .. version .. "   " .. addon.command)
        or absent and "Not installed." or "Disabled in the AddOns list.")
    if absent or frame.absent then self:ShowAbsent(absent and addon or nil) end
    if self.linkScrim then self.linkScrim:Hide() end
    -- not on the first page (no addon to report on), for a private addon (no page) or a missing one
    frame.feedback:SetShown(addon ~= nil and addon.repo ~= nil and not absent)
    frame.mark:SetShown(addon ~= nil and not absent)
    local model = loaded and self:Model(addon.folder)
    local below = TOP + self:LayTabs(model and model.pages or {}) -- the page starts under the tabs
    frame.scroll:SetPoint("TOPLEFT", LEFT, -below - 8)
    frame.notes:SetPoint("TOPLEFT", LEFT, -below - 24)
    frame.notes:SetText(loaded and not model and metadata(addon.folder, "Notes") or "")
    frame.open:SetShown(loaded and true or false)
    frame.open.label:SetText(model and addon.open or "Open settings")
    frame.scroll:SetShown(model and true or false)
    if not model then
        frame.thumb:Hide()
        frame.track:Hide()
        frame.more:Hide()
    end
    self:ShowPage(model and self.pageOf[index] or 1)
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
                if row.kind ~= "header" and ((row.name or "") .. " " .. (row.tooltip or "")):lower()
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
    self:Select(result.addon)
    local widget = self.page and self.page.widgets[result.row]
    if not widget then return end
    -- a line that does not apply now: the nearest parent that does stands for it
    local row = widget.row
    while row.applies and not row.applies() and row.parent do row = row.parent end
    if row.module and not row.module.open then
        row.module.open = true
        self:Refresh()
    end
    widget = nil
    for _, other in ipairs(self.page.widgets) do
        if other.row == row then widget = other end
    end
    if not widget or (row.applies and not row.applies()) then return end
    local limit = math.max(0, self.page.frame:GetHeight() - (self.frame.scroll:GetHeight() or 0))
    self.frame.scroll:SetVerticalScroll(math.min(limit, math.max(0, widget.y - ROW)))
    self:PlaceThumb()
    fill(widget.bg, STYLE.accent, 0.25)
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
    for i = 1, 12 do
        local b, result = list.buttons[i], found[i]
        if result then
            if not b then
                b = button(list, "", 420, 40, function(self)
                    list:Hide()
                    Hub:Jump(self.result)
                end, false, "flat")
                b:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 40)
                b.label:SetPoint("LEFT", 10, 8)
                b.label:SetPoint("RIGHT", -8, 8)
                b.where = text(b, "GameFontHighlightSmall", STYLE.dim)
                b.where:SetPoint("BOTTOMLEFT", 10, 6)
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
        or #found > 12 and ((#found - 12) .. " more: type more of the name.") or "")
    local extra = (#found == 0 or #found > 12) and 26 or 0
    list:SetSize(422, math.min(#found, 12) * 40 + 2 + extra)
    list:SetShown(#(query or "") >= 2)
end

local function bigWindows()
    local shown = {}
    for _, child in ipairs({ UIParent:GetChildren() }) do
        if child ~= Hub.frame and not (child.IsForbidden and child:IsForbidden()) and child:IsShown() and (child:GetWidth() or 0) > 200 and (child:GetHeight() or 0) > 150 then
            shown[child] = true
        end
    end
    return shown
end

function Hub:Run(action)
    local before = bigWindows()
    action()
    for window in pairs(bigWindows()) do
        local strata = window:GetFrameStrata()
        if not before[window] and strata ~= "DIALOG" and strata ~= "FULLSCREEN" and strata ~= "FULLSCREEN_DIALOG" then
            self.frame:Hide()
            self.waiting = window
            if not window.monraHooked then
                window.monraHooked = true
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

function Hub:OpenConflicts()
    self.frame:Hide()
    MonraConflictCenter:Open()
end

function Hub:NeedReload()
    self.frame.reload:Show()
end

-- Every setting of the shown page back to what the addon ships with.
function Hub:ResetPage()
    local page = self.page
    if not page then return end
    for _, row in ipairs(page.rows) do
        if row.setting and row.setting.default ~= nil then change(row, row.setting.default) end
    end
    self.frame.reset.sure = false
    self.frame.reset.label:SetText("Reset this page")
    self:Refresh()
end

function Hub:OpenAddon(index)
    local addon = ADDONS[index]
    local run = isLoaded(addon.folder) and SlashCmdList[addon.slash]
    if not run then return end
    self.frame:Hide()
    -- with its settings here, the addon's own command opens its window; an older version only has its settings
    run(self:Model(addon.folder) and addon.window or addon.arg)
end

-- the window shrinks to fit a small screen, whatever the chosen size
function Hub:ApplyScale()
    local scale = MonraLibrariesDB and MonraLibrariesDB.scale or 1
    local width, height = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    if width > 0 and height > 0 then scale = math.min(scale, width / WIDTH, height / HEIGHT) end
    self.frame:SetScale(scale)
end

-- Controller navigation: the list of addons on the left ("sidebar"), the lines of the open page on the right
-- ("page"), and over them the list of a dropdown while one is open.
function Hub:BuildGamepad(f)
    local padBar = MonraGamepad.CreatePromptBar(f, {
        { key = "LB/RB", label = "Tab" },
        { key = "LT/RT", label = "Scroll" },
        { key = "A", label = "Select" },
        { key = "B", label = "Back" },
        { key = "X", label = "Conflicts" },
        { key = "Y", label = "Open" },
    }, { text = STYLE.text, dim = STYLE.dim, height = 24 })
    if padBar then
        padBar:SetPoint("BOTTOMLEFT", SIDE + 16, 20)
        f.padBar = padBar
    end

    local navZone, pageIdx = "sidebar", 1
    local nav
    local function setZone(zone)
        navZone = zone
        f.gamepadZone = zone
    end
    setZone("sidebar")

    local function openMenu()
        local menu = Hub.menu
        return menu and menu:IsShown() and menu or nil
    end

    -- With a controller the footer buttons that have a pad button (or no way to reach them) make room for the hints.
    local function syncFooter()
        local isPad = MonraGamepad.IsGamepadStyle()
        local addon, page = ADDONS[Hub.selected], Hub.page
        f.hint:SetShown(not isPad and not addon and f.info ~= nil)
        f.conflicts:SetShown(not isPad and (addon ~= nil or not f.info))
        f.reset:SetShown(not isPad and page ~= nil and not page.canvas)
        f.reload:ClearAllPoints()
        if isPad then
            f.reload:SetPoint("TOPRIGHT", f, "TOPRIGHT", -250, -16)
        else
            f.reload:SetPoint("LEFT", f.reset, "RIGHT", 12, 0)
        end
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
        if #out > 0 and f.reload:IsShown() then out[#out + 1] = f.reload end
        return out
    end

    local function currentItems()
        local menu = openMenu()
        if menu then return menu.buttons end
        if navZone == "page" then
            local rows = pageRows()
            if #rows > 0 then return rows end
            setZone("sidebar")
        end
        local list = {}
        for i = 0, #ADDONS do
            if f.tabs[i] then list[#list + 1] = f.tabs[i] end
        end
        return list
    end

    local function toPage()
        if #pageRows() == 0 then return false end
        setZone("page")
        pageIdx = 1
        nav.SetIndex(1)
        return true
    end

    local function toSidebar()
        if f.gamepadEdit then f.gamepadEdit:ClearFocus() f.gamepadEdit = nil end
        setZone("sidebar")
        nav.SetIndex((Hub.selected or 0) + 1)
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

    nav = MonraGamepad.AttachNav(f, {
        promptBar = padBar,
        ringColor = STYLE.accent,
        getItems = currentItems,
        canRepeat = function(item)
            return navZone == "page" and item ~= nil and item.row ~= nil and item.row.kind == "slider"
        end,
        startIndex = function()
            if Hub.menu then Hub.menu:Hide() end
            setZone("sidebar")
            return (Hub.selected or 0) + 1
        end,
        onMove = function(dir)
            local menu = openMenu()
            if menu then
                -- left and right jump between the columns of a long list
                if dir == "UP" or dir == "DOWN" then return false end
                local count = 0
                for _, b in ipairs(menu.buttons) do
                    if b:IsShown() then count = count + 1 end
                end
                local rows = math.ceil(count / math.ceil(count / 14))
                local nextIdx = nav.GetIndex() + (dir == "RIGHT" and rows or -rows)
                if nextIdx >= 1 and nextIdx <= count then nav.SetIndex(nextIdx) end
                return true
            end
            if navZone == "sidebar" then
                if dir == "RIGHT" then return toPage() end
                return false -- AttachNav moves up and down the list
            end
            local item = pageRows()[nav.GetIndex()]
            if item and not item.row and item.GetObjectType and item:GetObjectType() == "Slider"
                and (dir == "LEFT" or dir == "RIGHT") then
                local step = item:GetValueStep()
                item:SetValue(item:GetValue() + (dir == "RIGHT" and 1 or -1) * ((step and step > 0) and step or 1))
                return true
            end
            if item and item.step and (dir == "LEFT" or dir == "RIGHT") then
                if not item.step(dir == "LEFT" and -1 or 1) and dir == "LEFT" then toSidebar() end
                return true
            end
            if dir == "LEFT" then
                if not adjustSlider(item, -1) then toSidebar() end
                return true
            elseif dir == "RIGHT" then
                -- on a module's line: its switch (A folds and unfolds it)
                if item and item.row and item.row.kind == "module" then
                    item.switch:Click("LeftButton")
                else
                    adjustSlider(item, 1)
                end
                return true
            end
            return false
        end,
        onFocus = function(item, idx)
            if openMenu() then return end
            if navZone == "page" then
                pageIdx = idx
                scrollToRow(item)
            elseif Hub.selected ~= idx - 1 then
                Hub:Select(idx - 1)
            end
        end,
        onConfirm = function(item, idx)
            if openMenu() then
                item:Click("LeftButton")
            elseif navZone == "sidebar" then
                if idx == 1 then
                    Hub:OpenConflicts()
                elseif not toPage() then
                    Hub:OpenAddon(idx - 1)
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
            if openMenu() then Hub.menu:Hide() end
            local tabs = 0
            for _, tab in ipairs(f.pageTabs) do
                if tab:IsShown() then tabs = tabs + 1 end
            end
            if navZone == "page" and tabs > 1 then
                local cur = Hub.pageOf[Hub.selected] or 1
                Hub:ShowPage(((cur - 1 + delta) % tabs) + 1)
                if not toPage() then toSidebar() end
                return
            end
            Hub:Select(((Hub.selected or 0) + delta) % (#ADDONS + 1))
        end,
        onPage = function(delta)
            if openMenu() then return end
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
        onX = function() Hub:OpenConflicts() end,
        onY = function()
            if Hub.selected and Hub.selected > 0 then Hub:OpenAddon(Hub.selected) end
        end,
        onCancel = function()
            -- inside an unfolded module: B folds it first and stands on its line
            local item = navZone == "page" and not openMenu() and pageRows()[nav.GetIndex()]
            local row = item and item.row
            local module = row and (row.kind == "module" and row or row.module)
            if openMenu() then
                Hub.menu:Hide()
            elseif module and module.open then
                module.open = false
                Hub:Refresh()
                for i, w in ipairs(pageRows()) do
                    if w.row == module then nav.SetIndex(i) end
                end
            elseif navZone == "page" then
                toSidebar()
            else
                f:Hide()
            end
        end,
    })
    f.gamepadNav = nav

    MonraGamepad.OnStyleChanged(function()
        syncFooter()
        if f:IsShown() then Hub:Refresh() end -- the module lines say what the pad does
    end)
    f:HookScript("OnShow", syncFooter)
    hooksecurefunc(Hub, "ShowPage", syncFooter)
    hooksecurefunc(Hub, "NeedReload", syncFooter)
    -- a click with the mouse, a search result or another addon opening its page: the focus follows
    hooksecurefunc(Hub, "Select", function()
        syncFooter()
        setZone("sidebar")
        nav.SetIndex((Hub.selected or 0) + 1)
    end)
    hooksecurefunc(Hub, "ShowMenu", function(_, _, choices, current)
        local menu = openMenu()
        if not menu then return end
        if not menu.gamepadHooked then
            menu.gamepadHooked = true
            menu:HookScript("OnHide", function() nav.SetIndex(pageIdx) end)
        end
        local at = 1
        for i, choice in ipairs(choices) do
            if choice.value == current then at = i end
        end
        nav.SetIndex(at)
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
        MonraLibrariesDB = MonraLibrariesDB or {}
        MonraLibrariesDB.position = { point, relative, x, y }
    end)
    local saved = MonraLibrariesDB and MonraLibrariesDB.position
    if saved then
        f:ClearAllPoints()
        f:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    end
    f:SetScript("OnShow", function() Hub:Refresh() end)
    background(f, STYLE.bg, 1) -- solid: a window open behind would show through the text
    outline(f, STYLE.accent, 0.35)
    f:Hide()
    table.insert(UISpecialFrames, "MonraHubFrame") -- Esc closes it

    -- the header: a warm light from the top, a large faint mark, a gold line under it
    local glow = f:CreateTexture(nil, "BORDER")
    glow:SetPoint("TOPLEFT", SIDE, -1)
    glow:SetSize(WIDTH - SIDE - 1, TOP - 1)
    fade(glow, STYLE.accent, 0, 0.16)
    local mark = f:CreateTexture(nil, "BORDER")
    mark:SetTexture(LOGO)
    mark:SetSize(420, 420)
    mark:SetPoint("CENTER", SIDE / 2, -40)
    mark:SetAlpha(0.025)
    f.mark = mark
    local under = f:CreateTexture(nil, "ARTWORK")
    under:SetPoint("TOPLEFT", SIDE, -TOP)
    under:SetSize(WIDTH - SIDE, 1)
    fade(under, STYLE.accent, 0.8, 0.05, "HORIZONTAL")
    rect(f, "BORDER", STYLE.panel, 0.92, 1, 1, SIDE - 1, HEIGHT - 2)
    rect(f, "ARTWORK", STYLE.accent, 0.35, SIDE, 1, 1, HEIGHT - 2)
    rect(f, "BORDER", STYLE.panel, 0.92, SIDE + 1, HEIGHT - FOOT, WIDTH - SIDE - 2, FOOT - 1)
    rect(f, "ARTWORK", STYLE.accent, 0.35, SIDE, HEIGHT - FOOT, WIDTH - SIDE, 1)

    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(LOGO)
    logo:SetSize(58, 58)
    logo:SetPoint("TOPLEFT", 18, -18)
    local head = text(f, "GameFontNormalHuge", STYLE.text)
    head:SetPoint("TOPLEFT", 86, -26)
    head:SetText(TITLE)
    local sub = text(f, "GameFontHighlightSmall", STYLE.dim)
    sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(SIDE - 96)
    sub:SetText(DESCRIPTION)
    rect(f, "ARTWORK", STYLE.accent, 0.35, 1, 94, SIDE - 1, 1)

    local search = CreateFrame("EditBox", nil, f)
    search:SetSize(SIDE - 28, 28)
    search:SetPoint("TOPLEFT", 14, -108)
    background(search, STYLE.bg)
    outline(search, STYLE.border)
    search:SetFontObject("GameFontHighlight")
    search:SetTextInsets(10, 10, 0, 0)
    search:SetAutoFocus(false)
    local hint = text(search, "GameFontHighlight", STYLE.dim)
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
    f.results = CreateFrame("Frame", nil, f)
    f.results:SetFrameStrata("DIALOG")
    f.results:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -4)
    f.results:EnableMouse(true)
    background(f.results, STYLE.panel, 1)
    outline(f.results, STYLE.accent, 0.5)
    f.results.buttons = {}
    f.results.note = text(f.results, "GameFontHighlightSmall", STYLE.text)
    f.results.note:SetPoint("BOTTOMLEFT", 10, 8)
    f.results:Hide()

    f.tabs, f.pageTabs = {}, {}
    local y, section = 146, nil
    for i = 0, #ADDONS do
        local addon = ADDONS[i] or { title = "Home" }
        if addon.section ~= section then
            section = addon.section
            local title = text(f, "GameFontNormal", STYLE.accent)
            title:SetPoint("TOPLEFT", 18, -y - 6)
            title:SetText(section)
            y = y + 30
        end
        local tab = CreateFrame("Button", nil, f)
        tab:SetSize(SIDE - 2, 40)
        tab:SetPoint("TOPLEFT", 1, -y)
        tab.glow = tab:CreateTexture(nil, "BACKGROUND")
        tab.glow:SetAllPoints()
        fade(tab.glow, STYLE.accent, 0.22, 0, "HORIZONTAL")
        tab.mark = rect(tab, "ARTWORK", STYLE.accent, 1, 0, 0, 3, 40)
        local hover = tab:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        fill(hover, STYLE.text, 0.06)
        local icon = tab:CreateTexture(nil, "ARTWORK")
        icon:SetSize(32, 32)
        icon:SetPoint("LEFT", 16, 0)
        setIcon(icon, addon.folder and addon or nil)
        tab.label = text(tab, "GameFontHighlight", STYLE.text)
        tab.label:SetPoint("LEFT", 56, 0)
        tab.label:SetText(addon.title)
        tab:SetScript("OnClick", function() Hub:Select(i) end)
        f.tabs[i] = tab
        y = y + 42
    end
    self:BuildHome()

    f.title = text(f, "GameFontNormalHuge", STYLE.text)
    f.title:SetPoint("TOPLEFT", LEFT, -26)
    f.version = text(f, "GameFontHighlight", STYLE.dim)
    f.version:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
    f.notes = text(f, "GameFontHighlight", STYLE.text)
    f.notes:SetPoint("TOPLEFT", LEFT, -TOP - 24)
    f.notes:SetWidth(BODY)
    f.notes:SetWordWrap(true)

    local close = button(f, "X", 30, 30, function() f:Hide() end, true)
    close:SetPoint("TOPRIGHT", -16, -16)
    f.feedback = button(f, "Report a bug / idea", 180, 30, function() Hub:FeedbackLink(ADDONS[Hub.selected]) end,
        true, "accent")
    f.feedback:SetPoint("RIGHT", close, "LEFT", -12, 0)
    f.feedback:Hide()
    f.scroll = CreateFrame("ScrollFrame", nil, f)
    f.scroll:SetPoint("TOPLEFT", LEFT, -TOP - 8)
    f.scroll:SetPoint("BOTTOMRIGHT", -34, FOOT + 6)
    f.scroll:EnableMouseWheel(true)
    f.scroll:SetScript("OnMouseWheel", function(self, delta)
        if Hub.menu then Hub.menu:Hide() end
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
    f.tabRule:SetSize(BODY, 1)
    fill(f.tabRule, STYLE.border)
    f.thumb = f:CreateTexture(nil, "OVERLAY")
    f.thumb:SetWidth(4)
    fill(f.thumb, STYLE.accent, 0.6)

    local conflicts = button(f, "Who does what", 170, 34, function() Hub:OpenConflicts() end, true)
    f.conflicts = conflicts
    conflicts:SetPoint("BOTTOMLEFT", LEFT, 15)
    f.hint = text(f, "GameFontHighlight", STYLE.dim)
    f.hint:SetPoint("BOTTOMLEFT", LEFT, 26)
    f.hint:SetText("/monraaddons opens this window, Esc closes it.")
    local reset
    reset = button(f, "Reset this page", 170, 34, function()
        if not reset.sure then
            reset.sure = true
            reset.label:SetText("Click again to reset")
            return
        end
        Hub:ResetPage()
    end, true)
    reset:SetPoint("LEFT", conflicts, "RIGHT", 12, 0)
    reset.label:SetTextColor(STYLE.dim[1], STYLE.dim[2], STYLE.dim[3]) -- rarely wanted
    f.reset = reset
    f.reload = button(f, "Reload to apply", 160, 34, function() ReloadUI() end, true)
    f.reload:SetPoint("LEFT", reset, "RIGHT", 12, 0)
    f.reload.label:SetTextColor(STYLE.accent[1], STYLE.accent[2], STYLE.accent[3])
    f.reload:Hide()
    local done = button(f, "Close", 150, 34, function() f:Hide() end, true)
    done:SetPoint("BOTTOMRIGHT", -20, 15)
    f.open = button(f, "Open settings", 160, 34, function() Hub:OpenAddon(Hub.selected) end, true, "primary")
    f.open:SetPoint("RIGHT", done, "LEFT", -12, 0)

    if MonraGamepad and MonraGamepad.AttachNav then Hub:BuildGamepad(f) end
end

function Hub:Open()
    if not self.frame then self:Build() end
    self.waiting = nil
    self:ApplyScale()
    self:Select(self.selected or 0)
    self.frame:Show()
end

function Hub:OpenAt(folder)
    self:Open()
    for i, addon in ipairs(ADDONS) do
        if addon.folder == folder then self:Select(i) end
    end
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
        if SettingsPanel and HideUIPanel then HideUIPanel(SettingsPanel) end
        Hub:Open()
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
            if child ~= own and child ~= last and child:IsShown() and child:GetNumPoints() > 0 then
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

-- the same button as the menu's own, under Shop (and under other addons' buttons there)
function Hub:AddMenuButton(menu)
    if not menu or self.menuButton then return end
    local b = CreateFrame("Button", nil, menu, "MainMenuFrameButtonTemplate")
    self.menuButton = b
    b:SetSize(200, 35)
    b:SetScript("OnClick", function()
        if HideUIPanel then HideUIPanel(menu) end
        Hub:Open()
    end)
    local function place()
        local height = menu:GetHeight()
        local anchor = anchorButton(menu)
        b:ClearAllPoints()
        b:SetText(TITLE)
        dress(b, anchor)
        if not anchor then -- an unknown menu: at the bottom
            b:SetPoint("TOP", menu, "TOP", 0, -(height - 14))
            menu:SetHeight(height + 40)
            return
        end
        local width, tall = anchor:GetWidth(), anchor:GetHeight()
        b:SetSize(width, tall)
        local last = lowest(menu, anchor, b)
        local gap = last == anchor and 12 or 4
        b:SetPoint("TOP", last, "BOTTOM", 0, -gap)
        local extra = tall + gap
        for button in menu.buttonPool:EnumerateActive() do
            if button.layoutIndex and button.layoutIndex > anchor.layoutIndex then
                local point, to, toPoint, x, y = button:GetPoint(1)
                button:ClearAllPoints()
                button:SetPoint(point, to, toPoint, x, (y or 0) - extra)
            end
        end
        menu:SetHeight(height + extra)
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
