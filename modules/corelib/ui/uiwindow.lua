-- @docclass
UIWindow = extends(UIWidget, 'UIWindow')

function UIWindow.create()
    local window = UIWindow.internalCreate()
    window:setTextAlign(AlignTopCenter)
    window:setDraggable(true)
    window:setAutoFocusPolicy(AutoFocusFirst)
    window.hotkeyBlock = false
    return window
end

-- Apteris: titulo na fonte runica, no maior tamanho que cabe na janela. `titleBand` vem do estilo:
-- big (barra alta, MainWindow) ou small (barra baixa, NewWindow)
local TITLE_FONTS = {
    big = { { 'apteris-runic-11', 4 }, { 'apteris-runic-10', 4 }, { 'apteris-runic-8', 6 }, { 'apteris-runic-7', 8 } },
    small = { { 'apteris-runic-8', 1 }, { 'apteris-runic-7', 3 } }
}

local function fitTitle(self)
    local fonts = TITLE_FONTS[self.titleBand]
    if not fonts or self.fittingTitle or self:getText() == '' or self:getWidth() < 1 then
        return
    end
    local key = self:getText() .. self:getWidth()
    if self.fittedTitle == key then
        return
    end
    self.fittedTitle, self.fittingTitle = key, true
    for _, font in ipairs(fonts) do
        self:setFont(font[1])
        self:setTextOffset({ x = 0, y = font[2] })
        if self:getTextSize().width <= self:getWidth() - 28 then
            break
        end
    end
    self.fittingTitle = nil
end

function UIWindow:onSetup()
    fitTitle(self)
end

function UIWindow:onTextChange()
    fitTitle(self)
end

function UIWindow:onGeometryChange()
    fitTitle(self)
end

function UIWindow:onKeyPress(keyCode, keyboardModifiers, autoRepeatTicks)
    if autoRepeatTicks > 0 then
        return false
    end
    if keyboardModifiers == KeyboardNoModifier then
        if keyCode == KeyEnter then
            signalcall(self.onEnter, self)
        elseif keyCode == KeyEscape then
            signalcall(self.onEscape, self)
        end
    end
end

function UIWindow:onFocusChange(focused)
    if focused then
        self:raise()
    end
end

function UIWindow:onDragEnter(mousePos)
    self:breakAnchors()
    self.movingReference = {
        x = mousePos.x - self:getX(),
        y = mousePos.y - self:getY()
    }
    return true
end

function UIWindow:onDragLeave(droppedWidget, mousePos)
    -- TODO: auto detect and reconnect anchors
end

function UIWindow:onDragMove(mousePos, mouseMoved)
    local pos = {
        x = mousePos.x - self.movingReference.x,
        y = mousePos.y - self.movingReference.y
    }
    self:setPosition(pos)
    self:bindRectToParent()
end

function UIWindow:onDestroy()
    if self.hotkeyBlock then
        self.hotkeyBlock.release()
        self.hotkeyBlock = false
    end
end
