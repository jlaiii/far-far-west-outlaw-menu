-- Outlaw Menu - refresh the in-game stats HUD after a value change.
-- The current HUD owns a UI_Equipment_PlayerStats child. Its F_Update* and
-- F_Refresh functions read inventory state and refresh the labels; Gold/Souls
-- TextBlocks are still updated directly as a fallback if the functions do not
-- take effect.
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')

local H = {}

-- Stats widget refresh functions verified on the live 0.4.0.2 build. Every
-- call is zero-arg and individually pcall-guarded so one missing/renamed
-- function never blocks the rest.
local REFRESH_FUNCTIONS = {
    'F_UpdateGold',
    'F_UpdateSouls',
    'F_UpdateTickets',
    'F_UpdateFishcoins',
    'F_UpdateQuestTokens',
    'F_UpdateBlueprints',
    'F_UpdateEventCurrency',
    'F_UpdateLevel',
    'F_UpdatePrestige',
    'F_UpdateVisibilities',
    'F_Refresh',
}
local PROGRESS_FUNCTIONS = {
    'F_UpdateLevel',
    'F_UpdateTickets',
    'F_UpdateBlueprints',
    'F_UpdateQuestTokens',
    'F_UpdateEventCurrency',
    'F_UpdateFishcoins',
    'F_UpdatePrestige',
    'F_Refresh',
}

-- UE4SS exposes reflected UFunctions as callable userdata/table wrappers, so
-- type(value) is not reliably 'function'.
local function isCallable(value)
    if type(value) == 'function' then return true end
    if value == nil or not U.usable(value) then return false end
    local meta = getmetatable(value)
    if type(meta) == 'table' and meta.__call ~= nil then return true end
    local ok, className = pcall(function()
        local class = value:GetClass()
        if not class then return nil end
        local okName, name = pcall(function() return class:GetFName():ToString() end)
        return okName and name or nil
    end)
    return ok and className == 'Function'
end

local function runUpdateFunctions(stats, names, record)
    for _, name in ipairs(names) do
        local fn = U.field(stats, name)
        if isCallable(fn) then
            local ok, err = pcall(fn, stats)
            if ok then
                record.calls = record.calls + 1
                record.functions[#record.functions + 1] = name
            else
                record.errors[#record.errors + 1] = name .. ': ' .. tostring(err)
            end
        end
    end
end

local function newRecord()
    return { calls = 0, functions = {}, errors = {} }
end

-- The stats widget caches (cacheGold/cacheTickets/cacheFishcoins/...) are only
-- repopulated when BPFL_PlayerDatas_C.F_RefreshInventoryCache(gi) runs before
-- the widget's F_Update*/F_Refresh calls. Verified live via DevTest invrefresh.
local INVENTORY_CACHE_LIBRARY = '/Game/Gamework/BPFL_PlayerDatas.BPFL_PlayerDatas_C'

local function refreshInventoryCache()
    local gi
    local okGi, value = pcall(function() return UEHelpers.GetGameInstance() end)
    if okGi then gi = value end
    if not U.valid(gi) then return false, 'game instance unavailable' end
    if type(StaticFindObject) ~= 'function' then return false, 'StaticFindObject unavailable' end
    local okLib, lib = pcall(StaticFindObject, INVENTORY_CACHE_LIBRARY)
    if not okLib or not U.valid(lib) then return false, 'BPFL_PlayerDatas unavailable' end
    local okCdo, cdo = pcall(function() return lib:GetCDO() end)
    if not okCdo or not U.valid(cdo) then return false, 'BPFL_PlayerDatas CDO unavailable' end
    -- Proven live invocation pattern (DevTest invrefresh): cdo:F_RefreshInventoryCache(gi).
    local ok, err = pcall(function() cdo:F_RefreshInventoryCache(gi) end)
    if ok then return true end
    local fn = U.field(cdo, 'F_RefreshInventoryCache')
    if isCallable(fn) then
        local ok2, err2 = pcall(fn, cdo, gi)
        if ok2 then return true end
        return false, tostring(err2)
    end
    return false, tostring(err)
end

local function widgetText(widget)
    if not U.valid(widget) then return nil end
    local ok, value = pcall(function() return widget:GetPropertyValue('Text') end)
    if ok and value ~= nil then
        local text = U.text(value)
        if type(text) == 'string' then return text end
    end
    local ok2, value2 = pcall(function() return widget:GetText() end)
    if ok2 and value2 ~= nil then
        local text = U.text(value2)
        if type(text) == 'string' then return text end
    end
    return nil
end

local function setWidgetText(widget, value)
    if not U.valid(widget) then return false end
    local ok, text = pcall(function() return FText(value) end)
    if not ok or text == nil then return false end
    if pcall(function() widget:SetText(text) end) then return true end
    if pcall(function() widget:F_SetText(text) end) then return true end
    return false
end

local function classIs(widget, suffix)
    local ok, name = pcall(function() return widget:GetClass():GetFullName() end)
    return ok and type(name) == 'string' and name:find(suffix, 1, true) ~= nil
end

local function walkWidgets(root, depth, visit)
    if root == nil or depth > 16 then return end
    if not U.valid(root) then return end
    visit(root)
    local okCount, count = pcall(function() return root:GetChildrenCount() end)
    if not okCount or type(count) ~= 'number' or count <= 0 then return end
    for index = 0, count - 1 do
        local okChild, child = pcall(function() return root:GetChildAt(index) end)
        if okChild and child ~= nil then
            pcall(function() local value = child:get(); if value ~= nil then child = value end end)
            walkWidgets(child, depth + 1, visit)
        end
    end
end

local function getHudRoot()
    local gameInstance = UEHelpers.GetGameInstance()
    if not U.valid(gameInstance) then return nil end
    local ui = U.field(gameInstance, 'refUiPlayer')
    if not U.valid(ui) then return nil end
    local tree = U.field(ui, 'WidgetTree')
    if not U.usable(tree) then return nil end
    return U.field(tree, 'RootWidget'), ui
end

local function findStatsWidgets()
    local results = {}
    local root, ui = getHudRoot()
    if root then
        walkWidgets(root, 0, function(widget)
            if classIs(widget, 'UI_Equipment_PlayerStats_C') then
                results[#results + 1] = widget
            end
        end)
    end
    if #results == 0 and U.valid(ui) then
        local uiName = U.text(ui:GetFullName())
        if uiName ~= '' then
            for _, widget in ipairs(FindAllOf('UI_Equipment_PlayerStats_C') or {}) do
                if U.valid(widget) and U.text(widget:GetFullName()):find(uiName, 1, true) then
                    results[#results + 1] = widget
                end
            end
        end
    end
    if #results == 0 then
        -- Mission HUDs are not always children of refUiPlayer. As a final
        -- fallback, update every live (transient) stats widget. Class
        -- templates live under /Game and are intentionally left untouched.
        for _, widget in ipairs(FindAllOf('UI_Equipment_PlayerStats_C') or {}) do
            if U.valid(widget) and U.text(widget:GetFullName()):find('/Engine/Transient', 1, true) then
                results[#results + 1] = widget
            end
        end
    end
    return results, ui
end

-- The lookup walks the HUD widget tree (and can fall back to FindAllOf); it
-- was repeated for every refresh and twice per resource click. Keep the last
-- valid widget list for a short time and revalidate it before use.
local statsCache = { widgets = {}, at = -100, ui = nil, ttl = 1.0 }

function H.invalidateCache()
    statsCache.widgets = {}
    statsCache.ui = nil
    statsCache.at = -100
end

local function statsWidgets(force)
    local now = os.clock()
    if not force and statsCache.at >= 0 then
        local age = now - statsCache.at
        if age >= 0 and age < statsCache.ttl then
            local validAll = true
            for _, widget in ipairs(statsCache.widgets) do
                if not U.valid(widget) then validAll = false; break end
            end
            if validAll then return statsCache.widgets, statsCache.ui end
        end
    end
    local widgets, ui = findStatsWidgets()
    statsCache.widgets, statsCache.ui, statsCache.at = widgets, ui, now
    return widgets, ui
end

-- One widget lookup, one inventory-cache refresh and one update pass for gold,
-- souls and every progress field (REFRESH_FUNCTIONS already contains every
-- PROGRESS_FUNCTIONS entry). Returns the same info shape as H.refresh.
function H.refreshAll(gold, souls)
    if not U.integer(gold) or not U.integer(souls) then
        return false, 'no valid values to display'
    end
    local widgets, ui = statsWidgets(false)
    if #widgets == 0 then
        return false, 'HUD stats widget was not found'
    end
    local cacheOk, cacheError = refreshInventoryCache()
    local goldTarget = U.formatNumber(gold) .. ' GOLD'
    local soulsTarget = U.formatNumber(souls) .. ' SOULS'
    local changed, refreshed, updateCalls = 0, 0, 0
    local results = {}
    for _, stats in ipairs(widgets) do
        local goldBlock = U.field(stats, 'GoldAmount')
        local soulBlock = U.field(stats, 'SoulAmount')
        local record = newRecord()
        runUpdateFunctions(stats, REFRESH_FUNCTIONS, record)
        refreshed = refreshed + 1
        updateCalls = updateCalls + record.calls
        local localChanged = false
        if U.valid(goldBlock) and widgetText(goldBlock) ~= goldTarget then
            if setWidgetText(goldBlock, goldTarget) then localChanged = true end
        end
        if U.valid(soulBlock) and widgetText(soulBlock) ~= soulsTarget then
            if setWidgetText(soulBlock, soulsTarget) then localChanged = true end
        end
        if localChanged then changed = changed + 1 end
        results[#results + 1] = {
            stats = U.text(stats:GetFullName()),
            gold = goldBlock and widgetText(goldBlock) or nil,
            souls = soulBlock and widgetText(soulBlock) or nil,
            directText = localChanged,
            calls = record.calls,
            functions = record.functions,
            errors = record.errors,
        }
    end
    return true, {
        widgetCount = #widgets,
        refreshCalls = refreshed,
        updateCalls = updateCalls,
        directText = changed,
        inventoryCacheRefreshed = cacheOk,
        inventoryCacheError = (not cacheOk) and cacheError or nil,
        results = results,
        hud = U.valid(ui) and U.text(ui:GetFullName()) or nil,
    }
end

function H.refresh(gold, souls)
    return H.refreshAll(gold, souls)
end

-- Refresh the progress-driven HUD fields (level, XP tickets, blueprints, quest
-- tokens, event currency, fishcoins, prestige) via the widget's own functions.
-- values is the PlayerProgress.state() snapshot, used only for result info.
function H.refreshProgress(values)
    local widgets, ui = statsWidgets(false)
    if #widgets == 0 then
        return false, 'HUD stats widget was not found'
    end
    local cacheOk, cacheError = refreshInventoryCache()
    local refreshed, updateCalls, levelChanges = 0, 0, 0
    local results = {}
    for _, stats in ipairs(widgets) do
        local levelBlock = U.field(stats, 'TextLevel')
        local levelBefore = widgetText(levelBlock)
        local record = newRecord()
        runUpdateFunctions(stats, PROGRESS_FUNCTIONS, record)
        refreshed = refreshed + 1
        updateCalls = updateCalls + record.calls
        local levelAfter = widgetText(levelBlock)
        local levelChanged = levelBefore ~= nil and levelAfter ~= nil and levelBefore ~= levelAfter
        if levelChanged then levelChanges = levelChanges + 1 end
        results[#results + 1] = {
            stats = U.text(stats:GetFullName()),
            levelBefore = levelBefore,
            levelAfter = levelAfter,
            levelChanged = levelChanged,
            calls = record.calls,
            functions = record.functions,
            errors = record.errors,
        }
    end
    local heroLevel, xpTickets
    if type(values) == 'table' then
        heroLevel = values.heroLevel
        if type(values.resources) == 'table' then
            for _, item in ipairs(values.resources) do
                if type(item) == 'table' and item.id == 'xpTickets' then
                    xpTickets = item.value
                    break
                end
            end
        end
    end
    return true, {
        widgetCount = #widgets,
        refreshCalls = refreshed,
        updateCalls = updateCalls,
        levelChanges = levelChanges,
        heroLevel = heroLevel,
        xpTickets = xpTickets,
        inventoryCacheRefreshed = cacheOk,
        inventoryCacheError = (not cacheOk) and cacheError or nil,
        results = results,
        hud = U.valid(ui) and U.text(ui:GetFullName()) or nil,
    }
end

return H
