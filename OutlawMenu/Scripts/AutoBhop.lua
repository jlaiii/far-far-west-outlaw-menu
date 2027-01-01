-- Outlaw Menu - Auto Bhop Dash.
-- Integrated in our own form from Nexus mod 39 "Auto Bhop Dash" by dzhorisimo.
-- Hold Left Shift on the ground to dash repeatedly. OFF by default and guarded
-- per local player; dash interval is configurable (0.05-1.0 s). Driven by the
-- same per-frame engine loop as Combat Noclip/Jetpack so no extra UFunction
-- hook is needed (the original mod hooked BP_Player_C:ReceiveTick).
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local DASH_KEY_NAME = 'LeftShift'
local MIN_INTERVAL = 0.05
local MAX_INTERVAL = 1.0
local DEFAULT_INTERVAL = 0.20

local enabled = false
local interval = DEFAULT_INTERVAL
local dashes = 0
local lastNuke = -1
local dashKey = nil
local cachedPC = nil
local cachedCM = nil
local lastError = nil
local ticks = 0
local heldTicks = 0
local groundTicks = 0
local lastBail = ''

local function log(message)
    U.log('[AutoBhop] ' .. tostring(message))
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
end

local function buildKey()
    if dashKey == nil then dashKey = { KeyName = FName(DASH_KEY_NAME) } end
    return dashKey
end

function M.available()
    return type(UEHelpers) == 'table'
end

local function step()
    ticks = ticks + 1
    local pawn, controller = localPawn()
    if not U.valid(pawn) then lastBail = 'no pawn'; return end
    local name = U.text(pawn:GetFullName())
    if name:find('BP_EmptyPawn', 1, true) or name:find('BP_TitleScreen', 1, true) then
        lastBail = 'empty pawn'
        return
    end
    local okl, locally = pcall(function() return pawn:IsLocallyControlled() end)
    if okl and locally == false then lastBail = 'not local'; return end

    if not U.valid(controller) then
        local okC, c = pcall(function() return pawn:GetController() end)
        if okC and U.valid(c) then controller = c end
    end
    if not U.valid(cachedPC) or cachedPC ~= controller then cachedPC = controller end
    if not U.valid(cachedCM) then
        cachedCM = U.field(pawn, 'CharacterMovement')
        if not U.valid(cachedCM) then
            local okM, movement = pcall(function() return pawn:GetCharacterMovement() end)
            if okM and U.valid(movement) then cachedCM = movement end
        end
    end
    if not U.valid(cachedPC) or not U.valid(cachedCM) then lastBail = 'no controller/movement'; return end

    local heldOk, held = pcall(function() return cachedPC:IsInputKeyDown(buildKey()) end)
    if not heldOk or held ~= true then lastBail = 'shift not held'; return end
    heldTicks = heldTicks + 1
    local groundOk, ground = pcall(function() return cachedCM:IsMovingOnGround() end)
    if not groundOk or ground ~= true then lastBail = 'not on ground'; return end
    groundTicks = groundTicks + 1

    local now = os.clock()
    if lastNuke >= 0 and now - lastNuke < interval then return end
    lastNuke = now
    dashes = dashes + 1

    pcall(function()
        pawn.isDashOnCooldown = false
        local mx = U.field(pawn, 'maxDash')
        if type(mx) == 'number' and mx > 0 then pawn.currentDashLeft = mx end
        pawn.dashCooldown = 0.0
        pawn.dashedTimes = 0
    end)
    if pawn.F_Dash ~= nil then pcall(function() pawn:F_Dash() end) end
    if pawn.F_DashCooldown ~= nil then pcall(function() pawn:F_DashCooldown() end) end
    if pawn.F_ResetAndUpdateDash ~= nil then pcall(function() pawn:F_ResetAndUpdateDash() end) end
end

function M.state()
    return {
        available = M.available(),
        enabled = enabled,
        interval = interval,
        dashes = dashes,
        ticks = ticks,
        heldTicks = heldTicks,
        groundTicks = groundTicks,
        lastBail = lastBail,
        reason = lastError and tostring(lastError) or '',
    }
end

function M.setEnabled(on)
    local want = on == true
    if want and not M.available() then
        return false, 'Auto Bhop Dash is not available on this game build.'
    end
    enabled = want
    if enabled then
        lastNuke = -1
        dashes = 0
        ticks = 0
        heldTicks = 0
        groundTicks = 0
        lastBail = ''
        lastError = nil
        log('ON (' .. string.format('%.2f', interval) .. ' s) hold Left Shift on the ground')
        return true, 'Auto Bhop Dash: ON. Hold Left Shift on the ground.'
    end
    log('OFF')
    return true, 'Auto Bhop Dash: OFF.'
end

function M.toggle()
    return M.setEnabled(not enabled)
end

function M.adjust(key, delta)
    key = tostring(key or '')
    delta = tonumber(delta) or 0
    if key == 'interval' then
        interval = math.max(MIN_INTERVAL, math.min(MAX_INTERVAL, interval + delta))
        interval = math.floor(interval * 100 + 0.5) / 100
        log(string.format('interval %.2f s', interval))
        return true, string.format('Dash interval: %.2f s.', interval)
    end
    return false, 'Unknown Auto Bhop setting.'
end

function M.resetAll()
    interval = DEFAULT_INTERVAL
    return M.setEnabled(false)
end

-- Called from main's per-frame loop while enabled.
function M.update()
    if not enabled then return end
    local ok, err = pcall(step)
    if not ok then lastError = tostring(err) end
end

function M.tick()
    -- Kept for the generic module tick loop; the real work runs per frame in update().
    if not enabled then return end
end

function M.isEnabled()
    return enabled == true
end

function M.exportSettings()
    return { enabled = enabled, interval = interval }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    if data.interval ~= nil then
        local value = tonumber(data.interval)
        if value then interval = math.max(MIN_INTERVAL, math.min(MAX_INTERVAL, value)) end
    end
    if data.enabled ~= nil then
        local want = data.enabled == true or data.enabled == 1 or data.enabled == '1' or data.enabled == 'true'
        if want ~= enabled then M.setEnabled(want) end
    end
    return true
end

return M
