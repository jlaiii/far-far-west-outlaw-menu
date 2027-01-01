-- Outlaw Menu - More Enemies.
-- Own Lua interpretation of Nexus mod 29 "More Enemies" (Ettokun).
-- The pak mod scales spawn-count arrays and spawn delays in every event/horde
-- blueprint. This module applies the same idea at runtime to the loaded
-- event/horde class default objects (and any live instances) and restores the
-- saved originals when changed or turned off. Multipliers: x1/x2/x3/x4/x5/x10.
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil not initialized')

local M = {}

local MULTIPLIERS = { 1, 2, 3, 4, 5, 10 }
local index = 1
local applied = false
local appliedMultiplier = 1
local patchedCount = 0
local patchedArrays = 0
local appliedAt = 0
local lastScanAt = 0
local lastError = nil
local saved = {}
local logSeen = {}

local ARRAY_FIELDS = { 'spawnEasy', 'spawnNormal', 'spawnHard', 'spawnVeryHard', 'Normal', 'hard', 'veryHard' }
local DELAY_FIELDS = { 'delayBetweenMobsEasy', 'delayBetweenMobsNormal', 'delayBetweenMobsHard', 'delayBetweenMobsVeryHard' }

local function log(message)
    U.log('[MoreEnemies] ' .. tostring(message))
end

local function logOnce(key, message)
    if logSeen[key] then return end
    logSeen[key] = true
    log(message)
end

local function keyOf(object)
    local ok, addr = pcall(function() return object:GetAddress() end)
    if ok and addr ~= nil then return tostring(addr) end
    return U.text(object:GetFullName())
end

local function readArray(object, field)
    local array = U.field(object, field)
    if array == nil then return nil end
    local items = {}
    local ok = pcall(function()
        if U.field(array, 'ForEach') then
            array:ForEach(function(_, value)
                items[#items + 1] = U.unwrap(value)
            end)
        elseif type(array) == 'table' then
            for _, value in ipairs(array) do items[#items + 1] = U.unwrap(value) end
        end
    end)
    if not ok then return nil end
    return items
end

local function writeArray(object, field, items)
    local ok, err = pcall(function() object[field] = items end)
    if not ok then return false, tostring(err) end
    local check = readArray(object, field)
    if check == nil or #check ~= #items then
        return false, 'array length read-back failed'
    end
    return true
end

local function readNumber(object, field)
    local ok, value = pcall(function() return object[field] end)
    if ok and type(value) == 'number' then return value end
    return nil
end

local function writeNumber(object, field, value)
    local ok, err = pcall(function() object[field] = value end)
    if not ok then return false, tostring(err) end
    local check = readNumber(object, field)
    if check == nil or math.abs(check - value) > 0.001 then return false, 'number read-back failed' end
    return true
end

local function isCandidateName(name)
    if type(name) ~= 'string' then return false end
    if not name:find('BP_Event', 1, true) and not name:find('BP_Horde', 1, true) then return false end
    -- Class default objects and live event/horde actors only; skip unrelated assets.
    return name:find('Default__BP_Event', 1, true) ~= nil
        or name:find('Default__BP_Horde', 1, true) ~= nil
        or name:find('PersistentLevel.BP_Event', 1, true) ~= nil
        or name:find('PersistentLevel.BP_Horde', 1, true) ~= nil
end

local function restoreAll()
    local restoredObjects, restoredFields = 0, 0
    for key, record in pairs(saved) do
        local object = record.object
        if U.valid(object) then
            local okObject = false
            for field, original in pairs(record.arrays or {}) do
                if writeArray(object, field, original) then restoredFields = restoredFields + 1; okObject = true end
            end
            for field, original in pairs(record.numbers or {}) do
                if writeNumber(object, field, original) then restoredFields = restoredFields + 1; okObject = true end
            end
            if okObject then restoredObjects = restoredObjects + 1 end
        end
        saved[key] = nil
    end
    applied = false
    appliedMultiplier = 1
    patchedCount, patchedArrays = 0, 0
    if restoredFields > 0 then log('restored ' .. tostring(restoredFields) .. ' fields on ' .. tostring(restoredObjects) .. ' objects') end
end

local function applyToObject(object, mult)
    if not U.valid(object) then return false end
    local key = keyOf(object)
    if saved[key] then return true end
    local fullName = U.text(object:GetFullName())
    local isLiveEvent = fullName:find('PersistentLevel.BP_Event', 1, true) ~= nil
        or fullName:find('PersistentLevel.BP_Horde', 1, true) ~= nil
    if isLiveEvent and U.field(object, 'eventRunning') == true then return false end
    local record = { object = object, arrays = {}, numbers = {} }
    local changed = false
    for _, field in ipairs(ARRAY_FIELDS) do
        local items = readArray(object, field)
        if items and #items > 0 then
            local expanded = {}
            for _ = 1, mult do
                for _, item in ipairs(items) do expanded[#expanded + 1] = item end
            end
            local ok = writeArray(object, field, expanded)
            if ok then
                record.arrays[field] = items
                patchedArrays = patchedArrays + 1
                changed = true
            else
                lastError = 'array update failed on ' .. field .. ': ' .. tostring(ok)
            end
        end
    end
    for _, field in ipairs(DELAY_FIELDS) do
        local value = readNumber(object, field)
        if value ~= nil and value > 0 then
            local divisor = math.sqrt(mult)
            local want = math.max(0.5, value / (divisor > 1 and divisor or 1))
            if math.abs(want - value) > 0.001 and writeNumber(object, field, want) then
                record.numbers[field] = value
                changed = true
            end
        end
    end
    if changed then
        saved[key] = record
        patchedCount = patchedCount + 1
        return true
    end
    return false
end

local function pruneInvalid()
    local removed = false
    for key, record in pairs(saved) do
        if not U.valid(record.object) then saved[key] = nil; removed = true end
    end
    if not removed then return end
    patchedCount, patchedArrays = 0, 0
    for _, record in pairs(saved) do
        patchedCount = patchedCount + 1
        for _ in pairs(record.arrays or {}) do patchedArrays = patchedArrays + 1 end
    end
end

local function applyMultiplier(mult, incremental)
    if mult <= 1 then
        restoreAll()
        return true
    end
    local before = patchedCount
    if incremental then
        pruneInvalid()
        before = patchedCount
        if not applied then incremental = false end
    end
    if not incremental then
        restoreAll()
        before = 0
    end
    -- Do not use ForEachUObject or FindAllOf('Object'): they hand every UObject
    -- (including UFunctions) to Lua, where UE4SS's callback/wrapper path can
    -- crash the VM. Scan only live actors through one C++-filtered FindAllOf
    -- call, and resolve each matching actor class's CDO for future spawns.
    local candidates = {}
    local function addCandidate(object)
        if not U.valid(object) then return end
        local key = keyOf(object)
        if key and not candidates.seen[key] then
            candidates.seen[key] = true
            candidates[#candidates + 1] = object
        end
    end
    candidates.seen = {}
    local okActors, actors = pcall(FindAllOf, 'Actor')
    if okActors and type(actors) == 'table' then
        for _, actor in ipairs(actors) do
            if U.valid(actor) then
                local okName, name = pcall(function() return actor:GetFullName() end)
                if okName and isCandidateName(name) then
                    addCandidate(actor)
                    local okCls, cls = pcall(function() return actor:GetClass() end)
                    if okCls and U.valid(cls) then
                        local okCdo, cdo = pcall(function() return cls:GetCDO() end)
                        if okCdo and U.valid(cdo) then addCandidate(cdo) end
                    end
                end
            end
        end
    end
    for _, object in ipairs(candidates) do
        pcall(applyToObject, object, mult)
    end
    applied = patchedCount > 0
    appliedMultiplier = mult
    appliedAt = os.clock()
    lastScanAt = appliedAt
    if not incremental or patchedCount > before then
        log(string.format('multiplier x%d applied to %d objects (%d arrays) from %d candidates',
            mult, patchedCount, patchedArrays, #candidates))
    end
    if not applied then
        lastError = 'No loaded event/horde blueprints were found yet. Enter a mission and toggle again.'
    else
        lastError = nil
    end
    return applied
end

function M.available()
    return type(FindAllOf) == 'function'
end

function M.state()
    local mult = MULTIPLIERS[index] or 1
    return {
        available = M.available(),
        multiplier = mult,
        applied = applied,
        appliedMultiplier = appliedMultiplier ~= 1 and appliedMultiplier or nil,
        patchedObjects = patchedCount,
        patchedArrays = patchedArrays,
        reason = lastError and tostring(lastError) or '',
    }
end

function M.setMultiplier(value)
    local wanted = tonumber(value)
    if not wanted then return false, 'Invalid More Enemies multiplier.' end
    local found = nil
    for i, mult in ipairs(MULTIPLIERS) do
        if mult == wanted then found = i; break end
    end
    if not found then return false, 'Multiplier must be one of 1, 2, 3, 4, 5, 10.' end
    index = found
    if wanted <= 1 then
        restoreAll()
        lastError = nil
        log('OFF')
        return true, 'More Enemies: OFF (x1).'
    end
    local ok = applyMultiplier(wanted)
    if ok then
        return true, string.format('More Enemies: x%d applied to %d event/horde blueprint(s). Host-only.', wanted, patchedCount)
    end
    return true, 'More Enemies: x' .. wanted .. ' selected; ' .. (lastError or 'waiting for blueprints.')
end

function M.cycle()
    index = index + 1
    if index > #MULTIPLIERS then index = 1 end
    return M.setMultiplier(MULTIPLIERS[index])
end

function M.resetAll()
    index = 1
    restoreAll()
    lastError = nil
    return true, 'More Enemies: OFF (x1).'
end

function M.tick()
    local mult = MULTIPLIERS[index] or 1
    if mult <= 1 then return end
    -- Even after the first application, rescan periodically so blueprints
    -- streamed in after entering a mission are patched too. Already-saved
    -- objects are skipped; only newly loaded candidates are expanded.
    local now = os.clock()
    if now - lastScanAt < 5.0 then return end
    lastScanAt = now
    pcall(applyMultiplier, mult, applied == true)
end

function M.exportSettings()
    return { multiplier = MULTIPLIERS[index] or 1 }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    if data.multiplier ~= nil then
        local value = tonumber(data.multiplier) or 1
        for i, mult in ipairs(MULTIPLIERS) do
            if mult == value then index = i; break end
        end
    end
    return true
end

return M
