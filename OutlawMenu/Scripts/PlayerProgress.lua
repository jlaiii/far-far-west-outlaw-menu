-- Outlaw Menu - persistent progress editing for Far Far West 0.4.0.2.
-- Loading this module or reading state never writes or saves. Every mutating
-- function is an explicit action and is gated to the saloon (L_Lobby).
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local P = {}

-- Blueprint-generated property names verified on the live 0.4.0.2 inventory dump.
local F = {
    inventory = 'runtimeInventory_225_2397F74E446B3491AB63C28E8D13ACEC',
    name = 'name_2_76A6ED884C1808D1663DD8B1AC4A7534',
    amount = 'amount_5_BCEA82214D7F817FDA90DF805AF0C332',
    version = 'versionId_80_0B83F15F4179F3ADD71C3C869047E125',
    selectedA = 'selectedItemA_207_DB75D0B645F36A6C80EA10BC4BCAA457',
}
P.fields = F

local MAX_RESOURCE = 9999999
local MAX_LEVEL = 100
local MAX_XP = 99000 -- level 100

-- Currencies verified in the live 0.4.0.2 runtime inventory rows.
-- Gold and Souls stay on the dedicated Economy presets in main.lua.
local RESOURCE_DEFS = {
    { id = 'blueprints', key = 'moneyBlueprint', label = 'Blueprints' },
    { id = 'questTokens', key = 'moneyQuestToken', label = 'Quest Tokens' },
    { id = 'xpTickets', key = 'moneyTicket', label = 'XP Tickets' },
    { id = 'fishcoins', key = 'moneyFishCoin', label = 'Fishcoins' },
    { id = 'jingleBells', key = 'moneyJingleBell', label = 'Jingle Bells' },
}
-- Halloween 2026 keys documented by FFWTrainer (0.3.0.7). The live 0.4.0.2
-- save had no rows for them, so they are shown only when a row is present.
local OPTIONAL_RESOURCES = {
    { id = 'hauntedCandles', key = 'moneyHauntedCandle', label = 'Haunted Candles' },
    { id = 'halloweenFeathers', key = 'moneyHauntedFeather', label = 'Halloween Feathers' },
    { id = 'halloweenPumpkins', key = 'moneyHauntedPumpkin', label = 'Halloween Pumpkins' },
    { id = 'halloweenSkulls', key = 'moneyHauntedSkull', label = 'Halloween Skulls' },
}
local RESOURCE_BY_ID = {}
for _, def in ipairs(RESOURCE_DEFS) do RESOURCE_BY_ID[def.id] = def end
for _, def in ipairs(OPTIONAL_RESOURCES) do RESOURCE_BY_ID[def.id] = def end

local WEAPON_KEYS = {
    'itemPistol', 'itemQuadCylinder', 'itemShotgun', 'itemLongRanger', 'itemMinigun',
    'itemWinchester', 'itemKnuckles', 'itemLasso', 'itemBanjo', 'itemBow',
    'itemDualRevolver', 'itemBoomerang', 'itemSheriffStar', 'itemJetpack',
}
local MAGIC_KEYS = { 'itemAcid', 'itemElec', 'itemFire', 'itemVoodoo', 'itemCactus', 'itemIce' }

local WEAPON_NAMES = {
    itemPistol = 'Revolver', itemQuadCylinder = 'Quad Cylinder', itemShotgun = 'Shotgun',
    itemLongRanger = 'Long Ranger', itemMinigun = 'Minigun', itemWinchester = 'Leveredge',
    itemKnuckles = 'Knuckles', itemLasso = 'Lasso', itemBanjo = 'Banjo', itemBow = 'Bow',
    itemDualRevolver = 'Dual Revolvers', itemBoomerang = 'Boomerang',
    itemSheriffStar = 'Sheriff Star', itemJetpack = 'Jetpack',
}
local MAGIC_NAMES = {
    itemAcid = 'Acid', itemElec = 'Elec', itemFire = 'Pyro',
    itemVoodoo = 'Voodoo', itemCactus = 'Cactus', itemIce = 'Frost',
}

local LEVEL_INFO = {
    itemhero = { key = 'itemHero', label = 'Hero level', kind = 'hero' },
}
for _, key in ipairs(WEAPON_KEYS) do
    LEVEL_INFO[key:lower()] = {
        key = key,
        label = (WEAPON_NAMES[key] or key) .. ' level',
        kind = 'weapon',
    }
end
for _, key in ipairs(MAGIC_KEYS) do
    LEVEL_INFO[key:lower()] = {
        key = key,
        label = (MAGIC_NAMES[key] or key) .. ' magic level',
        kind = 'magic',
    }
end

P.resources = RESOURCE_DEFS
P.weaponKeys = WEAPON_KEYS
P.magicKeys = MAGIC_KEYS
P.MAX_RESOURCE = MAX_RESOURCE
P.MAX_LEVEL = MAX_LEVEL
P.MAX_XP = MAX_XP

local NOT_SALOON = 'Return to the saloon to edit permanent progress.'
local UNAVAILABLE = 'Progress data is not available right now.'
local PRESTIGE_UNAVAILABLE = 'Prestige is not available on this build.'

local function newState()
    return {
        available = false,
        canApply = false,
        reason = UNAVAILABLE,
        resources = {},
        heroLevel = 0,
        heroPrestige = nil,
        weaponName = 'itemPistol',
        weaponLevel = 0,
        weaponPrestige = nil,
        statPoints = 0,
        jokerSlots = 0,
    }
end

function P.levelForXp(xp)
    if not U.integer(xp) or xp < 0 then return nil end
    return math.floor(xp / 1000) + 1
end

function P.xpForLevel(level)
    if not U.integer(level) or level < 1 or level > MAX_LEVEL then return nil end
    -- A zero amount is treated as unowned by F_GetAmountFromInventory.
    return math.max(1, (level - 1) * 1000)
end

local function context()
    local controller = UEHelpers.GetPlayerController()
    local function isLocal(c)
        if not U.valid(c) then return false end
        local ok, result = pcall(function() return c:IsLocalPlayerController() end)
        return ok and result == true
    end
    if not isLocal(controller) then
        controller = nil
        local list = {}
        if type(FindAllOf) == 'function' then list = FindAllOf('PlayerController') or {} end
        for _, candidate in ipairs(list) do
            if isLocal(candidate) then controller = candidate; break end
        end
    end
    return {
        controller = controller,
        pawn = U.field(controller, 'Pawn'),
        playerState = U.field(controller, 'PlayerState'),
        gameInstance = UEHelpers.GetGameInstance(),
    }
end

local function eachRow(inventory, visit)
    if not U.usable(inventory) then error('Runtime inventory is unavailable') end
    if U.field(inventory, 'ForEach') then
        inventory:ForEach(function(_, value) visit(U.unwrap(value)) end)
    elseif type(inventory) == 'table' then
        for _, value in ipairs(inventory) do visit(U.unwrap(value)) end
    else
        error('Runtime inventory array is unavailable')
    end
end

local function rowsFrom(progress)
    local rows, index = {}, {}
    eachRow(U.field(progress, F.inventory), function(row)
        local id = U.text(U.field(row, F.name))
        local amount = U.field(row, F.amount)
        if id == '' or not U.integer(amount) or amount < 0 then
            error('Unreadable runtime inventory row')
        end
        local item = { name = id, amount = amount, ref = row }
        rows[#rows + 1] = item
        local key = id:lower()
        index[key] = index[key] or {}
        index[key][#index[key] + 1] = item
    end)
    return rows, index
end

local function stored(index, key)
    local found = index[key:lower()] or {}
    if #found > 1 then error('Duplicate inventory key: ' .. key) end
    if found[1] then return found[1].amount, found[1] end
    return 0, nil
end

local function ready(c)
    local gi = c and c.gameInstance
    if not U.valid(gi) or not U.valid(c.controller) or not U.valid(c.pawn) then
        return false, 'The local player is not ready.'
    end
    local ok, isLocal = pcall(function() return c.controller:IsLocalPlayerController() end)
    if not ok or isLocal ~= true then return false, 'No local player was found.' end
    local location = ''
    local okName, fullName = pcall(function() return c.pawn:GetFullName() end)
    if okName then location = U.text(fullName) end
    if not location:find('/L_Lobby.', 1, true) then return false, NOT_SALOON end
    local save = U.field(gi, 'SG_PlayerProgress')
    local slot = U.text(U.field(gi, 'PlayerId'))
    local required = U.field(gi, 'requiredProgressVersion')
    local progress = U.field(gi, 'playerProgress')
    if not U.valid(save) then return false, 'The player save object is not ready.' end
    if slot == '' then return false, 'The local save slot is not ready.' end
    if not U.integer(required) or required <= 0 then
        return false, 'The required save version is unavailable.'
    end
    if U.field(progress, F.version) ~= required then
        return false, 'The runtime progress version is not ready.'
    end
    local saved = U.field(save, 'playerProgress')
    if U.field(saved, F.version) ~= required then
        return false, 'The save object version is not ready.'
    end
    if U.field(gi, 'F_ForceSave') == nil then
        return false, 'The game save function is unavailable.'
    end
    return true, ''
end

local function canonicalItemKey(candidate, index)
    if type(candidate) ~= 'string' then return nil end
    local trimmed = candidate:match('^%s*(.-)%s*$')
    if trimmed == '' or trimmed == 'None' then return nil end
    local lower = trimmed:lower()
    local info = LEVEL_INFO[lower]
    if info and info.kind == 'weapon' then return info.key end
    if index then
        local found = index[lower]
        if found and #found == 1 and found[1].name:lower():sub(1, 4) == 'item' then
            return found[1].name
        end
    end
    return nil
end

local function equippedWeaponKey(c, progress, index)
    if U.valid(c and c.pawn) then
        local items = U.field(c.pawn, 'AC_PlayerItems')
        local equipped = U.field(items, 'equipedItem')
        local key = canonicalItemKey(U.text(U.field(equipped, 'itemName')), index)
        if key then return key end
    end
    local selected = U.field(progress, F.selectedA)
    if selected ~= nil then
        local key = canonicalItemKey(U.text(selected), index)
        if key then return key end
    end
    return 'itemPistol'
end

local function snapshot(c)
    local state = newState()
    local gi = c.gameInstance
    if not U.valid(gi) then
        state.reason = UNAVAILABLE
        state.error = 'Game instance is unavailable'
        return state
    end
    local progress = U.field(gi, 'playerProgress')
    local _, index = rowsFrom(progress)
    local resources = {}
    for _, def in ipairs(RESOURCE_DEFS) do
        resources[#resources + 1] = { id = def.id, label = def.label, value = stored(index, def.key) }
    end
    for _, def in ipairs(OPTIONAL_RESOURCES) do
        local found = index[def.key:lower()]
        if found and #found > 0 then
            resources[#resources + 1] = { id = def.id, label = def.label, value = stored(index, def.key) }
        end
    end
    local heroXp = stored(index, 'itemHero')
    local weaponKey = equippedWeaponKey(c, progress, index)
    local weaponXp = stored(index, weaponKey)
    state.resources = resources
    state.heroLevel = P.levelForXp(heroXp) or 0
    state.weaponName = weaponKey
    state.weaponLevel = P.levelForXp(weaponXp) or 0
    -- No verified field or write mechanism for stat points or joker slots on
    -- this build; leave both at 0 and keep the action functions explicit.
    state.statPoints = 0
    state.jokerSlots = 0
    -- No prestige inventory key is verified on 0.4.0.2; nil hides the UI rows.
    state.heroPrestige = nil
    state.weaponPrestige = nil
    local canApply, reason = ready(c)
    state.canApply = canApply
    state.available = true
    state.reason = canApply and '' or reason
    return state
end

-- Read-only snapshot. Works anywhere playerProgress is readable; canApply is
-- true only when the saloon readiness gate also passes.
function P.read(contextOverride)
    local ok, result = pcall(function()
        return snapshot(contextOverride or context())
    end)
    if ok and type(result) == 'table' then return result end
    local state = newState()
    state.error = tostring(result)
    return state
end

-- The menu rebuilds its model twice a second while open and the diagnostics
-- snapshot asks for this state too; walking every runtime-inventory row each
-- time is wasted work when nothing changed. Mutations and world transitions
-- call P.invalidateState() so the UI never shows stale values after an edit.
local stateCache = { value = nil, at = -100, ttl = 1.25 }

function P.invalidateState()
    stateCache.value = nil
    stateCache.at = -100
end

function P.state(force)
    local now = os.clock()
    if not force and stateCache.value ~= nil then
        local age = now - stateCache.at
        if age >= 0 and age < stateCache.ttl then return stateCache.value end
    end
    local ok, result = pcall(P.read)
    local state
    if ok and type(result) == 'table' then
        state = result
    else
        state = newState()
        state.error = tostring(result)
    end
    stateCache.value = state
    stateCache.at = now
    return state
end

-- Native verification helpers. They are best-effort: if the Blueprint function
-- library is not available on this build, the direct row read-back still gates
-- every write. If the native call exists and disagrees, the write is rejected.
local nativeCache = {}
local nativeWarned = false

local function nativeLibrary(path)
    local cached = nativeCache[path]
    if cached and U.valid(cached) then return cached end
    local ok, cdo = pcall(function()
        local class = StaticFindObject(path)
        if not U.valid(class) then return nil end
        local result = class:GetCDO()
        if not U.valid(result) then return nil end
        return result
    end)
    if ok and cdo then
        nativeCache[path] = cdo
        return cdo
    end
    return nil
end

local function nativePlayerDatas()
    local lib = nativeLibrary('/Game/Gamework/BPFL_PlayerDatas.BPFL_PlayerDatas_C')
    if not lib and not nativeWarned then
        nativeWarned = true
        U.log('PlayerProgress: native inventory getter unavailable; using direct row read-back.')
    end
    return lib
end

local function out(tableValue, key)
    for k, v in pairs(tableValue) do
        if type(k) == 'string' and k:lower() == key:lower() then return U.unwrap(v) end
    end
end

local function nativeAmount(lib, gi, key)
    -- UE4SS requires a Lua table for this non-const OutParm struct reference.
    local inventory = U.field(U.field(gi, 'playerProgress'), F.inventory)
    local progress = { [F.inventory] = inventory }
    -- 0.4.0.2 signature: (Progress, Name, useLocalCache, __WorldContext, out Amount, out Contains).
    -- Older 0.3.0.7 builds lacked useLocalCache; fall back to that shape if needed.
    local function call(withCacheFlag)
        local amount, contains = {}, {}
        if withCacheFlag then
            lib:F_GetAmountFromInventory(progress, FName(key), false, gi, amount, contains)
        else
            lib:F_GetAmountFromInventory(progress, FName(key), gi, amount, contains)
        end
        local n, present = out(amount, 'amount'), out(contains, 'contains')
        if U.integer(n) and n >= 0 and type(present) == 'boolean' then
            return n, present
        end
    end
    local ok, n, present = pcall(call, true)
    if ok and n ~= nil then return n, present end
    local okLegacy, legacyN, legacyPresent = pcall(call, false)
    if okLegacy and legacyN ~= nil then return legacyN, legacyPresent end
    return nil
end

local function verifyNativeAmount(lib, gi, key, expected)
    if not lib then return true end
    local ok, n, present = pcall(nativeAmount, lib, gi, key)
    if not ok or n == nil then return true end
    if n ~= expected or present ~= (expected > 0) then
        return false, string.format('Native inventory getter disagrees for %s (expected %d, got %s).',
            key, expected, tostring(n))
    end
    return true
end

local function nativeLevel(lib, gi, xp)
    local level, required, remaining, percent = {}, {}, {}, {}
    lib:F_CalculateXpLevel(xp, gi, level, required, remaining, percent)
    local value = out(level, 'CurrentLevel')
    if not U.integer(value) then return nil end
    return value
end

local function verifyNativeLevel(lib, gi, xp, expectedLevel)
    if not lib then return true end
    local ok, value = pcall(nativeLevel, lib, gi, xp)
    if not ok or value == nil then return true end
    if value ~= expectedLevel then
        return false, string.format('Native level formula disagrees (XP %d -> level %s, expected %d).',
            xp, tostring(value), expectedLevel)
    end
    return true
end

local function makeFName(value)
    if FName ~= nil then return FName(value) end
    return value
end

local function buildReplacement(rows, additions)
    local replacement = {}
    local function append(name, amount)
        local entry = {}
        entry[F.name] = makeFName(name)
        entry[F.amount] = amount
        replacement[#replacement + 1] = entry
    end
    for _, row in ipairs(rows) do append(row.name, row.amount) end
    for _, add in ipairs(additions) do append(add.key, add.raw) end
    return replacement
end

local function applyRaw(key, rawAfter, label, kind, opts)
    if not U.integer(rawAfter) then return false, 'The requested value is not valid.' end
    if kind == 'resource' and (rawAfter < 0 or rawAfter > MAX_RESOURCE) then
        return false, 'Enter a number from 0 to ' .. U.formatNumber(MAX_RESOURCE) .. '.'
    end
    local c = context()
    local readyOk, readyReason = ready(c)
    if not readyOk then return false, readyReason end

    local ok, result = pcall(function()
        local gi = c.gameInstance
        local progress = U.field(gi, 'playerProgress')
        local rows, index = rowsFrom(progress)
        local before, found = stored(index, key)
        local playerDatas = nativePlayerDatas()
        local okNative, nativeErr = verifyNativeAmount(playerDatas, gi, key, before)
        if not okNative then error(nativeErr) end
        local functionLib = nativeLibrary('/Game/Gamework/BPFL_FunctionLibrary.BPFL_FunctionLibrary_C')

        local function describe(raw)
            if kind == 'level' or kind == 'xp' then
                return string.format('%d XP (level %d)', raw, P.levelForXp(raw) or 0)
            end
            return tostring(raw)
        end
        if before == rawAfter then
            return {
                unchanged = true,
                before = before,
                after = rawAfter,
                message = label .. ' is already ' .. describe(rawAfter) .. '.',
            }
        end
        if kind == 'level' then
            local okBefore, errBefore = verifyNativeLevel(functionLib, gi, before, P.levelForXp(before))
            if not okBefore then error(errBefore) end
            local okAfter, errAfter = verifyNativeLevel(functionLib, gi, rawAfter, P.levelForXp(rawAfter))
            if not okAfter then error(errAfter) end
        end

        if found then
            found.ref[F.amount] = rawAfter
            found.amount = rawAfter
        else
            progress[F.inventory] = buildReplacement(rows, { { key = key, raw = rawAfter } })
        end

        local _, newIndex = rowsFrom(progress)
        local actual = stored(newIndex, key)
        if actual ~= rawAfter then
            error('Read-back did not match after writing ' .. key)
        end
        local okNativeAfter, nativeErrAfter = verifyNativeAmount(playerDatas, gi, key, actual)
        if not okNativeAfter then error(nativeErrAfter) end
        if kind == 'level' then
            local okLevel, levelErr = verifyNativeLevel(functionLib, gi, actual, P.levelForXp(rawAfter))
            if not okLevel then error(levelErr) end
        end

        local summary = label .. ': ' .. describe(before) .. ' -> ' .. describe(rawAfter)
        P.invalidateState()
        if opts and opts.deferSave then
            -- The caller coalesces the save and refreshes the game HUD from
            -- its scheduler tick; never block the click handler on a save.
            return {
                changed = true,
                pendingSave = true,
                before = before,
                after = rawAfter,
                key = key,
                summary = summary,
                message = summary .. '; saving...',
            }
        end

        local saveOk, saveErr = pcall(function() gi:F_ForceSave() end)
        if not saveOk then
            return {
                changed = true,
                saved = false,
                before = before,
                after = rawAfter,
                message = label .. ' changed to ' .. describe(rawAfter) .. ', but the game save call failed.',
            }
        end
        local saveObject = U.field(gi, 'SG_PlayerProgress')
        local savedProgress = U.field(saveObject, 'playerProgress')
        local savedValue
        local okSaved, savedIndex = pcall(function()
            local _, idx = rowsFrom(savedProgress)
            return idx
        end)
        if okSaved and savedIndex then
            local okStored, value = pcall(stored, savedIndex, key)
            if okStored then savedValue = value end
        end
        if savedValue ~= rawAfter then
            return {
                changed = true,
                saved = false,
                before = before,
                after = rawAfter,
                message = label .. ' changed to ' .. describe(rawAfter)
                    .. ' and a save was requested, but the save object update was not confirmed.',
            }
        end
        return {
            changed = true,
            saved = true,
            before = before,
            after = rawAfter,
            key = key,
            summary = summary,
            message = summary .. '; saved.',
        }
    end)
    if not ok then
        return false, label .. ' could not be updated: ' .. tostring(result)
    end
    if result.changed and (result.saved or result.pendingSave) then return true, result.message, result end
    if result.unchanged then return true, result.message, result end
    return false, result.message or (label .. ' could not be saved.'), result
end

local function resolveTarget(target, c, progress, index)
    if type(target) ~= 'string' then return nil, 'Unknown level target.' end
    local raw = target:match('^%s*(.-)%s*$')
    local lower = raw:lower()
    if lower:find('prestige', 1, true) then return nil, PRESTIGE_UNAVAILABLE end
    if lower == 'hero' then
        return { keys = { 'itemHero' }, mode = 'single' }
    end
    if lower == 'equippedweapon' or lower == 'weapon' then
        return { keys = { equippedWeaponKey(c, progress, index) }, mode = 'single' }
    end
    if lower == 'magic' then
        return { keys = MAGIC_KEYS, mode = 'group', group = 'magic' }
    end
    local info = LEVEL_INFO[lower]
    if info then return { keys = { info.key }, mode = 'single' } end
    return nil, 'Unknown level target: ' .. raw
end

local function applyBatchLevels(keys, group, level, opts)
    local rawTarget = P.xpForLevel(level)
    if not rawTarget then
        return false, 'Level must be a whole number from 1 to ' .. MAX_LEVEL .. '.'
    end
    local c = context()
    local readyOk, readyReason = ready(c)
    if not readyOk then return false, readyReason end
    local label = (group == 'magic') and 'Magic' or 'Weapon'

    local ok, result = pcall(function()
        local gi = c.gameInstance
        local progress = U.field(gi, 'playerProgress')
        local rows, index = rowsFrom(progress)
        local playerDatas = nativePlayerDatas()
        local functionLib = nativeLibrary('/Game/Gamework/BPFL_FunctionLibrary.BPFL_FunctionLibrary_C')
        local changed = false
        local additions = {}
        for _, key in ipairs(keys) do
            local before, found = stored(index, key)
            local okNative, nativeErr = verifyNativeAmount(playerDatas, gi, key, before)
            if not okNative then error(nativeErr) end
            if before ~= rawTarget then
                changed = true
                if found then
                    found.ref[F.amount] = rawTarget
                    found.amount = rawTarget
                else
                    additions[#additions + 1] = { key = key, raw = rawTarget }
                end
            end
        end
        if not changed then
            return {
                unchanged = true,
                message = 'All ' .. #keys .. ' ' .. label:lower() .. ' levels are already ' .. level .. '.',
            }
        end
        if #additions > 0 then
            progress[F.inventory] = buildReplacement(rows, additions)
        end
        local _, newIndex = rowsFrom(progress)
        for _, key in ipairs(keys) do
            local actual = stored(newIndex, key)
            if actual ~= rawTarget then error('Read-back did not match for ' .. key) end
            local okNative, nativeErr = verifyNativeAmount(playerDatas, gi, key, actual)
            if not okNative then error(nativeErr) end
            local okLevel, levelErr = verifyNativeLevel(functionLib, gi, actual, level)
            if not okLevel then error(levelErr) end
        end
        P.invalidateState()
        if opts and opts.deferSave then
            local summary = 'All ' .. #keys .. ' ' .. label:lower() .. ' levels set to ' .. level
            return {
                changed = true,
                pendingSave = true,
                keys = keys,
                after = rawTarget,
                summary = summary,
                message = summary .. '; saving...',
            }
        end
        local saveOk, saveErr = pcall(function() gi:F_ForceSave() end)
        if not saveOk then
            return {
                saved = false,
                message = 'All ' .. #keys .. ' ' .. label:lower() .. ' levels changed to ' .. level
                    .. ', but the game save call failed.',
            }
        end
        local saveObject = U.field(gi, 'SG_PlayerProgress')
        local savedProgress = U.field(saveObject, 'playerProgress')
        local okSaved = pcall(function()
            local _, savedIndex = rowsFrom(savedProgress)
            for _, key in ipairs(keys) do
                if stored(savedIndex, key) ~= rawTarget then
                    error('save object missing ' .. key)
                end
            end
        end)
        if not okSaved then
            return {
                saved = false,
                message = 'All ' .. #keys .. ' ' .. label:lower() .. ' levels changed to ' .. level
                    .. ' and a save was requested, but the save object update was not confirmed.',
            }
        end
        return {
            changed = true,
            saved = true,
            keys = keys,
            after = rawTarget,
            summary = 'All ' .. #keys .. ' ' .. label:lower() .. ' levels set to ' .. level,
            message = 'All ' .. #keys .. ' ' .. label:lower() .. ' levels set to ' .. level .. '; saved.',
        }
    end)
    if not ok then
        return false, 'Could not update ' .. label:lower() .. ' levels: ' .. tostring(result)
    end
    if result.unchanged or result.saved or result.pendingSave then return true, result.message, result end
    return false, result.message or ('Could not save the ' .. label:lower() .. ' level changes.'), result
end

function P.setResource(id, value, opts)
    local def = RESOURCE_BY_ID[id]
    if not def then return false, 'Unknown resource.' end
    value = tonumber(value)
    if not U.integer(value) or value < 0 or value > MAX_RESOURCE then
        return false, 'Enter a number from 0 to ' .. U.formatNumber(MAX_RESOURCE) .. '.'
    end
    return applyRaw(def.key, value, def.label, 'resource', opts)
end

function P.addResource(id, amount, opts)
    local def = RESOURCE_BY_ID[id]
    if not def then return false, 'Unknown resource.' end
    amount = tonumber(amount)
    if not U.integer(amount) then return false, 'Enter a whole number.' end
    local c = context()
    local readyOk, readyReason = ready(c)
    if not readyOk then return false, readyReason end
    local ok, current = pcall(function()
        local progress = U.field(c.gameInstance, 'playerProgress')
        local _, index = rowsFrom(progress)
        return stored(index, def.key)
    end)
    if not ok then return false, def.label .. ' could not be read: ' .. tostring(current) end
    local target = current + amount
    if target < 0 or target > MAX_RESOURCE then
        return false, def.label .. ' must stay between 0 and ' .. U.formatNumber(MAX_RESOURCE) .. '.'
    end
    return applyRaw(def.key, target, def.label, 'resource', opts)
end

function P.setLevel(target, level, opts)
    level = tonumber(level)
    if not U.integer(level) or level < 1 or level > MAX_LEVEL then
        return false, 'Level must be a whole number from 1 to ' .. MAX_LEVEL .. '.'
    end
    local c = context()
    local readyOk, readyReason = ready(c)
    if not readyOk then return false, readyReason end
    local ok, resolved, resolveErr = pcall(function()
        local progress = U.field(c.gameInstance, 'playerProgress')
        local _, index = rowsFrom(progress)
        return resolveTarget(target, c, progress, index)
    end)
    if not ok then return false, 'Could not read the progress inventory: ' .. tostring(resolved) end
    if not resolved then return false, resolveErr or 'Unknown level target.' end
    if resolved.mode == 'group' then
        return applyBatchLevels(resolved.keys, resolved.group, level, opts)
    end
    local key = resolved.keys[1]
    local info = LEVEL_INFO[key:lower()]
    local rawAfter = P.xpForLevel(level)
    if not rawAfter then
        return false, 'Level must be a whole number from 1 to ' .. MAX_LEVEL .. '.'
    end
    return applyRaw(key, rawAfter, info and info.label or key, 'level', opts)
end

function P.maxLevel(target, opts)
    if type(target) == 'string' and target:lower():find('prestige', 1, true) then
        return false, PRESTIGE_UNAVAILABLE
    end
    return P.setLevel(target, MAX_LEVEL, opts)
end

function P.maxAllLevels(group, opts)
    local name = type(group) == 'string' and group:lower() or ''
    local keys
    if name == 'weapon' then
        keys = WEAPON_KEYS
    elseif name == 'magic' then
        keys = MAGIC_KEYS
    else
        return false, 'Unknown level group. Use weapon or magic.'
    end
    return applyBatchLevels(keys, name, MAX_LEVEL, opts)
end

function P.addWeaponXp(amount, opts)
    amount = tonumber(amount)
    if not U.integer(amount) or amount <= 0 then
        return false, 'Enter a positive whole number of XP.'
    end
    local c = context()
    local readyOk, readyReason = ready(c)
    if not readyOk then return false, readyReason end
    local ok, data = pcall(function()
        local progress = U.field(c.gameInstance, 'playerProgress')
        local _, index = rowsFrom(progress)
        local weaponKey = equippedWeaponKey(c, progress, index)
        return { key = weaponKey, before = stored(index, weaponKey) }
    end)
    if not ok then return false, 'Could not read the equipped weapon: ' .. tostring(data) end
    local info = LEVEL_INFO[data.key:lower()]
    local label = info and info.label or (data.key .. ' level')
    local target = math.min(MAX_XP, data.before + amount)
    if target == data.before then
        return true, label .. ' is already at maximum level ' .. MAX_LEVEL
            .. ' (' .. U.formatNumber(data.before) .. ' XP).'
    end
    return applyRaw(data.key, target, label, 'xp', opts)
end

function P.addStatPoints(amount)
    local value = tonumber(amount)
    if not U.integer(value) or value <= 0 then return false, 'Enter a positive whole number.' end
    return false, 'Stat points cannot be edited on this build: no verified stat point field was found.'
end

function P.addJokerSlots(amount)
    local value = tonumber(amount)
    if not U.integer(value) or value <= 0 then return false, 'Enter a positive whole number.' end
    return false, 'Joker slots cannot be edited on this build: no verified Joker slot field was found.'
end

function P.setJokerSlotsMax()
    return false, 'Joker slots cannot be edited on this build: no verified Joker slot field was found.'
end

function P.setPrestige(target)
    return false, PRESTIGE_UNAVAILABLE
end

function P.maxPrestige(target)
    return false, PRESTIGE_UNAVAILABLE
end

return P
