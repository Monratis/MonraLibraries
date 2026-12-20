-- The settings model of the Monra Addons hub. It answers the same calls as the game's Settings API, but only
-- records what was asked for, so an addon fills the hub with the very code that builds its Blizzard panel:
--     MonraHub:Register("MyAddon", function(api) MyRegisterPanel(api) end)
-- where MyRegisterPanel takes Settings, SettingsPanel and the two CreateSettings...Initializer functions from `api`
-- instead of the globals. Hub.lua draws the recorded pages.

local Row = {}
Row.__index = Row
-- the same as the game's: the row is greyed out while `applies` says no
function Row:SetParentInitializer(parent, applies) self.parent, self.applies = parent, applies end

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
    if value == self:GetValue() then return end
    self.set(value)
    if self.changed then self.changed(self, value) end
end
function Setting:SetValueChangedCallback(callback) self.changed = callback end

-- A new, empty model for one addon: api.pages = { { title, rows = {} } }.
function MonraHubNewAPI()
    local api = { pages = {} }

    local function newPage(title)
        local page = { title = title, rows = {} }
        page.layout = { AddInitializer = function(_, row) page.rows[#page.rows + 1] = row end }
        api.pages[#api.pages + 1] = page
        return page
    end

    local function add(page, row)
        page.rows[#page.rows + 1] = row
        return row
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

    function S.RegisterAddOnSetting(_, _, key, saved, _, name, default)
        return setmetatable({ name = name, default = default,
            get = function() return saved[key] end,
            set = function(value) saved[key] = value end }, Setting)
    end
    function S.RegisterProxySetting(_, _, _, name, default, get, set)
        return setmetatable({ name = name, default = default, get = get, set = set }, Setting)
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

    -- hub only: a line of text the player types
    function api.CreateEditInitializer(name, get, set, tooltip)
        return newRow("edit", { name = name, get = get, set = set, tooltip = tooltip })
    end

    return api
end
