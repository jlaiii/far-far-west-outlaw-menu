-- Outlaw Menu - combat, world and fun cheats for Far Far West 0.4.0.2.
-- Local-only module: no external dependencies beyond UEHelpers and OutlawMenuUtil.
-- Every field/function below was verified on the 0.4.0.2 build unless marked
-- otherwise. Sources:
--   * research/current-build-probe.md (live saloon probe, 2026-12-28)
--   * research/FarFarWestCheatMod/Mods/FFW_Cheat/Scripts/main.lua
--   * research/far-far-west-desktop-trainer/FFWTools/src/FFWTrainer/Scripts/
--     UpgradeLimit.lua and Inventory.lua
--   * research/existing-implementations.md sections 4-6
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local C = {}

-- Hashed runtime fields (S_PlayerRuntimeStats / BP_Item_C). Verified in probe
-- log lines 850 and 1005/1012.
local COOLDOWN_FIELDS = {
    'cooldownSpellA_32_D8F383D94883A467CF929A9E452C176D',
    'cooldownSpellB_31_CA70EE57499218F37A2F3F93523EDEC8',
    'cooldownSpellC_30_C211B06A4A281EC29108A48303174C4C',
}
local RECOIL_ALPHA_FIELD = 'T_RecoilAlpha_Alpha_E0C6259F47C1525DC8DCEEB3AEE51A6A'

-- S_PlayerRuntimeStats weapon-ammo blocks (S_ItemDatas), verified in probe
-- section 1/5 and read by DevTest v04combat. Infinite Ammo pins each slot's
-- current magazine/total ammo to its max while the toggle is on.
local WEAPON_DATA_FIELDS = {
    'datasWepA_24_C099A0F04138D662182F8D9C94DCA8C6',
    'datasWepB_25_EE50A5DA4381738DA8C10CB8353016D9',
}
local AMMO_MAG_CURRENT = 'currentMagazineAmmos_10_76E089514907BA2E4DDB1CA16CEC4B6B'
local AMMO_MAG_MAX = 'maxMagazineAmmos_8_E1B199D345F51D5DF152DBBB0371E153'
local AMMO_TOTAL_CURRENT = 'currentTotalAmmos_17_DDF8963D42826C9B6D9A9E92E9563632'
local AMMO_TOTAL_MAX = 'maxTotalAmmos_18_2EACEDBD42C653C7490D2F999719144E'

-- Rapid Fire: caps the equipped weapon's fireRate (shot interval, seconds) at
-- RAPID_FIRE_INTERVAL. The game's own shoot loop reads fireRate live, so
-- holding fire auto-fires at the capped rate and each tap fires immediately.
-- ~14 shots/sec is fast but bounded so bullet spawning cannot overwhelm the game.
local RAPID_FIRE_INTERVAL = 0.07
local RAPID_FIRE_MIN_ORIGINAL = 0.001

-- BP_Enemy_TrainingTarget_C derives from BP_Enemy_C (probe section 2), and
-- FindAllOf matches subclasses (probe: FindAllOf('Actor') listed 2,373 derived
-- actors). The list is kept explicit so mission-only subclasses are covered
-- even if a future build changes that behaviour.
local ENEMY_CLASSES = { 'BP_Enemy_C', 'BP_Enemy_TrainingTarget_C' }
-- Actor.CustomTimeDilation is a verified inherited property on BP_Enemy_C and
-- its subclasses (probe section 2; UE4SS offset AActor::CustomTimeDilation).
local ENEMY_TIME_SCALE = 0.0001

local STATS_UI_CLASS = 'UI_Equipment_Item_C'
local STATS_UI_PATH = '/Game/Interfaces/Equipment/UI_Equipment_Item.UI_Equipment_Item_C'
-- Blueprint hook path from trainer UpgradeLimit.lua. Blueprint hooks did not
-- fire under the 0.4.0.2 signature set (README), so polling is primary.
local STATS_HOOK_PATH = STATS_UI_PATH .. ':F_UpdatePriceAndUpgradesAmount'
local UPGRADE_AMOUNT_FIELD = 'amountAvailableUpgrades'
local UPGRADE_MAX_FIELD = 'maxUpgradesAvailable'
local UPGRADE_LABEL_FIELD = 'UpgradesAvailableMax'
local UPGRADE_BUFFER_FIELD = 'bufferNewTweaks'
local INFINITY = '\226\136\158' -- UTF-8 infinity sign for the upgrade label

local TOGGLE_LABELS = {
    god = 'God Mode',
    infiniteDash = 'Infinite Dash',
    noReload = 'No Reload',
    infiniteAmmo = 'Infinite Ammo',
    noRecoil = 'No Recoil',
    rapidFire = 'Rapid Fire',
    noSpellCd = 'No Spell CD',
    weaponsAnywhere = 'Weapons & Spells Anywhere',
    freezeAi = 'Freeze AI',
    enemyIgnore = 'Enemies Ignore You',
    thirdPerson = '3rd Person',
    stats60 = 'Max Upgrade Points',
    lowGravity = 'Low Gravity',
    youNormalSpeed = 'You at Normal Speed',
    unlimitedJump = 'Unlimited Jump',
}
local TOGGLE_ORDER = {
    'god', 'infiniteDash', 'noReload', 'infiniteAmmo', 'noRecoil', 'rapidFire', 'noSpellCd',
    'weaponsAnywhere', 'freezeAi', 'enemyIgnore', 'thirdPerson', 'stats60', 'lowGravity', 'youNormalSpeed',
    'unlimitedJump',
}
local toggleState = {}
-- Weapons & Spells Anywhere is ON by default so gun/spells work in the saloon
-- as soon as you spawn in; the other combat toggles start OFF.
for _, id in ipairs(TOGGLE_ORDER) do toggleState[id] = { on = (id == 'weaponsAnywhere') } end

-- Values shown on the Movement tab. slowMotion is stored as a 0.2..1.0 factor;
-- the UI renders <=1 as a percentage and passes +/-10 deltas.
-- v0.3 (research/v03-probe.md sections 3.1, 3.3, 3.7):
--   thirdPersonDistance = emoteArmLenght in meters (baseline 300 = 3.0 m)
--   damage = player bullet damageBonusPercent multiplier (candidate, probe 3.3)
--   fov = CineCamera.FieldOfView (per-tick reapply; game resets it to 110)
local VALUES = {
    runSpeed = { value = 1.0, min = 1.0, max = 5.0, step = 0.5 },
    jump = { value = 1.0, min = 0.5, max = 30.0, step = 0.25 },
    gravity = { value = 1.0 },
    size = { value = 1.0, min = 0.5, max = 3.0, step = 0.25 },
    slowMotion = { value = 1.0, min = 0.2, max = 1.0, step = 0.1 },
    thirdPersonDistance = { value = 3.0, min = 1.5, max = 8.0, step = 0.5 },
    damage = { value = 1.0, min = 1.0, max = 10.0, step = 0.5 },
    fov = { value = 110.0, min = 60.0, max = 140.0, step = 5.0 },
}

-- Saved original values, keyed by object identity so a new pawn/world gets a
-- fresh baseline without touching an older world.
local saved = {
    moveSpeed = {},
    gravity = {},
    dash = {},
    recoil = {},
    rapid = {},
    jump = {},
    scale = {},
    frozen = {},
    ignored = {},
    slowMotion = { worldKey = nil, world = nil, original = nil, applied = nil },
    upgrades = {},
    -- v0.3 saved originals keyed by object identity.
    arm = {},
    youNormal = {},
    fov = {},
    bullets = {},
}

local thirdState = { applied = false, pawnKey = nil, original = nil }
local rapidFire = {
    itemKey = nil,
    weaponName = nil,
}
local statsHook = nil
local statsHookTriedAt = 0
local statsLabelLogged = false
local slowMotionFault = nil
local lastStatsPatchCount = 0
local freezeCount = 0
local ignoreCount = 0
local lastLog = {}

local function log(message)
    U.log('[Cheats] ' .. tostring(message))
end

-- Throttle repeated tick errors so a missing player or field never floods the log.
local function logOnce(key, message, interval)
    local now = os.time()
    local last = lastLog[key]
    if last and now - last < (interval or 5) then return end
    lastLog[key] = now
    log(message)
end

local function clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

local function snap(value, step)
    return math.floor(value / step + 0.5) * step
end

local function fmt(value)
    local rounded = math.floor(value + 0.5)
    if math.abs(value - rounded) < 0.0001 then return tostring(rounded) end
    local text = string.format('%.2f', value):gsub('0+$', ''):gsub('%.$', '')
    return text
end

local function fullName(object)
    if not U.usable(object) then return '' end
    local ok, name = pcall(function() return object:GetFullName() end)
    if ok and type(name) == 'string' then return name end
    return ''
end

local function isDefaultObject(object)
    return fullName(object):find('Default__', 1, true) ~= nil
end

local function objectKey(object)
    if not U.usable(object) then return nil end
    local ok, address = pcall(function() return object:GetAddress() end)
    return fullName(object) .. '@' .. tostring(ok and address or '?')
end

local function worldOf(object)
    if not U.usable(object) then return nil end
    local ok, world = pcall(function() return object:GetWorld() end)
    if ok and U.valid(world) then return world end
end

local function sameWorld(first, second)
    local wa, wb = worldOf(first), worldOf(second)
    if not wa or not wb then return false end
    return objectKey(wa) == objectKey(wb)
end

-- U.field falls off the end (zero return values) when a property is missing, so
-- always bind its result before calling type().
local function hasNumberField(object, key)
    if not U.usable(object) then return false end
    local value = U.field(object, key)
    return type(value) == 'number'
end

local function hasBoolField(object, key)
    if not U.usable(object) then return false end
    local value = U.field(object, key)
    return type(value) == 'boolean'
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

local function hasFunction(object, key)
    if not U.usable(object) then return false end
    local value = U.field(object, key)
    return isCallable(value)
end

-- Type-preserving numeric property write. Refuses objects/structs/strings and
-- verifies the value by reading it back; SetPropertyValue is a fallback.
local function writeNumber(object, key, want)
    if not U.usable(object) or type(want) ~= 'number' or want ~= want then return false end
    local current = U.field(object, key)
    if type(current) ~= 'number' then return false end
    if math.abs(current - want) < 0.0001 then return true end
    local ok = pcall(function() object[key] = want end)
    if ok then
        local back = U.field(object, key)
        if type(back) == 'number' and math.abs(back - want) < 0.001 then return true end
    end
    local okSet = pcall(function() object:SetPropertyValue(key, want) end)
    if okSet then
        local back = U.field(object, key)
        if type(back) == 'number' and math.abs(back - want) < 0.001 then return true end
    end
    return false
end

local function writeBool(object, key, want)
    if not U.usable(object) or type(want) ~= 'boolean' then return false end
    local current = U.field(object, key)
    if type(current) ~= 'boolean' then return false end
    if current == want then return true end
    local ok = pcall(function() object[key] = want end)
    if ok then
        if U.field(object, key) == want then return true end
    end
    local okSet = pcall(function() object:SetPropertyValue(key, want) end)
    if okSet and U.field(object, key) == want then return true end
    return false
end

-- UserDefinedStruct field write (S_PlayerRuntimeStats). The struct handle is
-- read through its owner property and a fresh property read confirms the write.
local function writeStructNumber(owner, structField, field, want)
    if not U.usable(owner) or type(want) ~= 'number' then return false end
    local stats = U.field(owner, structField)
    if not U.usable(stats) then return false end
    local current = U.field(stats, field)
    if type(current) ~= 'number' then return false end
    if math.abs(current - want) < 0.0001 then return true end
    local ok = pcall(function() stats[field] = want end)
    if ok then
        local back = U.field(stats, field)
        if type(back) == 'number' and math.abs(back - want) < 0.01 then
            local fresh = U.field(owner, structField)
            local freshBack = fresh and U.field(fresh, field)
            if type(freshBack) ~= 'number' or math.abs(freshBack - want) < 0.01 then
                return true
            end
        end
    end
    local okSet = pcall(function() stats:SetPropertyValue(field, want) end)
    if okSet then
        local back = U.field(stats, field)
        if type(back) == 'number' and math.abs(back - want) < 0.01 then return true end
    end
    return false
end

-- Nested struct field write: S_PlayerRuntimeStats -> datasWepA/B -> S_ItemDatas
-- -> currentMagazineAmmos/currentTotalAmmos. A fresh read confirms the write.
local function writeNestedStructNumber(owner, structField, nestedField, field, want)
    if not U.usable(owner) or type(want) ~= 'number' or want ~= want then return false end
    local stats = U.field(owner, structField)
    if not U.usable(stats) then return false end
    local data = U.field(stats, nestedField)
    if not U.usable(data) then return false end
    local current = U.field(data, field)
    if type(current) ~= 'number' then return false end
    if math.abs(current - want) < 0.0001 then return true end
    local ok = pcall(function() data[field] = want end)
    if ok then
        local back = U.field(data, field)
        if type(back) == 'number' and math.abs(back - want) < 0.01 then return true end
    end
    local okSet = pcall(function() data:SetPropertyValue(field, want) end)
    if okSet then
        local back = U.field(data, field)
        if type(back) == 'number' and math.abs(back - want) < 0.01 then return true end
    end
    return false
end

-- Reads one weapon slot's ammo block (S_ItemDatas) from S_PlayerRuntimeStats.
local function ammoSlotState(ps, weaponField)
    if not U.usable(ps) then return nil end
    local stats = U.field(ps, 'playerRuntimeStats')
    if not U.usable(stats) then return nil end
    local data = U.field(stats, weaponField)
    if not U.usable(data) then return nil end
    local magCur = tonumber(U.field(data, AMMO_MAG_CURRENT))
    local magMax = tonumber(U.field(data, AMMO_MAG_MAX))
    local totCur = tonumber(U.field(data, AMMO_TOTAL_CURRENT))
    local totMax = tonumber(U.field(data, AMMO_TOTAL_MAX))
    if not magCur or not magMax or not totCur or not totMax then return nil end
    return { magCur = magCur, magMax = magMax, totCur = totCur, totMax = totMax }
end

local function ammoFieldsAvailable(ps)
    for _, weaponField in ipairs(WEAPON_DATA_FIELDS) do
        if ammoSlotState(ps, weaponField) ~= nil then return true end
    end
    return false
end

-- Only zero-argument Blueprint calls are used, matching the safety rule in the
-- cheat mod header (wrong BP signatures cause native access violations).
local function callZeroArg(object, name)
    if not U.valid(object) then return false end
    local fn = U.field(object, name)
    if not isCallable(fn) then return false end
    local ok = pcall(fn, object)
    return ok == true
end

-- Some Blueprint refresh functions (F_UpdateSpeed, F_UpdateGravity) take one
-- numeric parameter that is ADDED to the matching instance field. After a
-- direct field write, pass 0 so the function only recomputes derived values.
local function callNumberArg(object, name, value)
    if not U.valid(object) then return false end
    local fn = U.field(object, name)
    if not isCallable(fn) then return false end
    local ok = pcall(fn, object, value)
    return ok == true
end

local function pruneInvalid(map)
    for key, record in pairs(map) do
        local object = record.pawn or record.actor or record.ui or record.object
        if object and not U.valid(object) then map[key] = nil end
    end
end

local function localController()
    local ok, controller = pcall(function() return UEHelpers.GetPlayerController() end)
    if ok and U.valid(controller) then return controller end
    local okList, controllers = pcall(FindAllOf, 'PlayerController')
    if okList and type(controllers) == 'table' then
        for _, candidate in ipairs(controllers) do
            if U.valid(candidate) then
                local okLocal, isLocal = pcall(function() return candidate:IsLocalPlayerController() end)
                if okLocal and isLocal then return candidate end
            end
        end
    end
end

local function isPlayerPawn(pawn)
    if not U.valid(pawn) then return false end
    local name = fullName(pawn)
    if name == '' or name:find('Default__', 1, true) then return false end
    if name:find('Freecam', 1, true) or name:find('BP_EmptyPawn', 1, true) then return false end
    return name:find('BP_Player', 1, true) ~= nil
end

-- On the title screen / during loads the controller does not possess a player
-- pawn, so the 150 ms tick used to run two FindAllOf scans every tick. Cache
-- the miss for half a second and reuse a valid hit.
local pawnFallbackCache = { value = nil, at = -100 }

local function findLocalPlayerPawn()
    local now = os.clock()
    local cached = pawnFallbackCache.value
    if cached ~= nil and U.valid(cached) then return cached end
    if pawnFallbackCache.at >= 0 and (now - pawnFallbackCache.at) >= 0 and (now - pawnFallbackCache.at) < 0.5 then
        return nil
    end
    for _, className in ipairs({ 'BP_Player_C', 'BP_Player_Lobby_C' }) do
        local ok, list = pcall(FindAllOf, className)
        if ok and type(list) == 'table' then
            for _, candidate in ipairs(list) do
                if isPlayerPawn(candidate) and not isDefaultObject(candidate) then
                    local okLocal, isLocal = pcall(function() return candidate:IsLocallyControlled() end)
                    if okLocal and isLocal then
                        pawnFallbackCache.value = candidate
                        pawnFallbackCache.at = now
                        return candidate
                    end
                end
            end
        end
    end
    pawnFallbackCache.value = nil
    pawnFallbackCache.at = now
    return nil
end

-- Local player context shared by state() and every action. Cheap and safe on
-- the title screen / when no pawn is possessed.
local function context()
    local ctx = {
        controller = localController(),
        pawn = nil,
        playerState = nil,
        pawnName = '',
        isLobby = false,
        freecam = false,
    }
    if U.valid(ctx.controller) then
        local possessed = U.field(ctx.controller, 'Pawn')
        if not U.valid(possessed) then
            possessed = U.field(ctx.controller, 'AcknowledgedPawn')
        end
        if U.valid(possessed) then
            local name = fullName(possessed)
            if name:find('Freecam', 1, true) then
                ctx.freecam = true
            elseif isPlayerPawn(possessed) then
                ctx.pawn = possessed
            end
        end
        ctx.playerState = U.field(ctx.controller, 'PlayerState')
    end
    if not ctx.pawn and not ctx.freecam then
        local fallback = findLocalPlayerPawn()
        if isPlayerPawn(fallback) then ctx.pawn = fallback end
    end
    if U.valid(ctx.pawn) then
        ctx.pawnName = fullName(ctx.pawn)
        ctx.isLobby = ctx.pawnName:find('/L_Lobby.', 1, true) ~= nil
        if not U.valid(ctx.playerState) then
            local ps = U.field(ctx.pawn, 'localPlayerState')
            if not U.valid(ps) then
                local ok, candidate = pcall(function() return ctx.pawn:GetPlayerState() end)
                if ok then ps = candidate end
            end
            if not U.valid(ps) then
                -- Last resort: a unique same-world BP_PlayerState_C. Never pick
                -- among several (multiplayer) player states.
                local okList, list = pcall(FindAllOf, 'BP_PlayerState_C')
                if okList and type(list) == 'table' then
                    local only
                    local count = 0
                    for _, candidate in ipairs(list) do
                        if U.valid(candidate) and not isDefaultObject(candidate)
                            and sameWorld(candidate, ctx.pawn) then
                            count = count + 1
                            only = candidate
                        end
                    end
                    if count == 1 then ps = only end
                end
            end
            if U.valid(ps) then ctx.playerState = ps end
        end
    end
    if not U.valid(ctx.playerState) and U.valid(ctx.controller) then
        ctx.playerState = U.field(ctx.controller, 'PlayerState')
    end
    return ctx
end

-- God Mode works offline and in online co-op (host or guest). Local
-- invincible + health/shield top-up are always applied; as a guest the host
-- owns damage, so SelfRevive.lua also auto-revives on a lethal hit whenever
-- God Mode is ON (v0.5.10 co-op safety net).
local function overallAvailability(ctx)
    if ctx.freecam then
        return false, 'Exit Noclip to use mod options.'
    end
    if not U.valid(ctx.pawn) then
        return false, 'Enter a game or session first.'
    end
    return true, ''
end

local statsClassCache = nil

local function statsUiClass()
    if U.valid(statsClassCache) then return statsClassCache end
    statsClassCache = nil
    if type(StaticFindObject) ~= 'function' then return nil end
    local ok, class = pcall(StaticFindObject, STATS_UI_PATH)
    if ok and U.valid(class) then
        statsClassCache = class
        return class
    end
end

-- Checks the upgrade budget fields on the class default object. Probe section
-- 4: amountAvailableUpgrades=0 and maxUpgradesAvailable=20 exist on 0.4.0.2;
-- UpgradesAvailableMax was not in the class property list.
local function statsUiFields()
    local class = statsUiClass()
    if not U.valid(class) then
        return nil, 'UI_Equipment_Item_C not found on this game build.'
    end
    local ok, cdo = pcall(function() return class:GetCDO() end)
    if not ok or not U.valid(cdo) then
        return nil, 'UI_Equipment_Item_C defaults are not available.'
    end
    if not hasNumberField(cdo, UPGRADE_AMOUNT_FIELD) or not hasNumberField(cdo, UPGRADE_MAX_FIELD) then
        return nil, 'Upgrade budget fields not found on this game build.'
    end
    return { class = class, cdo = cdo }
end

local function toggleAvailability(id, ctx)
    local available, reason = overallAvailability(ctx)
    if not available then return { available = false, reason = reason } end
    local pawn = ctx.pawn
    local ps = ctx.playerState
    if id == 'god' then
        if not U.valid(ps) then return { available = false, reason = 'Player state is not ready.' } end
        if not hasBoolField(ps, 'invincible') then
            return { available = false, reason = 'God mode field not found on this game build.' }
        end
    elseif id == 'infiniteDash' then
        if not hasNumberField(pawn, 'jumpsLeft') or not hasNumberField(pawn, 'currentDashLeft')
            or not hasNumberField(pawn, 'maxDash') then
            return { available = false, reason = 'Dash fields not found on this game build.' }
        end
    elseif id == 'noReload' then
        if not U.valid(ps) then return { available = false, reason = 'Player state is not ready.' } end
        if not hasFunction(ps, 'F_RefillAllAmmo_OwningClient') then
            return { available = false, reason = 'Ammo refill function not found on this game build.' }
        end
    elseif id == 'infiniteAmmo' then
        if not U.valid(ps) then return { available = false, reason = 'Player state is not ready.' } end
        if not hasFunction(ps, 'F_RefillAllAmmo_OwningClient') and not ammoFieldsAvailable(ps) then
            return { available = false, reason = 'Ammo fields not found on this game build.' }
        end
    elseif id == 'noRecoil' then
        if not hasNumberField(pawn, 'weaponRecoil') then
            return { available = false, reason = 'No recoil field found on this game build.' }
        end
    elseif id == 'rapidFire' then
        local items = U.field(pawn, 'AC_PlayerItems')
        local item = U.valid(items) and U.field(items, 'equipedItem') or nil
        if U.valid(item) then
            local rate = U.field(item, 'fireRate')
            if type(rate) ~= 'number' and not hasFunction(item, 'F_Child_Shoot') then
                return { available = false, reason = 'Weapon fire-rate field not found on this game build.' }
            end
        end
    elseif id == 'noSpellCd' then
        if not U.valid(ps) then return { available = false, reason = 'Player state is not ready.' } end
        local stats = U.field(ps, 'playerRuntimeStats')
        if not U.usable(stats) then
            return { available = false, reason = 'Spell cooldown fields not found on this game build.' }
        end
        for _, field in ipairs(COOLDOWN_FIELDS) do
            local value = U.field(stats, field)
            if type(value) ~= 'number' then
                return { available = false, reason = 'Spell cooldown fields not found on this game build.' }
            end
        end
    elseif id == 'weaponsAnywhere' then
        local items = U.field(pawn, 'AC_PlayerItems')
        if not U.valid(items) then
            return { available = false, reason = 'Player items component is not available.' }
        end
        if not hasBoolField(pawn, 'canUseWeapons') or not hasBoolField(items, 'isInShootingRange') then
            return { available = false, reason = 'Weapon/spell lobby fields not found on this game build.' }
        end
    elseif id == 'freezeAi' then
        -- BP_Enemy_C and BP_Enemy_TrainingTarget_C are verified on 0.4.0.2.
    elseif id == 'enemyIgnore' then
        -- BP_Enemy_C enemies expose detectRadius/detectRadiusCached,
        -- attackTarget and attackTargetTypes; applied live while ON and
        -- restored from saved originals.
    elseif id == 'thirdPerson' then
        if not hasFunction(pawn, 'F_SetThirdPersonMode') and not hasBoolField(pawn, 'isTpsMode') then
            return { available = false, reason = 'No third-person API found on this game build.' }
        end
    elseif id == 'stats60' then
        if not ctx.isLobby then
            return { available = false, reason = 'Only available in the saloon.' }
        end
        local _, fieldsReason = statsUiFields()
        if fieldsReason then return { available = false, reason = fieldsReason } end
    elseif id == 'lowGravity' then
        if not hasNumberField(pawn, 'buffGravity') then
            return { available = false, reason = 'Gravity buff field not found on this game build.' }
        end
    elseif id == 'youNormalSpeed' then
        -- AActor.CustomTimeDilation is verified on the local pawn (probe 3.2).
        if not hasNumberField(pawn, 'CustomTimeDilation') then
            return { available = false, reason = 'Custom time dilation field not found on this game build.' }
        end
    elseif id == 'unlimitedJump' then
        if not hasNumberField(pawn, 'jumpsLeft') then
            return { available = false, reason = 'Jump counter field not found on this game build.' }
        end
    else
        return { available = false, reason = 'Unknown mod option.' }
    end
    return { available = true, reason = '' }
end

--##############################################################################
-- Toggle implementations
--##############################################################################

-- God Mode: playerState.invincible=true, health kept at max, shield kept at max.
-- Sources: cheat mod C/main:188-211, 724-730; probe section 1
-- (BP_PlayerState_C.invincible, playerHeal/playerMaxHeal,
-- AC_PlayerState_Shield.shieldPointsMax=100). Works offline and in co-op
-- (host or guest); guests also get SelfRevive's automatic revive as a safety
-- net while God Mode is ON (see SelfRevive.tick).
local function applyGod(on, ctx)
    local ps = ctx.playerState
    if not U.valid(ps) then return false, 'Player state is not ready.' end
    if not on then
        if hasBoolField(ps, 'invincible') then writeBool(ps, 'invincible', false) end
        return true
    end
    if not hasBoolField(ps, 'invincible') then
        return false, 'God mode field not found on this game build.'
    end
    if not writeBool(ps, 'invincible', true) then return false, 'Could not write invincible.' end
    local heal = U.field(ps, 'playerHeal')
    local maxHeal = U.field(ps, 'playerMaxHeal')
    if type(heal) == 'number' and type(maxHeal) == 'number' and maxHeal > 0 and heal < maxHeal then
        writeNumber(ps, 'playerHeal', maxHeal)
    end
    local shield = U.field(ps, 'AC_PlayerState_Shield')
    if U.valid(shield) then
        local points = U.field(shield, 'shieldPoints')
        local maxPoints = U.field(shield, 'shieldPointsMax')
        if type(points) == 'number' and type(maxPoints) == 'number' and maxPoints > 0 and points < maxPoints then
            writeNumber(shield, 'shieldPoints', maxPoints)
        end
    end
    return true
end

-- Infinite Dash: jumpsLeft/currentDashLeft/maxDash are verified live fields
-- (probe section 1: 1/1/1 in saloon). maxDash is restored on disable.
local function applyInfiniteDash(on, ctx)
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local jumps = U.field(pawn, 'jumpsLeft')
    local dash = U.field(pawn, 'currentDashLeft')
    local maxDash = U.field(pawn, 'maxDash')
    if type(jumps) ~= 'number' or type(dash) ~= 'number' or type(maxDash) ~= 'number' then
        return false, 'Dash fields not found on this game build.'
    end
    local key = objectKey(pawn)
    if not on then
        for recordKey, record in pairs(saved.dash) do
            saved.dash[recordKey] = nil
            if U.valid(record.pawn) then
                writeNumber(record.pawn, 'maxDash', record.original)
            end
        end
        return true
    end
    if not saved.dash[key] then
        saved.dash[key] = { pawn = pawn, original = maxDash }
    end
    if jumps ~= 9 then writeNumber(pawn, 'jumpsLeft', 9) end
    if dash ~= 9 then writeNumber(pawn, 'currentDashLeft', 9) end
    local targetMax = maxDash > 9 and maxDash or 9
    if maxDash ~= targetMax then writeNumber(pawn, 'maxDash', targetMax) end
    return true
end

-- Unlimited Jump: keeps the game's jump charge (pawn.jumpsLeft) refilled so
-- Space can jump again while airborne. Re-applied on the fast tick; OFF lets
-- the counter return to its normal landing refill.
local function applyUnlimitedJump(on, ctx)
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local jumps = U.field(pawn, 'jumpsLeft')
    if type(jumps) ~= 'number' then return false, 'Jump counter field not found on this game build.' end
    if not on then return true end
    if jumps < 9 then
        if not writeNumber(pawn, 'jumpsLeft', 9) then
            return false, 'Could not write jump counter.'
        end
    end
    return true
end

-- True when any readable weapon slot has missing magazine or reserve ammo.
local function ammoBelowMax(ps)
    for _, weaponField in ipairs(WEAPON_DATA_FIELDS) do
        local slot = ammoSlotState(ps, weaponField)
        if slot then
            if slot.magMax > 0 and slot.magCur < slot.magMax then return true end
            if slot.totMax > 0 and slot.totCur < slot.totMax then return true end
        end
    end
    return false
end

-- No Reload: BP_PlayerState_C:F_RefillAllAmmo_OwningClient() is verified
-- 0-parameter (probe fninfo log line 1089; cheat mod C/main:235-239).
-- Only invoke the game RPC when ammo is actually missing; calling it every
-- 150 ms while the magazine is already full just adds needless Lua/game calls.
local function applyNoReload(on, ctx)
    if not on then return true end
    local ps = ctx.playerState
    if not U.valid(ps) then return false, 'Player state is not ready.' end
    if ammoFieldsAvailable(ps) and not ammoBelowMax(ps) then return true end
    if not callZeroArg(ps, 'F_RefillAllAmmo_OwningClient') then
        return false, 'Ammo refill function failed.'
    end
    return true
end

-- Infinite Ammo: keeps both weapon slots' magazine and reserve ammo pinned to
-- their maximum values (S_PlayerRuntimeStats.datasWepA/B -> S_ItemDatas) and
-- also calls the game's own F_RefillAllAmmo_OwningClient refill. The 150 ms
-- cheat tick does both; the ~16 ms fast tick only pins the numeric fields so a
-- shot's ammo cost is restored before the next shot and auto-reload never
-- starts (Rapid Fire + Infinite Ammo keeps spraying with a full magazine).
local function pinAmmoFields(ps)
    local pinned, failed = 0, 0
    for _, weaponField in ipairs(WEAPON_DATA_FIELDS) do
        local slot = ammoSlotState(ps, weaponField)
        if slot then
            if slot.magMax > 0 and slot.magCur < slot.magMax then
                if writeNestedStructNumber(ps, 'playerRuntimeStats', weaponField, AMMO_MAG_CURRENT, slot.magMax) then
                    pinned = pinned + 1
                else
                    failed = failed + 1
                end
            end
            if slot.totMax > 0 and slot.totCur < slot.totMax then
                if writeNestedStructNumber(ps, 'playerRuntimeStats', weaponField, AMMO_TOTAL_CURRENT, slot.totMax) then
                    pinned = pinned + 1
                else
                    failed = failed + 1
                end
            end
        end
    end
    return pinned, failed
end

local function applyInfiniteAmmo(on, ctx)
    if not on then return true end
    local ps = ctx.playerState
    if not U.valid(ps) then return false, 'Player state is not ready.' end
    local pinned, failed = pinAmmoFields(ps)
    if pinned > 0 then
        -- Write succeeded; one refill keeps the game's own ammo UI in sync.
        callZeroArg(ps, 'F_RefillAllAmmo_OwningClient')
        return true
    end
    if failed > 0 then return false, 'Could not write ammo fields.' end
    if ammoFieldsAvailable(ps) then return true end
    local refilled = callZeroArg(ps, 'F_RefillAllAmmo_OwningClient')
    if refilled then return true end
    return false, 'Ammo fields not found on this game build.'
end

local function fastPinInfiniteAmmo(ctx)
    local ps = ctx.playerState
    if not U.valid(ps) then return end
    local pinned, failed = pinAmmoFields(ps)
    if failed > 0 then
        logOnce('infiniteAmmoFast', 'infiniteAmmo fast: could not write ammo fields.', 5)
    end
end

-- No Recoil: BP_Player_C.weaponRecoil (DoubleProperty, live 0.0) is the only
-- verified player recoil scalar on 0.4.0.2 (probe section 5). Recoil itself is
-- driven by BP_Item_C.F_Recoil + the T_RecoilAlpha timeline; we zero the saved
-- alpha float on the held item as well when present. Both are saved/restored.
local function heldItem(pawn)
    if not U.valid(pawn) then return nil end
    local items = U.field(pawn, 'AC_PlayerItems')
    if not U.valid(items) then return nil end
    local item = U.field(items, 'equipedItem')
    if U.valid(item) then return item end
end

local function applyNoRecoil(on, ctx)
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local current = U.field(pawn, 'weaponRecoil')
    if type(current) ~= 'number' then
        return false, 'No recoil field found on this game build.'
    end
    local key = objectKey(pawn)
    if not on then
        for recordKey, record in pairs(saved.recoil) do
            saved.recoil[recordKey] = nil
            if U.valid(record.pawn) then
                writeNumber(record.pawn, 'weaponRecoil', record.original)
            end
            local info = record.itemInfo
            if info and U.valid(info.item) then
                writeNumber(info.item, RECOIL_ALPHA_FIELD, info.original)
            end
        end
        return true
    end
    local record = saved.recoil[key]
    if not record then
        record = { pawn = pawn, original = current }
        saved.recoil[key] = record
    end
    if current ~= 0 then writeNumber(pawn, 'weaponRecoil', 0.0) end

    local item = heldItem(pawn)
    if U.valid(item) then
        local itemKey = objectKey(item)
        local alpha = U.field(item, RECOIL_ALPHA_FIELD)
        if type(alpha) == 'number' then
            local info = record.itemInfo
            if not info or info.key ~= itemKey then
                if info and U.valid(info.item) then
                    writeNumber(info.item, RECOIL_ALPHA_FIELD, info.original)
                end
                info = { key = itemKey, item = item, original = alpha }
                record.itemInfo = info
            end
            if alpha ~= 0 then writeNumber(item, RECOIL_ALPHA_FIELD, 0.0) end
        end
    end
    return true
end

-- Rapid Fire: BP_Item_C.fireRate is the weapon's shot interval in seconds
-- (pistol 0.3, shotgun 0.3, Winchester 0.5 on the CDOs) and the game's own
-- hold-to-shoot loop reads it live (verified live: 0.07 s gives 5 shots per
-- 350 ms hold; calling F_Child_Shoot from Lua bypasses that delay and overshoots
-- to ~23 shots/sec, so it is not used). While ON, the held weapon's fireRate is
-- capped at RAPID_FIRE_INTERVAL; the original is saved per item actor and
-- restored on OFF/reset/weapon switch.
local function restoreRapidRecord(key)
    local record = saved.rapid[key]
    if not record then return false end
    saved.rapid[key] = nil
    if U.valid(record.item) then
        writeNumber(record.item, 'fireRate', record.original)
        return true
    end
    return false
end

local function restoreRapidAll()
    local restored = 0
    for key in pairs(saved.rapid) do
        if restoreRapidRecord(key) then restored = restored + 1 end
    end
    rapidFire.itemKey = nil
    rapidFire.weaponName = nil
    return restored
end

local function applyRapidFire(on, ctx)
    if not on then
        restoreRapidAll()
        return true
    end
    local pawn = ctx.pawn
    -- Wait silently during level loads, in freecam, or in the saloon where the
    -- BP_Item_Empty placeholder is not a usable weapon.
    if not U.valid(pawn) then return true end
    if U.field(pawn, 'canUseWeapons') ~= true then return true end
    local item = heldItem(pawn)
    if not U.valid(item) then return true end
    local rate = U.field(item, 'fireRate')
    if type(rate) ~= 'number' or rate < RAPID_FIRE_MIN_ORIGINAL then
        if not hasFunction(item, 'F_Child_Shoot') then
            return false, 'Weapon fire-rate field not found on this game build.'
        end
        return true
    end
    local key = objectKey(item)
    if not key then return true end
    local record = saved.rapid[key]
    if not record then
        -- Weapon switched: restore any other item we had patched.
        for otherKey in pairs(saved.rapid) do
            if otherKey ~= key then restoreRapidRecord(otherKey) end
        end
        record = { item = item, original = rate }
        saved.rapid[key] = record
    end
    if rapidFire.itemKey ~= key then
        rapidFire.itemKey = key
        rapidFire.weaponName = U.text(U.field(item, 'ItemName'))
    end
    local want = math.min(record.original, RAPID_FIRE_INTERVAL)
    if math.abs(rate - want) > 0.0001 then
        if not writeNumber(item, 'fireRate', want) then
            return false, 'Could not write weapon fire rate.'
        end
    end
    return true
end

-- No Spell CD: S_PlayerRuntimeStats cooldown fields verified in probe section 1
-- (same hashed names as trainer Inventory.lua:21-23). No reset function exists
-- on 0.4.0.2 (probe section 8); zeroing each remaining cooldown is safe and
-- cooldowns regenerate naturally, so nothing needs restoring.
local function applyNoSpellCd(on, ctx)
    if not on then return true end
    local ps = ctx.playerState
    if not U.valid(ps) then return false, 'Player state is not ready.' end
    local stats = U.field(ps, 'playerRuntimeStats')
    if not U.usable(stats) then
        return false, 'Spell cooldown fields not found on this game build.'
    end
    for _, field in ipairs(COOLDOWN_FIELDS) do
        local current = U.field(stats, field)
        if type(current) == 'number' and current > 0 then
            if not writeStructNumber(ps, 'playerRuntimeStats', field, 0.0) then
                return false, 'Could not write spell cooldown.'
            end
        end
    end
    return true
end

-- Weapons & Spells Anywhere: force the lobby-only gate fields so the gun and
-- spells work in the saloon. Live-verified fields: BP_Player_Lobby_C.canUseWeapons
-- (false in the saloon) and AC_PlayerItems.isInShootingRange (false outside the
-- shooting range; F_CanCastSpellHere/F_ThrowSpellInLobbyMessage gate on it).
-- Originals are saved per pawn and restored when the toggle is turned OFF.
local weaponsAnywhere = {}
local WEAPONS_ANYWHERE_ITEM_FIELDS = {
    'isInShootingRange', 'canUseSpells', 'canUseWepA', 'canUseWepB', 'canUseGrenades',
}

local function applyWeaponsAnywhere(on, ctx)
    local pawn = ctx and ctx.pawn
    if not U.valid(pawn) then
        if on then return false, 'No local player is ready.' end
        return true
    end
    local items = U.field(pawn, 'AC_PlayerItems')
    if not U.valid(items) then
        if on then return false, 'Player items component is not available.' end
        return true
    end
    local key = objectKey(pawn)
    if weaponsAnywhere.pawnKey ~= key then
        local record = { pawnKey = key, pawn = pawn, items = items,
            canUseWeapons = U.field(pawn, 'canUseWeapons') }
        for _, field in ipairs(WEAPONS_ANYWHERE_ITEM_FIELDS) do
            record[field] = U.field(items, field)
        end
        weaponsAnywhere = record
    else
        weaponsAnywhere.pawn = pawn
        weaponsAnywhere.items = items
    end
    if on then
        if not writeBool(pawn, 'canUseWeapons', true) then
            return false, 'Could not set canUseWeapons.'
        end
        for _, field in ipairs(WEAPONS_ANYWHERE_ITEM_FIELDS) do
            if hasBoolField(items, field) then writeBool(items, field, true) end
        end
        return true
    end
    local record = weaponsAnywhere
    weaponsAnywhere = {}
    if U.valid(record.pawn) and type(record.canUseWeapons) == 'boolean' then
        writeBool(record.pawn, 'canUseWeapons', record.canUseWeapons)
    end
    if U.valid(record.items) then
        for _, field in ipairs(WEAPONS_ANYWHERE_ITEM_FIELDS) do
            local original = record[field]
            if type(original) == 'boolean' then writeBool(record.items, field, original) end
        end
    end
    return true
end

-- Freeze AI: BP_Enemy_C.F_FreezeEnemy/F_Unfreeze are verified 0-param, but
-- their visual/status side effects are unverified; the safe reversible method is
-- Actor.CustomTimeDilation=0.0001 on every enemy in the local world, restored on
-- disable/reset (probe section 2; AActor::CustomTimeDilation offset logged).
local function applyFreezeAi(on, ctx)
    local pawn = ctx.pawn
    if not on then
        local restored = 0
        for key, record in pairs(saved.frozen) do
            saved.frozen[key] = nil
            local actor = record.actor
            if U.valid(actor) then
                if writeNumber(actor, 'CustomTimeDilation', record.original) then
                    restored = restored + 1
                end
            end
        end
        if restored > 0 then log('freeze AI restored ' .. restored .. ' actors') end
        return true
    end
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local seen = {}
    local applied = 0
    for _, className in ipairs(ENEMY_CLASSES) do
        local okList, list = pcall(FindAllOf, className)
        if okList and type(list) == 'table' then
            for _, actor in ipairs(list) do
                if U.valid(actor) then
                    local key = objectKey(actor)
                    if key and not seen[key] and not isDefaultObject(actor) and sameWorld(actor, pawn) then
                        seen[key] = true
                        local record = saved.frozen[key]
                        if not record then
                            local current = U.field(actor, 'CustomTimeDilation')
                            if type(current) == 'number' then
                                record = { actor = actor, original = current }
                                saved.frozen[key] = record
                            end
                        end
                        if record then
                            local current = U.field(actor, 'CustomTimeDilation')
                            if type(current) == 'number' and current ~= ENEMY_TIME_SCALE then
                                if not writeNumber(actor, 'CustomTimeDilation', ENEMY_TIME_SCALE) then
                                    logOnce('freezeWrite', 'Could not write enemy CustomTimeDilation.', 5)
                                end
                            end
                            applied = applied + 1
                        end
                    end
                end
            end
        end
    end
    -- Keep already-frozen actors frozen even if a class scan is temporarily empty;
    -- restore and drop entries whose actor left this world or was destroyed.
    for key, record in pairs(saved.frozen) do
        local actor = record.actor
        if not U.valid(actor) then
            saved.frozen[key] = nil
        elseif not sameWorld(actor, pawn) then
            writeNumber(actor, 'CustomTimeDilation', record.original)
            saved.frozen[key] = nil
        else
            local current = U.field(actor, 'CustomTimeDilation')
            if type(current) == 'number' and current ~= ENEMY_TIME_SCALE then
                writeNumber(actor, 'CustomTimeDilation', ENEMY_TIME_SCALE)
            end
        end
    end
    freezeCount = applied
    return true
end

-- Enemies Ignore You (own toggle): while ON, every enemy in the local world
-- gets detectRadius and detectRadiusCached set to 0, attackTarget/attackTargetTypes
-- and subclass player-target fields cleared, its actor tick paused, and the
-- local player held invincible. Special Cryptic bosses use timed Blueprint
-- attacks and spawned hazard actors that ignore target fields and time
-- dilation; pausing the enemy tick stops direct attack chains and invincibility
-- covers leftover hazards/projectiles. All originals are saved/restored on OFF,
-- RESET ALL, or when the actor leaves the world.
local function enemyTargetCleared(actor)
    if not U.valid(actor) then return true end
    local target = U.field(actor, 'attackTarget')
    return not U.valid(target)
end

local function clearEnemyTarget(actor)
    if enemyTargetCleared(actor) then return true end
    local ok = pcall(function() actor.attackTarget = nil end)
    if ok and enemyTargetCleared(actor) then return true end
    -- Prefer the game's own setter when direct property clearing is ignored.
    local fn = U.field(actor, 'F_SetAttackTarget')
    if isCallable(fn) then
        pcall(fn, actor, nil)
        if enemyTargetCleared(actor) then return true end
    end
    return false
end

local function restoreEnemyTarget(actor, original)
    if not U.valid(actor) then return false end
    if original == nil then return clearEnemyTarget(actor) end
    local ok = pcall(function() actor.attackTarget = original end)
    if ok then
        local back = U.field(actor, 'attackTarget')
        if U.valid(back) and U.text(back) == U.text(original) then return true end
    end
    local fn = U.field(actor, 'F_SetAttackTarget')
    if isCallable(fn) then
        local okFn = pcall(fn, actor, original)
        if okFn then return true end
    end
    return false
end

local function saveTargetTypes(actor)
    local array = U.field(actor, 'attackTargetTypes')
    if array == nil then return nil end
    local values = {}
    local ok = pcall(function()
        U.each(array, function(value) values[#values + 1] = value end)
    end)
    if not ok or #values == 0 then return nil end
    return values
end

local function clearTargetTypes(actor, original)
    if original == nil then return end
    local array = U.field(actor, 'attackTargetTypes')
    if array == nil then return end
    local count = 0
    pcall(function()
        U.each(array, function() count = count + 1 end)
    end)
    if count == 0 then return end
    local ok, err = pcall(function() actor.attackTargetTypes = {} end)
    if not ok then
        logOnce('ignoreTypes', 'Could not clear enemy attackTargetTypes: ' .. tostring(err), 5)
    end
end

local function restoreTargetTypes(actor, original)
    if original == nil then return end
    pcall(function() actor.attackTargetTypes = original end)
end

local function playerRefFieldNames(actor)
    local classObject = nil
    pcall(function() classObject = actor:GetClass() end)
    if not U.valid(classObject) then return {} end
    local names, seen = {}, {}
    local current, guard = classObject, 0
    while current ~= nil and guard < 16 do
        guard = guard + 1
        pcall(function()
            current:ForEachProperty(function(prop)
                local okName, fullName = pcall(function() return prop:GetFullName() end)
                if not okName or type(fullName) ~= 'string' then return end
                local short = fullName:match('([^%.:]+)$') or fullName
                local lower = short:lower()
                if short == '' or seen[short] then return end
                if lower == 'attacktarget' or lower == 'attacktargettypes' or lower == 'playerstate'
                    or lower == 'gamestate' or lower == 'controller' or lower == 'owner'
                    or lower == 'instigator' or lower == 'parentcomponent' or lower == 'rootcomponent' then
                    return
                end
                if lower:find('target', 1, true) or lower:find('player', 1, true)
                    or lower:find('aggro', 1, true) or lower:find('chase', 1, true) then
                    seen[short] = true
                    names[#names + 1] = short
                end
            end)
        end)
        local nextClass = nil
        for _, method in ipairs({ 'GetSuperStruct', 'GetSuperClass' }) do
            local ok, result = pcall(function()
                local fn = current[method]
                if fn ~= nil then return fn(current) end
            end)
            if ok and result ~= nil then
                nextClass = U.unwrap(result)
                if nextClass ~= nil then break end
            end
        end
        if nextClass == nil then
            local ok, result = pcall(function() return current.SuperStruct end)
            if ok and result ~= nil then nextClass = U.unwrap(result) end
        end
        if nextClass ~= nil and U.valid(nextClass) then current = nextClass else current = nil end
    end
    return names
end

local function collectPlayerRefFields(actor, pawn)
    local fields = {}
    local pawnName = U.valid(pawn) and U.text(pawn:GetFullName()) or ''
    for _, name in ipairs(playerRefFieldNames(actor)) do
        local ok, value = pcall(function() return actor[name] end)
        if ok then
            local object = U.unwrap(value)
            if U.valid(object) then
                local objectName = U.text(object:GetFullName())
                if objectName == pawnName or objectName:find('BP_Player', 1, true)
                    or objectName:find('BP_PlayerState', 1, true)
                    or objectName:find('BP_PlayerController', 1, true) then
                    fields[#fields + 1] = { name = name, value = object }
                end
            end
        end
    end
    return fields
end

local function clearPlayerRefFields(actor, fields)
    if fields == nil then return end
    for _, field in ipairs(fields) do
        local current = U.field(actor, field.name)
        if U.valid(current) then
            local objectName = U.text(current:GetFullName())
            if objectName:find('BP_Player', 1, true) or objectName:find('PlayerState', 1, true)
                or objectName:find('PlayerController', 1, true) then
                pcall(function() actor[field.name] = nil end)
            end
        end
    end
end

local function restorePlayerRefFields(actor, fields)
    if fields == nil then return end
    for _, field in ipairs(fields) do
        if U.valid(field.value) then
            pcall(function() actor[field.name] = field.value end)
        end
    end
end

local function restoreEnemyTick(actor, record)
    if record.tickOriginal == nil then return end
    pcall(function() actor:SetActorTickEnabled(record.tickOriginal == true) end)
    record.tickOriginal = nil
    record.tickPaused = nil
end

local function restoreIgnoredAll()
    local restored = 0
    for key, record in pairs(saved.ignored) do
        saved.ignored[key] = nil
        local actor = record.actor
        if U.valid(actor) then
            if record.detectRadius ~= nil then
                writeNumber(actor, 'detectRadius', record.detectRadius)
            end
            if record.detectRadiusCached ~= nil then
                writeNumber(actor, 'detectRadiusCached', record.detectRadiusCached)
            end
            restoreTargetTypes(actor, record.attackTargetTypes)
            restorePlayerRefFields(actor, record.playerFields)
            restoreEnemyTick(actor, record)
            restoreEnemyTarget(actor, record.attackTarget)
            restored = restored + 1
        end
    end
    ignoreCount = 0
    return restored
end

local ignoreInvincibleOwned = false

-- Special Cryptic bosses run timed Blueprint attack chains that do not read
-- attackTarget/attackTargetTypes, ignore actor time dilation and keep damaging
-- with spawned hazard actors. While Enemies Ignore You is ON we therefore also
-- pause each enemy's actor tick and hold the local player invincible. Both are
-- restored on OFF; God Mode keeps ownership when both toggles are ON.
local function setIgnoreInvincibility(on, ctx)
    local ps = ctx and ctx.playerState
    if not U.valid(ps) or not hasBoolField(ps, 'invincible') then return end
    if on then
        if U.field(ps, 'invincible') ~= true then
            if writeBool(ps, 'invincible', true) then ignoreInvincibleOwned = true end
        end
    else
        if ignoreInvincibleOwned and not (toggleState.god and toggleState.god.on)
            and U.field(ps, 'invincible') == true then
            writeBool(ps, 'invincible', false)
        end
        ignoreInvincibleOwned = false
    end
end

local function pauseEnemyTick(actor, record)
    if record.tickOriginal == nil then
        local ok, enabled = pcall(function() return actor:IsActorTickEnabled() end)
        if ok and type(enabled) == 'boolean' then record.tickOriginal = enabled end
    end
    if record.tickOriginal == true and not record.tickPaused then
        local ok, err = pcall(function() actor:SetActorTickEnabled(false) end)
        if ok then
            record.tickPaused = true
        else
            logOnce('ignoreTick', 'Could not pause enemy tick: ' .. tostring(err), 5)
        end
    end
end

local function applyEnemyIgnore(on, ctx)
    local pawn = ctx.pawn
    if not on then
        setIgnoreInvincibility(false, ctx)
        local restored = restoreIgnoredAll()
        if restored > 0 then log('enemies ignore restored ' .. tostring(restored) .. ' actors') end
        return true
    end
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    setIgnoreInvincibility(true, ctx)
    local seen = {}
    local applied = 0
    for _, className in ipairs(ENEMY_CLASSES) do
        local okList, list = pcall(FindAllOf, className)
        if okList and type(list) == 'table' then
            for _, actor in ipairs(list) do
                if U.valid(actor) then
                    local key = objectKey(actor)
                    if key and not seen[key] and not isDefaultObject(actor) and sameWorld(actor, pawn) then
                        seen[key] = true
                        local record = saved.ignored[key]
                        if not record then
                            local radius = U.field(actor, 'detectRadius')
                            local cached = U.field(actor, 'detectRadiusCached')
                            local target = U.field(actor, 'attackTarget')
                            record = {
                                actor = actor,
                                detectRadius = type(radius) == 'number' and radius or nil,
                                detectRadiusCached = type(cached) == 'number' and cached or nil,
                                attackTarget = U.valid(target) and target or nil,
                                attackTargetTypes = saveTargetTypes(actor),
                                playerFields = collectPlayerRefFields(actor, pawn),
                            }
                            saved.ignored[key] = record
                        end
                        if record.detectRadius ~= nil then
                            if not writeNumber(actor, 'detectRadius', 0.0) then
                                logOnce('ignoreRadius', 'Could not write enemy detectRadius.', 5)
                            end
                        end
                        if record.detectRadiusCached ~= nil then
                            if not writeNumber(actor, 'detectRadiusCached', 0.0) then
                                logOnce('ignoreRadiusCached', 'Could not write enemy detectRadiusCached.', 5)
                            end
                        end
                        if not clearEnemyTarget(actor) then
                            logOnce('ignoreTarget', 'Could not clear enemy attackTarget.', 5)
                        end
                        clearTargetTypes(actor, record.attackTargetTypes)
                        clearPlayerRefFields(actor, record.playerFields)
                        pauseEnemyTick(actor, record)
                        applied = applied + 1
                    end
                end
            end
        end
    end
    -- Clean up actors that left the world/died; restore if they still exist.
    for key, record in pairs(saved.ignored) do
        local actor = record.actor
        if not U.valid(actor) then
            saved.ignored[key] = nil
        elseif not sameWorld(actor, pawn) then
            if record.detectRadius ~= nil then writeNumber(actor, 'detectRadius', record.detectRadius) end
            if record.detectRadiusCached ~= nil then writeNumber(actor, 'detectRadiusCached', record.detectRadiusCached) end
            restoreTargetTypes(actor, record.attackTargetTypes)
            restorePlayerRefFields(actor, record.playerFields)
            restoreEnemyTick(actor, record)
            restoreEnemyTarget(actor, record.attackTarget)
            saved.ignored[key] = nil
        elseif not seen[key] then
            -- Actor was not returned by this tick's class scan; keep its saved
            -- values neutralized without repeating work already done above.
            if record.detectRadius ~= nil then writeNumber(actor, 'detectRadius', 0.0) end
            if record.detectRadiusCached ~= nil then writeNumber(actor, 'detectRadiusCached', 0.0) end
            clearEnemyTarget(actor)
            clearTargetTypes(actor, record.attackTargetTypes)
            clearPlayerRefFields(actor, record.playerFields)
            pauseEnemyTick(actor, record)
        end
    end
    ignoreCount = applied
    return true
end

-- 3rd Person: probe section 6 confirms BP_Player_C.F_SetThirdPersonMode(Enabled:Bool),
-- F_AutoCancelTpsMode, isTpsMode=false, SpringArmTpsEmotes (TargetArmLength=300)
-- and CineCameraTpsEmotes. Prefer the game's own function with the verified
-- single boolean argument; fall back to the verified isTpsMode boolean property
-- (with test getter/setter below) if the function is absent.
local function setThirdPerson(pawn, on)
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local fn = U.field(pawn, 'F_SetThirdPersonMode')
    if isCallable(fn) then
        local ok, err = pcall(fn, pawn, on == true)
        if not ok then
            return false, 'Third-person camera call failed: ' .. tostring(err)
        end
        return true
    end
    if hasBoolField(pawn, 'isTpsMode') then
        if not writeBool(pawn, 'isTpsMode', on == true) then
            return false, 'Could not write third-person mode.'
        end
        return true
    end
    return false, 'No third-person API found on this game build.'
end

local function applyThirdPerson(on, ctx)
    local pawn = ctx.pawn
    if not on then
        local wasActive = thirdState.applied or thirdState.pawnKey ~= nil
        local restore = thirdState.original == true
        thirdState.applied = false
        thirdState.pawnKey = nil
        thirdState.original = nil
        if wasActive and U.valid(pawn) then
            local ok, message = setThirdPerson(pawn, restore)
            if not ok then return false, message end
        end
        return true
    end
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local key = objectKey(pawn)
    if thirdState.applied and thirdState.pawnKey == key then
        if hasBoolField(pawn, 'isTpsMode') then
            if U.field(pawn, 'isTpsMode') == true then return true end
        else
            return true
        end
    end
    if not thirdState.applied or thirdState.pawnKey ~= key then
        if hasBoolField(pawn, 'isTpsMode') then
            thirdState.original = U.field(pawn, 'isTpsMode')
        else
            thirdState.original = false
        end
    end
    local ok, message = setThirdPerson(pawn, true)
    if not ok then return false, message end
    thirdState.applied = true
    thirdState.pawnKey = key
    return true
end

-- Low Gravity: pawn.buffGravity=-0.65 then F_UpdateGravity(), restoring the
-- saved original (default 0.0) on off. Sources: cheat mod C/main:222-233;
-- probe fninfo F_UpdateGravity and live buffGravity=0.0.
local function applyLowGravity(on, ctx)
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local current = U.field(pawn, 'buffGravity')
    if type(current) ~= 'number' then
        return false, 'Gravity buff field not found on this game build.'
    end
    local key = objectKey(pawn)
    if not on then
        for recordKey, record in pairs(saved.gravity) do
            saved.gravity[recordKey] = nil
            if U.valid(record.pawn) then
                writeNumber(record.pawn, 'buffGravity', record.original)
                if not callNumberArg(record.pawn, 'F_UpdateGravity', 0) then
                    logOnce('gravityRefresh', 'F_UpdateGravity unavailable.', 10)
                end
            end
        end
        return true
    end
    if not saved.gravity[key] then
        saved.gravity[key] = { pawn = pawn, original = current }
    end
    local want = -0.65
    if math.abs(current - want) > 0.0001 then
        if not writeNumber(pawn, 'buffGravity', want) then
            return false, 'Could not write gravity buff.'
        end
        if not callNumberArg(pawn, 'F_UpdateGravity', 0) then
            logOnce('gravityRefresh', 'F_UpdateGravity unavailable.', 10)
        end
    end
    return true
end

--##############################################################################
-- Value-based cheats (Movement tab)
--##############################################################################

-- Run Speed: F_UpdateSpeed(0) recomputes CharacterMovement.MaxWalkSpeed as
-- base + buffMoveSpeed (measured: 0 -> 605, 605 -> 1210 in the saloon). Store
-- the additive delta as baseWalk * (mult - 1.0) so "x1.5" yields 1.5x speed.
local function applyMoveSpeedValue(mult, ctx)
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local current = U.field(pawn, 'buffMoveSpeed')
    if type(current) ~= 'number' then
        return false, 'Speed buff field not found on this game build.'
    end
    local movement = U.field(pawn, 'CharacterMovement')
    local maxWalk = U.valid(movement) and U.field(movement, 'MaxWalkSpeed') or nil
    if type(maxWalk) ~= 'number' then
        return false, 'Character movement is not ready.'
    end
    local key = objectKey(pawn)
    if mult == 1.0 then
        local record = saved.moveSpeed[key]
        if record then
            saved.moveSpeed[key] = nil
            if U.valid(pawn) then
                writeNumber(pawn, 'buffMoveSpeed', record.original)
                callNumberArg(pawn, 'F_UpdateSpeed', 0)
                log('run speed restored')
            end
        end
        return true
    end
    local record = saved.moveSpeed[key]
    if not record then
        -- MaxWalkSpeed is base + buffMoveSpeed, so the unbuffed base is the
        -- current MaxWalkSpeed minus any pre-existing buff.
        record = { pawn = pawn, original = current, baseWalk = maxWalk - current }
        saved.moveSpeed[key] = record
    end
    local want = record.baseWalk * (mult - 1.0)
    if math.abs(current - want) < 0.001 and record.lastValue == mult then return true end
    if not writeNumber(pawn, 'buffMoveSpeed', want) then
        return false, 'Could not write speed buff.'
    end
    if not callNumberArg(pawn, 'F_UpdateSpeed', 0) then
        logOnce('speedRefresh', 'F_UpdateSpeed unavailable.', 10)
    end
    record.lastValue = mult
    return true
end

-- Jump Height: CharacterMovement.JumpZVelocity saved base * mult. F_UpdateJumpCount
-- exists zero-arg but is not required for changing jump velocity, so it is not
-- called (keep BP calls to the minimum verified set).
local function applyJumpValue(mult, ctx)
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local movement = U.field(pawn, 'CharacterMovement')
    if not U.valid(movement) then return false, 'Character movement is not ready.' end
    local current = U.field(movement, 'JumpZVelocity')
    if type(current) ~= 'number' then
        return false, 'Jump velocity field not found on this game build.'
    end
    local key = objectKey(pawn)
    if mult == 1.0 then
        local record = saved.jump[key]
        if record then
            saved.jump[key] = nil
            if U.valid(movement) then
                writeNumber(movement, 'JumpZVelocity', record.original)
                log('jump height restored')
            end
        end
        return true
    end
    local record = saved.jump[key]
    if not record then
        record = { pawn = pawn, original = current }
        saved.jump[key] = record
    end
    local want = record.original * mult
    if math.abs(current - want) < 0.001 then return true end
    if not writeNumber(movement, 'JumpZVelocity', want) then
        return false, 'Could not write jump velocity.'
    end
    return true
end

-- Player Size: base scale saved from GetActorScale3D() and multiplied with
-- SetActorScale3D({X,Y,Z}); reset restores the saved base scale.
local function applySizeValue(mult, ctx)
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local getFn = U.field(pawn, 'GetActorScale3D')
    local setFn = U.field(pawn, 'SetActorScale3D')
    if not isCallable(getFn) or not isCallable(setFn) then
        return false, 'Scale functions not found on this game build.'
    end
    local key = objectKey(pawn)
    if mult == 1.0 then
        local record = saved.scale[key]
        if record then
            saved.scale[key] = nil
            if U.valid(pawn) then
                pcall(setFn, pawn, { X = record.x, Y = record.y, Z = record.z })
                log('player size restored')
            end
        end
        return true
    end
    local record = saved.scale[key]
    if not record then
        local ok, scale = pcall(getFn, pawn)
        local x, y, z
        if ok and scale then
            x, y, z = tonumber(scale.X), tonumber(scale.Y), tonumber(scale.Z)
        end
        if not x or not y or not z then return false, 'Could not read player scale.' end
        record = { pawn = pawn, x = x, y = y, z = z }
        saved.scale[key] = record
    end
    local want = { X = record.x * mult, Y = record.y * mult, Z = record.z * mult }
    local okCur, scale = pcall(getFn, pawn)
    if okCur and scale then
        local cx, cy, cz = tonumber(scale.X), tonumber(scale.Y), tonumber(scale.Z)
        if cx and cy and cz and math.abs(cx - want.X) < 0.001
            and math.abs(cy - want.Y) < 0.001 and math.abs(cz - want.Z) < 0.001 then
            return true
        end
    end
    local okSet, err = pcall(setFn, pawn, want)
    if not okSet then
        return false, 'Could not set player scale: ' .. tostring(err)
    end
    return true
end

--##############################################################################
-- Slow motion (global time dilation)
--##############################################################################

local gameplayStaticsCdo = nil

local function getGameplayStaticsCdo()
    if U.valid(gameplayStaticsCdo) then return gameplayStaticsCdo end
    gameplayStaticsCdo = nil
    if type(StaticFindObject) ~= 'function' then return nil end
    local ok, class = pcall(StaticFindObject, '/Script/Engine.GameplayStatics')
    if not ok or not U.valid(class) then return nil end
    local okCdo, cdo = pcall(function() return class:GetCDO() end)
    if okCdo and U.valid(cdo) then
        gameplayStaticsCdo = cdo
        return cdo
    end
end

local function findWorldSettings(worldContext)
    if not U.valid(worldContext) then return nil end
    local world = worldOf(worldContext)
    if not U.valid(world) then return nil end
    local ok, settings = pcall(function() return world:GetWorldSettings() end)
    if ok and U.valid(settings) then return settings end
    local okProp, prop = pcall(function() return U.field(world, 'WorldSettings') end)
    if okProp and U.valid(prop) then return prop end
    local okList, list = pcall(FindAllOf, 'WorldSettings')
    if okList and type(list) == 'table' then
        for _, candidate in ipairs(list) do
            if U.valid(candidate) and sameWorld(candidate, worldContext) then return candidate end
        end
    end
end

-- Reads the current global time dilation via GameplayStatics (verified engine
-- API path) with a WorldSettings.TimeDilation property fallback.
local function readTimeDilation(worldContext)
    local cdo = getGameplayStaticsCdo()
    if cdo then
        local getFn = U.field(cdo, 'GetGlobalTimeDilation')
        if isCallable(getFn) then
            local ok, value = pcall(getFn, cdo, worldContext)
            value = U.unwrap(value)
            if ok and type(value) == 'number' then return value end
        end
    end
    local settings = findWorldSettings(worldContext)
    if U.valid(settings) then
        local value = U.field(settings, 'TimeDilation')
        if type(value) == 'number' then return value end
    end
end

-- Sets global time dilation through GameplayStatics first, then WorldSettings.
-- Returns true only when the call succeeds and a readback confirms it (or no
-- readback API is available).
local function setTimeDilation(worldContext, value)
    local cdo = getGameplayStaticsCdo()
    if cdo then
        local setFn = U.field(cdo, 'SetGlobalTimeDilation')
        if isCallable(setFn) then
            local ok = pcall(setFn, cdo, worldContext, value)
            if ok then
                local verify = readTimeDilation(worldContext)
                if type(verify) ~= 'number' or math.abs(verify - value) <= 0.02 then
                    return true, 'GameplayStatics'
                end
            end
        end
    end
    local settings = findWorldSettings(worldContext)
    if U.valid(settings) and hasNumberField(settings, 'TimeDilation') then
        if writeNumber(settings, 'TimeDilation', value) then
            local verify = readTimeDilation(worldContext)
            if type(verify) ~= 'number' or math.abs(verify - value) <= 0.05 then
                return true, 'WorldSettings'
            end
        end
    end
    return false, 'Time dilation API is not available on this game build.'
end

local function applySlowMotion(factor, ctx)
    local contextObject = U.valid(ctx.pawn) and ctx.pawn or ctx.controller
    if not U.valid(contextObject) then return false, 'No local player is ready.' end
    if type(factor) ~= 'number' or factor ~= factor then return false, 'Invalid slow motion value.' end
    local world = worldOf(contextObject)
    local worldKey = world and objectKey(world) or ('ctx:' .. tostring(objectKey(contextObject)))
    local record = saved.slowMotion
    if factor >= 0.9999 then
        if record.worldKey then
            if record.worldKey == worldKey then
                local restore = type(record.original) == 'number' and record.original or 1.0
                local ok, howOrErr = setTimeDilation(contextObject, restore)
                if not ok then
                    slowMotionFault = howOrErr
                    return false, howOrErr
                end
                saved.slowMotion = { worldKey = nil, world = nil, original = nil, applied = nil }
                slowMotionFault = nil
                log('slow motion restored to ' .. fmt(restore) .. ' via ' .. tostring(howOrErr))
            else
                -- Previous world is gone; nothing left to restore there.
                saved.slowMotion = { worldKey = nil, world = nil, original = nil, applied = nil }
                slowMotionFault = nil
            end
        else
            slowMotionFault = nil
        end
        return true
    end
    local created = false
    if record.worldKey ~= worldKey then
        local current = readTimeDilation(contextObject)
        record = {
            worldKey = worldKey,
            world = world,
            original = type(current) == 'number' and current or 1.0,
            applied = nil,
        }
        saved.slowMotion = record
        created = true
    end
    local current = readTimeDilation(contextObject)
    if type(current) == 'number' and math.abs(current - factor) <= 0.005 and record.applied ~= nil then
        slowMotionFault = nil
        return true
    end
    local ok, howOrErr = setTimeDilation(contextObject, factor)
    if not ok then
        if created then
            saved.slowMotion = { worldKey = nil, world = nil, original = nil, applied = nil }
        end
        slowMotionFault = howOrErr
        return false, howOrErr
    end
    local verify = readTimeDilation(contextObject)
    if type(verify) == 'number' and math.abs(verify - factor) > 0.02 then
        slowMotionFault = 'Time dilation did not change.'
        return false, 'Time dilation did not change (expected ' .. fmt(factor)
            .. ', got ' .. tostring(verify) .. ').'
    end
    record.applied = factor
    slowMotionFault = nil
    return true
end

--##############################################################################
-- v0.3 values and "You at Normal Speed" (probe sections 3.1-3.3, 3.7)
--##############################################################################

-- You at Normal Speed: probe 3.2 verified that global TimeDilation=0.5 plus
-- pawn CustomTimeDilation=2.0 yields GetActorTimeDilation()=1.0. Save each
-- pawn's original scale before the first write and restore it on OFF/reset and
-- whenever slow motion returns to 1.0.
local function restoreYouNormalAll()
    local restored = 0
    for key, record in pairs(saved.youNormal) do
        saved.youNormal[key] = nil
        local pawn = record.pawn
        if U.valid(pawn) then
            if writeNumber(pawn, 'CustomTimeDilation', record.original) then
                restored = restored + 1
            end
        end
    end
    return restored
end

local function applyYouNormalSpeed(on, ctx)
    local pawn = ctx.pawn
    if not on then
        restoreYouNormalAll()
        return true
    end
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local current = U.field(pawn, 'CustomTimeDilation')
    if type(current) ~= 'number' then
        return false, 'Custom time dilation field not found on this game build.'
    end
    local factor = VALUES.slowMotion.value
    if type(factor) ~= 'number' or factor >= 0.9999 then
        -- Slow motion is off; the pawn returns to its original time scale.
        restoreYouNormalAll()
        return true
    end
    local key = objectKey(pawn)
    if not key then return false, 'Could not identify the local player.' end
    local record = saved.youNormal[key]
    if not record then
        record = { pawn = pawn, original = current }
        saved.youNormal[key] = record
    end
    local want = 1.0 / factor
    if math.abs(current - want) > 0.0001 then
        if not writeNumber(pawn, 'CustomTimeDilation', want) then
            return false, 'Could not write custom time dilation.'
        end
    end
    return true
end

-- Third-person distance: probe 3.1 verified emoteArmLenght (the game's
-- spelling) is the reliable control (300 baseline); SpringArmTpsEmotes
-- TargetArmLength is overwritten by the game.
local ARM_FIELD = 'emoteArmLenght'
local THIRD_PERSON_BASELINE_METERS = 3.0

local function restoreThirdPersonDistanceAll()
    local restored = 0
    for key, record in pairs(saved.arm) do
        saved.arm[key] = nil
        local pawn = record.pawn
        if U.valid(pawn) then
            if writeNumber(pawn, ARM_FIELD, record.original) then
                restored = restored + 1
            end
        end
    end
    return restored
end

local function applyThirdPersonDistance(meters, ctx)
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local current = U.field(pawn, ARM_FIELD)
    if type(current) ~= 'number' then
        return false, 'Third-person distance control not found on this game build.'
    end
    local key = objectKey(pawn)
    if math.abs(meters - THIRD_PERSON_BASELINE_METERS) < 0.0001 then
        local record = saved.arm[key]
        if record then
            saved.arm[key] = nil
            if U.valid(pawn) then
                writeNumber(pawn, ARM_FIELD, record.original)
                log('third-person distance restored')
            end
        end
        return true
    end
    local record = saved.arm[key]
    if not record then
        record = { pawn = pawn, original = current }
        saved.arm[key] = record
    end
    local want = meters * 100
    if math.abs(current - want) < 0.001 then return true end
    if not writeNumber(pawn, ARM_FIELD, want) then
        return false, 'Could not write third-person distance.'
    end
    return true
end

-- FOV / Look: probe 3.7 showed CineCamera.FieldOfView is reset to the user
-- setting each second, so this must be reapplied from the mod's fast loop.
-- Save the original per pawn+camera before the first write and restore on
-- reset/resetAll or when the value returns to 110.
local FOV_CAMERA_FIELDS = { 'CineCamera', 'CineCameraTpsEmotes' }
local FOV_BASELINE = 110.0

local function restoreFovAll()
    local restored = 0
    for key, record in pairs(saved.fov) do
        saved.fov[key] = nil
        local cam = record.camera
        if U.valid(cam) then
            local current = U.field(cam, 'FieldOfView')
            if type(current) == 'number' then
                if math.abs(current - record.original) <= 0.001 then
                    restored = restored + 1
                else
                    local wrote = writeNumber(cam, 'FieldOfView', record.original)
                    if not wrote then
                        wrote = callNumberArg(cam, 'SetFieldOfView', record.original)
                    end
                    if wrote then restored = restored + 1 end
                end
            end
        end
    end
    return restored
end

local function applyFov(value, ctx)
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local pawnKey = objectKey(pawn)
    local found = false
    local applied = 0
    for _, fieldName in ipairs(FOV_CAMERA_FIELDS) do
        local cam = U.field(pawn, fieldName)
        if U.valid(cam) then
            local current = U.field(cam, 'FieldOfView')
            if type(current) == 'number' then
                found = true
                local camKey = objectKey(cam)
                local key = tostring(pawnKey) .. '|' .. tostring(camKey) .. '|' .. fieldName
                local record = saved.fov[key]
                if not record then
                    record = { pawn = pawn, camera = cam, field = fieldName, original = current }
                    saved.fov[key] = record
                else
                    record.pawn = pawn
                    record.camera = cam
                end
                if math.abs(current - value) <= 0.001 then
                    applied = applied + 1
                else
                    local wrote = writeNumber(cam, 'FieldOfView', value)
                    if wrote then
                        if isCallable(U.field(cam, 'SetFieldOfView')) then
                            callNumberArg(cam, 'SetFieldOfView', value)
                        end
                    else
                        wrote = callNumberArg(cam, 'SetFieldOfView', value)
                    end
                    if wrote then applied = applied + 1 end
                end
            end
        end
    end
    if not found then
        return false, 'FOV camera field not found on this game build.'
    end
    if applied == 0 then
        return false, 'Could not write camera FOV.'
    end
    return true
end

-- Damage multiplier candidate (probe 3.3): live player bullet actors expose a
-- writable numeric damageBonusPercent (baseline 1.0), so scan pooled
-- /Game/Items/Assets/BP_PlayerBullet* classes (short names cached with a TTL)
-- and write the multiplier onto live bullets in the local world. Not yet
-- damage-verified live; treated as a candidate mechanism.
local BULLET_CLASS_PATH = '/Game/Items/Assets/BP_PlayerBullet'
local BULLET_CLASS_TTL = 30
local BULLET_CLASS_EMPTY_TTL = 3
local bulletClassNames = nil
local bulletClassScannedAt = 0

local function bulletClasses()
    local now = os.time()
    local ttl = (bulletClassNames and #bulletClassNames > 0) and BULLET_CLASS_TTL or BULLET_CLASS_EMPTY_TTL
    if bulletClassNames and now - bulletClassScannedAt < ttl then
        return bulletClassNames
    end
    local names = {}
    bulletClassNames = names
    bulletClassScannedAt = now
    local seen = {}
    local function addName(name)
        if type(name) ~= 'string' or name == '' then return end
        if not name:find(BULLET_CLASS_PATH, 1, true) then return end
        if name:find('Default__', 1, true) or name:find('/Script', 1, true) then return end
        local short = name:match('([^%./]+)$') or ''
        if short ~= '' and short:find('BP_PlayerBullet', 1, true) and not seen[short] then
            seen[short] = true
            names[#names + 1] = short
        end
    end
    if type(FindAllOf) == 'function' then
        local ok, list = pcall(FindAllOf, 'Class')
        if ok and type(list) == 'table' then
            for _, class in ipairs(list) do
                if U.usable(class) then addName(fullName(class)) end
            end
        end
        if #names == 0 then
            -- FindAllOf('Class') returns nil on this build (0.4.0.2/UE4SS
            -- v3.0.1); discover pooled bullet classes from the live
            -- BP_PlayerBullet_* actors instead.
            local okActors, actors = pcall(FindAllOf, 'Actor')
            if okActors and type(actors) == 'table' then
                for _, actor in ipairs(actors) do
                    if U.valid(actor) then
                        local okClass, class = pcall(function() return actor:GetClass() end)
                        if okClass and U.usable(class) then addName(fullName(class)) end
                    end
                end
            end
        end
    end
    return names
end

local function restoreDamageAll()
    local restored = 0
    for key, record in pairs(saved.bullets) do
        saved.bullets[key] = nil
        local actor = record.actor
        if U.valid(actor) then
            if writeNumber(actor, 'damageBonusPercent', record.original) then
                restored = restored + 1
            end
        end
    end
    return restored
end

-- Returns ok, appliedCountOrError, nil. appliedCount counts live local-world
-- bullets that already match or accepted the write.
local function applyDamage(mult, ctx)
    if type(mult) ~= 'number' or mult ~= mult then
        return false, 'Invalid damage multiplier.'
    end
    local pawn = ctx.pawn
    if not U.valid(pawn) then return false, 'No local player is ready.' end
    local names = bulletClasses()
    local seen = {}
    local applied = 0
    for _, shortName in ipairs(names) do
        local okList, list = pcall(FindAllOf, shortName)
        if okList and type(list) == 'table' then
            for _, actor in ipairs(list) do
                if U.valid(actor) and not isDefaultObject(actor) and sameWorld(actor, pawn) then
                    local key = objectKey(actor)
                    if key and not seen[key] then
                        seen[key] = true
                        local current = U.field(actor, 'damageBonusPercent')
                        if type(current) == 'number' then
                            if math.abs(current - mult) <= 0.0001 then
                                applied = applied + 1
                                if mult == 1.0 then saved.bullets[key] = nil end
                            else
                                if mult ~= 1.0 and not saved.bullets[key] then
                                    saved.bullets[key] = { actor = actor, original = current }
                                end
                                if writeNumber(actor, 'damageBonusPercent', mult) then
                                    applied = applied + 1
                                end
                                if mult == 1.0 then saved.bullets[key] = nil end
                            end
                        end
                    end
                end
            end
        end
    end
    return true, applied, nil
end

--##############################################################################
-- Max Upgrade Points (stats60 id kept for saved profiles). Patches the
-- saloon weapon/character upgrade screen so the upgrade point budget is
-- effectively unlimited (-1 = no cap) and every upgrade node can be bought.
--##############################################################################

local function statsUiEligible(ui, ctx)
    if not U.valid(ui) then return false end
    local name = fullName(ui)
    if name == '' or name:find('Default__', 1, true) then return false end
    if not U.valid(ctx.pawn) or not U.valid(ctx.controller) then return false end
    if not ctx.pawnName or not ctx.pawnName:find('/L_Lobby.', 1, true) then return false end
    if worldOf(ui) and not sameWorld(ui, ctx.pawn) then return false end
    local ok, owner = pcall(function() return ui:GetOwningPlayer() end)
    if not ok or not U.valid(owner) then return false end
    if objectKey(owner) ~= objectKey(ctx.controller) then return false end
    local okLocal, isLocal = pcall(function() return owner:IsLocalPlayerController() end)
    return okLocal and isLocal == true
end

-- Sums bufferNewTweaks via ForEach (works for TMap and TArray shapes in
-- UE4SS). Returns nil if the buffer cannot be iterated, allowing the fallback
-- '∞' label described in the task.
local function statsSpent(ui)
    local buffer = U.field(ui, UPGRADE_BUFFER_FIELD)
    if not U.usable(buffer) then return nil end
    local total = 0
    local function add(value)
        local amount = U.unwrap(value)
        if type(amount) ~= 'number' or amount ~= amount or amount % 1 ~= 0 or amount < 0 then
            error('invalid upgrade amount')
        end
        total = total + amount
    end
    local forEach = U.field(buffer, 'ForEach')
    if type(forEach) == 'function' then
        local ok = pcall(function()
            buffer:ForEach(function(_, value) add(value) end)
        end)
        if not ok then return nil end
        return total
    end
    if type(buffer) == 'table' then
        local count = 0
        local ok = pcall(function()
            for _, value in ipairs(buffer) do
                add(value)
                count = count + 1
            end
        end)
        if not ok then return nil end
        -- A non-empty table with no array part (for example an unreadable map
        -- wrapper) is not a readable empty buffer.
        if count == 0 and next(buffer) ~= nil then return nil end
        return total
    end
    return nil
end

-- The 0.4.0.2 UI_Equipment_Item_C class does not expose UpgradesAvailableMax
-- (probe section 4); the lookup still runs in case a live widget/field exists.
local function findUpgradeLabel(ui)
    local widget = U.field(ui, UPGRADE_LABEL_FIELD)
    if U.valid(widget) then return widget end
    local ok, found = pcall(function()
        local fn = U.field(ui, 'GetWidgetFromName')
        if not isCallable(fn) then return nil end
        return fn(ui, FName(UPGRADE_LABEL_FIELD))
    end)
    if ok and U.valid(found) then return found end
end

local function setUpgradeLabel(ui, text)
    local widget = findUpgradeLabel(ui)
    if not U.valid(widget) then return false end
    local ok = pcall(function() widget:SetText(FText(text)) end)
    return ok == true
end

local function patchStatsUi(ui, ctx)
    if not toggleState.stats60.on then return false end
    if not statsUiEligible(ui, ctx) then return false end
    local key = objectKey(ui)
    if not key then return false end
    local amount = U.field(ui, UPGRADE_AMOUNT_FIELD)
    if type(amount) ~= 'number' then return false end
    local total = statsSpent(ui)
    local record = saved.upgrades[key]
    if not record then
        record = {
            ui = ui,
            original = (amount == -1) and 0 or amount,
            spent = total,
            lastLabel = nil,
        }
        saved.upgrades[key] = record
    elseif type(total) == 'number' then
        record.spent = total
    end
    if type(total) ~= 'number' then record.spent = nil end
    local patched = true
    if amount ~= -1 then
        if not writeNumber(ui, UPGRADE_AMOUNT_FIELD, -1) then
            patched = false
        end
    end
    local text = type(record.spent) == 'number' and (tostring(record.spent) .. '/' .. INFINITY) or INFINITY
    if record.lastLabel ~= text or amount ~= -1 then
        record.lastLabel = text
        local labelled = setUpgradeLabel(ui, text)
        if not labelled and not statsLabelLogged then
            statsLabelLogged = true
            log('stats60: label field ' .. UPGRADE_LABEL_FIELD
                .. ' is not exposed on this game build; upgrade budget is still patched.')
        end
    end
    return patched
end

local function restoreStatsUi(record)
    local ui = record.ui
    if not U.valid(ui) then return false end
    local total = record.spent
    if type(total) ~= 'number' then total = statsSpent(ui) end
    if type(total) ~= 'number' then
        total = type(record.original) == 'number' and record.original or 0
    end
    local amount = U.field(ui, UPGRADE_AMOUNT_FIELD)
    if amount == -1 then
        writeNumber(ui, UPGRADE_AMOUNT_FIELD, total)
    end
    local max = U.field(ui, UPGRADE_MAX_FIELD)
    if type(max) == 'number' then
        setUpgradeLabel(ui, tostring(total) .. '/' .. tostring(max))
    end
    return true
end

local function restoreAllStatsUi()
    local restored = 0
    for key, record in pairs(saved.upgrades) do
        saved.upgrades[key] = nil
        if restoreStatsUi(record) then restored = restored + 1 end
    end
    return restored
end

local function unregisterStatsHook()
    if not statsHook then return end
    local hook = statsHook
    statsHook = nil
    pcall(function() UnregisterHook(STATS_HOOK_PATH, hook.pre, hook.post) end)
end

-- Optional Blueprint post-hook (trainer UpgradeLimit.lua). Blueprint hooks did
-- not fire on the tested 0.4.0.2 signature set, so failures are silent and the
-- tick polling loop remains the primary path.
local function ensureStatsHook()
    if statsHook then return end
    local now = os.time()
    if now - statsHookTriedAt < 5 then return end
    statsHookTriedAt = now
    if type(StaticFindObject) ~= 'function' or type(RegisterHook) ~= 'function' then return end
    local okFind, fn = pcall(StaticFindObject, STATS_HOOK_PATH)
    if not okFind or not U.valid(fn) then return end
    local function onRefresh(hookContext)
        if not toggleState.stats60.on then return end
        local ok, err = pcall(function()
            local ctx = context()
            if not U.valid(ctx.pawn) or not ctx.isLobby then return end
            local target = U.unwrap(hookContext)
            if U.valid(target) then
                patchStatsUi(target, ctx)
            else
                local okList, list = pcall(FindAllOf, STATS_UI_CLASS)
                if okList and type(list) == 'table' then
                    for _, ui in ipairs(list) do
                        if statsUiEligible(ui, ctx) then patchStatsUi(ui, ctx) end
                    end
                end
            end
        end)
        if not ok then logOnce('stats60hook', 'stats60 hook error: ' .. tostring(err), 5) end
    end
    local okReg, pre, post = pcall(RegisterHook, STATS_HOOK_PATH, onRefresh)
    if okReg and type(pre) == 'number' and type(post) == 'number' then
        statsHook = { pre = pre, post = post }
        log('stats60: Blueprint refresh hook registered')
    elseif not okReg then
        logOnce('stats60hookreg', 'stats60: Blueprint refresh hook unavailable: ' .. tostring(pre), 30)
    end
end

-- Returns patchedCount, errorMessageOrNil.
local function tickStats60(ctx)
    lastStatsPatchCount = 0
    if not toggleState.stats60.on then
        if next(saved.upgrades) ~= nil then restoreAllStatsUi() end
        return 0, nil
    end
    local fields, reason = statsUiFields()
    if not fields then
        logOnce('stats60fields', 'stats60: ' .. tostring(reason), 10)
        return 0, reason
    end
    if not U.valid(ctx.pawn) or not ctx.isLobby then
        if next(saved.upgrades) ~= nil then restoreAllStatsUi() end
        return 0, nil
    end
    ensureStatsHook()
    local eligibleNow = {}
    local patched = 0
    local okList, list = pcall(FindAllOf, STATS_UI_CLASS)
    if okList and type(list) == 'table' then
        for _, ui in ipairs(list) do
            if statsUiEligible(ui, ctx) then
                local key = objectKey(ui)
                if key then eligibleNow[key] = true end
                local okPatch, result = pcall(patchStatsUi, ui, ctx)
                if not okPatch then
                    logOnce('stats60patch', 'stats60 patch error: ' .. tostring(result), 5)
                elseif result then
                    patched = patched + 1
                end
            end
        end
    else
        logOnce('stats60list', 'stats60: FindAllOf(UI_Equipment_Item_C) failed.', 10)
    end
    for key, record in pairs(saved.upgrades) do
        if not eligibleNow[key] then
            saved.upgrades[key] = nil
            if U.valid(record.ui) then pcall(restoreStatsUi, record) end
        end
    end
    lastStatsPatchCount = patched
    return patched, nil
end

--##############################################################################
-- Toggle dispatch
--##############################################################################

local function applyToggleOn(id, ctx)
    if id == 'god' then
        return applyGod(true, ctx), 'God Mode: ON.'
    elseif id == 'infiniteDash' then
        local ok, msg = applyInfiniteDash(true, ctx)
        if not ok then return false, msg end
        return true, 'Infinite Dash: ON.'
    elseif id == 'noReload' then
        local ok, msg = applyNoReload(true, ctx)
        if not ok then return false, msg end
        return true, 'No Reload: ON (magazine and reserve ammo kept full).'
    elseif id == 'infiniteAmmo' then
        local ok, msg = applyInfiniteAmmo(true, ctx)
        if not ok then return false, msg end
        return true, 'Infinite Ammo: ON (magazine and reserve stay full; no reload needed).'
    elseif id == 'noRecoil' then
        local ok, msg = applyNoRecoil(true, ctx)
        if not ok then return false, msg end
        return true, 'No Recoil: ON.'
    elseif id == 'rapidFire' then
        local ok, msg = applyRapidFire(true, ctx)
        if not ok then return false, msg end
        if ctx.isLobby or U.field(ctx.pawn, 'canUseWeapons') == false then
            return true, 'Rapid Fire: ON (applies to your weapon in a mission).'
        end
        return true, 'Rapid Fire: ON (hold fire to spray; shots fire about every 0.07 s).'
    elseif id == 'noSpellCd' then
        local ok, msg = applyNoSpellCd(true, ctx)
        if not ok then return false, msg end
        return true, 'No Spell CD: ON.'
    elseif id == 'weaponsAnywhere' then
        local ok, msg = applyWeaponsAnywhere(true, ctx)
        if not ok then return false, msg end
        return true, 'Weapons & Spells Anywhere: ON (gun and spells usable in the saloon).'
    elseif id == 'freezeAi' then
        local ok, msg = applyFreezeAi(true, ctx)
        if not ok then return false, msg end
        local note = freezeCount > 0 and (' (' .. tostring(freezeCount) .. ' frozen)') or ' (no enemies yet)'
        return true, 'Freeze AI: ON' .. note .. '.'
    elseif id == 'enemyIgnore' then
        local ok, msg = applyEnemyIgnore(true, ctx)
        if not ok then return false, msg end
        local note = ignoreCount > 0 and (' (' .. tostring(ignoreCount) .. ' enemies)') or ' (no enemies yet)'
        return true, 'Enemies Ignore You: ON' .. note .. '.'
    elseif id == 'thirdPerson' then
        local ok, msg = applyThirdPerson(true, ctx)
        if not ok then return false, msg end
        return true, '3rd Person: ON.'
    elseif id == 'stats60' then
        toggleState.stats60.on = true
        local patched, reason = tickStats60(ctx)
        if reason then
            toggleState.stats60.on = false
            return false, reason
        end
        local message
        if patched > 0 then
            message = 'Max Upgrade Points: ON (upgrade budget unlocked - buy every weapon and character upgrade).'
        else
            message = 'Max Upgrade Points: ON. Open the saloon upgrade menu to use it.'
        end
        return true, message
    elseif id == 'lowGravity' then
        local ok, msg = applyLowGravity(true, ctx)
        if not ok then return false, msg end
        return true, 'Low Gravity: ON.'
    elseif id == 'youNormalSpeed' then
        local ok, msg = applyYouNormalSpeed(true, ctx)
        if not ok then return false, msg end
        return true, 'You at Normal Speed: ON.'
    elseif id == 'unlimitedJump' then
        local ok, msg = applyUnlimitedJump(true, ctx)
        if not ok then return false, msg end
        return true, 'Unlimited Jump: ON (jump again while in the air).'
    end
    return false, 'Unknown mod option.'
end

local function applyToggleOff(id, ctx)
    if id == 'god' then
        local ok, msg = applyGod(false, ctx)
        if not ok then return false, msg end
        return true, 'God Mode: OFF.'
    elseif id == 'infiniteDash' then
        local ok, msg = applyInfiniteDash(false, ctx)
        if not ok then return false, msg end
        return true, 'Infinite Dash: OFF.'
    elseif id == 'noReload' then
        return true, 'No Reload: OFF.'
    elseif id == 'infiniteAmmo' then
        return true, 'Infinite Ammo: OFF.'
    elseif id == 'noRecoil' then
        local ok, msg = applyNoRecoil(false, ctx)
        if not ok then return false, msg end
        return true, 'No Recoil: OFF.'
    elseif id == 'rapidFire' then
        local ok, msg = applyRapidFire(false, ctx)
        if not ok then return false, msg end
        return true, 'Rapid Fire: OFF.'
    elseif id == 'noSpellCd' then
        return true, 'No Spell CD: OFF.'
    elseif id == 'weaponsAnywhere' then
        applyWeaponsAnywhere(false, ctx)
        return true, 'Weapons & Spells Anywhere: OFF (saloon restrictions restored).'
    elseif id == 'freezeAi' then
        local ok, msg = applyFreezeAi(false, ctx)
        if not ok then return false, msg end
        return true, 'Freeze AI: OFF.'
    elseif id == 'enemyIgnore' then
        local ok, msg = applyEnemyIgnore(false, ctx)
        if not ok then return false, msg end
        return true, 'Enemies Ignore You: OFF.'
    elseif id == 'thirdPerson' then
        local ok, msg = applyThirdPerson(false, ctx)
        if not ok then return false, msg end
        return true, '3rd Person: OFF.'
    elseif id == 'stats60' then
        toggleState.stats60.on = false
        local restored = restoreAllStatsUi()
        unregisterStatsHook()
        local note = restored > 0 and (' (' .. tostring(restored) .. ' restored)') or ''
        return true, 'Max Upgrade Points: OFF' .. note .. '.'
    elseif id == 'lowGravity' then
        local ok, msg = applyLowGravity(false, ctx)
        if not ok then return false, msg end
        return true, 'Low Gravity: OFF.'
    elseif id == 'youNormalSpeed' then
        local ok, msg = applyYouNormalSpeed(false, ctx)
        if not ok then return false, msg end
        return true, 'You at Normal Speed: OFF.'
    elseif id == 'unlimitedJump' then
        return true, 'Unlimited Jump: OFF.'
    end
    return false, 'Unknown mod option.'
end

-- Targeted restores used by reset(key), toggle-off paths and resetAll.
local function restoreMoveSpeedAll()
    local restored = 0
    for key, record in pairs(saved.moveSpeed) do
        saved.moveSpeed[key] = nil
        local pawn = record.pawn
        if U.valid(pawn) then
            writeNumber(pawn, 'buffMoveSpeed', record.original)
            callNumberArg(pawn, 'F_UpdateSpeed', 0)
            restored = restored + 1
        end
    end
    return restored
end

local function restoreGravityAll()
    local restored = 0
    for key, record in pairs(saved.gravity) do
        saved.gravity[key] = nil
        local pawn = record.pawn
        if U.valid(pawn) then
            writeNumber(pawn, 'buffGravity', record.original)
            callNumberArg(pawn, 'F_UpdateGravity', 0)
            restored = restored + 1
        end
    end
    return restored
end

local function restoreJumpAll()
    local restored = 0
    for key, record in pairs(saved.jump) do
        saved.jump[key] = nil
        local pawn = record.pawn
        if U.valid(pawn) then
            local movement = U.field(pawn, 'CharacterMovement')
            if U.valid(movement) then
                writeNumber(movement, 'JumpZVelocity', record.original)
                restored = restored + 1
            end
        end
    end
    return restored
end

local function restoreScaleAll()
    local restored = 0
    for key, record in pairs(saved.scale) do
        saved.scale[key] = nil
        local pawn = record.pawn
        if U.valid(pawn) then
            local setFn = U.field(pawn, 'SetActorScale3D')
            if isCallable(setFn) then
                pcall(setFn, pawn, { X = record.x, Y = record.y, Z = record.z })
                restored = restored + 1
            end
        end
    end
    return restored
end

local function restoreRecoilAll()
    for key, record in pairs(saved.recoil) do
        saved.recoil[key] = nil
        local pawn = record.pawn
        if U.valid(pawn) then
            writeNumber(pawn, 'weaponRecoil', record.original)
            local info = record.itemInfo
            if info and U.valid(info.item) then
                writeNumber(info.item, RECOIL_ALPHA_FIELD, info.original)
            end
        end
    end
end

local function restoreDashAll()
    for key, record in pairs(saved.dash) do
        saved.dash[key] = nil
        local pawn = record.pawn
        if U.valid(pawn) then writeNumber(pawn, 'maxDash', record.original) end
    end
end

local function restoreFrozenAll()
    local restored = 0
    for key, record in pairs(saved.frozen) do
        saved.frozen[key] = nil
        local actor = record.actor
        if U.valid(actor) then
            if writeNumber(actor, 'CustomTimeDilation', record.original) then
                restored = restored + 1
            end
        end
    end
    return restored
end

--##############################################################################
-- Public API
--##############################################################################

local function buildState()
    local ctx = context()
    local available, reason = overallAvailability(ctx)
    local toggles = {}
    for _, id in ipairs(TOGGLE_ORDER) do
        local entry = toggleAvailability(id, ctx)
        toggles[id] = {
            label = TOGGLE_LABELS[id],
            on = toggleState[id].on == true,
            available = entry.available == true,
            reason = tostring(entry.reason or ''),
        }
    end
    local slowMotionValue = VALUES.slowMotion.value
    if slowMotionFault ~= nil then slowMotionValue = nil end
    return {
        available = available,
        reason = reason,
        toggles = toggles,
        values = {
            runSpeed = VALUES.runSpeed.value,
            jump = VALUES.jump.value,
            gravity = VALUES.gravity.value,
            size = VALUES.size.value,
            slowMotion = slowMotionValue,
            thirdPersonDistance = VALUES.thirdPersonDistance.value,
            damage = VALUES.damage.value,
            fov = VALUES.fov.value,
        },
    }
end

function C.state()
    local ok, result = pcall(buildState)
    if ok and type(result) == 'table' then return result end
    local toggles = {}
    for _, id in ipairs(TOGGLE_ORDER) do
        toggles[id] = {
            label = TOGGLE_LABELS[id],
            on = toggleState[id].on == true,
            available = false,
            reason = 'Mod options are not available right now.',
        }
    end
    return {
        available = false,
        reason = 'Mod options are not available right now.',
        toggles = toggles,
        values = {
            runSpeed = VALUES.runSpeed.value,
            jump = VALUES.jump.value,
            gravity = VALUES.gravity.value,
            size = VALUES.size.value,
            slowMotion = VALUES.slowMotion.value,
            thirdPersonDistance = VALUES.thirdPersonDistance.value,
            damage = VALUES.damage.value,
            fov = VALUES.fov.value,
        },
    }
end

function C.setToggle(id, on)
    id = tostring(id or '')
    if not toggleState[id] then return false, 'Unknown mod option.' end
    if type(on) ~= 'boolean' then return false, 'Invalid toggle state.' end
    local ctx = context()
    local label = TOGGLE_LABELS[id] or id
    if on then
        local availability = toggleAvailability(id, ctx)
        if not availability.available then
            return false, availability.reason or 'This mod option is not available right now.'
        end
        if toggleState[id].on then return true, label .. ': ON.' end
        local ok, message = applyToggleOn(id, ctx)
        if not ok then
            if id == 'stats60' then toggleState[id].on = false end
            return false, message or ('Could not enable ' .. label .. '.')
        end
        toggleState[id].on = true
        log(label .. ' ON')
        return true, message or (label .. ': ON.')
    end
    if not toggleState[id].on then return true, label .. ': OFF.' end
    toggleState[id].on = false
    local ok, message = applyToggleOff(id, ctx)
    log(label .. ' OFF')
    if not ok then
        return false, message or ('Could not fully disable ' .. label .. '.')
    end
    return true, message or (label .. ': OFF.')
end

function C.toggle(id)
    id = tostring(id or '')
    if not toggleState[id] then return false, 'Unknown mod option.' end
    return C.setToggle(id, not toggleState[id].on)
end

function C.adjust(key, delta)
    key = tostring(key or '')
    delta = tonumber(delta)
    if not delta or delta ~= delta or delta == math.huge or delta == -math.huge then
        return false, 'Invalid mod adjustment.'
    end
    local ctx = context()
    local available, reason = overallAvailability(ctx)
    if not available then return false, reason end

    if key == 'runSpeed' then
        local spec = VALUES.runSpeed
        local nextValue = clamp(snap(spec.value + delta, spec.step), spec.min, spec.max)
        local ok, message = applyMoveSpeedValue(nextValue, ctx)
        if not ok then return false, message or 'Could not apply run speed.' end
        spec.value = nextValue
        return true, 'Run speed: x' .. fmt(nextValue) .. '.'
    elseif key == 'jump' then
        local spec = VALUES.jump
        -- Fine 0.25x steps from x0.5 to x3, then 1x steps up to x30 so the high
        -- range is reachable from the +/- buttons.
        local nextValue
        if delta > 0 and spec.value >= 3.0 then
            nextValue = clamp(snap(spec.value, 1.0) + 1.0, 3.0, spec.max)
        elseif delta < 0 and spec.value > 3.0 then
            nextValue = clamp(snap(spec.value, 1.0) - 1.0, 3.0, spec.max)
        else
            nextValue = clamp(snap(spec.value + delta, spec.step), spec.min, 3.0)
        end
        local ok, message = applyJumpValue(nextValue, ctx)
        if not ok then return false, message or 'Could not apply jump height.' end
        spec.value = nextValue
        return true, 'Jump height: x' .. fmt(nextValue) .. '.'
    elseif key == 'size' then
        local spec = VALUES.size
        local nextValue = clamp(snap(spec.value + delta, spec.step), spec.min, spec.max)
        local ok, message = applySizeValue(nextValue, ctx)
        if not ok then return false, message or 'Could not apply player size.' end
        spec.value = nextValue
        return true, 'Player size: x' .. fmt(nextValue) .. '.'
    elseif key == 'slowMotion' then
        local spec = VALUES.slowMotion
        local currentPercent = math.floor(spec.value * 100 + 0.5)
        local nextPercent = clamp(math.floor(currentPercent + delta + 0.5), 20, 100)
        local nextFactor = nextPercent / 100
        local ok, message = applySlowMotion(nextFactor, ctx)
        if not ok then return false, message or 'Could not apply slow motion.' end
        spec.value = nextFactor
        if toggleState.youNormalSpeed.on then
            local syncOk, syncMsg = applyYouNormalSpeed(true, ctx)
            if not syncOk then logOnce('youNormalSpeed', 'youNormalSpeed: ' .. tostring(syncMsg), 5) end
        end
        return true, 'Slow motion: ' .. tostring(nextPercent) .. '%.'
    elseif key == 'thirdPersonDistance' then
        local spec = VALUES.thirdPersonDistance
        local nextValue = clamp(snap(spec.value + delta, spec.step), spec.min, spec.max)
        local ok, message = applyThirdPersonDistance(nextValue, ctx)
        if not ok then return false, message or 'Could not apply third-person distance.' end
        spec.value = nextValue
        return true, 'Third-person distance: ' .. fmt(nextValue) .. ' m.'
    elseif key == 'damage' then
        local spec = VALUES.damage
        local nextValue = clamp(snap(spec.value + delta, spec.step), spec.min, spec.max)
        local ok, countOrMessage = applyDamage(nextValue, ctx)
        if not ok then return false, countOrMessage or 'Could not apply damage multiplier.' end
        spec.value = nextValue
        local applied = tonumber(countOrMessage) or 0
        if applied > 0 then
            return true, 'Damage multiplier: x' .. fmt(nextValue) .. ' (applied to live bullets).'
        end
        return true, 'Damage multiplier: x' .. fmt(nextValue) .. ' (no live bullets found yet).'
    elseif key == 'fov' then
        local spec = VALUES.fov
        local nextValue = clamp(snap(spec.value + delta, spec.step), spec.min, spec.max)
        local ok, message = applyFov(nextValue, ctx)
        if not ok then return false, message or 'Could not apply FOV.' end
        spec.value = nextValue
        return true, 'FOV: ' .. fmt(nextValue) .. '.'
    end
    return false, 'Unknown mod setting.'
end

function C.reset(key)
    key = tostring(key or '')
    local ctx = context()
    if key == 'runSpeed' then
        VALUES.runSpeed.value = 1.0
        restoreMoveSpeedAll()
        return true, 'Run speed reset.'
    elseif key == 'jump' then
        VALUES.jump.value = 1.0
        restoreJumpAll()
        return true, 'Jump height reset.'
    elseif key == 'size' then
        VALUES.size.value = 1.0
        restoreScaleAll()
        return true, 'Player size reset.'
    elseif key == 'slowMotion' then
        VALUES.slowMotion.value = 1.0
        local record = saved.slowMotion
        if record.worldKey then
            local ok, message = applySlowMotion(1.0, ctx)
            if not ok then return false, message or 'Could not restore time dilation.' end
        else
            slowMotionFault = nil
        end
        if toggleState.youNormalSpeed.on then
            local syncOk, syncMsg = applyYouNormalSpeed(true, ctx)
            if not syncOk then logOnce('youNormalSpeed', 'youNormalSpeed: ' .. tostring(syncMsg), 5) end
        elseif next(saved.youNormal) ~= nil then
            restoreYouNormalAll()
        end
        return true, 'Slow motion reset.'
    elseif key == 'thirdPersonDistance' then
        VALUES.thirdPersonDistance.value = THIRD_PERSON_BASELINE_METERS
        restoreThirdPersonDistanceAll()
        return true, 'Third-person distance reset.'
    elseif key == 'damage' then
        VALUES.damage.value = 1.0
        local ok, countOrMessage = applyDamage(1.0, ctx)
        if not ok then
            logOnce('damageReset', 'damage reset: ' .. tostring(countOrMessage), 5)
        end
        restoreDamageAll()
        return true, 'Damage multiplier reset.'
    elseif key == 'fov' then
        VALUES.fov.value = FOV_BASELINE
        restoreFovAll()
        return true, 'FOV reset.'
    elseif key == 'gravity' then
        if toggleState.lowGravity.on then
            toggleState.lowGravity.on = false
            local ok, message = applyLowGravity(false, ctx)
            if not ok then return false, message end
        end
        restoreGravityAll()
        VALUES.gravity.value = 1.0
        return true, 'Gravity reset.'
    end
    return false, 'Unknown mod setting.'
end

local function localGameState(ctx)
    local ok, list = pcall(FindAllOf, 'BP_GameState_C')
    if ok and type(list) == 'table' then
        for _, gs in ipairs(list) do
            if U.valid(gs) and not isDefaultObject(gs) then
                if not ctx.pawn or sameWorld(gs, ctx.pawn) then return gs end
            end
        end
    end
    local okFirst, gs = pcall(FindFirstOf, 'BP_GameState_C')
    if okFirst and U.valid(gs) and not isDefaultObject(gs) then return gs end
end

function C.perform(actionId)
    actionId = tostring(actionId or '')
    local ok, result, message = pcall(function()
        local ctx = context()
        if actionId == 'killAll' then
            local available, reason = overallAvailability(ctx)
            if not available then return false, reason end
            local killed = 0
            local okList, list = pcall(FindAllOf, 'BP_Enemy_C')
            if okList and type(list) == 'table' then
                for _, enemy in ipairs(list) do
                    if killed >= 200 then break end
                    if U.valid(enemy) and not isDefaultObject(enemy) and sameWorld(enemy, ctx.pawn) then
                        -- Keep the saloon training dummies; they are immortal
                        -- targets, not mission enemies.
                        if not fullName(enemy):find('BP_Enemy_TrainingTarget', 1, true) then
                            if callZeroArg(enemy, 'F_DestroyEnemy') then killed = killed + 1 end
                        end
                    end
                end
            end
            if killed > 0 then
                log('enemies destroyed: ' .. killed)
                return true, 'Destroyed ' .. killed .. ' enemies.'
            end
            return true, 'No enemies found in this world.'
        elseif actionId == 'heal' then
            local ps = ctx.playerState
            if not U.valid(ps) then return false, 'Player state is not ready.' end
            local maxHeal = U.field(ps, 'playerMaxHeal')
            if type(maxHeal) ~= 'number' then
                return false, 'Health fields not found on this game build.'
            end
            if not writeNumber(ps, 'playerHeal', maxHeal) then
                return false, 'Could not write health.'
            end
            local shield = U.field(ps, 'AC_PlayerState_Shield')
            if U.valid(shield) then
                local maxShield = U.field(shield, 'shieldPointsMax')
                if type(maxShield) == 'number' then
                    writeNumber(shield, 'shieldPoints', maxShield)
                end
            end
            return true, 'Health and shield restored.'
        elseif actionId == 'revealMap' then
            local gs = localGameState(ctx)
            if not U.valid(gs) then return false, 'Game state is not ready.' end
            if not hasBoolField(gs, 'mapRevealed') then
                return false, 'Map reveal field not found on this game build.'
            end
            if not writeBool(gs, 'mapRevealed', true) then
                return false, 'Could not write map reveal field.'
            end
            return true, 'Map revealed.'
        elseif actionId == 'refillAmmo' then
            local ps = ctx.playerState
            if not U.valid(ps) or not hasFunction(ps, 'F_RefillAllAmmo_OwningClient') then
                return false, 'Ammo refill function not found on this game build.'
            end
            local okRefill, errRefill = pcall(function()
                local fn = U.field(ps, 'F_RefillAllAmmo_OwningClient')
                return fn(ps)
            end)
            if not okRefill then return false, 'Could not refill ammo: ' .. tostring(errRefill) end
            log('ammo refilled')
            return true, 'Ammo refilled.'
        elseif actionId == 'resetSpellCd' then
            local okReset, msgReset = applyNoSpellCd(true, ctx)
            if not okReset then return false, msgReset or 'Could not reset spell cooldowns.' end
            log('spell cooldowns reset')
            return true, 'Spell cooldowns reset.'
        end
        return false, 'Unknown mod action.'
    end)
    if not ok then return false, 'Action failed: ' .. tostring(result) end
    return result, message
end

function C.resetAll()
    local ok = pcall(function()
        local ctx = context()
        local active = {}
        for _, id in ipairs(TOGGLE_ORDER) do
            if toggleState[id].on then
                toggleState[id].on = false
                active[#active + 1] = id
            end
        end
        toggleState.stats60.on = false
        toggleState.lowGravity.on = false
        for _, id in ipairs(active) do
            local offOk, offMsg = pcall(applyToggleOff, id, ctx)
            if not offOk then log('resetAll ' .. id .. ': ' .. tostring(offMsg)) end
        end
        -- Catch any leftover records from a world change or a previously failed
        -- off call without touching fields that were never modified.
        restoreAllStatsUi()
        unregisterStatsHook()
        restoreMoveSpeedAll()
        restoreGravityAll()
        restoreJumpAll()
        restoreScaleAll()
        restoreRecoilAll()
        restoreRapidAll()
        restoreDashAll()
        restoreFrozenAll()
        restoreIgnoredAll()
        if ignoreInvincibleOwned then setIgnoreInvincibility(false, ctx) end
        restoreYouNormalAll()
        restoreThirdPersonDistanceAll()
        restoreFovAll()
        restoreDamageAll()
        VALUES.runSpeed.value = 1.0
        VALUES.jump.value = 1.0
        VALUES.gravity.value = 1.0
        VALUES.size.value = 1.0
        VALUES.slowMotion.value = 1.0
        VALUES.thirdPersonDistance.value = THIRD_PERSON_BASELINE_METERS
        VALUES.damage.value = 1.0
        VALUES.fov.value = FOV_BASELINE
        if saved.slowMotion.worldKey ~= nil then
            local restoreOk, restoreMsg = applySlowMotion(1.0, ctx)
            if not restoreOk then log('resetAll slow motion: ' .. tostring(restoreMsg)) end
        end
        thirdState.applied = false
        thirdState.pawnKey = nil
        thirdState.original = nil
        statsLabelLogged = false
        slowMotionFault = nil
        lastStatsPatchCount = 0
        freezeCount = 0
        ignoreCount = 0
        log('all mod options reset')
    end)
    if not ok then
        return false, 'Reset encountered an error; see UE4SS.log.'
    end
    return true, 'All mod options and movement values reset.'
end

-- Re-applies every active toggle and non-default value. Main wires this to a
-- game-thread loop every ~100-200ms. Safe to call at any time.
local function tickInternal()
    local anyToggle = false
    for _, id in ipairs(TOGGLE_ORDER) do
        if toggleState[id].on then
            anyToggle = true
            break
        end
    end
    local anyValue = VALUES.runSpeed.value ~= 1.0 or VALUES.jump.value ~= 1.0
        or VALUES.size.value ~= 1.0 or VALUES.slowMotion.value ~= 1.0
        or VALUES.thirdPersonDistance.value ~= THIRD_PERSON_BASELINE_METERS
        or VALUES.damage.value ~= 1.0
        or VALUES.fov.value ~= FOV_BASELINE
    local hasSaved = saved.slowMotion.worldKey ~= nil
        or next(saved.frozen) ~= nil
        or next(saved.ignored) ~= nil
        or next(saved.upgrades) ~= nil
        or next(saved.moveSpeed) ~= nil
        or next(saved.gravity) ~= nil
        or next(saved.jump) ~= nil
        or next(saved.scale) ~= nil
        or next(saved.recoil) ~= nil
        or next(saved.rapid) ~= nil
        or next(saved.dash) ~= nil
        or next(saved.arm) ~= nil
        or next(saved.youNormal) ~= nil
        or next(saved.fov) ~= nil
        or next(saved.bullets) ~= nil
    if not anyToggle and not anyValue and not hasSaved then return end

    pruneInvalid(saved.moveSpeed)
    pruneInvalid(saved.gravity)
    pruneInvalid(saved.jump)
    pruneInvalid(saved.scale)
    pruneInvalid(saved.arm)
    pruneInvalid(saved.youNormal)
    pruneInvalid(saved.fov)
    pruneInvalid(saved.bullets)
    for key, record in pairs(saved.rapid) do
        if not U.valid(record.item) then saved.rapid[key] = nil end
    end

    local ctx = context()

    if toggleState.god.on then
        local ok, message = applyGod(true, ctx)
        if not ok then logOnce('god', 'god: ' .. tostring(message), 5) end
    end
    if toggleState.infiniteDash.on then
        local ok, message = applyInfiniteDash(true, ctx)
        if not ok then logOnce('dash', 'infiniteDash: ' .. tostring(message), 5) end
    end
    if toggleState.noReload.on then
        local ok, message = applyNoReload(true, ctx)
        if not ok then logOnce('noReload', 'noReload: ' .. tostring(message), 5) end
    end
    if toggleState.infiniteAmmo.on then
        local ok, message = applyInfiniteAmmo(true, ctx)
        if not ok then logOnce('infiniteAmmo', 'infiniteAmmo: ' .. tostring(message), 5) end
    end
    if toggleState.noRecoil.on then
        local ok, message = applyNoRecoil(true, ctx)
        if not ok then logOnce('noRecoil', 'noRecoil: ' .. tostring(message), 5) end
    end
    if toggleState.noSpellCd.on then
        local ok, message = applyNoSpellCd(true, ctx)
        if not ok then logOnce('noSpellCd', 'noSpellCd: ' .. tostring(message), 5) end
    end
    if toggleState.weaponsAnywhere.on and U.valid(ctx.pawn) then
        local ok, message = applyWeaponsAnywhere(true, ctx)
        if not ok then logOnce('weaponsAnywhere', 'weaponsAnywhere: ' .. tostring(message), 5) end
    end
    if toggleState.freezeAi.on then
        local ok, message = applyFreezeAi(true, ctx)
        if not ok then logOnce('freezeAi', 'freezeAi: ' .. tostring(message), 5) end
    end
    if toggleState.enemyIgnore.on then
        local ok, message = applyEnemyIgnore(true, ctx)
        if not ok then logOnce('enemyIgnore', 'enemyIgnore: ' .. tostring(message), 5) end
    elseif next(saved.ignored) ~= nil then
        restoreIgnoredAll()
    end
    if toggleState.rapidFire.on then
        local ok, message = applyRapidFire(true, ctx)
        if not ok then logOnce('rapidFire', 'rapidFire: ' .. tostring(message), 5) end
    elseif next(saved.rapid) ~= nil then
        restoreRapidAll()
    end
    if toggleState.thirdPerson.on then
        local ok, message = applyThirdPerson(true, ctx)
        if not ok then logOnce('thirdPerson', 'thirdPerson: ' .. tostring(message), 5) end
    end
    if toggleState.lowGravity.on then
        local ok, message = applyLowGravity(true, ctx)
        if not ok then logOnce('lowGravity', 'lowGravity: ' .. tostring(message), 5) end
    end
    if toggleState.youNormalSpeed.on then
        local ok, message = applyYouNormalSpeed(true, ctx)
        if not ok then logOnce('youNormalSpeed', 'youNormalSpeed: ' .. tostring(message), 5) end
    elseif next(saved.youNormal) ~= nil then
        restoreYouNormalAll()
    end
    if toggleState.unlimitedJump.on and ctx.pawn ~= nil then
        local ok, message = applyUnlimitedJump(true, ctx)
        if not ok then logOnce('unlimitedJump', 'unlimitedJump: ' .. tostring(message), 5) end
    end
    if toggleState.stats60.on then
        local _, err = tickStats60(ctx)
        if err then logOnce('stats60tick', 'stats60: ' .. tostring(err), 10) end
    elseif next(saved.upgrades) ~= nil then
        restoreAllStatsUi()
    end

    -- Values: apply only when non-default; restorations happen on reset/default.
    if VALUES.runSpeed.value ~= 1.0 then
        local ok, message = applyMoveSpeedValue(VALUES.runSpeed.value, ctx)
        if not ok then logOnce('runSpeed', 'runSpeed: ' .. tostring(message), 5) end
    elseif next(saved.moveSpeed) ~= nil then
        restoreMoveSpeedAll()
    end
    if VALUES.jump.value ~= 1.0 then
        local ok, message = applyJumpValue(VALUES.jump.value, ctx)
        if not ok then logOnce('jump', 'jump: ' .. tostring(message), 5) end
    elseif next(saved.jump) ~= nil then
        restoreJumpAll()
    end
    if VALUES.size.value ~= 1.0 then
        local ok, message = applySizeValue(VALUES.size.value, ctx)
        if not ok then logOnce('size', 'size: ' .. tostring(message), 5) end
    elseif next(saved.scale) ~= nil then
        restoreScaleAll()
    end
    if VALUES.slowMotion.value ~= 1.0 then
        local ok, message = applySlowMotion(VALUES.slowMotion.value, ctx)
        if not ok then logOnce('slowMotion', 'slowMotion: ' .. tostring(message), 5) end
    elseif saved.slowMotion.worldKey ~= nil then
        local ok, message = applySlowMotion(1.0, ctx)
        if not ok then logOnce('slowMotion', 'slowMotion restore: ' .. tostring(message), 5) end
    end
    if next(saved.gravity) ~= nil and not toggleState.lowGravity.on then
        restoreGravityAll()
    end
    if VALUES.thirdPersonDistance.value ~= THIRD_PERSON_BASELINE_METERS then
        local ok, message = applyThirdPersonDistance(VALUES.thirdPersonDistance.value, ctx)
        if not ok then logOnce('thirdPersonDistance', 'thirdPersonDistance: ' .. tostring(message), 5) end
    elseif next(saved.arm) ~= nil then
        restoreThirdPersonDistanceAll()
    end
    if VALUES.damage.value ~= 1.0 then
        local ok, message = applyDamage(VALUES.damage.value, ctx)
        if not ok then logOnce('damage', 'damage: ' .. tostring(message), 5) end
    elseif next(saved.bullets) ~= nil then
        restoreDamageAll()
    end
    if VALUES.fov.value ~= FOV_BASELINE then
        local ok, message = applyFov(VALUES.fov.value, ctx)
        if not ok then logOnce('fov', 'fov: ' .. tostring(message), 5) end
    elseif next(saved.fov) ~= nil then
        restoreFovAll()
    end
end

function C.tick()
    local ok, err = pcall(tickInternal)
    if not ok then logOnce('tick', 'tick error: ' .. tostring(err), 5) end
end

-- Fast (~50ms) loop entry point for controls the game overwrites every tick:
-- FOV is reset by the game each second and the pawn time scale must stay in
-- sync with slow motion. Only touches anything while one of those is active.
local function fastTickInternal()
    local slowActive = VALUES.slowMotion.value < 0.9999
    local needFov = VALUES.fov.value ~= FOV_BASELINE or next(saved.fov) ~= nil
    local needYou = (toggleState.youNormalSpeed.on and (slowActive or next(saved.youNormal) ~= nil))
        or (not toggleState.youNormalSpeed.on and next(saved.youNormal) ~= nil)
    local needSpellCd = toggleState.noSpellCd.on
    local needAmmo = toggleState.infiniteAmmo.on
    local needJump = toggleState.unlimitedJump.on
    if not needFov and not needYou and not needSpellCd and not needAmmo and not needJump then return end
    local ctx = context()
    if needJump and ctx.pawn ~= nil then
        local ok, message = applyUnlimitedJump(true, ctx)
        if not ok then logOnce('unlimitedJumpFast', 'unlimitedJump fast: ' .. tostring(message), 5) end
    end
    if needSpellCd then
        -- Keep all three cooldown fields at 0 at ~16 ms cadence so rapid
        -- Q/E/C spell spam is never blocked by a just-written 89 s cooldown.
        local ok, message = applyNoSpellCd(true, ctx)
        if not ok then logOnce('noSpellCdFast', 'noSpellCd fast: ' .. tostring(message), 5) end
    end
    if needAmmo then
        fastPinInfiniteAmmo(ctx)
    end
    if needFov then
        if VALUES.fov.value ~= FOV_BASELINE then
            local ok, message = applyFov(VALUES.fov.value, ctx)
            if not ok then logOnce('fov', 'fov: ' .. tostring(message), 5) end
        elseif next(saved.fov) ~= nil then
            restoreFovAll()
        end
    end
    if needYou then
        if toggleState.youNormalSpeed.on then
            local ok, message = applyYouNormalSpeed(true, ctx)
            if not ok then logOnce('youNormalSpeed', 'youNormalSpeed: ' .. tostring(message), 5) end
        elseif next(saved.youNormal) ~= nil then
            restoreYouNormalAll()
        end
    end
end

function C.fastTick()
    local ok, err = pcall(fastTickInternal)
    if not ok then logOnce('fastTick', 'fastTick error: ' .. tostring(err), 5) end
end

function C.rapidState()
    local ctx = context()
    local item = heldItem(ctx.pawn)
    local rate = U.valid(item) and U.field(item, 'fireRate') or nil
    local record = rapidFire.itemKey and saved.rapid[rapidFire.itemKey] or nil
    local canUseWeapons = nil
    if U.valid(ctx.pawn) then canUseWeapons = U.field(ctx.pawn, 'canUseWeapons') end
    return {
        on = toggleState.rapidFire.on == true,
        item = U.valid(item) and U.text(U.field(item, 'ItemName')) or 'none',
        itemClass = U.valid(item) and fullName(item) or 'none',
        fireRate = type(rate) == 'number' and rate or nil,
        original = record and record.original or nil,
        interval = RAPID_FIRE_INTERVAL,
        pressing = U.valid(item) and U.field(item, 'isPressingShoot') == true or false,
        reloading = U.valid(item) and U.field(item, 'isReloading') == true or false,
        canUseWeapons = canUseWeapons,
    }
end

function C.ammoState()
    local ctx = context()
    local ps = ctx.playerState
    local slots = {}
    for _, weaponField in ipairs(WEAPON_DATA_FIELDS) do
        local slot = U.valid(ps) and ammoSlotState(ps, weaponField) or nil
        if slot then
            slots[weaponField] = {
                magCur = slot.magCur, magMax = slot.magMax,
                totCur = slot.totCur, totMax = slot.totMax,
            }
        end
    end
    return {
        on = toggleState.infiniteAmmo.on == true,
        fields = ammoFieldsAvailable(ps),
        slots = slots,
    }
end

-- Test getter/setter for the verified isTpsMode property / TPS function
-- (in case DevTest wants to exercise the camera switch directly).
function C.getThirdPersonMode()
    local ctx = context()
    if not U.valid(ctx.pawn) then return false, 'No local player is ready.' end
    local value = U.field(ctx.pawn, 'isTpsMode')
    if type(value) ~= 'boolean' then
        return false, 'No third-person API found on this game build.'
    end
    return true, value
end

function C.setThirdPersonMode(on)
    if type(on) ~= 'boolean' then return false, 'Invalid toggle state.' end
    local ctx = context()
    if not U.valid(ctx.pawn) then return false, 'No local player is ready.' end
    local ok, message = setThirdPerson(ctx.pawn, on)
    if not ok then return false, message end
    return true, 'Third-person mode: ' .. (on and 'ON.' or 'OFF.')
end

-- Cheap accessor for modules that only need the God Mode toggle state
-- (SelfRevive uses it every 50 ms tick instead of building the full state).
function C.isGodModeOn()
    return toggleState.god ~= nil and toggleState.god.on == true
end

-- Expose recent patch count for DevTest/logging without touching the menu contract.
function C.statsState()
    return {
        active = toggleState.stats60.on == true,
        patched = lastStatsPatchCount,
        hook = statsHook ~= nil,
        slowMotionFault = slowMotionFault,
        freezeCount = freezeCount,
        ignoreCount = ignoreCount,
    }
end

-- ---------------------------------------------------------------------------
-- Saved mod settings (SETTINGS -> SAVE MOD SETTINGS)
-- ---------------------------------------------------------------------------

local SAVED_VALUE_KEYS = {
    'runSpeed', 'jump', 'gravity', 'size', 'slowMotion',
    'thirdPersonDistance', 'damage', 'fov',
}

local function parseSavedBool(value)
    return value == true or value == 1 or value == '1' or value == 'true' or value == 'on'
end

function C.exportSettings()
    local toggles = {}
    for _, id in ipairs(TOGGLE_ORDER) do
        toggles[id] = toggleState[id] ~= nil and toggleState[id].on == true
    end
    local values = {}
    for _, key in ipairs(SAVED_VALUE_KEYS) do
        values[key] = VALUES[key].value
    end
    return { toggles = toggles, values = values }
end

-- Restores saved toggle flags and movement/character values. Applying them to
-- the live pawn is done by the normal tick, so this works even before a world
-- or pawn exists: when you join a game the saved options turn back on there.
function C.importSettings(data)
    if type(data) ~= 'table' then return false, 'Invalid mod settings.' end
    local togglesOn, valuesSet = 0, 0
    if type(data.toggles) == 'table' then
        for _, id in ipairs(TOGGLE_ORDER) do
            if toggleState[id] ~= nil and data.toggles[id] ~= nil then
                local on = parseSavedBool(data.toggles[id])
                toggleState[id].on = on
                if on then togglesOn = togglesOn + 1 end
            end
        end
    end
    if type(data.values) == 'table' then
        for _, key in ipairs(SAVED_VALUE_KEYS) do
            local raw = data.values[key]
            local n = tonumber(raw)
            if n ~= nil and n == n and n ~= math.huge and n ~= -math.huge then
                local spec = VALUES[key]
                if spec.min ~= nil and spec.max ~= nil then
                    n = clamp(n, spec.min, spec.max)
                elseif key == 'gravity' then
                    n = clamp(n, 0.05, 5.0)
                elseif key == 'slowMotion' then
                    n = clamp(n, 0.2, 1.0)
                elseif key == 'damage' then
                    n = clamp(n, 1.0, 10.0)
                elseif key == 'fov' then
                    n = clamp(n, 60.0, 140.0)
                end
                spec.value = n
                valuesSet = valuesSet + 1
            end
        end
    end
    log(string.format('saved settings restored: %d toggle(s) ON, %d value(s) (applied in background)',
        togglesOn, valuesSet))
    return true, 'Settings restored.'
end

return C
