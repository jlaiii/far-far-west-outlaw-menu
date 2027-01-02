-- Outlaw Menu - Exploding Hats (Battlecry hat explosions).
-- Integrated from Nexus mod 131 "Exploding Hats" (ExplodingHat / NukeHat).
-- Watches newly constructed physics-object hats near the local player; once
-- the thrown hat lands or loses speed it detonates with the game's own
-- explosion system (SMALL ripple) or spawns the radioactive-barrel nuke (NUKE).
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local MODE_ORDER = { 'off', 'small', 'nuke' }
local MODE_LABELS = { off = 'OFF', small = 'SMALL BLAST', nuke = 'NUKE' }

local CONFIG = {
    small = {
        rings = { { count = 6, radius = 300 }, { count = 10, radius = 600 } },
        centerExplosions = 2,
        ringDelayMs = 35,
        explodeOnImpact = true,
        maxFuseSeconds = 3.0,
        minFlightSeconds = 0.15,
        minTravelDistance = 150,
        minImpactSpeed = 250,
        impactSpeedDrop = 0.45,
        stopSpeed = 60,
        throwSpeedMultiplier = 1.0,
    },
    nuke = {
        nukeClass = '/Game/Spells/Explosions/BP_Nuke.BP_Nuke_C',
        nukeCount = 1,
        nukeScale = 1.0,
        explodeOnImpact = true,
        maxFuseSeconds = 4.0,
        minFlightSeconds = 0.15,
        minTravelDistance = 150,
        minImpactSpeed = 250,
        impactSpeedDrop = 0.45,
        stopSpeed = 60,
        throwSpeedMultiplier = 2.0,
    },
    maxSpawnDistance = 600,
    destroyHatOnExplode = true,
    blastCooldown = 0.25,
    bulletCooldown = 0.35,
}

local NAME_SOURCES = {
    '/Game/Items/Grenades/BP_Grenade_DualRevolver.Default__BP_Grenade_DualRevolver_C',
    '/Game/Spells/Assets/Fire/BP_SpellProjectile_Ball_Fire.Default__BP_SpellProjectile_Ball_Fire_C',
    '/Game/Spells/Assets/Fire/BP_SpellProjectile_Ball_Fire_Fingergun.Default__BP_SpellProjectile_Ball_Fire_Fingergun_C',
    '/Game/Items/Assets/BP_ArrowProjectile.Default__BP_ArrowProjectile_C',
    '/Game/Spells/Assets/Acid/BP_SpellProjectile_Acid_Bubble.Default__BP_SpellProjectile_Acid_Bubble_C',
    '/Game/Spells/Assets/Elec/BP_SpellProjectile_Elec_Portal.Default__BP_SpellProjectile_Elec_Portal_C',
    '/Game/Spells/Assets/Shared/BP_SpellProjectile.Default__BP_SpellProjectile_C',
    '/Game/Enemies/Assets/BP_EnemyProjectile_Grenadier.Default__BP_EnemyProjectile_Grenadier_C',
    '/Game/Enemies/Assets/BP_EnemyProjectile_Grenadier_Elite.Default__BP_EnemyProjectile_Grenadier_Elite_C',
    '/Game/Enemies/Assets/BP_EnemyProjectile_CrypticGrenade.Default__BP_EnemyProjectile_CrypticGrenade_C',
    '/Game/Enemies/Assets/BP_EnemyProjectile.Default__BP_EnemyProjectile_C',
}
local HAT_CLASSES = { 'BP_PhysicObject_Hat_C', 'BP_PhysicObject_Hat_Default_C' }
local FALLBACK_EXPLOSION = 'explosionIce2_BreakFreeze_Large'
local BULLET_MODE_ORDER = { 'off', 'small', 'nuke' }
local WEAPON_SLOT_FIELDS = {
    'datasWepA_24_C099A0F04138D662182F8D9C94DCA8C6',
    'datasWepB_25_EE50A5DA4381738DA8C10CB8353016D9',
}
local AMMO_MAG_CURRENT = 'currentMagazineAmmos_10_76E089514907BA2E4DDB1CA16CEC4B6B'
local AMMO_MAG_MAX = 'maxMagazineAmmos_8_E1B199D345F51D5DF152DBBB0371E153'
local AMMO_TOTAL_MAX = 'maxTotalAmmos_18_2EACEDBD42C653C7490D2F999719144E'
local ITEM_NAME_FIELD = 'name_2_76A6ED884C1808D1663DD8B1AC4A7534'

local mode = 'off'
local seen = {}
local watchers = {}
local lastScanAt = 0
local lastBlastAt = -100
local explosionNames = {}
local logs = {}
local scheduled = {}
local bulletMode = 'off'
local bulletBaselines = {}
local bulletLogs = {}
local lastBulletBlastAt = -100
local teleportRef = nil

local function logOnce(key, message)
    if logs[key] then return end
    logs[key] = true
    U.log('[ExplodingHat] ' .. tostring(message))
end

local function log(message)
    U.log('[ExplodingHat] ' .. tostring(message))
end

local function vec(value)
    if value == nil then return nil end
    local x, y, z
    local ok = pcall(function() x, y, z = tonumber(value.X), tonumber(value.Y), tonumber(value.Z) end)
    if not ok or not x or not y or not z then return nil end
    if x ~= x or y ~= y or z ~= z then return nil end
    return { X = x, Y = y, Z = z }
end

local function dist(a, b)
    if not a or not b then return 0 end
    local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function fnameText(value)
    if value == nil then return nil end
    return U.safeString(value)
end

local function className(object)
    local ok, short = pcall(function() return object:GetClass():GetFName():ToString() end)
    return ok and short or '?'
end

local function getLocalPawn()
    local ok, pawn = pcall(UEHelpers.GetPlayer)
    if ok and U.valid(pawn) then return pawn end
    local controller = nil
    local okC, found = pcall(UEHelpers.GetPlayerController)
    if okC and U.valid(found) then controller = found end
    if not controller then
        for _, candidate in ipairs(FindAllOf('PlayerController') or {}) do
            local okLocal, isLocal = pcall(function() return candidate:IsLocalPlayerController() end)
            if okLocal and isLocal == true then controller = candidate; break end
        end
    end
    if U.valid(controller) then
        local pawnValue = U.field(controller, 'Pawn')
        if U.valid(pawnValue) then return pawnValue end
    end
    return nil
end

local function hatLocation(hat)
    local mesh = U.field(hat, 'StaticMesh')
    if U.valid(mesh) then
        local ok, value = pcall(function() return mesh:K2_GetComponentLocation() end)
        local point = ok and vec(value) or nil
        if point then return point end
    end
    local ok, value = pcall(function() return hat:K2_GetActorLocation() end)
    return ok and vec(value) or nil
end

-- Tick-driven delayed callbacks: avoids creating many UE4SS delayed Lua
-- tasks during multi-ring explosions (which can stress the Lua VM).
local function schedule(ms, fn)
    if #scheduled >= 64 then return false end
    scheduled[#scheduled + 1] = {
        at = os.clock() + (tonumber(ms) or 0) / 1000.0,
        fn = fn,
    }
    return true
end

local function runScheduled(now)
    if #scheduled == 0 then return end
    local ran = 0
    local index = 1
    while index <= #scheduled and ran < 3 do
        local entry = scheduled[index]
        if entry and entry.at <= now then
            table.remove(scheduled, index)
            local ok, err = pcall(entry.fn)
            if not ok then logOnce('scheduled-error', 'scheduled action failed: ' .. tostring(err)) end
            ran = ran + 1
        else
            index = index + 1
        end
    end
end

local function collectNames()
    local found, set = {}, {}
    local function add(value)
        local text = fnameText(value)
        if text and text ~= '' and text ~= 'None' and not set[text] then
            set[text] = true
            found[#found + 1] = text
        end
    end
    for _, path in ipairs(NAME_SOURCES) do
        local ok, cdo = pcall(StaticFindObject, path)
        if ok and U.valid(cdo) then
            local ok1, n1 = pcall(function() return cdo.ExplosionName end)
            if ok1 then add(n1) end
            local ok2, n2 = pcall(function() return cdo.explosionName2 end)
            if ok2 then add(n2) end
        end
    end
    explosionNames = found
    return found
end

local function currentName()
    if #explosionNames == 0 then collectNames() end
    if #explosionNames > 0 then return explosionNames[1] end
    return FALLBACK_EXPLOSION
end

local function getPool()
    local okGi, gi = pcall(FindFirstOf, 'BP_CanyonGameInstance_C')
    if okGi and U.valid(gi) then
        local pool = U.field(gi, 'refPoolExplosions')
        if U.valid(pool) then return pool end
    end
    local okPool, pool = pcall(FindFirstOf, 'BP_Pool_Explosions_C')
    if okPool and U.valid(pool) then return pool end
    return nil
end

local function explodeAt(loc, pawn)
    local name = currentName()
    if not name or name == '' then return false end
    local okName, fname = pcall(FName, name)
    if not okName then return false end

    if U.valid(pawn) then
        local state = U.field(pawn, 'PlayerState')
        if not U.valid(state) then state = U.field(pawn, 'localPlayerState') end
        if U.valid(state) then
            local ok, err = pcall(function() state:F_Explosion_Server(fname, loc, pawn) end)
            if ok then
                logOnce('explode-ps', "explosions use game F_Explosion_Server ('" .. tostring(name) .. "')")
                return true
            end
            logOnce('explode-ps-fail', 'F_Explosion_Server failed: ' .. tostring(err) .. '; trying explosion pool')
        end
    end
    local pool = getPool()
    if pool then
        local ok, err = pcall(function() pool:F_SpawnExplosion(fname, loc, pawn) end)
        if ok then return true end
        logOnce('explode-pool-fail', 'explosion pool failed: ' .. tostring(err))
    end
    return false
end

local function bigExplosion(loc, pawn, cfg)
    local points = {}
    for _ = 1, math.max(1, cfg.centerExplosions or 1) do
        points[#points + 1] = { X = loc.X, Y = loc.Y, Z = loc.Z }
    end
    for r, ring in ipairs(cfg.rings or {}) do
        if ring.count and ring.count > 0 then
            local offset = (r % 2 == 0) and (math.pi / ring.count) or 0
            for i = 0, ring.count - 1 do
                local angle = offset + (i / ring.count) * 2 * math.pi
                points[#points + 1] = {
                    X = loc.X + math.cos(angle) * ring.radius,
                    Y = loc.Y + math.sin(angle) * ring.radius,
                    Z = loc.Z,
                }
            end
        end
    end
    if #points == 0 then points[1] = { X = loc.X, Y = loc.Y, Z = loc.Z } end
    explodeAt(points[1], pawn)
    local delay = tonumber(cfg.ringDelayMs) or 35
    for i = 2, #points do
        local point = points[i]
        schedule((i - 1) * delay, function() explodeAt(point, pawn) end)
    end
    log(string.format('SMALL blast x%d at %.0f %.0f %.0f', #points, loc.X, loc.Y, loc.Z))
end

local function getNukeClass(path)
    local ok, cls = pcall(StaticFindObject, path)
    if ok and U.valid(cls) then return cls end
    pcall(function() LoadAsset('/Game/Spells/Explosions/BP_Nuke') end)
    local ok2, cls2 = pcall(StaticFindObject, path)
    if ok2 and U.valid(cls2) then return cls2 end
    return nil
end

local function spawnNuke(loc, pawn, cfg)
    local cls = getNukeClass(cfg.nukeClass or '/Game/Spells/Explosions/BP_Nuke.BP_Nuke_C')
    if not cls then
        logOnce('nuke-class', 'BP_Nuke class not found; nuke inactive')
        return false
    end
    local okGs, gs = pcall(StaticFindObject, '/Script/Engine.Default__GameplayStatics')
    if not okGs or not U.valid(gs) then return false end
    local ctx = U.valid(pawn) and pawn or nil
    if not ctx then
        local okPc, pc = pcall(FindFirstOf, 'PlayerController')
        if okPc then ctx = pc end
    end
    local s = tonumber(cfg.nukeScale) or 1.0
    local xf = {
        Rotation = { X = 0, Y = 0, Z = 0, W = 1 },
        Translation = { X = loc.X, Y = loc.Y, Z = loc.Z },
        Scale3D = { X = s, Y = s, Z = s },
    }
    local ok, err = pcall(function()
        local actor = gs:BeginDeferredActorSpawnFromClass(ctx, cls, xf, 1, pawn, 1)
        if not U.valid(actor) then error('BeginDeferredActorSpawnFromClass returned nothing') end
        gs:FinishSpawningActor(actor, xf, 1)
    end)
    if not ok then
        logOnce('nuke-spawn-fail', 'nuke spawn failed: ' .. tostring(err))
        return false
    end
    return true
end

local function bigNuke(loc, pawn, cfg)
    local count = math.max(1, tonumber(cfg.nukeCount) or 1)
    spawnNuke(loc, pawn, cfg)
    for i = 2, count do
        schedule((i - 1) * 120, function() spawnNuke(loc, pawn, cfg) end)
    end
    log(string.format('NUKE x%d at %.0f %.0f %.0f', count, loc.X, loc.Y, loc.Z))
end

local function detonateMode(which, loc, pawn)
    local cfg = CONFIG[which]
    if not cfg then return end
    if which == 'nuke' then
        bigNuke(loc, pawn, cfg)
    else
        bigExplosion(loc, pawn, cfg)
    end
end

local function detonate(loc, pawn)
    detonateMode(mode, loc, pawn)
end

local function localPlayerState()
    local pawn = getLocalPawn()
    if not U.valid(pawn) then return nil, nil end
    for _, key in ipairs({ 'PlayerState', 'localPlayerState', 'playerState' }) do
        local ps = U.field(pawn, key)
        if U.valid(ps) then return ps, pawn end
    end
    return nil, pawn
end

local function slotSignature(data)
    local name = U.field(data, ITEM_NAME_FIELD)
    local magMax = tonumber(U.field(data, AMMO_MAG_MAX))
    local totMax = tonumber(U.field(data, AMMO_TOTAL_MAX))
    return tostring(name ~= nil and U.text(name) or '') .. '|' .. tostring(magMax) .. '|' .. tostring(totMax)
end

local function bulletBlastPoint(pawn)
    if teleportRef and type(teleportRef.lookHit) == 'function' then
        local ok, hit = pcall(teleportRef.lookHit, 6000)
        if ok and type(hit) == 'table' and type(hit.location) == 'table' then
            return { X = hit.location.X, Y = hit.location.Y, Z = hit.location.Z }, 'look trace'
        end
    end
    if U.valid(pawn) then
        local okL, loc = pcall(function() return pawn:K2_GetActorLocation() end)
        local okF, fwd = pcall(function() return pawn:GetActorForwardVector() end)
        local p, f = (okL and vec(loc) or nil), (okF and vec(fwd) or nil)
        if p and f then
            return { X = p.X + f.X * 800, Y = p.Y + f.Y * 800, Z = p.Z + f.Z * 800 + 60 }, 'forward point'
        end
    end
    return nil, nil
end

local function updateBulletBlasts(now)
    local ps, pawn = localPlayerState()
    if not U.valid(ps) then bulletBaselines = {}; return end
    local stats = U.field(ps, 'playerRuntimeStats')
    if not U.usable(stats) then return end
    local fired = false
    for _, field in ipairs(WEAPON_SLOT_FIELDS) do
        local data = U.field(stats, field)
        if U.usable(data) then
            local mag = tonumber(U.field(data, AMMO_MAG_CURRENT))
            local sig = slotSignature(data)
            local prev = bulletBaselines[field]
            if mag and prev and prev.sig == sig and mag < prev.mag then fired = true end
            bulletBaselines[field] = { mag = mag, sig = sig }
        else
            bulletBaselines[field] = nil
        end
    end
    if not fired then return end
    local cooldown = tonumber(CONFIG.bulletCooldown) or 0.35
    if now - lastBulletBlastAt < cooldown then return end
    lastBulletBlastAt = now
    local point, how = bulletBlastPoint(pawn)
    if not point then return end
    if not bulletLogs['shot-' .. bulletMode] then
        bulletLogs['shot-' .. bulletMode] = true
        log('Explosive Bullets ' .. tostring(MODE_LABELS[bulletMode] or bulletMode) .. ': shot blast at ' .. tostring(how))
    end
    detonateMode(bulletMode, point, pawn)
end

local function boostHat(hat, velocity, multiplier)
    if not velocity or multiplier == 1.0 then return end
    pcall(function()
        local mesh = U.field(hat, 'StaticMesh')
        if not U.valid(mesh) then return end
        mesh:SetPhysicsLinearVelocity({
            X = velocity.X * multiplier,
            Y = velocity.Y * multiplier,
            Z = velocity.Z * multiplier,
        }, false, FName('None'))
    end)
end

local function isHat(object)
    if not U.valid(object) then return false end
    return className(object):lower():find('hat', 1, true) ~= nil
end

local function armHat(hat)
    if mode == 'off' or not U.valid(hat) then return end
    local addr = nil
    local okA, value = pcall(function() return hat:GetAddress() end)
    if okA then addr = value end
    local key = tostring(addr or hat)
    if seen[key] then return end
    seen[key] = true

    local count = 0
    for _ in pairs(watchers) do count = count + 1 end
    if count >= 4 then return end

    local cfg = CONFIG[mode]
    if not cfg then return end
    local pawn = getLocalPawn()
    local start = hatLocation(hat)
    if not start then return end
    if CONFIG.maxSpawnDistance > 0 and U.valid(pawn) then
        local loc = nil
        local okLoc, value = pcall(function() return pawn:K2_GetActorLocation() end)
        if okLoc then loc = vec(value) end
        if loc and dist(start, loc) > CONFIG.maxSpawnDistance then return end
    end
    watchers[key] = {
        hat = hat,
        key = key,
        pawn = pawn,
        t = 0,
        start = start,
        last = start,
        lastAt = os.clock(),
        lastSpeed = 0,
        still = 0,
        boosted = false,
        done = false,
    }
    logOnce('armed', 'watching newly thrown hats near the player')
end

local function forEachKnownHat(fn)
    for _, classShort in ipairs(HAT_CLASSES) do
        local ok, list = pcall(FindAllOf, classShort)
        if ok and type(list) == 'table' then
            for _, hat in ipairs(list) do
                if U.valid(hat) then fn(hat) end
            end
        end
    end
end

local function primeExistingHats()
    seen = {}
    forEachKnownHat(function(hat)
        local okA, addr = pcall(function() return hat:GetAddress() end)
        seen[tostring(okA and addr or hat)] = true
    end)
end

-- Exploding Hat intentionally does not use NotifyOnNewObject. That UE4SS
-- callback can receive UFunction objects while iterating new UObjects, and
-- constructing the UFunction wrapper crashes the Lua VM. The bounded class scan
-- in M.tick finds hats without any engine-wide callback.

local function updateWatcher(w, now)
    if w.done then return true end
    if not U.valid(w.hat) then return true end
    local cfg = CONFIG[mode]
    if not cfg then return true end
    local loc = hatLocation(w.hat)
    if not loc then return true end
    local dt = now - w.lastAt
    w.lastAt = now
    if dt <= 0 then return false end
    if dt > 0.12 then dt = 0.12 end
    w.t = w.t + dt

    local speed = dist(loc, w.last) / dt
    local flown = dist(loc, w.start) >= (cfg.minTravelDistance or 150)
    local boom = w.t >= (cfg.maxFuseSeconds or 3.0)

    if not w.boosted and speed > 100 then
        w.boosted = true
        local mult = tonumber(cfg.throwSpeedMultiplier) or 1.0
        if mult ~= 1.0 then
            boostHat(w.hat, {
                X = (loc.X - w.last.X) / dt,
                Y = (loc.Y - w.last.Y) / dt,
                Z = (loc.Z - w.last.Z) / dt,
            }, mult)
            w.last = loc
            w.lastSpeed = 0
            w.lastAt = now
            return false
        end
    end

    if not boom and cfg.explodeOnImpact and w.t >= (cfg.minFlightSeconds or 0.15) and flown then
        if w.lastSpeed >= (cfg.minImpactSpeed or 250)
            and speed < w.lastSpeed * (1 - (cfg.impactSpeedDrop or 0.45)) then
            boom = true
        end
        if speed < (cfg.stopSpeed or 60) then
            w.still = w.still + 1
            if w.still >= 2 then boom = true end
        else
            w.still = 0
        end
    end
    w.last = loc
    w.lastSpeed = speed

    if boom then
        if now - lastBlastAt < CONFIG.blastCooldown then
            return false
        end
        lastBlastAt = now
        w.done = true
        local pawn = w.pawn
        if not U.valid(pawn) then pawn = getLocalPawn() end
        local hat = w.hat
        w.hat = nil
        w.pawn = nil
        detonate(loc, pawn)
        if CONFIG.destroyHatOnExplode and U.valid(hat) then
            pcall(function() hat:K2_DestroyActor() end)
        end
        return true
    end
    return false
end

local function setModeInternal(newMode, silent)
    if newMode ~= 'off' and newMode ~= 'small' and newMode ~= 'nuke' then
        return false, 'Unknown Exploding Hat mode.'
    end
    local changed = newMode ~= mode
    mode = newMode
    watchers = {}
    logs = {}
    scheduled = {}
    if mode == 'off' then
        if changed and not silent then log('OFF') end
        return true, 'Exploding Hat: OFF.'
    end
    primeExistingHats()
    lastScanAt = 0
    if not silent then
        local label = MODE_LABELS[mode] or mode
        log(label .. ' ON (throw your hat with Battlecry; explodes on impact)')
    end
    return true, 'Exploding Hat: ' .. (MODE_LABELS[mode] or mode) .. ' ON (throw hat with Battlecry).'
end

function M.state()
    return {
        available = true,
        mode = mode,
        on = mode ~= 'off',
        label = MODE_LABELS[mode] or 'OFF',
        bulletMode = bulletMode,
        bulletOn = bulletMode ~= 'off',
        bulletLabel = MODE_LABELS[bulletMode] or 'OFF',
    }
end

local function setBulletModeInternal(newMode, silent)
    if newMode ~= 'off' and newMode ~= 'small' and newMode ~= 'nuke' then
        return false, 'Unknown Explosive Bullets mode.'
    end
    local changed = newMode ~= bulletMode
    bulletMode = newMode
    bulletBaselines = {}
    bulletLogs = {}
    lastBulletBlastAt = -100
    if bulletMode == 'off' then
        if changed and not silent then log('Explosive Bullets OFF') end
        return true, 'Explosive Bullets: OFF.'
    end
    if not silent then
        log('Explosive Bullets ' .. (MODE_LABELS[bulletMode] or bulletMode) .. ' ON (shots blast where they land)')
    end
    return true, 'Explosive Bullets: ' .. (MODE_LABELS[bulletMode] or bulletMode) .. ' ON (shoot to blast).'
end

function M.setBulletMode(newMode)
    return setBulletModeInternal(tostring(newMode or 'off'), false)
end

function M.cycleBulletMode()
    local nextMode = 'off'
    for i, item in ipairs(BULLET_MODE_ORDER) do
        if item == bulletMode then
            nextMode = BULLET_MODE_ORDER[(i % #BULLET_MODE_ORDER) + 1]
            break
        end
    end
    return setBulletModeInternal(nextMode, false)
end

function M.setMode(newMode)
    return setModeInternal(tostring(newMode or 'off'), false)
end

function M.cycleMode()
    local current = mode
    local nextMode = MODE_ORDER[1]
    for i, item in ipairs(MODE_ORDER) do
        if item == current then
            nextMode = MODE_ORDER[(i % #MODE_ORDER) + 1]
            break
        end
    end
    return setModeInternal(nextMode, false)
end

function M.toggle()
    if mode == 'off' then return M.setMode('small') end
    return M.setMode('off')
end

function M.resetAll()
    setBulletModeInternal('off', true)
    return setModeInternal('off', true)
end

function M.attach(modules)
    teleportRef = modules and modules.Teleport or nil
end

function M.testBlast()
    local pawn = getLocalPawn()
    if not U.valid(pawn) then return false, 'No player pawn.' end
    if mode == 'off' then setModeInternal('small', true) end
    local cfg = CONFIG[mode]
    local p = vec(pawn:K2_GetActorLocation())
    local okF, forward = pcall(function() return pawn:GetActorForwardVector() end)
    local f = okF and vec(forward) or { X = 1, Y = 0, Z = 0 }
    if not p then return false, 'No player location.' end
    local distance = (mode == 'nuke') and 3000 or 900
    detonate({ X = p.X + f.X * distance, Y = p.Y + f.Y * distance, Z = p.Z }, pawn)
    return true, 'Test blast: ' .. (MODE_LABELS[mode] or mode) .. '.'
end

function M.tick()
    local now = os.clock()
    if #scheduled > 0 then runScheduled(now) end
    if bulletMode ~= 'off' then
        local okB, errB = pcall(updateBulletBlasts, now)
        if not okB then logOnce('bullet-tick', 'Explosive Bullets tick error: ' .. tostring(errB)) end
    end
    if mode == 'off' then return end
    if now - lastScanAt >= 0.5 then
        lastScanAt = now
        forEachKnownHat(armHat)
        local seenCount = 0
        for _ in pairs(seen) do seenCount = seenCount + 1 end
        if seenCount > 600 then primeExistingHats() end
    end
    for key, w in pairs(watchers) do
        local done = updateWatcher(w, now)
        if done then watchers[key] = nil end
    end
end

function M.exportSettings()
    return { mode = mode, bulletMode = bulletMode }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    local applied = false
    if type(data.mode) == 'string' and (CONFIG[data.mode] ~= nil or data.mode == 'off') then
        applied = setModeInternal(tostring(data.mode), true) and true or applied
    end
    if type(data.bulletMode) == 'string'
        and (data.bulletMode == 'off' or CONFIG[data.bulletMode] ~= nil) then
        applied = setBulletModeInternal(tostring(data.bulletMode), true) and true or applied
    end
    return applied
end

return M
