-- MonraEditMode: the one edit mode of the Monra addons. Every movable block of every addon registers here and is
-- moved in the same place: with the mouse, the arrow keys or a controller, over a grid, snapping to the screen and
-- to the other blocks. While the game's own Edit Mode is open the blocks can be dragged there too.
--
--   MonraEditMode.Register({
--     key = "MyAddon:window",     -- unique
--     group = "My Addon",         -- the addon, as the "Show" button lists it
--     label = "Loot window",
--     frame = frame,              -- what is moved; its middle is the place that is read
--     load = function() return x, y end,  -- the saved place, nil for the default one
--     save = function(x, y) end,  -- keep it and put the frame there; save(nil) puts the default place back
--     shown = function() return true end,   -- optional: false, no handle (the block is switched off)
--     settings = function() end,            -- optional: right click on the handle
--     preview = function(on) end,           -- optional: show something to see while editing, and take it away
--     placed = function() return true end,  -- optional: false while it stands elsewhere (docked): not followed
--     anchor = "TOP",                       -- optional: the point that stays put when the block changes size
--     noAttach = true,                      -- optional: its place is account-wide, attachments are per character
--     width = { get = function() return w end, set = function(w) end },   -- optional, UIParent's units:
--     height = { get = ..., set = ... },    --   the block can take another block's width / height
--   (width.step, optional: the block also gets Shorter / Longer buttons, the minus and equals keys and the pad;
--   height.step: in the pad's resize mode the D-pad's up and down change the height)
--     scale = { get = function() return 1 end, set = function(factor) end }, -- optional: the block can be made
--   (smaller and bigger: the Size buttons, the mouse wheel, Ctrl + minus / equals and the pad. step (0.1), min (0.5)
--   and max (2) are optional)
--     grip = true,   -- optional, with width and height: a corner of the handle is dragged to resize the block
--     actions = { { text = "Rotate", key = "R", get = function() return on end, set = function(on) end } },
--   (optional: the block's own on / off buttons, shown while it is chosen; key: its keyboard shortcut)
--     snapshot = function() return any end, restore = function(any) end,  -- optional: what Cancel brings back,
--   })                                      --   when load / save cannot say it
--   x, y: the frame's middle from the middle of the screen, in UIParent's units.
--
-- A frame whose place is saved as an anchor point registers with RegisterPoint instead of load / save:
--   MonraEditMode.RegisterPoint({ key, group, label, frame,
--     anchor = "TOP",                       -- the frame's point that stays put when it grows ("CENTER")
--     get = function() return saved end,    -- the addon's saved value (nil: default), in any shape
--     put = function(saved) end,            -- write it back as it was
--     set = function(point, x, y) end,      -- a new place: same point on the frame and on UIParent, frame units
--     place = function() end,               -- put the frame where the saved value says
--   })
--
-- A block can be attached to another: it then keeps its side and distance when that one moves or changes size.
--   MonraEditMode.Attach(key, toKey) / Detach(key) / Follow(key)   -- Follow: after you resized a block
--
--   MonraEditMode.Open() / Close() / Cancel() / Toggle() / IsOpen() / Refresh()
--   MonraEditMode.OnToggle(fn)    -- fn(open), e.g. to show dummy content while editing
local E = MonraEditMode or {}
MonraEditMode = E
E.PROTOCOL = 1

local SNAP, GRID = 8, 32
local WHITE = "Interface\\Buttons\\WHITE8X8"

local entries = E.entries or {}
E.entries = entries
local byKey = E.byKey or {}
E.byKey = byKey
local listeners = E.listeners or {}
E.listeners = listeners

-- nil: closed; "own": our screen; "game": handles only, over the game's Edit Mode
local mode
local selected, filter
local resizing = false -- the pad's D-pad left and right change the width
local function resizable(entry)
    return entry ~= nil and entry.width ~= nil and entry.width.step ~= nil
end
local pick -- choosing another block: { what = "attach" | "width" | "height", from = entry, over = entry }
local anchorSnapshot = {}
local snapshot = {}
local ui -- the frames, built on the first opening

local function tall(entry)
    return resizable(entry) and entry.height ~= nil and entry.height.step ~= nil
end

local function scalable(entry)
    return entry ~= nil and entry.scale ~= nil
end

local function actionsOf(entry)
    return entry and entry.actions or nil
end

local function inCombat()
    return InCombatLockdown and InCombatLockdown() and true or false
end

-- An addon's own function: its error goes to the error handler and stops nothing here. Returns whether it ran, then
-- what it returned.
local function try(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then return true, a, b end
    if geterrorhandler then geterrorhandler()(a) end
    return false
end

local function secret(value)
    return issecretvalue ~= nil and issecretvalue(value) or false
end

local function say(message)
    print("|cffffd100Monra:|r " .. message)
end

local function db()
    MonraLibrariesDB = MonraLibrariesDB or {}
    MonraLibrariesDB.editMode = MonraLibrariesDB.editMode or {}
    return MonraLibrariesDB.editMode
end

local function option(name)
    return db()[name] ~= false
end

local function round(n)
    return math.floor(n + 0.5)
end

-- One axis: the middle of a block of half size `half` moved onto the nearest line its middle or an edge comes close
-- to. Returns the new middle and that line (nil: nothing near).
function E.Snap(pos, half, lines, reach)
    local best, line, at = reach or SNAP, nil, pos
    for _, target in ipairs(lines) do
        for offset = -1, 1 do
            local d = target - (pos + offset * half)
            if math.abs(d) <= best then
                best, line, at = math.abs(d), target, pos + d
            end
        end
    end
    return at, line
end

---------------------------------------------------------------------------
-- Where a block is
---------------------------------------------------------------------------
-- the middle and half size of a block in UIParent's units
local function box(entry)
    local frame = entry.frame
    local x, y = frame:GetCenter()
    local w, h = frame:GetWidth(), frame:GetHeight()
    -- (a block that holds something the game keeps secret can have a secret place and size: not one to move now)
    if secret(x) or secret(y) or secret(w) or secret(h) or not x then return nil end
    local k = frame:GetScale() or 1
    local ux, uy = UIParent:GetCenter()
    w, h = (w or 0) * k, (h or 0) * k
    return x * k - ux, y * k - uy, math.max(w, 60) / 2, math.max(h, 20) / 2
end

local function available(entry)
    if entry.shown then
        local ok, shown = try(entry.shown)
        if not (ok and shown) then return false end
    end
    return not filter or entry.group == filter
end

local function visible()
    local out = {}
    for _, entry in ipairs(entries) do
        if available(entry) and box(entry) then out[#out + 1] = entry end
    end
    return out
end

---------------------------------------------------------------------------
-- Attached blocks. Saved per character: the places are too.
---------------------------------------------------------------------------
local SIDES = { LEFT = true, RIGHT = true, TOP = true, BOTTOM = true }
local checked -- the saved table looked through already

local function anchors()
    if type(MonraLibrariesCharDB) ~= "table" then MonraLibrariesCharDB = {} end
    local all = MonraLibrariesCharDB.anchors
    if type(all) ~= "table" then
        all = {}
        MonraLibrariesCharDB.anchors = all
    end
    if checked ~= all then
        checked = all
        -- a damaged one (a save cut short, an older version) is let go: the block just stands where it is
        for key, a in pairs(all) do
            if type(a) ~= "table" or type(a.to) ~= "string" or not SIDES[a.side] or type(a.gap) ~= "number"
                or type(a.along) ~= "number" then all[key] = nil end
        end
    end
    return all
end

-- which of the block's points stays put when its size changes: -1 left / bottom, 0 middle, 1 right / top
local function fixed(entry)
    local anchor = entry.anchor or ""
    return anchor:find("LEFT") and -1 or anchor:find("RIGHT") and 1 or 0,
        anchor:find("BOTTOM") and -1 or anchor:find("TOP") and 1 or 0
end

-- a block that stands somewhere else for now (docked in a panel) neither follows nor leads
local function placed(entry)
    if not entry.placed then return true end
    local ok, here = try(entry.placed)
    return ok and here and true or false
end

local function words(value)
    if type(value) ~= "table" then return value == nil and "" or tostring(value) end
    local keys, out = {}, {}
    for k in pairs(value) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do
        local v = value[k]
        out[#out + 1] = tostring(k) .. "=" .. (type(v) == "number" and ("%.0f"):format(v) or tostring(v))
    end
    return table.concat(out, ";")
end

-- the saved place in words ("": the default one), to see whether something else moved the block; nil: it cannot say
local function savedPlace(entry)
    local ok, x, y = try(entry.snapshot or entry.load)
    if not ok then return nil end
    if entry.snapshot then return words(x) end
    return words(x and { x, y })
end

-- the side of `to` the block stands on, the gap between their edges there, and the offset along that side between
-- the points that stay put
local function relation(entry, to)
    local x, y, hw, hh = box(entry)
    local tx, ty, thw, thh = box(to)
    if not (x and tx) then return nil end
    local dx, dy = x - tx, y - ty
    local fx, fy = fixed(entry)
    local tfx, tfy = fixed(to)
    local a = { to = to.key, saved = savedPlace(entry) }
    if math.abs(dx) / (hw + thw) > math.abs(dy) / (hh + thh) then
        a.side, a.gap = dx < 0 and "LEFT" or "RIGHT", round(math.abs(dx) - hw - thw)
        a.along = round((y + fy * hh) - (ty + tfy * thh))
    else
        a.side, a.gap = dy < 0 and "BOTTOM" or "TOP", round(math.abs(dy) - hh - thh)
        a.along = round((x + fx * hw) - (tx + tfx * thw))
    end
    return a
end

-- puts one attached block beside its own
local function apply(key)
    local a = anchors()[key]
    local child, to = byKey[key], a and byKey[a.to]
    if not (child and to) or inCombat() or not (placed(child) and placed(to)) then return end
    local saved = savedPlace(child)
    if not saved then return end
    if saved ~= a.saved then
        -- moved or reset by something else: a reset lets go, a move is kept
        if saved == "" then anchors()[key] = nil
        else anchors()[key] = relation(child, to) or a end
        return
    end
    local _, _, hw, hh = box(child)
    local tx, ty, thw, thh = box(to)
    if not (hw and tx) then return end
    local fx, fy = fixed(child)
    local tfx, tfy = fixed(to)
    local x, y
    if a.side == "LEFT" or a.side == "RIGHT" then
        x = tx + (a.side == "LEFT" and -1 or 1) * (thw + hw + a.gap)
        y = ty + tfy * thh + a.along - fy * hh
    else
        x = tx + tfx * thw + a.along - fx * hw
        y = ty + (a.side == "BOTTOM" and -1 or 1) * (thh + hh + a.gap)
    end
    if try(child.save, round(x), round(y)) then a.saved = savedPlace(child) end
end

-- everything that hangs on `key`
local function follow(key, seen)
    if E.restoring then return end
    for childKey, a in pairs(anchors()) do
        if a.to == key and not seen[childKey] then
            seen[childKey] = true
            apply(childKey)
            follow(childKey, seen)
        end
    end
end

-- the block itself back beside its own (after it changed size), then whatever hangs on it
function E.Follow(key)
    if E.restoring then return end
    apply(key)
    follow(key, { [key] = true })
    if mode then E.Refresh() end
end

-- false: they would hang on each other in a circle, one of them is not on the screen, or the block cannot hang
function E.Attach(key, toKey)
    local entry, to = byKey[key], byKey[toKey]
    if not (entry and to) or entry == to or entry.noAttach or not (placed(entry) and placed(to)) then return false end
    local up, steps = toKey, 0
    while up and steps <= #entries do
        if up == key then return false end
        up, steps = anchors()[up] and anchors()[up].to, steps + 1
    end
    local a = relation(entry, to)
    if not a then return false end
    anchors()[key] = a
    return true
end

function E.Detach(key)
    anchors()[key] = nil
end

-- after the block was put somewhere else: it stays attached, from its new side and distance
local function reattach(entry)
    local a = anchors()[entry.key]
    if a and byKey[a.to] then anchors()[entry.key] = relation(entry, byKey[a.to]) or a end
end

-- every attached block back beside its own, the ones others hang on first (in a fight: once it is over)
local function followAll()
    if inCombat() then
        E.unfollowed = true
        return
    end
    local done = {}
    local function settle(key)
        local a = anchors()[key]
        if not a or done[key] then return end
        done[key] = true
        settle(a.to)
        apply(key)
    end
    for key in pairs(anchors()) do settle(key) end
    if mode then E.Refresh() end
end

-- a block that changes size takes what is attached with it
local resized, resizeQueued = {}, false
local function watchSize(entry)
    local frame = entry.frame
    if not frame.HookScript then return end
    E.watched = E.watched or setmetatable({}, { __mode = "k" })
    local already = E.watched[frame] ~= nil
    E.watched[frame] = entry.key
    if already then return end
    frame:HookScript("OnSizeChanged", function()
        if E.restoring or not next(anchors()) then return end
        resized[E.watched[frame]] = true
        if resizeQueued then return end
        resizeQueued = true
        C_Timer.After(0, function()
            resizeQueued = false
            local keys = resized
            resized = {}
            if inCombat() then
                E.unfollowed = true
                return
            end
            if not next(anchors()) then return end
            for key in pairs(keys) do
                E.Follow(key)
            end
        end)
    end)
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local Theme = MonraTheme
local STYLE = Theme and Theme.STYLE

local function fill(texture, role, alpha)
    Theme.Fill(texture, STYLE[role], alpha)
end

local function rect(parent, layer, role, alpha)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    fill(t, role, alpha)
    return t
end

local function label(parent, size, role)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    text:SetWordWrap(false)
    Theme.Text(text, STYLE[role or "text"])
    return text
end

local function edges(frame)
    local list = {}
    for i = 1, 4 do list[i] = frame:CreateTexture(nil, "BORDER") end
    local top, bottom, left, right = list[1], list[2], list[3], list[4]
    top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT") bottom:SetPoint("BOTTOMRIGHT") bottom:SetHeight(1)
    left:SetPoint("TOPLEFT") left:SetPoint("BOTTOMLEFT") left:SetWidth(1)
    right:SetPoint("TOPRIGHT") right:SetPoint("BOTTOMRIGHT") right:SetWidth(1)
    return list
end

local function guides(x, y)
    if not ui then return end
    ui.vertical:SetShown(x ~= nil)
    ui.horizontal:SetShown(y ~= nil)
    if x then ui.vertical:SetPoint("CENTER", UIParent, "CENTER", x, 0) end
    if y then ui.horizontal:SetPoint("CENTER", UIParent, "CENTER", 0, y) end
end

local function readout()
    if not (ui and ui.where) then return end
    local x, y
    if selected then x, y = box(selected) end
    for i, field in ipairs(ui.fields) do
        local value = i == 1 and x or i == 2 and y
        -- what is being typed is left alone
        if not field:HasFocus() then field:SetText(value and tostring(round(value)) or "") end
        field:SetEnabled(value and true or false)
        field:SetAlpha(value and 1 or 0.4)
    end
    if pick then
        local what = pick.what == "attach" and "attach to" or "take the " .. pick.what .. " of"
        ui.where:SetText(("Choose the block to %s%s"):format(what, pick.over and ": " .. pick.over.label or "."))
    elseif x then
        local a = anchors()[selected.key]
        local to = a and byKey[a.to]
        ui.where:SetText(("%s - %s%s"):format(selected.group, selected.label,
            to and ", attached to " .. to.label or ""))
    else
        ui.where:SetText("Click a block to move it")
    end
end

local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6,
    FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

-- A handle lies over its block, or the block takes the mouse and cannot be dragged. Over the game's Edit Mode the
-- handle stays low (the game's panels on top) unless the block itself is higher.
local function lift(handle, frame)
    local strata, level = mode == "game" and "HIGH" or "DIALOG", 1
    local ok, own = try(frame.GetFrameStrata, frame)
    if ok and STRATA[own] and STRATA[own] >= STRATA[strata] then
        local known, at = try(frame.GetFrameLevel, frame)
        -- (room for what the block holds: its buttons sit a few levels above it)
        strata, level = own, known and math.min((tonumber(at) or 0) + 20, 9000) or level
    end
    handle:SetFrameStrata(strata)
    handle:SetFrameLevel(level)
end

local function place(entry)
    local handle = entry.handle
    local x, y, hw, hh = box(entry)
    if not x then return handle:Hide() end
    handle:SetSize(hw * 2, hh * 2)
    handle:ClearAllPoints()
    handle:SetPoint("CENTER", UIParent, "CENTER", x, y)
    local on = entry == selected or (pick ~= nil and entry == pick.over)
    lift(handle, entry.frame)
    fill(handle.shade, on and "strong" or "panel", on and 0.85 or 0.7)
    for _, edge in ipairs(handle.edges) do fill(edge, on and "accent" or "border", 1) end
    handle:Show()
end

local paintActions -- the second row of buttons, built below
local act -- runs one of the chosen block's own buttons, below

local function redraw()
    for _, entry in ipairs(entries) do
        if entry.handle then
            if mode and available(entry) then place(entry) else entry.handle:Hide() end
        end
    end
    readout()
    if ui and ui.sizeRow then ui.sizeRow() end
    if ui and ui.actionRow then ui.actionRow() end
    if paintActions then paintActions() end
end

-- one step smaller (-1) or bigger (1), for blocks that can be scaled
local function rescale(entry, dir)
    if not scalable(entry) or inCombat() then return end
    local scale = entry.scale
    local ok, now = try(scale.get)
    if not (ok and now) then return end
    local step = scale.step or 0.1
    local value = math.floor((now + dir * step) / step + 0.5) * step
    value = math.max(scale.min or 0.5, math.min(scale.max or 2, value))
    if not try(scale.set, value) then return end
    E.Follow(entry.key)
end

act = function(action)
    if not (action and selected) or inCombat() then return end
    local ok, on = try(action.get)
    if not (ok and try(action.set, not on)) then return end
    E.Follow(selected.key)
    redraw()
end

local function applyPick(target)
    local from, what = pick.from, pick.what
    if not target or target == from then return end
    if what == "attach" then
        if not E.Attach(from.key, target.key) then say("those two cannot be attached that way round.") end
    else
        local size
        if target[what] then size = select(2, try(target[what].get)) end
        if not size then
            local _, _, hw, hh = box(target)
            size = hw and (what == "width" and hw * 2 or hh * 2)
        end
        if size and from[what] then try(from[what].set, size) end
        follow(from.key, { [from.key] = true })
    end
    pick = nil
    redraw()
end

local function select_(entry)
    if pick and entry then return applyPick(entry) end
    if ui then ui.unfocus() end -- a number half typed belongs to the block that was
    if entry ~= selected and ui then ui.drop() end
    pick = nil
    selected = entry
    redraw()
end

local function startPick(what)
    if pick then
        pick = nil
    elseif selected and not inCombat() then
        if what == "attach" and anchors()[selected.key] then
            E.Detach(selected.key)
        elseif (what == "attach" and not selected.noAttach) or (what ~= "attach" and selected[what]) then
            pick = { what = what, from = selected }
        end
    end
    redraw()
end

---------------------------------------------------------------------------
-- Moving
---------------------------------------------------------------------------
local function snapLines(moving)
    local w, h = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local xs, ys = { 0, -w, w }, { 0, -h, h }
    for _, entry in ipairs(visible()) do
        if entry ~= moving then
            local x, y, hw, hh = box(entry)
            xs[#xs + 1], xs[#xs + 2], xs[#xs + 3] = x - hw, x, x + hw
            ys[#ys + 1], ys[#ys + 2], ys[#ys + 3] = y - hh, y, y + hh
        end
    end
    if mode == "own" and option("grid") then
        for n = GRID, w, GRID do xs[#xs + 1], xs[#xs + 2] = n, -n end
        for n = GRID, h, GRID do ys[#ys + 1], ys[#ys + 2] = n, -n end
    end
    return xs, ys
end

local function move(entry, x, y, snapping)
    if inCombat() then return end
    local lineX, lineY
    if snapping then
        local _, _, hw, hh = box(entry)
        if hw then
            local xs, ys = snapLines(entry)
            x, lineX = E.Snap(x, hw, xs)
            y, lineY = E.Snap(y, hh, ys)
        end
    end
    local w, h = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    x, y = math.max(-w, math.min(w, x)), math.max(-h, math.min(h, y))
    if not try(entry.save, round(x), round(y)) then return end
    reattach(entry)
    follow(entry.key, { [entry.key] = true })
    for _, other in ipairs(entries) do
        if other ~= entry and other.handle and other.handle:IsShown() then place(other) end
    end
    place(entry)
    guides(lineX, lineY)
    readout()
end

local function nudge(dx, dy)
    if not (selected and selected.handle and selected.handle:IsShown()) then return false end
    local x, y = box(selected)
    if not x then return false end
    move(selected, x + dx, y + dy, false)
    return true
end

local function stopDrag(handle)
    handle:SetScript("OnUpdate", nil)
    guides()
end

local function cursor()
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    local ux, uy = UIParent:GetCenter()
    return x / scale - ux, y / scale - uy
end

-- the corner dragged: the opposite (lower left) one stays where it is
local function makeGrip(entry, h)
    if not (entry.grip and entry.width and entry.height) then return end
    local grip = CreateFrame("Button", nil, h)
    grip:SetSize(16, 16)
    grip:SetPoint("TOPRIGHT")
    grip:RegisterForDrag("LeftButton")
    local mark = grip:CreateTexture(nil, "OVERLAY")
    mark:SetAllPoints()
    fill(mark, "accent", 1)
    grip:SetScript("OnMouseDown", function() select_(entry) end)
    grip:SetScript("OnDragStart", function()
        if inCombat() or pick then return end
        local x, y, hw, hh = box(entry)
        if not x then return end
        local left, bottom = x - hw, y - hh
        local mx, my = cursor()
        local dx, dy = x + hw - mx, y + hh - my
        grip:SetScript("OnUpdate", function()
            if inCombat() then return stopDrag(grip) end
            local cx, cy = cursor()
            try(entry.width.set, cx + dx - left)
            try(entry.height.set, cy + dy - bottom)
            local _, _, nw, nh = box(entry)
            if nw then move(entry, left + nw, bottom + nh, false) end
        end)
    end)
    grip:SetScript("OnDragStop", stopDrag)
    grip:SetScript("OnHide", stopDrag)
end

local function makeHandle(entry)
    if entry.handle then return end
    -- a child of UIParent over the block: a hidden block (no target) still has something to drag
    local h = CreateFrame("Button", nil, UIParent)
    h:SetFrameStrata("DIALOG")
    h:EnableMouse(true)
    h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    h:RegisterForDrag("LeftButton")
    h.shade = h:CreateTexture(nil, "BACKGROUND")
    h.shade:SetAllPoints()
    h.edges = edges(h)
    h.text = label(h, 11)
    h.text:SetPoint("CENTER")
    h.text:SetText(entry.label)
    h:SetScript("OnMouseDown", function(_, button)
        if button ~= "RightButton" then select_(entry) end
    end)
    h:SetScript("OnClick", function(_, button)
        if button == "RightButton" and entry.settings then
            E.Dismiss() -- not Close: that brings the handles back over the settings under the game's editor
            entry.settings()
        end
    end)
    h:EnableMouseWheel(true)
    h:SetScript("OnMouseWheel", function(_, delta)
        if pick or not scalable(entry) then return end
        select_(entry)
        rescale(entry, delta > 0 and 1 or -1)
    end)
    h:SetScript("OnDragStart", function()
        if inCombat() or pick or selected ~= entry then return end
        local x, y = box(entry)
        if not x then return end
        local mx, my = cursor()
        local dx, dy = x - mx, y - my
        h:SetScript("OnUpdate", function()
            if inCombat() then return stopDrag(h) end
            local cx, cy = cursor()
            move(entry, cx + dx, cy + dy, option("snap") and not IsShiftKeyDown())
        end)
    end)
    h:SetScript("OnDragStop", stopDrag)
    h:SetScript("OnHide", stopDrag)
    makeGrip(entry, h)
    entry.handle = h
end

---------------------------------------------------------------------------
-- Our own screen: the dark sheet, the grid and the bar with the buttons
---------------------------------------------------------------------------
local function groups()
    local out, seen = {}, {}
    for _, entry in ipairs(entries) do
        if not seen[entry.group] then
            seen[entry.group] = true
            out[#out + 1] = entry.group
        end
    end
    return out
end

-- the bar is small; the rest opens on request (and always with a controller, whose buttons are marked on it)
local function layout()
    local pad = MonraGamepad and MonraGamepad.IsGamepadStyle() or false
    local open = pad or db().more == true
    local row = (scalable(selected) and 34 or 0) + (actionsOf(selected) and 34 or 0)
    ui.extra:SetShown(open)
    ui.extra:ClearAllPoints()
    ui.extra:SetPoint("TOPLEFT", 0, -62 - row)
    ui.extra:SetPoint("BOTTOMRIGHT")
    ui.bar:SetHeight((open and 154 or 66) + row)
    ui.more.text:SetText(open and "Less" or "More")
    ui.more:SetShown(not pad)
end

local function paintButtons()
    layout()
    ui.grid.text:SetText(option("grid") and "Grid: on" or "Grid: off")
    ui.snap.text:SetText(option("snap") and "Snap: on" or "Snap: off")
    ui.filter.text:SetText("Show: " .. (filter or "all"))
    local pad = MonraGamepad and MonraGamepad.IsGamepadStyle() or false
    local mark = MonraGamepad and MonraGamepad.MarkButton
    if mark then
        local at = { point = "LEFT", x = 14, y = 0, size = 24 }
        mark(ui.save, pad and "PAD1" or nil, at)
        mark(ui.cancel, pad and "PAD2" or nil, at)
        mark(ui.reset, pad and "PAD3" or nil, at)
        mark(ui.filter, pad and "PAD4" or nil, at)
        mark(ui.grid, pad and "PADLTRIGGER" or nil, at)
    end
    if pad then
        local g = MonraGamepad.ButtonGlyph
        ui.padHint = ("%s %s choose a block    D-pad or left stick move it    hold %s for bigger steps"):format(
            (g("PADLSHOULDER", 18)), (g("PADRSHOULDER", 18)), (g("PADRTRIGGER", 18)))
        ui.hint:SetText(ui.padHint)
    else
        ui.hint:SetText("Arrows move by 1, with Shift by 10. Shift + drag: no snapping. Right click: settings.")
    end
    for _, line in ipairs(ui.lines) do line:SetShown(option("grid") and line:GetNumPoints() > 0) end
end

local function drawGrid()
    local w, h = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local used = 0
    local function line(vertical, offset)
        used = used + 1
        local t = ui.lines[used] or ui.sheet:CreateTexture(nil, "BORDER")
        ui.lines[used] = t
        fill(t, offset == 0 and "accent" or "border", offset == 0 and 0.6 or 0.25)
        t:ClearAllPoints()
        t:SetSize(vertical and 1 or w * 2, vertical and h * 2 or 1)
        t:SetPoint("CENTER", ui.sheet, "CENTER", vertical and offset or 0, vertical and 0 or offset)
    end
    line(true, 0)
    line(false, 0)
    for n = GRID, w, GRID do line(true, n) line(true, -n) end
    for n = GRID, h, GRID do line(false, n) line(false, -n) end
    for i = #ui.lines, used + 1, -1 do
        ui.lines[i]:Hide()
        ui.lines[i]:ClearAllPoints()
    end
end

-- X or Y of the chosen block: type a number, Enter puts the block there
local function coordinate(parent, name, other)
    local field = CreateFrame("EditBox", nil, parent)
    field.monraField = true -- the pad keyboard may fill it
    field.monraEnterCommits = true
    field:SetSize(58, 24)
    field:SetAutoFocus(false)
    field:SetFont(STANDARD_TEXT_FONT, 12, "")
    field:SetJustifyH("CENTER")
    field:SetMaxLetters(6)
    Theme.Text(field, STYLE.text)
    rect(field, "BACKGROUND", "panel"):SetAllPoints()
    for _, edge in ipairs(edges(field)) do fill(edge, "border", 1) end
    local tag = label(field, 12, "dim")
    tag:SetPoint("RIGHT", field, "LEFT", -5, 0)
    tag:SetText(name)
    field:SetScript("OnEnterPressed", function(self)
        local value = tonumber(self:GetText())
        self:ClearFocus()
        if value and selected and selected.handle and selected.handle:IsShown() then
            local x, y = box(selected)
            if x then move(selected, other == 2 and value or x, other == 1 and value or y, false) end
        end
        readout()
    end)
    field:SetScript("OnTabPressed", function() ui.fields[other]:SetFocus() end)
    field:SetScript("OnEscapePressed", function(self) self:ClearFocus() readout() end)
    field:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    return field
end

local function button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 28)
    b.back = rect(b, "BACKGROUND", "panel")
    b.back:SetAllPoints()
    for _, edge in ipairs(edges(b)) do fill(edge, "border", 1) end
    b.text = label(b, 12)
    b.text:SetPoint("CENTER", 6, 0)
    b.text:SetText(text)
    b:SetScript("OnEnter", function() fill(b.back, "panelHi") end)
    b:SetScript("OnLeave", function() fill(b.back, "panel") end)
    b:SetScript("OnClick", onClick)
    return b
end

local function cycle(step)
    local list = visible()
    if pick then
        for i = #list, 1, -1 do
            if list[i] == pick.from then table.remove(list, i) end
        end
        local at
        for i, entry in ipairs(list) do
            if entry == pick.over then at = i end
        end
        if #list == 0 then return end
        pick.over = list[at and (at - 1 + step) % #list + 1 or (step > 0 and 1 or #list)]
        return redraw()
    end
    if #list == 0 then return end
    local at
    for i, entry in ipairs(list) do
        if entry == selected then at = i end
    end
    at = at and (at - 1 + step) % #list + 1 or (step > 0 and 1 or #list)
    select_(list[at])
end

local function resetSelected()
    if not selected or inCombat() then return end
    pick = nil
    E.Detach(selected.key)
    try(selected.save, nil)
    follow(selected.key, { [selected.key] = true })
    redraw()
end

local function nextFilter()
    local list = groups()
    local at = 0
    for i, group in ipairs(list) do
        if group == filter then at = i end
    end
    filter = list[at + 1]
    pick = nil
    ui.drop()
    if selected and not available(selected) then selected = nil end
    paintButtons()
    redraw()
end

local function enable(b, yes)
    b.off = not yes
    b:SetAlpha(yes and 1 or 0.4)
end

paintActions = function()
    if not (ui and ui.attach) then return end
    ui.attach.text:SetText(pick and pick.what == "attach" and "Cancel attach"
        or selected and anchors()[selected.key] and "Detach" or "Attach to...")
    enable(ui.attach, selected ~= nil and not selected.noAttach)
    enable(ui.width, selected ~= nil and selected.width ~= nil)
    enable(ui.height, selected ~= nil and selected.height ~= nil)
    local sizable = resizable(selected)
    if not (sizable or scalable(selected)) then resizing = false end
    ui.shorter:SetShown(sizable)
    ui.longer:SetShown(sizable)
    local pad = MonraGamepad and MonraGamepad.IsGamepadStyle() or false
    if MonraGamepad and MonraGamepad.MarkButton then
        local at = { point = "LEFT", x = 14, y = 0, size = 24 }
        MonraGamepad.MarkButton(ui.attach, pad and "PADFORWARD" or nil, at)
        MonraGamepad.MarkButton(ui.width, pad and "PADLSTICK" or nil, at)
        MonraGamepad.MarkButton(ui.height, pad and "PADRSTICK" or nil, at)
        -- one button turns the D-pad's left and right into shorter and longer
        MonraGamepad.MarkButton(ui.shorter, pad and sizable and "PADBACK" or nil, at)
        MonraGamepad.MarkButton(ui.smaller, pad and not sizable and "PADBACK" or nil, at)
        ui.smaller.text:SetText(resizing and "Down -" or "Smaller")
        ui.bigger.text:SetText(resizing and "Up +" or "Bigger")
        ui.shorter.text:SetText(resizing and "< Short" or "Shorter")
        ui.longer.text:SetText(resizing and "Long >" or "Longer")
        if pad and ui.padHint then
            ui.hint:SetText(resizing and tall(selected) and "D-pad left / right: width    D-pad up / down: height"
                or ui.padHint)
        end
    end
end

-- one step narrower (-1) or wider (1), for blocks whose width has a step
local function resize(dir)
    if not resizable(selected) or inCombat() then return end
    local width = selected.width
    local ok, now = try(width.get)
    if ok and now then
        try(width.set, now + dir * width.step)
        E.Follow(selected.key) -- what hangs on this block moves with its edge
    end
    redraw()
end

local function toggle(name)
    db()[name] = not option(name)
    paintButtons()
end

local STEPS = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 },
    PADDUP = { 0, 1 }, PADDDOWN = { 0, -1 }, PADDLEFT = { -1, 0 }, PADDRIGHT = { 1, 0 } }
local REPEAT_AFTER, REPEAT_EVERY = 0.35, 0.04
local STICK_SPEED, DEAD = 500, 0.2 -- UI units a second at full tilt

local bigStep, held, wait, stickX, stickY = false, nil, 0, 0, 0
local driftX, driftY = 0, 0

local function stopHeld()
    held, stickX, stickY, bigStep = nil, 0, 0, false
    driftX, driftY = 0, 0
end

local function step(name, big)
    local d = STEPS[name]
    local n = big and 10 or 1
    return nudge(d[1] * n, d[2] * n)
end

local function heighten(dir)
    if inCombat() then return end
    local height = selected.height
    local ok, now = try(height.get)
    if ok and now then try(height.set, now + dir * height.step) end
    redraw()
end

-- true: the press was ours
local function padButton(name)
    if name == "PADBACK" and (resizable(selected) or scalable(selected)) and not pick then
        resizing = not resizing
        paintActions()
    elseif resizing and scalable(selected) and (name == "PADDUP" or name == "PADDDOWN") and not pick then
        rescale(selected, name == "PADDUP" and 1 or -1)
    elseif resizing and resizable(selected) and (name == "PADDLEFT" or name == "PADDRIGHT") and not pick then
        resize(name == "PADDLEFT" and -1 or 1)
    elseif resizing and tall(selected) and not scalable(selected) and (name == "PADDUP" or name == "PADDDOWN")
        and not pick then
        heighten(name == "PADDUP" and 1 or -1)
    elseif STEPS[name] then
        if pick then cycle((name == "PADDUP" or name == "PADDLEFT") and -1 or 1) return true end
        if not step(name, bigStep) then return false end
        held, wait = name, REPEAT_AFTER
    elseif name == "PADLSHOULDER" then cycle(-1)
    elseif name == "PADRSHOULDER" then cycle(1)
    elseif name == "PADRTRIGGER" then bigStep = true
    elseif name == "PADFORWARD" then startPick("attach")
    elseif name == "PADLSTICK" then startPick("width")
    elseif name == "PADRSTICK" then startPick("height")
    elseif name == "PAD1" then
        if pick then applyPick(pick.over) else E.Close() end
    elseif name == "PAD2" then
        if pick then startPick() else E.Cancel() end
    elseif name == "PAD3" then resetSelected()
    elseif name == "PAD4" then nextFilter()
    elseif name == "PADLTRIGGER" then toggle("grid")
    else return false end
    return true
end

-- the chosen block's own button for this key
local function actionFor(name)
    if pick or IsControlKeyDown() then return nil end
    for _, action in ipairs(actionsOf(selected) or {}) do
        if action.key == name then return action end
    end
end

local function keyboard(name)
    if name == "ESCAPE" then
        if pick then startPick() else E.Close() end
    elseif name == "ENTER" and pick then applyPick(pick.over)
    elseif STEPS[name] then
        if not step(name, IsShiftKeyDown()) then return false end
    elseif actionFor(name) then act(actionFor(name))
    elseif (name == "MINUS" or name == "EQUALS") and scalable(selected)
        and (IsControlKeyDown and IsControlKeyDown() or not resizable(selected)) then
        rescale(selected, name == "MINUS" and -1 or 1)
    elseif (name == "MINUS" or name == "EQUALS") and resizable(selected) then resize(name == "MINUS" and -1 or 1)
    elseif name == "TAB" then cycle(IsShiftKeyDown() and -1 or 1)
    else return false end
    return true
end

local function propagate(frame, yes)
    if frame.SetPropagateKeyboardInput and not inCombat() then frame:SetPropagateKeyboardInput(yes) end
end

local function onUpdate(_, elapsed)
    if held then
        wait = wait - elapsed
        if wait <= 0 then
            wait = REPEAT_EVERY
            step(held, bigStep)
        end
    end
    if (stickX ~= 0 or stickY ~= 0) and not pick then
        -- whole units are saved: what is left over waits for the next frame
        driftX, driftY = driftX + stickX * STICK_SPEED * elapsed, driftY + stickY * STICK_SPEED * elapsed
        local dx, dy = round(driftX), round(driftY)
        if dx ~= 0 or dy ~= 0 then
            driftX, driftY = driftX - dx, driftY - dy
            nudge(dx, dy)
        end
    end
end

local function listen()
    local pad = MonraGamepad and MonraGamepad.IsGamepadStyle() or false
    ui.bar:EnableKeyboard(true)
    if ui.bar.EnableGamePadButton then ui.bar:EnableGamePadButton(pad) end
    if ui.bar.EnableGamePadStick then ui.bar:EnableGamePadStick(pad) end
end

local function build()
    if ui then return end
    ui = { lines = {}, drop = function() held, driftX, driftY = nil, 0, 0 end }

    local sheet = CreateFrame("Frame", "MonraEditModeSheet", UIParent)
    ui.sheet = sheet
    sheet:SetAllPoints(UIParent)
    sheet:SetFrameStrata("HIGH")
    sheet:EnableMouse(true) -- nothing of the game under the sheet is clicked by accident
    sheet:Hide()
    local shade = sheet:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.55)
    sheet:SetScript("OnMouseDown", function() select_(nil) end)

    local function guide(vertical)
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetFrameStrata("FULLSCREEN")
        holder:SetSize(1, 1)
        local t = holder:CreateTexture(nil, "OVERLAY")
        t:SetTexture(WHITE)
        t:SetVertexColor(0.2, 0.9, 1, 0.9)
        t:SetPoint("CENTER")
        t:SetSize(vertical and 1 or 4000, vertical and 4000 or 1)
        holder:Hide()
        return holder
    end
    ui.vertical, ui.horizontal = guide(true), guide(false)

    local bar = CreateFrame("Frame", "MonraEditModeBar", sheet)
    ui.bar = bar
    bar:SetFrameStrata("TOOLTIP") -- above what a block shows as its preview, and first to hear the pad and keys
    bar:SetSize(540, 66)
    bar:SetPoint("TOP", UIParent, "TOP", 0, -12)
    bar:EnableMouse(true)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", bar.StopMovingOrSizing)
    rect(bar, "BACKGROUND", "bg"):SetAllPoints()
    for _, edge in ipairs(edges(bar)) do fill(edge, "trim", 1) end
    ui.where = label(bar, 12, "heading")
    ui.where:SetPoint("TOP", 0, -9)

    ui.fields = { coordinate(bar, "X", 2), coordinate(bar, "Y", 1) }
    ui.fields[1]:SetPoint("TOPLEFT", 30, -30)
    ui.fields[2]:SetPoint("LEFT", ui.fields[1], "RIGHT", 28, 0)
    ui.unfocus = function()
        for _, field in ipairs(ui.fields) do field:ClearFocus() end
    end

    ui.save = button(bar, "Save", 90, function() E.Close() end)
    ui.cancel = button(bar, "Cancel", 90, function() E.Cancel() end)
    ui.more = button(bar, "More", 70, function()
        db().more = not db().more
        paintButtons()
    end)
    ui.save:SetPoint("TOPRIGHT", -12, -28)
    ui.cancel:SetPoint("RIGHT", ui.save, "LEFT", -8, 0)
    ui.more:SetPoint("RIGHT", ui.cancel, "LEFT", -8, 0)

    local extra = CreateFrame("Frame", nil, bar)
    ui.extra = extra
    extra:SetPoint("TOPLEFT", 0, -62)
    extra:SetPoint("BOTTOMRIGHT")
    ui.filter = button(extra, "Show: all", 190, nextFilter)
    ui.grid = button(extra, "Grid", 90, function() toggle("grid") end)
    ui.snap = button(extra, "Snap", 90, function() toggle("snap") end)
    ui.reset = button(extra, "Reset block", 120, resetSelected)
    ui.filter:SetPoint("TOPLEFT", 13, 0)
    ui.grid:SetPoint("LEFT", ui.filter, "RIGHT", 8, 0)
    ui.snap:SetPoint("LEFT", ui.grid, "RIGHT", 8, 0)
    ui.reset:SetPoint("LEFT", ui.snap, "RIGHT", 8, 0)
    ui.attach = button(extra, "Attach to...", 106, function(self) if not self.off then startPick("attach") end end)
    ui.width = button(extra, "Same width as...", 126, function(self) if not self.off then startPick("width") end end)
    ui.height = button(extra, "Same height as...", 126, function(self) if not self.off then startPick("height") end end)
    ui.width:SetPoint("TOP", 0, -34)
    ui.attach:SetPoint("RIGHT", ui.width, "LEFT", -6, 0)
    ui.height:SetPoint("LEFT", ui.width, "RIGHT", 6, 0)
    ui.shorter = button(extra, "Shorter", 76, function() resize(-1) end)
    ui.longer = button(extra, "Longer", 76, function() resize(1) end)
    ui.shorter:SetPoint("RIGHT", ui.attach, "LEFT", -6, 0)
    ui.longer:SetPoint("LEFT", ui.height, "RIGHT", 6, 0)
    ui.shorter:Hide()
    ui.longer:Hide()
    ui.hint = label(extra, 10, "dim")
    ui.hint:SetPoint("BOTTOM", 0, 8)

    -- the chosen block's size, under X and Y; only for a block that can be scaled
    ui.smaller = button(bar, "Smaller", 100, function() rescale(selected, -1) end)
    ui.bigger = button(bar, "Bigger", 100, function() rescale(selected, 1) end)
    ui.size = label(bar, 12)
    ui.size:SetPoint("TOP", 0, -69)
    ui.smaller:SetPoint("TOP", -110, -61)
    ui.bigger:SetPoint("TOP", 110, -61)
    ui.sizeRow = function()
        layout()
        local ok, now
        if scalable(selected) then ok, now = try(selected.scale.get) end
        ui.smaller:SetShown(scalable(selected))
        ui.bigger:SetShown(scalable(selected))
        ui.size:SetShown(scalable(selected))
        if ok and now then ui.size:SetText(("Size %d%%"):format(round(now * 100))) end
    end

    -- the chosen block's own buttons, under X and Y (below its size buttons where it has both)
    ui.actions = {}
    ui.actionRow = function()
        local list = actionsOf(selected) or {}
        local top = scalable(selected) and -95 or -61
        -- (with a controller there is no keyboard key to name)
        local keys = not (MonraGamepad and MonraGamepad.IsGamepadStyle())
        for i = 1, math.max(#list, #ui.actions) do
            local b, action = ui.actions[i], list[i]
            if action and not b then
                b = button(bar, "", 150, function(self) act(self.action) end)
                ui.actions[i] = b
            end
            b.action = action
            b:SetShown(action ~= nil)
            if action then
                local ok, on = try(action.get)
                b.text:SetText(action.text .. (ok and on and ": on" or ": off")
                    .. (keys and action.key and " (" .. action.key .. ")" or ""))
                b:SetWidth(170)
                b:ClearAllPoints()
                b:SetPoint("TOP", (i - (#list + 1) / 2) * 178, top)
            end
        end
    end

    bar:SetScript("OnKeyDown", function(self, name) propagate(self, not keyboard(name)) end)
    bar:SetScript("OnGamePadButtonDown", function(self, name) propagate(self, not padButton(name)) end)
    bar:SetScript("OnGamePadButtonUp", function(self, name)
        if name == held then held = nil end
        if name == "PADRTRIGGER" then bigStep = false end
        propagate(self, true)
    end)
    bar:SetScript("OnGamePadStick", function(self, stick, x, y)
        -- kept even with nothing to move, so letting go of the stick is heard
        if stick == "Left" then
            stickX, stickY = math.abs(x) > DEAD and x or 0, math.abs(y) > DEAD and y or 0
        end
        local ours = stick == "Left" and selected ~= nil
        propagate(self, not ours)
    end)
    bar:SetScript("OnUpdate", onUpdate)
    bar:SetScript("OnHide", stopHeld)
    if MonraGamepad and MonraGamepad.OnStyleChanged then
        MonraGamepad.OnStyleChanged(function()
            if mode ~= "own" or inCombat() then return end
            stopHeld()
            listen()
            paintButtons()
            paintActions()
        end)
    end
end

---------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------
local function tell(open)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, open)
        if not ok and geterrorhandler then geterrorhandler()(err) end
    end
end

local function take(entry)
    local was = {}
    for _, side in ipairs({ "scale", "width", "height" }) do
        if entry[side] then was[side] = select(2, try(entry[side].get)) end
    end
    was.actions = {}
    for i, action in ipairs(entry.actions or {}) do was.actions[i] = select(2, try(action.get)) end
    local ok, x, y = try(entry.snapshot or entry.load)
    -- (known: a place that could not be read is not put back, as nil would mean the default one)
    was.known = ok
    if entry.snapshot then was.own = x else was.x, was.y = x, y end
    snapshot[entry] = was
end

local function takeSnapshot()
    snapshot, anchorSnapshot = {}, {}
    for _, entry in ipairs(entries) do take(entry) end
    for key, a in pairs(anchors()) do
        anchorSnapshot[key] = { to = a.to, side = a.side, gap = a.gap, along = a.along, saved = a.saved }
    end
end

local function preview(entry, on)
    if not entry.preview then return end
    local ok, err = pcall(entry.preview, on)
    if not ok and geterrorhandler then geterrorhandler()(err) end
end

local function enter(how)
    if #entries == 0 then return say("nothing to move yet.") end
    build()
    local was = mode
    mode = how
    selected, filter, pick = nil, nil, nil
    takeSnapshot()
    for _, entry in ipairs(entries) do
        makeHandle(entry)
        if not was then preview(entry, true) end
    end
    if how == "own" then
        drawGrid()
        paintButtons()
        ui.sheet:Show()
        listen()
    else
        ui.sheet:Hide()
    end
    redraw()
    if not was then tell(true) end
end

local function leave()
    ui.unfocus()
    mode, selected, pick = nil, nil, nil
    for _, entry in ipairs(entries) do preview(entry, false) end
    ui.sheet:Hide()
    guides()
    redraw()
    tell(false)
end

function E.Open()
    if mode == "own" then return end
    if inCombat() then return say("edit mode is not available in combat.") end
    enter("own")
end

-- the game's editor still open behind: its handles come back
local function backToGame()
    local manager = EditModeManagerFrame
    if not mode and manager and manager.IsShown and manager:IsShown() and not inCombat() and #entries > 0 then
        enter("game")
    end
end

function E.Dismiss()
    if mode then leave() end
end

function E.Close()
    if not mode then return end
    leave()
    backToGame()
end

local function restoreSize(entry, was)
    -- first the block's own buttons: a turned one has its width and height the other way round
    for i, action in ipairs(entry.actions or {}) do
        if was.actions[i] ~= nil and action.get() ~= was.actions[i] then action.set(was.actions[i]) end
    end
    for _, side in ipairs({ "scale", "width", "height" }) do
        if was[side] and entry[side] and entry[side].get() ~= was[side] then entry[side].set(was[side]) end
    end
end

local function restorePlace(entry, was)
    if not was.known then return end
    if entry.restore and entry.snapshot then
        if words(entry.snapshot()) ~= words(was.own) then entry.restore(was.own) end
    elseif not entry.snapshot then
        local x, y = entry.load()
        if x ~= was.x or y ~= was.y then entry.save(was.x, was.y) end
    end
end

-- everything back where it was when the screen was opened
function E.Cancel()
    if not mode then return end
    if not inCombat() then
        E.restoring = true
        -- each on its own: one that fails must not keep the others from going back, or the screen open.
        -- (over a copy: putting a block back can register it anew)
        local all = {}
        for entry, was in pairs(snapshot) do all[entry] = was end
        for entry, was in pairs(all) do try(restoreSize, entry, was) end
        for entry, was in pairs(all) do try(restorePlace, entry, was) end
        local now = anchors()
        for key in pairs(now) do now[key] = nil end
        for key, a in pairs(anchorSnapshot) do now[key] = a end
        E.restoring = nil
    end
    leave()
    backToGame()
end

function E.Toggle()
    if mode == "own" then E.Close() else E.Open() end
end

-- whether our own screen is up
function E.IsOpen()
    return mode == "own"
end

-- after a block was built, resized or switched on or off
function E.Refresh()
    if not mode then return end
    for _, entry in ipairs(entries) do
        makeHandle(entry)
        if not snapshot[entry] then
            take(entry)
            preview(entry, true)
        end
    end
    redraw()
end

function E.Register(spec)
    assert(spec and spec.key and spec.frame and spec.load and spec.save, "MonraEditMode.Register: key, frame, load, save")
    spec.group = spec.group or "Monra"
    spec.label = spec.label or spec.key
    local old = byKey[spec.key]
    if old then
        if old.handle then old.handle:Hide() end
        for i, entry in ipairs(entries) do
            if entry == old then entries[i] = spec end
        end
    else
        entries[#entries + 1] = spec
    end
    byKey[spec.key] = spec
    watchSize(spec)
    -- registered anew while the screen is open: Cancel still brings back what was there when it opened
    local was = old and old ~= spec and mode and snapshot[old]
    if was then
        snapshot[old] = nil
        if selected == old then selected = spec end
        if pick and (pick.from == old or pick.over == old) then pick = nil end
    end
    E.Refresh()
    if was and (old.snapshot ~= nil) == (spec.snapshot ~= nil) then snapshot[spec] = was end
    return spec
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = v end
    return out
end

function E.RegisterPoint(spec)
    assert(spec and spec.frame and spec.get and spec.put and spec.set and spec.place,
        "MonraEditMode.RegisterPoint: frame, get, put, set, place")
    local frame, anchor = spec.frame, spec.anchor or "CENTER"
    local fx = anchor:find("LEFT") and -1 or anchor:find("RIGHT") and 1 or 0
    local fy = anchor:find("BOTTOM") and -1 or anchor:find("TOP") and 1 or 0
    spec.load = function() end -- (Cancel goes through snapshot / restore)
    spec.save = function(x, y)
        if x then
            local k = frame:GetScale() or 1
            local w, h = (frame:GetWidth() or 0) * k, (frame:GetHeight() or 0) * k
            spec.set(anchor, (x + fx * (w - UIParent:GetWidth()) / 2) / k,
                (y + fy * (h - UIParent:GetHeight()) / 2) / k)
        else
            spec.put(nil)
        end
        spec.place()
    end
    spec.snapshot = function() return copy(spec.get()) end
    spec.restore = function(was)
        spec.put(copy(was))
        spec.place()
    end
    return E.Register(spec)
end

function E.OnToggle(fn)
    listeners[#listeners + 1] = fn
end

---------------------------------------------------------------------------
-- The game: a fight closes the edit mode; its own Edit Mode shows our blocks too
---------------------------------------------------------------------------
-- Only the game's window being shown and hidden is watched; nothing of it is called or changed, so nothing of it is
-- tainted.
local function hookGame()
    local manager = EditModeManagerFrame
    if E.hooked or not (manager and manager.HookScript) then return end
    E.hooked = true
    manager:HookScript("OnShow", function()
        if not inCombat() and #entries > 0 then enter("game") end
    end)
    manager:HookScript("OnHide", function()
        if mode == "game" then leave() end
    end)
end

local events = E.events or CreateFrame("Frame")
E.events = events
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
local function watchScale()
    if MonraScale and MonraScale.OnChanged and not E.scaleWatched then
        E.scaleWatched = true
        MonraScale.OnChanged(function() C_Timer.After(0.25, function() followAll() end) end)
    end
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        hookGame()
        watchScale()
        -- a little later: every addon has registered and placed its blocks
        C_Timer.After(1, function() followAll() end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if E.unfollowed then
            E.unfollowed = nil
            followAll()
        end
        backToGame()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if mode then leave() end
    else
        watchScale()
        -- a frame later: the addons put their blocks back first
        C_Timer.After(0.25, function()
            followAll()
            if not mode then return end
            if mode == "own" then drawGrid() paintButtons() end
            redraw()
        end)
    end
end)
