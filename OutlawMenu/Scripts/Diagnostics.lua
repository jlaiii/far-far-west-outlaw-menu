-- Outlaw Menu - runtime diagnostics, tick timings and crash breadcrumbs.
-- Tracks FPS/frame time, per-module tick latency and errors, memory and recent
-- errors, and writes a compact snapshot (diagnostics-last.txt) every few
-- seconds. At startup main.lua rotates the previous snapshot to
-- diagnostics-prev.txt and includes its tail in CRASH: logs when UE4SS left a
-- new crash dump. Debug & Issue Capture includes diagnostics.txt; nothing is
-- uploaded automatically.
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local scriptDir = (debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'))
scriptDir = scriptDir:match('^(.*)/') or '.'
local pluginDir = scriptDir .. '/..'
local snapshotPath = pluginDir .. '/diagnostics-last.txt'

local startedWall = os.time()
local startedClock = os.clock()
local writeInterval = 10.0
local lastWriteAt = 0
local lastWriteOk = true
local lastReason = ''
local installed = false
local wrappedCount = 0
local modulesRef = nil
local slowMs = 50
local hitchMs = 50

local stats = {}
local recentErrors = {}
local errorCount = 0

local frame = {
    last = nil,
    windowStart = os.clock(),
    frames = 0,
    windowMs = 0,
    fps = 0,
    avgMs = 0,
    maxMs = 0,
    totalFrames = 0,
    hitches = 0,
    recentHitches = {},
}

local MODULE_NAMES = {
    'Cheats', 'PlayerProgress', 'Jokers', 'Aimbot', 'World', 'Teleport',
    'CheatMenu', 'SelfRevive', 'DropLoop', 'Players', 'NoFriendlyFire',
    'ExplodingHat', 'Jetpack', 'Speedometer', 'AutoBhop', 'AimFov',
    'AutoGrab', 'MoreEnemies', 'MorePlayers', 'DataTweaks', 'WeaponShop',
    'DebugReport',
}

local function log(message)
    U.log('[Diagnostics] ' .. tostring(message))
end

local function nowText()
    local ok, value = pcall(os.date, '%Y-%m-%d %H:%M:%S')
    return ok and tostring(value) or tostring(os.time())
end

local function writeFile(path, content)
    if type(io) ~= 'table' or type(io.open) ~= 'function' then return false end
    local ok, handle = pcall(io.open, path, 'w')
    if not ok or not handle then return false end
    local wrote = true
    pcall(function()
        handle:write(content or '')
        handle:close()
    end)
    return wrote
end

local function ensureStat(name)
    local item = stats[name]
    if not item then
        item = {
            count = 0, errors = 0, totalMs = 0, maxMs = 0, lastMs = 0,
            slow = 0, lastError = nil,
        }
        stats[name] = item
    end
    return item
end

function M.available()
    return type(io) == 'table' and type(io.open) == 'function'
end

function M.noteError(source, err)
    errorCount = errorCount + 1
    recentErrors[#recentErrors + 1] = nowText() .. ' [' .. tostring(source or '?') .. '] '
        .. tostring(err or '?')
    while #recentErrors > 20 do table.remove(recentErrors, 1) end
end

function M.noteTick(name, seconds, ok, err)
    local item = ensureStat(tostring(name or '?'))
    local ms = (tonumber(seconds) or 0) * 1000
    item.count = item.count + 1
    item.totalMs = item.totalMs + ms
    item.lastMs = ms
    if ms > item.maxMs then item.maxMs = ms end
    if ms >= slowMs then item.slow = item.slow + 1 end
    if ok == false then
        item.errors = item.errors + 1
        item.lastError = tostring(err or 'error')
        M.noteError(name, err)
    end
end

function M.noteFrame()
    local now = os.clock()
    if frame.last then
        local dt = now - frame.last
        if dt > 0 and dt < 2.0 then
            local ms = dt * 1000
            frame.totalFrames = frame.totalFrames + 1
            frame.frames = frame.frames + 1
            frame.windowMs = frame.windowMs + ms
            if ms > frame.maxMs then frame.maxMs = ms end
            if ms >= hitchMs then
                frame.hitches = frame.hitches + 1
                local list = frame.recentHitches
                list[#list + 1] = string.format('%.0fms@%.1fs', ms, now - startedClock)
                if #list > 8 then table.remove(list, 1) end
            end
        end
    end
    frame.last = now
    local elapsed = now - frame.windowStart
    if elapsed >= 1.0 then
        frame.fps = frame.frames / elapsed
        frame.avgMs = frame.frames > 0 and (frame.windowMs / frame.frames) or 0
        frame.frames = 0
        frame.windowMs = 0
        frame.windowStart = now
    end
end

local function wrapFunction(module, label, field)
    if type(module) ~= 'table' then return false end
    local original = module[field]
    if type(original) ~= 'function' then return false end
    local marker = '__diag_' .. tostring(field)
    if module[marker] then return false end
    module[marker] = original
    local fullName = label .. '.' .. field
    module[field] = function(...)
        local t0 = os.clock()
        local ok, a, b, c = pcall(original, ...)
        M.noteTick(fullName, os.clock() - t0, ok, (not ok) and a or nil)
        if not ok then error(a, 0) end
        return a, b, c
    end
    return true
end

function M.install(modules)
    if installed then return end
    installed = true
    modulesRef = modules
    local wrapped = {}
    for name, module in pairs(type(modules) == 'table' and modules or {}) do
        if name ~= 'Diagnostics' and type(module) == 'table' then
            if wrapFunction(module, name, 'tick') then wrapped[#wrapped + 1] = name .. '.tick' end
        end
    end
    -- Per-frame / fast-loop functions outside the module.tick convention.
    local extra = {
        AutoBhop = { 'update' },
        Cheats = { 'fastTick' },
        Noclip = { 'updateBoost', 'updateCombat' },
        Jetpack = { 'update' },
        Players = { 'attachTick' },
    }
    for name, fields in pairs(extra) do
        local module = type(modules) == 'table' and modules[name] or nil
        if type(module) == 'table' then
            for _, field in ipairs(fields) do
                if wrapFunction(module, name, field) then wrapped[#wrapped + 1] = name .. '.' .. field end
            end
        end
    end
    table.sort(wrapped)
    wrappedCount = #wrapped
    log('installed: tracking ' .. tostring(wrappedCount) .. ' module tick(s); crash snapshot -> diagnostics-last.txt')
end

local function formatStateLines(lines, state)
    if type(state) ~= 'table' then return end
    local keys = {}
    for key in pairs(state) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do
        local value = state[key]
        local kind = type(value)
        if kind == 'boolean' or kind == 'number' or kind == 'string' then
            local text = tostring(value)
            if #text > 240 then text = text:sub(1, 240) .. '...' end
            lines[#lines + 1] = '  ' .. tostring(key) .. '=' .. text
        elseif kind == 'table' then
            local parts = {}
            for k2, v2 in pairs(value) do
                local k2kind = type(v2)
                if k2kind == 'boolean' or k2kind == 'number' or k2kind == 'string' then
                    parts[#parts + 1] = tostring(k2) .. '=' .. tostring(v2)
                end
            end
            table.sort(parts)
            local text = table.concat(parts, ',')
            if #text > 240 then text = text:sub(1, 240) .. '...' end
            lines[#lines + 1] = '  ' .. tostring(key) .. '{' .. text .. '}'
        end
    end
end

function M.text()
    local lines = {}
    local uptime = math.max(0, os.clock() - startedClock)
    lines[#lines + 1] = 'OUTLAW MENU DIAGNOSTICS'
    lines[#lines + 1] = 'Generated: ' .. nowText()
    lines[#lines + 1] = 'Uptime: ' .. string.format('%.1f s', uptime)
    lines[#lines + 1] = 'Session started: ' .. tostring(startedWall)
    lines[#lines + 1] = string.format('FPS (1 s window): %.1f', tonumber(frame.fps) or 0)
    lines[#lines + 1] = string.format('Frame time: avg %.2f ms, max %.2f ms, frames %d',
        tonumber(frame.avgMs) or 0, tonumber(frame.maxMs) or 0, tonumber(frame.totalFrames) or 0)
    lines[#lines + 1] = string.format('Frame hitches (>=%d ms): %d%s',
        hitchMs, frame.hitches,
        #frame.recentHitches > 0 and (' [' .. table.concat(frame.recentHitches, ', ') .. ']') or '')
    local memOk, memKb = pcall(collectgarbage, 'count')
    if memOk and type(memKb) == 'number' then
        lines[#lines + 1] = string.format('Lua memory: %.1f KB', memKb)
    end
    local slowTotal = 0
    for _, item in pairs(stats) do slowTotal = slowTotal + (item.slow or 0) end
    lines[#lines + 1] = 'Errors since start: ' .. tostring(errorCount)
    lines[#lines + 1] = string.format('Slow module ticks (>=%d ms): %d', slowMs, slowTotal)
    lines[#lines + 1] = 'Tracked tick functions: ' .. tostring(wrappedCount)
    lines[#lines + 1] = 'Snapshot file: ' .. snapshotPath

    local state = modulesRef and modulesRef.Noclip
    if state ~= nil and type(state.state) == 'function' then
        local ok, st = pcall(state.state)
        if ok and type(st) == 'table' then
            local pawn = st.pawn
            if not U.valid(pawn) and U.valid(st.controller) then pawn = U.field(st.controller, 'Pawn') end
            local pawnName = U.valid(pawn) and U.text(pawn:GetFullName()) or 'nil'
            local worldName = ''
            if U.valid(pawn) then
                local okW, world = pcall(function() return pawn:GetWorld() end)
                if okW and U.valid(world) then worldName = U.text(world:GetFullName()) end
            end
            lines[#lines + 1] = 'Pawn: ' .. pawnName
            lines[#lines + 1] = 'World: ' .. worldName
        end
    end

    lines[#lines + 1] = ''
    lines[#lines + 1] = 'MODULE TICK STATS (name count errors avgMs maxMs lastMs slow lastError)'
    local names = {}
    for name in pairs(stats) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        local sa, sb = stats[a], stats[b]
        if sa.totalMs ~= sb.totalMs then return sa.totalMs > sb.totalMs end
        return a < b
    end)
    if #names == 0 then
        lines[#lines + 1] = '  (no ticks recorded yet)'
    else
        for _, name in ipairs(names) do
            local item = stats[name]
            local avg = item.count > 0 and (item.totalMs / item.count) or 0
            lines[#lines + 1] = string.format('  %-24s count=%d err=%d avg=%.3f max=%.2f last=%.2f slow=%d%s',
                name, item.count, item.errors, avg, item.maxMs, item.lastMs, item.slow,
                item.lastError and (' lastError=' .. tostring(item.lastError)) or '')
        end
    end

    lines[#lines + 1] = ''
    lines[#lines + 1] = 'RECENT ERRORS (' .. tostring(#recentErrors) .. ')'
    if #recentErrors == 0 then
        lines[#lines + 1] = '  (none)'
    else
        for _, line in ipairs(recentErrors) do lines[#lines + 1] = '  ' .. line end
    end

    lines[#lines + 1] = ''
    lines[#lines + 1] = 'MODULE STATES'
    if modulesRef ~= nil then
        for _, name in ipairs(MODULE_NAMES) do
            local module = modulesRef[name]
            if module ~= nil and type(module.state) == 'function' then
                local ok, st = pcall(module.state)
                lines[#lines + 1] = '[' .. name .. ']'
                if ok and type(st) == 'table' then
                    formatStateLines(lines, st)
                else
                    lines[#lines + 1] = '  state error: ' .. tostring(st)
                end
            end
        end
    end
    return table.concat(lines, '\n') .. '\n'
end

function M.writeNow()
    if not M.available() then
        lastWriteOk = false
        lastReason = 'io.open unavailable'
        return false
    end
    local ok, content = pcall(M.text)
    if not ok then
        lastWriteOk = false
        lastReason = 'build failed: ' .. tostring(content)
        return false
    end
    local okW = writeFile(snapshotPath, content)
    lastWriteOk = okW
    lastReason = okW and '' or 'snapshot not writable'
    return okW
end

function M.tick()
    local now = os.clock()
    if now - lastWriteAt < writeInterval then return end
    lastWriteAt = now
    M.writeNow()
end

function M.state()
    local slowTotal = 0
    for _, item in pairs(stats) do slowTotal = slowTotal + (item.slow or 0) end
    local memOk, memKb = pcall(collectgarbage, 'count')
    return {
        available = M.available(),
        installed = installed,
        fps = math.floor((tonumber(frame.fps) or 0) * 10 + 0.5) / 10,
        avgFrameMs = math.floor((tonumber(frame.avgMs) or 0) * 100 + 0.5) / 100,
        maxFrameMs = math.floor((tonumber(frame.maxMs) or 0) * 100 + 0.5) / 100,
        frames = tonumber(frame.totalFrames) or 0,
        uptimeSeconds = math.floor(os.clock() - startedClock),
        errors = errorCount,
        recentErrorCount = #recentErrors,
        slowTicks = slowTotal,
        trackedTicks = wrappedCount,
        memoryKB = memOk and type(memKb) == 'number' and math.floor(memKb) or 0,
        lastWriteOk = lastWriteOk,
        snapshot = snapshotPath,
        reason = lastReason ~= '' and tostring(lastReason) or '',
    }
end

function M.reset()
    stats = {}
    recentErrors = {}
    errorCount = 0
    frame.frames = 0
    frame.windowMs = 0
    frame.windowStart = os.clock()
    frame.fps = 0
    frame.avgMs = 0
    frame.maxMs = 0
    frame.totalFrames = 0
    frame.hitches = 0
    frame.recentHitches = {}
    lastWriteAt = 0
    return true, 'Diagnostics counters reset.'
end

function M.path()
    return snapshotPath
end

return M
