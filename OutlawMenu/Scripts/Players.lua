-- Outlaw Menu - co-op players list and player-targeted actions for Far Far West 0.4.0.2.
--
-- Lists the players in the current session (PlayerState / GameState.PlayerArray) and
-- lets the menu select one and act on them. Actions go through Server RPCs on the
-- LOCAL PlayerState so the session host processes them and every player sees the
-- result (works as host or guest; use online only with friends in their lobby):
--   * BP_PlayerState_C.F_SetActorLocRot_Server(Target, Location, Rotation)
--       moves the selected pawn - bring them to you, launch them up, or move
--       yourself (teleport to player via the Teleport module).
--       LIVE VERIFIED in co-op Canyon/FarWest (2026-12-29): as a guest, moving
--       the host's pawn moved it on both sides; rapid repeated launches crashed
--       the game, so actions are rate-limited (cooldowns) and launch is +280cm.
--   * BP_PlayerState_C.F_HealPlayer_Server(PlayerToHeal, Amount, AddHealingStat, isTeamHealing)
--       heals the selected PlayerState. LIVE VERIFIED as guest (damaged host
--       healed +20/+76; auto-heal restored 130/130).
--   * BP_PlayerState_C.F_RevivePlayer(Ghost) (Server RPC on the local
--       PlayerState) + fallback BP_PlayerGhost_C.F_Revive_Server() -
--       LIVE VERIFIED as guest: downed host revived in ~0.3 s (auto-revive),
--       status down -> alive, revives=1. Do not call F_RevivePlayer on the
--       target's PlayerState (unowned Server RPC -> dropped/warning).
--   * BP_PlayerState_C.F_DamageActor_Server(DamagedActor, BaseDamage, DamageCauser,
--       DamageTypeClass, Element, SourceLocation) - "BONK" prank. LIVE VERIFIED
--       as guest with BP_DamageType_Melee_C (host health dropped as expected).
--   * BP_PlayerState_C.F_SpawnActor_Server(Class, Transform, Owner, 0)
--       spawns Gold/Souls pickups or a prop at the selected player. LIVE VERIFIED
--       (Gold/Souls pickups and a Chair appeared in L_Map_Canyon).
--   * BP_PlayerState_C.F_SpawnJoker_Server(Location, Rarity, Name, true)
--       drops the Joker selected in the JOKERS tab as a pickup near the player.
--       LIVE VERIFIED as guest ("ACID MASTERY" pickup spawned at the host).
--
-- The players are found with FindAllOf('BP_PlayerState_C') (plus PlayerArray as a
-- fallback) and linked to their pawns (BP_Player_C / BP_Player_Lobby_C /
-- BP_PlayerGhost_C via localPlayerState / PlayerState). Names come from
-- PlayerState:GetPlayerName() (returns the real player name; verified 2-3 players).
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local attached = {} -- Teleport / Jokers / World modules (set by main via M.attach)
local selectedKey = nil
local lastJokerAt = -math.huge

-- Cooldowns keep rapid clicking / repeated button presses from flooding the
-- host with Server RPCs (rapid launches of a remote pawn crashed the host game
-- in the 2026-12-29 live test). Times are real seconds (os.clock).
local COOLDOWNS = {
    teleport = 0.5,
    bring = 0.8,
    heal = 0.8,
    revive = 0.6,
    dropGold = 0.8,
    dropSouls = 0.8,
    dropUranium = 0.8,
    gift = 1.5,
    spawnJoker = 2.0,
    spawnProp = 0.8,
    launch = 2.0,
    spin = 0.4,
    damage = 1.0,
    bonk = 1.25,
    bigBonk = 1.25,
    freeze = 1.0,
    clearBuffs = 1.0,
    lowGravity = 1.0,
    speedBoost = 1.0,
    voodoo = 1.5,
    shroom = 1.0,
    boss = 3.0,
    explosion = 1.5,
    attach = 0.8,
    detach = 0.4,
    freezeHold = 0.3,
    reviveAll = 1.0,
    healAll = 1.0,
    bringAll = 1.5,
    freezeAll = 2.0,
    giftAll = 5.0,
    clearBuffsAll = 2.0,
}
local lastUsed = {}

local GIFT_ALL_COUNT = 20
local GIFT_ALL_TYPES = { 'gold', 'souls', 'uranium' }
local GIFT_ALL_BATCH = 8 -- per type per friend per 300 ms tick (~80 pickups/s/friend)
local GIFT_ALL_MAX_WORLD_PICKUPS = 300 -- refuse new gift drops when the ground already holds this many
local FREEZE_HOLD_INTERVAL = 2.4 -- freeze buff lasts 3 s; re-apply just before it expires
local GIFT_ALL_PICKUP_CLASSES = { 'BP_Pickable_Gold_C', 'BP_Pickable_Soul_C', 'BP_Pickable_Fuel_C' }

local function countWorldPickups()
    if type(FindAllOf) ~= 'function' then return 0 end
    local total = 0
    for _, short in ipairs(GIFT_ALL_PICKUP_CLASSES) do
        local ok, list = pcall(FindAllOf, short)
        if ok and type(list) == 'table' then total = total + #list end
    end
    return total
end

-- ATTACH TO PLAYER: stand on the selected friend's head and follow them every
-- frame. The local pawn is put in Flying mode with collision off and gravity /
-- jump neutralized (same approach as Combat Noclip), but its rotation is left
-- alone so the camera / controller look and weapons keep working.
local ATTACH_FLY_MODE = 5
local ATTACH_WALK_MODE = 1
local ATTACH_GAP = 4.0
local ATTACH_RECHECK = 0.30
local attach = {
    active = false,
    targetKey = nil,
    targetName = '',
    targetPawn = nil,
    pawn = nil,
    pawnKey = nil,
    movement = nil,
    capsule = nil,
    saved = {},
    ownHalfHeight = 90.0,
    targetHalfHeight = 90.0,
    lastCheck = 0,
    lastModeFix = 0,
    missingSince = nil,
    moveErrorLogged = false,
}

-- Team toggles / counters.
local team = {
    autoRevive = false,
    autoHeal = false,
    freezeAll = false,      -- persistent FREEZE ALL toggle
    freezeAllLast = nil,
    giftAll = false,        -- persistent GIFT 20 EACH ALL toggle
    giftAllBlockedAt = nil,
    giftAllBlockedLoggedAt = nil,
    freezeHold = {},        -- PlayerState key -> { at = os.clock(), name = ... }
    revives = 0,
    heals = 0,
    reviveLast = {}, -- keyed by PlayerState key
    healLast = {},
    pending = {},    -- key -> { at = os.clock(), name = ..., source = ... }
}
-- Saved-settings restoration queue (SETTINGS -> SAVE MOD SETTINGS).
local pendingTeam = {
    freezeAll = false,
    giftAll = false,
    freezeHoldNames = {},
    nextTryAt = 0,
    holdRetryAt = 0,
}
-- Batched GIFT 20 EACH TO ALL job (20 Gold + 20 Souls + 20 Uranium at each
-- friend; pumped 8 per type per tick so it finishes in three ticks).
local giftAllJob = nil
local function giftAllRemaining()
    if not giftAllJob then return 0 end
    local left = 0
    for _, target in ipairs(giftAllJob.targets) do
        for _, itemId in ipairs(GIFT_ALL_TYPES) do
            left = left + (target.remaining[itemId] or 0)
        end
    end
    return left
end
local AUTO_REVIVE_RETRY = 1.2
local AUTO_HEAL_INTERVAL = 2.0

local PICKUPS = {
    gold = { label = 'Gold', path = '/Game/GPE/Assets/BP_Pickable_Gold.BP_Pickable_Gold_C' },
    souls = { label = 'Souls', path = '/Game/GPE/Assets/BP_Pickable_Soul.BP_Pickable_Soul_C' },
    uranium = { label = 'Uranium', path = '/Game/GPE/Assets/BP_Pickable_Fuel.BP_Pickable_Fuel_C' },
}

-- Player-applicable buffs (all canBeAppliedToPlayer=true in the game's CDOs).
-- F_AddBuff_Server(Actor, Owner, BuffClass) on our own PlayerState asks the
-- buff manager (BP_Manager_Buffs_C) to attach the buff to the target actor.
local BUFFS = {
    frozen = { label = 'Freeze (3s)', path = '/Game/Spells/Buffs/UO_Buff_PlayerFrozen.UO_Buff_PlayerFrozen_C' },
    lowGravity = { label = 'Low Gravity (3.5s)', path = '/Game/Spells/Buffs/UO_Buff_LowGravityField.UO_Buff_LowGravityField_C' },
    speedBoost = { label = 'Speed Boost', path = '/Game/Spells/Buffs/UO_Buff_Speed_VeryFast_Lasting.UO_Buff_Speed_VeryFast_Lasting_C' },
    voodoo = { label = 'Voodoo Curse (10s)', path = '/Game/Spells/Buffs/UO_Buff_Voodoo.UO_Buff_Voodoo_C' },
    shroom = { label = 'Shroom Trip (1s)', path = '/Game/Spells/Buffs/UO_Buff_Shroom.UO_Buff_Shroom_C' },
}
local BUFF_ORDER = { 'frozen', 'lowGravity', 'speedBoost', 'voodoo', 'shroom' }
local EXPLOSION_FX_NAME = 'explosionIce2_BreakFreeze_Large'
local DEFAULT_PROP = { id = 'chair', label = 'Chair', path = '/Game/Meshes/PhysicObjects/BP_PhysicObject_Chair.BP_PhysicObject_Chair_C' }
local PICKUP_RADIUS = 80
local PICKUP_Z_OFFSET = -50
local BRING_DISTANCE = 140
local TELEPORT_OFFSET = 130
local LAUNCH_HEIGHT = 280
local DEFAULT_BONK_DAMAGE = 10
local DAMAGE_TYPE_PATH = '/Game/Gamework/DamageTypes/BP_DamageType_Melee.BP_DamageType_Melee_C'

local function log(message)
    U.log('[Players] ' .. tostring(message))
end

function M.attach(modules)
    if type(modules) == 'table' then
        for name, module in pairs(modules) do
            if module ~= nil then attached[name] = module end
        end
    end
end

--------------------------------------------------------------------------------
-- Low-level helpers
--------------------------------------------------------------------------------

local function fullNameOf(object)
    if not U.valid(object) then return '' end
    local ok, name = pcall(function() return object:GetFullName() end)
    if ok and name ~= nil then return U.text(name) end
    return ''
end

local function keyOf(object)
    return fullNameOf(object)
end

local function locationOf(actor)
    if not U.valid(actor) then return nil end
    local ok, loc = pcall(function() return actor:K2_GetActorLocation() end)
    if not ok then return nil end
    local x, y, z = U.point(loc)
    if x == nil then return nil end
    -- Reject (0, 0, *) origins: they mean the pawn/actor is not placed
    -- (loading, pending kill or a stale reference) and moving/spawning there
    -- would send target players to the map origin (seen in the 04:16 launchAll test).
    if x == 0 and y == 0 then return nil end
    if math.abs(x) > 1000000 or math.abs(y) > 1000000 or math.abs(z) > 1000000 then return nil end
    return { X = x, Y = y, Z = z }
end

local function rotationOf(actor)
    if not U.valid(actor) then return { Pitch = 0, Yaw = 0, Roll = 0 } end
    local ok, rot = pcall(function() return actor:K2_GetActorRotation() end)
    local pitch, yaw, roll = nil, nil, nil
    if ok then pitch, yaw, roll = U.rotation(rot) end
    return { Pitch = tonumber(pitch) or 0, Yaw = tonumber(yaw) or 0, Roll = tonumber(roll) or 0 }
end

local function forwardOf(actor)
    local rot = rotationOf(actor)
    local rad = math.rad(rot.Yaw)
    return math.cos(rad), math.sin(rad), rot
end

local function numberField(object, key)
    local value = U.field(object, key)
    if type(value) == 'number' and value == value then return value end
    return nil
end

local function isLocalController(controller)
    if not U.valid(controller) then return false end
    local ok, result = pcall(function() return controller:IsLocalPlayerController() end)
    return ok and result == true
end

local function controllerNow()
    local ok, controller = pcall(UEHelpers.GetPlayerController)
    if ok and isLocalController(controller) then return controller end
    if type(FindAllOf) == 'function' then
        local okList, list = pcall(FindAllOf, 'PlayerController')
        if okList and type(list) == 'table' then
            for _, candidate in ipairs(list) do
                if isLocalController(candidate) then return candidate end
            end
        end
    end
    local ok2, found = pcall(FindFirstOf, 'BP_PlayerController_C')
    if ok2 and U.valid(found) then return found end
    return nil
end

local function localContext()
    local controller = controllerNow()
    local pawn = U.field(controller, 'Pawn')
    local ps = U.field(controller, 'PlayerState')
    return { controller = controller, pawn = pawn, playerState = ps }
end

local function liveInstances(short)
    local out = {}
    if type(FindAllOf) ~= 'function' then return out end
    local ok, list = pcall(FindAllOf, short)
    if not ok or type(list) ~= 'table' then return out end
    for _, object in ipairs(list) do
        if U.valid(object) then
            local name = fullNameOf(object)
            if name ~= '' and not name:find('Default__', 1, true) then
                out[#out + 1] = object
            end
        end
    end
    return out
end

local function cleanName(value)
    if value == nil then return nil end
    local ok, text = pcall(U.text, value)
    if not ok or type(text) ~= 'string' then return nil end
    text = text:gsub('^%s+', ''):gsub('%s+$', '')
    if text == '' then return nil end
    if text:find('TrivialObject', 1, true) or text:find('Default__', 1, true) then return nil end
    if text:find('BP_PlayerState', 1, true) or text:find('PersistentLevel', 1, true) then return nil end
    if #text > 48 then text = text:sub(1, 48) end
    return text
end

local function playerName(ps, index)
    if U.valid(ps) then
        local ok, value = pcall(function() return ps:GetPlayerName() end)
        if ok then
            local name = cleanName(value)
            if name then return name end
        end
        for _, key in ipairs({ 'PlayerName', 'PlayerNamePrivate', 'playerName', 'userName', 'username' }) do
            local field = U.field(ps, key)
            if field ~= nil then
                local name = cleanName(field)
                if name then return name end
            end
        end
    end
    return 'Player ' .. tostring(index or 1)
end

local function playerStates()
    local seen, out = {}, {}
    local function add(object)
        if not U.valid(object) then return end
        local key = keyOf(object)
        if key == '' or seen[key] then return end
        seen[key] = true
        out[#out + 1] = object
    end
    for _, ps in ipairs(liveInstances('BP_PlayerState_C')) do add(ps) end
    if #out == 0 then
        local gs = liveInstances('BP_GameState_C')[1]
        local array = gs and U.field(gs, 'PlayerArray') or nil
        if array ~= nil then
            pcall(function() U.each(array, add) end)
        end
    end
    return out
end

local function linkedPlayerState(pawn)
    for _, key in ipairs({ 'localPlayerState', 'PlayerState', 'playerState' }) do
        local ps = U.field(pawn, key)
        if U.valid(ps) then return ps end
    end
    local ok, ps = pcall(function() return pawn:GetPlayerState() end)
    if ok and U.valid(ps) then return ps end
    return nil
end

local function isPlayerPawn(pawn)
    if not U.valid(pawn) then return false end
    local name = fullNameOf(pawn)
    if name == '' or name:find('Default__', 1, true) then return false end
    return name:find('BP_Player_C', 1, true) ~= nil
        or name:find('BP_Player_Lobby_C', 1, true) ~= nil
        or name:find('BP_PlayerGhost_C', 1, true) ~= nil
end

-- The pawn the game itself links to this PlayerState (APlayerState.PawnPrivate
-- / GetPawn()). After a death or respawn the level can still contain the old
-- pawn actor at (0, 0, 0) with localPlayerState pointing at the same state, so
-- scanning actors alone could pick the stale one and every position-based
-- action on that friend failed. Use the PlayerState's own pawn first.
local function ownedPawnOf(ps)
    if not U.valid(ps) then return nil end
    local ok, pawn = pcall(function() return ps:GetPawn() end)
    if ok and pawn ~= nil then
        local resolved = U.unwrap(pawn)
        if isPlayerPawn(resolved) then return resolved end
    end
    for _, key in ipairs({ 'PawnPrivate', 'Pawn', 'pawn' }) do
        local value = U.field(ps, key)
        if isPlayerPawn(value) then return value end
    end
    return nil
end

local function pawnRank(pawn, owned)
    local rank = 0
    if locationOf(pawn) ~= nil then rank = rank + 100 end
    local name = fullNameOf(pawn)
    if name:find('BP_PlayerGhost_C', 1, true) then rank = rank + 5 else rank = rank + 20 end
    if owned then rank = rank + 40 end
    return rank
end

local function pawnMap()
    local map, ranks, owned = {}, {}, {}
    local function consider(pawn)
        if not isPlayerPawn(pawn) then return end
        local ps = linkedPlayerState(pawn)
        local key = keyOf(ps)
        if key == '' then return end
        if owned[key] == nil then owned[key] = ownedPawnOf(ps) end
        local isOwned = owned[key] ~= nil and rawequal(pawn, owned[key])
        local rank = pawnRank(pawn, isOwned)
        if map[key] == nil or rank > (ranks[key] or -1) then
            map[key] = pawn
            ranks[key] = rank
        end
    end
    for _, short in ipairs({ 'BP_Player_C', 'BP_Player_Lobby_C', 'BP_PlayerGhost_C' }) do
        for _, pawn in ipairs(liveInstances(short)) do consider(pawn) end
    end
    for _, ps in ipairs(liveInstances('BP_PlayerState_C')) do
        local key = keyOf(ps)
        if key ~= '' then
            if owned[key] == nil then owned[key] = ownedPawnOf(ps) end
            local ownedPawn = owned[key]
            if ownedPawn ~= nil then
                local rank = pawnRank(ownedPawn, true)
                if map[key] == nil or rank > (ranks[key] or -1) then
                    map[key] = ownedPawn
                    ranks[key] = rank
                end
            end
        end
    end
    return map
end

local function pawnStatus(pawn)
    if not U.valid(pawn) then return 'none' end
    local name = fullNameOf(pawn)
    if name:find('BP_PlayerGhost_C', 1, true) then return 'down' end
    if name:find('BP_Player_Lobby_C', 1, true) then return 'lobby' end
    if name:find('BP_Player_C', 1, true) then return 'alive' end
    return 'other'
end

local function resolveSelected(list)
    local byKey = {}
    for _, entry in ipairs(list) do byKey[entry.key] = entry end
    if selectedKey and byKey[selectedKey] then return byKey[selectedKey], byKey end
    local pick
    for _, entry in ipairs(list) do
        if not entry.isLocal then pick = entry; break end
    end
    pick = pick or list[1]
    selectedKey = pick and pick.key or nil
    return pick, byKey
end

local function buildSnapshot()
    local ctx = localContext()
    local localName = keyOf(ctx.playerState)
    local list = playerStates()
    if U.valid(ctx.playerState) then
        local found = false
        for _, ps in ipairs(list) do
            if keyOf(ps) == localName then found = true; break end
        end
        if not found then list[#list + 1] = ctx.playerState end
    end
    local pawns = pawnMap()
    local localLoc = locationOf(ctx.pawn)
    local players = {}
    local index = 0
    for _, ps in ipairs(list) do
        index = index + 1
        local key = keyOf(ps)
        local isLocal = key ~= '' and key == localName
        local pawn = pawns[key]
        local owned = ownedPawnOf(ps)
        if owned ~= nil then
            local ownedRank = pawnRank(owned, true)
            local scanned = pawns[key]
            if scanned == nil or ownedRank >= pawnRank(scanned, false) then pawn = owned end
        end
        if isLocal then
            local pname = fullNameOf(ctx.pawn)
            if pname:find('BP_Player_C', 1, true) or pname:find('BP_Player_Lobby_C', 1, true)
                or pname:find('BP_PlayerGhost_C', 1, true) then
                pawn = ctx.pawn
            end
        end
        local status = pawnStatus(pawn)
        local loc = locationOf(pawn)
        local distance = nil
        if loc and localLoc then
            local dx, dy, dz = loc.X - localLoc.X, loc.Y - localLoc.Y, loc.Z - localLoc.Z
            distance = math.sqrt(dx * dx + dy * dy + dz * dz)
        end
        local shield = U.field(ps, 'AC_PlayerState_Shield')
        local isHostValue = U.field(ps, 'isHost')
        players[#players + 1] = {
            key = key,
            name = playerName(ps, index),
            isLocal = isLocal,
            isHost = (isHostValue == true or isHostValue == 1),
            health = numberField(ps, 'playerHeal'),
            maxHealth = numberField(ps, 'playerMaxHeal'),
            shield = numberField(shield, 'shieldPoints'),
            maxShield = numberField(shield, 'shieldPointsMax'),
            status = status,
            pawn = pawn,
            ps = ps,
            location = loc,
            distance = distance,
            revivable = status == 'down',
            freezeHeld = team.freezeHold[key] ~= nil,
        }
    end
    table.sort(players, function(a, b)
        if a.isLocal ~= b.isLocal then return not a.isLocal end
        local an, bn = a.name:lower(), b.name:lower()
        if an ~= bn then return an < bn end
        return a.key < b.key
    end)
    local selected, byKey = resolveSelected(players)
    local localEntry = byKey[localName]
    return {
        ctx = ctx,
        localKey = localName,
        localEntry = localEntry,
        players = players,
        byKey = byKey,
        selected = selected,
        isHost = localEntry ~= nil and localEntry.isHost or false,
    }
end

local function publicPlayer(entry)
    return {
        key = entry.key,
        name = entry.name,
        isLocal = entry.isLocal,
        isHost = entry.isHost,
        health = entry.health,
        maxHealth = entry.maxHealth,
        shield = entry.shield,
        maxShield = entry.maxShield,
        status = entry.status,
        distance = entry.distance,
        hasPawn = entry.status ~= 'none' and entry.status ~= 'other',
        revivable = entry.revivable,
        freezeHeld = team.freezeHold[entry.key] ~= nil,
    }
end

--------------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------------

local function buildState()
    local snap = buildSnapshot()
    if #snap.players == 0 or not U.valid(snap.ctx.playerState) then
        return {
            available = false,
            reason = 'Enter a game or session first.',
            players = {},
            count = 0,
            others = 0,
            selectedKey = nil,
            selectedName = '',
            isHost = false,
        }
    end
    local outPlayers = {}
    local others = 0
    for _, entry in ipairs(snap.players) do
        outPlayers[#outPlayers + 1] = publicPlayer(entry)
        if not entry.isLocal then others = others + 1 end
    end
    local selected = snap.selected
    return {
        available = true,
        reason = '',
        players = outPlayers,
        count = #outPlayers,
        others = others,
        selectedKey = selected and selected.key or nil,
        selectedName = selected and selected.name or '',
        selected = selected and publicPlayer(selected) or nil,
        localKey = snap.localKey,
        localName = snap.localEntry and snap.localEntry.name or '',
        isHost = snap.isHost == true,
        hasOtherPlayers = others > 0,
        inMission = snap.localEntry ~= nil
            and (snap.localEntry.status == 'alive' or snap.localEntry.status == 'down'),
        autoRevive = team.autoRevive == true,
        autoHeal = team.autoHeal == true,
        freezeAll = team.freezeAll == true,
        giftAll = team.giftAll == true,
        giftCount = GIFT_ALL_COUNT,
        revives = team.revives,
        heals = team.heals,
        giftAllRemaining = giftAllRemaining(),
        attachActive = attach.active == true,
        attachTargetKey = attach.targetKey,
        attachTargetName = attach.targetName or '',
        pending = (function()
            local count = 0
            for _ in pairs(team.pending) do count = count + 1 end
            return count
        end)(),
    }
end

-- buildState() runs several FindAllOf scans over player classes; the menu
-- rebuilds twice a second and diagnostics polls it too. Cache briefly;
-- every menu action invalidates it (handleAction in main.lua).
local stateCache = { value = nil, at = -100, ttl = 1.25 }

function M.invalidateState()
    stateCache.value = nil
    stateCache.at = -100
end

function M.state(force)
    local now = os.clock()
    if not force and stateCache.value ~= nil then
        local age = now - stateCache.at
        if age >= 0 and age < stateCache.ttl then return stateCache.value end
    end
    local ok, result = pcall(buildState)
    local state
    if ok and type(result) == 'table' then
        state = result
    else
        log('state failed: ' .. tostring(result))
        state = {
            available = false,
            reason = 'Players are not available right now.',
            players = {},
            count = 0,
            others = 0,
            selectedKey = nil,
            selectedName = '',
            isHost = false,
            hasOtherPlayers = false,
            inMission = false,
            autoRevive = team.autoRevive == true,
            autoHeal = team.autoHeal == true,
            freezeAll = team.freezeAll == true,
            giftAll = team.giftAll == true,
            giftCount = GIFT_ALL_COUNT,
            revives = team.revives,
            heals = team.heals,
            giftAllRemaining = giftAllRemaining(),
            attachActive = attach.active == true,
            attachTargetKey = attach.targetKey,
            attachTargetName = attach.targetName or '',
        }
    end
    stateCache.value = state
    stateCache.at = now
    return state
end

function M.invalidateState()
    stateCache.value = nil
    stateCache.at = -100
end

function M.select(key)
    key = key == nil and '' or tostring(key)
    if key == '' then return false, 'Select a player first.' end
    local snap = buildSnapshot()
    local entry = snap.byKey[key]
    if not entry then return false, 'That player is no longer in the session.' end
    selectedKey = entry.key
    log('selected ' .. entry.name .. ' (' .. entry.key .. ')')
    return true, 'Selected ' .. entry.name .. '.'
end

--------------------------------------------------------------------------------
-- RPC / spawn helpers
--------------------------------------------------------------------------------

local function classFor(path)
    if type(StaticFindObject) ~= 'function' then return nil end
    local ok, object = pcall(StaticFindObject, path)
    if ok and U.usable(object) then return object end
    if type(LoadAsset) == 'function' then
        pcall(LoadAsset, path)
        ok, object = pcall(StaticFindObject, path)
        if ok and U.usable(object) then return object end
    end
    return nil
end

local function makeTransform(x, y, z, yaw)
    return {
        Translation = { X = x, Y = y, Z = z },
        Rotation = { Pitch = 0, Yaw = yaw or 0, Roll = 0 },
        Scale3D = { X = 1, Y = 1, Z = 1 },
    }
end

local function moveActor(ps, targetPawn, point, rot, label)
    if not U.valid(ps) or not U.valid(targetPawn) then
        return false, 'Player state is not available.'
    end
    local fn = U.field(ps, 'F_SetActorLocRot_Server')
    if not fn then return false, 'The game movement RPC is not available.' end
    local ok, err = pcall(fn, ps, targetPawn, point, rot)
    if not ok then
        log('move ' .. tostring(label) .. ' failed: ' .. tostring(err))
        return false, 'Movement request failed: ' .. tostring(err)
    end
    log(string.format('move %s via F_SetActorLocRot_Server at (%.1f,%.1f,%.1f)',
        tostring(label), point.X, point.Y, point.Z))
    return true, nil
end

local function spawnPickup(localPS, localPawn, classPath, x, y, z, yaw)
    local class = classFor(classPath)
    if not class then return false, 'Pickup class unavailable.' end
    local fn = U.field(localPS, 'F_SpawnActor_Server')
    if not fn then return false, 'The game spawner is not available.' end
    local ok, err = pcall(fn, localPS, class, makeTransform(x, y, z, yaw or 0), localPawn, 0)
    if not ok then return false, tostring(err) end
    return true, nil
end

-- Spread the 500 pickups of each type around the friend using a golden-angle
-- spiral (radius 80-170 cm) so they do not all stack on the same spot.
local function giftPickupTransform(loc, itemId, index)
    local typeOffset = itemId == 'souls' and 2.0943951 or (itemId == 'uranium' and 4.1887902 or 0)
    local angle = index * 2.399963229728653 + typeOffset
    local radius = PICKUP_RADIUS + (index % 6) * 18
    return loc.X + math.cos(angle) * radius, loc.Y + math.sin(angle) * radius,
        loc.Z + PICKUP_Z_OFFSET, math.deg(angle)
end

local function capsuleHalfHeight(pawn)
    if not U.valid(pawn) then return 90.0 end
    local capsule = U.field(pawn, 'CapsuleComponent')
    if not U.valid(capsule) then
        local movement = U.field(pawn, 'CharacterMovement')
        capsule = movement and U.field(movement, 'CapsuleComponent')
    end
    if U.valid(capsule) then
        local ok, value = pcall(function() return capsule:GetScaledCapsuleHalfHeight() end)
        if ok and tonumber(value) and tonumber(value) > 0 then return tonumber(value) end
    end
    return 90.0
end

local function restoreAttachMovement()
    local pawn, movement, capsule = attach.pawn, attach.movement, attach.capsule
    local saved = attach.saved or {}
    local errors = {}
    if U.valid(pawn) then
        if U.valid(capsule) then
            local ok, err = pcall(function() capsule:SetCollisionEnabled(tonumber(saved.capsuleCollision) or 3) end)
            if not ok then errors[#errors + 1] = 'capsule collision: ' .. tostring(err) end
        end
        local actorCollision = saved.actorCollision
        if actorCollision == nil then actorCollision = true end
        local okA, errA = pcall(function() pawn:SetActorEnableCollision(actorCollision) end)
        if not okA then errors[#errors + 1] = 'actor collision: ' .. tostring(errA) end
        if U.valid(movement) then
            if saved.jumpZVelocity ~= nil then
                pcall(function() movement.JumpZVelocity = saved.jumpZVelocity end)
            end
            if saved.gravityScale ~= nil then
                pcall(function() movement.GravityScale = saved.gravityScale end)
            end
            if saved.jumpMaxCount ~= nil then
                pcall(function() pawn.JumpMaxCount = saved.jumpMaxCount end)
            end
            pcall(function() pawn.bPressedJump = false end)
            pcall(function() pawn.JumpCurrentCount = 0 end)
            local mode = tonumber(saved.movementMode) or ATTACH_WALK_MODE
            if mode == ATTACH_FLY_MODE then mode = ATTACH_WALK_MODE end
            local okM, errM = pcall(function() movement:SetMovementMode(mode, 0) end)
            if not okM then
                errors[#errors + 1] = 'movement mode: ' .. tostring(errM)
                pcall(function() movement:SetMovementMode(ATTACH_WALK_MODE, 0) end)
            end
            pcall(function() movement:StopMovementImmediately() end)
            if saved.maxFlySpeed ~= nil then
                pcall(function() movement.MaxFlySpeed = saved.maxFlySpeed end)
            end
            if saved.braking ~= nil then
                pcall(function() movement.BrakingDecelerationFlying = saved.braking end)
            end
        end
    end
    if #errors > 0 then log('attach restore warnings: ' .. table.concat(errors, '; ')) end
end

local function clearAttachState()
    attach.active = false
    attach.targetKey = nil
    attach.targetName = ''
    attach.targetPawn = nil
    attach.pawn = nil
    attach.pawnKey = nil
    attach.movement = nil
    attach.capsule = nil
    attach.saved = {}
    attach.ownHalfHeight = 90.0
    attach.targetHalfHeight = 90.0
    attach.lastCheck = 0
    attach.lastModeFix = 0
    attach.missingSince = nil
    attach.moveErrorLogged = false
end

local function detachAttach(reason)
    if not attach.active then return true, 'Not attached to a player.' end
    local name = attach.targetName or 'player'
    restoreAttachMovement()
    clearAttachState()
    log(string.format('attach detach from %s (%s)', name, tostring(reason or 'manual')))
    return true, 'Detached from ' .. name .. '.'
end

local function performAttachTick()
    if not attach.active then return end
    local now = os.clock()
    local localCtx = localContext()
    local pawn = localCtx.pawn
    if not U.valid(pawn) or (attach.pawnKey and fullNameOf(pawn) ~= attach.pawnKey) then
        log('attach ended: local pawn is no longer available')
        clearAttachState()
        return
    end
    attach.pawn = pawn
    local target = attach.targetPawn
    if not U.valid(target) or now - (attach.lastCheck or 0) >= ATTACH_RECHECK then
        attach.lastCheck = now
        local snap = buildSnapshot()
        local entry = snap.byKey[attach.targetKey]
        if entry and not entry.isLocal and U.valid(entry.pawn)
            and (entry.status == 'alive' or entry.status == 'lobby') and entry.location then
            target = entry.pawn
            attach.targetPawn = target
            attach.targetName = entry.name
            attach.targetHalfHeight = capsuleHalfHeight(target)
            attach.missingSince = nil
        else
            if not attach.missingSince then attach.missingSince = now end
            if now - attach.missingSince > 1.0 then
                local name = attach.targetName or 'player'
                restoreAttachMovement()
                clearAttachState()
                log(string.format('attach auto-detach: %s is no longer available', name))
            end
            return
        end
    end
    local loc = locationOf(target)
    if not loc then return end
    local movement = attach.movement
    if now - (attach.lastModeFix or 0) >= 0.25 and U.valid(movement) then
        attach.lastModeFix = now
        local mode = tonumber(U.field(movement, 'MovementMode'))
        if mode ~= ATTACH_FLY_MODE then
            pcall(function() movement:SetMovementMode(ATTACH_FLY_MODE, 0) end)
        end
        pcall(function() movement:StopMovementImmediately() end)
    end
    local point = {
        X = loc.X,
        Y = loc.Y,
        Z = loc.Z + attach.targetHalfHeight + attach.ownHalfHeight + ATTACH_GAP,
    }
    local ok, err = pcall(function() pawn:K2_SetActorLocation(point, false, {}, true) end)
    if not ok and not attach.moveErrorLogged then
        attach.moveErrorLogged = true
        log('attach move failed: ' .. tostring(err))
    end
end

local function actionAttach(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    if entry.status ~= 'alive' and entry.status ~= 'lobby' then
        return false, entry.name .. ' cannot be attached to right now.'
    end
    if not entry.location then return false, 'Could not read ' .. entry.name .. "'s position." end
    local noclip = attached.Noclip
    if noclip and type(noclip.isCombatActive) == 'function' and noclip.isCombatActive() then
        if type(noclip.disableCombat) == 'function' then pcall(noclip.disableCombat) end
    end
    if noclip and type(noclip.isActive) == 'function' and noclip.isActive() then
        return false, 'Turn Noclip (free camera) off before attaching.'
    end
    if attach.active then
        attach.targetKey = entry.key
        attach.targetName = entry.name
        attach.targetPawn = entry.pawn
        attach.targetHalfHeight = capsuleHalfHeight(entry.pawn)
        attach.missingSince = nil
        attach.lastCheck = os.clock()
        log(string.format('attach switched to %s', entry.name))
        return true, 'Attached to ' .. entry.name .. "'s head."
    end
    local pawn = snap.ctx.pawn
    local movement = U.field(pawn, 'CharacterMovement')
    local capsule = U.field(pawn, 'CapsuleComponent')
        or (movement and U.field(movement, 'CapsuleComponent'))
    if not U.valid(movement) or not U.valid(capsule) then
        return false, 'Player movement or collision is not available.'
    end
    local saved = {}
    local okActorCol, actorCol = pcall(function() return pawn:GetActorEnableCollision() == true end)
    saved.actorCollision = okActorCol and actorCol or true
    local okCapsuleCol, capsuleCol = pcall(function() return tonumber(capsule:GetCollisionEnabled()) end)
    saved.capsuleCollision = (okCapsuleCol and capsuleCol) or 3
    saved.maxFlySpeed = tonumber(U.field(movement, 'MaxFlySpeed')) or 600.0
    saved.braking = tonumber(U.field(movement, 'BrakingDecelerationFlying'))
    if saved.braking == nil then saved.braking = 0.0 end
    saved.movementMode = tonumber(U.field(movement, 'MovementMode')) or ATTACH_WALK_MODE
    saved.jumpZVelocity = tonumber(U.field(movement, 'JumpZVelocity'))
    saved.gravityScale = tonumber(U.field(movement, 'GravityScale'))
    saved.jumpMaxCount = tonumber(U.field(pawn, 'JumpMaxCount'))
    attach.pawn = pawn
    attach.pawnKey = fullNameOf(pawn)
    attach.movement = movement
    attach.capsule = capsule
    attach.saved = saved
    attach.ownHalfHeight = capsuleHalfHeight(pawn)
    attach.targetKey = entry.key
    attach.targetName = entry.name
    attach.targetPawn = entry.pawn
    attach.targetHalfHeight = capsuleHalfHeight(entry.pawn)
    attach.lastCheck = os.clock()
    attach.lastModeFix = 0
    attach.missingSince = nil
    attach.moveErrorLogged = false

    pcall(function() movement:StopMovementImmediately() end)
    pcall(function() movement.MaxFlySpeed = 0.0 end)
    pcall(function() movement.BrakingDecelerationFlying = 0.0 end)
    pcall(function() movement.JumpZVelocity = 0.0 end)
    pcall(function() movement.GravityScale = 0.0 end)
    pcall(function() pawn.JumpMaxCount = 0 end)
    pcall(function() pawn.bPressedJump = false end)
    pcall(function() capsule:SetCollisionEnabled(0) end)
    pcall(function() pawn:SetActorEnableCollision(false) end)
    local okMode, errMode = pcall(function() movement:SetMovementMode(ATTACH_FLY_MODE, 0) end)
    local modeNow = tonumber(U.field(movement, 'MovementMode'))
    if not okMode or modeNow ~= ATTACH_FLY_MODE then
        log('attach enable failed: mode=' .. tostring(modeNow) .. ' err=' .. tostring(errMode))
        restoreAttachMovement()
        clearAttachState()
        return false, 'Could not attach to ' .. entry.name .. ' on this pawn.'
    end
    attach.active = true
    local loc = entry.location
    local point = {
        X = loc.X,
        Y = loc.Y,
        Z = loc.Z + attach.targetHalfHeight + attach.ownHalfHeight + ATTACH_GAP,
    }
    pcall(function() pawn:K2_SetActorLocation(point, false, {}, true) end)
    log(string.format('attach ON target=%s pawn=%s mode=%s headOffset=%.1f',
        attach.targetKey, attach.pawnKey, tostring(modeNow), attach.targetHalfHeight + attach.ownHalfHeight + ATTACH_GAP))
    return true, 'Attached to ' .. entry.name .. "'s head. Close the menu to look around and shoot; click DETACH to stop."
end

local function actionDetach()
    return detachAttach('manual')
end

--------------------------------------------------------------------------------
-- Actions
--------------------------------------------------------------------------------

local function resolveTarget(key)
    local snap = buildSnapshot()
    if #snap.players == 0 or not U.valid(snap.ctx.playerState) then
        return nil, nil, 'Enter a game or session first.'
    end
    local lookup = key ~= nil and tostring(key) or ''
    if lookup == '' then lookup = selectedKey or '' end
    local entry = snap.byKey[lookup]
    if not entry and lookup == '' then entry = snap.selected end
    if not entry then return snap, nil, 'Select a player first.' end
    return snap, entry, nil
end

local function actionTeleport(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local loc = entry.location
    if not loc then return false, 'Could not read ' .. entry.name .. "'s position." end
    local rot = rotationOf(entry.pawn)
    local rad = math.rad(rot.Yaw)
    local point = {
        X = loc.X - math.cos(rad) * TELEPORT_OFFSET,
        Y = loc.Y - math.sin(rad) * TELEPORT_OFFSET,
        Z = loc.Z + 5,
    }
    local tele = attached.Teleport
    if tele and type(tele.teleportToPoint) == 'function' then
        local ok, moved, message = pcall(tele.teleportToPoint, point, 'player ' .. entry.name)
        if ok and moved then
            log('teleport to ' .. entry.name .. ' ok')
            return true, message or ('Teleported to ' .. entry.name .. '.')
        end
        log('teleport via Teleport module failed: ' .. tostring(message))
    end
    -- Fallback: server-authoritative self move through the local PlayerState.
    local pointRot = { Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = rot.Roll }
    local moved, err = moveActor(snap.ctx.playerState, snap.ctx.pawn, point, pointRot, 'self->' .. entry.name)
    if moved then return true, 'Teleported to ' .. entry.name .. '.' end
    return false, err or 'Could not teleport.'
end

local function actionBring(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local localPawn = snap.ctx.pawn
    local loc = locationOf(localPawn)
    if not loc then return false, 'Your position is not ready.' end
    local fx, fy, rot = forwardOf(localPawn)
    local point = {
        X = loc.X + fx * BRING_DISTANCE,
        Y = loc.Y + fy * BRING_DISTANCE,
        Z = loc.Z + 10,
    }
    local faceRot = { Pitch = 0, Yaw = rot.Yaw + 180, Roll = 0 }
    local ok, err = moveActor(snap.ctx.playerState, entry.pawn, point, faceRot, 'bring ' .. entry.name)
    if not ok then return false, err end
    return true, 'Asked the game to bring ' .. entry.name .. ' to you.'
end

local function attemptRevive(snap, entry, source)
    if entry.status ~= 'down' or not U.valid(entry.pawn) then
        return false, entry.name .. ' is not down.'
    end
    local ghost = entry.pawn
    local localPS = snap.ctx.playerState
    local tried = {}
    local function try(label, object, fnName, ...)
        local fn = U.field(object, fnName)
        if not fn then
            tried[#tried + 1] = label .. ':missing'
            return false
        end
        local ok, err = pcall(fn, object, ...)
        if ok then
            tried[#tried + 1] = label .. ':ok'
        else
            tried[#tried + 1] = label .. ':err=' .. tostring(err)
        end
        return ok
    end
    -- 1) Own PlayerState F_RevivePlayer(Ghost) - Server RPC on our own PS;
    --    live-verified as a guest (host processed it and revived the downed player).
    try('ps', localPS, 'F_RevivePlayer', ghost)
    -- 2) Fallback: ghost F_Revive_Server() (works when local is host/server).
    --    Never call F_RevivePlayer on the target's PS: it is an unowned Server
    --    RPC and gets dropped with a warning.
    try('ghost', ghost, 'F_Revive_Server')
    team.pending[entry.key] = { at = os.clock(), name = entry.name, source = tostring(source or 'manual') }
    log(string.format('revive attempt %s (%s) via %s', entry.name, tostring(source), table.concat(tried, ',')))
    return true, 'Revive requested for ' .. entry.name .. '.'
end

local function actionRevive(snap, entry)
    if entry.status ~= 'down' then return false, entry.name .. ' is not down.' end
    if not U.valid(entry.pawn) then return false, entry.name .. "'s ghost is not available yet." end
    return attemptRevive(snap, entry, 'manual')
end

local function actionDamage(snap, entry, amount)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local fn = U.field(snap.ctx.playerState, 'F_DamageActor_Server')
    if not fn then return false, 'The game damage RPC is not available.' end
    local damageClass = classFor(DAMAGE_TYPE_PATH)
    if not damageClass then return false, 'Damage type class unavailable.' end
    local localLoc = locationOf(snap.ctx.pawn) or { X = 0, Y = 0, Z = 0 }
    local sourceLocation = { X = localLoc.X, Y = localLoc.Y, Z = localLoc.Z }
    local damage = tonumber(amount) or DEFAULT_BONK_DAMAGE
    local ok, err = pcall(fn, snap.ctx.playerState, entry.pawn, damage, snap.ctx.pawn, damageClass, 0,
        sourceLocation)
    if not ok then
        log('bonk ' .. entry.name .. ' failed: ' .. tostring(err))
        return false, 'Damage request failed: ' .. tostring(err)
    end
    log(string.format('bonk %s -%d hp via F_DamageActor_Server', entry.name, damage))
    return true, string.format('BONK! Sent %d damage to %s.', damage, entry.name)
end

local function addBuffTo(snap, entry, buffId, quiet)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local buff = BUFFS[buffId]
    if not buff then return false, 'Unknown buff.' end
    local buffClass = classFor(buff.path)
    if not buffClass then return false, 'Buff class unavailable.' end
    local fn = U.field(snap.ctx.playerState, 'F_AddBuff_Server')
    if not fn then return false, 'The game buff RPC is not available.' end
    local localPS, localPawn = snap.ctx.playerState, snap.ctx.pawn
    local tried = {}
    local function attempt(label, owner)
        local ok, err = pcall(fn, localPS, entry.pawn, owner, buffClass)
        tried[#tried + 1] = label .. (ok and ':ok' or (':err=' .. tostring(err)))
        return ok
    end
    -- Owner is the caster reference; try local pawn, then local PlayerState, then nil.
    local ok = attempt('pawn', localPawn)
    if not ok then ok = attempt('ps', localPS) end
    if not ok then ok = attempt('nil', nil) end
    if not ok then
        log('buff ' .. tostring(buffId) .. ' on ' .. entry.name .. ' failed: ' .. table.concat(tried, ','))
        return false, 'Could not apply ' .. buff.label .. ' (' .. table.concat(tried, ',') .. ').'
    end
    if not quiet then
        log(string.format('buff %s applied to %s via F_AddBuff_Server (%s)', tostring(buffId), entry.name,
            table.concat(tried, ',')))
    end
    return true, buff.label .. ' applied to ' .. entry.name .. '.'
end

local function removeBuffFrom(snap, entry, buffId)
    if entry.isLocal then return false end
    if not U.valid(entry.pawn) then return false end
    local buff = BUFFS[buffId]
    if not buff then return false end
    local buffClass = classFor(buff.path)
    local fn = U.field(snap.ctx.playerState, 'F_RemoveBuff_Server')
    if not buffClass or not fn then return false end
    local ok, err = pcall(fn, snap.ctx.playerState, entry.pawn, buffClass)
    if not ok then
        log(string.format('remove buff %s from %s failed: %s', tostring(buffId), entry.name, tostring(err)))
        return false
    end
    return true
end

local function removeAllBuffs(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local fn = U.field(snap.ctx.playerState, 'F_RemoveBuff_Server')
    if not fn then return false, 'The game buff-removal RPC is not available.' end
    local removed = 0
    local errors = {}
    for _, buffId in ipairs(BUFF_ORDER) do
        local buff = BUFFS[buffId]
        local buffClass = classFor(buff.path)
        if buffClass then
            local ok, err = pcall(fn, snap.ctx.playerState, entry.pawn, buffClass)
            if ok then removed = removed + 1 else errors[#errors + 1] = buffId .. ':' .. tostring(err) end
        end
    end
    log(string.format('clear buffs %s removed=%d errors=%s', entry.name, removed,
        #errors > 0 and table.concat(errors, ',') or 'none'))
    if removed == 0 then return false, 'Could not clear buffs: ' .. table.concat(errors, ',') end
    return true, 'Cleared player buffs from ' .. entry.name .. '.'
end

local function actionBuff(buffId)
    return function(snap, entry)
        return addBuffTo(snap, entry, buffId)
    end
end

local function actionClearBuffs(snap, entry)
    return removeAllBuffs(snap, entry)
end

local function actionSpin(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local fn = U.field(snap.ctx.playerState, 'F_SetActorRot_Server')
    if not fn then return false, 'The game rotation RPC is not available.' end
    local rot = rotationOf(entry.pawn)
    rot.Yaw = (tonumber(rot.Yaw) or 0) + 180
    local ok, err = pcall(fn, snap.ctx.playerState, entry.pawn, rot)
    if not ok then
        log('spin ' .. entry.name .. ' failed: ' .. tostring(err))
        return false, 'Spin failed: ' .. tostring(err)
    end
    log('spin ' .. entry.name .. ' yaw=' .. string.format('%.0f', rot.Yaw))
    return true, 'Spun ' .. entry.name .. ' around.'
end

local function actionGiftPack(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local loc = entry.location
    if not loc then return false, 'Could not read ' .. entry.name .. "'s position." end
    local localPS, localPawn = snap.ctx.playerState, snap.ctx.pawn
    local counts = { gold = 2, souls = 2, uranium = 2 }
    local spawned = { gold = 0, souls = 0, uranium = 0 }
    for _, itemId in ipairs({ 'gold', 'souls', 'uranium' }) do
        local item = PICKUPS[itemId]
        local offset = itemId == 'souls' and 40 or (itemId == 'uranium' and 80 or 0)
        for index = 1, counts[itemId] do
            local angle = math.rad((index - 1) * (360 / counts[itemId]) + offset)
            local x = loc.X + math.cos(angle) * PICKUP_RADIUS
            local y = loc.Y + math.sin(angle) * PICKUP_RADIUS
            local ok = spawnPickup(localPS, localPawn, item.path, x, y, loc.Z + PICKUP_Z_OFFSET,
                math.deg(angle))
            if ok then spawned[itemId] = spawned[itemId] + 1 end
        end
    end
    local jokerText = ''
    local inMission = snap.localEntry ~= nil
        and (snap.localEntry.status == 'alive' or snap.localEntry.status == 'down')
    local jokers = attached.Jokers
    local card = nil
    if inMission and jokers and type(jokers.state) == 'function' then
        local okState, jstate = pcall(jokers.state)
        card = okState and type(jstate) == 'table' and jstate.selected or nil
    end
    if type(card) == 'table' and type(card.id) == 'string' and type(card.rarity) == 'number' then
        local now = os.clock()
        if now - lastJokerAt >= 2 then
            local fn = U.field(localPS, 'F_SpawnJoker_Server')
            if fn then
                local fx, fy = forwardOf(entry.pawn)
                local position = { X = loc.X + fx * 130, Y = loc.Y + fy * 130, Z = loc.Z - 30 }
                local ok = pcall(fn, localPS, position, card.rarity, FName(card.id), true)
                if ok then
                    lastJokerAt = now
                    jokerText = ', Joker "' .. tostring(card.name or card.id) .. '"'
                end
            end
        end
    end
    local total = spawned.gold + spawned.souls + spawned.uranium
    if total == 0 then return false, 'Could not drop pickups at ' .. entry.name .. '.' end
    log(string.format('gift pack at %s: gold=%d souls=%d uranium=%d%s', entry.name, spawned.gold,
        spawned.souls, spawned.uranium, jokerText))
    return true, string.format('Gift pack dropped at %s (Gold %d, Souls %d, Uranium %d%s).', entry.name,
        spawned.gold, spawned.souls, spawned.uranium, jokerText)
end

local function inMissionFor(snap)
    return snap.localEntry ~= nil
        and (snap.localEntry.status == 'alive' or snap.localEntry.status == 'down')
end

local function actionBoss(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    if not inMissionFor(snap) then return false, 'Boss can only be spawned in a mission.' end
    local spawners = liveInstances('BP_BossSpawner_C')
    local spawner = spawners[1]
    if not spawner then return false, 'No boss spawner in this mission.' end
    local loc = entry.location
    if not loc then return false, 'Could not read ' .. entry.name .. "'s position." end
    local localPS, localPawn = snap.ctx.playerState, snap.ctx.pawn
    local tried = {}
    local moved = false
    local fnLoc = U.field(localPS, 'F_Activate_Location_Server')
    if fnLoc then
        local ok, err = pcall(fnLoc, localPS, spawner, loc, localPawn, 0, nil)
        tried[#tried + 1] = 'location' .. (ok and ':ok' or (':err=' .. tostring(err)))
        moved = moved or ok
    else
        tried[#tried + 1] = 'location:missing'
    end
    if not moved then
        local fnAct = U.field(localPS, 'F_Activate_Server')
        if fnAct then
            local ok, err = pcall(fnAct, localPS, spawner, 0, 0.0, localPawn)
            tried[#tried + 1] = 'activate' .. (ok and ':ok' or (':err=' .. tostring(err)))
            moved = moved or ok
        else
            tried[#tried + 1] = 'activate:missing'
        end
    end
    if not moved then
        log('boss on ' .. entry.name .. ' failed: ' .. table.concat(tried, ','))
        return false, 'Could not activate the boss spawner (' .. table.concat(tried, ',') .. ').'
    end
    log(string.format('boss spawner activated on %s via %s', entry.name, table.concat(tried, ',')))
    return true, 'Boss spawn requested on ' .. entry.name .. '!'
end

local function actionExplosion(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local loc = entry.location
    if not loc then return false, 'Could not read ' .. entry.name .. "'s position." end
    local fn = U.field(snap.ctx.playerState, 'F_Explosion_Server')
    if not fn then return false, 'The game explosion RPC is not available.' end
    local ok, err = pcall(fn, snap.ctx.playerState, FName(EXPLOSION_FX_NAME), loc, snap.ctx.pawn)
    if not ok then
        log('explosion at ' .. entry.name .. ' failed: ' .. tostring(err))
        return false, 'Explosion failed: ' .. tostring(err)
    end
    log('explosion FX ' .. EXPLOSION_FX_NAME .. ' at ' .. entry.name)
    return true, 'Explosion FX at ' .. entry.name .. '.'
end

local function actionDrop(snap, entry, itemId)
    local item = PICKUPS[itemId]
    if not item then return false, 'Unknown pickup.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local loc = entry.location
    if not loc then return false, 'Could not read ' .. entry.name .. "'s position." end
    local localPS = snap.ctx.playerState
    local localPawn = snap.ctx.pawn
    local spawned = 0
    local lastErr = nil
    for index = 1, 3 do
        local angle = math.rad((index - 1) * 120)
        local x = loc.X + math.cos(angle) * PICKUP_RADIUS
        local y = loc.Y + math.sin(angle) * PICKUP_RADIUS
        local ok, err = spawnPickup(localPS, localPawn, item.path, x, y, loc.Z + PICKUP_Z_OFFSET,
            math.deg(angle))
        if ok then spawned = spawned + 1 else lastErr = err end
    end
    if spawned == 0 then
        log('drop ' .. item.label .. ' failed: ' .. tostring(lastErr))
        return false, 'Could not drop ' .. item.label .. ': ' .. tostring(lastErr)
    end
    log(string.format('dropped %d %s at %s', spawned, item.label, entry.name))
    return true, string.format('Dropped %d %s pickups at %s.', spawned, item.label, entry.name)
end

local function actionJoker(snap, entry)
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local localPawnName = fullNameOf(snap.ctx.pawn)
    if localPawnName:find('BP_Player_Lobby_C', 1, true) or not localPawnName:find('BP_Player_C', 1, true) then
        return false, 'Jokers can only be spawned in a mission.'
    end
    local jokers = attached.Jokers
    if not jokers or type(jokers.state) ~= 'function' then
        return false, 'Jokers module unavailable.'
    end
    local okState, jstate = pcall(jokers.state)
    local card = okState and type(jstate) == 'table' and jstate.selected or nil
    if type(card) ~= 'table' or type(card.id) ~= 'string' then
        return false, 'No Joker is selected on the JOKERS tab.'
    end
    if type(card.rarity) ~= 'number' then
        return false, 'The selected Joker needs Direct mode, not a ground pickup.'
    end
    local now = os.clock()
    if now - lastJokerAt < 2 then
        return false, 'Please wait 2 seconds before spawning another Joker.'
    end
    local loc = entry.location
    if not loc then return false, 'Could not read ' .. entry.name .. "'s position." end
    local fx, fy = forwardOf(entry.pawn)
    local position = {
        X = loc.X + fx * 130,
        Y = loc.Y + fy * 130,
        Z = loc.Z - 30,
    }
    local fn = U.field(snap.ctx.playerState, 'F_SpawnJoker_Server')
    if not fn then return false, 'The game Joker spawner is not available.' end
    lastJokerAt = now
    local ok, err = pcall(fn, snap.ctx.playerState, position, card.rarity, FName(card.id), true)
    if not ok then
        log('spawn joker at ' .. entry.name .. ' failed: ' .. tostring(err))
        return false, 'Could not spawn Joker: ' .. tostring(err)
    end
    log('spawned joker ' .. tostring(card.id) .. ' at ' .. entry.name)
    return true, 'Dropped "' .. tostring(card.name or card.id) .. '" at ' .. entry.name .. '.'
end

local function actionProp(snap, entry)
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local prop = DEFAULT_PROP
    local world = attached.World
    if world and type(world.state) == 'function' then
        local okState, wstate = pcall(world.state)
        local selected = okState and type(wstate) == 'table' and type(wstate.props) == 'table'
            and wstate.props.selected or nil
        if type(selected) == 'table' and type(selected.path) == 'string' then
            prop = { id = selected.id, label = tostring(selected.label or selected.id or 'Prop'), path = selected.path }
        end
    end
    local class = classFor(prop.path)
    if not class then return false, 'Prop class unavailable.' end
    local loc = entry.location
    if not loc then return false, 'Could not read ' .. entry.name .. "'s position." end
    local fn = U.field(snap.ctx.playerState, 'F_SpawnActor_Server')
    if not fn then return false, 'The game spawner is not available.' end
    local yaw = rotationOf(entry.pawn).Yaw + 90
    local point = { X = loc.X + 45, Y = loc.Y + 45, Z = loc.Z + 25 }
    local ok, err = pcall(fn, snap.ctx.playerState, class, makeTransform(point.X, point.Y, point.Z, yaw),
        snap.ctx.pawn, 0)
    if not ok then
        log('spawn prop on ' .. entry.name .. ' failed: ' .. tostring(err))
        return false, 'Could not spawn ' .. prop.label .. ': ' .. tostring(err)
    end
    log('spawned ' .. prop.label .. ' on ' .. entry.name)
    return true, 'Spawned ' .. prop.label .. ' on ' .. entry.name .. '.'
end

local function actionLaunch(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    local loc = entry.location
    if not loc then return false, 'Could not read ' .. entry.name .. "'s position." end
    local rot = rotationOf(entry.pawn)
    local point = { X = loc.X, Y = loc.Y, Z = loc.Z + LAUNCH_HEIGHT }
    local ok, err = moveActor(snap.ctx.playerState, entry.pawn, point, rot, 'launch ' .. entry.name)
    if not ok then return false, err end
    return true, 'Launched ' .. entry.name .. ' up!'
end

local function actionFreezeHold(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    local key = entry.key
    if team.freezeHold[key] then
        team.freezeHold[key] = nil
        local removed = false
        if U.valid(entry.pawn) then removed = removeBuffFrom(snap, entry, 'frozen') end
        log(string.format('freezeHold OFF for %s removed=%s', entry.name, tostring(removed)))
        return true, 'Stopped keeping ' .. entry.name .. ' frozen' .. (removed and '.' or ' (buff will expire shortly).')
    end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    if entry.status == 'down' then return false, entry.name .. ' is down.' end
    local ok, msg = addBuffTo(snap, entry, 'frozen')
    team.freezeHold[key] = { at = os.clock(), name = entry.name }
    log(string.format('freezeHold ON for %s applied=%s', entry.name, tostring(ok)))
    if not ok then
        return true, 'Keeping ' .. entry.name .. ' frozen (will retry): ' .. tostring(msg)
    end
    return true, 'Keeping ' .. entry.name .. ' frozen (reapplies every 2.4 s).'
end

local ACTIONS = {
    teleport = actionTeleport,
    bring = actionBring,
    heal = actionHeal,
    revive = actionRevive,
    dropGold = function(snap, entry) return actionDrop(snap, entry, 'gold') end,
    dropSouls = function(snap, entry) return actionDrop(snap, entry, 'souls') end,
    spawnJoker = actionJoker,
    spawnProp = actionProp,
    launch = actionLaunch,
    damage = actionDamage,
    spin = actionSpin,
    bigBonk = function(snap, entry) return actionDamage(snap, entry, 50) end,
    dropUranium = function(snap, entry) return actionDrop(snap, entry, 'uranium') end,
    gift = actionGiftPack,
    freeze = actionBuff('frozen'),
    freezeHold = actionFreezeHold,
    clearBuffs = actionClearBuffs,
    lowGravity = actionBuff('lowGravity'),
    speedBoost = actionBuff('speedBoost'),
    voodoo = actionBuff('voodoo'),
    shroom = actionBuff('shroom'),
    boss = actionBoss,
    explosion = actionExplosion,
    attach = actionAttach,
    detach = actionDetach,
}

local function cooldownReady(id)
    local wait = COOLDOWNS[id]
    if not wait then return true, '' end
    local now = os.clock()
    local last = lastUsed[id]
    if last and (now - last) < wait then
        return false, string.format('Please wait %.1f s before using that again.', wait - (now - last))
    end
    lastUsed[id] = now
    return true, ''
end

function M.perform(id, key)
    id = tostring(id or '')
    local action = ACTIONS[id]
    if not action then return false, 'Unknown player action.' end
    if id == 'detach' then
        local ready, waitMessage = cooldownReady(id)
        if not ready then return false, waitMessage end
        local ok, passed, message = pcall(actionDetach)
        if not ok then
            log('action detach failed: ' .. tostring(passed))
            return false, 'Action failed: ' .. tostring(passed)
        end
        return passed ~= false, message or 'Detached.'
    end
    local snap, entry, reason = resolveTarget(key)
    if not entry then return false, reason or 'Select a player first.' end
    if snap == nil then return false, reason or 'Players are not available.' end
    local ready, waitMessage = cooldownReady(id)
    if not ready then return false, waitMessage end
    local ok, passed, message = pcall(action, snap, entry)
    if not ok then
        log('action ' .. id .. ' failed: ' .. tostring(passed))
        return false, 'Action failed: ' .. tostring(passed)
    end
    if type(message) == 'string' and message ~= '' then return passed ~= false, message end
    return passed ~= false, 'Done.'
end

--------------------------------------------------------------------------------
-- Team actions and automatic helpers
--------------------------------------------------------------------------------

local function doHeal(snap, entry, amountOverride)
    if not U.valid(entry.ps) then
        return false, entry.name .. "'s player state is not available."
    end
    local current, max = entry.health, entry.maxHealth
    if current and max and current <= 0 then
        return false, entry.name .. ' is down; revive instead.'
    end
    if amountOverride == nil and current and max and current >= max then
        return true, entry.name .. ' is already at full health.'
    end
    local amount = amountOverride or 50
    if amountOverride == nil and current and max then
        amount = math.max(1, math.ceil(max - current))
    end
    local localPS = snap.ctx.playerState
    local fn = U.field(localPS, 'F_HealPlayer_Server')
    if not fn then return false, 'The game heal RPC is not available.' end
    local ok, err = pcall(fn, localPS, entry.ps, amount, localPS, true)
    if not ok then
        log('heal ' .. entry.name .. ' failed: ' .. tostring(err))
        return false, 'Heal request failed: ' .. tostring(err)
    end
    log(string.format('heal %s +%d via F_HealPlayer_Server', entry.name, amount))
    return true, string.format('Healing sent to %s (+%d).', entry.name, amount)
end

local function actionHeal(snap, entry)
    if entry.isLocal then return false, 'Select a friend, not yourself.' end
    if entry.status == 'down' then return false, entry.name .. ' is down; revive first.' end
    if not U.valid(entry.pawn) then return false, entry.name .. ' has no active character yet.' end
    return doHeal(snap, entry)
end

ACTIONS.heal = actionHeal

local function actionBonk(snap, entry)
    return actionDamage(snap, entry, DEFAULT_BONK_DAMAGE)
end
ACTIONS.bonk = actionBonk

local function actionReviveAll()
    local snap = buildSnapshot()
    local targets = {}
    for _, entry in ipairs(snap.players) do
        if not entry.isLocal and entry.revivable and U.valid(entry.pawn) then
            targets[#targets + 1] = entry
        end
    end
    if #targets == 0 then return false, 'No downed friends right now.' end
    local requested = 0
    for _, entry in ipairs(targets) do
        local ok = attemptRevive(snap, entry, 'reviveAll')
        if ok then requested = requested + 1 end
    end
    return true, string.format('Revive requested for %d downed friend%s.', requested, requested == 1 and '' or 's')
end

local function actionHealAll()
    local snap = buildSnapshot()
    local healed = 0
    local skipped = 0
    for _, entry in ipairs(snap.players) do
        if not entry.isLocal and U.valid(entry.ps) and entry.status ~= 'down' then
            local missing = entry.health and entry.maxHealth and (entry.maxHealth - entry.health) or 0
            if missing >= 1 then
                local ok = doHeal(snap, entry)
                if ok then healed = healed + 1 else skipped = skipped + 1 end
            end
        end
    end
    team.heals = team.heals + healed
    if healed == 0 then return false, 'No friends need healing right now.' end
    log(string.format('healAll sent=%d skipped=%d', healed, skipped))
    return true, string.format('Healing sent to %d friend%s.', healed, healed == 1 and '' or 's')
end

local function actionFreezeAll()
    local snap = buildSnapshot()
    local count, failed = 0, 0
    for _, entry in ipairs(snap.players) do
        if not entry.isLocal and U.valid(entry.pawn) then
            local ok = addBuffTo(snap, entry, 'frozen')
            if ok then count = count + 1 else failed = failed + 1 end
        end
    end
    if count == 0 then return false, 'No friends could be frozen.' end
    log(string.format('freezeAll frozen=%d failed=%d', count, failed))
    return true, string.format('Froze %d friend%s for 3 s%s.', count, count == 1 and '' or 's',
        failed > 0 and (' (' .. failed .. ' failed)') or '')
end

local function actionClearBuffsAll()
    local snap = buildSnapshot()
    local count = 0
    for _, entry in ipairs(snap.players) do
        if not entry.isLocal and U.valid(entry.pawn) then
            if removeAllBuffs(snap, entry) then count = count + 1 end
        end
    end
    if count == 0 then return false, 'No friends could be cleared.' end
    log(string.format('clearBuffsAll cleared=%d', count))
    return true, string.format('Cleared buffs from %d friend%s.', count, count == 1 and '' or 's')
end

local function actionGiftAll()
    if giftAllJob then
        return false, string.format('Gift drop already in progress (%d pickups left).', giftAllRemaining())
    end
    local existingPickups = countWorldPickups()
    if existingPickups >= GIFT_ALL_MAX_WORLD_PICKUPS then
        log(string.format('giftAll blocked: %d pickup actors already in world (limit %d)',
            existingPickups, GIFT_ALL_MAX_WORLD_PICKUPS))
        return false, string.format('Too many pickups on the ground (%d). Collect some before gifting again.',
            existingPickups)
    end
    local snap = buildSnapshot()
    if not U.valid(snap.ctx.playerState) or not U.valid(snap.ctx.pawn) then
        return false, 'Your player is not ready yet.'
    end
    local targets = {}
    for _, entry in ipairs(snap.players) do
        if not entry.isLocal and U.valid(entry.pawn) and entry.location then
            targets[#targets + 1] = {
                key = entry.key,
                name = entry.name,
                location = { X = entry.location.X, Y = entry.location.Y, Z = entry.location.Z },
                remaining = { gold = GIFT_ALL_COUNT, souls = GIFT_ALL_COUNT, uranium = GIFT_ALL_COUNT },
                sent = { gold = 0, souls = 0, uranium = 0 },
                spawned = 0,
                failed = 0,
                stopped = false,
            }
        end
    end
    if #targets == 0 then return false, 'No friends could receive gifts.' end
    giftAllJob = { targets = targets, started = os.clock() }
    log(string.format('giftAll start friends=%d each gold=%d souls=%d uranium=%d batch=%d/type/tick',
        #targets, GIFT_ALL_COUNT, GIFT_ALL_COUNT, GIFT_ALL_COUNT, GIFT_ALL_BATCH))
    return true, string.format('Gift drop started at %d friend%s: %d Gold, %d Souls and %d Uranium each (batched).',
        #targets, #targets == 1 and '' or 's', GIFT_ALL_COUNT, GIFT_ALL_COUNT, GIFT_ALL_COUNT)
end

-- Pump one batch of the active GIFT 10 EACH job (called from M.tick).
local function pumpGiftAll()
    local job = giftAllJob
    if not job then return end
    local snap = buildSnapshot()
    local localPS, localPawn = snap.ctx.playerState, snap.ctx.pawn
    if not U.valid(localPS) or not U.valid(localPawn) then
        log('giftAll cancelled: local player is no longer available')
        giftAllJob = nil
        return
    end
    for _, target in ipairs(job.targets) do
        local hasLeft = false
        for _, itemId in ipairs(GIFT_ALL_TYPES) do
            if (target.remaining[itemId] or 0) > 0 then hasLeft = true end
        end
        if hasLeft and not target.stopped then
            local entry = snap.byKey[target.key]
            local loc = nil
            if entry and not entry.isLocal and U.valid(entry.pawn) then
                loc = entry.location
                if loc then
                    target.name = entry.name
                    target.location = { X = loc.X, Y = loc.Y, Z = loc.Z }
                end
            end
            loc = loc or target.location
            if not loc then
                target.stopped = true
                log(string.format('giftAll stopped %s: no position (spawned=%d failed=%d)',
                    tostring(target.name), target.spawned, target.failed))
            else
                for _, itemId in ipairs(GIFT_ALL_TYPES) do
                    local remaining = target.remaining[itemId] or 0
                    local count = math.min(remaining, GIFT_ALL_BATCH)
                    local item = PICKUPS[itemId]
                    for _ = 1, count do
                        local index = target.sent[itemId] or 0
                        local x, y, z, yaw = giftPickupTransform(loc, itemId, index)
                        local ok = spawnPickup(localPS, localPawn, item.path, x, y, z, yaw)
                        if ok then
                            target.sent[itemId] = index + 1
                            target.spawned = target.spawned + 1
                        else
                            target.failed = target.failed + 1
                        end
                        target.remaining[itemId] = remaining - 1
                        remaining = remaining - 1
                    end
                end
            end
        end
    end
    if giftAllRemaining() <= 0 then
        local parts, totalSpawned, totalFailed = {}, 0, 0
        for _, target in ipairs(job.targets) do
            parts[#parts + 1] = string.format('%s g=%d s=%d u=%d failed=%d', tostring(target.name),
                target.sent.gold, target.sent.souls, target.sent.uranium, target.failed)
            totalSpawned = totalSpawned + target.spawned
            totalFailed = totalFailed + target.failed
        end
        log(string.format('giftAll complete spawned=%d failed=%d elapsed=%.1fs %s', totalSpawned, totalFailed,
            os.clock() - (job.started or os.clock()), table.concat(parts, '; ')))
        giftAllJob = nil
    end
end

local function actionBringAll()
    local snap = buildSnapshot()
    local localPawn = snap.ctx.pawn
    local loc = locationOf(localPawn)
    if not loc then return false, 'Your position is not ready.' end
    local others = {}
    for _, entry in ipairs(snap.players) do
        if not entry.isLocal and U.valid(entry.pawn) then others[#others + 1] = entry end
    end
    if #others == 0 then return false, 'No friends to bring.' end
    local fx, fy, rot = forwardOf(localPawn)
    local sideX, sideY = -fy, fx
    local moved = 0
    for index, entry in ipairs(others) do
        local offset = ((index - 1) % 4) - 1.5
        local point = {
            X = loc.X + fx * BRING_DISTANCE + sideX * offset * 90,
            Y = loc.Y + fy * BRING_DISTANCE + sideY * offset * 90,
            Z = loc.Z + 10,
        }
        local ok = moveActor(snap.ctx.playerState, entry.pawn, point,
            { Pitch = 0, Yaw = rot.Yaw + 180, Roll = 0 }, 'bringAll ' .. entry.name)
        if ok then moved = moved + 1 end
    end
    if moved == 0 then return false, 'Could not bring any friends.' end
    log(string.format('bringAll moved=%d', moved))
    return true, string.format('Asked the game to bring %d friend%s to you.', moved, moved == 1 and '' or 's')
end

function M.team(id)
    id = tostring(id or '')
    if id == 'autoRevive' then
        team.autoRevive = not team.autoRevive
        if not team.autoRevive then team.pending = {} end
        local message = 'Team auto-revive: ' .. (team.autoRevive and 'ON - downed friends are revived automatically.' or 'OFF.')
        log('autoRevive ' .. tostring(team.autoRevive))
        return true, message
    end
    if id == 'autoHeal' then
        team.autoHeal = not team.autoHeal
        local message = 'Team auto-heal: ' .. (team.autoHeal and 'ON - damaged friends are healed automatically.' or 'OFF.')
        log('autoHeal ' .. tostring(team.autoHeal))
        return true, message
    end
    if id == 'freezeAll' then
        if team.freezeAll then
            team.freezeAll = false
            team.freezeAllLast = nil
            local snap = buildSnapshot()
            local removed = 0
            for _, entry in ipairs(snap.players) do
                if not entry.isLocal and U.valid(entry.pawn) then
                    if removeBuffFrom(snap, entry, 'frozen') then removed = removed + 1 end
                end
            end
            log(string.format('freezeAll toggle OFF removed=%d', removed))
            return true, 'Freeze All: OFF.'
        end
        local ready, waitMessage = cooldownReady('freezeAll')
        if not ready then return false, waitMessage end
        local snap = buildSnapshot()
        local count, failed = 0, 0
        for _, entry in ipairs(snap.players) do
            if not entry.isLocal and entry.status ~= 'down' and U.valid(entry.pawn) then
                local ok = addBuffTo(snap, entry, 'frozen')
                if ok then count = count + 1 else failed = failed + 1 end
            end
        end
        if count == 0 then return false, 'No friends could be frozen.' end
        team.freezeAll = true
        team.freezeAllLast = os.clock()
        log(string.format('freezeAll toggle ON frozen=%d failed=%d (reapplies every %.1f s)',
            count, failed, FREEZE_HOLD_INTERVAL))
        return true, string.format('Freeze All: ON - keeping %d friend%s frozen.', count, count == 1 and '' or 's')
    end
    if id == 'giftAll' then
        if team.giftAll then
            team.giftAll = false
            team.giftAllBlockedAt = nil
            team.giftAllBlockedLoggedAt = nil
            log('giftAll toggle OFF')
            return true, 'Gift ' .. GIFT_ALL_COUNT .. ' Each All: OFF.'
        end
        local ready, waitMessage = cooldownReady('giftAll')
        if not ready then return false, waitMessage end
        local ok, passed, message = pcall(actionGiftAll)
        if not ok then return false, 'Action failed: ' .. tostring(passed) end
        if passed == false then return false, message or 'Could not start the gift drop.' end
        team.giftAll = true
        team.giftAllBlockedAt = nil
        team.giftAllBlockedLoggedAt = nil
        log('giftAll toggle ON (GIFT ' .. GIFT_ALL_COUNT .. ' EACH; repeats every '
            .. tostring(COOLDOWNS.giftAll) .. ' s)')
        return true, 'Gift ' .. GIFT_ALL_COUNT .. ' Each All: ON - repeating automatically while under the pickup limit.'
    end
    local ready, waitMessage = cooldownReady(id)
    if not ready then return false, waitMessage end
    if id == 'reviveAll' then
        local ok, passed, message = pcall(actionReviveAll)
        if not ok then return false, 'Action failed: ' .. tostring(passed) end
        return passed ~= false, message or 'Done.'
    end
    if id == 'healAll' then
        local ok, passed, message = pcall(actionHealAll)
        if not ok then return false, 'Action failed: ' .. tostring(passed) end
        return passed ~= false, message or 'Done.'
    end
    if id == 'bringAll' then
        local ok, passed, message = pcall(actionBringAll)
        if not ok then return false, 'Action failed: ' .. tostring(passed) end
        return passed ~= false, message or 'Done.'
    end
    if id == 'clearBuffsAll' then
        local ok, passed, message = pcall(actionClearBuffsAll)
        if not ok then return false, 'Action failed: ' .. tostring(passed) end
        return passed ~= false, message or 'Done.'
    end
    return false, 'Unknown team action.'
end

-- Run from the main menu tick (~300 ms). Cheap when both toggles are OFF and
-- no revive request is pending. Verifies revive requests by re-reading the
-- player list, and when toggled ON auto-revives downed friends / auto-heals
-- damaged friends (throttled per player).
function M.resetAll()
    if attach.active then detachAttach('resetAll') end
    team.autoRevive = false
    team.autoHeal = false
    team.freezeAll = false
    team.freezeAllLast = nil
    team.giftAll = false
    team.giftAllBlockedAt = nil
    team.giftAllBlockedLoggedAt = nil
    team.freezeHold = {}
    pendingTeam.freezeAll = false
    pendingTeam.giftAll = false
    pendingTeam.freezeHoldNames = {}
    pendingTeam.nextTryAt = 0
    pendingTeam.holdRetryAt = 0
    team.reviveLast = {}
    team.healLast = {}
    team.pending = {}
    lastUsed = {}
    lastJokerAt = -math.huge
    giftAllJob = nil
    log('resetAll: auto/freeze/gift toggles OFF, freeze holds cleared, gift drop cancelled, attach detached, cooldowns cleared')
    return true, 'Players toggles, freeze holds, gift drop, attach and cooldowns reset.'
end

function M.attachTick()
    performAttachTick()
end

function M.isAttached()
    return attach.active == true
end

function M.detach()
    return detachAttach('menu/toggle')
end

function M.tick()
    if giftAllJob then
        local ok, err = pcall(pumpGiftAll)
        if not ok then
            log('giftAll pump failed: ' .. tostring(err))
            giftAllJob = nil
        end
    end
    local hasPending = next(team.pending) ~= nil
    local hasFreezeHold = next(team.freezeHold) ~= nil
    local hasPendingTeam = pendingTeam.freezeAll or pendingTeam.giftAll or #pendingTeam.freezeHoldNames > 0
    local hasWork = hasPending or team.autoRevive or team.autoHeal or team.freezeAll or team.giftAll
        or hasFreezeHold or hasPendingTeam
    if not hasWork then return end
    local snap = buildSnapshot()
    local now = os.clock()

    -- Restore saved team toggles / KEEP FROZEN players when they are present.
    if hasPendingTeam then
        if pendingTeam.freezeAll and team.freezeAll then
            pendingTeam.freezeAll = false
        end
        if pendingTeam.giftAll and team.giftAll then
            pendingTeam.giftAll = false
        end
        if #pendingTeam.freezeHoldNames > 0 and now - (pendingTeam.holdRetryAt or 0) >= 0.5 then
            pendingTeam.holdRetryAt = now
            local kept = {}
            for _, name in ipairs(pendingTeam.freezeHoldNames) do
                local match = nil
                for _, entry in ipairs(snap.players) do
                    if not entry.isLocal and entry.name == name then match = entry; break end
                end
                if match and match.status ~= 'down' and U.valid(match.pawn) then
                    if team.freezeHold[match.key] == nil then
                        team.freezeHold[match.key] = { at = now, name = match.name }
                        local ok = addBuffTo(snap, match, 'frozen', true)
                        log(string.format('freezeHold restored for %s applied=%s', match.name, tostring(ok)))
                    end
                else
                    kept[#kept + 1] = name
                end
            end
            pendingTeam.freezeHoldNames = kept
        end
        if (pendingTeam.freezeAll or pendingTeam.giftAll) and now - (pendingTeam.nextTryAt or 0) >= 1.5 then
            pendingTeam.nextTryAt = now
            if pendingTeam.freezeAll and not team.freezeAll then
                local ok, passed, message = pcall(M.team, 'freezeAll')
                if ok and passed and team.freezeAll then
                    pendingTeam.freezeAll = false
                    log('saved freezeAll toggle restored')
                end
            end
            if pendingTeam.giftAll and not team.giftAll then
                local ok, passed, message = pcall(M.team, 'giftAll')
                if ok and passed and team.giftAll then
                    pendingTeam.giftAll = false
                    log('saved giftAll toggle restored')
                elseif ok and passed == false and tostring(message):find('Too many pickups', 1, true) then
                    pendingTeam.giftAll = false
                    log('saved giftAll ON stopped: ' .. tostring(message))
                end
            end
        end
    end

    -- Persistent FREEZE (hold): re-apply the 3 s freeze buff every 2.4 s.
    if hasFreezeHold then
        for key, hold in pairs(team.freezeHold) do
            local entry = snap.byKey[key]
            if not entry or entry.isLocal then
                team.freezeHold[key] = nil
                log(string.format('freezeHold ended for %s: player left the session', tostring(hold.name)))
            elseif entry.status ~= 'down' and U.valid(entry.pawn) then
                if now - (hold.at or 0) >= FREEZE_HOLD_INTERVAL then
                    hold.at = now
                    local ok = addBuffTo(snap, entry, 'frozen', true)
                    if not ok then hold.at = now - (FREEZE_HOLD_INTERVAL - 1.2) end
                end
            end
        end
    end

    -- Persistent FREEZE ALL toggle: refresh every friend's freeze buff.
    if team.freezeAll and now - (team.freezeAllLast or 0) >= FREEZE_HOLD_INTERVAL then
        team.freezeAllLast = now
        local count, failed = 0, 0
        for _, entry in ipairs(snap.players) do
            if not entry.isLocal and entry.status ~= 'down' and U.valid(entry.pawn) then
                if addBuffTo(snap, entry, 'frozen', true) then count = count + 1 else failed = failed + 1 end
            end
        end
        if failed > 0 then
            log(string.format('freezeAll hold refreshed=%d failed=%d', count, failed))
        end
    end

    -- Persistent GIFT 20 EACH ALL toggle: repeat the batched drop every 5 s
    -- while the world pickup count is under the safety cap.
    if team.giftAll and not giftAllJob then
        local cooldown = COOLDOWNS.giftAll or 5.0
        if now - (lastUsed.giftAll or -math.huge) >= cooldown then
            if not team.giftAllBlockedAt or now - team.giftAllBlockedAt >= 2.0 then
                local existing = countWorldPickups()
                if existing >= GIFT_ALL_MAX_WORLD_PICKUPS then
                    team.giftAllBlockedAt = now
                    if now - (team.giftAllBlockedLoggedAt or -math.huge) >= 8.0 then
                        team.giftAllBlockedLoggedAt = now
                        log(string.format('giftAll auto waiting: %d pickup actors on ground (limit %d)',
                            existing, GIFT_ALL_MAX_WORLD_PICKUPS))
                    end
                else
                    team.giftAllBlockedAt = nil
                    lastUsed.giftAll = now
                    local ok, passed, message = pcall(actionGiftAll)
                    if not ok or passed == false then
                        log('giftAll auto start failed: ' .. tostring(passed or message))
                    end
                end
            end
        end
    end

    if hasPending then
        for key, pending in pairs(team.pending) do
            local entry = snap.byKey[key]
            if entry == nil or entry.status ~= 'down' then
                if entry ~= nil and (entry.status == 'alive' or entry.status == 'lobby') then
                    team.revives = team.revives + 1
                    log(string.format('revive confirmed %s (%s) revives=%d', entry.name, pending.source, team.revives))
                else
                    log(string.format('revive ended for %s (%s) status=%s', tostring(pending.name), pending.source,
                        tostring(entry and entry.status)))
                end
                team.pending[key] = nil
            elseif now - pending.at > 2.2 then
                log(string.format('revive not confirmed for %s (%s); still down', tostring(pending.name), pending.source))
                team.pending[key] = nil
            end
        end
    end
    if not team.autoRevive and not team.autoHeal then return end
    for _, entry in ipairs(snap.players) do
        if not entry.isLocal then
            if team.autoRevive and entry.revivable and U.valid(entry.pawn) then
                local last = team.reviveLast[entry.key] or -math.huge
                if now - last >= AUTO_REVIVE_RETRY then
                    team.reviveLast[entry.key] = now
                    attemptRevive(snap, entry, 'auto')
                end
            end
            if team.autoHeal and entry.status ~= 'down' and U.valid(entry.pawn)
                and entry.health and entry.maxHealth and entry.health > 0
                and entry.health < entry.maxHealth then
                local last = team.healLast[entry.key] or -math.huge
                if now - last >= AUTO_HEAL_INTERVAL then
                    team.healLast[entry.key] = now
                    local ok = doHeal(snap, entry)
                    if ok then
                        team.heals = team.heals + 1
                        log(string.format('auto-heal sent to %s', entry.name))
                    end
                end
            end
        end
    end
end

-- Saved mod settings (SETTINGS -> SAVE MOD SETTINGS).
local function savedBool(value)
    return value == true or value == 1 or value == '1' or value == 'true' or value == 'on'
end

function M.exportSettings()
    local holdNames = {}
    local seen = {}
    for _, hold in pairs(team.freezeHold) do
        local name = hold and hold.name
        if type(name) == 'string' and name ~= '' and not seen[name] then
            seen[name] = true
            holdNames[#holdNames + 1] = name
        end
    end
    for _, name in ipairs(pendingTeam.freezeHoldNames) do
        if type(name) == 'string' and name ~= '' and not seen[name] then
            seen[name] = true
            holdNames[#holdNames + 1] = name
        end
    end
    return {
        autoRevive = team.autoRevive == true,
        autoHeal = team.autoHeal == true,
        freezeAll = team.freezeAll == true or pendingTeam.freezeAll == true,
        giftAll = team.giftAll == true or pendingTeam.giftAll == true,
        freezeHoldNames = holdNames,
    }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false, 'Invalid players settings.' end
    team.autoRevive = savedBool(data.autoRevive)
    team.autoHeal = savedBool(data.autoHeal)
    pendingTeam.freezeAll = savedBool(data.freezeAll)
    pendingTeam.giftAll = savedBool(data.giftAll)
    pendingTeam.freezeHoldNames = {}
    if type(data.freezeHoldNames) == 'table' then
        for _, name in pairs(data.freezeHoldNames) do
            if type(name) == 'string' and name ~= '' then
                pendingTeam.freezeHoldNames[#pendingTeam.freezeHoldNames + 1] = name
            end
        end
    end
    pendingTeam.nextTryAt = 0
    pendingTeam.holdRetryAt = 0
    log(string.format('saved settings restored: autoRevive=%s autoHeal=%s freezeAll=%s giftAll=%s freezeHold=%d',
        tostring(team.autoRevive), tostring(team.autoHeal), tostring(pendingTeam.freezeAll),
        tostring(pendingTeam.giftAll), #pendingTeam.freezeHoldNames))
    return true, 'Players settings restored.'
end

return M
