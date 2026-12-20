-- Monra - Libraries: /mlib hub opens Monra Addons, /mlib says which auction house data is in use, /mlib <item link> what the item costs there.
local function money(copper)
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function say(text)
    print("|cff66ccffMonra - Libraries:|r " .. text)
end

SLASH_MONRALIBRARIES1 = "/mlib"
SlashCmdList.MONRALIBRARIES = function(message)
    if message == "hub" then return MonraHub:Toggle() end
    local prices, at = MonraAHData.Prices()
    if not prices then
        say("no auction data for your realm (house " .. tostring(MonraAHData.House()) .. "), or older than 14 days.")
        return
    end
    if message and message:find("item:") then
        local price = MonraAHData.Price(message)
        say(price and (message .. " " .. money(price)) or "no price for that item.")
        return
    end
    local count = 0
    for _ in pairs(prices) do count = count + 1 end
    say(("house %d, %d prices, %.1f hours old. Source: Blizzard Entertainment."):format(
        MonraAHData.House(), count, (time() - at) / 3600))
end
