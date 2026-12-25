-- Libs/MonraPerf.lua: nested measured calls counted once, long frames traced to what ran in them.
-- Run from the addon's root: lua tests/test_perf.lua

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write("FAIL: " .. tostring(msg) .. "\n")
    end
end

local clock, text, watcher = 0, nil, nil
_G.debugprofilestop = function() return clock end
_G.GetTime = function() return clock / 1000 end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.CreateFrame = function()
    watcher = { SetScript = function(self, _, fn) self.fn = fn end, Show = function() end, Hide = function() end }
    return watcher
end
local counts = 0
_G.Enum = { AddOnProfilerMetric = { PeakTime = 4, CountTimeOver5Ms = 6, CountTimeOver10Ms = 7,
    CountTimeOver50Ms = 8, CountTimeOver100Ms = 9 } }
_G.C_AddOnProfiler = {
    GetAddOnMetric = function() return counts end,
    GetOverallMetric = function() return counts end,
}
local realPrint = print
_G.print = function() end

dofile("Libs/MonraPerf.lua")
local perf = MonraPerf.New({ addon = "Mine", show = function(_, t) text = t end })
check(perf.wrap("off", function(x) return x end)(7) == 7, "off: the wrapped function is only called")

perf.toggle()
watcher.fn(watcher, 0) -- (the frame the command ran in is left out)
counts = 3
-- one call with another measured inside: 30 ms in all, not 50
perf.run("outer", function()
    clock = clock + 10
    perf.run("inner", function() clock = clock + 20 end)
end)
watcher.fn(watcher, 0.08)
-- a short frame of little work: not a long one
perf.run("small", function() clock = clock + 1 end)
watcher.fn(watcher, 0.016)
clock = clock + 1000
perf.toggle()
_G.print = realPrint

check(text ~= nil, "the report is shown")
text = text or ""
check(text:find("31.0 ms in all", 1, true), "nested calls count once: " .. text)
check(text:find("over 50 ms: 1;", 1, true), "one long frame")
check(text:find("frame 80 ms, ours 30.0 ms: outer 30.0", 1, true), "the long frame names the outermost call")
check(not text:find("worst 2", 1, true), "the small frame is not listed")
check(text:find("this addon: frames over 5 ms 3", 1, true), "the game profiler's counts since the start")

realPrint(("MonraPerf tests finished: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
