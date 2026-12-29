-- Outlaw Menu - Mission Item Drop Loop for Far Far West 0.4.0.2.
--
-- Verified live in Woodlands/Canyon (research/test-round-8.md):
--   * The top-right mission HUD shows three pickups: Gold (pickedUpGolds),
--     Souls (pickedUpSouls) and Uranium (pickedUpUranium, the green bar icon).
--   * Their world pickup classes are:
--       Gold    /Game/GPE/Assets/BP_Pickable_Gold.BP_Pickable_Gold_C
--       Souls   /Game/GPE/Assets/BP_Pickable_Soul.BP_Pickable_Soul_C
--       Uranium /Game/GPE/Assets/BP_Pickable_Fuel.BP_Pickable_Fuel_C
--     (Uranium pickups are internally named "Fuel"; digging up Buried Fuel
--     yields them and they raise pickedUpUranium.)
--   * Spawning those actors through BP_PlayerState_C.F_SpawnActor_Server(class,
--     transform, pawn, 0) makes the game's own pickup logic collect them and
--     update the HUD counters. Nothing is written to the counters directly.
--   * Newly spawned pickups pop out / roll 100-300 cm from the spawn point.
--     The game's auto-pickup magnet only reaches ~185 cm, so pickups that land
--     farther stay on the ground. To keep the loop reliable, the module finds
--     the actors it just spawned (FindAllOf diff) and, while they are still
--     within 3 s, sets any that drifted beyond 110 cm back to the player's
--     feet with K2_SetActorLocation. The game's own overlap/magnet then
--     collects them; the pickup actors are still real world drops.
--   * Mission-only: the loop auto-stops if the pawn is no longer a mission
--     player (saloon / title / mission end).
--   * Co-op (host or guest): spawn requests go through the Server RPC
--     BP_PlayerState_C.F_SpawnActor_Server, which the session host processes,
--     so the loop works when you host and when you join a friend. Use it only
--     with friends in your own / friends' lobbies - a guest using it in a
--     random matchmade lobby was removed by the game ("The ban hammer has
--     spoken!"), so the menu just carries a small friends-only note.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local ITEMS = {
    { id = 'gold', label = 'Gold', path = '/Game/GPE/Assets/BP_Pickable_Gold.BP_Pickable_Gold_C', short = 'BP_Pickable_Gold_C' },
    { id = 'souls', label = 'Souls', path = '/Game/GPE/Assets/BP_Pickable_Soul.BP_Pickable_Soul_C', short = 'BP_Pickable_Soul_C' },
    { id = 'uranium', label = 'Uranium', path = '/Game/GPE/Assets/BP_Pickable_Fuel.BP_Pickable_Fuel_C', short = 'BP_Pickable_Fuel_C' },
}
local itemById = {}
for _, item in ipairs(ITEMS) do itemById[item.id] = item end

local DEFAULT_INTERVAL = 0.30
local MIN_INTERVAL, MAX_INTERVAL, INTERVAL_STEP = 0.10, 2.00, 0.05
local DEFAULT_AMOUNT, MIN_AMOUNT, MAX_AMOUNT = 1, 1, 10
local RING_RADIUS = 105
local RING_Z_OFFSET = -50
local RING_ANGLES = { 0, 45, -45, 90, -90, 30, -30, 60, -60, 120, -120, 180 }
local MAX_CATCHUP_BATCHES = 3
local LOG_EVERY_DROPS = 50
local ASSIST_RANGE = 110
local ASSIST_SECONDS = 3
local MAX_TRACKED = 250
-- Safety cap: together with the gift-all cap this prevents spawning 1000+
-- pickup actors in one world (the 2026-12-29 06:23 crash followed 810
-- DropLoop pickups stacked on ~500 existing pickup actors).
local MAX_WORLD_PICKUPS = 300
local PICKUP_SHORTS = { 'BP_Pickable_Gold_C', 'BP_Pickable_Soul_C', 'BP_Pickable_Fuel_C' }

local active = false
local restoreWanted = false
local restoreTryAt = 0
local interval = DEFAULT_INTERVAL
local amount = DEFAULT_AMOUNT
local selected = { gold = true, souls = false, uranium = false }
local lastDropAt = nil
local ringSlot = 0
local totalDropped = 0
local counts = { gold = 0, souls = 0, uranium = 0 }
local failedCalls = 0
local lastError = nil
local lastFailLogAt = nil
local firstBatchLogged = false
local loggedTotal = 0
local classCache = {}
local tracked = {}
local trackedCount = 0
local assistedPulls = 0

local function log(message)
    U.log('[DropLoop] ' .. tostring(message))
end

local function clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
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
    return { controller = controller, pawn = pawn, playerState = ps }
end

local function worldPickupCount()
    if type(FindAllOf) ~= 'function' then return 0 end
    local total = 0
    for _, short in ipairs(PICKUP_SHORTS) do
        local ok, list = pcall(FindAllOf, short)
        if ok and type(list) == 'table' then total = total + #list end
    end
    return total
end

local MISSION_REASON = 'Enter a mission first (pickups only drop during a mission).'
-- Co-op note: spawning uses the Server RPC BP_PlayerState_C.F_SpawnActor_Server
-- (the host processes it), which works for hosts and guests alike. Use it only
-- with friends in your own / friends' lobbies; the old v0.5.7 log showed a
-- matchmade guest got removed by the game ("The ban hammer has spoken!") after
-- heavy dropping. No hard gate here - the menu carries a small friends-only
-- note instead, so friends can play together as host or guest.

local function isHostPlayer(c)
    if U.valid(c.playerState) then
        local isHost = U.field(c.playerState, 'isHost')
        if isHost == true or isHost == 1 then return true end
        if isHost == false or isHost == 0 then return false end
    end
    -- isHost unavailable: a client's PlayerController has a NetConnection,
    -- the host/offline player does not.
    if U.valid(c.controller) then
        local connection = U.field(c.controller, 'NetConnection')
        if connection ~= nil and U.valid(connection) then return false end
    end
    return true
end

local function missionReady(c)
    if not U.valid(c.controller) or not U.valid(c.pawn) or not U.valid(c.playerState) then
        return false, MISSION_REASON
    end
    local okLocal, isLocal = pcall(function() return c.controller:IsLocalPlayerController() end)
    if not okLocal or isLocal ~= true then return false, MISSION_REASON end
    local name = U.text(c.pawn:GetFullName())
    if name:find('BP_Player_C', 1, true) and not name:find('BP_Player_Lobby_C', 1, true) then
        return true, ''
    end
    return false, MISSION_REASON
end

local function resolveClass(item)
    local cached = classCache[item.id]
    if cached ~= nil then return cached end
    local cls
    if type(StaticFindObject) == 'function' then
        local ok, obj = pcall(StaticFindObject, item.path)
        if ok and U.usable(obj) then cls = obj end
    end
    if cls == nil and type(LoadAsset) == 'function' then
        pcall(LoadAsset, item.path)
        local ok, obj = pcall(StaticFindObject, item.path)
        if ok and U.usable(obj) then cls = obj end
    end
    if cls ~= nil then classCache[item.id] = cls end
    return cls
end

local function makeTransform(x, y, z, yaw)
    return {
        Translation = { X = x, Y = y, Z = z },
        Rotation = { Pitch = 0, Yaw = yaw or 0, Roll = 0 },
        Scale3D = { X = 1, Y = 1, Z = 1 },
    }
end

local function selectedItems()
    local out = {}
    for _, item in ipairs(ITEMS) do
        if selected[item.id] then out[#out + 1] = item end
    end
    return out
end

local function selectedNames()
    local names = {}
    for _, item in ipairs(selectedItems()) do names[#names + 1] = item.label end
    if #names == 0 then return 'none' end
    return table.concat(names, ', ')
end

local function actorAddress(actor)
    local ok, addr = pcall(function() return actor:GetAddress() end)
    if ok and addr ~= nil then return addr end
    return nil
end

local function actorName(actor)
    local ok, name = pcall(function() return actor:GetFullName() end)
    if ok and name ~= nil then return U.text(name) end
    return ''
end

local function classActorAddresses(short)
    local set = {}
    if type(FindAllOf) ~= 'function' then return set end
    local ok, list = pcall(FindAllOf, short)
    if not ok or type(list) ~= 'table' then return set end
    for _, actor in ipairs(list) do
        if U.usable(actor) then
            local name = actorName(actor)
            if name ~= '' and not name:find('Default__', 1, true) then
                local addr = actorAddress(actor)
                if addr ~= nil then set[addr] = actor end
            end
        end
    end
    return set
end

local function untrack(addr)
    if tracked[addr] ~= nil then
        tracked[addr] = nil
        trackedCount = math.max(0, trackedCount - 1)
    end
end

local function trackNew(addr, actor, item, now)
    if addr == nil or actor == nil or tracked[addr] ~= nil then return end
    if trackedCount >= MAX_TRACKED then
        -- prune oldest expired entries before giving up
        local oldestAddr, oldestAt
        for key, entry in pairs(tracked) do
            if oldestAt == nil or entry.at < oldestAt then oldestAddr, oldestAt = key, entry.at end
        end
        if oldestAddr ~= nil then untrack(oldestAddr) end
    end
    tracked[addr] = { actor = actor, itemId = item.id, at = now }
    trackedCount = trackedCount + 1
end

-- Keep freshly dropped pickups inside the game's pickup magnet range. Newly
-- spawned pickups pop out 100-300 cm from the spawn point; the game only
-- auto-collects within ~185 cm, so anything farther than ASSIST_RANGE is put
-- back at the player's feet (the game's own overlap/magnet finishes the pickup).
local function assistTracked(c, now)
    if trackedCount == 0 then return end
    local pawn = c.pawn
    if not U.valid(pawn) then return end
    local okLoc, loc = pcall(function() return pawn:K2_GetActorLocation() end)
    local px, py, pz = nil, nil, nil
    if okLoc then px, py, pz = U.point(loc) end
    if not px then return end
    for addr, entry in pairs(tracked) do
        local actor = entry.actor
        local drop = false
        if now - entry.at > ASSIST_SECONDS or not U.valid(actor) then
            drop = true
        else
            local okA, aloc = pcall(function() return actor:K2_GetActorLocation() end)
            local ax, ay, az = nil, nil, nil
            if okA then ax, ay, az = U.point(aloc) end
            if not ax then
                drop = true
            elseif ax == 0 and ay == 0 and az == 0 then
                -- Collected pickups are parked at the origin by the game.
                drop = true
            else
                local dx, dy = ax - px, ay - py
                if (dx * dx + dy * dy) > (ASSIST_RANGE * ASSIST_RANGE) then
                    local target = { X = px, Y = py, Z = pz - 30 }
                    local okSet = pcall(function() return actor:K2_SetActorLocation(target, false, {}, true) end)
                    if okSet then assistedPulls = assistedPulls + 1 end
                end
            end
        end
        if drop then untrack(addr) end
    end
end

local function dropOnce(c)
    c = c or context()
    local ready, reason = missionReady(c)
    if not ready then return false, reason end
    local ps, pawn = c.playerState, c.pawn
    local okLoc, loc = pcall(function() return pawn:K2_GetActorLocation() end)
    local x, y, z = nil, nil, nil
    if okLoc then x, y, z = U.point(loc) end
    if not x then return false, 'Player location is unavailable.' end
    local yaw = 0
    local okRot, rot = pcall(function() return pawn:K2_GetActorRotation() end)
    if okRot then
        local _, ry = U.rotation(rot)
        yaw = tonumber(ry) or 0
    end
    local base = math.rad(yaw)
    local serverFn = U.field(ps, 'F_SpawnActor_Server')
    local localFn = U.field(ps, 'F_SpawnActorForLocalClient')
    if not serverFn and not localFn then
        return false, 'The game spawner is not available.'
    end
    local chosen = selectedItems()
    if #chosen == 0 then return false, 'Select Gold, Souls or Uranium first.' end
    local toSpawn = {}
    for _, item in ipairs(chosen) do
        local cls = resolveClass(item)
        if not cls then
            return false, 'Could not load the ' .. item.label .. ' pickup class.'
        end
        toSpawn[#toSpawn + 1] = { item = item, class = cls }
    end
    local before = {}
    for _, entry in ipairs(toSpawn) do
        before[entry.item.id] = classActorAddresses(entry.item.short)
    end
    local okCount, failCount = 0, 0
    for _ = 1, amount do
        for _, entry in ipairs(toSpawn) do
            ringSlot = (ringSlot % #RING_ANGLES) + 1
            local angle = base + math.rad(RING_ANGLES[ringSlot])
            local transform = makeTransform(
                x + math.cos(angle) * RING_RADIUS,
                y + math.sin(angle) * RING_RADIUS,
                z + RING_Z_OFFSET,
                yaw)
            local okCall, callErr
            if serverFn then
                okCall, callErr = pcall(serverFn, ps, entry.class, transform, pawn, 0)
            else
                okCall, callErr = pcall(localFn, ps, entry.class, transform)
            end
            if okCall then
                okCount = okCount + 1
                totalDropped = totalDropped + 1
                counts[entry.item.id] = (counts[entry.item.id] or 0) + 1
            else
                failCount = failCount + 1
                failedCalls = failedCalls + 1
                lastError = tostring(callErr)
            end
        end
    end
    local now = os.clock()
    for _, entry in ipairs(toSpawn) do
        local prior = before[entry.item.id] or {}
        local after = classActorAddresses(entry.item.short)
        for addr, actor in pairs(after) do
            if prior[addr] == nil then trackNew(addr, actor, entry.item, now) end
        end
    end
    if okCount > 0 and not firstBatchLogged then
        firstBatchLogged = true
        log(string.format('first drop spawned=%d failed=%d items=%s every=%.2fs amount=%d',
            okCount, failCount, selectedNames(), interval, amount))
    end
    if totalDropped - loggedTotal >= LOG_EVERY_DROPS then
        loggedTotal = totalDropped
        log(string.format('dropped %d pickups so far (gold=%d souls=%d uranium=%d failedCalls=%d tracked=%d pulled=%d)',
            totalDropped, counts.gold, counts.souls, counts.uranium, failedCalls, trackedCount, assistedPulls))
    end
    if okCount == 0 then
        return false, 'Could not drop ' .. selectedNames() .. ': ' .. tostring(lastError or 'spawn failed')
    end
    return true, string.format('Dropped %d pickups (%s).', okCount, selectedNames())
end

function M.dropOnce()
    return dropOnce(context())
end

function M.tick()
    if restoreWanted and not active then
        local nowTry = os.clock()
        if nowTry - restoreTryAt >= 2.0 then
            restoreTryAt = nowTry
            local c = context()
            local ready = missionReady(c)
            if ready then
                local ok, message = M.toggleLoop(true)
                if ok then
                    log('saved loop ON restored: ' .. tostring(message))
                elseif message ~= nil then
                    log('saved loop ON could not start: ' .. tostring(message))
                    restoreWanted = false
                end
            end
        end
    end
    if not active and trackedCount == 0 then return end
    local now = os.clock()
    local c = context()
    local ready, reason = missionReady(c)
    if not ready then
        if active then
            active = false
            lastError = reason
            log(string.format('loop auto-stopped: %s (dropped=%d)', tostring(reason), totalDropped))
        end
        if trackedCount > 0 then tracked = {}; trackedCount = 0 end
        return
    end
    if trackedCount > 0 then assistTracked(c, now) end
    if not active then return end
    if not lastDropAt then lastDropAt = now end
    local batches = 0
    while active and (now - lastDropAt) >= interval and batches < MAX_CATCHUP_BATCHES do
        local existing = worldPickupCount()
        if existing >= MAX_WORLD_PICKUPS then
            active = false
            restoreWanted = false
            lastError = string.format('pickup safety cap reached (%d actors, limit %d)', existing, MAX_WORLD_PICKUPS)
            log(string.format('loop auto-stopped: %d pickup actors in world (limit %d); collect some before restarting',
                existing, MAX_WORLD_PICKUPS))
            break
        end
        batches = batches + 1
        lastDropAt = lastDropAt + interval
        local ok, message = dropOnce(c)
        if not ok then
            lastError = message
            if lastFailLogAt == nil or (now - lastFailLogAt) >= 2 then
                lastFailLogAt = now
                log('drop failed: ' .. tostring(message))
            end
        end
    end
    if (now - lastDropAt) > 1.0 then lastDropAt = now end
end

function M.toggleLoop(automatic)
    local auto = automatic == true
    if active then
        active = false
        if not auto then restoreWanted = false end
        log(string.format('loop OFF total=%d gold=%d souls=%d uranium=%d pulled=%d', totalDropped,
            counts.gold, counts.souls, counts.uranium, assistedPulls))
        return true, string.format('Item drop loop: OFF (%d pickups dropped).', totalDropped)
    end
    local c = context()
    local ready, reason = missionReady(c)
    if not ready then
        return false, reason
    end
    local chosen = selectedItems()
    if #chosen == 0 then
        return false, 'Item drop loop: select Gold, Souls or Uranium first.'
    end
    local existing = worldPickupCount()
    if existing >= MAX_WORLD_PICKUPS then
        log(string.format('loop blocked: %d pickup actors in world (limit %d)', existing, MAX_WORLD_PICKUPS))
        return false, string.format('Too many pickups on the ground (%d). Collect some before starting the loop.',
            existing)
    end
    for _, item in ipairs(chosen) do
        if not resolveClass(item) then
            return false, 'Could not load the ' .. item.label .. ' pickup class.'
        end
    end
    active = true
    restoreWanted = true
    lastDropAt = os.clock() - interval
    firstBatchLogged = false
    log(string.format('loop ON items=%s every=%.2fs amount=%d', selectedNames(), interval, amount))
    return true, string.format('Item drop loop: ON - %s, every %.2f s, %d per drop.', selectedNames(), interval, amount)
end

function M.toggleItem(id)
    local item = itemById[tostring(id or '')]
    if not item then return false, 'Unknown item.' end
    selected[item.id] = not selected[item.id]
    log(string.format('item %s %s', item.id, selected[item.id] and 'ON' or 'OFF'))
    if not selected[item.id] and #selectedItems() == 0 and active then
        active = false
        restoreWanted = false
        log('loop OFF (no items selected)')
        return true, string.format('%s: OFF. Item drop loop stopped (no items selected).', item.label)
    end
    return true, string.format('%s: %s for the item drop loop.', item.label, selected[item.id] and 'ON' or 'OFF')
end

function M.adjust(key, delta)
    local d = tonumber(delta) or 0
    if key == 'interval' then
        local value = interval + d
        value = math.floor(value / INTERVAL_STEP + 0.5) * INTERVAL_STEP
        interval = clamp(math.floor(value * 100 + 0.5) / 100, MIN_INTERVAL, MAX_INTERVAL)
        log(string.format('interval %.2fs', interval))
        return true, string.format('Item drop interval: every %.2f s.', interval)
    elseif key == 'amount' then
        local steps = d >= 0 and math.floor(d + 0.5) or -math.floor(-d + 0.5)
        if steps == 0 and d ~= 0 then steps = d > 0 and 1 or -1 end
        amount = clamp(amount + steps, MIN_AMOUNT, MAX_AMOUNT)
        log(string.format('amount %d per drop', amount))
        return true, string.format('Items per drop: %d.', amount)
    end
    return false, 'Unknown item drop setting.'
end

function M.setAmount(value)
    local n = math.floor((tonumber(value) or DEFAULT_AMOUNT) + 0.5)
    amount = clamp(n, MIN_AMOUNT, MAX_AMOUNT)
    log(string.format('amount %d per drop', amount))
    return true, string.format('Items per drop: %d.', amount)
end

function M.state()
    local c = context()
    local ready, reason = missionReady(c)
    local host = isHostPlayer(c)
    local items = {}
    for _, item in ipairs(ITEMS) do
        items[#items + 1] = { id = item.id, label = item.label, selected = selected[item.id] == true }
    end
    return {
        available = true,
        inMission = ready == true,
        reason = reason or '',
        friendsOnly = true,
        isHost = host == true,
        active = active == true,
        interval = interval,
        amount = amount,
        minInterval = MIN_INTERVAL,
        maxInterval = MAX_INTERVAL,
        minAmount = MIN_AMOUNT,
        maxAmount = MAX_AMOUNT,
        items = items,
        dropped = totalDropped,
        counts = { gold = counts.gold, souls = counts.souls, uranium = counts.uranium },
        failedCalls = failedCalls,
        tracked = trackedCount,
        pulled = assistedPulls,
        lastError = lastError or '',
    }
end

function M.resetAll()
    local wasActive = active
    active = false
    restoreWanted = false
    restoreTryAt = 0
    interval = DEFAULT_INTERVAL
    amount = DEFAULT_AMOUNT
    selected.gold, selected.souls, selected.uranium = true, false, false
    lastDropAt = nil
    tracked = {}
    trackedCount = 0
    if wasActive then log('reset: loop stopped') end
    return true, 'Item drop loop reset.'
end

-- Saved mod settings (SETTINGS -> SAVE MOD SETTINGS). An ON loop is restored
-- automatically when a mission becomes ready (300-pickup safety cap still
-- applies, and a cap stop clears the saved/automatic restart).
local function savedBool(value)
    return value == true or value == 1 or value == '1' or value == 'true' or value == 'on'
end

function M.exportSettings()
    return {
        active = active == true or restoreWanted == true,
        interval = interval,
        amount = amount,
        gold = selected.gold == true,
        souls = selected.souls == true,
        uranium = selected.uranium == true,
    }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false, 'Invalid drop loop settings.' end
    local rawInterval = tonumber(data.interval)
    if rawInterval and rawInterval == rawInterval then
        local value = math.floor(rawInterval / INTERVAL_STEP + 0.5) * INTERVAL_STEP
        interval = clamp(math.floor(value * 100 + 0.5) / 100, MIN_INTERVAL, MAX_INTERVAL)
    end
    local rawAmount = tonumber(data.amount)
    if rawAmount and rawAmount == rawAmount then
        amount = clamp(math.floor(rawAmount + 0.5), MIN_AMOUNT, MAX_AMOUNT)
    end
    if data.gold ~= nil then selected.gold = savedBool(data.gold) end
    if data.souls ~= nil then selected.souls = savedBool(data.souls) end
    if data.uranium ~= nil then selected.uranium = savedBool(data.uranium) end
    if #selectedItems() == 0 then selected.gold = true end
    restoreWanted = savedBool(data.active)
    restoreTryAt = 0
    log(string.format('saved settings restored: items=%s every=%.2fs amount=%d active=%s',
        selectedNames(), interval, amount, tostring(restoreWanted)))
    return true, 'Item drop loop settings restored.'
end

_G.OutlawMenuDropLoop = M

return M
