-- MonraAHData: the cheapest auction house prices, from the data file this addon is published with (Data/AHData.lua,
-- Blizzard Entertainment's Game Data API). Other addons read it:
--   local copper, at = MonraAHData.Price(linkOrItemID)  -- per piece and when it was fetched, or nil
--   local prices, at, from = MonraAHData.Prices()       -- key -> copper of the player's house, or nil; from:
--                                                       -- nil published data, "scan" own scan, "merged" both
-- Keys: "123" is an item without bonus IDs, "123+12754" one with them (random suffixes).
--   MonraAHData.Submit(prices, at)                      -- an addon's own fresh scan of this realm (see below)
-- Data older than MAX_AGE answers nothing. A house is unpacked only when it is first asked for.
local lib = MonraAHData or {}
MonraAHData = lib

local MAX_AGE = 14 * 86400
local REGIONS = { [1] = "us", [3] = "eu" }

local loaded = {}           -- region -> { at, houses = { houseID -> packed string }, times = { houseID -> at } }
local unpacked, unpackedFrom -- the last house unpacked, and its packed string

local function myRegion()
    return REGIONS[GetCurrentRegion and GetCurrentRegion() or 0]
end

-- Called by the data file. The newest data of a region wins; other regions are not kept. `at` and `times` say when
-- Blizzard read the auction house (not when it was fetched): a scan made after that is newer.
function lib.Load(region, at, houses, times)
    if type(region) ~= "string" or type(at) ~= "number" or type(houses) ~= "table" then return end
    local mine = myRegion()
    if mine and mine ~= region then return end
    local have = loaded[region]
    if not have or at > have.at then
        loaded[region] = { at = at, houses = houses, times = type(times) == "table" and times or {} }
    end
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

local function published()
    local data = loaded[myRegion() or ""]
    if not data then return nil end
    local house = lib.House() or 0
    local packed, at = data.houses[house], data.times[house] or data.at
    if not packed or time() - at > MAX_AGE then return nil end
    if unpackedFrom ~= packed then
        unpacked, unpackedFrom = {}, packed
        for key, price in packed:gmatch("([%d%+]+):(%d+)") do unpacked[key] = tonumber(price) end
    end
    return unpacked, at
end

-- A scan of the player's own realm and faction (made at the auction house by an addon, saved between sessions).
local function liveKey()
    local house = lib.House()
    return house and ((GetRealmName and GetRealmName() or "?") .. "-" .. house) or nil
end

local function live()
    local all, key = MonraLibrariesDB and MonraLibrariesDB.live, liveKey()
    local mine = all and key and all[key]
    if type(mine) ~= "table" or type(mine.prices) ~= "table" or type(mine.at) ~= "number" then return nil end
    if time() - mine.at > MAX_AGE then return nil end
    return mine
end

local merged, mergedLive, mergedFrom -- the scan over the published data, made once per pair

-- The cheapest prices of the player's house and their age: the player's own scan when it is newer than the published
-- data (what it did not see is taken from the published data), else the published data. The third value says when a
-- scan is in it: "scan" (nothing else) or "merged".
function lib.Prices()
    local base, at = published()
    local mine = live()
    if not mine or (at and mine.at <= at) then return base, at end
    if not base then return mine.prices, mine.at, "scan" end
    if mergedLive ~= mine or mergedFrom ~= base then
        -- a full table, not a view over the published one: whoever walks it must see every price
        merged = {}
        for key, price in pairs(base) do merged[key] = price end
        for key, price in pairs(mine.prices) do merged[key] = price end
        mergedLive, mergedFrom = mine, base
    end
    return merged, mine.at, "merged"
end

-- Auctionator's database takes our prices too, a slice per frame: whatever reads Auctionator's prices (SkillUp, ...)
-- then sees them. Only plain items (no bonus IDs), the key it uses; off with /mlib auctionator off.
local feeding
local function feed(prices)
    local db = Auctionator and Auctionator.Database
    if not (db and db.SetPrice and CreateFrame) then return end
    if MonraLibrariesDB and MonraLibrariesDB.feedAuctionator == false then return end
    local ids = {}
    for key in pairs(prices) do
        if not key:find("+", 1, true) then ids[#ids + 1] = key end
    end
    feeding = feeding or CreateFrame("Frame")
    local i = 1
    feeding:SetScript("OnUpdate", function(self)
        local started = debugprofilestop and debugprofilestop() or 0
        while i <= #ids do
            local key = ids[i]
            -- (the scan was made a moment ago: it is the freshest word on the price)
            pcall(db.SetPrice, db, key, prices[key])
            i = i + 1
            if i % 100 == 0 and debugprofilestop and debugprofilestop() - started >= 4 then return end
        end
        self:SetScript("OnUpdate", nil)
    end)
end

-- An addon's own scan: key -> copper (the keys of Prices), made at `at`. It is kept (a few days), answered by Prices
-- when newer than the published data, and handed to Auctionator's database. A scan older than the kept one is refused.
function lib.Submit(prices, at)
    if type(prices) ~= "table" or type(at) ~= "number" then return false end
    local key = liveKey()
    if not key then return false end
    local clean = {}
    for item, price in pairs(prices) do
        if not (issecretvalue and (issecretvalue(item) or issecretvalue(price))) then
            if type(item) == "number" then item = ("%d"):format(math.floor(item)) end
            if type(item) == "string" and type(price) == "number" and price > 0 then clean[item] = price end
        end
    end
    if next(clean) == nil then return false end
    MonraLibrariesDB = MonraLibrariesDB or {}
    MonraLibrariesDB.live = MonraLibrariesDB.live or {}
    local all = MonraLibrariesDB.live
    for name, old in pairs(all) do
        if type(old) ~= "table" or type(old.at) ~= "number" or time() - old.at > MAX_AGE then all[name] = nil end
    end
    -- (a kept scan dated in the future, from a wrong PC clock, must not block the ones after it)
    local kept = all[key]
    if kept and type(kept.at) == "number" and kept.at > at and kept.at <= time() + 3600 then return false end
    all[key] = { at = at, prices = clean }
    feed(clean)
    return true
end

-- The bonus IDs of an item link, sorted (nil when there are none).
local function bonuses(link)
    local body = link:match("item:([%-%d:]*)")
    if not body then return nil end
    local pos, fieldIdx = 1, 1
    local len = #body
    while fieldIdx < 13 do
        local colon = body:find(":", pos, true)
        if not colon then return nil end
        pos = colon + 1
        fieldIdx = fieldIdx + 1
    end
    local endPos = body:find(":", pos, true)
    local count = tonumber(body:sub(pos, endPos and (endPos - 1) or len)) or 0
    if count <= 0 or not endPos then return nil end
    local out = {}
    pos = endPos + 1
    for _ = 1, count do
        local nextColon = body:find(":", pos, true)
        local bonus = tonumber(body:sub(pos, nextColon and (nextColon - 1) or len))
        if bonus then out[#out + 1] = bonus end
        if not nextColon then break end
        pos = nextColon + 1
    end
    if #out == 0 then return nil end
    table.sort(out)
    return out
end

-- A link with bonus IDs is only answered by a price of that variant.
function lib.Price(item)
    if issecretvalue and issecretvalue(item) then return nil end
    local id, extra
    if type(item) == "number" then
        id = item
    elseif type(item) == "string" then
        id, extra = tonumber(item:match("item:(%d+)")), bonuses(item)
    end
    if not id then return nil end
    local prices, at = lib.Prices()
    if not prices then return nil end
    local price
    if not extra then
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
