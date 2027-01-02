-- Outlaw Menu - Jetpack Deluxe (own Lua implementation).
-- Inspired by Nexus mod 120 "Jetpack Deluxe" by Bradley (C++ mod).
-- While the local player is flying the equipped jetpack this module:
--   * rewrites Character:LaunchCharacter horizontal velocity so momentum is kept,
--     WASD gives 4-direction air control, and cruise speed is configurable (1500 default);
--   * rewinds the jetpack T_Fuel timeline to keep fuel infinite;
--   * disables the takeoff velocity blend on the local player's jetpack.
-- The native Hover Pack bytecode extension and jetpack mesh skin swap from the original
-- C++ mod are intentionally not reproduced here (no unsafe bytecode patching).
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local DEFAULTS = {
    cruiseSpeed = 1500,
    minCruise = 500,
    maxCruise = 3000,
    thrust = 4000,
    backpedalMult = 0.75,
}

local enabled = false
local hookInstalled = false
local hookError = nil
local logs = {}

local state = {
    pawn = nil,
    controller = nil,
    movement = nil,
    jetpack = nil,
    jetpacking = false,
    lastRefresh = -1,
    lastFuelAt = -1,
    lastHookAt = nil,
    blendItem = nil,
    blendOriginal = nil,
    calls = 0,
    applied = 0,
    foreign = 0,
    cruiseSpeed = DEFAULTS.cruiseSpeed,
    lastAppliedSpeed = nil,
}

local function logOnce(key, message)
    if logs[key] then return end
    logs[key] = true
    U.log('[Jetpack] ' .. tostring(message))
end

local function log(message)
    U.log('[Jetpack] ' .. tostring(message))
end

local function vec(value)
    if value == nil then return nil end
    local x, y, z
    local ok = pcall(function() x, y, z = tonumber(value.X), tonumber(value.Y), tonumber(value.Z) end)
    if not ok or not x or not y or not z then return nil end
    if x ~= x or y ~= y or z ~= z then return nil end
    return { X = x, Y = y, Z = z }
end

local function len2(x, y)
    return math.sqrt(x * x + y * y)
end

local function fullName(object)
    if not U.valid(object) then return '' end
    local ok, text = pcall(function() return object:GetFullName() end)
    if ok and type(text) == 'string' then return text end
    return ''
end

local function sameObject(a, b)
    if not U.valid(a) or not U.valid(b) then return false end
    local okA, addrA = pcall(function() return a:GetAddress() end)
    local okB, addrB = pcall(function() return b:GetAddress() end)
    if okA and okB and addrA ~= nil and addrB ~= nil then return addrA == addrB end
    return a == b
end

local function localController()
    local ok, controller = pcall(UEHelpers.GetPlayerController)
    if ok and U.valid(controller) then return controller end
    local okList, list = pcall(FindAllOf, 'PlayerController')
    if okList and type(list) == 'table' then
        for _, candidate in ipairs(list) do
            local okLocal, isLocal = pcall(function() return candidate:IsLocalPlayerController() end)
            if okLocal and isLocal == true then return candidate end
        end
    end
    return nil
end

local function isJetpackItem(item)
    if not U.valid(item) then return false end
    local full = fullName(item):lower()
    if full:find('/bp_item_jetpack', 1, true) or full:find('bp_item_jetpack', 1, true) then
        return not full:find('antigrav', 1, true)
    end
    local itemName = U.text(U.field(item, 'ItemName')):lower()
    return itemName == 'itemjetpack' or itemName:find('jetpack', 1, true) ~= nil
end

local function readBool(object, name)
    local value = U.field(object, name)
    if type(value) == 'boolean' then return value end
    return nil
end

local function paramValue(param)
    if param == nil then return nil end
    local ok, value = pcall(function() return param:get() end)
    if ok and value ~= nil then return value end
    return param
end

local function paramBool(param)
    local value = paramValue(param)
    if type(value) == 'boolean' then return value end
    if value == 1 or value == '1' or value == 'true' then return true end
    return false
end

local function restoreBlend()
    local item = state.blendItem
    if U.valid(item) and state.blendOriginal ~= nil then
        pcall(function() item.transitionDuration = state.blendOriginal end)
    end
    state.blendItem = nil
    state.blendOriginal = nil
end

local function disableBlend(item)
    if item == state.blendItem then return end
    restoreBlend()
    if not U.valid(item) then return end
    local ok, original = pcall(function() return item.transitionDuration end)
    if not ok or type(original) ~= 'number' then return end
    local okSet = pcall(function() item.transitionDuration = 0.0 end)
    if okSet then
        state.blendItem = item
        state.blendOriginal = original
        logOnce('blend', 'takeoff momentum blend disabled')
    end
end

local function refuel(jetpack, now)
    if now - state.lastFuelAt < 0.1 then return end
    state.lastFuelAt = now
    local timeline = U.field(jetpack, 'T_Fuel')
    if not U.valid(timeline) then
        logOnce('fuel-missing', 'T_Fuel timeline not found; infinite fuel skipped')
        return
    end
    local okPos, position = pcall(function() return timeline:GetPlaybackPosition() end)
    if not okPos then
        logOnce('fuel-get-fail', 'T_Fuel GetPlaybackPosition failed: ' .. tostring(position))
        return
    end
    if type(position) == 'number' and position <= 0 then
        logOnce('fuel-ok', 'infinite jetpack fuel active (T_Fuel reset to 0)')
        return
    end
    local okSet, err = pcall(function() timeline:SetPlaybackPosition(0.0, false, false) end)
    if not okSet then
        okSet, err = pcall(function() timeline:SetPlaybackPosition(0.0) end)
    end
    if okSet then
        logOnce('fuel-ok', 'infinite jetpack fuel active (T_Fuel reset to 0)')
    else
        logOnce('fuel-set-fail', 'T_Fuel SetPlaybackPosition failed: ' .. tostring(err))
    end
end

local function refresh(force)
    local now = os.clock()
    if not force and state.lastRefresh >= 0 and now - state.lastRefresh < 0.1 then return end
    state.lastRefresh = now
    local controller = localController()
    local pawn = nil
    if U.valid(controller) then pawn = U.field(controller, 'Pawn') end
    if not U.valid(pawn) then
        local ok, player = pcall(UEHelpers.GetPlayer)
        if ok and U.valid(player) then pawn = player end
    end
    state.controller = controller
    state.pawn = U.valid(pawn) and pawn or nil
    state.movement = state.pawn and U.field(state.pawn, 'CharacterMovement') or nil

    local jetpack = nil
    if state.pawn then
        local items = U.field(state.pawn, 'AC_PlayerItems')
        local held = items and U.field(items, 'equipedItem') or nil
        if isJetpackItem(held) then jetpack = held end
    end
    if not sameObject(jetpack, state.jetpack) then
        restoreBlend()
        state.jetpack = jetpack
        state.jetpacking = false
        state.lastHookAt = nil
        state.lastFuelAt = -1
        if jetpack then
            log('equipped jetpack detected: ' .. tostring(U.text(U.field(jetpack, 'ItemName'))))
        end
    end
    if state.jetpack then
        local jet = readBool(state.jetpack, 'isJetpacking')
        state.jetpacking = jet == nil and true or jet == true
        if enabled then
            disableBlend(state.jetpack)
            if state.jetpacking then refuel(state.jetpack, now) end
        end
    else
        state.jetpacking = false
    end
end

local function onLaunch(selfArg, LaunchVelocity, xyArg, zArg)
    if not enabled then return end
    local pawn = paramValue(selfArg)
    if not U.valid(pawn) then return end
    if state.pawn == nil or not sameObject(pawn, state.pawn) then
        refresh(true)
        if not sameObject(pawn, state.pawn) then return end
    end
    state.calls = state.calls + 1
    if not state.jetpack or not U.valid(state.jetpack) then
        refresh(true)
        if not state.jetpack then return end
    end
    if state.jetpacking == false then return end
    if not (paramBool(xyArg) and paramBool(zArg)) then return end
    local vel = paramValue(LaunchVelocity)
    local vx, vy, vz = nil, nil, nil
    if vel ~= nil then
        pcall(function() vx, vy, vz = tonumber(vel.X), tonumber(vel.Y), tonumber(vel.Z) end)
    end
    if not vx or not vy or not vz then return end
    local now = os.clock()
    local dt = 0.008
    if state.lastHookAt ~= nil then
        local delta = now - state.lastHookAt
        if delta > 0 and delta <= 0.05 then dt = delta end
    end
    state.lastHookAt = now

    local movement = state.movement
    if not U.valid(movement) then movement = U.field(pawn, 'CharacterMovement'); state.movement = movement end
    if not U.valid(movement) then return end
    local current = vec(U.field(movement, 'Velocity'))
    if not current then return end
    local curSpd = len2(current.X, current.Y)
    local gameSpd = len2(vx, vy)
    local jumpXy = len2(vx - current.X, vy - current.Y)
    if jumpXy > (curSpd + 1500.0) * 10.0 * dt + 100.0 then
        state.foreign = state.foreign + 1
        return
    end

    local fx, fy = 1.0, 0.0
    local controller = state.controller
    if U.valid(controller) then
        local rotation = U.field(controller, 'ControlRotation')
        if rotation == nil then
            local okRot, value = pcall(function() return controller:GetControlRotation() end)
            if okRot then rotation = value end
        end
        local yaw = rotation and tonumber(U.field(rotation, 'Yaw') or rotation.Yaw) or nil
        if yaw then
            local rad = yaw * math.pi / 180.0
            fx, fy = math.cos(rad), math.sin(rad)
        end
    end

    local input = vec(U.field(pawn, 'LastControlInputVector'))
    if not input then
        local okInput, value = pcall(function() return pawn:GetLastMovementInputVector() end)
        if okInput then input = vec(value) end
    end
    local ix, iy = 0.0, 0.0
    if input then ix, iy = input.X, input.Y end
    local il = len2(ix, iy)

    local ox, oy = current.X, current.Y
    local cruise = tonumber(state.cruiseSpeed) or DEFAULTS.cruiseSpeed
    if il > 0.1 then
        local dx, dy = ix / il, iy / il
        local backness = math.max(0.0, -(dx * fx + dy * fy))
        local cap = cruise * (1.0 - backness * (1.0 - DEFAULTS.backpedalMult))
        if curSpd <= cap then
            local tx, ty = dx * cap, dy * cap
            local ex, ey = tx - ox, ty - oy
            local el = len2(ex, ey)
            local step = DEFAULTS.thrust * dt
            if el <= step then
                ox, oy = tx, ty
            else
                ox = ox + ex / el * step
                oy = oy + ey / el * step
            end
        else
            local along = ox * dx + oy * dy
            local add = math.max(0.0, math.min(cap - along, DEFAULTS.thrust * dt))
            ox = ox + dx * add
            oy = oy + dy * add
        end
    end

    local okX = pcall(function() vel.X = ox end)
    local okY = pcall(function() vel.Y = oy end)
    if not okX or not okY then
        logOnce('write-fail', 'could not write LaunchVelocity (jetpack movement inactive)')
        return
    end
    state.applied = state.applied + 1
    state.lastAppliedSpeed = len2(ox, oy)
    if state.applied == 1 then
        log(string.format('movement active: currentSpd=%.0f gameSpd=%.0f ours=%.0f', curSpd, gameSpd, state.lastAppliedSpeed))
    end
end

local function ensureHook()
    if hookInstalled then return true end
    if type(RegisterHook) ~= 'function' then
        hookError = 'RegisterHook is not available on this game build.'
        return false
    end
    local ok, pre, post = pcall(RegisterHook, '/Script/Engine.Character:LaunchCharacter', function(...)
        local okHook, errHook = pcall(onLaunch, ...)
        if not okHook then logOnce('hook-error', 'LaunchCharacter hook error: ' .. tostring(errHook)) end
    end)
    if ok and pre ~= false then
        hookInstalled = true
        hookError = nil
        logOnce('hook', 'Character:LaunchCharacter hook active')
        return true
    end
    hookError = 'Could not hook Character:LaunchCharacter: ' .. tostring(pre or post or 'unknown')
    logOnce('hook-fail', hookError)
    return false
end

function M.available()
    return type(RegisterHook) == 'function'
end

function M.state()
    return {
        available = M.available(),
        on = enabled,
        cruiseSpeed = state.cruiseSpeed,
        hasJetpack = U.valid(state.jetpack),
        flying = enabled and state.jetpacking == true,
        calls = state.calls,
        applied = state.applied,
        foreign = state.foreign,
        reason = M.available() and '' or 'RegisterHook is not available on this game build.',
    }
end

function M.setEnabled(on)
    local want = on == true
    if want == enabled then
        return true, 'Jetpack Deluxe: ' .. (enabled and 'ON.' or 'OFF.')
    end
    if want then
        if not ensureHook() then
            return false, 'Jetpack Deluxe needs Character:LaunchCharacter hooking, unavailable: ' .. tostring(hookError or 'unknown')
        end
        enabled = true
        state.lastHookAt = nil
        state.calls, state.applied, state.foreign = 0, 0, 0
        refresh(true)
        log(string.format('ON (cruise=%d, infinite fuel, 4-way air control, momentum)', state.cruiseSpeed))
        return true, 'Jetpack Deluxe: ON.'
    end
    enabled = false
    restoreBlend()
    log(string.format('OFF (calls=%d applied=%d foreign=%d)', state.calls, state.applied, state.foreign))
    return true, 'Jetpack Deluxe: OFF.'
end

function M.toggle()
    return M.setEnabled(not enabled)
end

function M.adjust(key, delta)
    if tostring(key or '') ~= 'cruiseSpeed' then
        return false, 'Unknown jetpack setting.'
    end
    local amount = tonumber(delta)
    if amount == nil or amount ~= amount or amount == 0 then
        return false, 'Invalid jetpack adjustment.'
    end
    local value = math.floor((tonumber(state.cruiseSpeed) or DEFAULTS.cruiseSpeed) + amount + 0.5)
    if value < DEFAULTS.minCruise then value = DEFAULTS.minCruise end
    if value > DEFAULTS.maxCruise then value = DEFAULTS.maxCruise end
    state.cruiseSpeed = value
    return true, 'Jetpack cruise speed: ' .. tostring(value) .. '.'
end

local JETPACK_ITEM_PATH = '/Game/Items/BP_Item_Jetpack.BP_Item_Jetpack_C'
local lastSpawnAt = -100

-- Spawn a Jetpack item for the local player through the game's own item
-- spawner (AC_PlayerItems.F_SpawnItem). The item blueprint class is loaded by
-- the game with the player's item data in the saloon and missions.
function M.spawn()
    local now = os.clock()
    if now - lastSpawnAt < 0.8 then
        return false, string.format('Please wait %.1f s before spawning another Jetpack.', 0.8 - (now - lastSpawnAt))
    end
    local controller = localController()
    local pawn = nil
    if U.valid(controller) then pawn = U.field(controller, 'Pawn') end
    if not U.valid(pawn) then
        local ok, player = pcall(UEHelpers.GetPlayer)
        if ok and U.valid(player) then pawn = player end
    end
    if not U.valid(pawn) then return false, 'Enter a game or session first.' end
    local items = U.field(pawn, 'AC_PlayerItems')
    if not U.valid(items) then return false, 'Player items are not ready yet.' end
    if isJetpackItem(U.field(items, 'equipedItem')) then
        return true, 'Jetpack is already in your hands.'
    end
    local okFind, found = pcall(StaticFindObject, JETPACK_ITEM_PATH)
    if not okFind or not U.usable(found) then
        log('spawn failed: jetpack item class is not loaded')
        return false, 'Jetpack item class is not loaded yet. Try again after the saloon loads.'
    end
    local fn = U.field(items, 'F_SpawnItem')
    if fn == nil then
        log('spawn failed: F_SpawnItem not found on AC_PlayerItems')
        return false, 'The game item spawner is not available.'
    end
    local ok, err = pcall(fn, items, found, pawn, true, false, 0)
    if not ok then
        log('spawn via F_SpawnItem failed: ' .. tostring(err))
        return false, 'Could not spawn the Jetpack: ' .. tostring(err)
    end
    lastSpawnAt = now
    local held = U.field(items, 'equipedItem')
    log('spawn requested via AC_PlayerItems.F_SpawnItem (equipped=' .. tostring(held and U.text(U.field(held, 'ItemName')) or 'none') .. ')')
    return true, 'Jetpack spawned.'
end

function M.resetAll()
    return M.setEnabled(false)
end

function M.update()
    if not enabled then return end
    local now = os.clock()
    if state.lastRefresh < 0 or now - state.lastRefresh >= 0.1 then
        refresh(false)
    end
    -- Keep fuel topped up at ~10 Hz even on frames where the hook is not called.
    if now - state.lastFuelAt >= 0.1 and state.jetpack and U.valid(state.jetpack) and state.jetpacking then
        refuel(state.jetpack, now)
    end
end

function M.isEnabled()
    return enabled == true
end

function M.exportSettings()
    return {
        enabled = enabled,
        cruiseSpeed = state.cruiseSpeed,
    }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    local cruise = tonumber(data.cruiseSpeed)
    if cruise ~= nil and cruise == cruise then
        state.cruiseSpeed = math.max(DEFAULTS.minCruise, math.min(DEFAULTS.maxCruise, math.floor(cruise + 0.5)))
    end
    if data.enabled ~= nil then
        local want = data.enabled == true or data.enabled == 1 or data.enabled == '1' or data.enabled == 'true'
        if want then
            local ok = M.setEnabled(true)
            if not ok then
                -- Hook can be retried later by the user; do not fail profile restore.
            end
        else
            M.setEnabled(false)
        end
    end
    return true
end

return M
