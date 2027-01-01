-- Outlaw Menu - Auto Grabber.
-- Integrated in our own form from Nexus mod 34 "Auto Grabber" (idea + settings
-- names from its ModHub companion: GrabRadius, HarvestGoldOre, MinAmmoRatio*).
-- Automatically interacts with nearby loot chests, ammo boxes and gold ore in a
-- mission. Throttled (at most 2 interactions per tick) and restricted to the
-- local player's surroundings so it stays light on the game thread.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local CATEGORIES = {
    chests = { label = 'Chests', classes = { 'BP_Chest_Loot_C' } },
    ammo = { label = 'Ammo', classes = { 'BP_AmmoBox_C', 'BP_AmmoBox_Spell_C', 'BP_AmmoBox_Utility_C', 'BP_AmmoBox_Throw_C' } },
    goldOre = { label = 'Gold Ore', classes = { 'BP_GoldOre_C' } },
}
local CATEGORY_ORDER = { 'chests', 'ammo', 'goldOre' }

local enabled = false
local radius = 1000
local minRadius, maxRadius = 200, 2000
local options = { chests = true, ammo = true, goldOre = true }
local lastTick = 0
local recent = {}
local grabbed = { chests = 0, ammo = 0, goldOre = 0, total = 0 }
local lastError = nil
local lastAttempt = nil
local attempts = 0

local function log(message)
    U.log('[AutoGrab] ' .. tostring(message))
end

local function localPawn()
    local controller = UEHelpers.GetPlayerController()
    if U.valid(controller) then
        local pawn = U.field(controller, 'Pawn')
        if U.valid(pawn) then return pawn, controller end
    end
    for _, candidate in ipairs(FindAllOf('PlayerController') or {}) do
        if U.valid(candidate) then
            local ok, isLocal = pcall(function() return candidate:IsLocalPlayerController() end)
            if ok and isLocal then
                local pawn = U.field(candidate, 'Pawn')
                if U.valid(pawn) then return pawn, candidate end
            end
        end
    end
end

local function keyOf(object)
    local ok, addr = pcall(function() return object:GetAddress() end)
    if ok and addr ~= nil then return tostring(addr) end
    return U.text(object:GetFullName())
end

local function locationOf(object)
    local ok, loc = pcall(function() return object:K2_GetActorLocation() end)
    if ok then
        local x, y, z = U.point(loc)
        if x then return { x = x, y = y, z = z } end
    end
    return nil
end

local function distSq(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return dx * dx + dy * dy + dz * dz
end

local function isMissionMap(pawn)
    local ok, world = pcall(function() return pawn:GetWorld() end)
    if not ok or not U.valid(world) then return false end
    local name = U.text(world:GetFullName())
    if name:find('L_Lobby', 1, true) or name:find('TitleScreen', 1, true) then return false end
    return true
end

local function chestOpen(actor)
    local ok, value = pcall(function() return actor.IsOpen end)
    if ok and value == true then return true end
    local ok2, value2 = pcall(function() return actor.isOpen end)
    return ok2 and value2 == true
end

local function tryInteract(actor, controller, pawn)
    local kind = U.text(actor:GetFullName())
    local function attempt(target, label)
        local ok = pcall(function() actor:F_Interact(target, 0) end)
        if ok then return true, label .. '+0' end
        -- Rare interactables expose a single-argument F_Interact.
        local ok2 = pcall(function() actor:F_Interact(target) end)
        if ok2 then return true, label end
        return false
    end
    for _, entry in ipairs({ { controller, 'controller' }, { pawn, 'pawn' } }) do
        local target = entry[1]
        if U.valid(target) then
            local ok, label = attempt(target, entry[2])
            if ok then
                lastAttempt = { target = kind, via = label }
                return true
            end
        end
    end
    lastAttempt = { target = kind, via = 'failed' }
    return false
end

local function processCandidate(entry, controller, pawn)
    local actor = entry.actor
    if not U.valid(actor) then return false end
    if entry.kind == 'chests' and chestOpen(actor) then return false end

    -- Direct actor interaction; F_Open is a safe fallback for loot chests.
    local ok = tryInteract(actor, controller, pawn)
    if not ok and entry.kind == 'chests' then
        local openFn = U.field(actor, 'F_Open')
        if openFn then
            local openOk = pcall(function() actor:F_Open() end)
            if openOk then ok = true; lastAttempt = { target = entry.key, via = 'F_Open' } end
        end
    end

    attempts = attempts + 1
    if ok then
        grabbed[entry.kind] = (grabbed[entry.kind] or 0) + 1
        grabbed.total = grabbed.total + 1
        if grabbed.total <= 20 or grabbed.total % 25 == 0 then
            log(string.format('grabbed %s (%d total)', entry.kind, grabbed.total))
        end
        return true
    end
    lastError = 'Could not interact with ' .. tostring(entry.kind) .. '.'
    return false
end

local function scan(pawn, controller)
    local origin = locationOf(pawn)
    if not origin then return end
    local radiusSq = radius * radius
    local candidates = {}
    local now = os.clock()
    for _, key in ipairs(CATEGORY_ORDER) do
        if options[key] then
            local def = CATEGORIES[key]
            for _, className in ipairs(def.classes) do
                local list = FindAllOf(className) or {}
                for _, actor in ipairs(list) do
                    if U.valid(actor) then
                        local keyId = keyOf(actor)
                        local last = recent[keyId]
                        if last == nil or now - last >= 1.5 then
                            local loc = locationOf(actor)
                            if loc then
                                local d2 = distSq(origin, loc)
                                if d2 <= radiusSq then
                                    candidates[#candidates + 1] = { actor = actor, kind = key, key = keyId, distSq = d2 }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(candidates, function(a, b) return a.distSq < b.distSq end)
    local processed = 0
    for _, entry in ipairs(candidates) do
        if processed >= 2 then break end
        recent[entry.key] = now
        processed = processed + 1
        processCandidate(entry, controller, pawn)
    end
end

function M.available()
    return type(UEHelpers) == 'table' and type(FindAllOf) == 'function'
end

function M.state()
    return {
        available = M.available(),
        enabled = enabled,
        radius = radius,
        options = {
            chests = options.chests == true,
            ammo = options.ammo == true,
            goldOre = options.goldOre == true,
        },
        grabbedTotal = grabbed.total or 0,
        grabbedChests = grabbed.chests or 0,
        grabbedAmmo = grabbed.ammo or 0,
        grabbedGoldOre = grabbed.goldOre or 0,
        attempts = attempts,
        lastTarget = lastAttempt and tostring(lastAttempt.target) or '',
        lastVia = lastAttempt and tostring(lastAttempt.via) or '',
        reason = lastError and tostring(lastError) or '',
    }
end

function M.setEnabled(on)
    local want = on == true
    if want and not M.available() then
        return false, 'Auto Grabber is not available on this game build.'
    end
    enabled = want
    if enabled then
        recent = {}
        lastError = nil
        log('ON radius=' .. tostring(radius))
        return true, 'Auto Grabber: ON (radius ' .. tostring(radius) .. ').'
    end
    log('OFF')
    return true, 'Auto Grabber: OFF.'
end

function M.toggle()
    return M.setEnabled(not enabled)
end

function M.toggleCategory(key)
    key = tostring(key or '')
    if options[key] == nil then return false, 'Unknown Auto Grabber category.' end
    options[key] = not options[key]
    log(key .. ' ' .. (options[key] and 'ON' or 'OFF'))
    return true, CATEGORIES[key].label .. ': ' .. (options[key] and 'ON' or 'OFF') .. '.'
end

function M.adjust(key, delta)
    key = tostring(key or '')
    delta = tonumber(delta) or 0
    if key == 'radius' then
        radius = math.max(minRadius, math.min(maxRadius, radius + delta))
        radius = math.floor(radius / 50 + 0.5) * 50
        if enabled then recent = {} end
        log('radius ' .. tostring(radius))
        return true, 'Auto Grabber radius: ' .. tostring(radius) .. '.'
    end
    return false, 'Unknown Auto Grabber setting.'
end

function M.resetAll()
    enabled = false
    radius = 650
    options = { chests = true, ammo = true, goldOre = true }
    recent = {}
    return true, 'Auto Grabber: OFF.'
end

function M.tick()
    if not enabled then return end
    local now = os.clock()
    if now - lastTick < 0.2 then return end
    lastTick = now
    local ok, err = pcall(function()
        local pawn, controller = localPawn()
        if not U.valid(pawn) or not U.valid(controller) then return end
        if not isMissionMap(pawn) then return end
        scan(pawn, controller)
        lastError = nil
    end)
    if not ok then
        lastError = tostring(err)
    end
end

function M.exportSettings()
    return {
        enabled = enabled,
        radius = radius,
        chests = options.chests == true,
        ammo = options.ammo == true,
        goldOre = options.goldOre == true,
    }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    if data.radius ~= nil then
        radius = math.max(minRadius, math.min(maxRadius, tonumber(data.radius) or radius))
    end
    for _, key in ipairs(CATEGORY_ORDER) do
        if data[key] ~= nil then
            options[key] = data[key] == true or data[key] == 1 or data[key] == '1' or data[key] == 'true'
        end
    end
    if data.enabled ~= nil then
        local want = data.enabled == true or data.enabled == 1 or data.enabled == '1' or data.enabled == 'true'
        if want ~= enabled then M.setEnabled(want) end
    end
    return true
end

return M
