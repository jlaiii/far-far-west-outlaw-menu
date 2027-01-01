-- Outlaw Menu - live Gold/Souls read and write through reflected game data.
-- Uses the game's own runtime inventory rows; never patches executable code.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local E = {}

-- Blueprint-generated property names from the current game build.
-- See README.md ("Game updates") for how these are refreshed.
local F = {
    inventory = 'runtimeInventory_225_2397F74E446B3491AB63C28E8D13ACEC',
    name = 'name_2_76A6ED884C1808D1663DD8B1AC4A7534',
    amount = 'amount_5_BCEA82214D7F817FDA90DF805AF0C332',
}
E.FIELDS = F

E.MAX_VALUE = 999999999
E.KEYS = {
    gold = { key = 'moneygold', label = 'Gold', max = E.MAX_VALUE },
    souls = { key = 'moneysoul', label = 'Souls', max = E.MAX_VALUE },
}

local function readRows(progress)
    local inventory = U.field(progress, F.inventory)
    if not U.usable(inventory) then
        return nil, 'The runtime inventory is not available.'
    end
    local data = { values = {}, rows = {} }
    local count = 0
    local ok, err = pcall(function()
        U.each(inventory, function(row)
            count = count + 1
            local id = U.field(row, F.name)
            if not id then return end
            local key = U.text(id):lower()
            if key ~= 'moneygold' and key ~= 'moneysoul' then return end
            local amount = U.field(row, F.amount)
            if not U.integer(amount) then
                error('unreadable ' .. key .. ' amount')
            end
            data.values[key] = amount
            data.rows[key] = { row = row, amount = amount }
        end)
    end)
    if not ok then return nil, 'Could not read the inventory: ' .. tostring(err) end
    data.count = count
    if data.values.moneygold == nil then return nil, 'The Gold entry is missing.' end
    if data.values.moneysoul == nil then return nil, 'The Souls entry is missing.' end
    return data
end

function E.read()
    local ok, data, err = pcall(function()
        local gameInstance = UEHelpers.GetGameInstance()
        if not U.valid(gameInstance) then return nil, 'The game is still loading.' end
        local progress = U.field(gameInstance, 'playerProgress')
        local values, readError = readRows(progress)
        if not values then return nil, readError end
        values.gameInstance = gameInstance
        values.progress = progress
        values.gold = values.values.moneygold
        values.souls = values.values.moneysoul
        return values
    end)
    if not ok then return nil, 'Could not read values: ' .. tostring(data) end
    return data, err
end

local function setValue(kind, value, opts)
    local definition = E.KEYS[kind]
    if not definition then return false, 'Unknown value.' end
    value = tonumber(value)
    if not U.integer(value) or value < 0 or value > definition.max then
        return false, 'Enter a number from 0 to ' .. U.formatNumber(definition.max) .. '.'
    end

    local ok, result, err = pcall(function()
        local data, readError = E.read()
        if not data then return nil, readError end
        local entry = data.rows[definition.key]
        if not entry then return nil, definition.label .. ' entry was not found.' end
        local before = entry.amount
        if before == value then
            return {
                success = true,
                unchanged = true,
                before = before,
                value = value,
                saved = false,
                message = definition.label .. ' is already ' .. U.formatNumber(value) .. '.',
            }
        end

        local writeOk, writeErr = pcall(function()
            entry.row[F.amount] = value
        end)
        if not writeOk then error('write failed: ' .. tostring(writeErr)) end

        local after, afterError = E.read()
        if not after then error('read-back failed: ' .. tostring(afterError)) end
        if after.values[definition.key] ~= value then
            error('read-back returned ' .. tostring(after.values[definition.key]))
        end

        local summary = definition.label .. ' set to ' .. U.formatNumber(value)
        if opts and opts.deferSave then
            -- The caller coalesces the game save and HUD refresh onto its
            -- scheduler tick so the click handler never blocks on disk I/O.
            return {
                success = true,
                changed = true,
                pendingSave = true,
                before = before,
                value = value,
                key = definition.key,
                saved = false,
                summary = summary,
                message = summary .. '; saving...',
            }
        end

        local saveOk, saveErr = pcall(function()
            data.gameInstance:F_ForceSave()
        end)
        local saved = false
        if saveOk then
            local saveObject = U.field(data.gameInstance, 'SG_PlayerProgress')
            if U.valid(saveObject) then
                local savedProgress = U.field(saveObject, 'playerProgress')
                local savedRows = readRows(savedProgress)
                if savedRows and savedRows.values[definition.key] == value then
                    saved = true
                end
            end
        end

        local message
        if saved then
            message = definition.label .. ' set to ' .. U.formatNumber(value) .. '. Saved.'
        elseif saveOk then
            message = definition.label .. ' set to ' .. U.formatNumber(value)
                .. '. Save requested; autosave will finish it.'
        else
            message = definition.label .. ' set to ' .. U.formatNumber(value)
                .. '. The game will autosave.'
        end
        if not saveOk then
            U.log('game save request failed: ' .. tostring(saveErr))
        end
        return {
            success = true,
            before = before,
            value = value,
            saved = saved,
            message = message,
        }
    end)

    if not ok then
        return false, 'Could not set ' .. definition.label .. ': ' .. tostring(result)
    end
    if not result then return false, tostring(err or 'The value was not changed.') end
    return true, result.message, result
end

function E.apply(kind, text)
    local definition = E.KEYS[kind]
    if not definition then return false, 'Unknown value.' end
    local value, err = U.parseDigits(text, definition.max)
    if not value then return false, err end
    return setValue(kind, value)
end

function E.setValue(kind, value, opts)
    return setValue(kind, value, opts)
end

return E
