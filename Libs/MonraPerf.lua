-- A live profiler for the Monra addons: how much time and garbage an addon's own work takes (each event, timer and
-- redraw it hands over), which of it was behind a frame that ran long, and the game profiler's own counts. Measures
-- only while switched on - off, a wrapped function costs one flag test.
--
--   local perf = MonraPerf.New({ addon = "MyAddon", title = "My Addon", tag = "MA", command = "/ma perf",
--       show = function(title, text) end, marks = "render/", note = "..." })
--   frame:SetScript("OnEvent", perf.wrap("events", handler))
--   perf.toggle()                        -- starts; called again, stops and reports. Returns whether it is on now.
--   perf.on(), perf.run(key, fn, ...)    -- fn(...) measured while on
--   perf.mark(), perf.mark("part")       -- the parts of one job: time since the last mark, under marks .. "part"
--   t = perf.lap(key, t)                 -- time since t under key; returns now
--
-- A key with a "/" in it is a part of another one: listed in the window only, not in chat.
local HITCH, OURS, KEEP, CHAT_LINES = 50, 8, 10, 15

MonraPerf = {}

function MonraPerf.New(o)
    local p = {}
    local addon, tag, marks = o.addon, o.tag or o.addon, o.marks or "part/"
    local active, stats, since = false, {}, nil
    -- (depth: a measured call inside a measured call is counted once in the totals)
    local depth, total = 0, 0
    -- What this frame did (the outermost calls), and the long frames seen.
    local frameMs, frameParts, long, worst = 0, {}, {}, {}
    local markAt, watcher, clientStart, memStart

    function p.on() return active end

    function p.add(key, ms, kb)
        local s = stats[key]
        if not s then
            s = { n = 0, total = 0, max = 0 }
            stats[key] = s
        end
        s.n, s.total = s.n + 1, s.total + ms
        if ms > s.max then s.max = ms end
        if kb then s.kb = (s.kb or 0) + math.max(0, kb) end
    end
    function p.mark(name)
        if not active then return end
        local t = debugprofilestop()
        if name and markAt then p.add(marks .. name, t - markAt) end
        markAt = t
    end
    function p.lap(key, t0)
        local t = debugprofilestop()
        p.add(key, t - t0)
        return t
    end
    local function counted(key, t0, m0, ...)
        local ms = debugprofilestop() - t0
        p.add(key, ms, collectgarbage("count") - m0)
        depth = depth - 1
        if depth <= 0 then
            depth, total, frameMs = 0, total + ms, frameMs + ms
            frameParts[key] = (frameParts[key] or 0) + ms
        end
        return ...
    end
    function p.run(key, fn, ...)
        if not active then return fn(...) end
        depth = depth + 1
        local m0 = collectgarbage("count")
        return counted(key, debugprofilestop(), m0, fn(...))
    end
    function p.wrap(key, fn)
        return function(...)
            if active then return p.run(key, fn, ...) end
            return fn(...)
        end
    end

    -- A frame is over: was it a long one, and how much of it was ours?
    local function partsText()
        local keys = {}
        for k in pairs(frameParts) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return frameParts[a] > frameParts[b] end)
        local out = {}
        for i = 1, math.min(4, #keys) do out[i] = ("%s %.1f"):format(keys[i], frameParts[keys[i]]) end
        return table.concat(out, ", ")
    end
    local function frameOver(_, elapsed)
        local ms = (elapsed or 0) * 1000
        if long.skip then
            long.skip = nil
        else
            long.frames = long.frames + 1
            if ms >= HITCH then long.hitches = long.hitches + 1 end
            if frameMs >= OURS then
                long.ours = long.ours + 1
                if ms >= HITCH then long.oursInHitch = long.oursInHitch + 1 end
                if #worst < KEEP or frameMs > worst[#worst].ours then
                    worst[#worst + 1] = { ours = frameMs, frame = ms, parts = partsText(), at = GetTime() - since }
                    table.sort(worst, function(a, b) return a.ours > b.ours end)
                    worst[KEEP + 1] = nil
                end
            end
        end
        -- (a call that ended in an error never counted its way out)
        depth, frameMs = 0, 0
        wipe(frameParts)
    end

    -- The game's own profiler (all of an addon's Lua, the parts not handed over too): frames over 5/10/50/100 ms.
    local function clientCounts()
        local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
        if not (P and M and M.CountTimeOver5Ms and P.GetAddOnMetric) then return nil end
        if P.IsEnabled and not P.IsEnabled() then return nil end
        local metrics = { M.CountTimeOver5Ms, M.CountTimeOver10Ms, M.CountTimeOver50Ms, M.CountTimeOver100Ms }
        local out = { mine = {}, all = {}, others = {} }
        for i, m in ipairs(metrics) do
            out.mine[i] = P.GetAddOnMetric(addon, m) or 0
            out.all[i] = P.GetOverallMetric and P.GetOverallMetric(m) or 0
        end
        out.peak = M.PeakTime and P.GetAddOnMetric(addon, M.PeakTime) or 0
        local A = C_AddOns
        if A and A.GetNumAddOns and A.GetAddOnInfo then
            for i = 1, A.GetNumAddOns() do
                local name = A.GetAddOnInfo(i)
                if name and name ~= addon and (not A.IsAddOnLoaded or A.IsAddOnLoaded(name)) then
                    out.others[name] = P.GetAddOnMetric(name, M.CountTimeOver10Ms) or 0
                end
            end
        end
        return out
    end
    local function clientSafe()
        local ok, out = pcall(clientCounts)
        return ok and out or nil
    end
    local function clientLines(lines, before, after)
        if not (before and after) then return end
        local function row(label, a, b)
            lines[#lines + 1] = ("  %s: frames over 5 ms %d, over 10 ms %d, over 50 ms %d, over 100 ms %d"):format(
                label, b[1] - a[1], b[2] - a[2], b[3] - a[3], b[4] - a[4])
        end
        row("game profiler, this addon", before.mine, after.mine)
        row("game profiler, all addons", before.all, after.all)
        lines[#lines + 1] = ("  game profiler, this addon's longest frame since login: %.1f ms"):format(after.peak)
        local function grew(name) return after.others[name] - (before.others[name] or 0) end
        local names = {}
        for name in pairs(after.others) do
            if grew(name) > 0 then names[#names + 1] = name end
        end
        table.sort(names, function(a, b) return grew(a) > grew(b) end)
        for i = 1, math.min(5, #names) do
            lines[#lines + 1] = ("  other addon %s: frames over 10 ms %d"):format(names[i], grew(names[i]))
        end
    end

    local function memory()
        if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then return nil end
        UpdateAddOnMemoryUsage()
        return GetAddOnMemoryUsage(addon) or 0
    end

    local function start()
        wipe(stats)
        wipe(worst)
        wipe(frameParts)
        depth, total, frameMs = 0, 0, 0
        long.frames, long.hitches, long.ours, long.oursInHitch, long.skip = 0, 0, 0, 0, true
        since, markAt = GetTime(), nil
        memStart = memory()
        clientStart = clientSafe()
        if CreateFrame then
            watcher = watcher or CreateFrame("Frame")
            watcher:SetScript("OnUpdate", frameOver)
            watcher:Show()
        end
        active = true
        print(("|cff66ccff%s|r perf: measuring. Play a while, then %s again for the results."):format(tag,
            o.command or "the same command"))
    end

    local function report()
        active = false
        if watcher then watcher:Hide() end
        local client = clientSafe()
        local secs = math.max(1, GetTime() - (since or GetTime()))
        local keys = {}
        for k in pairs(stats) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return stats[a].total > stats[b].total end)
        local lines = {}
        local meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
        lines[1] = ("%s %s perf: %.0f s, %.1f ms in all (%.2f ms per second)"):format(o.title or addon,
            meta and meta(addon, "Version") or "?", secs, total, total / secs)
        lines[2] = ("  frames: %d, over %d ms: %d; with over %d ms of this addon's work: %d (%d of them over %d ms)")
            :format(long.frames, HITCH, long.hitches, OURS, long.ours, long.oursInHitch, HITCH)
        clientLines(lines, clientStart, client)
        for i = 1, #worst do
            local w = worst[i]
            lines[#lines + 1] = ("  worst %d (at %.0f s): frame %.0f ms, ours %.1f ms: %s"):format(i, w.at, w.frame,
                w.ours, w.parts)
        end
        for i = 1, #keys do
            local s = stats[keys[i]]
            lines[#lines + 1] = ("  %s: %d x, %.1f ms (avg %.2f, max %.2f)%s"):format(keys[i], s.n, s.total,
                s.total / s.n, s.max, s.kb and (", %.0f KB garbage"):format(s.kb) or "")
        end
        if o.note then lines[#lines + 1] = "  " .. o.note end
        -- Memory: at the start, now, and after a full garbage collection (what is really kept; the rest was garbage
        -- not collected yet). The collection is a one-off stall of the game, only here.
        local now = memory()
        if now then
            collectgarbage("collect")
            lines[#lines + 1] = ("  memory: %.0f KB at start, %.0f KB now, %.0f KB kept after a collection"):format(
                memStart or 0, now, memory())
            lines[#lines + 1] = ("  all addons' Lua memory after it: %.0f KB"):format(collectgarbage("count"))
        end
        -- (in chat the main entries; all of it in the window, to copy)
        print(("|cff66ccff%s|r %s"):format(tag, lines[1]))
        local shown = 0
        for i = 2, #lines do
            if shown < CHAT_LINES and not lines[i]:find("^  [^:]-/") then
                print(lines[i])
                shown = shown + 1
            end
        end
        if o.show then o.show((o.title or addon) .. " - " .. (o.command or "perf"), table.concat(lines, "\n")) end
    end

    function p.toggle()
        if not debugprofilestop then return false end
        if active then report() else start() end
        return active
    end

    return p
end
