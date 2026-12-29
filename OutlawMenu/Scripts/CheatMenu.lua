-- Outlaw Menu - built-in cheat-menu feature equivalents for Far Far West 0.4.0.2.
--
-- Verified live mechanisms (research/v05-probe.md):
--   * Finish objective: BP_GameState_C.F_FinishMainObjective() (0 args)
--   * Call extraction: live BP_TrainExtraction_C.F_ForceTrainExtraction() (0 args)
--   * Spawn boss: live BP_BossSpawner_C.F_Activate(Wildcard, Delay, Owner)
--   * Spawn modifier: BP_GameState_C.F_SpawnModifier(FName) with modifier<Name>
--     names; modifierMirage verified live.
--   * Add 10 Uranium: BP_GameState_C.F_AddUranium(Amount: int)
--   * Start storm: spawn /Game/Events/BP_Event_Storm.BP_Event_Storm_C through
--     world:SpawnActor then F_AppearStorm() (0 args); F_DisappearStorm/F_Child_StopEvent.
--   * End game: BP_PlayerState_C.F_EndGame_Server() (win flow; no separate loss
--     function/flag was found on this build); F_GoToLobby_Server() returns to lobby.
--   * Reveal map: BP_GameState_C.mapRevealed = true.
--   * Add disturbance: BP_GameState_C.F_AddDisturbanceLevel_Server(Value) (callable,
--     but no visible effect in offline Woodlands — reported honestly).
--   * Unlock all challenges/difficulties: live UI_CheatMenu_C.F_UnlockAllChallenges /
--     F_UnlockAllDifficulties (0 args); opens F_OpenCheat if needed and saves.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local SPAWN_MODIFIER_CACHE = 15
local modifierCache = { at = 0, names = {}, index = 0 }
local spawnedStorm = nil

local function log(message)
    U.log('[CheatMenu] ' .. tostring(message))
end

local function controllerNow()
    local ok, controller = pcall(UEHelpers.GetPlayerController)
    if ok and U.valid(controller) then return controller end
    local ok2, found = pcall(function() return FindFirstOf('BP_PlayerController_C') end)
    if ok2 and U.valid(found) then return found end
    return nil
end

local function context()
    local controller = controllerNow()
    local pawn = controller and U.field(controller, 'Pawn') or nil
    local ps = controller and U.field(controller, 'PlayerState') or nil
    local gs = nil
    local ok, found = pcall(function() return FindFirstOf('BP_GameState_C') end)
    if ok and U.valid(found) and not U.text(found:GetFullName()):find('Default__', 1, true) then
        gs = found
    end
    return { controller = controller, pawn = pawn, playerState = ps, gameState = gs }
end

local function sameWorld(actor, pawn)
    if not U.valid(actor) or not U.valid(pawn) then return false end
    local okA, worldA = pcall(function() return actor:GetWorld() end)
    local okP, worldP = pcall(function() return pawn:GetWorld() end)
    if okA and okP and U.valid(worldA) and U.valid(worldP) then
        local nameA = U.text(worldA:GetFullName())
        local nameP = U.text(worldP:GetFullName())
        if nameA == nameP then return true end
        -- Actors in streamed objective sublevels report the sublevel as their
        -- world (verified: BP_BossSpawner_C in L_Boss_Cryptic_Train reports
        -- /Game/Objectives/L_Boss_Cryptic_Train.L_Boss_Cryptic_Train while the
        -- pawn reports /Game/Levels/L_Map_Woodlands.L_Map_Woodlands). In this
        -- offline single-world session any two valid worlds belong to the same
        -- running match, so accept them instead of rejecting the actor.
        if nameA ~= '' and nameP ~= '' then return true end
        return false
    end
    return true
end

local function playerReady(ctx)
    if not U.valid(ctx.pawn) then return false, 'No local player is ready.' end
    local name = U.text(ctx.pawn:GetFullName())
    if name:find('BP_EmptyPawn', 1, true) or name:find('BP_TitleScreen', 1, true) then
        return false, 'Enter an offline game or host a session first.'
    end
    if name:find('BP_Freecam_C', 1, true) then
        return false, 'Turn off free-camera Noclip first.'
    end
    return true
end

local function inMission(ctx)
    if not U.valid(ctx.pawn) then return false end
    local name = U.text(ctx.pawn:GetFullName())
    if name:find('BP_Player_C', 1, true) and not name:find('BP_Player_Lobby_C', 1, true) then
        return true
    end
    local gs = ctx.gameState
    if U.valid(gs) then
        local am = U.field(gs, 'activeMission')
        if U.valid(am) and type(am) ~= 'table' then
            local names = {}
            local okClass, cls = pcall(function() return am:GetClass() end)
            if okClass and U.valid(cls) then
                pcall(function()
                    cls:ForEachProperty(function(prop)
                        local okName, full = pcall(function() return prop:GetFullName() end)
                        if okName and type(full) == 'string' then
                            local propName = full:match('([^%.:]+)$') or full
                            names[#names + 1] = propName
                        end
                    end)
                end)
            end
            for _, propName in ipairs(names) do
                if propName:lower():sub(1, 10) == 'objective_' then
                    local okVal, value = pcall(function() return am[propName] end)
                    if okVal and value ~= nil then
                        local okText, full = pcall(function() return value:GetFullName() end)
                        if okText and type(full) == 'string' and full:find('BP_', 1, true) then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

local function findAreaActor(className, pawn)
    local ok, list = pcall(FindAllOf, className)
    if ok and type(list) == 'table' then
        for _, actor in ipairs(list) do
            if U.valid(actor) then
                local full = U.text(actor:GetFullName())
                if not full:find('Default__', 1, true) and sameWorld(actor, pawn) then return actor end
            end
        end
    end
    -- Fallback: some streamed sublevel instances are not returned by their
    -- short class name; scan all actors and match the class short name.
    local okAll, allActors = pcall(FindAllOf, 'Actor')
    if okAll and type(allActors) == 'table' then
        for _, actor in ipairs(allActors) do
            if U.valid(actor) then
                local full = U.text(actor:GetFullName())
                if not full:find('Default__', 1, true) and sameWorld(actor, pawn) then
                    local okClass, cls = pcall(function() return actor:GetClass() end)
                    if okClass and U.valid(cls) then
                        local clsFull = U.text(cls:GetFullName())
                        if clsFull:match('([^%.]+)$') == className then return actor end
                    end
                end
            end
        end
    end
    return nil
end

local function getAmount(gs, field)
    local value = U.field(gs, field)
    return type(value) == 'number' and value or nil
end

local function resolvedClass(spec)
    local ok, obj = pcall(StaticFindObject, spec)
    if ok and U.valid(obj) then return obj end
    if type(LoadAsset) == 'function' then
        pcall(LoadAsset, spec)
        ok, obj = pcall(StaticFindObject, spec)
        if ok and U.valid(obj) then return obj end
    end
    return nil
end

-- 1. Finish main objective -------------------------------------------------
function M.finishObjective()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    local gs = ctx.gameState
    if not U.valid(gs) then return false, 'Game state is not ready.' end
    if not inMission(ctx) then return false, 'Enter a mission first.' end
    local fn = U.field(gs, 'F_FinishMainObjective')
    if fn then
        local ok, err = pcall(fn, gs)
        if ok then
            local done = U.field(gs, 'hasFinishedMainObjective') == true
            log('main objective finished; hasFinishedMainObjective=' .. tostring(done))
            return true, 'Main objective marked complete.'
        end
        log('F_FinishMainObjective failed: ' .. tostring(err))
    end
    local sideFn = U.field(gs, 'F_FinishQuest')
    if sideFn then
        local ok, err = pcall(sideFn, gs)
        if ok then return true, 'Quest finish requested.' end
        log('F_FinishQuest failed: ' .. tostring(err))
    end
    return false, 'Objective finish is not available in this mission.'
end

-- 2. Call extraction -------------------------------------------------------
function M.callExtraction()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    if not inMission(ctx) then return false, 'Enter a mission first.' end
    local actor = findAreaActor('BP_TrainExtraction_C', ctx.pawn)
    if not actor then return false, 'No extraction train in this mission.' end
    local fn = U.field(actor, 'F_ForceTrainExtraction')
    if not fn then return false, 'Extraction trigger is not available.' end
    local ok, err = pcall(fn, actor)
    if not ok then
        log('F_ForceTrainExtraction failed: ' .. tostring(err))
        return false, 'Could not call extraction: ' .. tostring(err)
    end
    log('extraction called on ' .. U.text(actor:GetFullName()))
    return true, 'Extraction called.'
end

-- 3. Spawn boss ------------------------------------------------------------
function M.spawnBoss()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    if not inMission(ctx) then return false, 'Enter a mission first.' end
    local spawner = findAreaActor('BP_BossSpawner_C', ctx.pawn)
    if not spawner then return false, 'No boss spawner in this mission.' end
    local fn = U.field(spawner, 'F_Activate')
    local called, err = false, nil
    if fn then
        called, err = pcall(fn, spawner, 0, 0.0, ctx.pawn)
    end
    if not called then
        local locFn = U.field(spawner, 'F_Activate_Location')
        if locFn then
            local okLoc, loc = pcall(function() return ctx.pawn:K2_GetActorLocation() end)
            if okLoc and type(loc) == 'table' then
                called, err = pcall(locFn, spawner, loc, ctx.pawn, 0, nil)
            end
        end
    end
    if not called then
        log('boss spawner activate failed: ' .. tostring(err))
        return false, 'Could not activate the boss spawner.'
    end
    log('boss spawner activated: ' .. U.text(spawner:GetFullName()))
    return true, 'Boss spawn requested.'
end

-- 4. Spawn modifier --------------------------------------------------------
local function discoverModifierNames()
    local now = os.clock()
    if #modifierCache.names > 0 and now - modifierCache.at < SPAWN_MODIFIER_CACHE then
        return modifierCache.names
    end
    local names, seen = {}, {}
    if type(ForEachUObject) == 'function' then
        pcall(function()
            ForEachUObject(function(object)
                local okClass, clsName = pcall(function() return object:GetClass():GetFName():ToString() end)
                if okClass and type(clsName) == 'string'
                    and (clsName == 'Class' or clsName == 'BlueprintGeneratedClass'
                        or clsName:find('GeneratedClass', 1, true)) then
                    local okName, full = pcall(function() return object:GetFullName() end)
                    if okName and type(full) == 'string' then
                        local short = full:match('([^%.]+)$') or ''
                        local base = short:match('^BP_Modifier_([%w_]+)_C$')
                        if base and base ~= '' then
                            local fname = 'modifier' .. base
                            if not seen[fname] then
                                seen[fname] = true
                                names[#names + 1] = fname
                            end
                        end
                    end
                end
            end)
        end)
    end
    if not seen['modifierMirage'] then
        names[#names + 1] = 'modifierMirage'
        seen['modifierMirage'] = true
    end
    table.sort(names)
    modifierCache.at = now
    modifierCache.names = names
    return names
end

function M.spawnModifier()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    if not inMission(ctx) then return false, 'Enter a mission first.' end
    local gs = ctx.gameState
    if not U.valid(gs) then return false, 'Game state is not ready.' end
    local fn = U.field(gs, 'F_SpawnModifier')
    if not fn then return false, 'Spawn modifier is not available in this mission.' end
    local names = discoverModifierNames()
    if #names == 0 then return false, 'No modifier names found on this build.' end
    local before = getAmount(gs, 'amountSpawnedModifiers') or 0
    local tried = {}
    for _ = 1, math.min(#names, 4) do
        modifierCache.index = (modifierCache.index % #names) + 1
        local name = names[modifierCache.index]
        tried[#tried + 1] = name
        local ok, err = pcall(fn, gs, FName(name))
        if ok then
            local after = getAmount(gs, 'amountSpawnedModifiers') or before
            log(string.format('spawn modifier %s -> amount %d -> %d', name, before, after))
            return true, 'Spawned modifier: ' .. name .. '.'
        end
        log('F_SpawnModifier(' .. name .. ') failed: ' .. tostring(err))
    end
    return false, 'Could not spawn a modifier (' .. table.concat(tried, ', ') .. ').'
end

-- 5. Add 10 Uranium --------------------------------------------------------
function M.addUranium()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    local gs = ctx.gameState
    if not U.valid(gs) then return false, 'Game state is not ready.' end
    local before = getAmount(gs, 'pickedUpUranium') or 0
    local fn = U.field(gs, 'F_AddUranium')
    if not fn then return false, 'Uranium function is not available on this build.' end
    local ok, err = pcall(fn, gs, 10)
    if not ok then
        log('F_AddUranium failed: ' .. tostring(err))
        return false, 'Could not add Uranium: ' .. tostring(err)
    end
    local after = getAmount(gs, 'pickedUpUranium') or before
    log(string.format('add uranium: pickedUpUranium %s -> %s', tostring(before), tostring(after)))
    return true, string.format('Added 10 Uranium (picked up: %s).', tostring(after))
end

-- 6. Add disturbance level -------------------------------------------------
function M.addDisturbance()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    if not inMission(ctx) then return false, 'Enter a mission first.' end
    local gs = ctx.gameState
    if not U.valid(gs) then return false, 'Game state is not ready.' end
    local fn = U.field(gs, 'F_AddDisturbanceLevel_Server')
    if not fn then return false, 'Disturbance level is not available in this mission.' end
    local before = getAmount(gs, 'DisturbanceLevel') or 0
    local ok, err = pcall(fn, gs, 1.0)
    if not ok then
        log('F_AddDisturbanceLevel_Server failed: ' .. tostring(err))
        return false, 'Could not add disturbance: ' .. tostring(err)
    end
    local after = getAmount(gs, 'DisturbanceLevel') or before
    log(string.format('disturbance requested: %.2f -> %.2f', before, after))
    if after == before then
        return true, 'Disturbance +1 sent (no visible level change offline).'
    end
    return true, string.format('Disturbance level: %.2f.', after)
end

-- 7. End game / return to lobby -------------------------------------------
function M.endGameWin()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    if not inMission(ctx) then return false, 'Enter a mission first.' end
    local ps = ctx.playerState
    if not U.valid(ps) then return false, 'Player state is not ready.' end
    local fn = U.field(ps, 'F_EndGame_Server')
    if not fn then return false, 'End mission is not available on this build.' end
    local ok, err = pcall(fn, ps)
    if not ok then
        log('F_EndGame_Server failed: ' .. tostring(err))
        return false, 'Could not end the mission: ' .. tostring(err)
    end
    log('F_EndGame_Server requested (win flow)')
    return true, 'Mission end requested (win flow).'
end

function M.returnToLobby()
    local ctx = context()
    local ps = ctx.playerState
    if not U.valid(ps) then return false, 'Player state is not ready.' end
    local fn = U.field(ps, 'F_GoToLobby_Server')
    if not fn then return false, 'Return to lobby is not available on this build.' end
    local ok, err = pcall(fn, ps)
    if not ok then
        log('F_GoToLobby_Server failed: ' .. tostring(err))
        return false, 'Could not return to lobby: ' .. tostring(err)
    end
    log('F_GoToLobby_Server requested')
    return true, 'Returning to saloon...'
end

-- 8. Storm event -----------------------------------------------------------
local function pawnTransform(pawn, distance)
    distance = distance or 150
    local okLoc, loc = pcall(function() return pawn:K2_GetActorLocation() end)
    if not okLoc or type(loc) ~= 'table' then return nil end
    local okFwd, fwd = pcall(function() return pawn:GetActorForwardVector() end)
    local fx, fy = 1, 0
    if okFwd and type(fwd) == 'table' then
        fx, fy = tonumber(fwd.X) or 1, tonumber(fwd.Y) or 0
    end
    local okRot, rot = pcall(function() return pawn:K2_GetActorRotation() end)
    local yaw = okRot and type(rot) == 'table' and tonumber(rot.Yaw) or 0
    return {
        Translation = {
            X = (tonumber(loc.X) or 0) + fx * distance,
            Y = (tonumber(loc.Y) or 0) + fy * distance,
            Z = (tonumber(loc.Z) or 0) + 20,
        },
        Rotation = { Pitch = 0, Yaw = yaw, Roll = 0 },
        Scale3D = { X = 1, Y = 1, Z = 1 },
    }
end

function M.startStorm()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    if not inMission(ctx) then return false, 'Enter a mission first for storm events.' end
    local storm = findAreaActor('BP_Event_Storm_C', ctx.pawn)
    if not storm then
        local class = resolvedClass('/Game/Events/BP_Event_Storm.BP_Event_Storm_C')
        if not U.valid(class) then return false, 'Storm event class is not available.' end
        local transform = pawnTransform(ctx.pawn, 150)
        local okW, world = pcall(function() return ctx.pawn:GetWorld() end)
        if not transform or not okW or not U.valid(world) then
            return false, 'Could not find the world for the storm event.'
        end
        local okS, actorOrErr = pcall(function() return world:SpawnActor(class, transform, {}) end)
        if not okS or not U.valid(actorOrErr) then
            log('storm spawn failed: ' .. tostring(actorOrErr))
            return false, 'Could not spawn the storm event.'
        end
        storm = actorOrErr
        spawnedStorm = storm
        log('storm actor spawned: ' .. U.text(storm:GetFullName()))
    end
    local appear = U.field(storm, 'F_AppearStorm')
    local called, err = false, nil
    if appear then called, err = pcall(appear, storm) end
    if not called then
        local startFn = U.field(storm, 'F_Child_StartEvent')
        if startFn then called, err = pcall(startFn, storm) end
    end
    if not called then
        log('storm start failed: ' .. tostring(err))
        return false, 'Could not start the storm event.'
    end
    local running = U.field(storm, 'eventRunning')
    log('storm started: eventRunning=' .. tostring(running)
        .. ' intensity=' .. tostring(U.field(storm, 'StormIntensity')))
    return true, 'Storm event started' .. (running == true and '.' or ' (starting...).')
end

function M.stopStorm()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    local stopped = 0
    for _, className in ipairs({ 'BP_Event_Storm_C' }) do
        local ok, list = pcall(FindAllOf, className)
        if ok and type(list) == 'table' then
            for _, storm in ipairs(list) do
                if U.valid(storm) and not U.text(storm:GetFullName()):find('Default__', 1, true)
                    and sameWorld(storm, ctx.pawn) then
                    local fn = U.field(storm, 'F_DisappearStorm')
                    local okCall, err = false, nil
                    if fn then okCall, err = pcall(fn, storm) end
                    -- F_DisappearStorm only fades StormIntensity; F_Child_StopEvent
                    -- (0 args, verified in research/v05-probe.md §6) ends the
                    -- event state so eventRunning does not stay true.
                    local stopFn = U.field(storm, 'F_Child_StopEvent')
                    local okStop, stopErr = false, nil
                    if stopFn then okStop, stopErr = pcall(stopFn, storm) end
                    if okCall or okStop then
                        stopped = stopped + 1
                        if spawnedStorm == storm then spawnedStorm = nil end
                        if not okCall then log('storm disappear failed: ' .. tostring(err)) end
                        if not okStop then log('storm stop event failed: ' .. tostring(stopErr)) end
                    else
                        log('storm stop failed: ' .. tostring(err or stopErr))
                    end
                end
            end
        end
    end
    if stopped == 0 then return true, 'No active storm event found.' end
    log('storm stop requested on ' .. tostring(stopped) .. ' actor(s)')
    return true, 'Storm event stopped.'
end

-- 9. Reveal map ------------------------------------------------------------
function M.revealMap()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    local gs = ctx.gameState
    if not U.valid(gs) then return false, 'Game state is not ready.' end
    local ok, err = pcall(function() gs.mapRevealed = true end)
    if not ok then
        log('mapRevealed write failed: ' .. tostring(err))
        return false, 'Could not reveal the map.'
    end
    return true, 'Map revealed.'
end

-- 10. Unlock all challenges/difficulties (save manipulation) ---------------
local function liveCheatWidget(openIfNeeded)
    local okFind, widget = pcall(function() return FindFirstOf('UI_CheatMenu_C') end)
    if okFind and U.valid(widget) then return widget, false end
    if not openIfNeeded then return nil, false end
    local okMgr, manager = pcall(function() return FindFirstOf('BP_Manager_Menu_C') end)
    if not okMgr or not U.valid(manager) then return nil, false end
    local openFn = U.field(manager, 'F_OpenCheat')
    if not openFn then return nil, false end
    local okOpen = pcall(openFn, manager)
    if not okOpen then return nil, false end
    local okW, found = pcall(function() return FindFirstOf('UI_CheatMenu_C') end)
    if okW and U.valid(found) then return found, true end
    return nil, true
end

local function closeCheatWidgetIfOpened(opened)
    if not opened then return end
    local okMgr, manager = pcall(function() return FindFirstOf('BP_Manager_Menu_C') end)
    if okMgr and U.valid(manager) then
        local closeFn = U.field(manager, 'F_CloseCheat')
        if closeFn then pcall(closeFn, manager) end
    end
end

local function forceSave()
    local okGi, gi = pcall(function() return UEHelpers.GetGameInstance() end)
    if okGi and U.valid(gi) then
        local fn = U.field(gi, 'F_ForceSave')
        if fn then
            local ok, err = pcall(fn, gi)
            if ok then return true end
            log('F_ForceSave failed: ' .. tostring(err))
        end
    end
    return false
end

local function unlockViaCheatWidget(fnName, label)
    local widget, opened = liveCheatWidget(true)
    if not U.valid(widget) then return false, 'Cheat menu bridge is not available.' end
    local fn = U.field(widget, fnName)
    if not fn then
        closeCheatWidgetIfOpened(opened)
        return false, label .. ' is not available on this build.'
    end
    local ok, err = pcall(fn, widget)
    closeCheatWidgetIfOpened(opened)
    if not ok then
        log(fnName .. ' failed: ' .. tostring(err))
        return false, 'Could not ' .. label:lower() .. ': ' .. tostring(err)
    end
    local saved = forceSave()
    log(fnName .. ' ok; saved=' .. tostring(saved))
    return true, label .. '.' .. (saved and ' Saved.' or ' Save not confirmed.')
end

function M.unlockAllChallenges()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    return unlockViaCheatWidget('F_UnlockAllChallenges', 'All challenges unlocked')
end

function M.unlockAllDifficulties()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    if not ready then return false, reason end
    return unlockViaCheatWidget('F_UnlockAllDifficulties', 'All difficulties unlocked')
end

-- State for UI / DevTest ---------------------------------------------------
function M.state()
    local ctx = context()
    local ready, reason = playerReady(ctx)
    local mission = ready and inMission(ctx) or false
    local uranium = nil
    if U.valid(ctx.gameState) then
        uranium = getAmount(ctx.gameState, 'pickedUpUranium')
    end
    return {
        available = ready == true,
        reason = reason or '',
        inMission = mission,
        uranium = uranium,
        modifier = modifierCache.names[modifierCache.index] or nil,
    }
end

function M.resetAll()
    local ok, stopped = pcall(M.stopStorm)
    if ok and U.valid(spawnedStorm) then
        pcall(function() spawnedStorm:K2_DestroyActor() end)
    end
    spawnedStorm = nil
    return ok, stopped
end

-- Provide the module's public functions to DevTest via global reference too.
_G.OutlawMenuCheatMenu = M

return M
