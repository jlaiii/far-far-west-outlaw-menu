-- Outlaw Menu - shared helpers for UE4SS Lua and reflected Unreal objects.
local U = {}

function U.usable(value)
    if value == nil then return false end
    return not tostring(value):match('^TrivialObject:')
end

-- Unwrap UE4SS wrapper values. Hook parameters / RemoteUnrealParam-style
-- wrappers are plain Lua tables exposing a real get() function; those are
-- unwrapped. Object and struct userdata (AActor, UScriptStruct, ...) do NOT
-- have a real :get() method: calling value:get() on them raises a UE4SS
-- metamethod error ("attempt to call a TrivialObject value (method 'get')" /
-- "[handle_unreal_property_value]: Was unable to retrieve property 'Get'").
-- UE4SS builds a Lua stack traceback for each raised error and repeated
-- errors crashed the Lua VM inside UE4SS.dll (v0.5.31 stress crash
-- 2027-01-01 21:12:20, Util.lua:14). Only wrappers that are known to support
-- get() are unwrapped: plain tables with a real get function and the
-- LocalUnrealParam / RemoteUnrealParam userdata types (TArray callback rows
-- and hook parameters). Everything else is returned untouched.
local function isParamWrapper(desc)
    return type(desc) == 'string'
        and (desc:match('^LocalUnrealParam:') ~= nil or desc:match('^RemoteUnrealParam:') ~= nil)
end

function U.unwrap(value)
    if value == nil then return nil end
    if not U.usable(value) then return nil end
    local kind = type(value)
    if kind == 'table' then
        local get = rawget(value, 'get')
        if type(get) ~= 'function' then
            local okLookup, candidate = pcall(function() return value.get end)
            if okLookup and type(candidate) == 'function' then get = candidate end
        end
        if type(get) ~= 'function' then return value end
        local ok, inner = pcall(get, value)
        if ok and inner ~= nil and not rawequal(inner, value) and U.usable(inner) then return inner end
        return value
    end
    if kind == 'userdata' then
        local okDesc, desc = pcall(tostring, value)
        if okDesc and isParamWrapper(desc) then
            local ok, inner = pcall(function() return value:get() end)
            if ok and inner ~= nil and not rawequal(inner, value) and U.usable(inner) then return inner end
        end
        return value
    end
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

-- Snapshot the native BP_Manager_Menu flags that drive game input. These are
-- reflected properties; reading them through pcall avoids stale-object errors.
function U.menuInputFlags(menu)
    if not U.valid(menu) then return nil end
    local chat = U.field(menu, 'ref_Chat')
    return {
        isUiMode = U.field(menu, 'isUiMode') == true,
        isMenuOpened = U.field(menu, 'isMenuOpened') == true,
        isAnySpecialMenuOpened = U.field(menu, 'isAnySpecialMenuOpened') == true,
        chatOpen = U.field(chat, 'chatOpen') == true,
    }
end

-- Force the local controller back to gameplay input. Callers must first make
-- sure no real native UI or Outlaw Menu panel is still open; this helper does
-- not decide that and does not clear native menu flags.
function U.forceGameplayInput(controller)
    if not U.valid(controller) then return false end
    pcall(function() controller:SetIgnoreLookInput(false) end)
    pcall(function() controller:SetIgnoreMoveInput(false) end)
    pcall(function() controller:ResetIgnoreLookInput() end)
    pcall(function() controller:ResetIgnoreMoveInput() end)
    pcall(function() controller:SetShowMouseCursor(false) end)
    pcall(function() controller.bShowMouseCursor = false end)
    local okClass, libraryClass = pcall(StaticFindObject, '/Script/UMG.WidgetLayoutLibrary')
    if okClass and U.valid(libraryClass) then
        local okCdo, library = pcall(function() return libraryClass:GetCDO() end)
        if okCdo and U.valid(library) then
            pcall(function() library:SetInputMode_GameOnly(controller, false) end)
            pcall(function() library:SetFocusToGameViewport() end)
        end
    end
    pcall(function()
        local pawn = U.field(controller, 'Pawn')
        if U.valid(pawn) then pawn:EnableInput(controller) end
    end)
    return true
end

-- Only these wrappers have a real ToString(): calling it on AActor / UObject /
-- UScriptStruct / TArray / UFunction userdata raises a UE4SS metamethod error
-- ("TrivialObject" / handle_unreal_property_value) and floods Lua tracebacks.
local function hasSafeToString(value, desc)
    local kind = type(value)
    if kind == 'userdata' then
        return type(desc) == 'string' and (desc:match('^FNameUserdata:') ~= nil
            or desc:match('^FText:') ~= nil or desc:match('^FString:') ~= nil)
    end
    if kind == 'table' then
        return type(rawget(value, 'ToString')) == 'function'
    end
    return false
end

-- Returns ToString() text only when the wrapper is known to support it; nil
-- otherwise (without invoking an unknown method).
function U.safeString(value)
    value = U.unwrap(value)
    if value == nil then return nil end
    if type(value) == 'string' then return value end
    if not U.usable(value) then return nil end
    local desc = tostring(value)
    if not hasSafeToString(value, desc) then return nil end
    local ok, result = pcall(function() return value:ToString() end)
    if ok and type(result) == 'string' then return result end
    return nil
end

function U.text(value)
    value = U.unwrap(value)
    if type(value) == 'string' then return value end
    if not U.usable(value) then return '' end
    local desc = tostring(value)
    return U.safeString(value) or desc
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
local journalFile = nil
local journalDirty = false
local journalImportant = {
    '^action ', '^CRASH', '^ERROR', '^session ', '^menu ',
    '^DevTest command', '^profile save', '^Outlaw Menu v',
}

local function openJournal()
    if journalFile or not journalPath then return journalFile end
    if type(io) ~= 'table' or type(io.open) ~= 'function' then return nil end
    local ok, file = pcall(io.open, journalPath, 'a')
    if ok and file then journalFile = file end
    return journalFile
end

function U.setJournal(path)
    if journalFile then pcall(function() journalFile:close() end) end
    journalFile = nil
    journalDirty = false
    journalPath = type(path) == 'string' and path or nil
    if journalPath then pcall(openJournal) end
end

local function journalNeedsFlush(text)
    for _, pattern in ipairs(journalImportant) do
        if text:find(pattern) then return true end
    end
    return false
end

-- Append to actions.log through one persistent handle instead of opening and
-- closing the file for every line (antivirus/cloud-sync hooks make repeated
-- open/close pairs stall the game thread). Important lines flush at once;
-- the rest are flushed by U.flushLog() from the 100 ms scheduler tick.
function U.log(message)
    local text = tostring(message)
    print('[OutlawMenu] ' .. text .. '\n')
    if not journalPath then return end
    local file = openJournal()
    if file then
        local wrote = pcall(function() file:write(text, '\n') end)
        if wrote then
            journalDirty = true
            if journalNeedsFlush(text) then
                pcall(function() file:flush() end)
                journalDirty = false
            end
            return
        end
        pcall(function() file:close() end)
        journalFile = nil
        journalDirty = false
    end
    local ok, handle = pcall(io.open, journalPath, 'a')
    if ok and handle then
        pcall(function()
            handle:write(text, '\n')
            handle:close()
        end)
    end
end

function U.flushLog()
    if journalFile and journalDirty then
        journalDirty = false
        pcall(function() journalFile:flush() end)
    end
end

function U.closeJournal()
    if journalFile then
        pcall(function()
            journalFile:flush()
            journalFile:close()
        end)
        journalFile = nil
    end
    journalDirty = false
end

return U
