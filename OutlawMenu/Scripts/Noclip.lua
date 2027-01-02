-- Outlaw Menu - noclip using the game's own BP_Freecam_C pawn.
-- Freecam movement and mouse look are handled by the game. This module only
-- spawns/removes it with the current patch's two-parameter RPC and applies a
-- temporary MoveSpeed boost while R is held.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local N = {}
N.BOOST_MULTIPLIER = 2.0
N.DEFAULT_SPEED_MULTIPLIER = 5.0
-- Default freecam flight-speed presets (multiples of the character's normal
-- walking speed). 5x stays the default; 8x/10x/12x/15x are opt-in from the menu
-- and saved to config.txt as noclipSpeed=<n>.
N.SPEED_PRESETS = { 5, 6, 8, 10, 12, 15 }
N.testForceShift = false
N.testDisableExitGuard = false
local speedMultiplier = N.DEFAULT_SPEED_MULTIPLIER

-- The game's freecam reads Shift itself and descends while it is held, so the
-- speed boost uses R instead and never touches the game's up/down controls.
local boostKey = U.key('R')
local normalSpeed = nil
local normalFov = nil
local normalFocal = nil
local boost = {
    active = false,
    base = nil,
    applied = nil,
    freecamKey = nil,
    cameraKey = nil,
    apiErrorLogged = false,
}

-- Combat noclip: fly the real character (BP_Player_C) with MovementMode=Flying
-- and capsule collision disabled so weapons, spells, ammo and HUD stay active.
-- Verified live on 0.4.0.2 (research/v04-probe.md §4). Mode and collision are
-- changed with single calls (never a high-frequency SetMovementMode loop).
-- Native Flying mode only moves on yaw, so Combat Noclip holds MaxFlySpeed at 0
-- (neutralizing the game's own ground-plane input) and translates the pawn
-- every frame along the camera's full 3D look vector with smoothed velocity.
N.testForceForward = false
N.testForceBack = false
N.testForceLeft = false
N.testForceRight = false
N.testForceUp = false
N.testForceDown = false
local forwardKey = U.key('W')
local backKey = U.key('S')
local leftKey = U.key('A')
local rightKey = U.key('D')
local upKey = U.key('SpaceBar')
local downKey = U.key('LeftControl')
local COMBAT_FLY_MODE = 5
local COMBAT_WALK_MODE = 1
local COMBAT_BRAKING = 2048.0
local COMBAT_MOVE_RESPONSE = 30.0
local COMBAT_STOP_RESPONSE = 36.0
local COMBAT_STOP_EPSILON = 0.5
local COMBAT_MAX_FRAME_DT = 0.1
local frameLoopActive = false
local combat = {
    active = false,
    pawn = nil,
    pawnKey = nil,
    movement = nil,
    capsule = nil,
    saved = {},
    normalWalkSpeed = 605.0,
    lastModeFix = 0,
    lastTick = 0,
    modeFixes = 0,
    boostHeld = false,
    modeErrorLogged = false,
    moveErrorLogged = false,
    enabledAt = 0,
    velocityX = 0.0,
    velocityY = 0.0,
    velocityZ = 0.0,
    targetSpeed = 0.0,
    lookPitch = 0.0,
    lookYaw = 0.0,
    forwardInput = 0,
    strafeInput = 0,
    verticalInput = 0,
    frameCount = 0,
    frameDtSum = 0.0,
    frameDtMax = 0.0,
}

-- main.lua tells us which driver calls updateCombat: the per-frame engine-tick
-- loop (same cadence as the camera) or the 16 ms wall-clock fallback loop.
function N.setFrameLoop(enabled)
    frameLoopActive = enabled == true
end

function N.isFrameLoop()
    return frameLoopActive
end

local function log(message)
    U.log('[Noclip] ' .. tostring(message))
end

local function boostReset()
    if boost.active then log('boost reset') end
    boost.active = false
    boost.base = nil
    boost.applied = nil
end

local function localController()
    local controller = UEHelpers.GetPlayerController()
    if U.valid(controller) then return controller end
    for _, candidate in ipairs(FindAllOf('PlayerController') or {}) do
        local ok, isLocal = pcall(function() return candidate:IsLocalPlayerController() end)
        if ok and isLocal then return candidate end
    end
end

local function validFreecam(freecam)
    if not U.valid(freecam) then return false end
    local name = U.text(freecam:GetFullName())
    return name ~= '' and not name:find('Default__', 1, true)
end

local function state()
    local controller = localController()
    local playerState
    if U.valid(controller) then playerState = U.field(controller, 'PlayerState') end
    local pawn
    if U.valid(controller) then pawn = U.field(controller, 'Pawn') end
    local pawnIsFreecam = false
    if U.valid(pawn) then
        local pawnName = U.text(pawn:GetFullName())
        pawnIsFreecam = pawnName:find('BP_Freecam_C', 1, true) ~= nil
    end
    local freecam
    -- Prefer the freecam the controller is actually possessing. The player
    -- state's reference can still point at an older pending-kill freecam
    -- after a quick off/on toggle.
    if pawnIsFreecam and validFreecam(pawn) then
        freecam = pawn
    end
    if not freecam and U.valid(playerState) then
        local candidate = U.field(playerState, 'freecamPawn')
        if validFreecam(candidate) then freecam = candidate end
    end
    if not freecam then
        local candidate = FindFirstOf('BP_Freecam_C')
        if validFreecam(candidate) then freecam = candidate end
    end
    local combatAvailable, combatReason = true, ''
    if N.canUseCombat then
        combatAvailable, combatReason = N.canUseCombat()
    end
    return {
        -- The player state's freecamPawn reference can outlive the freecam
        -- actor (it lingers as a pending-kill object). Trust possession:
        -- noclip is active only while the controller actually pawns the
        -- freecam. This also makes the menu update immediately on exit and
        -- allows turning noclip straight back on.
        active = freecam ~= nil and pawnIsFreecam,
        combatActive = combat.active == true,
        combatAvailable = combatAvailable == true,
        combatReason = combatReason or '',
        freecam = freecam,
        controller = controller,
        playerState = playerState,
        pawn = pawn,
        pawnIsFreecam = pawnIsFreecam,
    }
end

function N.state() return state() end
function N.isActive() return state().active end
function N.isCombatActive() return combat.active == true end

function N.getSpeedMultiplier()
    return speedMultiplier
end

local function isPreset(value)
    for _, preset in ipairs(N.SPEED_PRESETS) do
        if tonumber(value) == preset then return true end
    end
    return false
end

function N.setSpeedMultiplier(value)
    local number = tonumber(value)
    if not number or not isPreset(number) then
        return false, 'Unsupported Noclip speed. Choose one of the presets.'
    end
    if speedMultiplier == number then
        return true, string.format('Noclip speed is already %.0fx.', number)
    end
    speedMultiplier = number
    local current = state()
    if current.active and U.valid(current.freecam) then
        local normal = tonumber(normalSpeed) or 600.0
        local target = normal * speedMultiplier
        local applied = pcall(function()
            if boost.active then
                boost.base = target
                boost.applied = target * N.BOOST_MULTIPLIER
                current.freecam.MoveSpeed = boost.applied
            else
                boost.base = target
                current.freecam.MoveSpeed = target
            end
        end)
        if applied then
            log(string.format('default flight speed changed to %.1f (%.0fx normal %.1f)',
                boost.active and boost.applied or target, speedMultiplier, normal))
        else
            log('could not apply new default flight speed while noclip is active')
        end
    end
    if combat.active and U.valid(combat.movement) then
        local base = tonumber(combat.normalWalkSpeed) or 605.0
        local target = base * speedMultiplier * (combat.boostHeld and N.BOOST_MULTIPLIER or 1)
        combat.targetSpeed = target
        log(string.format('combat noclip speed changed to %.1f (%.0fx normal %.1f)',
            target, speedMultiplier, base))
    end
    return true, string.format('Noclip speed set to %.0fx.', speedMultiplier)
end

function N.canUse()
    local controller = localController()
    if not U.valid(controller) then return false, 'No local player is ready.' end
    if not U.valid(U.field(controller, 'PlayerState')) then
        return false, 'Player state is not ready.'
    end
    local pawn = U.field(controller, 'Pawn')
    if not U.valid(pawn) then return false, 'Player pawn is not ready.' end
    local name = U.text(pawn:GetFullName())
    if name:find('BP_EmptyPawn', 1, true) or name:find('BP_TitleScreen', 1, true) then
        return false, 'Enter an offline game or host a session first.'
    end
    return true
end

local function spawnTransform(controller, pawn)
    local location, rotation
    local camera = U.field(controller, 'PlayerCameraManager')
    if U.valid(camera) then
        local okLocation, cameraLocation = pcall(function() return camera:GetCameraLocation() end)
        local okRotation, cameraRotation = pcall(function() return camera:GetCameraRotation() end)
        if okLocation then location = cameraLocation end
        if okRotation then rotation = cameraRotation end
    end

    local pawnLocation
    if U.valid(pawn) then
        local okLocation, value = pcall(function() return pawn:K2_GetActorLocation() end)
        if okLocation then pawnLocation = value end
    end

    local distance = U.distance(location, pawnLocation)
    if not U.point(location) or not distance or distance > 5000 then
        local x, y, z = U.point(pawnLocation)
        if x then
            location = { X = x, Y = y, Z = z + 64 }
        else
            location = { X = 0, Y = 0, Z = 0 }
        end
    end

    if not U.rotation(rotation) then
        local okRotation, controlRotation = pcall(function() return controller:GetControlRotation() end)
        if okRotation and U.rotation(controlRotation) then rotation = controlRotation end
    end
    if not U.rotation(rotation) then rotation = { Pitch = 0, Yaw = 0, Roll = 0 } end

    -- Start exactly at the player camera location/rotation so entering Noclip
    -- does not pop/zoom the view (and exiting does not shift the character
    -- forward). The local character is hidden while the freecam is active so
    -- the camera cannot clip into the player's head mesh at this position.
    return location, rotation, pawnLocation
end

-- Entry guard: hide the local character and keep the fresh freecam camera's
-- FOV/focal/post-process matched to the player camera for the first moments.
local hiddenPawn = nil
local hiddenPawnKey = nil
local freecamGuard = { active = false, generation = 0, handle = nil, deadline = 0 }
local hidePlayerForFreecam, restoreHiddenPlayer
local startFreecamCameraGuard, cancelFreecamCameraGuard
local ppLogOnce = nil
local function applyFreecamCamera(freecam, targetFov)
    if not U.valid(freecam) then return false, 'freecam invalid' end
    targetFov = tonumber(targetFov)
    if not targetFov or targetFov <= 1 then targetFov = 90.0 end
    local camera = U.field(freecam, 'CineCamera')
    if not U.valid(camera) then return false, 'CineCamera unavailable' end
    local okFov, fovError = pcall(function() freecam.FOV = targetFov end)
    if not okFov then return false, 'could not set freecam FOV: ' .. tostring(fovError) end
    local currentFov = tonumber(U.field(camera, 'FieldOfView'))
    local focal = tonumber(U.field(camera, 'CurrentFocalLength'))
    if currentFov and currentFov > 1 and focal and focal > 0 then
        local sensorWidth = 2.0 * focal * math.tan(math.rad(currentFov) * 0.5)
        local targetFocal = (sensorWidth * 0.5) / math.tan(math.rad(targetFov) * 0.5)
        local okFocal, focalError = pcall(function() camera:SetCurrentFocalLength(targetFocal) end)
        if not okFocal then log('could not set camera focal length: ' .. tostring(focalError)) end
    end
    pcall(function() camera.FieldOfView = targetFov end)
    -- Match the normal player camera's post-process so the look does not change
    -- while flying. Fall back to disabling the freecam CineCamera's own
    -- post-process (heavy default depth of field) if the copy is rejected.
    local source = nil
    if U.valid(hiddenPawn) then source = U.field(hiddenPawn, 'CineCamera') end
    local matched = false
    if U.valid(source) then
        local okS, settings = pcall(function() return source.PostProcessSettings end)
        local okW, weight = pcall(function() return source.PostProcessBlendWeight end)
        if okS and settings ~= nil and type(weight) == 'number' then
            local okCopy = pcall(function() camera.PostProcessSettings = settings end)
            local okWeight = pcall(function() camera.PostProcessBlendWeight = weight end)
            matched = okCopy and okWeight
        end
    end
    if not matched then pcall(function() camera.PostProcessBlendWeight = 0.0 end) end
    if ppLogOnce == nil then
        ppLogOnce = matched and 'matched' or 'disabled'
        log('freecam post-process ' .. (matched and 'matched to player camera' or 'disabled (PPW 0)'))
    end
    return true
end

-- The game eases the player camera's own FieldOfView from ~90 back to ~110
-- over about 1.4 seconds after freecam is removed. The camera manager follows
-- that component exactly, so overriding the manager alone cannot stop the
-- exit zoom. Hold the player camera at the FOV captured on entry for a short
-- window while the game runs its transition, then stop touching it.
local exitGuard = {
    active = false,
    generation = 0,
    handle = nil,
    deadline = 0,
    targetFov = nil,
    targetFocal = nil,
    corrections = 0,
}

local function applyExitCamera(camera)
    if not U.valid(camera) or not exitGuard.active then return end
    local targetFov = exitGuard.targetFov
    if not targetFov then return end
    local targetFocal = exitGuard.targetFocal
    local fov = tonumber(U.field(camera, 'FieldOfView'))
    local focal = tonumber(U.field(camera, 'CurrentFocalLength'))
    local fovWrong = fov and math.abs(fov - targetFov) > 0.01
    local focalWrong = targetFocal and focal and math.abs(focal - targetFocal) > 0.0001
    if not (fovWrong or focalWrong) then return end
    local corrected = pcall(function()
        if focalWrong then camera.CurrentFocalLength = targetFocal end
        camera.FieldOfView = targetFov
    end)
    if corrected then
        exitGuard.corrections = exitGuard.corrections + 1
    end
end

local function cancelExitGuard()
    if exitGuard.handle then
        pcall(CancelDelayedAction, exitGuard.handle)
        exitGuard.handle = nil
    end
    exitGuard.active = false
    exitGuard.generation = exitGuard.generation + 1
end

local function startExitGuard()
    cancelExitGuard()
    if N.testDisableExitGuard then return end
    local targetFov = tonumber(normalFov)
    if not targetFov or targetFov <= 1 then return end
    local targetFocal = tonumber(normalFocal)
    exitGuard.targetFov = targetFov
    exitGuard.targetFocal = targetFocal
    exitGuard.deadline = os.clock() + 3.0
    exitGuard.corrections = 0
    exitGuard.active = true
    local generation = exitGuard.generation
    local handle
    handle = LoopInGameThreadWithDelay(33, function()
        local okGuard, errGuard = pcall(function()
        if generation ~= exitGuard.generation or not exitGuard.active then
            if handle then pcall(CancelDelayedAction, handle) end
            return
        end
        local current = state()
        local pawn = current.pawn
        if U.valid(pawn) and not current.pawnIsFreecam then
            applyExitCamera(U.field(pawn, 'CineCamera'))
        end
        if os.clock() >= exitGuard.deadline then
            if handle then pcall(CancelDelayedAction, handle) end
            exitGuard.handle = nil
            exitGuard.active = false
            log(string.format('exit camera held at player FOV %.2f across the game transition (%d corrections)',
                targetFov, exitGuard.corrections))
        end
        end)
        if not okGuard then log('exit camera guard error: ' .. tostring(errGuard)) end
    end)
    exitGuard.handle = handle
end

function N.enable()
    cancelExitGuard()
    if combat.active then
        N.disableCombat()
        log('disabled combat noclip before starting freecam noclip')
    end
    local current = state()
    if current.active then return true, 'Noclip is already on.' end
    local usable, reason = N.canUse()
    if not usable then return false, reason end
    local controller = current.controller
    local playerState = U.field(controller, 'PlayerState')
    local pawn = U.field(controller, 'Pawn')
    -- Measure the character's normal movement speed before the freecam takes
    -- over. Noclip's default flight speed is the selected preset (5x default)
    -- times this value.
    local movement = U.field(pawn, 'CharacterMovement')
    local measured = tonumber(U.field(movement, 'MaxWalkSpeed'))
    if (not measured or measured <= 0) and U.valid(movement) then
        local measuredOk, value = pcall(function() return movement:GetMaxSpeed() end)
        if measuredOk then measured = tonumber(value) end
    end
    if measured and measured > 0 then normalSpeed = measured end
    -- Remember the normal camera's focal length too. The freecam and the
    -- returning player camera both animate focal length; holding only
    -- FieldOfView leaves a small FOV mismatch during the exit transition.
    local playerCamera = U.field(pawn, 'CineCamera')
    local measuredFocal = tonumber(U.field(playerCamera, 'CurrentFocalLength'))
    if measuredFocal and measuredFocal > 0 then normalFocal = measuredFocal end
    -- Match the freecam's field of view to the camera we are looking through
    -- right now. The game's freecam starts near 40 degrees and eases to 90,
    -- while the normal player camera is about 110 - that difference is the
    -- visible zoom when toggling Noclip on and off.
    local cameraManager = U.field(controller, 'PlayerCameraManager')
    if U.valid(cameraManager) then
        local okFov, value = pcall(function() return cameraManager:GetFOVAngle() end)
        local measuredFov = okFov and tonumber(value) or nil
        if measuredFov and measuredFov > 1 then normalFov = measuredFov end
    end
    local spawn = U.field(playerState, 'F_SpawnFreecam_Server')
    if not spawn then
        return false, 'This game build does not expose its freecam function.'
    end
    local location, rotation, pawnLocation = spawnTransform(controller, pawn)
    local ok, err = pcall(spawn, playerState, location, rotation)
    if not ok then
        log('spawn failed: ' .. tostring(err))
        return false, 'Could not start noclip: ' .. tostring(err)
    end
    boostReset()
    hidePlayerForFreecam(pawn)
    startFreecamCameraGuard()
    local distance = U.distance(location, pawnLocation)
    log(string.format('spawn requested at (%.1f, %.1f, %.1f) distance-from-pawn=%s',
        tonumber(location.X) or 0, tonumber(location.Y) or 0, tonumber(location.Z) or 0,
        tostring(distance)))
    log(string.format('normal walk speed=%s; default flight speed=%s (%.1fx)',
        tostring(normalSpeed or 'unmeasured'),
        tostring((normalSpeed or 600.0) * speedMultiplier),
        speedMultiplier))
    log(string.format('player camera FOV=%s; freecam FOV target=%s',
        tostring(normalFov or 'unknown'), tostring(normalFov or 90.0)))
    local spawned = state().freecam
    if U.valid(spawned) then
        local applied, applyError = applyFreecamCamera(spawned, normalFov or 90.0)
        if not applied then log('could not pre-configure freecam camera: ' .. tostring(applyError)) end
    end
    return true, string.format('Noclip on at %.0fx speed. Mouse to look, W A S D to fly, hold R for a 2x boost.',
        speedMultiplier)
end

function N.disable()
    local current = state()
    if not current.active then return true, 'Noclip is already off.' end
    local controller = current.controller
    local playerState = U.field(controller, 'PlayerState') or current.playerState
    if not U.valid(playerState) then return false, 'Player state is unavailable.' end
    local remove = U.field(playerState, 'F_RemoveFreecam_Server')
    if not remove then
        return false, 'This game build does not expose freecam removal.'
    end
    local freecam = current.freecam
    local location, rotation = { X = 0, Y = 0, Z = 0 }, { Pitch = 0, Yaw = 0, Roll = 0 }
    -- Noclip is camera-as-player: on exit the character is placed where the
    -- freecam currently is, facing the same way. The freecam's transform is
    -- the "Spawn Transform" consumed by F_RemoveFreecam_Server.
    local okLocation, value = pcall(function() return freecam:K2_GetActorLocation() end)
    if okLocation and value then location = value end
    local okRotation, value2 = pcall(function() return freecam:K2_GetActorRotation() end)
    if okRotation and value2 then rotation = value2 end
    startExitGuard()
    local ok, err = pcall(remove, playerState, location, rotation)
    if not ok then
        cancelExitGuard()
        log('remove failed: ' .. tostring(err))
        return false, 'Could not stop noclip: ' .. tostring(err)
    end
    restoreHiddenPlayer()
    cancelFreecamCameraGuard()
    local afterRemove = state()
    if U.valid(afterRemove.pawn) and not afterRemove.pawnIsFreecam then
        pcall(function() afterRemove.pawn:SetActorHiddenInGame(false) end)
        applyExitCamera(U.field(afterRemove.pawn, 'CineCamera'))
    end
    boostReset()
    log('remove requested')
    return true, 'Noclip off. Back to your character.'
end

function N.toggle()
    if N.isActive() then return N.disable() end
    return N.enable()
end

local function objectKey(object)
    local ok, address = pcall(function() return object:GetAddress() end)
    return U.text(object:GetFullName()) .. '@' .. tostring(ok and address or '')
end

hidePlayerForFreecam = function(pawn)
    if not U.valid(pawn) then return end
    if hiddenPawn ~= nil and hiddenPawnKey ~= nil then
        local okName, name = pcall(function() return U.text(pawn:GetFullName()) end)
        if okName and name ~= hiddenPawnKey then restoreHiddenPlayer() end
    end
    hiddenPawn = pawn
    local okN, name = pcall(function() return U.text(pawn:GetFullName()) end)
    hiddenPawnKey = okN and name or nil
    pcall(function() pawn:SetActorHiddenInGame(true) end)
end

restoreHiddenPlayer = function()
    local pawn = hiddenPawn
    hiddenPawn, hiddenPawnKey = nil, nil
    if U.valid(pawn) then pcall(function() pawn:SetActorHiddenInGame(false) end) end
end

cancelFreecamCameraGuard = function()
    if freecamGuard.handle then
        pcall(CancelDelayedAction, freecamGuard.handle)
        freecamGuard.handle = nil
    end
    freecamGuard.active = false
    freecamGuard.generation = freecamGuard.generation + 1
end

startFreecamCameraGuard = function()
    cancelFreecamCameraGuard()
    if N.testDisableExitGuard then return end
    freecamGuard.deadline = os.clock() + 1.8
    freecamGuard.active = true
    local generation = freecamGuard.generation
    local handle
    handle = LoopInGameThreadWithDelay(80, function()
        local okGuard, errGuard = pcall(function()
            if generation ~= freecamGuard.generation or not freecamGuard.active then
                if handle then pcall(CancelDelayedAction, handle) end
                return
            end
            local current = state()
            if current.active and U.valid(current.freecam) then
                applyFreecamCamera(current.freecam, normalFov or 90.0)
            end
            if os.clock() >= freecamGuard.deadline or not current.active then
                if handle then pcall(CancelDelayedAction, handle) end
                freecamGuard.handle = nil
                freecamGuard.active = false
            end
        end)
        if not okGuard then log('freecam camera guard error: ' .. tostring(errGuard)) end
    end)
    freecamGuard.handle = handle
end

local function keyDown(controller, key)
    local ok, result = pcall(function() return controller:IsInputKeyDown(key) end)
    if not ok then
        if not boost.apiErrorLogged then
            boost.apiErrorLogged = true
            log('IsInputKeyDown is unavailable: ' .. tostring(result))
        end
        return false
    end
    return result == true
end

function N.updateBoost()
    -- When freecam is inactive, polling for it costs a controller lookup +
    -- FindFirstOf scan. Probe twice per second until a freecam appears, then
    -- run at full cadence while it is active.
    local now = os.clock()
    if not boost.active and now - (boost.lastProbe or 0) < 0.5 then return end
    boost.lastProbe = now
    local current = state()
    if not current.active then
        if boost.active then boostReset() end
        if hiddenPawn ~= nil then restoreHiddenPlayer() end
        if freecamGuard.active then cancelFreecamCameraGuard() end
        boost.freecamKey = nil
        boost.cameraKey = nil
        return
    end
    local freecam = current.freecam
    local controller = current.controller
    if not U.valid(controller) then return end
    local freecamKey = objectKey(freecam)
    if boost.active and boost.freecamKey ~= freecamKey then boostReset() end
    if boost.freecamKey ~= freecamKey then
        boost.freecamKey = freecamKey
        local spawnSpeed = tonumber(U.field(freecam, 'MoveSpeed'))
        local normal = tonumber(normalSpeed) or 600.0
        local target = normal * speedMultiplier
        local applied, setError = pcall(function() freecam.MoveSpeed = target end)
        if applied then
            boost.base = target
            log(string.format('freecam active; MoveSpeed %.1f -> %.1f (%.1fx normal %.1f)',
                spawnSpeed or 0, target, speedMultiplier, normal))
        else
            boost.base = spawnSpeed or 600.0
            log('freecam active; could not set default speed: ' .. tostring(setError))
        end
    end

    -- Once per spawned freecam: match its FOV to the player camera (removing
    -- the game's 40 -> 90 degree entry zoom and 90 -> 110 degree exit zoom) and
    -- disable its CineCamera post-process (the very wide aperture blurs the
    -- whole view). The game still handles camera movement, mouse look and input.
    if boost.cameraKey ~= freecamKey then
        local targetFov = tonumber(normalFov) or 90.0
        local ok, err = applyFreecamCamera(freecam, targetFov)
        if ok then
            boost.cameraKey = freecamKey
            log(string.format('freecam camera matched to player FOV %.2f', targetFov))
        else
            log('could not configure freecam camera: ' .. tostring(err))
        end
    end

    local held = N.testForceShift or keyDown(controller, boostKey)
    local speed = tonumber(U.field(freecam, 'MoveSpeed'))
    if held then
        if not boost.active then
            local base = speed
            if not base or base <= 0 then base = 600.0 end
            boost.active = true
            boost.base = base
            boost.applied = base * N.BOOST_MULTIPLIER
            local ok, err = pcall(function() freecam.MoveSpeed = boost.applied end)
            if not ok then
                boostReset()
                log('could not boost speed: ' .. tostring(err))
                return
            end
            log(string.format('Boost (R) ON: %.2f -> %.2f', boost.base, boost.applied))
        elseif speed and boost.applied and math.abs(speed - boost.applied) > 0.05 then
            -- The game's own scroll wheel changed our boosted speed. Treat the
            -- newly observed speed as the base and apply the multiplier again.
            boost.base = speed
            boost.applied = speed * N.BOOST_MULTIPLIER
            pcall(function() freecam.MoveSpeed = boost.applied end)
        end
    elseif boost.active then
        local base = boost.base
        local ok, err = pcall(function() freecam.MoveSpeed = base end)
        if not ok then log('could not restore speed: ' .. tostring(err)) end
        boostReset()
        log(string.format('Boost (R) OFF: restored %.2f', base or 0))
    end
end

-- ---------------------------------------------------------------------------
-- Combat noclip (fly as the actual character; weapons/spells/HUD stay active)
-- ---------------------------------------------------------------------------

local function isFreecam(pawn)
    if not U.valid(pawn) then return false end
    return U.text(pawn:GetFullName()):find('BP_Freecam_C', 1, true) ~= nil
end

local function once(delay, fn)
    local handle
    handle = LoopInGameThreadWithDelay(delay, function()
        if handle then pcall(CancelDelayedAction, handle) end
        local ok, err = pcall(fn)
        if not ok then log('scheduled combat action failed: ' .. tostring(err)) end
    end)
    return handle
end

function N.canUseCombat()
    local controller = localController()
    if not U.valid(controller) then return false, 'No local player is ready.' end
    local pawn = U.field(controller, 'Pawn')
    if not U.valid(pawn) then return false, 'Player pawn is not ready.' end
    local name = U.text(pawn:GetFullName())
    if name:find('BP_EmptyPawn', 1, true) or name:find('BP_TitleScreen', 1, true) then
        return false, 'Enter an offline game or host a session first.'
    end
    if name:find('BP_Freecam_C', 1, true) then
        -- Launching combat noclip from freecam switches modes automatically.
        return true, ''
    end
    local movement = U.field(pawn, 'CharacterMovement')
    if not U.valid(movement) then return false, 'Character movement is not available.' end
    local capsule = U.field(pawn, 'CapsuleComponent') or U.field(movement, 'CapsuleComponent')
    if not U.valid(capsule) then return false, 'Player collision capsule is not available.' end
    return true, ''
end

-- Real engine frame delta in seconds via UGameplayStatics.GetWorldDeltaSeconds.
-- The frame-synced driver uses it so each frame's translation and velocity
-- smoothing advance by exactly the rendered frame time (and respect time
-- dilation like the camera), instead of wall-clock os.clock() samples.
local deltaSecondsCdo = nil
local deltaSecondsFn = nil
local deltaSecondsLookupFailed = false
local function engineDeltaSeconds(contextObject)
    if deltaSecondsLookupFailed or not U.valid(contextObject) then return nil end
    if deltaSecondsFn == nil then
        if type(StaticFindObject) ~= 'function' then
            deltaSecondsLookupFailed = true
            return nil
        end
        local ok, class = pcall(StaticFindObject, '/Script/Engine.GameplayStatics')
        if not ok or not U.valid(class) then
            deltaSecondsLookupFailed = true
            return nil
        end
        local okCdo, cdo = pcall(function() return class:GetCDO() end)
        if not okCdo or not U.valid(cdo) then
            deltaSecondsLookupFailed = true
            return nil
        end
        local fn = U.field(cdo, 'GetWorldDeltaSeconds')
        if fn == nil then
            deltaSecondsLookupFailed = true
            return nil
        end
        deltaSecondsCdo, deltaSecondsFn = cdo, fn
    end
    local ok, value = pcall(deltaSecondsFn, deltaSecondsCdo, contextObject)
    if not ok then return nil end
    value = U.unwrap(value)
    if type(value) == 'number' and value == value then return value end
    return nil
end

local function clearCombatVelocity()
    combat.velocityX = 0.0
    combat.velocityY = 0.0
    combat.velocityZ = 0.0
end

local function resetCombatTracking()
    combat.active = false
    combat.pawn = nil
    combat.pawnKey = nil
    combat.movement = nil
    combat.capsule = nil
    combat.saved = {}
    combat.lastModeFix = 0
    combat.lastTick = 0
    combat.boostHeld = false
    combat.moveErrorLogged = false
    combat.targetSpeed = 0.0
    combat.forwardInput = 0
    combat.strafeInput = 0
    combat.verticalInput = 0
    combat.frameCount = 0
    combat.frameDtSum = 0.0
    combat.frameDtMax = 0.0
    clearCombatVelocity()
end

function N.resetCombatMotion()
    clearCombatVelocity()
end

local function enableCombatInternal(pawn)
    if combat.active then return true, 'Combat noclip is already on.' end
    if not U.valid(pawn) or isFreecam(pawn) then
        return false, 'Player character is not ready yet. Try again.'
    end
    local movement = U.field(pawn, 'CharacterMovement')
    local capsule = U.field(pawn, 'CapsuleComponent') or (movement and U.field(movement, 'CapsuleComponent'))
    if not U.valid(movement) or not U.valid(capsule) then
        return false, 'Player movement or collision is not available.'
    end

    local saved = {}
    local okActorCol, actorCol = pcall(function() return pawn:GetActorEnableCollision() == true end)
    saved.actorCollision = okActorCol and actorCol or true
    local okCapsuleCol, capsuleCol = pcall(function() return tonumber(capsule:GetCollisionEnabled()) end)
    saved.capsuleCollision = (okCapsuleCol and capsuleCol) or 3
    saved.maxFlySpeed = tonumber(U.field(movement, 'MaxFlySpeed')) or 600.0
    saved.braking = tonumber(U.field(movement, 'BrakingDecelerationFlying'))
    if saved.braking == nil then saved.braking = 0.0 end
    saved.movementMode = tonumber(U.field(movement, 'MovementMode')) or COMBAT_WALK_MODE
    -- Jump physics: Space is the game's jump key. Neutralizing JumpZVelocity
    -- and GravityScale stops ACharacter jump from switching to Falling while
    -- collision is off (verified live in research/v05-probe.md §2); Space and
    -- Left Ctrl remain explicit vertical inputs in updateCombat.
    saved.jumpZVelocity = tonumber(U.field(movement, 'JumpZVelocity'))
    saved.gravityScale = tonumber(U.field(movement, 'GravityScale'))
    saved.jumpMaxCount = tonumber(U.field(pawn, 'JumpMaxCount'))
    local walk = tonumber(U.field(movement, 'MaxWalkSpeed'))
    if (not walk or walk <= 0) then
        local okMax, valueMax = pcall(function() return movement:GetMaxSpeed() end)
        if okMax then walk = tonumber(valueMax) end
    end
    if not walk or walk <= 0 then walk = tonumber(normalSpeed) or 605.0 end

    combat.pawn = pawn
    combat.pawnKey = U.text(pawn:GetFullName())
    combat.movement = movement
    combat.capsule = capsule
    combat.saved = saved
    combat.normalWalkSpeed = walk
    combat.lastModeFix = 0
    combat.lastTick = os.clock()
    combat.modeFixes = 0
    combat.boostHeld = false
    combat.modeErrorLogged = false
    combat.moveErrorLogged = false
    combat.enabledAt = os.clock()
    combat.targetSpeed = walk * speedMultiplier
    combat.forwardInput = 0
    combat.strafeInput = 0
    combat.verticalInput = 0
    combat.frameCount = 0
    combat.frameDtSum = 0.0
    combat.frameDtMax = 0.0
    clearCombatVelocity()

    local target = walk * speedMultiplier
    -- The game's native Flying input ignores look pitch (yaw-only). Keep its
    -- own acceleration at zero and drive translation from the camera look
    -- vector in updateCombat instead.
    pcall(function() movement:StopMovementImmediately() end)
    pcall(function() movement.MaxFlySpeed = 0.0 end)
    pcall(function() movement.BrakingDecelerationFlying = COMBAT_BRAKING end)
    pcall(function() movement.JumpZVelocity = 0.0 end)
    pcall(function() movement.GravityScale = 0.0 end)
    pcall(function() pawn.JumpMaxCount = 0 end)
    pcall(function() pawn.bPressedJump = false end)
    local okCapsule, errCapsule = pcall(function() capsule:SetCollisionEnabled(0) end)
    local okActor, errActor = pcall(function() pawn:SetActorEnableCollision(false) end)
    local okMode, errMode = pcall(function() movement:SetMovementMode(COMBAT_FLY_MODE, 0) end)
    local modeNow = tonumber(U.field(movement, 'MovementMode'))
    if not okMode or modeNow ~= COMBAT_FLY_MODE then
        log('combat enable failed: mode=' .. tostring(modeNow) .. ' err=' .. tostring(errMode))
        if saved.jumpZVelocity then pcall(function() movement.JumpZVelocity = saved.jumpZVelocity end) end
        if saved.gravityScale then pcall(function() movement.GravityScale = saved.gravityScale end) end
        if saved.jumpMaxCount then pcall(function() pawn.JumpMaxCount = saved.jumpMaxCount end) end
        pcall(function() movement:SetMovementMode(saved.movementMode, 0) end)
        pcall(function() movement.MaxFlySpeed = saved.maxFlySpeed end)
        pcall(function() movement.BrakingDecelerationFlying = saved.braking end)
        pcall(function() capsule:SetCollisionEnabled(saved.capsuleCollision) end)
        pcall(function() pawn:SetActorEnableCollision(saved.actorCollision) end)
        resetCombatTracking()
        return false, 'Could not start Combat Noclip on this pawn.'
    end
    if not okCapsule or not okActor then
        log('combat collision disable warning: capsule=' .. tostring(errCapsule) .. ' actor=' .. tostring(errActor))
    end
    combat.active = true
    local collisionNow = '?'
    local okColRead, colRead = pcall(function() return capsule:GetCollisionEnabled() end)
    if okColRead then collisionNow = tostring(colRead) end
    log(string.format(
        'combat noclip ON pawn=%s mode=%s collision=%s/%s walk=%.1f fly=%.1f braking=%.1f cameraFlight=1 frameLoop=%d',
        combat.pawnKey, tostring(modeNow), collisionNow,
        tostring(okActor), walk, target, COMBAT_BRAKING, frameLoopActive and 1 or 0))
    return true, string.format(
        'Combat Noclip on at %.0fx. Hold W to fly where you look (including up/down), A/D strafe, Space up, Left Ctrl down, hold R for 2x. Weapons and spells stay active. Jump is suppressed while flying.',
        speedMultiplier)
end

function N.enableCombat(retryCount)
    if combat.active then return true, 'Combat noclip is already on.' end
    local usable, reason = N.canUseCombat()
    if not usable then return false, reason end
    retryCount = tonumber(retryCount) or 0
    local controller = localController()
    local pawn = controller and U.field(controller, 'Pawn')
    if U.valid(pawn) and isFreecam(pawn) then
        if retryCount == 0 then
            local offOk, offMessage = N.disable()
            if not offOk then return false, offMessage end
        end
        local after = localController()
        local afterPawn = after and U.field(after, 'Pawn')
        if U.valid(afterPawn) and not isFreecam(afterPawn) then
            return enableCombatInternal(afterPawn)
        end
        if retryCount >= 24 then
            log('freecam exit pending; giving up combat noclip switch')
            return false, 'Could not leave freecam yet. Try Combat Noclip again.'
        end
        if retryCount == 0 then
            log('freecam exit pending; waiting for freecam to release')
        end
        -- Only poll the controller pawn here; never resend freecam removal or
        -- restart the exit guard from inside this retry loop.
        once(150, function()
            local ok, message = N.enableCombat(retryCount + 1)
            if not ok or retryCount + 1 >= 24 then
                log('scheduled combat enable ok=' .. tostring(ok) .. ' message=' .. tostring(message))
            end
        end)
        return true, 'Noclip off. Switching to Combat Noclip...'
    end
    return enableCombatInternal(pawn)
end

function N.disableCombat()
    if not combat.active then return true, 'Combat noclip is already off.' end
    local pawn, movement, capsule = combat.pawn, combat.movement, combat.capsule
    local saved = combat.saved
    local errors = {}
    local updates = combat.frameCount or 0
    local avgFrame = updates > 0 and ((combat.frameDtSum or 0.0) / updates) or 0.0
    local maxFrame = combat.frameDtMax or 0.0
    clearCombatVelocity()
    if U.valid(pawn) then
        -- Restore collision before movement mode so a character that flew below
        -- the floor recovers upward (verified in research/v04-probe.md §4.4).
        if U.valid(capsule) then
            local target = tonumber(saved.capsuleCollision) or 3
            local ok, err = pcall(function() capsule:SetCollisionEnabled(target) end)
            if not ok then errors[#errors + 1] = 'capsule collision: ' .. tostring(err) end
        end
        local targetActor = saved.actorCollision
        if targetActor == nil then targetActor = true end
        local okA, errA = pcall(function() pawn:SetActorEnableCollision(targetActor) end)
        if not okA then errors[#errors + 1] = 'actor collision: ' .. tostring(errA) end
        if U.valid(movement) then
            local jumpZ = tonumber(saved.jumpZVelocity) or 840.0
            pcall(function() movement.JumpZVelocity = jumpZ end)
            local gravity = tonumber(saved.gravityScale) or 1.25
            pcall(function() movement.GravityScale = gravity end)
            local jumpMax = tonumber(saved.jumpMaxCount) or 1
            pcall(function() pawn.JumpMaxCount = jumpMax end)
            pcall(function() pawn.bPressedJump = false end)
            pcall(function() pawn.JumpCurrentCount = 0 end)
            local mode = tonumber(saved.movementMode) or COMBAT_WALK_MODE
            if mode == COMBAT_FLY_MODE then mode = COMBAT_WALK_MODE end
            local okM, errM = pcall(function() movement:SetMovementMode(mode, 0) end)
            if not okM then
                errors[#errors + 1] = 'movement mode: ' .. tostring(errM)
                pcall(function() movement:SetMovementMode(COMBAT_WALK_MODE, 0) end)
            end
            pcall(function() movement:StopMovementImmediately() end)
            local maxFly = tonumber(saved.maxFlySpeed) or 600.0
            pcall(function() movement.MaxFlySpeed = maxFly end)
            local braking = tonumber(saved.braking) or 0.0
            pcall(function() movement.BrakingDecelerationFlying = braking end)
        end
    else
        log('combat noclip pawn no longer valid; clearing state')
    end
    resetCombatTracking()
    log(string.format('combat noclip off updates=%d avgFrame=%.2fms maxFrame=%.2fms driver=%s',
        updates, avgFrame * 1000.0, maxFrame * 1000.0, frameLoopActive and 'frame' or 'delay16'))
    if #errors > 0 then
        log('combat restore warnings: ' .. table.concat(errors, '; '))
        return false, 'Combat noclip off, but some values could not be restored: ' .. table.concat(errors, '; ')
    end
    return true, 'Combat noclip off. Back to your character.'
end

function N.toggleCombat()
    if combat.active then return N.disableCombat() end
    return N.enableCombat()
end

function N.updateCombat()
    if not combat.active then return end
    local controller = localController()
    local pawn = combat.pawn
    if not U.valid(controller) or not U.valid(pawn) then
        log('combat noclip ended: player pawn is no longer valid')
        resetCombatTracking()
        return
    end
    local currentPawn = U.field(controller, 'Pawn')
    if not U.valid(currentPawn) or U.text(currentPawn:GetFullName()) ~= combat.pawnKey then
        log('combat noclip ended: controller pawn changed')
        resetCombatTracking()
        return
    end
    local movement = combat.movement
    if not U.valid(movement) then
        movement = U.field(pawn, 'CharacterMovement')
        combat.movement = movement
    end
    if not U.valid(movement) then return end
    local now = os.clock()
    local engineDt = engineDeltaSeconds(pawn)
    local dt = engineDt
    if dt == nil then
        dt = combat.lastTick > 0 and (now - combat.lastTick) or 0.0
    end
    combat.dtSource = engineDt ~= nil and 'engine' or 'clock'
    if dt ~= dt or dt < 0 then dt = 0.0 end
    if dt > COMBAT_MAX_FRAME_DT then dt = COMBAT_MAX_FRAME_DT end
    combat.lastTick = now
    combat.frameCount = (combat.frameCount or 0) + 1
    combat.frameDtSum = (combat.frameDtSum or 0.0) + dt
    if dt > (combat.frameDtMax or 0.0) then combat.frameDtMax = dt end

    -- If Space (Jump) pushed the game into Falling, restore Flying once per
    -- state change; never continuously call SetMovementMode at high frequency.
    local mode = tonumber(U.field(movement, 'MovementMode'))
    if mode ~= COMBAT_FLY_MODE and now - (combat.lastModeFix or 0) >= 0.15 then
        pcall(function() movement:StopMovementImmediately() end)
        pcall(function() pawn.bPressedJump = false end)
        pcall(function() pawn.JumpCurrentCount = 0 end)
        local ok, err = pcall(function() movement:SetMovementMode(COMBAT_FLY_MODE, 0) end)
        combat.lastModeFix = now
        if ok then
            combat.modeFixes = (combat.modeFixes or 0) + 1
            if combat.modeFixes <= 4 then
                log('combat noclip restored flight mode (' .. tostring(mode) .. ' -> 5)')
            end
        elseif not combat.modeErrorLogged then
            combat.modeErrorLogged = true
            log('combat noclip could not restore flight mode: ' .. tostring(err))
        end
    end

    -- Keep the engine's own yaw-only Flying input neutralized (MaxFlySpeed 0)
    -- while our camera-look translation below drives the character.
    local currentSpeed = tonumber(U.field(movement, 'MaxFlySpeed'))
    if not currentSpeed or math.abs(currentSpeed) > 0.001 then
        pcall(function() movement.MaxFlySpeed = 0.0 end)
    end

    -- Speed preset + R boost define our camera-flight speed.
    local held = N.testForceShift or keyDown(controller, boostKey)
    local base = tonumber(combat.normalWalkSpeed) or 605.0
    local target = base * speedMultiplier * (held and N.BOOST_MULTIPLIER or 1)
    combat.targetSpeed = target
    if held ~= combat.boostHeld then
        combat.boostHeld = held
        if held then
            log(string.format('Combat boost (R) ON: %.2f -> %.2f', base * speedMultiplier, target))
        else
            log(string.format('Combat boost (R) OFF: restored %.2f', target))
        end
    end

    -- Camera-look flight: W/S move along the full view direction (pitch and
    -- yaw, so looking up/down flies up/down), A/D strafe horizontally, and
    -- Space/Left Ctrl stay explicit vertical inputs. The look vector comes
    -- from the live camera so movement follows where the crosshair points.
    local forwardInput = (keyDown(controller, forwardKey) and 1 or 0)
        - (keyDown(controller, backKey) and 1 or 0)
        + ((N.testForceForward and 1 or 0) - (N.testForceBack and 1 or 0))
    local strafeInput = (keyDown(controller, rightKey) and 1 or 0)
        - (keyDown(controller, leftKey) and 1 or 0)
        + ((N.testForceRight and 1 or 0) - (N.testForceLeft and 1 or 0))
    local verticalInput = ((N.testForceUp or keyDown(controller, upKey)) and 1 or 0)
        - ((N.testForceDown or keyDown(controller, downKey)) and 1 or 0)
    forwardInput = math.max(-1, math.min(1, forwardInput))
    strafeInput = math.max(-1, math.min(1, strafeInput))
    verticalInput = math.max(-1, math.min(1, verticalInput))
    combat.forwardInput = forwardInput
    combat.strafeInput = strafeInput
    combat.verticalInput = verticalInput

    local pitch, yaw = combat.lookPitch or 0.0, combat.lookYaw or 0.0
    local rotationSource = U.field(controller, 'PlayerCameraManager')
    local haveRotation = false
    if U.valid(rotationSource) then
        local okRot, rotation = pcall(function() return rotationSource:GetCameraRotation() end)
        if okRot then
            local p, y = U.rotation(rotation)
            if p and y then pitch, yaw = math.rad(p), math.rad(y); haveRotation = true end
        end
    end
    if not haveRotation then
        local okRot, rotation = pcall(function() return controller:GetControlRotation() end)
        if okRot then
            local p, y = U.rotation(rotation)
            if p and y then pitch, yaw = math.rad(p), math.rad(y); haveRotation = true end
        end
    end
    combat.lookPitch, combat.lookYaw = pitch, yaw

    local cosPitch, sinPitch = math.cos(pitch), math.sin(pitch)
    local cosYaw, sinYaw = math.cos(yaw), math.sin(yaw)
    local fx, fy, fz = cosPitch * cosYaw, cosPitch * sinYaw, sinPitch
    local mx = fx * forwardInput + (-sinYaw) * strafeInput
    local my = fy * forwardInput + cosYaw * strafeInput
    local mz = fz * forwardInput + verticalInput
    local magnitude = math.sqrt(mx * mx + my * my + mz * mz)
    local targetVx, targetVy, targetVz = 0.0, 0.0, 0.0
    if magnitude > 0.0001 then
        local scale = target / magnitude
        targetVx, targetVy, targetVz = mx * scale, my * scale, mz * scale
    end

    local moving = magnitude > 0.0001
    local response = moving and COMBAT_MOVE_RESPONSE or COMBAT_STOP_RESPONSE
    local alpha = 1.0 - math.exp(-response * dt)
    combat.velocityX = combat.velocityX + (targetVx - combat.velocityX) * alpha
    combat.velocityY = combat.velocityY + (targetVy - combat.velocityY) * alpha
    combat.velocityZ = combat.velocityZ + (targetVz - combat.velocityZ) * alpha
    local speedNow = math.sqrt(
        combat.velocityX * combat.velocityX
        + combat.velocityY * combat.velocityY
        + combat.velocityZ * combat.velocityZ)
    if speedNow < COMBAT_STOP_EPSILON and not moving then
        clearCombatVelocity()
        speedNow = 0.0
    end

    if speedNow >= COMBAT_STOP_EPSILON then
        local okLoc, loc = pcall(function() return pawn:K2_GetActorLocation() end)
        local x, y, z
        if okLoc then x, y, z = U.point(loc) end
        if x then
            local okMove, errMove = pcall(function()
                pawn:K2_SetActorLocation({
                    X = x + combat.velocityX * dt,
                    Y = y + combat.velocityY * dt,
                    Z = z + combat.velocityZ * dt,
                }, false, {}, true)
            end)
            if not okMove and not combat.moveErrorLogged then
                combat.moveErrorLogged = true
                log('combat camera flight failed: ' .. tostring(errMove))
            end
        end
    end
end

function N.getCombatDebug()
    return {
        active = combat.active == true,
        speed = combat.targetSpeed or 0.0,
        vx = combat.velocityX or 0.0,
        vy = combat.velocityY or 0.0,
        vz = combat.velocityZ or 0.0,
        pitch = math.deg(combat.lookPitch or 0.0),
        yaw = math.deg(combat.lookYaw or 0.0),
        forward = combat.forwardInput or 0,
        strafe = combat.strafeInput or 0,
        vertical = combat.verticalInput or 0,
        driver = frameLoopActive and 'frame' or 'delay16',
        dtSource = combat.dtSource or 'none',
        updates = combat.frameCount or 0,
        avgDt = (combat.frameCount or 0) > 0 and ((combat.frameDtSum or 0.0) / combat.frameCount) or 0.0,
        maxDt = combat.frameDtMax or 0.0,
    }
end

return N
