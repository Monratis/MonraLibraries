-- The settings model of the Monra Addons hub. It answers the same calls as the game's Settings API, but only
-- records what was asked for, so an addon fills the hub with the very code that builds its Blizzard panel:
--     MonraHub:Register("MyAddon", function(api) MyRegisterPanel(api) end)
-- where MyRegisterPanel takes Settings, SettingsPanel and the two CreateSettings...Initializer functions from `api`
-- instead of the globals. Hub.lua draws the recorded pages.

local Row = {}
Row.__index = Row
-- the same as the game's: the row is greyed out while `applies` says no
function Row:SetParentInitializer(parent, applies) self.parent, self.applies = parent, applies end

-- A module (api.CreateModuleInitializer) holds the rows added after it, up to the next module of the page. It is
-- folded until clicked, and its switch turns off everything in it: the checkboxes that stand on their own (the
-- others only mean something under their parent) and the dropdowns and picture choices that name an `offValue`.
function Row:Switches()
    local out = {}
    if self.plain then return out end
    for _, row in ipairs(self.members) do
        if not row.noSwitch and ((row.kind == "checkbox" and not row.parent)
            or ((row.kind == "dropdown" or row.kind == "picture") and row.offValue ~= nil)) then
            out[#out + 1] = row
        end
    end
    return out
end
local function offValue(row)
    if row.kind == "checkbox" then return false end
    return row.offValue
end
function Row:CountOn()
    local on, all = 0, self:Switches()
    for _, row in ipairs(all) do
        if row.setting:GetValue() ~= offValue(row) then on = on + 1 end
    end
    return on, #all
end
-- what was on before the module was turned off, kept for this character
local function memory(key, create)
    local db = MonraLibrariesDB
    if not db then
        if not create then return end
        db = {}
        MonraLibrariesDB = db
    end
    db.modules = db.modules or {}
    key = tostring(key)
    local name = tostring(UnitName and UnitName("player") or "")
    local realm = tostring(GetRealmName and GetRealmName() or "")
    -- (the third: the key of older versions, without the realm)
    return db.modules, key .. "@" .. name .. "-" .. realm, key .. "@" .. name
end
-- (a setting that needs a reload: set row.reload = true, or say "reload" in its tooltip)
-- Off: remember the values, then switch everything off. On: the remembered values, else the addon's defaults; when
-- that leaves all off, the module opens so the player can pick.
function Row:SetOn(on)
    local all = self:Switches()
    if not on then
        local store, id = memory(self.key, true)
        local values = {}
        for _, row in ipairs(all) do values[row.setting.id or row.name] = row.setting:GetValue() end
        store[id] = values
        for _, row in ipairs(all) do row.setting:SetValue(offValue(row)) end
        return
    end
    local store, id, old = memory(self.key)
    local values = store and (store[id] or store[old]) or {}
    for _, row in ipairs(all) do
        local value = values[row.setting.id or row.name]
        if value == nil then value = row.setting.default end
        if value ~= nil then row.setting:SetValue(value) end
    end
    if self:CountOn() == 0 then self.open = true end
end

local function newRow(kind, fields)
    fields.kind = kind
    return setmetatable(fields, Row)
end

local Setting = {}
Setting.__index = Setting
function Setting:GetValue()
    local value = self.get()
    if value == nil then return self.default end
    return value
end
function Setting:SetValue(value)
    local cur = self:GetValue()
    local isSecret = issecretvalue and (issecretvalue(value) or issecretvalue(cur))
    if not isSecret and value == cur then return end
    self.set(value)
    if self.changed then self.changed(self, value) end
end
function Setting:SetValueChangedCallback(callback) self.changed = callback end

-- A new, empty model for one addon: api.pages = { { title, rows = {} } }.
function MonraHubNewAPI()
    local api = { pages = {} }

    local function add(page, row)
        page.rows[#page.rows + 1] = row
        if row.kind == "module" then
            page.module = row
        elseif page.module then
            row.module = page.module
            page.module.members[#page.module.members + 1] = row
        end
        return row
    end

    local function newPage(title)
        local page = { title = title, rows = {} }
        page.layout = { AddInitializer = function(_, row) add(page, row) end }
        api.pages[#api.pages + 1] = page
        return page
    end

    local S = { VarType = { Boolean = "boolean", Number = "number", String = "string" } }
    api.Settings = S

    function S.RegisterVerticalLayoutCategory()
        local page = newPage("General")
        return page, page.layout
    end
    function S.RegisterVerticalLayoutSubcategory(_, title)
        local page = newPage(title)
        return page, page.layout
    end
    -- a page the addon draws itself
    function S.RegisterCanvasLayoutCategory(frame, title)
        local page = newPage(title)
        page.canvas = frame
        return page
    end
    function S.RegisterCanvasLayoutSubcategory(_, frame, title)
        return S.RegisterCanvasLayoutCategory(frame, title)
    end
    function S.RegisterAddOnCategory() end

    function S.RegisterAddOnSetting(_, variable, key, saved, _, name, default)
        return setmetatable({ id = variable, name = name, default = default,
            get = function() return saved[key] end,
            set = function(value) saved[key] = value end }, Setting)
    end
    function S.RegisterProxySetting(_, variable, _, name, default, get, set)
        return setmetatable({ id = variable, name = name, default = default, get = get, set = set }, Setting)
    end

    function S.CreateCheckbox(page, setting, tooltip)
        return add(page, newRow("checkbox", { setting = setting, name = setting.name, tooltip = tooltip }))
    end
    function S.CreateDropdown(page, setting, options, tooltip)
        return add(page, newRow("dropdown", { setting = setting, name = setting.name, options = options,
            tooltip = tooltip }))
    end
    function S.CreateSliderOptions(min, max, step)
        return { min = min, max = max, step = step,
            SetLabelFormatter = function(self, _, format) self.format = format end }
    end
    function S.CreateSlider(page, setting, options, tooltip)
        return add(page, newRow("slider", { setting = setting, name = setting.name, range = options,
            tooltip = tooltip }))
    end
    function S.CreateControlTextContainer()
        local data = {}
        return {
            Add = function(_, value, label, tooltip)
                data[#data + 1] = { value = value, label = label, tooltip = tooltip }
            end,
            GetData = function() return data end,
        }
    end

    api.SettingsPanel = { GetLayout = function(_, page) return page.layout end }
    function api.CreateSettingsListSectionHeaderInitializer(name, tooltip)
        return newRow("header", { name = name, tooltip = tooltip })
    end
    function api.CreateSettingsButtonInitializer(name, text, onClick, tooltip)
        return newRow("button", { name = name, text = text, onClick = onClick, tooltip = tooltip })
    end

    -- hub only: a folding group with its own switch; `key` is unique among all addons (e.g. "qtp.map")
    -- (`plain`: only folds, no switch of its own; a row with `noSwitch` is left alone by the switch)
    function api.CreateModuleInitializer(name, tooltip, key, plain)
        return newRow("module", { name = name, tooltip = tooltip, key = key, plain = plain, open = false, members = {} })
    end

    -- hub only: a line of text the player types
    function api.CreateEditInitializer(name, get, set, tooltip)
        return newRow("edit", { name = name, get = get, set = set, tooltip = tooltip })
    end

    -- hub only: a setting picked from pictures. Each choice is a card the addon draws itself:
    -- { value =, label =, note =, build = function(frame, width) -> height, repaint }
    -- `build` fills the frame and returns its height and, optionally, a function that draws it again (that one may
    -- return a new height). The row is the setting's own: searched, reset with the page, greyed out like the others.
    function api.CreatePictureChoiceInitializer(setting, choices, tooltip)
        return newRow("picture", { setting = setting, name = setting.name, choices = choices, tooltip = tooltip })
    end

    -- hub only: a wide picture under the settings it shows (a chat window, a card on the screen); nothing to click.
    -- `build(frame, width) -> height, repaint` as for a picture choice. SetParentInitializer hides it like any row.
    function api.CreatePreviewInitializer(name, build)
        return newRow("preview", { name = name, build = build })
    end

    return api
end
