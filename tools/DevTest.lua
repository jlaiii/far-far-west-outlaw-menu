-- LOCAL TEST ONLY. Do not package this file in the release.
local S = ...
local U = _G.OutlawMenuUtil
local path = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/')
local dir = path:match('^(.*)/') or '.'
local commandPath = dir .. '/../test-command.txt'

local function readCommand()
    local handle = io.open(commandPath, 'r')
    if not handle then return nil end
    local text = handle:read('*a')
    handle:close()
    if text == S.__devLastCommand then return nil end
    S.__devLastCommand = text
    return text:match('^%s*(.-)%s*$')
end

-- v0.5.26 dev bridge: optional "@<id>|<command>" writes a per-command result
-- file (test-result.txt) and a periodic status snapshot (test-status.txt) so
-- tools/devctl.py can talk to a running game in the background without
-- stealing window focus or clicking coordinates.
local DevBridge = (function()
local classMembers, probeValueText
local resultPath = dir .. '/../test-result.txt'
local statusPath = dir .. '/../test-status.txt'

local function devTrim(value)
    return tostring(value or ''):match('^%s*(.-)%s*$') or ''
end

local function devOneLine(value, maxLen)
    local text = tostring(value or ''):gsub('[\r\n\t]+', ' ')
    if maxLen and #text > maxLen then text = text:sub(1, maxLen) .. '...' end
    return text
end

local function devWriteFile(path, content)
    local ok, handle = pcall(io.open, path, 'w')
    if not ok or not handle then return false end
    pcall(function()
        handle:write(content or '')
        handle:close()
    end)
    return true
end

local function devParseCommand(raw)
    local text = devTrim(raw)
    local id, cmd = text:match('^@([%w_%-]+)|(.*)$')
    if id then return devTrim(cmd), id end
    return text, nil
end

local function devWriteResult(id, cmd, ok, err, seconds)
    if not id then return end
    local lines = {
        'id=' .. devOneLine(id),
        'command=' .. devOneLine(cmd),
        'ok=' .. (ok and '1' or '0'),
        'error=' .. devOneLine(err or ''),
        'ms=' .. string.format('%.0f', (tonumber(seconds) or 0) * 1000),
        'at=' .. tostring(os.time()),
    }
    devWriteFile(resultPath, table.concat(lines, '\n') .. '\n')
end

local function devPawnInfo()
    local controller, pawn
    local okState, st = pcall(S.Noclip.state)
    if okState and type(st) == 'table' then
        controller = st.controller
        pawn = st.pawn
    end
    if not U.valid(pawn) and U.valid(controller) then pawn = U.field(controller, 'Pawn') end
    local pawnName = U.valid(pawn) and U.text(pawn:GetFullName()) or ''
    local world = ''
    if U.valid(pawn) then
        local okW, w = pcall(function() return pawn:GetWorld() end)
        if okW and U.valid(w) then world = U.text(w:GetFullName()) end
    end
    if world == '' and U.valid(controller) then
        local okW, w = pcall(function() return controller:GetWorld() end)
        if okW and U.valid(w) then world = U.text(w:GetFullName()) end
    end
    local inLobby = pawnName:find('BP_Player_Lobby', 1, true) ~= nil
    local inMission = pawnName:find('BP_Player_C', 1, true) ~= nil
        and world ~= '' and not world:find('L_Lobby', 1, true) and not world:find('TitleScreen', 1, true)
    return {
        controller = controller, pawn = pawn, pawnName = pawnName, world = world,
        inLobby = inLobby, inMission = inMission,
    }
end

local fastBoot = { active = false, started = 0, deadline = 0, lastAt = 0, clicks = 0, handle = nil }
local fastMission = { active = false, started = 0, deadline = 0, phase = 'idle', lastAt = 0, handle = nil, prepareAt = 0 }
local fastSaloon = { active = false, started = 0, deadline = 0, lastAt = 0, handle = nil }

local function devWriteStatus()
    local info = devPawnInfo()
    local lines = {
        'ready=1',
        'time=' .. tostring(os.time()),
        'pawn=' .. devOneLine(info.pawnName),
        'world=' .. devOneLine(info.world),
        'inLobby=' .. (info.inLobby and '1' or '0'),
        'inMission=' .. (info.inMission and '1' or '0'),
        'menu=' .. (S.visible == true and '1' or '0'),
        'startupError=' .. devOneLine(S.startupError or ''),
        'fastboot=' .. (fastBoot.active and '1' or '0'),
        'fastmission=' .. (fastMission.active and '1' or '0'),
        'fastmissionPhase=' .. devOneLine(fastMission.phase or ''),
        'fastsaloon=' .. (fastSaloon.active and '1' or '0'),
    }
    devWriteFile(statusPath, table.concat(lines, '\n') .. '\n')
end

local function liveWidgetList(className)
    local transient, fallback = {}, {}
    for _, w in ipairs(FindAllOf(className) or {}) do
        if U.valid(w) then
            local full = U.text(w:GetFullName())
            if not full:find('Default__', 1, true) then
                if full:find('/Engine/Transient', 1, true) then
                    transient[#transient + 1] = w
                elseif not full:find(':WidgetTree', 1, true) then
                    fallback[#fallback + 1] = w
                end
            end
        end
    end
    if #transient > 0 then return transient end
    return fallback
end

local function firstLiveWidget(className)
    return liveWidgetList(className)[1]
end

local function widgetIsVisible(w)
    if not U.valid(w) then return false end
    local ok, value = pcall(function() return w:IsVisible() end)
    if ok and value == true then return true end
    local ok2, visibility = pcall(function() return w:GetVisibility() end)
    if ok2 and visibility ~= nil then
        local text = tostring(visibility)
        return text == '0' or text == 'Visible'
    end
    return false
end

local function firstVisibleWidget(className)
    for _, w in ipairs(liveWidgetList(className)) do
        if widgetIsVisible(w) then return w end
    end
    return nil
end

local function widgetLabel(w)
    if not U.valid(w) then return '' end
    for _, field in ipairs({ 'TextBlock_Text', 'TextBlock', 'ButtonText', 'Label', 'Name' }) do
        local child = U.field(w, field)
        if U.valid(child) then
            local ok, value = pcall(function() return child:GetText() end)
            if ok and value ~= nil then
                local text = devTrim(U.text(value))
                if text ~= '' then return text end
            end
        end
    end
    local ok, value = pcall(function() return w:GetText() end)
    if ok and value ~= nil then return devTrim(U.text(value)) end
    return ''
end

local function clickWidget(w)
    if not U.valid(w) then return false, 'invalid widget' end
    local button = U.field(w, 'Button_Tab')
    if not U.valid(button) then button = U.field(w, 'ButtonMain') end
    -- Do NOT broadcast disp_Click with no arguments: its bound handler expects
    -- (ID:int, Wildcard:FName) and a no-arg broadcast crashed UE4SS on
    -- 2027-01-01. Use the template's own functions/delegates instead.
    local fn = U.field(w, 'F_ClickButton')
    if fn ~= nil and not tostring(fn):match('^TrivialObject:') then
        local ok = pcall(fn, w, button or w)
        if ok then return true, 'F_ClickButton(button)' end
        ok = pcall(fn, w)
        if ok then return true, 'F_ClickButton' end
    end
    local releaseFn = U.field(w, 'F_ReleaseButton')
    if releaseFn ~= nil and not tostring(releaseFn):match('^TrivialObject:') then
        local ok = pcall(releaseFn, w)
        if ok then return true, 'F_ReleaseButton' end
    end
    if U.valid(button) then
        local ok = pcall(function() button.OnReleased:Broadcast() end)
        if ok then return true, 'OnReleased.Broadcast' end
        local ok2 = pcall(function() button.OnClicked:Broadcast() end)
        if ok2 then return true, 'OnClicked.Broadcast' end
    end
    return false, 'no click handler'
end

local function findTemplateWidget(substr)
    local needle = tostring(substr or ''):lower()
    for _, w in ipairs(FindAllOf('UI_Template_LargeButton_C') or {}) do
        if U.valid(w) then
            local full = U.text(w:GetFullName())
            if not full:find('Default__', 1, true) and full:lower():find(needle, 1, true) then return w end
        end
    end
    return nil
end

local function clickContainerField(containerClass, fieldName)
    local container = firstLiveWidget(containerClass)
    if not container then return false, 'container missing' end
    local child = U.field(container, fieldName)
    if not U.valid(child) then
        child = findTemplateWidget(fieldName)
    end
    if not U.valid(child) then return false, 'child missing' end
    local ok, how = clickWidget(child)
    return ok, how, U.text(child:GetFullName())
end

local function stopFastTask(state, label, reason)
    if state.handle ~= nil then
        pcall(CancelDelayedAction, state.handle)
        state.handle = nil
    end
    state.active = false
    state.phase = 'idle'
    if state.started and state.started > 0 then
        S.log(string.format('DevTest %s: %s (%.2fs)', label, reason, os.clock() - state.started))
    end
end

local function fastBootStep()
    local info = devPawnInfo()
    if info.inLobby or info.inMission then stopFastTask(fastBoot, 'fastboot', 'done'); return end
    local now = os.clock()
    if now >= fastBoot.deadline then stopFastTask(fastBoot, 'fastboot', 'timeout'); return end
    if now - fastBoot.lastAt < 0.8 then return end
    local welcome = firstVisibleWidget('UI_Menu_Container_WelcomeScreen_C')
    if welcome then
        local ok, how = clickWidget(U.field(welcome, 'UI_Template_Accept'))
        fastBoot.lastAt = now
        if ok then
            fastBoot.clicks = fastBoot.clicks + 1
            S.log('DevTest fastboot: clicked welcome accept via ' .. tostring(how))
        else
            S.log('DevTest fastboot: welcome click failed: ' .. tostring(how))
        end
        return
    end
    local title = firstVisibleWidget('UI_Menu_Container_TitleScreen_C')
    if title then
        local btn = U.field(title, 'UI_Template_CreateSession')
        if not U.valid(btn) then btn = findTemplateWidget('UI_Template_CreateSession') end
        local ok, how = clickWidget(btn)
        fastBoot.lastAt = now
        if ok then
            fastBoot.clicks = fastBoot.clicks + 1
            S.log('DevTest fastboot: clicked Create Session via ' .. tostring(how))
        else
            S.log('DevTest fastboot: Create Session click failed: ' .. tostring(how))
        end
        return
    end
    local createSession = firstVisibleWidget('UI_Menu_Container_CreateSession_C')
    if createSession then
        -- Offline/LAN hosts a local session and skips public matchmaking.
        local btn = U.field(createSession, 'UI_Template_LAN')
            or U.field(createSession, 'UI_Template_WorldwidePrivate')
        local ok, how = clickWidget(btn)
        fastBoot.lastAt = now
        if ok then
            fastBoot.clicks = fastBoot.clicks + 1
            S.log('DevTest fastboot: clicked Offline/LAN via ' .. tostring(how))
        else
            S.log('DevTest fastboot: Offline/LAN click failed: ' .. tostring(how))
        end
        return
    end
end

local function startFastBoot(timeout)
    if fastBoot.active then S.log('DevTest fastboot: already active'); return end
    fastBoot.active = true
    fastBoot.started = os.clock()
    fastBoot.deadline = fastBoot.started + (tonumber(timeout) or 25)
    fastBoot.lastAt = 0
    fastBoot.clicks = 0
    S.log('DevTest fastboot: start')
    fastBoot.handle = LoopInGameThreadWithDelay(120, function()
        if not fastBoot.active then return end
        local ok, err = pcall(fastBootStep)
        if not ok then
            S.log('DevTest fastboot: step error: ' .. tostring(err))
            stopFastTask(fastBoot, 'fastboot', 'error')
        end
    end)
end

local function fastSaloonStep()
    local info = devPawnInfo()
    if info.inLobby then stopFastTask(fastSaloon, 'fastsaloon', 'done'); return end
    local now = os.clock()
    if now >= fastSaloon.deadline then stopFastTask(fastSaloon, 'fastsaloon', 'timeout'); return end
    if now - fastSaloon.lastAt < 0.5 then return end
    fastSaloon.lastAt = now
    if not info.inMission then
        -- On the title screen there is nothing to return from; bootstrap instead.
        stopFastTask(fastSaloon, 'fastsaloon', 'not in mission; use fastboot')
        return
    end
    local cm = S.CheatMenu
    if cm ~= nil and type(cm.returnToLobby) == 'function' then
        local ok, err = pcall(cm.returnToLobby)
        S.log('DevTest fastsaloon: returnToLobby ok=' .. tostring(ok) .. ' msg=' .. tostring(err or ''))
    else
        S.log('DevTest fastsaloon: CheatMenu.returnToLobby unavailable')
        stopFastTask(fastSaloon, 'fastsaloon', 'unavailable')
    end
end

local function startFastSaloon(timeout)
    if fastSaloon.active then S.log('DevTest fastsaloon: already active'); return end
    fastSaloon.active = true
    fastSaloon.started = os.clock()
    fastSaloon.deadline = fastSaloon.started + (tonumber(timeout) or 30)
    fastSaloon.lastAt = 0
    S.log('DevTest fastsaloon: start')
    fastSaloon.handle = LoopInGameThreadWithDelay(200, function()
        if not fastSaloon.active then return end
        local ok, err = pcall(fastSaloonStep)
        if not ok then
            S.log('DevTest fastsaloon: step error: ' .. tostring(err))
            stopFastTask(fastSaloon, 'fastsaloon', 'error')
        end
    end)
end

local CONTRACT_FIELDS = {
    'Contract_Woodlands_A', 'Contract_Woodlands_B',
    'Contract_Canyon_A', 'Contract_Canyon_B',
    'Contract_FarWest_A', 'Contract_FarWest_B',
    'Contract_Desert_A', 'Contract_Desert_B',
    'Contract_Area41_A', 'Contract_Area41_B',
    'Contract_Redwood_A', 'Contract_Redwood_B',
    'Contract_JungleA', 'Contract_JungleB',
    'Contract_Hellfire_A', 'Contract_Hellfire_B',
    'Contract_FarFarNorth_A', 'Contract_FarFarNorth_B',
}

local function fastMissionStep()
    local info = devPawnInfo()
    if info.inMission then stopFastTask(fastMission, 'fastmission', 'done'); return end
    local now = os.clock()
    if now >= fastMission.deadline then
        stopFastTask(fastMission, 'fastmission', 'timeout phase=' .. tostring(fastMission.phase))
        return
    end
    local phase = fastMission.phase
    if phase == 'boot' then
        if info.inLobby then
            fastMission.phase = 'prepare'
            fastMission.lastAt = 0
            S.log('DevTest fastmission: lobby ready, preparing map')
            return
        end
        if not fastBoot.active then startFastBoot(math.max(8, math.min(30, fastMission.deadline - now))) end
        return
    end
    if phase == 'prepare' then
        if not info.inLobby then fastMission.phase = 'boot'; return end
        if now - fastMission.lastAt < 0.35 then return end
        fastMission.lastAt = now
        local pawn = info.pawn
        local fn = U.valid(pawn) and U.field(pawn, 'F_StartMissionPreparation') or nil
        if fn ~= nil and not tostring(fn):match('^TrivialObject:') then
            local ok, err = pcall(fn, pawn)
            S.log('DevTest fastmission: F_StartMissionPreparation ok=' .. tostring(ok) .. ' err=' .. tostring(err or ''))
        else
            S.log('DevTest fastmission: F_StartMissionPreparation unavailable')
        end
        fastMission.phase = 'map'
        fastMission.attempted = 0
        return
    end
    if phase == 'map' then
        local screen = firstVisibleWidget('UI_StartMission_C')
        if not screen then
            if now - fastMission.lastAt > 4.0 and info.inLobby then
                fastMission.phase = 'prepare'
                fastMission.lastAt = 0
            end
            return
        end
        if fastMission.selectedField == nil then
            if now - fastMission.lastAt < 0.4 then return end
            fastMission.lastAt = now
            local fields = fastMission.fields or CONTRACT_FIELDS
            local chosen, chosenWidget, chosenVisible = nil, nil, nil
            -- Prefer a visible contract matching the requested filter, then
            -- fall back to any visible contract (contracts are randomized per map).
            for pass = 1, 2 do
                for _, field in ipairs(fields) do
                    local target = U.field(screen, field)
                    if U.valid(target) and widgetIsVisible(target) then
                        chosen, chosenWidget, chosenVisible = field, target, true
                        break
                    end
                end
                if chosen then break end
                fields = CONTRACT_FIELDS
            end
            if not chosen then
                S.log('DevTest fastmission: no visible contract widget on map yet')
                return
            end
            local ok, how = clickWidget(chosenWidget)
            S.log('DevTest fastmission: select ' .. tostring(chosen) .. ' ok=' .. tostring(ok)
                .. ' how=' .. tostring(how))
            if ok then
                fastMission.selectedField = chosen
                fastMission.selectedAt = now
                fastMission.lastAt = now
            end
            return
        end
        -- Give the Wanted panel one animation beat, then press Start Mission.
        if now - fastMission.lastAt < 0.55 then return end
        local startFn = U.field(screen, 'F_ClickStartButton')
        if startFn ~= nil then
            local ok, err = pcall(startFn, screen)
            S.log('DevTest fastmission: selected ' .. tostring(fastMission.selectedField)
                .. ', F_ClickStartButton ok=' .. tostring(ok) .. ' err=' .. tostring(err or ''))
        end
        fastMission.phase = 'loading'
        fastMission.lastAt = now
        return
    end
    if phase == 'loading' then
        -- If the map is still open with a confirmed selection, retry the start
        -- button once every 4 s; otherwise wait for the level stream.
        if info.inLobby and now - fastMission.lastAt > 5.0 then
            local screen = firstVisibleWidget('UI_StartMission_C')
            if screen and fastMission.selectedField ~= nil then
                local startFn = U.field(screen, 'F_ClickStartButton')
                if startFn ~= nil then
                    pcall(startFn, screen)
                    S.log('DevTest fastmission: retried F_ClickStartButton')
                end
                fastMission.lastAt = now
            end
        end
        return
    end
end

local function startFastMission(timeout, filter)
    if fastMission.active then S.log('DevTest fastmission: already active'); return end
    if S.visible then pcall(S.closeMenu) end
    fastMission.active = true
    fastMission.started = os.clock()
    fastMission.deadline = fastMission.started + (tonumber(timeout) or 120)
    fastMission.phase = 'boot'
    fastMission.lastAt = 0
    fastMission.attempted = 0
    fastMission.selectedField = nil
    fastMission.selectedAt = 0
    fastMission.selected = nil
    local wanted = tostring(filter or ''):lower()
    local fields = {}
    for _, field in ipairs(CONTRACT_FIELDS) do
        local lower = field:lower()
        if wanted == '' or wanted == 'any' or lower:find(wanted, 1, true) then fields[#fields + 1] = field end
    end
    if #fields == 0 then fields = CONTRACT_FIELDS end
    fastMission.fields = fields
    S.log('DevTest fastmission: start filter=' .. (wanted ~= '' and wanted or 'any')
        .. ' candidates=' .. #fields)
    fastMission.handle = LoopInGameThreadWithDelay(150, function()
        if not fastMission.active then return end
        local ok, err = pcall(fastMissionStep)
        if not ok then
            S.log('DevTest fastmission: step error: ' .. tostring(err))
            stopFastTask(fastMission, 'fastmission', 'error')
        end
    end)
end

local function uiWidgetsCommand(arg)
    local className, filter = tostring(arg or ''):match('^([^:]+):?(.*)$')
    if not className or className == '' then
        S.log('DIAG uiwidgets usage: uiwidgets:<WidgetClass>[:textFilter]')
        return
    end
    local list = liveWidgetList(className)
    S.log('DIAG uiwidgets class=' .. className .. ' live=' .. #list)
    local shown = 0
    for _, w in ipairs(list) do
        if shown < 12 then
            shown = shown + 1
            S.log('DIAG uiwidgets[' .. shown .. '] ' .. U.text(w:GetFullName()))
            local tree = U.field(w, 'WidgetTree')
            local all = tree and U.field(tree, 'AllWidgets')
            if all ~= nil then
                local idx = 0
                pcall(function()
                    U.each(all, function(child)
                        if U.valid(child) and idx < 140 then
                            local text = widgetLabel(child)
                            if filter == '' or text:lower():find(filter:lower(), 1, true) ~= nil
                                or U.text(child:GetFullName()):lower():find(filter:lower(), 1, true) ~= nil then
                                idx = idx + 1
                                local okV, vis = pcall(function() return child:IsVisible() end)
                                S.log('DIAG uiwidgets  child ' .. idx .. ' ' .. U.text(child:GetClass():GetFullName())
                                    .. ' text="' .. text .. '" visible=' .. tostring(okV and vis or '?')
                                    .. ' ' .. U.text(child:GetFullName()))
                            end
                        end
                    end)
                end)
            end
            local props = classMembers(w, 'property', filter ~= '' and filter or 'Template,Button,Start,Mission,Contract,Create,Accept,Session')
            if #props > 0 then
                local parts = {}
                for _, prop in ipairs(props) do
                    local val = probeValueText(w, prop.name)
                    if val ~= nil then parts[#parts + 1] = prop.name .. '=' .. val end
                end
                if #parts > 0 then
                    S.log('DIAG uiwidgets  props: ' .. table.concat(parts, ' | '))
                end
            end
        end
    end
end

local function uiClickCommand(arg)
    local className, fieldName = tostring(arg or ''):match('^([^:]+):?(.*)$')
    if not className or className == '' then
        S.log('DIAG uiclick usage: uiclick:<WidgetClass>:<fieldOrTemplateName>')
        return
    end
    local ok, how, full = clickContainerField(className, fieldName)
    S.log('DIAG uiclick ' .. className .. ' -> ' .. tostring(fieldName)
        .. ' ok=' .. tostring(ok) .. ' how=' .. tostring(how) .. ' target=' .. tostring(full))
end

-- uiinvoke:<containerClass>:<fieldName>:<method>[:<argMode>]
-- Calls container:method([child or container field]) on the first visible live
-- widget. argMode: none | child | child.button | field:<name>. Used by dev
-- automation for UI screens whose handlers are custom UMG events.
local function uiInvokeCommand(arg)
    local className, fieldName, methodName, argMode = tostring(arg or ''):match('^([^:]+):([^:]*):([%w_]+):?(.*)$')
    if not className or methodName == '' then
        S.log('DIAG uiinvoke usage: uiinvoke:<class>:<field>:<method>[:child|child.button|field:<name>]')
        return
    end
    local container = firstVisibleWidget(className) or firstLiveWidget(className)
    if not U.valid(container) then
        S.log('DIAG uiinvoke ' .. className .. ': no live widget')
        return
    end
    local child = fieldName ~= '' and U.field(container, fieldName) or nil
    local args = {}
    if argMode == 'child' then
        args[1] = child
    elseif argMode == 'child.button' then
        local c = child
        if U.valid(c) then
            local b = U.field(c, 'Button_Contract') or U.field(c, 'Button_Tab') or U.field(c, 'ButtonMain')
            if U.valid(b) then args[1] = b else args[1] = c end
        end
    elseif argMode:match('^field:(.+)$') then
        args[1] = U.field(container, argMode:match('^field:(.+)$'))
    end
    local fn = U.field(container, methodName)
    if fn == nil or tostring(fn):match('^TrivialObject:') then
        S.log('DIAG uiinvoke ' .. className .. '.' .. methodName .. ': not callable')
        return
    end
    local results = { pcall(fn, container, args[1]) }
    S.log('DIAG uiinvoke ' .. className .. ':' .. fieldName .. '.' .. methodName
        .. ' argMode=' .. tostring(argMode) .. ' ok=' .. tostring(results[1])
        .. ' result=' .. tostring(results[2]) .. ' target=' .. U.text(container:GetFullName()))
end

return {
    parseCommand = devParseCommand,
    writeResult = devWriteResult,
    writeStatus = devWriteStatus,
    startFastBoot = startFastBoot,
    startFastSaloon = startFastSaloon,
    startFastMission = startFastMission,
    uiWidgetsCommand = uiWidgetsCommand,
    uiClickCommand = uiClickCommand,
    uiInvokeCommand = uiInvokeCommand,
    fastBoot = fastBoot,
    fastMission = fastMission,
    fastSaloon = fastSaloon,
}
end)()

local function matchesKeywords(name, keywords)
    if not keywords or keywords == '' then return true end
    local lower = name:lower()
    for keyword in keywords:gmatch('[^,]+') do
        if lower:find(keyword:lower(), 1, true) then return true end
    end
    return false
end

classMembers = function(object, kind, keywords)
    local result = {}
    if not U.valid(object) then return result end
    local class = object:GetClass()
    if not U.valid(class) then return result end
    pcall(function()
        local visit = function(item)
            local name = U.text(item:GetFullName())
            if #result < 200 and matchesKeywords(name, keywords) then
                result[#result + 1] = name
            end
        end
        if kind == 'function' then class:ForEachFunction(visit)
        elseif kind == 'property' then class:ForEachProperty(visit) end
    end)
    return result
end

local function logClass(object, label, propertyKeywords, functionKeywords)
    if not U.valid(object) then
        S.log('DIAG ' .. label .. ' = invalid')
        return
    end
    local class = object:GetClass()
    S.log('DIAG ' .. label .. ' = ' .. U.text(object:GetFullName()) .. ' class='
        .. tostring(U.valid(class) and class:GetFullName() or 'invalid'))
    S.log('DIAG ' .. label .. ' properties: '
        .. table.concat(classMembers(object, 'property', propertyKeywords), ' | '))
    S.log('DIAG ' .. label .. ' functions: '
        .. table.concat(classMembers(object, 'function', functionKeywords), ' | '))
end

local function getGameInstance()
    local data = S.Economy.read()
    return data and data.gameInstance or nil
end

local function liveInstance(className)
    local fallback
    for _, object in ipairs(FindAllOf(className) or {}) do
        local name = U.text(object:GetFullName())
        if not name:find('Default__', 1, true) then
            if name:find('/Engine/Transient', 1, true) or name:find('UI_PlayerLobby_C_', 1, true) then
                return object
            end
            fallback = fallback or object
        end
    end
    return fallback
end

local function uiInfo()
    local data, err = S.Economy.read()
    if not data then S.log('DIAG economy unavailable: ' .. tostring(err)); return end
    local gameInstance = data.gameInstance
    local keywords = 'gold,soul,money,currenc,update,refresh,wallet,hud,pick'
    logClass(U.field(gameInstance, 'refUiPlayer'), 'refUiPlayer', nil, keywords)
    logClass(FindFirstOf('BP_GameState_C'), 'GameState', keywords, keywords)
    logClass(FindFirstOf('BP_PlayerState_C'), 'PlayerState', keywords, keywords)
    logClass(gameInstance, 'GameInstance', keywords, keywords)
    logClass(FindFirstOf('BP_Manager_Menu_C'), 'MenuManager', keywords, nil)
    for _, className in ipairs({ 'UI_Equipment_PlayerStats_C', 'UI_PlayerInfos_C', 'UI_PlayerLobby_C' }) do
        local list = FindAllOf(className) or {}
        S.log('DIAG instances ' .. className .. ' count=' .. #list)
        for index = 1, math.min(#list, 6) do
            local functionKeywords = nil
            if className ~= 'UI_Equipment_PlayerStats_C' then
                functionKeywords = 'gold,soul,money,currenc,update,refresh,text,set,info'
            end
            logClass(list[index], className .. '#' .. index, nil, functionKeywords)
        end
    end
end

local function hudText()
    local blocks = FindAllOf('TextBlock') or {}
    S.log('DIAG textblock count=' .. #blocks)
    local hits = 0
    for _, block in ipairs(blocks) do
        local ok, value = pcall(function() return U.text(block:GetText()) end)
        if ok and type(value) == 'string' then
            local lower = value:lower()
            if value:find('999,999,999', 1, true) or value:find('9,999,999', 1, true)
                or lower:find('gold', 1, true) or lower:find('soul', 1, true) then
                hits = hits + 1
                if hits <= 40 then
                    S.log('DIAG textblock ' .. U.text(block:GetFullName()) .. ' = [' .. value .. ']')
                end
            end
        end
    end
    S.log('DIAG textblock hits=' .. hits)
end

local function callFirst(kind, functionName)
    local gameInstance = getGameInstance()
    local object
    if kind == 'gi' then object = gameInstance
    elseif kind == 'pawn' then object = S.Noclip.state().pawn
    elseif kind == 'ps' then object = FindFirstOf('BP_PlayerState_C')
    elseif kind == 'gs' then object = FindFirstOf('BP_GameState_C')
    elseif kind == 'ui' then object = gameInstance and U.field(gameInstance, 'refUiPlayer')
    elseif kind == 'infos' then object = FindFirstOf('UI_PlayerInfos_C')
    elseif kind == 'menu' then object = FindFirstOf('BP_Manager_Menu_C')
    elseif kind == 'lobby' then object = FindFirstOf('UI_PlayerLobby_C')
    elseif kind == 'stats' then object = liveInstance('UI_Equipment_PlayerStats_C')
    elseif kind == 'lobbylive' then object = liveInstance('UI_PlayerLobby_C')
    end
    if not U.valid(object) then S.log('DIAG call ' .. kind .. '.' .. functionName .. ': object invalid'); return end
    local fn = U.field(object, functionName)
    if not fn then S.log('DIAG call ' .. kind .. '.' .. functionName .. ': function missing'); return end
    local ok, err = pcall(fn, object)
    S.log('DIAG call ' .. kind .. '.' .. functionName .. ': ok=' .. tostring(ok) .. ' err=' .. tostring(err))
end

local function functionParams(kind, functionName)
    local gameInstance = getGameInstance()
    local object
    if kind == 'gi' then object = gameInstance
    elseif kind == 'ps' then object = FindFirstOf('BP_PlayerState_C')
    elseif kind == 'gs' then object = FindFirstOf('BP_GameState_C')
    elseif kind == 'stats' then object = liveInstance('UI_Equipment_PlayerStats_C')
    elseif kind == 'lobbylive' then object = liveInstance('UI_PlayerLobby_C')
    elseif kind == 'menu' then object = FindFirstOf('BP_Manager_Menu_C')
    elseif kind == 'pc' then object = S.Noclip.state().controller
    end
    if not U.valid(object) then S.log('DIAG params ' .. kind .. '.' .. functionName .. ': object invalid'); return end
    local fn = U.field(object, functionName)
    if not fn then S.log('DIAG params ' .. kind .. '.' .. functionName .. ': function missing'); return end
    local params = {}
    local ok, err = pcall(function()
        fn:ForEachProperty(function(prop)
            params[#params + 1] = U.text(prop:GetFullName())
        end)
    end)
    S.log('DIAG params ' .. kind .. '.' .. functionName .. ' (' .. #params .. '): '
        .. table.concat(params, ' | ') .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err))
end

local function visibilityInfo()
    local renderer = S.renderer
    if not renderer then S.log('DIAG vis: renderer unavailable'); return end
    local function getVisibility(object, method)
        if not U.valid(object) then return 'invalid' end
        local ok, value = pcall(function() return object:GetVisibility() end)
        if ok then return tostring(value) end
        local ok2, value2 = pcall(function() return U.field(object, 'Visibility') end)
        return ok2 and tostring(value2) or 'unknown'
    end
    S.log('DIAG vis renderer attached=' .. tostring(renderer.attached)
        .. ' host=' .. getVisibility(renderer.host)
        .. ' root=' .. getVisibility(renderer.root))
    local mouse = renderer.mouse
    if mouse then
        for id, entry in pairs(mouse.buttons) do
            S.log('DIAG vis ' .. id .. ' host=' .. getVisibility(entry.host)
                .. ' button=' .. getVisibility(entry.button)
                .. ' entryVisible=' .. tostring(entry.visible)
                .. ' enabled=' .. tostring(entry.enabled))
        end
    end
end

local function setZOrder(value)
    if not S.renderer then S.log('DIAG zorder: renderer unavailable'); return end
    S.renderer.options.zOrder = value
    if S.visible then S.closeMenu(); S.openMenu() end
    S.log('DIAG zorder set to ' .. tostring(value) .. '; reopened=' .. tostring(S.visible))
end

local function geometryInfo()
    local renderer = S.renderer
    if not renderer then S.log('DIAG geom: renderer unavailable'); return end
    local function geom(label, object)
        if not U.valid(object) then S.log('DIAG geom ' .. label .. ' = invalid'); return end
        local ok, geo = pcall(function() return object:GetCachedGeometry() end)
        if not ok or geo == nil then
            S.log('DIAG geom ' .. label .. ' cached unavailable ok=' .. tostring(ok) .. ' err=' .. tostring(geo))
            return
        end
        local function try(name)
            local good, value = pcall(function() return geo[name](geo) end)
            if good and type(value) == 'table' then
                return name .. '=(' .. tostring(value.X) .. ',' .. tostring(value.Y) .. ')'
            end
            return name .. '=' .. tostring(value)
        end
        S.log('DIAG geom ' .. label .. ': '
            .. try('GetAbsolutePosition') .. ' ' .. try('GetLocalSize') .. ' ' .. try('GetAbsoluteSize')
            .. ' raw=' .. U.text(tostring(geo)))
    end
    geom('host', renderer.host)
    geom('root', renderer.root)
    local mouse = renderer.mouse
    if mouse then
        local count = 0
        for id, entry in pairs(mouse.buttons) do
            if id == 'gold-preset-1' or id == 'toggleNoclip' then
                geom('host:' .. id, entry.host)
                geom('button:' .. id, entry.button)
                geom('label:' .. id, entry.label)
                count = count + 1
            end
        end
        S.log('DIAG geom sampled buttons=' .. count)
    end
end

local buttonHooks = {}
local function installButtonHooks()
    for _, name in ipairs({ 'SlateHandleClicked', 'SlateHandlePressed', 'SlateHandleReleased' }) do
        local path = '/Script/UMG.Button:' .. name
        if buttonHooks[path] then
            S.log('DIAG buttonhook ' .. name .. ' already installed')
        else
            local fn = StaticFindObject(path)
            if not U.valid(fn) then
                S.log('DIAG buttonhook ' .. name .. ': function not found')
            else
                local ok, pre, post = pcall(RegisterHook, path, function(context)
                    local object = context:get()
                    local id
                    local mouse = S.renderer and S.renderer.mouse
                    if mouse then
                        for buttonId, entry in pairs(mouse.buttons) do
                            if entry.button == object then id = buttonId end
                        end
                    end
                    S.log('DIAG BUTTON ' .. name .. ' object=' .. U.text(object and object:GetFullName() or 'nil')
                        .. ' id=' .. tostring(id or 'not-ours'))
                end)
                if ok and pre then
                    buttonHooks[path] = true
                    S.log('DIAG buttonhook ' .. name .. ' installed')
                else
                    S.log('DIAG buttonhook ' .. name .. ' failed ok=' .. tostring(ok) .. ' pre=' .. tostring(pre)
                        .. ' post=' .. tostring(post))
                end
            end
        end
    end
end

local function setAllVisibility(value)
    local renderer = S.renderer
    if not renderer then S.log('DIAG visall: renderer unavailable'); return end
    local paint = {
        host = function() renderer.host:SetVisibility(value) end,
        root = function() renderer.root:SetVisibility(value) end,
    }
    local mouse = renderer.mouse
    if mouse then
        for id, entry in pairs(mouse.buttons) do
            paint['host:' .. id] = function() entry.host:SetVisibility(value) end
            paint['button:' .. id] = function() entry.button:SetVisibility(value) end
            paint['label:' .. id] = function() entry.label:SetVisibility(value) end
        end
    end
    local failures = 0
    for label, apply in pairs(paint) do
        local ok, err = pcall(apply)
        if not ok then
            failures = failures + 1
            S.log('DIAG visall failure ' .. label .. ': ' .. tostring(err))
        end
    end
    local hostOk, hostValue = pcall(function() return renderer.host:GetVisibility() end)
    S.log('DIAG visall set=' .. tostring(value) .. ' failures=' .. tostring(failures)
        .. ' hostVisibility=' .. tostring(hostValue))
end

local function dumpValue(label, object, key)
    if not U.valid(object) then
        S.log('DIAG value ' .. label .. ' = invalid object')
        return
    end
    local ok, value = pcall(function() return object[key] end)
    if not ok then
        S.log('DIAG value ' .. label .. ' = ERROR ' .. tostring(value))
    elseif type(value) == 'string' or type(value) == 'number' or type(value) == 'boolean' then
        S.log('DIAG value ' .. label .. ' = ' .. tostring(value))
    else
        S.log('DIAG value ' .. label .. ' = <' .. type(value) .. '> ' .. U.text(tostring(value)))
    end
end

local function uiState()
    local menu = FindFirstOf('BP_Manager_Menu_C')
    if not U.valid(menu) then
        S.log('DIAG uistate: manager not found')
        return
    end
    local controller = S.Noclip.state().controller
    local properties = classMembers(menu, 'property', nil)
    S.log('DIAG menu properties (' .. #properties .. '): ' .. table.concat(properties, ' | '))
    S.log('DIAG menu functions: ' .. table.concat(classMembers(menu, 'function', nil), ' | '))
    for _, key in ipairs({ 'isUiMode', 'isMenuOpened', 'isAnySpecialMenuOpened', 'bIsUiMode',
        'isInGame', 'isGameInput', 'isInputUi', 'isChatOpen', 'isConfigMenuOpened', 'isInventoryOpened',
        'bIsMenuOpened', 'isPauseMenuOpened', 'currentMenu', 'ActiveWidget', 'isHudHidden' }) do
        dumpValue('menu.' .. key, menu, key)
    end
    for _, key in ipairs({ 'bShowMouseCursor', 'bEnableClickEvents', 'bEnableMouseOverEvents',
        'bEnableTouchEvents', 'bEnableTouchOverEvents', 'bForceFeedbackEnabled', 'bAutoManageActiveCameraTarget',
        'CurrentMouseCursor', 'DefaultMouseCursor', 'bShowMouseCursor', 'bIsMoveInputIgnored' }) do
        dumpValue('pc.' .. key, controller, key)
    end
    local gameInstance = getGameInstance()
    for _, key in ipairs({ 'refBpMenu', 'isUiMode', 'bIsUsingMouse', 'isUsingGamepad' }) do
        dumpValue('gi.' .. key, gameInstance, key)
    end
end

local function geometryFields(label, object)
    if not U.valid(object) then S.log('DIAG geofields ' .. label .. ' invalid'); return end
    local ok, geo = pcall(function() return object:GetCachedGeometry() end)
    if not ok or type(geo) ~= 'table' then
        S.log('DIAG geofields ' .. label .. ' unavailable ok=' .. tostring(ok) .. ' geo=' .. U.text(tostring(geo)))
        return
    end
    local parts = {}
    local function walk(prefix, value, depth)
        if type(value) ~= 'table' or depth > 3 then return end
        for key, item in pairs(value) do
            local name = prefix .. tostring(key)
            if type(item) == 'table' then
                walk(name .. '.', item, depth + 1)
            else
                parts[#parts + 1] = name .. '=' .. U.text(tostring(item))
            end
        end
    end
    walk('', geo, 0)
    table.sort(parts)
    S.log('DIAG geofields ' .. label .. ': ' .. table.concat(parts, ' | '))
end

local function geometryFieldsAll()
    local renderer = S.renderer
    if not renderer then S.log('DIAG geofields: renderer unavailable'); return end
    geometryFields('host', renderer.host)
    geometryFields('root', renderer.root)
    local mouse = renderer.mouse
    if mouse then
        for _, id in ipairs({ 'gold-preset-1', 'toggleNoclip', 'gold' }) do
            local entry = mouse.buttons[id]
            if entry then
                geometryFields('buttonHost:' .. id, entry.host)
                geometryFields('button:' .. id, entry.button)
                geometryFields('label:' .. id, entry.label)
            end
        end
        local input = renderer.inputs and renderer.inputs.gold
        if input then geometryFields('input:gold', input.widget) end
    end
end

local function menuValues()
    local menu = FindFirstOf('BP_Manager_Menu_C')
    if not U.valid(menu) then S.log('DIAG menuvalues: manager missing'); return end
    for _, key in ipairs({ 'isUiMode', 'isMenuOpened', 'isAnySpecialMenuOpened', 'isMapOpen', 'canOpenMenu',
        'isMovingMouse', 'IsGamepad', 'DisplayMode', 'isPushToTalkMode', 'isCapturingMic',
        'useRightStickInputs', 'cachedIsGamepad', 'mousePollingThreshold', 'InteractTimeout',
        'goBackTimeout', 'menuInputUnlockTime', 'bConfirmAccepted', 'ref_Chat' }) do
        dumpValue('menu.' .. key, menu, key)
    end
    local mouse = S.renderer and S.renderer.mouse
    local function describe(label, object)
        if not U.valid(object) then S.log('DIAG menuvalues ' .. label .. ' = invalid'); return end
        local name = U.text(object:GetFullName())
        local ours = 'not-ours'
        if mouse then
            for id, entry in pairs(mouse.buttons) do
                if entry.host == object then ours = 'OURS:' .. id end
            end
        end
        S.log('DIAG menuvalues ' .. label .. ' = ' .. name .. ' (' .. ours .. ')')
    end
    describe('pressedButton', U.field(menu, 'pressedButton'))
    describe('activeGoBackButton', U.field(menu, 'activeGoBackButton'))
    local mousePos = U.field(menu, 'mousePos')
    if type(mousePos) == 'table' then
        local parts = {}
        for _, key in ipairs({ 'X', 'Y', 'Z', 'FieldOfView', 'bIsValid' }) do
            local ok, value = pcall(function() return mousePos[key] end)
            if ok and value ~= nil then parts[#parts + 1] = key .. '=' .. tostring(value) end
        end
        S.log('DIAG menuvalues mousePos: ' .. table.concat(parts, ' '))
    else
        S.log('DIAG menuvalues mousePos type=' .. type(mousePos) .. ' value=' .. U.text(tostring(mousePos)))
    end
    local timer = U.field(menu, 'mousePollingTimer')
    if type(timer) == 'table' then
        local parts = {}
        for _, key in ipairs({ 'StartTime', 'ExpireTime', 'bLoop', 'Rate', 'TimerHandle' }) do
            local ok, value = pcall(function() return timer[key] end)
            if ok and value ~= nil then parts[#parts + 1] = key .. '=' .. tostring(value) end
        end
        S.log('DIAG menuvalues mousePollingTimer: ' .. table.concat(parts, ' '))
    end
end

local function buttonFunctionParams()
    local mouse = S.renderer and S.renderer.mouse
    local entry = mouse and mouse.buttons['toggleNoclip']
    if not entry then S.log('DIAG buttonparams: no entry'); return end
    for _, name in ipairs({ 'F_ClickButton', 'F_ChildClick', 'disp_Click' }) do
        local fn = U.field(entry.host, name)
        if fn then
            local params = {}
            local ok, err = pcall(function()
                fn:ForEachProperty(function(prop) params[#params + 1] = U.text(prop:GetFullName()) end)
            end)
            S.log('DIAG buttonparams ' .. name .. ' (' .. #params .. '): ' .. table.concat(params, ' | ')
                .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err))
        else
            S.log('DIAG buttonparams ' .. name .. ' missing')
        end
    end
    local tree = entry.host.WidgetTree
    S.log('DIAG buttonparams tree root=' .. U.text(tree.RootWidget:GetFullName())
        .. ' rootVisibility=' .. tostring(U.field(tree.RootWidget, 'Visibility')))
end

local mouseProbeState = {}
local function startMouseProbe()
    if mouseProbeState.started then S.log('DIAG mouseprobe already started'); return end
    mouseProbeState.started = true
    mouseProbeState.last = nil
    mouseProbeState.count = 0
    mouseProbeState.lastLog = 0
    LoopInGameThreadWithDelay(80, function()
        local pc = S.Noclip.state().controller
        if not U.valid(pc) or not S.visible then return end
        local function keyState(name)
            local ok, value = pcall(function() return pc:IsInputKeyDown({ KeyName = FName(name) }) end)
            return ok and value == true
        end
        local left = keyState('LeftMouseButton')
        local leftAlt = keyState('LeftMouse')
        if left ~= mouseProbeState.last then
            mouseProbeState.last = left
            S.log('DIAG mouseprobe LeftMouseButton=' .. tostring(left) .. ' LeftMouse=' .. tostring(leftAlt))
        end
        mouseProbeState.count = mouseProbeState.count + 1
        if mouseProbeState.count - mouseProbeState.lastLog >= 25 then
            mouseProbeState.lastLog = mouseProbeState.count
            local class = StaticFindObject('/Script/UMG.WidgetLayoutLibrary')
            local library = U.valid(class) and class:GetCDO() or nil
            local position = nil
            if U.valid(library) and U.field(library, 'GetMousePositionOnViewport') then
                local ok, value = pcall(library.GetMousePositionOnViewport, library, pc)
                if ok and type(value) == 'table' then
                    position = string.format('%.1f,%.1f', tonumber(value.X) or -1, tonumber(value.Y) or -1)
                end
            end
            S.log('DIAG mouseprobe tick count=' .. mouseProbeState.count .. ' left=' .. tostring(left)
                .. ' cursor=' .. tostring(position) .. ' visible=' .. tostring(S.visible))
        end
    end)
end

local function focusField(id)
    local renderer = S.renderer
    local entry = renderer and renderer.inputs and renderer.inputs[id]
    if not entry or not U.valid(entry.widget) then S.log('DIAG focusfield: ' .. tostring(id) .. ' missing'); return end
    local ok, err = pcall(function() entry.widget:SetKeyboardFocus() end)
    local selected = nil
    local ok2, value = pcall(function() return entry.widget:HasKeyboardFocus() end)
    if ok2 then selected = value end
    S.log('DIAG focusfield id=' .. id .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err)
        .. ' hasFocus=' .. tostring(selected))
end

local rmHookInstalled = false
local function ensureRemoveHook()
    if rmHookInstalled then return end
    rmHookInstalled = true
    local ok, pre, post = pcall(RegisterHook, '/Script/UMG.Widget:RemoveFromParent', function(context)
        local object = context:get()
        local name = U.valid(object) and U.text(object:GetFullName()) or 'nil'
        local scratchName = ''
        if nativeTestState.scratch and U.valid(nativeTestState.scratch) then
            scratchName = U.text(nativeTestState.scratch:GetFullName())
        end
        S.log('DIAG RMHOOK self=' .. name .. ' isScratch=' .. tostring(name == scratchName))
    end)
    S.log('DIAG RMHOOK register ok=' .. tostring(ok) .. ' pre=' .. tostring(pre) .. ' post=' .. tostring(post))
end

local function nativeCall()
    ensureRemoveHook()
    if not U.valid(nativeTestState.scratch) then
        nativeTestState.scratch = StaticConstructObject(StaticFindObject('/Script/UMG.TextBlock'), S.renderer.tree)
    end
    local ok, err = pcall(function() nativeTestState.scratch:RemoveFromParent() end)
    S.log('DIAG nativecall direct scratch:RemoveFromParent ok=' .. tostring(ok) .. ' err=' .. tostring(err))
end

local function bindHide(id, broadcast)
    ensureRemoveHook()
    local mouse = S.renderer and S.renderer.mouse
    local entry = mouse and mouse.buttons[id]
    if not entry then S.log('DIAG bindhide: id not found ' .. tostring(id)); return end
    local ok, err = pcall(function() entry.button.OnClicked:Add(entry.host, 'RemoveFromParent') end)
    S.log('DIAG bindhide id=' .. id .. ' bind ok=' .. tostring(ok) .. ' err=' .. tostring(err))
    if broadcast then
        local ok2, err2 = pcall(function() entry.button.OnClicked:Broadcast() end)
        S.log('DIAG bindhide id=' .. id .. ' broadcast ok=' .. tostring(ok2) .. ' err=' .. tostring(err2))
    end
end

local function mouseBindProbe()
    if type(Key) ~= 'table' then S.log('DIAG keytable: Key table missing'); return end
    S.log('DIAG keytable LEFT_MOUSE_BUTTON=' .. tostring(Key.LEFT_MOUSE_BUTTON)
        .. ' RIGHT_MOUSE_BUTTON=' .. tostring(Key.RIGHT_MOUSE_BUTTON)
        .. ' ZERO=' .. tostring(Key.ZERO) .. ' NUM_ZERO=' .. tostring(Key.NUM_ZERO)
        .. ' BACKSPACE=' .. tostring(Key.BACKSPACE) .. ' RETURN=' .. tostring(Key.RETURN)
        .. ' ESCAPE=' .. tostring(Key.ESCAPE))
    if mouseProbeState.leftBind then S.log('DIAG keytable left mouse already bound'); return end
    if Key.LEFT_MOUSE_BUTTON == nil then S.log('DIAG keytable: LEFT_MOUSE_BUTTON missing'); return end
    local ok, err = pcall(RegisterKeyBind, Key.LEFT_MOUSE_BUTTON, function()
        S.log('DIAG MOUSEBIND LeftMouseButton fired menuVisible=' .. tostring(S.visible))
    end)
    S.log('DIAG keytable register left mouse ok=' .. tostring(ok) .. ' err=' .. tostring(err))
    if ok then mouseProbeState.leftBind = true end
end

local keyProbeStarted = false
local function keyProbe()
    if keyProbeStarted then S.log('DIAG keyprobe already started'); return end
    keyProbeStarted = true
    local last = ''
    LoopInGameThreadWithDelay(80, function()
        local pc = S.Noclip.state().controller
        if not U.valid(pc) then return end
        local parts = {}
        for _, name in ipairs({ 'LeftShift', 'RightShift', 'Shift', 'W', 'A', 'S', 'D', 'R', 'LeftMouseButton' }) do
            local ok, value = pcall(function() return pc:IsInputKeyDown({ KeyName = FName(name) }) end)
            parts[#parts + 1] = name .. '=' .. tostring(ok and value == true)
        end
        local line = table.concat(parts, ' ')
        if line ~= last then
            last = line
            S.log('DIAG keyprobe ' .. line)
        end
    end)
end

local function pawnInfo()
    local current = S.Noclip.state()
    local function name(object)
        return U.valid(object) and U.text(object:GetFullName()) or 'invalid'
    end
    S.log('DIAG pawninfo active=' .. tostring(S.Noclip.isActive())
        .. ' controller.Pawn=' .. name(current.pawn)
        .. ' freecamPawn=' .. name(U.field(current.playerState, 'freecamPawn'))
        .. ' state.freecam=' .. name(current.freecam)
        .. ' pawnIsFreecam=' .. tostring(current.pawnIsFreecam))
end

local function inputText()
    local renderer = S.renderer
    if not renderer then S.log('DIAG inputtext: renderer unavailable'); return end
    for _, id in ipairs({ 'gold', 'souls', 'profileName' }) do
        local ok, value, err = pcall(function() return renderer:input(id) end)
        if ok then
            S.log('DIAG inputtext ' .. id .. '=' .. tostring(value) .. ' err=' .. tostring(err))
        else
            S.log('DIAG inputtext ' .. id .. ' error=' .. tostring(value))
        end
    end
end

local function listClasses(keyword)
    local matches = {}
    for _, class in ipairs(FindAllOf('Class') or {}) do
        local ok, name = pcall(function() return class:GetFullName() end)
        if ok and type(name) == 'string' and name:lower():find(keyword:lower(), 1, true) then
            if #matches < 60 then matches[#matches + 1] = name end
        end
    end
    S.log('DIAG classes[' .. keyword .. '] (' .. #matches .. '): ' .. table.concat(matches, ' | '))
end

local function mouseCoordinates()
    local class = StaticFindObject('/Script/UMG.WidgetLayoutLibrary')
    if not U.valid(class) then S.log('DIAG coords: WidgetLayoutLibrary missing'); return end
    local library = class:GetCDO()
    local controller = S.Noclip.state().controller
    for _, name in ipairs({ 'GetMousePositionOnViewport', 'GetMousePositionOnPlatform', 'GetViewportSize' }) do
        local fn = U.field(library, name)
        if fn then
            local ok, value = pcall(fn, library, controller)
            if ok and type(value) == 'table' then
                S.log('DIAG coords ' .. name .. '=(' .. tostring(value.X) .. ',' .. tostring(value.Y) .. ')')
            else
                S.log('DIAG coords ' .. name .. ' ok=' .. tostring(ok) .. ' value=' .. U.text(tostring(value)))
            end
        end
    end
end

local hookTestHooks = {}
local nativeTestState = {}
local tickHookCount = 0
local function installNativeClickTest()
    local mouse = S.renderer and S.renderer.mouse
    local entry = mouse and mouse.buttons['gold-preset-1']
    if not entry then S.log('DIAG nativetest: no button entry'); return end
    if not nativeTestState.installed then
        nativeTestState.scratch = StaticConstructObject(StaticFindObject('/Script/UMG.TextBlock'), S.renderer.tree)
        nativeTestState.installed = true
        local ok, pre, post = pcall(RegisterHook, '/Script/UMG.Widget:RemoveFromParent', function(context)
            local object = context:get()
            if nativeTestState.scratch and object == nativeTestState.scratch then
                S.log('DIAG NATIVETEST RemoveFromParent hook fired for scratch')
            end
        end)
        S.log('DIAG nativetest register RemoveFromParent ok=' .. tostring(ok) .. ' pre=' .. tostring(pre))
        local bindOk, bindErr = pcall(function() entry.button.OnClicked:Add(nativeTestState.scratch, 'RemoveFromParent') end)
        S.log('DIAG nativetest bind ok=' .. tostring(bindOk) .. ' err=' .. tostring(bindErr))
    end
    local ok, err = pcall(function() entry.button.OnClicked:Broadcast() end)
    S.log('DIAG nativetest broadcast ok=' .. tostring(ok) .. ' err=' .. tostring(err))
end
local function installTickProbe()
    if nativeTestState.tickProbe then S.log('DIAG tickprobe already installed'); return end
    nativeTestState.tickProbe = true
    local ok, pre, post = pcall(RegisterHook, '/Game/Gamework/BP_Manager_Menu.BP_Manager_Menu_C:ReceiveTick',
        function(context)
            tickHookCount = tickHookCount + 1
            if tickHookCount <= 3 or tickHookCount % 300 == 0 then
                S.log('DIAG TICKPROBE manager ReceiveTick fired count=' .. tickHookCount)
            end
        end)
    S.log('DIAG tickprobe register ok=' .. tostring(ok) .. ' pre=' .. tostring(pre) .. ' post=' .. tostring(post))
end
local function hookTest()
    local mouse = S.renderer and S.renderer.mouse
    local entry = mouse and mouse.buttons['toggleNoclip']
    if not entry then S.log('DIAG hooktest: no button entry'); return end
    local function add(path)
        if hookTestHooks[path] then
            S.log('DIAG hooktest already installed: ' .. path)
            return
        end
        local ok, pre, post = pcall(RegisterHook, path, function(context)
            local object = context:get()
            S.log('DIAG HOOKFIRED ' .. path .. ' self=' .. U.text(object and tostring(object:GetFullName()) or 'nil'))
        end)
        S.log('DIAG hooktest register ' .. path .. ' ok=' .. tostring(ok) .. ' pre=' .. tostring(pre)
            .. ' post=' .. tostring(post))
        if ok and pre then hookTestHooks[path] = true end
    end
    add('/Script/UMG.Button:IsPressed')
    add('/Script/UMG.Button:SetIsEnabled')
    add('/Game/Interfaces/UI_Template_Button.UI_Template_Button_C:F_ClickButton')
    add('/Game/Interfaces/UI_Template_Button.UI_Template_Button_C:F_ChildClick')
    add('/Game/Gamework/BP_Manager_Menu.BP_Manager_Menu_C:F_HandleMouseType')

    local ok1, result1 = pcall(function() return entry.button:IsPressed() end)
    S.log('DIAG hooktest call Button:IsPressed ok=' .. tostring(ok1) .. ' result=' .. tostring(result1))
    local ok2, result2 = pcall(function() return entry.button:SetIsEnabled(true) end)
    S.log('DIAG hooktest call Button:SetIsEnabled ok=' .. tostring(ok2) .. ' result=' .. tostring(result2))
    local ok3, result3 = pcall(function() return entry.host:F_ClickButton() end)
    S.log('DIAG hooktest call F_ClickButton ok=' .. tostring(ok3) .. ' result=' .. tostring(result3))
    local ok4, result4 = pcall(function() return entry.host:F_ChildClick() end)
    S.log('DIAG hooktest call F_ChildClick ok=' .. tostring(ok4) .. ' result=' .. tostring(result4))
    local manager = FindFirstOf('BP_Manager_Menu_C')
    if U.valid(manager) then
        local ok5, result5 = pcall(function() return manager:F_HandleMouseType() end)
        S.log('DIAG hooktest call F_HandleMouseType ok=' .. tostring(ok5) .. ' result=' .. tostring(result5))
    end
end

local function gameStateUpdate()
    callFirst('gs', 'F_UpdateGolds')
    callFirst('gs', 'F_UpdateSouls')
    callFirst('gs', 'F_UpdateUranium')
end

local function clickButton(id, raw)
    local mouse = S.renderer and S.renderer.mouse
    local entry = mouse and mouse.buttons[id]
    if not entry then S.log('DIAG click id not found: ' .. tostring(id)); return end
    if raw then
        local fn = U.field(entry.host, 'F_ChildClick')
        local ok, err = pcall(fn, entry.host)
        S.log('DIAG raw click id=' .. id .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err))
    else
        local ok, err = pcall(function() entry.button.OnClicked:Broadcast() end)
        S.log('DIAG broadcast click id=' .. id .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err))
    end
end

local function freecamInfo()
    local freecam = S.Noclip.state().freecam
    if not U.valid(freecam) then S.log('DIAG freecam not active'); return end
    S.log('DIAG freecam=' .. U.text(freecam:GetFullName())
        .. ' MoveSpeed=' .. tostring(U.field(freecam, 'MoveSpeed'))
        .. ' FOV=' .. tostring(U.field(freecam, 'FOV'))
        .. ' deltaTick=' .. tostring(U.field(freecam, 'deltaTick'))
        .. ' curve_MouseSensi=' .. tostring(U.field(freecam, 'curve_MouseSensi')))
    local camera = U.field(freecam, 'CineCamera')
    if U.valid(camera) then
        logClass(camera, 'fc.CineCamera',
            'focus,focal,aperture,postprocess,motion,film,lens,fieldofview,aspect,clip',
            'focus,fov,focal,aperture,postprocess,field')
        for _, key in ipairs({ 'FieldOfView', 'CurrentFocalLength', 'CurrentAperture',
            'CurrentFocusDistance', 'PostProcessBlendWeight', 'bConstrainAspectRatio' }) do
            local ok, value = pcall(function() return camera[key] end)
            if ok then S.log('DIAG cam ' .. key .. '=' .. tostring(value)) end
        end
        local focus = U.field(camera, 'FocusSettings')
        if U.usable(focus) then
            local function focusValue(key)
                local ok, value = pcall(function() return focus[key] end)
                return ok and value or nil
            end
            S.log('DIAG focus method=' .. tostring(focusValue('FocusMethod'))
                .. ' manual=' .. tostring(focusValue('ManualFocusDistance'))
                .. ' smooth=' .. tostring(focusValue('bSmoothFocusChanges'))
                .. ' smoothing=' .. tostring(focusValue('FocusSmoothingInterpSpeed'))
                .. ' offset=' .. tostring(focusValue('FocusOffset')))
        end
        local pp = U.field(camera, 'PostProcessSettings')
        if U.usable(pp) then
            local function postValue(key)
                local ok, value = pcall(function() return pp[key] end)
                return ok and value or nil
            end
            S.log('DIAG pp dofFocalDistance=' .. tostring(postValue('DepthOfFieldFocalDistance'))
                .. ' dofFstop=' .. tostring(postValue('DepthOfFieldFstop'))
                .. ' dofSensorWidth=' .. tostring(postValue('DepthOfFieldSensorWidth'))
                .. ' dofMinFstop=' .. tostring(postValue('DepthOfFieldMinFstop'))
                .. ' motionBlurAmount=' .. tostring(postValue('MotionBlurAmount'))
                .. ' motionBlurMax=' .. tostring(postValue('MotionBlurMax')))
        end
    end
    for _, key in ipairs({ 'Sphere', 'SceneFocus', 'DefaultSceneRoot' }) do
        local component = U.field(freecam, key)
        if U.valid(component) then logClass(component, 'fc.' .. key, nil, nil) end
    end
end

local function freecamNamedFunctions()
    local controller = S.Noclip.state().controller
    local gameInstance = getGameInstance()
    logClass(controller, 'PC', 'freecam,camera,view,debug,cheat', 'freecam,camera,view,debug,cheat,console')
    logClass(FindFirstOf('BP_PlayerState_C'), 'PS', 'freecam,camera,view', 'freecam,camera,view')
    logClass(gameInstance, 'GI', 'freecam,camera,debug,cheat', 'freecam,camera,debug,cheat,console')
    local classes = FindAllOf('Class') or {}
    local names = {}
    for _, class in ipairs(classes) do
        local ok, name = pcall(function() return class:GetFullName() end)
        if ok and type(name) == 'string' and name:lower():find('freecam', 1, true) and #names < 40 then
            names[#names + 1] = name
        end
    end
    S.log('DIAG classes with freecam in name: ' .. table.concat(names, ' | '))
end

local function camNoPost()
    local freecam = S.Noclip.state().freecam
    if not U.valid(freecam) then S.log('DIAG camnopost: freecam not active'); return end
    local camera = U.field(freecam, 'CineCamera')
    if not U.valid(camera) then S.log('DIAG camnopost: CineCamera unavailable'); return end
    local ok, err = pcall(function() camera.PostProcessBlendWeight = 0.0 end)
    S.log('DIAG camnopost ok=' .. tostring(ok) .. ' err=' .. tostring(err)
        .. ' blend=' .. tostring(U.field(camera, 'PostProcessBlendWeight')))
end

local function camFocus(value)
    local freecam = S.Noclip.state().freecam
    if not U.valid(freecam) then S.log('DIAG camfocus: freecam not active'); return end
    local camera = U.field(freecam, 'CineCamera')
    if not U.valid(camera) then S.log('DIAG camfocus: CineCamera unavailable'); return end
    local focus = U.field(camera, 'FocusSettings')
    local ok1, err1 = false, 'no FocusSettings'
    if U.usable(focus) then
        ok1, err1 = pcall(function()
            focus.ManualFocusDistance = value
            camera.FocusSettings = focus
        end)
    end
    local ok2, err2 = pcall(function() camera.CurrentFocusDistance = value end)
    S.log('DIAG camfocus value=' .. tostring(value) .. ' settings=' .. tostring(ok1) .. '/' .. tostring(err1)
        .. ' current=' .. tostring(ok2) .. '/' .. tostring(err2)
        .. ' now=' .. tostring(U.field(camera, 'CurrentFocusDistance')))
end

local autoOpened = false
local function shortPropertyName(full)
    return tostring(full):match(':([^:]+)$') or tostring(full)
end

local function scalarValueText(object, name)
    local ok, value = pcall(function() return object[name] end)
    if not ok then return 'ERR' end
    local kind = type(value)
    if kind == 'number' or kind == 'boolean' then return tostring(value) end
    if kind == 'string' then return value end
    if U.valid(value) then return 'OBJ:' .. U.text(value:GetFullName()) end
    return '<' .. kind .. '>'
end

local function classInfoAll(label, object, includeValues)
    if not U.valid(object) then S.log('DIAG classinfo ' .. label .. ': invalid'); return end
    local class = object:GetClass()
    S.log('DIAG classinfo ' .. label .. ' class=' .. U.text(class:GetFullName()))
    local properties = {}
    pcall(function()
        class:ForEachProperty(function(prop)
            properties[#properties + 1] = shortPropertyName(U.text(prop:GetFullName()))
        end)
    end)
    table.sort(properties)
    S.log('DIAG classinfo ' .. label .. ' properties (' .. #properties .. '): ' .. table.concat(properties, ' | '))
    local functions = {}
    pcall(function()
        class:ForEachFunction(function(fn)
            functions[#functions + 1] = shortPropertyName(U.text(fn:GetFullName()))
        end)
    end)
    table.sort(functions)
    S.log('DIAG classinfo ' .. label .. ' functions (' .. #functions .. '): ' .. table.concat(functions, ' | '))
    if includeValues then
        local values = {}
        for _, name in ipairs(properties) do
            local lower = name:lower()
            if lower:find('input') or lower:find('key') or lower:find('move') or lower:find('speed')
                or lower:find('sprint') or lower:find('boost') or lower:find('shift') or lower:find('down')
                or lower:find('up') or lower:find('axis') or lower:find('mapping') or lower:find('action') then
                local value = scalarValueText(object, name)
                if value ~= 'ERR' then values[#values + 1] = name .. '=' .. value end
            end
        end
        table.sort(values)
        S.log('DIAG classinfo ' .. label .. ' values: ' .. table.concat(values, ' | '))
    end
end

local function freecamClassInfo()
    local freecam = S.Noclip.state().freecam
    if not U.valid(freecam) then S.log('DIAG fcclass: freecam not active'); return end
    classInfoAll('freecam', freecam, true)
    for _, key in ipairs({ 'InputComponent', 'CharacterMovement', 'MovementComponent',
        'FloatingMovementComponent', 'Controller', 'InstigatorController' }) do
        local component = U.field(freecam, key)
        if U.valid(component) then classInfoAll('freecam.' .. key, component, true) end
    end
end

local function playerStatsInfo()
    local controller = S.Noclip.state().controller
    if not U.valid(controller) then S.log('DIAG playerstats: controller invalid'); return end
    local object = U.field(controller, 'Pawn')
    S.log('DIAG playerstats controller=' .. U.text(controller:GetFullName())
        .. ' pawn=' .. (U.valid(object) and U.text(object:GetFullName()) or 'invalid'))
    if not U.valid(object) then return end
    classInfoAll('pawn', object, true)
    for _, key in ipairs({ 'CharacterMovement', 'MovementComponent', 'FloatingMovementComponent' }) do
        local component = U.field(object, key)
        if U.valid(component) then
            classInfoAll('pawn.' .. key, component, true)
            for _, name in ipairs({ 'MaxWalkSpeed', 'MaxWalkSpeedCrouched', 'MaxFlySpeed', 'MaxSwimSpeed',
                'MaxCustomMovementSpeed', 'MaxAcceleration', 'BrakingDecelerationWalking', 'GroundFriction',
                'JumpZVelocity' }) do
                S.log('DIAG playerstats ' .. key .. '.' .. name .. '=' .. scalarValueText(component, name))
            end
            local ok, value = pcall(function() return component:GetMaxSpeed() end)
            S.log('DIAG playerstats ' .. key .. ':GetMaxSpeed() ok=' .. tostring(ok) .. ' value=' .. tostring(value))
        end
    end
    for _, name in ipairs({ 'GetMaxSpeed', 'GetSpeed', 'F_GetSpeed', 'GetCurrentSpeed' }) do
        local fn = U.field(object, name)
        if fn then
            local ok, value = pcall(fn, object)
            S.log('DIAG playerstats pawn:' .. name .. ' ok=' .. tostring(ok) .. ' value=' .. tostring(value))
        end
    end
end

local firstExactActor
local cameraWatchActive = false
local function cameraWatch(seconds)
    if cameraWatchActive then S.log('DIAG camwatch already active'); return end
    cameraWatchActive = true
    local start = os.clock()
    local last = ''
    S.log('DIAG camwatch started for ' .. tostring(seconds) .. 's')
    local loopHandle
    loopHandle = LoopInGameThreadWithDelay(30, function()
        if not cameraWatchActive then
            pcall(CancelDelayedAction, loopHandle)
            return
        end
        local current = S.Noclip.state()
        local controller = current.controller
        local parts = {}
        local camera = controller and U.field(controller, 'PlayerCameraManager')
        if U.valid(camera) then
            local okFov, fov = pcall(function() return camera:GetFOVAngle() end)
            parts[#parts + 1] = 'pcmFov=' .. tostring(okFov and fov or 'err')
            local blendTime = U.field(camera, 'BlendTime')
            parts[#parts + 1] = 'blendTime=' .. tostring(blendTime)
            local viewTarget = U.field(camera, 'ViewTarget')
            local pending = U.field(camera, 'PendingViewTarget')
            local targetName, pendingName
            if U.valid(viewTarget) then
                local target = U.field(viewTarget, 'Target')
                targetName = U.valid(target) and U.text(target:GetFullName()) or nil
            end
            if U.valid(pending) then
                local target = U.field(pending, 'Target')
                pendingName = U.valid(target) and U.text(target:GetFullName()) or nil
            end
            parts[#parts + 1] = 'view=' .. tostring(targetName)
            parts[#parts + 1] = 'pending=' .. tostring(pendingName)
        end
        local freecam = current.freecam
        if U.valid(freecam) then
            local fcFov = U.field(freecam, 'FOV')
            local fcSpeed = U.field(freecam, 'MoveSpeed')
            parts[#parts + 1] = 'fcFOV=' .. tostring(fcFov)
            parts[#parts + 1] = 'fcSpeed=' .. tostring(fcSpeed)
            local cine = U.field(freecam, 'CineCamera')
            if U.valid(cine) then
                local cineFov = U.field(cine, 'FieldOfView')
                local focal = U.field(cine, 'CurrentFocalLength')
                local ppBlend = U.field(cine, 'PostProcessBlendWeight')
                parts[#parts + 1] = 'cineFov=' .. tostring(cineFov)
                parts[#parts + 1] = 'focal=' .. tostring(focal)
                parts[#parts + 1] = 'ppBlend=' .. tostring(ppBlend)
            end
            local loc = freecam:K2_GetActorLocation()
            local rot = freecam:K2_GetActorRotation()
            parts[#parts + 1] = string.format('loc=(%.1f,%.1f,%.1f)', tonumber(loc.X) or 0, tonumber(loc.Y) or 0, tonumber(loc.Z) or 0)
            parts[#parts + 1] = string.format('rot=(%.2f,%.2f,%.2f)', tonumber(rot.Pitch) or 0, tonumber(rot.Yaw) or 0, tonumber(rot.Roll) or 0)
        end
        local line = table.concat(parts, ' ')
        if line ~= last then
            last = line
            S.log(string.format('CAMWATCH t=%.2f %s', os.clock() - start, line))
        end
        local pawn = current.pawn
        local pawnName = U.valid(pawn) and U.text(pawn:GetFullName()) or 'none'
        local pawnCamera = U.valid(pawn) and U.field(pawn, 'CineCamera') or nil
        local pawnFov = U.valid(pawnCamera) and U.field(pawnCamera, 'FieldOfView') or nil
        local pawnFocal = U.valid(pawnCamera) and U.field(pawnCamera, 'CurrentFocalLength') or nil
        local player = firstExactActor('BP_Player_C')
        local playerCamera = U.valid(player) and U.field(player, 'CineCamera') or nil
        local playerFov = U.valid(playerCamera) and U.field(playerCamera, 'FieldOfView') or nil
        local lobby = firstExactActor('BP_Player_Lobby_C')
        local lobbyCamera = U.valid(lobby) and U.field(lobby, 'CineCamera') or nil
        local lobbyFov = U.valid(lobbyCamera) and U.field(lobbyCamera, 'FieldOfView') or nil
        local defaultFov = U.valid(camera) and U.field(camera, 'DefaultFOV') or nil
        local extra = {}
        for _, key in ipairs({ 'userSetting_Fov', 'aimFocal', 'isInCinematic', 'isTpsMode',
            'isLobby', 'isFocusingTarget', 'isPossessed' }) do
            local value = U.valid(player) and U.field(player, key) or nil
            extra[#extra + 1] = key .. '=' .. tostring(value)
        end
        S.log(string.format('PCAM t=%.2f pawn=%s pawnCamFov=%s pawnCamFocal=%s player=%s playerCamFov=%s lobby=%s lobbyCamFov=%s defaultFov=%s %s',
            os.clock() - start, pawnName, tostring(pawnFov),
            tostring(pawnFocal),
            U.valid(player) and U.text(player:GetFullName()) or 'none', tostring(playerFov),
            U.valid(lobby) and U.text(lobby:GetFullName()) or 'none', tostring(lobbyFov),
            tostring(defaultFov), table.concat(extra, ' ')))
        if os.clock() - start >= seconds then
            cameraWatchActive = false
            pcall(CancelDelayedAction, loopHandle)
        end
    end)
end

firstExactActor = function(shortClass)
    local state = S.Noclip.state()
    local function exact(object)
        return U.valid(object) and U.text(object:GetFullName()):find('PersistentLevel.' .. shortClass .. '_', 1, true) ~= nil
    end
    if exact(state.pawn) then return state.pawn end
    for _, actor in ipairs(FindAllOf(shortClass) or {}) do
        if exact(actor) then return actor end
    end
end

local function classFunctions(path, label, filter)
    local class = StaticFindObject(path)
    if not U.valid(class) then S.log('DIAG class ' .. label .. ': not found'); return end
    local names = {}
    local ok, err = pcall(function()
        class:ForEachFunction(function(fn)
            local name = shortPropertyName(U.text(fn:GetFullName()))
            if not filter or name:lower():find(filter, 1, true) then names[#names + 1] = name end
        end)
    end)
    table.sort(names)
    S.log('DIAG class ' .. label .. ' functions (' .. #names .. ', ok=' .. tostring(ok) .. ', err=' .. tostring(err) .. '): ' .. table.concat(names, ' | '))
    local props = {}
    local ok2, err2 = pcall(function()
        class:ForEachProperty(function(prop)
            local name = shortPropertyName(U.text(prop:GetFullName()))
            if not filter or name:lower():find(filter, 1, true) then props[#props + 1] = name end
        end)
    end)
    table.sort(props)
    S.log('DIAG class ' .. label .. ' properties (' .. #props .. ', ok=' .. tostring(ok2) .. ', err=' .. tostring(err2) .. '): ' .. table.concat(props, ' | '))
end

local function pcmClassInfo()
    classFunctions('/Script/Engine.PlayerCameraManager', 'nativePCM', nil)
    classFunctions('/Game/Player/BP_CameraManager.BP_CameraManager_C', 'gamePCM', nil)
end

local function pcmFovCommand(value)
    local controller = S.Noclip.state().controller
    local pcm = controller and U.field(controller, 'PlayerCameraManager')
    if not U.valid(pcm) then S.log('DIAG pcmfov: unavailable'); return end
    local before = pcm:GetFOVAngle()
    S.log(string.format('DIAG pcmfov before=%s default=%s requested=%s', tostring(before), tostring(U.field(pcm, 'DefaultFOV')), tostring(value)))
    for _, name in ipairs({ 'SetFOV', 'SetFOVAngle', 'SetCameraFOV' }) do
        local fn = U.field(pcm, name)
        if fn then
            local ok, err = pcall(fn, pcm, value)
            S.log(string.format('DIAG pcmfov called %s ok=%s err=%s', name, tostring(ok), tostring(err)))
        else
            S.log('DIAG pcmfov ' .. name .. ' missing')
        end
    end
    S.log(string.format('DIAG pcmfov after=%s default=%s', tostring(pcm:GetFOVAngle()), tostring(U.field(pcm, 'DefaultFOV'))))
end

local function pcmDefaultFov(value)
    local controller = S.Noclip.state().controller
    local pcm = controller and U.field(controller, 'PlayerCameraManager')
    if not U.valid(pcm) then S.log('DIAG pcmdefault: unavailable'); return end
    local old = U.field(pcm, 'DefaultFOV')
    local ok, err = pcall(function() pcm.DefaultFOV = value end)
    S.log(string.format('DIAG pcmdefault old=%s set=%s ok=%s err=%s after=%s pcmFov=%s',
        tostring(old), tostring(value), tostring(ok), tostring(err), tostring(U.field(pcm, 'DefaultFOV')), tostring(pcm:GetFOVAngle())))
end

local function playerClassInfo()
    local player = firstExactActor('BP_Player_C')
    if not U.valid(player) then S.log('DIAG playerclass: no BP_Player_C'); return end
    classInfoAll('player', player, true)
    for _, key in ipairs({ 'CineCamera', 'CameraComponent', 'Camera' }) do
        local camera = U.field(player, key)
        if U.valid(camera) then
            classInfoAll('player.' .. key, camera, false)
            for _, field in ipairs({ 'FieldOfView', 'CurrentFocalLength', 'PostProcessBlendWeight' }) do
                S.log('DIAG playerclass ' .. key .. '.' .. field .. '=' .. tostring(U.field(camera, field)))
            end
        end
    end
end

local function playerCameraFov(value, useMethod)
    local current = S.Noclip.state()
    local pawn = current.pawn
    if not U.valid(pawn) or current.pawnIsFreecam then pawn = FindFirstOf('BP_Player_C') end
    if not U.valid(pawn) then S.log('DIAG playercamfov: no player pawn'); return end
    local camera = U.field(pawn, 'CineCamera')
    if not U.valid(camera) then S.log('DIAG playercamfov: no player CineCamera'); return end
    local beforeFov = U.field(camera, 'FieldOfView')
    local beforeFocal = U.field(camera, 'CurrentFocalLength')
    local ok, err
    if useMethod then
        local method = U.field(camera, 'SetFieldOfView')
        if method then
            ok, err = pcall(method, camera, value)
        else
            ok, err = false, 'SetFieldOfView missing'
        end
    else
        ok, err = pcall(function() camera.FieldOfView = value end)
    end
    S.log(string.format('DIAG playercamfov method=%s beforeFov=%s beforeFocal=%s set=%s ok=%s err=%s afterFov=%s afterFocal=%s',
        tostring(useMethod), tostring(beforeFov), tostring(beforeFocal), tostring(value), tostring(ok),
        tostring(err), tostring(U.field(camera, 'FieldOfView')), tostring(U.field(camera, 'CurrentFocalLength'))))
end

local function forcePlayerCameraFov(seconds, value)
    local start = os.clock()
    local last = nil
    S.log(string.format('DIAG forceplayercamfov start seconds=%s value=%s', tostring(seconds), tostring(value)))
    local loopHandle
    loopHandle = LoopInGameThreadWithDelay(15, function()
        if os.clock() - start > seconds then
            pcall(CancelDelayedAction, loopHandle)
            S.log('DIAG forceplayercamfov done')
            return
        end
        local current = S.Noclip.state()
        local pawn = current.pawn
        if U.valid(pawn) and not current.pawnIsFreecam then
            local camera = U.field(pawn, 'CineCamera')
            if U.valid(camera) then
                local before = U.field(camera, 'FieldOfView')
                pcall(function() camera.FieldOfView = value end)
                local line = tostring(before) .. ' -> ' .. tostring(U.field(camera, 'FieldOfView'))
                if line ~= last then
                    last = line
                    S.log('DIAG forceplayercamfov ' .. line)
                end
            end
        end
    end)
end

local function pcmInfo()
    local controller = S.Noclip.state().controller
    local pcm = controller and U.field(controller, 'PlayerCameraManager')
    if not U.valid(pcm) then S.log('DIAG pcm: unavailable'); return end
    classInfoAll('PlayerCameraManager', pcm, true)
    for _, key in ipairs({ 'DefaultFOV', 'FOV', 'DefaultAspectRatio', 'BlendTime',
        'bUseClientSideCameraUpdates', 'FreeCamFOV' }) do
        local value = U.field(pcm, key)
        S.log('DIAG pcm ' .. key .. '=' .. tostring(value))
    end
end

local function cameraComponents()
    local controller = S.Noclip.state().controller
    local pcm = controller and U.field(controller, 'PlayerCameraManager')
    if U.valid(pcm) then
        local ok, fov = pcall(function() return pcm:GetFOVAngle() end)
        S.log('DIAG cams pcmFov=' .. tostring(ok and fov or 'err'))
    end
    for _, className in ipairs({ 'CameraComponent', 'CineCameraComponent' }) do
        local list = FindAllOf(className) or {}
        S.log('DIAG cams ' .. className .. ' count=' .. #list)
        for _, comp in ipairs(list) do
            local name = U.text(comp:GetFullName())
            if not name:find('Default__', 1, true) then
                local fov = U.field(comp, 'FieldOfView')
                local focal = U.field(comp, 'CurrentFocalLength')
                local pp = U.field(comp, 'PostProcessBlendWeight')
                S.log('DIAG cams ' .. name .. ' fov=' .. tostring(fov) .. ' focal=' .. tostring(focal)
                    .. ' pp=' .. tostring(pp))
            end
        end
    end
end

local function controllerInfo()
    local controller = S.Noclip.state().controller
    if not U.valid(controller) then S.log('DIAG pcinfo: controller invalid'); return end
    classInfoAll('controller', controller, true)
    for _, name in ipairs({ 'DefaultMappingContexts', 'MappingContexts', 'InputMappingContexts',
        'DefaultInputMappingContext', 'InputComponent' }) do
        local value = U.field(controller, name)
        if value ~= nil then S.log('DIAG pcinfo ' .. name .. '=' .. scalarValueText(controller, name)) end
    end
end

local function inputMaps()
    local contexts = FindAllOf('InputMappingContext') or {}
    S.log('DIAG inputmaps contexts=' .. #contexts)
    local shown = 0
    for _, context in ipairs(contexts) do
        local contextName = U.text(context:GetFullName())
        if shown < 12 and not contextName:find('Default__', 1, true) then
            shown = shown + 1
            S.log('DIAG inputmaps context ' .. contextName)
            local mappings = U.field(context, 'Mappings')
            local count = 0
            local function visit(item)
                count = count + 1
                if count <= 80 then
                    local action = U.field(item, 'Action')
                    local key = U.field(item, 'Key')
                    local keyName = key and U.field(key, 'KeyName')
                    S.log('DIAG inputmaps   mapping ' .. count
                        .. ' action=' .. (U.valid(action) and U.text(action:GetFullName()) or tostring(action))
                        .. ' key=' .. tostring(keyName and U.text(keyName) or keyName))
                end
            end
            local ok = pcall(function() mappings:ForEach(function(index, value) visit(value) end) end)
            if not ok then
                local ok2, err2 = pcall(function() for _, value in ipairs(mappings) do visit(value) end end)
                S.log('DIAG inputmaps   array fallback ok=' .. tostring(ok2) .. ' err=' .. tostring(err2))
            end
            S.log('DIAG inputmaps   mappings=' .. count)
        end
    end
    for _, className in ipairs({ 'InputAction', 'InputMappingContext' }) do
        local list = FindAllOf(className) or {}
        local names = {}
        for _, object in ipairs(list) do
            local name = U.text(object:GetFullName())
            if #names < 120 and not name:find('Default__', 1, true) and not name:find('/Script/', 1, true) then
                names[#names + 1] = name
            end
        end
        table.sort(names)
        S.log('DIAG inputmaps ' .. className .. ' objects (' .. #names .. '): ' .. table.concat(names, ' | '))
    end
end

local function freecamLocation()
    local freecam = S.Noclip.state().freecam
    if not U.valid(freecam) then S.log('DIAG fcloc: freecam inactive'); return end
    local location = freecam:K2_GetActorLocation()
    local rotation = freecam:K2_GetActorRotation()
    S.log(string.format('DIAG fcloc x=%.2f y=%.2f z=%.2f pitch=%.2f yaw=%.2f roll=%.2f speed=%.2f',
        tonumber(location.X) or 0, tonumber(location.Y) or 0, tonumber(location.Z) or 0,
        tonumber(rotation.Pitch) or 0, tonumber(rotation.Yaw) or 0, tonumber(rotation.Roll) or 0,
        tonumber(U.field(freecam, 'MoveSpeed')) or 0))
end

-- Generic read-only reflection probes (local test helper only).
local function logChunks(prefix, items, separator, maxLength)
    separator = separator or ' | '
    maxLength = maxLength or 1100
    if #items == 0 then
        S.log(prefix .. '(none)')
        return
    end
    local line = ''
    for _, item in ipairs(items) do
        local piece = tostring(item)
        if line ~= '' and #line + #separator + #piece > maxLength then
            S.log(prefix .. line)
            line = piece
        else
            line = line == '' and piece or (line .. separator .. piece)
        end
    end
    if line ~= '' then S.log(prefix .. line) end
end

local function classShortName(spec)
    local text = tostring(spec)
    local last = text:match('([^/]+)$') or text
    return last:match('%.([^%.]+)$') or last
end

local function isClassObject(object)
    local ok, className = pcall(function() return object:GetClass():GetFName():ToString() end)
    if not ok or type(className) ~= 'string' then return false end
    return className == 'Class' or className == 'BlueprintGeneratedClass'
        or className == 'WidgetBlueprintGeneratedClass'
        or className == 'AnimBlueprintGeneratedClass'
        or className == 'UserDefinedStruct' or className == 'ScriptStruct'
        or className:find('GeneratedClass', 1, true) ~= nil
end

local classCache = { stamp = -1, items = {}, stats = {} }
local function loadedClasses()
    local now = os.clock()
    if classCache.stamp >= 0 and now - classCache.stamp < 2 and #classCache.items > 0 then
        return classCache.items, classCache.stats
    end
    local items, seen = {}, {}
    local total = 0
    local ok = pcall(function()
        ForEachUObject(function(object)
            total = total + 1
            if isClassObject(object) then
                local okName, name = pcall(function() return object:GetFullName() end)
                if okName and type(name) == 'string' and not seen[name] then
                    seen[name] = true
                    items[#items + 1] = { object = object, name = name }
                end
            end
        end)
    end)
    classCache.stamp = now
    classCache.items = items
    classCache.stats = { 'forEachUObject=' .. tostring(ok) .. ' objects=' .. total .. ' classes=' .. #items }
    return items, classCache.stats
end

local function eachLoadedClass(visit)
    local items, stats = loadedClasses()
    for _, entry in ipairs(items) do
        visit(entry.object, entry.name)
    end
    return stats
end

local function superOf(classObject)
    for _, method in ipairs({ 'GetSuperStruct', 'GetSuperClass' }) do
        local ok, result = pcall(function()
            local fn = classObject[method]
            if fn ~= nil then return fn(classObject) end
        end)
        if ok and result ~= nil then
            local unwrapped = U.unwrap(result)
            if unwrapped ~= nil then return unwrapped end
        end
    end
    local okField, value = pcall(function() return classObject.SuperStruct end)
    if okField and value ~= nil then return U.unwrap(value) end
end

local function classChain(classObject)
    local chain, seen = {}, {}
    local current = classObject
    while current ~= nil and #chain < 24 do
        local okName, name = pcall(function() return current:GetFullName() end)
        if not okName or type(name) ~= 'string' or seen[name] then break end
        seen[name] = true
        chain[#chain + 1] = current
        local nextClass = superOf(current)
        if nextClass == nil then break end
        local okValid, isValid = pcall(function() return nextClass:IsValid() end)
        if not okValid or isValid ~= true then break end
        current = nextClass
    end
    return chain
end

local function resolveClass(spec)
    if not spec or spec == '' then return nil end
    if spec:find('[/%.]', 1) then
        local okDirect, direct = pcall(StaticFindObject, spec)
        if okDirect and U.valid(direct) then return direct, U.text(direct:GetFullName()) end
    end
    local lowerSpec = spec:lower()
    local found, resolved
    eachLoadedClass(function(classObject, name)
        if found then return end
        local lowerName = name:lower()
        local short = classShortName(name):lower()
        if short == lowerSpec or lowerName == lowerSpec
            or lowerName:sub(-#lowerSpec - 1) == '.' .. lowerSpec then
            found = classObject
            resolved = name
        end
    end)
    if found then return found, resolved end
    local short = classShortName(spec)
    local shortLower = short:lower()
    for _, object in ipairs(FindAllOf(short) or {}) do
        local ok, classObject = pcall(function() return object:GetClass() end)
        if ok and U.valid(classObject) then
            local okName, cname = pcall(function() return classObject:GetFullName() end)
            if okName and type(cname) == 'string' and classShortName(cname):lower() == shortLower then
                return classObject, cname
            end
        end
    end
end

local function collectProperties(owners, keywords)
    local found = {}
    for _, owner in ipairs(owners) do
        pcall(function()
            owner:ForEachProperty(function(prop)
                local okName, fullName = pcall(function() return prop:GetFullName() end)
                if not okName or type(fullName) ~= 'string' then return end
                local name = shortPropertyName(fullName)
                if found[name] or not matchesKeywords(name, keywords) then return end
                local typeName = ''
                local okType, cppType = pcall(function() return prop:GetCPPType() end)
                if okType and type(cppType) == 'string' and cppType ~= '' then
                    typeName = cppType
                else
                    local okClass, propClass = pcall(function() return prop:GetClass() end)
                    if okClass and propClass ~= nil then
                        local okCName, classFullName = pcall(function() return propClass:GetFullName() end)
                        if okCName and type(classFullName) == 'string' then
                            local shortType = classFullName:match('([^%.]+)$') or classFullName
                            typeName = shortType:gsub('Property$', '')
                        end
                    end
                end
                found[name] = { name = name, typeName = typeName }
            end)
        end)
    end
    local props = {}
    for _, prop in pairs(found) do props[#props + 1] = prop end
    table.sort(props, function(a, b) return a.name < b.name end)
    return props
end

local function classPropertyList(classObject, keywords)
    return collectProperties(classChain(classObject), keywords)
end

local function collectFunctions(owners, keywords)
    local seen = {}
    for _, owner in ipairs(owners) do
        pcall(function()
            owner:ForEachFunction(function(fn)
                local okName, fullName = pcall(function() return fn:GetFullName() end)
                if not okName or type(fullName) ~= 'string' then return end
                local name = shortPropertyName(fullName)
                if matchesKeywords(name, keywords) then seen[name] = true end
            end)
        end)
    end
    local fns = {}
    for name in pairs(seen) do fns[#fns + 1] = name end
    table.sort(fns)
    return fns
end

local function classFunctionList(classObject, keywords)
    return collectFunctions(classChain(classObject), keywords)
end

local function findClassCommand(substr)
    local needle = tostring(substr or ''):lower()
    local matches = {}
    local stats = eachLoadedClass(function(_, name)
        if needle == '' or name:lower():find(needle, 1, true) then
            matches[#matches + 1] = name
        end
    end)
    table.sort(matches)
    local capped = {}
    for index = 1, math.min(#matches, 250) do capped[#capped + 1] = matches[index] end
    S.log('DIAG findclass[' .. tostring(substr) .. '] count=' .. #matches
        .. (#matches > #capped and (' showing=' .. #capped) or '')
        .. ' sources=' .. table.concat(stats, ' '))
    logChunks('DIAG findclass  ', capped, ' | ', 1000)
end

local function apiProbe()
    for _, source in ipairs({ 'Class', 'BlueprintGeneratedClass', 'WidgetBlueprintGeneratedClass',
        'UserDefinedStruct', 'ScriptStruct', 'Actor', 'Object', 'Widget' }) do
        local ok, list = pcall(function() return FindAllOf(source) end)
        local count = ok and type(list) == 'table' and #list or -1
        local sample = {}
        if count > 0 then
            for index = 1, math.min(#list, 3) do
                local obj = list[index]
                local okName, name = pcall(function() return obj:GetFullName() end)
                local okClass, cls = pcall(function() return obj:GetClass():GetFullName() end)
                sample[#sample + 1] = tostring(okName and name or 'ERR')
                    .. ' [' .. tostring(okClass and cls or 'ERR') .. ']'
            end
        end
        S.log('DIAG apiprobe FindAllOf(' .. source .. ') ok=' .. tostring(ok)
            .. ' count=' .. tostring(count)
            .. (#sample > 0 and (' sample=' .. table.concat(sample, ' | ')) or ''))
    end
    local keys = {}
    for key, value in pairs(_G) do
        if type(key) == 'string' and not key:match('^_') then
            local lower = key:lower()
            if lower:find('find') or lower:find('object') or lower:find('class')
                or lower:find('static') or lower:find('load') or lower:find('hook')
                or lower:find('register') or lower:find('ue') or lower:find('scan')
                or lower:find('all') or lower:find('get') then
                keys[#keys + 1] = key .. ':' .. type(value)
            end
        end
    end
    table.sort(keys)
    S.log('DIAG apiprobe globals (' .. #keys .. ')')
    logChunks('DIAG apiprobe global ', keys, ' | ', 1000)
    local ok, helpers = pcall(require, 'UEHelpers')
    if ok and type(helpers) == 'table' then
        local hkeys = {}
        for key, value in pairs(helpers) do hkeys[#hkeys + 1] = tostring(key) .. ':' .. type(value) end
        table.sort(hkeys)
        S.log('DIAG apiprobe UEHelpers (' .. #hkeys .. '): ' .. table.concat(hkeys, ' | '))
    else
        S.log('DIAG apiprobe UEHelpers require failed: ' .. tostring(helpers))
    end
end

local function classInfoCommand(arg)
    local spec, keywords = arg:match('^([^:]+):(.*)$')
    if not spec then spec = arg end
    local classObject, resolved = resolveClass(spec)
    if not U.valid(classObject) then
        S.log('DIAG classinfo[' .. tostring(arg) .. ']: class not found')
        return
    end
    local label = classShortName(resolved)
    local chain = classChain(classObject)
    local chainNames = {}
    for _, item in ipairs(chain) do
        local okName, itemName = pcall(function() return item:GetFullName() end)
        chainNames[#chainNames + 1] = classShortName(okName and itemName or '?')
    end
    S.log('DIAG classinfo ' .. label .. ' path=' .. tostring(resolved)
        .. ' chain=' .. table.concat(chainNames, ' -> ')
        .. (keywords and keywords ~= '' and (' kw=' .. keywords) or ''))
    local props = classPropertyList(classObject, keywords)
    local propParts = {}
    for _, prop in ipairs(props) do
        if prop.typeName ~= '' then
            propParts[#propParts + 1] = prop.name .. ':' .. prop.typeName
        else
            propParts[#propParts + 1] = prop.name
        end
    end
    S.log('DIAG classinfo ' .. label .. ' properties (' .. #propParts .. ')')
    logChunks('DIAG classinfo prop ', propParts, ' | ', 1100)
    local fns = classFunctionList(classObject, keywords)
    S.log('DIAG classinfo ' .. label .. ' functions (' .. #fns .. ')')
    logChunks('DIAG classinfo fn ', fns, ' | ', 1100)
end

local function gatherInstances(classSpec)
    local short = classShortName(classSpec)
    local wanted = short:lower()
    local preferred, others = {}, {}
    for _, object in ipairs(FindAllOf(short) or {}) do
        if U.valid(object) then
            local ok, name = pcall(function() return object:GetFullName() end)
            local okClass, classObject = pcall(function() return object:GetClass() end)
            local actualShort = ''
            if okClass and U.valid(classObject) then
                local okCName, className = pcall(function() return classObject:GetFullName() end)
                if okCName and type(className) == 'string' then actualShort = classShortName(className):lower() end
            end
            if ok and type(name) == 'string' and actualShort == wanted
                and not name:find('Default__', 1, true) then
                if name:find('PersistentLevel', 1, true) or name:find('/Engine/Transient', 1, true) then
                    preferred[#preferred + 1] = object
                else
                    others[#others + 1] = object
                end
            end
        end
    end
    for _, object in ipairs(others) do preferred[#preferred + 1] = object end
    return preferred, short
end

local function looseField(object, name)
    local direct = U.field(object, name)
    if direct ~= nil then return direct end
    local lower = name:lower()
    local matchName
    local function scan(owner)
        pcall(function()
            owner:ForEachProperty(function(prop)
                if matchName then return end
                local okName, fullName = pcall(function() return prop:GetFullName() end)
                if not okName or type(fullName) ~= 'string' then return end
                local propName = shortPropertyName(fullName)
                local propLower = propName:lower()
                if propLower == lower or propLower:sub(1, #lower) == lower then
                    matchName = propName
                end
            end)
        end)
    end
    local okClass, classObject = pcall(function() return object:GetClass() end)
    if okClass and U.valid(classObject) then
        local className = U.text(classObject:GetFullName())
        if className:find('UserDefinedStruct', 1, true) or className:find('ScriptStruct', 1, true) then
            scan(object)
        else
            for _, item in ipairs(classChain(classObject)) do
                scan(item)
                if matchName then break end
            end
        end
    else
        scan(object)
    end
    if matchName then return U.field(object, matchName) end
end

local function resolveTarget(arg)
    local classSpec, nested = arg:match('^([^|]+)|(.*)$')
    if not classSpec then classSpec = arg end
    local instances, short = gatherInstances(classSpec)
    if #instances == 0 then return nil, short, 'no live instance' end
    local object = instances[1]
    if nested and nested ~= '' then
        for segment in nested:gmatch('[^|/]+') do
            local nextObject = looseField(object, segment)
            if nextObject == nil or not U.usable(nextObject) then
                return nil, short, 'path segment not found: ' .. segment
            end
            object = nextObject
        end
    end
    return object, short, nil, #instances
end

local function describeValue(value)
    value = U.unwrap(value)
    if value == nil then return 'nil' end
    local kind = type(value)
    if kind == 'number' or kind == 'boolean' or kind == 'string' then
        return tostring(value)
    end
    if kind == 'table' then
        local x, y, z = U.point(value)
        if x and y and z then return string.format('(%.2f,%.2f,%.2f)', x, y, z) end
        local pitch, yaw, roll = U.rotation(value)
        if pitch and yaw and roll then
            return string.format('(p=%.2f,y=%.2f,r=%.2f)', pitch, yaw, roll)
        end
    end
    local okValid, isValid = pcall(function() return value:IsValid() end)
    local okName, fullName = pcall(function() return value:GetFullName() end)
    local looksObject = okValid and isValid == true and okName and type(fullName) == 'string'
    if looksObject then
        local className = ''
        local okClass, classObject = pcall(function() return value:GetClass() end)
        if okClass and classObject ~= nil then
            local okCName, classNameValue = pcall(function() return classObject:GetFullName() end)
            if okCName and type(classNameValue) == 'string' then className = classNameValue end
        end
        return 'OBJ[' .. className .. ']' .. fullName
    end
    local okStr, strValue = pcall(function() return value:ToString() end)
    if okStr and type(strValue) == 'string' and strValue ~= '' then
        return 'STR:' .. strValue
    end
    local okArray, arrayCount = pcall(function()
        local count = 0
        value:ForEach(function() count = count + 1 end)
        return count
    end)
    if okArray and type(arrayCount) == 'number' then return '<array n=' .. arrayCount .. '>' end
    if kind == 'table' then
        local count = 0
        for _ in pairs(value) do count = count + 1 end
        return '<table n=' .. count .. '>'
    end
    return '<' .. kind .. '>'
end

probeValueText = function(object, name)
    local ok, value = pcall(function() return object[name] end)
    if not ok then return nil end
    return describeValue(value)
end

local function instanceInfoCommand(arg)
    local targetSpec, keywords = arg:match('^([^:]+):(.*)$')
    if not targetSpec then targetSpec = arg end
    local object, short, err, count = resolveTarget(targetSpec)
    if not U.valid(object) then
        S.log('DIAG instinfo[' .. tostring(arg) .. ']: target not found (' .. tostring(err or short) .. ')')
        return
    end
    local okClass, classObject = pcall(function() return object:GetClass() end)
    if not okClass or not U.valid(classObject) then
        S.log('DIAG instinfo[' .. tostring(arg) .. ']: class unavailable')
        return
    end
    local className = U.text(classObject:GetFullName())
    local isStruct = className:find('UserDefinedStruct', 1, true) ~= nil
        or className:find('ScriptStruct', 1, true) ~= nil
    S.log('DIAG instinfo ' .. targetSpec .. ' struct=' .. tostring(isStruct)
        .. ' class=' .. className
        .. ' target=' .. U.text(object:GetFullName())
        .. ' instances=' .. tostring(count or '?'))
    local props
    if isStruct then
        props = collectProperties({ object }, keywords)
        if #props == 0 then props = classPropertyList(classObject, keywords) end
    else
        props = classPropertyList(classObject, keywords)
    end
    local parts = {}
    for _, prop in ipairs(props) do
        local value = probeValueText(object, prop.name)
        if value ~= nil then parts[#parts + 1] = prop.name .. '=' .. value end
    end
    S.log('DIAG instinfo ' .. classShortName(className) .. ' values (' .. #parts
        .. (keywords and keywords ~= '' and (', kw=' .. keywords) or '') .. ')')
    logChunks('DIAG instinfo val ', parts, ' | ', 1100)
end

local function actorsCommand(substr)
    local needle = tostring(substr or ''):lower()
    local matches, total = {}, 0
    for _, actor in ipairs(FindAllOf('Actor') or {}) do
        if U.valid(actor) then
            local ok, name = pcall(function() return actor:GetFullName() end)
            if ok and type(name) == 'string' and not name:find('Default__', 1, true) then
                total = total + 1
                if needle == '' or needle == '*' or name:lower():find(needle, 1, true) then
                    matches[#matches + 1] = { name = name, actor = actor }
                end
            end
        end
    end
    table.sort(matches, function(a, b) return a.name < b.name end)
    S.log('DIAG actors[' .. tostring(substr) .. '] matched=' .. #matches .. ' liveActors=' .. total)
    for index = 1, math.min(#matches, 200) do
        local entry = matches[index]
        local locText = '?'
        local okLoc, loc = pcall(function() return entry.actor:K2_GetActorLocation() end)
        if okLoc and type(loc) == 'table' then
            locText = string.format('(%.1f,%.1f,%.1f)',
                tonumber(loc.X) or 0, tonumber(loc.Y) or 0, tonumber(loc.Z) or 0)
        end
        local cls = '?'
        pcall(function() cls = U.text(entry.actor:GetClass():GetFullName()) end)
        S.log('DIAG actor ' .. entry.name .. ' class=' .. cls .. ' loc=' .. locText)
    end
end

local function findPropertyByPrefix(classObject, prefix)
    local lower = prefix:lower()
    local found
    pcall(function()
        classObject:ForEachProperty(function(prop)
            if found then return end
            local name = shortPropertyName(U.text(prop:GetFullName()))
            if name:lower():find(lower, 1, true) then found = name end
        end)
    end)
    return found
end

local function inventoryDump()
    local okRead, data, readError = pcall(function() return S.Economy.read() end)
    if not okRead or not data then
        S.log('DIAG invdump economy unavailable: ' .. tostring(okRead and readError or data))
        return
    end
    local F = (S.Economy and S.Economy.FIELDS) or {}
    local progress = data.progress
    if not U.valid(progress) then S.log('DIAG invdump: playerProgress missing'); return end
    local progressClass = progress:GetClass()
    local invProp = findPropertyByPrefix(progressClass, 'runtimeinventory') or F.inventory
    local inventory = U.field(progress, invProp)
    S.log('DIAG invdump progress=' .. U.text(progress:GetFullName())
        .. ' class=' .. U.text(progressClass:GetFullName())
        .. ' invProp=' .. tostring(invProp)
        .. ' inventoryType=' .. type(inventory)
        .. ' inventory=' .. describeValue(inventory))
    if not U.usable(inventory) then S.log('DIAG invdump: inventory unavailable'); return end
    local rows = {}
    local count = 0
    local rowClassText, rowPropsText = '?', ''
    local nameField, amountField = F.name, F.amount
    local okEach, errEach = pcall(function()
        U.each(inventory, function(row)
            count = count + 1
            if count == 1 then
                local rowText = describeValue(row)
                S.log('DIAG invdump firstRow type=' .. type(row) .. ' value=' .. rowText)
                rowClassText = rowText
                if type(row) == 'table' then
                    local names = {}
                    for key in pairs(row) do names[#names + 1] = tostring(key) end
                    table.sort(names)
                    rowPropsText = table.concat(names, ' | ')
                end
            end
            local nameValue = U.field(row, nameField)
            local amountValue = U.field(row, amountField)
            local key = nameValue ~= nil and U.text(nameValue) or '<missing>'
            local amountText
            if amountValue == nil then
                amountText = '<missing>'
            elseif type(amountValue) == 'number' or type(amountValue) == 'boolean'
                or type(amountValue) == 'string' then
                amountText = tostring(amountValue)
            else
                amountText = U.text(amountValue)
            end
            rows[#rows + 1] = { key = key, amount = amountText }
        end)
    end)
    S.log('DIAG invdump rows=' .. count .. ' ok=' .. tostring(okEach)
        .. ' err=' .. tostring(errEach) .. ' rowClass=' .. rowClassText
        .. ' nameField=' .. tostring(nameField) .. ' amountField=' .. tostring(amountField))
    S.log('DIAG invdump rowProps: ' .. rowPropsText)
    table.sort(rows, function(a, b) return a.key:lower() < b.key:lower() end)
    for _, entry in ipairs(rows) do
        S.log('DIAG invrow ' .. entry.key .. ' = ' .. entry.amount)
    end
end

local function parseScalarText(text)
    if text == 'true' then return true end
    if text == 'false' then return false end
    local number = tonumber(text)
    if number ~= nil then return number end
    return text
end

local function propertyOwnerFor(object)
    local okClass, classObject = pcall(function() return object:GetClass() end)
    if okClass and U.valid(classObject) then
        local className = U.text(classObject:GetFullName())
        if className:find('UserDefinedStruct', 1, true) or className:find('ScriptStruct', 1, true) then
            return object, className
        end
        return classObject, className
    end
    return object, '?'
end

local function cdoInfoCommand(arg)
    local spec, keywords = arg:match('^([^:]+):(.*)$')
    if not spec then spec = arg end
    local classObject, resolved = resolveClass(spec)
    if not U.valid(classObject) then
        S.log('DIAG cdoinfo[' .. tostring(arg) .. ']: class not found')
        return
    end
    local okCdo, cdo = pcall(function() return classObject:GetCDO() end)
    if not okCdo or not U.valid(cdo) then
        S.log('DIAG cdoinfo ' .. classShortName(resolved) .. ': CDO unavailable ok=' .. tostring(okCdo)
            .. ' err=' .. tostring(cdo))
        return
    end
    S.log('DIAG cdoinfo ' .. classShortName(resolved) .. ' path=' .. tostring(resolved)
        .. (keywords and keywords ~= '' and (' kw=' .. keywords) or ''))
    local props = classPropertyList(classObject, keywords)
    local parts = {}
    for _, prop in ipairs(props) do
        local value = probeValueText(cdo, prop.name)
        if value ~= nil then
            if prop.typeName ~= '' then
                parts[#parts + 1] = prop.name .. ':' .. prop.typeName .. '=' .. value
            else
                parts[#parts + 1] = prop.name .. '=' .. value
            end
        end
    end
    S.log('DIAG cdoinfo ' .. classShortName(resolved) .. ' values (' .. #parts
        .. (keywords and keywords ~= '' and (', kw=' .. keywords) or '') .. ')')
    logChunks('DIAG cdoinfo val ', parts, ' | ', 1100)
end

local function resolvePropertyName(owners, token)
    local lower = token:lower()
    local exact, prefix
    if type(owners) ~= 'table' then owners = { owners } end
    for _, owner in ipairs(owners) do
        pcall(function()
            owner:ForEachProperty(function(prop)
                local okName, fullName = pcall(function() return prop:GetFullName() end)
                if not okName or type(fullName) ~= 'string' then return end
                local name = shortPropertyName(fullName)
                local nameLower = name:lower()
                if nameLower == lower then exact = name end
                if not prefix and nameLower:sub(1, #lower) == lower then prefix = name end
            end)
        end)
    end
    return exact or prefix
end

local function arrayDumpCommand(arg)
    local targetSpec, rest = arg:match('^([^:]+):(.+)$')
    if not targetSpec or not rest then
        S.log('DIAG arradump usage: arradump:<Class[|path]>:<arrayProp>[:keywords]')
        return
    end
    local propToken, keywords = rest:match('^([^:]+):(.*)$')
    if not propToken then propToken = rest end
    local object, short, err = resolveTarget(targetSpec)
    if not U.valid(object) then
        S.log('DIAG arradump target not found: ' .. tostring(targetSpec) .. ' ' .. tostring(err or ''))
        return
    end
    local owner, ownerClass = propertyOwnerFor(object)
    local owners
    if ownerClass:find('UserDefinedStruct', 1, true) or ownerClass:find('ScriptStruct', 1, true) then
        owners = { object }
    else
        owners = classChain(owner)
    end
    local propName = resolvePropertyName(owners, propToken)
    if not propName then
        S.log('DIAG arradump property not found: ' .. tostring(propToken) .. ' on ' .. tostring(short))
        return
    end
    local array = U.field(object, propName)
    S.log('DIAG arradump ' .. short .. '.' .. propName .. ' type=' .. type(array)
        .. ' value=' .. describeValue(array))
    local elements = {}
    pcall(function()
        if U.field(array, 'ForEach') then
            array:ForEach(function(index, value)
                elements[#elements + 1] = U.unwrap(value)
            end)
        elseif type(array) == 'table' then
            for _, value in ipairs(array) do elements[#elements + 1] = U.unwrap(value) end
        end
    end)
    S.log('DIAG arradump count=' .. #elements)
    for index = 1, math.min(#elements, 30) do
        local element = elements[index]
        local header = 'DIAG arr[' .. index .. '] ' .. describeValue(element)
        local fields = {}
        pcall(function()
            element:ForEachProperty(function(prop)
                local okName, fullName = pcall(function() return prop:GetFullName() end)
                if not okName or type(fullName) ~= 'string' then return end
                local name = shortPropertyName(fullName)
                if not matchesKeywords(name, keywords) then return end
                local value = probeValueText(element, name)
                if value ~= nil then fields[#fields + 1] = name .. '=' .. value end
            end)
        end)
        if #fields > 0 then header = header .. ' fields: ' .. table.concat(fields, ' | ') end
        S.log(header)
    end
end

local function setPropCommand(arg)
    local targetSpec, rest = arg:match('^([^:]+):(.+)$')
    local propToken, valueText
    if rest then propToken, valueText = rest:match('^([^=]+)=(.*)$') end
    if not targetSpec or not propToken then
        S.log('DIAG setprop usage: setprop:<Class[|path]>:<property>=<value>')
        return
    end
    local object, short, err = resolveTarget(targetSpec)
    if not U.valid(object) then
        S.log('DIAG setprop target not found: ' .. tostring(targetSpec) .. ' ' .. tostring(err or ''))
        return
    end
    local classObject = object:GetClass()
    local className = U.text(classObject:GetFullName())
    local owners
    if className:find('UserDefinedStruct', 1, true) or className:find('ScriptStruct', 1, true) then
        owners = { object }
    else
        owners = classChain(classObject)
    end
    local propName = resolvePropertyName(owners, propToken)
    if not propName then
        S.log('DIAG setprop property not found: ' .. tostring(propToken) .. ' on ' .. tostring(short))
        return
    end
    local want = parseScalarText(valueText)
    local okCur, cur = pcall(function() return object[propName] end)
    if not okCur then
        S.log('DIAG setprop read failed ' .. propName .. ': ' .. tostring(cur))
        return
    end
    cur = U.unwrap(cur)
    local curType = type(cur)
    if curType == 'number' then
        if type(want) ~= 'number' then
            S.log('DIAG setprop type mismatch ' .. propName .. ' current=number want=' .. type(want))
            return
        end
    elseif curType == 'boolean' then
        if type(want) == 'number' then
            want = want ~= 0
        elseif type(want) ~= 'boolean' then
            S.log('DIAG setprop type mismatch ' .. propName .. ' current=boolean want=' .. type(want))
            return
        end
    elseif curType == 'string' then
        want = tostring(want)
    else
        S.log('DIAG setprop refused non-scalar ' .. propName .. ' type=' .. curType)
        return
    end
    local before = tostring(cur)
    local okSet, setErr = pcall(function() object[propName] = want end)
    local okAfter, after = pcall(function() return object[propName] end)
    S.log('DIAG setprop ' .. short .. '.' .. propName .. ' ' .. before .. ' -> ' .. tostring(want)
        .. ' setOk=' .. tostring(okSet) .. ' err=' .. tostring(setErr)
        .. ' after=' .. tostring(okAfter and U.unwrap(after) or 'ERR'))
end

local function parseCallArgs(text)
    local args = {}
    if not text or text == '' then return args end
    local trimmed = text:match('^%s*(.-)%s*$')
    if trimmed:sub(1, 1) == '{' and trimmed:sub(-1) == '}' then
        local tbl = {}
        for key, value in trimmed:sub(2, -2):gmatch('([%w_]+)%s*=%s*([%-%d%.]+)') do
            tbl[key] = tonumber(value)
        end
        if next(tbl) ~= nil then
            args[#args + 1] = tbl
            return args
        end
    end
    for rawToken in text:gmatch('[^,]+') do
        local token = rawToken:match('^%s*(.-)%s*$')
        if token:sub(1, 6) == 'FName:' then
            args[#args + 1] = FName(token:sub(7))
        elseif token == 'true' then
            args[#args + 1] = true
        elseif token == 'false' then
            args[#args + 1] = false
        elseif tonumber(token) ~= nil then
            args[#args + 1] = tonumber(token)
        else
            args[#args + 1] = token
        end
    end
    return args
end

local function callFnCommand(arg)
    local targetSpec, rest = arg:match('^([^:]+):(.+)$')
    local fnName, argText
    if rest then fnName, argText = rest:match('^([%w_]+):?(.*)$') end
    if not targetSpec or not fnName then
        S.log('DIAG callfn usage: callfn:<Class[|path]>:<Function>[:arg1,arg2]')
        return
    end
    local object, short, err = resolveTarget(targetSpec)
    if not U.valid(object) then
        S.log('DIAG callfn target not found: ' .. tostring(targetSpec) .. ' ' .. tostring(err or ''))
        return
    end
    local fn = U.field(object, fnName)
    if not fn then
        S.log('DIAG callfn ' .. short .. '.' .. fnName .. ': function missing')
        return
    end
    local function pack(...)
        return { n = select('#', ...), ... }
    end
    local args = parseCallArgs(argText)
    local unpackFn = table.unpack or unpack
    local results = pack(pcall(fn, object, unpackFn(args)))
    local ok = results[1]
    if not ok then
        S.log('DIAG callfn ' .. short .. '.' .. fnName .. ' ok=false err=' .. tostring(results[2]))
        return
    end
    local parts = {}
    for index = 2, results.n do
        local value = results[index]
        local kind = type(value)
        if kind == 'number' or kind == 'boolean' or kind == 'string' then
            parts[#parts + 1] = tostring(value)
        elseif kind == 'table' then
            local x, y, z = U.point(value)
            local pitch, yaw, roll = U.rotation(value)
            if x and y and z then
                parts[#parts + 1] = string.format('(%.2f,%.2f,%.2f)', x, y, z)
            elseif pitch and yaw and roll then
                parts[#parts + 1] = string.format('(p=%.2f,y=%.2f,r=%.2f)', pitch, yaw, roll)
            else
                parts[#parts + 1] = '<table>'
            end
        elseif U.valid(value) then
            parts[#parts + 1] = 'OBJ:' .. U.text(value:GetFullName())
        else
            parts[#parts + 1] = '<' .. kind .. '>'
        end
    end
    S.log('DIAG callfn ' .. short .. '.' .. fnName .. ' ok=true args=' .. #args
        .. ' results=' .. (results.n - 1) .. ' [' .. table.concat(parts, ', ') .. ']')
end

local function fnInfoCommand(arg)
    local spec, fnName = arg:match('^([^:]+):([%w_]+)$')
    if not spec then
        S.log('DIAG fninfo usage: fninfo:<ClassPathOrShortName>:<Function>')
        return
    end
    local classObject, resolved = resolveClass(spec)
    if not U.valid(classObject) then
        S.log('DIAG fninfo[' .. tostring(spec) .. ']: class not found')
        return
    end
    local objectPath = tostring(resolved):match('^%S+ (.*)$') or tostring(resolved)
    local okFind, fn = pcall(StaticFindObject, objectPath .. ':' .. fnName)
    if not okFind or fn == nil or not U.usable(fn) then
        S.log('DIAG fninfo ' .. classShortName(resolved) .. '.' .. fnName
            .. ': function not found at ' .. objectPath .. ':' .. fnName)
        return
    end
    local params = {}
    local ok, err = pcall(function()
        fn:ForEachProperty(function(prop)
            params[#params + 1] = U.text(prop:GetFullName())
        end)
    end)
    S.log('DIAG fninfo ' .. classShortName(resolved) .. '.' .. fnName
        .. ' params(' .. #params .. ') ok=' .. tostring(ok) .. ' err=' .. tostring(err)
        .. ': ' .. table.concat(params, ' | '))
end

local function panelPairs(map)
    local keys = {}
    for key in pairs(type(map) == 'table' and map or {}) do keys[#keys + 1] = tostring(key) end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = key .. ':' .. tostring(map[key]) end
    return table.concat(parts, ',')
end

local function runAfterAction(label, action, value)
    local ok, err = pcall(function() S.action(action, value) end)
    if not ok then
        S.log('DevTest ' .. label .. ' action error=' .. tostring(err))
        return
    end
    if S.visible then
        local renderOk, renderErr = pcall(function() S.renderMenu() end)
        if not renderOk then S.log('DevTest ' .. label .. ' render error=' .. tostring(renderErr)) end
    end
    S.log('DevTest ' .. label .. ' ok=' .. tostring(S.messageIsError ~= true)
        .. ' message=' .. tostring(S.message))
end

local function stateCommand()
    local loadErrors = panelPairs(S.moduleLoadErrors)
    S.log('STATE menu activeTab=' .. tostring(S.activeTab)
        .. ' visible=' .. tostring(S.visible == true)
        .. ' captureKey=' .. tostring(S.captureKey == true)
        .. ' message=' .. tostring(S.message)
        .. ' messageIsError=' .. tostring(S.messageIsError == true)
        .. ' moduleLoadErrors=' .. (loadErrors ~= '' and loadErrors or 'none')
        .. ' espRendererAttached=' .. tostring(S.espRenderer ~= nil and S.espRenderer.attached == true)
        .. ' espPassive=' .. tostring(S.espRenderer ~= nil and S.espRenderer.options ~= nil
            and S.espRenderer.options.passive == true))
    if S.Noclip ~= nil and type(S.Noclip.getSpeedMultiplier) == 'function' then
        local noclipState = S.Noclip.state()
        S.log('STATE noclip active=' .. tostring(noclipState.active == true)
            .. ' combatActive=' .. tostring(noclipState.combatActive == true)
            .. ' combatAvailable=' .. tostring(noclipState.combatAvailable == true)
            .. ' combatReason=' .. tostring(noclipState.combatReason or '')
            .. ' combatDriver=' .. tostring(type(S.Noclip.getCombatDebug) == 'function'
                and S.Noclip.getCombatDebug().driver or '?')
            .. ' noclipSpeed=' .. tostring(S.Noclip.getSpeedMultiplier())
            .. ' forceShift=' .. tostring(S.Noclip.testForceShift == true)
            .. ' forceForward=' .. tostring(S.Noclip.testForceForward == true)
            .. ' forceBack=' .. tostring(S.Noclip.testForceBack == true)
            .. ' forceLeft=' .. tostring(S.Noclip.testForceLeft == true)
            .. ' forceRight=' .. tostring(S.Noclip.testForceRight == true)
            .. ' exitGuard=' .. tostring(S.Noclip.testDisableExitGuard ~= true)
            .. ' menuKey=' .. tostring(S.noclipKey and S.noclipKey.label or '?')
            .. ' teleportKey=' .. tostring(S.teleportKey and S.teleportKey.label or '?')
            .. ' combatKey=' .. tostring(S.combatKey and S.combatKey.label or '?')
            .. ' captureKey=' .. tostring(S.captureKey == true)
            .. ' captureTarget=' .. tostring(S.captureTarget or 'none'))
    end
    if S.Cheats ~= nil and type(S.Cheats.state) == 'function' then
        local ok, st = pcall(S.Cheats.state)
        if ok and type(st) == 'table' then
            local toggleOrder = { 'god', 'infiniteDash', 'noReload', 'infiniteAmmo', 'noRecoil', 'rapidFire', 'noSpellCd',
                'freezeAi', 'thirdPerson', 'stats60', 'lowGravity', 'youNormalSpeed' }
            local toggles, unavailable = {}, {}
            for _, id in ipairs(toggleOrder) do
                local entry = type(st.toggles) == 'table' and st.toggles[id] or nil
                if type(entry) == 'table' then
                    toggles[#toggles + 1] = id .. ':' .. (entry.on == true and 'on' or 'off')
                        .. (entry.available == false and '(unavailable)' or '')
                    if entry.available == false and tostring(entry.reason or '') ~= '' then
                        unavailable[#unavailable + 1] = id .. '=' .. tostring(entry.reason)
                    end
                end
            end
            local values = {}
            if type(st.values) == 'table' then
                for _, key in ipairs({ 'runSpeed', 'jump', 'gravity', 'size', 'slowMotion',
                    'thirdPersonDistance', 'damage', 'fov' }) do
                    values[#values + 1] = key .. ':' .. tostring(st.values[key])
                end
            end
            S.log('STATE cheats available=' .. tostring(st.available) .. ' reason=' .. tostring(st.reason)
                .. ' toggles{' .. table.concat(toggles, ',') .. '} values{'
                .. table.concat(values, ',') .. '}')
            if #unavailable > 0 then
                S.log('STATE cheats unavailable ' .. table.concat(unavailable, '; '))
            end
            if type(S.Cheats.statsState) == 'function' then
                local okStats, stats = pcall(S.Cheats.statsState)
                if okStats and type(stats) == 'table' then
                    S.log('STATE cheats extras stats60.active=' .. tostring(stats.active)
                        .. ' patched=' .. tostring(stats.patched)
                        .. ' hook=' .. tostring(stats.hook)
                        .. ' slowMotionFault=' .. tostring(stats.slowMotionFault)
                        .. ' freezeCount=' .. tostring(stats.freezeCount))
                end
            end
        else
            S.log('STATE cheats error=' .. tostring(st))
        end
    else
        S.log('STATE cheats unavailable=module missing')
    end
    if S.PlayerProgress ~= nil and type(S.PlayerProgress.state) == 'function' then
        local ok, st = pcall(S.PlayerProgress.state)
        if ok and type(st) == 'table' then
            local resources = {}
            if type(st.resources) == 'table' then
                for _, res in ipairs(st.resources) do
                    if type(res) == 'table' then
                        resources[#resources + 1] = tostring(res.id) .. ':' .. tostring(res.value)
                    end
                end
            end
            S.log('STATE progress available=' .. tostring(st.available)
                .. ' canApply=' .. tostring(st.canApply)
                .. ' reason=' .. tostring(st.reason)
                .. ' heroLevel=' .. tostring(st.heroLevel)
                .. ' heroPrestige=' .. tostring(st.heroPrestige)
                .. ' weapon=' .. tostring(st.weaponName) .. ':' .. tostring(st.weaponLevel)
                .. ' weaponPrestige=' .. tostring(st.weaponPrestige)
                .. ' statPoints=' .. tostring(st.statPoints)
                .. ' jokerSlots=' .. tostring(st.jokerSlots)
                .. ' resources{' .. table.concat(resources, ',') .. '}'
                .. (st.error and (' error=' .. tostring(st.error)) or ''))
        else
            S.log('STATE progress error=' .. tostring(st))
        end
    else
        S.log('STATE progress unavailable=module missing')
    end
    if S.Jokers ~= nil and type(S.Jokers.state) == 'function' then
        local ok, st = pcall(S.Jokers.state)
        if ok and type(st) == 'table' then
            local selected = type(st.selected) == 'table' and st.selected or nil
            local itemCount = type(st.items) == 'table' and #st.items or 0
            S.log('STATE jokers available=' .. tostring(st.available)
                .. ' reason=' .. tostring(st.reason)
                .. ' index=' .. tostring(st.index) .. '/' .. tostring(itemCount)
                .. ' mode=' .. tostring(st.mode)
                .. ' selected=' .. (selected
                    and (tostring(selected.name or '?') .. '(' .. tostring(selected.id) .. ')')
                    or 'none'))
        else
            S.log('STATE jokers error=' .. tostring(st))
        end
    else
        S.log('STATE jokers unavailable=module missing')
    end
    if S.Aimbot ~= nil and type(S.Aimbot.state) == 'function' then
        local ok, st = pcall(S.Aimbot.state)
        if ok and type(st) == 'table' then
            S.log('STATE aimbot available=' .. tostring(st.available)
                .. ' reason=' .. tostring(st.reason)
                .. ' toggles{' .. panelPairs(st.toggles) .. '}'
                .. ' mode=' .. tostring(st.mode) .. ' priority=' .. tostring(st.priority)
                .. ' fov=' .. tostring(st.fov) .. ' smooth=' .. tostring(st.smooth)
                .. ' shootSmooth=' .. tostring(st.shootSmooth)
                .. ' switchDelay=' .. tostring(st.switchDelay)
                .. ' breakaway=' .. tostring(st.breakaway)
                .. ' healThreshold=' .. tostring(st.healThreshold)
                .. ' ricochets=' .. tostring(st.ricochets)
                .. ' targetName=' .. tostring(st.targetName))
        else
            S.log('STATE aimbot error=' .. tostring(st))
        end
    else
        S.log('STATE aimbot unavailable=module missing')
    end
    if S.World ~= nil and type(S.World.state) == 'function' then
        local ok, st = pcall(S.World.state)
        if ok and type(st) == 'table' then
            local props = type(st.props) == 'table' and st.props or {}
            local selected = type(props.selected) == 'table' and props.selected or nil
            local function worldToggleText(entry)
                if type(entry) ~= 'table' then return 'nil' end
                local text = entry.on == true and 'on' or 'off'
                if entry.available == false then text = text .. '(unavailable)' end
                if type(entry.reason) == 'string' and entry.reason ~= '' then
                    text = text .. '[' .. entry.reason .. ']'
                end
                return text
            end
            local worldToggles = type(st.toggles) == 'table' and st.toggles or {}
            S.log('STATE world available=' .. tostring(st.available)
                .. ' reason=' .. tostring(st.reason)
                .. ' weather=' .. tostring(st.weather)
                .. ' timeOfDay=' .. tostring(st.timeOfDay)
                .. ' toggles{giantHeads:' .. worldToggleText(worldToggles.giantHeads)
                .. ',rainbowTrail:' .. worldToggleText(worldToggles.rainbowTrail) .. '}'
                .. ' props=' .. tostring(props.index) .. '/'
                .. tostring(type(props.items) == 'table' and #props.items or 0)
                .. ' selected=' .. (selected and tostring(selected.label or selected.id) or 'none')
                .. ' spawned=' .. tostring(props.spawnedCount))
        else
            S.log('STATE world error=' .. tostring(st))
        end
    else
        S.log('STATE world unavailable=module missing')
    end
    if S.Teleport ~= nil and type(S.Teleport.state) == 'function' then
        local ok, st = pcall(S.Teleport.state)
        if ok and type(st) == 'table' then
            S.log('STATE teleport available=' .. tostring(st.available)
                .. ' reason=' .. tostring(st.reason)
                .. ' inMission=' .. tostring(st.inMission == true)
                .. ' objectiveAvailable=' .. tostring(st.objectiveAvailable == true)
                .. ' objective=' .. tostring(st.objectiveLabel)
                .. ' bossAvailable=' .. tostring(st.bossAvailable == true)
                .. ' boss=' .. tostring(st.bossLabel)
                .. ' freecamActive=' .. tostring(st.freecamActive == true)
                .. ' combatActive=' .. tostring(st.combatActive == true)
                .. ' pawn=' .. tostring(st.pawnName))
        else
            S.log('STATE teleport error=' .. tostring(st))
        end
    else
        S.log('STATE teleport unavailable=module missing')
    end
    if S.CheatMenu ~= nil and type(S.CheatMenu.state) == 'function' then
        local ok, st = pcall(S.CheatMenu.state)
        if ok and type(st) == 'table' then
            S.log('STATE cheatmenu available=' .. tostring(st.available)
                .. ' reason=' .. tostring(st.reason)
                .. ' inMission=' .. tostring(st.inMission == true)
                .. ' uranium=' .. tostring(st.uranium)
                .. ' modifier=' .. tostring(st.modifier))
        else
            S.log('STATE cheatmenu error=' .. tostring(st))
        end
    else
        S.log('STATE cheatmenu unavailable=module missing')
    end
    if S.SelfRevive ~= nil and type(S.SelfRevive.state) == 'function' then
        local ok, st = pcall(S.SelfRevive.state)
        if ok and type(st) == 'table' then
            S.log('STATE selfrevive available=' .. tostring(st.available)
                .. ' reason=' .. tostring(st.reason)
                .. ' enabled=' .. tostring(st.enabled == true)
                .. ' auto=' .. tostring(st.auto == true)
                .. ' godSafety=' .. tostring(st.godSafety == true)
                .. ' revives=' .. tostring(st.revives or 0)
                .. ' inMission=' .. tostring(st.inMission == true)
                .. ' protectionRemaining=' .. string.format('%.2f', tonumber(st.protectionRemaining) or 0)
                .. ' lastError=' .. tostring(st.lastError or ''))
        else
            S.log('STATE selfrevive error=' .. tostring(st))
        end
    else
        S.log('STATE selfrevive unavailable=module missing')
    end
end

local function espStateCommand()
    if S.Aimbot == nil or type(S.Aimbot.espEntries) ~= 'function' then
        S.log('ESP state aimbot module unavailable')
        return
    end
    local viewport
    local okVp, vp = pcall(function() return S.espRenderer and S.espRenderer:viewport() end)
    if okVp and type(vp) == 'table' and tonumber(vp.width) and tonumber(vp.height)
        and tonumber(vp.width) > 1 and tonumber(vp.height) > 1 then
        viewport = vp
    else
        viewport = { width = 2560, height = 1440, dpiScale = 1 }
    end
    local ok, entries = pcall(S.Aimbot.espEntries, viewport)
    if not ok or type(entries) ~= 'table' then
        S.log('ESP state error: ' .. tostring(entries))
        return
    end
    local parts = {}
    for index = 1, math.min(#entries, 8) do
        local entry = entries[index]
        if type(entry) == 'table' then
            parts[#parts + 1] = string.format('%s(x=%.1f,y=%.1f,d=%.0f,hp=%s)',
                tostring(entry.name), tonumber(entry.x) or 0, tonumber(entry.y) or 0,
                tonumber(entry.distance) or 0, tostring(entry.hp))
        end
    end
    S.log('ESP state count=' .. #entries
        .. ' viewport=' .. tostring(viewport.width) .. 'x' .. tostring(viewport.height)
        .. ' attached=' .. tostring(S.espRenderer ~= nil and S.espRenderer.attached == true)
        .. ' entries[' .. table.concat(parts, ',') .. ']')
end

local function devSetRowCommand(arg)
    local key, amountText = tostring(arg or ''):match('^([^:]+):(.+)$')
    local amount = tonumber(amountText)
    if not key or key == '' or not amount or amount % 1 ~= 0 then
        S.log('DevTest devsetrow usage: devsetrow:<key>:<amount>')
        return
    end
    local okRead, data, readError = pcall(function() return S.Economy.read() end)
    if not okRead or not data then
        S.log('DevTest devsetrow economy unavailable: ' .. tostring(okRead and readError or data))
        return
    end
    local F = (S.Economy and S.Economy.FIELDS) or {}
    local nameField = F.name or 'name_2_76A6ED884C1808D1663DD8B1AC4A7534'
    local amountField = F.amount or 'amount_5_BCEA82214D7F817FDA90DF805AF0C332'
    local invField = F.inventory or 'runtimeInventory_225_2397F74E446B3491AB63C28E8D13ACEC'
    local gi = data.gameInstance
    local progress = data.progress
    if not U.valid(gi) or not U.valid(progress) then
        S.log('DevTest devsetrow: game instance/progress unavailable')
        return
    end
    local function findRow(inv, wantedLower)
        if not U.usable(inv) then return nil, 0 end
        local found, count = nil, 0
        U.each(inv, function(row)
            count = count + 1
            local id = U.text(U.field(row, nameField))
            if id:lower() == wantedLower then found = row end
        end)
        return found, count
    end
    local lower = key:lower()
    local row, rowCount = findRow(U.field(progress, invField), lower)
    local appended = false
    local before = row and U.field(row, amountField) or nil
    local writeOk, writeErr
    if not row then
        -- Append a new row by rebuilding the runtime inventory array, using the
        -- same Lua-table-to-TArray<S_RuntimeInventory> pattern as PlayerProgress.
        local function makeFName(value)
            if FName ~= nil then return FName(value) end
            return value
        end
        writeOk, writeErr = pcall(function()
            local replacement = {}
            U.each(U.field(progress, invField), function(existing)
                local id = U.text(U.field(existing, nameField))
                local amt = U.field(existing, amountField)
                local entry = {}
                entry[nameField] = makeFName(id)
                entry[amountField] = amt
                replacement[#replacement + 1] = entry
            end)
            local entry = {}
            entry[nameField] = makeFName(key)
            entry[amountField] = amount
            replacement[#replacement + 1] = entry
            progress[invField] = replacement
        end)
        appended = writeOk == true
    else
        writeOk, writeErr = pcall(function() row[amountField] = amount end)
    end
    if not writeOk then
        S.log('DevTest devsetrow write failed for ' .. key .. ': ' .. tostring(writeErr))
        return
    end
    local afterRow = findRow(U.field(progress, invField), lower)
    local after = afterRow and U.field(afterRow, amountField) or nil
    local saveOk, saveErr = pcall(function() gi:F_ForceSave() end)
    local savedValue = nil
    if saveOk then
        local saveObject = U.field(gi, 'SG_PlayerProgress')
        local savedProgress = U.field(saveObject, 'playerProgress')
        if savedProgress then
            local savedRow = findRow(U.field(savedProgress, invField), lower)
            if savedRow then savedValue = U.field(savedRow, amountField) end
        end
    end
    S.log('DevTest devsetrow ' .. key .. ' before=' .. tostring(before)
        .. ' after=' .. tostring(after) .. ' requested=' .. tostring(amount)
        .. ' appended=' .. tostring(appended)
        .. ' writeOk=' .. tostring(writeOk) .. ' saveOk=' .. tostring(saveOk)
        .. ' saveErr=' .. tostring(saveErr)
        .. ' savedReadback=' .. tostring(savedValue))
end

local function invRefreshCommand()
    local gi = getGameInstance()
    if not U.valid(gi) then S.log('DevTest invrefresh: game instance unavailable'); return end
    local lib = StaticFindObject('/Game/Gamework/BPFL_PlayerDatas.BPFL_PlayerDatas_C')
    local cdo = U.valid(lib) and lib:GetCDO() or nil
    local ok, err = false, 'BPFL_PlayerDatas unavailable'
    if U.valid(cdo) then
        ok, err = pcall(function() cdo:F_RefreshInventoryCache(gi) end)
    end
    local cachedCount = '?'
    pcall(function()
        local cached = U.field(gi, 'playerInventoryCached')
        if U.usable(cached) then
            local n = 0
            U.each(cached, function() n = n + 1 end)
            cachedCount = tostring(n)
        end
    end)
    local widgets = FindAllOf('UI_Equipment_PlayerStats_C') or {}
    local refreshed = 0
    for _, w in ipairs(widgets) do
        if U.valid(w) and not U.text(w:GetFullName()):find('Default__', 1, true) then
            pcall(function() w:F_Refresh() end)
            pcall(function() w:F_UpdateTickets() end)
            pcall(function() w:F_UpdateFishcoins() end)
            refreshed = refreshed + 1
        end
    end
    S.log('DevTest invrefresh refreshOk=' .. tostring(ok) .. ' err=' .. tostring(err)
        .. ' cachedRows=' .. cachedCount .. ' widgets=' .. refreshed)
    for _, w in ipairs(widgets) do
        if U.valid(w) and not U.text(w:GetFullName()):find('Default__', 1, true) then
            S.log('DevTest invrefresh stats cacheTickets=' .. tostring(U.field(w, 'cacheTickets'))
                .. ' cacheFishcoins=' .. tostring(U.field(w, 'cacheFishcoins'))
                .. ' cacheGold=' .. tostring(U.field(w, 'cacheGold'))
                .. ' cacheBlueprints=' .. tostring(U.field(w, 'cacheBlueprints'))
                .. ' cacheQuestTokens=' .. tostring(U.field(w, 'cacheQuestTokens')))
        end
    end
end

local function fnTypeCommand(arg)
    local spec, fnName = arg:match('^([^:]+):([%w_]+)$')
    if not spec then S.log('DIAG fntype usage: fntype:<Class>:<Function>'); return end
    local object, short, err = resolveTarget(spec)
    if not U.valid(object) then
        S.log('DIAG fntype target not found: ' .. tostring(spec) .. ' ' .. tostring(err or ''))
        return
    end
    local value = U.field(object, fnName)
    local meta = getmetatable(value)
    local metaText = type(meta)
    if type(meta) == 'string' then metaText = 'protected' end
    local hasCall = type(meta) == 'table' and meta.__call ~= nil
    local classText = '?'
    if value ~= nil then
        pcall(function()
            if type(value) == 'userdata' or type(value) == 'table' then
                local cls = value:GetClass()
                if cls then classText = U.text(cls:GetFullName()) end
            end
        end)
    end
    S.log('DIAG fntype ' .. short .. '.' .. fnName .. ' type=' .. type(value)
        .. ' meta=' .. metaText .. ' hasCall=' .. tostring(hasCall) .. ' class=' .. classText)
end

--##############################################################################
-- v0.3 live probe helpers (local-only DevTest; not shipped)
--##############################################################################

local function v03Pawn()
    local current = S.Noclip and type(S.Noclip.state) == 'function' and S.Noclip.state() or {}
    local controller = current.controller
    local pawn = U.field(controller, 'Pawn')
    if not U.valid(pawn) then
        for _, candidate in ipairs(FindAllOf('PlayerController') or {}) do
            if U.valid(candidate) then
                local p = U.field(candidate, 'Pawn')
                if U.valid(p) and U.text(p:GetFullName()):find('BP_Player_', 1, true) then
                    pawn, controller = p, candidate
                    break
                end
            end
        end
    end
    if not U.valid(pawn) then
        pawn = FindFirstOf('BP_Player_Lobby_C') or FindFirstOf('BP_Player_C')
    end
    return pawn, controller
end

local function v03PlayerState()
    local ok, ps = pcall(FindFirstOf, 'BP_PlayerState_C')
    if ok and U.valid(ps) then return ps end
    local pawn = v03Pawn()
    if U.valid(pawn) then
        local okp, p = pcall(function() return pawn:GetPlayerState() end)
        if okp and U.valid(p) then return p end
    end
end

local function v03ResolveClass(spec)
    if not spec or spec == '' then return nil, 'empty class path' end
    local ok, obj = pcall(StaticFindObject, spec)
    if ok and U.valid(obj) then return obj end
    if type(LoadAsset) == 'function' then
        local okLoad, loadErr = pcall(LoadAsset, spec)
        if okLoad then
            ok, obj = pcall(StaticFindObject, spec)
            if ok and U.valid(obj) then return obj end
        else
            return nil, 'LoadAsset error: ' .. tostring(loadErr)
        end
    end
    return nil, 'StaticFindObject invalid for ' .. tostring(spec)
end

local function v03TransformAt(loc, rot, scale)
    return {
        Translation = { X = tonumber(loc.X) or 0, Y = tonumber(loc.Y) or 0, Z = tonumber(loc.Z) or 0 },
        Rotation = { Pitch = tonumber(rot.Pitch) or 0, Yaw = tonumber(rot.Yaw) or 0, Roll = tonumber(rot.Roll) or 0 },
        Scale3D = { X = scale or 1, Y = scale or 1, Z = scale or 1 },
    }
end

local function v03InFrontTransform(pawn, dist, zoff)
    local okLoc, loc = pcall(function() return pawn:K2_GetActorLocation() end)
    if not okLoc or type(loc) ~= 'table' then return nil, 'no pawn location' end
    local okFwd, fwd = pcall(function() return pawn:GetActorForwardVector() end)
    local fx, fy = 1, 0
    if okFwd and type(fwd) == 'table' then
        fx, fy = tonumber(fwd.X) or 1, tonumber(fwd.Y) or 0
    end
    local okRot, rot = pcall(function() return pawn:K2_GetActorRotation() end)
    local yaw = okRot and type(rot) == 'table' and tonumber(rot.Yaw) or 0
    local target = {
        X = (tonumber(loc.X) or 0) + fx * dist,
        Y = (tonumber(loc.Y) or 0) + fy * dist,
        Z = (tonumber(loc.Z) or 0) + (zoff or 0),
    }
    return v03TransformAt(target, { Pitch = 0, Yaw = yaw, Roll = 0 }, 1), target, yaw
end

local function v03Atan2(y, x)
    local ok, value = pcall(math.atan, y, x)
    if ok and type(value) == 'number' then return value end
    return math.atan2(y, x)
end

local function v03FindNearestTarget(pawn)
    local okLoc, ploc = pcall(function() return pawn:K2_GetActorLocation() end)
    if not okLoc or type(ploc) ~= 'table' then return nil end
    local px, py, pz = tonumber(ploc.X) or 0, tonumber(ploc.Y) or 0, tonumber(ploc.Z) or 0
    local best, bestDist, bestLoc
    local seen = {}
    for _, cls in ipairs({ 'BP_Enemy_C', 'BP_Enemy_TrainingTarget_C' }) do
        for _, actor in ipairs(FindAllOf(cls) or {}) do
            if U.valid(actor) then
                local full = U.text(actor:GetFullName())
                if not seen[full] then
                    seen[full] = true
                    local health = U.field(actor, 'health')
                    if type(health) ~= 'number' or health > 0 then
                        local okL, loc = pcall(function() return actor:K2_GetActorLocation() end)
                        if okL and type(loc) == 'table' then
                            local dx = (tonumber(loc.X) or 0) - px
                            local dy = (tonumber(loc.Y) or 0) - py
                            local dz = (tonumber(loc.Z) or 0) - pz
                            local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                            if not bestDist or dist < bestDist then
                                best, bestDist, bestLoc = actor, dist, loc
                            end
                        end
                    end
                end
            end
        end
    end
    return best, bestDist, bestLoc
end

local function v03AimTransform(pawn, target)
    local okLoc, ploc = pcall(function() return pawn:K2_GetActorLocation() end)
    if not okLoc or type(ploc) ~= 'table' then return nil end
    local okT, tloc = pcall(function() return target:K2_GetActorLocation() end)
    if not okT or type(tloc) ~= 'table' then return nil end
    local sx = tonumber(ploc.X) or 0
    local sy = tonumber(ploc.Y) or 0
    local sz = (tonumber(ploc.Z) or 0) + 55
    local tx = tonumber(tloc.X) or sx
    local ty = tonumber(tloc.Y) or sy
    local tz = (tonumber(tloc.Z) or sz) + 55
    local dx, dy, dz = tx - sx, ty - sy, tz - sz
    local horiz = math.sqrt(dx * dx + dy * dy)
    local yaw = v03Atan2(dy, dx) * 180 / math.pi
    local pitch = v03Atan2(dz, horiz) * 180 / math.pi
    return v03TransformAt({ X = sx, Y = sy, Z = sz }, { Pitch = pitch, Yaw = yaw, Roll = 0 }, 1),
        { X = sx, Y = sy, Z = sz }, pitch, yaw
end

local function atmoItemsCommand()
    local list = FindAllOf('UI_ItemCheat_Atmosphere_C') or {}
    local seen = {}
    local shown = 0
    S.log('DIAG atmoitems totalInstances=' .. #list)
    for _, w in ipairs(list) do
        if U.valid(w) then
            local full = U.text(w:GetFullName())
            if not full:find('Default__', 1, true) and not seen[full] then
                seen[full] = true
                shown = shown + 1
                local name = U.text(U.field(w, 'Name'))
                local label = ''
                local tb = U.field(w, 'TextBlock_Text')
                if U.valid(tb) then
                    local okText, textValue = pcall(function() return tb:GetText() end)
                    if okText then label = U.text(textValue) end
                end
                local atmo = U.field(w, 'atmo')
                local atmoType = type(atmo)
                local atmoDesc = describeValue(atmo)
                local extra = ''
                if atmo ~= nil then
                    local okClass, atmoClass = pcall(function() return atmo:GetClass():GetFullName() end)
                    if okClass and atmoClass then extra = extra .. ' atmoClass=' .. tostring(atmoClass) end
                    local okFull, atmoFull = pcall(function() return atmo:GetFullName() end)
                    if okFull and atmoFull then extra = extra .. ' atmoFull=' .. tostring(atmoFull) end
                    local okStr, atmoStr = pcall(function() return tostring(atmo) end)
                    if okStr and atmoStr then extra = extra .. ' atmoStr=' .. tostring(atmoStr) end
                    local okIndex, idx = pcall(function() return atmo:get() end)
                    if okIndex and idx ~= nil then extra = extra .. ' atmoUnwrapped=' .. describeValue(idx) end
                end
                S.log('DIAG atmoitem[' .. shown .. '] name="' .. name .. '" label="' .. label
                    .. '" atmoType=' .. atmoType .. ' atmo=' .. atmoDesc .. extra .. ' widget=' .. full)
            end
        end
    end
end

local function atmoClickCommand(label)
    local wanted = tostring(label or ''):lower()
    for _, w in ipairs(FindAllOf('UI_ItemCheat_Atmosphere_C') or {}) do
        if U.valid(w) and not U.text(w:GetFullName()):find('Default__', 1, true) then
            local name = U.text(U.field(w, 'Name'))
            if name:lower() == wanted then
                local fn = U.field(w, 'F_ClickButton')
                local clicked = U.field(w, 'Button_Tab')
                if not U.valid(clicked) then clicked = w end
                local ok, err = pcall(function()
                    if fn then fn(w, clicked) else w:F_ClickButton() end
                end)
                local ok2, err2 = false, 'not attempted'
                if not ok then
                    ok2, err2 = pcall(function()
                        if fn then fn(w, w) else w:F_ClickButton() end
                    end)
                end
                S.log('DIAG atmoclick name="' .. name .. '" widget=' .. U.text(w:GetFullName())
                    .. ' button=' .. U.text(clicked:GetFullName()) .. ' fn=' .. type(fn)
                    .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err)
                    .. ' retryOk=' .. tostring(ok2) .. ' retryErr=' .. tostring(err2))
                return
            end
        end
    end
    S.log('DIAG atmoclick name="' .. wanted .. '": no matching widget')
end

local function widgetListCommand(arg)
    local clsName, keywords = tostring(arg or ''):match('^([^:]+):(.*)$')
    if not clsName then clsName = arg end
    local list = FindAllOf(clsName) or {}
    local shown = 0
    for _, w in ipairs(list) do
        if U.valid(w) then
            local full = U.text(w:GetFullName())
            if not full:find('Default__', 1, true) and shown < 60 then
                shown = shown + 1
                local parts = {}
                local okClass, classObj = pcall(function() return w:GetClass() end)
                if okClass and U.valid(classObj) then
                    local props = classPropertyList(classObj, keywords)
                    for _, prop in ipairs(props) do
                        local val = probeValueText(w, prop.name)
                        if val ~= nil then
                            if #val > 180 then val = val:sub(1, 180) .. '...' end
                            parts[#parts + 1] = prop.name .. '=' .. val
                        end
                    end
                end
                S.log('DIAG widgetlist[' .. shown .. '] ' .. full .. ' :: ' .. table.concat(parts, ' | '))
            end
        end
    end
    S.log('DIAG widgetlist ' .. tostring(clsName) .. ' shown=' .. shown .. ' total=' .. #list)
end

local function spawnPropCommand(arg, mode)
    local spec, distText = tostring(arg or ''):match('^([^:]+):?(.*)$')
    local dist = tonumber(distText) or 120
    local class, classErr = v03ResolveClass(spec)
    if not U.valid(class) then
        S.log('DIAG spawnprop mode=' .. tostring(mode) .. ' class invalid: ' .. tostring(spec)
            .. ' err=' .. tostring(classErr))
        return
    end
    local pawn, controller = v03Pawn()
    if not U.valid(pawn) then S.log('DIAG spawnprop: no pawn'); return end
    local transform, target, yaw = v03InFrontTransform(pawn, dist, 20)
    if not transform then S.log('DIAG spawnprop: no transform'); return end
    local ok, result, extra = false, nil, ''
    if mode == 'world' then
        local okW, world = pcall(function() return pawn:GetWorld() end)
        if not okW or not U.valid(world) then S.log('DIAG spawnprop: no world'); return end
        local okS, actorOrErr, second = pcall(function() return world:SpawnActor(class, transform, {}) end)
        ok, result, extra = okS, actorOrErr, tostring(second)
    elseif mode == 'local' then
        local ps = v03PlayerState()
        if not U.valid(ps) then S.log('DIAG spawnprop: no player state'); return end
        local fn = U.field(ps, 'F_SpawnActorForLocalClient')
        if not fn then S.log('DIAG spawnprop: F_SpawnActorForLocalClient missing'); return end
        local okS, actorOrErr, second = pcall(fn, ps, class, transform)
        ok, result, extra = okS, actorOrErr, tostring(second)
    elseif mode == 'server' then
        local ps = v03PlayerState()
        if not U.valid(ps) then S.log('DIAG spawnprop: no player state'); return end
        local fn = U.field(ps, 'F_SpawnActor_Server')
        if not fn then S.log('DIAG spawnprop: F_SpawnActor_Server missing'); return end
        local okS, actorOrErr, second = pcall(fn, ps, class, transform, pawn, 0)
        ok, result, extra = okS, actorOrErr, tostring(second)
    end
    S.log('DIAG spawnprop mode=' .. tostring(mode) .. ' class=' .. U.text(class:GetFullName())
        .. ' target=(' .. string.format('%.1f,%.1f,%.1f', target.X, target.Y, target.Z) .. ') yaw='
        .. string.format('%.1f', yaw or 0) .. ' ok=' .. tostring(ok) .. ' result=' .. describeValue(result)
        .. ' extra=' .. tostring(extra))
    if U.valid(result) then
        S.__v03Spawned = S.__v03Spawned or {}
        S.__v03Spawned[#S.__v03Spawned + 1] = result
        local okM, moved = pcall(function()
            return result:K2_SetActorLocation(target, false, {}, true)
        end)
        local okL, loc = pcall(function() return result:K2_GetActorLocation() end)
        S.log('DIAG spawnprop spawned=' .. U.text(result:GetFullName())
            .. ' loc=' .. describeValue(loc) .. ' moved=' .. tostring(okM and moved))
    end
end

local function destroyPropsCommand()
    local list = S.__v03Spawned or {}
    local destroyed, failed = 0, 0
    for _, actor in ipairs(list) do
        if U.valid(actor) then
            local ok, err = pcall(function() actor:K2_DestroyActor() end)
            if ok then destroyed = destroyed + 1 else
                failed = failed + 1
                S.log('DIAG destroyprop failed ' .. U.text(actor:GetFullName()) .. ' err=' .. tostring(err))
            end
        end
    end
    S.__v03Spawned = {}
    S.log('DIAG destroyprops requested=' .. #list .. ' destroyed=' .. destroyed .. ' failed=' .. failed)
end

local function destroyClassCommand(substr)
    local needle = tostring(substr or ''):lower()
    local found, destroyed, skipped = 0, 0, 0
    for _, actor in ipairs(FindAllOf('Actor') or {}) do
        if U.valid(actor) then
            local full = U.text(actor:GetFullName())
            if full ~= '' and not full:find('Default__', 1, true)
                and full:lower():find(needle, 1, true) then
                found = found + 1
                local dynamic = full:find('PersistentLevel', 1, true) and full:match('_2147%d%d%d%d%d%d$')
                if dynamic then
                    local ok, err = pcall(function() actor:K2_DestroyActor() end)
                    if ok then
                        destroyed = destroyed + 1
                        S.log('DIAG destroyclass destroyed ' .. full)
                    else
                        S.log('DIAG destroyclass failed ' .. full .. ' err=' .. tostring(err))
                    end
                else
                    skipped = skipped + 1
                    if skipped <= 5 then S.log('DIAG destroyclass skipped non-dynamic ' .. full) end
                end
            end
        end
    end
    S.log('DIAG destroyclass substr=' .. tostring(substr) .. ' found=' .. found
        .. ' destroyed=' .. destroyed .. ' skipped=' .. skipped)
end

local function setStrCommand(arg)
    local targetSpec, rest = tostring(arg or ''):match('^([^:]+):(.+)$')
    local propToken, valueText
    if rest then propToken, valueText = rest:match('^([^=]+)=(.*)$') end
    if not targetSpec or not propToken then
        S.log('DIAG setstr usage: setstr:<Class[|path]>:<property>=<value>')
        return
    end
    local object, short, err = resolveTarget(targetSpec)
    if not U.valid(object) then
        S.log('DIAG setstr target not found: ' .. tostring(targetSpec) .. ' ' .. tostring(err or ''))
        return
    end
    local okClass, classObject = pcall(function() return object:GetClass() end)
    if not okClass or not U.valid(classObject) then S.log('DIAG setstr: no class'); return end
    local className = U.text(classObject:GetFullName())
    local owners
    if className:find('UserDefinedStruct', 1, true) or className:find('ScriptStruct', 1, true) then
        owners = { object }
    else
        owners = classChain(classObject)
    end
    local propName = resolvePropertyName(owners, propToken)
    if not propName then
        S.log('DIAG setstr property not found: ' .. tostring(propToken) .. ' on ' .. tostring(short))
        return
    end
    local before = probeValueText(object, propName)
    local ok, setErr = pcall(function() object[propName] = tostring(valueText) end)
    local after = probeValueText(object, propName)
    S.log('DIAG setstr ' .. tostring(short) .. '.' .. propName .. ' before=' .. tostring(before)
        .. ' -> "' .. tostring(valueText) .. '" setOk=' .. tostring(ok) .. ' err=' .. tostring(setErr)
        .. ' after=' .. tostring(after))
end

local function boneInfoCommand(arg)
    local filter = tostring(arg or 'head,neck,jaw'):lower()
    local filters = {}
    for item in filter:gmatch('[^,]+') do filters[#filters + 1] = item:match('^%s*(.-)%s*$') end
    local entries = {}
    local pawn = v03Pawn()
    if U.valid(pawn) then entries[#entries + 1] = { label = 'player', actor = pawn } end
    local seen = {}
    for _, cls in ipairs({ 'BP_Enemy_C', 'BP_Enemy_TrainingTarget_C' }) do
        for _, enemy in ipairs(FindAllOf(cls) or {}) do
            if U.valid(enemy) then
                local full = U.text(enemy:GetFullName())
                if not seen[full] and U.field(enemy, 'Mesh') then
                    seen[full] = true
                    entries[#entries + 1] = { label = 'enemy', actor = enemy }
                end
            end
        end
    end
    local methodNames = { 'SetBoneScaleByName', 'SetBoneTransformByName', 'SetBoneLocationByName',
        'SetBoneRotationByName', 'ResetBoneTransformByName', 'GetBoneTransform', 'GetBoneTransformByName',
        'GetBoneScaleByName', 'SetRelativeScale3D', 'GetBoneName', 'GetNumBones' }
    for _, entry in ipairs(entries) do
        local mesh = U.field(entry.actor, 'Mesh')
        if U.valid(mesh) then
            local avail = {}
            for _, methodName in ipairs(methodNames) do
                local value = U.field(mesh, methodName)
                if value ~= nil then avail[#avail + 1] = methodName .. ':' .. type(value) end
            end
            S.log('DIAG boneinfo ' .. entry.label .. ' actor=' .. U.text(entry.actor:GetFullName())
                .. ' meshClass=' .. U.text(mesh:GetClass():GetFullName())
                .. ' methods{' .. table.concat(avail, ',') .. '}')
            local nBones = 0
            pcall(function() nBones = mesh:GetNumBones() end)
            S.log('DIAG boneinfo ' .. entry.label .. ' bones=' .. tostring(nBones))
            local found = {}
            for i = 0, math.min((tonumber(nBones) or 0) - 1, 399) do
                local okName, boneName = pcall(function() return mesh:GetBoneName(i) end)
                if okName then
                    local name = U.text(boneName)
                    local lower = name:lower()
                    local match = false
                    for _, token in ipairs(filters) do
                        if token ~= '' and lower:find(token, 1, true) then match = true; break end
                    end
                    if match then found[#found + 1] = tostring(i) .. ':' .. name end
                end
            end
            S.log('DIAG boneinfo ' .. entry.label .. ' matched[' .. filter .. ']='
                .. table.concat(found, ' | '))
            for _, bone in ipairs({ 'Head', 'DEF_Head' }) do
                local okT, tval = pcall(function() return mesh:GetBoneTransform(FName(bone), 0) end)
                S.log('DIAG boneinfo ' .. entry.label .. ' GetBoneTransform(' .. bone .. ') ok='
                    .. tostring(okT) .. ' value=' .. describeValue(tval))
            end
        end
    end
end

local function headScaleCommand(scaleText)
    local scale = tonumber(scaleText)
    if not scale then S.log('DIAG headscale invalid scale=' .. tostring(scaleText)); return end
    local seen = {}
    local count = 0
    for _, cls in ipairs({ 'BP_Enemy_C', 'BP_Enemy_TrainingTarget_C' }) do
        for _, actor in ipairs(FindAllOf(cls) or {}) do
            if U.valid(actor) then
                local full = U.text(actor:GetFullName())
                if not seen[full] then
                    seen[full] = true
                    local mesh = U.field(actor, 'Mesh')
                    if U.valid(mesh) then
                        count = count + 1
                        local fn = U.field(mesh, 'SetBoneScaleByName')
                        if fn then
                            local ok, err = pcall(fn, mesh, FName('Head'), scale, true)
                            S.log('DIAG headscale ' .. full .. ' SetBoneScaleByName(Head,' .. tostring(scale)
                                .. ') ok=' .. tostring(ok) .. ' err=' .. tostring(err))
                            if not ok then
                                local ok2, err2 = pcall(fn, mesh, FName('DEF_Head'), scale, true)
                                S.log('DIAG headscale ' .. full .. ' SetBoneScaleByName(DEF_Head,' .. tostring(scale)
                                    .. ') ok=' .. tostring(ok2) .. ' err=' .. tostring(err2))
                            end
                        else
                            S.log('DIAG headscale ' .. full .. ' SetBoneScaleByName missing on '
                                .. U.text(mesh:GetClass():GetFullName()))
                        end
                    end
                end
            end
        end
    end
    S.log('DIAG headscale scale=' .. tostring(scale) .. ' actors=' .. count)
end

local function critBonesCommand(arg)
    local on = tostring(arg or ''):lower() ~= 'off'
    S.__v03CritSaved = S.__v03CritSaved or {}
    local seen, count, bonesAdded = {}, 0, 0
    for _, cls in ipairs({ 'BP_Enemy_C', 'BP_Enemy_TrainingTarget_C' }) do
        for _, actor in ipairs(FindAllOf(cls) or {}) do
            if U.valid(actor) then
                local full = U.text(actor:GetFullName())
                if not seen[full] then
                    seen[full] = true
                    count = count + 1
                    local arr = U.field(actor, 'hitCriticalBonesHitmarker')
                    if on then
                        if not S.__v03CritSaved[full] then
                            local original = {}
                            if arr then U.each(arr, function(value) original[#original + 1] = value end) end
                            S.__v03CritSaved[full] = original
                        end
                        local allBones = {}
                        local mesh = U.field(actor, 'Mesh')
                        local nBones = 0
                        if U.valid(mesh) then pcall(function() nBones = mesh:GetNumBones() end) end
                        for i = 0, (tonumber(nBones) or 0) - 1 do
                            local okName, boneName = pcall(function() return mesh:GetBoneName(i) end)
                            if okName and boneName ~= nil then allBones[#allBones + 1] = boneName end
                        end
                        local ok, err = pcall(function() actor.hitCriticalBonesHitmarker = allBones end)
                        local after = U.field(actor, 'hitCriticalBonesHitmarker')
                        local afterCount = 0
                        if after then U.each(after, function() afterCount = afterCount + 1 end) end
                        bonesAdded = bonesAdded + afterCount
                        S.log('DIAG critbones on ' .. full .. ' bones=' .. #allBones .. ' ok=' .. tostring(ok)
                            .. ' err=' .. tostring(err) .. ' afterCount=' .. afterCount)
                    else
                        local original = S.__v03CritSaved[full]
                        if original then
                            local ok, err = pcall(function() actor.hitCriticalBonesHitmarker = original end)
                            S.log('DIAG critbones off ' .. full .. ' restore=' .. #original
                                .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err))
                        end
                    end
                end
            end
        end
    end
    S.log('DIAG critbones ' .. (on and 'on' or 'off') .. ' actors=' .. count .. ' bonesAdded=' .. bonesAdded)
end

local function v03DelayedTargetLog(actor, kind)
    LoopInGameThreadWithDelay(1200, function()
        if U.valid(actor) then
            local parts = {}
            for _, key in ipairs({ 'health', 'shield', 'estimatedDealtDamages', 'appliedDamages',
                'cumulatedDamagesOnSingleFrame', 'damageBoost' }) do
                local value = U.field(actor, key)
                if value ~= nil then parts[#parts + 1] = key .. '=' .. describeValue(value) end
            end
            S.log('DIAG shot_after ' .. tostring(kind) .. ' target=' .. U.text(actor:GetFullName())
                .. ' ' .. table.concat(parts, ' | '))
        else
            S.log('DIAG shot_after ' .. tostring(kind) .. ' target invalid')
        end
    end)
end

local function v03ArrowLiveLog(tag)
    local live = FindAllOf('BP_ArrowProjectile_C') or {}
    local shown = 0
    for _, obj in ipairs(live) do
        if U.valid(obj) and not U.text(obj:GetFullName()):find('Default__', 1, true) then
            shown = shown + 1
            local parts = {}
            for _, key in ipairs({ 'isCritical', 'arrowType', 'explodesAtEnd', 'drawAlpha',
                'hasHitBpEnemy', 'startLoc' }) do
                local value = U.field(obj, key)
                if value ~= nil then parts[#parts + 1] = key .. '=' .. describeValue(value) end
            end
            local okLoc, loc = pcall(function() return obj:K2_GetActorLocation() end)
            local okLife, life = pcall(function() return obj:GetLifeSpan() end)
            S.log('DIAG arrow_live[' .. tag .. '] ' .. U.text(obj:GetFullName())
                .. ' loc=' .. describeValue(okLoc and loc or nil)
                .. ' life=' .. tostring(okLife and life or nil)
                .. ' ' .. table.concat(parts, ' | '))
        end
    end
    S.log('DIAG arrow_live_count[' .. tag .. ']=' .. shown)
end

local function spawnShotCommand(kind, arg)
    local pawn, controller = v03Pawn()
    local ps = v03PlayerState()
    if not U.valid(pawn) or not U.valid(ps) then
        S.log('DIAG spawnshot ' .. tostring(kind) .. ': player/state unavailable')
        return
    end
    local target, dist = v03FindNearestTarget(pawn)
    if not U.valid(target) then
        S.log('DIAG spawnshot ' .. tostring(kind) .. ': no enemy target found')
        return
    end
    local transform, start, pitch, yaw = v03AimTransform(pawn, target)
    if not transform then S.log('DIAG spawnshot: no aim transform'); return end
    S.log('DIAG spawnshot ' .. tostring(kind) .. ' target=' .. U.text(target:GetFullName())
        .. ' dist=' .. string.format('%.1f', dist or 0)
        .. ' start=(' .. string.format('%.1f,%.1f,%.1f', start.X, start.Y, start.Z) .. ')'
        .. ' pitch=' .. string.format('%.1f', pitch or 0) .. ' yaw=' .. string.format('%.1f', yaw or 0)
        .. ' arg=' .. tostring(arg))
    if kind == 'bullet' then
        local class, classErr = v03ResolveClass('/Game/Items/Assets/BP_PlayerBullet.BP_PlayerBullet_C')
        if not U.valid(class) then S.log('DIAG spawnshot bullet class invalid: ' .. tostring(classErr)); return end
        local fn = U.field(ps, 'F_SpawnPlayerBullet_Server')
        if not fn then S.log('DIAG spawnshot bullet fn missing'); return end
        local bonus = tonumber(arg) or 1.0
        local ricochets = 0
        local ok, bullet, second = pcall(fn, ps, class, transform, pawn, false, ricochets, nil, false, bonus, false, FName('itemWinchester'))
        S.log('DIAG spawnshot bullet spawn ok=' .. tostring(ok) .. ' returned=' .. describeValue(bullet)
            .. ' second=' .. describeValue(second))
        if U.valid(bullet) then
            S.__v03LastBullet = bullet
            local okT, trail = pcall(function() return U.field(bullet, 'SM_BulletTrail') end)
            S.log('DIAG spawnshot bullet trail=' .. describeValue(trail))
            LoopInGameThreadWithDelay(400, function()
                if U.valid(bullet) then
                    local parts = {}
                    for _, key in ipairs({ 'Damages', 'Applied Damages', 'damageBonusPercent',
                        'ricochetsLeft', 'isRicocheting', 'associatedItemName' }) do
                        local value = U.field(bullet, key)
                        if value ~= nil then parts[#parts + 1] = key .. '=' .. describeValue(value) end
                    end
                    local okHidden, hidden = pcall(function() return bullet:IsHidden() end)
                    S.log('DIAG bullet_live[0] ' .. U.text(bullet:GetFullName())
                        .. ' hidden=' .. tostring(okHidden and hidden or nil) .. ' '
                        .. table.concat(parts, ' | '))
                else
                    S.log('DIAG bullet_live[0] invalid (expired)')
                end
            end)
        end
    else
        local class, classErr = v03ResolveClass('/Game/Items/Assets/BP_ArrowProjectile.BP_ArrowProjectile_C')
        if not U.valid(class) then S.log('DIAG spawnshot arrow class invalid: ' .. tostring(classErr)); return end
        local fn = U.field(ps, 'F_SpawnPlayerArrow_Server')
        if not fn then S.log('DIAG spawnshot arrow fn missing'); return end
        local front, frontTarget = v03InFrontTransform(pawn, 120, 40)
        local arrowTransform = front or transform
        local ok, arrow, second = pcall(fn, ps, class, arrowTransform, pawn, 8, false, 1.0)
        S.log('DIAG spawnshot arrow spawn ok=' .. tostring(ok) .. ' returned=' .. describeValue(arrow)
            .. ' second=' .. describeValue(second))
        if tostring(arg):lower() == 'crit' then
            for _, liveArrow in ipairs(FindAllOf('BP_ArrowProjectile_C') or {}) do
                if U.valid(liveArrow) and not U.text(liveArrow:GetFullName()):find('Default__', 1, true) then
                    local okC, errC = pcall(function() liveArrow.isCritical = true end)
                    S.log('DIAG spawnshot arrow set isCritical ' .. U.text(liveArrow:GetFullName())
                        .. ' ok=' .. tostring(okC) .. ' err=' .. tostring(errC)
                        .. ' after=' .. tostring(U.field(liveArrow, 'isCritical')))
                end
            end
        end
        v03ArrowLiveLog('immediate')
        LoopInGameThreadWithDelay(250, function() v03ArrowLiveLog('t250') end)
        LoopInGameThreadWithDelay(1000, function() v03ArrowLiveLog('t1000') end)
        return
    end
    v03DelayedTargetLog(target, kind)
end

--##############################################################################
-- v0.4 live probe helpers (local-only DevTest; not shipped)
--##############################################################################

local function v04Point(v)
    if type(v) ~= 'table' then
        if v == nil then return nil end
        local okGet, t = pcall(function() return v:get() end)
        if okGet and type(t) == 'table' then v = t else return nil end
    end
    local x, y, z = tonumber(v.X), tonumber(v.Y), tonumber(v.Z)
    if x and y and z then return x, y, z end
    for _, value in pairs(v) do
        if type(value) == 'table' then
            x, y, z = tonumber(value.X), tonumber(value.Y), tonumber(value.Z)
            if x and y and z then return x, y, z end
        end
    end
    return nil
end

local function v04Rot(r)
    if type(r) ~= 'table' then return nil end
    local pitch, yaw, roll = tonumber(r.Pitch), tonumber(r.Yaw), tonumber(r.Roll)
    if pitch and yaw and roll then return pitch, yaw, roll end
    return nil
end

local function v04Forward(pitchDeg, yawDeg)
    local p, y = math.rad(pitchDeg), math.rad(yawDeg)
    local cp = math.cos(p)
    return cp * math.cos(y), cp * math.sin(y), math.sin(p)
end

local function v04Once(delayMs, fn)
    local handle
    local done = false
    handle = LoopInGameThreadWithDelay(delayMs, function()
        if done then return end
        done = true
        if handle then pcall(CancelDelayedAction, handle) end
        local ok, err = pcall(fn)
        if not ok then S.log('DIAG v04once error=' .. tostring(err)) end
    end)
end

local function v04LocText(actor)
    if not U.valid(actor) then return 'invalid' end
    local ok, loc = pcall(function() return actor:K2_GetActorLocation() end)
    if not ok then return 'err' end
    local x, y, z = v04Point(loc)
    if x then return string.format('(%.1f,%.1f,%.1f)', x, y, z) end
    return '?'
end

local function v04RotText(actor)
    if not U.valid(actor) then return 'invalid' end
    local ok, rot = pcall(function() return actor:K2_GetActorRotation() end)
    if not ok then return 'err' end
    local p, y, r = v04Rot(rot)
    if p then return string.format('(p=%.1f,y=%.1f,r=%.1f)', p, y, r) end
    return '?'
end

local function v04View(tag)
    local pawn, controller = v03Pawn()
    local ps = v03PlayerState()
    local parts = {}
    if not U.valid(pawn) then
        S.log('DIAG v04view[' .. tag .. ']: no pawn')
        return
    end
    parts[#parts + 1] = 'pawn=' .. U.text(pawn:GetFullName())
    parts[#parts + 1] = 'class=' .. U.text(pawn:GetClass():GetFullName())
    parts[#parts + 1] = 'pawnLoc=' .. v04LocText(pawn)
    parts[#parts + 1] = 'pawnRot=' .. v04RotText(pawn)
    local okF, fwd = pcall(function() return pawn:GetActorForwardVector() end)
    if okF then
        local fx, fy, fz = v04Point(fwd)
        if fx then parts[#parts + 1] = string.format('pawnFwd=(%.2f,%.2f,%.2f)', fx, fy, fz) end
    end
    local pcm = controller and U.field(controller, 'PlayerCameraManager')
    if U.valid(pcm) then
        local okCL, cl = pcall(function() return pcm:GetCameraLocation() end)
        if okCL then
            local x, y, z = v04Point(cl)
            if x then parts[#parts + 1] = string.format('camLoc=(%.1f,%.1f,%.1f)', x, y, z) end
        end
        local okCR, cr = pcall(function() return pcm:GetCameraRotation() end)
        if okCR then
            local p, y, r = v04Rot(cr)
            if p then parts[#parts + 1] = string.format('camRot=(p=%.1f,y=%.1f,r=%.1f)', p, y, r) end
        end
        local okFov, fov = pcall(function() return pcm:GetFOVAngle() end)
        if okFov then parts[#parts + 1] = 'fov=' .. tostring(fov) end
        local viewTarget = U.field(pcm, 'ViewTarget')
        local target = viewTarget and U.field(viewTarget, 'Target')
        parts[#parts + 1] = 'viewTarget=' .. (U.valid(target) and U.text(target:GetFullName()) or 'nil')
    end
    if U.valid(controller) then
        local okCR, ctrlRot = pcall(function() return controller:GetControlRotation() end)
        if okCR then
            local p, y, r = v04Rot(ctrlRot)
            if p then parts[#parts + 1] = string.format('ctrlRot=(p=%.1f,y=%.1f,r=%.1f)', p, y, r) end
        end
        local locTable, rotTable = {}, {}
        local okVP, retA, retB = pcall(function() return controller:GetPlayerViewPoint(locTable, rotTable) end)
        local vx, vy, vz = v04Point(locTable)
        if not vx then vx, vy, vz = v04Point(retA) end
        if vx then parts[#parts + 1] = string.format('vpLoc=(%.1f,%.1f,%.1f)', vx, vy, vz) end
        local vp, vyaw, vr = v04Rot(rotTable)
        if not vp then vp, vyaw, vr = v04Rot(retB) end
        if vp then parts[#parts + 1] = string.format('vpRot=(p=%.1f,y=%.1f,r=%.1f)', vp, vyaw, vr) end
        parts[#parts + 1] = 'vpOk=' .. tostring(okVP)
    end
    if U.valid(ps) then
        local pre = U.field(ps, 'preFreecamPlayerPawn')
        parts[#parts + 1] = 'preFreecam=' .. (U.valid(pre) and (U.text(pre:GetFullName()) .. ' ' .. v04LocText(pre)) or 'nil')
        local fc = U.field(ps, 'freecamPawn')
        parts[#parts + 1] = 'freecamPawn=' .. (U.valid(fc) and (U.text(fc:GetFullName()) .. ' ' .. v04LocText(fc)) or 'nil')
    end
    S.log('DIAG v04view[' .. tag .. '] ' .. table.concat(parts, ' '))
end

local function v04Kismet()
    local ok, cdo = pcall(StaticFindObject, '/Script/Engine.Default__KismetSystemLibrary')
    if ok and U.valid(cdo) then return cdo end
    local ok2, cls = pcall(StaticFindObject, '/Script/Engine.KismetSystemLibrary')
    if ok2 and U.valid(cls) then
        local okc, cdo2 = pcall(function() return cls:GetCDO() end)
        if okc and U.valid(cdo2) then return cdo2 end
    end
    local ok3, helpers = pcall(require, 'UEHelpers')
    if ok3 and type(helpers) == 'table' and helpers.GetKismetSystemLibrary then
        local ok4, lib = pcall(helpers.GetKismetSystemLibrary)
        if ok4 and U.valid(lib) then return lib end
    end
end

local function v04HitActor(hit)
    if type(hit) ~= 'table' then return nil end
    local candidates = {}
    local handle = hit.HitObjectHandle
    if type(handle) == 'table' then
        candidates[#candidates + 1] = handle.ReferenceObject
        candidates[#candidates + 1] = handle.Actor
    elseif handle ~= nil then
        candidates[#candidates + 1] = handle
    end
    candidates[#candidates + 1] = hit.Actor
    for _, candidate in ipairs(candidates) do
        if candidate ~= nil then
            local found = candidate
            if not U.valid(found) then
                local ok, obj = pcall(function() return candidate:Get() end)
                if ok and U.valid(obj) then found = obj end
            end
            if U.valid(found) then
                local okOwner, owner = pcall(function() return found:GetOwner() end)
                if okOwner and U.valid(owner) then return owner end
                return found
            end
        end
    end
end

local function v04TraceForward(dist, pitchOffset)
    local pawn, controller = v03Pawn()
    if not U.valid(pawn) then return nil, 'no pawn' end
    local pcm = controller and U.field(controller, 'PlayerCameraManager')
    local sx, sy, sz, pitch, yaw
    if U.valid(pcm) then
        local okL, loc = pcall(function() return pcm:GetCameraLocation() end)
        if okL then sx, sy, sz = v04Point(loc) end
        local okR, rot = pcall(function() return pcm:GetCameraRotation() end)
        if okR then
            local p, y = v04Rot(rot)
            if p then pitch, yaw = p, y end
        end
    end
    if not sx then
        local okP, pl = pcall(function() return pawn:K2_GetActorLocation() end)
        if okP then sx, sy, sz = v04Point(pl) end
    end
    if not sx then return nil, 'no camera location' end
    pitch = (pitch or 0) + (pitchOffset or 0)
    yaw = yaw or 0
    local fx, fy, fz = v04Forward(pitch, yaw)
    local ex, ey, ez = sx + fx * dist, sy + fy * dist, sz + fz * dist
    S.log(string.format('DIAG v04traceforward cam=(%.1f,%.1f,%.1f) rot=(p=%.1f,y=%.1f) end=(%.1f,%.1f,%.1f) dist=%.1f',
        sx, sy, sz, pitch, yaw, ex, ey, ez, dist))
    local lib = v04Kismet()
    if not U.valid(lib) then return nil, 'no KismetSystemLibrary' end
    local start = { X = sx, Y = sy, Z = sz }
    local finish = { X = ex, Y = ey, Z = ez }
    local color = { R = 0.0, G = 0.0, B = 0.0, A = 0.0 }
    for _, method in ipairs({ 'single0', 'single1', 'channel3', 'channel0' }) do
        local hit = {}
        local ok, ret = pcall(function()
            if method == 'single0' then
                return lib:LineTraceSingle(pawn, start, finish, 0, false, {}, 0, hit, true, color, color, 0.0)
            elseif method == 'single1' then
                return lib:LineTraceSingle(pawn, start, finish, 1, false, {}, 0, hit, true, color, color, 0.0)
            elseif method == 'channel3' then
                return lib:LineTraceSingleByChannel(pawn, start, finish, 3, false, {}, 0, hit, true, color, color, 0.0)
            elseif method == 'channel0' then
                return lib:LineTraceSingleByChannel(pawn, start, finish, 0, false, {}, 0, hit, true, color, color, 0.0)
            end
        end)
        local hx, hy, hz
        local hp = hit.Location
        if hp == nil then hp = hit.ImpactPoint end
        hx, hy, hz = v04Point(hp)
        local actor = v04HitActor(hit)
        S.log(string.format('DIAG v04trace method=%s ok=%s ret=%s blocking=%s hit=(%s) hitActor=%s',
            method, tostring(ok), tostring(ret), tostring(hit.bBlockingHit),
            hx and string.format('%.1f,%.1f,%.1f', hx, hy, hz) or 'nil',
            U.valid(actor) and U.text(actor:GetFullName()) or 'nil'))
        if not ok then S.log('DIAG v04trace err=' .. tostring(ret)) end
        if ok and ret == true and hx then
            return { x = hx, y = hy, z = hz, actor = actor, method = method, yaw = yaw, pitch = pitch }
        end
    end
    return nil, 'no trace hit'
end

local function v04TeleportTarget(pawn, controller, ps)
    if U.valid(pawn) and U.text(pawn:GetFullName()):find('BP_Freecam_C', 1, true) then
        local pre = ps and U.field(ps, 'preFreecamPlayerPawn')
        if pre ~= nil and not U.valid(pre) then
            local ok, obj = pcall(function() return pre:get() end)
            if ok and U.valid(obj) then pre = obj end
        end
        if U.valid(pre) then return pre end
        for _, cls in ipairs({ 'BP_Player_Lobby_C', 'BP_Player_C' }) do
            for _, actor in ipairs(FindAllOf(cls) or {}) do
                if U.valid(actor) and not U.text(actor:GetFullName()):find('BP_Freecam_C', 1, true) then
                    return actor
                end
            end
        end
    end
    return pawn
end

local function v04Teleport(kind, x, y, z, yaw)
    local pawn, controller = v03Pawn()
    local ps = v03PlayerState()
    local target = v04TeleportTarget(pawn, controller, ps)
    local loc = { X = x, Y = y, Z = z }
    local rot = { Pitch = 0, Yaw = yaw or 0, Roll = 0 }
    local ok, ret = false, 'not attempted'
    if kind == 'own' then
        local fn = ps and U.field(ps, 'F_TeleportPlayer_OwningClient')
        if fn then ok, ret = pcall(fn, ps, loc) else ret = 'fn missing' end
    elseif kind == 'srv' then
        local fn = ps and U.field(ps, 'F_SetActorLocRot_Server')
        if fn and U.valid(target) then ok, ret = pcall(fn, ps, target, loc, rot) else ret = 'fn/target missing' end
    elseif kind == 'k2' then
        if U.valid(target) then
            ok, ret = pcall(function() return target:K2_SetActorLocation(loc, false, {}, true) end)
        else
            ret = 'target invalid'
        end
    elseif kind == 'settp' then
        if U.valid(target) then
            ok, ret = pcall(function() return target:K2_TeleportTo(loc, rot) end)
        else
            ret = 'target invalid'
        end
    elseif kind == 'setloc' then
        if U.valid(target) then
            ok, ret = pcall(function() return target:SetActorLocation(loc, false, true) end)
        else
            ret = 'target invalid'
        end
    else
        ret = 'unknown kind ' .. tostring(kind)
    end
    return ok, ret, target, pawn
end

local function v04TpLog(tag, pawn, ps)
    local pre = ps and U.field(ps, 'preFreecamPlayerPawn')
    local fc = ps and U.field(ps, 'freecamPawn')
    S.log(string.format('DIAG v04tp[%s] pawn=%s loc=%s rot=%s preFreecam=%s freecam=%s',
        tag, U.valid(pawn) and U.text(pawn:GetFullName()) or 'invalid',
        v04LocText(pawn), v04RotText(pawn),
        U.valid(pre) and (U.text(pre:GetFullName()) .. ' ' .. v04LocText(pre)) or 'nil',
        U.valid(fc) and (U.text(fc:GetFullName()) .. ' ' .. v04LocText(fc)) or 'nil'))
end

local function v04TpCommand(arg)
    local kind, rest = arg:match('^([%w_]+):(.+)$')
    if not kind then S.log('DIAG v04tp usage: v04tp:<own|srv|k2|settp|setloc>:<x>:<y>:<z>[:yaw]'); return end
    local x, y, z, yaw = rest:match('^(-?[%d%.]+):(-?[%d%.]+):(-?[%d%.]+):?(-?[%d%.]*)$')
    x, y, z, yaw = tonumber(x), tonumber(y), tonumber(z), tonumber(yaw)
    if not x or not y or not z then S.log('DIAG v04tp bad coords: ' .. rest); return end
    local pawn, controller = v03Pawn()
    local ps = v03PlayerState()
    v04TpLog('before', pawn, ps)
    local ok, ret, target = v04Teleport(kind, x, y, z, yaw or 0)
    S.log(string.format('DIAG v04tp call kind=%s target=%s dest=(%.1f,%.1f,%.1f) yaw=%.1f ok=%s ret=%s',
        kind, U.valid(target) and U.text(target:GetFullName()) or 'nil', x, y, z, yaw or 0,
        tostring(ok), describeValue(ret)))
    local pawn2, ps2 = v03Pawn(), v03PlayerState()
    v04TpLog('immediate', pawn2, ps2)
    v04Once(700, function()
        local pawn3, ps3 = v03Pawn(), v03PlayerState()
        v04TpLog('t700', pawn3, ps3)
    end)
end

local function v04LookTpCommand(arg)
    local kind, rest = tostring(arg or ''):match('^([%w_]+):?(.*)$')
    kind = kind or 'own'
    local distText, zoffText = rest:match('^([%d%.]*):?(-?[%d%.]*)$')
    local dist = tonumber(distText) or 4000
    local zoff = tonumber(zoffText) or 0
    local pawn, controller = v03Pawn()
    local ps = v03PlayerState()
    v04TpLog('before', pawn, ps)
    local hit, err = v04TraceForward(dist, 0)
    if not hit then S.log('DIAG v04looktp trace failed: ' .. tostring(err)); return end
    local destZ = hit.z + zoff
    S.log(string.format('DIAG v04looktp hit=(%.1f,%.1f,%.1f) method=%s actor=%s destZ=%.1f zoff=%.1f',
        hit.x, hit.y, hit.z, hit.method, U.valid(hit.actor) and U.text(hit.actor:GetFullName()) or 'nil', destZ, zoff))
    local ok, ret, target = v04Teleport(kind, hit.x, hit.y, destZ, hit.yaw)
    S.log(string.format('DIAG v04looktp call kind=%s target=%s ok=%s ret=%s',
        kind, U.valid(target) and U.text(target:GetFullName()) or 'nil', tostring(ok), describeValue(ret)))
    local pawn2, ps2 = v03Pawn(), v03PlayerState()
    v04TpLog('immediate', pawn2, ps2)
    v04Once(700, function()
        local pawn3, ps3 = v03Pawn(), v03PlayerState()
        v04TpLog('t700', pawn3, ps3)
    end)
end

local function v04MoveState(tag)
    local pawn, controller = v03Pawn()
    local ps = v03PlayerState()
    if not U.valid(pawn) then S.log('DIAG v04move[' .. tag .. ']: no pawn'); return end
    local parts = {}
    parts[#parts + 1] = 'pawn=' .. U.text(pawn:GetFullName())
    parts[#parts + 1] = 'loc=' .. v04LocText(pawn)
    local movement = U.field(pawn, 'CharacterMovement')
    if U.valid(movement) then
        parts[#parts + 1] = 'movClass=' .. U.text(movement:GetClass():GetFullName())
        parts[#parts + 1] = 'MovementMode=' .. tostring(U.field(movement, 'MovementMode'))
        parts[#parts + 1] = 'CustomMovementMode=' .. tostring(U.field(movement, 'CustomMovementMode'))
        parts[#parts + 1] = 'bCheatFlying=' .. tostring(U.field(movement, 'bCheatFlying'))
        parts[#parts + 1] = 'MaxFlySpeed=' .. tostring(U.field(movement, 'MaxFlySpeed'))
        parts[#parts + 1] = 'MaxWalkSpeed=' .. tostring(U.field(movement, 'MaxWalkSpeed'))
        parts[#parts + 1] = 'BrakingDecelerationFlying=' .. tostring(U.field(movement, 'BrakingDecelerationFlying'))
        parts[#parts + 1] = 'GravityScale=' .. tostring(U.field(movement, 'GravityScale'))
        local vx, vy, vz = v04Point(U.field(movement, 'Velocity'))
        if vx then parts[#parts + 1] = string.format('Velocity=(%.1f,%.1f,%.1f)', vx, vy, vz) end
        for _, name in ipairs({ 'IsFlying', 'IsFalling', 'IsMovingOnGround', 'IsWalking', 'GetMaxSpeed', 'GetGravityZ' }) do
            local fn = U.field(movement, name)
            if fn then
                local ok, value = pcall(fn, movement)
                parts[#parts + 1] = name .. '=' .. tostring(ok and value or 'err')
            end
        end
    else
        parts[#parts + 1] = 'movement=invalid'
    end
    local capsule = U.field(pawn, 'CapsuleComponent')
    if not U.valid(capsule) then
        local okC, c = pcall(function() return pawn:GetCapsuleComponent() end)
        if okC and U.valid(c) then capsule = c end
    end
    if U.valid(capsule) then
        local okE, enabled = pcall(function() return capsule:GetCollisionEnabled() end)
        local okP, profile = pcall(function() return capsule:GetCollisionProfileName() end)
        parts[#parts + 1] = 'capsule=' .. U.text(capsule:GetFullName())
        parts[#parts + 1] = 'capsuleCollisionEnabled=' .. tostring(okE and enabled or 'err')
        parts[#parts + 1] = 'capsuleProfile=' .. tostring(okP and U.text(profile) or 'err')
    else
        parts[#parts + 1] = 'capsule=nil'
    end
    local okA, actorCol = pcall(function() return pawn:GetActorEnableCollision() end)
    parts[#parts + 1] = 'ActorEnableCollision=' .. tostring(okA and actorCol or 'err')
    if U.valid(ps) then
        local pre = U.field(ps, 'preFreecamPlayerPawn')
        parts[#parts + 1] = 'preFreecam=' .. (U.valid(pre) and U.text(pre:GetFullName()) or 'nil')
    end
    S.log('DIAG v04move[' .. tag .. '] ' .. table.concat(parts, ' '))
end

local function v04SetMoveCommand(modeText)
    local mode = tonumber(modeText)
    if not mode then S.log('DIAG v04setmove usage: v04setmove:<mode>'); return end
    local pawn = v03Pawn()
    if not U.valid(pawn) then S.log('DIAG v04setmove: no pawn'); return end
    local movement = U.field(pawn, 'CharacterMovement')
    if not U.valid(movement) then S.log('DIAG v04setmove: no CharacterMovement'); return end
    v04MoveState('before')
    local fn = U.field(movement, 'SetMovementMode')
    local ok, err
    if fn then
        ok, err = pcall(fn, movement, mode, 0)
        if not ok then
            local ok2, err2 = pcall(fn, movement, mode)
            S.log('DIAG v04setmove SetMovementMode(3 args) err=' .. tostring(err)
                .. ' retry2={ok=' .. tostring(ok2) .. ',err=' .. tostring(err2) .. '}')
            ok, err = ok2, err2
        end
    else
        ok, err = false, 'SetMovementMode fn missing'
    end
    S.log('DIAG v04setmove call SetMovementMode(' .. tostring(mode) .. ') ok=' .. tostring(ok) .. ' err=' .. tostring(err))
    if not ok then
        local okP, errP = pcall(function() movement.MovementMode = mode end)
        S.log('DIAG v04setmove direct property write ok=' .. tostring(okP) .. ' err=' .. tostring(errP))
    end
    v04MoveState('immediate')
    v04Once(500, function() v04MoveState('t500') end)
    v04Once(2000, function() v04MoveState('t2000') end)
end

local function v04CollideCommand(arg)
    local want = tostring(arg or ''):lower()
    local on = want == 'on'
    local pawn = v03Pawn()
    if not U.valid(pawn) then S.log('DIAG v04collide: no pawn'); return end
    local capsule = U.field(pawn, 'CapsuleComponent')
    if not U.valid(capsule) then
        local okC, c = pcall(function() return pawn:GetCapsuleComponent() end)
        if okC and U.valid(c) then capsule = c end
    end
    v04MoveState('before')
    if not on then
        S.__v04Collision = S.__v04Collision or {}
        local saved = S.__v04Collision
        if saved.pawn == nil then
            local okA, actorCol = pcall(function() return pawn:GetActorEnableCollision() end)
            saved.pawn = pawn
            saved.actorEnable = okA and actorCol or true
            if U.valid(capsule) then
                local okE, enabled = pcall(function() return capsule:GetCollisionEnabled() end)
                local okP, profile = pcall(function() return capsule:GetCollisionProfileName() end)
                saved.capsule = capsule
                saved.capsuleEnabled = okE and enabled or 2
                saved.capsuleProfile = okP and U.text(profile) or 'Pawn'
            end
        end
        local okA, errA = pcall(function() pawn:SetActorEnableCollision(false) end)
        local okE, errE, okP, errP = false, nil, false, nil
        if U.valid(capsule) then
            okE, errE = pcall(function() capsule:SetCollisionEnabled(0) end)
            okP, errP = pcall(function() capsule:SetCollisionProfileName(FName('NoCollision')) end)
        end
        S.log('DIAG v04collide off actorSet=' .. tostring(okA) .. ' err=' .. tostring(errA)
            .. ' capsuleEnabledSet=' .. tostring(okE) .. ' err=' .. tostring(errE)
            .. ' profileSet=' .. tostring(okP) .. ' err=' .. tostring(errP))
    else
        local saved = S.__v04Collision
        if not saved or saved.pawn ~= pawn then
            local okA, errA = pcall(function() pawn:SetActorEnableCollision(true) end)
            local okE, errE = false, nil
            if U.valid(capsule) then
                okE, errE = pcall(function() capsule:SetCollisionEnabled(2) end)
            end
            S.log('DIAG v04collide on (no saved state) actorSet=' .. tostring(okA) .. ' err=' .. tostring(errA)
                .. ' capsuleEnabledSet=' .. tostring(okE) .. ' err=' .. tostring(errE))
        else
            local okA, errA = pcall(function() pawn:SetActorEnableCollision(saved.actorEnable) end)
            local okE, errE, okP, errP = false, nil, false, nil
            if U.valid(capsule) then
                okE, errE = pcall(function() capsule:SetCollisionEnabled(saved.capsuleEnabled or 2) end)
                if saved.capsuleProfile and saved.capsuleProfile ~= '' then
                    okP, errP = pcall(function() capsule:SetCollisionProfileName(FName(saved.capsuleProfile)) end)
                end
            end
            S.__v04Collision = nil
            S.log('DIAG v04collide on restored actorSet=' .. tostring(okA) .. ' err=' .. tostring(errA)
                .. ' capsuleEnabledSet=' .. tostring(okE) .. ' err=' .. tostring(errE)
                .. ' profileSet=' .. tostring(okP) .. ' profile=' .. tostring(saved.capsuleProfile) .. ' err=' .. tostring(errP))
        end
    end
    v04MoveState('immediate')
    v04Once(500, function() v04MoveState('t500') end)
end

local function v04Combat(tag)
    local pawn, controller = v03Pawn()
    local ps = v03PlayerState()
    if not U.valid(pawn) then S.log('DIAG v04combat[' .. tag .. ']: no pawn'); return end
    local parts = {}
    local function add(k, v) parts[#parts + 1] = k .. '=' .. tostring(v) end
    add('pawn', U.text(pawn:GetFullName()))
    add('canUseWeapons', U.field(pawn, 'canUseWeapons'))
    add('isTpsMode', U.field(pawn, 'isTpsMode'))
    add('MovementMode', U.field(U.field(pawn, 'CharacterMovement'), 'MovementMode'))
    local items = U.field(pawn, 'AC_PlayerItems')
    add('AC_PlayerItems', U.valid(items))
    if U.valid(items) then
        add('canUseSpells', U.field(items, 'canUseSpells'))
        local item = U.field(items, 'equipedItem')
        if U.valid(item) then
            add('item', U.text(item:GetFullName()))
            add('ItemName', U.text(U.field(item, 'ItemName')))
            add('isReloading', U.field(item, 'isReloading'))
            add('isAiming', U.field(item, 'isAiming'))
            add('isPressingShoot', U.field(item, 'isPressingShoot'))
            add('isPressingAim', U.field(item, 'isPressingAim'))
        else
            add('item', 'nil')
        end
    end
    if U.valid(ps) then
        local rs = U.field(ps, 'playerRuntimeStats')
        if rs ~= nil then
            for _, key in ipairs({ 'datasWepA_24_C099A0F04138D662182F8D9C94DCA8C6', 'datasWepB_25_EE50A5DA4381738DA8C10CB8353016D9' }) do
                local value = U.field(rs, key)
                local cur = U.field(value, 'currentMagazineAmmos_10_76E089514907BA2E4DDB1CA16CEC4B6B')
                local max = U.field(value, 'maxMagazineAmmos_8_E1B199D345F51D5DF152DBBB0371E153')
                local tot = U.field(value, 'currentTotalAmmos_17_DDF8963D42826C9B6D9A9E92E9563632')
                local totMax = U.field(value, 'maxTotalAmmos_18_2EACEDBD42C653C7490D2F999719144E')
                add(key:sub(1, 9), string.format('mag=%s/%s total=%s/%s', tostring(cur), tostring(max), tostring(tot), tostring(totMax)))
            end
            for _, key in ipairs({ 'cooldownSpellA_32_D8F383D94883A467CF929A9E452C176D',
                'cooldownSpellB_31_CA70EE57499218F37A2F3F93523EDEC8',
                'cooldownSpellC_30_C211B06A4A281EC29108A48303174C4C' }) do
                add(key:sub(1, 14), U.field(rs, key))
            end
        end
        for _, key in ipairs({ 'spellARuntime', 'spellBRuntime', 'spellCRuntime' }) do
            local spell = U.field(ps, key)
            add(key, U.valid(spell) and U.text(spell:GetFullName()) or 'nil')
        end
    end
    local hud = FindFirstOf('UI_PlayerLobby_C')
    if U.valid(hud) then
        local okV, vis = pcall(function() return hud:IsVisible() end)
        add('HUD.UI_PlayerLobby_C', U.text(hud:GetFullName()) .. ' visible=' .. tostring(okV and vis or '?'))
    end
    S.log('DIAG v04combat[' .. tag .. '] ' .. table.concat(parts, ' '))
end

local function v04MissionInfo()
    local pawn = v03Pawn()
    local okP, ploc = pcall(function() return pawn:K2_GetActorLocation() end)
    local px, py, pz = v04Point(okP and ploc or nil)
    local gs = FindFirstOf('BP_GameState_C')
    if U.valid(gs) then
        for _, key in ipairs({ 'activeMission', 'enemyPriorityTargets', 'playerTargets', 'additionalPlayerTargets',
            'completedSideObjectives', 'ignoredPlayerTargets', 'pickedUpMissionItems', 'hasFinishedMainObjective',
            'hasFinishedMission', 'isBossKilled', 'hasShownBossHpIncrease' }) do
            local value = U.field(gs, key)
            local extra = ''
            if U.valid(value) and type(value) ~= 'table' then
                extra = ' class=' .. U.text(value:GetClass():GetFullName())
            end
            S.log('DIAG v04mission gs.' .. key .. '=' .. describeValue(value) .. extra)
        end
        local am = U.field(gs, 'activeMission')
        if U.valid(am) and type(am) ~= 'table' then
            local cls = am:GetClass()
            S.log('DIAG v04mission activeMission class=' .. U.text(cls:GetFullName()))
            local props = classPropertyList(cls, nil)
            local vals = {}
            for _, prop in ipairs(props) do
                local value = probeValueText(am, prop.name)
                if value ~= nil and #value < 240 then vals[#vals + 1] = prop.name .. '=' .. value end
            end
            logChunks('DIAG v04mission activeMission ', vals, ' | ', 1000)
        end
        for _, key in ipairs({ 'enemyPriorityTargets', 'playerTargets', 'additionalPlayerTargets', 'completedSideObjectives' }) do
            local arr = U.field(gs, key)
            if arr ~= nil then
                local index = 0
                U.each(arr, function(value)
                    index = index + 1
                    if index <= 20 then
                        S.log('DIAG v04mission ' .. key .. '[' .. index .. ']=' .. describeValue(value))
                    end
                end)
                S.log('DIAG v04mission ' .. key .. ' count=' .. index)
            end
        end
    else
        S.log('DIAG v04mission: no BP_GameState_C')
    end
    if not px then
        S.log('DIAG v04mission: no player location')
        return
    end
    local buckets = {}
    local keywords = { 'boss', 'area', 'objective', 'waypoint', 'marker', 'quest', 'ping', 'spawner', 'mission' }
    for _, actor in ipairs(FindAllOf('Actor') or {}) do
        if U.valid(actor) then
            local full = U.text(actor:GetFullName())
            if full ~= '' and not full:find('Default__', 1, true) then
                local lower = full:lower()
                for _, kw in ipairs(keywords) do
                    if lower:find(kw, 1, true) then
                        local okL, loc = pcall(function() return actor:K2_GetActorLocation() end)
                        if okL then
                            local ax, ay, az = v04Point(loc)
                            if ax then
                                local dx, dy, dz = ax - px, ay - py, az - pz
                                local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                                buckets[kw] = buckets[kw] or {}
                                buckets[kw][#buckets[kw] + 1] = { full = full, dist = dist, x = ax, y = ay, z = az }
                            end
                        end
                    end
                end
            end
        end
    end
    for _, kw in ipairs(keywords) do
        local list = buckets[kw] or {}
        table.sort(list, function(a, b) return a.dist < b.dist end)
        S.log('DIAG v04mission bucket[' .. kw .. '] count=' .. #list)
        for index = 1, math.min(#list, 12) do
            local e = list[index]
            S.log(string.format('DIAG v04mission  %s #%d %s loc=(%.1f,%.1f,%.1f) dist=%.1f',
                kw, index, e.full, e.x, e.y, e.z, e.dist))
        end
    end
end

local function v04FreecamCommand(arg)
    local mode = tostring(arg or ''):lower()
    if mode == 'on' then
        local ok, msg = S.Noclip.enable()
        S.log('DIAG v04fc on ok=' .. tostring(ok) .. ' msg=' .. tostring(msg))
        v04Once(900, function() v04View('fc_on_t900') end)
    elseif mode == 'off' then
        local ok, msg = S.Noclip.disable()
        S.log('DIAG v04fc off ok=' .. tostring(ok) .. ' msg=' .. tostring(msg))
        v04Once(900, function() v04View('fc_off_t900') end)
    else
        v04View('fc_state')
    end
end

local function v04CheatUI()
    classInfoCommand('UI_CheatMenu_C:tp,teleport,boss,obj,button,cheat')
    local list = FindAllOf('UI_CheatMenu_C') or {}
    local shown = 0
    for _, w in ipairs(list) do
        if U.valid(w) then
            local full = U.text(w:GetFullName())
            if not full:find('Default__', 1, true) then
                shown = shown + 1
                S.log('DIAG v04cheatui widget=' .. full .. ' class=' .. U.text(w:GetClass():GetFullName()))
                local cls = w:GetClass()
                local props = classPropertyList(cls, 'tp,tpobj,tpboss,teleport,boss,objective,button')
                local parts = {}
                for _, prop in ipairs(props) do
                    local value = probeValueText(w, prop.name)
                    if value ~= nil then parts[#parts + 1] = prop.name .. '=' .. value end
                end
                if #parts > 0 then S.log('DIAG v04cheatui props: ' .. table.concat(parts, ' | ')) end
                local tree = U.field(w, 'WidgetTree')
                local all = tree and U.field(tree, 'AllWidgets')
                if all ~= nil then
                    local index = 0
                    U.each(all, function(child)
                        index = index + 1
                        if U.valid(child) and index <= 200 then
                            local text = ''
                            local okT, tv = pcall(function() return child:GetText() end)
                            if okT and tv ~= nil then text = ' text="' .. U.text(tv) .. '"' end
                            local okV, vis = pcall(function() return child:IsVisible() end)
                            S.log('DIAG v04cheatui child[' .. index .. '] ' .. U.text(child:GetFullName())
                                .. ' class=' .. U.text(child:GetClass():GetFullName()) .. text
                                .. ' visible=' .. tostring(okV and vis or '?'))
                        end
                    end)
                    S.log('DIAG v04cheatui children=' .. index)
                else
                    S.log('DIAG v04cheatui no WidgetTree.AllWidgets')
                end
            end
        end
    end
    S.log('DIAG v04cheatui live=' .. shown)
end

local function v04KeysCommand()
    local controller = S.Noclip.state().controller
    if not U.valid(controller) then S.log('DIAG v04keys: no controller'); return end
    local playerInput = U.field(controller, 'PlayerInput')
    local arr = playerInput and U.field(playerInput, 'EnhancedActionMappings')
    if arr == nil then S.log('DIAG v04keys: no EnhancedActionMappings'); return end
    local index, parts = 0, {}
    U.each(arr, function(element)
        index = index + 1
        local action = U.field(element, 'Action')
        local key = U.field(element, 'Key')
        local keyName = key and U.field(key, 'KeyName')
        local actionName = action and U.text(action:GetFullName()) or '?'
        actionName = actionName:match('%.([^%.]+)$') or actionName
        local keyText = keyName and U.text(keyName) or '?'
        parts[#parts + 1] = actionName .. '=' .. keyText
    end)
    table.sort(parts)
    S.log('DIAG v04keys count=' .. index .. ' ' .. table.concat(parts, ' | '))
end

--##############################################################################
-- v0.6 live probe helpers: self-revive mechanics (local-only DevTest; not shipped)
--##############################################################################

local v06Watch = { active = false, handle = nil, interval = 120, duration = 4000, samples = 0, start = 0, label = 'w' }

local function v06Name(object)
    if not U.valid(object) then return 'nil' end
    local ok, name = pcall(function() return object:GetFullName() end)
    return ok and tostring(name) or '?'
end

local function v06WorldCtx()
    local current = S.Noclip and type(S.Noclip.state) == 'function' and S.Noclip.state() or {}
    local ctx = current.pawn
    if not U.valid(ctx) then ctx = current.controller end
    if not U.valid(ctx) then
        local pawn = v03Pawn()
        if U.valid(pawn) then ctx = pawn end
    end
    return ctx
end

local function v06GetCDO()
    if type(StaticFindObject) ~= 'function' then return nil end
    local ok, class = pcall(StaticFindObject, '/Script/Engine.GameplayStatics')
    if not ok or not U.valid(class) then return nil end
    local okCdo, cdo = pcall(function() return class:GetCDO() end)
    if okCdo and U.valid(cdo) then return cdo end
end

local function v06ReadTD()
    local cdo = v06GetCDO()
    local ctx = v06WorldCtx()
    if cdo and U.valid(ctx) then
        local fn = U.field(cdo, 'GetGlobalTimeDilation')
        if fn then
            local ok, value = pcall(fn, cdo, ctx)
            if ok then return U.unwrap(value) end
        end
    end
end

local function v06WorldSettingsTD()
    local ctx = v06WorldCtx()
    if not U.valid(ctx) then return nil end
    local okW, world = pcall(function() return ctx:GetWorld() end)
    if not okW or not U.valid(world) then return nil end
    local okS, settings = pcall(function() return world:GetWorldSettings() end)
    if okS and U.valid(settings) then return U.field(settings, 'TimeDilation') end
end

local function v06SetTD(value)
    local cdo = v06GetCDO()
    local ctx = v06WorldCtx()
    local ok, err = false, 'no cdo/ctx'
    if cdo and U.valid(ctx) then
        local fn = U.field(cdo, 'SetGlobalTimeDilation')
        if fn then ok, err = pcall(fn, cdo, ctx, value) end
    end
    local td = v06ReadTD()
    local ws = v06WorldSettingsTD()
    S.log('DIAG v06td set=' .. tostring(value) .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err)
        .. ' get=' .. (td ~= nil and tostring(td) or 'nil')
        .. ' ws=' .. (ws ~= nil and tostring(ws) or 'nil'))
end

local function v06LiveCount(short)
    local list = FindAllOf(short) or {}
    local live, sample = 0, nil
    for _, object in ipairs(list) do
        if U.valid(object) then
            local ok, name = pcall(function() return object:GetFullName() end)
            if ok and type(name) == 'string' and not name:find('Default__', 1, true) then
                live = live + 1
                sample = sample or name
            end
        end
    end
    return live, sample
end

local function v06Snapshot(tag)
    local parts = {}
    local function add(k, v)
        v = U.unwrap(v)
        if type(v) == 'number' then
            parts[#parts + 1] = k .. '=' .. string.format('%.2f', v)
        elseif type(v) == 'boolean' or type(v) == 'string' then
            parts[#parts + 1] = k .. '=' .. tostring(v)
        elseif v == nil then
            parts[#parts + 1] = k .. '=nil'
        elseif U.valid(v) then
            parts[#parts + 1] = k .. '=OBJ:' .. U.text(v:GetFullName())
        else
            parts[#parts + 1] = k .. '=<' .. type(v) .. '>'
        end
    end
    local current = S.Noclip and type(S.Noclip.state) == 'function' and S.Noclip.state() or {}
    add('t', string.format('%.1f', os.clock()))
    local controller = current.controller
    local ctrlPawn = U.field(controller, 'Pawn')
    add('ctrlPawn', v06Name(ctrlPawn))
    local pawn, pcontroller = v03Pawn()
    if not U.valid(pawn) then pawn = ctrlPawn end
    if U.valid(pawn) then
        local okC, cls = pcall(function() return pawn:GetClass():GetFullName() end)
        add('pawnCls', okC and U.text(cls) or '?')
        for _, k in ipairs({ 'invincibleFrame', 'spawnProtectionInvincible', 'isDead', 'isPlayerFrozen',
            'isStunned', 'isLobby', 'canUseWeapons', 'CustomTimeDilation', 'bIsDead', 'health' }) do
            local value = U.field(pawn, k)
            if value ~= nil then add('pawn.' .. k, value) end
        end
        local okL, loc = pcall(function() return pawn:K2_GetActorLocation() end)
        if okL and type(loc) == 'table' then
            parts[#parts + 1] = string.format('loc=(%.0f,%.0f,%.0f)', tonumber(loc.X) or 0, tonumber(loc.Y) or 0, tonumber(loc.Z) or 0)
        end
    else
        add('pawn', 'invalid')
    end
    local ps = v03PlayerState()
    if U.valid(ps) then
        for _, k in ipairs({ 'playerHeal', 'playerMaxHeal', 'invincible', 'calculatedNewHp', 'isShieldDecreasing',
            'isHost', 'jokerDamageReduction', 'enemyKillCombo' }) do
            local value = U.field(ps, k)
            if value ~= nil then add('ps.' .. k, value) end
        end
        local shield = U.field(ps, 'AC_PlayerState_Shield')
        if U.valid(shield) then
            add('sh', U.field(shield, 'shieldPoints'))
            add('shMax', U.field(shield, 'shieldPointsMax'))
            add('shTimer', U.field(shield, 'shieldTimer'))
        end
        local joker = U.field(ps, 'AC_PlayerStateJoker')
        if U.valid(joker) then
            local sw = U.field(joker, 'isJokerSecondWindTriggered')
            if sw ~= nil then add('sw', sw) end
        end
    else
        add('ps', 'nil')
    end
    local gs = FindFirstOf('BP_GameState_C')
    if U.valid(gs) then
        for _, k in ipairs({ 'hasFinishedMission', 'hasFinishedMainObjective', 'isBossKilled', 'mapRevealed' }) do
            local value = U.field(gs, k)
            if value ~= nil then add('gs.' .. k, value) end
        end
        local pt = U.field(gs, 'playerTargets')
        local npt = 0
        if pt ~= nil then U.each(pt, function() npt = npt + 1 end) end
        add('gs.playerTargetsN', npt)
        for _, k in ipairs({ 'lose', 'isLose', 'isWin', 'missionEnded', 'gameEnded' }) do
            local value = U.field(gs, k)
            if value ~= nil then add('gs.' .. k, value) end
        end
    else
        add('gs', 'nil')
    end
    local controllers = FindAllOf('PlayerController') or {}
    local nctrl = 0
    for _, c in ipairs(controllers) do
        if U.valid(c) and not U.text(c:GetFullName()):find('Default__', 1, true) then nctrl = nctrl + 1 end
    end
    add('ctrls', nctrl)
    local psCount = v06LiveCount('BP_PlayerState_C')
    add('psLive', psCount)
    for _, short in ipairs({ 'BP_Player_C', 'BP_Player_Lobby_C', 'BP_Leaderboard_C', 'UI_GameEnd_C',
        'UI_Leaderboard_C', 'UI_Death_C', 'UI_Revive_C', 'BP_Soul_C', 'BP_PlayerSoul_C' }) do
        local n = v06LiveCount(short)
        add('n.' .. short, n)
    end
    add('td', v06ReadTD())
    add('wsTD', v06WorldSettingsTD())
    S.log('DIAG v06snap[' .. tostring(tag) .. '] ' .. table.concat(parts, ' '))
end

local v06WatchSchedule
v06WatchSchedule = function()
    v06Watch.handle = LoopInGameThreadWithDelay(v06Watch.interval, function()
        if not v06Watch.active then return end
        local elapsed = (os.clock() - v06Watch.start) * 1000
        if elapsed > v06Watch.duration then
            v06Watch.active = false
            S.log('DIAG v06watch done samples=' .. tostring(v06Watch.samples))
            return
        end
        v06Watch.samples = v06Watch.samples + 1
        v06Snapshot(v06Watch.label .. ' t=' .. string.format('%.0f', elapsed))
        v06WatchSchedule()
    end)
end

local function v06WatchStop()
    v06Watch.active = false
    if v06Watch.handle then
        pcall(CancelDelayedAction, v06Watch.handle)
        v06Watch.handle = nil
    end
end

local function v06WatchCommand(arg)
    if tostring(arg or ''):lower() == 'stop' then
        v06WatchStop()
        S.log('DIAG v06watch stopped samples=' .. tostring(v06Watch.samples))
        return
    end
    local interval, duration = tostring(arg or ''):match('^(%d+):(%d+)$')
    interval = tonumber(interval) or 120
    duration = tonumber(duration) or 4000
    v06WatchStop()
    v06Watch.interval = math.max(30, interval)
    v06Watch.duration = duration
    v06Watch.samples = 0
    v06Watch.start = os.clock()
    v06Watch.label = 'w' .. tostring(math.floor((v06Watch.start % 1000) * 100))
    v06Watch.active = true
    S.log('DIAG v06watch start interval=' .. v06Watch.interval .. ' duration=' .. duration .. ' label=' .. v06Watch.label)
    v06WatchSchedule()
end

local function v06Find(substrs)
    local needles = {}
    for raw in tostring(substrs or ''):gmatch('[^,]+') do
        local trimmed = raw:match('^%s*(.-)%s*$')
        if trimmed ~= '' then needles[#needles + 1] = trimmed:lower() end
    end
    local matches = {}
    local stats = eachLoadedClass(function(_, name)
        local lower = name:lower()
        for _, needle in ipairs(needles) do
            if lower:find(needle, 1, true) then
                matches[#matches + 1] = name
                return
            end
        end
    end)
    table.sort(matches)
    local capped = {}
    for index = 1, math.min(#matches, 220) do capped[#capped + 1] = matches[index] end
    S.log('DIAG v06find[' .. tostring(substrs) .. '] count=' .. #matches .. ' stats=' .. table.concat(stats, ' '))
    logChunks('DIAG v06find  ', capped, ' | ', 1000)
end

local function v06Fn(spec, fnName)
    local classObject, resolved = resolveClass(spec)
    if not U.valid(classObject) then
        S.log('DIAG v06fn ' .. tostring(spec) .. ': class not found')
        return
    end
    local objectPath = tostring(resolved):match('^%S+ (.*)$') or tostring(resolved)
    local okFind, fn = pcall(StaticFindObject, objectPath .. ':' .. fnName)
    if not okFind or fn == nil or not U.usable(fn) then
        S.log('DIAG v06fn ' .. classShortName(resolved) .. '.' .. fnName .. ': missing')
        return
    end
    local params = {}
    local ok, err = pcall(function()
        fn:ForEachProperty(function(prop)
            params[#params + 1] = U.text(prop:GetFullName())
        end)
    end)
    S.log('DIAG v06fn ' .. classShortName(resolved) .. '.' .. fnName .. ' params(' .. #params .. ') ok=' .. tostring(ok)
        .. ' err=' .. tostring(err) .. ': ' .. table.concat(params, ' | '))
end

local function v06FnsCommand(arg)
    local spec, rest = tostring(arg or ''):match('^([^:]+):(.+)$')
    if not spec then
        S.log('DIAG v06fns usage: v06fns:<Class>:<fn1,fn2,...>')
        return
    end
    for fnName in rest:gmatch('[^,]+') do
        local trimmed = fnName:match('^%s*(.-)%s*$')
        if trimmed ~= '' then v06Fn(spec, trimmed) end
    end
end

local function v06ClassDump(spec, kw, label)
    local classObject, resolved = resolveClass(spec)
    if not U.valid(classObject) then
        S.log('DIAG v06class ' .. tostring(spec) .. ': not found')
        return
    end
    local name = classShortName(resolved or spec)
    local props = classPropertyList(classObject, kw)
    local pp = {}
    for _, p in ipairs(props) do
        pp[#pp + 1] = p.name .. (p.typeName ~= '' and (':' .. p.typeName) or '')
    end
    S.log('DIAG v06class ' .. name .. ' [' .. tostring(label or kw or 'all') .. '] props=' .. #pp)
    logChunks('DIAG v06class prop ', pp, ' | ', 1050)
    local fns = classFunctionList(classObject, kw)
    S.log('DIAG v06class ' .. name .. ' [' .. tostring(label or kw or 'all') .. '] fns=' .. #fns)
    logChunks('DIAG v06class fn ', fns, ' | ', 1050)
end

local function v06InfoCommand()
    local reviveKw = 'heal,health,invinc,dead,death,down,revive,respawn,kill,leaderboard,second,joker,god,shield,freeze'
    v06ClassDump('BP_PlayerState_C', reviveKw, 'revive-kw')
    v06ClassDump('BP_Player_C', reviveKw .. ',stun,damage,protect,spectat,orb,soul', 'revive-kw')
    v06ClassDump('BP_GameState_C', 'end,finish,kill,dead,death,mission,revive,player,target,leader,lose,win,state', 'end-kw')
    v06ClassDump('BP_PlayerController_C', 'dead,revive,respawn,spectat,pawn,player,end,mission,ui', 'revive-kw')
    v06ClassDump('BP_Leaderboard_C', nil, 'all')
    v06ClassDump('BP_GameMode_C', 'dead,death,revive,respawn,player,end,mission,win,lose,restart,reset,state', 'revive-kw')
    v06ClassDump('AC_PlayerState_Shield_C', nil, 'all')
    v06ClassDump('AC_PlayerStateJoker_C', 'second,death,revive,heal', 'death-kw')
    v06ClassDump('BPFL_PlayerDatas_C', 'revive,death,respawn,heal,damage', 'revive-kw')
    instanceInfoCommand('BP_PlayerState_C:' .. reviveKw .. ',calculatedNewHp')
    instanceInfoCommand('BP_PlayerState_C|AC_PlayerState_Shield')
    instanceInfoCommand('BP_PlayerState_C|AC_PlayerStateJoker:second,death,revive,heal')
    instanceInfoCommand('BP_PlayerState_C|playerRuntimeLeaderboardLocal')
    instanceInfoCommand('BP_PlayerState_C|playerRuntimeLeaderboardReplicated')
    instanceInfoCommand('BP_Player_C:' .. reviveKw .. ',stun,damage,protect,spectat,orb,soul,isInvincible')
    instanceInfoCommand('BP_GameState_C:end,finish,kill,dead,death,mission,revive,player,target,leader,lose,win')
    local controller = S.Noclip.state().controller
    if U.valid(controller) then
        instanceInfoCommand('BP_PlayerController_C:dead,revive,respawn,spectat,pawn,player,end,mission,ui')
    else
        S.log('DIAG v06info controller invalid')
    end
    for _, short in ipairs({ 'BP_Player_C', 'BP_Player_Lobby_C', 'BP_Leaderboard_C', 'BP_PlayerState_C',
        'BP_GameState_C', 'UI_GameEnd_C', 'UI_Death_C', 'UI_Revive_C', 'UI_Leaderboard_C', 'BP_Soul_C' }) do
        local n, sample = v06LiveCount(short)
        S.log('DIAG v06live ' .. short .. '=' .. n .. ' sample=' .. tostring(sample))
    end
    v06Find('death,revive,downed,respawn,gameend,gameover,leaderboard,gamemode,soul,spectat,secondwind')
    v06Snapshot('info')
end

local function v06MultiCommand(script)
    local index = 0
    for op in tostring(script or ''):gmatch('[^;]+') do
        index = index + 1
        local trimmed = op:match('^%s*(.-)%s*$')
        if trimmed ~= '' then
            S.log('DIAG v06multi op' .. index .. ': ' .. trimmed)
            local kind, rest = trimmed:match('^(%w+):(.*)$')
            local ok, err = pcall(function()
                if kind == 'snap' then v06Snapshot(rest)
                elseif kind == 'set' then setPropCommand(rest)
                elseif kind == 'call' then callFnCommand(rest)
                elseif kind == 'td' then v06SetTD(tonumber(rest) or 1.0)
                elseif kind == 'watch' then v06WatchCommand(rest)
                elseif kind == 'inst' then instanceInfoCommand(rest)
                elseif kind == 'fn' then v06FnsCommand(rest)
                elseif kind == 'find' then v06Find(rest)
                else S.log('DIAG v06multi unknown op: ' .. tostring(trimmed)) end
            end)
            if not ok then S.log('DIAG v06multi op' .. index .. ' failed: ' .. tostring(err)) end
        end
    end
end

--##############################################################################
-- v0.5.11 live probe helpers: co-op player list and player-targeted actions
--##############################################################################

local function playersName(object)
    if not U.valid(object) then return 'nil' end
    local ok, name = pcall(function() return object:GetFullName() end)
    return ok and U.text(name) or '?'
end

local function playersCommand()
    if S.Players == nil or type(S.Players.state) ~= 'function' then
        S.log('DIAG players S.Players unavailable')
        return
    end
    local ok, st = pcall(S.Players.state)
    if not ok or type(st) ~= 'table' then
        S.log('DIAG players state error: ' .. tostring(st))
        return
    end
    S.log(string.format('DIAG players available=%s reason=%s count=%s others=%s isHost=%s local=%s selected=%s autoRevive=%s autoHeal=%s revives=%s heals=%s pending=%s',
        tostring(st.available), tostring(st.reason), tostring(st.count), tostring(st.others),
        tostring(st.isHost), tostring(st.localName), tostring(st.selectedName),
        tostring(st.autoRevive), tostring(st.autoHeal), tostring(st.revives), tostring(st.heals),
        tostring(st.pending)))
    local parts = {}
    for index, player in ipairs(st.players or {}) do
        parts[#parts + 1] = string.format('#%d[%s key=%s%s%s status=%s hp=%s/%s sh=%s/%s dist=%s revivable=%s]',
            index, tostring(player.name), tostring(player.key), player.isLocal and ' LOCAL' or '',
            player.isHost and ' HOST' or '', tostring(player.status), tostring(player.health),
            tostring(player.maxHealth), tostring(player.shield), tostring(player.maxShield),
            player.distance and string.format('%.0f', player.distance) or '?', tostring(player.revivable))
    end
    S.log('DIAG players list: ' .. table.concat(parts, ' | '))
end

local function playersProbeCommand()
    S.log('DIAG playersprobe start')
    local controller = S.Noclip and type(S.Noclip.state) == 'function'
        and (S.Noclip.state().controller) or nil
    local localPS = U.field(controller, 'PlayerState')
    local localPawn = U.field(controller, 'Pawn')
    S.log('DIAG playersprobe local ctrl=' .. playersName(controller) .. ' localPS=' .. playersName(localPS)
        .. ' localPawn=' .. playersName(localPawn))
    local gs = FindFirstOf('BP_GameState_C')
    if U.valid(gs) then
        local arr = U.field(gs, 'PlayerArray')
        S.log('DIAG playersprobe PlayerArray type=' .. type(arr) .. ' value=' .. tostring(arr))
        local count = 0
        if arr ~= nil then
            pcall(function()
                U.each(arr, function(ps)
                    count = count + 1
                    local full = playersName(ps)
                    local okN, nameValue = pcall(function() return ps:GetPlayerName() end)
                    local okP, pawnValue = pcall(function() return ps:GetPawn() end)
                    local shield = U.field(ps, 'AC_PlayerState_Shield')
                    S.log(string.format('DIAG playersprobe PS#%d full=%s nameOk=%s nameType=%s name=%s pawnOk=%s pawn=%s isHost=%s heal=%s/%s shield=%s/%s',
                        count, full, tostring(okN), type(nameValue), tostring(U.text(nameValue)),
                        tostring(okP), playersName(pawnValue), tostring(U.field(ps, 'isHost')),
                        tostring(U.field(ps, 'playerHeal')), tostring(U.field(ps, 'playerMaxHeal')),
                        tostring(U.field(shield, 'shieldPoints')), tostring(U.field(shield, 'shieldPointsMax'))))
                end)
            end)
        end
        S.log('DIAG playersprobe PlayerArray count=' .. count)
    else
        S.log('DIAG playersprobe GameState invalid')
    end
    for _, short in ipairs({ 'BP_PlayerState_C', 'BP_Player_C', 'BP_Player_Lobby_C', 'BP_PlayerGhost_C',
        'BP_PlayerController_C' }) do
        local list = FindAllOf(short) or {}
        local live = 0
        for _, object in ipairs(list) do
            if U.valid(object) then
                local full = playersName(object)
                if not full:find('Default__', 1, true) then
                    live = live + 1
                    if short == 'BP_PlayerState_C' then
                        local okN, nameValue = pcall(function() return object:GetPlayerName() end)
                        local okP, pawnValue = pcall(function() return object:GetPawn() end)
                        S.log(string.format('DIAG playersprobe %s#%d full=%s nameOk=%s name=%s pawnOk=%s pawn=%s isHost=%s',
                            short, live, full, tostring(okN), tostring(okN and U.text(nameValue) or nameValue),
                            tostring(okP), playersName(pawnValue), tostring(U.field(object, 'isHost'))))
                    elseif short == 'BP_PlayerController_C' then
                        local okL, isLocal = pcall(function() return object:IsLocalPlayerController() end)
                        S.log('DIAG playersprobe ctrl#' .. live .. ' full=' .. full .. ' isLocal=' .. tostring(isLocal)
                            .. ' ps=' .. playersName(U.field(object, 'PlayerState'))
                            .. ' pawn=' .. playersName(U.field(object, 'Pawn')))
                    else
                        local ps1 = U.field(object, 'localPlayerState') or U.field(object, 'PlayerState')
                            or U.field(object, 'playerState')
                        local okG, getPS = pcall(function() return object:GetPlayerState() end)
                        local okL, loc = pcall(function() return object:K2_GetActorLocation() end)
                        S.log(string.format('DIAG playersprobe %s#%d full=%s localPS=%s getPS=%s loc=%s',
                            short, live, full, playersName(ps1), okG and playersName(getPS) or 'err',
                            (okL and type(loc) == 'table')
                                and string.format('(%.0f,%.0f,%.0f)', tonumber(loc.X) or 0, tonumber(loc.Y) or 0,
                                    tonumber(loc.Z) or 0) or '?'))
                    end
                end
            end
        end
        S.log('DIAG playersprobe live ' .. short .. '=' .. live)
    end
    playersCommand()
end

local function jetpackProbeCommand()
    local state = S.Noclip and type(S.Noclip.state) == 'function' and S.Noclip.state() or {}
    local controller = state.controller
    local pawn = controller and U.field(controller, 'Pawn') or nil
    S.log('DIAG jpprobe pawn=' .. playersName(pawn) .. ' controller=' .. playersName(controller))
    if not U.valid(pawn) then return end
    if not S.__jetpackProbeInstalled then
        S.__jetpackProbeInstalled = true
        local ok, pre, post = pcall(RegisterHook, '/Script/Engine.Character:LaunchCharacter',
            function(selfArg, LaunchVelocity, xy, z)
                local selfObj = nil
                pcall(function() selfObj = selfArg:get() end)
                local vel = nil
                pcall(function() vel = LaunchVelocity:get() end)
                if vel == nil then vel = LaunchVelocity end
                local x, y, zz = nil, nil, nil
                pcall(function() x, y, zz = vel.X, vel.Y, vel.Z end)
                local xyv, zv = xy, z
                pcall(function() xyv = xy:get() end)
                pcall(function() zv = z:get() end)
                S.log('DIAG jpprobe HOOK fired self=' .. playersName(selfObj)
                    .. ' veltype=' .. type(vel) .. ' vel=' .. tostring(x) .. ',' .. tostring(y) .. ',' .. tostring(zz)
                    .. ' xy=' .. tostring(xyv) .. ' z=' .. tostring(zv))
                local afterVel, afterArg = nil, nil
                pcall(function() vel.X = (tonumber(x) or 0) + 12345.0; afterVel = vel.X end)
                pcall(function() LaunchVelocity.X = (tonumber(x) or 0) + 54321.0; afterArg = LaunchVelocity.X end)
                S.log('DIAG jpprobe afterSet velX=' .. tostring(afterVel) .. ' argX=' .. tostring(afterArg))
            end)
        S.log('DIAG jpprobe register ok=' .. tostring(ok) .. ' pre=' .. tostring(pre) .. ' post=' .. tostring(post))
    end
    local okCall, errCall = pcall(function() return pawn:LaunchCharacter({ X = 1000.0, Y = 0.0, Z = 100.0 }, true, true) end)
    S.log('DIAG jpprobe call ok=' .. tostring(okCall) .. ' err=' .. tostring(errCall))
    local cm = U.field(pawn, 'CharacterMovement')
    local before = cm and U.field(cm, 'Velocity') or nil
    local locBefore = pawn:K2_GetActorLocation()
    S.log('DIAG jpprobe before=' .. tostring(before and before.X) .. ',' .. tostring(before and before.Y) .. ',' .. tostring(before and before.Z)
        .. ' loc=' .. tostring(locBefore and locBefore.X) .. ',' .. tostring(locBefore and locBefore.Y) .. ',' .. tostring(locBefore and locBefore.Z))
    ExecuteWithDelay(120, function()
        ExecuteInGameThread(function()
            local v = cm and U.field(cm, 'Velocity') or nil
            local loc = pawn:K2_GetActorLocation()
            S.log('DIAG jpprobe after=' .. tostring(v and v.X) .. ',' .. tostring(v and v.Y) .. ',' .. tostring(v and v.Z)
                .. ' loc=' .. tostring(loc and loc.X) .. ',' .. tostring(loc and loc.Y) .. ',' .. tostring(loc and loc.Z))
        end)
    end)
    ExecuteWithDelay(600, function()
        ExecuteInGameThread(function()
            local v = cm and U.field(cm, 'Velocity') or nil
            local loc = pawn:K2_GetActorLocation()
            S.log('DIAG jpprobe later=' .. tostring(v and v.X) .. ',' .. tostring(v and v.Y) .. ',' .. tostring(v and v.Z)
                .. ' loc=' .. tostring(loc and loc.X) .. ',' .. tostring(loc and loc.Y) .. ',' .. tostring(loc and loc.Z))
        end)
    end)
end

local function importedModStateCommand()
    for _, name in ipairs({ 'NoFriendlyFire', 'ExplodingHat', 'Jetpack' }) do
        local mod = S[name]
        if mod and type(mod.state) == 'function' then
            local ok, st = pcall(mod.state)
            if ok and type(st) == 'table' then
                local parts = {}
                for k, v in pairs(st) do parts[#parts + 1] = tostring(k) .. '=' .. tostring(v) end
                table.sort(parts)
                S.log('DIAG modstate ' .. name .. ' {' .. table.concat(parts, ', ') .. '}')
            else
                S.log('DIAG modstate ' .. name .. ' error=' .. tostring(st))
            end
        else
            S.log('DIAG modstate ' .. name .. ' missing')
        end
    end
    if S.Aimbot and type(S.Aimbot.state) == 'function' then
        local st = S.Aimbot.state()
        local t = st.toggles or {}
        S.log('DIAG modstate Aimbot magicBullet=' .. tostring(t.magicBullet)
            .. ' fov=' .. tostring(st.fov) .. ' target=' .. tostring(st.targetName))
    end
end

local function explodingHatTestCommand(mode)
    if S.ExplodingHat == nil then S.log('DIAG hattest ExplodingHat missing'); return end
    if mode and mode ~= '' then
        local ok, message = S.ExplodingHat.setMode(mode)
        S.log('DIAG hattest setMode=' .. tostring(mode) .. ' ok=' .. tostring(ok) .. ' message=' .. tostring(message))
    end
    local ok, message = S.ExplodingHat.testBlast()
    S.log('DIAG hattest ok=' .. tostring(ok) .. ' message=' .. tostring(message))
end

local function jetpackTestCommand()
    if S.Jetpack == nil then S.log('DIAG jetpacktest Jetpack missing'); return end
    S.log('DIAG jetpacktest start enabled=' .. tostring(S.Jetpack.state().on))
    if not S.Jetpack.state().on then
        local ok, message = S.Jetpack.setEnabled(true)
        S.log('DIAG jetpacktest enable ok=' .. tostring(ok) .. ' message=' .. tostring(message))
    end
    S.Jetpack._debugForceJetpack(true)
    ExecuteWithDelay(180, function()
        ExecuteInGameThread(function()
            local controller = S.Noclip and S.Noclip.state() and S.Noclip.state().controller or nil
            local pawn = controller and U.field(controller, 'Pawn') or nil
            if not U.valid(pawn) then S.log('DIAG jetpacktest no pawn'); return end
            local cm = U.field(pawn, 'CharacterMovement')
            local before = cm and U.field(cm, 'Velocity') or nil
            local loc = pawn:K2_GetActorLocation()
            S.log('DIAG jetpacktest before vel=' .. tostring(before and before.X) .. ',' .. tostring(before and before.Y) .. ',' .. tostring(before and before.Z)
                .. ' loc=' .. tostring(loc and loc.X) .. ',' .. tostring(loc and loc.Y) .. ',' .. tostring(loc and loc.Z))
            local okCall, errCall = pcall(function()
                pawn:LaunchCharacter({ X = 200.0, Y = 0.0, Z = 100.0 }, true, true)
            end)
            S.log('DIAG jetpacktest call ok=' .. tostring(okCall) .. ' err=' .. tostring(errCall))
            ExecuteWithDelay(120, function()
                ExecuteInGameThread(function()
                    local v = cm and U.field(cm, 'Velocity') or nil
                    local loc2 = pawn:K2_GetActorLocation()
                    S.log('DIAG jetpacktest after120 vel=' .. tostring(v and v.X) .. ',' .. tostring(v and v.Y) .. ',' .. tostring(v and v.Z)
                        .. ' loc=' .. tostring(loc2 and loc2.X) .. ',' .. tostring(loc2 and loc2.Y) .. ',' .. tostring(loc2 and loc2.Z))
                    S.Jetpack._debugForceJetpack(false)
                    S.log('DIAG jetpacktest done state=' .. tostring(S.Jetpack.state().applied))
                end)
            end)
        end)
    end)
end

local function testViewPoint()
    local state = S.Noclip and type(S.Noclip.state) == 'function' and S.Noclip.state() or {}
    local controller = state.controller
    local pawn = controller and U.field(controller, 'Pawn') or nil
    local loc, rot = nil, nil
    if U.valid(controller) then
        local pcm = U.field(controller, 'PlayerCameraManager')
        if U.valid(pcm) then
            local okL, l = pcall(function() return pcm:GetCameraLocation() end)
            local okR, r = pcall(function() return pcm:GetCameraRotation() end)
            if okL then loc = l end
            if okR then rot = r end
        end
        if not rot then
            local okR, r = pcall(function() return controller:GetControlRotation() end)
            if okR then rot = r end
        end
    end
    if not loc and U.valid(pawn) then loc = pawn:K2_GetActorLocation() end
    if not rot then rot = { Pitch = 0, Yaw = 0, Roll = 0 } end
    local pitch = math.rad(tonumber(rot.Pitch) or 0)
    local yaw = math.rad(tonumber(rot.Yaw) or 0)
    local cp = math.cos(pitch)
    return loc, rot, { X = cp * math.cos(yaw), Y = cp * math.sin(yaw), Z = math.sin(pitch) }, pawn
end

local function spawnActorAt(classPath, loc, ctx, owner)
    local cls = StaticFindObject(classPath)
    if not U.valid(cls) then return nil, 'class not found: ' .. tostring(classPath) end
    local gs = StaticFindObject('/Script/Engine.Default__GameplayStatics')
    if not U.valid(gs) then return nil, 'GameplayStatics missing' end
    local xf = {
        Rotation = { X = 0, Y = 0, Z = 0, W = 1 },
        Translation = { X = loc.X, Y = loc.Y, Z = loc.Z },
        Scale3D = { X = 1, Y = 1, Z = 1 },
    }
    local ok, actorOrErr = pcall(function()
        local actor = gs:BeginDeferredActorSpawnFromClass(ctx, cls, xf, 1, owner, 1)
        if not U.valid(actor) then error('BeginDeferredActorSpawnFromClass returned nothing') end
        gs:FinishSpawningActor(actor, xf, 1)
        return actor
    end)
    if not ok then return nil, actorOrErr end
    return actorOrErr
end

local function spawnTargetCommand()
    local loc, rot, fwd, pawn = testViewPoint()
    if not loc or not fwd then S.log('DIAG spawntarget no view'); return end
    local point = { X = loc.X + fwd.X * 400.0, Y = loc.Y + fwd.Y * 400.0, Z = loc.Z + fwd.Z * 400.0 }
    local actor, err = spawnActorAt('/Game/Enemies/BP_Enemy_TrainingTarget.BP_Enemy_TrainingTarget_C', point, pawn, nil)
    S.log('DIAG spawntarget ok=' .. tostring(actor ~= nil) .. ' loc=' .. string.format('%.0f,%.0f,%.0f', point.X, point.Y, point.Z)
        .. ' err=' .. tostring(err) .. ' pawn=' .. playersName(pawn)
        .. ' class=' .. (actor and U.text(actor:GetFullName()) or 'nil'))
    if actor then
        pcall(function() S._spawnedTarget = actor end)
    end
end

local function spawnHatCommand(mode)
    if S.ExplodingHat == nil then S.log('DIAG spawnhat ExplodingHat missing'); return end
    local useMode = (mode and mode ~= '') and mode or 'small'
    S.ExplodingHat.setMode(useMode)
    local loc, rot, fwd, pawn = testViewPoint()
    if not loc or not fwd then S.log('DIAG spawnhat no view'); return end
    local point = { X = loc.X + fwd.X * 260.0, Y = loc.Y + fwd.Y * 260.0, Z = loc.Z + fwd.Z * 260.0 + 30.0 }
    local actor, err = spawnActorAt('/Game/Meshes/PhysicObjects/BP_PhysicObject_Hat.BP_PhysicObject_Hat_C', point, pawn, pawn)
    S.log('DIAG spawnhat ok=' .. tostring(actor ~= nil) .. ' mode=' .. tostring(useMode)
        .. ' loc=' .. string.format('%.0f,%.0f,%.0f', point.X, point.Y, point.Z) .. ' err=' .. tostring(err))
    if actor then
        pcall(function()
            local mesh = U.field(actor, 'StaticMesh')
            local target = mesh and mesh or actor:GetRootComponent()
            if target then
                target:SetPhysicsLinearVelocity({ X = fwd.X * 400.0, Y = fwd.Y * 400.0, Z = 80.0 }, false, FName('None'))
            end
        end)
    end
end

local function noFriendlyFireTestCommand()
    local state = S.Noclip and type(S.Noclip.state) == 'function' and S.Noclip.state() or {}
    local controller = state.controller
    local pawn = controller and U.field(controller, 'Pawn') or nil
    if not U.valid(pawn) then S.log('DIAG nfftest no pawn'); return end
    local ps = U.field(pawn, 'PlayerState') or U.field(pawn, 'localPlayerState')
    if not U.valid(ps) then ps = controller and U.field(controller, 'PlayerState') or nil end
    local cdo = StaticFindObject('/Game/Player/BP_Player.Default__BP_Player_C')
    local hpBefore = ps and U.field(ps, 'playerHeal') or nil
    S.log('DIAG nfftest pawn=' .. playersName(pawn) .. ' state=' .. playersName(ps)
        .. ' cdo=' .. playersName(cdo) .. ' hpBefore=' .. tostring(hpBefore)
        .. ' nff=' .. tostring(S.NoFriendlyFire and S.NoFriendlyFire.state().on))
    if not U.valid(cdo) then S.log('DIAG nfftest no attacker CDO'); return end
    local ok, err = pcall(function()
        pawn:F_ServerDamages(10.0, nil, cdo, 0, nil, { X = 0, Y = 0, Z = 0 })
    end)
    S.log('DIAG nfftest call ok=' .. tostring(ok) .. ' err=' .. tostring(err))
    ExecuteWithDelay(200, function()
        ExecuteInGameThread(function()
            local hpAfter = ps and U.field(ps, 'playerHeal') or nil
            S.log('DIAG nfftest hpAfter=' .. tostring(hpAfter) .. ' delta='
                .. tostring(hpBefore and hpAfter and (hpAfter - hpBefore) or '?'))
        end)
    end)
end

local function loadAssetForProbe(spec)
    spec = tostring(spec or ''):match('^%s*(.-)%s*$')
    if spec == '' then return nil, 'empty asset name' end
    local ok, obj = pcall(StaticFindObject, spec)
    if ok and U.valid(obj) then return obj end
    if type(LoadAsset) == 'function' then
        local okLoad, loadErr = pcall(LoadAsset, spec)
        if okLoad then
            ok, obj = pcall(StaticFindObject, spec)
            if ok and U.valid(obj) then return obj end
        else
            return nil, 'LoadAsset error: ' .. tostring(loadErr)
        end
    end
    if not spec:find('[/%.]', 1) then
        local found
        pcall(function()
            ForEachUObject(function(candidate)
                if found then return end
                local okName, name = pcall(function() return candidate:GetFullName() end)
                if okName and type(name) == 'string' then
                    local last = tostring(name:match('([^%.]+)$') or name):lower()
                    if last == spec:lower() or name:lower():find(spec:lower(), 1, true) then
                        found = candidate
                    end
                end
            end)
        end)
        if U.valid(found) then return found end
    end
    return nil, 'object not found'
end

local function objProbeCommand(arg)
    local spec, keywords = tostring(arg or ''):match('^([^:]+):?(.*)$')
    if not spec or spec == '' then
        S.log('DIAG objprobe usage: objprobe:<path|name>[:keywords]')
        return
    end
    local obj, err = loadAssetForProbe(spec)
    if not U.valid(obj) then
        S.log('DIAG objprobe[' .. tostring(arg) .. '] not found: ' .. tostring(err or ''))
        return
    end
    local classObject
    pcall(function() classObject = obj:GetClass() end)
    if not U.valid(classObject) then
        S.log('DIAG objprobe[' .. spec .. '] class unavailable')
        return
    end
    local className = U.text(classObject:GetFullName())
    S.log('DIAG objprobe ' .. spec .. ' class=' .. className .. ' full=' .. U.text(obj:GetFullName()))
    if className:find('DataTable', 1, true) then
        for _, fnName in ipairs({ 'GetRowNames', 'GetRowNamesArray' }) do
            local ok, result = pcall(function() return obj[fnName](obj) end)
            if ok and result ~= nil then
                local names = {}
                pcall(function()
                    U.each(result, function(value)
                        if #names < 220 then names[#names + 1] = U.text(value) end
                    end)
                end)
                if #names == 0 and type(result) == 'table' then
                    for index, value in ipairs(result) do
                        if index <= 220 then names[#names + 1] = U.text(value) end
                    end
                end
                S.log('DIAG objprobe ' .. fnName .. ' count=' .. #names)
                if #names > 0 then logChunks('DIAG row ', names, ' | ', 1100) end
            else
                S.log('DIAG objprobe ' .. fnName .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(result))
            end
        end
        local rowMap = U.field(obj, 'RowMap')
        S.log('DIAG objprobe RowMap type=' .. type(rowMap) .. ' value=' .. describeValue(rowMap))
        if U.usable(rowMap) then
            local rowCount = 0
            pcall(function()
                rowMap:ForEach(function(key, value)
                    rowCount = rowCount + 1
                    if rowCount <= 200 then
                        S.log('DIAG rowmap ' .. tostring(U.text(key)) .. ' -> ' .. describeValue(value))
                    end
                end)
            end)
            S.log('DIAG objprobe RowMap entries=' .. rowCount)
        end
    end
    local props = classPropertyList(classObject, keywords ~= '' and keywords or nil)
    local parts = {}
    for _, prop in ipairs(props) do
        local value = probeValueText(obj, prop.name)
        if value ~= nil then
            parts[#parts + 1] = prop.name .. (prop.typeName ~= '' and (':' .. prop.typeName) or '') .. '=' .. value
        end
    end
    S.log('DIAG objprobe values (' .. #parts .. ')')
    logChunks('DIAG objprobe val ', parts, ' | ', 1100)
end

local function dumpProbeObject(object, label, keywords)
    if not U.valid(object) then
        S.log('DIAG ' .. label .. ' invalid object')
        return
    end
    local classObject
    pcall(function() classObject = object:GetClass() end)
    local className = U.valid(classObject) and U.text(classObject:GetFullName()) or '?'
    S.log('DIAG ' .. label .. ' class=' .. className
        .. ' target=' .. U.text(object:GetFullName()))
    local isStruct = className:find('UserDefinedStruct', 1, true) ~= nil
        or className:find('ScriptStruct', 1, true) ~= nil
    local props
    if isStruct then
        props = collectProperties({ object }, keywords)
        if #props == 0 and U.valid(classObject) then props = classPropertyList(classObject, keywords) end
    elseif U.valid(classObject) then
        props = classPropertyList(classObject, keywords)
    else
        props = {}
    end
    local parts = {}
    for _, prop in ipairs(props) do
        local value = probeValueText(object, prop.name)
        if value ~= nil then
            parts[#parts + 1] = prop.name .. (prop.typeName ~= '' and (':' .. prop.typeName) or '') .. '=' .. value
        end
    end
    S.log('DIAG ' .. label .. ' values (' .. #parts .. ')')
    logChunks('DIAG ' .. label .. ' val ', parts, ' | ', 1100)
end

local function objRowCommand(arg)
    local spec, rowList = tostring(arg or ''):match('^([^:]+):(.+)$')
    if not spec or not rowList then
        S.log('DIAG objrow usage: objrow:<datatable-path>:<row1,row2,...>')
        return
    end
    local obj, err = loadAssetForProbe(spec)
    if not U.valid(obj) then
        S.log('DIAG objrow[' .. tostring(arg) .. '] table not found: ' .. tostring(err or ''))
        return
    end
    S.log('DIAG objrow table=' .. U.text(obj:GetFullName()))
    for raw in rowList:gmatch('[^,]+') do
        local rowName = raw:match('^%s*(.-)%s*$')
        if rowName ~= '' then
            local found, result = false, nil
            local okRow, value = pcall(function() return obj:FindRow(rowName) end)
            if okRow and value ~= nil then
                found, result = true, value
                S.log('DIAG objrow ' .. rowName .. ' via FindRow(string)')
            else
                S.log('DIAG objrow ' .. rowName .. ' FindRow ok=' .. tostring(okRow)
                    .. ' err=' .. tostring(value))
            end
            if found then
                local unwrapped = U.unwrap(result)
                S.log('DIAG objrow ' .. rowName .. ' type=' .. type(unwrapped) .. ' valid=' .. tostring(U.valid(unwrapped)))
                if type(unwrapped) == 'table' then
                    local parts = {}
                    for key, value in pairs(unwrapped) do
                        if type(key) == 'string' and not tostring(key):find('^%d+$') then
                            local kind = type(value)
                            if kind == 'number' or kind == 'boolean' or kind == 'string' then
                                parts[#parts + 1] = key .. '=' .. tostring(value)
                            elseif U.valid(value) then
                                parts[#parts + 1] = key .. '=OBJ:' .. U.text(value:GetFullName())
                            end
                        end
                    end
                    table.sort(parts)
                    logChunks('DIAG objrow val ', parts, ' | ', 1100)
                else
                    dumpProbeObject(unwrapped, 'objrow ' .. rowName, nil)
                end
            end
        end
    end
end

local function objCallCommand(arg)
    local objPath, methodName, argText = tostring(arg or ''):match('^([^:]+):([%w_]+):?(.*)$')
    if not objPath or not methodName or methodName == '' then
        S.log('DIAG objcall usage: objcall:<path>:<method>[:args]')
        return
    end
    local obj, err = loadAssetForProbe(objPath)
    if not U.valid(obj) then
        S.log('DIAG objcall[' .. tostring(arg) .. '] object not found: ' .. tostring(err or ''))
        return
    end
    local okRaw, fn = pcall(function() return obj[methodName] end)
    if not okRaw or fn == nil or tostring(fn):match('^TrivialObject:') then
        S.log('DIAG objcall ' .. objPath .. '.' .. methodName .. ' not callable type=' .. type(fn)
            .. ' value=' .. tostring(fn))
        return
    end
    local args = parseCallArgs(argText or '')
    local unpackFn = table.unpack or unpack
    local results = { pcall(fn, obj, unpackFn(args)) }
    local ok = results[1]
    S.log('DIAG objcall ' .. objPath .. '.' .. methodName .. ' ok=' .. tostring(ok)
        .. ' result=' .. describeValue(results[2]))
    if ok and U.valid(results[2]) then dumpProbeObject(results[2], 'objcall result', nil) end
end

local function uobjFindCommand(substr)
    local needle = tostring(substr or ''):lower()
    local items, total = {}, 0
    pcall(function()
        ForEachUObject(function(object)
            total = total + 1
            local ok, name = pcall(function() return object:GetFullName() end)
            if ok and type(name) == 'string' and (needle == '' or name:lower():find(needle, 1, true)) then
                if #items < 200 then items[#items + 1] = name end
            end
        end)
    end)
    table.sort(items)
    S.log('DIAG uobjfind[' .. tostring(substr) .. '] matched=' .. #items .. ' total=' .. total)
    logChunks('DIAG uobj ', items, ' | ', 1100)
end

local function newModsState()
    local names = { 'Speedometer', 'AutoBhop', 'AimFov', 'AutoGrab', 'MoreEnemies', 'MorePlayers',
        'DataTweaks', 'WeaponShop', 'DebugReport' }
    for _, name in ipairs(names) do
        local module = S[name]
        if module == nil then
            S.log('NEWSTATE ' .. name .. ' missing')
        elseif type(module.state) ~= 'function' then
            S.log('NEWSTATE ' .. name .. ' no state function')
        else
            local ok, st = pcall(module.state)
            if not ok or type(st) ~= 'table' then
                S.log('NEWSTATE ' .. name .. ' error=' .. tostring(st))
            else
                local parts = {}
                for key, value in pairs(st) do
                    local kind = type(value)
                    if kind == 'boolean' or kind == 'number' or kind == 'string' then
                        parts[#parts + 1] = tostring(key) .. '=' .. tostring(value)
                    elseif kind == 'table' then
                        local inner = {}
                        for k2, v2 in pairs(value) do
                            if type(v2) == 'boolean' or type(v2) == 'number' or type(v2) == 'string' then
                                inner[#inner + 1] = tostring(k2) .. '=' .. tostring(v2)
                            end
                        end
                        table.sort(inner)
                        parts[#parts + 1] = tostring(key) .. '{' .. table.concat(inner, ',') .. '}'
                    end
                end
                table.sort(parts)
                S.log('NEWSTATE ' .. name .. ' ' .. table.concat(parts, ' '))
            end
        end
    end
end

local function enemyProbeCommand(arg)
    local sub, rest = tostring(arg or ''):match('^([%w_]+):?(.*)$')
    sub = sub or 'list'
    local function rawVal(v)
        if v == nil then return 'nil' end
        local kind = type(v)
        if kind == 'number' or kind == 'boolean' or kind == 'string' then return kind .. ':' .. tostring(v) end
        local okValid, isValid = pcall(function() return v:IsValid() end)
        local okName, full = pcall(function() return v:GetFullName() end)
        local okStr, str = pcall(function() return v:ToString() end)
        return kind .. '{valid=' .. tostring(okValid and isValid)
            .. ',name=' .. tostring(okName and full or 'ERR')
            .. ',str=' .. tostring(okStr and str or 'ERR')
            .. ',tostring=' .. tostring(tostring(v)) .. '}'
    end
    local function fieldRaw(obj, key)
        local ok, v = pcall(function() return obj[key] end)
        if not ok then return 'ERR:' .. tostring(v) end
        return rawVal(U.unwrap(v))
    end
    local function arrayVals(arr)
        if arr == nil then return 'nil' end
        local vals = {}
        pcall(function()
            if U.field(arr, 'ForEach') then
                arr:ForEach(function(index, value) vals[#vals + 1] = tostring(U.unwrap(value)) end)
            elseif type(arr) == 'table' then
                for _, value in ipairs(arr) do vals[#vals + 1] = tostring(U.unwrap(value)) end
            end
        end)
        return '[' .. table.concat(vals, ',') .. ']'
    end
    local targetSpec = (sub == 'raw' or sub == 'clear' or sub == 'types') and rest ~= '' and rest or nil
    if targetSpec then
        local object, short, err = resolveTarget(targetSpec)
        if not U.valid(object) then
            S.log('DIAG enemyprobe target not found: ' .. tostring(targetSpec) .. ' ' .. tostring(err))
            return
        end
        S.log('DIAG enemyprobe ' .. sub .. ' ' .. tostring(short) .. ' ' .. U.text(object:GetFullName()))
        if sub == 'raw' then
            for _, key in ipairs({ 'attackTarget', 'followTarget', 'localHitPlayer', 'detectRadius',
                'detectRadiusCached', 'aiState', 'isAiStarted', 'isFrozen', 'CustomTimeDilation',
                'attackTargetTypes', 'rotateToAttackTarget', 'isFocusingPriorityTarget' }) do
                S.log('DIAG enemyprobe ' .. key .. '=' .. fieldRaw(object, key))
            end
        elseif sub == 'clear' then
            S.log('DIAG enemyprobe before attackTarget=' .. fieldRaw(object, 'attackTarget'))
            local ok1, err1 = pcall(function() object.attackTarget = nil end)
            S.log('DIAG enemyprobe directNil ok=' .. tostring(ok1) .. ' err=' .. tostring(err1)
                .. ' after=' .. fieldRaw(object, 'attackTarget'))
            local ok2, err2 = pcall(function() object:F_SetAttackTarget(nil) end)
            S.log('DIAG enemyprobe setterNil ok=' .. tostring(ok2) .. ' err=' .. tostring(err2)
                .. ' after=' .. fieldRaw(object, 'attackTarget'))
            v04Once(800, function()
                if U.valid(object) then
                    S.log('DIAG enemyprobe clear@800 attackTarget=' .. fieldRaw(object, 'attackTarget')
                        .. ' radius=' .. tostring(U.field(object, 'detectRadius'))
                        .. ' cached=' .. tostring(U.field(object, 'detectRadiusCached'))
                        .. ' types=' .. arrayVals(U.field(object, 'attackTargetTypes')))
                end
            end)
        elseif sub == 'types' then
            local arr = U.field(object, 'attackTargetTypes')
            S.log('DIAG enemyprobe types type=' .. type(arr) .. ' raw=' .. rawVal(arr)
                .. ' vals=' .. arrayVals(arr))
            local originals = {}
            pcall(function()
                if U.field(arr, 'ForEach') then
                    arr:ForEach(function(_, v) originals[#originals + 1] = U.unwrap(v) end)
                elseif type(arr) == 'table' then
                    for _, v in ipairs(arr) do originals[#originals + 1] = U.unwrap(v) end
                end
            end)
            local ok1, err1 = pcall(function() object.attackTargetTypes = {} end)
            S.log('DIAG enemyprobe emptyAssign ok=' .. tostring(ok1) .. ' err=' .. tostring(err1)
                .. ' vals=' .. arrayVals(U.field(object, 'attackTargetTypes')))
            local ok2, err2 = pcall(function() object.attackTargetTypes = originals end)
            S.log('DIAG enemyprobe restoreAssign ok=' .. tostring(ok2) .. ' err=' .. tostring(err2)
                .. ' vals=' .. arrayVals(U.field(object, 'attackTargetTypes')))
        end
        return
    end
    local pawn = v03Pawn()
    local pLoc
    if U.valid(pawn) then
        local ok, p = pcall(function() return pawn:K2_GetActorLocation() end)
        if ok then pLoc = p end
    end
    local px, py, pz = v04Point(pLoc)
    local seen, entries = {}, {}
    for _, cls in ipairs({ 'BP_Enemy_C', 'BP_Enemy_TrainingTarget_C' }) do
        for _, actor in ipairs(FindAllOf(cls) or {}) do
            if U.valid(actor) then
                local full = U.text(actor:GetFullName())
                if not seen[full] and not full:find('Default__', 1, true) then
                    seen[full] = true
                    local dist = 999999
                    local okL, loc = pcall(function() return actor:K2_GetActorLocation() end)
                    if okL then
                        local x, y, z = v04Point(loc)
                        if x and px then
                            local dx, dy, dz = x - px, y - py, z - pz
                            dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                        end
                    end
                    entries[#entries + 1] = { actor = actor, full = full, dist = dist }
                end
            end
        end
    end
    table.sort(entries, function(a, b) return a.dist < b.dist end)
    S.log('DIAG enemyprobe list count=' .. #entries
        .. ' pawn=' .. (U.valid(pawn) and U.text(pawn:GetFullName()) or 'invalid'))
    local limit = tonumber(rest) or 15
    for i, e in ipairs(entries) do
        if i > limit then break end
        local a = e.actor
        S.log(string.format('DIAG enemyprobe #%d %s dist=%.0f target=%s types=%s radius=%s cached=%s ai=%s started=%s frozen=%s ctd=%s focus=%s',
            i, e.full, e.dist,
            fieldRaw(a, 'attackTarget'),
            arrayVals(U.field(a, 'attackTargetTypes')),
            tostring(U.field(a, 'detectRadius')), tostring(U.field(a, 'detectRadiusCached')),
            tostring(U.field(a, 'aiState')), tostring(U.field(a, 'isAiStarted')),
            tostring(U.field(a, 'isFrozen')), tostring(U.field(a, 'CustomTimeDilation')),
            tostring(U.field(a, 'isFocusingPriorityTarget'))))
    end
end

local function runCommand(command)
    if command == nil or command == '' then return end
    S.log('DevTest command: ' .. command)
    if command == 'fastboot' then DevBridge.startFastBoot(); return end
    if command:match('^fastboot:(%d+)$') then DevBridge.startFastBoot(tonumber(command:match('^fastboot:(%d+)$'))); return end
    if command == 'fastsaloon' then DevBridge.startFastSaloon(); return end
    if command:match('^fastsaloon:(%d+)$') then DevBridge.startFastSaloon(tonumber(command:match('^fastsaloon:(%d+)$'))); return end
    if command == 'fastmission' then DevBridge.startFastMission(); return end
    if command:match('^fastmission:(.+)$') then
        local arg = command:match('^fastmission:(.+)$')
        local num = tonumber(arg)
        if num then DevBridge.startFastMission(num) else DevBridge.startFastMission(nil, arg) end
        return
    end
    if command:match('^uiwidgets:(.+)$') then DevBridge.uiWidgetsCommand(command:match('^uiwidgets:(.+)$')); return end
    if command:match('^uiclick:(.+)$') then DevBridge.uiClickCommand(command:match('^uiclick:(.+)$')); return end
    if command:match('^uiinvoke:(.+)$') then DevBridge.uiInvokeCommand(command:match('^uiinvoke:(.+)$')); return end
    if command == 'jpprobe' then jetpackProbeCommand(); return end
    if command == 'modstate' then importedModStateCommand(); return end
    if command == 'hattest' then explodingHatTestCommand(nil); return end
    if command:match('^hattest:(%w+)$') then explodingHatTestCommand(command:match('^hattest:(%w+)$')); return end
    if command == 'jetpacktest' then jetpackTestCommand(); return end
    if command == 'spawntarget' then spawnTargetCommand(); return end
    if command == 'spawnhat' then spawnHatCommand(nil); return end
    if command:match('^spawnhat:(%w+)$') then spawnHatCommand(command:match('^spawnhat:(%w+)$')); return end
    if command == 'nfftest' then noFriendlyFireTestCommand(); return end
    if command == 'open' then S.openMenu()
    elseif command == 'close' then S.closeMenu()
    elseif command == 'diagnose' then S.diagnose()
    elseif command == 'uiinfo' then uiInfo()
    elseif command == 'hudtext' then hudText()
    elseif command == 'gsupd' then gameStateUpdate()
    elseif command == 'mouseinfo' then
        local mouse = S.renderer and S.renderer.mouse
        if mouse then
            local info = mouse:debugInfo()
            S.log('DIAG mouse: routes=' .. tostring(info.routes) .. ' buttons=' .. tostring(info.buttonCount)
                .. ' active=' .. tostring(info.active) .. ' hook=' .. tostring(info.hook))
        else
            S.log('DIAG mouse unavailable')
        end
    elseif command:match('^trigger:(.+)$') then
        local id = command:match('^trigger:(.+)$')
        local mouse = S.renderer and S.renderer.mouse
        local ok, err = false, 'mouse unavailable'
        if mouse then ok, err = mouse:trigger(id) end
        S.log('DIAG trigger id=' .. id .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err))
    elseif command:match('^fnparams:(%w+):([%w_]+)$') then
        local kind, functionName = command:match('^fnparams:(%w+):([%w_]+)$')
        functionParams(kind, functionName)
    elseif command:match('^statsinfo$') then
        logClass(liveInstance('UI_Equipment_PlayerStats_C'), 'statsLive', nil, nil)
    elseif command == 'read' then
        local data, err = S.Economy.read()
        S.log('DevTest read: ' .. (data and ('gold=' .. data.gold .. ' souls=' .. data.souls) or tostring(err)))
    elseif command == 'hudrefresh' then
        local data, err = S.Economy.read()
        if not data then S.log('DevTest hudrefresh: ' .. tostring(err))
        else
            local ok, info = S.Hud.refresh(data.gold, data.souls)
            S.log('DevTest hudrefresh ok=' .. tostring(ok) .. ' info='
                .. (type(info) == 'table' and ('widgets=' .. info.widgetCount .. ' calls=' .. info.refreshCalls
                    .. ' directText=' .. info.directText) or tostring(info)))
        end
    elseif command == 'fcam' then freecamInfo()
    elseif command == 'freecamfuncs' then freecamNamedFunctions()
    elseif command == 'camnopost' then camNoPost()
    elseif command:match('^camfocus:(%d+)$') then camFocus(tonumber(command:match(':(%d+)$')))
    elseif command == 'visinfo' then visibilityInfo()
    elseif command:match('^zorder:(%d+)$') then setZOrder(tonumber(command:match(':(%d+)$')))
    elseif command == 'geom' then geometryInfo()
    elseif command == 'buttonhook' then installButtonHooks()
    elseif command:match('^visall:(%d+)$') then setAllVisibility(tonumber(command:match(':(%d+)$')))
    elseif command == 'inputtext' then inputText()
    elseif command:match('^classes:(.+)$') then listClasses(command:match('^classes:(.+)$'))
    elseif command == 'coords' then mouseCoordinates()
    elseif command == 'uistate' then uiState()
    elseif command == 'menuvalues' then menuValues()
    elseif command == 'buttonparams' then buttonFunctionParams()
    elseif command == 'mouseprobe' then startMouseProbe()
    elseif command == 'nativecall' then nativeCall()
    elseif command == 'mousebindprobe' then mouseBindProbe()
    elseif command == 'keyprobe' then keyProbe()
    elseif command == 'pawninfo' then pawnInfo()
    elseif command:match('^bindhidebroadcast:(.+)$') then bindHide(command:match('^bindhidebroadcast:(.+)$'), true)
    elseif command:match('^bindhide:(.+)$') then bindHide(command:match('^bindhide:(.+)$'), false)
    elseif command:match('^focusfield:(%w+)$') then focusField(command:match('^focusfield:(%w+)$'))
    elseif command == 'hooktest' then hookTest()
    elseif command == 'nativetest' then installNativeClickTest()
    elseif command == 'tickprobe' then installTickProbe()
    elseif command == 'geofields' then geometryFieldsAll()
    elseif command == 'fcclass' then freecamClassInfo()
    elseif command == 'playerstats' then playerStatsInfo()
    elseif command == 'pcminfo' then pcmInfo()
    elseif command == 'pcmclass' then pcmClassInfo()
    elseif command == 'playerclass' then playerClassInfo()
    elseif command == 'guardoff' then
        S.Noclip.testDisableExitGuard = true
        S.log('DevTest exit guard disabled')
    elseif command == 'guardon' then
        S.Noclip.testDisableExitGuard = false
        S.log('DevTest exit guard enabled')
    elseif command:match('^pcmfov:([%d%.]+)$') then pcmFovCommand(tonumber(command:match(':(.+)$')))
    elseif command:match('^pcmdefault:([%d%.]+)$') then pcmDefaultFov(tonumber(command:match(':(.+)$')))
    elseif command:match('^playercamfov:([%d%.]+)$') then playerCameraFov(tonumber(command:match(':(.+)$')), false)
    elseif command:match('^playercamfovm:([%d%.]+)$') then playerCameraFov(tonumber(command:match(':(.+)$')), true)
    elseif command:match('^forceplayerfov:([%d%.]+):([%d%.]+)$') then
        local seconds, value = command:match('^forceplayerfov:([%d%.]+):([%d%.]+)$')
        forcePlayerCameraFov(tonumber(seconds), tonumber(value))
    elseif command == 'camcomponents' then cameraComponents()
    elseif command:match('^camwatch:(%d+)$') then cameraWatch(tonumber(command:match(':(%d+)$')))
    elseif command == 'pcinfo' then controllerInfo()
    elseif command == 'inputmaps' then inputMaps()
    elseif command == 'fcloc' then freecamLocation()
    elseif command == 'btninfo' then
        local mouse = S.renderer and S.renderer.mouse
        local entry = mouse and mouse.buttons['toggleNoclip']
        if entry then
            logClass(entry.button, 'btn', 'visibility,click,focus,enabled,hit,render', 'slate,click,press,release,mouse,hit')
            logClass(entry.host, 'btnHost', 'visibility,click,enabled,focus', 'click,mouse')
            logClass(S.renderer.host, 'panelHost', 'visibility,click,enabled,focus', 'click,mouse,focus')
        end
    elseif command == 'noclip' then
        S.action('toggleNoclip')
        if S.visible then S.renderMenu() end
        S.log('DevTest noclip active=' .. tostring(S.Noclip.isActive()) .. ' message=' .. tostring(S.message))
    elseif command:match('^clickraw:(.+)$') then
        clickButton(command:match('^clickraw:(.+)$'), true)
    elseif command:match('^click:(.+)$') then
        clickButton(command:match('^click:(.+)$'), false)
    elseif command:match('^call:(%w+):([%w_]+)$') then
        local kind, functionName = command:match('^call:(%w+):([%w_]+)$')
        callFirst(kind, functionName)
    elseif command:match('^presetGold:%d+$') then
        S.action('presetGold', tonumber(command:match(':(%d+)$')))
        if S.visible then S.renderMenu() end
        S.log('DevTest presetGold message=' .. tostring(S.message))
    elseif command:match('^presetSouls:%d+$') then
        S.action('presetSouls', tonumber(command:match(':(%d+)$')))
        if S.visible then S.renderMenu() end
        S.log('DevTest presetSouls message=' .. tostring(S.message))
    elseif command == 'forceShift:true' then
        S.Noclip.testForceShift = true
        S.log('DevTest forced Shift boost ON')
    elseif command == 'forceShift:false' then
        S.Noclip.testForceShift = false
        S.log('DevTest forced Shift boost OFF')
    elseif command:match('^findclass:(.*)$') then
        findClassCommand(command:match('^findclass:(.*)$'))
    elseif command:match('^classinfo:(.+)$') then
        classInfoCommand(command:match('^classinfo:(.+)$'))
    elseif command:match('^instinfo:(.+)$') then
        instanceInfoCommand(command:match('^instinfo:(.+)$'))
    elseif command:match('^enemyprobe:(.+)$') then
        enemyProbeCommand(command:match('^enemyprobe:(.+)$'))
    elseif command:match('^actors:(.*)$') then
        actorsCommand(command:match('^actors:(.*)$'))
    elseif command:match('^cdoinfo:(.+)$') then
        cdoInfoCommand(command:match('^cdoinfo:(.+)$'))
    elseif command:match('^arradump:(.+)$') then
        arrayDumpCommand(command:match('^arradump:(.+)$'))
    elseif command == 'apiprobe' then
        apiProbe()
    elseif command == 'invdump' then
        inventoryDump()
    elseif command:match('^setprop:(.+)$') then
        setPropCommand(command:match('^setprop:(.+)$'))
    elseif command:match('^fninfo:(.+)$') then
        fnInfoCommand(command:match('^fninfo:(.+)$'))
    elseif command:match('^callfn:(.+)$') then
        callFnCommand(command:match('^callfn:(.+)$'))
    elseif command == 'state' then
        stateCommand()
    elseif command == 'invrefresh' then
        invRefreshCommand()
    elseif command:match('^fntype:(.+)$') then
        fnTypeCommand(command:match('^fntype:(.+)$'))
    elseif command == 'espstate' then
        espStateCommand()
    elseif command:match('^devsetrow:(.+)$') then
        devSetRowCommand(command:match('^devsetrow:(.+)$'))
    elseif command:match('^tab:([%w_]+)$') then
        local id = command:match('^tab:([%w_]+)$')
        S.action('tab', id)
        if S.visible then S.renderMenu() end
        S.log('DevTest tab activeTab=' .. tostring(S.activeTab))
    elseif command:match('^cheat:([%w_]+)$') then
        runAfterAction('cheat ' .. command:match('^cheat:([%w_]+)$'), 'toggleCheat', command:match('^cheat:([%w_]+)$'))
    elseif command:match('^cheatact:([%w_]+)$') then
        runAfterAction('cheatact ' .. command:match('^cheatact:([%w_]+)$'), 'cheatAction', command:match('^cheatact:([%w_]+)$'))
    elseif command:match('^cheatadj:([%w_]+):(.+)$') then
        local key, deltaText = command:match('^cheatadj:([%w_]+):(.+)$')
        local delta = tonumber(deltaText)
        if delta then
            runAfterAction('cheatadj ' .. key .. ' ' .. deltaText, 'cheatAdjust', { key = key, delta = delta })
        else
            S.log('DevTest cheatadj invalid delta: ' .. tostring(deltaText))
        end
    elseif command:match('^cheatreset:([%w_]+)$') then
        local key = command:match('^cheatreset:([%w_]+)$')
        runAfterAction('cheatreset ' .. key, 'cheatReset', key)
    elseif command == 'resetcheats' then
        runAfterAction('resetcheats', 'resetCheats', nil)
    elseif command:match('^paramprobe:(%w+)$') then
        local mode = command:match('^paramprobe:(%w+)$')
        local gs = FindFirstOf('BP_GameState_C')
        local arr = U.field(gs, 'PlayerArray')
        S.log('PPROBE mode=' .. mode .. ' arr=' .. type(arr) .. ' ' .. tostring(arr))
        if mode == 'tostring' then
            pcall(function()
                arr:ForEach(function(i, v)
                    local ok, d = pcall(tostring, v)
                    S.log('PPROBE tostring#' .. tostring(i) .. ' ok=' .. tostring(ok) .. ' d=' .. tostring(d))
                end)
            end)
            S.log('PPROBE tostring done')
        elseif mode == 'arrayget' then
            local okN, n = pcall(function() return arr:Num() end)
            S.log('PPROBE Num ok=' .. tostring(okN) .. ' n=' .. tostring(n))
            local okS, s = pcall(function() return arr.Size end)
            S.log('PPROBE Size ok=' .. tostring(okS) .. ' v=' .. tostring(s))
            local okG, g = pcall(function() return arr:Get(0) end)
            S.log('PPROBE Get(0) ok=' .. tostring(okG) .. ' type=' .. type(g) .. ' tostring=' .. tostring(g))
            local okG1, g1 = pcall(function() return arr:Get(1) end)
            S.log('PPROBE Get(1) ok=' .. tostring(okG1) .. ' type=' .. type(g1) .. ' tostring=' .. tostring(g1))
            local okA, a = pcall(function() return arr:GetArray() end)
            S.log('PPROBE GetArray ok=' .. tostring(okA) .. ' type=' .. type(a) .. ' tostring=' .. tostring(a))
            local okI, item = pcall(function() return arr[0] end)
            S.log('PPROBE index0 ok=' .. tostring(okI) .. ' type=' .. type(item) .. ' tostring=' .. tostring(item))
        elseif mode == 'get' then
            pcall(function()
                arr:ForEach(function(i, v)
                    S.log('PPROBE get step i=' .. tostring(i) .. ' raw=' .. tostring(v))
                    local ok, x = pcall(function() return v:get() end)
                    S.log('PPROBE get ok=' .. tostring(ok) .. ' type=' .. type(x) .. ' tostring=' .. tostring(x))
                end)
            end)
            S.log('PPROBE get done')
        elseif mode == 'valid' then
            local count = 0
            pcall(function()
                arr:ForEach(function(i, v)
                    if count >= 1 then return end
                    count = count + 1
                    local ok, x = pcall(U.valid, v)
                    S.log('PPROBE valid ok=' .. tostring(ok) .. ' x=' .. tostring(x))
                end)
            end)
            S.log('PPROBE valid done count=' .. count)
        elseif mode == 'methods' then
            local count = 0
            pcall(function()
                arr:ForEach(function(i, v)
                    if count >= 1 then return end
                    count = count + 1
                    S.log('PPROBE methods start raw=' .. tostring(v))
                    local okG, g = pcall(function() return v:GetFullName() end)
                    S.log('PPROBE GetFullName ok=' .. tostring(okG) .. ' val=' .. tostring(g))
                    local okN, nm = pcall(function() return v:GetPlayerName() end)
                    S.log('PPROBE GetPlayerName ok=' .. tostring(okN) .. ' val=' .. tostring(nm))
                end)
            end)
            S.log('PPROBE methods done count=' .. count)
        elseif mode == 'field' then
            local count = 0
            pcall(function()
                arr:ForEach(function(i, v)
                    if count >= 1 then return end
                    count = count + 1
                    local okF, f = pcall(function() return U.field(v, 'playerHeal') end)
                    S.log('PPROBE field playerHeal ok=' .. tostring(okF) .. ' val=' .. tostring(f))
                end)
            end)
            S.log('PPROBE field done count=' .. count)
        end
    elseif command:match('^bullets:(%w+)$') then
        runAfterAction('bullets', 'explosiveBulletsMode', command:match('^bullets:(%w+)$'))
    elseif command == 'playerarrayprobe' then
        S.log('PARPROBE start')
        local gs = FindFirstOf('BP_GameState_C')
        S.log('PARPROBE gs=' .. tostring(U.valid(gs)))
        local arr = U.field(gs, 'PlayerArray')
        S.log('PARPROBE arr type=' .. type(arr) .. ' tostring=' .. tostring(arr))
        local n = 0
        local ok, err = pcall(function()
            arr:ForEach(function(i, v)
                n = n + 1
                if n <= 4 then
                    local okT, ts = pcall(tostring, v)
                    S.log('PARPROBE raw#' .. n .. ' i=' .. tostring(i) .. ' type=' .. type(v)
                        .. ' tostring=' .. tostring(okT and ts or '?'))
                    local okU, u = pcall(U.unwrap, v)
                    local okUD, ud = pcall(tostring, u)
                    S.log('PARPROBE unwrap#' .. n .. ' ok=' .. tostring(okU) .. ' same=' .. tostring(okU and rawequal(u, v))
                        .. ' type=' .. type(u) .. ' tostring=' .. tostring(okUD and ud or '?'))
                end
            end)
        end)
        S.log('PARPROBE done n=' .. n .. ' ok=' .. tostring(ok) .. ' err=' .. tostring(err))
    elseif command == 'playerarraymethods' then
        local gs = FindFirstOf('BP_GameState_C')
        local arr = U.field(gs, 'PlayerArray')
        local n = 0
        pcall(function()
            arr:ForEach(function(i, v)
                if n > 0 then return end
                n = n + 1
                local u = U.unwrap(v)
                S.log('PARM start type=' .. type(u) .. ' tostring=' .. tostring(u))
                local okV, vv = pcall(U.valid, u)
                S.log('PARM valid ok=' .. tostring(okV) .. ' val=' .. tostring(vv))
                if okV and vv then
                    local okG, g = pcall(function() return u:GetFullName() end)
                    S.log('PARM GetFullName ok=' .. tostring(okG) .. ' val=' .. tostring(g))
                    local okN, nm = pcall(function() return u:GetPlayerName() end)
                    S.log('PARM GetPlayerName ok=' .. tostring(okN) .. ' val=' .. tostring(nm))
                    local okP, pw = pcall(function() return u:GetPawn() end)
                    S.log('PARM GetPawn ok=' .. tostring(okP) .. ' val=' .. tostring(pw))
                    local okH, heal = pcall(function() return U.field(u, 'playerHeal') end)
                    S.log('PARM playerHeal ok=' .. tostring(okH) .. ' val=' .. tostring(heal))
                end
            end)
        end)
        S.log('PARM done n=' .. n)
    elseif command == 'jumpinfo' then
        local st = S.Noclip.state()
        local pawn = st.pawn
        S.log('JUMP pawn=' .. tostring(U.valid(pawn) and U.text(pawn:GetFullName()) or 'nil'))
        if U.valid(pawn) then
            local okZ, zloc = pcall(function() return pawn:K2_GetActorLocation() end)
            if okZ and type(zloc) == 'table' then
                S.log(string.format('JUMP pos=(%.1f, %.1f, %.1f)', tonumber(zloc.X) or 0, tonumber(zloc.Y) or 0, tonumber(zloc.Z) or 0))
            end
            for _, f in ipairs({ 'jumpsLeft', 'currentDashLeft', 'maxDash', 'JumpMaxCount',
                'JumpCurrentCount', 'JumpMaxHoldTime', 'bPressedJump', 'bWasJumping', 'buffJump',
                'jumpCount', 'extraJumps', 'maxJumps', 'canJump' }) do
                local ok, v = pcall(function() return U.field(pawn, f) end)
                if ok and v ~= nil then S.log('JUMP pawn.' .. f .. '=' .. tostring(v) .. ' type=' .. type(v)) end
            end
            local mv = U.field(pawn, 'CharacterMovement')
            if U.valid(mv) then
                for _, f in ipairs({ 'JumpZVelocity', 'GravityScale', 'JumpOffJumpZFactor', 'AirControl',
                    'MovementMode', 'CustomMovementMode', 'MaxWalkSpeed' }) do
                    local ok, v = pcall(function() return U.field(mv, f) end)
                    if ok and v ~= nil then S.log('JUMP move.' .. f .. '=' .. tostring(v)) end
                end
            end
            local names = {}
            pcall(function()
                local cls = pawn:GetClass()
                while cls and U.valid(cls) do
                    cls:ForEachFunction(function(fn)
                        local okN, n = pcall(function() return U.text(fn:GetFullName()) end)
                        if okN then
                            local short = n:match('([^:%.]+)$') or n
                            if short:lower():find('jump', 1, true) then names[#names + 1] = short end
                        end
                    end)
                    cls = cls:GetSuperStruct()
                end
            end)
            S.log('JUMP pawn jump-functions=' .. table.concat(names, ','))
        end
        local ps = st.playerState
        if U.valid(ps) then
            for _, f in ipairs({ 'jumpsLeft', 'currentDashLeft', 'maxDash' }) do
                local ok, v = pcall(function() return U.field(ps, f) end)
                if ok and v ~= nil then S.log('JUMP ps.' .. f .. '=' .. tostring(v) .. ' type=' .. type(v)) end
            end
        end
    elseif command == 'camprobe:start' then
        if S._camProbe then pcall(CancelDelayedAction, S._camProbe); S._camProbe = nil end
        local started = os.clock()
        S.log('CAMPROBE start')
        local handle
        handle = LoopInGameThreadWithDelay(60, function()
            if S._camProbe ~= handle then return end
            local now = os.clock() - started
            local ok, err = pcall(function()
                local st = S.Noclip.state()
                local controller = st.controller
                local pawn = st.pawn
                local parts = {}
                parts[#parts + 1] = string.format('t=%.2f', now)
                local pn = 'nil'
                if U.valid(pawn) then
                    pn = U.text(pawn:GetFullName()):match('([^%.]+)$') or '?'
                end
                parts[#parts + 1] = 'pawn=' .. pn
                parts[#parts + 1] = 'fcActive=' .. tostring(st.active)
                local fc = st.freecam
                if U.valid(fc) then
                    local cam = U.field(fc, 'CineCamera')
                    parts[#parts + 1] = string.format('fc.FOV=%s', tostring(U.field(fc, 'FOV')))
                    parts[#parts + 1] = string.format('fcCam.fov=%s focal=%s ppW=%s',
                        tostring(U.field(cam, 'FieldOfView')), tostring(U.field(cam, 'CurrentFocalLength')),
                        tostring(U.field(cam, 'PostProcessBlendWeight')))
                end
                if U.valid(pawn) then
                    local pcam = U.field(pawn, 'CineCamera')
                    if U.valid(pcam) then
                        parts[#parts + 1] = string.format('pawnCam.fov=%s focal=%s ppW=%s',
                            tostring(U.field(pcam, 'FieldOfView')), tostring(U.field(pcam, 'CurrentFocalLength')),
                            tostring(U.field(pcam, 'PostProcessBlendWeight')))
                    end
                end
                if U.valid(controller) then
                    local pcm = U.field(controller, 'PlayerCameraManager')
                    if U.valid(pcm) then
                        local okF, f = pcall(function() return pcm:GetFOVAngle() end)
                        parts[#parts + 1] = 'mgr.FOV=' .. tostring(okF and f or '?')
                    end
                    local okVT, vt = pcall(function() return controller:GetViewTarget() end)
                    local vn = '?'
                    if okVT and U.valid(vt) then vn = U.text(vt:GetFullName()):match('([^%.]+)$') or '?' end
                    parts[#parts + 1] = 'viewTarget=' .. tostring(vn)
                end
                S.log('CAMPROBE ' .. table.concat(parts, ' '))
            end)
            if not ok then S.log('CAMPROBE error=' .. tostring(err)) end
            if now >= 16 then
                S.log('CAMPROBE timeout')
                pcall(CancelDelayedAction, handle)
                S._camProbe = nil
            end
        end)
        S._camProbe = handle
    elseif command == 'camprobe:stop' then
        if S._camProbe then pcall(CancelDelayedAction, S._camProbe); S._camProbe = nil end
        S.log('CAMPROBE stop')
    elseif command:match('^dtrow2:([^:]+):(.+)$') then
        local tableName, rowName = command:match('^dtrow2:([^:]+):(.+)$')
        local found = nil
        for _, obj in ipairs(FindAllOf('DataTable') or {}) do
            if U.valid(obj) then
                local okName, full = pcall(function() return U.text(obj:GetFullName()) end)
                if okName and type(full) == 'string' and full:find(tableName, 1, true) then
                    found = obj
                    break
                end
            end
        end
        if not found then
            S.log('DIAG dtrow2 table not loaded: ' .. tostring(tableName))
        else
            local okFind, row = pcall(function() return found:FindRow(rowName) end)
            if not okFind or row == nil or not U.valid(row) then
                S.log('DIAG dtrow2 row not found: ' .. tostring(rowName))
            else
                local names = {}
                pcall(function()
                    row:ForEachProperty(function(prop)
                        local okName, full = pcall(function() return U.text(prop:GetFullName()) end)
                        if okName and type(full) == 'string' then names[#names + 1] = full end
                    end)
                end)
                S.log('DIAG dtrow2 ' .. tableName .. '.' .. rowName .. ' props(' .. #names .. ')')
                for _, full in ipairs(names) do
                    local pname = full:match('([^:%.]+)$') or full
                    local okVal, value = pcall(function() return row[pname] end)
                    local desc = okVal and describeValue(value) or ('ERR:' .. tostring(value))
                    local rawDesc = ''
                    if okVal and value ~= nil then
                        local okT, rawText = pcall(tostring, value)
                        local okU, inner = pcall(U.unwrap, value)
                        local okI, innerText = pcall(tostring, inner)
                        rawDesc = ' [type=' .. type(value) .. ' tostring=' .. tostring(okT and rawText or '?')
                            .. ' unwrappedType=' .. type(inner) .. ' inner=' .. tostring(okI and innerText or '?') .. ']'
                        for _, key in ipairs({ 'AssetPath', 'ObjectPath', 'AssetName', 'ObjectID' }) do
                            local okF, fv = pcall(function() return value[key] end)
                            local fvText = '?'
                            if okF and fv ~= nil then
                                local okS, sv = pcall(tostring, fv)
                                fvText = okS and sv or '?'
                            end
                            rawDesc = rawDesc .. ' ' .. key .. '=' .. tostring(okF and fvText or ('err:' .. tostring(fv)))
                        end
                    end
                    S.log('DIAG dtrow2   ' .. pname .. '=' .. tostring(desc) .. rawDesc)
                end
            end
        end
    elseif command == 'assetscan' then
        local function logTable(obj, label)
            local okRows, rows = pcall(function() return obj:GetRowNames() end)
            local names = {}
            if okRows and type(rows) == 'table' then
                for i = 1, math.min(#rows, 6) do names[#names + 1] = U.text(rows[i]) end
            end
            S.log(string.format('PROBE table %s rows=%s sample=%s', label,
                tostring(okRows and type(rows) == 'table' and #rows or 'err'), table.concat(names, ',')))
            local okFind, row = pcall(function() return obj:FindRow(rows and rows[1]) end)
            if okFind and row ~= nil then
                U.each(row, function(v) end)
                local fields = {}
                pcall(function()
                    local inner = U.unwrap(row)
                    inner:ForEachProperty(function(prop)
                        if #fields < 40 then
                            pcall(function() local fn = U.text(prop:GetFullName()); fields[#fields + 1] = fn:match('([^:%.]+)$') or fn end)
                        end
                    end)
                end)
                S.log('PROBE table ' .. label .. ' fields=' .. table.concat(fields, ','))
            end
        end
        local okList, list = pcall(FindAllOf, 'DataTable')
        if okList and type(list) == 'table' then
            S.log('PROBE datatables loaded=' .. tostring(#list))
            for _, obj in ipairs(list) do
                local okName, full = pcall(function() return U.text(obj:GetFullName()) end)
                if okName and type(full) == 'string' then
                    local lower = full:lower()
                    if lower:find('/game/', 1, true) and (lower:find('skin', 1, true) or lower:find('char', 1, true)
                        or lower:find('title', 1, true) or lower:find('costume', 1, true) or lower:find('outfit', 1, true)
                        or lower:find('unlock', 1, true) or lower:find('prestige', 1, true) or lower:find('upgrade', 1, true)) then
                        logTable(obj, full)
                    end
                end
            end
            local shown = 0
            for _, obj in ipairs(list) do
                local okName, full = pcall(function() return U.text(obj:GetFullName()) end)
                if okName and type(full) == 'string' and full:find('/Game/', 1, true) and shown < 40 then
                    shown = shown + 1
                    S.log('PROBE dtname ' .. full)
                end
            end
        else
            S.log('PROBE FindAllOf(DataTable) failed: ' .. tostring(list))
        end
        local candidates = {
            '/Game/Progress/DT_PlayerTitles.DT_PlayerTitles',
            '/Game/Progress/DT_PlayerJokers.DT_PlayerJokers',
            '/Game/Progress/DT_PlayerCharacters.DT_PlayerCharacters',
            '/Game/Progress/DT_Characters.DT_Characters',
            '/Game/Progress/DT_PlayerSkins.DT_PlayerSkins',
            '/Game/Progress/DT_Skins.DT_Skins',
            '/Game/Progress/DT_PlayerOutfits.DT_PlayerOutfits',
            '/Game/Progress/DT_Outfits.DT_Outfits',
            '/Game/Progress/DT_Costumes.DT_Costumes',
            '/Game/Progress/DT_Unlocks.DT_Unlocks',
            '/Game/Progress/DT_PlayerUnlocks.DT_PlayerUnlocks',
            '/Game/Progress/DT_Upgrades.DT_Upgrades',
            '/Game/Progress/DT_WeaponUpgrades.DT_WeaponUpgrades',
            '/Game/Progress/DT_Prestige.DT_Prestige',
        }
        for _, path in ipairs(candidates) do
            local okF, obj = pcall(StaticFindObject, path)
            if not (okF and U.valid(obj)) then
                if type(LoadAsset) == 'function' then pcall(LoadAsset, path) end
                okF, obj = pcall(StaticFindObject, path)
            end
            if okF and U.valid(obj) then
                logTable(obj, path)
            else
                S.log('PROBE candidate missing ' .. path)
            end
        end
    elseif command == 'profiles' then
        local pf = S.modProfiles
        local rend = S.renderer
        local inputValue = 'n/a'
        if rend and type(rend.input) == 'function' then
            local ok, v = pcall(function() return rend:input('profileName') end)
            inputValue = ok and tostring(v) or 'err'
        end
        local focused = rend and tostring(rend.focusedInput) or 'nil'
        if type(pf) ~= 'table' then
            S.log('DevTest profiles: state unavailable')
        else
            S.log(string.format('DevTest profiles count=%d active=%s selected=%s default=%s input=%s focused=%s',
                #(pf.list or {}), tostring(pf.active), tostring(pf.selected),
                tostring(pf.defaultIndex), tostring(inputValue), focused))
            for i, prof in ipairs(pf.list or {}) do
                local keys = {}
                for k in pairs(prof.settings or {}) do keys[#keys + 1] = k end
                table.sort(keys)
                S.log(string.format('DevTest profile[%d] name=%s sections=%s',
                    i, tostring(prof.name), table.concat(keys, ',')))
            end
        end
    elseif command:match('^profilesave$') then runAfterAction('profileSave', 'profileSave', nil)
    elseif command:match('^profileload$') then runAfterAction('profileLoad', 'profileLoad', nil)
    elseif command:match('^profileprev$') then runAfterAction('profilePrev', 'profilePrev', nil)
    elseif command:match('^profilenext$') then runAfterAction('profileNext', 'profileNext', nil)
    elseif command:match('^profiledelete$') then runAfterAction('profileDelete', 'profileDelete', nil)
    elseif command:match('^profiledefault$') then runAfterAction('profileDefault', 'profileDefault', nil)
    elseif command:match('^profilenew:(.*)$') then runAfterAction('profileNew', 'profileNew', command:match('^profilenew:(.*)$'))
    elseif command:match('^profilerename:(.*)$') then runAfterAction('profileRename', 'profileRename', command:match('^profilerename:(.*)$'))
    elseif command == 'modsave' then
        runAfterAction('modsave', 'saveSettings', nil)
    elseif command == 'modclear' then
        runAfterAction('modclear', 'clearKeybinds', nil)
    elseif command == 'modprofile' then
        local function logSection(name, mod)
            if mod == nil or type(mod.state) ~= 'function' then
                S.log('DIAG modprofile ' .. name .. ' unavailable')
                return
            end
            local ok, st = pcall(mod.state)
            if not ok or type(st) ~= 'table' then
                S.log('DIAG modprofile ' .. name .. ' state failed=' .. tostring(st))
                return
            end
            if name == 'cheats' then
                local on = {}
                for id, entry in pairs(type(st.toggles) == 'table' and st.toggles or {}) do
                    if type(entry) == 'table' and entry.on == true then on[#on + 1] = id end
                end
                table.sort(on)
                S.log('DIAG modprofile cheats available=' .. tostring(st.available)
                    .. ' on=' .. table.concat(on, ',')
                    .. ' runSpeed=' .. tostring(st.values and st.values.runSpeed)
                    .. ' fov=' .. tostring(st.values and st.values.fov)
                    .. ' damage=' .. tostring(st.values and st.values.damage))
            elseif name == 'aim' then
                S.log('DIAG modprofile aim available=' .. tostring(st.available)
                    .. ' mode=' .. tostring(st.mode) .. ' priority=' .. tostring(st.priority)
                    .. ' fov=' .. tostring(st.fov) .. ' smooth=' .. tostring(st.smooth))
            elseif name == 'selfRevive' then
                S.log('DIAG modprofile selfRevive available=' .. tostring(st.available)
                    .. ' enabled=' .. tostring(st.enabled))
            elseif name == 'world' then
                S.log('DIAG modprofile world available=' .. tostring(st.available)
                    .. ' weather=' .. tostring(st.weather) .. ' timeOfDay=' .. tostring(st.timeOfDay))
            elseif name == 'drop' then
                local sel = {}
                for _, item in ipairs(type(st.items) == 'table' and st.items or {}) do
                    if item.selected then sel[#sel + 1] = item.id end
                end
                S.log('DIAG modprofile drop active=' .. tostring(st.active)
                    .. ' interval=' .. tostring(st.interval) .. ' amount=' .. tostring(st.amount)
                    .. ' items=' .. table.concat(sel, ','))
            elseif name == 'players' then
                S.log('DIAG modprofile players autoRevive=' .. tostring(st.autoRevive)
                    .. ' autoHeal=' .. tostring(st.autoHeal)
                    .. ' freezeAll=' .. tostring(st.freezeAll) .. ' giftAll=' .. tostring(st.giftAll)
                    .. ' count=' .. tostring(st.count))
            end
        end
        S.log('DIAG modprofile hotkeys noclip=' .. tostring(S.noclipKey and S.noclipKey.label or 'Unbound')
            .. ' teleport=' .. tostring(S.teleportKey and S.teleportKey.label or 'Unbound')
            .. ' combat=' .. tostring(S.combatKey and S.combatKey.label or 'Unbound'))
        logSection('cheats', S.Cheats)
        logSection('aim', S.Aimbot)
        logSection('selfRevive', S.SelfRevive)
        logSection('world', S.World)
        logSection('drop', S.DropLoop)
        logSection('players', S.Players)
    elseif command:match('^aimtoggle:([%w_]+)$') then
        local id = command:match('^aimtoggle:([%w_]+)$')
        runAfterAction('aimtoggle ' .. id, 'aimToggle', id)
    elseif command:match('^aimcycle:([%w_]+)$') then
        local key = command:match('^aimcycle:([%w_]+)$')
        runAfterAction('aimcycle ' .. key, 'aimCycle', key)
    elseif command:match('^aimadj:([%w_]+):(.+)$') then
        local key, deltaText = command:match('^aimadj:([%w_]+):(.+)$')
        local delta = tonumber(deltaText)
        if delta then
            runAfterAction('aimadj ' .. key .. ' ' .. deltaText, 'aimAdjust', { key = key, delta = delta })
        else
            S.log('DevTest aimadj invalid delta: ' .. tostring(deltaText))
        end
    elseif command == 'aimreset' then
        if S.Aimbot and type(S.Aimbot.reset) == 'function' then
            local ok, first, second = pcall(S.Aimbot.reset)
            if S.visible then pcall(function() S.renderMenu() end) end
            S.log('DevTest aimreset ok=' .. tostring(ok) .. ' message=' .. tostring(second or first))
        else
            S.log('DevTest aimreset: Aimbot module unavailable')
        end
    elseif command:match('^resource:([%w_]+):([%w_]+):(.+)$') then
        local id, mode, amountText = command:match('^resource:([%w_]+):([%w_]+):(.+)$')
        local amount = tonumber(amountText)
        if amount and (mode == 'set' or mode == 'add') then
            runAfterAction('resource ' .. id .. ' ' .. mode .. ' ' .. amountText,
                'resourcePreset', { id = id, mode = mode, amount = amount })
        else
            S.log('DevTest resource invalid arguments: ' .. tostring(id) .. ':' .. tostring(mode) .. ':' .. tostring(amountText))
        end
    elseif command:match('^progress:([%w_]+)$') then
        local id = command:match('^progress:([%w_]+)$')
        runAfterAction('progress ' .. id, 'progressAction', id)
    elseif command:match('^jokerstep:(-?%d+)$') then
        local step = tonumber(command:match('^jokerstep:(-?%d+)$'))
        runAfterAction('jokerstep ' .. tostring(step), 'jokerNav', step)
    elseif command == 'jokermode' then
        runAfterAction('jokermode', 'jokerMode', nil)
    elseif command == 'jokerspawn' then
        runAfterAction('jokerspawn', 'jokerSpawn', nil)
    elseif command == 'noclipcombat' then
        runAfterAction('noclipcombat', 'toggleNoclipCombat', nil)
    elseif command:match('^cheatmenu:([%w_]+)$') then
        local fn = command:match('^cheatmenu:([%w_]+)$')
        runAfterAction('cheatmenu ' .. fn, 'cheatMenu', fn)
    elseif command == 'selfrevive' then
        runAfterAction('selfrevive', 'toggleSelfRevive', nil)
    elseif command == 'selfreviveyes' or command == 'selfreviveno' then
        S.log('DevTest ' .. command .. ': Self Revive is automatic in v0.5.8+ (no prompt window; toggle with selfrevive)')
    elseif command == 'teleportlook' then
        runAfterAction('teleportlook', 'teleportLook', nil)
    elseif command == 'teleportobj' then
        runAfterAction('teleportobj', 'teleportObjective', nil)
    elseif command == 'teleportboss' then
        runAfterAction('teleportboss', 'teleportBoss', nil)
    elseif command == 'rebindteleport' then
        runAfterAction('rebindteleport', 'rebindTeleport', nil)
    elseif command == 'rebindnoclip' then
        runAfterAction('rebindnoclip', 'rebindNoclip', nil)
    elseif command == 'rebindcombat' then
        runAfterAction('rebindcombat', 'rebindCombat', nil)
    elseif command == 'combatup:true' then
        if S.Noclip then S.Noclip.testForceUp = true end
        S.log('DevTest combat testForceUp ON')
    elseif command == 'combatup:false' then
        if S.Noclip then S.Noclip.testForceUp = false end
        S.log('DevTest combat testForceUp OFF')
    elseif command == 'combatdown:true' then
        if S.Noclip then S.Noclip.testForceDown = true end
        S.log('DevTest combat testForceDown ON')
    elseif command == 'combatdown:false' then
        if S.Noclip then S.Noclip.testForceDown = false end
        S.log('DevTest combat testForceDown OFF')
    elseif command == 'combatfwd:true' then
        if S.Noclip then S.Noclip.testForceForward = true end
        S.log('DevTest combat testForceForward ON')
    elseif command == 'combatfwd:false' then
        if S.Noclip then S.Noclip.testForceForward = false end
        S.log('DevTest combat testForceForward OFF')
    elseif command == 'combatback:true' then
        if S.Noclip then S.Noclip.testForceBack = true end
        S.log('DevTest combat testForceBack ON')
    elseif command == 'combatback:false' then
        if S.Noclip then S.Noclip.testForceBack = false end
        S.log('DevTest combat testForceBack OFF')
    elseif command == 'combatleft:true' then
        if S.Noclip then S.Noclip.testForceLeft = true end
        S.log('DevTest combat testForceLeft ON')
    elseif command == 'combatleft:false' then
        if S.Noclip then S.Noclip.testForceLeft = false end
        S.log('DevTest combat testForceLeft OFF')
    elseif command == 'combatright:true' then
        if S.Noclip then S.Noclip.testForceRight = true end
        S.log('DevTest combat testForceRight ON')
    elseif command == 'combatright:false' then
        if S.Noclip then S.Noclip.testForceRight = false end
        S.log('DevTest combat testForceRight OFF')
    elseif command == 'combatstate' then
        if S.Noclip and type(S.Noclip.getCombatDebug) == 'function' then
            local d = S.Noclip.getCombatDebug()
            S.log(string.format(
                'DevTest combatstate active=%s speed=%.1f pitch=%.1f yaw=%.1f vx=%.1f vy=%.1f vz=%.1f fwd=%d strafe=%d vert=%d driver=%s dt=%s updates=%d avgdt=%.2fms maxdt=%.2fms',
                tostring(d.active), d.speed, d.pitch, d.yaw, d.vx, d.vy, d.vz,
                d.forward, d.strafe, d.vertical, tostring(d.driver or '?'), tostring(d.dtSource or '?'),
                d.updates or 0, (d.avgDt or 0) * 1000, (d.maxDt or 0) * 1000))
        else
            S.log('DevTest combatstate unavailable')
        end
    elseif command:match('^combatcadence:(%d+)$') then
        local ms = tonumber(command:match('^combatcadence:(%d+)$')) or 2000
        if ms < 200 then ms = 200 end
        if S.Noclip and type(S.Noclip.getCombatDebug) == 'function' then
            local before = S.Noclip.getCombatDebug()
            local start = os.clock()
            v04Once(ms, function()
                local after = S.Noclip.getCombatDebug()
                local elapsed = os.clock() - start
                local updates = (after.updates or 0) - (before.updates or 0)
                local avgDt = after.avgDt or 0
                S.log(string.format(
                    'DevTest combatcadence elapsed=%.2fs updates=%d rate=%.1f/s avgframe=%.2fms maxframe=%.2fms expectedfps=%.1f ratio=%.2f driver=%s',
                    elapsed, updates, elapsed > 0 and updates / elapsed or 0, avgDt * 1000,
                    (after.maxDt or 0) * 1000, avgDt > 0 and 1 / avgDt or 0,
                    avgDt > 0 and (elapsed > 0 and (updates / elapsed) * avgDt or 0) or 0,
                    tostring(after.driver or '?')))
            end)
        else
            S.log('DevTest combatcadence unavailable')
        end
    elseif command == 'rapidstate' then
        if S.Cheats and type(S.Cheats.rapidState) == 'function' then
            local r = S.Cheats.rapidState()
            S.log(string.format(
                'DevTest rapidstate on=%s item=%s class=%s fireRate=%s original=%s interval=%.2f pressing=%s reloading=%s canUseWeapons=%s',
                tostring(r.on), tostring(r.item), tostring(r.itemClass),
                tostring(r.fireRate), tostring(r.original), r.interval or 0,
                tostring(r.pressing), tostring(r.reloading), tostring(r.canUseWeapons)))
        else
            S.log('DevTest rapidstate unavailable')
        end
    elseif command == 'ammostate' then
        if S.Cheats and type(S.Cheats.ammoState) == 'function' then
            local a = S.Cheats.ammoState()
            local parts = {}
            for _, field in ipairs({ 'datasWepA_24_C099A0F04138D662182F8D9C94DCA8C6',
                'datasWepB_25_EE50A5DA4381738DA8C10CB8353016D9' }) do
                local slot = type(a.slots) == 'table' and a.slots[field] or nil
                if slot then
                    parts[#parts + 1] = string.format('%s=mag %.0f/%.0f total %.0f/%.0f',
                        field:sub(1, 9), slot.magCur, slot.magMax, slot.totCur, slot.totMax)
                else
                    parts[#parts + 1] = field:sub(1, 9) .. '=none'
                end
            end
            S.log('DevTest ammostate on=' .. tostring(a.on) .. ' fields=' .. tostring(a.fields)
                .. ' | ' .. table.concat(parts, ' | '))
        else
            S.log('DevTest ammostate unavailable')
        end
    elseif command == 'dropstate' then
        local mod = S.DropLoop
        if mod and type(mod.state) == 'function' then
            local ok, st = pcall(mod.state)
            if ok and type(st) == 'table' then
                local ids = {}
                for _, it in ipairs(st.items or {}) do ids[#ids + 1] = tostring(it.id) .. '=' .. tostring(it.selected) end
                local counts = st.counts or {}
                S.log(string.format('DevTest dropstate active=%s inMission=%s isHost=%s friendsOnly=%s interval=%.2f amount=%d dropped=%d gold=%d souls=%d uranium=%d failed=%d tracked=%d pulled=%d reason=%s items[%s]',
                    tostring(st.active), tostring(st.inMission), tostring(st.isHost), tostring(st.friendsOnly), tonumber(st.interval) or 0, tonumber(st.amount) or 0,
                    tonumber(st.dropped) or 0, tonumber(counts.gold) or 0, tonumber(counts.souls) or 0,
                    tonumber(counts.uranium) or 0, tonumber(st.failedCalls) or 0,
                    tonumber(st.tracked) or 0, tonumber(st.pulled) or 0,
                    tostring(st.reason or ''), table.concat(ids, ',')))
            else
                S.log('DevTest dropstate unavailable: ' .. tostring(st))
            end
        else
            S.log('DevTest dropstate unavailable')
        end
    elseif command == 'droponce' then
        local mod = S.DropLoop
        if mod and type(mod.dropOnce) == 'function' then
            local ok, first, second = pcall(mod.dropOnce)
            S.log('DevTest droponce ok=' .. tostring(ok) .. ' result=' .. tostring(first) .. ' message=' .. tostring(second))
        else
            S.log('DevTest droponce unavailable')
        end
    elseif command:match('^dropadjust:([%w_]+):(.+)$') then
        local key, deltaText = command:match('^dropadjust:([%w_]+):(.+)$')
        local delta = tonumber(deltaText)
        if delta and S.DropLoop and type(S.DropLoop.adjust) == 'function' then
            local ok, first, second = pcall(S.DropLoop.adjust, key, delta)
            S.log('DevTest dropadjust ' .. key .. ' ' .. deltaText .. ' ok=' .. tostring(ok) .. ' message=' .. tostring(second or first))
        else
            S.log('DevTest dropadjust invalid: ' .. tostring(key) .. ' ' .. tostring(deltaText))
        end
    elseif command == 'droptoggle' then
        runAfterAction('droptoggle', 'dropLoopToggle', nil)
    elseif command:match('^dropitem:([%w_]+)$') then
        local id = command:match('^dropitem:([%w_]+)$')
        runAfterAction('dropitem ' .. id, 'dropItemToggle', id)
    elseif command:match('^dropamount:(%d+)$') then
        local value = tonumber(command:match('^dropamount:(%d+)$'))
        runAfterAction('dropamount ' .. tostring(value), 'dropAmountPreset', value)
    elseif command:match('^dropinterval:([%-%d%.]+)$') then
        local delta = tonumber(command:match('^dropinterval:([%-%d%.]+)$'))
        runAfterAction('dropinterval ' .. tostring(delta), 'dropAdjust', { key = 'interval', delta = delta })
    elseif command:match('^dropamountadj:([%-%d]+)$') then
        local delta = tonumber(command:match('^dropamountadj:([%-%d]+)$'))
        runAfterAction('dropamountadj ' .. tostring(delta), 'dropAdjust', { key = 'amount', delta = delta })
    elseif command:match('^noclipspeed:(.+)$') then
        local value = tonumber(command:match('^noclipspeed:(.+)$'))
        if value then
            runAfterAction('noclipspeed ' .. tostring(value), 'noclipSpeed', value)
        else
            S.log('DevTest noclipspeed invalid value')
        end
    elseif command:match('^worldweather:([%w_]+)$') then
        local id = command:match('^worldweather:([%w_]+)$')
        runAfterAction('worldweather ' .. id, 'worldWeather', id)
    elseif command:match('^worldtime:([%w_]+)$') then
        local id = command:match('^worldtime:([%w_]+)$')
        runAfterAction('worldtime ' .. id, 'worldTime', id)
    elseif command == 'worldreset' then
        runAfterAction('worldreset', 'worldReset', nil)
    elseif command:match('^worldtoggle:([%w_]+)$') then
        local id = command:match('^worldtoggle:([%w_]+)$')
        runAfterAction('worldtoggle ' .. id, 'worldToggle', id)
    elseif command:match('^propnav:(-?%d+)$') then
        local delta = tonumber(command:match('^propnav:(-?%d+)$'))
        runAfterAction('propnav ' .. tostring(delta), 'worldPropNav', delta)
    elseif command == 'propspawn' then
        runAfterAction('propspawn', 'worldPropSpawnSelected', nil)
    elseif command:match('^propspawn:(.+)$') then
        local id = command:match('^propspawn:(.+)$')
        runAfterAction('propspawn ' .. id, 'worldPropSpawn', id)
    elseif command == 'propclear' then
        runAfterAction('propclear', 'worldClearProps', nil)
    elseif command:match('^spawnbullet:(.+)$') then
        spawnShotCommand('bullet', command:match('^spawnbullet:(.+)$'))
    elseif command:match('^spawnarrow:(.+)$') then
        spawnShotCommand('arrow', command:match('^spawnarrow:(.+)$'))
    elseif command == 'atmoitems' then
        atmoItemsCommand()
    elseif command:match('^atmoclick:(.+)$') then
        atmoClickCommand(command:match('^atmoclick:(.+)$'))
    elseif command:match('^widgetlist:(.+)$') then
        widgetListCommand(command:match('^widgetlist:(.+)$'))
    elseif command:match('^spawnprop:(.+)$') then
        spawnPropCommand(command:match('^spawnprop:(.+)$'), 'world')
    elseif command:match('^spawnproplocal:(.+)$') then
        spawnPropCommand(command:match('^spawnproplocal:(.+)$'), 'local')
    elseif command:match('^spawnpropserver:(.+)$') then
        spawnPropCommand(command:match('^spawnpropserver:(.+)$'), 'server')
    elseif command == 'destroyprops' then
        destroyPropsCommand()
    elseif command:match('^destroyclass:(.+)$') then
        destroyClassCommand(command:match('^destroyclass:(.+)$'))
    elseif command:match('^setstr:(.+)$') then
        setStrCommand(command:match('^setstr:(.+)$'))
    elseif command:match('^boneinfo:?(.*)$') then
        boneInfoCommand(command:match('^boneinfo:?(.*)$'))
    elseif command:match('^headscale:(.+)$') then
        headScaleCommand(command:match('^headscale:(.+)$'))
    elseif command:match('^critbones:?(%w*)$') then
        critBonesCommand(command:match('^critbones:?(%w*)$'))
    elseif command == 'v04view' then v04View('cmd')
    elseif command:match('^v04trace:(.+)$') then
        local dist = tonumber(command:match('^v04trace:(.+)$')) or 4000
        v04TraceForward(dist, 0)
    elseif command:match('^v04looktp:(.+)$') then v04LookTpCommand(command:match('^v04looktp:(.+)$'))
    elseif command:match('^v04tp:(.+)$') then v04TpCommand(command:match('^v04tp:(.+)$'))
    elseif command == 'v04movestate' then v04MoveState('cmd')
    elseif command:match('^v04setmove:(.+)$') then v04SetMoveCommand(command:match('^v04setmove:(.+)$'))
    elseif command:match('^v04collide:(.+)$') then v04CollideCommand(command:match('^v04collide:(.+)$'))
    elseif command == 'v04combat' then v04Combat('cmd')
    elseif command == 'v04mission' then v04MissionInfo()
    elseif command:match('^v04fc:?(.*)$') then v04FreecamCommand(command:match('^v04fc:?(.*)$'))
    elseif command == 'v04cheatui' then v04CheatUI()
    elseif command == 'v06info' then v06InfoCommand()
    elseif command == 'v06snap' then v06Snapshot('cmd')
    elseif command:match('^v06snap:(.*)$') then v06Snapshot(command:match('^v06snap:(.*)$'))
    elseif command:match('^v06find:(.*)$') then v06Find(command:match('^v06find:(.*)$'))
    elseif command:match('^v06fns:(.+)$') then v06FnsCommand(command:match('^v06fns:(.+)$'))
    elseif command:match('^v06watch:(.+)$') then v06WatchCommand(command:match('^v06watch:(.+)$'))
    elseif command:match('^v06td:(.+)$') then v06SetTD(tonumber(command:match('^v06td:(.+)$')) or 1.0)
    elseif command:match('^v06multi:(.+)$') then v06MultiCommand(command:match('^v06multi:(.+)$'))
    elseif command == 'v04keys' then v04KeysCommand()
    elseif command == 'players' then
        playersCommand()
    elseif command == 'playersprobe' then
        playersProbeCommand()
    elseif command:match('^playersel:(.+)$') then
        runAfterAction('playersel', 'playerSelect', command:match('^playersel:(.+)$'))
    elseif command:match('^playeract:([%w]+):(.*)$') then
        local id, key = command:match('^playeract:([%w]+):(.*)$')
        runAfterAction('playeract ' .. tostring(id), 'playerAction', { id = id, key = key ~= '' and key or nil })
    elseif command:match('^playeract:([%w]+)$') then
        local id = command:match('^playeract:([%w]+)$')
        runAfterAction('playeract ' .. tostring(id), 'playerAction', { id = id })
    elseif command:match('^playerteam:([%w]+)$') then
        local id = command:match('^playerteam:([%w]+)$')
        runAfterAction('playerteam ' .. tostring(id), 'playerTeam', id)
    elseif command == 'newmods' then
        newModsState()
    elseif command == 'weaponshop' then
        runAfterAction('weaponshop', 'weaponShopToggle')
    elseif command == 'speedometer' then
        runAfterAction('speedometer', 'speedometerToggle')
    elseif command == 'spdunit' then
        runAfterAction('spdunit', 'speedometerUnit')
    elseif command == 'spdlayout' then
        runAfterAction('spdlayout', 'speedometerLayout')
    elseif command == 'autobhop' then
        runAfterAction('autobhop', 'autoBhopToggle')
    elseif command:match('^autobhopadj:([%-%d%.]+)$') then
        runAfterAction('autobhopadj', 'autoBhopAdjust', { key = 'interval', delta = tonumber(command:match('^autobhopadj:([%-%d%.]+)$')) or 0 })
    elseif command == 'aimfov' then
        runAfterAction('aimfov', 'aimFovCycle')
    elseif command == 'autograb' then
        runAfterAction('autograb', 'autoGrabToggle')
    elseif command:match('^autograbcat:(%w+)$') then
        runAfterAction('autograbcat', 'autoGrabCategory', command:match('^autograbcat:(%w+)$'))
    elseif command:match('^autograbradius:([%-%d]+)$') then
        runAfterAction('autograbradius', 'autoGrabRadius', tonumber(command:match('^autograbradius:([%-%d]+)$')) or 0)
    elseif command:match('^moreenemies:(%d+)$') then
        runAfterAction('moreenemies', 'moreEnemiesPreset', tonumber(command:match('^moreenemies:(%d+)$')))
    elseif command == 'moreplayers' then
        runAfterAction('moreplayers', 'morePlayersCycle')
    elseif command == 'freetitles' then
        runAfterAction('freetitles', 'toggleFreeTitles')
    elseif command == 'unrestrictedjokers' then
        runAfterAction('unrestrictedjokers', 'toggleUnrestrictedJokers')
    elseif command == 'debugreport' then
        runAfterAction('debugreport', 'captureDebugReport')
    elseif command == 'probeget' then
        -- Dev-only: inspect UE4SS value wrappers (UObject vs struct vs table) to
        -- design a safe U.unwrap that never triggers __index property errors.
        local st = S.Noclip.state()
        local controller = st.controller
        local ps = U.field(controller, 'PlayerState')
        local function raw(obj, key)
            if obj == nil then return nil end
            local ok, v = pcall(function() return obj[key] end)
            if ok then return v end
            return nil
        end
        local function describe(label, v)
            if v == nil then S.log('PROBEGET ' .. label .. ' = nil'); return end
            local desc = tostring(v)
            local okG, g = pcall(function() return getmetatable(v) end)
            S.log('PROBEGET ' .. label .. ' type=' .. type(v) .. ' mt=' .. type(g)
                .. ' tostring=' .. tostring(desc):sub(1, 150))
        end
        local pawn = raw(controller, 'Pawn')
        describe('pawn_raw', pawn)
        if pawn ~= nil then
            local okCall, val = pcall(function() return pawn:get() end)
            S.log('PROBEGET pawn:get() ok=' .. tostring(okCall) .. ' type=' .. (okCall and type(val) or '')
                .. ' same=' .. tostring(okCall and val == pawn)
                .. ' err=' .. (okCall and '' or tostring(val):sub(1, 120)))
            if okCall and val ~= nil then
                describe('pawn_get_result', val)
                local okName, nm = pcall(function() return val:GetFullName() end)
                S.log('PROBEGET pawn:get().GetFullName ok=' .. tostring(okName) .. ' ' .. tostring(nm):sub(1, 100))
            end
            local okIdx, idx = pcall(function() return pawn.get end)
            S.log('PROBEGET pawn.get index ok=' .. tostring(okIdx) .. ' type=' .. (okIdx and type(idx) or '')
                .. ' err=' .. (okIdx and '' or tostring(idx):sub(1, 120)))
        end
        local statsRaw = raw(ps, 'playerRuntimeStats')
        describe('stats_raw', statsRaw)
        if statsRaw ~= nil then
            local okIdx, idx = pcall(function() return statsRaw.get end)
            S.log('PROBEGET stats_raw.get index ok=' .. tostring(okIdx) .. ' type=' .. (okIdx and type(idx) or '')
                .. ' err=' .. (okIdx and '' or tostring(idx):sub(1, 120)))
            local okCall, val = pcall(function() return statsRaw:get() end)
            S.log('PROBEGET stats_raw:get() ok=' .. tostring(okCall) .. ' type=' .. (okCall and type(val) or '')
                .. ' same=' .. tostring(okCall and val == statsRaw)
                .. ' err=' .. (okCall and '' or tostring(val):sub(1, 120)))
            local okW, wep = pcall(function() return statsRaw['datasWepA'] end)
            S.log('PROBEGET stats_raw.datasWepA raw ok=' .. tostring(okW) .. ' type=' .. type(wep))
            if okW and wep ~= nil then
                describe('wepA_raw', wep)
                local okG, gv = pcall(function() return wep:get() end)
                S.log('PROBEGET wepA:get() ok=' .. tostring(okG) .. ' type=' .. (okG and type(gv) or '')
                    .. ' err=' .. (okG and '' or tostring(gv):sub(1, 120)))
                local okF, fv = pcall(function() return wep['ammo'] end)
                S.log('PROBEGET wepA.ammo ok=' .. tostring(okF) .. ' type=' .. type(fv))
            end
        end
        if pawn ~= nil then
            local okS, sv = pcall(function() return pawn:ToString() end)
            S.log('PROBEGET pawn:ToString() ok=' .. tostring(okS) .. ' type=' .. type(sv)
                .. ' val=' .. tostring(sv):sub(1, 100))
            local okV, vv = pcall(function() return pawn:IsValid() end)
            S.log('PROBEGET pawn:IsValid() ok=' .. tostring(okV) .. ' val=' .. tostring(vv))
        end
        if statsRaw ~= nil then
            local okV, vv = pcall(function() return statsRaw:IsValid() end)
            S.log('PROBEGET stats_raw:IsValid() ok=' .. tostring(okV) .. ' val=' .. tostring(vv))
            local okS, sv = pcall(function() return statsRaw:ToString() end)
            S.log('PROBEGET stats_raw:ToString() ok=' .. tostring(okS) .. ' err='
                .. (okS and tostring(sv) or tostring(sv):sub(1, 120)))
            S.log('PROBEGET U.text(stats_raw)=' .. tostring(U.text(statsRaw)):sub(1, 120)
                .. ' U.valid=' .. tostring(U.valid(statsRaw)))
        end
        local okH, UEHelpers = pcall(require, 'UEHelpers')
        local gi = (okH and UEHelpers and UEHelpers.GetGameInstance and UEHelpers.GetGameInstance()) or nil
        local progress = gi and raw(gi, 'playerProgress')
        local inv = progress and raw(progress, 'runtimeInventory_225_2397F74E446B3491AB63C28E8D13ACEC')
        if inv ~= nil then
            local first
            local okFor = pcall(function()
                inv:ForEach(function(_, value) if not first then first = value end end)
            end)
            S.log('PROBEGET inv.ForEach ok=' .. tostring(okFor) .. ' firstType=' .. type(first))
            if first ~= nil then
                describe('invrow_raw', first)
                local okG, inner = pcall(function() return first:get() end)
                S.log('PROBEGET invrow:get() ok=' .. tostring(okG) .. ' type=' .. (okG and type(inner) or '')
                    .. ' err=' .. (okG and '' or tostring(inner):sub(1, 120)))
                local okN, nameVal = pcall(function() return first['name_2_76A6ED884C1808D1663DD8B1AC4A7534'] end)
                S.log('PROBEGET invrow.name raw ok=' .. tostring(okN) .. ' type=' .. type(nameVal))
                if okN and nameVal ~= nil then
                    describe('invrow_name', nameVal)
                    local okSN, sn = pcall(function() return nameVal:ToString() end)
                    S.log('PROBEGET invrow_name:ToString() ok=' .. tostring(okSN) .. ' type=' .. type(sn)
                        .. ' err=' .. (okSN and tostring(sn) or tostring(sn):sub(1, 120)))
                end
                local okUF, ufv = pcall(function()
                    return U.field(first, 'name_2_76A6ED884C1808D1663DD8B1AC4A7534')
                end)
                S.log('PROBEGET U.field(row,name) ok=' .. tostring(okUF) .. ' type=' .. type(ufv)
                    .. ' tostring=' .. tostring(ufv):sub(1, 80))
                local okUT, utv = pcall(function()
                    return U.text(U.field(first, 'name_2_76A6ED884C1808D1663DD8B1AC4A7534'))
                end)
                S.log('PROBEGET U.text(row.name) ok=' .. tostring(okUT) .. ' val=' .. tostring(utv):sub(1, 80))
                local okAU, auv = pcall(function() return first['amount_5_BCEA82214D7F817FDA90DF805AF0C332'] end)
                S.log('PROBEGET invrow.amount raw ok=' .. tostring(okAU) .. ' type=' .. type(auv)
                    .. ' val=' .. tostring(auv):sub(1, 40))
            end
        end
        local value1 = ps and raw(ps, 'playerHeal')
        S.log('PROBEGET playerHeal type=' .. type(value1) .. ' tostring=' .. tostring(value1):sub(1, 60))
    elseif command == 'probe2' then
        local st = S.Noclip.state()
        local controller = st.controller
        local function raw(obj, key)
            if obj == nil then return nil end
            local ok, v = pcall(function() return obj[key] end)
            if ok then return v end
            return nil
        end
        local function desc(label, v)
            if v == nil then S.log('PROBE2 ' .. label .. ' = nil'); return end
            S.log('PROBE2 ' .. label .. ' type=' .. type(v) .. ' tostring=' .. tostring(v):sub(1, 120))
        end
        desc('controller', controller)
        local pawn = raw(controller, 'Pawn')
        desc('pawn', pawn)
        local okH, UEHelpers = pcall(require, 'UEHelpers')
        local gi = (okH and UEHelpers and UEHelpers.GetGameInstance and UEHelpers.GetGameInstance()) or nil
        desc('gi', gi)
        local progress = raw(gi, 'playerProgress')
        desc('progress', progress)
        local inv = raw(progress, 'runtimeInventory_225_2397F74E446B3491AB63C28E8D13ACEC')
        desc('inv', inv)
        if inv ~= nil then
            local first
            pcall(function() inv:ForEach(function(_, v) if not first then first = v end end) end)
            desc('row_param', first)
            if first ~= nil then
                local okG, inner = pcall(function() return first:get() end)
                S.log('PROBE2 row:get ok=' .. tostring(okG) .. ' same=' .. tostring(inner == first))
                desc('row_inner', inner)
                if inner ~= nil then
                    local okN, nv = pcall(function() return inner['name_2_76A6ED884C1808D1663DD8B1AC4A7534'] end)
                    S.log('PROBE2 inner.name ok=' .. tostring(okN) .. ' type=' .. type(nv)
                        .. ' tostring=' .. tostring(nv):sub(1, 100))
                    if okN and nv ~= nil then
                        local okS, sv = pcall(function() return nv:ToString() end)
                        S.log('PROBE2 inner.name:ToString ok=' .. tostring(okS) .. ' val='
                            .. tostring(sv):sub(1, 80))
                    end
                    local okA, av = pcall(function() return inner['amount_5_BCEA82214D7F817FDA90DF805AF0C332'] end)
                    S.log('PROBE2 inner.amount ok=' .. tostring(okA) .. ' type=' .. type(av)
                        .. ' val=' .. tostring(av):sub(1, 40))
                end
            end
        end
        desc('gi.F_ForceSave', raw(gi, 'F_ForceSave'))
        local okF, fVal = pcall(function() return FName('probeText') end)
        desc('FName()', okF and fVal or nil)
        local okFT, ftVal = pcall(function() return FText('probeText') end)
        desc('FText()', okFT and ftVal or nil)
    elseif command == 'bench' then
        -- Dev-only micro-benchmarks on the game thread (not shipped).
        local function benchOne(label, fn, reps)
            reps = reps or 3
            local best, worst, total, okAll, last = nil, 0, 0, true, nil
            for _ = 1, reps do
                local t0 = os.clock()
                local ok, res = pcall(fn)
                local ms = (os.clock() - t0) * 1000
                if not ok then okAll = false; last = tostring(res) end
                if not best or ms < best then best = ms end
                if ms > worst then worst = ms end
                total = total + ms
            end
            S.log(string.format('BENCH %-36s avg=%.2fms min=%.2fms max=%.2fms ok=%s%s',
                label, total / reps, best, worst, tostring(okAll), (not okAll) and (' err=' .. tostring(last)) or ''))
        end
        local function stateBench(name)
            local m = S[name]
            if type(m) == 'table' and type(m.state) == 'function' then
                benchOne(name .. '.state', function() return m.state() end)
            end
        end
        local benchWorld = ''
        if S.Noclip ~= nil and type(S.Noclip.state) == 'function' then
            local okB, stB = pcall(S.Noclip.state)
            if okB and type(stB) == 'table' and U.valid(stB.pawn) then
                local okW, wB = pcall(function() return stB.pawn:GetWorld() end)
                if okW and U.valid(wB) then benchWorld = U.text(wB:GetFullName()) end
            end
        end
        S.log('BENCH begin world=' .. tostring(benchWorld) .. ' menu=' .. tostring(S.visible == true))
        benchOne("FindAllOf('Actor')", function() return FindAllOf('Actor') end, 2)
        benchOne("FindAllOf('BP_PlayerState_C')", function() return FindAllOf('BP_PlayerState_C') end)
        benchOne("FindAllOf('BP_Player_C')", function() return FindAllOf('BP_Player_C') end)
        benchOne("FindAllOf('BP_Player_Lobby_C')", function() return FindAllOf('BP_Player_Lobby_C') end)
        benchOne("FindAllOf('BP_Enemy_C')", function() return FindAllOf('BP_Enemy_C') end)
        benchOne("FindAllOf('UI_Equipment_PlayerStats_C')", function() return FindAllOf('UI_Equipment_PlayerStats_C') end)
        benchOne("FindAllOf('Class')", function() return FindAllOf('Class') end)
        benchOne("FindFirstOf('BP_Freecam_C')", function() return FindFirstOf('BP_Freecam_C') end)
        benchOne("FindFirstOf('BP_GameState_C')", function() return FindFirstOf('BP_GameState_C') end)
        benchOne("FindFirstOf('BP_Manager_Menu_C')", function() return FindFirstOf('BP_Manager_Menu_C') end)
        benchOne("FindFirstOf('BP_PlayerController_C')", function() return FindFirstOf('BP_PlayerController_C') end)
        for _, name in ipairs({ 'Aimbot', 'Players', 'World', 'PlayerProgress', 'Noclip', 'Teleport',
            'Cheats', 'SelfRevive', 'CheatMenu', 'MorePlayers', 'Jokers', 'DataTweaks', 'MoreEnemies',
            'AutoGrab', 'ExplodingHat', 'NoFriendlyFire', 'Jetpack', 'Speedometer', 'AutoBhop', 'AimFov',
            'WeaponShop', 'DropLoop', 'DebugReport' }) do
            stateBench(name)
        end
        if S.Diagnostics ~= nil and type(S.Diagnostics.text) == 'function' then
            benchOne('Diagnostics.text()', function() return S.Diagnostics.text() end, 2)
        end
        if type(S.refreshEconomy) == 'function' then
            benchOne('refreshEconomy', function() return S.refreshEconomy() end)
        end
        if S.Economy ~= nil and type(S.Economy.read) == 'function' then
            local data = S.Economy.read()
            if data and S.Hud ~= nil and type(S.Hud.refresh) == 'function' then
                benchOne('Hud.refresh', function() return S.Hud.refresh(data.gold, data.souls) end)
            end
            if S.PlayerProgress ~= nil and S.Hud ~= nil and type(S.Hud.refreshProgress) == 'function' then
                benchOne('Hud.refreshProgress', function() return S.Hud.refreshProgress(S.PlayerProgress.state()) end)
            end
        end
        if S.visible and type(S.renderMenu) == 'function' then
            benchOne('renderMenu (buildModel+render)', function() return S.renderMenu() end, 3)
        end
        S.log('BENCH end')
    elseif command == 'savetest' then
        local gi = getGameInstance()
        local data = U.valid(gi) and S.Economy.read() or nil
        if not data then
            S.log('DevTest savetest: economy/game instance unavailable')
        else
            local F = S.Economy.FIELDS
            local entry = data.rows.moneygold
            local before = entry.amount
            local function savedGold()
                local sg = U.field(gi, 'SG_PlayerProgress')
                local prog = U.field(sg, 'playerProgress')
                local inv = U.field(prog, F.inventory)
                local found = nil
                if U.usable(inv) then
                    U.each(inv, function(r)
                        if U.text(U.field(r, F.name)):lower() == 'moneygold' then found = U.field(r, F.amount) end
                    end)
                end
                return found
            end
            local okW, errW = pcall(function() entry.row[F.amount] = before + 1 end)
            S.log('DevTest savetest write=' .. tostring(okW) .. ' err=' .. tostring(errW)
                .. ' before=' .. tostring(before) .. ' runtimeAfter=' .. tostring(U.field(entry.row, F.amount))
                .. ' savedBefore=' .. tostring(savedGold()))
            local t0 = os.clock()
            local okS, errS = pcall(function() gi:F_ForceSaveSmallDelay() end)
            S.log(string.format('DevTest savetest F_ForceSaveSmallDelay ok=%s ms=%.1f err=%s savedImmediate=%s',
                tostring(okS), (os.clock() - t0) * 1000, tostring(errS), tostring(savedGold())))
            LoopInGameThreadWithDelay(600, function()
                S.log('DevTest savetest +0.6s saved=' .. tostring(savedGold()))
            end)
            LoopInGameThreadWithDelay(1800, function()
                S.log('DevTest savetest +1.8s saved=' .. tostring(savedGold()))
                local t1 = os.clock()
                local okF, errF = pcall(function() gi:F_ForceSave() end)
                S.log(string.format('DevTest savetest F_ForceSave ok=%s ms=%.1f err=%s savedNow=%s',
                    tostring(okF), (os.clock() - t1) * 1000, tostring(errF), tostring(savedGold())))
            end)
        end
    elseif command == 'diag' or command == 'diagwrite' then
        local d = S.Diagnostics
        if d == nil then
            S.log('DevTest diag: Diagnostics module unavailable')
        else
            if command == 'diagwrite' and type(d.writeNow) == 'function' then pcall(d.writeNow) end
            local ok, st = pcall(d.state)
            if ok and type(st) == 'table' then
                local parts = {}
                for key, value in pairs(st) do
                    if type(value) == 'boolean' or type(value) == 'number' or type(value) == 'string' then
                        parts[#parts + 1] = tostring(key) .. '=' .. tostring(value)
                    end
                end
                table.sort(parts)
                S.log('DIAGSTATE ' .. table.concat(parts, ' '))
            else
                S.log('DevTest diag state error=' .. tostring(st))
            end
            if type(d.path) == 'function' then
                local p = d.path()
                S.log('DevTest diag snapshot=' .. tostring(p))
            end
        end
    elseif command == 'diagreset' then
        local d = S.Diagnostics
        if d ~= nil and type(d.reset) == 'function' then
            local ok, msg = pcall(d.reset)
            S.log('DevTest diagreset ok=' .. tostring(ok) .. ' msg=' .. tostring(msg))
        end
    elseif command:match('^objprobe:(.+)$') then
        objProbeCommand(command:match('^objprobe:(.+)$'))
    elseif command:match('^uobjfind:(.*)$') then
        uobjFindCommand(command:match('^uobjfind:(.*)$'))
    elseif command:match('^objrow:(.+)$') then
        objRowCommand(command:match('^objrow:(.+)$'))
    elseif command:match('^objcall:(.+)$') then
        objCallCommand(command:match('^objcall:(.+)$'))
    elseif command == 'speed' then
        local current = S.Noclip.state()
        if current.freecam then
            S.log('DevTest freecam MoveSpeed=' .. tostring(U.field(current.freecam, 'MoveSpeed')))
        else
            S.log('DevTest freecam is not active')
        end
    else
        S.log('DevTest unknown command: ' .. command)
    end
end

S.log('DevTest active. command file=' .. commandPath)
LoopInGameThreadWithDelay(500, function()
    if autoOpened or S.visible or S.startupError then return end
    if DevBridge.fastBoot.active or DevBridge.fastMission.active or DevBridge.fastSaloon.active then return end
    local current = S.Noclip.state()
    local pawn = U.field(current.controller, 'Pawn')
    if U.valid(pawn) then
        local name = U.text(pawn:GetFullName())
        if name:find('BP_Player_Lobby', 1, true) or name:find('BP_Player_C', 1, true) then
            autoOpened = true
            S.toggle()
            S.log('DevTest auto-opened the menu in ' .. name)
        end
    end
end)
-- Fast dev command bridge: ~75 ms polling, optional @id|command framing with
-- test-result.txt acknowledgements and a periodic test-status.txt snapshot.
LoopInGameThreadWithDelay(75, function()
    local raw = readCommand()
    if not raw or raw == '' then return end
    local command, id = DevBridge.parseCommand(raw)
    if command == '' then return end
    local t0 = os.clock()
    local ok, err = pcall(function() runCommand(command) end)
    local seconds = os.clock() - t0
    if not ok then S.log('DevTest command failed: ' .. tostring(err)) end
    if id then
        DevBridge.writeResult(id, command, ok, err, seconds)
        S.log('DevTest result id=' .. tostring(id) .. ' ok=' .. tostring(ok)
            .. (ok and '' or (' error=' .. tostring(err))))
    end
end)
LoopInGameThreadWithDelay(500, function()
    pcall(DevBridge.writeStatus)
end)
