-- MonraSuites: the part switches of whole interfaces (ElvUI, GW2 UI, Tukui), so "Who does what" can turn one part off and
-- give it back instead of asking the player to do it in their settings.
--
--   MonraSuites.Rule("ElvUI", "chat")            -- profile, on, save, off, restore, reload for a MonraConflicts rule
--   MonraSuites.Rule("GW2_UI", "hud", rule)      -- the same, written into `rule`
--
-- Returns nil (and leaves `rule` alone) when that interface has no switch for the part.

local S = {}
MonraSuites = S

-- One switch: its path, the value that means off (false unless given) and whether it only follows the others
-- (`extra`: it does not say whether the part runs).
local function sw(path, off, extra)
    local keys = {}
    for key in path:gmatch("[^%.]+") do keys[#keys + 1] = key end
    if off == nil then off = false end
    return { keys = keys, off = off, extra = extra }
end

local function each(prefix, names, suffix)
    local out = {}
    for _, name in ipairs(names) do out[#out + 1] = sw(prefix .. name .. suffix) end
    return out
end

local ROOTS = {
    ElvUI = function(name)
        local engine = type(_G.ElvUI) == "table" and _G.ElvUI[1]
        return type(engine) == "table" and engine[name] or nil -- "private" (this character) or "db" (profile)
    end,
    GW2_UI = function(name)
        local gw = _G.GW2_ADDON
        return type(gw) == "table" and gw[name] or nil -- "settings"
    end,
    -- Tukui keeps only what differs from its defaults, per character: read through to the default, write the
    -- difference.
    Tukui = function(group)
        local T, C = _G.Tukui and _G.Tukui[1], _G.Tukui and _G.Tukui[2]
        if not (T and C and C[group] and _G.TukuiDatabase) then return nil end
        local function mine(create)
            local all = _G.TukuiDatabase.Settings
            local realm = all and all[T.MyRealm]
            local me = realm and realm[T.MyName]
            if me and create then me[group] = me[group] or {} end
            return me and me[group]
        end
        return setmetatable({}, {
            __index = function(_, key)
                local own = mine()
                if own and own[key] ~= nil then return own[key] end
                return C[group][key]
            end,
            __newindex = function(_, key, value)
                local own = mine(true)
                if own then own[key] = value end
            end,
        })
    end,
}

local PARTS = {
    ElvUI = {
        units = each("db.unitframe.units.", { "player", "target", "targettarget", "focus", "focustarget", "pet",
            "pettarget" }, ".enable"),
        group = each("db.unitframe.units.", { "party", "raid1", "raid2", "raid3", "raidpet", "tank", "assist" },
            ".enable"),
        bars = { sw("private.actionbar.enable") },
        chat = { sw("private.chat.enable") },
        hud = { sw("private.general.minimap.enable"), sw("private.auras.enable"),
            sw("private.auras.disableBlizzard", false, true) },
        windows = { sw("private.skins.blizzard.enable") },
        tooltip = { sw("private.tooltip.enable") },
        bags = { sw("private.bags.enable") },
    },
    Tukui = {
        units = { sw("UnitFrames.Enable") },
        group = { sw("Party.Enable"), sw("Raid.Enable") },
        bars = { sw("ActionBars.Enable") },
        chat = { sw("Chat.Enable") },
        hud = { sw("Auras.Enable") },
        tooltip = { sw("Tooltips.Enable") },
        bags = { sw("Bags.Enable") },
        lootroll = { sw("Loot.Enable") },
    },
    GW2_UI = {
        units = each("settings.unitframes.", { "target", "targettarget", "focus", "focustarget", "pet",
            "healthGlobe" }, ".enabled"),
        group = { sw("settings.groupFrames.enabled"), sw("settings.unitframes.party.enabled") },
        bars = { sw("settings.actionbars.enabled") },
        chat = { sw("settings.chat.enabled") },
        hud = { sw("settings.minimap.enabled"), sw("settings.playerAuras.enabled") },
        windows = each("settings.windows.", { "character", "social", "talent", "spellbook", "profession" },
            ".enabled"),
        tooltip = { sw("settings.tooltip.enabled") },
        bags = { sw("settings.bags.enabled") },
        tracker = { sw("settings.objectives.enabled") },
        lootroll = { sw("settings.skins.lootRoll.enabled") },
        sellJunk = { sw("settings.bags.vendorGrays") },
        repair = { sw("settings.general.autoRepair", "NONE") },
    },
}
-- GW2 UI's skins of the game's windows belong to its new windows.
for _, name in ipairs({ "mail", "merchant", "gossip", "questLog", "classTrainer", "trade", "stable", "inspection",
    "auctionHouse", "communities", "lfg", "collections", "macro", "addonList" }) do
    local windows = PARTS.GW2_UI.windows
    windows[#windows + 1] = sw("settings.skins." .. name .. ".enabled")
end
S.PARTS = PARTS

-- The table holding a switch and its key, or nil when the interface does not have it (now).
local function at(suite, switch)
    local keys = switch.keys
    local ok, t, key = pcall(function()
        local t = ROOTS[suite](keys[1])
        for i = 2, #keys - 1 do t = t[keys[i]] end
        if t[keys[#keys]] == nil then return nil end
        return t, keys[#keys]
    end)
    if ok then return t, key end
end

local function present(suite, switches)
    for _, switch in ipairs(switches) do
        if at(suite, switch) then return true end
    end
    return false
end

function S.Rule(suite, part, rule)
    local switches = PARTS[suite] and PARTS[suite][part]
    if not switches then return nil end
    rule = rule or {}
    -- their settings, or nil while they cannot be read
    rule.profile = function() return present(suite, switches) and switches or nil end
    rule.on = function()
        for _, switch in ipairs(switches) do
            local t, key = at(suite, switch)
            if t and not switch.extra and t[key] ~= switch.off then return true end
        end
        return false
    end
    rule.save = function()
        local values = {}
        for i, switch in ipairs(switches) do
            local t, key = at(suite, switch)
            if t then values[i] = t[key] end
        end
        return values
    end
    rule.off = function()
        for _, switch in ipairs(switches) do
            local t, key = at(suite, switch)
            if t then t[key] = switch.off end
        end
    end
    rule.restore = function(_, values)
        -- picked "them" with nothing saved (true): everything on
        for i, switch in ipairs(switches) do
            local t, key = at(suite, switch)
            if t then
                if type(values) == "table" then
                    if values[i] ~= nil then t[key] = values[i] end
                elseif switch.off == false then
                    t[key] = true
                end
            end
        end
    end
    rule.reload = true
    rule.manual, rule.whole = nil, nil
    return rule
end
