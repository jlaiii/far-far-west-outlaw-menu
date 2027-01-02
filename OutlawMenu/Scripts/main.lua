-- Outlaw Menu - an in-game mod menu for Far Far West.
-- UE4SS Lua mod for Far Far West 0.4.0.2 (CL 5353, UE 5.8).
-- Tabbed, category-based menu combining the feature set of Nexus 145/149/150.
-- Client-side mod options for offline play and co-op with friends (host or guest).
-- Use online only with friends in their lobby. See README.md for details.
local VERSION = '0.5.33'
local MOD_NAME = 'Outlaw Menu'

local scriptDir = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/')
scriptDir = scriptDir:match('^(.*)/') or '.'

local loadedModules = {}
local function loadModule(name)
    if loadedModules[name] ~= nil then return loadedModules[name] end
    local chunk, err = loadfile(scriptDir .. '/' .. name .. '.lua')
    if not chunk then
        error(MOD_NAME .. ': failed to load ' .. name .. ': ' .. tostring(err))
    end
    local result = chunk()
    loadedModules[name] = result
    return result
end

-- Stable tab order and ids used by the tab bar and the action router.
local TAB_ORDER = {
    { id = 'resources', label = 'RESOURCES' },
    { id = 'progress', label = 'PROGRESS' },
    { id = 'jokers', label = 'JOKERS' },
    { id = 'combat', label = 'COMBAT' },
    { id = 'aimbot', label = 'AIM & ESP' },
    { id = 'movement', label = 'MOVEMENT' },
    { id = 'character', label = 'CHARACTER' },
    { id = 'world', label = 'WORLD' },
    { id = 'mission', label = 'MISSION' },
    { id = 'players', label = 'PLAYERS' },
    { id = 'props', label = 'PROPS' },
    { id = 'teleport', label = 'TELEPORT' },
    { id = 'settings', label = 'SETTINGS' },
    { id = 'about', label = 'ABOUT' },
}

-- Combat tab lists these toggles in this exact order (2-column grid).
local COMBAT_TOGGLES = {
    { id = 'god', label = 'God Mode' },
    { id = 'infiniteDash', label = 'Infinite Dash' },
    { id = 'noReload', label = 'No Reload' },
    { id = 'infiniteAmmo', label = 'Infinite Ammo' },
    { id = 'noRecoil', label = 'No Recoil' },
    { id = 'rapidFire', label = 'Rapid Fire' },
    { id = 'noSpellCd', label = 'No Spell Cooldown' },
    { id = 'weaponsAnywhere', label = 'Weapons & Spells Anywhere' },
    { id = 'freezeAi', label = 'Freeze Enemies' },
    { id = 'enemyIgnore', label = 'Enemies Ignore You' },
    { id = 'selfRevive', label = 'Self Revive' },
    { id = 'noFriendlyFire', label = 'No Friendly Fire' },
    { id = 'explodingHat', label = 'Exploding Hat' },
    { id = 'explosiveBullets', label = 'Explosive Bullets' },
    { id = 'unlimitedJump', label = 'Unlimited Jump' },
}

-- Gold/Souls presets (ids gold-preset-1..4 / souls-preset-1..4 preserved).
local GOLD_PRESETS = { { '10K', 10000 }, { '100K', 100000 }, { '1M', 1000000 }, { '999M', 999999999 } }
local SOULS_PRESETS = { { '10K', 10000 }, { '100K', 100000 }, { '1M', 1000000 }, { '999M', 999999999 } }

-- Fallback display names for PlayerProgress resources when label is absent.
local RESOURCE_NAMES = {
    blueprints = 'Blueprints',
    questTokens = 'Quest Tokens',
    xpTickets = 'XP Tickets',
    fishcoins = 'Fishcoins',
    jingleBells = 'Jingle Bells',
}

-- Resource quick buttons: res-<id>-1..4 -> resourcePreset.
local RESOURCE_PRESETS = {
    { '+100', 'add', 100 },
    { '+1K', 'add', 1000 },
    { '+100K', 'add', 100000 },
    { 'MAX', 'set', 9999999 },
}

local S = {
    version = VERSION,
    enabled = true,
    visible = false,
    captureKey = false,
    captureTarget = nil,
    noclipKey = nil,
    noclipSpeed = nil,
    teleportKey = nil,
    combatKey = nil,
    activeTab = 'resources',
}

local function traceback(err)
    if debug and debug.traceback then
        return debug.traceback(tostring(err), 2)
    end
    return tostring(err)
end

local function start()
    local U = loadModule('Util')
    _G.OutlawMenuUtil = U
    U.isMenuVisible = function() return S.visible == true end
    local UEHelpers = require('UEHelpers')
    local Economy = loadModule('Economy')
    local Noclip = loadModule('Noclip')
    local Hud = loadModule('Hud')
    local MousePanel = loadModule('MousePanel')
    local CanvasView = loadModule('CanvasView')

    -- Session action journal + previous-crash report. Every OutlawMenu log line
    -- is appended to OutlawMenu/actions.log; at startup the previous journal is
    -- rotated to actions-prev.log and, if UE4SS left a newer crash_*.dmp in the
    -- ue4ss folder, its last lines are copied into UE4SS.log so the actions
    -- leading to a crash are recorded even after the game dies.
    local pluginDir = scriptDir .. '/..'
    local ue4ssDir = pluginDir .. '/../..'
    local journalPath = pluginDir .. '/actions.log'
    local previousJournalPath = pluginDir .. '/actions-prev.log'
    local lastCrashFile = pluginDir .. '/last-crash.txt'
    local diagnosticsLastPath = pluginDir .. '/diagnostics-last.txt'
    local diagnosticsPrevPath = pluginDir .. '/diagnostics-prev.txt'
    local maxJournal = 25

    local function trim(text)
        return (tostring(text or ''):gsub('^%s+', ''):gsub('%s+$', ''))
    end
    local function readSmall(path)
        local ok, file = pcall(io.open, path, 'r')
        if not ok or not file then return '' end
        local value = file:read('*l') or ''
        file:close()
        return trim(value)
    end
    local function writeSmall(path, value)
        local ok, file = pcall(io.open, path, 'w')
        if ok and file then
            pcall(function()
                file:write(tostring(value or ''), '\n')
                file:close()
            end)
        end
    end
    local function readTail(path, maxLines)
        local lines = {}
        local ok, file = pcall(io.open, path, 'r')
        if not ok or not file then return lines end
        for line in file:lines() do
            lines[#lines + 1] = line
            if #lines > 400 then table.remove(lines, 1) end
        end
        file:close()
        local out = {}
        local first = math.max(1, #lines - maxLines + 1)
        for index = first, #lines do out[#out + 1] = lines[index] end
        return out
    end
    local function latestCrashDump()
        if type(io) ~= 'table' or type(io.popen) ~= 'function' then return nil end
        local winDir = ue4ssDir:gsub('/', '\\')
        local okOpen, pipe = pcall(io.popen, 'dir /b /o-d "' .. winDir .. '\\crash_*.dmp" 2>nul')
        if not okOpen or not pipe then return nil end
        local latest = nil
        for line in pipe:lines() do
            local name = trim(line)
            if name ~= '' then latest = name; break end
        end
        pcall(function() pipe:close() end)
        return latest
    end

    pcall(os.remove, previousJournalPath)
    pcall(os.rename, journalPath, previousJournalPath)
    -- Keep the previous session's diagnostics snapshot for crash forensics.
    pcall(os.remove, diagnosticsPrevPath)
    pcall(os.rename, diagnosticsLastPath, diagnosticsPrevPath)
    U.setJournal(journalPath)
    local dateOk, dateText = pcall(os.date, '%Y-%m-%d %H:%M:%S')
    U.log('session start v' .. VERSION .. ' ' .. (dateOk and tostring(dateText) or tostring(os.time())))
    -- Listing crash_*.dmp runs `dir` through io.popen (cmd.exe). It used to run
    -- synchronously during mod load, which could stall startup on machines with
    -- slow/antivirus-scanning shells; run it on the first scheduler tick instead.
    local function reportPreviousCrash()
        local latestCrash = latestCrashDump()
        local previousCrash = readSmall(lastCrashFile)
        if latestCrash ~= nil and latestCrash ~= previousCrash then
            U.log('CRASH: previous session left a UE4SS crash dump: ' .. latestCrash)
            local history = readTail(previousJournalPath, maxJournal)
            if #history > 0 then
                U.log('CRASH: last Outlaw Menu activity before crash (' .. #history .. ' lines):')
                for _, line in ipairs(history) do U.log('CRASH: ' .. line) end
            else
                U.log('CRASH: no previous Outlaw Menu action journal was available')
            end
            local diagHistory = readTail(diagnosticsPrevPath, 40)
            if #diagHistory > 0 then
                U.log('CRASH: diagnostics snapshot before crash (last ' .. #diagHistory .. ' lines):')
                for _, line in ipairs(diagHistory) do U.log('CRASH: DIAG ' .. line) end
            else
                U.log('CRASH: no previous diagnostics snapshot was available')
            end
            writeSmall(lastCrashFile, latestCrash)
        elseif latestCrash ~= nil then
            U.log('journal: no new UE4SS crash dump since previous launch (latest ' .. latestCrash .. ')')
        else
            U.log('journal: crash detection active (no crash_*.dmp found in ue4ss folder)')
        end
    end
    local startupDeferredDone = false
    local log = U.log

    -- New feature modules are authored separately. Load them defensively so a
    -- missing or broken module never prevents the core menu, Noclip, Gold/Souls
    -- or DevTest from working: the affected tab/rows show "module unavailable".
    local moduleLoadErrors = {}
    local function loadOptional(name)
        local ok, result = pcall(loadModule, name)
        if ok and type(result) == 'table' then return result end
        moduleLoadErrors[name] = tostring(ok and 'module returned ' .. type(result) or result)
        log('optional module ' .. name .. ' unavailable: ' .. moduleLoadErrors[name])
        return nil
    end
    local Cheats = loadOptional('Cheats')
    local PlayerProgress = loadOptional('PlayerProgress')
    local Jokers = loadOptional('Jokers')
    local Aimbot = loadOptional('Aimbot')
    local World = loadOptional('World')
    local Teleport = loadOptional('Teleport')
    local CheatMenu = loadOptional('CheatMenu')
    local SelfRevive = loadOptional('SelfRevive')
    local DropLoop = loadOptional('DropLoop')
    local Players = loadOptional('Players')
    local NoFriendlyFire = loadOptional('NoFriendlyFire')
    local ExplodingHat = loadOptional('ExplodingHat')
    local Jetpack = loadOptional('Jetpack')
    local Speedometer = loadOptional('Speedometer')
    local AutoBhop = loadOptional('AutoBhop')
    local AimFov = loadOptional('AimFov')
    local AutoGrab = loadOptional('AutoGrab')
    local MoreEnemies = loadOptional('MoreEnemies')
    local MorePlayers = loadOptional('MorePlayers')
    local DataTweaks = loadOptional('DataTweaks')
    local WeaponShop = loadOptional('WeaponShop')
    local DebugReport = loadOptional('DebugReport')
    local Diagnostics = loadOptional('Diagnostics')

    local lastErrorKey, lastErrorText, lastErrorTime = nil, nil, 0
    local function reportError(key, err)
        local text, now = tostring(err), os.time()
        if Diagnostics ~= nil and type(Diagnostics.noteError) == 'function' then
            pcall(Diagnostics.noteError, key, err)
        end
        if key ~= lastErrorKey or text ~= lastErrorText or now - lastErrorTime >= 5 then
            log('ERROR [' .. tostring(key) .. '] ' .. text)
            lastErrorKey, lastErrorText, lastErrorTime = key, text, now
        end
    end

    S.Economy = Economy
    S.Noclip = Noclip
    S.Hud = Hud
    S.Cheats = Cheats
    S.PlayerProgress = PlayerProgress
    S.Jokers = Jokers
    S.Aimbot = Aimbot
    S.World = World
    S.Teleport = Teleport
    S.CheatMenu = CheatMenu
    S.SelfRevive = SelfRevive
    S.DropLoop = DropLoop
    S.Players = Players
    S.NoFriendlyFire = NoFriendlyFire
    S.ExplodingHat = ExplodingHat
    S.Jetpack = Jetpack
    S.Speedometer = Speedometer
    S.AutoBhop = AutoBhop
    S.AimFov = AimFov
    S.AutoGrab = AutoGrab
    S.MoreEnemies = MoreEnemies
    S.MorePlayers = MorePlayers
    S.DataTweaks = DataTweaks
    S.WeaponShop = WeaponShop
    S.DebugReport = DebugReport
    S.Diagnostics = Diagnostics
    if Diagnostics ~= nil and type(Diagnostics.install) == 'function' then
        local okDiag, errDiag = pcall(Diagnostics.install, S)
        if not okDiag then log('Diagnostics install failed: ' .. tostring(errDiag)) end
    end
    if Teleport ~= nil and type(Teleport.attachNoclip) == 'function' then
        pcall(Teleport.attachNoclip, Noclip)
    end
    if SelfRevive ~= nil and type(SelfRevive.attachCheats) == 'function' then
        pcall(SelfRevive.attachCheats, Cheats)
    end
    if Players ~= nil and type(Players.attach) == 'function' then
        pcall(Players.attach, { Teleport = Teleport, Jokers = Jokers, World = World, Noclip = Noclip })
    end
    if ExplodingHat ~= nil and type(ExplodingHat.attach) == 'function' then
        pcall(ExplodingHat.attach, { Teleport = Teleport })
    end
    S.moduleLoadErrors = moduleLoadErrors
    S.activeTab = S.activeTab or 'resources'
    S.values = { gold = nil, souls = nil }
    S.message = ''
    S.messageIsError = false
    S.economyError = nil
    S.economyData = nil

    local renderer
    local espRenderer

    local function localController()
        local controller = UEHelpers.GetPlayerController()
        if U.valid(controller) then return controller end
        for _, candidate in ipairs(FindAllOf('PlayerController') or {}) do
            local ok, isLocal = pcall(function() return candidate:IsLocalPlayerController() end)
            if ok and isLocal then return candidate end
        end
    end

    local function getMenuManager(controller)
        local gameInstance = UEHelpers.GetGameInstance()
        local menu = U.field(gameInstance, 'refBpMenu')
        if U.valid(menu) then return menu end
        menu = U.field(U.field(controller, 'Pawn'), 'refBpMenu')
        if U.valid(menu) then return menu end
        menu = FindFirstOf('BP_Manager_Menu_C')
        if U.valid(menu) then return menu end
        return nil
    end

    local function objectName(object)
        if U.valid(object) then return U.text(object:GetFullName()) end
        return 'invalid'
    end

    local function diagnose()
        local controller = localController()
        local gameInstance = UEHelpers.GetGameInstance()
        local pawn = U.field(controller, 'Pawn')
        local gameInstanceMenu = U.field(gameInstance, 'refBpMenu')
        local pawnMenu = U.field(pawn, 'refBpMenu')
        local controllers = FindAllOf('PlayerController') or {}
        local managers = FindAllOf('BP_Manager_Menu_C') or {}
        local mouse = renderer and renderer.mouse
        local owns, current = false, false
        if mouse then
            pcall(function() owns = mouse:ownsInput() == true end)
            pcall(function() current = mouse:isCurrent(controller) == true end)
        end
        log(string.format(
            'diagnose: visible=%s attached=%s controller=%s pcs=%d cursor=%s menuGI=%s menuPawn=%s menuByClass=%d storedMenu=%s mouseActive=%s ownsInput=%s current=%s',
            tostring(S.visible), tostring(renderer and renderer.attached), objectName(controller), #controllers,
            tostring(controller and U.field(controller, 'bShowMouseCursor')),
            objectName(gameInstanceMenu), objectName(pawnMenu), #managers,
            objectName(mouse and mouse.menu), tostring(mouse and mouse.active),
            tostring(owns), tostring(current)))
        if mouse and mouse.menu then
            log('diagnose: stored isUiMode=' .. tostring(U.field(mouse.menu, 'isUiMode'))
                .. ' priorUi=' .. tostring(mouse.priorUiMode))
        end
        local diagMenu = U.valid(gameInstanceMenu) and gameInstanceMenu
            or (managers[1] and U.valid(managers[1]) and managers[1] or nil)
        local flags = U.menuInputFlags(diagMenu)
        local lookIgnored, moveIgnored
        if U.valid(controller) then
            local okLook, look = pcall(function() return controller:IsLookInputIgnored() end)
            lookIgnored = okLook and look == true or false
            local okMove, move = pcall(function() return controller:IsMoveInputIgnored() end)
            moveIgnored = okMove and move == true or false
        end
        local shopState = S.WeaponShop and type(S.WeaponShop.state) == 'function'
            and select(2, pcall(S.WeaponShop.state)) or nil
        log(string.format('diagnose: input menuUi=%s menuOpened=%s special=%s chatOpen=%s '
            .. 'lookIgnored=%s moveIgnored=%s shopOpen=%s',
            tostring(flags and flags.isUiMode), tostring(flags and flags.isMenuOpened),
            tostring(flags and flags.isAnySpecialMenuOpened), tostring(flags and flags.chatOpen),
            tostring(lookIgnored or false), tostring(moveIgnored or false),
            tostring(type(shopState) == 'table' and shopState.open == true)))
        for index = 1, math.min(#managers, 3) do
            log('diagnose: manager instance=' .. objectName(managers[index]))
        end
    end

    local function refreshEconomy()
        local data, err = Economy.read()
        S.economyData = data
        S.economyError = (not data) and err or nil
        if data then
            S.values.gold = data.gold
            S.values.souls = data.souls
        else
            S.values.gold = nil
            S.values.souls = nil
        end
    end

    -- ------------------------------------------------------------------
    -- Coalesced profile save + HUD refresh (v0.5.31)
    -- Resource / Gold / Souls edits used to run a synchronous game save, a HUD
    -- widget walk + update calls and up to two menu rebuilds inside the click
    -- handler. On slower disks or CPUs that could stall the game on every
    -- click, and rapid clicks repeated it. Mutations now only touch the
    -- runtime inventory row; the scheduler requests the game's own deferred
    -- save once the user pauses clicking, refreshes the HUD once, and verifies
    -- the save object shortly after.
    -- ------------------------------------------------------------------
    local requestMenuRender -- assigned near renderMenu below
    local menuModel = nil
    local profileSaveAt = nil
    local profileSavePending = nil
    local profileSaveVerifyAt = nil
    local profileSaveVerify = nil
    local SAVE_DEBOUNCE_SECONDS = 0.30
    local SAVE_VERIFY_SECONDS = 0.9

    local function invalidateStateCaches(forceRedraw)
        if forceRedraw then menuModel = nil end
        local P = S.PlayerProgress
        if P ~= nil and type(P.invalidateState) == 'function' then pcall(P.invalidateState) end
        local mods = { S.Players, S.World, S.Noclip }
        for _, m in ipairs(mods) do
            if m ~= nil and type(m.invalidateState) == 'function' then pcall(m.invalidateState) end
        end
        if S.Hud ~= nil and type(S.Hud.invalidateCache) == 'function' then pcall(S.Hud.invalidateCache) end
    end

    local function profileExpectFor(result)
        local expect = {}
        if type(result.keys) == 'table' and result.after ~= nil then
            for _, key in ipairs(result.keys) do expect[tostring(key)] = result.after end
        elseif result.key ~= nil and result.after ~= nil then
            expect[tostring(result.key)] = result.after
        elseif result.key ~= nil and result.value ~= nil then
            expect[tostring(result.key)] = result.value
        end
        return expect
    end

    local function noteProfileChange(result, shownMessage)
        if type(result) ~= 'table' or result.changed ~= true then return end
        local now = os.clock()
        local expect = profileExpectFor(result)
        local pending = profileSavePending
        if not pending then
            pending = { expect = {}, summary = '', message = shownMessage }
            profileSavePending = pending
        end
        for key, value in pairs(expect) do pending.expect[key] = value end
        pending.summary = tostring(result.summary or shownMessage or '')
        pending.message = shownMessage
        profileSaveAt = now + SAVE_DEBOUNCE_SECONDS
        if S.PlayerProgress ~= nil and type(S.PlayerProgress.invalidateState) == 'function' then
            pcall(S.PlayerProgress.invalidateState)
        end
    end

    local function readInventoryValue(gi, key)
        local P = S.PlayerProgress
        local fields = P ~= nil and P.fields or nil
        if type(fields) ~= 'table' then return nil end
        local save = U.field(gi, 'SG_PlayerProgress')
        local progress = U.field(save, 'playerProgress')
        local inventory = U.field(progress, fields.inventory)
        if not U.usable(inventory) then return nil end
        local lower = tostring(key):lower()
        local found = nil
        local ok = pcall(function()
            U.each(inventory, function(row)
                local name = U.text(U.field(row, fields.name)):lower()
                if name == lower then found = U.field(row, fields.amount) end
            end)
        end)
        if ok then return found end
        return nil
    end

    local function flushProfileSave(force, reason)
        if not profileSaveAt then return false end
        local now = os.clock()
        if not force and now < profileSaveAt then return false end
        profileSaveAt = nil
        local gi = UEHelpers.GetGameInstance()
        local saved, via = false, 'unavailable'
        if U.valid(gi) then
            -- Prefer the game's own deferred save (non-blocking; its timer
            -- commits within a few hundred ms). Fall back to the synchronous
            -- call only when that function is missing or errors.
            local hasDeferred = U.field(gi, 'F_ForceSaveSmallDelay') ~= nil
            if hasDeferred then
                local okDeferred = pcall(function() gi:F_ForceSaveSmallDelay() end)
                if okDeferred then saved, via = true, 'deferred' end
            end
            if not saved then
                local okSync = pcall(function() gi:F_ForceSave() end)
                if okSync then saved, via = true, 'sync' end
            end
        end
        local pending = profileSavePending
        if saved then
            profileSaveVerify = pending
            profileSaveVerifyAt = now + SAVE_VERIFY_SECONDS
            if pending ~= nil then
                if S.message == pending.message then
                    S.message = pending.summary ~= '' and (pending.summary .. '; saved.') or 'Saved.'
                    S.messageIsError = false
                end
                profileSavePending = nil
                local parts = {}
                for key, value in pairs(pending.expect or {}) do
                    parts[#parts + 1] = tostring(key) .. '=' .. tostring(value)
                end
                table.sort(parts)
                local detail = #parts > 0 and (': ' .. table.concat(parts, ', ')) or ''
                log('profile save requested (' .. via .. (reason and (', ' .. tostring(reason)) or '') .. ')' .. detail)
            end
        else
            log('profile save request failed')
            if pending ~= nil and S.message == pending.message then
                S.message = 'Value changed, but the game save request failed.'
                S.messageIsError = true
            end
            profileSavePending = nil
        end
        -- Refresh the game HUD once for the whole burst of edits.
        refreshEconomy()
        if S.economyData ~= nil and Hud ~= nil then
            local refreshFn = Hud.refreshAll or Hud.refresh
            if type(refreshFn) == 'function' then
                local okHud, hudInfo = pcall(refreshFn, S.values.gold, S.values.souls)
                if not okHud then
                    log('HUD refresh error: ' .. tostring(hudInfo))
                end
            end
            if S.PlayerProgress ~= nil and type(S.PlayerProgress.invalidateState) == 'function' then
                pcall(S.PlayerProgress.invalidateState)
            end
        end
        if type(requestMenuRender) == 'function' then requestMenuRender() end
        return true
    end

    local function verifyProfileSave(now)
        if not profileSaveVerifyAt or now < profileSaveVerifyAt then return end
        profileSaveVerifyAt = nil
        local pending = profileSaveVerify
        profileSaveVerify = nil
        if pending == nil or type(pending.expect) ~= 'table' then return end
        local gi = UEHelpers.GetGameInstance()
        if not U.valid(gi) then return end
        local mismatches = {}
        for key, value in pairs(pending.expect) do
            local storedValue = readInventoryValue(gi, key)
            if storedValue ~= value then
                mismatches[#mismatches + 1] = tostring(key) .. ' expected ' .. tostring(value)
                    .. ' got ' .. tostring(storedValue)
            end
        end
        if #mismatches == 0 then
            log('profile save confirmed: ' .. tostring(pending.summary or 'values saved'))
            return
        end
        -- The deferred save did not reach the save object in time; request one
        -- synchronous save as a safety net and report the outcome.
        log('profile save not confirmed after ' .. tostring(SAVE_VERIFY_SECONDS)
            .. ' s (' .. table.concat(mismatches, '; ') .. '); forcing save')
        local okSync = pcall(function() gi:F_ForceSave() end)
        local still = {}
        if okSync then
            for key, value in pairs(pending.expect) do
                if readInventoryValue(gi, key) ~= value then still[#still + 1] = tostring(key) end
            end
        end
        if okSync and #still == 0 then
            log('profile save confirmed after forced save: ' .. tostring(pending.summary or 'values saved'))
        else
            log('profile save verification failed: ' .. table.concat(still, ', '))
            S.message = 'Value changed, but the save could not be confirmed.'
            S.messageIsError = true
            if type(requestMenuRender) == 'function' then requestMenuRender() end
        end
    end

    local function flushPendingProfileWork()
        local now = os.clock()
        if profileSaveAt then flushProfileSave(false, nil) end
        verifyProfileSave(now)
        if type(U.flushLog) == 'function' then U.flushLog() end
    end

    -- Safe accessor for the optional feature modules. state() is expected to be a
    -- plain function returning a table; any error is reported as "unavailable".
    local function readModuleState(module, label)
        if module == nil then return nil, label .. ' module unavailable.' end
        local ok, fn = pcall(function() return module.state end)
        if not ok or type(fn) ~= 'function' then return nil, label .. ' module unavailable.' end
        local ok2, state = pcall(fn)
        if not ok2 or type(state) ~= 'table' then return nil, label .. ' module unavailable.' end
        return state, nil
    end

    local function stateWithReason(module, label, fallback)
        local state, err = readModuleState(module, label)
        if not state then return nil, err end
        if state.available == false then
            return state, tostring(state.reason or fallback)
        end
        return state, nil
    end

    local function buildModel()
        local noclipActive = Noclip.isActive()
        local noclipAvailable, noclipReason = true, ''
        if not noclipActive then
            noclipAvailable, noclipReason = Noclip.canUse()
        end
        local cheats, cheatsReason = stateWithReason(S.Cheats, 'Mod options', 'Mod options are not available right now.')
        local progress, progressReason = stateWithReason(S.PlayerProgress, 'Player Progress', 'Progress data is not available right now.')
        if progress and progress.available ~= false and progress.canApply == false then
            progressReason = tostring(progress.reason or progressReason or 'Progress data cannot be changed right now.')
        end
        local jokers, jokersReason = stateWithReason(S.Jokers, 'Jokers', 'Jokers are not available right now.')
        local aimbot, aimbotReason = stateWithReason(S.Aimbot, 'Aimbot', 'Aimbot is not available right now.')
        local world, worldReason = stateWithReason(S.World, 'World', 'World controls are not available right now.')
        local teleport, teleportReason = stateWithReason(S.Teleport, 'Teleport', 'Teleport is not available right now.')
        local cheatMenu, cheatMenuReason = stateWithReason(S.CheatMenu, 'Mission controls', 'Mission controls are not available right now.')
        local selfRevive, selfReviveReason = stateWithReason(S.SelfRevive, 'Self Revive', 'Self Revive is not available right now.')
        local dropLoop, dropLoopReason = stateWithReason(S.DropLoop, 'Item drops', 'Item drops are not available right now.')
        local players, playersReason = stateWithReason(S.Players, 'Players', 'Players are not available right now.')
        local noFriendlyFire, noFriendlyFireReason = stateWithReason(S.NoFriendlyFire, 'No Friendly Fire', 'No Friendly Fire is not available right now.')
        local explodingHat, explodingHatReason = stateWithReason(S.ExplodingHat, 'Exploding Hat', 'Exploding Hat is not available right now.')
        local jetpack, jetpackReason = stateWithReason(S.Jetpack, 'Jetpack Deluxe', 'Jetpack Deluxe is not available right now.')
        local speedometer, speedometerReason = stateWithReason(S.Speedometer, 'Speedometer', 'Speedometer is not available right now.')
        local autoBhop, autoBhopReason = stateWithReason(S.AutoBhop, 'Auto Bhop Dash', 'Auto Bhop Dash is not available right now.')
        local aimFov, aimFovReason = stateWithReason(S.AimFov, 'ADS FOV Boost', 'ADS FOV Boost is not available right now.')
        local autoGrab, autoGrabReason = stateWithReason(S.AutoGrab, 'Auto Grabber', 'Auto Grabber is not available right now.')
        local moreEnemies, moreEnemiesReason = stateWithReason(S.MoreEnemies, 'More Enemies', 'More Enemies is not available right now.')
        local morePlayers, morePlayersReason = stateWithReason(S.MorePlayers, 'More Players', 'More Players is not available right now.')
        local dataTweaks, dataTweaksReason = stateWithReason(S.DataTweaks, 'Title & Joker Tweaks', 'Title & Joker tweaks are not available right now.')
        local weaponShop, weaponShopReason = stateWithReason(S.WeaponShop, 'Weapon Shop', 'Weapon Shop is not available right now.')
        local debugReport, debugReportReason = stateWithReason(S.DebugReport, 'Debug report', 'Debug report is not available right now.')
        local combatNoclip = Noclip.isCombatActive()
        local combatNoclipAvailable, combatNoclipReason = true, ''
        if not combatNoclip then
            combatNoclipAvailable, combatNoclipReason = Noclip.canUseCombat()
        end
        local profilesInfo = nil
        local profileState = S.modProfiles
        if type(profileState) == 'table' and type(profileState.list) == 'table' then
            local count = #profileState.list
            local index = math.max(1, math.min(count > 0 and count or 1, tonumber(profileState.selected) or 1))
            local current = profileState.list[index]
            profilesInfo = {
                count = count,
                index = index,
                name = current and tostring(current.name or '') or 'Default',
                active = profileState.active == index,
                isDefault = profileState.defaultIndex == index,
            }
        end
        return {
            version = VERSION,
            profiles = profilesInfo,
            valuesReady = S.economyData ~= nil,
            gold = S.values.gold,
            souls = S.values.souls,
            noclip = noclipActive,
            noclipAvailable = noclipAvailable,
            noclipReason = noclipReason or '',
            combatNoclip = combatNoclip,
            combatNoclipAvailable = combatNoclipAvailable,
            combatNoclipReason = combatNoclipReason or '',
            noclipKeyLabel = (S.noclipKey and S.noclipKey.label) or 'Unbound',
            noclipSpeed = Noclip.getSpeedMultiplier(),
            noclipSpeedPresets = Noclip.SPEED_PRESETS,
            teleportKeyLabel = (S.teleportKey and S.teleportKey.label) or 'Unbound',
            combatKeyLabel = (S.combatKey and S.combatKey.label) or 'Unbound',
            capturingKey = S.captureKey == true,
            captureTarget = S.captureTarget,
            message = S.message or '',
            messageIsError = S.messageIsError == true,
            activeTab = S.activeTab or 'resources',
            cheats = cheats,
            cheatsReason = cheatsReason,
            progress = progress,
            progressReason = progressReason,
            jokers = jokers,
            jokersReason = jokersReason,
            aimbot = aimbot,
            aimbotReason = aimbotReason,
            world = world,
            worldReason = worldReason,
            teleport = teleport,
            teleportReason = teleportReason,
            cheatMenu = cheatMenu,
            cheatMenuReason = cheatMenuReason,
            selfRevive = selfRevive,
            selfReviveReason = selfReviveReason,
            dropLoop = dropLoop,
            dropLoopReason = dropLoopReason,
            players = players,
            playersReason = playersReason,
            noFriendlyFire = noFriendlyFire,
            noFriendlyFireReason = noFriendlyFireReason,
            explodingHat = explodingHat,
            explodingHatReason = explodingHatReason,
            jetpack = jetpack,
            jetpackReason = jetpackReason,
            speedometer = speedometer,
            speedometerReason = speedometerReason,
            autoBhop = autoBhop,
            autoBhopReason = autoBhopReason,
            aimFov = aimFov,
            aimFovReason = aimFovReason,
            autoGrab = autoGrab,
            autoGrabReason = autoGrabReason,
            moreEnemies = moreEnemies,
            moreEnemiesReason = moreEnemiesReason,
            morePlayers = morePlayers,
            morePlayersReason = morePlayersReason,
            dataTweaks = dataTweaks,
            dataTweaksReason = dataTweaksReason,
            weaponShop = weaponShop,
            weaponShopReason = weaponShopReason,
            debugReport = debugReport,
            debugReportReason = debugReportReason,
        }
    end

    -- Layout is a 980x740 design, scaled up to 1.35x on 1080p/1440p so text
    -- and controls are comfortably readable, and scaled down to fit smaller
    -- viewports. Tabs render into the same shell; every scene uses only
    -- bar/text/button commands and unique button ids.
    local BASE_W, BASE_H = 980, 740
    local function layout(m, vp)
        local vpW = math.max(1, tonumber(vp and vp.width) or 1280)
        local vpH = math.max(1, tonumber(vp and vp.height) or 720)
        local uiScale = math.min(1.35, (vpW - 20) / BASE_W, (vpH - 20) / BASE_H)
        if uiScale < 0.5 then uiScale = 0.5 end
        local scaledW = math.floor(BASE_W * uiScale)
        local scaledH = math.floor(BASE_H * uiScale)
        local w, h = BASE_W, BASE_H
        local scene = {
            width = scaledW,
            height = scaledH,
            marginX = math.max(0, math.floor((vpW - scaledW) / 2)),
            marginY = math.max(0, math.floor((vpH - scaledH) / 2)),
            dpiScale = (vp and vp.dpiScale) or 1,
            commands = {},
            hits = {},
        }
        local c = scene.commands

        local function bar(x, y, bw, bh, color)
            c[#c + 1] = { kind = 'bar', x = x, y = y, width = bw, height = bh, fraction = 1, color = color }
        end
        local function text(value, x, y, width, size, color, extra)
            local command = { kind = 'text', text = value or '', x = x, y = y, width = width,
                height = size * 1.6, size = size, color = color or '#F4E7CA' }
            if extra then for key, item in pairs(extra) do command[key] = item end end
            c[#c + 1] = command
        end
        local function button(id, caption, x, y, width, height, action, value, selected, enabled, background, textColor, fontSize)
            local isEnabled = enabled ~= false
            c[#c + 1] = { kind = 'button', id = id, text = caption, x = x, y = y, width = width,
                height = height, size = fontSize or 14, action = action or id, value = value,
                selected = selected == true, enabled = isEnabled,
                backgroundColor = background or (selected and '#B48B49' or '#44363B'),
                textColor = textColor or (selected and '#17141D' or '#F4E7CA') }
            scene.hits[#scene.hits + 1] = { kind = 'button', id = id, action = action or id,
                value = value, enabled = isEnabled, x = x, y = y, width = width, height = height }
        end
        -- Standard tab/section button with dimmed disabled styling.
        local function std(id, caption, x, y, bw, bh, action, value, enabled, selected, fontSize, background)
            local isEnabled = enabled ~= false
            local isSelected = selected == true
            local bg = isEnabled and (isSelected and '#B48B49' or (background or '#44363B')) or '#2E2930'
            local tc = isEnabled and (isSelected and '#17141D' or '#F4E7CA') or '#6D6470'
            button(id, caption, x, y, bw, bh, action, value, isSelected, isEnabled, bg, tc, fontSize or 13)
        end
        local function panel(x, y, pw, ph, color)
            bar(x, y, pw, ph, color or '#211C25')
        end
        local function input(id, value, x, y, width, height, hint, resetKey, size)
            c[#c + 1] = { kind = 'input', id = id, text = value or '', x = x, y = y, width = width,
                height = height, hint = hint or '', resetKey = resetKey, size = size or 15 }
            scene.hits[#scene.hits + 1] = { kind = 'input', id = id, action = 'focusInput',
                value = id, x = x, y = y, width = width, height = height }
        end
        local function fmtValue(value)
            if type(value) ~= 'number' then
                return value == nil and '-' or tostring(value)
            end
            if value ~= value or value == math.huge or value == -math.huge then return '-' end
            if value % 1 == 0 then return U.formatNumber(value) end
            return tostring(value)
        end
        local function fmtTrim(value, digits)
            if type(value) ~= 'number' or value ~= value then return '-' end
            local places = digits or 2
            local formatted = string.format('%.' .. places .. 'f', value)
            if formatted:find('.', 1, true) then
                formatted = formatted:gsub('0+$', ''):gsub('%.$', '')
            end
            if formatted == '' or formatted == '-' or tonumber(formatted) == 0 then formatted = '0' end
            return formatted
        end

        -- Shell / header.
        bar(0, 0, w, h, '#17141D')
        bar(2, 2, w - 4, h - 4, '#9A7349')
        bar(6, 6, w - 12, h - 12, '#28232D')
        bar(6, 6, w - 12, 46, '#563E2E')
        bar(6, 52, w - 12, 2, '#E2B969')
        text('OUTLAW MENU', 22, 8, 330, 26, '#F4E7CA')
        -- Deliberately no mod version in the header: screenshots stay valid
        -- across releases unless the layout changes. The running version is
        -- still logged at startup (and reported by the installer).
        text('FAR FAR WEST 0.4.0.2', 246, 20, w - 380, 12, '#E2B969')
        button('close', 'Close', w - 126, 8, 100, 34, 'close', nil, false, true, '#5A3C2F')

        -- Tab bar: stable tab ids; clicking switches activeTab without closing.
        local activeTab = tostring(m.activeTab or 'resources')
        local activeKnown = false
        for _, tab in ipairs(TAB_ORDER) do
            if tab.id == activeTab then activeKnown = true; break end
        end
        if not activeKnown then activeTab = 'resources' end
        local tabGap = 4
        local tabW = math.floor((w - 24 - tabGap * (#TAB_ORDER - 1)) / #TAB_ORDER)
        local tabFont = #TAB_ORDER > 13 and (w >= 900 and 11 or 10)
            or (#TAB_ORDER > 10 and (w >= 900 and 12 or 11))
            or (#TAB_ORDER > 9 and 12 or (#TAB_ORDER > 7 and 13 or 14))
        for index, tab in ipairs(TAB_ORDER) do
            std('tab-' .. tab.id, tab.label, 12 + (index - 1) * (tabW + tabGap), 62, tabW, 30,
                'tab', tab.id, true, activeTab == tab.id, tabFont, '#352C31')
        end

        local cx = 18
        local cw = w - 36
        local contentBottom = h - 66

        if activeTab == 'resources' then
            -- RESOURCES: Gold/Souls presets (unchanged ids/actions) + PlayerProgress resources.
            local goldCurrent = m.valuesReady and ('Current: ' .. U.formatNumber(m.gold)) or 'Current: unavailable'
            local soulsCurrent = m.valuesReady and ('Current: ' .. U.formatNumber(m.souls)) or 'Current: unavailable'
            local innerX = cx + 12
            local presetGap = 8
            local presetW = math.floor((cw - 24 - presetGap * 3) / 4)

            panel(cx, 100, cw, 66)
            text('GOLD', cx + 12, 104, 70, 15, '#E2B969')
            text(goldCurrent, cx + 86, 106, cw - 120, 13, '#F4E7CA')
            for i, preset in ipairs(GOLD_PRESETS) do
                std('gold-preset-' .. i, preset[1], innerX + (i - 1) * (presetW + presetGap), 131,
                    presetW, 28, 'presetGold', preset[2], m.valuesReady, false, 13, '#352C31')
            end

            panel(cx, 170, cw, 66)
            text('SOULS', cx + 12, 174, 70, 15, '#E2B969')
            text(soulsCurrent, cx + 86, 176, cw - 120, 13, '#F4E7CA')
            for i, preset in ipairs(SOULS_PRESETS) do
                std('souls-preset-' .. i, preset[1], innerX + (i - 1) * (presetW + presetGap), 201,
                    presetW, 28, 'presetSouls', preset[2], m.valuesReady, false, 13, '#352C31')
            end

            local progress = m.progress
            local progressAvail = progress ~= nil and progress.available ~= false and progress.canApply ~= false
            local resources = {}
            if progress and type(progress.resources) == 'table' then
                resources = progress.resources
            end
            if progress == nil then
                text(m.progressReason or 'Player Progress module unavailable.', cx + 4, 242, cw - 8, 12,
                    '#F28B82', { wrap = true, height = 20 })
            elseif not progressAvail then
                text(m.progressReason or 'Progress data is not available right now.', cx + 4, 242, cw - 8, 12,
                    '#F28B82', { wrap = true, height = 20 })
            else
                text('OTHER RESOURCES', cx + 4, 242, cw - 8, 12, '#8F8595')
            end

            local rowTop = 264
            local rowH, rowStep = 36, 40
            local noteY = contentBottom - 20
            local maxRows = math.max(0, math.floor((noteY - 6 - rowTop + (rowStep - rowH)) / rowStep))
            local shown = math.min(#resources, maxRows)
            local bx = cx + 238
            local rowBtnGap = 6
            local rowBtnW = math.floor((cw - 248 - rowBtnGap * 3) / 4)
            for index = 1, shown do
                local item = resources[index]
                if type(item) == 'table' and item.id ~= nil then
                    local y0 = rowTop + (index - 1) * rowStep
                    local itemId = tostring(item.id)
                    bar(cx, y0, cw, rowH, '#211C25')
                    text(tostring(item.label or RESOURCE_NAMES[item.id] or itemId), cx + 10, y0 + 7, 118, 13, '#F4E7CA')
                    text(fmtValue(item.value), cx + 132, y0 + 7, 98, 13, '#E2B969')
                    for j, preset in ipairs(RESOURCE_PRESETS) do
                        std('res-' .. itemId .. '-' .. j, preset[1],
                            bx + (j - 1) * (rowBtnW + rowBtnGap), y0 + 4, rowBtnW, 28,
                            'resourcePreset', { id = item.id, mode = preset[2], amount = preset[3] },
                            progressAvail, false, 12, '#352C31')
                    end
                end
            end
            text('Presets save immediately.', cx + 4, noteY, cw - 8, 12, '#8F8595')

        elseif activeTab == 'progress' then
            -- PROGRESS: character, weapons, magic and extras via PlayerProgress.
            local progress = m.progress
            if progress == nil then
                panel(cx, 100, cw, 96)
                text('PROGRESS', cx + 14, 108, cw - 28, 15, '#E2B969')
                text(m.progressReason or 'Progress data is not available right now.', cx + 14, 136, cw - 28,
                    13, '#F4E7CA', { wrap = true, height = 40 })
            else
                local avail = progress.available ~= false and progress.canApply ~= false
                local colGap = 14
                local colW = math.floor((cw - colGap) / 2)
                local lx, rx = cx, cx + colW + colGap
                local inner = colW - 28
                local cheats = m.cheats
                local cheatToggles = (cheats and type(cheats.toggles) == 'table') and cheats.toggles or {}
                local cheatAvail = cheats ~= nil and cheats.available ~= false

                -- CHARACTER
                local hasHeroPrestige = progress.heroPrestige ~= nil
                local charH = hasHeroPrestige and 162 or 96
                panel(lx, 100, colW, charH)
                text('CHARACTER', lx + 14, 108, inner, 15, '#E2B969')
                text('Hero Level: ' .. fmtValue(progress.heroLevel), lx + 14, 134, inner, 14, '#F4E7CA')
                std('prog-hero-max', 'MAX LEVEL', lx + 14, 158, inner, 32, 'progressAction', 'maxHero',
                    avail, false, 13, '#44363B')
                if hasHeroPrestige then
                    text('Prestige: ' .. fmtValue(progress.heroPrestige), lx + 14, 196, inner, 14, '#F4E7CA')
                    std('prog-hero-prestige', 'MAX PRESTIGE', lx + 14, 220, inner, 32, 'progressAction',
                        'maxHeroPrestige', avail, false, 13, '#44363B')
                end

                -- WEAPONS
                local wy = 100 + charH + 10
                panel(lx, wy, colW, 138)
                text('WEAPONS', lx + 14, wy + 8, inner, 15, '#E2B969')
                text('Equipped: ' .. tostring(progress.weaponName or '-') .. ' | Level '
                    .. fmtValue(progress.weaponLevel), lx + 14, wy + 34, inner, 13, '#F4E7CA')
                local wGap = 8
                local wbw = math.floor((inner - wGap * 2) / 3)
                std('prog-weapon-max', 'MAX LEVEL', lx + 14, wy + 58, wbw, 32, 'progressAction', 'maxWeapon',
                    avail, false, 12, '#44363B')
                std('prog-weapon-xp1k', '+1K XP', lx + 14 + (wbw + wGap), wy + 58, wbw, 32,
                    'progressAction', 'weaponXp1000', avail, false, 12, '#44363B')
                std('prog-weapon-xp10k', '+10K XP', lx + 14 + 2 * (wbw + wGap), wy + 58, wbw, 32,
                    'progressAction', 'weaponXp10000', avail, false, 12, '#44363B')
                if progress.weaponPrestige ~= nil then
                    local half = math.floor((inner - 8) / 2)
                    std('prog-weapon-prestige', 'MAX PRESTIGE', lx + 14, wy + 96, half, 32,
                        'progressAction', 'weaponPrestigeMax', avail, false, 12, '#44363B')
                    std('prog-weapons-max-all', 'MAX ALL WEAPONS', lx + 14 + half + 8, wy + 96,
                        inner - half - 8, 32, 'progressAction', 'maxAllWeapons', avail, false, 12, '#44363B')
                else
                    std('prog-weapons-max-all', 'MAX ALL WEAPONS', lx + 14, wy + 96, inner, 32,
                        'progressAction', 'maxAllWeapons', avail, false, 13, '#44363B')
                end

                -- MAGIC
                panel(rx, 100, colW, 88)
                text('MAGIC', rx + 14, 108, inner, 15, '#E2B969')
                std('prog-magic-max-all', 'MAX ALL MAGIC', rx + 14, 136, inner, 32,
                    'progressAction', 'maxAllMagic', avail, false, 13, '#44363B')

                -- EXTRAS
                local ey = 198
                panel(rx, ey, colW, 216)
                text('EXTRAS', rx + 14, ey + 8, inner, 15, '#E2B969')
                text('Stat Points: ' .. fmtValue(progress.statPoints), rx + 14, ey + 32, inner, 14, '#F4E7CA')
                local half = math.floor((inner - 8) / 2)
                std('prog-stats-1', '+1', rx + 14, ey + 56, half, 32, 'progressAction', 'statPoints1',
                    avail, false, 13, '#44363B')
                std('prog-stats-10', '+10', rx + 14 + half + 8, ey + 56, inner - half - 8, 32,
                    'progressAction', 'statPoints10', avail, false, 13, '#44363B')
                text('Joker Slots: ' .. fmtValue(progress.jokerSlots), rx + 14, ey + 96, inner, 14, '#F4E7CA')
                std('prog-slots-1', '+1', rx + 14, ey + 120, half, 32, 'progressAction', 'jokerSlots1',
                    avail, false, 13, '#44363B')
                std('prog-slots-max', 'MAX', rx + 14 + half + 8, ey + 120, inner - half - 8, 32,
                    'progressAction', 'jokerSlotsMax', avail, false, 13, '#44363B')

                local statsEntry = cheatToggles.stats60
                local statsOn = type(statsEntry) == 'table' and statsEntry.on == true
                local statsEnabled = cheatAvail and type(statsEntry) == 'table' and statsEntry.available ~= false
                button('cheat-stats60', 'MAX UPGRADE POINTS' .. (statsOn and ': ON' or ': OFF'),
                    rx + 14, ey + 164, inner, 34, 'toggleCheat', 'stats60', statsOn, statsEnabled,
                    statsEnabled and (statsOn and '#B48B49' or '#44363B') or '#2E2930',
                    statsEnabled and (statsOn and '#17141D' or '#F4E7CA') or '#6D6470', 12)

                -- SAVE UNLOCKS (built-in cheat menu save actions)
                panel(lx, 354, colW, 88)
                text('SAVE UNLOCKS', lx + 14, 362, inner, 14, '#E2B969')
                std('prog-unlock-challenges', 'UNLOCK ALL CHALLENGES', lx + 14, 388, half, 34,
                    'cheatMenu', 'unlockAllChallenges', avail, false, 11, '#44363B')
                std('prog-unlock-difficulties', 'UNLOCK ALL DIFFICULTIES', lx + 14 + half + 8, 388,
                    inner - half - 8, 34, 'cheatMenu', 'unlockAllDifficulties', avail, false, 11, '#44363B')

                if not avail then
                    text(m.progressReason or 'Progress data is not available right now.', cx + 14, 448, cw - 28,
                        12, '#F28B82', { wrap = true, height = 30 })
                else
                    text('Unlocks save through the game.',
                        cx + 14, 448, cw - 28, 12, '#8F8595', { wrap = true, height = 24 })
                end

                -- SERVICES (WeaponSHOP + Basically Free Titles)
                local shop = type(m.weaponShop) == 'table' and m.weaponShop or nil
                local shopAvail = shop ~= nil and shop.available ~= false
                local shopOpen = shop ~= nil and shop.open == true
                local tweaks = type(m.dataTweaks) == 'table' and m.dataTweaks or nil
                local titlesOn = tweaks ~= nil and tweaks.freeTitles == true
                local tweaksAvail = tweaks ~= nil and tweaks.available ~= false
                panel(rx, 424, colW, 200)
                text('SERVICES', rx + 14, 432, inner, 15, '#E2B969')
                button('service-weaponshop', shopOpen and 'CLOSE WEAPON SHOP (F2)' or 'OPEN WEAPON SHOP (F2)',
                    rx + 14, 456, inner, 36, 'weaponShopToggle', nil, shopOpen, shopAvail,
                    shopAvail and (shopOpen and '#B48B49' or '#44363B') or '#2E2930',
                    shopAvail and (shopOpen and '#17141D' or '#F4E7CA') or '#6D6470', 13)
                button('service-freetitles', 'FREE TITLES: ' .. (titlesOn and 'ON' or 'OFF'),
                    rx + 14, 500, inner, 36, 'toggleFreeTitles', nil, titlesOn, tweaksAvail,
                    tweaksAvail and (titlesOn and '#B48B49' or '#44363B') or '#2E2930',
                    tweaksAvail and (titlesOn and '#17141D' or '#F4E7CA') or '#6D6470', 13)
                if titlesOn and tweaks then
                    text((tweaks.titlesApplied and 'Free Titles active' or 'Waiting for title data')
                        .. ' - ' .. tostring(tweaks.titleRows or 0) .. ' title rows patched.',
                        rx + 14, 544, inner, 11, '#7BC47F')
                else
                    text('Sets title prices to 0 and unlocks all titles. OFF restores.',
                        rx + 14, 544, inner, 11, '#BCB1A3', { wrap = true, height = 28 })
                end
                text('Opens the weapon upgrade shop anywhere (F2).', rx + 14, 584, inner, 11, '#BCB1A3',
                    { wrap = true, height = 24 })
                if not shopAvail or not tweaksAvail then
                    text(tostring(m.weaponShopReason or m.dataTweaksReason or 'Service unavailable.'),
                        rx + 14, 610, inner, 11, '#F28B82', { wrap = true, height = 20 })
                end
            end

        elseif activeTab == 'jokers' then
            -- JOKERS: browse, choose mode and spawn the selected Joker.
            local jokers = m.jokers
            if jokers == nil then
                panel(cx, 100, cw, 100)
                text('JOKERS', cx + 14, 108, cw - 28, 15, '#E2B969')
                text(m.jokersReason or 'Jokers module unavailable.', cx + 14, 136, cw - 28, 13, '#F4E7CA',
                    { wrap = true, height = 40 })
            else
                local avail = jokers.available ~= false
                local selected = type(jokers.selected) == 'table' and jokers.selected or nil
                local items = type(jokers.items) == 'table' and jokers.items or {}
                local count = #items
                local index = tonumber(jokers.index) or 0
                local name = selected and tostring(selected.name or selected.id or 'Unknown Joker') or 'No Joker selected'
                local rarity = selected and tostring(selected.rarity or '-') or '-'
                local slots = selected and selected.slots
                slots = slots ~= nil and tostring(slots) or '-'

                panel(cx, 100, cw, 96)
                text(name, cx + 16, 110, cw - 32, 18, '#E2B969')
                text('Rarity: ' .. rarity .. ' | Slots: ' .. slots .. ' | ' .. fmtValue(index) .. '/' .. fmtValue(count),
                    cx + 16, 142, cw - 32, 13, '#F4E7CA')

                local inner = cw - 32
                local navGap = 8
                local navW = math.floor((inner - navGap * 3) / 4)
                -- Browsing and mode selection read local catalog data and work
                -- in the saloon; only spawning requires a live mission.
                local catalogReady = count > 0
                    and not tostring(jokers.reason or ''):lower():find('catalog', 1, true)
                local canNav = catalogReady
                std('joker-prev10', '<<', cx + 16, 206, navW, 36, 'jokerNav', -10, canNav, false, 14, '#352C31')
                std('joker-prev', '<', cx + 16 + (navW + navGap), 206, navW, 36, 'jokerNav', -1,
                    canNav, false, 14, '#352C31')
                std('joker-next', '>', cx + 16 + 2 * (navW + navGap), 206, navW, 36, 'jokerNav', 1,
                    canNav, false, 14, '#352C31')
                std('joker-next10', '>>', cx + 16 + 3 * (navW + navGap), 206, navW, 36, 'jokerNav', 10,
                    canNav, false, 14, '#352C31')

                local mode = tostring(jokers.mode or 'direct')
                local modeLabel = mode == 'ground' and 'MODE: GROUND (drop in front)' or 'MODE: DIRECT (add to run)'
                std('joker-mode', modeLabel, cx + 16, 250, inner, 36, 'jokerMode', nil, catalogReady, false, 13, '#352C31')

                local canSpawn = avail and count > 0
                button('joker-spawn', 'SPAWN SELECTED JOKER', cx + 16, 294, inner, 46, 'jokerSpawn', nil,
                    false, canSpawn, canSpawn and '#B48B49' or '#2E2930',
                    canSpawn and '#17141D' or '#6D6470', 15)

                text('Spawnable in missions only.', cx + 16, 350, inner, 13, '#E2B969')
                if not avail then
                    text(m.jokersReason or 'Jokers are not available right now.', cx + 16, 378, inner, 12,
                        '#F28B82', { wrap = true, height = 36 })
                end

                -- UNRESTRICTED JOKERS (imported mod 24, own DataTable tweak)
                local jt = type(m.dataTweaks) == 'table' and m.dataTweaks or nil
                local jtAvail = jt ~= nil and jt.available ~= false
                local jtOn = jt ~= nil and jt.unrestrictedJokers == true
                panel(cx, 404, cw, 174)
                text('UNRESTRICTED JOKERS', cx + 16, 414, 300, 15, '#E2B969')
                button('joker-unrestricted', 'UNRESTRICTED JOKERS: ' .. (jtOn and 'ON' or 'OFF'),
                    cx + 16, 442, 380, 38, 'toggleUnrestrictedJokers', nil, jtOn, jtAvail,
                    jtAvail and (jtOn and '#B48B49' or '#44363B') or '#2E2930',
                    jtAvail and (jtOn and '#17141D' or '#F4E7CA') or '#6D6470', 13)
                if jtOn and jt then
                    text((jt.jokersApplied and 'Active' or 'Waiting for Joker data') .. ' - '
                        .. tostring(jt.jokerRows or 0) .. ' rows patched.',
                        cx + 412, 452, cw - 430, 12, '#7BC47F')
                else
                    text('Unlocks shop, Gamba and loot flags.', cx + 412, 448, cw - 430, 12,
                        '#BCB1A3', { wrap = true, height = 24 })
                end
                text('Unlocks every Joker row for shop, Gamba and loot. OFF restores.',
                    cx + 16, 490, inner, 12, '#BCB1A3', { wrap = true, height = 28 })
                if not jtAvail then
                    text(m.dataTweaksReason or 'Title & Joker tweaks are not available right now.',
                        cx + 16, 540, inner, 10, '#F28B82', { wrap = true, height = 24 })
                end
            end

        elseif activeTab == 'combat' then
            -- COMBAT: 15 cheats toggles (2 columns, 8 rows) + one-shot actions.
            local cheats = m.cheats
            local toggles = (cheats and type(cheats.toggles) == 'table') and cheats.toggles or {}
            local avail = cheats ~= nil and cheats.available ~= false
            local selfRevive = m.selfRevive
            local selfReviveAvail = selfRevive ~= nil and selfRevive.available ~= false
            text('TOGGLES', cx + 4, 100, cw - 8, 12, '#8F8595')
            local colGap = 10
            local colW = math.floor((cw - colGap) / 2)
            local rowH, rowStep = 30, 34
            local gridTop = 118
            for i, def in ipairs(COMBAT_TOGGLES) do
                local col = (i - 1) % 2
                local row = math.floor((i - 1) / 2)
                local x = cx + col * (colW + colGap)
                local y = gridTop + row * rowStep
                if def.id == 'selfRevive' then
                    local on = selfRevive ~= nil and selfRevive.enabled == true
                    local enabled = selfReviveAvail
                    local label = def.label
                    local bg = enabled and (on and '#B48B49' or '#44363B') or '#2E2930'
                    local tc = enabled and (on and '#17141D' or '#F4E7CA') or '#6D6470'
                    button('cheat-selfRevive', label .. (on and ': ON' or ': OFF'), x, y, colW, rowH,
                        'toggleSelfRevive', nil, on, enabled, bg, tc, 13)
                elseif def.id == 'noFriendlyFire' then
                    local info = type(m.noFriendlyFire) == 'table' and m.noFriendlyFire or nil
                    local on = info ~= nil and info.on == true
                    local enabled = info ~= nil and info.available ~= false
                    local bg = enabled and (on and '#B48B49' or '#44363B') or '#2E2930'
                    local tc = enabled and (on and '#17141D' or '#F4E7CA') or '#6D6470'
                    button('cheat-noFriendlyFire', def.label .. (on and ': ON' or ': OFF'), x, y, colW, rowH,
                        'toggleNoFriendlyFire', nil, on, enabled, bg, tc, 13)
                elseif def.id == 'explodingHat' then
                    local info = type(m.explodingHat) == 'table' and m.explodingHat or nil
                    local mode = info and tostring(info.mode or 'off') or 'off'
                    local on = mode ~= 'off'
                    local enabled = info ~= nil and info.available ~= false
                    local modeText = mode == 'small' and 'SMALL' or (mode == 'nuke' and 'NUKE' or 'OFF')
                    local bg = enabled and (on and '#B48B49' or '#44363B') or '#2E2930'
                    local tc = enabled and (on and '#17141D' or '#F4E7CA') or '#6D6470'
                    button('cheat-explodingHat', def.label .. ': ' .. modeText, x, y, colW, rowH,
                        'cycleExplodingHat', nil, on, enabled, bg, tc, 13)
                elseif def.id == 'explosiveBullets' then
                    local info = type(m.explodingHat) == 'table' and m.explodingHat or nil
                    local mode = info and tostring(info.bulletMode or 'off') or 'off'
                    local on = mode ~= 'off'
                    local enabled = info ~= nil and info.available ~= false
                    local modeText = mode == 'small' and 'SMALL' or (mode == 'nuke' and 'NUKE' or 'OFF')
                    local bg = enabled and (on and '#B48B49' or '#44363B') or '#2E2930'
                    local tc = enabled and (on and '#17141D' or '#F4E7CA') or '#6D6470'
                    button('cheat-explosiveBullets', def.label .. ': ' .. modeText, x, y, colW, rowH,
                        'cycleExplosiveBullets', nil, on, enabled, bg, tc, 13)
                else
                    local entry = toggles[def.id]
                    if type(entry) ~= 'table' then entry = nil end
                    local label = entry and entry.label and tostring(entry.label) or def.label
                    local on = entry ~= nil and entry.on == true
                    local enabled = avail and entry ~= nil and entry.available ~= false
                    local bg = enabled and (on and '#B48B49' or '#44363B') or '#2E2930'
                    local tc = enabled and (on and '#17141D' or '#F4E7CA') or '#6D6470'
                    button('cheat-' .. def.id, label .. (on and ': ON' or ': OFF'), x, y, colW, rowH,
                        'toggleCheat', def.id, on, enabled, bg, tc, 13)
                end
            end

            text('ACTIONS', cx + 4, 404, cw - 8, 12, '#8F8595')
            local actionDefs = {
                { id = 'killAll', label = 'KILL ALL ENEMIES' },
                { id = 'heal', label = 'HEAL TO FULL' },
                { id = 'refillAmmo', label = 'REFILL AMMO' },
                { id = 'resetSpellCd', label = 'RESET SPELL COOLDOWNS' },
            }
            local actGap = 10
            local actW = math.floor((cw - actGap) / 2)
            for i, def in ipairs(actionDefs) do
                local col = (i - 1) % 2
                local row = math.floor((i - 1) / 2)
                std('cheat-action-' .. def.id, def.label, cx + col * (actW + actGap), 424 + row * 38,
                    actW, 34, 'cheatAction', def.id, avail, false, 12, '#44363B')
            end
            text('Enemies Ignore You stops enemies and blocks their damage while ON. Exploding Hat / Explosive Bullets cycle OFF / SMALL / NUKE. Unlimited Jump refills your jump charge in mid-air.',
                cx + 4, 506, cw - 8, 12, '#BCB1A3', { wrap = true, height = 40 })
            local godEntry = toggles.god
            if not avail then
                text(m.cheatsReason or 'Mod options are not available right now.', cx + 4, 560, cw - 8, 11,
                    '#F28B82', { wrap = true, height = 24 })
            elseif type(godEntry) == 'table' and godEntry.available == false
                and tostring(godEntry.reason or '') ~= '' then
                text(tostring(godEntry.reason), cx + 4, 560, cw - 8, 11,
                    '#F28B82', { wrap = true, height = 24 })
            end

        elseif activeTab == 'aimbot' then
            -- AIMBOT: master assist toggle, sliders and target toggles in two columns.
            local aim = m.aimbot
            local aimToggles = (aim and type(aim.toggles) == 'table') and aim.toggles or {}
            local avail = aim ~= nil and aim.available ~= false
            local function aimOn(id) return aimToggles[id] == true end

            local masterOn = aimOn('aimbot')
            button('aim-aimbot', 'AIM ASSIST' .. (masterOn and ': ON' or ': OFF'), cx, 100, cw, 40,
                'aimToggle', 'aimbot', masterOn, avail,
                avail and (masterOn and '#B48B49' or '#44363B') or '#2E2930',
                avail and (masterOn and '#17141D' or '#F4E7CA') or '#6D6470', 15)

            local colGap = 14
            local colW = math.floor((cw - colGap) / 2)
            local lx, rx = cx, cx + colW + colGap
            local rowH, rowStep = 34, 40
            local top = 150

            local function aimToggleButton(buttonId, toggleId, label, x, y, bw, bh, fontSize)
                local on = aimOn(toggleId)
                local enabled = avail
                local bg = enabled and (on and '#B48B49' or '#44363B') or '#2E2930'
                local tc = enabled and (on and '#17141D' or '#F4E7CA') or '#6D6470'
                button(buttonId, label .. (on and ': ON' or ': OFF'), x, y, bw, bh, 'aimToggle', toggleId,
                    on, enabled, bg, tc, fontSize or 13)
            end
            local function adjustRow(prefix, label, valueText, key, delta, y, rowEnabled)
                text(label .. ': ' .. valueText, lx + 6, y + 9, colW - 130, 13, '#F4E7CA')
                std(prefix .. '-dec', '-', lx + colW - 116, y + 3, 52, 34, 'aimAdjust',
                    { key = key, delta = -delta }, rowEnabled, false, 16, '#352C31')
                std(prefix .. '-inc', '+', lx + colW - 58, y + 3, 52, 34, 'aimAdjust',
                    { key = key, delta = delta }, rowEnabled, false, 16, '#352C31')
            end

            local mode = aim and tostring(aim.mode or 'HOLD') or 'HOLD'
            local modeLabel = 'MODE: ' .. (mode == 'ALWAYS' and 'ALWAYS' or 'HOLD AIM')
            std('aim-mode', modeLabel, lx, top, colW, rowH, 'aimCycle', 'mode', avail, false, 13, '#352C31')
            local priority = aim and tostring(aim.priority or 'SMART') or 'SMART'
            std('aim-priority', 'PRIORITY: ' .. priority, lx, top + rowStep, colW, rowH, 'aimCycle',
                'priority', avail, false, 13, '#352C31')

            local fov = aim and aim.fov
            local fovText = type(fov) == 'number' and (fmtTrim(fov, 0) .. '\194\176') or '-'
            adjustRow('aim-fov', 'FOV', fovText, 'fov', 5, top + 2 * rowStep, avail and type(fov) == 'number')

            local smooth = aim and aim.smooth
            local smoothText = type(smooth) == 'number' and (fmtTrim(smooth, 0) .. '%') or '-'
            adjustRow('aim-smooth', 'Smoothing', smoothText, 'smooth', 5, top + 3 * rowStep,
                avail and type(smooth) == 'number')

            local shootSmooth = aim and aim.shootSmooth
            local shootSmoothText = type(shootSmooth) == 'number' and (fmtTrim(shootSmooth, 0) .. '%') or '-'
            adjustRow('aim-shootsmooth', 'Shoot Smooth', shootSmoothText, 'shootSmooth', 5, top + 4 * rowStep,
                avail and type(shootSmooth) == 'number')

            local heal = aim and aim.healThreshold
            local healText = '-'
            if type(heal) == 'number' then healText = heal >= 101 and 'ALWAYS' or fmtTrim(heal, 0) end
            adjustRow('aim-heal', 'Heal Bell HP', healText, 'healThreshold', 5, top + 5 * rowStep,
                avail and type(heal) == 'number')

            local ricochets = aim and aim.ricochets
            local richText = type(ricochets) == 'number' and fmtTrim(ricochets, 0) or '-'
            adjustRow('aim-rich', 'Ricochets', richText, 'ricochets', 1, top + 6 * rowStep,
                avail and type(ricochets) == 'number')

            local switchDelay = aim and aim.switchDelay
            local switchText = type(switchDelay) == 'number'
                and (string.format('%.2f', switchDelay) .. 's') or '-'
            adjustRow('aim-switchdelay', 'Switch Delay', switchText, 'switchDelay', 0.05,
                top + 7 * rowStep, avail and type(switchDelay) == 'number')

            local breakaway = aim and aim.breakaway
            local breakText = type(breakaway) == 'number'
                and (string.format('%.1f', breakaway) .. '\194\176') or '-'
            adjustRow('aim-breakaway', 'Breakaway', breakText, 'breakaway', 0.5,
                top + 8 * rowStep, avail and type(breakaway) == 'number')

            -- Right column: target filters + effect toggles.
            local targetGap = 6
            local targetW = math.floor((colW - targetGap * 2) / 3)
            local targetDefs = {
                { id = 'enemies', label = 'ENEMIES' },
                { id = 'pigsBells', label = 'PIGS+BELLS' },
                { id = 'gifts', label = 'GIFTS' },
            }
            for i, def in ipairs(targetDefs) do
                local on = aimOn(def.id)
                local bg = avail and (on and '#B48B49' or '#44363B') or '#2E2930'
                local tc = avail and (on and '#17141D' or '#F4E7CA') or '#6D6470'
                button('aim-target-' .. def.id, def.label, rx + (i - 1) * (targetW + targetGap), top,
                    targetW, rowH, 'aimToggle', def.id, on, avail, bg, tc, 12)
            end
            aimToggleButton('aim-autocrit', 'autoCrit', 'ALL CRITS', rx, top + rowStep, colW, rowH, 13)
            aimToggleButton('aim-bowhoming', 'bowHoming', 'BOW HOMING', rx, top + 2 * rowStep, colW, rowH, 13)
            aimToggleButton('aim-richauto', 'ricochetAutoAim', 'RICOCHET AUTO-AIM', rx, top + 3 * rowStep, colW, rowH, 13)
            aimToggleButton('aim-esp', 'esp', 'ESP', rx, top + 4 * rowStep, colW, rowH, 13)
            aimToggleButton('aim-autopause', 'autoPause', 'AUTO-PAUSE', rx, top + 5 * rowStep, colW, rowH, 13)
            aimToggleButton('aim-magicbullet', 'magicBullet', 'MAGIC BULLET', rx, top + 6 * rowStep, colW, rowH, 12)
            local adsFov = type(m.aimFov) == 'table' and m.aimFov or nil
            local adsAvail = adsFov ~= nil and adsFov.available ~= false
            local adsOn = adsFov ~= nil and adsFov.on == true
            local adsLabel = adsFov and tostring(adsFov.label or 'OFF') or 'OFF'
            button('aim-adsfov', 'ADS FOV LOSS: ' .. (adsOn and adsLabel or 'OFF'),
                rx, top + 7 * rowStep, colW, rowH, 'aimFovCycle', nil, adsOn, adsAvail,
                adsAvail and (adsOn and '#B48B49' or '#44363B') or '#2E2930',
                adsAvail and (adsOn and '#17141D' or '#F4E7CA') or '#6D6470', 12)
            text('Magic Bullet redirects shots to the nearest enemy in the FOV circle.',
                cx + 4, 508, cw - 8, 12, '#BCB1A3', { wrap = true, height = 24 })

            local statusY = 548
            if aim and aim.targetName ~= nil and tostring(aim.targetName) ~= '' then
                text('TARGET: ' .. tostring(aim.targetName), cx + 4, statusY, cw - 8, 13, '#E2B969')
                statusY = statusY + 22
            end
            if not avail then
                text(m.aimbotReason or 'Aimbot is not available right now.', cx + 4, statusY, cw - 8, 12,
                    '#F28B82', { wrap = true, height = 34 })
            end

        elseif activeTab == 'movement' then
            -- MOVEMENT: Noclip section (unchanged behavior/copy) + FUN cheat values.
            local cheats = m.cheats
            local values = (cheats and type(cheats.values) == 'table') and cheats.values or {}
            local cheatsToggles = (cheats and type(cheats.toggles) == 'table') and cheats.toggles or {}
            local avail = cheats ~= nil and cheats.available ~= false
            local colGap = 14
            local colW = math.floor((cw - colGap) / 2)
            local lx, rx = cx, cx + colW + colGap
            local panelH = 380

            -- NOCLIP (free camera)
            panel(lx, 100, colW, panelH)
            text('NOCLIP', lx + 14, 108, colW - 28, 16, '#E2B969')
            button('toggleNoclip', m.noclip and 'NOCLIP: ON' or 'NOCLIP: OFF', lx + 14, 134, colW - 28, 40,
                'toggleNoclip', nil, m.noclip, m.noclip or m.noclipAvailable,
                m.noclip and '#B48B49' or (m.noclipAvailable and '#44363B' or '#2E2930'),
                m.noclip and '#17141D' or (m.noclipAvailable and '#F4E7CA' or '#6D6470'), 13)
            if m.noclip or m.noclipAvailable then
                local speedValue = tonumber(m.noclipSpeed) or Noclip.getSpeedMultiplier() or 5
                text(string.format('Free camera: %.0fx speed.', speedValue),
                    lx + 14, 180, colW - 28, 12, '#F4E7CA')
                text('Mouse look | W A S D | R 2x', lx + 14, 200, colW - 28, 12, '#F4E7CA')
                text(string.format('DEFAULT SPEED PRESET: %.0fx (shared)', speedValue),
                    lx + 14, 250, colW - 28, 11, '#E2B969')
                local presets = (type(m.noclipSpeedPresets) == 'table') and m.noclipSpeedPresets
                    or Noclip.SPEED_PRESETS
                local presetGap = 5
                local presetW = math.floor((colW - 28 - presetGap * (#presets - 1)) / #presets)
                for i, preset in ipairs(presets) do
                    std('noclip-speed-' .. tostring(preset), string.format('%.0fx', preset),
                        lx + 14 + (i - 1) * (presetW + presetGap), 268, presetW, 30,
                        'noclipSpeed', preset, true, speedValue == preset, 12, '#352C31')
                end
                local combatOn = m.combatNoclip == true
                local combatEnabled = combatOn or m.combatNoclipAvailable ~= false
                button('noclip-combat', combatOn and 'COMBAT NOCLIP: ON' or 'COMBAT NOCLIP: OFF',
                    lx + 14, 310, colW - 28, 38, 'toggleNoclipCombat', nil, combatOn, combatEnabled,
                    combatEnabled and (combatOn and '#B48B49' or '#44363B') or '#2E2930',
                    combatEnabled and (combatOn and '#17141D' or '#F4E7CA') or '#6D6470', 13)
                text('Fly as your character with weapons, spells and HUD active.',
                    lx + 14, 356, colW - 28, 12, '#F4E7CA', { wrap = true, height = 30 })
                text('W A S D move | Space up | Ctrl down | R 2x',
                    lx + 14, 390, colW - 28, 12, '#BCB1A3', { wrap = true, height = 24 })
                if not combatEnabled then
                    text(m.combatNoclipReason or '', lx + 14, 424, colW - 28, 10, '#F28B82',
                        { wrap = true, height = 30 })
                else
                    text('Hotkey: ' .. (m.combatKeyLabel or 'Unbound'),
                        lx + 14, 424, colW - 28, 11, '#BCB1A3')
                end
            else
                text(m.noclipReason or 'Enter a game or session first.', lx + 14, 190,
                    colW - 28, 13, '#F4E7CA', { wrap = true, height = 60 })
            end

            -- MOVEMENT VALUES
            panel(rx, 100, colW, panelH)
            text('MOVEMENT VALUES', rx + 14, 108, colW - 28, 16, '#E2B969')
            local function moveRow(y, prefix, label, valueText, key, delta, rowEnabled)
                text(label .. ': ' .. valueText, rx + 14, y + 8, colW - 208, 13, '#F4E7CA')
                std(prefix .. '-dec', '-', rx + colW - 190, y, 50, 36, 'cheatAdjust',
                    { key = key, delta = -delta }, rowEnabled, false, 15, '#352C31')
                std(prefix .. '-inc', '+', rx + colW - 136, y, 50, 36, 'cheatAdjust',
                    { key = key, delta = delta }, rowEnabled, false, 15, '#352C31')
                std(prefix .. '-reset', 'RESET', rx + colW - 82, y, 68, 36, 'cheatReset', key,
                    rowEnabled, false, 11, '#352C31')
            end

            local runSpeed = values.runSpeed
            local runSpeedText = type(runSpeed) == 'number' and ('x' .. fmtTrim(runSpeed, 2)) or '-'
            moveRow(132, 'move-speed', 'Run Speed', runSpeedText, 'runSpeed', 0.5,
                avail and type(runSpeed) == 'number')

            local jump = values.jump
            local jumpText = type(jump) == 'number' and ('x' .. fmtTrim(jump, 2)) or '-'
            moveRow(174, 'move-jump', 'Jump Height', jumpText, 'jump', 0.25,
                avail and type(jump) == 'number')

            local lowGravity = cheatsToggles.lowGravity
            if type(lowGravity) ~= 'table' then lowGravity = nil end
            local lowGravityLabel = lowGravity and lowGravity.label and tostring(lowGravity.label) or 'Low Gravity'
            local lowGravityOn = lowGravity ~= nil and lowGravity.on == true
            local lowGravityEnabled = avail and lowGravity ~= nil and lowGravity.available ~= false
            button('cheat-lowGravity', lowGravityLabel .. (lowGravityOn and ': ON' or ': OFF'),
                rx + 14, 216, colW - 28, 36, 'toggleCheat', 'lowGravity', lowGravityOn, lowGravityEnabled,
                lowGravityEnabled and (lowGravityOn and '#B48B49' or '#44363B') or '#2E2930',
                lowGravityEnabled and (lowGravityOn and '#17141D' or '#F4E7CA') or '#6D6470', 13)

            local slowMotion = values.slowMotion
            local slowMotionText = '-'
            if type(slowMotion) == 'number' then
                local percent = slowMotion <= 1 and slowMotion * 100 or slowMotion
                slowMotionText = fmtTrim(percent, 2) .. '%'
            end
            moveRow(262, 'move-slow', 'Slow Motion', slowMotionText, 'slowMotion', 10,
                avail and type(slowMotion) == 'number')

            local youNormal = cheatsToggles.youNormalSpeed
            local youOn = type(youNormal) == 'table' and youNormal.on == true
            local youEnabled = avail and type(youNormal) == 'table' and youNormal.available ~= false
            button('cheat-youNormalSpeed', 'YOU AT NORMAL SPEED' .. (youOn and ': ON' or ': OFF'),
                rx + 14, 304, colW - 28, 36, 'toggleCheat', 'youNormalSpeed', youOn, youEnabled,
                youEnabled and (youOn and '#B48B49' or '#44363B') or '#2E2930',
                youEnabled and (youOn and '#17141D' or '#F4E7CA') or '#6D6470', 12)
            text('Slow Motion slows the world; You at Normal Speed keeps you fast.',
                rx + 14, 348, colW - 28, 12, '#BCB1A3', { wrap = true, height = 24 })
            if not avail then
                text(m.cheatsReason or 'Mod options are not available right now.', rx + 14, 382, colW - 28,
                    12, '#F28B82', { wrap = true, height = 30 })
            end

            -- JETPACK DELUXE (imported mod 120, own Lua implementation)
            local jet = type(m.jetpack) == 'table' and m.jetpack or nil
            local jetAvail = jet ~= nil and jet.available ~= false
            local jetOn = jet ~= nil and jet.on == true
            local jetSpeed = jet and tonumber(jet.cruiseSpeed) or 1500
            panel(cx, 492, cw, 112)
            text('JETPACK DELUXE', cx + 14, 500, cw - 28, 15, '#E2B969')
            button('jetpack-toggle', 'JETPACK DELUXE' .. (jetOn and ': ON' or ': OFF'),
                cx + 14, 528, 224, 36, 'jetpackToggle', nil, jetOn, jetAvail,
                jetAvail and (jetOn and '#B48B49' or '#44363B') or '#2E2930',
                jetAvail and (jetOn and '#17141D' or '#F4E7CA') or '#6D6470', 13)
            button('jetpack-spawn', 'SPAWN JETPACK',
                cx + 246, 528, 156, 36, 'jetpackSpawn', nil, false, jetAvail,
                jetAvail and '#44363B' or '#2E2930',
                jetAvail and '#F4E7CA' or '#6D6470', 13)
            text('Cruise Speed: ' .. tostring(jetSpeed), cx + 414, 536, 160, 13, '#F4E7CA')
            std('jetpack-speed-dec', '-', cx + cw - 190, 528, 50, 36, 'jetpackAdjust',
                { key = 'cruiseSpeed', delta = -100 }, jetAvail, false, 15, '#352C31')
            std('jetpack-speed-inc', '+', cx + cw - 136, 528, 50, 36, 'jetpackAdjust',
                { key = 'cruiseSpeed', delta = 100 }, jetAvail, false, 15, '#352C31')
            if jetAvail then
                text('Momentum, 4-way air control and infinite fuel. Equip the Jetpack.',
                    cx + 14, 566, cw - 28, 12, '#BCB1A3', { wrap = true, height = 24 })
            else
                text(m.jetpackReason or 'Jetpack Deluxe is not available right now.', cx + 14, 566, cw - 28,
                    10, '#F28B82', { wrap = true, height = 32 })
            end

            -- AUTO BHOP DASH (imported mod 39, own Lua implementation)
            local bhop = type(m.autoBhop) == 'table' and m.autoBhop or nil
            local bhopAvail = bhop ~= nil and bhop.available ~= false
            local bhopOn = bhop ~= nil and bhop.enabled == true
            local bhopInterval = bhop and tonumber(bhop.interval) or 0.20
            panel(cx, 610, cw, 52)
            button('autobhop-toggle', 'AUTO BHOP DASH (HOLD LEFT SHIFT)' .. (bhopOn and ': ON' or ': OFF'),
                cx + 14, 618, 360, 36, 'autoBhopToggle', nil, bhopOn, bhopAvail,
                bhopAvail and (bhopOn and '#B48B49' or '#44363B') or '#2E2930',
                bhopAvail and (bhopOn and '#17141D' or '#F4E7CA') or '#6D6470', 12)
            text(string.format('Dash interval: %.2f s', bhopInterval), cx + 390, 626, 170, 12, '#F4E7CA')
            std('autobhop-interval-dec', '-', cx + cw - 190, 618, 50, 36, 'autoBhopAdjust',
                { key = 'interval', delta = -0.05 }, bhopAvail, false, 15, '#352C31')
            std('autobhop-interval-inc', '+', cx + cw - 136, 618, 50, 36, 'autoBhopAdjust',
                { key = 'interval', delta = 0.05 }, bhopAvail, false, 15, '#352C31')


        elseif activeTab == 'character' then
            -- CHARACTER: camera/player values, appearance, skins & titles, speedometer.
            local cheats = m.cheats
            local values = (cheats and type(cheats.values) == 'table') and cheats.values or {}
            local cheatsToggles = (cheats and type(cheats.toggles) == 'table') and cheats.toggles or {}
            local cheatsAvail = cheats ~= nil and cheats.available ~= false
            local world = m.world
            local worldAvail = world ~= nil and world.available ~= false
            local worldToggles = (world and type(world.toggles) == 'table') and world.toggles or {}
            local colGap = 14
            local colW = math.floor((cw - colGap) / 2)
            local lx, rx = cx, cx + colW + colGap
            local inner = colW - 28

            -- Left: camera and player combat values.
            panel(lx, 100, colW, 244)
            text('CAMERA & PLAYER', lx + 14, 108, inner, 15, '#E2B969')
            local function adjustRow(baseX, y, prefix, label, valueText, key, delta, rowEnabled)
                text(label .. ': ' .. valueText, baseX + 14, y + 8, inner - 160, 12, '#F4E7CA')
                std(prefix .. '-dec', '-', baseX + colW - 148, y, 36, 34, 'cheatAdjust',
                    { key = key, delta = -delta }, rowEnabled, false, 15, '#352C31')
                std(prefix .. '-inc', '+', baseX + colW - 108, y, 36, 34, 'cheatAdjust',
                    { key = key, delta = delta }, rowEnabled, false, 15, '#352C31')
                std(prefix .. '-reset', 'RESET', baseX + colW - 70, y, 56, 34, 'cheatReset', key,
                    rowEnabled, false, 10, '#352C31')
            end

            local tpToggle = cheatsToggles.thirdPerson
            local tpOn = type(tpToggle) == 'table' and tpToggle.on == true
            local tpEnabled = cheatsAvail and type(tpToggle) == 'table' and tpToggle.available ~= false
            button('cheat-thirdPerson', 'THIRD PERSON' .. (tpOn and ': ON' or ': OFF'),
                lx + 14, 132, inner, 34, 'toggleCheat', 'thirdPerson', tpOn, tpEnabled,
                tpEnabled and (tpOn and '#B48B49' or '#44363B') or '#2E2930',
                tpEnabled and (tpOn and '#17141D' or '#F4E7CA') or '#6D6470', 12)

            local tpDist = values.thirdPersonDistance
            local tpText = type(tpDist) == 'number' and (fmtTrim(tpDist, 1) .. ' m') or '-'
            adjustRow(lx, 174, 'fun-tpdist', 'Third Person Dist', tpText, 'thirdPersonDistance', 0.5,
                cheatsAvail and type(tpDist) == 'number')

            local fov = values.fov
            local fovText = type(fov) == 'number' and (fmtTrim(fov, 0) .. '\194\176') or '-'
            adjustRow(lx, 216, 'fun-fov', 'Field of View', fovText, 'fov', 5,
                cheatsAvail and type(fov) == 'number')

            local damage = values.damage
            local damageText = type(damage) == 'number' and ('x' .. fmtTrim(damage, 2)) or '-'
            adjustRow(lx, 258, 'fun-damage', 'Damage', damageText, 'damage', 0.5,
                cheatsAvail and type(damage) == 'number')

            text('Third Person, FOV and Damage apply live.',
                lx + 14, 304, inner, 11, '#BCB1A3', { wrap = true, height = 22 })
            if not cheatsAvail then
                text(m.cheatsReason or 'Mod options are not available right now.', lx + 14, 322, inner, 10,
                    '#F28B82', { wrap = true, height = 20 })
            end

            -- Right: appearance and visual effects.
            panel(rx, 100, colW, 244)
            text('APPEARANCE & EFFECTS', rx + 14, 108, inner, 15, '#E2B969')
            local size = values.size
            local sizeText = type(size) == 'number' and ('x' .. fmtTrim(size, 2)) or '-'
            adjustRow(rx, 132, 'char-size', 'Player Size', sizeText, 'size', 0.25,
                cheatsAvail and type(size) == 'number')

            local function charWorldToggle(id, label, y)
                local entry = worldToggles[id]
                local info = type(entry) == 'table' and entry or nil
                local isAvailable = worldAvail and info ~= nil and info.available ~= false
                local on = info ~= nil and info.on == true
                local caption = label .. (isAvailable and (on and ': ON' or ': OFF') or ': N/A')
                button('cheat-' .. id, caption, rx + 14, y, inner, 34, 'worldToggle', id,
                    on, isAvailable, isAvailable and (on and '#B48B49' or '#44363B') or '#2E2930',
                    isAvailable and (on and '#17141D' or '#F4E7CA') or '#6D6470', 12)
                if info and info.available == false and info.reason and info.reason ~= '' then
                    text(info.reason, rx + 14, y + 36, inner, 10, '#8F8595', { wrap = true, height = 22 })
                end
            end
            charWorldToggle('giantHeads', 'GIANT HEADS', 174)
            charWorldToggle('rainbowTrail', 'RAINBOW TRAIL', 242)
            text('Rainbow Trail tints bullets. Giant Heads unavailable on this build.',
                rx + 14, 310, inner, 10, '#BCB1A3', { wrap = true, height = 22 })

            -- COSMETICS: unlock character skins, mount skins and titles; browse names.
            local dt = type(m.dataTweaks) == 'table' and m.dataTweaks or {}
            local dtAvail = dt.available ~= false
            local skinsOn = dt.unlockSkins == true
            local mountsOn = dt.unlockMounts == true
            local titlesOn = dt.freeTitles == true
            local skinNames = type(dt.skinNames) == 'table' and dt.skinNames or {}
            local mountNames = type(dt.mountNames) == 'table' and dt.mountNames or {}
            local titleNames = type(dt.titleNames) == 'table' and dt.titleNames or {}
            local browse = type(S.cosmeticBrowse) == 'table' and S.cosmeticBrowse or {}
            local function cosmeticRow(y, kind, label, on, names, countLabel)
                button('cosmetic-' .. kind, label .. ': ' .. (on and 'ON' or 'OFF'),
                    cx + 14, y, 252, 32, 'cosmeticToggle', kind, on, dtAvail,
                    dtAvail and (on and '#B48B49' or '#44363B') or '#2E2930',
                    dtAvail and (on and '#17141D' or '#F4E7CA') or '#6D6470', 12)
                local listOk = dtAvail and #names > 0
                std('cosmetic-' .. kind .. '-prev', '<', cx + 274, y, 32, 32, 'cosmeticBrowse',
                    { kind = kind, delta = -1 }, listOk and #names > 1, false, 14, '#352C31')
                std('cosmetic-' .. kind .. '-next', '>', cx + cw - 46, y, 32, 32, 'cosmeticBrowse',
                    { kind = kind, delta = 1 }, listOk and #names > 1, false, 14, '#352C31')
                local caption
                if listOk then
                    local index = math.max(1, math.min(#names, tonumber(browse[kind]) or 1))
                    caption = string.format('%d/%d  %s', index, #names, tostring(names[index]))
                else
                    caption = countLabel .. ' - list loads when the game data is ready'
                end
                text(caption, cx + 314, y + 8, cw - 314 - 60, 12, '#F4E7CA')
            end
            panel(cx, 354, cw, 216)
            text('CHARACTER SKINS, MOUNTS & TITLES', cx + 14, 360, cw - 28, 14, '#E2B969')
            cosmeticRow(384, 'skins', 'UNLOCK ALL SKINS', skinsOn, skinNames, 'Character skins')
            cosmeticRow(424, 'mounts', 'UNLOCK ALL MOUNT SKINS', mountsOn, mountNames, 'Mount skins')
            cosmeticRow(464, 'titles', 'FREE TITLES', titlesOn, titleNames, 'Titles')
            if dtAvail then
                text('Unlocks are free to claim in the game menus (customization / titles). Use < > to browse names.',
                    cx + 14, 504, cw - 28, 11, '#BCB1A3', { wrap = true, height = 20 })
            else
                text(dt.reason ~= '' and tostring(dt.reason)
                    or (m.dataTweaksReason or 'Cosmetic data is not available right now.'),
                    cx + 14, 504, cw - 28, 11, '#F28B82', { wrap = true, height = 32 })
            end

            -- SPEEDOMETER HUD (own passive overlay)
            local spd = type(m.speedometer) == 'table' and m.speedometer or nil
            local spdAvail = spd ~= nil and spd.available ~= false
            local spdOn = spd ~= nil and spd.enabled == true
            local spdUnit = spd and tostring(spd.unitLabel or 'km/h') or 'km/h'
            local spdLayout = spd and tostring(spd.layoutLabel or 'Speed / Avg / Max') or 'Speed / Avg / Max'
            panel(cx, 578, cw, 92)
            text('SPEEDOMETER HUD', cx + 14, 584, cw - 28, 14, '#E2B969')
            button('speedometer-toggle', 'SPEEDOMETER: ' .. (spdOn and 'ON' or 'OFF'),
                cx + 14, 606, 250, 32, 'speedometerToggle', nil, spdOn, spdAvail,
                spdAvail and (spdOn and '#B48B49' or '#44363B') or '#2E2930',
                spdAvail and (spdOn and '#17141D' or '#F4E7CA') or '#6D6470', 12)
            std('speedometer-unit', 'UNITS: ' .. spdUnit, cx + 278, 606, 160, 32,
                'speedometerUnit', nil, spdAvail, false, 11, '#352C31')
            std('speedometer-layout', 'LAYOUT: ' .. spdLayout, cx + 452, 606, 280, 32,
                'speedometerLayout', nil, spdAvail, false, 11, '#352C31')
            local spdMult = spd and tonumber(spd.unitMultiplier) or 1
            local spdCur = spd and tonumber(spd.currentSpeed) or 0
            local spdAvg = spd and tonumber(spd.averageSpeed) or spdCur
            local spdMax = spd and tonumber(spd.maxSpeed) or 0
            if spdAvail then
                text(string.format('Current: %.0f %s  |  Avg: %.0f  |  Max: %.0f  (shown in missions, bottom-right)',
                    spdCur * spdMult, spdUnit, spdAvg * spdMult, spdMax * spdMult),
                    cx + 14, 644, cw - 28, 12, '#F4E7CA')
            else
                text(m.speedometerReason or 'Speedometer is not available right now.',
                    cx + 14, 644, cw - 28, 10, '#F28B82', { wrap = true, height = 22 })
            end

        elseif activeTab == 'world' then
            -- WORLD: time of day, weather, map reveal and storm event.
            local world = m.world
            local worldAvail = world ~= nil and world.available ~= false
            local weather = world and tostring(world.weather or 'normal') or 'normal'
            local tod = world and tostring(world.timeOfDay or 'default') or 'default'
            local cm = m.cheatMenu
            local cmAvail = cm ~= nil and cm.available ~= false
            local colGap = 14
            local colW = math.floor((cw - colGap) / 2)
            local lx, rx = cx, cx + colW + colGap
            local inner = colW - 28

            panel(lx, 100, colW, 380)
            text('TIME OF DAY', lx + 14, 108, inner, 15, '#E2B969')
            local todDefs = { { id = 'day', label = 'DAY' }, { id = 'dusk', label = 'DUSK' },
                { id = 'night', label = 'NIGHT' }, { id = 'default', label = 'DEFAULT' } }
            local todGap = 6
            local todW = math.floor((inner - todGap * (#todDefs - 1)) / #todDefs)
            for i, def in ipairs(todDefs) do
                std('world-tod-' .. def.id, def.label, lx + 14 + (i - 1) * (todW + todGap), 132,
                    todW, 34, 'worldTime', def.id, worldAvail, tod == def.id, 12, '#352C31')
            end
            text('WEATHER', lx + 14, 180, inner, 15, '#E2B969')
            local weatherDefs = { { id = 'normal', label = 'NORMAL' }, { id = 'rain', label = 'RAIN' },
                { id = 'storm', label = 'STORM' }, { id = 'fog', label = 'FOG' }, { id = 'clear', label = 'CLEAR' } }
            local wGap = 4
            local wW = math.floor((inner - wGap * (#weatherDefs - 1)) / #weatherDefs)
            for i, def in ipairs(weatherDefs) do
                std('world-weather-' .. def.id, def.label, lx + 14 + (i - 1) * (wW + wGap), 204,
                    wW, 34, 'worldWeather', def.id, worldAvail, weather == def.id, 10, '#352C31')
            end
            local function modeLabel(textValue, fallback)
                local value = tostring(textValue or fallback)
                return value:sub(1, 1):upper() .. value:sub(2)
            end
            text('Current sky: ' .. modeLabel(tod, 'default') .. ' / ' .. modeLabel(weather, 'normal'),
                lx + 14, 250, inner, 13, '#F4E7CA')
            button('world-reset', 'RESTORE ORIGINAL SKY', lx + 14, 276, inner, 36, 'worldReset', nil,
                false, worldAvail, '#5A3C2F', '#F4E7CA', 12)
            text('Changes sun, fog and lighting.', lx + 14, 326,
                inner, 12, '#BCB1A3', { wrap = true, height = 24 })
            if not worldAvail then
                text(m.worldReason or 'Atmosphere is not available in this world.', lx + 14, 414,
                    inner, 11, '#F28B82', { wrap = true, height = 32 })
            end

            panel(rx, 100, colW, 380)
            text('WORLD CONTROLS', rx + 14, 108, inner, 15, '#E2B969')
            std('world-reveal-map', 'REVEAL MAP', rx + 14, 136, inner, 38, 'cheatMenu', 'revealMap',
                cmAvail, false, 13, '#44363B')
            std('world-storm-start', 'START STORM EVENT', rx + 14, 184, inner, 38, 'cheatMenu', 'startStorm',
                cmAvail, false, 13, '#44363B')
            std('world-storm-stop', 'STOP STORM EVENT', rx + 14, 232, inner, 36, 'cheatMenu', 'stopStorm',
                cmAvail, false, 12, '#5A3C2F')
            text('Reveal Map and Storm Event are mission-only.',
                rx + 14, 282, inner, 12, '#F4E7CA', { wrap = true, height = 24 })
            if not cmAvail then
                text(m.cheatMenuReason or 'Mission controls are not available right now.', rx + 14, 410,
                    inner, 11, '#F28B82', { wrap = true, height = 30 })
            end

            -- AUTO GRABBER (imported mod 34, own Lua implementation)
            local ag = type(m.autoGrab) == 'table' and m.autoGrab or nil
            local agAvail = ag ~= nil and ag.available ~= false
            local agOn = ag ~= nil and ag.enabled == true
            local agOpts = (ag and type(ag.options) == 'table') and ag.options or {}
            local agRadius = ag and tonumber(ag.radius) or 1000
            panel(cx, 486, colW, 176)
            text('AUTO GRABBER', cx + 14, 494, 170, 15, '#E2B969')
            text('Grabbed: ' .. tostring(ag and ag.grabbedTotal or 0), cx + 190, 497, colW - 204, 11, '#BCB1A3')
            button('autograb-toggle', 'AUTO GRABBER: ' .. (agOn and 'ON' or 'OFF'),
                cx + 14, 520, 190, 32, 'autoGrabToggle', nil, agOn, agAvail,
                agAvail and (agOn and '#B48B49' or '#44363B') or '#2E2930',
                agAvail and (agOn and '#17141D' or '#F4E7CA') or '#6D6470', 12)
            text('Radius: ' .. tostring(agRadius), cx + 216, 528, colW - 300, 12, '#F4E7CA')
            std('autograb-radius-dec', '-', cx + colW - 78, 520, 32, 32, 'autoGrabRadius',
                -100, agAvail, false, 15, '#352C31')
            std('autograb-radius-inc', '+', cx + colW - 42, 520, 32, 32, 'autoGrabRadius',
                100, agAvail, false, 15, '#352C31')
            local agCatDefs = { { id = 'chests', label = 'CHESTS' }, { id = 'ammo', label = 'AMMO' }, { id = 'goldOre', label = 'GOLD ORE' } }
            local agCatW = math.floor((inner - 8) / 3)
            for i, def in ipairs(agCatDefs) do
                local on = agOpts[def.id] == true
                std('autograb-cat-' .. def.id, def.label .. (on and ': ON' or ': OFF'),
                    cx + 14 + (i - 1) * (agCatW + 4), 562, agCatW, 30, 'autoGrabCategory', def.id,
                    agAvail, on, 10, '#352C31')
            end
            if agAvail then
                text('Opens nearby chests, ammo and gold ore.',
                    cx + 14, 600, inner, 12, '#BCB1A3', { wrap = true, height = 24 })
            else
                text(m.autoGrabReason or 'Auto Grabber is not available right now.',
                    cx + 14, 600, inner, 10, '#F28B82', { wrap = true, height = 44 })
            end

            -- MORE ENEMIES (imported mod 29, own Lua runtime scaling)
            local me = type(m.moreEnemies) == 'table' and m.moreEnemies or nil
            local meAvail = me ~= nil and me.available ~= false
            local meMult = me and tonumber(me.multiplier) or 1
            panel(rx, 486, colW, 176)
            text('MORE ENEMIES', rx + 14, 494, colW - 28, 15, '#E2B969')
            local mePresets = { 1, 2, 3, 4, 5, 10 }
            local meGap = 4
            local meW = math.floor((inner - meGap * (#mePresets - 1)) / #mePresets)
            for i, mult in ipairs(mePresets) do
                std('moreenemies-' .. tostring(mult), 'x' .. tostring(mult),
                    rx + 14 + (i - 1) * (meW + meGap), 520, meW, 32, 'moreEnemiesPreset',
                    mult, meAvail, meMult == mult, 11, '#352C31')
            end
            if meAvail then
                text('Scales spawn counts and speeds up delays (host-side).',
                    rx + 14, 560, inner, 12, '#BCB1A3', { wrap = true, height = 24 })
                local meStatus, meColor
                if meMult <= 1 then
                    meStatus, meColor = 'OFF (x1) - vanilla spawn counts.', '#BCB1A3'
                elseif me and me.applied then
                    meStatus = string.format('Active x%d on %d object(s), %d spawn array(s).',
                        meMult, tonumber(me.patchedObjects) or 0, tonumber(me.patchedArrays) or 0)
                    meColor = '#7BC47F'
                else
                    meStatus = tostring(me and me.reason or 'Waiting for event blueprints...')
                    meColor = '#E2B969'
                end
                text(meStatus, rx + 14, 592, inner, 11, meColor, { wrap = true, height = 28 })
            else
                text(m.moreEnemiesReason or 'More Enemies is not available right now.',
                    rx + 14, 560, inner, 10, '#F28B82', { wrap = true, height = 44 })
            end

        elseif activeTab == 'mission' then
            -- MISSION: equivalents of the built-in cheat menu mission/combat actions.
            local cm = m.cheatMenu
            local cmAvail = cm ~= nil and cm.available ~= false
            local inMission = cm ~= nil and cm.inMission == true
            local colGap = 14
            local colW = math.floor((cw - colGap) / 2)
            local lx, rx = cx, cx + colW + colGap
            local inner = colW - 28

            panel(lx, 100, colW, 380)
            text('MISSION CONTROLS', lx + 14, 108, inner, 15, '#E2B969')
            text(inMission and 'Status: mission active' or 'Status: not in a mission (enter a mission first)',
                lx + 14, 132, inner, 11, inMission and '#7BC47F' or '#E2B969')
            std('mission-finish-objective', 'FINISH OBJECTIVE', lx + 14, 158, inner, 36, 'cheatMenu',
                'finishObjective', cmAvail, false, 13, '#44363B')
            std('mission-extraction', 'CALL EXTRACTION', lx + 14, 200, inner, 36, 'cheatMenu',
                'callExtraction', cmAvail, false, 13, '#44363B')
            std('mission-spawn-boss', 'SPAWN BOSS', lx + 14, 242, inner, 36, 'cheatMenu',
                'spawnBoss', cmAvail, false, 13, '#44363B')
            std('mission-spawn-modifier', 'SPAWN MODIFIER', lx + 14, 284, inner, 36, 'cheatMenu',
                'spawnModifier', cmAvail, false, 13, '#44363B')
            std('mission-endgame', 'END MISSION (WIN)', lx + 14, 326, inner, 36, 'cheatMenu',
                'endGameWin', cmAvail, false, 13, '#5A3C2F')
            if not cmAvail then
                text(m.cheatMenuReason or 'Mission controls are not available right now.',
                    lx + 14, 374, inner, 11, '#F28B82', { wrap = true, height = 30 })
            end

            panel(rx, 100, colW, 380)
            text('RESOURCES & WORLD', rx + 14, 108, inner, 15, '#E2B969')
            std('mission-uranium', 'ADD 10 URANIUM', rx + 14, 136, inner, 38, 'cheatMenu',
                'addUranium', cmAvail, false, 13, '#44363B')
            local uranium = cm and cm.uranium
            text('Uranium picked up: ' .. (type(uranium) == 'number' and fmtTrim(uranium, 0) or '-'),
                rx + 14, 180, inner, 12, '#F4E7CA')
            std('mission-disturbance', 'ADD DISTURBANCE LEVEL', rx + 14, 208, inner, 36, 'cheatMenu',
                'addDisturbance', cmAvail, false, 12, '#44363B')
            std('mission-return', 'RETURN TO SALOON', rx + 14, 250, inner, 36, 'cheatMenu',
                'returnToLobby', cmAvail, false, 12, '#5A3C2F')

            -- MISSION ITEM DROP LOOP: drops the three mission HUD pickups
            -- (Gold, Souls, Uranium) on the ground around the player, where the
            -- game's own pickup logic collects them. Nothing is added directly.
            local drop = m.dropLoop
            local dropAvail = drop ~= nil and drop.available ~= false
            local dropActive = drop ~= nil and drop.active == true
            local dropInMission = drop ~= nil and drop.inMission == true
            local dropItems = (drop and type(drop.items) == 'table') and drop.items or {}
            local dropSel = {}
            for _, item in ipairs(dropItems) do dropSel[item.id] = item.selected == true end
            local dropInterval = tonumber(drop and drop.interval) or 0.30
            local dropAmount = tonumber(drop and drop.amount) or 1
            local dropTotal = tonumber(drop and drop.dropped) or 0
            local dropCounts = (drop and type(drop.counts) == 'table') and drop.counts or {}
            panel(cx, 486, cw, 170)
            text('MISSION ITEM DROP LOOP', cx + 14, 492, 280, 15, '#E2B969')
            local dropStatus, dropStatusColor
            if not dropAvail then
                dropStatus = tostring(m.dropLoopReason or 'Item drops are not available right now.')
                dropStatusColor = '#F28B82'
            elseif dropActive then
                dropStatus = string.format('DROPPING - %d dropped (Gold %d, Souls %d, Uranium %d)', dropTotal,
                    tonumber(dropCounts.gold) or 0, tonumber(dropCounts.souls) or 0, tonumber(dropCounts.uranium) or 0)
                dropStatusColor = '#7BC47F'
            elseif not dropInMission then
                dropStatus = tostring(drop.reason or 'Enter a mission first (pickups only drop during a mission).')
                dropStatusColor = '#E2B969'
            else
                dropStatus = string.format('Idle - %d dropped this session', dropTotal)
                dropStatusColor = '#BCB1A3'
            end
            text(dropStatus, cx + 290, 496, cw - 304, 12, dropStatusColor)

            local dropItemDefs = dropItems
            if #dropItemDefs == 0 then
                dropItemDefs = { { id = 'gold', label = 'Gold' }, { id = 'souls', label = 'Souls' }, { id = 'uranium', label = 'Uranium' } }
            end
            local dropItemW = 150
            for i, item in ipairs(dropItemDefs) do
                local on = dropSel[item.id] == true
                std('drop-item-' .. tostring(item.id), string.upper(tostring(item.label)) .. (on and ': ON' or ': OFF'),
                    cx + 14 + (i - 1) * (dropItemW + 8), 520, dropItemW, 34, 'dropItemToggle', item.id,
                    dropAvail, on, 12, '#352C31')
            end
            button('drop-loop-toggle', dropActive and 'DROP LOOP: ON' or 'DROP LOOP: OFF',
                cx + cw - 14 - 260, 518, 260, 38, 'dropLoopToggle', nil, dropActive,
                dropAvail and (dropActive or dropInMission),
                dropActive and '#B48B49' or '#5A3C2F', dropActive and '#17141D' or '#F4E7CA', 14)

            text(string.format('Drop every: %.2f s', dropInterval), cx + 14, 570, 160, 13, '#F4E7CA')
            std('drop-interval-dec', '-', cx + 176, 562, 44, 32, 'dropAdjust',
                { key = 'interval', delta = -0.05 }, dropAvail, false, 15, '#352C31')
            std('drop-interval-inc', '+', cx + 224, 562, 44, 32, 'dropAdjust',
                { key = 'interval', delta = 0.05 }, dropAvail, false, 15, '#352C31')

            text(string.format('Amount per drop: %d', dropAmount), cx + 476, 570, 180, 13, '#F4E7CA')
            std('drop-amount-dec', '-', cx + 660, 562, 44, 32, 'dropAdjust',
                { key = 'amount', delta = -1 }, dropAvail, false, 15, '#352C31')
            std('drop-amount-inc', '+', cx + 708, 562, 44, 32, 'dropAdjust',
                { key = 'amount', delta = 1 }, dropAvail, false, 15, '#352C31')
            for i, preset in ipairs({ 1, 2, 5, 10 }) do
                std('drop-amount-' .. tostring(preset), tostring(preset), cx + 758 + (i - 1) * 44, 562, 40, 32,
                    'dropAmountPreset', preset, dropAvail, dropAmount == preset, 12, '#352C31')
            end
            text('Spawns real pickups at your feet; mission only.',
                cx + 14, 600, cw - 28, 12, '#BCB1A3', { wrap = true, height = 24 })

        elseif activeTab == 'players' then
            -- PLAYERS: co-op session player list + player-targeted actions (Players module).
            local pl = m.players
            local plAvail = pl ~= nil and pl.available ~= false
            local list = (pl and type(pl.players) == 'table') and pl.players or {}
            local selected = pl and pl.selected or nil
            local leftW = 300
            local gap = 14
            local rx = cx + leftW + gap
            local rightW = cw - leftW - gap
            local panelH = 540
            local innerL = leftW - 28
            local innerR = rightW - 28
            panel(cx, 100, leftW, panelH)
            text('PLAYERS', cx + 14, 108, 120, 15, '#E2B969')
            text(plAvail and (string.format('%d in session', pl.count or #list)) or 'Session not ready',
                cx + 136, 112, innerL - 122, 11, '#BCB1A3')
            if not plAvail then
                text((pl and pl.reason) or (m.playersReason or 'Players are not available right now.'),
                    cx + 14, 146, innerL, 12, '#F28B82', { wrap = true, height = 44 })
            else
                if #list == 0 then
                    text('No players found yet.', cx + 14, 146, innerL, 12, '#BCB1A3')
                end
                local maxRows = 4
                for index = 1, math.min(#list, maxRows) do
                    local p = list[index]
                    local caption = tostring(p.name or ('Player ' .. index))
                    if p.isLocal then caption = caption .. ' (you)' end
                    if p.isHost then caption = caption .. ' [HOST]' end
                    local active = selected ~= nil and selected.key == p.key
                    std('player-row-' .. index, caption, cx + 14, 148 + (index - 1) * 46, innerL, 40,
                        'playerSelect', p.key, true, active, 11,
                        active and '#B48B49' or '#352C31')
                end
                if #list > maxRows then
                    text('+' .. tostring(#list - maxRows) .. ' more players', cx + 14, 148 + maxRows * 46,
                        innerL, 11, '#BCB1A3')
                end
                text((pl.isHost and 'You are the HOST (server).' or 'You are a GUEST (client).')
                    .. (pl.hasOtherPlayers and '' or ' No other players in this session yet.'),
                    cx + 14, 336, innerL, 11, pl.isHost and '#7BC47F' or '#E2B969', { wrap = true, height = 30 })
                text('Actions are host-processed and rate-limited.',
                    cx + 14, 364, innerL, 11, '#BCB1A3', { wrap = true, height = 24 })
                text('TEAM', cx + 14, 406, 80, 13, '#E2B969')
                local teamBtnW = math.floor((innerL - 8) / 2)
                local autoReviveOn = pl.autoRevive == true
                local autoHealOn = pl.autoHeal == true
                local freezeAllOn = pl.freezeAll == true
                local giftAllOn = pl.giftAll == true
                local giftCount = tonumber(pl.giftCount) or 20
                local teamDisabled = pl.hasOtherPlayers ~= true
                local function teamButton(id, caption, col, row, teamId, selected, enabled, color)
                    std('team-' .. id, caption, cx + 14 + col * (teamBtnW + 8), 428 + row * 36,
                        teamBtnW, 30, 'playerTeam', teamId, enabled == true, selected == true, 11,
                        color or '#44363B')
                end
                teamButton('auto-revive', 'AUTO REVIVE: ' .. (autoReviveOn and 'ON' or 'OFF'), 0, 0,
                    'autoRevive', autoReviveOn, true, autoReviveOn and '#B48B49' or '#44363B')
                teamButton('auto-heal', 'AUTO HEAL: ' .. (autoHealOn and 'ON' or 'OFF'), 1, 0,
                    'autoHeal', autoHealOn, true, autoHealOn and '#B48B49' or '#44363B')
                teamButton('revive-all', 'REVIVE ALL', 0, 1, 'reviveAll', false, not teamDisabled)
                teamButton('heal-all', 'HEAL ALL', 1, 1, 'healAll', false, not teamDisabled)
                teamButton('bring-all', 'BRING ALL TO ME', 0, 2, 'bringAll', false, not teamDisabled)
                teamButton('freeze-all', 'FREEZE ALL: ' .. (freezeAllOn and 'ON' or 'OFF'), 1, 2, 'freezeAll',
                    freezeAllOn, freezeAllOn or not teamDisabled,
                    freezeAllOn and '#B48B49' or '#5A3C2F')
                teamButton('gift-all', 'GIFT ' .. tostring(giftCount) .. ' EACH: ' .. (giftAllOn and 'ON' or 'OFF'),
                    0, 3, 'giftAll', giftAllOn, giftAllOn or not teamDisabled,
                    giftAllOn and '#B48B49' or '#44363B')
                teamButton('clear-buffs-all', 'CLEAR BUFFS ALL', 1, 3, 'clearBuffsAll', false, not teamDisabled)
                text(string.format('Auto-revive %s  Auto-heal %s  Freeze-all %s  Gift-all %s',
                    autoReviveOn and 'ON' or 'OFF', autoHealOn and 'ON' or 'OFF',
                    freezeAllOn and 'ON' or 'OFF', giftAllOn and 'ON' or 'OFF'),
                    cx + 14, 578, innerL, 11, '#BCB1A3')
                text(string.format('Revives %d  Heals %d', tonumber(pl.revives) or 0, tonumber(pl.heals) or 0),
                    cx + 14, 594, innerL, 11, '#BCB1A3')
                local giftLeft = tonumber(pl.giftAllRemaining) or 0
                if giftLeft > 0 then
                    text(string.format('Gift drop in progress: %d pickups left', giftLeft),
                        cx + 14, 608, innerL, 10, '#E2B969')
                end
            end

            panel(rx, 100, rightW, panelH)
            text('SELECTED PLAYER', rx + 14, 108, 180, 15, '#E2B969')
            if not plAvail or selected == nil then
                text(plAvail and 'Select a player on the left.' or ((pl and pl.reason) or 'Players are not available right now.'),
                    rx + 14, 150, innerR, 13, '#BCB1A3', { wrap = true, height = 44 })
            else
                text(string.format('%s%s%s', tostring(selected.name or 'Player'), selected.isLocal and ' (you)' or '',
                    selected.isHost and ' - HOST' or ''), rx + 14, 134, innerR, 18, '#F4E7CA')
                local statusLabels = { alive = 'Alive', lobby = 'In saloon', down = 'DOWN - ghost',
                    none = 'No pawn yet', other = 'Unknown' }
                local statusColor = selected.status == 'down' and '#F28B82'
                    or ((selected.status == 'alive' or selected.status == 'lobby') and '#7BC47F' or '#E2B969')
                local healthText = '-'
                if selected.health and selected.maxHealth then
                    healthText = string.format('%.0f / %.0f', selected.health, selected.maxHealth)
                end
                local shieldText = ''
                if selected.shield and selected.maxShield and selected.maxShield > 0 then
                    shieldText = string.format('  Shield: %.0f / %.0f', selected.shield, selected.maxShield)
                end
                local distText = selected.distance and string.format('%.0f m', selected.distance / 100) or '-'
                text('Status: ' .. (statusLabels[selected.status] or tostring(selected.status or '-')),
                    rx + 14, 170, math.floor(innerR / 2) - 10, 12, statusColor)
                text('Distance: ' .. distText, rx + 14 + math.floor(innerR / 2), 170,
                    math.floor(innerR / 2) - 10, 12, '#BCB1A3')
                text('Health: ' .. healthText .. shieldText, rx + 14, 192, innerR, 12, '#BCB1A3')
                text('Your role: ' .. (pl.isHost and 'HOST (server)' or 'GUEST (client)'), rx + 14, 214, innerR, 11,
                    pl.isHost and '#7BC47F' or '#E2B969')

                local notSelf = selected.isLocal ~= true
                local hasPawn = selected.hasPawn == true
                local canMove = notSelf and hasPawn
                local canHeal = notSelf and hasPawn and selected.status ~= 'down'
                    and (selected.health == nil or selected.maxHealth == nil or selected.health < selected.maxHealth)
                local canRevive = notSelf and selected.revivable == true
                local canGift = notSelf and hasPawn
                local canBuff = canGift and selected.status ~= 'down'
                local canBoss = canGift and pl.inMission == true
                local freezeHeld = selected.freezeHeld == true
                local attachActive = pl.attachActive == true
                local attachHere = attachActive and pl.attachTargetKey == selected.key
                local canAttach = notSelf and hasPawn and selected.status ~= 'down' and not attachHere
                local jstate = m.jokers
                local canJoker = canGift and jstate ~= nil and jstate.available ~= false
                    and type(jstate.selected) == 'table' and type(jstate.selected.rarity) == 'number'
                local colW = math.floor((innerR - 16) / 3)
                local ry = 232
                local function playerButton(id, caption, col, row, actionId, enabled, color)
                    std('player-' .. id, caption, rx + 14 + col * (colW + 8), ry + row * 38, colW, 32,
                        'playerAction', { id = actionId, key = selected.key }, enabled == true, false, 11,
                        color or '#44363B')
                end
                playerButton('teleport', 'TELEPORT TO', 0, 0, 'teleport', canMove)
                playerButton('bring', 'BRING TO ME', 1, 0, 'bring', canMove)
                playerButton('heal', 'HEAL TO FULL', 2, 0, 'heal', canHeal)
                playerButton('revive', 'REVIVE', 0, 1, 'revive', canRevive, canRevive and '#B48B49' or '#44363B')
                playerButton('freeze', 'KEEP FROZEN: ' .. (freezeHeld and 'ON' or 'OFF'), 1, 1, 'freezeHold', canBuff,
                    freezeHeld and '#B48B49' or '#5A3C2F')
                playerButton('clearbuffs', 'CLEAR BUFFS', 2, 1, 'clearBuffs', canBuff)
                playerButton('lowgravity', 'LOW GRAVITY', 0, 2, 'lowGravity', canBuff)
                playerButton('speed', 'SPEED BOOST', 1, 2, 'speedBoost', canBuff)
                playerButton('voodoo', 'VOODOO CURSE', 2, 2, 'voodoo', canBuff, '#5A3C2F')
                playerButton('shroom', 'SHROOM TRIP', 0, 3, 'shroom', canBuff, '#5A3C2F')
                playerButton('bonk', 'BONK -10', 1, 3, 'bonk', canMove, '#5A3C2F')
                playerButton('bigbonk', 'BIG BONK -50', 2, 3, 'bigBonk', canMove, '#5A3C2F')
                playerButton('launch', 'LAUNCH UP', 0, 4, 'launch', canMove, '#5A3C2F')
                playerButton('spin', 'SPIN 180', 1, 4, 'spin', canMove, '#5A3C2F')
                playerButton('prop', 'SPAWN PROP', 2, 4, 'spawnProp', canGift)
                playerButton('joker', 'DROP JOKER', 0, 5, 'spawnJoker', canJoker)
                playerButton('gold', 'DROP GOLD', 1, 5, 'dropGold', canGift)
                playerButton('souls', 'DROP SOULS', 2, 5, 'dropSouls', canGift)
                playerButton('uranium', 'DROP URANIUM', 0, 6, 'dropUranium', canGift)
                playerButton('gift', 'GIFT PACK', 1, 6, 'gift', canGift)
                playerButton('boss', 'SPAWN BOSS', 2, 6, 'boss', canBoss, canBoss and '#5A3C2F' or '#44363B')
                playerButton('explosion', 'EXPLOSION FX', 0, 7, 'explosion', canGift, '#5A3C2F')
                playerButton('attach', attachHere and 'ATTACHED' or 'ATTACH TO PLAYER', 1, 7, 'attach', canAttach,
                    attachHere and '#B48B49' or '#44363B')
                playerButton('detach', 'DETACH', 2, 7, 'detach', attachActive)
                local hint = ''
                if attachActive then
                    hint = 'Attached to ' .. tostring(pl.attachTargetName or 'friend')
                        .. ' - close the menu to look around and shoot. Click DETACH to stop.'
                elseif selected.isLocal then
                    hint = 'Select a friend to unlock the player actions.'
                elseif not hasPawn then
                    hint = tostring(selected.name) .. ' has no active character right now.'
                elseif not pl.inMission then
                    hint = 'Boss spawn is mission-only. Buffs, pranks and gifts work anywhere.'
                end
                text(hint, rx + 14, 540, innerR, 11, '#E2B969', { wrap = true, height = 18 })
                text('Team toggles repeat while ON. Buffs use the game effects.',
                    rx + 14, 564, innerR, 11, '#BCB1A3', { wrap = true, height = 28 })
            end

        elseif activeTab == 'props' then
            -- PROPS: spawn game prop actors in front of the player (World module).
            local world = m.world
            local worldAvail = world ~= nil and world.available ~= false
            local props = (world and type(world.props) == 'table') and world.props or {}
            local items = (type(props.items) == 'table') and props.items or {}
            local index = tonumber(props.index) or 1
            if #items > 0 and (index < 1 or index > #items) then index = ((index - 1) % #items) + 1 end
            local selected = props.selected
            if type(selected) ~= 'table' then selected = items[index] end
            local colGap = 14
            local colW = math.floor((cw - colGap) / 2)
            local lx, rx = cx, cx + colW + colGap
            local inner = colW - 28

            panel(lx, 100, colW, 380)
            text('PROP SPAWNER', lx + 14, 108, inner, 15, '#E2B969')
            local selectedLabel = selected and tostring(selected.label or selected.id) or 'No prop selected'
            text(selectedLabel, lx + 14, 140, inner, 20, '#F4E7CA')
            text(string.format('%d / %d', index, #items), lx + 14, 172, inner, 12, '#BCB1A3')
            local navGap = 6
            local navW = math.floor((inner - navGap * 3) / 4)
            local navDefs = { { '<<', -10 }, { '<', -1 }, { '>', 1 }, { '>>', 10 } }
            for i, def in ipairs(navDefs) do
                std('prop-nav-' .. i, def[1], lx + 14 + (i - 1) * (navW + navGap), 198,
                    navW, 34, 'worldPropNav', def[2], worldAvail and #items > 0, false, 15, '#352C31')
            end
            button('prop-spawn', 'SPAWN IN FRONT', lx + 14, 248, inner, 40, 'worldPropSpawnSelected', nil,
                false, worldAvail and #items > 0, worldAvail and '#B48B49' or '#2E2930',
                worldAvail and '#17141D' or '#6D6470', 14)
            button('prop-clear', 'CLEAR SPAWNED PROPS', lx + 14, 298, inner, 36, 'worldClearProps', nil,
                false, worldAvail, '#5A3C2F', '#F4E7CA', 12)
            text('Spawned props: ' .. tostring(props.spawnedCount or 0), lx + 14, 346, inner, 13, '#E2B969')
            text('Props spawn 150 cm ahead. Up to 30 tracked.',
                lx + 14, 374, inner, 12, '#BCB1A3', { wrap = true, height = 24 })

            panel(rx, 100, colW, 380)
            text('QUICK SPAWN', rx + 14, 108, inner, 15, '#E2B969')
            local quickGap = 8
            local quickW = math.floor((inner - quickGap) / 2)
            local quickCount = math.min(#items, 8)
            for i = 1, quickCount do
                local item = items[i]
                if type(item) == 'table' then
                    local row = math.floor((i - 1) / 2)
                    local col = (i - 1) % 2
                    std('prop-quick-' .. tostring(item.id), tostring(item.label or item.id),
                        rx + 14 + col * (quickW + quickGap), 138 + row * 44, quickW, 36,
                        'worldPropSpawn', item.id, worldAvail, false, 11, '#352C31')
                end
            end
            text('Use << / >> for more. Clear removes menu-spawned props only.',
                rx + 14, 326, inner, 12, '#BCB1A3', { wrap = true, height = 24 })
            if not worldAvail then
                text(m.worldReason or 'Props are not available right now.', rx + 14, 414, inner, 11,
                    '#F28B82', { wrap = true, height = 30 })
            end

        elseif activeTab == 'teleport' then
            -- TELEPORT: teleport-to-look (with rebindable key) + mission objective/boss.
            local colGap = 14
            local colW = math.floor((cw - colGap) / 2)
            local lx, rx = cx, cx + colW + colGap
            local inner = colW - 28
            local tele = m.teleport
            local teleAvail = tele ~= nil and tele.available ~= false
            local inMission = tele ~= nil and tele.inMission == true
            local capturingTeleport = m.capturingKey == true and m.captureTarget == 'teleport'
            local keyLabel = m.teleportKeyLabel or 'Unbound'

            panel(lx, 100, colW, 380)
            text('TELEPORT', lx + 14, 108, inner, 15, '#E2B969')
            button('teleport-look', 'TELEPORT TO LOOK', lx + 14, 136, inner, 40,
                'teleportLook', nil, false, teleAvail,
                teleAvail and '#B48B49' or '#2E2930', teleAvail and '#17141D' or '#6D6470', 14)
            button('rebindTeleport', capturingTeleport and 'Press a key...  (click to cancel)'
                    or ('Teleport key: ' .. keyLabel .. '  (click to change)'),
                lx + 14, 186, inner, 36, 'rebindTeleport', nil, capturingTeleport, true,
                capturingTeleport and '#6B5535' or '#352C31', nil, 13)
            text('Default key: J. Press it in-game to teleport to where you look.',
                lx + 14, 228, inner, 11, '#BCB1A3', { wrap = true, height = 30 })
            button('teleport-objective', 'TELEPORT TO OBJECTIVE', lx + 14, 264, inner, 40,
                'teleportObjective', nil, false, teleAvail,
                teleAvail and '#44363B' or '#2E2930', teleAvail and '#F4E7CA' or '#6D6470', 13)
            button('teleport-boss', 'TELEPORT TO BOSS', lx + 14, 310, inner, 40,
                'teleportBoss', nil, false, teleAvail,
                teleAvail and '#44363B' or '#2E2930', teleAvail and '#F4E7CA' or '#6D6470', 13)
            if inMission and tele ~= nil then
                local obj = tostring(tele.objectiveLabel or 'none'):gsub('^BP_Area_', '')
                local boss = tostring(tele.bossLabel or 'none'):gsub('^BP_Area_', '')
                text('Mission areas: objective ' .. obj .. ' | boss ' .. boss,
                    lx + 14, 362, inner, 11, '#F4E7CA', { wrap = true, height = 44 })
            else
                text('No active mission. Enter a mission to use objective and boss teleports.',
                    lx + 14, 362, inner, 11, '#BCB1A3', { wrap = true, height = 44 })
            end
            if not teleAvail then
                text(m.teleportReason or 'Teleport is not available right now.',
                    lx + 14, 416, inner, 11, '#F28B82', { wrap = true, height = 30 })
            end

            panel(rx, 100, colW, 380)
            text('HOW TELEPORT WORKS', rx + 14, 108, inner, 15, '#E2B969')
            text('Moves to the surface you aim at (15 m forward if none).',
                rx + 14, 136, inner, 12, '#F4E7CA', { wrap = true, height = 28 })
            text('Works in normal play and Combat Noclip.',
                rx + 14, 178, inner, 12, '#BCB1A3', { wrap = true, height = 24 })
            text('Objective and boss buttons use active mission areas.',
                rx + 14, 216, inner, 12, '#F4E7CA', { wrap = true, height = 24 })
            text('Choose a key, then press it. Click to cancel.',
                rx + 14, 258, inner, 12, '#BCB1A3', { wrap = true, height = 24 })

        elseif activeTab == 'settings' then
            -- SETTINGS: saved mod profile, hotkeys, clear hotkeys, reset and notes.
            local colGap = 14
            local colW = math.floor((cw - colGap) / 2)
            local lx, rx = cx, cx + colW + colGap
            local inner = colW - 28
            local capturingNoclip = m.capturingKey == true and m.captureTarget == 'noclip'
            local capturingCombat = m.capturingKey == true and m.captureTarget == 'combat'
            local capturingTeleport = m.capturingKey == true and m.captureTarget == 'teleport'

            panel(lx, 100, colW, 210)
            text('MOD HOTKEYS', lx + 14, 108, inner, 15, '#E2B969')
            button('rebindNoclip', capturingNoclip and 'Press a key...  (click to cancel)'
                    or ('Noclip key: ' .. m.noclipKeyLabel .. '  (click to change)'),
                lx + 14, 136, inner, 34, 'rebindNoclip', nil, capturingNoclip, true,
                capturingNoclip and '#6B5535' or '#352C31', nil, 13)
            button('rebindCombat', capturingCombat and 'Press a key...  (click to cancel)'
                    or ('Combat Noclip toggle key: ' .. (m.combatKeyLabel or 'Unbound') .. '  (click to change)'),
                lx + 14, 176, inner, 34, 'rebindCombat', nil, capturingCombat, true,
                capturingCombat and '#6B5535' or '#352C31', nil, 13)
            button('rebindTeleport', capturingTeleport and 'Press a key...  (click to cancel)'
                    or ('Teleport-to-Look key: ' .. m.teleportKeyLabel .. '  (click to change)'),
                lx + 14, 216, inner, 34, 'rebindTeleport', nil, capturingTeleport, true,
                capturingTeleport and '#6B5535' or '#352C31', nil, 13)
            text('Choose a hotkey, then press it. Click to cancel.',
                lx + 14, 258, inner, 12, '#BCB1A3', { wrap = true, height = 24 })

            panel(lx, 320, colW, 170)
            text('MENU KEYS', lx + 14, 328, inner, 15, '#E2B969')
            text('Insert or F8 - open or close the mod menu', lx + 14, 352, inner, 12, '#F4E7CA')
            text('Mouse - click buttons to apply changes', lx + 14, 372, inner, 12, '#F4E7CA')
            text('Noclip: ' .. m.noclipKeyLabel .. '  |  Teleport: ' .. m.teleportKeyLabel
                .. '  |  Combat: ' .. (m.combatKeyLabel or 'Unbound'), lx + 14, 392, inner, 12, '#F4E7CA')
            text('CLEAR ALL HOTKEYS unbinds those three keys (Insert/F8 stay).',
                lx + 14, 416, inner, 12, '#BCB1A3', { wrap = true, height = 24 })

            -- MORE PLAYERS (Nexus 63 inspired Lua lobby cap)
            local mp = type(m.morePlayers) == 'table' and m.morePlayers or nil
            local mpAvail = mp ~= nil and mp.available ~= false
            local mpCap = mp and tonumber(mp.cap) or 4
            panel(lx, 500, colW, 142)
            text('MORE PLAYERS (HOST)', lx + 14, 508, inner, 15, '#E2B969')
            button('moreplayers-cycle', 'LOBBY CAP: ' .. tostring(mpCap) .. ' PLAYERS'
                .. (mpCap > 4 and ' (RAISED)' or ' (VANILLA)'),
                lx + 14, 532, inner, 34, 'morePlayersCycle', nil, mpCap > 4, mpAvail,
                mpAvail and (mpCap > 4 and '#B48B49' or '#44363B') or '#2E2930',
                mpAvail and (mpCap > 4 and '#17141D' or '#F4E7CA') or '#6D6470', 12)
            if mpAvail then
                text('Raises the next hosted lobby cap (4 / 6 / 8).',
                    lx + 14, 574, inner, 12, '#BCB1A3', { wrap = true, height = 24 })
                text(mp and mp.companionDetected and 'Companion mod detected.' or 'No companion mod detected.',
                    lx + 14, 606, inner, 11, mp and mp.companionDetected and '#7BC47F' or '#8F8595')
            else
                text(m.morePlayersReason or 'More Players is not available right now.', lx + 14, 574, inner, 10,
                    '#F28B82', { wrap = true, height = 50 })
            end

            -- MOD PROFILES: named setups (save / load / new / rename / delete /
            -- startup default). Names are typed in the input box.
            local pf = type(m.profiles) == 'table' and m.profiles or { index = 1, count = 1, name = 'Default' }
            local pfCount = tonumber(pf.count) or 1
            local pfIndex = tonumber(pf.index) or 1
            panel(rx, 100, colW, 242)
            text('MOD PROFILES', rx + 14, 108, inner, 15, '#E2B969')
            std('profile-prev', '<', rx + 14, 134, 34, 34, 'profilePrev', nil, pfCount > 1, false, 16)
            input('profileName', pf.name, rx + 54, 134, inner - 80, 34, 'Profile name',
                'profile:' .. tostring(pfIndex) .. ':' .. tostring(pf.name), 14)
            std('profile-next', '>', rx + colW - 48, 134, 34, 34, 'profileNext', nil, pfCount > 1, false, 16)
            text(string.format('Profile %d of %d%s%s', pfIndex, pfCount,
                    pf.active and '  -  ACTIVE' or '  -  not loaded',
                    pf.isDefault and '  -  STARTS AT LAUNCH' or ''),
                rx + 14, 174, inner, 11, pf.isDefault and '#E2B969' or '#BCB1A3')
            local half = math.floor((inner - 8) / 2)
            button('profile-save', 'SAVE CURRENT', rx + 14, 194, half, 32, 'profileSave', nil,
                false, true, '#B48B49', '#17141D', 12)
            button('profile-load', 'LOAD', rx + 14 + half + 8, 194, inner - half - 8, 32, 'profileLoad', nil,
                pf.active == true, true, pf.active and '#44363B' or '#3A5A40', '#F4E7CA', 12)
            local third = math.floor((inner - 12) / 3)
            button('profile-new', 'NEW', rx + 14, 232, third, 30, 'profileNew', nil,
                false, true, '#44363B', '#F4E7CA', 11)
            button('profile-rename', 'RENAME', rx + 14 + third + 6, 232, third, 30, 'profileRename', nil,
                false, true, '#44363B', '#F4E7CA', 11)
            button('profile-delete', 'DELETE', rx + 14 + (third + 6) * 2, 232, inner - (third + 6) * 2, 30,
                'profileDelete', nil, false, pfCount > 1, '#5A3C2F', '#F4E7CA', 11)
            button('profile-default', pf.isDefault and 'STARTUP DEFAULT: ON' or 'SET AS STARTUP DEFAULT',
                rx + 14, 268, inner, 30, 'profileDefault', nil, pf.isDefault, true,
                pf.isDefault and '#B48B49' or '#44363B', pf.isDefault and '#17141D' or '#F4E7CA', 12)
            text('Click the name box to type a new name, then SAVE / NEW / RENAME.',
                rx + 14, 306, inner, 10, '#8F8595')

            panel(rx, 354, colW, 96)
            text('CLIENT-SIDE / CO-OP MOD', rx + 14, 360, inner, 14, '#E2B969')
            text('Use online only with friends in their lobby.', rx + 14, 382, inner, 11, '#F4E7CA')
            text('Other players may not see your changes.', rx + 14, 402, inner, 11, '#BCB1A3')
            button('clear-keybinds', 'CLEAR ALL HOTKEYS', rx + 14, 418, inner, 26, 'clearKeybinds', nil,
                false, true, '#5A3C2F', '#F4E7CA', 11)

            panel(rx, 462, colW, 100)
            text('RESET', rx + 14, 468, inner, 14, '#E2B969')
            button('reset-cheats', 'RESET ALL MOD OPTIONS', rx + 14, 490, inner, 34, 'resetCheats', nil,
                false, true, '#5A3C2F', '#F4E7CA', 13)
            text('Resets toggles and values.', rx + 14, 530, inner, 11, '#8F8595')

            -- DEBUG CAPTURE (in-game issue report collector)
            local dr = type(m.debugReport) == 'table' and m.debugReport or nil
            local drAvail = dr ~= nil and dr.available ~= false
            panel(rx, 574, colW, 92)
            text('DEBUG & ISSUE CAPTURE', rx + 14, 580, inner, 14, '#E2B969')
            button('capture-debug', 'CAPTURE DEBUG REPORT (.ZIP)', rx + 14, 602, inner, 30,
                'captureDebugReport', nil, false, drAvail,
                drAvail and '#44363B' or '#2E2930',
                drAvail and '#F4E7CA' or '#6D6470', 12)
            if dr and dr.lastPath then
                text('Last report: ' .. tostring(dr.lastPath), rx + 14, 636, inner, 10, '#7BC47F',
                    { wrap = true, height = 26 })
            else
                text('Saves logs, diagnostics and settings to OutlawMenu/debug-reports.',
                    rx + 14, 636, inner, 10, '#8F8595', { wrap = true, height = 26 })
            end

        elseif activeTab == 'about' then
            -- ABOUT: project summary, links, author, AI-made note, disclaimer.
            local colGap = 14
            local colW = math.floor((cw - colGap) / 2)
            local lx, rx = cx, cx + colW + colGap
            local inner = colW - 28

            panel(lx, 100, colW, 248)
            text('OUTLAW MENU', lx + 14, 110, inner, 24, '#E2B969')
            text('Version ' .. VERSION, lx + 14, 148, inner, 13, '#F4E7CA')
            text('An all-in-one mod menu for Far Far West 0.4.0.2.', lx + 14, 170, inner, 13, '#F4E7CA',
                { wrap = true, height = 24 })
            text('A free fan project, made for fun and to test what AI can build.',
                lx + 14, 272, inner, 12, '#BCB1A3', { wrap = true, height = 40 })

            panel(lx, 364, colW, 228)
            text('MADE WITH AI', lx + 14, 372, inner, 15, '#E2B969')
            text('Built with AI:', lx + 14, 398, inner, 12, '#F4E7CA', { wrap = true, height = 22 })
            text('DeepSeek', lx + 14, 428, inner, 13, '#E2B969')
            text('DeepSeek Harness / V4.1-Flash', lx + 14, 448, inner, 12, '#BCB1A3',
                { wrap = true, height = 20 })
            text('OMP', lx + 14, 476, inner, 13, '#E2B969')
            text('OMP coding agent harness', lx + 14, 496, inner, 12, '#BCB1A3',
                { wrap = true, height = 20 })
            text('A test + fun project.', lx + 14, 524, inner, 12, '#8F8595',
                { wrap = true, height = 20 })

            panel(rx, 100, colW, 188)
            text('LINKS', rx + 14, 108, inner, 15, '#E2B969')
            text('GITHUB', rx + 14, 136, inner, 10, '#8F8595')
            text('github.com/jlaiii/far-far-west-outlaw-menu', rx + 14, 152, inner, 13, '#F4E7CA')
            text('WEBSITE', rx + 14, 180, inner, 10, '#8F8595')
            text('jlaiii.github.io/far-far-west-outlaw-menu', rx + 14, 196, inner, 13, '#F4E7CA')
            text('AUTHOR', rx + 14, 224, inner, 10, '#8F8595')
            text('jlaiii  -  github.com/jlaiii', rx + 14, 240, inner, 13, '#F4E7CA')

            panel(rx, 302, colW, 150)
            text('PROJECT', rx + 14, 310, inner, 15, '#E2B969')
            text('Source and releases: GitHub (MIT).', rx + 14, 336, inner, 12, '#BCB1A3',
                { wrap = true, height = 20 })
            text('Website: GitHub Pages.', rx + 14, 362, inner, 12, '#BCB1A3',
                { wrap = true, height = 20 })

            panel(rx, 466, colW, 116)
            text('FAN PROJECT / DISCLAIMER', rx + 14, 474, inner, 15, '#E2B969')
            text('Not affiliated with Evil Raptor, Fireshine Games, Nexus Mods or DeepSeek.',
                rx + 14, 500, inner, 12, '#BCB1A3', { wrap = true, height = 36 })
            text('Play offline or co-op with friends - only in friends\' lobbies online.',
                rx + 14, 542, inner, 12, '#F4E7CA', { wrap = true, height = 36 })
        end

        -- Footer: concise status message only (no duplicate hints).
        local footerY = h - 58
        bar(6, footerY, w - 12, 52, '#17141D')
        bar(6, footerY, w - 12, 1, '#51444B')
        if m.message ~= '' then
            local color = m.messageIsError and '#F28B82' or '#83C6A4'
            text(m.message, 24, h - 50, w - 48, 14, color, { wrap = true, height = 34 })
        end

        -- Scale the whole design uniformly (text, controls, spacing, hit boxes).
        for _, command in ipairs(scene.commands) do
            command.x = command.x * uiScale
            command.y = command.y * uiScale
            command.width = command.width * uiScale
            command.height = command.height * uiScale
            if command.size then command.size = command.size * uiScale end
        end
        for _, hit in ipairs(scene.hits) do
            hit.x = scene.marginX + hit.x * uiScale
            hit.y = scene.marginY + hit.y * uiScale
            hit.width = hit.width * uiScale
            hit.height = hit.height * uiScale
        end

        S.lastScene = scene
        return scene
    end

    local menuDirty = false
    local renderingMenu = false
    local function deepModelEqual(a, b, depth)
        if a == b then return true end
        if type(a) ~= type(b) or type(a) ~= 'table' then return false end
        if depth <= 0 then return false end
        for k, v in pairs(a) do
            if not deepModelEqual(v, b[k], depth - 1) then return false end
        end
        for k in pairs(b) do
            if a[k] == nil then return false end
        end
        return true
    end
    local function renderMenu(force)
        if not S.visible then return end
        menuDirty = false
        if renderingMenu then return end
        renderingMenu = true
        local ok, err = pcall(function()
            local model = buildModel()
            if not force and menuModel ~= nil then
                local sameOk, same = pcall(deepModelEqual, model, menuModel, 8)
                if sameOk and same == true then return end
            end
            menuModel = model
            renderer:render(model)
        end)
        renderingMenu = false
        if not ok then
            menuModel = nil
            reportError('render', err)
            S.visible = false
            pcall(function() renderer:render(nil) end)
        end
    end

    -- Queue one render for the next 33 ms tick instead of rebuilding the whole
    -- menu synchronously inside every click callback. Rapid clicks cannot pile
    -- up multiple overlapping full rebuilds in one frame.
    requestMenuRender = function()
        if S.visible then menuDirty = true end
    end

    local inputRecoveryUntil = 0
    local inputRecoveryWaitingNative = false
    local lastInputRecoveryAt = -100
    local lastNativeOpen = nil
    local lastNativeProbeAt = -100
    local function lookInputIgnored(controller)
        if not U.valid(controller) then return nil end
        local ok, value = pcall(function() return controller:IsLookInputIgnored() end)
        if ok then return value == true end
        return nil
    end
    local function nativeMenuOpenFor(controller)
        local menu = getMenuManager(controller)
        if not U.valid(menu) then return false, menu end
        local flags = U.menuInputFlags(menu)
        local open = flags ~= nil
            and (flags.isAnySpecialMenuOpened or flags.isMenuOpened or flags.chatOpen)
        return open == true, menu
    end
    local function weaponShopOpen()
        local shop = S.WeaponShop
        if shop == nil or type(shop.state) ~= 'function' then return false end
        local ok, state = pcall(shop.state)
        return ok and type(state) == 'table' and state.open == true
    end
    local function scheduleInputRecovery(seconds)
        inputRecoveryUntil = math.max(inputRecoveryUntil, os.clock() + (seconds or 8))
        lastInputRecoveryAt = 0
    end
    local function releaseGameplayInput(reason, quiet)
        if S.visible then return false end
        local controller = localController()
        if not U.valid(controller) then return false end
        if weaponShopOpen() then
            if not quiet then
                log('menu input release (' .. tostring(reason) .. '): weapon shop open, leaving UI input')
            end
            return false
        end
        local nativeOpen, menu = nativeMenuOpenFor(controller)
        if nativeOpen then
            if not quiet then
                log('menu input release (' .. tostring(reason) .. '): native UI open, leaving UI input')
            end
            return false
        end
        local cursorBefore = U.field(controller, 'bShowMouseCursor')
        local menuUiBefore
        if U.valid(menu) then menuUiBefore = U.field(menu, 'isUiMode') end
        local lookBefore = lookInputIgnored(controller)
        if U.valid(menu) then pcall(function() menu.isUiMode = false end) end
        if type(U.forceGameplayInput) == 'function' then
            U.forceGameplayInput(controller)
        else
            pcall(function() controller:SetIgnoreLookInput(false) end)
            pcall(function() controller:SetIgnoreMoveInput(false) end)
            local libraryClass = StaticFindObject('/Script/UMG.WidgetLayoutLibrary')
            if U.valid(libraryClass) then
                local library = libraryClass:GetCDO()
                if U.valid(library) then
                    pcall(function() library:SetInputMode_GameOnly(controller, false) end)
                    pcall(function() library:SetFocusToGameViewport() end)
                end
            end
            pcall(function() controller.bShowMouseCursor = false end)
        end
        local cursorAfter = U.field(controller, 'bShowMouseCursor')
        local menuUiAfter
        if U.valid(menu) then menuUiAfter = U.field(menu, 'isUiMode') end
        local lookAfter = lookInputIgnored(controller)
        if not quiet or cursorAfter == true or menuUiAfter == true or lookAfter == true
            or lookBefore == true or cursorBefore == true or menuUiBefore == true then
            log(string.format('menu input release (%s): cursor %s->%s menuUi %s->%s lookIgnored %s->%s',
                tostring(reason), tostring(cursorBefore), tostring(cursorAfter),
                tostring(menuUiBefore), tostring(menuUiAfter),
                tostring(lookBefore), tostring(lookAfter)))
        end
        return true
    end

    local function openMenu()
        invalidateStateCaches(true)
        refreshEconomy()
        S.captureKey = false
        S.captureTarget = nil
        S.message = S.economyData and '' or ('Values unavailable: ' .. tostring(S.economyError or 'unknown error'))
        S.messageIsError = S.economyData == nil
        S.visible = true
        inputRecoveryUntil = 0
        inputRecoveryWaitingNative = false
        lastNativeOpen = nil
        lastNativeProbeAt = 0
        menuModel = nil
        renderMenu(true)
        log('menu opened')
    end

    local function closeMenu()
        if not S.visible then return end
        -- Flush any pending profile save now instead of leaving it for the
        -- debounce timer after the menu is gone.
        if profileSaveAt then flushProfileSave(true, 'menu-close') end
        S.captureKey = false
        S.captureTarget = nil
        S.visible = false
        menuDirty = false
        menuModel = nil
        local ok, err = pcall(function() renderer:render(nil) end)
        if not ok then reportError('close', err) end
        releaseGameplayInput('menu-close')
        local controller = localController()
        local nativeOpen = false
        if U.valid(controller) then nativeOpen = nativeMenuOpenFor(controller) == true end
        inputRecoveryWaitingNative = nativeOpen
        lastNativeOpen = nativeOpen
        lastNativeProbeAt = 0
        scheduleInputRecovery(8)
        log('menu closed' .. (nativeOpen and ' (native UI still open; input recovery pending)' or ''))
    end

    local function toggleMenu()
        if S.visible then closeMenu() else openMenu() end
    end

    -- Call a module action. Returns ok,message; propagates false,message or
    -- errors and reports absent optional functions as "Not available.".
    local function moduleCall(module, label, functionName, ...)
        if module == nil then return false, label .. ' module unavailable.' end
        local fn
        local okLookup, value = pcall(function() return module[functionName] end)
        if okLookup then fn = value end
        if type(fn) ~= 'function' then return false, 'Not available.' end
        local ok, first, second, third = pcall(fn, ...)
        if not ok then return false, 'Action failed: ' .. tostring(first) end
        if first == false then return false, tostring(second or 'Action failed.'), third end
        local message = second
        if message == nil and type(first) == 'string' then message = first end
        if message == nil then message = 'Done.' end
        return true, tostring(message), third
    end

    local writeNoclipConfig
    local writeConfig
    local saveModSettings
    local clearAllKeybinds
    local applySavedProfile
    local PF = {}

    local function describeActionValue(value)
        if type(value) == 'table' then
            local name = value.action or value.id
            if name ~= nil then
                if value.key ~= nil then
                    return tostring(name) .. ' target=' .. tostring(value.key)
                end
                return tostring(name)
            end
            if value.key ~= nil then
                local delta = value.delta
                return tostring(value.key) .. (delta ~= nil and (' ' .. tostring(delta)) or '')
            end
            return 'table'
        end
        return tostring(value)
    end

    -- Filled in by the hotkey setup below; called when the user starts a key
    -- capture so any candidate key can be selected without registering all
    -- candidate keys during normal gameplay.
    local registerAllCandidateKeys = nil

    local function handleActionInner(action, value)
        log('action ' .. tostring(action) .. ' value=' .. describeActionValue(value))
        local function setResult(ok, message)
            S.message = tostring(message or '')
            S.messageIsError = not ok
        end

        if action == 'close' then
            closeMenu()
            return
        end
        if action == 'tab' then
            local tabId = tostring(value or '')
            for _, tab in ipairs(TAB_ORDER) do
                if tab.id == tabId then S.activeTab = tabId; break end
            end
            return
        end
        if action == 'presetGold' or action == 'presetSouls' then
            local kind = action == 'presetGold' and 'gold' or 'souls'
            local ok, message, result = Economy.setValue(kind, value, { deferSave = true })
            S.message = tostring(message or '')
            S.messageIsError = not ok
            if ok then
                refreshEconomy()
                noteProfileChange(result, S.message)
                requestMenuRender()
            end
            return
        end
        if action == 'toggleNoclip' then
            if S.Players ~= nil and type(S.Players.isAttached) == 'function' and S.Players.isAttached() then
                pcall(S.Players.detach)
            end
            local ok, message = Noclip.toggle()
            S.message = tostring(message or '')
            S.messageIsError = not ok
            return
        end
        if action == 'toggleNoclipCombat' then
            if S.Players ~= nil and type(S.Players.isAttached) == 'function' and S.Players.isAttached()
                and not Noclip.isCombatActive() then
                pcall(S.Players.detach)
            end
            local ok, message = Noclip.toggleCombat()
            S.message = tostring(message or '')
            S.messageIsError = not ok
            return
        end
        if action == 'toggleSelfRevive' then
            local ok, message = moduleCall(S.SelfRevive, 'Self Revive', 'toggle')
            setResult(ok, message)
            return
        end
        if action == 'toggleNoFriendlyFire' then
            local ok, message = moduleCall(S.NoFriendlyFire, 'No Friendly Fire', 'toggle')
            setResult(ok, message)
            return
        end
        if action == 'cycleExplodingHat' then
            local ok, message = moduleCall(S.ExplodingHat, 'Exploding Hat', 'cycleMode')
            setResult(ok, message)
            return
        end
        if action == 'cycleExplosiveBullets' then
            local ok, message = moduleCall(S.ExplodingHat, 'Explosive Bullets', 'cycleBulletMode')
            setResult(ok, message)
            return
        end
        if action == 'explosiveBulletsMode' then
            local ok, message = moduleCall(S.ExplodingHat, 'Explosive Bullets', 'setBulletMode', tostring(value or 'off'))
            setResult(ok, message)
            return
        end
        if action == 'jetpackToggle' then
            local ok, message = moduleCall(S.Jetpack, 'Jetpack Deluxe', 'toggle')
            setResult(ok, message)
            return
        end
        if action == 'jetpackSpawn' then
            local ok, message = moduleCall(S.Jetpack, 'Jetpack Deluxe', 'spawn')
            setResult(ok, message)
            return
        end
        if action == 'jetpackAdjust' then
            local spec = type(value) == 'table' and value or {}
            local ok, message = moduleCall(S.Jetpack, 'Jetpack Deluxe', 'adjust', tostring(spec.key or ''), tonumber(spec.delta) or 0)
            setResult(ok, message)
            return
        end
        if action == 'aimFovCycle' then
            local ok, message = moduleCall(S.AimFov, 'ADS FOV Boost', 'cycle')
            setResult(ok, message)
            return
        end
        if action == 'autoBhopToggle' then
            local ok, message = moduleCall(S.AutoBhop, 'Auto Bhop Dash', 'toggle')
            setResult(ok, message)
            return
        end
        if action == 'autoBhopAdjust' then
            local spec = type(value) == 'table' and value or {}
            local ok, message = moduleCall(S.AutoBhop, 'Auto Bhop Dash', 'adjust',
                tostring(spec.key or ''), tonumber(spec.delta) or 0)
            setResult(ok, message)
            return
        end
        if action == 'autoGrabToggle' then
            local ok, message = moduleCall(S.AutoGrab, 'Auto Grabber', 'toggle')
            setResult(ok, message)
            return
        end
        if action == 'autoGrabCategory' then
            local ok, message = moduleCall(S.AutoGrab, 'Auto Grabber', 'toggleCategory', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'autoGrabRadius' then
            local ok, message = moduleCall(S.AutoGrab, 'Auto Grabber', 'adjust', 'radius', tonumber(value) or 0)
            setResult(ok, message)
            return
        end
        if action == 'moreEnemiesPreset' then
            local ok, message = moduleCall(S.MoreEnemies, 'More Enemies', 'setMultiplier', tonumber(value) or 1)
            setResult(ok, message)
            return
        end
        if action == 'speedometerToggle' then
            local ok, message = moduleCall(S.Speedometer, 'Speedometer', 'toggle')
            setResult(ok, message)
            return
        end
        if action == 'speedometerUnit' then
            local ok, message = moduleCall(S.Speedometer, 'Speedometer', 'cycleUnit')
            setResult(ok, message)
            return
        end
        if action == 'speedometerLayout' then
            local ok, message = moduleCall(S.Speedometer, 'Speedometer', 'cycleLayout')
            setResult(ok, message)
            return
        end
        if action == 'morePlayersCycle' then
            local ok, message = moduleCall(S.MorePlayers, 'More Players', 'cycle')
            setResult(ok, message)
            return
        end
        if action == 'toggleFreeTitles' then
            local ok, message = moduleCall(S.DataTweaks, 'Title & Joker Tweaks', 'toggleFreeTitles')
            setResult(ok, message)
            return
        end
        if action == 'toggleUnrestrictedJokers' then
            local ok, message = moduleCall(S.DataTweaks, 'Title & Joker Tweaks', 'toggleUnrestrictedJokers')
            setResult(ok, message)
            return
        end
        if action == 'weaponShopToggle' then
            local ok, message = moduleCall(S.WeaponShop, 'Weapon Shop', 'toggle')
            setResult(ok, message)
            return
        end
        if action == 'captureDebugReport' then
            if S.DebugReport == nil or type(S.DebugReport.capture) ~= 'function' then
                setResult(false, 'Debug report module unavailable.')
                return
            end
            local ok, message = S.DebugReport.capture({
                version = VERSION,
                journalPath = journalPath,
                previousJournalPath = previousJournalPath,
                lastCrashFile = lastCrashFile,
                modules = S,
            })
            setResult(ok == true, message)
            return
        end
        if action == 'rebindNoclip' then
            local wasCapturing = S.captureKey == true and S.captureTarget == 'noclip'
            S.captureKey = not wasCapturing
            S.captureTarget = S.captureKey and 'noclip' or nil
            S.message = S.captureKey and 'Press the key you want for Noclip, or click to cancel.'
                or 'Noclip key change cancelled.'
            S.messageIsError = false
            if S.captureKey and registerAllCandidateKeys then registerAllCandidateKeys() end
            return
        end
        if action == 'rebindCombat' then
            local wasCapturing = S.captureKey == true and S.captureTarget == 'combat'
            S.captureKey = not wasCapturing
            S.captureTarget = S.captureKey and 'combat' or nil
            S.message = S.captureKey
                and 'Press the key you want for Combat Noclip toggle, or click to cancel.'
                or 'Combat Noclip key change cancelled.'
            S.messageIsError = false
            if S.captureKey and registerAllCandidateKeys then registerAllCandidateKeys() end
            return
        end
        if action == 'rebindTeleport' then
            local wasCapturing = S.captureKey == true and S.captureTarget == 'teleport'
            S.captureKey = not wasCapturing
            S.captureTarget = S.captureKey and 'teleport' or nil
            S.message = S.captureKey and 'Press the key you want for Teleport-to-Look, or click to cancel.'
                or 'Teleport key change cancelled.'
            S.messageIsError = false
            if S.captureKey and registerAllCandidateKeys then registerAllCandidateKeys() end
            return
        end
        if action == 'saveSettings' then
            local ok, message = saveModSettings()
            setResult(ok, message)
            return
        end
        if action == 'profilePrev' then
            local ok, message = PF.prev()
            setResult(ok, message)
            requestMenuRender()
            return
        end
        if action == 'profileNext' then
            local ok, message = PF.next()
            setResult(ok, message)
            requestMenuRender()
            return
        end
        if action == 'profileSave' then
            local ok, message = PF.save()
            setResult(ok, message)
            requestMenuRender()
            return
        end
        if action == 'profileLoad' then
            local ok, message = PF.load()
            setResult(ok, message)
            requestMenuRender()
            return
        end
        if action == 'profileNew' then
            local ok, message = PF.new(type(value) == 'string' and value or nil)
            setResult(ok, message)
            requestMenuRender()
            return
        end
        if action == 'profileRename' then
            local ok, message = PF.rename(type(value) == 'string' and value or nil)
            setResult(ok, message)
            requestMenuRender()
            return
        end
        if action == 'profileDelete' then
            local ok, message = PF.delete()
            setResult(ok, message)
            requestMenuRender()
            return
        end
        if action == 'profileDefault' then
            local ok, message = PF.default()
            setResult(ok, message)
            requestMenuRender()
            return
        end
        if action == 'clearKeybinds' then
            local ok, message = clearAllKeybinds()
            setResult(ok, message)
            return
        end
        if action == 'teleportLook' or action == 'teleportObjective' or action == 'teleportBoss' then
            local fnName = action == 'teleportLook' and 'teleportToLook'
                or (action == 'teleportObjective' and 'teleportToObjective' or 'teleportToBoss')
            local ok, message = moduleCall(S.Teleport, 'Teleport', fnName)
            setResult(ok, message)
            return
        end
        if action == 'noclipSpeed' then
            local requested = tonumber(value)
            local ok, message = Noclip.setSpeedMultiplier(requested)
            if ok then
                S.noclipSpeed = Noclip.getSpeedMultiplier()
                local saved = writeNoclipConfig()
                message = string.format('Noclip speed preset: %.0fx%s',
                    S.noclipSpeed, saved and '. Saved.' or ' for this session (config.txt not writable).')
                S.messageIsError = not saved
                log('noclip speed preset set to ' .. tostring(S.noclipSpeed) .. 'x'
                    .. (saved and '' or ' (config write failed)'))
            else
                S.messageIsError = true
            end
            S.message = tostring(message or '')
            return
        end

        -- New tabbed-menu actions: every module call is guarded and returns ok/message.
        if action == 'resourcePreset' then
            local spec = type(value) == 'table' and value or {}
            local amount = tonumber(spec.amount)
            if spec.id == nil or amount == nil then
                setResult(false, 'Invalid resource preset.')
                return
            end
            local fnName = spec.mode == 'set' and 'setResource' or 'addResource'
            local ok, message, result = moduleCall(S.PlayerProgress, 'Player Progress', fnName, spec.id, amount,
                { deferSave = true })
            setResult(ok, message)
            if ok then
                refreshEconomy()
                noteProfileChange(result, S.message)
                requestMenuRender()
            end
            return
        end
        if action == 'progressAction' then
            local id = tostring(value or '')
            local mod = S.PlayerProgress
            if mod == nil then
                setResult(false, 'Player Progress module unavailable.')
                return
            end
            local function has(name) return type(mod[name]) == 'function' end
            local ok, message, result
            local defer = { deferSave = true }
            if id == 'maxHero' then
                if has('maxLevel') then ok, message, result = moduleCall(mod, 'Player Progress', 'maxLevel', 'hero', defer)
                elseif has('setLevel') then ok, message, result = moduleCall(mod, 'Player Progress', 'setLevel', 'hero', 999, defer)
                else ok, message = false, 'Not available.' end
            elseif id == 'maxHeroPrestige' then
                if has('maxLevel') then ok, message, result = moduleCall(mod, 'Player Progress', 'maxLevel', 'heroPrestige', defer)
                elseif has('setLevel') then ok, message, result = moduleCall(mod, 'Player Progress', 'setLevel', 'heroPrestige', 999, defer)
                else ok, message = false, 'Not available.' end
            elseif id == 'maxWeapon' then
                if has('maxLevel') then ok, message, result = moduleCall(mod, 'Player Progress', 'maxLevel', 'equippedWeapon', defer)
                elseif has('setLevel') then ok, message, result = moduleCall(mod, 'Player Progress', 'setLevel', 'equippedWeapon', 999, defer)
                else ok, message = false, 'Not available.' end
            elseif id == 'weaponPrestigeMax' then
                ok, message, result = moduleCall(mod, 'Player Progress', 'setPrestige', 'equippedWeapon', defer)
            elseif id == 'maxAllWeapons' then
                ok, message, result = moduleCall(mod, 'Player Progress', 'maxAllLevels', 'weapon', defer)
            elseif id == 'maxAllMagic' then
                ok, message, result = moduleCall(mod, 'Player Progress', 'maxAllLevels', 'magic', defer)
            elseif id == 'weaponXp1000' then
                ok, message, result = moduleCall(mod, 'Player Progress', 'addWeaponXp', 1000, defer)
            elseif id == 'weaponXp10000' then
                ok, message, result = moduleCall(mod, 'Player Progress', 'addWeaponXp', 10000, defer)
            elseif id == 'statPoints1' then
                ok, message, result = moduleCall(mod, 'Player Progress', 'addStatPoints', 1, defer)
            elseif id == 'statPoints10' then
                ok, message, result = moduleCall(mod, 'Player Progress', 'addStatPoints', 10, defer)
            elseif id == 'jokerSlots1' then
                ok, message, result = moduleCall(mod, 'Player Progress', 'addJokerSlots', 1, defer)
            elseif id == 'jokerSlotsMax' then
                ok, message, result = moduleCall(mod, 'Player Progress', 'setJokerSlotsMax', defer)
            else
                ok, message = false, 'Not available.'
            end
            setResult(ok, message)
            if ok then
                refreshEconomy()
                noteProfileChange(result, S.message)
                requestMenuRender()
            end
            return
        end
        if action == 'jokerNav' then
            local delta = tonumber(value)
            if not delta then
                setResult(false, 'Invalid Joker step.')
                return
            end
            local ok, message = moduleCall(S.Jokers, 'Jokers', 'step', delta)
            setResult(ok, message)
            return
        end
        if action == 'jokerMode' then
            local ok, message = moduleCall(S.Jokers, 'Jokers', 'cycleMode')
            setResult(ok, message)
            return
        end
        if action == 'jokerSpawn' then
            local ok, message = moduleCall(S.Jokers, 'Jokers', 'spawnSelected')
            setResult(ok, message)
            return
        end
        if action == 'toggleCheat' then
            local ok, message = moduleCall(S.Cheats, 'Cheats', 'toggle', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'cheatAction' then
            local ok, message = moduleCall(S.Cheats, 'Cheats', 'perform', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'cheatMenu' then
            local fnName = tostring(value or '')
            local ok, message = moduleCall(S.CheatMenu, 'Mission controls', fnName)
            setResult(ok, message)
            return
        end
        if action == 'playerSelect' then
            local ok, message = moduleCall(S.Players, 'Players', 'select', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'playerAction' then
            local spec = type(value) == 'table' and value or {}
            if spec.id == nil then
                setResult(false, 'Invalid player action.')
                return
            end
            local ok, message = moduleCall(S.Players, 'Players', 'perform', tostring(spec.id), spec.key)
            setResult(ok, message)
            return
        end
        if action == 'playerTeam' then
            local ok, message = moduleCall(S.Players, 'Players', 'team', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'dropLoopToggle' then
            local ok, message = moduleCall(S.DropLoop, 'Item drops', 'toggleLoop')
            setResult(ok, message)
            return
        end
        if action == 'dropItemToggle' then
            local ok, message = moduleCall(S.DropLoop, 'Item drops', 'toggleItem', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'dropAdjust' then
            local spec = type(value) == 'table' and value or {}
            local ok, message = moduleCall(S.DropLoop, 'Item drops', 'adjust',
                tostring(spec.key or ''), tonumber(spec.delta) or 0)
            setResult(ok, message)
            return
        end
        if action == 'dropAmountPreset' then
            local ok, message = moduleCall(S.DropLoop, 'Item drops', 'setAmount', tonumber(value) or 1)
            setResult(ok, message)
            return
        end
        if action == 'cheatAdjust' then
            local spec = type(value) == 'table' and value or {}
            local delta = tonumber(spec.delta)
            if spec.key == nil or delta == nil then
                setResult(false, 'Invalid mod adjustment.')
                return
            end
            local ok, message = moduleCall(S.Cheats, 'Cheats', 'adjust', spec.key, delta)
            setResult(ok, message)
            return
        end
        if action == 'cheatReset' then
            local ok, message = moduleCall(S.Cheats, 'Cheats', 'reset', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'aimToggle' then
            local ok, message = moduleCall(S.Aimbot, 'Aimbot', 'toggle', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'aimCycle' then
            local ok, message = moduleCall(S.Aimbot, 'Aimbot', 'cycle', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'aimAdjust' then
            local spec = type(value) == 'table' and value or {}
            local delta = tonumber(spec.delta)
            if spec.key == nil or delta == nil then
                setResult(false, 'Invalid aim adjustment.')
                return
            end
            local ok, message = moduleCall(S.Aimbot, 'Aimbot', 'adjust', spec.key, delta)
            setResult(ok, message)
            return
        end
        if action == 'resetCheats' then
            local ok, message = moduleCall(S.Cheats, 'Cheats', 'resetAll')
            if ok then
                local worldOk, worldMessage = moduleCall(S.World, 'World', 'resetAll')
                if not worldOk and S.World ~= nil then
                    message = tostring(message or '') .. ' (' .. tostring(worldMessage or 'world reset incomplete') .. ')'
                end
                if S.CheatMenu ~= nil and type(S.CheatMenu.resetAll) == 'function' then
                    pcall(S.CheatMenu.resetAll)
                end
                if S.SelfRevive ~= nil and type(S.SelfRevive.resetAll) == 'function' then
                    pcall(S.SelfRevive.resetAll)
                end
                if S.DropLoop ~= nil and type(S.DropLoop.resetAll) == 'function' then
                    pcall(S.DropLoop.resetAll)
                end
                if S.Players ~= nil and type(S.Players.resetAll) == 'function' then
                    pcall(S.Players.resetAll)
                end
                if S.Aimbot ~= nil and type(S.Aimbot.reset) == 'function' then
                    pcall(S.Aimbot.reset)
                end
                if S.NoFriendlyFire ~= nil and type(S.NoFriendlyFire.resetAll) == 'function' then
                    pcall(S.NoFriendlyFire.resetAll)
                end
                if S.ExplodingHat ~= nil and type(S.ExplodingHat.resetAll) == 'function' then
                    pcall(S.ExplodingHat.resetAll)
                end
                if S.Jetpack ~= nil and type(S.Jetpack.resetAll) == 'function' then
                    pcall(S.Jetpack.resetAll)
                end
                for _, mod in ipairs({ S.Speedometer, S.AutoBhop, S.AimFov, S.AutoGrab, S.MoreEnemies,
                    S.MorePlayers, S.DataTweaks, S.WeaponShop }) do
                    if mod ~= nil and type(mod.resetAll) == 'function' then pcall(mod.resetAll) end
                end
                local saved = writeConfig()
                if saved then
                    message = tostring(message or 'Done.') .. ' Saved.'
                end
            end
            setResult(ok, message)
            return
        end
        -- World: weather, time of day, props and world toggles.
        if action == 'worldWeather' then
            local ok, message = moduleCall(S.World, 'World', 'setWeather', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'worldTime' then
            local ok, message = moduleCall(S.World, 'World', 'setTimeOfDay', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'worldReset' then
            local ok, message = moduleCall(S.World, 'World', 'resetAtmosphere')
            setResult(ok, message)
            return
        end
        if action == 'worldToggle' then
            local ok, message = moduleCall(S.World, 'World', 'toggle', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'cosmeticToggle' then
            local kind = tostring(value or '')
            local mod = S.DataTweaks
            local st = (mod and type(mod.state) == 'function') and select(2, pcall(mod.state)) or nil
            st = type(st) == 'table' and st or {}
            local ok, message
            if kind == 'skins' then
                ok, message = moduleCall(mod, 'Cosmetics', 'setUnlockSkins', st.unlockSkins ~= true)
            elseif kind == 'mounts' then
                ok, message = moduleCall(mod, 'Cosmetics', 'setUnlockMounts', st.unlockMounts ~= true)
            elseif kind == 'titles' then
                ok, message = moduleCall(mod, 'Cosmetics', 'setFreeTitles', st.freeTitles ~= true)
            else
                ok, message = false, 'Unknown cosmetic group.'
            end
            setResult(ok, message)
            return
        end
        if action == 'cosmeticBrowse' then
            local spec = type(value) == 'table' and value or {}
            local kind = tostring(spec.kind or 'skins')
            local delta = tonumber(spec.delta) or 0
            if type(S.cosmeticBrowse) ~= 'table' then S.cosmeticBrowse = { skins = 1, mounts = 1, titles = 1 } end
            local names = {}
            local mod = S.DataTweaks
            if mod and type(mod.catalog) == 'function' then
                local okCat, list = pcall(mod.catalog, kind)
                if okCat and type(list) == 'table' then names = list end
            end
            local count = #names
            if count < 1 then
                setResult(false, 'No entries loaded for that list yet.')
                return
            end
            local index = math.max(1, math.min(count, tonumber(S.cosmeticBrowse[kind]) or 1))
            index = ((index - 1 + delta) % count) + 1
            S.cosmeticBrowse[kind] = index
            setResult(true, '')
            return
        end
        if action == 'worldPropNav' then
            local delta = tonumber(value)
            if not delta then
                setResult(false, 'Invalid prop step.')
                return
            end
            local ok, message = moduleCall(S.World, 'World', 'propStep', delta)
            setResult(ok, message)
            return
        end
        if action == 'worldPropSpawn' then
            local ok, message = moduleCall(S.World, 'World', 'propSpawnId', tostring(value or ''))
            setResult(ok, message)
            return
        end
        if action == 'worldPropSpawnSelected' then
            local ok, message = moduleCall(S.World, 'World', 'propSpawnSelected')
            setResult(ok, message)
            return
        end
        if action == 'worldClearProps' then
            local ok, message = moduleCall(S.World, 'World', 'clearProps')
            setResult(ok, message)
            return
        end
    end

    -- Re-entrancy guard: an action must never start while another action is
    -- still running inside the same game-thread callback.
    local actionBusy = false
    local function handleAction(action, value)
        if actionBusy then
            log('action ignored while previous action is running: ' .. tostring(action))
            return
        end
        actionBusy = true
        local ok, err = pcall(handleActionInner, action, value)
        actionBusy = false
        -- Force the next menu render to rebuild module snapshots and redraw.
        pcall(invalidateStateCaches, true)
        if not ok then error(err, 0) end
    end

    local lastScheduledActionAt = -100
    local scheduledActionPending = false
    local scheduledActionPendingAt = -100
    local function scheduleAction(action, value)
        local now = os.clock()
        -- Drop clicks while a queued action from the same burst has not run
        -- yet, so a slow frame cannot build up a backlog of game-thread work.
        if scheduledActionPending and (now - scheduledActionPendingAt) < 1.0 then return end
        if now - lastScheduledActionAt < 0.10 then return end
        lastScheduledActionAt = now
        scheduledActionPending = true
        scheduledActionPendingAt = now
        local scheduled, scheduleError = pcall(function()
            ExecuteInGameThread(function()
                scheduledActionPending = false
                local ok, err = pcall(function()
                    handleAction(action, value)
                    requestMenuRender()
                end)
                if not ok then
                    reportError('action ' .. tostring(action), err)
                    S.message = 'Menu action failed. See UE4SS.log.'
                    S.messageIsError = true
                    requestMenuRender()
                end
            end)
        end)
        if not scheduled then
            scheduledActionPending = false
            reportError('schedule ' .. tostring(action), scheduleError)
        end
    end

    -- Slate mouse hit-testing on this UE 5.8 build does not deliver clicks to
    -- the overlay's buttons, and UE4SS script hooks on Blueprint functions do
    -- not fire under the 0.4.0.2 signature set. Route clicks ourselves: the
    -- input callback is a native key binding, and the layout above records
    -- each button's absolute viewport rectangle for hit-testing.
    --
    -- Click spam guard (v0.5.23): ignore clicks faster than 0.20 s and never
    -- rebuild the menu synchronously inside the click callback. Without this a
    -- rapid click burst queued many ExecuteInGameThread callbacks, each running
    -- an action plus a full UMG render in the same frame, which could crash the
    -- UE4SS Lua VM.
    local CLICK_GUARD_SECONDS = 0.20
    local lastClickAt = -100
    local ignoredClickCount = 0
    local lastIgnoredClickLogAt = -100
    local function clickAllowed(now)
        if now - lastClickAt < CLICK_GUARD_SECONDS then
            ignoredClickCount = ignoredClickCount + 1
            if now - lastIgnoredClickLogAt >= 2 then
                lastIgnoredClickLogAt = now
                log(string.format('menu click ignored: %.2f s guard active (%d ignored total)',
                    CLICK_GUARD_SECONDS, ignoredClickCount))
            end
            return false
        end
        lastClickAt = now
        return true
    end

    local function handleMouseClick()
        if not S.visible or not S.lastScene then return end
        if S.captureKey then
            local target = S.captureTarget
            S.captureKey = false
            S.captureTarget = nil
            if target == 'teleport' then
                S.message = 'Teleport key change cancelled.'
            elseif target == 'noclip' then
                S.message = 'Noclip key change cancelled.'
            elseif target == 'combat' then
                S.message = 'Combat Noclip toggle key change cancelled.'
            else
                S.message = 'Key change cancelled.'
            end
            S.messageIsError = false
            requestMenuRender()
            return
        end
        local controller = localController()
        if not U.valid(controller) then return end
        local libraryClass = StaticFindObject('/Script/UMG.WidgetLayoutLibrary')
        if not U.valid(libraryClass) then return end
        local library = libraryClass:GetCDO()
        local readOk, position = pcall(function()
            return library:GetMousePositionOnViewport(controller)
        end)
        if not readOk or not position then return end
        local mx, my = tonumber(position.X), tonumber(position.Y)
        if not mx or not my then return end
        local scene = S.lastScene
        local dpi = tonumber(scene.dpiScale) or 1
        local x, y = mx * dpi, my * dpi
        local target, inputHit
        for index = #scene.hits, 1, -1 do
            local hit = scene.hits[index]
            if (hit.kind == 'button' or hit.kind == 'input') and x >= hit.x and x <= hit.x + hit.width
                and y >= hit.y and y <= hit.y + hit.height then
                if hit.kind == 'button' then target = hit else inputHit = hit end
                if target or inputHit then
                    -- Topmost hit wins; a button drawn above an input takes priority.
                    if target or hit.kind == 'input' then break end
                end
            end
        end
        if not target and inputHit then
            if renderer and renderer.focusInput then renderer:focusInput(inputHit.id) end
            return
        end
        if renderer and renderer.clearInputFocus then renderer:clearInputFocus() end
        if not target then return end
        if target.enabled ~= false then
            local okAction, errAction = pcall(handleAction, target.action, target.value)
            if not okAction then
                reportError('action ' .. tostring(target.action), errAction)
                S.message = 'Menu action failed. See UE4SS.log.'
                S.messageIsError = true
            end
            requestMenuRender()
        end
    end

    renderer = CanvasView.new({
        getController = localController,
        layout = layout,
        onAction = scheduleAction,
        mousePanel = MousePanel,
        getMenu = getMenuManager,
        onLog = log,
        externalClicks = true,
        zOrder = 9960,
    })

    -- Passive ESP overlay: a second CanvasView host that draws plain text labels
    -- without MousePanel or hit targets. CanvasView.passive skips input widgets and
    -- marks the host HitTestInvisible, so gameplay mouse-look/clicks are untouched.
    local function espLayout(model, vp)
        local vpW = math.max(1, tonumber(vp and vp.width) or 1920)
        local vpH = math.max(1, tonumber(vp and vp.height) or 1080)
        local scene = {
            width = vpW,
            height = vpH,
            marginX = 0,
            marginY = 0,
            dpiScale = (vp and vp.dpiScale) or 1,
            commands = {},
            hits = {},
        }
        local entries = (type(model) == 'table' and type(model.entries) == 'table') and model.entries or {}
        local placed = {}
        local maxEntries = math.min(#entries, 64)
        local fontSize, lineHeight = 12, 18
        for index = 1, maxEntries do
            local entry = entries[index]
            if type(entry) == 'table' and type(entry.x) == 'number' and type(entry.y) == 'number'
                and entry.x == entry.x and entry.y == entry.y then
                local name = entry.name ~= nil and tostring(entry.name) or ''
                if name == '' then name = 'Target' end
                -- Aimbot returns world-unit (cm) distances; show meters.
                local distance = tonumber(entry.distance)
                local label = name
                if distance and distance == distance then
                    label = label .. '  ' .. tostring(math.floor(distance / 100)) .. 'm'
                end
                local width = math.min(vpW, math.max(36, #label * 7 + 12))
                local color = (distance and distance > 0 and distance <= 1500) and '#F28B82' or '#E2B969'
                local x = math.floor(entry.x)
                local y = math.floor(entry.y)
                x = math.max(2, math.min(vpW - width - 2, x))
                y = math.max(2, math.min(vpH - lineHeight - 2, y))
                -- Nudge overlapping labels down so names stay readable.
                for _ = 1, 12 do
                    local overlaps = false
                    for _, box in ipairs(placed) do
                        if x < box.x + box.width and x + width > box.x
                            and y < box.y + lineHeight and y + lineHeight > box.y then
                            overlaps = true
                            break
                        end
                    end
                    if not overlaps then break end
                    y = y + lineHeight
                    if y > vpH - lineHeight - 2 then
                        y = vpH - lineHeight - 2
                        break
                    end
                end
                placed[#placed + 1] = { x = x, y = y, width = width }
                scene.commands[#scene.commands + 1] = {
                    kind = 'text', text = label, x = x, y = y, width = width, height = lineHeight,
                    size = fontSize, color = color,
                }
            end
        end
        S.lastEspScene = scene
        return scene
    end

    espRenderer = CanvasView.new({
        getController = localController,
        layout = espLayout,
        passive = true,
        zOrder = 9940,
    })

    -- Speedometer HUD overlay (imported mod 31): own passive CanvasView,
    -- bottom-right, so it never touches the game's UMG HUD tree.
    local speedShown = false
    local function speedLayout(model, vp)
        local vpW = math.max(1, tonumber(vp and vp.width) or 1920)
        local vpH = math.max(1, tonumber(vp and vp.height) or 1080)
        local scene = {
            width = vpW, height = vpH, marginX = 0, marginY = 0,
            dpiScale = (vp and vp.dpiScale) or 1,
            commands = {}, hits = {},
        }
        if type(model) ~= 'table' then return scene end
        local unit = tostring(model.unitLabel or 'cm/s')
        local mult = tonumber(model.multiplier) or 1
        local function round(value) return math.floor((tonumber(value) or 0) * mult + 0.5) end
        local layout = tonumber(model.layout) or 1
        local lines = {}
        if layout == 1 then
            lines = {
                { 'SPEED  ' .. round(model.current) .. ' ' .. unit, '#F4E7CA', 14 },
                { 'AVG    ' .. round(model.average) .. ' ' .. unit, '#BCB1A3', 12 },
                { 'MAX    ' .. round(model.max) .. ' ' .. unit, '#E2B969', 12 },
            }
        elseif layout == 2 then
            lines = {
                { 'SPEED  ' .. round(model.current) .. ' ' .. unit, '#F4E7CA', 14 },
                { 'MAX    ' .. round(model.max) .. ' ' .. unit, '#E2B969', 12 },
            }
        else
            lines = { { 'SPEED  ' .. round(model.current) .. ' ' .. unit, '#F4E7CA', 14 } }
        end
        local width = 210
        local height = 18 + #lines * 22
        local x = math.max(12, vpW - width - 24)
        local y = math.max(12, vpH - height - 24)
        local c = scene.commands
        c[#c + 1] = { kind = 'bar', x = x, y = y, width = width, height = height,
            fraction = 1, color = '#17141D', alpha = 0.82 }
        c[#c + 1] = { kind = 'bar', x = x, y = y, width = 3, height = height,
            fraction = 1, color = '#E2B969', alpha = 1 }
        c[#c + 1] = { kind = 'bar', x = x, y = y, width = width, height = 1,
            fraction = 1, color = '#E2B969', alpha = 0.8 }
        for index, line in ipairs(lines) do
            c[#c + 1] = { kind = 'text', text = line[1], x = x + 14,
                y = y + 8 + (index - 1) * 22, width = width - 24,
                height = 20, size = line[3], color = line[2] }
        end
        return scene
    end
    local speedRenderer = CanvasView.new({
        getController = localController,
        layout = speedLayout,
        passive = true,
        zOrder = 9945,
    })
    local function hideSpeedOverlay()
        if speedShown or speedRenderer.attached then
            local ok, err = pcall(function() speedRenderer:render(nil) end)
            if not ok then reportError('speedometer-overlay', err) end
        end
        speedShown = false
    end
    local function updateSpeedOverlay()
        local spd = S.Speedometer
        if not S.enabled or spd == nil or type(spd.isEnabled) ~= 'function'
            or not spd.isEnabled() then
            hideSpeedOverlay()
            return
        end
        if type(spd.tick) == 'function' then
            local okTick, errTick = pcall(spd.tick)
            if not okTick then reportError('speedometer-tick', errTick) end
        end
        if type(spd.display) ~= 'function' then
            hideSpeedOverlay()
            return
        end
        local okModel, model = pcall(spd.display)
        if not okModel then
            reportError('speedometer-display', model)
            hideSpeedOverlay()
            return
        end
        if type(model) ~= 'table' or model.enabled ~= true then
            hideSpeedOverlay()
            return
        end
        local ok, err = pcall(function() speedRenderer:render(model) end)
        if not ok then
            reportError('speedometer-overlay', err)
            hideSpeedOverlay()
            return
        end
        speedShown = true
    end

    -- Startup toast: bottom-left "OUTLAW MENU vX LOADED" for 15 seconds.
    -- Startup toast: bottom-left "OUTLAW MENU vX LOADED" for 15 seconds.
    -- Its own passive CanvasView (HitTestInvisible, above ESP and below the
    -- menu) appears as soon as a PlayerController/world exists - including on
    -- the title screen - and never blocks mouse input. The 15 s timer starts
    -- when it first appears.
    local TOAST_SECONDS = 15
    local toastModel = { startup = VERSION }
    local toastShownAt = nil
    local toastDone = false
    local function toastLayout(model, vp)
        local vpW = math.max(1, tonumber(vp and vp.width) or 1920)
        local vpH = math.max(1, tonumber(vp and vp.height) or 1080)
        local scene = {
            width = vpW,
            height = vpH,
            marginX = 0,
            marginY = 0,
            dpiScale = (vp and vp.dpiScale) or 1,
            commands = {},
            hits = {},
        }
        local c = scene.commands
        local x = 24
        local w = math.min(372, math.max(220, vpW - 48))
        local h = 66
        local y = math.max(24, vpH - 210)
        local function bar(bx, by, bw, bh, color, alpha)
            c[#c + 1] = { kind = 'bar', x = bx, y = by, width = bw, height = bh,
                fraction = 1, color = color, alpha = alpha }
        end
        local function text(value, tx, ty, tw, th, size, color)
            c[#c + 1] = { kind = 'text', text = value, x = tx, y = ty, width = tw, height = th,
                size = size, color = color }
        end
        bar(x, y, w, h, '#17141D', 0.88)
        bar(x, y, 4, h, '#E2B969', 1)
        bar(x, y, w, 2, '#E2B969', 0.9)
        text('OUTLAW MENU v' .. VERSION .. ' LOADED', x + 16, y + 11, w - 28, 22, 15, '#F4E7CA')
        text('Mod menu ready - press INSERT or F8 to open', x + 16, y + 36, w - 24, 18, 11, '#E2B969')
        return scene
    end
    local toastRenderer = CanvasView.new({
        getController = localController,
        layout = toastLayout,
        passive = true,
        zOrder = 9950,
    })
    S.toastRenderer = toastRenderer
    local function hideStartupToast()
        if toastRenderer.attached or toastRenderer.host ~= nil then
            local ok, err = pcall(function() toastRenderer:render(nil) end)
            if not ok then reportError('toast', err) end
        end
    end
    local function updateStartupToast()
        if toastDone then return end
        if toastShownAt == nil then
            local ok, rendered = pcall(function() return toastRenderer:render(toastModel) end)
            if not ok then
                reportError('toast', rendered)
                return
            end
            if rendered == true and toastRenderer.attached then
                toastShownAt = os.time()
                log('startup toast shown: Outlaw Menu v' .. VERSION .. ' loaded (bottom-left, '
                    .. tostring(TOAST_SECONDS) .. ' s)')
            end
            return
        end
        if os.time() - toastShownAt >= TOAST_SECONDS then
            hideStartupToast()
            pcall(function() toastRenderer:discard(true) end)
            toastDone = true
            log('startup toast hidden after ' .. tostring(TOAST_SECONDS) .. ' s')
            return
        end
        local ok, rendered = pcall(function() return toastRenderer:render(toastModel) end)
        if not ok then reportError('toast', rendered) end
    end

    local espShown = false
    local function hideEspOverlay()
        if espShown or espRenderer.attached then
            local ok, err = pcall(function() espRenderer:render(nil) end)
            if not ok then reportError('esp', err) end
        end
        espShown = false
    end

    local function updateEspOverlay()
        local aimbot = S.Aimbot
        if not S.enabled or aimbot == nil or type(aimbot.espEntries) ~= 'function' then
            hideEspOverlay()
            return
        end
        if type(aimbot.espEnabled) == 'function' and not aimbot.espEnabled() then
            hideEspOverlay()
            return
        end
        local viewport
        local vpOk, vp = pcall(function() return espRenderer:viewport() end)
        if vpOk and type(vp) == 'table' and tonumber(vp.width) and tonumber(vp.height)
            and tonumber(vp.width) > 1 and tonumber(vp.height) > 1 then
            viewport = vp
        else
            viewport = { width = 2560, height = 1440, dpiScale = 1 }
        end
        local entriesOk, entries = pcall(aimbot.espEntries, viewport)
        if not entriesOk then
            reportError('esp', entries)
            hideEspOverlay()
            return
        end
        if type(entries) ~= 'table' or #entries == 0 then
            hideEspOverlay()
            return
        end
        local ok, err = pcall(function() espRenderer:render({ entries = entries }) end)
        if not ok then
            reportError('esp', err)
            espShown = false
            local hideOk, hideErr = pcall(function() espRenderer:render(nil) end)
            if not hideOk then reportError('esp', hideErr) end
            return
        end
        espShown = true
    end

    local function updateVisible()
        -- The game's PlayerController survives a lobby -> mission transition, so
        -- UMG hosts owned by it can persist into the new world. When the local
        -- controller/world no longer matches the attached menu, close the menu
        -- (releasing cursor/UI input) and discard the old host completely.
        local curOk, cur = pcall(function() return renderer:isCurrent() end)
        if not (curOk and cur) then
            local hadView = S.visible or renderer.attached == true or renderer.host ~= nil
                or renderer.controller ~= nil or renderer.mouse ~= nil
            if hadView then
                if S.visible then log('world/controller changed while menu open: menu closed') end
                if profileSaveAt then flushProfileSave(true, 'world-change') end
                S.visible = false
                S.captureKey = false
                S.captureTarget = nil
                invalidateStateCaches(true)
                local okDiscard, errDiscard = pcall(function() renderer:discard(true) end)
                if not okDiscard then reportError('discard', errDiscard) end
                releaseGameplayInput('world-change')
                local controller = localController()
                local nativeOpen = false
                if U.valid(controller) then nativeOpen = nativeMenuOpenFor(controller) == true end
                inputRecoveryWaitingNative = nativeOpen
                lastNativeOpen = nativeOpen
                lastNativeProbeAt = 0
                scheduleInputRecovery(8)
            end
            return
        end
        if not S.visible then return end
        refreshEconomy()
        renderMenu()
    end

    -- UE4SS RegisterKeyBind callbacks can run nested inside UE4SS's Lua
    -- bridge. Doing menu work there (and especially calling
    -- ExecuteInGameThread, which re-enters Lua from C++) corrupted the Lua
    -- VM under rapid F8 toggles ("UFunction expected 1 parameters, received
    -- 2", "Ref was not function", then an AV inside UE4SS; v0.5.31 stress
    -- crash 2027-01-01 21:41:47). Input callbacks now only record an
    -- intent; the 33 ms menu loop performs the work as a top-level callback.
    local pendingInputs = {}
    local pendingMenuToggle = false
    local pendingClick = false
    local clickPending = false
    local lastMenuToggleAt = -100
    local processQueuedInput
    local function queueInput(kind, value)
        if #pendingInputs >= 12 then return false end
        pendingInputs[#pendingInputs + 1] = { kind = kind, value = value }
        return true
    end
    local function drainPendingInputs()
        if pendingMenuToggle then
            pendingMenuToggle = false
            local now = os.clock()
            if now - lastMenuToggleAt >= 0.20 then
                lastMenuToggleAt = now
                local toggled, err = pcall(toggleMenu)
                if not toggled then reportError('key menu', err) end
            end
        end
        if pendingClick then
            pendingClick = false
            clickPending = false
            local clicked, err = pcall(handleMouseClick)
            if not clicked then reportError('click', err) end
        end
        if #pendingInputs > 0 then
            local batch = pendingInputs
            pendingInputs = {}
            for _, item in ipairs(batch) do
                local ok, err = pcall(processQueuedInput, item.kind, item.value)
                if not ok then reportError('input ' .. tostring(item.kind), err) end
            end
        end
    end
    local function bindMenuKey(code, label)
        local ok, result = pcall(RegisterKeyBind, code, function()
            pendingMenuToggle = true
        end)
        if ok then log('menu key bound: ' .. label)
        else log('could not bind key ' .. label .. ': ' .. tostring(result)) end
    end

    -- Rebindable Noclip (default N), Teleport-to-Look (default J) and Combat
    -- Noclip toggle (default H) hotkeys. Chosen keys are stored in config.txt
    -- next to the Scripts folder. Movement keys, R (boost), F8/Insert (menu)
    -- and F9-F12 (UE4SS console/fullscreen/screenshot) are intentionally not
    -- offered as bindings.
    local NOCLIP_KEY_DEFAULT = 'N'
    local TELEPORT_KEY_DEFAULT = 'J'
    local COMBAT_KEY_DEFAULT = 'H'
    local KEY_DEFS = {}
    local function addKeyDef(id, label, vk, ue)
        KEY_DEFS[#KEY_DEFS + 1] = { id = id, label = label, vk = vk, ue = ue }
    end
    for _, name in ipairs({ 'B', 'C', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O', 'P',
        'Q', 'T', 'U', 'V', 'X', 'Y', 'Z' }) do
        addKeyDef(name, name, string.byte(name), name)
    end
    for index = 1, 7 do addKeyDef('F' .. index, 'F' .. index, 0x6F + index, 'F' .. index) end
    addKeyDef('DELETE', 'Delete', 0x2E, 'Delete')
    addKeyDef('HOME', 'Home', 0x24, 'Home')
    addKeyDef('END', 'End', 0x23, 'End')
    addKeyDef('PAGEUP', 'Page Up', 0x21, 'PageUp')
    addKeyDef('PAGEDOWN', 'Page Down', 0x22, 'PageDown')
    local keyById = {}
    for _, def in ipairs(KEY_DEFS) do keyById[def.id] = def end

    local modRoot = scriptDir:match('^(.*)/') or scriptDir
    local configPath = modRoot .. '/config.txt'

    local function encodeConfigText(text)
        return (tostring(text):gsub('[^%w%-_%.]', function(ch)
            return string.format('%%%02X', string.byte(ch))
        end))
    end
    local function decodeConfigText(text)
        return (tostring(text):gsub('%%(%x%x)', function(hex)
            return string.char(tonumber(hex, 16))
        end))
    end
    local function readConfigFile()
        local data = {}
        local handle = io and io.open and io.open(configPath, 'r')
        if not handle then return data end
        local content = handle:read('*a')
        handle:close()
        if type(content) ~= 'string' then return data end
        for line in content:gmatch('[^\r\n]+') do
            local trimmed = line:match('^%s*(.-)%s*$')
            if trimmed ~= '' and trimmed:sub(1, 1) ~= '#' then
                local key, raw = trimmed:match('^([%w_%.%-]+)%s*=%s*(.*)$')
                if key and raw then
                    local value = decodeConfigText(raw:gsub('%s+$', ''))
                    local parts = {}
                    for part in key:gmatch('[^%.]+') do parts[#parts + 1] = part end
                    if #parts > 0 then
                        local node = data
                        for index = 1, #parts - 1 do
                            local part = tonumber(parts[index]) or parts[index]
                            if type(node[part]) ~= 'table' then node[part] = {} end
                            node = node[part]
                        end
                        local last = tonumber(parts[#parts]) or parts[#parts]
                        node[last] = value
                    end
                end
            end
        end
        return data
    end
    local function flattenConfig(prefix, value, lines)
        if value == nil then return end
        if type(value) == 'table' then
            for key, item in pairs(value) do
                flattenConfig(prefix .. '.' .. tostring(key), item, lines)
            end
        elseif type(value) == 'boolean' then
            lines[#lines + 1] = prefix .. '=' .. (value and '1' or '0')
        elseif type(value) == 'number' then
            if value == value and value ~= math.huge and value ~= -math.huge then
                lines[#lines + 1] = prefix .. '=' .. string.format('%.14g', value)
            end
        elseif type(value) == 'string' then
            lines[#lines + 1] = prefix .. '=' .. encodeConfigText(value)
        end
    end
    local function exportModuleSettings(module)
        if module == nil or type(module.exportSettings) ~= 'function' then return nil end
        local ok, data = pcall(module.exportSettings)
        if ok and type(data) == 'table' then return data end
        return nil
    end
    do -- profile helpers and actions (scoped to stay under Lua's local limit)
    PF.sections = { 'cheats', 'aim', 'selfRevive', 'world', 'drop', 'players',
        'noFriendlyFire', 'explodingHat', 'jetpack', 'speedometer', 'autoBhop', 'aimFov',
        'autoGrab', 'moreEnemies', 'morePlayers', 'dataTweaks' }
    PF.keyFields = { 'noclipKey', 'noclipSpeed', 'teleportKey', 'combatKey' }
    local MAX_PROFILES = 12

    local function sanitizeProfileName(text)
        text = tostring(text or ''):gsub('[%c]', ' '):gsub('%s+', ' ')
        text = text:gsub('^%s+', ''):gsub('%s+$', '')
        if #text > 28 then text = text:sub(1, 28):gsub('%s+$', '') end
        return text
    end

    local function cleanProfileSettings(raw)
        local out = {}
        if type(raw) ~= 'table' then return out end
        for _, name in ipairs(PF.sections) do
            if type(raw[name]) == 'table' then out[name] = raw[name] end
        end
        for _, key in ipairs(PF.keyFields) do
            if raw[key] ~= nil and raw[key] ~= '' then out[key] = raw[key] end
        end
        return out
    end

    local function ensureProfileState()
        local st = S.modProfiles
        if type(st) ~= 'table' then
            st = { list = {}, active = 1, selected = 1, defaultIndex = nil }
            S.modProfiles = st
        end
        if type(st.list) ~= 'table' or #st.list == 0 then
            st.list = { { name = 'Default', settings = {} } }
            st.active, st.selected, st.defaultIndex = 1, 1, nil
        end
        st.active = math.max(1, math.min(#st.list, tonumber(st.active) or 1))
        st.selected = math.max(1, math.min(#st.list, tonumber(st.selected) or st.active))
        if st.defaultIndex ~= nil and not st.list[tonumber(st.defaultIndex) or 0] then
            st.defaultIndex = nil
        end
        return st
    end

    local function exportCurrentProfileSettings()
        local settings = {}
        local function grab(name, module) settings[name] = exportModuleSettings(module) end
        grab('cheats', S.Cheats)
        grab('aim', S.Aimbot)
        grab('selfRevive', S.SelfRevive)
        grab('world', S.World)
        grab('drop', S.DropLoop)
        grab('players', S.Players)
        grab('noFriendlyFire', S.NoFriendlyFire)
        grab('explodingHat', S.ExplodingHat)
        grab('jetpack', S.Jetpack)
        grab('speedometer', S.Speedometer)
        grab('autoBhop', S.AutoBhop)
        grab('aimFov', S.AimFov)
        grab('autoGrab', S.AutoGrab)
        grab('moreEnemies', S.MoreEnemies)
        grab('morePlayers', S.MorePlayers)
        grab('dataTweaks', S.DataTweaks)
        settings.noclipKey = S.noclipKey and S.noclipKey.id or 'none'
        settings.teleportKey = S.teleportKey and S.teleportKey.id or 'none'
        settings.combatKey = S.combatKey and S.combatKey.id or 'none'
        settings.noclipSpeed = tostring(S.noclipSpeed or Noclip.getSpeedMultiplier())
        return settings
    end

    PF.build = function(data)
        local list = {}
        local active, defaultIndex = 1, nil
        local migrated = false
        local pdata = type(data) == 'table' and data.profile or nil
        local count = type(pdata) == 'table' and tonumber(pdata.count) or nil
        if type(pdata) == 'table' and count and count >= 1 then
            for i = 1, count do
                local raw = pdata[i]
                if type(raw) == 'table' then
                    local name = type(raw.name) == 'string' and sanitizeProfileName(raw.name) or ''
                    if name == '' then name = 'Profile ' .. i end
                    list[#list + 1] = { name = name, settings = cleanProfileSettings(raw.settings) }
                end
            end
            active = tonumber(pdata.active) or 1
            local d = pdata.default
            if d ~= nil and d ~= 'none' and d ~= '' then
                local n = tonumber(d)
                if n and list[n] then defaultIndex = n end
            end
        end
        if #list == 0 then
            local legacy = {}
            local any = false
            for _, name in ipairs(PF.sections) do
                if type(data) == 'table' and type(data[name]) == 'table' then
                    legacy[name] = data[name]
                    any = true
                end
            end
            if any and type(data) == 'table' then
                for _, key in ipairs(PF.keyFields) do
                    if data[key] ~= nil then legacy[key] = data[key] end
                end
                list[1] = { name = 'Default', settings = legacy }
                active, defaultIndex, migrated = 1, 1, true
            else
                list[1] = { name = 'Default', settings = {} }
                active = 1
            end
        end
        if active < 1 or active > #list then active = 1 end
        if defaultIndex and not list[defaultIndex] then defaultIndex = nil end
        S.modProfiles = { list = list, active = active, selected = active, defaultIndex = defaultIndex }
        return S.modProfiles, migrated
    end

    writeConfig = function()
        local handle = io and io.open and io.open(configPath, 'w')
        if not handle then return false end
        local st = ensureProfileState()
        local lines = {}
        lines[#lines + 1] = '# Outlaw Menu settings'
        lines[#lines + 1] = 'noclipKey=' .. encodeConfigText(S.noclipKey and S.noclipKey.id or 'none')
        lines[#lines + 1] = 'noclipSpeed=' .. tostring(S.noclipSpeed or Noclip.getSpeedMultiplier())
        lines[#lines + 1] = 'teleportKey=' .. encodeConfigText(S.teleportKey and S.teleportKey.id or 'none')
        lines[#lines + 1] = 'combatKey=' .. encodeConfigText(S.combatKey and S.combatKey.id or 'none')
        lines[#lines + 1] = 'profileVersion=2'
        lines[#lines + 1] = 'profile.count=' .. tostring(#st.list)
        lines[#lines + 1] = 'profile.active=' .. tostring(st.active or 1)
        lines[#lines + 1] = 'profile.default=' .. (st.defaultIndex and tostring(st.defaultIndex) or 'none')
        local body = {}
        -- Legacy top-level sections mirror the current live settings so an
        -- older Outlaw Menu version can still read this config.txt.
        flattenConfig('cheats', exportModuleSettings(S.Cheats), body)
        flattenConfig('aim', exportModuleSettings(S.Aimbot), body)
        flattenConfig('selfRevive', exportModuleSettings(S.SelfRevive), body)
        flattenConfig('world', exportModuleSettings(S.World), body)
        flattenConfig('drop', exportModuleSettings(S.DropLoop), body)
        flattenConfig('players', exportModuleSettings(S.Players), body)
        flattenConfig('noFriendlyFire', exportModuleSettings(S.NoFriendlyFire), body)
        flattenConfig('explodingHat', exportModuleSettings(S.ExplodingHat), body)
        flattenConfig('jetpack', exportModuleSettings(S.Jetpack), body)
        flattenConfig('speedometer', exportModuleSettings(S.Speedometer), body)
        flattenConfig('autoBhop', exportModuleSettings(S.AutoBhop), body)
        flattenConfig('aimFov', exportModuleSettings(S.AimFov), body)
        flattenConfig('autoGrab', exportModuleSettings(S.AutoGrab), body)
        flattenConfig('moreEnemies', exportModuleSettings(S.MoreEnemies), body)
        flattenConfig('morePlayers', exportModuleSettings(S.MorePlayers), body)
        flattenConfig('dataTweaks', exportModuleSettings(S.DataTweaks), body)
        -- Hotkeys and Noclip speed save immediately, so keep the active
        -- profile's copies in sync with the live values.
        local activeProfile = st.list[st.active or 1]
        if activeProfile and type(activeProfile.settings) == 'table' then
            activeProfile.settings.noclipKey = S.noclipKey and S.noclipKey.id or 'none'
            activeProfile.settings.teleportKey = S.teleportKey and S.teleportKey.id or 'none'
            activeProfile.settings.combatKey = S.combatKey and S.combatKey.id or 'none'
            activeProfile.settings.noclipSpeed = tostring(S.noclipSpeed or Noclip.getSpeedMultiplier())
        end
        for i, prof in ipairs(st.list) do
            flattenConfig('profile.' .. i, {
                name = prof.name or ('Profile ' .. i),
                settings = prof.settings or {},
            }, body)
        end
        table.sort(body)
        for _, line in ipairs(body) do lines[#lines + 1] = line end
        handle:write(table.concat(lines, '\n') .. '\n')
        handle:close()
        return true
    end
    writeNoclipConfig = function()
        return writeConfig()
    end
    saveModSettings = function()
        local st = ensureProfileState()
        local sel = st.list[st.selected]
        sel.settings = exportCurrentProfileSettings()
        st.active = st.selected
        local saved = writeConfig()
        if saved then
            log('profile saved: ' .. tostring(sel.name) .. ' (config.txt)')
            return true, 'Profile "' .. tostring(sel.name) .. '" saved to config.txt.'
        end
        log('profile save failed: config.txt is not writable')
        return false, 'Could not save profile (config.txt not writable).'
    end
    clearAllKeybinds = function()
        S.noclipKey = nil
        S.teleportKey = nil
        S.combatKey = nil
        S.captureKey = false
        S.captureTarget = nil
        local st = ensureProfileState()
        for _, prof in ipairs(st.list) do
            if type(prof.settings) == 'table' then
                prof.settings.noclipKey = 'none'
                prof.settings.teleportKey = 'none'
                prof.settings.combatKey = 'none'
            end
        end
        local saved = writeConfig()
        log('all mod hotkeys unbound (noclip/teleport/combat)')
        if saved then
            return true, 'All mod hotkeys unbound and saved. Keys: Unbound.'
        end
        return false, 'All mod hotkeys unbound for this session (config.txt not writable).'
    end
    applySavedProfile = function(data)
        if type(data) ~= 'table' then return false end
        local parts = {}
        local function applySection(name, module, label)
            local section = data[name]
            if type(section) ~= 'table' or module == nil then return end
            local fn = module.importSettings
            if type(fn) ~= 'function' then return end
            local ok, err = pcall(fn, section)
            if ok then
                parts[#parts + 1] = label
            else
                log('saved ' .. label .. ' settings restore failed: ' .. tostring(err))
            end
        end
        applySection('cheats', S.Cheats, 'combat')
        applySection('aim', S.Aimbot, 'aim')
        applySection('selfRevive', S.SelfRevive, 'self revive')
        applySection('world', S.World, 'world')
        applySection('drop', S.DropLoop, 'drop loop')
        applySection('players', S.Players, 'players')
        applySection('noFriendlyFire', S.NoFriendlyFire, 'no friendly fire')
        applySection('explodingHat', S.ExplodingHat, 'exploding hat')
        applySection('jetpack', S.Jetpack, 'jetpack')
        applySection('speedometer', S.Speedometer, 'speedometer')
        applySection('autoBhop', S.AutoBhop, 'auto bhop dash')
        applySection('aimFov', S.AimFov, 'ads fov boost')
        applySection('autoGrab', S.AutoGrab, 'auto grabber')
        applySection('moreEnemies', S.MoreEnemies, 'more enemies')
        applySection('morePlayers', S.MorePlayers, 'more players')
        applySection('dataTweaks', S.DataTweaks, 'title & joker tweaks')
        if #parts > 0 then
            log('saved mod profile loaded: ' .. table.concat(parts, ', '))
            return true
        end
        return false
    end

    local function profileReadNameInput()
        local text = ''
        if renderer and type(renderer.input) == 'function' then
            local ok, value = pcall(function() return renderer:input('profileName') end)
            if ok and type(value) == 'string' then text = value end
        end
        return sanitizeProfileName(text)
    end

    local function profileNameTaken(name, exceptIndex)
        local st = ensureProfileState()
        local lower = tostring(name):lower()
        for i, prof in ipairs(st.list) do
            if i ~= exceptIndex and tostring(prof.name):lower() == lower then return true end
        end
        return false
    end

    PF.prev = function()
        local st = ensureProfileState()
        local n = #st.list
        if n <= 1 then return true, 'Only one profile - click NEW to add another.' end
        st.selected = ((st.selected - 2) % n) + 1
        return true, 'Selected profile: ' .. tostring(st.list[st.selected].name)
    end
    PF.next = function()
        local st = ensureProfileState()
        local n = #st.list
        if n <= 1 then return true, 'Only one profile - click NEW to add another.' end
        st.selected = (st.selected % n) + 1
        return true, 'Selected profile: ' .. tostring(st.list[st.selected].name)
    end
    PF.save = function()
        local st = ensureProfileState()
        local sel = st.list[st.selected]
        local typed = profileReadNameInput()
        if typed ~= '' and typed ~= sel.name then
            if profileNameTaken(typed, st.selected) then
                return false, 'A profile named "' .. typed .. '" already exists.'
            end
            log('profile renamed: ' .. tostring(sel.name) .. ' -> ' .. typed)
            sel.name = typed
        end
        sel.settings = exportCurrentProfileSettings()
        st.active = st.selected
        local ok = writeConfig()
        if ok then
            log('profile saved: ' .. tostring(sel.name) .. ' (config.txt)')
            return true, 'Profile "' .. tostring(sel.name) .. '" saved to config.txt.'
        end
        return false, 'Could not save profile (config.txt not writable).'
    end
    PF.load = function()
        local st = ensureProfileState()
        local sel = st.list[st.selected]
        local applied = false
        if PF.applyRuntime then
            applied = PF.applyRuntime(sel.settings)
        else
            applied = applySavedProfile(sel.settings)
        end
        st.active = st.selected
        writeConfig()
        log('profile loaded: ' .. tostring(sel.name))
        if applied then
            return true, 'Profile "' .. tostring(sel.name) .. '" loaded.'
        end
        return true, 'Profile "' .. tostring(sel.name) .. '" loaded (no saved options in it yet).'
    end
    PF.new = function(value)
        local st = ensureProfileState()
        if #st.list >= MAX_PROFILES then
            return false, 'Profile limit reached (' .. MAX_PROFILES .. '). Delete one first.'
        end
        local name = sanitizeProfileName(type(value) == 'string' and value or profileReadNameInput())
        if name == '' then
            local i = #st.list + 1
            repeat
                name = 'Profile ' .. i
                i = i + 1
            until not profileNameTaken(name, nil)
        end
        if profileNameTaken(name, nil) then
            return false, 'A profile named "' .. name .. '" already exists.'
        end
        st.list[#st.list + 1] = { name = name, settings = exportCurrentProfileSettings() }
        st.selected = #st.list
        st.active = st.selected
        local ok = writeConfig()
        log('profile created: ' .. name)
        if ok then
            return true, 'Profile "' .. name .. '" created from current settings.'
        end
        return false, 'Profile "' .. name .. '" created for this session (config.txt not writable).'
    end
    PF.rename = function(value)
        local st = ensureProfileState()
        local sel = st.list[st.selected]
        local name = sanitizeProfileName(type(value) == 'string' and value or profileReadNameInput())
        if name == '' then return false, 'Type a profile name in the name box first.' end
        if name == sel.name then return true, 'Profile name unchanged.' end
        if profileNameTaken(name, st.selected) then
            return false, 'A profile named "' .. name .. '" already exists.'
        end
        local old = tostring(sel.name)
        sel.name = name
        writeConfig()
        log('profile renamed: ' .. old .. ' -> ' .. name)
        return true, 'Profile renamed to "' .. name .. '".'
    end
    PF.delete = function()
        local st = ensureProfileState()
        if #st.list <= 1 then return false, 'Cannot delete the only profile.' end
        local removed = st.selected
        local sel = st.list[removed]
        table.remove(st.list, removed)
        if st.defaultIndex == removed then st.defaultIndex = nil
        elseif st.defaultIndex and st.defaultIndex > removed then st.defaultIndex = st.defaultIndex - 1 end
        if st.active == removed then st.active = 1
        elseif st.active > removed then st.active = st.active - 1 end
        st.selected = math.min(removed, #st.list)
        writeConfig()
        log('profile deleted: ' .. tostring(sel.name))
        return true, 'Profile "' .. tostring(sel.name) .. '" deleted.'
    end
    PF.default = function()
        local st = ensureProfileState()
        local sel = st.list[st.selected]
        if st.defaultIndex == st.selected then
            st.defaultIndex = nil
            writeConfig()
            log('startup default profile cleared')
            return true, 'Startup default cleared (no profile loads automatically at launch).'
        end
        st.defaultIndex = st.selected
        writeConfig()
        log('startup default profile: ' .. tostring(sel.name))
        return true, 'Startup default set to "' .. tostring(sel.name) .. '" - it loads automatically each launch.'
    end

    end -- profile helpers scope

    local function pickTeleportDefault(avoidId)
        for _, id in ipairs({ 'J', 'K', 'L', 'B', 'H', 'O', 'P', 'U', 'Z' }) do
            if keyById[id] and id ~= avoidId then return keyById[id] end
        end
        return keyById[TELEPORT_KEY_DEFAULT]
    end
    local function pickCombatDefault(used)
        for _, id in ipairs({ 'H', 'K', 'L', 'O', 'P', 'U', 'Z', 'G', 'M', 'T' }) do
            if keyById[id] and not used[id] then return keyById[id] end
        end
        return keyById[COMBAT_KEY_DEFAULT]
    end

    local savedConfig = readConfigFile()
    do
        local stateAtBoot, migrated = PF.build(savedConfig)
        local bootIndex = stateAtBoot.defaultIndex or stateAtBoot.active
        local bootProfile = stateAtBoot.list[bootIndex]
        local bootSettings = bootProfile and bootProfile.settings or nil
        if migrated then
            log('legacy saved settings migrated to profile "Default" (startup default)')
        end
        if bootSettings then
            for _, key in ipairs(PF.keyFields) do
                if bootSettings[key] ~= nil then savedConfig[key] = bootSettings[key] end
            end
        end
        PF.bootSettings = bootSettings
        PF.bootName = bootProfile and bootProfile.name or 'Default'
        PF.bootIsDefault = stateAtBoot.defaultIndex ~= nil
    end
    local savedKey, noclipKeySource
    if savedConfig.noclipKey == nil then
        savedKey, noclipKeySource = keyById[NOCLIP_KEY_DEFAULT], 'default'
    elseif savedConfig.noclipKey == 'none' or savedConfig.noclipKey == '' then
        savedKey, noclipKeySource = nil, 'unbound'
    else
        savedKey = keyById[savedConfig.noclipKey]
        if savedKey then
            noclipKeySource = 'config'
        else
            log('unknown noclip key in config.txt; using default')
            savedKey, noclipKeySource = keyById[NOCLIP_KEY_DEFAULT], 'default'
        end
    end
    S.noclipKey = savedKey
    local savedTeleportKey, teleportKeySource
    if savedConfig.teleportKey == nil then
        savedTeleportKey = pickTeleportDefault(S.noclipKey and S.noclipKey.id)
        teleportKeySource = 'default'
    elseif savedConfig.teleportKey == 'none' or savedConfig.teleportKey == '' then
        savedTeleportKey, teleportKeySource = nil, 'unbound'
    else
        savedTeleportKey = keyById[savedConfig.teleportKey]
        teleportKeySource = 'config'
        if not savedTeleportKey then
            log('unknown teleport key in config.txt; using default')
            savedTeleportKey = pickTeleportDefault(S.noclipKey and S.noclipKey.id)
            teleportKeySource = 'default'
        end
    end
    if savedTeleportKey and S.noclipKey and savedTeleportKey.id == S.noclipKey.id then
        log('teleport key in config.txt conflicts with noclip key; using default')
        savedTeleportKey = pickTeleportDefault(S.noclipKey.id)
        teleportKeySource = 'default'
    end
    S.teleportKey = savedTeleportKey
    local savedSpeedId = savedConfig.noclipSpeed
    local speedOk = false
    if savedSpeedId ~= nil then
        speedOk = Noclip.setSpeedMultiplier(tonumber(savedSpeedId))
    end
    if not speedOk then Noclip.setSpeedMultiplier(Noclip.DEFAULT_SPEED_MULTIPLIER) end
    S.noclipSpeed = Noclip.getSpeedMultiplier()
    if speedOk then
        log(string.format('noclip speed preset: %.0fx (from config.txt)', S.noclipSpeed))
    else
        log(string.format('noclip speed preset: %.0fx (default)', S.noclipSpeed))
    end

    local hotkeyUsed = {}
    if S.noclipKey then hotkeyUsed[S.noclipKey.id] = true end
    if S.teleportKey then hotkeyUsed[S.teleportKey.id] = true end
    local savedCombatKey, combatKeySource
    if savedConfig.combatKey == nil then
        savedCombatKey = pickCombatDefault(hotkeyUsed)
        combatKeySource = 'default'
    elseif savedConfig.combatKey == 'none' or savedConfig.combatKey == '' then
        savedCombatKey, combatKeySource = nil, 'unbound'
    else
        savedCombatKey = keyById[savedConfig.combatKey]
        if savedCombatKey and hotkeyUsed[savedCombatKey.id] then
            log('combat key in config.txt conflicts with another hotkey; using default')
            savedCombatKey = pickCombatDefault(hotkeyUsed)
            combatKeySource = 'default'
        elseif savedCombatKey then
            combatKeySource = 'config'
        else
            savedCombatKey = pickCombatDefault(hotkeyUsed)
            combatKeySource = 'default'
        end
    end
    S.combatKey = savedCombatKey
    if S.combatKey then hotkeyUsed[S.combatKey.id] = true end

    local keyBindOk = {}
    local function rejectKey(def, message)
        S.message = 'That key is already used for ' .. message .. '. Pick another.'
        S.messageIsError = true
        if S.visible then renderMenu() end
        return false
    end
    local function setNoclipKey(def)
        if S.teleportKey and def.id == S.teleportKey.id then
            rejectKey(def, 'Teleport-to-Look')
            return
        end
        if S.combatKey and def.id == S.combatKey.id then
            rejectKey(def, 'Combat Noclip toggle')
            return
        end
        S.noclipKey = def
        S.captureKey = false
        S.captureTarget = nil
        local saved = writeNoclipConfig()
        S.message = 'Noclip key set to ' .. def.label
            .. (saved and '. Saved.' or ' for this session (config.txt not writable).')
        S.messageIsError = not saved
        log('noclip hotkey set to ' .. def.label .. (saved and '' or ' (config write failed)'))
        if S.visible then renderMenu() end
    end
    local function setTeleportKey(def)
        if S.noclipKey and def.id == S.noclipKey.id then
            rejectKey(def, 'Noclip')
            return
        end
        if S.combatKey and def.id == S.combatKey.id then
            rejectKey(def, 'Combat Noclip toggle')
            return
        end
        S.teleportKey = def
        S.captureKey = false
        S.captureTarget = nil
        local saved = writeNoclipConfig()
        S.message = 'Teleport key set to ' .. def.label
            .. (saved and '. Saved.' or ' for this session (config.txt not writable).')
        S.messageIsError = not saved
        log('teleport hotkey set to ' .. def.label .. (saved and '' or ' (config write failed)'))
        if S.visible then renderMenu() end
    end
    local function setCombatToggleKey(def)
        if S.noclipKey and def.id == S.noclipKey.id then
            rejectKey(def, 'Noclip')
            return
        end
        if S.teleportKey and def.id == S.teleportKey.id then
            rejectKey(def, 'Teleport-to-Look')
            return
        end
        S.combatKey = def
        S.captureKey = false
        S.captureTarget = nil
        local saved = writeNoclipConfig()
        S.message = 'Combat Noclip toggle key set to ' .. def.label
            .. (saved and '. Saved.' or ' for this session (config.txt not writable).')
        S.messageIsError = not saved
        log('combat noclip hotkey set to ' .. def.label .. (saved and '' or ' (config write failed)'))
        if S.visible then renderMenu() end
    end
    local function toggleNoclipHotkey()
        if S.captureKey then return end
        local ok, err = pcall(function()
            handleAction('toggleNoclip')
            if S.visible then renderMenu() end
        end)
        if not ok then reportError('noclip key', err) end
    end
    local function toggleCombatHotkey()
        if S.captureKey then return end
        local ok, err = pcall(function()
            handleAction('toggleNoclipCombat')
            if S.visible then renderMenu() end
        end)
        if not ok then reportError('combat noclip key', err) end
    end
    local function triggerTeleportHotkey()
        if S.captureKey then return end
        local ok, err = pcall(function()
            local teleOk, message = moduleCall(S.Teleport, 'Teleport', 'teleportToLook')
            S.message = tostring(message or '')
            S.messageIsError = not teleOk
            if S.visible then renderMenu() end
        end)
        if not ok then reportError('teleport key', err) end
    end
    local function onCandidateKey(def)
        if S.captureKey then
            local target = S.captureTarget
            if target == 'teleport' then
                setTeleportKey(def)
            elseif target == 'noclip' then
                setNoclipKey(def)
            elseif target == 'combat' then
                setCombatToggleKey(def)
            else
                setNoclipKey(def)
            end
            return
        end
        if S.teleportKey and S.teleportKey.id == def.id then
            triggerTeleportHotkey()
            return
        end
        if S.noclipKey and S.noclipKey.id == def.id then
            toggleNoclipHotkey()
            return
        end
        if S.combatKey and S.combatKey.id == def.id then toggleCombatHotkey() end
    end
    processQueuedInput = function(kind, value)
        if kind == 'key' then
            onCandidateKey(value)
        elseif kind == 'shop' then
            if S.captureKey then return end
            local shopOk, shopMessage = moduleCall(S.WeaponShop, 'Weapon shop', 'toggle')
            S.message = tostring(shopMessage or '')
            S.messageIsError = not shopOk
            if S.visible then renderMenu() end
        end
    end
    -- Only bind the keys that are actually in use (default N / H / J). All
    -- other candidate keys are registered lazily when the user starts a key
    -- capture, so ordinary gameplay key presses stay out of Lua callbacks.
    local keyBindRegistered = {}
    local function registerCandidateKey(def)
        if def == nil then return true end
        if keyBindRegistered[def.id] then return keyBindOk[def.id] ~= false end
        keyBindRegistered[def.id] = true
        local ok, result = pcall(RegisterKeyBind, def.vk, function()
            -- While the profile name box has keyboard focus, letters belong
            -- to the text field - do not also trigger a mod hotkey.
            if renderer and renderer.focusedInput ~= nil then return end
            queueInput('key', def)
        end)
        keyBindOk[def.id] = ok
        if not ok then log('could not register candidate key ' .. def.label .. ': ' .. tostring(result)) end
        return ok
    end
    registerAllCandidateKeys = function()
        for _, candidate in ipairs(KEY_DEFS) do registerCandidateKey(candidate) end
    end
    registerCandidateKey(S.noclipKey)
    registerCandidateKey(S.teleportKey)
    registerCandidateKey(S.combatKey)
    S.noclipKeyBindOk = keyBindOk
    S.teleportKeyBindOk = keyBindOk
    S.combatKeyBindOk = keyBindOk
    local function hotkeyLog(label, def, source, bindOk)
        if def == nil then
            log(label .. ': Unbound (cleared by user)')
            return
        end
        local suffix = source == 'config' and ' (from config.txt)' or ' (default)'
        local bound = bindOk[def.id]
        log(label .. ': ' .. def.label .. suffix .. (bound and '' or ' (binding failed)'))
    end
    hotkeyLog('noclip hotkey', S.noclipKey, noclipKeySource, keyBindOk)
    hotkeyLog('teleport hotkey', S.teleportKey, teleportKeySource, keyBindOk)
    hotkeyLog('combat noclip hotkey', S.combatKey, combatKeySource, keyBindOk)

    PF.applyRuntime = function(settings)
        if type(settings) ~= 'table' then return false end
        local applied = applySavedProfile(settings)
        local function keyFromId(id)
            if id == nil then return nil end
            local name = tostring(id)
            if name == 'none' or name == '' then return nil end
            return keyById[name]
        end
        if settings.noclipKey ~= nil then S.noclipKey = keyFromId(settings.noclipKey) end
        if settings.teleportKey ~= nil then S.teleportKey = keyFromId(settings.teleportKey) end
        if settings.combatKey ~= nil then S.combatKey = keyFromId(settings.combatKey) end
        if settings.noclipSpeed ~= nil then
            local speed = tonumber(settings.noclipSpeed)
            if speed and Noclip.setSpeedMultiplier(speed) then
                S.noclipSpeed = Noclip.getSpeedMultiplier()
            end
        end
        if S.noclipKey then registerCandidateKey(S.noclipKey) end
        if S.teleportKey then registerCandidateKey(S.teleportKey) end
        if S.combatKey then registerCandidateKey(S.combatKey) end
        return applied
    end
    do
        local okBind, bindResult = pcall(RegisterKeyBind, Key.F2, function()
            queueInput('shop')
        end)
        if okBind then
            log('weapon shop hotkey bound: F2')
            if S.WeaponShop ~= nil and type(S.WeaponShop.setKeyBound) == 'function' then
                pcall(S.WeaponShop.setKeyBound, true)
            end
        else
            log('could not bind weapon shop hotkey F2: ' .. tostring(bindResult))
        end
    end

    local startupSectionFound = false
    if PF.bootSettings then
        for _, name in ipairs(PF.sections) do
            if type(PF.bootSettings[name]) == 'table' then startupSectionFound = true; break end
        end
    end
    if startupSectionFound then
        applySavedProfile(PF.bootSettings)
        log('startup profile: ' .. tostring(PF.bootName)
            .. (PF.bootIsDefault and ' (startup default)' or ' (last active)'))
    else
        log('mod profiles: no saved options yet (open SETTINGS > MOD PROFILES and click SAVE CURRENT)')
    end

    bindMenuKey(0x2D, 'Insert')
    bindMenuKey(0x77, 'F8')
    do
        local ok, result = pcall(RegisterKeyBind, Key.LEFT_MOUSE_BUTTON, function()
            if not S.visible then return end
            if clickPending then return end
            if not clickAllowed(os.clock()) then return end
            clickPending = true
            pendingClick = true
        end)
        if ok then
            log('mouse click routing bound')
        else
            log('could not bind mouse click routing: ' .. tostring(result))
        end
    end
    log(string.format('menu input guard: %.2f s click debounce, coalesced render', CLICK_GUARD_SECONDS))

    -- ------------------------------------------------------------------
    -- Background schedulers (v0.5.31)
    -- Previously 18 independent LoopInGameThreadWithDelay chains crossed into
    -- Lua on every tick (plus the per-frame combat loop). Tasks are now grouped
    -- into one loop per cadence, and every task stays isolated with pcall +
    -- reportError so one failure cannot stop the others or freeze the queue.
    -- ------------------------------------------------------------------
    do
    local function runTask(label, fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then reportError(label, err) end
    end

    -- Per-frame combat noclip runtime: maintains Flying mode, camera-look
    -- flight (smoothed 3D velocity, W follows look pitch/yaw), speed preset and
    -- R boost. Driven once per rendered frame so the real character moves every
    -- frame. Disabled features are skipped before calling into their
    -- (diagnostics-wrapped) update functions, so an idle frame does almost no
    -- Lua work beyond the FPS sample.
    local function combatFrameStep()
        local diagFrame = S.Diagnostics
        if diagFrame ~= nil and type(diagFrame.noteFrame) == 'function' then diagFrame.noteFrame() end
        if not S.enabled then return end
        local noclipActive = true
        if type(Noclip.isCombatActive) == 'function' then noclipActive = Noclip.isCombatActive() == true end
        if noclipActive then
            local ok, err = pcall(Noclip.updateCombat)
            if not ok then reportError('combat-noclip', err) end
        end
        local players = S.Players
        if players ~= nil and type(players.attachTick) == 'function'
            and (type(players.isAttached) ~= 'function' or players.isAttached()) then
            local okAttach, errAttach = pcall(players.attachTick)
            if not okAttach then reportError('players-attach', errAttach) end
        end
        local jetpack = S.Jetpack
        if jetpack ~= nil and type(jetpack.update) == 'function'
            and (type(jetpack.isEnabled) ~= 'function' or jetpack.isEnabled()) then
            local okJet, errJet = pcall(jetpack.update)
            if not okJet then reportError('jetpack-update', errJet) end
        end
        local bhop = S.AutoBhop
        if bhop ~= nil and type(bhop.update) == 'function'
            and (type(bhop.isEnabled) ~= 'function' or bhop.isEnabled()) then
            local okBhop, errBhop = pcall(bhop.update)
            if not okBhop then reportError('autobhop-update', errBhop) end
        end
    end
    local function updateCombatNoclip()
        local okFrame, errFrame = pcall(combatFrameStep)
        if not okFrame then reportError('combat-frame', errFrame) end
    end
    local combatFrameLoop = false
    local engineTickFlag = rawget(_G, 'EngineTickAvailable')
    if type(LoopInGameThreadAfterFrames) == 'function' and engineTickFlag ~= false then
        local ok, handle = pcall(LoopInGameThreadAfterFrames, 1, updateCombatNoclip)
        if ok and handle ~= nil then
            combatFrameLoop = true
        else
            log('per-frame combat noclip loop unavailable (' .. tostring(handle) .. '); using 16 ms loop')
        end
    end
    if type(Noclip.setFrameLoop) == 'function' then pcall(Noclip.setFrameLoop, combatFrameLoop) end
    if combatFrameLoop then
        log('combat noclip driver: per-frame engine tick loop')
    else
        LoopInGameThreadWithDelay(16, updateCombatNoclip)
        log('combat noclip driver: 16 ms fallback loop')
    end

    -- 33 ms: coalesced menu redraw, native-UI input recovery probe, and the
    -- fast re-apply for values the game resets every frame (FOV / slow-motion).
    -- The game eases CineCamera.FieldOfView ~20% back toward 110 every tick, so
    -- re-apply close to frame rate while FOV/slow-motion is active.
    local function fastMenuLoop()
        if not S.enabled then return end
        local inputOk, inputErr = pcall(drainPendingInputs)
        if not inputOk then reportError('input-queue', inputErr) end
        if menuDirty then
            menuDirty = false
            if S.visible then
                local renderOk, renderErr = pcall(renderMenu)
                if not renderOk then reportError('render-loop', renderErr) end
            end
        end
        if not S.visible then
            local now = os.clock()
            -- Watch native UI open -> closed transitions even when the menu was
            -- closed while native UI was still open. The old 1.5 s watchdog
            -- expired while native UI was open, then never released UI input
            -- when the shop/native menu closed later.
            if now - lastNativeProbeAt >= 0.5 then
                lastNativeProbeAt = now
                local controller = localController()
                if U.valid(controller) then
                    local nativeOpen, menu = nativeMenuOpenFor(controller)
                    local prev = lastNativeOpen
                    lastNativeOpen = nativeOpen == true
                    if prev == true and nativeOpen ~= true and not weaponShopOpen() then
                        local stillActive = renderer and renderer.mouse and renderer.mouse.active == true
                        local cursor = U.field(controller, 'bShowMouseCursor') == true
                        local menuUi = U.valid(menu) and U.field(menu, 'isUiMode') == true
                        local ignored = lookInputIgnored(controller) == true
                        if stillActive or cursor or menuUi or ignored then
                            scheduleInputRecovery(3)
                            log(string.format('input recovery queued: native UI closed cursor=%s menuUi=%s '
                                .. 'lookIgnored=%s mouse=%s',
                                tostring(cursor), tostring(menuUi), tostring(ignored), tostring(stillActive)))
                        end
                    end
                end
            end
            if inputRecoveryWaitingNative then
                local controller = localController()
                local nativeOpen = false
                if U.valid(controller) then nativeOpen = nativeMenuOpenFor(controller) == true end
                if not nativeOpen then
                    inputRecoveryWaitingNative = false
                    scheduleInputRecovery(3)
                    log('input recovery active: native UI closed after menu close')
                end
            end
            if inputRecoveryUntil > 0 and not inputRecoveryWaitingNative then
                if now <= inputRecoveryUntil then
                    if now - lastInputRecoveryAt >= 0.25 then
                        lastInputRecoveryAt = now
                        local controller = localController()
                        if U.valid(controller) and not weaponShopOpen() then
                            local nativeOpen, menu = nativeMenuOpenFor(controller)
                            if not nativeOpen then
                                local stillActive = renderer and renderer.mouse and renderer.mouse.active == true
                                if stillActive then
                                    pcall(function() renderer:render(nil) end)
                                end
                                if U.field(controller, 'bShowMouseCursor') == true
                                    or (U.valid(menu) and U.field(menu, 'isUiMode') == true)
                                    or lookInputIgnored(controller) == true
                                    or stillActive then
                                    releaseGameplayInput('close-watchdog')
                                end
                            end
                        end
                    end
                else
                    inputRecoveryUntil = 0
                end
            end
        end
        local cheats = S.Cheats
        if cheats == nil or type(cheats.fastTick) ~= 'function' then return end
        local ok, err = pcall(cheats.fastTick)
        if not ok then reportError('cheats-fast-tick', err) end
    end
    LoopInGameThreadWithDelay(33, function() runTask('menu-loop', fastMenuLoop) end)

    -- 50 ms group: Noclip boost probe, Self Revive, Aimbot, Drop Loop, Hats.
    local function tick50ms()
        if not S.enabled then return end
        runTask('boost', Noclip.updateBoost)
        local revive = S.SelfRevive
        if revive ~= nil and type(revive.tick) == 'function' then runTask('selfrevive', revive.tick) end
        local aimbot = S.Aimbot
        if aimbot ~= nil and type(aimbot.tick) == 'function' then
            runTask('aimbot-tick', aimbot.tick, S.visible == true or S.captureKey == true)
        end
        local drops = S.DropLoop
        if drops ~= nil and type(drops.tick) == 'function' then runTask('drop-loop', drops.tick) end
        local hat = S.ExplodingHat
        if hat ~= nil and type(hat.tick) == 'function' then runTask('exploding-hat-tick', hat.tick) end
    end
    LoopInGameThreadWithDelay(50, function() runTask('tick-50ms', tick50ms) end)

    -- 100 ms group: log flush + deferred profile save/HUD refresh verification,
    -- No Friendly Fire protection poll, Speedometer and ESP overlays.
    local function tick100ms()
        if not startupDeferredDone then
            startupDeferredDone = true
            runTask('startup-journal', reportPreviousCrash)
        end
        runTask('scheduler', flushPendingProfileWork)
        if not S.enabled then
            hideSpeedOverlay()
            hideEspOverlay()
            return
        end
        local nff = S.NoFriendlyFire
        if nff ~= nil and type(nff.tick) == 'function' then runTask('no-friendly-fire-tick', nff.tick) end
        runTask('speedometer-loop', updateSpeedOverlay)
        runTask('esp-loop', updateEspOverlay)
    end
    LoopInGameThreadWithDelay(100, function() runTask('tick-100ms', tick100ms) end)

    -- 150 ms group: World, mod-option re-apply, ADS FOV Boost, Weapon Shop.
    -- Feature runtimes run while the menu is closed as well.
    local function tick150ms()
        if not S.enabled then return end
        local world = S.World
        if world ~= nil and type(world.tick) == 'function' then runTask('world-tick', world.tick) end
        local cheats = S.Cheats
        if cheats ~= nil and type(cheats.tick) == 'function' then runTask('cheats-tick', cheats.tick) end
        local aimFov = S.AimFov
        if aimFov ~= nil and type(aimFov.tick) == 'function' then runTask('aimfov-tick', aimFov.tick) end
        local shop = S.WeaponShop
        if shop ~= nil and type(shop.tick) == 'function' then runTask('weaponshop-tick', shop.tick) end
    end
    LoopInGameThreadWithDelay(150, function() runTask('tick-150ms', tick150ms) end)

    -- 200 ms group: Auto Grabber (module throttles to 2 interactions per tick)
    -- and the startup toast.
    local function tick200ms()
        if not S.enabled then
            if not toastDone then
                hideStartupToast()
                toastDone = true
            end
            return
        end
        local grab = S.AutoGrab
        if grab ~= nil and type(grab.tick) == 'function' then runTask('autograb-tick', grab.tick) end
        runTask('toast', updateStartupToast)
    end
    LoopInGameThreadWithDelay(200, function() runTask('tick-200ms', tick200ms) end)

    -- 300 ms group: co-op PLAYERS tab (revive/heal verification + team toggles).
    local function tick300ms()
        if not S.enabled then return end
        local players = S.Players
        if players ~= nil and type(players.tick) == 'function' then runTask('players-tick', players.tick) end
    end
    LoopInGameThreadWithDelay(300, function() runTask('tick-300ms', tick300ms) end)

    -- 500 ms group: menu visibility/refresh + low-frequency module ticks
    -- (Auto Bhop hook retry, More Enemies scan, More Players cap, DataTweaks).
    local tick500Modules = {
        { 'AutoBhop', S.AutoBhop }, { 'MoreEnemies', S.MoreEnemies },
        { 'MorePlayers', S.MorePlayers }, { 'DataTweaks', S.DataTweaks },
    }
    local function tick500ms()
        if not S.enabled then return end
        runTask('update', updateVisible)
        for _, pair in ipairs(tick500Modules) do
            local module = pair[2]
            if module ~= nil and type(module.tick) == 'function' then
                runTask(pair[1] .. '-tick', module.tick)
            end
        end
    end
    LoopInGameThreadWithDelay(500, function() runTask('tick-500ms', tick500ms) end)

    -- 1000 ms group: diagnostics snapshot (FPS, tick stats, crash snapshot;
    -- written to diagnostics-last.txt every 10 s).
    local function tick1000ms()
        if not S.enabled then return end
        local diag = S.Diagnostics
        if diag ~= nil and type(diag.tick) == 'function' then runTask('diagnostics-tick', diag.tick) end
    end
    LoopInGameThreadWithDelay(1000, function() runTask('tick-1000ms', tick1000ms) end)
    end -- scheduler locals are scoped to keep start() under Lua's local limit

    S.toggle = toggleMenu
    S.openMenu = openMenu
    S.closeMenu = closeMenu
    S.action = handleAction
    S.refreshEconomy = refreshEconomy
    S.renderMenu = renderMenu
    S.renderer = renderer
    S.espRenderer = espRenderer
    S.log = log
    S.diagnose = diagnose

    local devPath = scriptDir .. '/DevTest.lua'
    local devFile = io and io.open and io.open(devPath, 'r')
    if devFile then
        devFile:close()
        local chunk, loadError = loadfile(devPath)
        if not chunk then
            log('DevTest could not load: ' .. tostring(loadError))
        else
            local ok, devError = pcall(chunk, S)
            if not ok then log('DevTest failed: ' .. tostring(devError)) end
        end
    end

    log(MOD_NAME .. ' v' .. VERSION .. ' loaded. Insert or F8 opens the menu.')
    log(MOD_NAME .. ' v' .. VERSION .. ' loaded: 14 tabs, mod options, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip, magic bullet, no friendly fire, exploding hats, jetpack deluxe, weapon shop, speedometer, auto bhop, ads fov, auto grabber, more enemies, more players, unrestricted jokers, free titles, debug capture, diagnostics ready.')
end

local ok, err = xpcall(start, traceback)
if not ok then
    S.startupError = tostring(err)
    print('[OutlawMenu] failed to start: ' .. tostring(err) .. '\n')
end
return S
