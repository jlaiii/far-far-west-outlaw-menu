-- Adapted from FFWTools' CanvasView under the MIT License.
-- Copyright (c) 2026 FFWTools contributors. See licenses/FFWTools-MIT.txt.
-- Outlaw Menu changes:
--   * uses the caller-supplied MousePanel module instead of require()
--   * uses a configurable host UserWidget class (the old Joker info asset is absent)
--   * supports separate horizontal and vertical placement margins
local Canvas={}
local Renderer={};Renderer.__index=Renderer
local function valid(object)
    local ok,value=pcall(function() return object and object:IsValid() end);return ok and value==true
end
local function identity(object)
    if not valid(object) then return nil end
    local ok,key=pcall(function() return object:GetFullName()..'@'..tostring(object:GetAddress()) end)
    return ok and key or nil
end
local function world(object)
    local ok,value=pcall(function() return object:GetWorld() end)
    return ok and identity(value) or nil
end
local function asset(path)
    local object=StaticFindObject(path)
    if not valid(object) and type(LoadAsset)=='function' then
        LoadAsset(path);object=StaticFindObject(path)
    end
    assert(valid(object),'panel asset unavailable: '..path)
    return object
end
local function tint(hex, alpha)
    local function linear(byte)
        local value=tonumber(byte,16)/255
        return value<=.04045 and value/12.92 or ((value+.055)/1.055)^2.4
    end
    -- Slate consumes linear FLinearColor; palette/player hex values are sRGB.
    return {R=linear(hex:sub(2,3)),G=linear(hex:sub(4,5)),B=linear(hex:sub(6,7)),A=alpha or 1}
end
local requiredFunctions = {
    "/Script/UMG.Widget:RemoveFromParent", "/Script/UMG.Widget:SetRenderTransformAngle", "/Script/UMG.Widget:SetRenderTransformPivot",
    "/Script/UMG.CanvasPanel:AddChildToCanvas", "/Script/UMG.CanvasPanelSlot:SetPosition", "/Script/UMG.CanvasPanelSlot:SetSize",
    "/Script/UMG.CanvasPanelSlot:SetZOrder",
    "/Script/UMG.TextBlock:SetText", "/Script/UMG.TextBlock:SetFont", "/Script/UMG.TextBlock:SetColorAndOpacity",
    "/Script/UMG.ProgressBar:SetPercent", "/Script/UMG.ProgressBar:SetFillColorAndOpacity",
}
function Canvas.new(options)
    assert(options and options.getController, "getController must return the verified local player controller")
    return setmetatable({options = options, textPool = {}, barPool = {}, attached = false}, Renderer)
end
function Renderer:_create(controller)
    if self.options.onLog then self.options.onLog('[CanvasView] _create started') end
    for _, path in ipairs(requiredFunctions) do assert(valid(StaticFindObject(path)), "missing UMG binding " .. path) end
    controller = controller or self.options.getController()
    assert(valid(controller), "local controller unavailable")
    local hostClass = asset(self.options.hostClassPath or "/Game/Interfaces/UI_Template_Button.UI_Template_Button_C")
    local font = asset("/Game/Materials/Fonts/Font_Text.Font_Text")
    local libraryClass=StaticFindObject("/Script/UMG.WidgetBlueprintLibrary")
    assert(valid(libraryClass), "widget library is not loaded")
    local library = libraryClass:GetCDO()
    assert(valid(library), "widget library default object unavailable")
    local host = library:Create(controller, hostClass, controller)
    assert(valid(host), "independent panel host creation failed")
    host.bHasScriptImplementedPaint, host.bIsFocusable = false, not self.options.passive
    if self.options.passive then host.bHasScriptImplementedTick=false end
    local tree = host.WidgetTree
    local inheritedVisibility = tree.RootWidget.Visibility
    local root = StaticConstructObject(StaticFindObject("/Script/UMG.CanvasPanel"), tree)
    assert(valid(root), "panel CanvasPanel creation failed")
    root.Visibility, tree.RootWidget = inheritedVisibility, root
    root:SetVisibility(self.options.passive and 3 or 4);host:SetVisibility(2)
    self.host, self.root, self.tree, self.controller = host, root, tree, controller
    self.controllerKey,self.worldKey=identity(controller),world(controller)
    self.font = font
    self.textClass, self.barClass = StaticFindObject("/Script/UMG.TextBlock"), StaticFindObject("/Script/UMG.ProgressBar")
    if not self.options.passive then
        self.mouse=assert(self.options.mousePanel,'MousePanel module was not supplied').new({host=host,root=root,tree=tree,font=self.font,controller=controller,library=library,
            onAction=self.options.onAction,getController=self.options.getController,getMenu=self.options.getMenu,
            onLog=self.options.onLog,externalRouting=self.options.externalClicks==true})
    end
    self.textPool, self.barPool, self.inputs, self.scrolls, self.attached = {}, {}, {}, {}, false
end
function Renderer:_node(pool, index, class)
    local item = pool[index]
    if not item or not valid(item.widget) then
        if self.options.onLog then self.options.onLog('[CanvasView] new pooled widget index='..tostring(index)..' class='..tostring(class and class:GetFullName() or class)) end
        local widget = StaticConstructObject(class, self.tree)
        assert(valid(widget), "UMG primitive creation failed")
        widget:SetVisibility(3)
        item = {widget = widget}; pool[index] = item
    end
    if item.attached and not valid(item.slot) then
        if valid(item.widget) then pcall(function() item.widget:RemoveFromParent() end) end
        pool[index] = nil
        return self:_node(pool, index, class)
    end
    if not item.attached then
        assert(valid(self.root), "panel canvas root unavailable")
        item.slot, item.attached = self.root:AddChildToCanvas(item.widget), true
    end
    return item
end
local function cleanup(self,fn)
    local ok,err=pcall(fn);if not ok then self.cleanupError=tostring(err) end
end
function Renderer:hide(abandon)
    if abandon==nil and self.controllerKey then
        local ok,current=pcall(self.isCurrent,self)
        abandon=not (ok and current)
    end
    local attached=self.attached
    if self.focusedInput then
        local entry=self.inputs and self.inputs[self.focusedInput]
        self.focusedInput=nil
        if entry and valid(entry.widget) then pcall(function() entry.widget:ClearKeyboardFocus() end) end
    end
    self.lastModel=nil
    if abandon then
        self.attached=false
    end
    if self.mouse then
        cleanup(self,function() self.mouse:hide(abandon) end)
        self.cleanupError=self.mouse.cleanupError or self.cleanupError
    end
    -- Normal close: keep the host in the viewport, hidden. Detaching it let
    -- the engine GC the widget tree while Lua still held widget/class
    -- wrappers; the next open then rebuilt the pooled widgets via
    -- StaticConstructObject on stale objects and crashed inside UE4SS
    -- (v0.5.31 stress crash 2027-01-01 21:39:21, F8 toggle storm). The host
    -- is only detached when the controller/world changed (abandon=true):
    -- UUserWidget hosts are owned by the PlayerController, which survives
    -- level travel, so an old world's host must be removed.
    if valid(self.host) then
        cleanup(self,function() self.host:SetVisibility(2) end)
        if attached and abandon then cleanup(self,function() self.host:RemoveFromParent() end) end
    end
    return abandon
end
function Renderer:discard(abandon)
    abandon=self:hide(abandon)
    if self.mouse then
        cleanup(self,function() self.mouse:dispose(abandon) end)
        self.cleanupError=self.mouse.cleanupError or self.cleanupError
    end
    self.mouse,self.host,self.root,self.tree,self.controller=nil,nil,nil,nil,nil
    self.controllerKey,self.worldKey=nil,nil
    self.textPool,self.barPool,self.inputs,self.scrolls={},{},{},{}
end
function Renderer:isCurrent()
    local controller=self.options.getController()
    return valid(controller) and valid(self.host) and self.worldKey~=nil and identity(controller)==self.controllerKey and world(controller)==self.worldKey
end
function Renderer:viewport()
    if self.options.viewport then return self.options.viewport() end
    local class = StaticFindObject("/Script/UMG.WidgetLayoutLibrary")
    assert(valid(class), "supply viewport() when WidgetLayoutLibrary is unavailable")
    local library = class:GetCDO()
    -- Before the first render the renderer has no stored controller yet;
    -- fall back to the supplied resolver so passive overlays (ESP) can be
    -- positioned without a prior full menu render.
    local controller = self.controller
    if not valid(controller) then controller = self.options.getController() end
    local size = library:GetViewportSize(controller)
    return {width = size.X, height = size.Y, dpiScale = library:GetViewportScale(controller)}
end
function Renderer:render(model)
    if not model then self:hide(); return true end
    local controller = self.options.getController()
    if not valid(controller) or not world(controller) then self:discard(true); return nil, "local controller/world unavailable" end
    if (self.mouse and not self.mouse:isCurrent(controller)) or (self.controller and
        (identity(controller)~=self.controllerKey or world(controller)~=self.worldKey)) then
        self:discard(true)
    end
    if model == self.lastModel and self.attached and valid(self.host) and valid(self.root) and valid(self.tree) then return false end
    if not valid(self.host) or not valid(self.root) or not valid(self.tree) then
        if self.options.onLog then self.options.onLog('[CanvasView] host invalid host='..tostring(valid(self.host))..' root='..tostring(valid(self.root))..' tree='..tostring(valid(self.tree))) end
        pcall(function() self:discard(true) end)
        self:_create(controller)
    end
    local scene = (assert(self.options.layout, "layout required"))(model, self:viewport())
    local scale, texts, bars, buttons = 1 / scene.dpiScale, 0, 0, {}
    local inputs,scrolls={},{}
    -- Widgets live in separate text/bar/button pools, so attachment order is
    -- not scene order. Apply the scene command index as the canvas z-order so
    -- panels always stay behind the text/buttons drawn on top of them.
    local order = 0
    for _, command in ipairs(scene.commands) do
        order = order + 1
        if command.kind=='input' or command.kind=='scrollText' then
            local isInput=command.kind=='input'
            local pool=isInput and self.inputs or self.scrolls
            local used=isInput and inputs or scrolls;used[command.id]=true
            local entry=pool[command.id]
            if entry and not (valid(entry.widget) and valid(entry.slot) and (isInput or valid(entry.text))) then
                if valid(entry.widget) then cleanup(self,function() entry.widget:RemoveFromParent() end) end
                entry=nil
                pool[command.id]=nil
            end
            if not entry then
                assert(valid(self.root) and valid(self.tree),"panel canvas root unavailable")
                local class=StaticFindObject(isInput and '/Script/UMG.EditableTextBox' or '/Script/UMG.ScrollBox')
                local widget=StaticConstructObject(class,self.tree)
                assert(valid(widget),"UMG input creation failed")
                entry={widget=widget,slot=self.root:AddChildToCanvas(widget)};pool[command.id]=entry
                if isInput then
                    local font=widget.WidgetStyle.TextStyle.Font;font.FontObject=self.font;font.Size=16
                    widget.WidgetStyle.TextStyle.Font=font
                    widget.ClearKeyboardFocusOnCommit=false;widget.SelectAllTextWhenFocused=true
                    widget.WidgetStyle.BackgroundColor.SpecifiedColor=tint('#17141D')
                    widget:SetForegroundColor(tint('#F4E7CA'))
                else
                    entry.text=StaticConstructObject(self.textClass,self.tree)
                    entry.text:SetVisibility(3);entry.text:SetAutoWrapText(true);widget:AddChild(entry.text)
                end
            end
            entry.widget:SetVisibility(0)
            entry.slot:SetPosition({X=command.x*scale,Y=command.y*scale})
            entry.slot:SetSize({X=command.width*scale,Y=command.height*scale})
            entry.slot:SetZOrder(order)
            if isInput then
                if entry.resetKey~=command.resetKey then entry.widget:SetText(FText(command.text or ''));entry.resetKey=command.resetKey end
                entry.widget:SetHintText(FText(command.hint or ''))
                local font=entry.widget.WidgetStyle.TextStyle.Font;font.Size=math.floor((command.size or 16)*scale+.5)
                entry.widget.WidgetStyle.TextStyle.Font=font
            else
                entry.text:SetText(FText(command.text or ''))
                local font=entry.text.Font;font.FontObject=self.font;font.Size=math.floor((command.size or 16)*scale+.5);entry.text:SetFont(font)
                local color=entry.text.ColorAndOpacity;color.SpecifiedColor=tint(command.color or '#F4E7CA');entry.text:SetColorAndOpacity(color)
                if entry.resetKey~=command.resetKey then entry.widget:SetScrollOffset(0);entry.resetKey=command.resetKey end
            end
        elseif command.kind=='button' then
            if self.mouse then
            buttons[command.id]=true
            local entry=self.mouse:button(command.id,{text=command.text,action=command.action,enabled=command.enabled,
                value=command.value,selected=command.selected,visible=command.visible,
                x=command.x*scale,y=command.y*scale,width=command.width*scale,height=command.height*scale,
                size=math.floor(command.size*scale+.5),z=order})
            if not entry.captionAligned then
                -- AutoWrap + a centered desired-size button child can wrap at
                -- its previous narrow prepass width, even inside a wide button.
                entry.label:SetAutoWrapText(false)
                entry.label:SetJustification(1)
                entry.label.Slot:SetHorizontalAlignment(0)
                entry.label.Slot:SetVerticalAlignment(2)
                entry.label.Slot:SetPadding({Left=6,Top=0,Right=6,Bottom=0})
                entry.captionAligned=true
            end
            if command.backgroundColor then entry.button:SetBackgroundColor(tint(command.backgroundColor)) end
            if command.textColor then
                local color=entry.label.ColorAndOpacity;color.SpecifiedColor=tint(command.textColor);entry.label:SetColorAndOpacity(color)
            end
            end
        else
        local pool, cls, index
        if command.kind == "text" then
            texts = texts + 1; pool, cls, index = self.textPool, self.textClass, texts
        else
            bars = bars + 1; pool, cls, index = self.barPool, self.barClass, bars
        end
        local function drawPrimitive()
            local item = self:_node(pool, index, cls)
            local widget = item.widget
            item.slot:SetPosition({X = command.x * scale, Y = (command.y - (command.kind == "line" and 1 or 0)) * scale})
            item.slot:SetSize({X = command.width * scale, Y = command.height * scale})
            item.slot:SetZOrder(order)
            if command.kind == "text" then
                widget:SetText(FText(command.text))
                widget:SetAutoWrapText(command.wrap==true)
                widget:SetJustification(command.justification or 0)
                local fontInfo = widget.Font; fontInfo.FontObject = self.font; fontInfo.Size = math.floor(command.size * scale + 0.5); widget:SetFont(fontInfo)
                local slateColor = widget.ColorAndOpacity; slateColor.SpecifiedColor = tint(command.color); widget:SetColorAndOpacity(slateColor)
            else
                widget:SetPercent(command.fraction or 1); widget:SetFillColorAndOpacity(tint(command.color, command.alpha))
                widget:SetRenderTransformPivot({X = 0, Y = 0.5})
                widget:SetRenderTransformAngle(command.kind == "line" and math.deg(math.atan(command.endY - command.y, command.endX - command.x)) or 0)
            end
        end
        local drawn, drawError = pcall(drawPrimitive)
        if not drawn then
            -- Pooled UMG widgets can become stale wrappers after native UMG
            -- screens or level changes. Drop that entry and rebuild once.
            local stale = pool[index]
            pool[index] = nil
            if stale and valid(stale.widget) then
                cleanup(self, function() stale.widget:RemoveFromParent() end)
            end
            local retried, retryError = pcall(drawPrimitive)
            if not retried then error(retryError or drawError, 0) end
        end
        end
    end
    for id,entry in pairs(self.inputs or {}) do
        if not inputs[id] then
            if valid(entry.widget) then cleanup(self,function() entry.widget:SetVisibility(2) end) else self.inputs[id]=nil end
        end
    end
    for id,entry in pairs(self.scrolls or {}) do
        if not scrolls[id] then
            if valid(entry.widget) then cleanup(self,function() entry.widget:SetVisibility(2) end) else self.scrolls[id]=nil end
        end
    end
    if self.mouse then
        for id,entry in pairs(self.mouse.buttons) do
            if not buttons[id] then entry.visible=false;if valid(entry.host) then entry.host:SetVisibility(2) end end
        end
    end
    for _, entry in ipairs({{self.textPool, texts}, {self.barPool, bars}}) do
        for index = entry[2] + 1, #entry[1] do
            local item = entry[1][index]
            if item.attached and valid(item.widget) then item.widget:RemoveFromParent() end
            item.attached = false
        end
    end
    if not valid(self.host) then self:discard(true); return nil, "panel host became invalid" end
    self.host:SetDesiredSizeInViewport({X = scene.width * scale, Y = scene.height * scale})
    self.host:SetPositionInViewport({X = scene.marginX or scene.margin or 0, Y = scene.marginY or scene.margin or 0}, true)
    if not self.attached then self.host:AddToViewport(self.options.zOrder or 9900); self.attached = true end
    self.host:SetVisibility(self.options.passive and 3 or 4)
    if self.mouse then self.mouse:show() end
    self.lastModel, self.lastScene = model, scene
    return true
end
function Renderer:input(id)
    if not self.attached or not self:isCurrent() then return nil,'view_not_current' end
    local entry=self.inputs and self.inputs[id]
    if not entry or not valid(entry.widget) then return nil,'input_widget_unavailable' end
    local read,value=pcall(function() return entry.widget:GetText() end)
    if not read then self.inputError=tostring(value);return nil,self.inputError end
    if type(value)=='string' then return value end
    local text
    local U=_G.OutlawMenuUtil
    if U and U.safeString then text=U.safeString(value) end
    if type(text)=='string' then return text end
    self.inputError='Input text conversion did not return a string'
    return nil,self.inputError
end
function Renderer:focusInput(id)
    if not self.attached or not self:isCurrent() then return false end
    local entry=self.inputs and self.inputs[id]
    if not entry or not valid(entry.widget) then return false end
    local ok=pcall(function() entry.widget:SetKeyboardFocus() end)
    if ok then self.focusedInput=id end
    return ok
end
function Renderer:clearInputFocus()
    if not self.focusedInput then return false end
    local entry=self.inputs and self.inputs[self.focusedInput]
    self.focusedInput=nil
    if entry and valid(entry.widget) then pcall(function() entry.widget:ClearKeyboardFocus() end) end
    if self.mouse and self.mouse.refocusHost then pcall(self.mouse.refocusHost,self.mouse) end
    return true
end
return Canvas
