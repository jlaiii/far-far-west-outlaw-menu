-- Outlaw Menu - Self Revive (Nexus mod 151 "Self Revive" feature set).
--
-- Verified live mechanisms (research/v06-selfrevive-probe.md):
--   * Lethal hits replace the controlled pawn with BP_PlayerGhost_C for a
--     ~5-6 s window before BP_Leaderboard_C / hasFinishedMission=true.
--   * BP_PlayerGhost_C.F_Revive_Server() (0 args) restores a new BP_Player_C,
--     destroys the ghost and continues the mission; it only works before the
--     leaderboard has opened.
--   * GameplayStatics:SetGlobalTimeDilation(ctx, 0.0001) freezes the solo
--     game (movement and ghost timeout) while UE4SS polling/menu keep working.
--   * BP_PlayerState_C.invincible = true blocks lethal hits; use it for a
--     3 second real-time protection window after a self revive.
--   * Solo detection: BP_GameState_C.PlayerArray length == 1 (isHost is true
--     in co-op host too, so it is not a solo test).
-- The module detects the ghost/lethal state each tick, freezes solo time,
-- exposes a YES/NO prompt for the overlay, revives on Y, lets death continue
-- on N, and restores time dilation/health/protection cleanly.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local R = {}

local PROTECTION_SECONDS = 3.0
local FREEZE_DILATION = 0.0001

local enabled = false
local prompt = nil
local protection = nil
local cheatsRef = nil
-- Pawn/ghost whose lethal state was already declined or dismissed (e.g. the
-- player pressed N, disabled Self Revive or reset cheats during the prompt).
-- While the same pawn stays in that lethal state the prompt must not reappear
-- or re-freeze time; it clears when the pawn changes or is no longer lethal
-- (normal death timeout to the leaderboard, revive, next death actor, heal-up).
local ignoredPawn = nil

local function log(message)
    U.log('[SelfRevive] ' .. tostring(message))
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

local function objectName(object)
    if not U.valid(object) then return '' end
    return U.text(object:GetFullName())
end

local function isGhostPawn(pawn)
    return objectName(pawn):find('BP_PlayerGhost_C', 1, true) ~= nil
end

local function isMissionPlayer(pawn)
    local name = objectName(pawn)
    return name:find('BP_Player_C', 1, true) ~= nil
        and not name:find('BP_Player_Lobby_C', 1, true)
        and not name:find('BP_PlayerGhost_C', 1, true)
end

local function findGhost(ctx)
    if isGhostPawn(ctx.pawn) then return ctx.pawn end
    local ok, list = pcall(FindAllOf, 'BP_PlayerGhost_C')
    if ok and type(list) == 'table' then
        for _, actor in ipairs(list) do
            if U.valid(actor) and not objectName(actor):find('Default__', 1, true) then
                return actor
            end
        end
    end
    return nil
end

local function gameplayStatics()
    local ok, cls = pcall(function() return StaticFindObject('/Script/Engine.GameplayStatics') end)
    if ok and U.valid(cls) then
        local ok2, cdo = pcall(function() return cls:GetCDO() end)
        if ok2 and U.valid(cdo) then return cdo end
    end
    return nil
end

local function readTimeDilation(contextObject)
    if not U.valid(contextObject) then return nil end
    local cdo = gameplayStatics()
    if not cdo then return nil end
    local ok, value = pcall(function() return cdo:GetGlobalTimeDilation(contextObject) end)
    value = tonumber(ok and value or nil)
    if value and value == value and value > 0 and value < 100 then return value end
    return nil
end

local function setTimeDilation(contextObject, value)
    if not U.valid(contextObject) then return false, 'No world context.' end
    local cdo = gameplayStatics()
    if not cdo then return false, 'GameplayStatics is unavailable.' end
    local ok, err = pcall(function() cdo:SetGlobalTimeDilation(contextObject, value) end)
    if not ok then return false, err end
    return true
end

local function isSolo(gs)
    if U.valid(gs) then
        local arr = U.field(gs, 'PlayerArray')
        if arr ~= nil then
            local count = 0
            U.each(arr, function() count = count + 1 end)
            if count > 0 then return count <= 1 end
        end
    end
    local controllers = 0
    local ok, list = pcall(FindAllOf, 'BP_PlayerState_C')
    if ok and type(list) == 'table' then
        for _, ps in ipairs(list) do
            if U.valid(ps) and not objectName(ps):find('Default__', 1, true) then
                controllers = controllers + 1
            end
        end
    end
    return controllers <= 1
end

local function godModeActive()
    if cheatsRef and type(cheatsRef.state) == 'function' then
        local ok, st = pcall(cheatsRef.state)
        if ok and type(st) == 'table' and type(st.toggles) == 'table'
            and type(st.toggles.god) == 'table' then
            return st.toggles.god.on == true
        end
    end
    return false
end

local function restorePromptTime(timePrompt, contextObject)
    if not timePrompt or not timePrompt.frozen then return end
    timePrompt.frozen = false
    local target = tonumber(timePrompt.prevTD) or 1.0
    if target <= 0.001 or target > 4 then target = 1.0 end
    local obj = contextObject
    if not U.valid(obj) then
        local ctx = context()
        obj = ctx.pawn or ctx.controller
    end
    local ok, err = setTimeDilation(obj, target)
    if ok then
        log(string.format('time dilation restored to %.2f', target))
    else
        log('could not restore time dilation: ' .. tostring(err))
    end
end

local function clearProtection(restoreInvincible)
    local record = protection
    protection = nil
    if not record then return end
    if restoreInvincible and record.selfApplied and U.valid(record.ps) then
        if not godModeActive() then
            local ok, err = pcall(function() record.ps.invincible = false end)
            if ok then
                log('3s protection ended')
            else
                log('could not clear protection: ' .. tostring(err))
            end
        end
    end
end

local function closePrompt(reason)
    local p = prompt
    prompt = nil
    if not p then return end
    if reason then log('prompt closed: ' .. tostring(reason)) end
end

local function declineInternal(reason)
    local p = prompt
    prompt = nil
    if not p then return false end
    local ctx = context()
    restorePromptTime(p, ctx.pawn or ctx.controller)
    ignoredPawn = ctx.pawn or p.ghost
    log('self revive declined/closed (' .. tostring(reason or 'declined') .. '); normal death continues')
    return true
end

local function triggerPrompt(ctx, ghost)
    local gs = ctx.gameState
    local solo = isSolo(gs)
    local ctxObject = ctx.pawn or ctx.controller
    local prevTD = readTimeDilation(ctxObject)
    if not prevTD or prevTD < 0.01 then prevTD = 1.0 end
    local frozen = false
    if solo then
        local ok, err = setTimeDilation(ctxObject, FREEZE_DILATION)
        if ok then
            frozen = true
            log('solo time frozen while prompt is open')
        else
            log('time freeze failed: ' .. tostring(err))
        end
    end
    prompt = {
        ghost = ghost,
        solo = solo,
        frozen = frozen,
        prevTD = prevTD,
        started = os.clock(),
        sawGhost = ghost ~= nil,
    }
    log(string.format('lethal hit intercepted; prompt shown (solo=%s frozen=%s)', tostring(solo), tostring(frozen)))
end

local function availability()
    local ctx = context()
    if not U.valid(ctx.controller) then return false, 'No local player is ready.' end
    local name = objectName(ctx.pawn)
    if not U.valid(ctx.pawn) or name:find('BP_EmptyPawn', 1, true) or name:find('BP_TitleScreen', 1, true) then
        return false, 'Enter an offline game or host a session first.'
    end
    return true, ''
end

function R.attachCheats(module)
    if type(module) == 'table' then cheatsRef = module end
end

function R.setEnabled(on)
    if on then
        local available, reason = availability()
        if not available then return false, reason end
        enabled = true
        log('enabled')
        return true, 'Self Revive: ON. Lethal hits show a YES/NO prompt (Y = revive, N = die).'
    end
    enabled = false
    if prompt then declineInternal('disabled') end
    if protection then clearProtection(true) end
    log('disabled')
    return true, 'Self Revive: OFF.'
end

function R.toggle()
    if enabled then return R.setEnabled(false) end
    return R.setEnabled(true)
end

function R.hasPrompt()
    return prompt ~= nil
end

function R.promptState()
    if not prompt then return nil end
    return {
        active = true,
        solo = prompt.solo == true,
        frozen = prompt.frozen == true,
    }
end

function R.confirm()
    local p = prompt
    if not p then return false, 'No Self Revive prompt is active.' end
    local ctx = context()
    local gs = ctx.gameState
    if U.valid(gs) and U.field(gs, 'hasFinishedMission') == true then
        prompt = nil
        restorePromptTime(p, ctx.pawn or ctx.controller)
        return false, 'Mission already ended; revive is no longer possible.'
    end
    local ghost = p.ghost
    if not U.valid(ghost) or not isGhostPawn(ghost) then
        ghost = findGhost(ctx)
    end
    local revived = false
    local errText = nil
    if ghost then
        local fn = U.field(ghost, 'F_Revive_Server')
        if fn then
            local ok, err = pcall(fn, ghost)
            if ok then
                revived = true
            else
                errText = err
            end
        else
            errText = 'F_Revive_Server is missing'
        end
    elseif isMissionPlayer(ctx.pawn) then
        -- No ghost yet (lethal health state before the swap): restoring health
        -- and protection on the live character is enough.
        revived = true
    end
    if not revived then
        log('revive failed: ' .. tostring(errText))
        prompt = nil
        restorePromptTime(p, ctx.pawn or ctx.controller)
        ignoredPawn = ctx.pawn or p.ghost
        return false, 'Revive failed: ' .. tostring(errText or 'no ghost available.')
    end
    prompt = nil
    ignoredPawn = nil
    local after = context()
    local ps = after.playerState or ctx.playerState
    if U.valid(ps) then
        local maxHeal = tonumber(U.field(ps, 'playerMaxHeal'))
        local heal = tonumber(U.field(ps, 'playerHeal'))
        if maxHeal and maxHeal > 0 and (not heal or heal < maxHeal) then
            pcall(function() ps.playerHeal = maxHeal end)
        end
        local shield = U.field(ps, 'AC_PlayerState_Shield')
        if U.valid(shield) then
            local points = tonumber(U.field(shield, 'shieldPoints'))
            local maxPoints = tonumber(U.field(shield, 'shieldPointsMax'))
            if maxPoints and maxPoints > 0 and (not points or points < maxPoints) then
                pcall(function() shield.shieldPoints = maxPoints end)
            end
        end
        local wasInvincible = U.field(ps, 'invincible') == true
        local selfApplied = not wasInvincible
        if selfApplied then
            local okInv, errInv = pcall(function() ps.invincible = true end)
            if not okInv then
                log('could not enable protection: ' .. tostring(errInv))
                selfApplied = false
            end
        end
        if protection then clearProtection(true) end
        protection = {
            ps = ps,
            untilAt = os.clock() + PROTECTION_SECONDS,
            selfApplied = selfApplied,
            wasInvincible = wasInvincible,
        }
    end
    local restoreObj = after.pawn or after.controller or ctx.controller
    restorePromptTime(p, restoreObj)
    log(string.format('revived; health restored; protection=%s', tostring(protection ~= nil and protection.selfApplied)))
    return true, 'Revived! 3 seconds of protection active.'
end

function R.decline()
    if not prompt then return false, 'No Self Revive prompt is active.' end
    declineInternal('declined')
    return true, 'Self revive declined.'
end

function R.tick()
    local now = os.clock()
    if protection then
        if now >= protection.untilAt then
            clearProtection(true)
        elseif protection.selfApplied and U.valid(protection.ps) then
            -- Keep the protection field set for the whole 3 s window unless the
            -- user/God Mode already changed it.
            if U.field(protection.ps, 'invincible') ~= true and not godModeActive() then
                pcall(function() protection.ps.invincible = true end)
            end
        end
    end
    if not enabled then
        if prompt then declineInternal('disabled') end
        return
    end
    local ctx = context()
    if not U.valid(ctx.controller) then
        if prompt then declineInternal('no controller') end
        return
    end
    local gs = ctx.gameState
    local missionEnded = U.valid(gs) and U.field(gs, 'hasFinishedMission') == true
    if prompt then
        if missionEnded then
            local p = prompt
            prompt = nil
            restorePromptTime(p, ctx.pawn or ctx.controller)
            ignoredPawn = nil
            log('mission ended while prompt was open; prompt closed')
            return
        end
        local ghost = findGhost(ctx)
        if ghost then
            prompt.ghost = ghost
            prompt.sawGhost = true
        else
            local pawnNow = ctx.pawn
            if prompt.sawGhost and isMissionPlayer(pawnNow) then
                -- Revived by a teammate/other path while the prompt was open.
                local p = prompt
                prompt = nil
                restorePromptTime(p, pawnNow or ctx.controller)
                ignoredPawn = nil
                log('already revived externally; prompt closed')
            end
        end
        return
    end
    if missionEnded then
        ignoredPawn = nil
        return
    end
    local ghost = nil
    local lethal = false
    if isGhostPawn(ctx.pawn) then
        ghost = ctx.pawn
        lethal = true
    elseif isMissionPlayer(ctx.pawn) then
        -- Fallback: negative health is the loading screen (-1); only a real zero
        -- health on the mission pawn counts as a lethal state. Avoid scanning
        -- all ghosts every tick unless the pawn is actually lethal/low.
        local heal = ctx.playerState and tonumber(U.field(ctx.playerState, 'playerHeal')) or nil
        if heal and heal <= 0.0001 and heal >= -0.001 then
            ghost = findGhost(ctx)
            lethal = true
        end
    end
    if ignoredPawn ~= nil and (not lethal or ctx.pawn ~= ignoredPawn) then
        ignoredPawn = nil
    end
    if lethal and ctx.pawn ~= ignoredPawn then
        triggerPrompt(ctx, ghost)
    end
end

function R.resetAll()
    enabled = false
    if prompt then declineInternal('reset') end
    if protection then clearProtection(true) end
    log('reset')
    return true, 'Self Revive reset.'
end

function R.state()
    local ctx = context()
    local available, reason = availability()
    local remaining = 0
    if protection then
        remaining = math.max(0, protection.untilAt - os.clock())
    end
    local inMission = false
    local gs = ctx.gameState
    if U.valid(gs) then
        local ended = U.field(gs, 'hasFinishedMission') == true
        if not ended and (isGhostPawn(ctx.pawn) or isMissionPlayer(ctx.pawn)) then inMission = true end
    end
    return {
        available = available == true,
        reason = reason or '',
        enabled = enabled == true,
        promptActive = prompt ~= nil,
        solo = prompt ~= nil and prompt.solo == true or false,
        frozen = prompt ~= nil and prompt.frozen == true or false,
        protectionRemaining = remaining,
        inMission = inMission,
        prompt = R.promptState(),
    }
end

return R
