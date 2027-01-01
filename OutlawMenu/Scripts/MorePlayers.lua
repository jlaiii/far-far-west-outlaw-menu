-- Outlaw Menu - More Players (lobby cap).
-- Own Lua implementation inspired by Nexus mod 63 "More Players Mod" (Ettokun).
-- The original mod is a native proxy DLL + pak that also patches mission
-- objectives and 5+ scaling; this module exposes the safe Lua part we can
-- verify on 0.4.0.2: raising BP_Manager_Multiplayer_C.MaxPlayers (4 / 6 / 8)
-- before a lobby is created. If the original companion is installed, it is
-- detected and reported so the two do not surprise each other.
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local CAPS = { 4, 6, 8 }
local capIndex = 1
local appliedCap = nil
local originalCap = nil
local managerRef = nil
local lastError = nil
local companion = nil
local lastTick = 0
local lastLog = ''

local function log(message)
    U.log('[MorePlayers] ' .. tostring(message))
end

local function fileExists(path)
    if type(io) ~= 'table' or type(io.open) ~= 'function' then return false end
    local ok, handle = pcall(io.open, path, 'r')
    if ok and handle then pcall(function() handle:close() end); return true end
    return false
end

local function detectCompanion()
    if companion ~= nil then return companion end
    local scriptDir = (debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'))
    scriptDir = scriptDir:match('^(.*)/') or '.'
    local pluginDir = scriptDir .. '/..'
    local win64 = pluginDir .. '/../../..'
    local dll = fileExists(win64 .. '/uiautomationcore.dll')
    local pak = fileExists(pluginDir .. '/../../../../../Content/Paks/~mods/ZZZ_FFWMorePlayers_P.pak')
    companion = { dll = dll, pak = pak, present = dll and pak }
    return companion
end

local function findManager()
    if U.valid(managerRef) then return managerRef end
    local okList, list = pcall(function() return FindAllOf('BP_Manager_Multiplayer_C') or {} end)
    if okList then
        for _, candidate in ipairs(list) do
            if U.valid(candidate) then managerRef = candidate; return candidate end
        end
    end
    local okFirst, first = pcall(function() return FindFirstOf('BP_Manager_Multiplayer_C') end)
    if okFirst and U.valid(first) then managerRef = first; return first end
    return nil
end

local function readCap(manager)
    local ok, value = pcall(function() return manager.MaxPlayers end)
    if ok and type(value) == 'number' then return value end
    return nil
end

local function writeCap(manager, value)
    local ok, err = pcall(function() manager.MaxPlayers = value end)
    if not ok then return false, tostring(err) end
    local check = readCap(manager)
    if check ~= value then return false, 'MaxPlayers did not accept ' .. tostring(value) end
    return true
end

local function applyCap()
    local cap = CAPS[capIndex] or 4
    if cap <= 4 then
        if appliedCap and appliedCap > 4 then
            local manager = findManager()
            if U.valid(manager) then
                local restore = originalCap or 4
                if readCap(manager) ~= restore then pcall(writeCap, manager, restore) end
            end
        end
        appliedCap = nil
        originalCap = nil
        lastError = nil
        return true
    end
    local manager = findManager()
    if not manager then
        lastError = 'Lobby manager is not ready yet.'
        return false
    end
    if originalCap == nil then
        local cur = readCap(manager)
        if cur ~= nil and cur > 4 then originalCap = cur else originalCap = 4 end
    end
    local current = readCap(manager)
    if current ~= cap then
        local ok, err = writeCap(manager, cap)
        if not ok then
            lastError = tostring(err)
            return false
        end
    end
    if appliedCap ~= cap then
        appliedCap = cap
        log('lobby cap MaxPlayers=' .. tostring(cap)
            .. (companion and companion.present and ' (More Players companion detected)' or ''))
    end
    lastError = nil
    return true
end

function M.available()
    return type(FindAllOf) == 'function'
end

function M.state()
    local comp = detectCompanion()
    local manager = findManager()
    local current = manager and readCap(manager) or nil
    local cap = CAPS[capIndex] or 4
    return {
        available = M.available(),
        cap = cap,
        applied = appliedCap ~= nil and appliedCap > 4,
        currentCap = current,
        companionDetected = comp.present == true,
        reason = lastError and tostring(lastError) or '',
    }
end

function M.setCap(value)
    local wanted = tonumber(value)
    if not wanted then return false, 'Invalid lobby cap.' end
    local index = nil
    for i, cap in ipairs(CAPS) do
        if cap == wanted then index = i; break end
    end
    if not index then return false, 'Lobby cap must be 4, 6 or 8.' end
    capIndex = index
    local ok = applyCap()
    if not ok then return false, lastError or 'Could not change lobby cap.' end
    if wanted <= 4 then
        log('lobby cap OFF (vanilla 4)')
        return true, 'More Players: OFF (lobby cap 4).'
    end
    return true, string.format('More Players: lobby cap set to %d%s. Create the lobby after changing this.', wanted,
        detectCompanion().present and ' (companion detected)' or '')
end

function M.cycle()
    capIndex = capIndex + 1
    if capIndex > #CAPS then capIndex = 1 end
    return M.setCap(CAPS[capIndex])
end

function M.toggle()
    if (CAPS[capIndex] or 4) > 4 then return M.setCap(4) end
    return M.setCap(8)
end

function M.resetAll()
    capIndex = 1
    appliedCap = nil
    local manager = findManager()
    if U.valid(manager) and originalCap and readCap(manager) ~= originalCap then
        pcall(writeCap, manager, originalCap)
    end
    originalCap = nil
    lastError = nil
    return true, 'More Players: OFF (lobby cap 4).'
end

function M.tick()
    local cap = CAPS[capIndex] or 4
    if cap <= 4 then return end
    local now = os.clock()
    if now - lastTick < 1.0 then return end
    lastTick = now
    local ok = pcall(applyCap)
    if not ok then lastError = 'Lobby cap update failed.' end
end

function M.exportSettings()
    return { cap = CAPS[capIndex] or 4 }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    if data.cap ~= nil then
        local cap = tonumber(data.cap) or 4
        for i, value in ipairs(CAPS) do
            if value == cap then capIndex = i; break end
        end
    end
    return true
end

return M
