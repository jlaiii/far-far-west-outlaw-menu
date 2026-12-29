-- Outlaw Menu - shared helpers for UE4SS Lua and reflected Unreal objects.
local U = {}

function U.usable(value)
    if value == nil then return false end
    return not tostring(value):match('^TrivialObject:')
end

function U.unwrap(value)
    if not U.usable(value) then return nil end
    local kind = type(value)
    if kind == 'number' or kind == 'string' or kind == 'boolean' then return value end
    if kind == 'table' and type(value.get) ~= 'function' then return value end
    local ok, inner = pcall(function() return value:get() end)
    if ok and U.usable(inner) then return inner end
    return value
end

function U.valid(object)
    local ok, result = pcall(function()
        return U.usable(object) and object:IsValid()
    end)
    return ok and result == true
end

function U.field(object, key)
    if not U.usable(object) then return nil end
    local ok, value = pcall(function() return object[key] end)
    if ok and U.usable(value) then return U.unwrap(value) end
end

function U.text(value)
    value = U.unwrap(value)
    if type(value) == 'string' then return value end
    if not U.usable(value) then return '' end
    local ok, result = pcall(function() return value:ToString() end)
    if ok and type(result) == 'string' then return result end
    return tostring(value)
end

function U.integer(value)
    return type(value) == 'number' and value == value
        and value ~= math.huge and value ~= -math.huge
        and value % 1 == 0 and math.abs(value) <= 2147483647
end

function U.each(array, visit)
    if not U.usable(array) then return end
    if U.field(array, 'ForEach') then
        array:ForEach(function(_, value) visit(U.unwrap(value)) end)
    elseif type(array) == 'table' then
        for _, value in ipairs(array) do visit(U.unwrap(value)) end
    end
end

function U.formatNumber(value)
    local number = tonumber(value)
    if not number then return '-' end
    number = math.floor(number + 0.5)
    local negative = number < 0
    if negative then number = -number end
    local digits = string.format('%.0f', number)
    local reversed = digits:reverse():gsub('(%d%d%d)', '%1,')
    local formatted = reversed:reverse():gsub('^,', '')
    if negative then formatted = '-' .. formatted end
    return formatted
end

function U.parseDigits(text, maxValue)
    local cleaned = tostring(text or ''):gsub('[%s,]', '')
    if cleaned == '' or cleaned:match('%D') then
        return nil, 'Enter a whole number using digits only.'
    end
    local value = tonumber(cleaned)
    if not U.integer(value) or value < 0 or value > maxValue then
        return nil, 'Enter a number from 0 to ' .. U.formatNumber(maxValue) .. '.'
    end
    return value
end

function U.key(name)
    return { KeyName = FName(name) }
end

function U.point(value)
    if type(value) ~= 'table' then return nil end
    local x, y, z = tonumber(value.X), tonumber(value.Y), tonumber(value.Z)
    if not x or not y or not z then return nil end
    return x, y, z
end

function U.rotation(value)
    if type(value) ~= 'table' then return nil end
    local pitch, yaw, roll = tonumber(value.Pitch), tonumber(value.Yaw), tonumber(value.Roll)
    if pitch == nil or yaw == nil or roll == nil then return nil end
    return pitch, yaw, roll
end

function U.distance(a, b)
    local ax, ay, az = U.point(a)
    local bx, by, bz = U.point(b)
    if not ax or not bx then return nil end
    local dx, dy, dz = ax - bx, ay - by, az - bz
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local journalPath = nil

function U.setJournal(path)
    journalPath = type(path) == 'string' and path or nil
end

function U.log(message)
    local text = tostring(message)
    print('[OutlawMenu] ' .. text .. '\n')
    if journalPath and type(io) == 'table' and type(io.open) == 'function' then
        local ok, file = pcall(io.open, journalPath, 'a')
        if ok and file then
            pcall(function()
                file:write(text, '\n')
                file:close()
            end)
        end
    end
end

return U
