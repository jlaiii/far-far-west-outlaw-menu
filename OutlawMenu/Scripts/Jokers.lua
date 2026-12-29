-- Outlaw Menu - Joker browser and mission spawner for Far Far West 0.4.0.2.
-- Direct mode uses the owning-client F_AddJokerRuntime_Server RPC. Ground mode
-- drops a pickup in front of the player through F_SpawnJoker_Server. Both
-- native calls are gated to a live mission and wrapped in pcall.
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')
local UEHelpers = require('UEHelpers')

local scriptDir = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/')
scriptDir = scriptDir:match('^(.*)/') or '.'

local J = {}
local catalog = {}
local catalogError

do
    local ok, result = pcall(function()
        local chunk, err = loadfile(scriptDir .. '/JokerData.lua')
        if not chunk then error(err) end
        local data = chunk()
        if type(data) ~= 'table' then error('JokerData did not return a table') end
        local items = {}
        for _, entry in ipairs(data) do
            if type(entry) == 'table' and type(entry.id) == 'string' and entry.id ~= '' then
                items[#items + 1] = {
                    id = entry.id,
                    name = (type(entry.name) == 'string' and entry.name ~= '') and entry.name or entry.id,
                    rarity = entry.rarity,
                    slots = entry.slots or 0,
                }
            end
        end
        table.sort(items, function(a, b)
            local an, bn = a.name:lower(), b.name:lower()
            if an ~= bn then return an < bn end
            return a.id:lower() < b.id:lower()
        end)
        return items
    end)
    if ok and type(result) == 'table' then
        catalog = result
    else
        catalogError = tostring(result)
    end
end

local byId = {}
for _, card in ipairs(catalog) do
    byId[card.id:lower()] = card
end

local currentIndex = 1
local mode = 'direct'
local lastSpawn = -math.huge
local lastScanError

local MISSION_REASON = 'Jokers can only be spawned in a mission.'
local COOLDOWN_SECONDS = 2
local MAX_NEARBY_DROPS = 10
local NEARBY_RADIUS = 2000

local function nameOf(card)
    if not card then return 'Unknown Joker' end
    return tostring(card.name or card.id or 'Unknown Joker')
end

local function clampIndex()
    local count = #catalog
    if count <= 0 then return 0 end
    currentIndex = ((currentIndex - 1) % count) + 1
    return currentIndex
end

local function context()
    local controller = UEHelpers.GetPlayerController()
    local function isLocal(c)
        if not U.valid(c) then return false end
        local ok, result = pcall(function() return c:IsLocalPlayerController() end)
        return ok and result == true
    end
    if not isLocal(controller) then
        controller = nil
        local list = {}
        if type(FindAllOf) == 'function' then list = FindAllOf('PlayerController') or {} end
        for _, candidate in ipairs(list) do
            if isLocal(candidate) then controller = candidate; break end
        end
    end
    return {
        controller = controller,
        playerState = U.field(controller, 'PlayerState'),
        pawn = U.field(controller, 'Pawn'),
        gameInstance = UEHelpers.GetGameInstance(),
    }
end

local function canSpawn(c)
    local controller, pawn, playerState = c.controller, c.pawn, c.playerState
    if not U.valid(controller) or not U.valid(pawn) or not U.valid(playerState) then
        return false, MISSION_REASON
    end
    local okLocal, isLocal = pcall(function() return controller:IsLocalPlayerController() end)
    if not okLocal or isLocal ~= true then return false, MISSION_REASON end
    local location = ''
    local okName, fullName = pcall(function() return pawn:GetFullName() end)
    if okName then location = U.text(fullName) end
    if location:find('/L_Lobby', 1, true) or location:find('/L_Map_TitleScreen', 1, true) then
        return false, MISSION_REASON
    end
    if not U.valid(U.field(c.gameInstance, 'refChallengeManager')) then
        return false, MISSION_REASON
    end
    return true, ''
end

local function findCard(id)
    if type(id) ~= 'string' then return nil end
    local card = byId[id:lower()]
    if card then return card end
    local trimmed = id:match('^%s*(.-)%s*$')
    if trimmed ~= '' then return byId[trimmed:lower()] end
    return nil
end

local function allOf(className)
    if type(FindAllOf) ~= 'function' then return {} end
    local ok, list = pcall(FindAllOf, className)
    if ok and type(list) == 'table' then return list end
    return {}
end

-- Only scan on an explicit spawn request. Native F_HideJokerLocally disables
-- actor collision after a local pickup, so collision-active drops are counted.
local function nearbyDroppedCount(pawn, position)
    local drops = allOf('BP_Pickable_Joker_C')
    if #drops == 0 then return 0 end
    local world = pawn:GetWorld()
    assert(U.valid(world), 'Player world unavailable')
    local worldAddress = world:GetAddress()
    local total = 0
    for _, drop in ipairs(drops) do
        if U.valid(drop) then
            local okName, fullName = pcall(function() return drop:GetFullName() end)
            local nameText = okName and U.text(fullName) or ''
            if not nameText:find('Default__', 1, true)
                and U.field(drop, 'isPlayerDropped') == true then
                local dropWorld = drop:GetWorld()
                if U.valid(dropWorld) and dropWorld:GetAddress() == worldAddress then
                    local active = drop:GetActorEnableCollision()
                    assert(type(active) == 'boolean', 'Pickup state unavailable')
                    if active then
                        local p = drop:K2_GetActorLocation()
                        local dx, dy, dz = p.X - position.X, p.Y - position.Y, p.Z - position.Z
                        if dx * dx + dy * dy + dz * dz <= NEARBY_RADIUS * NEARBY_RADIUS then
                            total = total + 1
                            if total >= MAX_NEARBY_DROPS then return total end
                        end
                    end
                end
            end
        end
    end
    return total
end

local function spawn(card, c, now, spawnMode)
    if not card then return false, 'Unknown Joker.' end
    spawnMode = spawnMode or mode
    if spawnMode ~= 'direct' and spawnMode ~= 'ground' then
        return false, 'Invalid Joker mode.'
    end
    local ready, reason = canSpawn(c)
    if not ready then return false, reason end
    if now - lastSpawn < COOLDOWN_SECONDS then
        return false, 'Please wait 2 seconds before spawning another Joker.'
    end
    local ps, pawn = c.playerState, c.pawn
    if not U.valid(ps) or not U.valid(pawn) then return false, MISSION_REASON end

    if spawnMode == 'direct' then
        -- Despite its name this is an owning-client RPC; use only the local PS.
        if not U.valid(ps) then return false, MISSION_REASON end
        lastSpawn = now
        local ok, err = pcall(function()
            ps:F_AddJokerRuntime_Server(FName(card.id), true, true)
        end)
        if not ok then return false, 'Could not grant Joker: ' .. tostring(err) end
        return true, 'Direct grant requested: "' .. nameOf(card) .. '".'
    end

    if card.rarity == nil then return false, 'This card needs Direct mode.' end
    if type(card.rarity) ~= 'number' or card.rarity ~= card.rarity
        or card.rarity % 1 ~= 0 or card.rarity < 0 or card.rarity > 255 then
        return false, 'This card needs Direct mode.'
    end

    local okPos, position = pcall(function() return pawn:K2_GetActorLocation() end)
    if not okPos or not position then return false, 'Player location is unavailable.' end
    local scanned, pending = pcall(nearbyDroppedCount, pawn, position)
    if not scanned then
        if lastScanError ~= tostring(pending) then
            lastScanError = tostring(pending)
            U.log('Joker pickup scan failed: ' .. lastScanError)
        end
        return false, 'Nearby pickups are unavailable; try again shortly.'
    end
    lastScanError = nil
    if pending >= MAX_NEARBY_DROPS then
        return false, 'There are already 10 nearby dropped Jokers. Pick some up before spawning more.'
    end
    local okForward, forward = pcall(function() return pawn:GetActorForwardVector() end)
    if not okForward or not forward then return false, 'Player facing is not ready.' end
    local length = math.sqrt(forward.X * forward.X + forward.Y * forward.Y)
    if length == 0 then return false, 'Player facing is not ready.' end
    local location = {
        X = position.X + 150 * forward.X / length,
        Y = position.Y + 150 * forward.Y / length,
        Z = position.Z - 30,
    }
    if not U.valid(ps) or not U.valid(pawn) then return false, MISSION_REASON end
    -- Reserve the cooldown before crossing the native boundary: a call that
    -- reports an error may already have started creating the pickup.
    lastSpawn = now
    local ok, err = pcall(function()
        ps:F_SpawnJoker_Server(location, card.rarity, FName(card.id), true)
    end)
    if not ok then return false, 'Could not spawn Joker: ' .. tostring(err) end
    return true, 'Requested spawn: "' .. nameOf(card)
        .. '". Close the menu and pick it up in front of you.'
end

function J.state()
    local ok, result = pcall(function()
        local selectedIndex = clampIndex()
        local selected = catalog[selectedIndex]
        local available, stateReason = true, ''
        if #catalog == 0 then
            available = false
            stateReason = catalogError and ('Joker catalog unavailable: ' .. catalogError)
                or 'Joker catalog is unavailable.'
        else
            local ready, reason = canSpawn(context())
            if not ready then
                available = false
                stateReason = reason
            end
        end
        return {
            available = available,
            reason = stateReason,
            items = catalog,
            index = selectedIndex,
            selected = selected,
            mode = mode,
        }
    end)
    if ok and type(result) == 'table' then return result end
    return {
        available = false,
        reason = 'Jokers are not available right now.',
        items = {},
        index = 0,
        selected = nil,
        mode = mode,
    }
end

function J.step(delta)
    delta = tonumber(delta)
    if not U.integer(delta) then return false, 'Invalid Joker step.' end
    if #catalog == 0 then return false, 'No Jokers are available.' end
    clampIndex()
    currentIndex = ((currentIndex - 1 + delta) % #catalog) + 1
    local card = catalog[currentIndex]
    return true, 'Selected ' .. nameOf(card) .. ' (' .. currentIndex .. '/' .. #catalog .. ').'
end

function J.setIndex(index)
    index = tonumber(index)
    if not U.integer(index) or #catalog == 0 then return false, 'Invalid Joker index.' end
    if index < 1 or index > #catalog then return false, 'Joker index is out of range.' end
    currentIndex = index
    local card = catalog[currentIndex]
    return true, 'Selected ' .. nameOf(card) .. ' (' .. currentIndex .. '/' .. #catalog .. ').'
end

local function switchMode()
    mode = (mode == 'direct') and 'ground' or 'direct'
    if mode == 'ground' then
        return true, 'Spawn mode: GROUND (drop in front for pickup).'
    end
    return true, 'Spawn mode: DIRECT (add directly to the current run).'
end

J.toggleMode = switchMode
J.cycleMode = switchMode

function J.spawnId(id, contextOverride, now)
    local card = findCard(id)
    if not card then return false, 'Unknown Joker.' end
    local c = contextOverride or context()
    now = now or os.time()
    return spawn(card, c, now, mode)
end

function J.spawnSelected(contextOverride, now)
    if #catalog == 0 then return false, 'Joker catalog is unavailable.' end
    clampIndex()
    local card = catalog[currentIndex]
    if not card then return false, 'No Joker is selected.' end
    local c = contextOverride or context()
    now = now or os.time()
    return spawn(card, c, now, mode)
end

return J
