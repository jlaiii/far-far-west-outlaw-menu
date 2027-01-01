-- Outlaw Menu - in-game debug capture.
-- Collects the current outlaws logs, config, crash metadata and module states
-- into a ready-to-share folder/zip under OutlawMenu/debug-reports. No network
-- access; nothing leaves the PC unless the user shares the generated zip.
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local lastReportPath = nil
local lastReportFolder = nil
local lastError = nil
local busy = false

local MODULE_NAMES = {
    'Cheats', 'PlayerProgress', 'Jokers', 'Aimbot', 'World', 'Teleport',
    'CheatMenu', 'SelfRevive', 'DropLoop', 'Players', 'NoFriendlyFire',
    'ExplodingHat', 'Jetpack', 'Speedometer', 'AutoBhop', 'AimFov',
    'AutoGrab', 'MoreEnemies', 'MorePlayers', 'DataTweaks', 'WeaponShop',
    'Diagnostics',
}

local function log(message)
    U.log('[DebugReport] ' .. tostring(message))
end

local function trim(value)
    return (tostring(value or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function exists(path)
    if type(io) ~= 'table' or type(io.open) ~= 'function' then return false end
    local ok, handle = pcall(io.open, path, 'r')
    if ok and handle then pcall(function() handle:close() end); return true end
    return false
end

local function dirExists(path)
    if type(io) ~= 'table' or type(io.popen) ~= 'function' then return false end
    local winPath = tostring(path):gsub('/', '\\')
    local ok, pipe = pcall(io.popen, 'if exist "' .. winPath .. '\\" (echo YES)')
    if not ok or not pipe then return false end
    local output = pipe:read('*l') or ''
    pcall(function() pipe:close() end)
    return trim(output) == 'YES'
end

local function readFile(path)
    local ok, handle = pcall(io.open, path, 'r')
    if not ok or not handle then return nil end
    local content = handle:read('*a')
    handle:close()
    return content
end

local function writeFile(path, content)
    local ok, handle = pcall(io.open, path, 'w')
    if not ok or not handle then return false end
    pcall(function() handle:write(content or ''); handle:close() end)
    return true
end

local function copyFile(src, dst)
    if not exists(src) then return false end
    local content = readFile(src)
    if content == nil then return false end
    return writeFile(dst, content)
end

local function quotePS(value)
    return "'" .. tostring(value):gsub("'", "''") .. "'"
end

local function serialize(value, indent, seen, depth)
    indent = indent or ''
    seen = seen or {}
    depth = depth or 0
    local kind = type(value)
    if kind == 'number' or kind == 'boolean' then return tostring(value) end
    if kind == 'string' then
        if #value > 4000 then value = value:sub(1, 4000) .. '...' end
        return string.format('%q', value)
    end
    if value == nil then return 'nil' end
    if kind ~= 'table' then return '<' .. kind .. '>' end
    if seen[value] or depth > 4 then return '<table>' end
    seen[value] = true
    local parts = {}
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do
        local item = value[key]
        if type(item) ~= 'function' and type(item) ~= 'userdata' and type(item) ~= 'thread' then
            local keyText = tostring(key)
            if #keyText <= 80 then
                local nextIndent = indent .. '  '
                local serialized = serialize(item, nextIndent, seen, depth + 1)
                if #serialized < 3000 or type(item) ~= 'table' then
                    parts[#parts + 1] = nextIndent .. keyText .. ' = ' .. serialized
                else
                    parts[#parts + 1] = nextIndent .. keyText .. ' = <large table>'
                end
            end
        end
    end
    seen[value] = nil
    if #parts == 0 then return '{}' end
    return '{\n' .. table.concat(parts, ',\n') .. '\n' .. indent .. '}'
end

local function moduleStates(modules)
    local lines = {}
    if type(modules) ~= 'table' then return lines end
    for _, name in ipairs(MODULE_NAMES) do
        local module = modules[name]
        if module ~= nil and type(module.state) == 'function' then
            local ok, state = pcall(module.state)
            if ok and type(state) == 'table' then
                lines[#lines + 1] = '[' .. name .. ']'
                lines[#lines + 1] = serialize(state)
            else
                lines[#lines + 1] = '[' .. name .. '] state error: ' .. tostring(state)
            end
        end
    end
    return lines
end

function M.available()
    return type(io) == 'table' and type(io.open) == 'function'
end

function M.state()
    return {
        available = M.available(),
        lastPath = lastReportPath,
        lastFolder = lastReportFolder,
        reason = lastError and tostring(lastError) or '',
    }
end

function M.capture(opts)
    if not M.available() then
        return false, 'Debug capture is not available on this game build.'
    end
    if busy then return false, 'A debug report is already being captured.' end
    busy = true
    opts = type(opts) == 'table' and opts or {}
    local scriptDir = (debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'))
    scriptDir = scriptDir:match('^(.*)/') or '.'
    local pluginDir = scriptDir .. '/..'
    local ue4ssDir = pluginDir .. '/../..'
    local win64Dir = pluginDir .. '/../../..'
    local reportRoot = pluginDir .. '/debug-reports'
    local stamp = os.date('%Y%m%d-%H%M%S')
    local folder = reportRoot .. '/OutlawMenu-Debug-' .. stamp
    local zipPath = reportRoot .. '/OutlawMenu-Debug-' .. stamp .. '.zip'

    local ok, innerOk, innerMessage = pcall(function()
        -- Create the report folder through PowerShell so nested paths work even
        -- when the mod folder is inside Program Files.
        -- create root first with cmd mkdir (handles spaces if quoted)
        local escapedRoot = reportRoot:gsub('"', '')
        local escapedFolder = folder:gsub('"', '')
        pcall(os.execute, 'if not exist "' .. escapedRoot:gsub('/', '\\') .. '" mkdir "' .. escapedRoot:gsub('/', '\\') .. '"')
        pcall(os.execute, 'if not exist "' .. escapedFolder:gsub('/', '\\') .. '" mkdir "' .. escapedFolder:gsub('/', '\\') .. '"')
        if not dirExists(folder) then
            -- Fallback: PowerShell New-Item
            local cmd = 'powershell -NoProfile -ExecutionPolicy Bypass -Command "New-Item -ItemType Directory -Force -Path ' .. quotePS(folder) .. ' | Out-Null"'
            local pipe = io.popen(cmd)
            if pipe then pcall(function() pipe:close() end) end
        end
        if not dirExists(folder) then
            error('could not create report folder: ' .. tostring(folder))
        end

        local lines = {}
        lines[#lines + 1] = 'OUTLAW MENU DEBUG REPORT'
        lines[#lines + 1] = 'Generated: ' .. tostring(os.date('%Y-%m-%d %H:%M:%S'))
        lines[#lines + 1] = 'Mod version: ' .. tostring(opts.version or '?')
        lines[#lines + 1] = 'Game: Far Far West 0.4.0.2 (CL 5353, UE 5.8.4)'
        lines[#lines + 1] = 'Report folder: ' .. folder
        lines[#lines + 1] = 'Computer: ' .. tostring(os.getenv('COMPUTERNAME') or '?')
        lines[#lines + 1] = 'User: ' .. tostring(os.getenv('USERNAME') or '?')
        lines[#lines + 1] = ''

        -- Copy the main log files under simple names.
        local copied = {}
        local function copyNamed(src, name)
            if copyFile(src, folder .. '/' .. name) then copied[#copied + 1] = name end
        end
        copyNamed(opts.journalPath or (pluginDir .. '/actions.log'), 'actions.log')
        copyNamed(opts.previousJournalPath or (pluginDir .. '/actions-prev.log'), 'actions-prev.log')
        copyNamed(opts.lastCrashFile or (pluginDir .. '/last-crash.txt'), 'last-crash.txt')
        copyNamed(opts.configPath or (pluginDir .. '/config.txt'), 'config.txt')
        local tempDir = tostring(os.getenv('TEMP') or '')
        if tempDir ~= '' then
            copyNamed(tempDir .. '/OutlawMenu-Install.log', 'OutlawMenu-Install.log')
        end
        -- UE4SS log and previous crash dump inventory.
        local ue4ssLog = ue4ssDir .. '/UE4SS.log'
        if exists(ue4ssLog) then
            local content = readFile(ue4ssLog) or ''
            -- Keep the tail if the log is very large.
            if #content > 400000 then content = content:sub(-400000) end
            writeFile(folder .. '/UE4SS.log', content)
            copied[#copied + 1] = 'UE4SS.log'
        end
        local dumpLines = {}
        local dumpList = io.popen and io.popen('dir /b /o-d "' .. ue4ssDir:gsub('/', '\\') .. '\\crash_*.dmp" 2>nul')
        if dumpList then
            for line in dumpList:lines() do
                local name = trim(line)
                if name ~= '' then dumpLines[#dumpLines + 1] = name end
            end
            pcall(function() dumpList:close() end)
        end
        local dumpText = { 'Crash dumps in ue4ss folder: ' .. tostring(#dumpLines) }
        for _, name in ipairs(dumpLines) do dumpText[#dumpText + 1] = name end
        dumpText[#dumpText + 1] = 'Crash dump files are not copied into this report (they can be large); include the newest .dmp separately if support asks.'
        writeFile(folder .. '/crash-dumps.txt', table.concat(dumpText, '\n') .. '\n')
        -- Live diagnostics snapshot + the previous session's crash breadcrumb.
        local diagModule = opts.modules and opts.modules.Diagnostics
        if diagModule ~= nil and type(diagModule.text) == 'function' then
            local okDiag, diagText = pcall(diagModule.text)
            if okDiag and type(diagText) == 'string' then
                if writeFile(folder .. '/diagnostics.txt', diagText) then
                    copied[#copied + 1] = 'diagnostics.txt'
                end
            end
        end
        copyNamed(pluginDir .. '/diagnostics-prev.txt', 'diagnostics-prev.txt')

        lines[#lines + 1] = 'Captured files: ' .. table.concat(copied, ', ')
        lines[#lines + 1] = 'Installed scripts:'
        local list = io.popen and io.popen('dir /b "' .. (pluginDir .. '/Scripts'):gsub('/', '\\') .. '\\*.lua" 2>nul')
        if list then
            for line in list:lines() do
                local name = trim(line)
                if name ~= '' then lines[#lines + 1] = '  ' .. name end
            end
            pcall(function() list:close() end)
        end
        lines[#lines + 1] = ''
        lines[#lines + 1] = 'MODULE STATES'
        local states = moduleStates(opts.modules)
        for _, line in ipairs(states) do lines[#lines + 1] = line end
        lines[#lines + 1] = ''
        lines[#lines + 1] = 'HOW TO SHARE'
        lines[#lines + 1] = 'Send the ZIP file created next to this folder (or this folder) to the Outlaw Menu developer.'
        writeFile(folder .. '/report.txt', table.concat(lines, '\n') .. '\n')

        -- Markdown summary for quick reading.
        local summary = {
            '# Outlaw Menu Debug Report',
            '',
            '- Version: ' .. tostring(opts.version or '?'),
            '- Time: ' .. tostring(os.date('%Y-%m-%d %H:%M:%S')),
            '- Files: ' .. table.concat(copied, ', '),
            '- Crash dumps found: ' .. tostring(#dumpLines),
            '',
            'See `report.txt` for module states and `UE4SS.log`/`actions.log` for logs.',
        }
        writeFile(folder .. '/README.md', table.concat(summary, '\n') .. '\n')

        -- Build the ZIP with PowerShell, using a script file so paths with
        -- spaces/quotes/apostrophes survive.
        local psPath = tostring(os.getenv('TEMP') or pluginDir) .. '/OutlawMenu-Report-Zip-' .. stamp .. '.ps1'
        local psText = 'Compress-Archive -LiteralPath ' .. quotePS(folder)
            .. ' -DestinationPath ' .. quotePS(zipPath) .. ' -Force\r\n'
        writeFile(psPath, psText)
        local psCmd = 'powershell -NoProfile -ExecutionPolicy Bypass -File "' .. psPath:gsub('/', '\\') .. '"'
        local zipPipe = io.popen and io.popen(psCmd .. ' 2>&1')
        local zipOut = ''
        if zipPipe then
            zipOut = zipPipe:read('*a') or ''
            pcall(function() zipPipe:close() end)
        end
        pcall(os.remove, psPath)
        lastReportFolder = folder
        if exists(zipPath) then
            lastReportPath = zipPath
            lastError = nil
            log('report saved: ' .. zipPath)
            return true, 'Debug report saved: ' .. zipPath
        end
        lastReportPath = folder
        lastError = 'ZIP creation failed; report folder kept: ' .. folder
            .. (zipOut ~= '' and (' (' .. tostring(trim(zipOut)) .. ')') or '')
        log(lastError)
        return false, lastError
    end)
    busy = false
    if not ok then
        lastError = tostring(innerOk)
        log('capture error: ' .. lastError)
        return false, 'Debug capture failed: ' .. lastError
    end
    if innerOk == true then
        return true, innerMessage or ('Debug report saved: ' .. tostring(lastReportPath or '?'))
    end
    lastError = innerMessage or lastError or 'Debug capture failed.'
    return false, lastError
end

return M
