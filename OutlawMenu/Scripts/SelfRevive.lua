-- Outlaw Menu - Self Revive for Far Far West 0.4.0.2.
--
-- Verified mechanisms (research/v06-selfrevive-probe.md, live co-op log 2026-12-29):
--   * Lethal hit handling: the game swaps the local pawn to BP_PlayerGhost_C
--     (or playerHeal/playerMaxHeal reaches 0) before the mission-end
--     leaderboard opens.
--   * BP_PlayerGhost_C.F_Revive_Server() (0 args, Server RPC) restores control
--     to a new BP_Player_C, destroys the ghost, leaves playerHeal=25 of 130.
--     It works before the leaderboard opens and also as a co-op client
--     (verified in a matchmade co-op session: the revive RPC kept working).
--   * After reviving we restore playerHeal to playerMaxHeal and shield to max,
--     and set BP_PlayerState_C.invincible = true for 3 s real time (unless God
--     Mode is already on).
--   * v0.5.0-v0.5.7 showed a YES/NO prompt overlay (Y = revive, N = die) with a
--     solo time freeze while it was open. v0.5.8 removes the prompt: while the
--     COMBAT -> Self Revive toggle is ON, the module revives automatically as
--     soon as a lethal state is seen (no window/popup, no Y/N keys, no freeze).
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local R = {}

local PROTECTION_SECONDS = 3.0
local REVIVE_COOLDOWN = 0.5

local enabled = false
local pendingEnabled = false
local pendingTryAt = 0
local protection = nil
local cheatsRef = nil
-- Lethal pawn whose automatic revive failed; cleared when the state changes
-- so a failed revive is not retried every tick.
local ignoredPawn = nil
local autoRevives = 0
local lastReviveAt = nil
local lastError = nil
local recentRevives = {}
local MAX_RECENT_REVIVES = 5
local RECENT_WINDOW = 3.0
local lastGhostKey = nil
local sameGhostAttempts = 0
local MAX_SAME_GHOST_ATTEMPTS = 3

local function countRecentRevives(now)
    local kept = {}
    for _, at in ipairs(recentRevives) do
        if now - at < RECENT_WINDOW then kept[#kept + 1] = at end
    end
    recentRevives = kept
    return #kept
end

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

local gameStateCache = { value = nil, at = -100 }

local function context()
    local controller = controllerNow()
    local pawn = controller and U.field(controller, 'Pawn') or nil
    local ps = controller and U.field(controller, 'PlayerState') or nil
    local now = os.clock()
    local gs = gameStateCache.value
    if not (U.valid(gs) and gameStateCache.at >= 0 and (now - gameStateCache.at) >= 0
        and (now - gameStateCache.at) < 1.0) then
        gs = nil
        local ok, found = pcall(function() return FindFirstOf('BP_GameState_C') end)
        if ok and U.valid(found) and not U.text(found:GetFullName()):find('Default__', 1, true) then
            gs = found
        end
        gameStateCache.value = gs
        gameStateCache.at = now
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

-- The controller's Pawn can lag a tick behind the ghost swap; look for the
-- live ghost actor when the pawn itself is not one yet.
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

local function godModeActive()
    if cheatsRef and type(cheatsRef.isGodModeOn) == 'function' then
        local ok, on = pcall(cheatsRef.isGodModeOn)
        if ok then return on == true end
    end
    if cheatsRef and type(cheatsRef.state) == 'function' then
        local ok, st = pcall(cheatsRef.state)
        if ok and type(st) == 'table' and type(st.toggles) == 'table'
            and type(st.toggles.god) == 'table' then
            return st.toggles.god.on == true
        end
    end
    return false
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

local function performAutoRevive(ctx, ghost)
    local gs = ctx.gameState
    if U.valid(gs) and U.field(gs, 'hasFinishedMission') == true then
        return false
    end
    local now = os.clock()
    local ghostKey = ghost and objectName(ghost) or nil
    if ghostKey ~= nil then
        if ghostKey == lastGhostKey then
            sameGhostAttempts = sameGhostAttempts + 1
        else
            lastGhostKey = ghostKey
            sameGhostAttempts = 1
        end
        if sameGhostAttempts > MAX_SAME_GHOST_ATTEMPTS then
            ignoredPawn = ghost or ctx.pawn
            log(string.format('auto revive paused: same ghost still down after %d attempts', MAX_SAME_GHOST_ATTEMPTS))
            return false
        end
    end
    local recent = countRecentRevives(now)
    if recent >= MAX_RECENT_REVIVES then
        ignoredPawn = ghost or ctx.pawn
        log(string.format('auto revive paused: %d revives in %.1f s; waiting for pawn change', recent, RECENT_WINDOW))
        return false
    end
    local revived = false
    local errText = nil
    if U.valid(ghost) and isGhostPawn(ghost) then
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
    else
        errText = 'no ghost available'
    end
    if not revived then
        ignoredPawn = ctx.pawn or ghost
        lastError = tostring(errText or 'no ghost available')
        log('auto revive failed: ' .. lastError)
        return false
    end
    ignoredPawn = nil
    lastError = nil
    autoRevives = autoRevives + 1
    lastReviveAt = now
    recentRevives[#recentRevives + 1] = now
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
    log(string.format('auto revived #%d; health restored; protection=%s', autoRevives,
        tostring(protection ~= nil and protection.selfApplied)))
    return true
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
        pendingEnabled = false
        ignoredPawn = nil
        log('enabled (automatic revive)')
        return true, 'Self Revive: ON. You are revived automatically when you would die (3 seconds protection).'
    end
    enabled = false
    pendingEnabled = false
    if protection then clearProtection(true) end
    log('disabled')
    return true, 'Self Revive: OFF.'
end

function R.toggle()
    if enabled then return R.setEnabled(false) end
    return R.setEnabled(true)
end

function R.tick()
    local now = os.clock()
    if pendingEnabled and not enabled and now - pendingTryAt >= 1.0 then
        pendingTryAt = now
        local available = availability()
        if available then R.setEnabled(true) end
    end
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
    -- Co-op safety net: while God Mode is ON, auto-revive lethal hits too.
    -- Offline/host invincible blocks most deaths; in a friend's lobby the host
    -- still applies damage, so this keeps God Mode working for guests.
    if not enabled and not godModeActive() then return end
    local ctx = context()
    if not U.valid(ctx.controller) then return end
    local gs = ctx.gameState
    local missionEnded = U.valid(gs) and U.field(gs, 'hasFinishedMission') == true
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
        -- health on the mission pawn counts as a lethal state.
        local heal = ctx.playerState and tonumber(U.field(ctx.playerState, 'playerHeal')) or nil
        if heal and heal <= 0.0001 and heal >= -0.001 then
            ghost = findGhost(ctx)
            lethal = true
        end
    end
    if ignoredPawn ~= nil and (not lethal or ctx.pawn ~= ignoredPawn) then
        ignoredPawn = nil
    end
    if not lethal then
        lastGhostKey = nil
        sameGhostAttempts = 0
    end
    if not lethal or ctx.pawn == ignoredPawn then return end
    if lastReviveAt ~= nil and (now - lastReviveAt) < REVIVE_COOLDOWN then return end
    performAutoRevive(ctx, ghost)
end

function R.resetAll()
    enabled = false
    pendingEnabled = false
    if protection then clearProtection(true) end
    ignoredPawn = nil
    autoRevives = 0
    lastReviveAt = nil
    lastError = nil
    recentRevives = {}
    lastGhostKey = nil
    sameGhostAttempts = 0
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
        auto = true,
        godSafety = (enabled ~= true) and godModeActive(),
        revives = autoRevives,
        lastReviveAt = lastReviveAt,
        lastError = lastError or '',
        protectionRemaining = remaining,
        inMission = inMission,
    }
end

-- Saved mod settings: ON is restored automatically when a mission is ready.
function R.exportSettings()
    return { enabled = enabled == true or pendingEnabled == true }
end

function R.importSettings(data)
    if type(data) ~= 'table' then return false, 'Invalid Self Revive settings.' end
    local raw = data.enabled
    local want = raw == true or raw == 1 or raw == '1' or raw == 'true' or raw == 'on'
    if want then
        pendingEnabled = true
        pendingTryAt = 0
        local ok = R.setEnabled(true)
        if not ok then
            log('saved Self Revive ON will enable when a mission is ready')
        end
    else
        pendingEnabled = false
        enabled = false
    end
    return true, 'Self Revive settings restored.'
end

return R
