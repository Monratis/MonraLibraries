-- Lights the buttons that do something for what is in front of the player right now: an interrupt while the target
-- casts, a purge while it has a buff to take away, a dispel while an ally has something to cleanse.
-- The game may hide in a fight whether a cast can be interrupted or what kind a debuff is. Neither is read: both go
-- straight into how visible the light is.
--
--   MonraActionGlow.Register(key, source)   buttons of an addon to watch. source.buttons() returns a list of frames;
--                                           source.on() says whether to light them (left out: always);
--                                           source.spell(button) names the spell on a button (left out: the button's
--                                           "action" attribute, as action bar buttons have it)
--   MonraActionGlow.Unregister(key)
--   MonraActionGlow.Update()                now, instead of at the next tick
--   MonraActionGlow.Sample(frame, kind)     a light as it looks, for a picture in the settings. kind: "interrupt",
--                                           "stun", "purge", "cleanse", "free"; nil takes it away
local G = MonraActionGlow or {}
MonraActionGlow = G

local EVERY = 0.15
local LAYERS = 6 -- auras looked at for one button

-- the game's numbers for what a debuff or buff can be removed as
local MAGIC, CURSE, DISEASE, POISON, ENRAGE = 1, 2, 3, 4, 9

-- The abilities of the classes, by their first rank: every rank has the same name.
local ABILITIES = {
    -- interrupts
    { 1766, interrupt = true, melee = true }, { 6552, interrupt = true, melee = true },
    { 72, interrupt = true, melee = true }, { 2139, interrupt = true },
    { 8042, interrupt = true }, { 15487, interrupt = true }, { 16979, interrupt = true },
    -- stuns: stop a cast too, on whatever can be stunned
    { 853, stun = true }, { 5211, stun = true, melee = true }, { 12809, stun = true, melee = true },
    { 408, stun = true, melee = true }, { 1776, stun = true, melee = true },
    -- War Stomp goes off around the player: it has no range to a target of its own
    { 20549, stun = true, around = true },
    -- off an enemy
    { 370, purge = { MAGIC } }, { 19801, purge = { ENRAGE } },
    -- off an ally (Dispel Magic works both ways)
    { 527, purge = { MAGIC }, cleanse = { MAGIC } },
    { 4987, cleanse = { MAGIC, DISEASE, POISON } }, { 1152, cleanse = { DISEASE, POISON } },
    { 528, cleanse = { DISEASE } }, { 552, cleanse = { DISEASE } }, { 2870, cleanse = { DISEASE } },
    { 475, cleanse = { CURSE } }, { 2782, cleanse = { CURSE } },
    { 8946, cleanse = { POISON } }, { 2893, cleanse = { POISON } }, { 526, cleanse = { POISON } },
    -- out of what holds the player
    { 18499, free = { FEAR = true, FEAR_MECHANIC = true } },
    { 7744, free = { FEAR = true, FEAR_MECHANIC = true, CHARM = true, SLEEP = true } },
    { 20589, free = { ROOT = true } },
}

local COLOURS = {
    interrupt = { 1, 0.95, 0.35 }, stun = { 1, 0.55, 0.10 }, purge = { 0.55, 0.60, 1 }, cleanse = { 0.25, 1, 0.45 },
    free = { 1, 0.82, 0.20 },
}

local function secret(value)
    return issecretvalue ~= nil and issecretvalue(value) or false
end

local function known(value)
    return not secret(value) and value or nil
end

local byName
local function abilities()
    if byName then return byName end
    local found, any = {}, false
    for _, ability in ipairs(ABILITIES) do
        local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(ability[1])
        if not secret(name) and name then found[name], any = ability, true end
    end
    -- spell names can arrive late: nothing is kept until there is one
    if any then byName = found end
    return found
end

-- a curve that answers "visible" for the kinds an ability removes and "not" for every other one
local curves = {}
local function curve(kinds, colour)
    if curves[kinds] then return curves[kinds] end
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve) then return nil end
    local made = C_CurveUtil.CreateColorCurve()
    if Enum.LuaCurveType then made:SetType(Enum.LuaCurveType.Step) end
    local wanted = {}
    for _, kind in ipairs(kinds) do wanted[kind] = true end
    for kind = 0, 11 do
        made:AddPoint(kind, CreateColor(colour[1], colour[2], colour[3], wanted[kind] and 1 or 0))
    end
    curves[kinds] = made
    return made
end

---------------------------------------------------------------------------
-- The light on one button: a few rims lying on each other, one for each thing that may call for it
---------------------------------------------------------------------------
local lights = setmetatable({}, { __mode = "k" }) -- button -> light (nothing is written on another addon's button)

local function rim(light, i)
    local layer = light.layers[i]
    if layer then return layer end
    layer = CreateFrame("Frame", nil, light)
    layer:SetAllPoints()
    -- a second region for a second answer the game may keep secret (cannot be interrupted): the two alphas multiply
    layer.inner = CreateFrame("Frame", nil, layer)
    layer.inner:SetAllPoints()
    layer.edges = {}
    for n, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
        { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = layer.inner:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(1, 1, 1, 1)
        edge:SetPoint(side[1])
        edge:SetPoint(side[2])
        if n <= 2 then edge:SetHeight(3) else edge:SetWidth(3) end
        layer.edges[n] = edge
    end
    light.layers[i] = layer
    return layer
end

local function paint(layer, r, g, b, a)
    for _, edge in ipairs(layer.edges) do edge:SetVertexColor(r, g, b, a) end
    layer:SetAlpha(1)
    layer.inner:SetAlpha(1)
    layer:Show()
end

local function lightOf(b)
    local light = lights[b]
    if light then return light end
    light = CreateFrame("Frame", nil, b)
    light:SetPoint("TOPLEFT", -2, 2)
    light:SetPoint("BOTTOMRIGHT", 2, -2)
    -- over the cooldown and the numbers of the button
    light:SetFrameLevel(b:GetFrameLevel() + 8)
    light.layers = {}
    local pulse = light:CreateAnimationGroup()
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.35)
    fade:SetDuration(0.45)
    pulse:SetLooping("BOUNCE")
    light.pulse = pulse
    light:Hide()
    lights[b] = light
    return light
end

---------------------------------------------------------------------------
-- What the fight offers
---------------------------------------------------------------------------
local function auras(unit, filter)
    local list = {}
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    while get and #list < LAYERS do
        local ok, aura = pcall(get, unit, #list + 1, filter)
        if not ok or not aura then break end
        list[#list + 1] = aura
    end
    return list
end

local function held()
    local out = {}
    local api = C_LossOfControl
    if not (api and api.GetActiveLossOfControlDataCount) then return out end
    for i = 1, known(api.GetActiveLossOfControlDataCount()) or 0 do
        local data = api.GetActiveLossOfControlData(i)
        local kind = data and known(data.locType)
        if kind then out[kind] = true end
    end
    return out
end

local function look()
    local now = {}
    local enemy = UnitExists("target") and known(UnitCanAttack("player", "target")) and not known(UnitIsDeadOrGhost("target"))
    if enemy then
        local name, _, _, _, _, _, _, locked = UnitCastingInfo("target")
        if type(name) == "nil" then
            name, _, _, _, _, _, locked = UnitChannelInfo("target")
        end
        now.casting, now.locked = type(name) ~= "nil", locked
        now.boss = known(UnitClassification("target")) == "worldboss"
        now.buffs = auras("target", "HELPFUL|RAID_PLAYER_DISPELLABLE")
    end
    -- an ally to cleanse: the friendly target, else the player
    local ally = "player"
    if UnitExists("target") and known(UnitIsFriend("player", "target")) then ally = "target" end
    now.ally, now.debuffs = ally, auras(ally, "HARMFUL|RAID_PLAYER_DISPELLABLE")
    now.held = held()
    return now
end

-- Whether a swing reaches the target. Asked of the game's swing timer, as melee abilities may answer "in range" at
-- any distance on this client. nil when the game gives no answer.
local MAIN_HAND = 0
local ASK_AGAIN = 1 -- seconds
local askedAt

local function swings()
    local timer = C_SwingTimer
    if not (timer and timer.IsTargetWithinSwingRange) then return nil end
    if timer.EnableRangeCheck and (not askedAt or GetTime() - askedAt >= ASK_AGAIN) then
        -- asked again and again, as the switch is shared and another addon or Edit Mode may turn it off.
        -- We never turn it off: the game's own swing bars need it too.
        askedAt = GetTime()
        pcall(timer.EnableRangeCheck, MAIN_HAND, true)
    end
    local ok, reach = pcall(timer.IsTargetWithinSwingRange, MAIN_HAND)
    if not ok then return nil end
    return reach
end

-- paints the rim of something used on the target, as far as the player stands close enough for it
local function near(ability, add, colour)
    local reach = true
    if ability.melee or ability.around then
        reach = swings()
        -- type(), as the answer may be secret and must not be compared. Without one, War Stomp stays dark (it
        -- has nothing else to go by); a melee ability has already passed its own range check.
        if type(reach) == "nil" then reach = not ability.around end
    end
    if secret(reach) then
        local layer = add(colour)
        if layer.SetAlphaFromBoolean then layer:SetAlphaFromBoolean(reach, 1, 0) end
        return layer
    end
    if reach then return add(colour) end
end

-- learned, not waiting for its cooldown, affordable and in reach
local function ready(name, unit)
    local usable = C_Spell.IsSpellUsable and C_Spell.IsSpellUsable(name)
    if not secret(usable) and usable == false then return false end
    local cooldown = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(name)
    if cooldown and known(cooldown.isActive) and not secret(cooldown.isOnGCD) and not cooldown.isOnGCD then
        return false
    end
    local reach
    if unit and C_Spell.IsSpellInRange then reach = C_Spell.IsSpellInRange(name, unit) end
    return secret(reach) or reach ~= false
end

-- paints the rims this ability calls for now; returns how many
local function offer(light, ability, name, now)
    local used = 0
    local function add(colour)
        used = used + 1
        local layer = rim(light, used)
        paint(layer, colour[1], colour[2], colour[3], 1)
        return layer
    end
    local function byKind(kinds, colour, unit, list)
        local answers = curve(kinds, colour)
        if not (answers and C_UnitAuras.GetAuraDispelTypeColor) or not ready(name, unit) then return end
        for _, aura in ipairs(list) do
            local ok, c = pcall(C_UnitAuras.GetAuraDispelTypeColor, unit, aura.auraInstanceID, answers)
            if ok and c and used < LAYERS then
                used = used + 1
                paint(rim(light, used), c:GetRGBA())
            end
        end
    end
    if now.casting and ability.interrupt and ready(name, "target") then
        local layer = near(ability, add, COLOURS.interrupt)
        -- a cast that cannot be interrupted takes its light away, whether or not we are told
        -- no layer: out of reach
        if layer and secret(now.locked) then
            -- on the inner region: the outer one may already carry a secret range
            if layer.inner.SetAlphaFromBoolean then layer.inner:SetAlphaFromBoolean(now.locked, 0, 1) end
        elseif layer and now.locked then
            layer:SetAlpha(0)
        end
    end
    if now.casting and ability.stun and not now.boss and ready(name, "target") then
        near(ability, add, COLOURS.stun)
    end
    if ability.purge and now.buffs then byKind(ability.purge, COLOURS.purge, "target", now.buffs) end
    if ability.cleanse then byKind(ability.cleanse, COLOURS.cleanse, now.ally, now.debuffs) end
    if ability.free then
        for kind in pairs(ability.free) do
            if now.held[kind] and ready(name) then
                add(COLOURS.free)
                break
            end
        end
    end
    return used
end

local function actionSpell(b)
    local slot = b.GetAttribute and b:GetAttribute("action")
    if not slot or not GetActionInfo then return nil end
    local kind, id = GetActionInfo(slot)
    if kind == "macro" and GetMacroSpell then
        id = GetMacroSpell(id)
    elseif kind ~= "spell" then
        return nil
    end
    local name = id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    return known(name)
end

---------------------------------------------------------------------------
-- The buttons watched
---------------------------------------------------------------------------
local sources = G.sources or {}
G.sources = sources

local function shine(b, used)
    local light = lights[b]
    if not light then return end
    for i = used + 1, #light.layers do light.layers[i]:Hide() end
    if used > 0 then
        if not light:IsShown() then
            light:Show()
            light.pulse:Play()
        end
    elseif light:IsShown() then
        light.pulse:Stop()
        light:Hide()
    end
end

local wasOn = {}
local list, now -- of the update under way

local function updateSource(key, source)
    local on = not source.on or source.on()
    if not on then
        if wasOn[key] then
            wasOn[key] = nil
            for _, b in ipairs(source.buttons()) do shine(b, 0) end
        end
        return
    end
    wasOn[key] = true
    local spell = source.spell or actionSpell
    for _, b in ipairs(source.buttons()) do
        local name = b:IsVisible() and spell(b)
        local ability = name and list[name]
        local used = 0
        if ability then
            now = now or look()
            used = offer(lightOf(b), ability, name, now)
        end
        shine(b, used)
    end
end

-- One addon's error leaves the others' buttons alone. It is asked again a while later, not 7 times a second.
local REST = 5 -- seconds
local restsUntil = {}

function G.Update()
    list, now = abilities(), nil
    for key, source in pairs(sources) do
        if not restsUntil[key] or GetTime() >= restsUntil[key] then
            restsUntil[key] = nil
            local ok, err = pcall(updateSource, key, source)
            if not ok then
                restsUntil[key] = GetTime() + REST
                if geterrorhandler then geterrorhandler()(err) end
            end
        end
    end
end

function G.Sample(frame, kind)
    local colour = kind and COLOURS[kind]
    if colour then paint(rim(lightOf(frame), 1), colour[1], colour[2], colour[3], 1) end
    shine(frame, colour and 1 or 0)
end

local driver = G.driver or CreateFrame("Frame")
G.driver = driver
local since = 0
local function tick(_, elapsed)
    since = since + elapsed
    if since < EVERY then return end
    since = 0
    G.Update()
end

-- nothing runs until an addon hands over its buttons
local function watch()
    local any = next(sources) ~= nil
    driver:SetScript("OnUpdate", any and tick or nil)
    if any then
        driver:RegisterEvent("PLAYER_TARGET_CHANGED")
    else
        driver:UnregisterEvent("PLAYER_TARGET_CHANGED")
    end
end
driver:SetScript("OnEvent", function() G.Update() end)

function G.Register(key, source)
    sources[key] = source
    restsUntil[key] = nil
    watch()
end

function G.Unregister(key)
    local source = sources[key]
    if source and wasOn[key] then
        for _, b in ipairs(source.buttons()) do shine(b, 0) end
    end
    wasOn[key] = nil
    sources[key] = nil
    watch()
end
