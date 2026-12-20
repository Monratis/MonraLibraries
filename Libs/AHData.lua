-- MonraAHData: the cheapest auction house prices, from the data file this addon is published with (Data/AHData.lua,
-- Blizzard Entertainment's Game Data API). Other addons read it:
--   local copper, at = MonraAHData.Price(linkOrItemID)  -- per piece and when it was fetched, or nil
--   local prices, at = MonraAHData.Prices()             -- key -> copper of the player's house, or nil
-- Keys: "123" is an item without bonus IDs, "123+12754" one with them (random suffixes).
-- Data older than MAX_AGE answers nothing. A house is unpacked only when it is first asked for.
local lib = MonraAHData or {}
MonraAHData = lib

local MAX_AGE = 14 * 86400
local REGIONS = { [1] = "us", [3] = "eu" }

local loaded = {}           -- region -> { at, houses = { houseID -> packed string } }
local unpacked, unpackedFrom -- the last house unpacked, and its packed string

local function myRegion()
    return REGIONS[GetCurrentRegion and GetCurrentRegion() or 0]
end

-- Called by the data file. The newest data of a region wins; other regions are not kept.
function lib.Load(region, at, houses)
    if type(region) ~= "string" or type(at) ~= "number" or type(houses) ~= "table" then return end
    local mine = myRegion()
    if mine and mine ~= region then return end
    local have = loaded[region]
    if not have or at > have.at then loaded[region] = { at = at, houses = houses } end
end

local function rule(name)
    local rules, ids = C_GameRules, Enum and Enum.GameRule
    local id = ids and ids[name]
    return id ~= nil and rules ~= nil and rules.IsGameRuleActive ~= nil and rules.IsGameRuleActive(id) == true
end

-- The house of the player's faction and ruleset (the API's house IDs), or nil.
function lib.House()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local side = (faction == "Alliance" and 1) or (faction == "Horde" and 2)
    if not side then return nil end
    local ids
    if rule("HardcoreRuleset") then ids = { 112, 115 }
    elseif rule("RPRuleset") then ids = rule("PvPRuleset") and { 123, 124 } or { 119, 120 }
    elseif rule("PvPRuleset") then ids = { 110, 113 }
    else ids = { 111, 114 } end
    return ids[side]
end

function lib.Prices()
    local data = loaded[myRegion() or ""]
    if not data or time() - data.at > MAX_AGE then return nil end
    local packed = data.houses[lib.House() or 0]
    if not packed then return nil end
    if unpackedFrom ~= packed then
        unpacked, unpackedFrom = {}, packed
        for key, price in packed:gmatch("([%d%+]+):(%d+)") do unpacked[key] = tonumber(price) end
    end
    return unpacked, data.at
end

-- The bonus IDs of an item link, sorted.
local function bonuses(link)
    local body = link:match("item:([%-%d:]*)")
    if not body then return {} end
    local fields = {}
    for field in (body .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = field end
    local out = {}
    -- (1: the item, 13: how many bonus IDs, then the IDs)
    for i = 1, tonumber(fields[13]) or 0 do
        local bonus = tonumber(fields[13 + i])
        if bonus then out[#out + 1] = bonus end
    end
    table.sort(out)
    return out
end

-- A link with bonus IDs is only answered by a price of that variant.
function lib.Price(item)
    if issecretvalue and issecretvalue(item) then return nil end
    local id, extra
    if type(item) == "number" then
        id, extra = item, {}
    elseif type(item) == "string" then
        id, extra = tonumber(item:match("item:(%d+)")), bonuses(item)
    end
    if not id then return nil end
    local prices, at = lib.Prices()
    if not prices then return nil end
    local price
    if #extra == 0 then
        price = prices[tostring(id)]
    else
        price = prices[id .. "+" .. table.concat(extra, "+")]
        -- (the game's link can carry IDs the auction data has not: a single one of them names the variant)
        for _, bonus in ipairs(extra) do
            price = price or prices[id .. "+" .. bonus]
        end
    end
    if price then return price, at end
    return nil
end
