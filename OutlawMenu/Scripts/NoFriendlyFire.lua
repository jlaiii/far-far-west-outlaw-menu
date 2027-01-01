-- Outlaw Menu - No Friendly Fire (host-side player damage guard).
-- Integrated from Nexus mod 118 "No Friendly Fire (Lua Version)" by its author.
-- Hooks player damage entry points and prevents player-vs-player damage; briefly
-- protects the victim and restores any health drop on the host's player state.
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local TARGET_CLASS = '/Game/Player/BP_Player.BP_Player_C'
local STATE_CLASS = '/Game/Player/BP_PlayerState.BP_PlayerState_C'
local DAMAGE_FN = 'F_ServerDamages'
local RESTORE_MS = 400
local UNDO_WINDOW = 0.5
local USE_INVINCIBLE = true
local RESTORE_HP = true

local enabled = false
local hooked = false
local hookTriedAt = 0
local hookError = nil
local protect = {}
local hpHist = {}
local p2pAt = {}
local logs = {}

local function logOnce(key, message)
    if logs[key] then return end
    logs[key] = true
    U.log('[NoFriendlyFire] ' .. tostring(message))
end

local function log(message)
    U.log('[NoFriendlyFire] ' .. tostring(message))
end

local function fullName(value)
    if not U.usable(value) then return nil end
    local ok, name = pcall(function() return value:GetFullName() end)
    if ok and type(name) == 'string' then return name end
    return nil
end

local function sameObject(a, b)
    if a == nil or b == nil then return false end
    local okA, addrA = pcall(function() return a:GetAddress() end)
    local okB, addrB = pcall(function() return b:GetAddress() end)
    if okA and okB and addrA ~= nil and addrB ~= nil then return addrA == addrB end
    return a == b
end

local function objectKey(object)
    local ok, addr = pcall(function() return object:GetAddress() end)
    if ok and addr ~= nil then return tostring(addr) end
    return fullName(object) or 'unknown'
end

-- Matches BP_Player_C and BP_Player_Lobby_C, not BP_PlayerController_C.
local function isPlayer(value)
    local name = fullName(value)
    return name ~= nil and name:find('BP_Player_', 1, true) ~= nil
end

local function readProp(object, prop)
    local ok, value = pcall(function() return object[prop] end)
    if ok and type(value) == 'number' then return value end
    return nil
end

local function validState(object)
    if not U.valid(object) then return false end
    local name = fullName(object) or ''
    return name:find('BP_PlayerState', 1, true) ~= nil
end

local function getState(pawn)
    local state = nil
    pcall(function()
        local candidate = pawn.PlayerState
        if validState(candidate) then state = candidate end
    end)
    if state then return state end
    pcall(function()
        local candidate = pawn.localPlayerState
        if validState(candidate) then state = candidate end
    end)
    return state
end

local function histAdd(key, hp)
    local h = hpHist[key]
    if not h then h = {}; hpHist[key] = h end
    local now = os.clock()
    h[#h + 1] = { now, hp }
    while #h > 0 and now - h[1][1] > 3 do table.remove(h, 1) end
end

local function peakHp(key, window)
    local h = hpHist[key]
    if not h then return nil end
    local now = os.clock()
    local best = nil
    for _, entry in ipairs(h) do
        if now - entry[1] <= window and (best == nil or entry[2] > best) then best = entry[2] end
    end
    return best
end

local function armProtect(selfObj, stateObj, key)
    local p = protect[key]
    if not p then
        p = { items = {}, state = stateObj }
        local function add(obj, prop, temp)
            if obj == nil then return end
            local cur = nil
            pcall(function() cur = obj[prop] end)
            if type(cur) == type(temp) then
                p.items[#p.items + 1] = { obj = obj, prop = prop, orig = cur, temp = temp }
            end
        end
        add(stateObj, 'invincible', true)
        add(stateObj, 'jokerDamageReduction', 0.0)
        add(selfObj, 'invincibleFrame', true)
        add(selfObj, 'tempoInvicible', true)
        add(selfObj, 'spawnProtectionInvincible', true)
        p.skey = stateObj and objectKey(stateObj) or nil
        if RESTORE_HP and stateObj then
            local cur = readProp(stateObj, 'playerHeal')
            local peak = p.skey and peakHp(p.skey, UNDO_WINDOW) or nil
            if cur ~= nil and peak ~= nil and peak > cur then p.hp = peak else p.hp = cur end
        end
        protect[key] = p
    end
    -- Coalesce protection windows and restore from M.tick (100 ms). Do not
    -- schedule ExecuteWithDelay/ExecuteInGameThreadWithDelay callbacks on every
    -- hit: delayed callback storms are a known UE4SS Lua-VM crash vector.
    p.expiresAt = os.clock() + (RESTORE_MS / 1000.0)
    for _, it in ipairs(p.items) do
        pcall(function() it.obj[it.prop] = it.temp end)
    end

    local function checkHp()
        if not (RESTORE_HP and p.state) then return end
        local now = readProp(p.state, 'playerHeal')
        if now == nil then return end
        local target = p.hp
        local peak = p.skey and peakHp(p.skey, UNDO_WINDOW) or nil
        if peak ~= nil and (target == nil or peak > target) then target = peak end
        if target ~= nil and now < target - 0.01 then
            pcall(function() p.state.playerHeal = target end)
            if p.skey then histAdd(p.skey, target) end
        end
    end
    p.checkHp = checkHp
    checkHp()
end

local function zeroFloats(...)
    local n = select('#', ...)
    for i = 1, n do
        local param = select(i, ...)
        local value = nil
        pcall(function() value = param:get() end)
        if math.type(value) == 'float' then
            pcall(function() param:set(0.0) end)
        end
    end
end

-- BP_Player_C:F_ServerDamages(float damage, class damageType, Actor attacker, int, obj, Vector)
local function preDamage(self, ...)
    if not enabled then return end
    local selfObj = nil
    pcall(function() selfObj = self:get() end)
    if selfObj == nil then return end

    local n = select('#', ...)
    local params, vals = {}, {}
    local otherPlayer = false
    for i = 1, n do
        local p = select(i, ...)
        params[i] = p
        local v = nil
        pcall(function() v = p:get() end)
        vals[i] = v
        if isPlayer(v) and not sameObject(v, selfObj) then otherPlayer = true end
    end
    local state = getState(selfObj)
    if state and otherPlayer then p2pAt[objectKey(state)] = os.clock() end
    if not otherPlayer then return end
    if USE_INVINCIBLE then armProtect(selfObj, state, objectKey(selfObj)) end
    for i = 1, n do
        if math.type(vals[i]) == 'float' then
            local p = params[i]
            pcall(function() p:set(0.0) end)
        end
    end
end

-- PlayerState:F_ClientDamagesServer(victim, damage, attacker, damageType, int, obj, vector)
local function preClientDamage(self, ...)
    if not enabled then return end
    local n = select('#', ...)
    local args = { ... }
    local vals = {}
    for i = 1, n do
        local v = nil
        pcall(function() v = args[i]:get() end)
        vals[i] = v
    end
    local victim, attacker = vals[1], vals[3]
    if not (isPlayer(victim) and isPlayer(attacker) and not sameObject(victim, attacker)) then return end
    local state = getState(victim)
    if state then p2pAt[objectKey(state)] = os.clock() end
    if USE_INVINCIBLE then armProtect(victim, state, objectKey(victim)) end
    zeroFloats(...)
end

-- Pawn:F_DamageFeedback(hitResult, attacker, damage, damageType)
local function preFeedback(self, ...)
    if not enabled then return end
    local victim = nil
    pcall(function() victim = self:get() end)
    if victim == nil then return end
    local args = { ... }
    local attacker = nil
    local p = args[2]
    if p ~= nil then pcall(function() attacker = p:get() end) end
    if not (isPlayer(attacker) and not sameObject(attacker, victim)) then return end
    local state = getState(victim)
    if state then p2pAt[objectKey(state)] = os.clock() end
    if USE_INVINCIBLE then armProtect(victim, state, objectKey(victim)) end
end

-- PlayerState:OnRep_playerHeal runs after the server changes playerHeal.
local function preOnRepHeal(self, ...)
    if not enabled then return end
    local state = nil
    pcall(function() state = self:get() end)
    if state == nil then return end
    local hp = readProp(state, 'playerHeal')
    if hp == nil then return end
    local key = objectKey(state)
    local now = os.clock()
    local stamp = p2pAt[key]
    local peak = peakHp(key, UNDO_WINDOW)
    if RESTORE_HP and stamp and now - stamp < UNDO_WINDOW and peak and hp < peak - 0.01 then
        pcall(function() state.playerHeal = peak end)
        histAdd(key, peak)
        return
    end
    histAdd(key, hp)
end

local function pollHp()
    if not enabled then return end
    local ok, list = pcall(FindAllOf, 'BP_PlayerState_C')
    if not ok or type(list) ~= 'table' then return end
    for _, state in ipairs(list) do
        if U.valid(state) then
            local hp = readProp(state, 'playerHeal')
            if hp ~= nil then histAdd(objectKey(state), hp) end
        end
    end
end

local function registerHooks()
    if hooked then return true end
    if type(RegisterHook) ~= 'function' then
        hookError = 'RegisterHook is not available on this game build.'
        return false
    end
    local function guarded(name, fn)
        return function(...)
            local okCall, errCall = pcall(fn, ...)
            if not okCall then
                hookError = 'hook callback ' .. name .. ': ' .. tostring(errCall)
                logOnce('hook-callback-' .. name, hookError)
            end
        end
    end
    local ok = pcall(RegisterHook, TARGET_CLASS .. ':' .. DAMAGE_FN, guarded('damage', preDamage))
    if not ok then
        hookError = 'Could not hook ' .. TARGET_CLASS .. ':' .. DAMAGE_FN
        return false
    end
    pcall(RegisterHook, STATE_CLASS .. ':F_ClientDamagesServer', guarded('clientDamage', preClientDamage))
    pcall(RegisterHook, TARGET_CLASS .. ':F_DamageFeedback', guarded('feedback', preFeedback))
    pcall(RegisterHook, STATE_CLASS .. ':OnRep_playerHeal', guarded('onRepHeal', preOnRepHeal))
    hooked = true
    hookError = nil
    log('hooks active (host-side player damage guard)')
    return true
end

local function restoreProtect()
    for _, p in pairs(protect) do
        for _, it in ipairs(p.items) do
            pcall(function() it.obj[it.prop] = it.orig end)
        end
    end
    protect = {}
end

function M.available()
    return type(RegisterHook) == 'function'
end

function M.state()
    return {
        available = M.available(),
        on = enabled,
        hooked = hooked,
        reason = M.available() and '' or 'RegisterHook is not available on this game build.',
    }
end

function M.setEnabled(on)
    local want = on == true
    if want and not M.available() then
        return false, 'No Friendly Fire is not available on this game build.'
    end
    if want == enabled then
        return true, 'No Friendly Fire: ' .. (enabled and 'ON.' or 'OFF.')
    end
    enabled = want
    if enabled then
        hpHist = {}
        p2pAt = {}
        if not registerHooks() then
            -- Hooks may become available after the player pawn class loads; tick retries.
            logOnce('hook-fail', 'hook registration deferred: ' .. tostring(hookError))
        end
        log('ON (host-side; player damage is blocked and health restored)')
        return true, 'No Friendly Fire: ON (host-side).'
    end
    restoreProtect()
    hpHist = {}
    p2pAt = {}
    log('OFF')
    return true, 'No Friendly Fire: OFF.'
end

function M.toggle()
    return M.setEnabled(not enabled)
end

function M.resetAll()
    return M.setEnabled(false)
end

function M.tick()
    if not enabled then return end
    if not hooked then
        local now = os.clock()
        if now - hookTriedAt >= 1.0 then
            hookTriedAt = now
            if registerHooks() then
                log('deferred hook registration succeeded')
            end
        end
    end
    local ok, err = pcall(pollHp)
    if not ok then logOnce('poll-error', 'health poll error: ' .. tostring(err)) end
    local now = os.clock()
    for key, p in pairs(protect) do
        if p.checkHp then pcall(p.checkHp) end
        if p.expiresAt and now >= p.expiresAt then
            if p.checkHp then pcall(p.checkHp) end
            for _, it in ipairs(p.items or {}) do
                pcall(function() it.obj[it.prop] = it.orig end)
            end
            protect[key] = nil
        end
    end
end

function M.exportSettings()
    return { enabled = enabled }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    if data.enabled ~= nil then
        local want = data.enabled == true or data.enabled == 1 or data.enabled == '1' or data.enabled == 'true'
        M.setEnabled(want)
    end
    return true
end

return M
