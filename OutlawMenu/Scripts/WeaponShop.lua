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
local shopBaseline = nil
local restoreUntil = 0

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

local function menuVisible()
    return type(U.isMenuVisible) == 'function' and U.isMenuVisible() == true
end

local function findMenu()
    local ok, menu = pcall(FindFirstOf, 'BP_Manager_Menu_C')
    if ok and U.valid(menu) then return menu end
    return nil
end

local function lookIgnored(controller)
    if not U.valid(controller) then return false end
    local ok, value = pcall(function() return controller:IsLookInputIgnored() end)
    return ok and value == true
end

local function readInputState()
    local controller = localController()
    local menu = findMenu()
    local flags = U.menuInputFlags(menu)
    return controller, menu, {
        cursor = U.valid(controller) and U.field(controller, 'bShowMouseCursor') == true or false,
        menuUi = flags ~= nil and flags.isUiMode or false,
        special = flags ~= nil and flags.isAnySpecialMenuOpened or false,
        menuOpened = flags ~= nil and flags.isMenuOpened or false,
        chatOpen = flags ~= nil and flags.chatOpen or false,
        lookIgnored = lookIgnored(controller),
    }
end

local function snapshotMenuInput()
    local _, _, state = readInputState()
    return {
        isMenuOpened = state.menuOpened,
        isAnySpecialMenuOpened = state.special,
    }
end

-- Closing UI_Equipment_Selection_Weapons closes the widget but does not always
-- clear BP_Manager_Menu's isAnySpecialMenuOpened flag. That stale flag makes the
-- game keep the cursor visible/UI input active, so gameplay mouse-look and
-- shooting stay dead after F2 or the game's own close button. Restore the
-- pre-shop flags and force gameplay input only when no other UI still owns it.
local function applyRestore(baseline, reason)
    local controller, menu, before = readInputState()
    local menuOpen = menuVisible()
    local base = baseline or { isMenuOpened = false, isAnySpecialMenuOpened = false }
    local preserveUi = menuOpen or before.chatOpen
        or base.isMenuOpened == true or base.isAnySpecialMenuOpened == true
    if U.valid(menu) then
        pcall(function()
            local setGame = U.field(menu, 'F_SetInput_Game')
            if type(setGame) == 'function' then menu:F_SetInput_Game() end
        end)
        if before.menuOpened ~= (base.isMenuOpened == true) then
            pcall(function() menu.isMenuOpened = base.isMenuOpened == true end)
        end
        if before.special ~= (base.isAnySpecialMenuOpened == true) then
            pcall(function() menu.isAnySpecialMenuOpened = base.isAnySpecialMenuOpened == true end)
        end
        if not menuOpen then
            pcall(function() menu.isUiMode = preserveUi == true end)
        end
    end
    if not preserveUi then
        if type(U.forceGameplayInput) == 'function' then
            U.forceGameplayInput(controller)
        elseif U.valid(controller) then
            pcall(function() controller:SetShowMouseCursor(false) end)
            pcall(function() controller.bShowMouseCursor = false end)
            pcall(function() controller:SetIgnoreLookInput(false) end)
            pcall(function() controller:SetIgnoreMoveInput(false) end)
        end
    end
    local _, _, after = readInputState()
    log(string.format('input restore (%s): cursor %s->%s menuUi %s->%s special %s->%s '
        .. 'menuOpened %s->%s menuOpen=%s chat=%s lookIgnored %s->%s',
        tostring(reason), tostring(before.cursor), tostring(after.cursor),
        tostring(before.menuUi), tostring(after.menuUi),
        tostring(before.special), tostring(after.special),
        tostring(before.menuOpened), tostring(after.menuOpened),
        tostring(menuOpen), tostring(after.chatOpen),
        tostring(before.lookIgnored), tostring(after.lookIgnored)))
    return preserveUi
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
    local baseline = snapshotMenuInput()
    if not isInViewport(widget) then
        local okAdd, errAdd = pcall(function() widget:AddToViewport(10) end)
        if not okAdd then return false, 'Could not open the weapon shop: ' .. tostring(errAdd) end
    else
        -- The game/NPC already opened the shop; any special-menu flag currently
        -- set belongs to the shop and must be released when it closes.
        baseline = { isMenuOpened = false, isAnySpecialMenuOpened = false }
    end
    shopBaseline = baseline
    restoreUntil = 0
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
    local baseline = shopBaseline
    shopBaseline = nil
    local preserve = applyRestore(baseline, 'shop-close')
    if not preserve then restoreUntil = os.clock() + 1.5 end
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
    if U.valid(widget) and isInViewport(widget) then
        -- A widget opened through the lobby NPC is already on screen; F2 should
        -- close it and clear the stale special-menu flag, not "reopen" it.
        shopWidget = widget
        shopVisible = true
        shopBaseline = { isMenuOpened = false, isAnySpecialMenuOpened = false }
        restoreUntil = 0
        log('adopted open shop')
        return M.close()
    end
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
    if not shopVisible then
        if restoreUntil > 0 then
            if os.clock() >= restoreUntil then
                restoreUntil = 0
            else
                local controller, _, state = readInputState()
                local menuOpen = menuVisible()
                -- Only re-apply when no real UI owns input now; never clear a
                -- native menu the player opened after the shop closed.
                if U.valid(controller) and not menuOpen and not state.chatOpen
                    and not state.special and not state.menuOpened then
                    if state.cursor or state.menuUi or state.lookIgnored then
                        applyRestore({ isMenuOpened = false, isAnySpecialMenuOpened = false }, 'post-close')
                    end
                end
            end
        end
        return
    end
    if not U.valid(shopWidget) or not isInViewport(shopWidget) then
        log('shop closed by game')
        shopWidget = nil
        shopVisible = false
        local baseline = shopBaseline
        shopBaseline = nil
        local preserve = applyRestore(baseline, 'shop-closed-by-game')
        if not preserve then restoreUntil = os.clock() + 1.5 end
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
