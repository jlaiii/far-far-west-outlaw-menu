-- Outlaw Menu - ADS FOV Boost.
-- Integrated in our own form from Nexus mod 35 "Increased Aim FOV".
-- The game stores each weapon's aim zoom loss in BP_Item.weaponAimFocal
-- (for example Pistol -30, Winchester -60). This module scales that loss on
-- the currently equipped weapon: 50% matches the original mod's halved zoom
-- loss, with 0/25/50/75/100% options. Originals are saved per item and restored
-- when the option is turned off or reset.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local STEPS = { 0, 25, 50, 75, 100 }
local FIELD = 'weaponAimFocal'
local reduction = 0
local patched = {}
local lastError = nil
local skipped = 0

local function log(message)
    U.log('[AimFov] ' .. tostring(message))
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

local function readFocal(item)
    if not U.valid(item) then return nil end
    local ok, value = pcall(function() return item[FIELD] end)
    if ok and type(value) == 'number' and value == value then return value end
    return nil
end

local function writeFocal(item, value)
    local ok, err = pcall(function() item[FIELD] = value end)
    if not ok then return false, err end
    local check = readFocal(item)
    if check == nil or math.abs(check - value) > 0.01 then
        return false, 'weaponAimFocal did not accept the new value'
    end
    return true
end

local function targetValue(original)
    if reduction <= 0 then return original end
    local factor = 1.0 - (reduction / 100.0)
    return original * factor
end

local function restoreAll()
    local restored = 0
    for key, record in pairs(patched) do
        if U.valid(record.item) then
            local ok = pcall(function() record.item[FIELD] = record.original end)
            if ok then restored = restored + 1 end
        end
        patched[key] = nil
    end
    if restored > 0 then log('restored ' .. restored .. ' weapon(s)') end
end

local function applyAll()
    if reduction <= 0 then restoreAll(); return end
    local changed = 0
    for key, record in pairs(patched) do
        if not U.valid(record.item) then
            patched[key] = nil
        else
            local want = targetValue(record.original)
            local current = readFocal(record.item)
            if current ~= nil and math.abs(current - want) > 0.01 then
                local ok, err = writeFocal(record.item, want)
                if ok then changed = changed + 1
                else lastError = tostring(err) end
            end
        end
    end
    if changed > 0 then lastError = nil end
end

local function patchHeld()
    if reduction <= 0 then return end
    local pawn = localPawn()
    if not U.valid(pawn) then return end
    local name = U.text(pawn:GetFullName())
    if name:find('BP_EmptyPawn', 1, true) or name:find('BP_TitleScreen', 1, true) then return end
    local items = U.field(pawn, 'AC_PlayerItems')
    local item = U.valid(items) and U.field(items, 'equipedItem') or nil
    if not U.valid(item) then return end
    local itemName = U.text(item:GetFullName())
    if itemName:find('BP_Item_Empty', 1, true) then return end
    local original = readFocal(item)
    if original == nil then
        skipped = skipped + 1
        return
    end
    local key = keyOf(item)
    local record = patched[key]
    if not record then
        record = { item = item, original = original }
        patched[key] = record
    end
    local want = targetValue(record.original)
    local current = readFocal(item)
    if current ~= nil and math.abs(current - want) > 0.01 then
        local ok, err = writeFocal(item, want)
        if not ok then lastError = tostring(err) else lastError = nil end
    end
end

function M.available()
    return type(UEHelpers) == 'table'
end

function M.state()
    return {
        available = M.available(),
        reduction = reduction,
        on = reduction > 0,
        label = reduction > 0 and ('-' .. tostring(reduction) .. '%') or 'OFF',
        patched = (function()
            local n = 0
            for _ in pairs(patched) do n = n + 1 end
            return n
        end)(),
        reason = lastError and tostring(lastError) or '',
    }
end

function M.setReduction(percent)
    local value = tonumber(percent)
    if not value then return false, 'Invalid ADS FOV value.' end
    reduction = math.max(0, math.min(100, math.floor(value + 0.5)))
    if reduction <= 0 then
        restoreAll()
        log('OFF')
        return true, 'ADS FOV Boost: OFF.'
    end
    lastError = nil
    applyAll()
    local pawn = localPawn()
    if U.valid(pawn) then
        local items = U.field(pawn, 'AC_PlayerItems')
        local item = U.valid(items) and U.field(items, 'equipedItem') or nil
        if U.valid(item) and readFocal(item) ~= nil then
            local key = keyOf(item)
            if not patched[key] then patched[key] = { item = item, original = readFocal(item) } end
        end
    end
    log('reduction ' .. tostring(reduction) .. '%')
    return true, string.format('ADS FOV Boost: -%d%% zoom loss.', reduction)
end

function M.cycle()
    local nextPercent = 50
    if reduction == 0 then nextPercent = 50
    elseif reduction < 100 then
        for _, step in ipairs(STEPS) do
            if step > reduction then nextPercent = step; break end
        end
        if nextPercent == reduction then nextPercent = 0 end
    else
        nextPercent = 0
    end
    return M.setReduction(nextPercent)
end

function M.resetAll()
    reduction = 0
    restoreAll()
    return true, 'ADS FOV Boost: OFF.'
end

function M.tick()
    if reduction <= 0 then return end
    local ok, err = pcall(function()
        patchHeld()
        applyAll()
    end)
    if not ok then lastError = tostring(err) end
end

function M.exportSettings()
    return { reduction = reduction }
end

function M.importSettings(data)
    if type(data) ~= 'table' then return false end
    if data.reduction ~= nil then
        M.setReduction(tonumber(data.reduction) or 0)
    end
    return true
end

return M
