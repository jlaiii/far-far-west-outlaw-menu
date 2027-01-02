-- Outlaw Menu - teleport controls for Far Far West 0.4.0.2 (CL 5353, UE 5.8).
--
-- Verified mechanisms this module relies on (research/v04-probe.md §1-§2):
--   * BP_PlayerState_C.F_TeleportPlayer_OwningClient(NewLocation) moves the
--     locally controlled pawn/freecam immediately and sticks offline.
--   * Camera view comes from controller:GetPlayerViewPoint or
--     PlayerCameraManager:GetCameraLocation/GetCameraRotation.
--   * LineTraceSingle on /Script/Engine.Default__KismetSystemLibrary gives the
--     look point (hit.Location / hit.ImpactNormal / hit actor).
--   * Mission objective/boss area classes are stored on
--     BP_GameState_C.activeMission as class-ref properties whose names start
--     with objective_ / boss_; live actors of those classes are found by
--     FindAllOf(shortClassName). The built-in cheat menu teleports to those
--     areas' XY at an elevated landing point.
--   * While the game's BP_Freecam_C noclip is active, teleporting moves the
--     freecam; we then exit freecam so the character lands at the new spot.
--   * Combat noclip keeps the real character as the controller pawn, so the
--     same teleport moves the character while staying in flight.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local T = {}

local TRACE_DISTANCE = 20000.0
local SKY_FALLBACK_DISTANCE = 1500.0
local FALLBACK_HALF_HEIGHT = 90.0
local FALLBACK_RADIUS = 42.0
local noclipRef = nil

local function log(message)
    U.log('[Teleport] ' .. tostring(message))
end

function T.attachNoclip(module)
    if type(module) == 'table' then noclipRef = module end
end

local function controllerNow()
    local ok, controller = pcall(UEHelpers.GetPlayerController)
    if ok and U.valid(controller) then return controller end
    local ok2, found = pcall(function() return FindFirstOf('BP_PlayerController_C') end)
    if ok2 and U.valid(found) then return found end
    return nil
end

local function pawnName(pawn)
    if not U.valid(pawn) then return '' end
    return U.text(pawn:GetFullName())
end

local function isFreecamPawn(pawn)
    return pawnName(pawn):find('BP_Freecam_C', 1, true) ~= nil
end

local function usablePlayerPawn()
    local controller = controllerNow()
    if not U.valid(controller) then return nil, nil, 'No local player is ready.' end
    local pawn = U.field(controller, 'Pawn')
    if not U.valid(pawn) then return controller, nil, 'Player pawn is not ready.' end
    local name = pawnName(pawn)
    if name:find('BP_EmptyPawn', 1, true) or name:find('BP_TitleScreen', 1, true) then
        return controller, nil, 'Enter an offline game or host a session first.'
    end
    return controller, pawn, nil
end

local function playerState(controller)
    if not U.valid(controller) then return nil end
    return U.field(controller, 'PlayerState')
end

local function cameraView(controller, pawn)
    local sx, sy, sz, pitch, yaw
    if U.valid(controller) then
        local ok, loc, rot = pcall(function() return controller:GetPlayerViewPoint() end)
        -- GetPlayerViewPoint has out params on this build; try tables first.
        local locT, rotT = {}, {}
        local ok2 = pcall(function() controller:GetPlayerViewPoint(locT, rotT) end)
        if ok2 then
            sx, sy, sz = U.point(locT)
            local p, y = U.rotation(rotT)
            if p then pitch, yaw = p, y end
        end
        if not sx then
            local pcm = U.field(controller, 'PlayerCameraManager')
            if U.valid(pcm) then
                local okL, loc3 = pcall(function() return pcm:GetCameraLocation() end)
                if okL then sx, sy, sz = U.point(loc3) end
                local okR, rot3 = pcall(function() return pcm:GetCameraRotation() end)
                if okR then
                    local p, y = U.rotation(rot3)
                    if p then pitch, yaw = p, y end
                end
            end
        end
        if not pitch then
            local okC, rot4 = pcall(function() return controller:GetControlRotation() end)
            if okC then
                local p, y = U.rotation(rot4)
                if p then pitch, yaw = p, y end
            end
        end
    end
    if not sx and U.valid(pawn) then
        local okP, loc = pcall(function() return pawn:K2_GetActorLocation() end)
        if okP then sx, sy, sz = U.point(loc) end
        if U.valid(pawn) then
            local okR, rot = pcall(function() return pawn:K2_GetActorRotation() end)
            if okR then
                local p, y = U.rotation(rot)
                if p then pitch, yaw = p, y end
            end
        end
    end
    if not sx then return nil end
    pitch = tonumber(pitch) or 0
    yaw = tonumber(yaw) or 0
    return sx, sy, sz, pitch, yaw
end

local function forwardVector(pitch, yaw)
    local p, y = math.rad(pitch), math.rad(yaw)
    return math.cos(p) * math.cos(y), math.cos(p) * math.sin(y), math.sin(p)
end

local function kismetLibrary()
    local ok, lib = pcall(function() return StaticFindObject('/Script/Engine.Default__KismetSystemLibrary') end)
    if ok and U.valid(lib) then return lib end
    local ok2, cls = pcall(function() return StaticFindObject('/Script/Engine.KismetSystemLibrary') end)
    if ok2 and U.valid(cls) then
        local ok3, cdo = pcall(function() return cls:GetCDO() end)
        if ok3 and U.valid(cdo) then return cdo end
    end
    local ok4, helpers = pcall(require, 'UEHelpers')
    if ok4 and type(helpers) == 'table' and helpers.GetKismetSystemLibrary then
        local ok5, lib2 = pcall(helpers.GetKismetSystemLibrary)
        if ok5 and U.valid(lib2) then return lib2 end
    end
    return nil, 'KismetSystemLibrary is not available.'
end

local function hitActor(hit)
    if type(hit) ~= 'table' then return nil end
    local handle = hit.HitObjectHandle
    local candidates = {}
    if type(handle) == 'table' then
        candidates[#candidates + 1] = handle.ReferenceObject
        candidates[#candidates + 1] = handle.Actor
    elseif handle ~= nil then
        candidates[#candidates + 1] = handle
    end
    candidates[#candidates + 1] = hit.Actor
    for _, candidate in ipairs(candidates) do
        if candidate ~= nil then
            local found = candidate
            if not U.valid(found) then
                local ok, obj = pcall(function() return candidate:Get() end)
                if ok and U.valid(obj) then found = obj end
            end
            if U.valid(found) then
                local okOwner, owner = pcall(function() return found:GetOwner() end)
                if okOwner and U.valid(owner) then return owner end
                return found
            end
        end
    end
    return nil
end

local function traceLine(pawn, startPoint, endPoint, ignoreActor)
    local lib, err = kismetLibrary()
    if not lib then return nil, err end
    local hit = {}
    local ignore = {}
    if U.valid(ignoreActor) then ignore[1] = ignoreActor end
    local color = { R = 0.0, G = 0.0, B = 0.0, A = 0.0 }
    local ok, ret = pcall(function()
        return lib:LineTraceSingle(pawn, startPoint, endPoint, 0, false, ignore, 0, hit, true, color, color, 0.0)
    end)
    if not ok then return nil, 'LineTraceSingle failed: ' .. tostring(ret) end
    -- A failed trace can still leave a zeroed hit table; only trust a real hit.
    if not ret then return nil, 'No trace hit.' end
    local hitLoc = hit.Location
    if hitLoc == nil then hitLoc = hit.ImpactPoint end
    local hx, hy, hz = U.point(hitLoc)
    if not hx then return nil, 'No trace hit.' end
    if hx == 0 and hy == 0 and hz == 0 then return nil, 'No trace hit.' end
    local nx, ny, nz = U.point(hit.ImpactNormal)
    if not nx then nx, ny, nz = 0, 0, 1 end
    return {
        location = { X = hx, Y = hy, Z = hz },
        normal = { X = nx, Y = ny, Z = nz },
        actor = hitActor(hit),
        blocking = hit.bBlockingHit ~= false,
        ret = ret,
    }
end

local function capsuleSize(pawn)
    local halfHeight, radius = FALLBACK_HALF_HEIGHT, FALLBACK_RADIUS
    if not U.valid(pawn) then return halfHeight, radius end
    local capsule = U.field(pawn, 'CapsuleComponent')
    if not U.valid(capsule) then
        local movement = U.field(pawn, 'CharacterMovement')
        capsule = movement and U.field(movement, 'CapsuleComponent')
    end
    if U.valid(capsule) then
        local okH, valueH = pcall(function() return capsule:GetScaledCapsuleHalfHeight() end)
        if okH and tonumber(valueH) and tonumber(valueH) > 0 then halfHeight = tonumber(valueH) end
        local okR, valueR = pcall(function() return capsule:GetScaledCapsuleRadius() end)
        if okR and tonumber(valueR) and tonumber(valueR) > 0 then radius = tonumber(valueR) end
    end
    return halfHeight, radius
end

local function landingForTrace(pawn, px, py, pz, pitch, yaw, hit)
    local fx, fy, fz = forwardVector(pitch, yaw)
    local halfHeight, radius = capsuleSize(pawn)
    local hx, hy, hz = U.point(hit.location)
    local nx, ny, nz = nil, nil, nil
    if type(hit.normal) == 'table' then nx, ny, nz = U.point(hit.normal) end
    nx, ny, nz = tonumber(nx) or 0, tonumber(ny) or 0, tonumber(nz) or 1
    if nz >= 0.4 then
        -- Floor or walkable slope: stand on the surface.
        local lift = halfHeight + 6.0
        return { X = hx + nx * lift, Y = hy + ny * lift, Z = hz + nz * lift }, 'floor'
    end
    if nz <= -0.4 then
        -- Ceiling: place the capsule just below the surface.
        local drop = halfHeight + 6.0
        return { X = hx + nx * drop, Y = hy + ny * drop, Z = hz + nz * drop }, 'ceiling'
    end
    -- Wall/object: back off along the look direction and try to find the floor.
    local back = radius + 14.0
    local bx, by, bz = hx - fx * back, hy - fy * back, hz - fz * back
    local downStart = { X = bx, Y = by, Z = bz + 200.0 }
    local downEnd = { X = bx, Y = by, Z = bz - 1500.0 }
    local downHit = traceLine(pawn, downStart, downEnd, hit.actor)
    if downHit then
        local dx, dy, dz = U.point(downHit.location)
        if dx and dz then
            return { X = bx, Y = by, Z = dz + halfHeight + 6.0 }, 'wall-floor'
        end
    end
    return { X = bx, Y = by, Z = bz }, 'wall'
end

local function skyFallbackPoint(pawn, sx, sy, sz, pitch, yaw)
    local fx, fy, fz = forwardVector(pitch, yaw)
    local halfHeight = capsuleSize(pawn)
    local tx, ty, tz = sx + fx * SKY_FALLBACK_DISTANCE, sy + fy * SKY_FALLBACK_DISTANCE,
        sz + fz * SKY_FALLBACK_DISTANCE
    local downHit = traceLine(pawn, { X = tx, Y = ty, Z = tz + 300.0 },
        { X = tx, Y = ty, Z = tz - 2500.0 })
    if downHit then
        local dx, dy, dz = U.point(downHit.location)
        if dx and dz then
            return { X = tx, Y = ty, Z = dz + halfHeight + 6.0 }, 'sky-floor'
        end
    end
    return { X = tx, Y = ty, Z = tz }, 'sky'
end

local function validPoint(point)
    local x, y, z = U.point(point)
    return x ~= nil and x == x and y == y and z == z
        and math.abs(x) < 1000000 and math.abs(y) < 1000000 and math.abs(z) < 1000000
end

local function formatPoint(point)
    local x, y, z = U.point(point)
    return string.format('(%.1f, %.1f, %.1f)', x or 0, y or 0, z or 0)
end

-- Teleport the currently controlled pawn/freecam to point. Returns ok, message.
local function performTeleport(point, label)
    if not validPoint(point) then return false, 'Teleport target is invalid.' end
    local controller, pawn, reason = usablePlayerPawn()
    if not pawn then return false, reason end
    local ps = playerState(controller)
    local freecamActive = isFreecamPawn(pawn)
    local moved = false
    local lastError = nil
    if U.valid(ps) then
        local fn = U.field(ps, 'F_TeleportPlayer_OwningClient')
        if fn then
            local ok, err = pcall(fn, ps, point)
            if ok then moved = true else lastError = err end
        end
    end
    if not moved then
        local ok, err = pcall(function() return pawn:K2_SetActorLocation(point, false, {}, true) end)
        if ok then moved = true else lastError = err end
    end
    if not moved and U.valid(ps) then
        local fn = U.field(ps, 'F_SetActorLocRot_Server')
        if fn then
            local rot = { Pitch = 0, Yaw = 0, Roll = 0 }
            local okR, rotNow = pcall(function() return pawn:K2_GetActorRotation() end)
            if okR and U.rotation(rotNow) then rot = rotNow end
            local ok, err = pcall(fn, ps, pawn, point, rot)
            if ok then moved = true else lastError = err end
        end
    end
    if not moved then
        log('teleport failed using all methods: ' .. tostring(lastError))
        return false, 'Could not teleport: ' .. tostring(lastError or 'no teleport API.')
    end
    if noclipRef and type(noclipRef.resetCombatMotion) == 'function' then
        pcall(noclipRef.resetCombatMotion)
    end

    log(string.format('teleport %s -> %s%s', tostring(label), formatPoint(point),
        freecamActive and ' (freecam; exiting noclip)' or ''))
    if freecamActive then
        local offOk, offMessage = false, nil
        if noclipRef and type(noclipRef.disable) == 'function' then
            offOk, offMessage = pcall(noclipRef.disable)
        else
            local remove = U.field(ps, 'F_RemoveFreecam_Server')
            if remove then
                local okL, loc = pcall(function() return pawn:K2_GetActorLocation() end)
                local okR, rot = pcall(function() return pawn:K2_GetActorRotation() end)
                if not okL or type(loc) ~= 'table' then loc = point end
                if not okR or type(rot) ~= 'table' then rot = { Pitch = 0, Yaw = 0, Roll = 0 } end
                offOk, offMessage = pcall(remove, ps, loc, rot)
            end
        end
        if not offOk then
            log('freecam exit after teleport failed: ' .. tostring(offMessage))
            return true, 'Moved freecam, but could not exit noclip automatically.'
        end
        return true, 'Teleported to ' .. label .. ' and left noclip. ' .. formatPoint(point)
    end
    return true, 'Teleported to ' .. label .. '. ' .. formatPoint(point)
end

-- ---------------------------------------------------------------------------
-- Mission objective/boss resolution (BP_GameState_C.activeMission class refs)
-- ---------------------------------------------------------------------------

local missionCache = { at = 0, gsKey = nil, objective = nil, boss = nil, inMission = false }

local function shortClassName(fullName)
    if type(fullName) ~= 'string' then return '' end
    return fullName:match('([^%.]+)$') or fullName
end

local function shortPropertyName(fullName)
    if type(fullName) ~= 'string' then return '' end
    return fullName:match('([^%.:]+)$') or fullName
end

local function findGameState()
    local ok, gs = pcall(function() return FindFirstOf('BP_GameState_C') end)
    if ok and U.valid(gs) then return gs end
    local ok2, gs2 = pcall(function() return FindFirstOf('BP_GameState') end)
    if ok2 and U.valid(gs2) then return gs2 end
    return nil
end

local function structPropNames(struct)
    local names, seen = {}, {}
    if not U.valid(struct) then return names end
    local function collect(owner)
        if owner == nil then return end
        pcall(function()
            owner:ForEachProperty(function(prop)
                local okName, fullName = pcall(function() return prop:GetFullName() end)
                if okName and type(fullName) == 'string' then
                    local name = shortPropertyName(fullName)
                    if name ~= '' and not seen[name] then
                        seen[name] = true
                        names[#names + 1] = name
                    end
                end
            end)
        end)
    end
    -- Struct instances expose their own fields directly via ForEachProperty.
    -- Fall back to the struct class chain if the instance call yields nothing.
    collect(struct)
    if #names == 0 then
        local current = select(2, pcall(function() return struct:GetClass() end))
        if current == nil then current = nil end
        if type(current) == 'table' and current.GetClass ~= nil then current = nil end
        local guard = 0
        while current ~= nil and guard < 16 do
            guard = guard + 1
            collect(current)
            local nextOwner = nil
            for _, method in ipairs({ 'GetSuperStruct', 'GetSuperClass' }) do
                local okSuper, result = pcall(function()
                    local fn = current[method]
                    if fn ~= nil then return fn(current) end
                end)
                if okSuper and result ~= nil then nextOwner = result; break end
            end
            if nextOwner == nil then break end
            if U.usable(nextOwner) then nextOwner = U.unwrap(nextOwner) end
            current = nextOwner
        end
    end
    return names
end

local function classRefFullName(value)
    local candidates = { value }
    local unwrapped = U.unwrap and U.unwrap(value) or value
    if unwrapped ~= nil and unwrapped ~= value then candidates[#candidates + 1] = unwrapped end
    for _, candidate in ipairs(candidates) do
        local okName, fullName = pcall(function() return candidate:GetFullName() end)
        if okName and type(fullName) == 'string' and fullName ~= '' then return fullName end
    end
    return nil
end

local function readClassRef(struct, propName)
    if not U.valid(struct) then return nil end
    local ok, value = pcall(function() return struct[propName] end)
    if not ok or value == nil then return nil end
    local fullName = classRefFullName(value)
    if fullName ~= nil then
        if fullName:find('Default__', 1, true) then return nil end
        local short = shortClassName(fullName)
        if short ~= '' then return { fullName = fullName, short = short } end
    end
    return nil
end

local function missionRefs()
    local gs = findGameState()
    if not U.valid(gs) then return nil, nil, false end
    local gsKey = U.text(gs:GetFullName())
    local now = os.clock()
    if missionCache.gsKey == gsKey and now - missionCache.at < 1.0 then
        return missionCache.objective, missionCache.boss, missionCache.inMission
    end
    local objective, boss, inMission = nil, nil, false
    local propCount = 0
    local propSample = ''
    local am = U.field(gs, 'activeMission')
    if U.valid(am) and type(am) ~= 'table' then
        local names = structPropNames(am)
        propCount = #names
        if #names > 0 then
            propSample = ' [' .. table.concat(names, ',', 1, math.min(#names, 8)) .. ']'
        end
        for _, name in ipairs(names) do
            local lower = name:lower()
            if not objective and lower:sub(1, 10) == 'objective_' then
                objective = readClassRef(am, name)
            elseif not boss and lower:sub(1, 5) == 'boss_' then
                boss = readClassRef(am, name)
            end
        end
        if not objective then
            -- additionalObjectives_ entries are objective structs with their own
            -- objective_ property; use the first resolvable one as a fallback.
            local extra = U.field(am, 'additionalObjectives_')
            if extra ~= nil then
                U.each(extra, function(entry)
                    if objective then return end
                    if U.valid(entry) and type(entry) ~= 'table' then
                        for _, name in ipairs(structPropNames(entry)) do
                            if name:lower():sub(1, 10) == 'objective_' then
                                objective = readClassRef(entry, name)
                                if objective then break end
                            end
                        end
                    end
                end)
            end
        end
    end
    -- The saloon has a BP_GameState_C with an empty activeMission struct; only
    -- report an active mission when a real objective or boss class ref resolves.
    inMission = (objective ~= nil) or (boss ~= nil)
    if missionCache.loggedKey ~= gsKey then
        missionCache.loggedKey = gsKey
        log(string.format('mission refs props=%d objective=%s boss=%s inMission=%s%s',
            propCount, objective and objective.short or 'none', boss and boss.short or 'none',
            tostring(inMission), propSample))
    end
    missionCache.at, missionCache.gsKey = now, gsKey
    missionCache.objective, missionCache.boss, missionCache.inMission = objective, boss, inMission
    return objective, boss, inMission
end

local function sameWorld(actor, pawn)
    if not U.valid(actor) or not U.valid(pawn) then return false end
    local okA, worldA = pcall(function() return actor:GetWorld() end)
    local okP, worldP = pcall(function() return pawn:GetWorld() end)
    if okA and okP and U.valid(worldA) and U.valid(worldP) then
        return U.text(worldA:GetFullName()) == U.text(worldP:GetFullName())
    end
    return true
end

local function findLiveAreaActor(classRef, pawn)
    if not classRef then return nil end
    local short = classRef.short
    local ok, list = pcall(function() return FindAllOf(short) end)
    if not ok or type(list) ~= 'table' then return nil end
    for _, actor in ipairs(list) do
        if U.valid(actor) then
            local okName, fullName = pcall(function() return actor:GetFullName() end)
            if okName and type(fullName) == 'string' and not fullName:find('Default__', 1, true)
                and sameWorld(actor, pawn) then
                local okClass, cls = pcall(function() return actor:GetClass() end)
                if okClass and U.valid(cls) then
                    local okCName, clsName = pcall(function() return cls:GetFullName() end)
                    if okCName and type(clsName) == 'string' then
                        local clsShort = shortClassName(clsName)
                        if clsShort == short then return actor end
                    end
                end
            end
        end
    end
    return nil
end

local function areaLandingPoint(pawn, actor)
    local okLoc, loc = pcall(function() return actor:K2_GetActorLocation() end)
    local ax, ay, az = U.point(okLoc and loc or nil)
    if not ax then return nil end
    local halfHeight = capsuleSize(pawn)
    -- Trace downward at the area actor's XY from high above; ignore the area
    -- actor itself if it has query collision, then land on the floor found.
    local startZ = az + 2500.0
    local downHit = traceLine(pawn, { X = ax, Y = ay, Z = startZ },
        { X = ax, Y = ay, Z = az - 1500.0 }, actor)
    local hitZ = (downHit and downHit.location and tonumber(downHit.location.Z)) or nil
    local floorZ = hitZ and (hitZ + halfHeight + 8.0) or (az + 400.0)
    local point = { X = ax, Y = ay, Z = floorZ }
    log(string.format('area %s actor=(%.1f,%.1f,%.1f) traceZ=%s landing=(%.1f,%.1f,%.1f)',
        U.text(actor:GetFullName()), ax, ay, az, tostring(hitZ), ax, ay, floorZ))
    return point
end

local function teleportToArea(kind, title)
    local controller, pawn, reason = usablePlayerPawn()
    if not pawn then return false, reason end
    local objective, boss, inMission = missionRefs()
    if not inMission then
        return false, 'No active mission. Enter a mission first.'
    end
    local ref = kind == 'boss' and boss or objective
    if not ref then
        return false, 'No ' .. title .. ' area in the active mission.'
    end
    local actor = findLiveAreaActor(ref, pawn)
    if not actor then
        return false, title:sub(1, 1):upper() .. title:sub(2) .. ' area not found in this mission.'
    end
    local landing = areaLandingPoint(pawn, actor)
    if not landing then
        return false, 'Could not read the ' .. title .. ' location.'
    end
    return performTeleport(landing, title)
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

-- World point the player is aiming at (used by Explosive Bullets).
function T.lookHit(maxDistance)
    local controller, pawn, reason = usablePlayerPawn()
    if not pawn then return nil, reason end
    local sx, sy, sz, pitch, yaw = cameraView(controller, pawn)
    if not sx then return nil, 'Camera view is not available.' end
    local fx, fy, fz = forwardVector(pitch, yaw)
    local dist = tonumber(maxDistance) or 4000.0
    local hit = traceLine(pawn, { X = sx, Y = sy, Z = sz },
        { X = sx + fx * dist, Y = sy + fy * dist, Z = sz + fz * dist }, nil)
    if hit then
        return { location = hit.location, normal = hit.normal, actor = hit.actor, blocking = hit.blocking }, nil
    end
    return { location = { X = sx + fx * dist, Y = sy + fy * dist, Z = sz + fz * dist },
        normal = { X = 0, Y = 0, Z = 1 }, blocking = false }, 'no surface hit'
end

function T.teleportToLook()
    local controller, pawn, reason = usablePlayerPawn()
    if not pawn then return false, reason end
    local sx, sy, sz, pitch, yaw = cameraView(controller, pawn)
    if not sx then return false, 'Camera view is not available.' end
    local fx, fy, fz = forwardVector(pitch, yaw)
    local startPoint = { X = sx, Y = sy, Z = sz }
    local endPoint = {
        X = sx + fx * TRACE_DISTANCE,
        Y = sy + fy * TRACE_DISTANCE,
        Z = sz + fz * TRACE_DISTANCE,
    }
    local hit = traceLine(pawn, startPoint, endPoint, nil)
    local landing, mode, label
    if hit then
        landing, mode = landingForTrace(pawn, sx, sy, sz, pitch, yaw, hit)
        label = 'look point (' .. mode .. ')'
        log(string.format('look trace hit %s normal=(%.2f,%.2f,%.2f) actor=%s -> %s',
            formatPoint(hit.location), hit.normal.X or 0, hit.normal.Y or 0, hit.normal.Z or 1,
            U.valid(hit.actor) and U.text(hit.actor:GetFullName()) or 'nil', formatPoint(landing)))
    else
        landing, mode = skyFallbackPoint(pawn, sx, sy, sz, pitch, yaw)
        label = 'look direction (no surface hit, ' .. mode .. ')'
        log('look trace found no surface; fallback ' .. formatPoint(landing))
    end
    local ok, message = performTeleport(landing, label)
    if ok then
        local x, y, z = U.point(landing)
        if mode == 'sky' or mode == 'sky-floor' then
            message = string.format('Teleported 15 m in your look direction (no surface hit). (%.1f, %.1f, %.1f)', x, y, z)
        end
    end
    return ok, message
end

-- Move the local player to an arbitrary world point (used by the PLAYERS tab
-- for Teleport to Player as well as the built-in Teleport actions). Handles
-- exiting free-camera noclip and leaves Combat Noclip in flight.
function T.teleportToPoint(point, label)
    if not validPoint(point) then return false, 'Teleport target is invalid.' end
    return performTeleport(point, tostring(label or 'point'))
end

function T.teleportToObjective()
    return teleportToArea('objective', 'objective')
end

function T.teleportToBoss()
    return teleportToArea('boss', 'boss')
end

function T.state()
    local controller, pawn, reason = usablePlayerPawn()
    if not pawn then
        return {
            available = false,
            reason = reason or 'No local player is ready.',
            inMission = false,
            objectiveAvailable = false,
            bossAvailable = false,
        }
    end
    local objective, boss, inMission = missionRefs()
    local freecamActive = isFreecamPawn(pawn)
    local combatActive = false
    if noclipRef and type(noclipRef.isCombatActive) == 'function' then
        local ok, active = pcall(noclipRef.isCombatActive)
        combatActive = ok and active == true
    end
    local objectiveLabel = objective and tostring(objective.short):gsub('_C$', '') or 'none'
    local bossLabel = boss and tostring(boss.short):gsub('_C$', '') or 'none'
    return {
        available = true,
        reason = '',
        inMission = inMission,
        objectiveAvailable = objective ~= nil,
        bossAvailable = boss ~= nil,
        objectiveLabel = objectiveLabel,
        bossLabel = bossLabel,
        freecamActive = freecamActive,
        combatActive = combatActive,
        pawnName = pawnName(pawn),
    }
end

return T
