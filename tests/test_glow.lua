-- Run from the repository root: lua tests/test_glow.lua
local failed = 0
local function check(name, got, want)
    if got ~= want then
        failed = failed + 1
        print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want)))
    end
end

-- what the game keeps secret: it can be handed to a widget, never read
local function hidden(value) return { hidden = true, value = value } end
issecretvalue = function(v) return type(v) == "table" and v.hidden == true end

-- a widget that remembers its children, whether it is shown and how visible it is
local made = {}
local function widget(_, _, parent)
    local w = { shown = true, alpha = 1, children = {}, parent = parent }
    function w.Show(self) self.shown = true end
    function w.Hide(self) self.shown = false end
    function w.IsShown(self) return self.shown end
    function w.IsVisible() return true end
    function w.GetFrameLevel() return 1 end
    function w.SetAlpha(self, alpha) self.alpha = alpha end
    function w.SetAlphaFromBoolean(self, v, yes, no)
        if issecretvalue(v) then v = v.value end
        self.alpha = v and yes or no
    end
    if parent and parent.children then parent.children[#parent.children + 1] = w end
    made[#made + 1] = w
    return setmetatable(w, { __index = function(_, key)
        if tostring(key):match("^%u") then return function() return widget() end end
    end })
end

local NAMES = { [20549] = "War Stomp", [1766] = "Kick", [2139] = "Counterspell", [853] = "Hammer of Justice" }
local reach = {} -- spell name -> answer of IsSpellInRange against the target
local swing -- what the swing timer says about the target
local locked = false -- whether the cast cannot be interrupted
local now, enabled, broken = 0, 0, false

CreateFrame = widget
GetTime = function() return now end
UnitExists = function() return true end
UnitCanAttack = function() return true end
UnitIsDeadOrGhost = function() return false end
UnitIsFriend = function() return false end
UnitClassification = function() return "normal" end
UnitCastingInfo = function() return "Heal", nil, nil, nil, nil, nil, nil, locked end
C_Spell = {
    GetSpellName = function(id) return NAMES[id] end,
    IsSpellInRange = function(name) return reach[name] end,
}
C_SwingTimer = {
    EnableRangeCheck = function() enabled = enabled + 1 end,
    IsTargetWithinSwingRange = function()
        if broken then error("no answer") end
        return swing
    end,
}

dofile("Libs/MonraActionGlow.lua")

-- one button kept through all cases, so that its rims are used again
local button, spell = widget(), nil
MonraActionGlow.Register("test", { buttons = function() return { button } end, spell = function() return spell end })

-- how visible the first rim is: 0 when nothing calls for the button
local function seen(name)
    spell = name
    MonraActionGlow.Update()
    local light = button.children[1]
    local rim = light and light.shown and light.children[1]
    if not (rim and rim.shown) then return 0 end
    return rim.alpha * rim.children[1].alpha
end

swing = false
check("War Stomp from range", seen("War Stomp"), 0)
swing = true
check("War Stomp next to the caster", seen("War Stomp"), 1)
swing = nil
check("War Stomp with no answer", seen("War Stomp"), 0)
reach = { Kick = false }
check("Kick out of reach", seen("Kick"), 0)
reach, swing = { Kick = true }, true
check("Kick in reach", seen("Kick"), 1)
swing = false
check("Kick that answers in range from afar", seen("Kick"), 0)
swing = nil
check("Kick with no swing answer", seen("Kick"), 1)

-- what is not used in melee does not ask the swing timer
swing = false
check("Counterspell from range", seen("Counterspell"), 1)
check("Hammer of Justice from range", seen("Hammer of Justice"), 1)

-- secret answers
for _, within in ipairs({ true, false }) do
    swing = hidden(within)
    check("War Stomp, secret swing " .. tostring(within), seen("War Stomp"), within and 1 or 0)
    for _, shut in ipairs({ true, false }) do
        locked = hidden(shut)
        check(("Kick, secret swing %s, secret lock %s"):format(tostring(within), tostring(shut)), seen("Kick"),
            (within and not shut) and 1 or 0)
    end
    locked = false
end

-- a cast that cannot be interrupted
swing, locked = true, true
check("Kick at a locked cast", seen("Kick"), 0)
check("War Stomp still stuns it", seen("War Stomp"), 1)
locked = false
check("a rim used again is visible", seen("Kick"), 1)

-- the swing timer: an error is no answer, and the switch is asked for again, at most once a second
broken = true
check("Kick when the timer fails", seen("Kick"), 1)
check("War Stomp when the timer fails", seen("War Stomp"), 0)
broken = false
local before = enabled
seen("Kick")
check("not asked twice within a second", enabled, before)
now = now + 1
seen("Kick")
check("asked again a second later", enabled, before + 1)

if failed > 0 then os.exit(1) end
print("OK test_glow.lua")
