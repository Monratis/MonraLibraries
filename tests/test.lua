-- Run from the repository root: lua tests/test.lua [generated data file]
local failed = 0
local function check(name, got, want)
    if got ~= want then
        failed = failed + 1
        print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want)))
    end
end

local now, region, faction, rules = 1000000, 3, "Alliance", {}
time = function() return now end
GetCurrentRegion = function() return region end
UnitFactionGroup = function() return faction end
Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function(id) return rules[id] == true end }
SlashCmdList = {}

dofile("Libs/AHData.lua")
dofile("Core.lua")
local lib = MonraAHData

check("no data", lib.Price(123), nil)
lib.Load("us", now, { [111] = "1:1" })
lib.Load("eu", now - 10, { [111] = "123:500;123+12754:900;9+2+7:40", [114] = "123:700", [110] = "123:800" })
lib.Load("eu", now - 99, { [111] = "123:1" })
check("plain id", lib.Price(123), 500)
check("plain link", lib.Price("|Hitem:123::::::::20:::::|h[x]|h"), 500)
check("suffix", lib.Price("item:123::::::::20::::1:12754:"), 900)
check("unknown suffix", lib.Price("item:123::::::::20::::1:1:"), nil)
check("extra bonus on the link", lib.Price("item:123::::::::20::::2:5:12754:"), 900)
check("two bonuses any order", lib.Price("item:9::::::::20::::2:7:2:"), 40)
faction = "Horde"
check("horde", lib.Price(123), 700)
faction, rules = "Alliance", { [1] = true }
check("pvp house", lib.Price(123), 800)
rules = { [1] = true, [2] = true }
check("rp pvp house", lib.House(), 123)
rules = {}
region = 1
check("other region was not kept", lib.Price(1), nil)
region = 2
check("unsupported region", lib.Price(123), nil)
region = 3
now = now + 15 * 86400
check("too old", lib.Price(123), nil)
SlashCmdList.MONRAADDONUTILITY("")

-- a generated data file parses and answers
if arg[1] then
    now = os.time()
    dofile(arg[1])
    for _, f in ipairs({ "Alliance", "Horde" }) do
        faction = f
        local prices = lib.Prices()
        local count = 0
        for _ in pairs(prices or {}) do count = count + 1 end
        check(f .. " real data", count > 1000, true)
        print(f, lib.House(), count)
    end
end

print(failed == 0 and "All tests passed." or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
