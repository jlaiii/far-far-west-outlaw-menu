-- Outlaw Menu - Speedometer HUD overlay.
-- Integrated in our own form from Nexus mod 31 "Speedometer" (idea: live speed,
-- rolling average and max speed with unit/layout options). Drawn with the
-- mod's passive CanvasView overlay instead of injecting a UMG TextBlock, so it
-- cannot conflict with HUD widgets or the game's own UMG tree.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local UNITS = {
    { id = 'kmh', label = 'km/h', multiplier = 0.036 },
    { id = 'mph', label = 'mph', multiplier = 0.0223694 },
    { id = 'cms', label = 'cm/s', multiplier = 1.0 },
}
local LAYOUTS = {
    { id = 1, label = 'Speed / Avg / Max' },
    { id = 2, label = 'Speed / Max' },
    { id = 3, label = 'Speed' },
}

local enabled = false
local unitIndex = 1
local layout = 1
local currentSpeed = 0.0
local maxSpeed = 0.0
local stillTime = 0.0
local samples = {}
local lastTickAt = nil
local inGame = false
local lastError = nil
local win = 5.0
local stillThreshold = 5.0
local stillResetTime = 5.0

local function log(message)
    U.log('[Speedometer] ' .. tostring(message))
end

local function clampUnit(value)
    value = tonumber(value)
    if not value then return 1 end
    value = math.floor(value)
    if value < 1 then value = 1 end
    if value > #UNITS then value = #UNITS end
    return value
end

local function clampLayout(value)
    value = tonumber(value)
    if not value then return 1 end
    value = math.floor(value)
    if value < 1 then value = 1 end
    if value > #LAYOUTS then value = #LAYOUTS end
    return value
end

local function localPawn()
    local controller = UEHelpers.GetPlayerController()
    if U.valid(controller) then
        local pawn = U.field(controller, 'Pawn')
        if U.valid(pawn) then return pawn, controller end
    end
    for _, candidate in ipairs(FindAllOf('PlayerController') or {}) do
        if U.valid(candidate) then
            local ok, isLocal = pcall(function() return candidate:IsLocalPlayerController() end)
            if ok and isLocal then
                local pawn = U.field(candidate, 'Pawn')
                if U.valid(pawn) then return pawn, candidate end
            end
        end
    end
    return nil, controller
end

local function readablePawn(pawn)
    if not U.valid(pawn) then return false end
    local name = U.text(pawn:GetFullName())
    if name:find('BP_EmptyPawn', 1, true) or name:find('BP_TitleScreen', 1, true) then return false end
    -- Hide the HUD in the lobby/mission-select screen; show it in missions.
    if name:find('BP_Player_Lobby', 1, true) then return false end
    return name:find('BP_Player', 1, true) ~= nil
end

local function pruneSamples(now)
    while #samples > 0 and now - samples[1].t > win do table.remove(samples, 1) end
end

function M.available()
    return type(UEHelpers) == 'table'
end

function M.state()
    local unit = UNITS[unitIndex] or UNITS[1]
    local layoutDef = LAYOUTS[layout] or LAYOUTS[1]
    local sum, count = 0.0, 0
    for _, sample in ipairs(samples) do
        sum = sum + sample.speed
        count = count + 1
    end
    local average = count > 0 and (sum / count) or currentSpeed
    return {
        available = M.available(),
        enabled = enabled,
        unitIndex = unitIndex,
        unitLabel = unit.label,
        unitMultiplier = unit.multiplier,
        layout = layout,
        layoutLabel = layoutDef.label,
        currentSpeed = currentSpeed,
        averageSpeed = average,
        maxSpeed = maxSpeed,
        inGame = inGame,
        reason = lastError and tostring(lastError) or '',
    }
end

function M.display()
    if not enabled or not inGame then return nil end
    local unit = UNITS[unitIndex] or UNITS[1]
    local sum, count = 0.0, 0
    for _, sample in ipairs(samples) do
        sum = sum + sample.speed
        count = count + 1
    end
    local average = count > 0 and (sum / count) or currentSpeed
    return {
        enabled = true,
        unitLabel = unit.label,
        multiplier = unit.multiplier,
        layout = layout,
        current = currentSpeed,
        average = average,
        max = maxSpeed,
        layoutLabel = (LAYOUTS[layout] or LAYOUTS[1]).label,
    }
end

function M.setEnabled(on)
    local want = on == true
    if want and not M.available() then
        return false, 'Speedometer is not available on this game build.'
    end
    enabled = want
    if not enabled then
        currentSpeed, maxSpeed, stillTime = 0.0, 0.0, 0.0
        samples = {}
        lastTickAt = nil
        log('OFF')
        return true, 'Speedometer: OFF.'
    end
    samples = {}
    lastTickAt = nil
    log('ON (' .. (UNITS[unitIndex] or UNITS[1]).label .. ', ' .. (LAYOUTS[layout] or LAYOUTS[1]).label .. ')')
    return true, 'Speedometer: ON (' .. (UNITS[unitIndex] or UNITS[1]).label .. ').'
end

function M.toggle()
    return M.setEnabled(not enabled)
end

function M.isEnabled()
    return enabled == true
end

function M.cycleUnit()
    unitIndex = unitIndex + 1
    if unitIndex > #UNITS then unitIndex = 1 end
    log('unit ' .. (UNITS[unitIndex] or UNITS[1]).label)
    return true, 'Speedometer unit: ' .. (UNITS[unitIndex] or UNITS[1]).label .. '.'
end

function M.cycleLayout()
    layout = layout + 1
    if layout > #LAYOUTS then layout = 1 end
    log('layout ' .. (LAYOUTS[layout] or LAYOUTS[1]).label)
    return true, 'Speedometer layout: ' .. (LAYOUTS[layout] or LAYOUTS[1]).label .. '.'
end

function M.resetAll()
    unitIndex, layout = 1, 1
    return M.setEnabled(false)
end

function M.tick()
    if not enabled then
        inGame = false
        return
    end
    local ok, err = pcall(function()
        local now = os.clock()
        local dt = lastTickAt and math.max(0.0, math.min(0.5, now - lastTickAt)) or 0.1
        lastTickAt = now
        local pawn = localPawn()
        inGame = readablePawn(pawn)
        local speed = 0.0
        if inGame then
            local okVel, velocity = pcall(function() return pawn:GetVelocity() end)
            if okVel then
                local x, y, z = U.point(velocity)
                if x then speed = math.sqrt(x * x + y * y + z * z) end
            end
        end
        currentSpeed = speed
        if speed < stillThreshold then
            stillTime = stillTime + dt
            if stillTime >= stillResetTime then maxSpeed = 0.0 end
        else
            stillTime = 0.0
            if speed > maxSpeed then maxSpeed = speed end
        end
        samples[#samples + 1] = { t = now, speed = speed }
        pruneSamples(now)
        lastError = nil
    end)
    if not ok then lastError = tostring(err) end
end

function M.exportSettings()
    return { enabled = enabled, unit = unitIndex, layout = layout }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    if data.unit ~= nil then unitIndex = clampUnit(data.unit) end
    if data.layout ~= nil then layout = clampLayout(data.layout) end
    if data.enabled ~= nil then
        local want = data.enabled == true or data.enabled == 1 or data.enabled == '1' or data.enabled == 'true'
        if want ~= enabled then M.setEnabled(want) end
    end
    return true
end

return M
