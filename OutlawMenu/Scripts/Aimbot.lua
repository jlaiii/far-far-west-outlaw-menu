-- Outlaw Menu - aim assist, ESP data and (honestly labelled) unavailable extras.
-- Far Far West 0.4.0.2 (CL 5353, UE 5.8).
--
-- Verified pieces this module relies on (see research/current-build-probe.md):
--   * BP_PlayerController_C inherits native Controller/PlayerController:
--     GetControlRotation / SetControlRotation / GetPlayerViewPoint,
--     PlayerCameraManager (GetCameraLocation / GetCameraRotation / GetFOVAngle).
--   * BP_Player_C subclasses (BP_Player_Lobby_C in the saloon) expose
--     canUseWeapons, AC_PlayerItems.equipedItem (ItemName, isAiming,
--     isPressingShoot, isPressingAim, isReloading), and PlayerState
--     playerHeal / playerMaxHeal.
--   * BP_Enemy_C and subclasses expose health and hitCriticalBonesHitmarker
--     (e.g. DEF_Neck, DEF_Head, DEF_Jaw, Neck, Head, jaw) plus a Mesh
--     SkeletalMeshComponent with GetSocketLocation / GetBoneLocation style
--     reflection. Mission enemy class names are listed in the probe.
--
-- Candidate mechanisms implemented here (need live-mission verification):
--   * All Crits (autoCrit): replaces each live enemy's
--     hitCriticalBonesHitmarker with every bone name from Mesh:GetBoneName()
--     (snapshotted/restored) and sets arrow isCritical=true (snapshotted).
--   * Ricochet Auto-Aim: enforces bullet ricochetsLeft (lowercase, falling
--     back to RicochetsLeft) and calls zero-arg
--     F_MakeBulletRicochetOnNearestEnemy on bullets where isRicocheting=true
--     (at most once per 0.25 s per bullet, stopped if the call errors).
--   * Bow Homing: probes live/class-default arrows for a real writable
--     vector Velocity/Direction property on ProjectileMovement or the arrow;
--     if none is found the toggle reports unavailable honestly. No fake
--     homing is applied when the property is absent.
--   * Special pickup classes (pigs / heal bells / gifts) are not present in
--     the saloon probe. They are discovered dynamically by class name; if no
--     matching BP classes exist in the loaded world, those filters simply
--     find no targets. The discovered names are logged once for verification.
--   * No line-of-sight trace API was verified, so target selection checks the
--     aim cone only (no wall occlusion test).
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local A = {}

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local DEG = 180 / math.pi
local RAD = math.pi / 180

local TARGET_REFRESH_INTERVAL = 0.12
local ACTOR_SCAN_INTERVAL = 0.4
local CLASS_REFRESH_INTERVAL = 15
local MAX_ESP_ENTRIES = 64

local DEFAULT_SHOOT_SMOOTH = 95
local DEFAULT_SWITCH_DELAY = 0.15
local DEFAULT_BREAKAWAY = 3.0
local BREAKAWAY_PAUSE = 0.25
local FEATURE_SCAN_INTERVAL = 0.3
local RICOCHET_CALL_INTERVAL = 0.25
local BOW_PROBE_TTL = 15
local MAX_CRIT_BONES = 1024

local settings = {
    aimbot = false,
    esp = false,
    autoCrit = false,
    bowHoming = false,
    ricochetAutoAim = false,
    magicBullet = false,
    autoPause = true,
    enemies = true,
    pigsBells = true,
    gifts = true,
    mode = 'HOLD',
    priority = 'SMART',
    fov = 20,
    smooth = 70,
    shootSmooth = DEFAULT_SHOOT_SMOOTH,
    switchDelay = DEFAULT_SWITCH_DELAY,
    breakaway = DEFAULT_BREAKAWAY,
    healThreshold = 75,
    ricochets = 2,
}

local MODE_ORDER = { 'HOLD', 'ALWAYS' }
local PRIORITY_ORDER = { 'SMART', 'BOSS', 'SPECIALS', 'CROSSHAIR' }

local TOGGLE_INFO = {
    aimbot = { label = 'Aim assist' },
    esp = { label = 'ESP' },
    autoCrit = { label = 'All Crits' },
    bowHoming = { label = 'Bow homing' },
    ricochetAutoAim = { label = 'Ricochet auto-aim' },
    magicBullet = { label = 'Magic bullet' },
    autoPause = { label = 'Auto-pause' },
    enemies = { label = 'Enemy targets' },
    pigsBells = { label = 'Pigs and bells targets' },
    gifts = { label = 'Gift targets' },
}

-- Feature toggle hooks are populated after the helper/tick functions below.
local featureHooks = {}
local pendingHooks = {}
local pendingHookTryAt = 0
local disableAutoCrit
local disableRicochetAutoAim
local disableBowHoming
local disableMagicBullet
local resetFeatureRuntime
local bowAvailabilityForState

-- Enemy classes listed in the 0.4.0.2 probe (loaded in the saloon and mission).
-- Dynamic class discovery below adds any others whose class name matches.
local KNOWN_ENEMY_CLASSES = {
    'BP_Enemy_C',
    'BP_Enemy_TrainingTarget_C',
    'BP_Enemy_CactusUlti_C',
    'BP_Enemy_Goblin_C',
    'BP_Enemy_Cryptic_Assassin_C',
    'BP_Enemy_Cryptic_Assassin_Elite_C',
    'BP_Enemy_Cryptic_Grenadier_C',
    'BP_Enemy_Cryptic_Grenadier_Elite_C',
    'BP_Enemy_Cryptic_Grunt_C',
    'BP_Enemy_Cryptic_Gunner_C',
    'BP_Enemy_Cryptic_Horseman_C',
    'BP_Enemy_Cryptic_Invoker_C',
    'BP_Enemy_Cryptic_Kamikaze_C',
    'BP_Enemy_Cryptic_Kamikaze_Ghost_C',
    'BP_Enemy_Cryptic_Nuker_C',
    'BP_Enemy_Cryptic_Revolver_C',
    'BP_Enemy_Cryptic_Revolver_Elite_C',
    'BP_Enemy_Cryptic_S_Raven_C',
    'BP_Enemy_Cryptic_Shield_C',
    'BP_Enemy_Cryptic_Snake_C',
    'BP_Enemy_Cryptic_Train_C',
    'BP_BossPoint_C',
    'BP_CrypticTrain_Section_Loco_C',
    'BP_CrypticTrain_Section_Cart_C',
    'BP_CrypticSaloon_DestroyablePlanks_C',
    'BP_CrypticSphere_C',
}

local MAGIC_BULLET_START_BULLET_FN = '/Game/Items/Assets/BP_PlayerBullet.BP_PlayerBullet_C:F_StartBullet'
local MAGIC_BULLET_IGNORE_LIST = {
    'Cactus',
    'Cryptic_Nuker_C',
    'BP_Enemy_Cryptic_Saloon_C',
}

local KNOWN_ARROW_CLASSES = { 'BP_ArrowProjectile_C', 'BP_ArrowProjectile_Cryptic_C' }
local KNOWN_BULLET_CLASSES = { 'BP_PlayerBullet_C' }
local ARROW_CDO_PATHS = {
    '/Game/Items/Assets/BP_ArrowProjectile.BP_ArrowProjectile_C',
    '/Game/Items/Assets/BP_ArrowProjectile_Cryptic.BP_ArrowProjectile_Cryptic_C',
}

local DEFAULT_BONES = { 'DEF_Head', 'Head', 'DEF_Neck', 'Neck', 'DEF_Jaw', 'Jaw', 'jaw' }

-- Held items that are tools / utilities rather than aimable weapons. Checked
-- against ItemName and the item class path; only clearly non-combat entries.
local NONCOMBAT_ITEM_TOKENS = {
    'itemempty', 'banjo', 'fishing', 'fishrod', 'lantern', 'shovel',
    'healbottle', 'healthbottle', 'jetpack', 'utility', 'spellcast',
    'instrument', 'cosmetic',
}
local NONCOMBAT_ITEM_TAGS = { 'tool', 'utility', 'noncombat', 'cosmetic', 'instrument', 'consumable' }

local logged = {}
local function log(message)
    U.log('[Aimbot] ' .. tostring(message))
end
local function logOnce(key, message)
    if logged[key] then return end
    logged[key] = true
    log(message)
end

local function clamp(value, lo, hi)
    if value < lo then return lo end
    if value > hi then return hi end
    return value
end

local function round(value)
    return math.floor(value + 0.5)
end

local function normalizeAngle(angle)
    return ((angle + 180) % 360) - 180
end

local function fnameText(value)
    if value == nil then return '' end
    local text
    if type(value) == 'string' then
        text = value
    elseif type(value) == 'number' or type(value) == 'boolean' then
        text = tostring(value)
    else
        local ok, result = pcall(function() return value:ToString() end)
        if ok and type(result) == 'string' then text = result end
        if text == nil then text = U.text(value) end
    end
    text = tostring(text or '')
    return (text:gsub('^STR:', ''))
end

local function pointFrom(value)
    if value == nil then return nil end
    local x, y, z
    local ok = pcall(function()
        x, y, z = tonumber(value.X), tonumber(value.Y), tonumber(value.Z)
    end)
    if not ok or not x or not y or not z then return nil end
    if x ~= x or y ~= y or z ~= z then return nil end
    return { X = x, Y = y, Z = z }
end

local function rotationFrom(value)
    if value == nil then return nil end
    local pitch, yaw, roll
    local ok = pcall(function()
        pitch, yaw, roll = tonumber(value.Pitch), tonumber(value.Yaw), tonumber(value.Roll)
    end)
    if not ok or pitch == nil or yaw == nil then return nil end
    if pitch ~= pitch or yaw ~= yaw then return nil end
    if roll == nil or roll ~= roll then roll = 0 end
    return { Pitch = pitch, Yaw = yaw, Roll = roll }
end

local function localController()
    local ok, controller = pcall(function() return UEHelpers.GetPlayerController() end)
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

local function getPawn(controller)
    if not U.valid(controller) then return nil end
    local pawn = U.field(controller, 'Pawn')
    if U.valid(pawn) then return pawn end
    pawn = U.field(controller, 'AcknowledgedPawn')
    if U.valid(pawn) then return pawn end
    return nil
end

local function classShortOf(actor)
    local ok, name = pcall(function() return actor:GetClass():GetFName():ToString() end)
    if ok and type(name) == 'string' and name ~= '' then return name end
    local ok2, full = pcall(function() return actor:GetClass():GetFullName() end)
    if ok2 and type(full) == 'string' then
        local short = full:match('([%w_]+_C)$')
        if short then return short end
        return full:match('([%w_]+)$')
    end
    return nil
end

local function classFullName(object)
    if not U.usable(object) then return '' end
    local ok, cls = pcall(function() return object:GetClass() end)
    if not ok or not U.usable(cls) then return '' end
    local okName, full = pcall(function() return cls:GetFullName() end)
    if okName and type(full) == 'string' then return full end
    return ''
end

local function fullNameOf(object)
    if not U.valid(object) then return '' end
    local ok, full = pcall(function() return object:GetFullName() end)
    if ok and type(full) == 'string' then return full end
    return ''
end

local function worldAddressOf(object)
    if not U.valid(object) then return nil end
    local okW, world = pcall(function() return object:GetWorld() end)
    if not okW or not U.valid(world) then return nil end
    local okA, address = pcall(function() return world:GetAddress() end)
    if okA then return address end
    return nil
end

local function actorKey(actor)
    local ok, address = pcall(function() return actor:GetAddress() end)
    if ok and address ~= nil then return tostring(address) end
    local full = fullNameOf(actor)
    if full ~= '' then return full end
    return nil
end

local function actorLocation(actor)
    local ok, value = pcall(function() return actor:K2_GetActorLocation() end)
    if ok then
        local point = pointFrom(value)
        if point then return point end
    end
    local ok2, value2 = pcall(function() return actor:GetActorLocation() end)
    if ok2 then return pointFrom(value2) end
    return nil
end

local function readHealth(actor)
    local value = U.field(actor, 'health')
    if value == nil then value = U.field(actor, 'Health') end
    if type(value) ~= 'number' then return nil end
    if value ~= value then return nil end
    return value
end

local function friendlyName(classShort)
    local text = tostring(classShort or ''):gsub('_C$', '')
    local enemyName = text:match('^BP_Enemy_(.+)$')
    if enemyName then
        text = enemyName
    else
        text = text:gsub('^BP_', '')
        text = text:gsub('^Pickable_', '')
        text = text:gsub('^Item_', '')
    end
    text = text:gsub('(%l)(%u)', '%1 %2')
    text = text:gsub('_', ' ')
    text = text:gsub('%s+', ' ')
    text = text:gsub('^%s+', ''):gsub('%s+$', '')
    text = text:gsub('(%a)([%w]*)', function(first, rest)
        return first:upper() .. rest:lower()
    end)
    if text == '' then text = tostring(classShort or 'Target') end
    return text
end

-- ---------------------------------------------------------------------------
-- Settings and public controls
-- ---------------------------------------------------------------------------

local lastTargetName = nil
local lastAimClock = nil
local aimTrack = {
    lastKey = nil,
    pendingKey = nil,
    pendingSince = nil,
}
local breakawayTrack = {
    lastPitch = nil,
    lastYaw = nil,
    lastAt = nil,
    untilAt = nil,
}
local cache = {
    active = false,
    targets = {},
    candidates = {},
    selectedKey = nil,
    worldAddress = nil,
    actorScanStamp = nil,
    refreshStamp = nil,
}

local function resetBreakawayTrack()
    breakawayTrack.lastPitch = nil
    breakawayTrack.lastYaw = nil
    breakawayTrack.lastAt = nil
    breakawayTrack.untilAt = nil
end

local function resetAimTrack(clearLastKey)
    resetBreakawayTrack()
    aimTrack.pendingKey = nil
    aimTrack.pendingSince = nil
    if clearLastKey then aimTrack.lastKey = nil end
end

local function clearRuntime()
    lastTargetName = nil
    cache.selectedKey = nil
    lastAimClock = nil
    resetAimTrack(true)
end

local function toggleStateCopy()
    return {
        aimbot = settings.aimbot == true,
        esp = settings.esp == true,
        autoCrit = settings.autoCrit == true,
        bowHoming = settings.bowHoming == true,
        ricochetAutoAim = settings.ricochetAutoAim == true,
        magicBullet = settings.magicBullet == true,
        autoPause = settings.autoPause == true,
        enemies = settings.enemies == true,
        pigsBells = settings.pigsBells == true,
        gifts = settings.gifts == true,
    }
end

function A.state()
    local controller = localController()
    local available = U.valid(controller)
    local name = nil
    if available and settings.aimbot and lastTargetName ~= nil and lastTargetName ~= '' then
        name = tostring(lastTargetName)
    end
    local autoCritAvailable = type(FindAllOf) == 'function'
    local ricochetAvailable = available
    local bowAvailable, bowReason = false, 'Bow Homing is not available on this game build.'
    if bowAvailabilityForState ~= nil then
        local okBow, value, reason = pcall(bowAvailabilityForState)
        if okBow then
            bowAvailable = value == true
            if reason ~= nil and tostring(reason) ~= '' then bowReason = tostring(reason) end
        end
    end
    return {
        available = available,
        reason = available and '' or 'No local player is ready.',
        toggles = toggleStateCopy(),
        toggleAvailable = {
            autoCrit = autoCritAvailable,
            ricochetAutoAim = ricochetAvailable,
            bowHoming = bowAvailable == true,
            magicBullet = type(RegisterHook) == 'function',
        },
        toggleReasons = {
            autoCrit = autoCritAvailable and '' or 'Enemy API is not available.',
            ricochetAutoAim = ricochetAvailable and '' or 'No local player is ready.',
            bowHoming = bowAvailable == true and '' or tostring(bowReason),
            magicBullet = type(RegisterHook) == 'function' and '' or 'RegisterHook is not available on this game build.',
        },
        mode = settings.mode,
        priority = settings.priority,
        fov = settings.fov,
        smooth = settings.smooth,
        shootSmooth = settings.shootSmooth,
        switchDelay = settings.switchDelay,
        breakaway = settings.breakaway,
        healThreshold = settings.healThreshold,
        ricochets = settings.ricochets,
        targetName = name,
    }
end

local function setToggleInternal(id, value)
    local info = TOGGLE_INFO[id]
    if not info then return false, 'Unknown aimbot option.' end
    local on = value == true
    local hook = featureHooks[id]
    if hook then
        if on then
            local ok, message = hook.enable()
            if not ok then return false, message end
            settings[id] = true
            return true, message
        end
        settings[id] = false
        local ok, message = hook.disable()
        if not ok then return false, message end
        return true, message
    end
    settings[id] = on
    if id == 'aimbot' and settings.aimbot ~= true then
        clearRuntime()
    end
    if (id == 'aimbot' or id == 'esp') and settings[id] == true then
        -- Force a fresh scan so toggling on has immediate effect.
        cache.actorScanStamp = nil
        cache.refreshStamp = nil
    end
    return true, info.label .. (settings[id] and ' ON.' or ' OFF.')
end

function A.toggle(id)
    id = tostring(id or '')
    if not TOGGLE_INFO[id] then
        return false, 'Unknown aimbot option.'
    end
    return setToggleInternal(id, settings[id] ~= true)
end

function A.setToggle(id, on)
    id = tostring(id or '')
    if not TOGGLE_INFO[id] then
        return false, 'Unknown aimbot option.'
    end
    return setToggleInternal(id, on == true)
end

local function cycleList(list, current)
    for index, value in ipairs(list) do
        if value == current then
            return list[(index % #list) + 1]
        end
    end
    return list[1]
end

function A.cycle(key)
    key = tostring(key or '')
    if key == 'mode' then
        settings.mode = cycleList(MODE_ORDER, settings.mode)
        return true, 'Aim mode: ' .. (settings.mode == 'ALWAYS' and 'ALWAYS.' or 'HOLD AIM.')
    end
    if key == 'priority' then
        settings.priority = cycleList(PRIORITY_ORDER, settings.priority)
        return true, 'Target priority: ' .. settings.priority .. '.'
    end
    return false, 'Unknown aim setting.'
end

function A.adjust(key, delta)
    key = tostring(key or '')
    local amount = tonumber(delta)
    if amount == nil or amount ~= amount or amount == math.huge or amount == -math.huge or amount == 0 then
        return false, 'Invalid adjustment.'
    end
    if key == 'fov' then
        settings.fov = clamp(round(settings.fov + amount), 5, 45)
        return true, 'FOV: ' .. tostring(settings.fov) .. ' degrees.'
    end
    if key == 'smooth' then
        settings.smooth = clamp(round(settings.smooth + amount), 15, 100)
        return true, 'Smoothing: ' .. tostring(settings.smooth) .. '%.'
    end
    if key == 'healThreshold' then
        local current = settings.healThreshold
        local value
        if current >= 101 then
            value = amount < 0 and 100 or 101
        else
            value = round(current + amount)
            if value > 100 then
                value = amount > 0 and 101 or 100
            end
            value = clamp(value, 20, 101)
        end
        settings.healThreshold = value
        return true, 'Heal bell HP threshold: ' .. (value >= 101 and 'ALWAYS.' or (tostring(value) .. '.'))
    end
    if key == 'ricochets' then
        settings.ricochets = clamp(round(settings.ricochets + amount), 0, 6)
        return true, 'Ricochets: ' .. tostring(settings.ricochets) .. '.'
    end
    if key == 'shootSmooth' then
        settings.shootSmooth = clamp(round(settings.shootSmooth + amount), 20, 100)
        return true, 'Shoot smoothing: ' .. tostring(settings.shootSmooth) .. '%.'
    end
    if key == 'switchDelay' then
        local value = clamp((tonumber(settings.switchDelay) or 0) + amount, 0, 0.5)
        settings.switchDelay = math.floor(value * 100 + 0.5) / 100
        return true, string.format('Switch delay: %.2fs.', settings.switchDelay)
    end
    if key == 'breakaway' then
        local value = (tonumber(settings.breakaway) or DEFAULT_BREAKAWAY) + amount
        settings.breakaway = clamp(math.floor(value * 10 + 0.5) / 10, 1.5, 8.0)
        return true, string.format('Breakaway: %.1f degrees.', settings.breakaway)
    end
    return false, 'Unknown aim setting.'
end

function A.reset()
    settings.aimbot = false
    settings.esp = false
    settings.autoCrit = false
    settings.bowHoming = false
    settings.ricochetAutoAim = false
    settings.magicBullet = false
    settings.autoPause = true
    settings.enemies = true
    settings.pigsBells = true
    settings.gifts = true
    settings.mode = 'HOLD'
    settings.priority = 'SMART'
    settings.fov = 20
    settings.smooth = 70
    settings.healThreshold = 75
    pendingHooks = {}
    settings.shootSmooth = DEFAULT_SHOOT_SMOOTH
    settings.switchDelay = DEFAULT_SWITCH_DELAY
    settings.breakaway = DEFAULT_BREAKAWAY
    settings.ricochets = 2
    if disableAutoCrit ~= nil then pcall(disableAutoCrit) end
    if disableRicochetAutoAim ~= nil then pcall(disableRicochetAutoAim) end
    if disableBowHoming ~= nil then pcall(disableBowHoming) end
    if disableMagicBullet ~= nil then pcall(disableMagicBullet) end
    if resetFeatureRuntime ~= nil then pcall(resetFeatureRuntime) end
    clearRuntime()
    cache.targets = {}
    cache.candidates = {}
    cache.actorScanStamp = nil
    cache.refreshStamp = nil
    cache.worldAddress = nil
    cache.active = false
    return true, 'Aim assist and ESP are off; runtime state cleared.'
end

-- ---------------------------------------------------------------------------
-- Class discovery and target cache
-- ---------------------------------------------------------------------------

local classCache = {
    stamp = nil,
    enemySet = nil,
    enemyList = nil,
    specialSet = nil,
    specialList = nil,
    bulletSet = nil,
    bulletList = nil,
    arrowSet = nil,
    arrowList = nil,
    arrowClasses = nil,
    lastSpecialLog = nil,
    lastFeatureLog = nil,
}

local boneCache = {}

local function classifySpecial(shortName)
    local lower = shortName:lower()
    if not lower:match('^bp_') then return nil end
    local excluded = { 'joker', 'ui_', 'sound', 'data', 'component', 'manager', 'projectile', 'damagetype' }
    for _, token in ipairs(excluded) do
        if lower:find(token, 1, true) then return nil end
    end
    local isBell = lower:find('bell', 1, true) ~= nil
    if isBell and lower:find('jingle', 1, true) then
        -- Event-currency bells are not heal bells; keep them targetable but
        -- do not apply the heal-bell health threshold to them.
        isBell = false
    end
    if lower:find('pig', 1, true) or lower:find('bell', 1, true) then
        return { kind = 'pigsBells', isBell = isBell }
    end
    if lower:find('gift', 1, true) or lower:find('present', 1, true) then
        return { kind = 'gifts', isBell = false }
    end
    return nil
end

local function discoverClasses(now)
    if classCache.stamp and classCache.enemySet and classCache.specialSet then
        local age = now - classCache.stamp
        if age >= 0 and age < CLASS_REFRESH_INTERVAL then return end
    end
    local enemySet = {}
    local enemyList = {}
    local function addEnemy(short)
        if short and not enemySet[short] then
            enemySet[short] = true
            enemyList[#enemyList + 1] = short
        end
    end
    for _, short in ipairs(KNOWN_ENEMY_CLASSES) do addEnemy(short) end

    local specialSet = {}
    local specialList = {}
    local bulletSet, bulletList = {}, {}
    local arrowSet, arrowList, arrowClasses = {}, {}, {}
    local function addBullet(short)
        if short and not bulletSet[short] then
            bulletSet[short] = true
            bulletList[#bulletList + 1] = short
        end
    end
    local function addArrow(short, classObject)
        if short and not arrowSet[short] then
            arrowSet[short] = true
            arrowList[#arrowList + 1] = short
        end
        if short and classObject ~= nil then arrowClasses[short] = classObject end
    end
    for _, short in ipairs(KNOWN_BULLET_CLASSES) do addBullet(short) end
    for _, short in ipairs(KNOWN_ARROW_CLASSES) do addArrow(short) end
    local okClasses, classes = pcall(FindAllOf, 'Class')
    if okClasses and type(classes) == 'table' then
        for _, classObject in ipairs(classes) do
            local okName, full = pcall(function() return classObject:GetFullName() end)
            if okName and type(full) == 'string' then
                local short = full:match('([%w_]+_C)$')
                if short then
                    local lower = short:lower()
                    local lowerFull = full:lower()
                    if short == 'BP_PlayerBullet_C' or short:match('^BP_PlayerBullet_')
                        or lowerFull:find('/game/items/assets/bp_playerbullet', 1, true) then
                        addBullet(short)
                    elseif short == 'BP_ArrowProjectile_C' or short == 'BP_ArrowProjectile_Cryptic_C'
                        or short:match('^BP_ArrowProjectile_')
                        or lowerFull:find('/game/items/assets/bp_arrowprojectile', 1, true) then
                        addArrow(short, classObject)
                    elseif short == 'BP_Enemy_C' or short:match('^BP_Enemy_') then
                        if not lower:find('projectile', 1, true) and not lower:find('proxy', 1, true)
                            and not lower:find('manager', 1, true) and not lower:find('spawner', 1, true)
                            and not lower:find('damagetype', 1, true) and not lower:find('ui_', 1, true)
                            and not specialSet[short] then
                            addEnemy(short)
                        end
                    else
                        local info = classifySpecial(short)
                        if info and not specialSet[short] then
                            specialSet[short] = info
                            specialList[#specialList + 1] = short
                        end
                    end
                end
            end
        end
    else
        logOnce('class-scan', 'class discovery failed: ' .. tostring(classes))
    end
    table.sort(enemyList)
    table.sort(specialList)
    table.sort(bulletList)
    table.sort(arrowList)
    classCache.stamp = now
    classCache.enemySet = enemySet
    classCache.enemyList = enemyList
    classCache.specialSet = specialSet
    classCache.specialList = specialList
    classCache.bulletSet = bulletSet
    classCache.bulletList = bulletList
    classCache.arrowSet = arrowSet
    classCache.arrowList = arrowList
    classCache.arrowClasses = arrowClasses

    local specialDesc = 'none'
    if #specialList > 0 then
        local parts = {}
        for _, short in ipairs(specialList) do
            local info = specialSet[short]
            parts[#parts + 1] = short .. '[' .. info.kind .. (info.isBell and ',heal bell' or '') .. ']'
        end
        specialDesc = table.concat(parts, ', ')
    end
    if specialDesc ~= classCache.lastSpecialLog then
        classCache.lastSpecialLog = specialDesc
        log('target classes: enemies=' .. tostring(#enemyList) .. ' specials=' .. specialDesc)
    end
    local featureDesc = 'bullets=' .. tostring(#bulletList) .. ' arrows=' .. tostring(#arrowList)
    if featureDesc ~= classCache.lastFeatureLog then
        classCache.lastFeatureLog = featureDesc
        log('projectile classes: ' .. featureDesc)
    end
end

local function scanCandidates(worldAddress, now)
    local ok, actors = pcall(FindAllOf, 'Actor')
    local candidates = {}
    if not ok or type(actors) ~= 'table' then
        logOnce('actor-scan', 'actor scan failed: ' .. tostring(actors))
        cache.candidates = candidates
        cache.actorScanStamp = now
        cache.worldAddress = worldAddress
        return
    end
    discoverClasses(now)
    local enemySet = classCache.enemySet or {}
    local specialSet = classCache.specialSet or {}
    local seen = {}
    for _, actor in ipairs(actors) do
        local short = classShortOf(actor)
        if short then
            local isEnemy = enemySet[short] == true
            local special = specialSet[short]
            if isEnemy or special then
                if U.valid(actor) then
                    local full = fullNameOf(actor)
                    if full ~= '' and not full:find('Default__', 1, true) then
                        local actorWorld = worldAddressOf(actor)
                        if actorWorld ~= nil and actorWorld == worldAddress then
                            local key = actorKey(actor)
                            if key and not seen[key] then
                                seen[key] = true
                                local kind, isBell = 'enemy', false
                                if not isEnemy then
                                    kind = special.kind
                                    isBell = special.isBell == true
                                end
                                candidates[#candidates + 1] = {
                                    actor = actor,
                                    key = key,
                                    classShort = short,
                                    name = friendlyName(short),
                                    kind = kind,
                                    isBell = isBell,
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    cache.candidates = candidates
    cache.actorScanStamp = now
    cache.worldAddress = worldAddress
end

-- ---------------------------------------------------------------------------
-- Weakspot / aim point
-- ---------------------------------------------------------------------------

local function buildBoneCandidates(actor, classShort, mesh)
    local names, seen = {}, {}
    local function add(raw)
        local name = fnameText(raw)
        if name ~= '' and not seen[name] and #names < 24 then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    local array = U.field(actor, 'hitCriticalBonesHitmarker')
    if array ~= nil then
        pcall(function()
            U.each(array, function(value) add(value) end)
        end)
    end
    local okNum, num = pcall(function() return mesh:GetNumBones() end)
    if okNum and type(num) == 'number' and num > 0 then
        local limit = math.min(math.floor(num), 256)
        for index = 0, limit - 1 do
            local okName, boneName = pcall(function() return mesh:GetBoneName(index) end)
            if okName then
                local text = fnameText(boneName)
                local lower = text:lower()
                if lower:find('head', 1, true) or lower:find('neck', 1, true)
                    or lower:find('jaw', 1, true) then
                    add(text)
                end
            end
        end
    end
    for _, name in ipairs(DEFAULT_BONES) do add(name) end
    local function rank(name)
        local lower = name:lower()
        if lower == 'head' or lower == 'def_head' then return 1 end
        if lower:find('head', 1, true) then return 2 end
        if lower == 'neck' or lower == 'def_neck' then return 3 end
        if lower:find('neck', 1, true) then return 4 end
        if lower:find('jaw', 1, true) then return 5 end
        return 6
    end
    table.sort(names, function(a, b)
        local ra, rb = rank(a), rank(b)
        if ra ~= rb then return ra < rb end
        return a < b
    end)
    local entry = { names = names, winner = nil }
    boneCache[classShort] = entry
    return entry
end

local function meshPointForName(mesh, name)
    local okF, fname = pcall(FName, name)
    if not okF then return nil end
    local okSocket, socketValue = pcall(function() return mesh:GetSocketLocation(fname) end)
    if okSocket then
        local point = pointFrom(socketValue)
        if point then return point end
    end
    local okBone, boneValue = pcall(function() return mesh:GetBoneLocation(fname) end)
    if okBone then
        local point = pointFrom(boneValue)
        if point then return point end
    end
    local okBone2, boneValue2 = pcall(function() return mesh:GetBoneLocation(fname, 0) end)
    if okBone2 then
        local point = pointFrom(boneValue2)
        if point then return point end
    end
    return nil
end

local function plausiblePoint(point, origin)
    if not point then return false end
    if math.abs(point.X) < 1e-6 and math.abs(point.Y) < 1e-6 and math.abs(point.Z) < 1e-6 then
        return false
    end
    local dx = point.X - origin.X
    local dy = point.Y - origin.Y
    local dz = point.Z - origin.Z
    local d2 = dx * dx + dy * dy + dz * dz
    return d2 >= 0.25 and d2 <= 600 * 600
end

local function weakPoint(actor, classShort, origin, isEnemy)
    local mesh = U.field(actor, 'Mesh')
    if U.valid(mesh) then
        local boneEntry = boneCache[classShort]
        if not boneEntry then boneEntry = buildBoneCandidates(actor, classShort, mesh) end
        if boneEntry then
            local function tryName(name)
                local point = meshPointForName(mesh, name)
                if plausiblePoint(point, origin) then
                    boneEntry.winner = name
                    return point
                end
            end
            if boneEntry.winner then
                local point = tryName(boneEntry.winner)
                if point then return point, boneEntry.winner end
                boneEntry.winner = nil
            end
            for _, name in ipairs(boneEntry.names) do
                local point = tryName(name)
                if point then return point, boneEntry.winner end
            end
        end
    end
    if isEnemy then
        return { X = origin.X, Y = origin.Y, Z = origin.Z + 50.0 }
    end
    return { X = origin.X, Y = origin.Y, Z = origin.Z }
end

local function rebuildTargets(worldAddress, now)
    local targets = {}
    for _, candidate in ipairs(cache.candidates) do
        local actor = candidate.actor
        if U.valid(actor) then
            local actorWorld = worldAddressOf(actor)
            if actorWorld ~= nil and actorWorld == worldAddress then
                local full = fullNameOf(actor)
                if full ~= '' and not full:find('Default__', 1, true) then
                    local health = readHealth(actor)
                    if health == nil or health > 0 then
                        local location = actorLocation(actor)
                        if location then
                        local point, bone = weakPoint(actor, candidate.classShort, location, candidate.kind == 'enemy')
                        local hp = nil
                            if health ~= nil and health > 0 and health < 1e9 then hp = health end
                            targets[#targets + 1] = {
                                actor = actor,
                                key = candidate.key,
                                kind = candidate.kind,
                                name = candidate.name,
                                classShort = candidate.classShort,
                                isBell = candidate.isBell == true,
                                hp = hp,
                                location = location,
                                point = point,
                                bone = bone,
                            }
                        end
                    end
                end
            end
        end
    end
    cache.targets = targets
    cache.refreshStamp = now
    cache.worldAddress = worldAddress
end

local function refreshTargetsIfDue(controller, pawn, now, force)
    local owner = pawn
    if not U.valid(owner) then owner = controller end
    local worldAddress = worldAddressOf(owner)
    if worldAddress == nil then
        cache.targets = {}
        cache.worldAddress = nil
        return
    end
    local worldChanged = cache.worldAddress ~= worldAddress
    if not force and not worldChanged and cache.refreshStamp ~= nil then
        local age = now - cache.refreshStamp
        if age >= 0 and age < TARGET_REFRESH_INTERVAL then return end
    end
    if worldChanged then classCache.stamp = nil end
    local scanDue = force or worldChanged or cache.actorScanStamp == nil
    if not scanDue then
        local scanAge = now - cache.actorScanStamp
        scanDue = scanAge < 0 or scanAge >= ACTOR_SCAN_INTERVAL
    end
    if scanDue then
        scanCandidates(worldAddress, now)
    end
    rebuildTargets(worldAddress, now)
end

-- ---------------------------------------------------------------------------
-- Player state helpers
-- ---------------------------------------------------------------------------

local function isPlayerPawn(pawn)
    if not U.valid(pawn) then return false end
    local full = fullNameOf(pawn)
    if full == '' or full:find('Default__', 1, true) then return false end
    local lowerFull = full:lower()
    if lowerFull:find('freecam', 1, true) or lowerFull:find('emptypawn', 1, true)
        or lowerFull:find('titlescreen', 1, true) then
        return false
    end
    local classFull = classFullName(pawn):lower()
    if classFull:find('freecam', 1, true) or classFull:find('emptypawn', 1, true)
        or classFull:find('titlescreen', 1, true) then
        return false
    end
    if classFull:find('bp_player', 1, true) or lowerFull:find('bp_player', 1, true) then
        return true
    end
    local okClass, playerClass = pcall(StaticFindObject, '/Game/Player/BP_Player.BP_Player_C')
    if okClass and U.valid(playerClass) then
        local okIsA, isA = pcall(function() return pawn:IsA(playerClass) end)
        if okIsA and isA == true then return true end
    end
    return false
end

local function playerHealthPct(pawn, controller)
    local playerState
    if U.valid(pawn) then playerState = U.field(pawn, 'localPlayerState') end
    if not U.valid(playerState) and U.valid(controller) then
        playerState = U.field(controller, 'PlayerState')
    end
    if not U.valid(playerState) then return nil end
    local heal = tonumber(U.field(playerState, 'playerHeal'))
    local maxHeal = tonumber(U.field(playerState, 'playerMaxHeal'))
    if not heal or not maxHeal or maxHeal <= 0 or heal ~= heal or maxHeal ~= maxHeal then
        return nil
    end
    return clamp((heal / maxHeal) * 100, 0, 100)
end

local function isNonCombatItem(item)
    if not U.valid(item) then return true end
    local itemName = fnameText(U.field(item, 'ItemName')):lower()
    local classFull = classFullName(item):lower()
    if itemName == '' and classFull == '' then return true end
    if itemName == 'itemempty' or itemName:find('empty', 1, true) ~= nil
        or classFull:find('bp_item_empty', 1, true) ~= nil then
        return true
    end
    for _, token in ipairs(NONCOMBAT_ITEM_TOKENS) do
        if itemName:find(token, 1, true) or classFull:find(token, 1, true) then
            return true, 'non-combat item (' .. token .. ')'
        end
    end
    local tags = U.field(item, 'itemTags')
    if tags ~= nil then
        local tagText = ''
        pcall(function()
            U.each(tags, function(value)
                tagText = tagText .. ' ' .. fnameText(value):lower()
            end)
        end)
        if tagText ~= '' then
            for _, token in ipairs(NONCOMBAT_ITEM_TAGS) do
                if tagText:find(token, 1, true) then
                    return true, 'non-combat item tag (' .. token .. ')'
                end
            end
        end
    end
    return false
end

local function heldItem(pawn)
    if not U.valid(pawn) then return nil, 'no pawn' end
    local items = U.field(pawn, 'AC_PlayerItems')
    if not U.valid(items) then return nil, 'item component unavailable' end
    local item = U.field(items, 'equipedItem')
    if not U.valid(item) then return nil, 'empty held item' end
    local nonCombat, reason = isNonCombatItem(item)
    if nonCombat then return nil, reason or 'empty held item' end
    return item, nil
end

local function keyDown(controller, key)
    local ok, result = pcall(function() return controller:IsInputKeyDown(key) end)
    return ok and result == true
end

local leftMouseKey = U.key('LeftMouseButton')
local rightMouseKey = U.key('RightMouseButton')

local function isAimTriggered(controller, pawn, item)
    if U.field(item, 'isAiming') == true then return true end
    if U.field(item, 'isPressingAim') == true then return true end
    if U.field(item, 'isPressingShoot') == true then return true end
    local items = U.field(pawn, 'AC_PlayerItems')
    if U.valid(items) then
        if U.field(items, 'isAimingInput') == true then return true end
        if U.field(items, 'isPressingAimInput') == true then return true end
    end
    if keyDown(controller, leftMouseKey) then return true end
    if keyDown(controller, rightMouseKey) then return true end
    return false
end

-- ---------------------------------------------------------------------------
-- Camera / projection helpers
-- ---------------------------------------------------------------------------

local function buildView(controller, pawn)
    local pcm = U.field(controller, 'PlayerCameraManager')
    local location, cameraRotation
    if U.valid(pcm) then
        local okLoc, value = pcall(function() return pcm:GetCameraLocation() end)
        if okLoc then location = pointFrom(value) end
        local okRot, rot = pcall(function() return pcm:GetCameraRotation() end)
        if okRot then cameraRotation = rotationFrom(rot) end
    end
    local controlRotation
    local okCtrl, ctrl = pcall(function() return controller:GetControlRotation() end)
    if okCtrl then controlRotation = rotationFrom(ctrl) end
    if not controlRotation then
        controlRotation = rotationFrom(U.field(controller, 'ControlRotation'))
    end
    if not location or not cameraRotation or not controlRotation then
        -- Native GetPlayerViewPoint has two out-parameter structs. On this
        -- UE4SS build out parameters are passed as Lua tables.
        local locationTable, rotationTable = {}, {}
        local okView, a, b = pcall(function()
            return controller:GetPlayerViewPoint(locationTable, rotationTable)
        end)
        if okView then
            if not location then
                location = pointFrom(locationTable) or pointFrom(a)
                if not location and type(locationTable) == 'table' then
                    for _, value in pairs(locationTable) do
                        location = pointFrom(value)
                        if location then break end
                    end
                end
            end
            if not cameraRotation then
                cameraRotation = rotationFrom(rotationTable) or rotationFrom(b)
                if not cameraRotation and type(rotationTable) == 'table' then
                    for _, value in pairs(rotationTable) do
                        cameraRotation = rotationFrom(value)
                        if cameraRotation then break end
                    end
                end
            end
        end
    end
    if not location and U.valid(pawn) then
        local pawnLocation = actorLocation(pawn)
        if pawnLocation then
            location = { X = pawnLocation.X, Y = pawnLocation.Y, Z = pawnLocation.Z + 64 }
        end
    end
    if not controlRotation then controlRotation = cameraRotation end
    if not cameraRotation then cameraRotation = controlRotation end
    local fovH = nil
    if U.valid(pcm) then
        local okFov, value = pcall(function() return pcm:GetFOVAngle() end)
        if okFov then
            local number = tonumber(value)
            if number and number == number and number >= 5 and number <= 170 then fovH = number end
        end
    end
    return {
        location = location,
        controlRotation = controlRotation,
        cameraRotation = cameraRotation,
        fov = fovH,
        valid = location ~= nil and controlRotation ~= nil,
    }
end

local function forwardVector(rotation)
    local pitch = (tonumber(rotation.Pitch) or 0) * RAD
    local yaw = (tonumber(rotation.Yaw) or 0) * RAD
    local cp = math.cos(pitch)
    return cp * math.cos(yaw), cp * math.sin(yaw), math.sin(pitch)
end

local function angleTo(view, point)
    local curPitch, curYaw = tonumber(view.controlRotation.Pitch) or 0, tonumber(view.controlRotation.Yaw) or 0
    local fx, fy, fz = forwardVector({ Pitch = curPitch, Yaw = curYaw, Roll = 0 })
    local dx = point.X - view.location.X
    local dy = point.Y - view.location.Y
    local dz = point.Z - view.location.Z
    local length = math.sqrt(dx * dx + dy * dy + dz * dz)
    if length < 1e-4 then return nil end
    local dot = clamp((dx * fx + dy * fy + dz * fz) / length, -1, 1)
    local angle = math.acos(dot) * DEG
    local horizontal = math.sqrt(dx * dx + dy * dy)
    local pitch = atan2(dz, horizontal) * DEG
    local yaw = atan2(dy, dx) * DEG
    return angle, yaw, pitch, length
end

local function distanceBetween(a, b)
    local dx = a.X - b.X
    local dy = a.Y - b.Y
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local libraryCache = nil
local function widgetLibrary()
    if libraryCache and U.usable(libraryCache) then return libraryCache end
    libraryCache = nil
    local ok, classObject = pcall(StaticFindObject, '/Script/UMG.WidgetLayoutLibrary')
    if not ok or not U.valid(classObject) then return nil end
    local okCdo, cdo = pcall(function() return classObject:GetCDO() end)
    if okCdo and U.usable(cdo) then
        libraryCache = cdo
        return cdo
    end
    return nil
end

local function xyFromValue(value)
    if value == nil or value == true or value == false then return nil end
    local x, y
    local ok = pcall(function()
        x, y = tonumber(value.X), tonumber(value.Y)
    end)
    if not ok then return nil end
    if x == nil or y == nil or x ~= x or y ~= y then return nil end
    return x, y
end

local function parseProjection(a, b, c)
    if a == false then return false end
    if type(b) == 'number' and type(c) == 'number' and b == b and c == c then
        return true, b, c
    end
    local function check(value)
        if value == nil or value == true or value == false then return nil end
        local x, y = xyFromValue(value)
        if x then return true, x, y end
        return nil
    end
    local found, x, y = check(a)
    if found then return true, x, y end
    found, x, y = check(b)
    if found then return true, x, y end
    found, x, y = check(c)
    if found then return true, x, y end
    return nil
end

-- Struct out parameters are passed as Lua tables on this UE4SS build; fields
-- are written into the table (X/Y) or nested under the parameter name.
local function xyFromOutTable(tableValue)
    if type(tableValue) ~= 'table' then return nil end
    local x, y = tonumber(tableValue.X), tonumber(tableValue.Y)
    if x == nil or y == nil then x, y = tonumber(tableValue.x), tonumber(tableValue.y) end
    if x and y then return x, y end
    for _, value in pairs(tableValue) do
        if type(value) == 'table' then
            local vx, vy = tonumber(value.X), tonumber(value.Y)
            if vx == nil or vy == nil then vx, vy = tonumber(value.x), tonumber(value.y) end
            if vx and vy then return vx, vy end
        end
    end
    return nil
end

local function tryProjectOut(call)
    local screen = {}
    local ok, a, b, c = pcall(call, screen)
    if not ok then return nil end
    local status = nil
    if a == true then status = true elseif a == false then status = false end
    local outX, outY = xyFromOutTable(screen)
    local parsedStatus, parsedX, parsedY = parseProjection(a, b, c)
    if parsedStatus == true then return true, parsedX, parsedY end
    if status == false or parsedStatus == false then return false end
    if outX and outY then return true, outX, outY end
    return nil
end

local function tryProjectCall(fn)
    local ok, a, b, c = pcall(fn)
    if not ok then return nil end
    local status, x, y = parseProjection(a, b, c)
    if status == true then return true, x, y end
    if status == false then return false end
    return nil
end

local function manualProject(view, point, width, height, fovH)
    if not view.location then return nil end
    local rotation = view.cameraRotation or view.controlRotation
    if not rotation then return nil end
    local pitch = (tonumber(rotation.Pitch) or 0) * RAD
    local yaw = (tonumber(rotation.Yaw) or 0) * RAD
    local cp, sp = math.cos(pitch), math.sin(pitch)
    local cy, sy = math.cos(yaw), math.sin(yaw)
    local fx, fy, fz = cp * cy, cp * sy, sp
    local rx, ry, rz = -sy, cy, 0
    local ux, uy, uz = -sp * cy, -sp * sy, cp
    local dx = point.X - view.location.X
    local dy = point.Y - view.location.Y
    local dz = point.Z - view.location.Z
    local depth = dx * fx + dy * fy + dz * fz
    if depth <= 1 then return nil end
    local xc = dx * rx + dy * ry + dz * rz
    local yc = dx * ux + dy * uy + dz * uz
    local fov = tonumber(fovH) or 90
    if fov < 5 or fov > 170 then fov = 90 end
    local tanH = math.tan(fov * RAD / 2)
    if tanH <= 0 then return nil end
    local aspect = width / height
    local tanV = tanH / aspect
    local sx = width / 2 + (xc / depth / tanH) * (width / 2)
    local sy2 = height / 2 - (yc / depth / tanV) * (height / 2)
    if sx ~= sx or sy2 ~= sy2 then return nil end
    return sx, sy2
end

local function projectPoint(controller, view, point, width, height, fovH)
    -- Native PlayerController::ProjectWorldLocationToScreen(WorldLocation,
    -- out ScreenLocation, bPlayerViewportRelative). Out parameters are Lua
    -- tables on this UE4SS build; keep return-value variants as fallbacks.
    local okMethod = pcall(function() return controller.ProjectWorldLocationToScreen end)
    if okMethod then
        local status, x, y = tryProjectOut(function(screen)
            return controller:ProjectWorldLocationToScreen(point, screen, true)
        end)
        if status == true then return x, y end
        if status == false then return nil end
        status, x, y = tryProjectOut(function(screen)
            return controller:ProjectWorldLocationToScreen(point, screen)
        end)
        if status == true then return x, y end
        if status == false then return nil end
        status, x, y = tryProjectCall(function()
            return controller:ProjectWorldLocationToScreen(point, true)
        end)
        if status == true then return x, y end
        if status == false then return nil end
        status, x, y = tryProjectCall(function()
            return controller:ProjectWorldLocationToScreen(point)
        end)
        if status == true then return x, y end
        if status == false then return nil end
    end
    local library = widgetLibrary()
    if library then
        local status, x, y = tryProjectOut(function(screen)
            return library:ProjectWorldLocationToScreen(controller, point, screen, true)
        end)
        if status == true then return x, y end
        if status == false then return nil end
        status, x, y = tryProjectCall(function()
            return library:ProjectWorldLocationToScreen(controller, point, true)
        end)
        if status == true then return x, y end
        if status == false then return nil end
    end
    return manualProject(view, point, width, height, fovH)
end

local function viewportSize(controller, viewport)
    if type(viewport) == 'table' then
        local w = tonumber(viewport.width or viewport.Width or viewport.X)
        local h = tonumber(viewport.height or viewport.Height or viewport.Y)
        if w and h and w > 0 and h > 0 then return w, h end
    end
    local library = widgetLibrary()
    if library then
        local ok, size = pcall(function() return library:GetViewportSize(controller) end)
        if ok and size ~= nil then
            local x, y = xyFromValue(size)
            if x and y and x > 0 and y > 0 then return x, y end
        end
    end
    -- Native PlayerController::GetViewportSize(out SizeX, out SizeY).
    local sizeXTable, sizeYTable = {}, {}
    local okPc, a, b = pcall(function() return controller:GetViewportSize(sizeXTable, sizeYTable) end)
    if okPc then
        local x, y = xyFromValue(a)
        if x and y and x > 0 and y > 0 then return x, y end
        if type(a) == 'number' and type(b) == 'number' and a > 0 and b > 0 then return a, b end
        local function scalar(t, key)
            if type(t) ~= 'table' then return nil end
            local value = tonumber(t[key]) or tonumber(t[key:lower()])
            if value then return value end
            for _, candidate in pairs(t) do
                local number = tonumber(candidate)
                if number then return number end
            end
            return nil
        end
        local sizeX = scalar(sizeXTable, 'SizeX')
        local sizeY = scalar(sizeYTable, 'SizeY')
        if sizeX and sizeY and sizeX > 0 and sizeY > 0 then return sizeX, sizeY end
    end
    return nil, nil
end

-- ---------------------------------------------------------------------------
-- Target filtering / selection / aiming
-- ---------------------------------------------------------------------------

local function targetEligible(target, healthPct)
    if target.kind == 'enemy' then
        if settings.enemies ~= true then return false end
    elseif target.kind == 'pigsBells' then
        if settings.pigsBells ~= true then return false end
    elseif target.kind == 'gifts' then
        if settings.gifts ~= true then return false end
    else
        return false
    end
    if target.isBell and settings.healThreshold <= 100 and healthPct ~= nil
        and healthPct > settings.healThreshold then
        return false
    end
    return true
end

local function preferSubset(list, predicate)
    local filtered = {}
    for _, item in ipairs(list) do
        if predicate(item.target) then filtered[#filtered + 1] = item end
    end
    if #filtered > 0 then return filtered end
    return list
end

local function selectTarget(view, healthPct)
    local fov = tonumber(settings.fov) or 20
    local candidates = {}
    local previous = nil
    for _, target in ipairs(cache.targets or {}) do
        if targetEligible(target, healthPct) then
            local angle, yaw, pitch, length = angleTo(view, target.point)
            if angle ~= nil and angle <= fov then
                local entry = {
                    target = target,
                    angle = angle,
                    yaw = yaw,
                    pitch = pitch,
                    length = length,
                }
                candidates[#candidates + 1] = entry
                if cache.selectedKey ~= nil and cache.selectedKey == target.key then
                    previous = entry
                end
            end
        end
    end
    if #candidates == 0 then return nil end

    local priority = settings.priority
    local pool = candidates
    if priority == 'BOSS' then
        pool = preferSubset(candidates, function(target) return target.kind == 'enemy' end)
    elseif priority == 'SPECIALS' then
        pool = preferSubset(candidates, function(target) return target.kind ~= 'enemy' end)
    end

    local best, bestScore = nil, nil
    for _, entry in ipairs(pool) do
        local score
        if priority == 'BOSS' then
            local hp = tonumber(entry.target.hp) or 0
            score = -hp + entry.angle * 1e-6
        else
            score = entry.angle
            if priority == 'SMART' and previous ~= nil and entry == previous then
                -- Small stickiness so SMART does not flip-flop between two
                -- nearly equal targets; still prefers the closest to crosshair.
                score = score - 1.5
            end
        end
        if best == nil or score < bestScore - 1e-9
            or (math.abs(score - bestScore) <= 1e-9 and tostring(entry.target.key) < tostring(best.target.key)) then
            best, bestScore = entry, score
        end
    end
    if best == nil then return nil end
    return best.target, { yaw = best.yaw, pitch = best.pitch }
end

-- ---------------------------------------------------------------------------
-- Magic Bullet: silent shot redirection (Nexus mod 82, own integration)
-- Fired hitscan and projectile shots are redirected to the nearest enemy
-- inside the AIM & ESP FOV circle; the camera/crosshair is never moved.
-- ---------------------------------------------------------------------------
local function sameObject(a, b)
    if a == nil or b == nil then return false end
    local okA, addrA = pcall(function() return a:GetAddress() end)
    local okB, addrB = pcall(function() return b:GetAddress() end)
    if okA and okB and addrA ~= nil and addrB ~= nil then return addrA == addrB end
    return a == b
end

local magicBulletState = {
    startHooked = false,
    itemHooked = false,
    lastTry = 0,
    shots = 0,
    lastTarget = nil,
    logs = {},
}

local function magicLogOnce(key, message)
    if magicBulletState.logs[key] then return end
    magicBulletState.logs[key] = true
    log(message)
end

local function magicParamValue(param)
    if param == nil then return nil end
    local ok, value = pcall(function() return param:get() end)
    if ok and value ~= nil then return value end
    return param
end

local function magicBoneName(hit, bone)
    if bone == nil or bone == '' then return end
    local okF, fname = pcall(FName, bone)
    if okF then
        local okSet = pcall(function() hit.BoneName = fname end)
        if okSet then return end
    end
    pcall(function() hit.BoneName = bone end)
end

local function magicSetHitActor(hit, actor)
    if hit == nil or actor == nil then return false end
    -- UE 5.4+ HitObjectHandle.ReferenceObject
    if pcall(function()
        local handle = hit.HitObjectHandle
        handle.ReferenceObject = actor
        hit.HitObjectHandle = handle
    end) then
        return true
    end
    -- UE 5.0-5.3 HitObjectHandle.Actor
    if pcall(function()
        local handle = hit.HitObjectHandle
        handle.Actor = actor
        hit.HitObjectHandle = handle
    end) then
        return true
    end
    -- Older UE direct field
    if pcall(function() hit.Actor = actor end) then
        return true
    end
    return false
end

local function magicIgnoredTarget(target)
    local text = (tostring(target and target.classShort or '') .. ' '
        .. tostring(target and target.name or '')):lower()
    for _, needle in ipairs(MAGIC_BULLET_IGNORE_LIST) do
        if text:find(needle:lower(), 1, true) then return true end
    end
    return false
end

local function magicSelectTarget(controller, pawn, origin, rotation)
    if not U.valid(controller) or not origin or not rotation then return nil end
    local now = os.clock()
    refreshTargetsIfDue(controller, pawn, now, false)
    local view = {
        location = origin,
        controlRotation = rotation,
        cameraRotation = rotation,
    }
    local fov = tonumber(settings.fov) or 20
    local best, bestInfo = nil, nil
    for _, target in ipairs(cache.targets or {}) do
        if target.kind == 'enemy' and target.point and not magicIgnoredTarget(target) then
            local angle, yaw, pitch, length = angleTo(view, target.point)
            if angle ~= nil and angle <= fov then
                local better = false
                if best == nil or length < bestInfo.length - 1e-6 then
                    better = true
                elseif math.abs(length - bestInfo.length) <= 1e-6 and angle < bestInfo.angle then
                    better = true
                end
                if better then
                    best = target
                    bestInfo = { yaw = yaw, pitch = pitch, angle = angle, length = length }
                end
            end
        end
    end
    if best == nil then return nil end
    return best, bestInfo
end

local function magicPlayerView(controller, pawn)
    local view = buildView(controller, pawn)
    local origin = view.location
    if not origin and U.valid(pawn) then
        local loc = actorLocation(pawn)
        if loc then origin = { X = loc.X, Y = loc.Y, Z = loc.Z + 75.0 } end
    end
    local rotation = rotationFrom(view.controlRotation) or rotationFrom(view.cameraRotation)
    if not rotation then rotation = { Pitch = 0.0, Yaw = 0.0, Roll = 0.0 } end
    return origin, rotation
end

local function onMagicStartBullet(selfArg, NewOwnerArg, TransformArg, ...)
    if settings.magicBullet ~= true then return end
    local ok, err = pcall(function()
        local bullet = magicParamValue(selfArg)
        local owner = magicParamValue(NewOwnerArg)
        local controller = localController()
        local localPawn = getPawn(controller)
        if U.valid(owner) and U.valid(localPawn) and not sameObject(owner, localPawn) then
            -- Do not redirect another co-op player's projectile.
            return
        end
        if not U.valid(localPawn) then return end
        local origin, rotation = magicPlayerView(controller, localPawn)
        local target = magicSelectTarget(controller, localPawn, origin, rotation)
        if not target or not U.valid(bullet) then return end
        local point = target.point
        local moved = false
        if point then
            local okMove = pcall(function() bullet:K2_SetActorLocation(point, true, {}, true) end)
            if okMove then moved = true end
        end
        if moved then
            magicBulletState.shots = magicBulletState.shots + 1
            magicBulletState.lastTarget = target.name
            magicLogOnce('projectile', 'Magic Bullet: projectile redirected to ' .. tostring(target.name)
                .. ' (' .. tostring(target.classShort) .. ')')
        end
    end)
    if not ok then magicLogOnce('projectile-error', 'Magic Bullet projectile hook error: ' .. tostring(err)) end
end

local function onMagicTrace(selfArg, spreadAngle, staticSpreadAngle, OutHitArg, LookAtArg)
    if settings.magicBullet ~= true then return end
    local overridden = false
    local ok, err = pcall(function()
        local weapon = magicParamValue(selfArg)
        local controller = localController()
        local player = nil
        if U.valid(weapon) then player = U.field(weapon, 'OwningPlayer') end
        local localPawn = getPawn(controller)
        if U.valid(player) and U.valid(localPawn) and not sameObject(player, localPawn) then
            return
        end
        if not U.valid(player) then player = localPawn end
        if not U.valid(player) then return end

        local origin, defaultRotation = magicPlayerView(controller, player)
        local look = magicParamValue(LookAtArg)
        local rotation = rotationFrom(look) or defaultRotation
        local target, desired = magicSelectTarget(controller, player, origin, rotation)
        if not target or not desired then return end
        local hit = magicParamValue(OutHitArg)
        if hit == nil then return end

        pcall(function() hit.bBlockingHit = true end)
        magicSetHitActor(hit, target.actor)
        local point = target.point
        if point then
            pcall(function()
                hit.ImpactPoint = { X = point.X, Y = point.Y, Z = point.Z }
                hit.Location = { X = point.X, Y = point.Y, Z = point.Z }
            end)
        end
        if target.bone then magicBoneName(hit, target.bone) end
        if look ~= nil then
            pcall(function()
                look.Pitch = desired.pitch
                look.Yaw = desired.yaw
                look.Roll = 0.0
            end)
        end
        overridden = true
        magicBulletState.shots = magicBulletState.shots + 1
        magicBulletState.lastTarget = target.name
        magicLogOnce('hitscan', 'Magic Bullet: hitscan shot redirected to ' .. tostring(target.name)
            .. ' (' .. tostring(target.classShort) .. ')')
    end)
    if not ok then magicLogOnce('hitscan-error', 'Magic Bullet trace hook error: ' .. tostring(err)) end
    if overridden then return true end
end

local function ensureMagicBulletHooks(force)
    if magicBulletState.startHooked and magicBulletState.itemHooked then return true end
    local now = os.clock()
    if not force and now - magicBulletState.lastTry < 1.0 then
        return magicBulletState.startHooked and magicBulletState.itemHooked
    end
    magicBulletState.lastTry = now

    if not magicBulletState.startHooked then
        local ok, pre, post = pcall(RegisterHook, MAGIC_BULLET_START_BULLET_FN, onMagicStartBullet)
        if ok and pre ~= false then
            magicBulletState.startHooked = true
            magicLogOnce('hook-start', 'Magic Bullet: F_StartBullet hook registered')
        else
            magicLogOnce('hook-start-fail', 'Magic Bullet: F_StartBullet hook not ready yet (' .. tostring(pre or post) .. ')')
        end
    end

    if not magicBulletState.itemHooked then
        local ok = pcall(function()
            local item = FindFirstOf('BP_Item_C')
            if not U.valid(item) then return end
            local current = item:GetClass()
            local classPath = nil
            while current and U.valid(current) do
                local name = current:GetFName():ToString()
                if name == 'BP_Item_C' then
                    classPath = current:GetFullName()
                    break
                end
                local super = current:GetSuperStruct()
                if not super or not U.valid(super) then break end
                current = super
            end
            if not classPath then return end
            local hookPath = string.gsub(classPath, '^%a+%s+', '') .. ':F_TraceBullet'
            local hookOk = pcall(RegisterHook, hookPath, onMagicTrace)
            if hookOk then
                magicBulletState.itemHooked = true
                magicLogOnce('hook-trace', 'Magic Bullet: F_TraceBullet hook registered at ' .. tostring(hookPath))
            end
        end)
        if not ok then
            magicLogOnce('hook-trace-fail', 'Magic Bullet: F_TraceBullet hook scan failed')
        end
    end
    return magicBulletState.startHooked and magicBulletState.itemHooked
end

local function enableMagicBullet()
    if type(RegisterHook) ~= 'function' then
        return false, 'Magic Bullet: RegisterHook is not available on this game build.'
    end
    local ready = ensureMagicBulletHooks(true)
    cache.actorScanStamp = nil
    cache.refreshStamp = nil
    log('Magic Bullet ON (redirects shots to the nearest enemy in the Aim FOV)')
    return true, ready and 'Magic Bullet: ON.' or 'Magic Bullet: ON (waiting for bullet hooks).'
end

disableMagicBullet = function()
    log('Magic Bullet OFF')
    return true, 'Magic Bullet: OFF.'
end

local function smoothAlpha(smooth, now)
    local value = clamp(tonumber(smooth) or 70, 15, 100)
    -- Higher smooth = slower. At 70 -> ~0.32 per 50 ms; at 15 -> ~0.82;
    -- at 100 -> ~0.05, still converging instead of freezing.
    local base = clamp(0.9 * (1 - value / 100) + 0.05, 0.03, 0.95)
    if lastAimClock ~= nil then
        local dt = now - lastAimClock
        if dt > 0 and dt < 1 then
            local steps = clamp(dt / 0.05, 0.2, 5)
            return clamp(1 - (1 - base) ^ steps, 0.01, 0.99)
        end
    end
    return base
end

local function writeControlRotation(controller, pawn, rotation)
    local ok, err = pcall(function() controller:SetControlRotation(rotation) end)
    if ok then return true, 'SetControlRotation' end
    local okField, errField = pcall(function() controller.ControlRotation = rotation end)
    if okField then return true, 'ControlRotation property' end
    local okPawn, errPawn = pcall(function()
        if pawn ~= nil and pawn.SetControlRotation ~= nil then
            pawn:SetControlRotation(rotation)
        else
            error('pawn has no SetControlRotation')
        end
    end)
    if okPawn then return true, 'pawn.SetControlRotation' end
    return false, tostring(err) .. ' | ' .. tostring(errField) .. ' | ' .. tostring(errPawn)
end

-- ---------------------------------------------------------------------------
-- Extra combat features: All Crits, Ricochet Auto-Aim, Bow Homing
-- ---------------------------------------------------------------------------

local featureCache = {
    actors = nil,
    scanStamp = nil,
    worldAddress = nil,
}

local function readProp(object, name)
    if not U.usable(object) then return nil end
    local ok, value = pcall(function() return object[name] end)
    if ok and U.usable(value) then return U.unwrap(value) end
    local okGet, raw = pcall(function() return object:GetPropertyValue(name) end)
    if okGet and U.usable(raw) then return U.unwrap(raw) end
    return nil
end

local function readBoolProp(object, name)
    local value = readProp(object, name)
    if type(value) == 'boolean' then return value end
    return nil
end

local function readNumberProp(object, name)
    local value = readProp(object, name)
    local number = tonumber(value)
    if number and number == number then return number end
    return nil
end

local function readVectorProp(object, name)
    local value = readProp(object, name)
    return pointFrom(value)
end

local function writeBoolProp(object, name, value)
    local okA = pcall(function() object[name] = value end)
    if okA and readBoolProp(object, name) == value then return true end
    local okB = pcall(function() object:SetPropertyValue(name, value) end)
    if okB and readBoolProp(object, name) == value then return true end
    return false
end

local function vectorsClose(a, b, tolerance)
    if a == nil or b == nil then return false end
    local limit = tolerance or 0.05
    return math.abs(a.X - b.X) <= limit
        and math.abs(a.Y - b.Y) <= limit
        and math.abs(a.Z - b.Z) <= limit
end

local function writeVectorProp(object, name, vec, tolerance)
    local payload = { X = vec.X, Y = vec.Y, Z = vec.Z }
    local function verify()
        local after = readVectorProp(object, name)
        return after ~= nil and vectorsClose(after, payload, tolerance or 0.05)
    end
    if pcall(function() object[name] = payload end) and verify() then return true end
    if pcall(function() object:SetPropertyValue(name, payload) end) and verify() then return true end
    if pcall(function()
        local current = object[name]
        if current ~= nil then
            current.X = vec.X
            current.Y = vec.Y
            current.Z = vec.Z
            object[name] = current
        end
    end) and verify() then return true end
    return false
end

local function verifyWritableVectorProperty(object, name, current, speed)
    if object == nil or current == nil then return false end
    local magnitude = tonumber(speed)
    if magnitude == nil then
        magnitude = math.sqrt(current.X * current.X + current.Y * current.Y + current.Z * current.Z)
    end
    local tolerance = math.max(0.05, math.abs(magnitude) * 0.002)
    local delta = math.max(5.0, math.abs(magnitude) * 0.05 + 1.0)
    local probe = { X = current.X + delta, Y = current.Y - delta, Z = current.Z + delta }
    local wrote = writeVectorProp(object, name, probe, tolerance)
    local restored = writeVectorProp(object, name, current, tolerance)
    if not restored then
        pcall(function() object[name] = { X = current.X, Y = current.Y, Z = current.Z } end)
        pcall(function()
            object:SetPropertyValue(name, { X = current.X, Y = current.Y, Z = current.Z })
        end)
        local after = readVectorProp(object, name)
        restored = after ~= nil and vectorsClose(after, current, tolerance)
    end
    return wrote and restored
end

local function arrayCount(array)
    local count = 0
    if array ~= nil then
        pcall(function()
            U.each(array, function() count = count + 1 end)
        end)
    end
    return count
end

local function currentWorldAddress(controller, pawn)
    local owner = U.valid(pawn) and pawn or controller
    if U.valid(owner) then return worldAddressOf(owner) end
    return nil
end

local function scanFeatureActors(worldAddress, now)
    discoverClasses(now)
    local ok, actors = pcall(FindAllOf, 'Actor')
    if not ok or type(actors) ~= 'table' then
        return nil, tostring(actors)
    end
    local enemySet = classCache.enemySet or {}
    local bulletSet = classCache.bulletSet or {}
    local arrowSet = classCache.arrowSet or {}
    local result = { enemies = {}, bullets = {}, arrows = {} }
    local seen = {}
    for _, actor in ipairs(actors) do
        local short = classShortOf(actor)
        local isEnemyClass = short ~= nil and enemySet[short] == true
        local isBulletClass = short ~= nil and (bulletSet[short] == true or short:match('^BP_PlayerBullet') ~= nil)
        local isArrowClass = short ~= nil and (arrowSet[short] == true or short:match('^BP_ArrowProjectile') ~= nil)
        if short and (isEnemyClass or isBulletClass or isArrowClass) then
            if U.valid(actor) then
                local full = fullNameOf(actor)
                if full ~= '' and not full:find('Default__', 1, true) then
                    local actorWorld = worldAddressOf(actor)
                    if worldAddress == nil or (actorWorld ~= nil and actorWorld == worldAddress) then
                        local key = actorKey(actor) or full
                        if key and not seen[key] then
                            seen[key] = true
                            local info = { actor = actor, key = key, classShort = short, full = full }
                            if isEnemyClass then
                                result.enemies[#result.enemies + 1] = info
                            elseif isBulletClass then
                                result.bullets[#result.bullets + 1] = info
                            else
                                result.arrows[#result.arrows + 1] = info
                            end
                        end
                    end
                end
            end
        end
    end
    return result
end

local function findActorsOfClasses(shortList, worldAddress)
    local result, seen = {}, {}
    for _, short in ipairs(shortList) do
        local ok, actors = pcall(FindAllOf, short)
        if ok and type(actors) == 'table' then
            for _, actor in ipairs(actors) do
                if U.valid(actor) then
                    local full = fullNameOf(actor)
                    if full ~= '' and not full:find('Default__', 1, true) then
                        local actorWorld = worldAddressOf(actor)
                        if worldAddress == nil or (actorWorld ~= nil and actorWorld == worldAddress) then
                            local key = actorKey(actor) or full
                            if key and not seen[key] then
                                seen[key] = true
                                result[#result + 1] = {
                                    actor = actor,
                                    key = key,
                                    classShort = short,
                                    full = full,
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    return result
end

-- All Crits -----------------------------------------------------------------

local critState = {
    enemies = {},
    arrows = {},
    enemyPatched = 0,
}

local function applyAutoCritToEnemy(info)
    local key = info.key
    local actor = info.actor
    if critState.enemies[key] then return true, 'already' end
    local array = readProp(actor, 'hitCriticalBonesHitmarker')
    if array == nil then
        logOnce('autocrit-no-array', 'All Crits: hitCriticalBonesHitmarker missing on ' .. tostring(info.classShort) .. '.')
        return false, 'missing critical bone array'
    end
    local original = {}
    pcall(function()
        U.each(array, function(value) original[#original + 1] = value end)
    end)
    local mesh = readProp(actor, 'Mesh')
    if not U.usable(mesh) then
        return false, 'mesh unavailable'
    end
    local okNum, num = pcall(function() return mesh:GetNumBones() end)
    local boneCount = tonumber(num)
    if not okNum or boneCount == nil or boneCount <= 0 then
        return false, 'no bones'
    end
    local limit = math.min(math.floor(boneCount), MAX_CRIT_BONES)
    local bonesTable = {}
    for index = 0, limit - 1 do
        local okName, boneName = pcall(function() return mesh:GetBoneName(index) end)
        if okName and boneName ~= nil then
            bonesTable[#bonesTable + 1] = boneName
        end
    end
    if #bonesTable == 0 then
        return false, 'no bone names'
    end
    -- Union the authored critical-marker bones with every mesh bone so the
    -- list never shrinks (the training target's skeleton only exposes 3
    -- dartboard bones while its authored marker list has 6 head/neck/jaw
    -- names).
    local merged, seenBone = {}, {}
    local function addBone(value)
        if value == nil then return end
        local key
        if type(value) == 'string' then
            key = value
        else
            local okStr, text = pcall(function() return value:ToString() end)
            key = (okStr and type(text) == 'string') and text or tostring(value)
        end
        if key ~= '' and not seenBone[key] then
            seenBone[key] = true
            merged[#merged + 1] = value
        end
    end
    for _, value in ipairs(original) do addBone(value) end
    for _, value in ipairs(bonesTable) do addBone(value) end
    if #merged == 0 then
        return false, 'no bone names'
    end
    local assigned, assignErr = pcall(function() actor.hitCriticalBonesHitmarker = merged end)
    if not assigned then
        assigned, assignErr = pcall(function() actor:SetPropertyValue('hitCriticalBonesHitmarker', merged) end)
    end
    local afterArray = readProp(actor, 'hitCriticalBonesHitmarker')
    local afterCount = arrayCount(afterArray)
    if not assigned or afterCount <= 0 or (afterCount ~= #merged and afterCount <= #original) then
        logOnce('autocrit-assign-fail', 'All Crits: assignment/readback failed on ' .. tostring(info.full)
            .. ' (' .. tostring(assignErr) .. ', readback=' .. tostring(afterCount) .. ').')
        return false, 'assignment failed'
    end
    if afterCount ~= #merged then
        logOnce('autocrit-count-mismatch', 'All Crits: readback count ' .. tostring(afterCount)
            .. ' differs from ' .. tostring(#merged) .. ' bones on ' .. tostring(info.classShort) .. '.')
    end
    critState.enemies[key] = {
        actor = actor,
        full = info.full,
        original = original,
        patchedCount = afterCount,
        originalCount = #original,
    }
    critState.enemyPatched = critState.enemyPatched + 1
    logOnce('autocrit-apply', 'All Crits: patched ' .. tostring(critState.enemyPatched)
        .. ' enemy actor(s); readback count ' .. tostring(afterCount)
        .. ' bones (was ' .. tostring(#original) .. ').')
    return true, 'patched'
end

local function applyAutoCritToArrow(info)
    local key = info.key
    local actor = info.actor
    local entry = critState.arrows[key]
    if entry then
        entry.actor = actor
        if readBoolProp(actor, 'isCritical') == true then return true end
        return writeBoolProp(actor, 'isCritical', true)
    end
    local original = readBoolProp(actor, 'isCritical')
    if original == nil then
        logOnce('autocrit-arrow-prop', 'All Crits: isCritical property missing on arrow ' .. tostring(info.classShort) .. '.')
        return false
    end
    if not writeBoolProp(actor, 'isCritical', true) then
        logOnce('autocrit-arrow-fail', 'All Crits: arrow isCritical write failed on ' .. tostring(info.classShort) .. '.')
        return false
    end
    critState.arrows[key] = { actor = actor, original = original }
    return true
end

local function tickAutoCrit(featureActors)
    for _, info in ipairs(featureActors.enemies or {}) do
        if not critState.enemies[info.key] then pcall(applyAutoCritToEnemy, info) end
    end
    for _, info in ipairs(featureActors.arrows or {}) do
        pcall(applyAutoCritToArrow, info)
    end
    for key, entry in pairs(critState.enemies) do
        if not U.valid(entry.actor) then critState.enemies[key] = nil end
    end
    for key, entry in pairs(critState.arrows) do
        if not U.valid(entry.actor) then critState.arrows[key] = nil end
    end
end

disableAutoCrit = function()
    local restoredEnemies, restoredArrows = 0, 0
    for _, entry in pairs(critState.enemies) do
        local actor = entry.actor
        if U.valid(actor) then
            local ok = pcall(function() actor.hitCriticalBonesHitmarker = entry.original end)
            if not ok then
                ok = pcall(function() actor:SetPropertyValue('hitCriticalBonesHitmarker', entry.original) end)
            end
            if ok then restoredEnemies = restoredEnemies + 1 end
        end
    end
    for _, entry in pairs(critState.arrows) do
        local actor = entry.actor
        if U.valid(actor) then
            if writeBoolProp(actor, 'isCritical', entry.original == true) then
                restoredArrows = restoredArrows + 1
            end
        end
    end
    critState.enemies = {}
    critState.arrows = {}
    critState.enemyPatched = 0
    if restoredEnemies > 0 or restoredArrows > 0 then
        log('All Crits: restored ' .. tostring(restoredEnemies) .. ' enemy bone list(s), '
            .. tostring(restoredArrows) .. ' arrow(s).')
    end
    return true, 'All Crits: OFF.'
end

local function enableAutoCrit()
    if type(FindAllOf) ~= 'function' then
        return false, 'All Crits: enemy API is not available.'
    end
    featureCache.actors = nil
    featureCache.scanStamp = nil
    local now = os.clock()
    local controller = localController()
    local pawn = getPawn(controller)
    local worldAddress = currentWorldAddress(controller, pawn)
    local okScan, result = pcall(scanFeatureActors, worldAddress, now)
    if not okScan or type(result) ~= 'table' then
        logOnce('autocrit-scan-fail', 'All Crits: enemy scan failed: ' .. tostring(result))
        return false, 'All Crits: enemy scan failed.'
    end
    local attempted, patched = 0, 0
    for _, info in ipairs(result.enemies) do
        attempted = attempted + 1
        local ok, success = pcall(applyAutoCritToEnemy, info)
        if ok and success then patched = patched + 1 end
    end
    local arrowAttempted, arrowPatched = 0, 0
    for _, info in ipairs(result.arrows) do
        arrowAttempted = arrowAttempted + 1
        local ok, success = pcall(applyAutoCritToArrow, info)
        if ok and success then arrowPatched = arrowPatched + 1 end
    end
    if (attempted + arrowAttempted) > 0 and (patched + arrowPatched) == 0 then
        pcall(disableAutoCrit)
        local reason = attempted > 0 and 'enemy critical-bone assignment failed' or 'arrow critical write failed'
        return false, 'All Crits: ON failed (' .. reason .. ').'
    end
    local enemyCount, arrowCount = 0, 0
    for _ in pairs(critState.enemies) do enemyCount = enemyCount + 1 end
    for _ in pairs(critState.arrows) do arrowCount = arrowCount + 1 end
    return true, 'All Crits: ON (' .. tostring(enemyCount) .. ' enemies, ' .. tostring(arrowCount) .. ' arrows).'
end

-- Ricochet Auto-Aim ---------------------------------------------------------

local ricochetState = {
    snapshots = {},
    lastCall = {},
    callBroken = false,
    callAttempts = 0,
}

local function readBulletRicochets(bullet)
    local lower = readNumberProp(bullet, 'ricochetsLeft')
    if lower ~= nil then return lower, 'ricochetsLeft' end
    local upper = readNumberProp(bullet, 'RicochetsLeft')
    if upper ~= nil then return upper, 'RicochetsLeft' end
    return nil, nil
end

local function writeNumberProperty(bullet, name, value)
    local okA = pcall(function() bullet[name] = value end)
    if okA and readNumberProp(bullet, name) == value then return true end
    local okB = pcall(function() bullet:SetPropertyValue(name, value) end)
    if okB and readNumberProp(bullet, name) == value then return true end
    return false
end

local function tickRicochetAutoAim(now, featureActors)
    local target = math.max(1, clamp(round(tonumber(settings.ricochets) or 0), 0, 6))
    for _, info in ipairs(featureActors.bullets or {}) do
        local bullet = info.actor
        if U.valid(bullet) then
            local current, propName = readBulletRicochets(bullet)
            if current == nil then
                if writeNumberProperty(bullet, 'ricochetsLeft', target) then
                    current, propName = target, 'ricochetsLeft'
                elseif writeNumberProperty(bullet, 'RicochetsLeft', target) then
                    current, propName = target, 'RicochetsLeft'
                end
            end
            if current ~= nil then
                local snapshot = ricochetState.snapshots[info.key]
                if snapshot == nil then
                    snapshot = {
                        actor = bullet,
                        original = current,
                        prop = propName,
                        lastWritten = nil,
                    }
                    ricochetState.snapshots[info.key] = snapshot
                end
                snapshot.actor = bullet
                if propName ~= nil then snapshot.prop = propName end
                if current < target then
                    local prop = propName or snapshot.prop or 'ricochetsLeft'
                    if writeNumberProperty(bullet, prop, target) then
                        snapshot.lastWritten = target
                        logOnce('ricochet-apply', 'Ricochet auto-aim: ricochetsLeft set to ' .. tostring(target)
                            .. ' on live bullet (' .. tostring(info.classShort) .. ').')
                    else
                        logOnce('ricochet-write-fail', 'Ricochet auto-aim: failed to write ricochetsLeft='
                            .. tostring(target) .. '.')
                    end
                end
            end
            if readBoolProp(bullet, 'isRicocheting') == true and not ricochetState.callBroken then
                local last = ricochetState.lastCall[info.key]
                if last == nil or now < last or (now - last) >= RICOCHET_CALL_INTERVAL then
                    ricochetState.lastCall[info.key] = now
                    ricochetState.callAttempts = ricochetState.callAttempts + 1
                    local ok, err = pcall(function() bullet:F_MakeBulletRicochetOnNearestEnemy() end)
                    if ok then
                        logOnce('ricochet-call-ok', 'Ricochet auto-aim: F_MakeBulletRicochetOnNearestEnemy called on live bullet.')
                    else
                        ricochetState.callBroken = true
                        logOnce('ricochet-call-fail', 'Ricochet auto-aim: F_MakeBulletRicochetOnNearestEnemy call failed; '
                            .. 'stopping calls (property enforcement continues): ' .. tostring(err))
                    end
                end
            end
        end
    end
    for key, snapshot in pairs(ricochetState.snapshots) do
        if not U.valid(snapshot.actor) then ricochetState.snapshots[key] = nil end
    end
    local callKeys = 0
    for _ in pairs(ricochetState.lastCall) do callKeys = callKeys + 1 end
    if callKeys > 128 then
        local liveKeys = {}
        for _, info in ipairs(featureActors.bullets or {}) do liveKeys[info.key] = true end
        for key in pairs(ricochetState.lastCall) do
            if not liveKeys[key] then ricochetState.lastCall[key] = nil end
        end
    end
end

local function enableRicochetAutoAim()
    local bounces = math.max(1, clamp(round(tonumber(settings.ricochets) or 0), 0, 6))
    ricochetState.lastCall = {}
    ricochetState.callBroken = false
    featureCache.actors = nil
    featureCache.scanStamp = nil
    return true, 'Ricochet auto-aim: ON (' .. tostring(bounces) .. ' bounces).'
end

disableRicochetAutoAim = function()
    local restored = 0
    for _, snapshot in pairs(ricochetState.snapshots) do
        if snapshot.lastWritten ~= nil and U.valid(snapshot.actor) then
            local _, propName = readBulletRicochets(snapshot.actor)
            local prop = propName or snapshot.prop or 'ricochetsLeft'
            if writeNumberProperty(snapshot.actor, prop, snapshot.original) then
                restored = restored + 1
            end
        end
    end
    ricochetState.snapshots = {}
    ricochetState.lastCall = {}
    ricochetState.callBroken = false
    ricochetState.callAttempts = 0
    if restored > 0 then
        log('Ricochet auto-aim: restored ricochetsLeft on ' .. tostring(restored) .. ' bullet(s).')
    end
    return true, 'Ricochet auto-aim: OFF.'
end

-- Bow Homing ----------------------------------------------------------------
--
-- Support probe checks, in order:
--   1. Live BP_ArrowProjectile_C / BP_ArrowProjectile_Cryptic_C actors:
--      arrow.ProjectileMovement and arrow properties Velocity, Direction,
--      DirectionVector, MoveDirection. Each vector candidate is write-tested
--      with its current value + readback verification.
--   2. No live arrow: the arrow class CDO's ProjectileMovement (or arrow)
--      vector property schema, also same-value write/readback checked on the
--      template. Numeric InitialSpeed alone is recorded but rejected because
--      it cannot steer direction.
-- If neither yields a writable vector property the toggle returns
-- false, 'Bow Homing is not available on this game build.' (details in
-- state.toggleReasons.bowHoming).
local BOW_VECTOR_PROPS = { 'Velocity', 'Direction', 'DirectionVector', 'MoveDirection' }

local bowHomingProbe = {
    stamp = nil,
    available = false,
    mechanism = nil,
    reason = 'Bow Homing is not available on this game build.',
    checked = nil,
}

local bowRuntime = {
    broken = false,
    steered = 0,
    lastSteered = nil,
}

local function vectorMechanismForPM(pm)
    if not U.usable(pm) then return nil end
    for _, prop in ipairs(BOW_VECTOR_PROPS) do
        local vec = readVectorProp(pm, prop)
        if vec ~= nil then
            return { obj = pm, prop = prop, current = vec, owner = 'ProjectileMovement' }
        end
    end
    return nil
end

local function vectorMechanismForArrow(arrow)
    local pm = readProp(arrow, 'ProjectileMovement')
    local mechanism = vectorMechanismForPM(pm)
    if mechanism then return mechanism end
    for _, prop in ipairs(BOW_VECTOR_PROPS) do
        local vec = readVectorProp(arrow, prop)
        if vec ~= nil then
            return { obj = arrow, prop = prop, current = vec, owner = 'Arrow' }
        end
    end
    return nil
end

local function arrowCdoFor(short)
    local classObject = classCache.arrowClasses and classCache.arrowClasses[short] or nil
    if not U.usable(classObject) and type(StaticFindObject) == 'function' then
        for _, path in ipairs(ARROW_CDO_PATHS) do
            if path:find(short, 1, true) then
                local ok, found = pcall(StaticFindObject, path)
                if ok and U.usable(found) then
                    classObject = found
                    break
                end
            end
        end
    end
    if not U.usable(classObject) then return nil end
    local ok, cdo = pcall(function() return classObject:GetCDO() end)
    if ok and U.usable(cdo) then return cdo end
    return nil
end

local function probeBowHomingSupport(force)
    local now = os.clock()
    if not force and bowHomingProbe.stamp ~= nil then
        local age = now - bowHomingProbe.stamp
        if age >= 0 and age < BOW_PROBE_TTL then
            return bowHomingProbe.available, bowHomingProbe.reason
        end
    end
    local available, mechanism = false, nil
    local reason = 'Bow Homing is not available on this game build.'
    local checked = {}
    if type(FindAllOf) ~= 'function' then
        reason = 'Bow Homing is not available on this game build (FindAllOf unavailable).'
    else
        pcall(discoverClasses, now)
        local arrowList = (classCache.arrowList and #classCache.arrowList > 0) and classCache.arrowList or KNOWN_ARROW_CLASSES
        checked.arrowClasses = arrowList
        local controller = localController()
        local pawn = getPawn(controller)
        local worldAddress = currentWorldAddress(controller, pawn)
        local liveArrows = findActorsOfClasses(arrowList, worldAddress)
        checked.liveArrows = #liveArrows
        if #liveArrows > 0 then
            local sawVector = false
            for _, info in ipairs(liveArrows) do
                local candidate = vectorMechanismForArrow(info.actor)
                if candidate then
                    sawVector = true
                    local current = readVectorProp(candidate.obj, candidate.prop)
                    if current ~= nil then
                        local speed = math.sqrt(current.X * current.X + current.Y * current.Y + current.Z * current.Z)
                        if verifyWritableVectorProperty(candidate.obj, candidate.prop, current, speed) then
                            available = true
                            mechanism = {
                                kind = 'vector',
                                prop = candidate.prop,
                                owner = candidate.owner,
                                classShort = info.classShort,
                                source = 'live-arrow',
                            }
                            reason = ''
                            checked.source = 'live-arrow'
                            break
                        end
                    end
                end
            end
            if not available then
                if sawVector then
                    reason = 'Bow Homing is not available on this game build (velocity property is not writable).'
                else
                    reason = 'Bow Homing is not available on this game build (no velocity or direction property on live arrow).'
                end
            end
        else
            local hadSchema = false
            for _, short in ipairs(arrowList) do
                local cdo = arrowCdoFor(short)
                if cdo ~= nil then
                    local pm = readProp(cdo, 'ProjectileMovement')
                    local candidate = vectorMechanismForPM(pm)
                    if not candidate then
                        for _, prop in ipairs(BOW_VECTOR_PROPS) do
                            local vec = readVectorProp(cdo, prop)
                            if vec ~= nil then
                                candidate = { obj = cdo, prop = prop, current = vec, owner = 'Arrow' }
                                break
                            end
                        end
                    end
                    if candidate then
                        local current = readVectorProp(candidate.obj, candidate.prop)
                        if current ~= nil then
                            local speed = math.sqrt(current.X * current.X + current.Y * current.Y + current.Z * current.Z)
                            if verifyWritableVectorProperty(candidate.obj, candidate.prop, current, speed) then
                                hadSchema = true
                                mechanism = {
                                    kind = 'vector',
                                    prop = candidate.prop,
                                    owner = candidate.owner,
                                    classShort = short,
                                    source = 'class-default',
                                }
                                break
                            else
                                checked.cdoWriteFailed = true
                            end
                        end
                    end
                    local initialSpeed = nil
                    if U.usable(pm) then
                        initialSpeed = readNumberProp(pm, 'InitialSpeed')
                    else
                        initialSpeed = readNumberProp(cdo, 'InitialSpeed')
                    end
                    if initialSpeed ~= nil then checked.initialSpeedOnly = true end
                else
                    checked.noCdo = true
                end
            end
            if hadSchema then
                available = true
                reason = ''
                checked.source = 'class-default'
            elseif checked.initialSpeedOnly then
                reason = 'Bow Homing is not available on this game build (only InitialSpeed is exposed; no velocity/direction property).'
            elseif checked.cdoWriteFailed then
                reason = 'Bow Homing is not available on this game build (class default velocity property is not writable).'
            else
                reason = 'Bow Homing is not available on this game build.'
            end
        end
    end
    bowHomingProbe.stamp = now
    bowHomingProbe.available = available
    bowHomingProbe.mechanism = mechanism
    bowHomingProbe.reason = reason
    bowHomingProbe.checked = checked
    if force or available then
        local summary = 'Bow homing probe: '
            .. (available
                and ('available via ' .. tostring(mechanism.owner) .. '.' .. tostring(mechanism.prop)
                    .. ' [' .. tostring(mechanism.source) .. ']')
                or ('unavailable: ' .. tostring(reason)))
        local logKey = 'bow-probe:'
            .. (available
                and (tostring(mechanism.source) .. ':' .. tostring(mechanism.owner) .. '.' .. tostring(mechanism.prop))
                or tostring(reason))
        logOnce(logKey, summary)
    end
    return available, reason
end

bowAvailabilityForState = function()
    local ok, available, reason = pcall(probeBowHomingSupport, false)
    if not ok then return false, 'Bow Homing is not available on this game build.' end
    return available == true, reason or 'Bow Homing is not available on this game build.'
end

local function enableBowHoming()
    local available = probeBowHomingSupport(true)
    if not available then
        bowRuntime.broken = false
        return false, 'Bow Homing is not available on this game build.'
    end
    bowRuntime.broken = false
    bowRuntime.steered = 0
    bowRuntime.lastSteered = nil
    featureCache.actors = nil
    featureCache.scanStamp = nil
    return true, 'Bow homing: ON.'
end

disableBowHoming = function()
    bowRuntime.broken = false
    bowRuntime.steered = 0
    bowRuntime.lastSteered = nil
    return true, 'Bow homing: OFF.'
end

local function nearestEnemyForArrow(point, featureActors)
    local best, bestDist = nil, nil
    for _, info in ipairs(featureActors.enemies or {}) do
        local actor = info.actor
        if U.valid(actor) then
            local health = readHealth(actor)
            if health == nil or health > 0 then
                local loc = actorLocation(actor)
                if loc then
                    local d = distanceBetween(point, loc)
                    if bestDist == nil or d < bestDist then
                        best, bestDist = info, d
                    end
                end
            end
        end
    end
    return best, bestDist
end

local function tickBowHoming(featureActors)
    if bowRuntime.broken then return end
    for _, info in ipairs(featureActors.arrows or {}) do
        local arrow = info.actor
        if U.valid(arrow) and readBoolProp(arrow, 'hasHitBpEnemy') ~= true then
            local mechanism = vectorMechanismForArrow(arrow)
            if mechanism then
                local current = readVectorProp(mechanism.obj, mechanism.prop)
                if current then
                    local location = actorLocation(arrow) or pointFrom(readProp(arrow, 'startLoc'))
                    if location then
                        local enemyInfo = nearestEnemyForArrow(location, featureActors)
                        if enemyInfo then
                            local enemy = enemyInfo.actor
                            local enemyLoc = actorLocation(enemy)
                            if enemyLoc then
                                local targetPoint = weakPoint(enemy, enemyInfo.classShort, enemyLoc, true)
                                if targetPoint then
                                    local speed = math.sqrt(current.X * current.X + current.Y * current.Y + current.Z * current.Z)
                                    if speed < 1e-3 then
                                        local pm = readProp(arrow, 'ProjectileMovement')
                                        if U.usable(pm) then
                                            local initial = readNumberProp(pm, 'InitialSpeed')
                                            if initial and initial > 0 then speed = initial end
                                        end
                                    end
                                    if speed > 1e-3 then
                                        local dx = targetPoint.X - location.X
                                        local dy = targetPoint.Y - location.Y
                                        local dz = targetPoint.Z - location.Z
                                        local length = math.sqrt(dx * dx + dy * dy + dz * dz)
                                        if length > 1e-3 then
                                            local ux, uy, uz = dx / length, dy / length, dz / length
                                            local aligned = false
                                            local currentSpeed = math.sqrt(current.X * current.X + current.Y * current.Y + current.Z * current.Z)
                                            if currentSpeed > 1e-3 then
                                                local dot = (current.X * ux + current.Y * uy + current.Z * uz) / currentSpeed
                                                aligned = dot > 0.9995
                                            end
                                            if not aligned then
                                                local desired = { X = ux * speed, Y = uy * speed, Z = uz * speed }
                                                local tolerance = math.max(0.05, speed * 0.02)
                                                if writeVectorProp(mechanism.obj, mechanism.prop, desired, tolerance) then
                                                    bowRuntime.steered = bowRuntime.steered + 1
                                                    bowRuntime.lastSteered = os.clock()
                                                    logOnce('bow-steer', 'Bow homing: steering live arrow via '
                                                        .. tostring(mechanism.owner) .. '.' .. tostring(mechanism.prop) .. '.')
                                                else
                                                    bowRuntime.broken = true
                                                    settings.bowHoming = false
                                                    bowHomingProbe.available = false
                                                    bowHomingProbe.reason = 'Bow Homing is not available on this game build (velocity write failed on live arrow).'
                                                    logOnce('bow-write-fail', 'Bow homing: velocity property write failed on live arrow; steering disabled.')
                                                    break
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            else
                logOnce('bow-no-mechanism', 'Bow homing: live arrow has no readable velocity/direction property; steering skipped.')
            end
        end
    end
end

featureHooks.autoCrit = {
    enable = enableAutoCrit,
    disable = disableAutoCrit,
}

featureHooks.ricochetAutoAim = {
    enable = enableRicochetAutoAim,
    disable = disableRicochetAutoAim,
}

featureHooks.bowHoming = {
    enable = enableBowHoming,
    disable = disableBowHoming,
}

featureHooks.magicBullet = {
    enable = enableMagicBullet,
    disable = disableMagicBullet,
}

resetFeatureRuntime = function()
    featureCache.actors = nil
    featureCache.scanStamp = nil
    featureCache.worldAddress = nil
    bowRuntime.broken = false
    bowRuntime.steered = 0
    bowRuntime.lastSteered = nil
end

local function tickFeatures(controller, pawn, now)
    local owner = U.valid(pawn) and pawn or controller
    local worldAddress = nil
    if U.valid(owner) then worldAddress = worldAddressOf(owner) end
    if featureCache.worldAddress ~= worldAddress then
        featureCache.worldAddress = worldAddress
        featureCache.actors = nil
        featureCache.scanStamp = nil
    end
    local scanDue = featureCache.actors == nil or featureCache.scanStamp == nil
    if not scanDue then
        local age = now - featureCache.scanStamp
        scanDue = age < 0 or age >= FEATURE_SCAN_INTERVAL
    end
    if scanDue then
        local ok, result, err = pcall(scanFeatureActors, worldAddress, now)
        if ok and type(result) == 'table' then
            featureCache.actors = result
        else
            logOnce('feature-scan-fail', 'feature actor scan failed: ' .. tostring(err or result))
            featureCache.actors = nil
        end
        featureCache.scanStamp = now
    end
    local actors = featureCache.actors
    if not actors then return end
    if settings.autoCrit == true then
        local ok, err = pcall(tickAutoCrit, actors)
        if not ok then logOnce('autocrit-tick', 'All Crits tick error: ' .. tostring(err)) end
    end
    if settings.ricochetAutoAim == true then
        local ok, err = pcall(tickRicochetAutoAim, now, actors)
        if not ok then logOnce('ricochet-tick', 'Ricochet auto-aim tick error: ' .. tostring(err)) end
    end
    if settings.bowHoming == true then
        local ok, err = pcall(tickBowHoming, actors)
        if not ok then logOnce('bow-tick', 'Bow homing tick error: ' .. tostring(err)) end
    end
end

local function isShooting(controller, pawn, item)
    if U.field(item, 'isPressingShoot') == true then return true end
    if U.field(item, 'isPressingAim') == true then return true end
    local items = U.field(pawn, 'AC_PlayerItems')
    if U.valid(items) and U.field(items, 'isPressingAimInput') == true then return true end
    if keyDown(controller, leftMouseKey) then return true end
    return false
end

local function rotationDeltaDegrees(a, b)
    if a == nil or b == nil then return nil end
    local ap, ay = tonumber(a.Pitch), tonumber(a.Yaw)
    local bp, by = tonumber(b.Pitch), tonumber(b.Yaw)
    if ap == nil or ay == nil or bp == nil or by == nil then return nil end
    local afx, afy, afz = forwardVector({ Pitch = ap, Yaw = ay, Roll = 0 })
    local bfx, bfy, bfz = forwardVector({ Pitch = bp, Yaw = by, Roll = 0 })
    local dot = clamp(afx * bfx + afy * bfy + afz * bfz, -1, 1)
    return math.acos(dot) * DEG
end

local function pauseAim(reason)
    lastTargetName = nil
    cache.selectedKey = nil
    lastAimClock = nil
    resetBreakawayTrack()
    aimTrack.pendingKey = nil
    aimTrack.pendingSince = nil
    logOnce('pause:' .. tostring(reason), 'aim assist paused: ' .. tostring(reason))
end

local function tickInternal(menuOpen)
    local now = os.clock()
    -- Retry saved aim features that could not be enabled at startup (for
    -- example All Crits before the enemy API is ready).
    if next(pendingHooks) ~= nil and now - pendingHookTryAt >= 1.0 then
        pendingHookTryAt = now
        local done = {}
        for id in pairs(pendingHooks) do
            local ok, message = A.setToggle(id, true)
            if ok then done[#done + 1] = id end
        end
        for _, id in ipairs(done) do pendingHooks[id] = nil end
    end
    local wantAimbot = settings.aimbot == true
    local wantEsp = settings.esp == true
    local wantMagicBullet = settings.magicBullet == true
    local wantFeatures = settings.autoCrit == true
        or settings.ricochetAutoAim == true or settings.bowHoming == true
    if not wantAimbot and not wantEsp and not wantFeatures and not wantMagicBullet then
        if cache.active then
            cache.active = false
            cache.targets = {}
            cache.candidates = {}
            cache.actorScanStamp = nil
            cache.refreshStamp = nil
            cache.worldAddress = nil
        end
        if resetFeatureRuntime ~= nil then pcall(resetFeatureRuntime) end
        lastTargetName = nil
        cache.selectedKey = nil
        lastAimClock = nil
        resetAimTrack(true)
        return
    end
    local controller = localController()
    if not U.valid(controller) then
        clearRuntime()
        cache.targets = {}
        logOnce('no-controller', 'no local player controller; paused.')
        return
    end
    local pawn = getPawn(controller)
    cache.active = true
    if wantFeatures then
        tickFeatures(controller, pawn, now)
    end
    if wantMagicBullet then
        ensureMagicBulletHooks(false)
    end
    if wantAimbot or wantEsp or wantMagicBullet then
        refreshTargetsIfDue(controller, pawn, now, false)
    end

    if not wantAimbot then
        lastTargetName = nil
        cache.selectedKey = nil
        lastAimClock = nil
        resetAimTrack(true)
        return
    end

    if not isPlayerPawn(pawn) then
        pauseAim('pawn is not a player character')
        return
    end
    if U.field(pawn, 'canUseWeapons') == false then
        pauseAim('weapons not usable')
        return
    end
    local item, itemReason = heldItem(pawn)
    if not item then
        pauseAim(itemReason or 'no aimable held item')
        return
    end
    if U.field(item, 'isReloading') == true then
        pauseAim('reloading')
        return
    end
    local triggered = isAimTriggered(controller, pawn, item)
    if settings.autoPause == true then
        if menuOpen == true then
            pauseAim('menu open')
            return
        end
        if U.field(controller, 'bShowMouseCursor') == true and not triggered then
            pauseAim('mouse cursor active')
            return
        end
    end
    local view = buildView(controller, pawn)
    if not view.valid then
        pauseAim('camera unavailable')
        return
    end
    local healthPct = playerHealthPct(pawn, controller)
    local target, desired = selectTarget(view, healthPct)
    if not target or not desired then
        lastTargetName = nil
        cache.selectedKey = nil
        lastAimClock = nil
        resetBreakawayTrack()
        aimTrack.pendingKey = nil
        aimTrack.pendingSince = nil
        return
    end
    lastTargetName = target.name
    cache.selectedKey = target.key
    if settings.mode == 'HOLD' and not triggered then
        lastAimClock = nil
        resetBreakawayTrack()
        return
    end
    -- Switch delay: wait briefly before engaging a different target identity.
    if aimTrack.lastKey ~= nil and aimTrack.lastKey ~= target.key then
        local delay = clamp(tonumber(settings.switchDelay) or 0, 0, 0.5)
        if delay > 0 then
            if aimTrack.pendingKey ~= target.key then
                aimTrack.pendingKey = target.key
                aimTrack.pendingSince = now
            end
            local elapsed = now - (aimTrack.pendingSince or now)
            if elapsed < delay or elapsed < 0 then
                lastAimClock = nil
                resetBreakawayTrack()
                return
            end
        end
        aimTrack.lastKey = target.key
        aimTrack.pendingKey = nil
        aimTrack.pendingSince = nil
        lastAimClock = nil
        resetBreakawayTrack()
    elseif aimTrack.lastKey == nil then
        aimTrack.lastKey = target.key
        aimTrack.pendingKey = nil
        aimTrack.pendingSince = nil
    end
    local currentRotation = rotationFrom(view.controlRotation)
    -- Breakaway: user pulled aim away from the mod's last written rotation.
    if breakawayTrack.untilAt ~= nil then
        if now < breakawayTrack.untilAt then
            lastAimClock = nil
            return
        end
        breakawayTrack.untilAt = nil
    end
    if breakawayTrack.lastPitch ~= nil and breakawayTrack.lastYaw ~= nil
        and breakawayTrack.lastAt ~= nil then
        local age = now - breakawayTrack.lastAt
        if age >= 0 and age <= 0.5 and currentRotation ~= nil then
            local moved = rotationDeltaDegrees(currentRotation, {
                Pitch = breakawayTrack.lastPitch,
                Yaw = breakawayTrack.lastYaw,
                Roll = 0,
            })
            local limit = clamp(tonumber(settings.breakaway) or DEFAULT_BREAKAWAY, 1.5, 8.0)
            if moved ~= nil and moved > limit then
                breakawayTrack.untilAt = now + BREAKAWAY_PAUSE
                breakawayTrack.lastPitch = nil
                breakawayTrack.lastYaw = nil
                breakawayTrack.lastAt = nil
                lastAimClock = nil
                logOnce('breakaway', 'breakaway detected; aim assist paused briefly.')
                return
            end
        end
    end
    local curPitch = (currentRotation and tonumber(currentRotation.Pitch)) or 0
    local curYaw = (currentRotation and tonumber(currentRotation.Yaw)) or 0
    local smoothSetting = settings.smooth
    if isShooting(controller, pawn, item) then smoothSetting = settings.shootSmooth end
    local alpha = smoothAlpha(smoothSetting, now)
    local deltaYaw = normalizeAngle(desired.yaw - curYaw)
    local deltaPitch = desired.pitch - curPitch
    local newYaw = normalizeAngle(curYaw + deltaYaw * alpha)
    local newPitch = clamp(curPitch + deltaPitch * alpha, -89.5, 89.5)
    local rotation = { Pitch = newPitch, Yaw = newYaw, Roll = 0.0 }
    local ok, method = writeControlRotation(controller, pawn, rotation)
    lastAimClock = now
    if ok then
        breakawayTrack.lastPitch = rotation.Pitch
        breakawayTrack.lastYaw = rotation.Yaw
        breakawayTrack.lastAt = now
        logOnce('aim-ok:' .. tostring(method),
            'aim write active via ' .. tostring(method) .. ' (first target: ' .. tostring(target.name) .. ')')
    else
        logOnce('aim-fail', 'aim write failed: ' .. tostring(method))
    end
end

function A.tick(menuOpen)
    local ok, err = pcall(tickInternal, menuOpen == true)
    if not ok then
        logOnce('tick-error', 'tick error: ' .. tostring(err))
    end
end

-- ---------------------------------------------------------------------------
-- ESP data
-- ---------------------------------------------------------------------------

local function espInternal(viewport)
    local controller = localController()
    if not U.valid(controller) then return {} end
    local now = os.clock()
    local pawn = getPawn(controller)
    refreshTargetsIfDue(controller, pawn, now, false)
    local width, height = viewportSize(controller, viewport)
    if not width or not height then return {} end
    local view = buildView(controller, pawn)
    local fovH = view.fov or 90
    local healthPct = playerHealthPct(pawn, controller)
    local entries = {}
    for _, target in ipairs(cache.targets or {}) do
        if targetEligible(target, healthPct) then
            local x, y = projectPoint(controller, view, target.point, width, height, fovH)
            if x and y and x >= 0 and x <= width and y >= 0 and y <= height then
                local distance = 0
                if view.location then
                    distance = distanceBetween(view.location, target.point)
                end
                entries[#entries + 1] = {
                    x = x,
                    y = y,
                    name = target.name,
                    distance = distance,
                    hp = target.hp,
                }
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        if a.name ~= b.name then return a.name < b.name end
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)
    if #entries > MAX_ESP_ENTRIES then
        for index = #entries, MAX_ESP_ENTRIES + 1, -1 do entries[index] = nil end
    end
    return entries
end

function A.espEnabled()
    return settings.esp == true
end

function A.espEntries(viewport)
    if settings.esp ~= true then return {} end
    local ok, entries = pcall(espInternal, viewport)
    if not ok then
        logOnce('esp-error', 'ESP error: ' .. tostring(entries))
        return {}
    end
    if type(entries) ~= 'table' then return {} end
    return entries
end

-- ---------------------------------------------------------------------------
-- Saved mod settings (SETTINGS -> SAVE MOD SETTINGS)
-- ---------------------------------------------------------------------------

local AIM_HOOK_FIELDS = { 'autoCrit', 'bowHoming', 'ricochetAutoAim', 'magicBullet' }
local AIM_PLAIN_TOGGLES = { 'aimbot', 'esp', 'autoPause', 'enemies', 'pigsBells', 'gifts' }

local function savedBool(value)
    return value == true or value == 1 or value == '1' or value == 'true' or value == 'on'
end

function A.exportSettings()
    local data = {}
    for _, id in ipairs(AIM_PLAIN_TOGGLES) do
        data[id] = settings[id] == true
    end
    for _, id in ipairs(AIM_HOOK_FIELDS) do
        data[id] = settings[id] == true or pendingHooks[id] == true
    end
    data.mode = settings.mode
    data.priority = settings.priority
    data.fov = settings.fov
    data.smooth = settings.smooth
    data.shootSmooth = settings.shootSmooth
    data.healThreshold = settings.healThreshold
    data.ricochets = settings.ricochets
    data.switchDelay = settings.switchDelay
    data.breakaway = settings.breakaway
    return data
end

function A.importSettings(data)
    if type(data) ~= 'table' then return false, 'Invalid aim settings.' end
    for _, id in ipairs(AIM_PLAIN_TOGGLES) do
        if data[id] ~= nil then settings[id] = savedBool(data[id]) end
    end
    pendingHooks = {}
    for _, id in ipairs(AIM_HOOK_FIELDS) do
        if data[id] ~= nil then
            local want = savedBool(data[id])
            if want then
                local ok = A.setToggle(id, true)
                if not ok then pendingHooks[id] = true end
            else
                settings[id] = false
            end
        end
    end
    for _, mode in ipairs(MODE_ORDER) do
        if data.mode == mode then settings.mode = mode end
    end
    for _, priority in ipairs(PRIORITY_ORDER) do
        if data.priority == priority then settings.priority = priority end
    end
    local function num(key, fallback)
        local n = tonumber(data[key])
        if n == nil or n ~= n or n == math.huge or n == -math.huge then return fallback end
        return n
    end
    settings.fov = clamp(round(num('fov', settings.fov)), 5, 45)
    settings.smooth = clamp(round(num('smooth', settings.smooth)), 15, 100)
    settings.shootSmooth = clamp(round(num('shootSmooth', settings.shootSmooth)), 20, 100)
    settings.healThreshold = clamp(round(num('healThreshold', settings.healThreshold)), 20, 101)
    settings.ricochets = clamp(round(num('ricochets', settings.ricochets)), 0, 6)
    settings.switchDelay = clamp(math.floor(num('switchDelay', settings.switchDelay) * 100 + 0.5) / 100, 0, 0.5)
    settings.breakaway = clamp(math.floor(num('breakaway', settings.breakaway) * 10 + 0.5) / 10, 1.5, 8.0)
    cache.actorScanStamp = nil
    cache.refreshStamp = nil
    log(string.format('saved settings restored: aim=%s esp=%s mode=%s priority=%s fov=%d smooth=%d',
        tostring(settings.aimbot), tostring(settings.esp), tostring(settings.mode),
        tostring(settings.priority), settings.fov, settings.smooth))
    return true, 'Aim settings restored.'
end

return A
