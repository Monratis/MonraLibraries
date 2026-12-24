-- Run from the addon's root: lua tests/test_scale.lua
local screenW, screenH, combat = 1365, 768, false
UIParent = { GetWidth = function() return screenW end, GetHeight = function() return screenH end }
InCombatLockdown = function() return combat end
dofile("Libs/MonraScale.lua")
local S = MonraScale

local function frame(w, h, protected)
    local f = { scale = 1 }
    function f:GetWidth() return w end
    function f:GetHeight() return h end
    function f:GetScale() return self.scale end
    function f:SetScale(s) self.scale = s end
    function f:IsProtected() return protected end
    return f
end
local function near(a, b) assert(math.abs(a - b) < 0.001, tostring(a) .. " ~= " .. tostring(b)) end

near(S.Get(), 1)
local a = frame(400, 300)
S.Register(a, {})
near(a.scale, 1)
local x, y = S.ToSaved(a, 100, -50)
near(x, 100) near(y, -50) -- at 100% saved numbers mean what they did

S.Set(1.3)
near(a.scale, 1.3)
x, y = S.ToSaved(a, 100, -50)
near(x, 130) near(y, -65)
x, y = S.FromSaved(a, x, y)
near(x, 100) near(y, -50)
S.Set(9) near(S.Get(), 1.5)
S.Set(0.1) near(S.Get(), 0.7)
S.Set(nil) near(S.Get(), 1)

-- own scale, and fit
local own = 1.2
local b = frame(1160, 780)
local placed = 0
S.Register(b, { own = function() return own end, fit = true, place = function() placed = placed + 1 end })
near(b.scale, 768 / 780)
S.Set(1.5) near(b.scale, 768 / 780)
assert(placed == 1, "placed only when the scale changes")
screenH = 2000
screenW = 3000
S.Update()
near(b.scale, 1.8)
S.Set(1)

-- protected frames wait for the end of combat
local secure = frame(100, 100, true)
S.Register(secure, {})
combat = true
S.Set(1.2)
near(secure.scale, 1) near(a.scale, 1.2)
assert(S.pending)
combat = false
S.Update()
near(secure.scale, 1.2)

local seen
local off = S.OnChanged(function(v) seen = v end)
S.Set(1.1) near(seen, 1.1)
off()
S.Set(1) near(seen, 1.1)
print("OK test_scale.lua")
