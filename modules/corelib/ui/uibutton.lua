-- @docclass
UIButton = extends(UIWidget, 'UIButton')

function UIButton.create()
    local button = UIButton.internalCreate()
    button:setFocusable(false)
    button:setClickSound(2774)
    button.cursorPushed = false
    return button
end

-- Apteris: texto dos botoes do tema (estilo com &runicText) na fonte runica do login, no maior
-- tamanho que cabe inteiro no botao; se nem a menor couber, fonte de texto
local RUNIC_FONTS = { 'apteris-runic-10', 'apteris-runic-8', 'apteris-runic-7' }
local RUNIC_FALLBACK = 'apteris-text-bold-7'

function UIButton:fitRunicText()
    if not self.runicText or self.fittingText or self:getText() == '' then
        return
    end
    local width, height = self:getWidth(), self:getHeight()
    local key = self:getText() .. width .. 'x' .. height
    if width < 1 or self.fittedText == key then
        return
    end
    self.fittedText, self.fittingText = key, true
    local chosen = RUNIC_FALLBACK
    for _, font in ipairs(RUNIC_FONTS) do
        if font ~= 'apteris-runic-10' or height >= 26 then
            self:setFont(font)
            if self:getTextSize().width <= width - (font == 'apteris-runic-7' and 2 or 8) then
                chosen = font
                break
            end
        end
    end
    self:setFont(chosen)
    self.fittingText = nil
end

function UIButton:onSetup()
    self:fitRunicText()
end

function UIButton:onTextChange()
    self:fitRunicText()
end

function UIButton:onGeometryChange()
    self:fitRunicText()
end

function UIButton:onMouseRelease(pos, button)
    return self:isPressed()
end

function UIButton:onDestroy()
    -- Clean up cursor if it was pushed
    if self.cursorPushed then
        if modules.client_options and modules.client_options.getOption('nativeCursor') then
            g_window.restoreMouseCursor()
        else
            g_mouse.popCursor('pointerbutton')
        end
        self.cursorPushed = false
    end
end

function UIButton:onHoverChange(hovered)
    if not modules.client_options then
        UIWidget.onHoverChange(self, hovered)
        return
    end
    
    local nativeCursor = modules.client_options.getOption('nativeCursor')
    local animatedCursor = modules.client_options.getOption('showAnimatedCursor')
    
    -- Animated cursor mode - show pointer button on hover
    if animatedCursor and not nativeCursor then
        if hovered then
            -- Only push if we haven't already
            if not self.cursorPushed then
                g_mouse.pushCursor('pointerbutton')
                self.cursorPushed = true
            end
        else
            -- Only pop if we pushed
            if self.cursorPushed then
                g_mouse.popCursor('pointerbutton')
                self.cursorPushed = false
            end
        end
    elseif nativeCursor then
        -- Native cursor mode - use hand pointer
        if hovered then
            if not self.cursorPushed then
                g_window.setSystemCursor('hand')
                self.cursorPushed = true
            end
        else
            if self.cursorPushed then
                g_window.restoreMouseCursor()
                self.cursorPushed = false
            end
        end
    end
    -- When both are disabled, use default Tibia cursors (no animation)
    -- The cursor is already set to default, so we don't need to change it
    UIWidget.onHoverChange(self, hovered)
end
