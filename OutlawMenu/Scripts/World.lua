-- Outlaw Menu - world controls for Far Far West 0.4.0.2 (CL 5353, UE 5.8).
--
-- Verified mechanisms this module relies on (research/v03-probe.md §1, §2,
-- §3.5, §3.6):
--   * A live BP_BlendableAtmosphere_* actor exposes the scalar/boolean fields
--     rain, FogDensity, CloudsAlpha, sunHeight, sunSize,
--     directionalLightIntensity, directionalLightVolumetricIntensity,
--     postProcessTemp, StormExtinction, fogHeight and the LinearColor structs
--     directionalLightColor / postProcessColorTint. Calling the zero-argument
--     F_Update and F_UpdateFog Blueprint functions applies the edits to the
--     composed directional light, fog, sky, rain Niagara and post process
--     components. rain=false needs one extra F_Update tick to settle, so the
--     module schedules a follow-up update from tick().
--   * Props spawn in front of the local player through
--     BP_PlayerState_C.F_SpawnActor_Server(class, transform, owner, 0) (or
--     F_SpawnActorForLocalClient(class, transform)). Both return nil; the new
--     actor is found by diffing FindAllOf(classShort) before/after, with a
--     short pending-resolution window for delayed creation.
--   * BP_PlayerBullet_* actors expose bulletColor (LinearColor).
--   * SkeletalMeshComponent has no bone-scale / bone-transform setter on this
--     build, so Giant Heads cannot be implemented faithfully and is reported
--     as unavailable instead of faking a whole-body scale.
--   * No dedicated ribbon/trail class exists. Rainbow Trail is therefore an
--     honest color-tint approximation: while enabled, tick() cycles the
--     bulletColor of live player bullet actors and restores the original
--     colors when turned off.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local W = {}

local atan2 = math.atan2 or math.atan

local ATMO_REASON = 'Atmosphere actor is not available in this world.'
local GIANT_HEADS_REASON = 'Giant Heads is not available on this game build (no bone-scale setter).'
local TITLE_REASON = 'Enter an offline game or host a session first.'

local WEATHER_LABELS = {
    normal = 'Normal',
    rain = 'Rain',
    storm = 'Storm',
    fog = 'Fog',
    clear = 'Clear',
}
local WEATHER_SET = { normal = true, rain = true, storm = true, fog = true, clear = true }

local TIME_LABELS = {
    default = 'Default',
    day = 'Day',
    dusk = 'Dusk',
    night = 'Night',
}
local TIME_SET = { default = true, day = true, dusk = true, night = true }

-- Prop catalog: verified live classes plus loaded BP_PhysicObject_* classes
-- from the v0.3 probe. All use the /Game/Meshes/PhysicObjects/<Class>.<Class>_C
-- pattern except ClockTrain under /Game/Meshes/Props.
local PROP_CATALOG = {
    { id = 'chair', label = 'Chair', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Chair.BP_PhysicObject_Chair_C' },
    { id = 'chair_rocking', label = 'Rocking Chair', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_ChairRocking.BP_PhysicObject_ChairRocking_C' },
    { id = 'stool', label = 'Stool', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Stool.BP_PhysicObject_Stool_C' },
    { id = 'mug', label = 'Mug', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Mug.BP_PhysicObject_Mug_C' },
    { id = 'bottle_a', label = 'Bottle', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_BottleA.BP_PhysicObject_BottleA_C' },
    { id = 'skull_a', label = 'Skull', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Skull_A.BP_PhysicObject_Skull_A_C' },
    { id = 'candle', label = 'Candle', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Candle.BP_PhysicObject_Candle_C' },
    { id = 'scarecrow', label = 'Scarecrow', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Scarecrow.BP_PhysicObject_Scarecrow_C' },
    { id = 'book_a', label = 'Book', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Book_A.BP_PhysicObject_Book_A_C' },
    { id = 'bucket', label = 'Bucket', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Bucket.BP_PhysicObject_Bucket_C' },
    { id = 'shovel', label = 'Shovel', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Shovel.BP_PhysicObject_Shovel_C' },
    { id = 'toolbox', label = 'Toolbox', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Toolbox.BP_PhysicObject_Toolbox_C' },
    { id = 'bowl_metal', label = 'Metal Bowl', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_BowlMetal.BP_PhysicObject_BowlMetal_C' },
    { id = 'clock_train', label = 'Clock Train', path = '/Game/Meshes/Props/BP_ClockTrain.BP_ClockTrain_C' },
}
local catalogById = {}
for _, entry in ipairs(PROP_CATALOG) do
    catalogById[entry.id] = entry
end

local MAX_TRACKED_PROPS = 30
local SPAWN_RESOLVE_SECONDS = 1.0
local SPAWN_DISTANCE = 150
local SPAWN_HEIGHT_OFFSET = 20

local BULLET_CLASS_TTL = 10
local RAINBOW_HUE_SPEED = 0.35
local RAINBOW_SATURATION = 0.45
local RAINBOW_VALUE = 1.0

-- Module state
local weather = 'normal'
local timeOfDay = 'default'
local currentIndex = 1

local atmoCache = { actor = nil, key = nil, worldKey = nil, fullName = nil }
local snapshot = nil
local pendingAtmoUpdates = 0

local tracked = {}
local pendingSpawns = {}

local rainbow = { on = false, available = true, reason = '' }
local pendingRainbow = false
local pendingRainbowTryAt = 0
local pendingRainbowAttempts = 0
local trailOriginals = {}
local trailVerified = false
local trailLogged = false
local trailClassCache = { stamp = nil, list = {} }

-- ---------------------------------------------------------------------------
-- Throttled logging
-- ---------------------------------------------------------------------------

local loggedOnce = {}
local throttledAt = {}

local function log(message)
    U.log('[World] ' .. tostring(message))
end

local function logOnce(key, message)
    if loggedOnce[key] then return end
    loggedOnce[key] = true
    log(message)
end

local function logThrottled(key, message, seconds)
    local now = os.clock()
    local last = throttledAt[key]
    if last and (now - last) < (seconds or 1) then return end
    throttledAt[key] = now
    log(message)
end

-- ---------------------------------------------------------------------------
-- Generic object helpers
-- ---------------------------------------------------------------------------

local function num(value)
    if type(value) == 'number' then return value end
    if value == nil then return nil end
    local ok, result = pcall(function() return tonumber(value) end)
    if ok and result ~= nil then return result end
    local unwrapped = U.unwrap(value)
    if type(unwrapped) == 'number' then return unwrapped end
    return nil
end

local function fullNameOf(object)
    if not U.valid(object) then return '' end
    local ok, full = pcall(function() return object:GetFullName() end)
    if ok and type(full) == 'string' then return full end
    return ''
end

local function identityOf(object)
    local full = fullNameOf(object)
    local address
    local ok, value = pcall(function() return object:GetAddress() end)
    if ok and value ~= nil then address = tostring(value) end
    if full ~= '' and address then return address .. '|' .. full end
    if full ~= '' then return full end
    if address then return address end
    return nil
end

local function worldKeyOf(object)
    if not U.valid(object) then return nil end
    local okW, world = pcall(function() return object:GetWorld() end)
    if not okW or not U.valid(world) then return nil end
    local okA, address = pcall(function() return world:GetAddress() end)
    if okA and address ~= nil then return 'addr:' .. tostring(address) end
    local okN, name = pcall(function() return world:GetFullName() end)
    if okN and type(name) == 'string' and name ~= '' then return 'name:' .. name end
    return nil
end

local function localController()
    local ok, controller = pcall(function() return UEHelpers.GetPlayerController() end)
    if ok and U.valid(controller) then return controller end
    if type(FindAllOf) == 'function' then
        local okList, list = pcall(FindAllOf, 'PlayerController')
        if okList and type(list) == 'table' then
            for _, candidate in ipairs(list) do
                local okLocal, isLocal = pcall(function() return candidate:IsLocalPlayerController() end)
                if okLocal and isLocal == true then return candidate end
            end
        end
    end
    return nil
end

local function context()
    local controller = localController()
    local pawn, playerState
    if U.valid(controller) then
        pawn = U.field(controller, 'Pawn')
        playerState = U.field(controller, 'PlayerState')
    end
    if not U.valid(pawn) and U.valid(playerState) then
        local okPawn, value = pcall(function() return playerState:GetPawn() end)
        if okPawn and U.valid(value) then pawn = value end
    end
    if not U.valid(playerState) and U.valid(pawn) then
        playerState = U.field(pawn, 'PlayerState')
    end
    local worldKey = worldKeyOf(pawn) or worldKeyOf(playerState)
    return {
        controller = controller,
        pawn = pawn,
        playerState = playerState,
        worldKey = worldKey,
    }
end

local function isTitleScreenPawn(pawn)
    if not U.valid(pawn) then return true end
    local full = fullNameOf(pawn)
    if full == '' then return false end
    local lower = full:lower()
    if lower:find('emptypawn', 1, true) or lower:find('titlescreen', 1, true) then
        return true
    end
    return false
end

-- UE4SS exposes reflected UFunctions as callable userdata/table wrappers, so
-- type(value) is not reliably 'function'; detect callable wrappers instead.
local function isCallable(value)
    if type(value) == 'function' then return true end
    if value == nil or not U.usable(value) then return false end
    local meta = getmetatable(value)
    if type(meta) == 'table' and meta.__call ~= nil then return true end
    local ok, className = pcall(function()
        local class = value:GetClass()
        if not class then return nil end
        local okName, name = pcall(function() return class:GetFName():ToString() end)
        return okName and name or nil
    end)
    return ok and className == 'Function'
end

local function getFunction(object, name)
    if not U.usable(object) then return nil end
    local value = U.field(object, name)
    if isCallable(value) then return value end
    return nil
end

local function clampIndex()
    local count = #PROP_CATALOG
    if count <= 0 then return 0 end
    currentIndex = ((currentIndex - 1) % count) + 1
    return currentIndex
end

-- ---------------------------------------------------------------------------
-- Reflected scalar / LinearColor reads and writes
-- ---------------------------------------------------------------------------

local function readScalar(actor, prop)
    local ok, value = pcall(function() return actor[prop] end)
    if not ok then return nil end
    if type(value) == 'number' or type(value) == 'boolean' then return value end
    local unwrapped = U.unwrap(value)
    if type(unwrapped) == 'number' or type(unwrapped) == 'boolean' then return unwrapped end
    return nil
end

local function readColor(actor, prop)
    if not U.usable(actor) then return nil end
    local ok, r, g, b, a = pcall(function()
        local struct = actor[prop]
        if struct == nil then return nil end
        return num(struct.R), num(struct.G), num(struct.B), num(struct.A)
    end)
    if not ok or r == nil or g == nil or b == nil then return nil end
    return { R = r, G = g, B = b, A = a or 1.0 }
end

local function copyColor(color)
    if type(color) ~= 'table' then return nil end
    local r, g, b, a = num(color.R), num(color.G), num(color.B), num(color.A)
    if not r or not g or not b then return nil end
    return { R = r, G = g, B = b, A = a or 1.0 }
end

local function writeScalar(actor, prop, value)
    if type(value) ~= 'number' and type(value) ~= 'boolean' then
        return false, 'invalid value'
    end
    local ok, err = pcall(function() actor[prop] = value end)
    if not ok then return false, tostring(err) end
    local after = readScalar(actor, prop)
    if after == nil then return true, nil end
    if type(after) == 'boolean' or type(value) == 'boolean' then
        if after ~= value then
            return false, 'readback ' .. tostring(after) .. ' ~= ' .. tostring(value)
        end
        return true, nil
    end
    local tolerance = math.max(1e-3, math.abs(value) * 1e-4)
    if math.abs(after - value) > tolerance then
        return false, 'readback ' .. tostring(after) .. ' ~= ' .. tostring(value)
    end
    return true, nil
end

-- LinearColor struct fields must be written back to the owning actor after
-- mutating the Lua struct copy (UE4SS struct copy pattern).
local function writeColor(actor, prop, color)
    local r, g, b, a = num(color and color.R), num(color and color.G), num(color and color.B), num(color and color.A)
    if not r or not g or not b then return false, 'invalid color' end
    if not a then a = 1.0 end
    local ok, err = pcall(function()
        local struct = actor[prop]
        if struct == nil then error('struct unavailable') end
        struct.R = r
        struct.G = g
        struct.B = b
        struct.A = a
        actor[prop] = struct
    end)
    if not ok then return false, tostring(err) end
    local after = readColor(actor, prop)
    if after then
        if math.abs(after.R - r) > 1e-2 or math.abs(after.G - g) > 1e-2
            or math.abs(after.B - b) > 1e-2 or math.abs(after.A - a) > 1e-2 then
            return false, string.format('readback (%.3f,%.3f,%.3f,%.3f)', after.R, after.G, after.B, after.A)
        end
    end
    return true, nil
end

local function writeColorDirect(actor, prop, r, g, b, a)
    local ok, err = pcall(function()
        local struct = actor[prop]
        if struct == nil then error(prop .. ' unavailable') end
        struct.R = r
        struct.G = g
        struct.B = b
        struct.A = a
        actor[prop] = struct
    end)
    if not ok then return false, tostring(err) end
    return true, nil
end

-- ---------------------------------------------------------------------------
-- Atmosphere / weather / time of day
-- ---------------------------------------------------------------------------

local SCALAR_FIELDS = {
    'rain',
    'FogDensity',
    'CloudsAlpha',
    'sunHeight',
    'sunSize',
    'directionalLightIntensity',
    'directionalLightVolumetricIntensity',
    'postProcessTemp',
    'StormExtinction',
    'fogHeight',
}
-- Fields the presets actually overwrite; every apply starts from the snapshot
-- values of these fields so presets never accumulate.
local APPLY_SCALAR_FIELDS = {
    'rain',
    'FogDensity',
    'CloudsAlpha',
    'sunHeight',
    'sunSize',
    'directionalLightIntensity',
    'postProcessTemp',
}
local COLOR_FIELDS = { 'directionalLightColor', 'postProcessColorTint' }

-- Verified values from the game's own AFTERNOON / SUNSET / NIGHT atmosphere
-- presets (research/v03-probe.md §1.3).
local TIME_PRESETS = {
    day = {
        scalars = {
            sunHeight = 35,
            sunSize = 2048,
            directionalLightIntensity = 4.0,
            postProcessTemp = 8000,
            FogDensity = 0.02,
            CloudsAlpha = 0.5,
        },
        colors = {
            directionalLightColor = { R = 1.0, G = 0.93, B = 0.88, A = 1.0 },
            postProcessColorTint = { R = 0.3854, G = 0.3251, B = 0.3051, A = 1.0 },
        },
    },
    dusk = {
        scalars = {
            sunHeight = -4,
            sunSize = 4096,
            directionalLightIntensity = 6.0,
            postProcessTemp = 10000,
            FogDensity = 0.4,
            CloudsAlpha = 0.0,
        },
        colors = {
            directionalLightColor = { R = 1.0, G = 0.68, B = 0.38, A = 1.0 },
            postProcessColorTint = { R = 0.3177, G = 0.2106, B = 0.1548, A = 1.0 },
        },
    },
    night = {
        scalars = {
            sunHeight = -20,
            sunSize = 2048,
            directionalLightIntensity = 8.0,
            postProcessTemp = 7000,
            FogDensity = 1.5,
            CloudsAlpha = 1.0,
        },
        colors = {
            directionalLightColor = { R = 0.30, G = 0.38, B = 0.68, A = 1.0 },
            postProcessColorTint = { R = 0.2437, G = 0.3245, B = 0.5521, A = 1.0 },
        },
    },
}

local function findAtmosphere(worldKey)
    if type(FindAllOf) ~= 'function' then return nil end
    local ok, actors = pcall(FindAllOf, 'Actor')
    if not ok or type(actors) ~= 'table' then return nil end
    for _, actor in ipairs(actors) do
        if U.valid(actor) then
            local full = fullNameOf(actor)
            if full ~= '' and full:find('BP_BlendableAtmosphere', 1, true)
                and not full:find('Default__', 1, true) then
                local actorWorld = worldKeyOf(actor)
                if actorWorld ~= nil and actorWorld == worldKey then
                    return actor, full
                end
            end
        end
    end
    return nil
end

local function resolveAtmosphere(c)
    c = c or context()
    local worldKey = c.worldKey
    if not worldKey then
        atmoCache.actor = nil
        atmoCache.key = nil
        atmoCache.worldKey = nil
        atmoCache.fullName = nil
        atmoCache.missWorldKey = nil
        atmoCache.missAt = nil
        return nil, nil, nil
    end
    local cached = atmoCache.actor
    if cached ~= nil and atmoCache.worldKey == worldKey and U.valid(cached) then
        if worldKeyOf(cached) == worldKey then
            return cached, atmoCache.key, worldKey
        end
    end
    -- Remember a failed lookup for a world for a few seconds: without this
    -- every menu render and diagnostics snapshot rescanned every actor on maps
    -- that have no BP_BlendableAtmosphere actor.
    if atmoCache.missWorldKey == worldKey and atmoCache.missAt ~= nil then
        local age = os.clock() - atmoCache.missAt
        if age >= 0 and age < 8.0 then return nil, nil, worldKey end
    end
    local actor, full = findAtmosphere(worldKey)
    if actor then
        atmoCache.actor = actor
        atmoCache.worldKey = worldKey
        atmoCache.fullName = full
        atmoCache.key = identityOf(actor) or full
        atmoCache.missWorldKey = nil
        atmoCache.missAt = nil
        return actor, atmoCache.key, worldKey
    end
    atmoCache.actor = nil
    atmoCache.key = nil
    atmoCache.worldKey = nil
    atmoCache.fullName = nil
    atmoCache.missWorldKey = worldKey
    atmoCache.missAt = os.clock()
    return nil, nil, worldKey
end

local function captureSnapshot(actor, worldKey)
    local snap = {
        key = identityOf(actor),
        actor = actor,
        worldKey = worldKey,
        fullName = fullNameOf(actor),
        scalars = {},
        colors = {},
        skippedScalars = {},
        skippedColors = {},
    }
    for _, prop in ipairs(SCALAR_FIELDS) do
        local value = readScalar(actor, prop)
        if value ~= nil then
            snap.scalars[prop] = value
        else
            snap.skippedScalars[#snap.skippedScalars + 1] = prop
        end
    end
    for _, prop in ipairs(COLOR_FIELDS) do
        local color = readColor(actor, prop)
        if color then
            snap.colors[prop] = color
        else
            snap.skippedColors[#snap.skippedColors + 1] = prop
        end
    end
    if #snap.skippedScalars > 0 then
        logOnce('snapshot-scalar', 'atmosphere fields unavailable at snapshot: ' .. table.concat(snap.skippedScalars, ','))
    end
    if #snap.skippedColors > 0 then
        logOnce('snapshot-color', 'atmosphere colors unavailable at snapshot: ' .. table.concat(snap.skippedColors, ','))
    end
    log('captured atmosphere snapshot ' .. tostring(snap.fullName))
    return snap
end

local function snapshotMatches(snap, actor, worldKey)
    if not snap or not actor then return false end
    if not U.valid(snap.actor) then return false end
    if snap.worldKey ~= worldKey then return false end
    local key = identityOf(actor)
    if not key or not snap.key or key ~= snap.key then return false end
    return true
end

local function ensureSnapshot(actor, worldKey)
    if not snapshotMatches(snapshot, actor, worldKey) then
        snapshot = captureSnapshot(actor, worldKey)
    end
    return snapshot
end

local function callAtmosphereUpdates(actor)
    if not U.valid(actor) then return false, 'atmosphere actor is not valid' end
    local errors = {}
    for _, fnName in ipairs({ 'F_Update', 'F_UpdateFog' }) do
        local fn = getFunction(actor, fnName)
        if fn then
            local ok, err = pcall(function() fn(actor) end)
            if not ok then errors[#errors + 1] = fnName .. ': ' .. tostring(err) end
        else
            errors[#errors + 1] = fnName .. ' unavailable'
        end
    end
    if #errors > 0 then return false, table.concat(errors, ' | ') end
    return true, nil
end

-- Start from the captured snapshot, apply the time preset, then the weather
-- overlay on top. weather='normal' adds no overlay; time='default' keeps the
-- snapshot values.
local function buildAtmosphereTarget(snap)
    local target = { scalars = {}, colors = {} }
    for _, prop in ipairs(APPLY_SCALAR_FIELDS) do
        if snap.scalars[prop] ~= nil then target.scalars[prop] = snap.scalars[prop] end
    end
    if target.scalars.rain == nil then target.scalars.rain = false end
    for _, prop in ipairs(COLOR_FIELDS) do
        if snap.colors[prop] then target.colors[prop] = copyColor(snap.colors[prop]) end
    end

    local preset = TIME_PRESETS[timeOfDay]
    if preset then
        for prop, value in pairs(preset.scalars) do
            target.scalars[prop] = value
        end
        for prop, color in pairs(preset.colors) do
            if target.colors[prop] then target.colors[prop] = copyColor(color) end
        end
    end

    if weather == 'clear' then
        target.scalars.rain = false
        target.scalars.FogDensity = 0.02
        target.scalars.CloudsAlpha = 0.0
    elseif weather == 'rain' then
        target.scalars.rain = true
        target.scalars.FogDensity = 1.1
        target.scalars.CloudsAlpha = 0.8
        if target.scalars.directionalLightIntensity then
            target.scalars.directionalLightIntensity = target.scalars.directionalLightIntensity * 0.75
        end
        if target.scalars.postProcessTemp then
            target.scalars.postProcessTemp = target.scalars.postProcessTemp - 1000
        end
    elseif weather == 'storm' then
        target.scalars.rain = true
        target.scalars.FogDensity = 2.2
        target.scalars.CloudsAlpha = 1.0
        if target.scalars.directionalLightIntensity then
            target.scalars.directionalLightIntensity = target.scalars.directionalLightIntensity * 0.45
        end
        target.scalars.postProcessTemp = 6000
    elseif weather == 'fog' then
        target.scalars.rain = false
        target.scalars.FogDensity = 2.6
        target.scalars.CloudsAlpha = 0.9
        if target.scalars.directionalLightIntensity then
            target.scalars.directionalLightIntensity = target.scalars.directionalLightIntensity * 0.6
        end
    end
    return target
end

local function applyAtmosphereInternal(actor, worldKey, reason)
    if not U.valid(actor) then return false, 'atmosphere actor is not valid' end
    local snap = ensureSnapshot(actor, worldKey)
    local target = buildAtmosphereTarget(snap)
    local failures = {}
    for _, prop in ipairs(APPLY_SCALAR_FIELDS) do
        local value = target.scalars[prop]
        if value ~= nil then
            local ok, err = writeScalar(actor, prop, value)
            if not ok then failures[#failures + 1] = prop .. ': ' .. tostring(err) end
        end
    end
    for _, prop in ipairs(COLOR_FIELDS) do
        local color = target.colors[prop]
        if color ~= nil then
            local ok, err = writeColor(actor, prop, color)
            if not ok then failures[#failures + 1] = prop .. ': ' .. tostring(err) end
        end
    end
    local callOk, callErr = callAtmosphereUpdates(actor)
    if not callOk then failures[#failures + 1] = callErr end
    pendingAtmoUpdates = 1
    local rain = readScalar(actor, 'rain')
    local fog = readScalar(actor, 'FogDensity')
    if #failures > 0 then
        local detail = table.concat(failures, '; ')
        logThrottled('apply-fail', 'apply failed weather=' .. weather .. ' time=' .. timeOfDay .. ' err=' .. detail, 1)
        return false, detail
    end
    logThrottled('apply', string.format('applied weather=%s time=%s rain=%s FogDensity=%s%s',
        weather, timeOfDay, tostring(rain), tostring(fog),
        reason and (' [' .. tostring(reason) .. ']') or ''), 0.4)
    return true, nil
end

local function resetAtmosphereInternal()
    local c = context()
    local atmo, atmoKey, worldKey = resolveAtmosphere(c)
    local hadChanges = snapshot ~= nil or weather ~= 'normal' or timeOfDay ~= 'default'
    weather = 'normal'
    timeOfDay = 'default'
    pendingAtmoUpdates = 0
    if not atmo then
        snapshot = nil
        if hadChanges then
            logThrottled('reset-unavailable', 'reset skipped: ' .. ATMO_REASON, 1)
            return false, ATMO_REASON
        end
        return true, 'Atmosphere reset.'
    end
    local snap = snapshot
    snapshot = nil
    local snapKey = atmoKey or identityOf(atmo)
    if snap and U.valid(atmo) and snap.worldKey == worldKey and snap.key == snapKey then
        local failures = {}
        for _, prop in ipairs(SCALAR_FIELDS) do
            local value = snap.scalars[prop]
            if value ~= nil then
                local ok, err = writeScalar(atmo, prop, value)
                if not ok then failures[#failures + 1] = prop .. ': ' .. tostring(err) end
            end
        end
        for _, prop in ipairs(COLOR_FIELDS) do
            local color = snap.colors[prop]
            if color then
                local ok, err = writeColor(atmo, prop, color)
                if not ok then failures[#failures + 1] = prop .. ': ' .. tostring(err) end
            end
        end
        local callOk, callErr = callAtmosphereUpdates(atmo)
        if not callOk then failures[#failures + 1] = callErr end
        if #failures > 0 then
            local detail = table.concat(failures, '; ')
            logThrottled('reset-fail', 'atmosphere restore failed: ' .. detail, 1)
            return false, 'Could not restore atmosphere: ' .. detail
        end
        local rain = readScalar(atmo, 'rain')
        local fog = readScalar(atmo, 'FogDensity')
        pendingAtmoUpdates = 1
        log('atmosphere reset to original snapshot (rain=' .. tostring(rain) .. ' FogDensity=' .. tostring(fog) .. ')')
        return true, 'Atmosphere reset.'
    end
    if hadChanges then
        log('atmosphere reset (no captured snapshot for this world)')
    end
    return true, 'Atmosphere reset.'
end

-- Detect atmosphere actor / world changes and reapply active presets on the
-- new actor (capturing its own original snapshot first).
local function syncAtmosphere(c)
    local previousWorld = atmoCache.worldKey
    local previousKey = atmoCache.key
    local atmo, atmoKey, worldKey = resolveAtmosphere(c)
    local changed = previousWorld ~= worldKey or previousKey ~= atmoKey
    if not atmo then
        if snapshot then
            local stale = not U.valid(snapshot.actor)
            if not stale and worldKey ~= nil and snapshot.worldKey ~= nil and snapshot.worldKey ~= worldKey then
                stale = true
            end
            if stale then
                snapshot = nil
                pendingAtmoUpdates = 0
            end
        end
        return nil, nil
    end
    if snapshot and not snapshotMatches(snapshot, atmo, worldKey) then
        snapshot = nil
        pendingAtmoUpdates = 0
    end
    if changed and (weather ~= 'normal' or timeOfDay ~= 'default') then
        if not snapshot then snapshot = captureSnapshot(atmo, worldKey) end
        local ok, err = applyAtmosphereInternal(atmo, worldKey, 'world-change')
        if ok then
            logThrottled('reapply-world', string.format('reapplied weather=%s time=%s after world/actor change', weather, timeOfDay), 1)
        else
            logThrottled('reapply-world-fail', 'reapply failed after world/actor change: ' .. tostring(err), 2)
        end
    elseif changed and weather == 'normal' and timeOfDay == 'default' then
        pendingAtmoUpdates = 0
    end
    return atmo, worldKey
end

local function setWeatherInternal(id)
    if type(id) ~= 'string' then return false, 'Unknown weather option.' end
    local normalized = id:match('^%s*(.-)%s*$'):lower()
    if not WEATHER_SET[normalized] then return false, 'Unknown weather option.' end
    local c = context()
    local atmo, atmoKey, worldKey = resolveAtmosphere(c)
    if not atmo then return false, ATMO_REASON end
    local previous = weather
    weather = normalized
    local ok, err = applyAtmosphereInternal(atmo, worldKey, 'weather')
    if not ok then
        weather = previous
        applyAtmosphereInternal(atmo, worldKey, 'revert')
        return false, 'Could not apply weather: ' .. tostring(err)
    end
    return true, 'Weather: ' .. (WEATHER_LABELS[normalized] or normalized) .. '.'
end

local function setTimeOfDayInternal(id)
    if type(id) ~= 'string' then return false, 'Unknown time of day option.' end
    local normalized = id:match('^%s*(.-)%s*$'):lower()
    if not TIME_SET[normalized] then return false, 'Unknown time of day option.' end
    local c = context()
    local atmo, atmoKey, worldKey = resolveAtmosphere(c)
    if not atmo then return false, ATMO_REASON end
    local previous = timeOfDay
    timeOfDay = normalized
    local ok, err = applyAtmosphereInternal(atmo, worldKey, 'time')
    if not ok then
        timeOfDay = previous
        applyAtmosphereInternal(atmo, worldKey, 'revert')
        return false, 'Could not apply time of day: ' .. tostring(err)
    end
    return true, 'Time of day: ' .. (TIME_LABELS[normalized] or normalized) .. '.'
end

-- ---------------------------------------------------------------------------
-- Props
-- ---------------------------------------------------------------------------

local function findProp(id)
    if type(id) == 'number' then
        local index = tonumber(id)
        if U.integer(index) and index >= 1 and index <= #PROP_CATALOG then
            return PROP_CATALOG[index]
        end
        return nil
    end
    if type(id) ~= 'string' then return nil end
    local trimmed = id:match('^%s*(.-)%s*$')
    if trimmed == '' then return nil end
    local entry = catalogById[trimmed] or catalogById[trimmed:lower()]
    if entry then return entry end
    local lower = trimmed:lower()
    for _, item in ipairs(PROP_CATALOG) do
        if item.label:lower() == lower then return item end
    end
    return nil
end

local function resolveClass(path)
    if type(path) ~= 'string' or path == '' then return nil end
    if type(StaticFindObject) == 'function' then
        local ok, cls = pcall(StaticFindObject, path)
        if ok and U.usable(cls) then return cls end
    end
    if type(LoadAsset) == 'function' then
        local okLoad, loadErr = pcall(LoadAsset, path)
        if not okLoad then
            logThrottled('loadasset:' .. path, 'LoadAsset failed for ' .. path .. ': ' .. tostring(loadErr), 5)
        end
        if type(StaticFindObject) == 'function' then
            local ok2, cls2 = pcall(StaticFindObject, path)
            if ok2 and U.usable(cls2) then return cls2 end
        end
    end
    return nil
end

-- Returns a key -> actor map of live non-Default__ actors of the class in the
-- requested world (null worldKey matches any world).
local function classActorKeys(classShort, worldKey)
    local keys = {}
    if type(FindAllOf) ~= 'function' or classShort == nil or classShort == '' then
        return keys
    end
    local ok, list = pcall(FindAllOf, classShort)
    if not ok or type(list) ~= 'table' then return keys end
    for _, actor in ipairs(list) do
        if U.valid(actor) then
            local full = fullNameOf(actor)
            if full ~= '' and not full:find('Default__', 1, true) then
                local actorWorld = worldKeyOf(actor)
                if worldKey == nil or actorWorld == nil or actorWorld == worldKey then
                    local key = identityOf(actor)
                    if key and not keys[key] then keys[key] = actor end
                end
            end
        end
    end
    return keys
end

local function makeTransform(x, y, z, yaw)
    return {
        Translation = { X = x, Y = y, Z = z },
        Rotation = { Pitch = 0, Yaw = yaw, Roll = 0 },
        Scale3D = { X = 1, Y = 1, Z = 1 },
    }
end

local function trackedKeyExists(key)
    if not key then return false end
    for _, item in ipairs(tracked) do
        if item.key == key then return true end
    end
    return false
end

local function trackActor(actor, key, worldKey, entry, classShort)
    if #tracked >= MAX_TRACKED_PROPS then return false end
    tracked[#tracked + 1] = {
        actor = actor,
        key = key,
        worldKey = worldKey,
        classShort = classShort,
        id = entry.id,
        label = entry.label,
    }
    return true
end

local function pruneTracked(worldKey)
    local kept = {}
    for _, item in ipairs(tracked) do
        local keep = false
        if U.valid(item.actor) then
            if worldKey == nil then
                keep = true
            elseif item.worldKey == nil or item.worldKey == worldKey then
                local currentWorld = worldKeyOf(item.actor)
                if currentWorld == nil or currentWorld == worldKey then keep = true end
            end
        end
        if keep then kept[#kept + 1] = item end
    end
    tracked = kept
end

local function resolvePendingSpawns(now, worldKey)
    if #pendingSpawns == 0 then return end
    local remaining = {}
    for _, pending in ipairs(pendingSpawns) do
        local resolved = false
        if worldKey ~= nil then
            local scanWorldKey = pending.worldKey or worldKey
            local current = classActorKeys(pending.classShort, scanWorldKey)
            for key, actor in pairs(current) do
                if not pending.before[key] and not trackedKeyExists(key) then
                    if trackActor(actor, key, scanWorldKey, pending.entry, pending.classShort) then
                        log(string.format('spawn resolved label=%s actor=%s',
                            tostring(pending.entry.label), fullNameOf(actor)))
                    else
                        logThrottled('pending-cap', 'spawn limit reached while resolving pending spawn', 5)
                    end
                    resolved = true
                    break
                end
            end
        end
        if not resolved then
            if now < pending.expires then
                remaining[#remaining + 1] = pending
            else
                logThrottled('pending-expire:' .. tostring(pending.entry.id),
                    'spawn was not resolved for ' .. tostring(pending.entry.label) .. ' (no new actor appeared)', 5)
            end
        end
    end
    pendingSpawns = remaining
end

local function spawnPropInternal(entry)
    if not entry then return false, 'Unknown prop.' end
    local c = context()
    if not U.valid(c.controller) or not U.valid(c.pawn) or not U.valid(c.playerState)
        or isTitleScreenPawn(c.pawn) then
        return false, TITLE_REASON
    end
    local worldKey = c.worldKey
    pruneTracked(worldKey)
    resolvePendingSpawns(os.clock(), worldKey)
    if #tracked >= MAX_TRACKED_PROPS then
        return false, string.format('Spawn limit reached (%d props). Clear spawned props first.', MAX_TRACKED_PROPS)
    end
    local class = resolveClass(entry.path)
    if not class then
        logThrottled('prop-class:' .. entry.id, 'could not resolve class ' .. entry.path, 5)
        return false, 'Could not load the ' .. entry.label .. ' prop class.'
    end

    local pawn = c.pawn
    local okLoc, loc = pcall(function() return pawn:K2_GetActorLocation() end)
    local x, y, z
    if okLoc then x, y, z = U.point(loc) end
    if not x then return false, 'Player location is unavailable.' end

    local fx, fy = 0, 0
    local okFwd, fwd = pcall(function() return pawn:GetActorForwardVector() end)
    if okFwd and fwd then
        local px, py = U.point(fwd)
        fx, fy = px or 0, py or 0
    end
    local length = math.sqrt(fx * fx + fy * fy)
    if length < 0.001 then
        local okRot, rot = pcall(function() return pawn:K2_GetActorRotation() end)
        local _, yaw = U.rotation(rot)
        if yaw then
            local radians = math.rad(yaw)
            fx, fy = math.cos(radians), math.sin(radians)
            length = 1
        end
    end
    if length < 0.001 then fx, fy, length = 1, 0, 1 end

    local targetX = x + (fx / length) * SPAWN_DISTANCE
    local targetY = y + (fy / length) * SPAWN_DISTANCE
    local targetZ = z + SPAWN_HEIGHT_OFFSET
    local yaw = math.deg(atan2(fy, fx))

    local classShort = tostring(entry.path):match('([%w_]+_C)$')
    if not classShort then
        local okName, name = pcall(function() return class:GetFName():ToString() end)
        if okName and type(name) == 'string' and name ~= '' then classShort = name end
    end
    if not classShort then return false, 'Prop class name is unavailable.' end

    local beforeKeys = classActorKeys(classShort, worldKey)
    local ps = c.playerState
    local okCall, callErr = false, nil
    local serverFn = getFunction(ps, 'F_SpawnActor_Server')
    if serverFn then
        okCall, callErr = pcall(function()
            ps:F_SpawnActor_Server(class, makeTransform(targetX, targetY, targetZ, yaw), pawn, 0)
        end)
        if not okCall then
            logThrottled('spawn-server', 'F_SpawnActor_Server failed: ' .. tostring(callErr), 2)
        end
    end
    if not okCall then
        local localFn = getFunction(ps, 'F_SpawnActorForLocalClient')
        if localFn then
            okCall, callErr = pcall(function()
                ps:F_SpawnActorForLocalClient(class, makeTransform(targetX, targetY, targetZ, yaw))
            end)
        elseif callErr == nil then
            callErr = 'no spawn function is exposed on the PlayerState'
        end
    end
    if not okCall then
        logThrottled('spawn-call:' .. entry.id, 'spawn call failed for ' .. entry.id .. ': ' .. tostring(callErr), 2)
        return false, 'Could not spawn ' .. entry.label .. ': ' .. tostring(callErr)
    end

    local afterKeys = classActorKeys(classShort, worldKey)
    local createdKey, createdActor = nil, nil
    for key, actor in pairs(afterKeys) do
        if not beforeKeys[key] and not trackedKeyExists(key) then
            createdKey, createdActor = key, actor
            break
        end
    end
    if createdKey and trackActor(createdActor, createdKey, worldKey, entry, classShort) then
        log(string.format('spawn ok label=%s actor=%s pos=(%.1f,%.1f,%.1f)',
            entry.label, fullNameOf(createdActor), targetX, targetY, targetZ))
        return true, 'Spawned ' .. entry.label .. ' in front of you.'
    end

    pendingSpawns[#pendingSpawns + 1] = {
        entry = entry,
        classShort = classShort,
        before = beforeKeys,
        worldKey = worldKey,
        expires = os.clock() + SPAWN_RESOLVE_SECONDS,
    }
    log(string.format('spawn requested label=%s path=%s pos=(%.1f,%.1f,%.1f)',
        entry.label, entry.path, targetX, targetY, targetZ))
    return true, 'Spawn requested for ' .. entry.label .. '.'
end

local function clearPropsInternal()
    local cleared, failed = 0, 0
    for _, item in ipairs(tracked) do
        local actor = item.actor
        if U.valid(actor) then
            local ok, err = pcall(function() actor:K2_DestroyActor() end)
            if ok then
                cleared = cleared + 1
            else
                failed = failed + 1
                logThrottled('destroy-err', 'destroy failed: ' .. tostring(err), 2)
            end
        end
    end
    local dropped = #pendingSpawns
    tracked = {}
    pendingSpawns = {}
    if failed > 0 then
        log(string.format('clear ok=false cleared=%d failed=%d pendingDropped=%d', cleared, failed, dropped))
        return false, string.format('Cleared %d spawned props; %d failed to destroy.', cleared, failed)
    end
    log(string.format('clear ok=true cleared=%d pendingDropped=%d', cleared, dropped))
    return true, string.format('Cleared %d spawned props.', cleared)
end

local function propStepInternal(delta)
    local amount = tonumber(delta)
    if not U.integer(amount) then return false, 'Invalid prop step.' end
    local count = #PROP_CATALOG
    if count == 0 then return false, 'No props are available.' end
    currentIndex = ((currentIndex - 1 + amount) % count) + 1
    local entry = PROP_CATALOG[currentIndex]
    return true, 'Selected prop: ' .. entry.label .. ' (' .. currentIndex .. '/' .. count .. ').'
end

local function propSpawnIdInternal(id)
    local entry = findProp(id)
    if not entry then return false, 'Unknown prop.' end
    return spawnPropInternal(entry)
end

local function propSpawnSelectedInternal()
    local count = #PROP_CATALOG
    if count == 0 then return false, 'No props are available.' end
    currentIndex = ((currentIndex - 1) % count) + 1
    local entry = PROP_CATALOG[currentIndex]
    if not entry then return false, 'No prop is selected.' end
    return spawnPropInternal(entry)
end

-- ---------------------------------------------------------------------------
-- Rainbow Trail (bulletColor tint approximation)
-- ---------------------------------------------------------------------------

local function hsvToRgb(h, s, v)
    h = h % 1
    local i = math.floor(h * 6)
    local f = h * 6 - i
    local p = v * (1 - s)
    local q = v * (1 - f * s)
    local t = v * (1 - (1 - f) * s)
    i = i % 6
    if i == 0 then return v, t, p
    elseif i == 1 then return q, v, p
    elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v
    elseif i == 4 then return t, p, v
    else return v, p, q end
end

local function discoverBulletClasses(now)
    local cache = trailClassCache
    if cache.stamp ~= nil then
        local age = now - cache.stamp
        local ttl = (#cache.list > 0) and BULLET_CLASS_TTL or 2
        if age >= 0 and age < ttl then return cache.list end
    end
    local list, set = {}, {}
    local function addShort(short)
        if short and short:match('^BP_PlayerBullet') and not set[short] then
            set[short] = true
            list[#list + 1] = short
        end
    end
    if type(FindAllOf) == 'function' then
        local ok, classes = pcall(FindAllOf, 'Class')
        if ok and type(classes) == 'table' then
            for _, classObject in ipairs(classes) do
                if U.usable(classObject) then
                    local okName, full = pcall(function() return classObject:GetFullName() end)
                    if okName and type(full) == 'string'
                        and full:find('/Game/Items/Assets/BP_PlayerBullet', 1, true) then
                        addShort(full:match('([%w_]+_C)$'))
                    end
                end
            end
        end
    end
    if #list == 0 and type(FindAllOf) == 'function' then
        -- FindAllOf('Class') returns nil on this build (0.4.0.2/UE4SS v3.0.1),
        -- so fall back to discovering the pooled bullet classes from the live
        -- BP_PlayerBullet_* actors themselves.
        local ok, actors = pcall(FindAllOf, 'Actor')
        if ok and type(actors) == 'table' then
            for _, actor in ipairs(actors) do
                if U.valid(actor) then
                    local okClass, classObject = pcall(function() return actor:GetClass() end)
                    if okClass and U.usable(classObject) then
                        local okName, full = pcall(function() return classObject:GetFullName() end)
                        if okName and type(full) == 'string'
                            and full:find('/Game/Items/Assets/BP_PlayerBullet', 1, true) then
                            addShort(full:match('([%w_]+_C)$'))
                        end
                    end
                end
            end
        else
            logThrottled('bullet-classes-scan', 'bullet class discovery failed: ' .. tostring(actors), 10)
        end
    end
    table.sort(list)
    cache.stamp = now
    cache.list = list
    if #list == 0 then
        logThrottled('bullet-classes-empty', 'no BP_PlayerBullet classes discovered yet', 30)
    end
    return list
end

local function forEachBullet(worldKey, visit)
    local classes = discoverBulletClasses(os.clock())
    local seen = {}
    local count = 0
    for _, short in ipairs(classes) do
        local ok, actors = pcall(FindAllOf, short)
        if ok and type(actors) == 'table' then
            for _, actor in ipairs(actors) do
                if U.valid(actor) then
                    local full = fullNameOf(actor)
                    if full ~= '' and not full:find('Default__', 1, true)
                        and full:find('BP_PlayerBullet', 1, true) then
                        local actorWorld = worldKeyOf(actor)
                        if actorWorld ~= nil and actorWorld == worldKey then
                            local key = identityOf(actor)
                            if key and not seen[key] then
                                seen[key] = true
                                count = count + 1
                                if visit(actor, key, count) == false then return count end
                            end
                        end
                    end
                end
            end
        end
    end
    return count
end

local function pruneTrailOriginals(worldKey)
    for key, original in pairs(trailOriginals) do
        local keep = U.valid(original.actor)
        if keep and worldKey ~= nil then
            if original.worldKey ~= nil and original.worldKey ~= worldKey then
                keep = false
            elseif keep then
                local currentWorld = worldKeyOf(original.actor)
                if currentWorld ~= nil and currentWorld ~= worldKey then keep = false end
            end
        end
        if not keep then trailOriginals[key] = nil end
    end
end

local function restoreTrailColors()
    local restored, failed = 0, 0
    for key, original in pairs(trailOriginals) do
        local actor, color = original.actor, original.color
        if U.valid(actor) and color then
            local r, g, b, a = num(color.R), num(color.G), num(color.B), num(color.A)
            if r and g and b then
                local ok, err = writeColorDirect(actor, 'bulletColor', r, g, b, a or 1.0)
                if ok then
                    restored = restored + 1
                else
                    failed = failed + 1
                    logThrottled('rainbow-restore:' .. tostring(key), 'could not restore bulletColor: ' .. tostring(err), 5)
                end
            end
        end
        trailOriginals[key] = nil
    end
    return restored, failed
end

local function failRainbow(reason)
    rainbow.on = false
    rainbow.available = false
    rainbow.reason = tostring(reason or 'Rainbow Trail is not available on this game build.')
    trailVerified = false
    trailLogged = false
    restoreTrailColors()
    logThrottled('rainbow-fail', 'rainbow trail disabled: ' .. rainbow.reason, 2)
end

local function rainbowApplyPass(now)
    local c = context()
    local worldKey = c.worldKey
    if not worldKey then return true, nil end
    pruneTrailOriginals(worldKey)
    local hue = (now * RAINBOW_HUE_SPEED) % 1
    local r, g, b = hsvToRgb(hue, RAINBOW_SATURATION, RAINBOW_VALUE)
    local touched = 0
    local failure = nil
    local sample = nil
    forEachBullet(worldKey, function(actor, key)
        local original = trailOriginals[key]
        if not original or original.worldKey ~= worldKey or not U.valid(original.actor) then
            local color = readColor(actor, 'bulletColor')
            if not color then
                failure = 'bulletColor is not readable on this game build.'
                return false
            end
            original = { actor = actor, key = key, worldKey = worldKey, color = color }
            trailOriginals[key] = original
        end
        local alpha = num(original.color.A) or 1.0
        local ok, err = writeColorDirect(actor, 'bulletColor', r, g, b, alpha)
        if not ok then
            if U.valid(actor) then
                failure = 'bulletColor assignment failed: ' .. tostring(err)
                return false
            end
            trailOriginals[key] = nil
            return true
        end
        touched = touched + 1
        if not trailVerified then
            local after = readColor(actor, 'bulletColor')
            if not after or math.abs(after.R - r) > 0.01 or math.abs(after.G - g) > 0.01
                or math.abs(after.B - b) > 0.01 then
                failure = 'bulletColor did not keep the tint value on this game build.'
                return false
            end
            trailVerified = true
            sample = after
        end
        return true
    end)
    if failure then
        failRainbow(failure)
        return false, failure
    end
    if touched > 0 and not trailLogged then
        trailLogged = true
        log(string.format('rainbow trail active: tinting %d bullet actors (sample R=%.2f G=%.2f B=%.2f hue=%.2f)',
            touched, sample and sample.R or r, sample and sample.G or g, sample and sample.B or b, hue))
    end
    return true, nil
end

local function turnOnRainbow()
    local c = context()
    if not U.valid(c.controller) or not U.valid(c.pawn) or not c.worldKey or isTitleScreenPawn(c.pawn) then
        return false, TITLE_REASON
    end
    rainbow.available = true
    rainbow.reason = ''
    rainbow.on = true
    pendingRainbow = false
    trailVerified = false
    trailLogged = false
    local ok, failure = rainbowApplyPass(os.clock())
    if not ok then
        if rainbow.reason == '' then rainbow.reason = tostring(failure) end
        return false, rainbow.reason
    end
    return true, 'Rainbow Trail: ON (bullet trail tint).'
end

local function turnOffRainbow()
    local wasOn = rainbow.on == true
    rainbow.on = false
    pendingRainbow = false
    trailVerified = false
    trailLogged = false
    local restored, failed = restoreTrailColors()
    if wasOn then
        log(string.format('rainbow trail off restored=%d failed=%d', restored, failed))
    end
    return true, 'Rainbow Trail: OFF.'
end

local function toggleInternal(id)
    if type(id) ~= 'string' then return false, 'Unknown world toggle.' end
    local normalized = id:match('^%s*(.-)%s*$'):lower()
    if normalized == 'giantheads' then
        -- Verified: SkeletalMeshComponent has no bone-scale or bone-transform
        -- setter on 0.4.0.2. Never fake this with a whole-body scale.
        return false, GIANT_HEADS_REASON
    end
    if normalized == 'rainbowtrail' then
        if rainbow.on then return turnOffRainbow() end
        return turnOnRainbow()
    end
    return false, 'Unknown world toggle.'
end

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------

local function buildState()
    local c = context()
    local atmo = resolveAtmosphere(c)
    pruneTracked(c.worldKey)
    local index = clampIndex()
    local trailAvailable = rainbow.available == true
    return {
        available = atmo ~= nil,
        reason = atmo ~= nil and '' or ATMO_REASON,
        weather = weather,
        timeOfDay = timeOfDay,
        toggles = {
            giantHeads = {
                label = 'Giant Heads',
                on = false,
                available = false,
                reason = GIANT_HEADS_REASON,
            },
            rainbowTrail = {
                label = 'Rainbow Trail',
                on = rainbow.on == true,
                available = trailAvailable,
                reason = trailAvailable and '' or tostring(rainbow.reason or 'Rainbow Trail is not available.'),
            },
        },
        props = {
            items = PROP_CATALOG,
            index = index,
            selected = PROP_CATALOG[index],
            spawnedCount = #tracked,
        },
    }
end

local worldStateCache = { value = nil, at = -100, ttl = 1.25 }

function W.invalidateState()
    worldStateCache.value = nil
    worldStateCache.at = -100
end

function W.state(force)
    local now = os.clock()
    if not force and worldStateCache.value ~= nil then
        local age = now - worldStateCache.at
        if age >= 0 and age < worldStateCache.ttl then return worldStateCache.value end
    end
    local ok, result = pcall(buildState)
    local state
    if ok and type(result) == 'table' then
        state = result
    else
        logThrottled('state-error', 'state failed: ' .. tostring(result), 5)
        local index = clampIndex()
        local trailAvailable = rainbow.available == true
        state = {
            available = false,
            reason = ATMO_REASON,
            weather = weather,
            timeOfDay = timeOfDay,
            toggles = {
                giantHeads = { label = 'Giant Heads', on = false, available = false, reason = GIANT_HEADS_REASON },
                rainbowTrail = {
                    label = 'Rainbow Trail',
                    on = rainbow.on == true,
                    available = trailAvailable,
                    reason = trailAvailable and '' or tostring(rainbow.reason or 'Rainbow Trail is not available.'),
                },
            },
            props = {
                items = PROP_CATALOG,
                index = index,
                selected = PROP_CATALOG[index],
                spawnedCount = #tracked,
            },
        }
    end
    worldStateCache.value = state
    worldStateCache.at = now
    return state
end

-- ---------------------------------------------------------------------------
-- Tick (called by main every ~150 ms on the game thread)
-- ---------------------------------------------------------------------------

local function tickInternal()
    -- Fast idle exit: ordinary gameplay with default weather/time and no
    -- props or rainbow activity needs no controller/world scans at all.
    if pendingAtmoUpdates == 0 and weather == 'normal' and timeOfDay == 'default'
        and not rainbow.on and not pendingRainbow
        and #tracked == 0 and #pendingSpawns == 0 then
        return
    end
    local now = os.clock()
    local c = context()
    local worldKey = c.worldKey
    if pendingRainbow and not rainbow.on and now - pendingRainbowTryAt >= 2.0 then
        pendingRainbowTryAt = now
        pendingRainbowAttempts = pendingRainbowAttempts + 1
        local ok = turnOnRainbow()
        if pendingRainbowAttempts >= 30 then
            pendingRainbow = false
            log('saved Rainbow Trail ON stopped retrying after 30 attempts')
        elseif not ok then
            logThrottled('rainbow-restore-wait', 'waiting to restore saved Rainbow Trail ON', 8)
        end
    end

    local okAtmo, atmo, atmoWorld = pcall(syncAtmosphere, c)
    if not okAtmo then
        logThrottled('tick-atmo', 'atmosphere tick failed: ' .. tostring(atmo), 2)
        atmo, atmoWorld = nil, nil
    end
    if atmo and pendingAtmoUpdates > 0 then
        local okCall, errCall = callAtmosphereUpdates(atmo)
        pendingAtmoUpdates = pendingAtmoUpdates - 1
        if okCall then
            local rain = readScalar(atmo, 'rain')
            local fog = readScalar(atmo, 'FogDensity')
            logThrottled('update-settled', string.format('atmosphere update settled (rain=%s FogDensity=%s)',
                tostring(rain), tostring(fog)), 0.5)
        else
            logThrottled('update-settled-err', 'atmosphere settle update failed: ' .. tostring(errCall), 2)
        end
    end

    local okProps, propsErr = pcall(function()
        pruneTracked(worldKey)
        resolvePendingSpawns(now, worldKey)
    end)
    if not okProps then
        logThrottled('tick-props', 'prop tick failed: ' .. tostring(propsErr), 2)
    end

    if rainbow.on then
        local okTrail, trailErr = pcall(rainbowApplyPass, now)
        if not okTrail then
            logThrottled('tick-trail', 'rainbow trail tick failed: ' .. tostring(trailErr), 2)
        end
    end
end

function W.tick()
    local ok, err = pcall(tickInternal)
    if not ok then logThrottled('tick', 'tick error: ' .. tostring(err), 2) end
end

-- ---------------------------------------------------------------------------
-- Public controls
-- ---------------------------------------------------------------------------

local function safeCall(name, fn, ...)
    local ok, result, message = pcall(fn, ...)
    if ok then return result, message end
    logThrottled('call:' .. name, name .. ' error: ' .. tostring(result), 2)
    return false, 'World action failed.'
end

function W.setWeather(id)
    return safeCall('setWeather', setWeatherInternal, id)
end

function W.setTimeOfDay(id)
    return safeCall('setTimeOfDay', setTimeOfDayInternal, id)
end

function W.resetAtmosphere()
    return safeCall('resetAtmosphere', resetAtmosphereInternal)
end

function W.toggle(id)
    return safeCall('toggle', toggleInternal, id)
end

function W.propStep(delta)
    return safeCall('propStep', propStepInternal, delta)
end

function W.propSpawnSelected()
    return safeCall('propSpawnSelected', propSpawnSelectedInternal)
end

function W.propSpawnId(id)
    return safeCall('propSpawnId', propSpawnIdInternal, id)
end

function W.clearProps()
    return safeCall('clearProps', clearPropsInternal)
end

local function resetAllInternal()
    local atmoOk, atmoMessage = resetAtmosphereInternal()
    local propsOk, propsMessage = clearPropsInternal()
    local trailWasOn = rainbow.on == true
    pendingRainbow = false
    if trailWasOn then
        turnOffRainbow()
    elseif next(trailOriginals) ~= nil then
        restoreTrailColors()
    end
    local ok = atmoOk and propsOk
    local parts = {}
    if atmoOk then
        parts[#parts + 1] = 'Atmosphere reset.'
    else
        parts[#parts + 1] = tostring(atmoMessage or ATMO_REASON)
    end
    parts[#parts + 1] = tostring(propsMessage or 'Cleared 0 spawned props.')
    if trailWasOn then
        parts[#parts + 1] = 'Rainbow Trail off.'
    end
    local prefix = ok and 'World reset: ' or 'World reset incomplete: '
    return ok, prefix .. table.concat(parts, ' ')
end

function W.resetAll()
    return safeCall('resetAll', resetAllInternal)
end

-- Saved mod settings: weather, time of day and Rainbow Trail.
local function savedBool(value)
    return value == true or value == 1 or value == '1' or value == 'true' or value == 'on'
end

function W.exportSettings()
    return {
        weather = weather,
        timeOfDay = timeOfDay,
        rainbowTrail = rainbow.on == true or pendingRainbow == true,
    }
end

function W.importSettings(data)
    if type(data) ~= 'table' then return false, 'Invalid world settings.' end
    if type(data.weather) == 'string' then
        local value = data.weather:match('^%s*(.-)%s*$'):lower()
        if WEATHER_SET[value] then weather = value end
    end
    if type(data.timeOfDay) == 'string' then
        local value = data.timeOfDay:match('^%s*(.-)%s*$'):lower()
        if TIME_SET[value] then timeOfDay = value end
    end
    pendingRainbow = savedBool(data.rainbowTrail)
    pendingRainbowTryAt = 0
    pendingRainbowAttempts = 0
    log(string.format('saved settings restored: weather=%s time=%s rainbowTrail=%s',
        tostring(weather), tostring(timeOfDay), tostring(pendingRainbow)))
    return true, 'World settings restored.'
end

return W
