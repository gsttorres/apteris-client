-- Previa do tema "Ferro e Brasa" sem precisar entrar no jogo.
-- Uso (so para teste): copie este arquivo para a pasta do cliente e chame no fim do
-- otclientrc.lua:   pcall(dofile, 'theme_preview.lua')
-- Variavel THEME_PREVIEW_MODE: 'widgets' (janela de amostra na tela de login) ou 'game'
-- (mostra a interface do jogo vazia, com paineis laterais, console e barras).
local mode = THEME_PREVIEW_MODE or 'widgets'

local function try(f, ...)
    local ok, err = pcall(f, ...)
    if not ok then g_logger.warning('[theme_preview] ' .. tostring(err)) end
end

local function sampleWindow(parent, x, y)
    local w = g_ui.createWidget('MainWindow', parent)
    w:setText('Ferro e Brasa')
    w:setSize({ width = 300, height = 330 })
    if x then
        w:breakAnchors()
        w:setPosition({ x = x, y = y })
    end

    local function add(style, props)
        local c = g_ui.createWidget(style, w)
        for k, v in pairs(props or {}) do
            local setter = c['set' .. k:sub(1, 1):upper() .. k:sub(2)]
            if setter then setter(c, v) end
        end
        return c
    end

    local lbl = add('Label', { text = 'Texto normal da janela' })
    lbl:addAnchor(AnchorTop, 'parent', AnchorTop)
    lbl:addAnchor(AnchorLeft, 'parent', AnchorLeft)

    local edit = add('TextEdit', { text = 'Campo de texto' })
    edit:addAnchor(AnchorTop, 'prev', AnchorBottom)
    edit:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    edit:addAnchor(AnchorRight, 'parent', AnchorRight)
    edit:setMarginTop(6)

    local list = add('TextList', {})
    list:setHeight(90)
    list:addAnchor(AnchorTop, 'prev', AnchorBottom)
    list:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    list:addAnchor(AnchorRight, 'parent', AnchorRight)
    list:setMarginTop(6)
    list:setMarginRight(14)
    local sb = add('VerticalScrollBar', {})
    sb:addAnchor(AnchorTop, 'prev', AnchorTop)
    sb:addAnchor(AnchorBottom, 'prev', AnchorBottom)
    sb:addAnchor(AnchorLeft, 'prev', AnchorRight)
    list:setVerticalScrollBar(sb)
    for i = 1, 12 do
        local item = g_ui.createWidget('ListRowComplex', list) or g_ui.createWidget('Label', list)
        item:setText('Item da lista ' .. i)
        item:setFocusable(true)
        item:setPhantom(false)
        if i == 2 then list:focusChild(item) end
    end

    local cb = add('CheckBox', { text = 'Caixa marcada' })
    cb:setChecked(true)
    cb:addAnchor(AnchorTop, 'parent', AnchorTop)
    cb:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    cb:setMarginTop(130)
    cb:setWidth(150)

    local pb = add('ProgressBar', {})
    pb:setPercent(62)
    pb:setText('62%')
    pb:addAnchor(AnchorTop, 'prev', AnchorBottom)
    pb:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    pb:addAnchor(AnchorRight, 'parent', AnchorRight)
    pb:setMarginTop(8)

    local tabs = add('TabBar', {})
    tabs:addAnchor(AnchorTop, 'prev', AnchorBottom)
    tabs:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    tabs:addAnchor(AnchorRight, 'parent', AnchorRight)
    tabs:setMarginTop(8)
    tabs:setHeight(22)
    try(function()
        tabs:addTab('Geral')
        tabs:addTab('Loot')
        tabs:addTab('Chat')
    end)

    local sep = add('HorizontalSeparator', {})
    sep:addAnchor(AnchorTop, 'prev', AnchorBottom)
    sep:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    sep:addAnchor(AnchorRight, 'parent', AnchorRight)
    sep:setMarginTop(36)

    local ok = add('ButtonBrasa', { text = 'Entrar' })
    ok:addAnchor(AnchorBottom, 'parent', AnchorBottom)
    ok:addAnchor(AnchorRight, 'parent', AnchorRight)
    ok:setWidth(64)
    local cancel = add('Button', { text = 'Cancelar' })
    cancel:addAnchor(AnchorBottom, 'parent', AnchorBottom)
    cancel:addAnchor(AnchorRight, 'prev', AnchorLeft)
    cancel:setMarginRight(6)
    cancel:setWidth(64)
    local off = add('Button', { text = 'Inativo' })
    off:setEnabled(false)
    off:addAnchor(AnchorBottom, 'parent', AnchorBottom)
    off:addAnchor(AnchorRight, 'prev', AnchorLeft)
    off:setMarginRight(6)
    off:setWidth(64)
    return w
end

scheduleEvent(function()
    if mode == 'widgets' then
        try(sampleWindow, rootWidget, 20, 80)
        try(function()
            local nw = g_ui.createWidget('NewMainWindow', rootWidget)
            nw:setText('Janela secundaria')
            nw:setSize({ width = 220, height = 110 })
            nw:breakAnchors()
            nw:setPosition({ x = 20, y = 430 })
        end)
        if THEME_PREVIEW_BOXES then
            try(function() displayCancelBox(tr('Please wait'), tr('Connecting to login server...')) end)
        end
        return
    end

    if mode == 'nexttheme' then
        -- mesmo efeito de clicar na seta da direita N vezes (THEME_PREVIEW_STEPS)
        for _ = 1, (THEME_PREVIEW_STEPS or 1) do
            try(function() modules.client_loginthemes.nextTheme() end)
        end
        return
    end

    if mode == 'selecttheme' then
        try(function() modules.client_loginthemes.selectTheme(THEME_PREVIEW_ID) end)
        return
    end

    if mode == 'chars' then
        -- lista de personagens com dados ficticios (nao conecta em nada)
        try(function()
            local chars = {
                { name = 'Brasa Ardente', worldName = 'Apteris', worldIp = '127.0.0.1', worldPort = 7172, level = 87, vocation = 'Elite Knight', main = true },
                { name = 'Ferro Velho', worldName = 'Apteris', worldIp = '127.0.0.1', worldPort = 7172, level = 42, vocation = 'Royal Paladin' },
                { name = 'Cinza Fria', worldName = 'Apteris', worldIp = '127.0.0.1', worldPort = 7172, level = 15, vocation = 'Sorcerer' },
            }
            local account = { status = 0, subStatus = 1, premDays = 30 }
            modules.client_entergame.EnterGame.hide()
            modules.client_entergame.CharacterList.create(chars, account)
            modules.client_entergame.CharacterList.show()
        end)
        return
    end

    if mode == 'login' then
        -- usa a conta ja salva nos campos (igual a clicar em "Entrar"), depois entra
        -- com o primeiro personagem da lista
        try(function() modules.client_entergame.EnterGame.doLogin() end)
        scheduleEvent(function()
            try(function() modules.client_entergame.CharacterList.doLogin() end)
        end, THEME_PREVIEW_CHAR_DELAY or 6000)
        return
    end

    -- modo 'game': interface do jogo sem mapa (sem servidor), com mini-janelas de amostra
    local function hideLogin()
        try(function() modules.client_entergame.EnterGame.hide() end)
        try(function() modules.client_entergame.EnterGame.hidePanels() end)
        try(function() modules.client_background.hide() end)
    end
    hideLogin()
    try(function() modules.game_interface.getRootPanel():show() end)
    try(function() modules.game_interface.setupViewMode(0) end)
    try(function() modules.game_mainpanel.optionsController:onGameStart() end)
    try(function() modules.game_actionbar.setupActionBar(1) end)

    local function sampleMini(panel, title, rows, height)
        local mw = g_ui.createWidget('MiniWindow', panel)
        mw:setText(title)
        local t = mw:getChildById('miniwindowTitle') or mw:recursiveGetChildById('miniwindowTitle')
        if t then t:setText(title) end
        mw:setHeight(height or 160)
        local contents = mw:getChildById('contentsPanel')
        for i = 1, rows do
            local l = g_ui.createWidget('Label', contents)
            l:setText(title .. ' - linha ' .. i)
            l:setMarginLeft(6)
        end
        try(function() contents:setLayout(UIVerticalLayout.create(contents)) end)
        try(function() mw:setup() end)
        mw:open()
        return mw
    end
    try(function()
        local right = modules.game_interface.getRightPanel()
        sampleMini(right, 'Skills', 6, 140)
        sampleMini(right, 'Battle', 3, 100)
    end)
    try(function()
        local left = modules.game_interface.getLeftPanel()
        if left and left:isVisible() then sampleMini(left, 'Mochila', 2, 90) end
    end)
    try(function()
        local tab = modules.game_console.getTab(tr('Local Chat'))
        modules.game_console.addTabText('Apteris: Bem-vindo ao tema Ferro e Brasa.', SpeakTypesSettings.say, tab)
        modules.game_console.addTabText('Mensagem privada de teste.', SpeakTypesSettings.privatePlayerToPlayer, tab)
    end)
    scheduleEvent(hideLogin, 800)
    scheduleEvent(hideLogin, 2500)
end, 1500)
