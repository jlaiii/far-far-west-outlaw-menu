-- Outlaw Menu - WeaponSHOP (open the weapon shop anywhere).
-- Integrated in our own form from Nexus mod 43 "WeaponSHOP" by MorkBTW.
-- The original script captured the game's weapon shop widget after talking to
-- the lobby NPC once. This version finds the widget, constructs it directly
-- when needed, and falls back to the lobby NPC interaction, so it works both in
-- the saloon and during a mission.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local M = {}

local WIDGET_CLASS_PATH = '/Game/Interfaces/Equipment/UI_Equipment_Selection_Weapons.UI_Equipment_Selection_Weapons_C'
local WIDGET_SHORT = 'UI_Equipment_Selection_Weapons_C'
local NPC_SHORT = 'BP_Equipment_Weapons_C'

local shopWidget = nil
local npcActor = nil
local shopVisible = false
local phase = 'idle'
local phaseUntil = 0
local lastError = nil
local keyBound = false
local openedCount = 0
local lastToggleAt = 0

local function log(message)
    U.log('[WeaponShop] ' .. tostring(message))
end

local function isInViewport(widget)
    if not U.valid(widget) then return false end
    local ok, value = pcall(function() return widget:IsInViewport() end)
    return ok and value == true
end

local function findWidget()
    if U.valid(shopWidget) and isInViewport(shopWidget) then return shopWidget end
    for _, candidate in ipairs(FindAllOf(WIDGET_SHORT) or {}) do
        if U.valid(candidate) then
            shopWidget = candidate
            return candidate
        end
    end
    return nil
end

local function findNpc()
    if U.valid(npcActor) then return npcActor end
    for _, candidate in ipairs(FindAllOf(NPC_SHORT) or {}) do
        if U.valid(candidate) then
            npcActor = candidate
            return candidate
        end
    end
    return nil
end

local function localController()
    local controller = UEHelpers.GetPlayerController()
    if U.valid(controller) then return controller end
    for _, candidate in ipairs(FindAllOf('PlayerController') or {}) do
        if U.valid(candidate) then
            local ok, isLocal = pcall(function() return candidate:IsLocalPlayerController() end)
            if ok and isLocal then return candidate end
        end
    end
    return nil
end

local function forceRestoreInput()
    local restored = false
    pcall(function()
        local menu = FindFirstOf('BP_Manager_Menu_C')
        if U.valid(menu) and U.field(menu, 'F_SetInput_Game') then
            menu:F_SetInput_Game()
            restored = true
        end
    end)
    if restored then return end
    local controller = localController()
    if not U.valid(controller) then return end
    pcall(function() controller:SetShowMouseCursor(false) end)
    pcall(function() controller:ResetIgnoreLookInput() end)
    pcall(function() controller:ResetIgnoreMoveInput() end)
    pcall(function() controller:SetIgnoreLookInput(false) end)
    pcall(function() controller:SetIgnoreMoveInput(false) end)
    pcall(function() controller:FlushPressedKeys() end)
    pcall(function()
        local pawn = U.field(controller, 'Pawn')
        if U.valid(pawn) then pawn:EnableInput(controller) end
    end)
end

local function constructWidget(controller)
    local widgetClass = nil
    local okFind, found = pcall(StaticFindObject, WIDGET_CLASS_PATH)
    if okFind and U.valid(found) then widgetClass = found end
    if not widgetClass and type(LoadAsset) == 'function' then
        pcall(LoadAsset, WIDGET_CLASS_PATH)
        okFind, found = pcall(StaticFindObject, WIDGET_CLASS_PATH)
        if okFind and U.valid(found) then widgetClass = found end
    end
    if not U.valid(widgetClass) or not U.valid(controller) then return nil end
    local libClass = StaticFindObject('/Script/UMG.WidgetBlueprintLibrary')
    if not U.valid(libClass) then return nil end
    local lib = libClass:GetCDO()
    if not U.valid(lib) then return nil end
    local okCreate, widget = pcall(function() return lib:Create(controller, widgetClass, controller) end)
    if okCreate and U.valid(widget) then return widget end
    return nil
end

local function showWidget(controller)
    local widget = findWidget() or constructWidget(controller)
    if not U.valid(widget) then return false, 'Weapon shop widget is not available.' end
    if not isInViewport(widget) then
        local okAdd, errAdd = pcall(function() widget:AddToViewport(10) end)
        if not okAdd then return false, 'Could not open the weapon shop: ' .. tostring(errAdd) end
    end
    shopWidget = widget
    shopVisible = true
    phase = 'idle'
    phaseUntil = 0
    openedCount = openedCount + 1
    log('opened (' .. tostring(openedCount) .. ')')
    return true, 'Weapon shop opened. Press F2 or click again to close.'
end

function M.available()
    return type(FindAllOf) == 'function' and type(StaticFindObject) == 'function'
end

function M.state()
    return {
        available = M.available(),
        open = shopVisible,
        visible = shopVisible,
        reason = lastError and tostring(lastError) or '',
        keyBound = keyBound,
    }
end

function M.setKeyBound(value)
    keyBound = value == true
end

function M.close()
    local widget = shopWidget
    if U.valid(widget) then
        pcall(function()
            local closeFn = U.field(widget, 'F_Close')
            if type(closeFn) == 'function' then closeFn(widget) end
        end)
        pcall(function() widget:RemoveFromParent() end)
    end
    shopWidget = nil
    shopVisible = false
    phase = 'idle'
    phaseUntil = 0
    forceRestoreInput()
    log('closed')
    return true, 'Weapon shop closed.'
end

function M.toggle()
    local now = os.clock()
    if now - lastToggleAt < 0.25 then
        return true, shopVisible and 'Weapon shop is open.' or 'Weapon shop is closed.'
    end
    lastToggleAt = now
    if shopVisible then return M.close() end
    if not M.available() then
        lastError = 'Weapon shop is not available on this game build.'
        return false, lastError
    end
    local controller = localController()
    if not U.valid(controller) then
        lastError = 'Enter a game or session first.'
        return false, lastError
    end

    local widget = findWidget()
    if U.valid(widget) then
        local ok, message = showWidget(controller)
        lastError = ok and nil or message
        return ok, message
    end

    -- Direct construction works in the saloon and during missions without
    -- requiring the player to talk to the weapon NPC first.
    local okDirect, message = showWidget(controller)
    if okDirect then
        lastError = nil
        return true, message
    end

    -- Fallback: interact with the lobby weapon NPC and use the widget it opens.
    local npc = findNpc()
    if U.valid(npc) then
        local fn = U.field(npc, 'F_Interact')
        local called = false
        if fn then
            called = pcall(function() npc:F_Interact(controller) end)
        end
        if not called then
            called = pcall(function() npc:F_Interact(controller, 0) end)
        end
        if called then
            phase = 'interact'
            phaseUntil = now + 0.6
            lastError = nil
            log('interacting with lobby weapon NPC')
            return true, 'Opening weapon shop...'
        end
    end
    lastError = 'Weapon shop is not available here yet. Try again in the saloon.'
    return false, lastError
end

function M.tick()
    if phase == 'interact' then
        if os.clock() >= phaseUntil then
            phase = 'idle'
            local controller = localController()
            local widget = findWidget()
            if U.valid(widget) then
                local ok, message = showWidget(controller)
                if not ok then lastError = message end
            else
                lastError = 'The weapon NPC did not open the shop. Try again in the saloon.'
                log('interact timeout: shop widget not found')
            end
        end
        return
    end
    if not shopVisible then return end
    if not U.valid(shopWidget) or not isInViewport(shopWidget) then
        log('shop closed by game')
        shopWidget = nil
        shopVisible = false
        forceRestoreInput()
    end
end

function M.resetAll()
    if shopVisible or U.valid(shopWidget) then return M.close() end
    phase = 'idle'
    phaseUntil = 0
    lastError = nil
    return true, 'Weapon shop: closed.'
end

function M.exportSettings()
    return {}
end

function M.importSettings()
    return true
end

return M
