-- Outlaw Menu - Data table tweaks: Unrestricted Jokers + Basically Free Titles.
-- Own Lua implementations of Nexus mod 24 "Unrestricted Jokers" and Nexus mod
-- 36 "Basically Free Titles" (idea and target assets). Uses UE4SS's UDataTable
-- row bindings to change the loaded row structs in memory; originals are saved
-- and restored when the option is turned off. Changes are live for this game
-- session and re-apply from the saved Outlaw Menu profile on the next launch.
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local TITLES_PATH = '/Game/Progress/DT_PlayerTitles.DT_PlayerTitles'
local JOKERS_PATH = '/Game/Progress/DT_PlayerJokers.DT_PlayerJokers'
local SKINS_PATH = '/Game/Progress/DT_PlayerSkins.DT_PlayerSkins'
local MOUNTS_PATH = '/Game/Progress/DT_MountSkins.DT_MountSkins'
local TITLE_FIELDS = { 'goldPrice', 'canBeBoughtWithGold', 'hiddenIfNotOwned', 'requiredChallenge' }
local JOKER_FIELDS = {
    'isEnabled', 'canBeBought', 'canBeGambled', 'canBeRandomlyLooted',
    'canBeLootedInSolo', 'canBeDroppedInGame',
}

local freeTitles = false
local unrestrictedJokers = false
local unlockSkins = false
local unlockMounts = false
local titlesApplied = false
local jokersApplied = false
local skinsApplied = false
local mountsApplied = false
local titleOriginals = {}
local jokerOriginals = {}
local skinOriginals = {}
local mountOriginals = {}
local titleCount = 0
local jokerCount = 0
local skinCount = 0
local mountCount = 0
local skinCatalog = {}
local mountCatalog = {}
local titleCatalog = {}
local catalogName
local lastError = nil
local lastApplyTry = 0
local logs = {}

local function log(message)
    U.log('[DataTweaks] ' .. tostring(message))
end

local function logOnce(key, message)
    if logs[key] then return end
    logs[key] = true
    log(message)
end

local function loadTable(path)
    local ok, obj = pcall(StaticFindObject, path)
    if ok and U.valid(obj) then return obj end
    if type(LoadAsset) == 'function' then
        pcall(LoadAsset, path)
        ok, obj = pcall(StaticFindObject, path)
        if ok and U.valid(obj) then return obj end
    end
    return nil
end

local function rowNames(dt)
    local names = {}
    local ok, result = pcall(function() return dt:GetRowNames() end)
    if not ok or type(result) ~= 'table' then return names end
    for _, name in ipairs(result) do
        local text = U.text(name)
        if text ~= '' then names[#names + 1] = text end
    end
    return names
end

local function getRow(dt, name)
    local ok, row = pcall(function() return dt:FindRow(name) end)
    if ok and U.valid(row) then return row end
    return nil
end

local function shortName(fullName)
    local text = U.text(fullName)
    local last = text:match('([^:%.]+)$') or text
    return last
end

-- Every row of a DataTable shares the same row struct, so each field name is
-- resolved once per table operation and reused for the remaining rows.
-- Previously ForEachProperty ran for every field of every row (~30k reflection
-- callbacks per toggle, ~220 ms hitch on Unrestricted Jokers).
local function findProp(row, prefix, cache)
    local lower = tostring(prefix):lower()
    if cache ~= nil then
        local cached = cache[lower]
        if cached ~= nil then return cached ~= false and cached or nil end
    end
    local found = nil
    pcall(function()
        row:ForEachProperty(function(prop)
            if found then return end
            local ok, fullName = pcall(function() return prop:GetFullName() end)
            if not ok or type(fullName) ~= 'string' then return end
            local name = shortName(fullName)
            local nameLower = name:lower()
            if nameLower == lower or nameLower:sub(1, #lower + 1) == lower .. '_' then
                found = name
            end
        end)
    end)
    if cache ~= nil then cache[lower] = found or false end
    return found
end

local function readProp(row, propName)
    local ok, value = pcall(function() return row[propName] end)
    if not ok then return nil, nil end
    return U.unwrap(value), value
end

local function writeBool(row, propName, value)
    local ok, err = pcall(function() row[propName] = value end)
    if not ok then return false, err end
    local check = readProp(row, propName)
    if check ~= value then return false, 'field did not accept value' end
    return true
end

local function writeNumber(row, propName, value)
    local ok, err = pcall(function() row[propName] = value end)
    if not ok then return false, err end
    local check = readProp(row, propName)
    if type(check) ~= 'number' or math.abs(check - value) > 0.001 then return false, 'field did not accept value' end
    return true
end

local function restoreTable(dt, originals)
    local restored = 0
    if not U.valid(dt) then return restored end
    local findCache = {}
    for name, fields in pairs(originals) do
        local row = getRow(dt, name)
        if row then
            for fieldPrefix, saved in pairs(fields) do
                local propName = findProp(row, fieldPrefix, findCache)
                if propName and saved ~= nil then
                    local ok = pcall(function() row[propName] = saved end)
                    if ok then restored = restored + 1 end
                end
            end
        end
    end
    return restored
end

local function applyTitles()
    local dt = loadTable(TITLES_PATH)
    if not dt then lastError = 'Title data table is not loaded yet.'; return false end
    local names = rowNames(dt)
    local changed = 0
    local findCache = {}
    local catalog = {}
    for _, name in ipairs(names) do
        local row = getRow(dt, name)
        if row then
            local saved = titleOriginals[name] or {}
            titleOriginals[name] = saved
            catalog[#catalog + 1] = catalogName(row, name, 'Title')
            local fields = {
                goldPrice = { kind = 'number', value = 0 },
                canBeBoughtWithGold = { kind = 'bool', value = true },
                hiddenIfNotOwned = { kind = 'bool', value = false },
            }
            for prefix, target in pairs(fields) do
                local propName = findProp(row, prefix, findCache)
                if propName then
                    local original = readProp(row, propName)
                    if saved[prefix] == nil and original ~= nil then saved[prefix] = original end
                    local current = readProp(row, propName)
                    local want = target.value
                    if target.kind == 'number' then
                        if type(current) == 'number' and current ~= want then
                            if writeNumber(row, propName, want) then changed = changed + 1 end
                        elseif type(current) ~= 'number' then
                            -- Unexpected field type: leave it untouched.
                        end
                    elseif type(current) == 'boolean' and current ~= want then
                        if writeBool(row, propName, want) then changed = changed + 1 end
                    end
                end
            end
            local challengeProp = findProp(row, 'requiredChallenge', findCache)
            if challengeProp then
                local okRaw, raw = pcall(function() return row[challengeProp] end)
                if okRaw and raw ~= nil then
                    if saved.requiredChallenge == nil then saved.requiredChallenge = raw end
                    local text = U.text(raw)
                    if text ~= '' and text ~= 'None' then
                        local okSet = pcall(function() row[challengeProp] = FName('None') end)
                        if not okSet then pcall(function() row[challengeProp] = 'None' end) end
                        local check = readProp(row, challengeProp)
                        if U.text(check) == 'None' then changed = changed + 1 end
                    end
                end
            end
        end
    end
    titleCount = #names
    titleCatalog = catalog
    titlesApplied = true
    lastError = nil
    logOnce('titles-on', 'free titles applied to ' .. tostring(titleCount) .. ' rows')
    return true
end

local function applyJokers()
    local dt = loadTable(JOKERS_PATH)
    if not dt then lastError = 'Joker data table is not loaded yet.'; return false end
    local names = rowNames(dt)
    local changed = 0
    local findCache = {}
    for _, name in ipairs(names) do
        local row = getRow(dt, name)
        if row then
            local saved = jokerOriginals[name] or {}
            jokerOriginals[name] = saved
            for _, prefix in ipairs(JOKER_FIELDS) do
                local propName = findProp(row, prefix, findCache)
                if propName then
                    local original = readProp(row, propName)
                    if saved[prefix] == nil and type(original) == 'boolean' then saved[prefix] = original end
                    local current = readProp(row, propName)
                    if type(current) == 'boolean' and current ~= true then
                        if writeBool(row, propName, true) then changed = changed + 1 end
                    end
                end
            end
            local challengeProp = findProp(row, 'associatedChallenge', findCache)
            if challengeProp then
                local okRaw, raw = pcall(function() return row[challengeProp] end)
                if okRaw and raw ~= nil then
                    if saved.associatedChallenge == nil then saved.associatedChallenge = raw end
                    local text = U.text(raw)
                    if text ~= '' and text ~= 'None' then
                        local okSet = pcall(function() row[challengeProp] = FName('None') end)
                        if not okSet then pcall(function() row[challengeProp] = 'None' end) end
                        local check = readProp(row, challengeProp)
                        if U.text(check) == 'None' then changed = changed + 1 end
                    end
                end
            end
        end
    end
    jokerCount = #names
    jokersApplied = true
    lastError = nil
    logOnce('jokers-on', 'unrestricted jokers applied to ' .. tostring(jokerCount) .. ' rows')
    return true
end

local function restoreTitles()
    local dt = loadTable(TITLES_PATH)
    if dt and titlesApplied then
        local restored = restoreTable(dt, titleOriginals)
        log('free titles restored (' .. tostring(restored) .. ' fields)')
    end
    titleOriginals = {}
    titlesApplied = false
end

local function restoreJokers()
    local dt = loadTable(JOKERS_PATH)
    if dt and jokersApplied then
        local restored = restoreTable(dt, jokerOriginals)
        log('unrestricted jokers restored (' .. tostring(restored) .. ' fields)')
    end
    jokerOriginals = {}
    jokersApplied = false
end

-- Character skins / mount skins share the Title-style purchase fields:
-- gold price, gold purchase flag, visibility/shop flags and a challenge lock.
catalogName = function(row, rowName, fieldPrefix)
    local propName = findProp(row, fieldPrefix or 'skinName', nil)
    if propName then
        local raw = readProp(row, propName)
        local text = U.text(raw)
        if text ~= '' and text ~= 'None' and not text:match('^%a+Userdata:')
            and not text:match('^%u%w+: 0x') then
            return text
        end
    end
    return rowName
end

local function buildCatalog(path, fieldPrefix)
    local dt = loadTable(path)
    local list = {}
    if not dt then return list end
    for _, name in ipairs(rowNames(dt)) do
        local row = getRow(dt, name)
        if row then list[#list + 1] = catalogName(row, name, fieldPrefix) end
    end
    return list
end

function M.catalog(kind)
    if kind == 'skins' then
        if #skinCatalog == 0 then skinCatalog = buildCatalog(SKINS_PATH, 'skinName') end
        return skinCatalog
    elseif kind == 'mounts' then
        if #mountCatalog == 0 then mountCatalog = buildCatalog(MOUNTS_PATH, 'skinName') end
        return mountCatalog
    elseif kind == 'titles' then
        if #titleCatalog == 0 then titleCatalog = buildCatalog(TITLES_PATH, 'Title') end
        return titleCatalog
    end
    return {}
end

local function applyCosmetics(path, originals, opts)
    local dt = loadTable(path)
    if not dt then return nil, 'data table is not loaded yet' end
    local names = rowNames(dt)
    local changed = 0
    local findCache = {}
    local catalog = {}
    for _, name in ipairs(names) do
        local row = getRow(dt, name)
        if row then
            local saved = originals[name] or {}
            originals[name] = saved
            catalog[#catalog + 1] = catalogName(row, name)
            for prefix, target in pairs(opts.bools or {}) do
                local propName = findProp(row, prefix, findCache)
                if propName then
                    local original = readProp(row, propName)
                    if saved[prefix] == nil and type(original) == 'boolean' then saved[prefix] = original end
                    local current = readProp(row, propName)
                    if type(current) == 'boolean' and current ~= target then
                        if writeBool(row, propName, target) then changed = changed + 1 end
                    end
                end
            end
            for prefix, target in pairs(opts.numbers or {}) do
                local propName = findProp(row, prefix, findCache)
                if propName then
                    local original = readProp(row, propName)
                    if saved[prefix] == nil and type(original) == 'number' then saved[prefix] = original end
                    local current = readProp(row, propName)
                    if type(current) == 'number' and current ~= target then
                        if writeNumber(row, propName, target) then changed = changed + 1 end
                    end
                end
            end
            local challengeProp = findProp(row, 'requiredChallenge', findCache)
            if challengeProp then
                local okRaw, raw = pcall(function() return row[challengeProp] end)
                if okRaw and raw ~= nil then
                    if saved.requiredChallenge == nil then saved.requiredChallenge = raw end
                    local text = U.text(raw)
                    if text ~= '' and text ~= 'None' then
                        local okSet = pcall(function() row[challengeProp] = FName('None') end)
                        if not okSet then pcall(function() row[challengeProp] = 'None' end) end
                        local check = readProp(row, challengeProp)
                        if U.text(check) == 'None' then changed = changed + 1 end
                    end
                end
            end
        end
    end
    return #names, changed, catalog
end

local function applySkins()
    local count, changed, catalog = applyCosmetics(SKINS_PATH, skinOriginals, {
        bools = {
            isEnabled = true,
            canBeBought = true,
            canBeBoughtWithGold = true,
            isRevealedInShopWhenLocked = true,
        },
        numbers = { goldPrice = 0 },
    })
    if not count then lastError = 'Character skin data table is not loaded yet.'; return false end
    skinCount = count
    skinCatalog = catalog or {}
    skinsApplied = true
    lastError = nil
    logOnce('skins-on', 'character skins unlocked (' .. tostring(count) .. ' rows, ' .. tostring(changed or 0) .. ' edits)')
    return true
end

local function applyMounts()
    local count, changed, catalog = applyCosmetics(MOUNTS_PATH, mountOriginals, {
        bools = { canBeBoughtWithGold = true },
        numbers = { goldPrice = 0 },
    })
    if not count then lastError = 'Mount skin data table is not loaded yet.'; return false end
    mountCount = count
    mountCatalog = catalog or {}
    mountsApplied = true
    lastError = nil
    logOnce('mounts-on', 'mount skins unlocked (' .. tostring(count) .. ' rows, ' .. tostring(changed or 0) .. ' edits)')
    return true
end

local function restoreCosmetic(path, originals, applied, label)
    local dt = loadTable(path)
    if dt and applied then
        local restored = restoreTable(dt, originals)
        log(label .. ' restored (' .. tostring(restored) .. ' fields)')
    end
end

function M.setUnlockSkins(on)
    local want = on == true
    unlockSkins = want
    if not want then
        restoreCosmetic(SKINS_PATH, skinOriginals, skinsApplied, 'character skins')
        skinOriginals = {}
        skinsApplied = false
        log('Unlock Character Skins: OFF.')
        return true, 'Unlock Character Skins: OFF.'
    end
    if applySkins() then
        return true, 'Unlock Character Skins: ON (' .. tostring(skinCount) .. ' skins free in the customization screen).'
    end
    return true, 'Unlock Character Skins: ON (waiting for skin data...).'
end

function M.setUnlockMounts(on)
    local want = on == true
    unlockMounts = want
    if not want then
        restoreCosmetic(MOUNTS_PATH, mountOriginals, mountsApplied, 'mount skins')
        mountOriginals = {}
        mountsApplied = false
        log('Unlock Mount Skins: OFF.')
        return true, 'Unlock Mount Skins: OFF.'
    end
    if applyMounts() then
        return true, 'Unlock Mount Skins: ON (' .. tostring(mountCount) .. ' mount skins free in the customization screen).'
    end
    return true, 'Unlock Mount Skins: ON (waiting for mount skin data...).'
end

function M.toggleUnlockSkins() return M.setUnlockSkins(not unlockSkins) end
function M.toggleUnlockMounts() return M.setUnlockMounts(not unlockMounts) end

function M.available()
    return type(StaticFindObject) == 'function'
end


function M.state()
    return {
        available = M.available(),
        freeTitles = freeTitles,
        unrestrictedJokers = unrestrictedJokers,
        unlockSkins = unlockSkins,
        unlockMounts = unlockMounts,
        titlesApplied = titlesApplied,
        jokersApplied = jokersApplied,
        skinsApplied = skinsApplied,
        mountsApplied = mountsApplied,
        titleRows = titleCount,
        jokerRows = jokerCount,
        skinRows = skinCount,
        mountRows = mountCount,
        skinNames = M.catalog('skins'),
        mountNames = M.catalog('mounts'),
        titleNames = M.catalog('titles'),
        reason = lastError and tostring(lastError) or '',
    }
end

function M.setFreeTitles(on)
    local want = on == true
    freeTitles = want
    if not want then
        restoreTitles()
        log('Free Titles: OFF.')
        return true, 'Free Titles: OFF.'
    end
    if applyTitles() then
        return true, 'Free Titles: ON (title prices set to 0 and no purchase lock visible).'
    end
    return true, 'Free Titles: ON (waiting for title data...).'
end

function M.setUnrestrictedJokers(on)
    local want = on == true
    unrestrictedJokers = want
    if not want then
        restoreJokers()
        log('Unrestricted Jokers: OFF.')
        return true, 'Unrestricted Jokers: OFF.'
    end
    if applyJokers() then
        return true, 'Unrestricted Jokers: ON (shop and Gamba restrictions opened).'
    end
    return true, 'Unrestricted Jokers: ON (waiting for Joker data...).'
end

function M.toggleFreeTitles()
    return M.setFreeTitles(not freeTitles)
end

function M.toggleUnrestrictedJokers()
    return M.setUnrestrictedJokers(not unrestrictedJokers)
end

function M.resetAll()
    freeTitles = false
    unrestrictedJokers = false
    unlockSkins = false
    unlockMounts = false
    restoreTitles()
    restoreJokers()
    restoreCosmetic(SKINS_PATH, skinOriginals, skinsApplied, 'character skins')
    restoreCosmetic(MOUNTS_PATH, mountOriginals, mountsApplied, 'mount skins')
    skinOriginals, mountOriginals = {}, {}
    skinsApplied, mountsApplied = false, false
    lastError = nil
    return true, 'Title, Joker and cosmetic tweaks: OFF.'
end

function M.tick()
    if not freeTitles and not unrestrictedJokers and not unlockSkins and not unlockMounts then return end
    local now = os.clock()
    if now - lastApplyTry < 1.0 then return end
    lastApplyTry = now
    local ok, err = pcall(function()
        if freeTitles and not titlesApplied then applyTitles() end
        if unrestrictedJokers and not jokersApplied then applyJokers() end
        if unlockSkins and not skinsApplied then applySkins() end
        if unlockMounts and not mountsApplied then applyMounts() end
    end)
    if not ok then lastError = tostring(err) end
end

function M.exportSettings()
    return {
        freeTitles = freeTitles,
        unrestrictedJokers = unrestrictedJokers,
        unlockSkins = unlockSkins,
        unlockMounts = unlockMounts,
    }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    local function truthy(value)
        return value == true or value == 1 or value == '1' or value == 'true'
    end
    if data.freeTitles ~= nil then freeTitles = truthy(data.freeTitles) end
    if data.unrestrictedJokers ~= nil then unrestrictedJokers = truthy(data.unrestrictedJokers) end
    if data.unlockSkins ~= nil then unlockSkins = truthy(data.unlockSkins) end
    if data.unlockMounts ~= nil then unlockMounts = truthy(data.unlockMounts) end
    if freeTitles and not titlesApplied then pcall(applyTitles) end
    if unrestrictedJokers and not jokersApplied then pcall(applyJokers) end
    if unlockSkins and not skinsApplied then pcall(applySkins) end
    if unlockMounts and not mountsApplied then pcall(applyMounts) end
    return true
end

return M
