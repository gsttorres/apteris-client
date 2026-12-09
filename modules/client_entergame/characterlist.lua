CharacterList = {}

-- private variables
local charactersWindow
local loadBox
local characterList
local errorBox
local waitingWindow
local updateWaitEvent
local resendWaitEvent
local loginEvent

-- functionality
local panelSort
local showHiddenCheckbox
local showOutfitsCheckbox
local premiumBenefitsPanel
local premiumButton
local suppressCheckCallbacks = false

local function setCheckedWithoutCallback(widget, checked)
    if not widget then return end
    suppressCheckCallbacks = true
    widget:setChecked(checked)
    suppressCheckCallbacks = false
end

local SORT_COLUMN = {
    Character = 1,
    Status = 2,
    Level = 3,
    Vocation = 4,
    World = 5
}

local SORT_BUTTON_IDS = {
    [SORT_COLUMN.Character] = 'characterSort',
    [SORT_COLUMN.Status] = 'statusSort',
    [SORT_COLUMN.Level] = 'levelSort',
    [SORT_COLUMN.Vocation] = 'vocationSort',
    [SORT_COLUMN.World] = 'worldSort'
}

local SHOW_HIDDEN_SETTING = 'characterlist-show-hidden'
local SORT_COLUMN_SETTING = 'characterlist-sort-column'
local SORT_ASCENDING_SETTING = 'characterlist-sort-ascending'
local PINNED_CHARACTERS_SETTING = 'characterlist-pinned-characters'
--[[
    Controls whether the "Premium Benefits Include" panel is visible.

    true  -> panel is displayed
    false -> panel is hidden
]]
local SHOW_PREMIUM_WIDGETS = true

-- autoReconnect Button
local autoReconnectButton
local autoReconnectEvent
local lastLogout = 0
local function removeAutoReconnectEvent() --prevent
    if autoReconnectEvent then
        removeEvent(autoReconnectEvent)
        autoReconnectEvent = nil
    end
end

local function resetUIReferences()
    characterList = nil
    panelSort = nil
    showHiddenCheckbox = nil
    showOutfitsCheckbox = nil
    premiumBenefitsPanel = nil
    premiumButton = nil
end

local function toBoolean(value, default)
    if value == nil then return default == true end
    local t = type(value)
    if t == 'boolean' then return value end
    if t == 'number' then return value ~= 0 end
    if t == 'string' then
        local v = string.lower(value)
        if v == 'true' or v == '1' then return true end
        if v == 'false' or v == '0' or v == '' then return false end
    end
    return value and true or false
end

local function shouldShowAppearance()
    return g_game.getFeature(GameEnterGameShowAppearance)
end

local function isPremiumAccount(account)
    if not account then
        return false
    end

    if account.subStatus == SubscriptionStatus.Premium then
        return true
    end

    local premDays = tonumber(account.premDays)
    return premDays ~= nil and premDays > 0
end

local function updatePremiumBenefitsVisibility(account)
    local showBenefits = shouldShowAppearance() and SHOW_PREMIUM_WIDGETS and not isPremiumAccount(account)
    if premiumBenefitsPanel then
        premiumBenefitsPanel:setVisible(showBenefits)
        if showBenefits then
            premiumBenefitsPanel:setHeight(120)
            premiumBenefitsPanel:setMarginBottom(6)
        else
            premiumBenefitsPanel:setHeight(0)
            premiumBenefitsPanel:setMarginBottom(0)
        end
    end
    if premiumButton then
        premiumButton:setVisible(showBenefits)
    end
end

local function getShowHiddenCharacters()
    return g_settings.getBoolean(SHOW_HIDDEN_SETTING, true)
end

local function setShowHiddenCharacters(value)
    g_settings.set(SHOW_HIDDEN_SETTING, value)
end

local function getShowOutfits()
    return toBoolean(modules.client_options.getOption('showOutfitsOnList'), true)
end

local function setShowOutfits(value)
    value = toBoolean(value, true)
    modules.client_options.setOption('showOutfitsOnList', value)
end

local function getSortColumn()
    local sortColumn = g_settings.getNumber(SORT_COLUMN_SETTING, SORT_COLUMN.Character)
    if sortColumn < SORT_COLUMN.Character or sortColumn > SORT_COLUMN.World then
        sortColumn = SORT_COLUMN.Character
    end
    return sortColumn
end

local function getSortAscending()
    return g_settings.getBoolean(SORT_ASCENDING_SETTING, true)
end

local function getCharacterStatusValue(characterInfo)
    local main = characterInfo.main and 0 or 1
    local hidden = characterInfo.hidden and 0 or 1
    local dailyReward = tonumber(characterInfo.dailyreward) == 0 and 0 or 1
    return main * 100 + hidden * 10 + dailyReward
end

local function getPinnedCharacters()
    local rawPinnedCharacters = g_settings.getNode(PINNED_CHARACTERS_SETTING)
    if type(rawPinnedCharacters) ~= 'table' then
        return {}
    end

    local pinnedCharacters = {}

    -- Legacy compatibility: normalize array/string shapes into a pinKey->true map.
    for key, value in pairs(rawPinnedCharacters) do
        if type(key) == 'number' then
            if type(value) == 'string' and value ~= '' then
                pinnedCharacters[value] = true
            end
        elseif type(key) == 'string' then
            if value == true then
                pinnedCharacters[key] = true
            elseif type(value) == 'number' then
                if value ~= 0 then
                    pinnedCharacters[key] = true
                end
            elseif type(value) == 'string' then
                local normalizedValue = string.lower(value)
                if normalizedValue == 'true' or normalizedValue == '1' then
                    pinnedCharacters[key] = true
                end
            end
        end
    end

    return pinnedCharacters
end

local function setPinnedCharacters(characters)
    g_settings.setNode(PINNED_CHARACTERS_SETTING, characters)
end

local function getCharacterPinKey(characterName, worldName)
    local name = tostring(characterName or '')
    if name == '' then
        return nil
    end

    return string.format('%s|%s', name, tostring(worldName or ''))
end

local function isCharacterPinned(characterName, worldName, pinnedLookup)
    local pinKey = getCharacterPinKey(characterName, worldName)
    if not pinKey then
        return false
    end

    local pinnedCharacters = pinnedLookup or getPinnedCharacters()
    if pinnedCharacters[pinKey] == true then
        return true
    end

    -- Legacy compatibility: old entries were keyed only by character name.
    return pinnedCharacters[tostring(characterName)] == true
end

local function setCharacterPinned(characterName, worldName, isPinned)
    local pinKey = getCharacterPinKey(characterName, worldName)
    if not pinKey then
        return
    end

    local pinnedCharacters = getPinnedCharacters()
    pinnedCharacters[pinKey] = isPinned and true or nil
    pinnedCharacters[tostring(characterName)] = nil
    setPinnedCharacters(pinnedCharacters)
end

local function toLowerText(value)
    return string.lower(tostring(value or ''))
end

local function toNumberValue(value)
    if type(value) == 'number' then
        return value
    end

    local numericValue = tonumber(value)
    if numericValue then
        return numericValue
    end

    if type(value) == 'string' then
        numericValue = tonumber((value:gsub('[^%d%-%.]', '')))
        if numericValue then
            return numericValue
        end
    end

    return 0
end

local PVP_TYPE_LABELS = {
    [0] = 'Open PvP',
    [1] = 'Optional PvP',
    [2] = 'Hardcore PvP',
    [3] = 'Retro Open PvP',
    [4] = 'Retro Hardcore PvP',
}

local function getPvpTypeText(pvpType)
    if pvpType == nil then
        return nil
    end

    local label = PVP_TYPE_LABELS[tonumber(pvpType) or pvpType]
    if label then
        return tr(label)
    end

    if type(pvpType) == 'string' and pvpType ~= '' then
        return pvpType
    end

    return nil
end

local function getCharacterWorldLabel(characterInfo)
    local worldName = tostring(characterInfo.worldName or '')
    if worldName == '' then
        return worldName
    end

    local pvpTypeText = getPvpTypeText(characterInfo.pvptype)
    if not pvpTypeText or pvpTypeText == '' then
        return worldName
    end

    return string.format('%s\n(%s)', worldName, pvpTypeText)
end

local function compareCharacters(a, b, sortColumn, sortAscending, pinnedLookup)
    local prioritizePinned = sortColumn ~= SORT_COLUMN.Level
    if prioritizePinned then
        local aPinned = isCharacterPinned(a.name, a.worldName, pinnedLookup)
        local bPinned = isCharacterPinned(b.name, b.worldName, pinnedLookup)
        if aPinned ~= bPinned then return aPinned end
    end

    local aValue, bValue
    if sortColumn == SORT_COLUMN.Character then
        aValue, bValue = toLowerText(a.name), toLowerText(b.name)
    elseif sortColumn == SORT_COLUMN.Status then
        aValue, bValue = getCharacterStatusValue(a), getCharacterStatusValue(b)
    elseif sortColumn == SORT_COLUMN.Level then
        aValue, bValue = toNumberValue(a.level), toNumberValue(b.level)
    elseif sortColumn == SORT_COLUMN.Vocation then
        aValue, bValue = toLowerText(a.vocation), toLowerText(b.vocation)
    else
        aValue, bValue = toLowerText(a.worldName), toLowerText(b.worldName)
    end

    if aValue == bValue then
        aValue, bValue = toLowerText(a.name), toLowerText(b.name)
        if aValue == bValue then
            aValue, bValue = toLowerText(a.worldName), toLowerText(b.worldName)
        end
    end

    if sortAscending then return aValue < bValue end
    return aValue > bValue
end

local function updateSortButtons()
    if not panelSort or not shouldShowAppearance() then
        return
    end

    local sortColumn = getSortColumn()
    local sortAscending = getSortAscending()
    for column = SORT_COLUMN.Character, SORT_COLUMN.World do
        local button = panelSort:getChildById(SORT_BUTTON_IDS[column])
        if button then
            local isSelected = column == sortColumn
            button:setOn(isSelected)
            button:setChecked(isSelected and sortAscending or false, true)
        end
    end
end

local function buildCharacters(pinnedLookup)
    local characters = {}
    if not G.characters then
        return characters
    end

    local showAppearance = shouldShowAppearance()
    local showHidden = not showAppearance or getShowHiddenCharacters()
    local apterisLayout = charactersWindow and charactersWindow.apterisCards
    for _, characterInfo in ipairs(G.characters) do
        if showHidden or not characterInfo.hidden then
            table.insert(characters, characterInfo)
        end
    end

    if showAppearance or apterisLayout then
        local sortColumn = getSortColumn()
        local sortAscending = getSortAscending()
        table.sort(characters, function(a, b)
            return compareCharacters(a, b, sortColumn, sortAscending, pinnedLookup)
        end)
    end

    return characters
end

-- private functions
local function tryLogin(charInfo, tries)
    tries = tries or 1

    if tries > 50 then
        return
    end

    if g_game.isOnline() then
        if tries == 1 then
            g_game.safeLogout()
			if loginEvent then
				removeEvent(loginEvent)
				loginEvent = nil
			end
        end
        loginEvent = scheduleEvent(function()
            tryLogin(charInfo, tries + 1)
        end, 100)
        return
    end

    CharacterList.hide()

    g_game.loginWorld(G.account, G.password, charInfo.worldName, charInfo.worldHost, charInfo.worldPort,
                      charInfo.characterName, G.authenticatorToken, G.sessionKey)

    loadBox = displayCancelBox(tr('Please wait'), tr('Connecting to game server...'))
    loadBox:setImageSource('/images/ui/apteris_window_login')
    connect(loadBox, {
        onCancel = function()
            loadBox = nil
            g_game.cancelLogin()
            CharacterList.show()
        end
    })

    -- save last used character
    g_settings.set('last-used-character', charInfo.characterName)
    g_settings.set('last-used-world', charInfo.worldName)
    removeAutoReconnectEvent()
end

local function updateWait(timeStart, timeEnd)
    if waitingWindow then
        local time = g_clock.seconds()
        if time <= timeEnd then
            local percent = ((time - timeStart) / (timeEnd - timeStart)) * 100
            local timeStr = string.format('%.0f', timeEnd - time)

            local progressBar = waitingWindow:getChildById('progressBar')
            progressBar:setPercent(percent)

            local label = waitingWindow:getChildById('timeLabel')
            label:setText(tr('Trying to reconnect in %s seconds.', timeStr))

            updateWaitEvent = scheduleEvent(function()
                updateWait(timeStart, timeEnd)
            end, 1000 * progressBar:getPercentPixels() / 100 * (timeEnd - timeStart))
            return true
        end
    end

    if updateWaitEvent then
        updateWaitEvent:cancel()
        updateWaitEvent = nil
    end
end

local function resendWait()
    if waitingWindow then
        waitingWindow:destroy()
        waitingWindow = nil

        if updateWaitEvent then
            updateWaitEvent:cancel()
            updateWaitEvent = nil
        end

        if charactersWindow then
            local selected = characterList:getFocusedChild()
            if selected then
                local charInfo = {
                    worldHost = selected.worldHost,
                    worldPort = selected.worldPort,
                    worldName = selected.worldName,
                    characterName = selected.characterName,
                    characterLevel = selected.characterLevel,
                    main = selected.main,
                    dailyreward = selected.dailyreward,
                    hidden = selected.hidden,
                    outfitid = selected.outfitid,
                    headcolor = selected.headcolor,
                    torsocolor = selected.torsocolor,
                    legscolor = selected.legscolor,
                    detailcolor = selected.detailcolor,
                    addonsflags = selected.addonsflags,
                    characterVocation = selected.characterVocation
                }
                tryLogin(charInfo)
            end
        end
    end
end

local function onLoginWait(message, time)
    CharacterList.destroyLoadBox()

    waitingWindow = g_ui.displayUI('waitinglist')

    local label = waitingWindow:getChildById('infoLabel')
    label:setText(message)

    updateWaitEvent = scheduleEvent(function()
        updateWait(g_clock.seconds(), g_clock.seconds() + time)
    end, 0)
    resendWaitEvent = scheduleEvent(resendWait, time * 1000)
end

function onGameLoginError(message)
    CharacterList.destroyLoadBox()
    errorBox = displayErrorBox(tr('Login Error'), message)
    errorBox.onOk = function()
        errorBox = nil
        CharacterList.showAgain()
    end
end

function onGameSessionEnd(reason)
    CharacterList.destroyLoadBox()
    CharacterList.showAgain()
end

function onGameConnectionError(message, code)
    CharacterList.destroyLoadBox()
    local text = translateNetworkError(code, g_game.getProtocolGame() and g_game.getProtocolGame():isConnecting(),
                                       message)
    errorBox = displayErrorBox(tr('Connection Error'), text)
    errorBox.onOk = function()
        errorBox = nil
        CharacterList.showAgain()
    end
end

function onGameUpdateNeeded(signature)
    CharacterList.destroyLoadBox()
    errorBox = displayErrorBox(tr('Update needed'), tr('Enter with your account again to update your client.'))
    errorBox.onOk = function()
        errorBox = nil
        CharacterList.showAgain()
    end
end

function onSortButtonClick(button, columnIndex)
    if not shouldShowAppearance() then
        return
    end

    local sortColumn = getSortColumn()
    local sortAscending = getSortAscending()
    if sortColumn == columnIndex then
        sortAscending = not sortAscending
    else
        sortColumn = columnIndex
        sortAscending = true
    end

    g_settings.set(SORT_COLUMN_SETTING, sortColumn)
    g_settings.set(SORT_ASCENDING_SETTING, sortAscending)
    CharacterList.rebuildCharactersList()
end

function onShowHiddenCharacters(widget, isChecked)
    if suppressCheckCallbacks then return end
    setShowHiddenCharacters(isChecked)
    CharacterList.rebuildCharactersList()
end

function onShowOutfits(widget, isChecked)
    if suppressCheckCallbacks then return end
    setShowOutfits(isChecked)
    CharacterList.updateCharactersAppearances(isChecked)
end

function onPinCharacter(widget, isChecked)
    if suppressCheckCallbacks then return end
    if not shouldShowAppearance() then return end

    local parentWidget = widget and widget:getParent()
    if not parentWidget or not parentWidget.characterName then
        return
    end

    setCharacterPinned(parentWidget.characterName, parentWidget.worldName, toBoolean(isChecked, false))
    CharacterList.rebuildCharactersList()
end

function onPremiumButtonClick(widget)
    if Services and Services.getCoinsUrl and Services.getCoinsUrl ~= '' then
        g_platform.openUrl(Services.getCoinsUrl)
        return
    end
    local info = debug.getinfo(1, "Slfn")
    local filename = info.short_src or "unknown_file"
    local line = info.currentline or 0
    local funcname = info.name or "unknown_function"
    displayInfoBox(
        tr('Information'),
        string.format(
            "[%s:%d - %s] Premium URL not configured. Please contact the server administrator.",
            filename,
            line,
            funcname
        )
    )
end

-- public functions
function CharacterList.init()
    connect(g_game, {
        onLoginError = onGameLoginError
    })
    connect(g_game, {
        onSessionEnd = onGameSessionEnd
    })
    connect(g_game, {
        onUpdateNeeded = onGameUpdateNeeded
    })
    connect(g_game, {
        onConnectionError = onGameConnectionError
    })
    connect(g_game, {
        onGameStart = CharacterList.destroyLoadBox
    })
    connect(g_game, {
        onLoginWait = onLoginWait
    })
    connect(g_game, {
        onGameEnd = CharacterList.showAgain
    })
    connect(g_game, {
        onLogout = onLogout
    })

    if G.characters then
        CharacterList.create(G.characters, G.characterAccount)
    end
end

function CharacterList.terminate()
    disconnect(g_game, {
        onLoginError = onGameLoginError
    })
    disconnect(g_game, {
        onSessionEnd = onGameSessionEnd
    })
    disconnect(g_game, {
        onUpdateNeeded = onGameUpdateNeeded
    })
    disconnect(g_game, {
        onConnectionError = onGameConnectionError
    })
    disconnect(g_game, {
        onGameStart = CharacterList.destroyLoadBox
    })
    disconnect(g_game, {
        onLoginWait = onLoginWait
    })
    disconnect(g_game, {
        onGameEnd = CharacterList.showAgain
    })
    disconnect(g_game, {
        onLogout = onLogout
    })

    if charactersWindow then
        resetUIReferences()
        charactersWindow:destroy()
        charactersWindow = nil
    end

    if loadBox then
        g_game.cancelLogin()
        loadBox:destroy()
        loadBox = nil
    end

    if waitingWindow then
        waitingWindow:destroy()
        waitingWindow = nil
    end

    if updateWaitEvent then
        removeEvent(updateWaitEvent)
        updateWaitEvent = nil
    end

    if resendWaitEvent then
        removeEvent(resendWaitEvent)
        resendWaitEvent = nil
    end

    if loginEvent then
        removeEvent(loginEvent)
        loginEvent = nil
    end

    removeAutoReconnectEvent()
    destroyCreateAccount()

    CharacterList = nil
end

-- ---------------------------------------------------------------------------
-- Apteris: tela cheia de selecao (charselect.otui)
-- ---------------------------------------------------------------------------
local APTERIS_SORTS = {
    { column = SORT_COLUMN.Level, ascending = false, text = 'Descending by level' },
    { column = SORT_COLUMN.Level, ascending = true, text = 'Ascending by level' },
    { column = SORT_COLUMN.Character, ascending = true, text = 'Name A-Z' },
    { column = SORT_COLUMN.Character, ascending = false, text = 'Name Z-A' },
}

local function apterisSortIndex()
    local column, ascending = getSortColumn(), getSortAscending()
    for i, sort in ipairs(APTERIS_SORTS) do
        if sort.column == column and sort.ascending == ascending then
            return i
        end
    end
    return 1
end

local function updateApterisSortButton()
    local button = charactersWindow and charactersWindow:recursiveGetChildById('sortButton')
    if button then
        button:setText(tr(APTERIS_SORTS[apterisSortIndex()].text) .. '  v')
    end
end

function onApterisSortClick()
    local nextSort = APTERIS_SORTS[apterisSortIndex() % #APTERIS_SORTS + 1]
    g_settings.set(SORT_COLUMN_SETTING, nextSort.column)
    g_settings.set(SORT_ASCENDING_SETTING, nextSort.ascending)
    CharacterList.rebuildCharactersList()
    updateApterisSortButton()
end

-- links da barra (init.lua: Services.apterisWebsite, apterisDiscord, apterisYoutube)
function apterisOpenLink(key)
    local url = Services and Services[key]
    if url and url ~= '' then
        g_platform.openUrl(url)
    end
end

-- Diorama: ilha flutuante montada com sprites do proprio jogo, composta como o mapa do
-- Tibia: chao primeiro, depois os objetos de cima para baixo (quem esta mais embaixo
-- cobre quem esta atras), itens grandes ancorados no canto inferior direito do tile e
-- pedras soltas em posicoes livres (fora da grade) para a borda e o paredao ficarem
-- organicos. Escala 2x inteira para o pixel art continuar nitido.
local DIO_SCALE = 2
local DIO_TILE = 32 * DIO_SCALE
-- G = topo de grama. O paredao de pedra nasce sozinho embaixo das bordas.
local DIORAMA_SHAPE = {
    '....GGG...',
    '...GGGGGG.',
    '..GGGGGGGG',
    '.GGGGGGGGG',
    'GGGGGGGGGG',
    '.GGGGGGGG.',
    '..GGGGGG..',
    '...GGGG...',
    '....GG....',
}
local DIO_CX, DIO_CY = 5, 4 -- tile do personagem (0-based)
local DIO_CLIFF = 2         -- altura do paredao, em tiles
local DIO_GRASS = { 4515, 4516, 4517, 4518, 4519, 4520, 4521, 4522, 4523, 4524, 4525, 4526, 4527, 4528, 4529, 4530 }
local DIO_ROCK = { 1772, 1843, 1851, 1853, 1859, 1860 }
local DIO_SOIL = { 4394, 4395, 4396, 4397, 4398, 4399, 4400, 4402, 4403, 4405, 4406, 4407, 4408 }
local DIO_ROCK_MOSS = { 1877, 1878, 1879 }
local DIO_MOSS = { 4569, 4571, 4573, 4574, 4575, 4576, 4578, 4581, 4583 }
local DIO_PLANTS = { 3685, 3686, 3687, 3691, 3693, 3694, 3697 }
-- objetos fixos: { id, coluna, linha, deslocamento x, deslocamento y (px do sprite) }
local DIO_PROPS = {
    { 543, 5, 4, 0, 0, true }, -- selo de pedra embaixo do personagem
    { 2110, 3, 4, 0, 0 },      -- braseiros acesos dos lados
    { 2110, 7, 4, 0, 0 },
    { 3613, 7, 1, 0, 0 },      -- arvore ao fundo
    { 3614, 2, 2, 0, 0 },
    { 3632, 2, 4, 0, 6 },      -- tronco seco
    { 3698, 7, 5, 0, 0 },
    { 3681, 8, 3, 0, 0 },
    { 3681, 4, 6, 6, 0 },
    { 1840, 2, 5, 8, 0 },
    { 1781, 4, 3, 10, 6 },
    { 1780, 6, 2, 0, 8 },
    { 1780, 6, 6, -8, 4 },
}
local dioramaCreature

local function dioRandom(seed)
    local state = seed
    return function(a, b)
        state = (state * 1103515245 + 12345) % 2147483648
        local f = state / 2147483648
        if a then
            return a + math.floor(f * (b - a + 1))
        end
        return f
    end
end

local function dioIsland(c, r)
    local line = DIORAMA_SHAPE[r + 1]
    return line and line:sub(c + 1, c + 1) == 'G'
end

local function buildDiorama()
    local panel = charactersWindow and charactersWindow:recursiveGetChildById('diorama')
    if not panel or panel.built then
        return panel
    end
    panel.built = true
    local rnd = dioRandom(7)
    local S = DIO_SCALE
    local ops = {}
    -- x, y: canto superior esquerdo do tile base, em px; layer 0/1 = chao, 2 = objetos
    local function add(id, x, y, layer, color)
        x, y = x + DIO_TILE, y + DIO_TILE -- margem de um tile: a silhueta nao e cortada pelo painel
        table.insert(ops, { id = id, x = math.floor(x), y = math.floor(y), layer = layer, color = color, n = #ops })
    end
    local rows, cols = #DIORAMA_SHAPE, #DIORAMA_SHAPE[1]
    -- corpo da ilha: o topo "extrudado" DIO_CLIFF tiles para baixo (como um andar de cima
    -- do Tibia visto sobre o de baixo); o que nao e topo vira paredao de pedra
    local function depthOf(c, r)
        for k = 0, DIO_CLIFF do
            if dioIsland(c, r - k) then
                return k
            end
        end
        return nil
    end
    local function shade(depth, extra)
        local v = math.max(90, 240 - depth * 38 - (extra or 0))
        return string.format('#%02x%02x%02xff', v, v, math.max(60, v - 8))
    end
    local seal = {}
    for _, p in ipairs(DIO_PROPS) do
        if p[6] then seal[p[3] * 100 + p[2]] = true end
    end
    for r = 0, rows + DIO_CLIFF - 1 do
        for c = 0, cols - 1 do
            local x, y = c * DIO_TILE, r * DIO_TILE
            local depth = depthOf(c, r)
            if depth == 0 then
                if not seal[r * 100 + c] then
                    add(DIO_GRASS[rnd(1, #DIO_GRASS)], x, y, 0)
                    if rnd() < 0.35 then
                        add(DIO_MOSS[rnd(1, #DIO_MOSS)], x, y, 1)
                    end
                end
            elseif depth then
                add(DIO_SOIL[rnd(1, #DIO_SOIL)], x, y, 0, shade(depth, 30))
            end
        end
    end
    -- pedras soltas: na silhueta do corpo e na beira do topo de grama
    local function rockAt(x, y, depth, mossy)
        local id = DIO_ROCK[rnd(1, #DIO_ROCK)]
        if mossy and rnd() < 0.3 then
            id = DIO_ROCK_MOSS[rnd(1, #DIO_ROCK_MOSS)]
        end
        local ox, oy = x + rnd(-6, 6) * S, y + rnd(-5, 5) * S
        add(id, ox, oy, 2, shade(depth))
    end
    local sides = { { 0, -1 }, { -1, 0 }, { 1, 0 }, { 0, 1 } }
    for r = 0, rows + DIO_CLIFF - 1 do
        for c = 0, cols - 1 do
            local x, y = c * DIO_TILE, r * DIO_TILE
            local depth = depthOf(c, r)
            if depth then
                for _, sd in ipairs(sides) do
                    if not depthOf(c + sd[1], r + sd[2]) then
                        for i = -1, 1 do
                            local ex = sd[1] ~= 0 and sd[1] * 14 * S or i * 11 * S
                            local ey = sd[2] ~= 0 and sd[2] * 14 * S or i * 11 * S
                            rockAt(x + ex, y + ey, depth, depth == 0)
                        end
                    end
                end
                -- paredao: pilha de pedras cobrindo a face, nao so a silhueta
                if depth >= 1 then
                    for _ = 1, 3 do
                        rockAt(x + rnd(-12, 12) * S, y + rnd(-12, 12) * S, depth, false)
                    end
                end
                if depth == 0 and not dioIsland(c, r + 1) then
                    for i = -1, 1 do
                        rockAt(x + i * 11 * S, y + 14 * S, 0, true)
                    end
                end
            end
            if depth == 0 and not seal[r * 100 + c] and rnd() < 0.10 then
                add(DIO_PLANTS[rnd(1, #DIO_PLANTS)], x + rnd(-6, 6) * S, y + rnd(-6, 6) * S, 2)
            end
        end
    end
    for _, p in ipairs(DIO_PROPS) do
        add(p[1], p[2] * DIO_TILE + p[4] * S, p[3] * DIO_TILE + p[5] * S, p[6] and 1 or 2)
    end
    -- circulo de pedrinhas em volta do selo
    for i = 0, 9 do
        local a = i / 10 * math.pi * 2
        local px = DIO_CX * DIO_TILE + math.floor(math.cos(a) * 44) * S
        local py = DIO_CY * DIO_TILE + math.floor(math.sin(a) * 34) * S
        add((i % 3 == 0) and 1780 or 1781, px, py, 1)
    end
    -- galhos e folhas secas espalhados perto do altar
    for _, d in ipairs({ { 3130, -1, 1 }, { 3129, 1, 1 }, { 3130, 2, -1 }, { 3129, -2, -1 } }) do
        add(d[1], (DIO_CX + d[2]) * DIO_TILE + rnd(-8, 8) * S, (DIO_CY + d[3]) * DIO_TILE + rnd(-8, 8) * S, 1)
    end
    -- ordem do Tibia: chao, depois objetos por linha (y) e coluna (x)
    table.sort(ops, function(a, b)
        if (a.layer < 2) ~= (b.layer < 2) then
            return a.layer < b.layer
        end
        if a.layer < 2 then
            if a.layer ~= b.layer then return a.layer < b.layer end
            return a.n < b.n
        end
        if a.y ~= b.y then return a.y < b.y end
        if a.x ~= b.x then return a.x < b.x end
        return a.n < b.n
    end)
    local creatureY = (DIO_CY + 1) * DIO_TILE
    local creatureMade = false
    local function makeCreature()
        local creature = g_ui.createWidget('UICreature', panel)
        creature:setPhantom(true)
        creature:setSize({ width = DIO_TILE * 2, height = DIO_TILE * 2 })
        creature:addAnchor(AnchorTop, 'parent', AnchorTop)
        creature:addAnchor(AnchorLeft, 'parent', AnchorLeft)
        -- o UICreature centraliza o outfit: meio tile a mais poe os pes no selo
        creature:setMarginLeft(DIO_CX * DIO_TILE + DIO_TILE / 2)
        creature:setMarginTop(DIO_CY * DIO_TILE + DIO_TILE / 2 - 6 * DIO_SCALE)
        dioramaCreature = creature
        creatureMade = true
    end
    local glowsMade = false
    for _, op in ipairs(ops) do
        if not glowsMade and op.layer == 2 then
            glowsMade = true
            -- brilho de brasa no chao em volta dos braseiros
            for _, p in ipairs(DIO_PROPS) do
                if p[1] == 2110 then
                    local glow = g_ui.createWidget('UIWidget', panel)
                    glow:setPhantom(true)
                    glow:setImageSource('/images/ui/apteris_ember_glow')
                    glow:setSize({ width = DIO_TILE * 3, height = DIO_TILE * 3 })
                    glow:addAnchor(AnchorTop, 'parent', AnchorTop)
                    glow:addAnchor(AnchorLeft, 'parent', AnchorLeft)
                    glow:setMarginLeft(p[2] * DIO_TILE + p[4] * DIO_SCALE)
                    glow:setMarginTop(p[3] * DIO_TILE + p[5] * DIO_SCALE)
                end
            end
        end
        if not creatureMade and op.layer == 2 and op.y > creatureY then
            makeCreature()
        end
        local size = math.max(32, Item.create(op.id):getExactSize()) * S
        local item = g_ui.createWidget('UIItem', panel)
        item:setVirtual(true)
        item:setPhantom(true)
        item:setSize({ width = size, height = size })
        item:addAnchor(AnchorTop, 'parent', AnchorTop)
        item:addAnchor(AnchorLeft, 'parent', AnchorLeft)
        item:setMarginLeft(op.x + DIO_TILE - size)
        item:setMarginTop(op.y + DIO_TILE - size)
        item:setItemId(op.id)
        if op.color then
            item:setColor(op.color)
        end
    end
    if not creatureMade then
        makeCreature()
    end
    return panel
end

local function showInDiorama(characterInfo)
    if not charactersWindow or not charactersWindow.apterisCards then
        return
    end
    buildDiorama()
    local label = charactersWindow:recursiveGetChildById('selectedName')
    if label then
        label:setText(characterInfo and characterInfo.name or '')
    end
    if not dioramaCreature then
        return
    end
    if not characterInfo or not characterInfo.outfitid or characterInfo.outfitid == 0 then
        dioramaCreature:setVisible(false)
        return
    end
    local creature = Creature.create()
    creature:setOutfit({
        type = characterInfo.outfitid,
        head = characterInfo.headcolor or 0,
        body = characterInfo.torsocolor or 0,
        legs = characterInfo.legscolor or 0,
        feet = characterInfo.detailcolor or 0,
        addons = characterInfo.addonsflags or 0
    })
    creature:setDirection(2)
    dioramaCreature:setCreature(creature)
    dioramaCreature:setVisible(true)
end

function CharacterList.create(characters, account, otui)
    -- Apteris: sempre a tela cheia nova (APTERIS_CLASSIC_CHARLIST = true volta a janela antiga)
    if APTERIS_CLASSIC_CHARLIST then
        otui = otui or 'characterlist'
    else
        otui = 'charselect'
    end
    dioramaCreature = nil

    if charactersWindow then
        charactersWindow:destroy()
    end

    charactersWindow = g_ui.displayUI(otui)
    characterList = charactersWindow:recursiveGetChildById('characters')
    panelSort = charactersWindow:recursiveGetChildById('characterTable')
    autoReconnectButton = charactersWindow:recursiveGetChildById('autoReconnect')
    showHiddenCheckbox = charactersWindow:recursiveGetChildById('checkBoxHidden')
    showOutfitsCheckbox = charactersWindow:recursiveGetChildById('checkBoxOutfit')
    premiumBenefitsPanel = charactersWindow:recursiveGetChildById('premiumBenefitsPanel')
    premiumButton = charactersWindow:recursiveGetChildById('premiumButton')

    characterList.onChildFocusChange = function(self, focusedChild, oldFocusedChild)
        removeAutoReconnectEvent()
        if oldFocusedChild then oldFocusedChild:updateOnStates() end
        if focusedChild then
            focusedChild:updateOnStates()
            self:ensureChildVisible(focusedChild)
            showInDiorama(focusedChild.characterInfo)
        end
    end

    if charactersWindow.apterisCards and not g_settings.getBoolean('apterisCharSortDefault') then
        g_settings.set('apterisCharSortDefault', true)
        g_settings.set(SORT_COLUMN_SETTING, SORT_COLUMN.Level)
        g_settings.set(SORT_ASCENDING_SETTING, false)
    end
    updateApterisSortButton()

    -- characters
    G.characters = characters
    G.characterAccount = account

    local accountStatusLabel = charactersWindow:recursiveGetChildById('accountStatusLabel')
    local accountStatusIcon = nil
    if shouldShowAppearance() or charactersWindow.apterisCards then
        accountStatusIcon = charactersWindow:recursiveGetChildById('accountStatusIcon')
    end

    if showHiddenCheckbox then
        setCheckedWithoutCallback(showHiddenCheckbox, getShowHiddenCharacters())
    end

    if showOutfitsCheckbox then
        setCheckedWithoutCallback(showOutfitsCheckbox, getShowOutfits())
    end

    -- account
    local status = ''
    if account.status == AccountStatus.Frozen then
        status = tr(' (Frozen)')
    elseif account.status == AccountStatus.Suspended then
        status = tr(' (Suspended)')
    end

    if account.subStatus == SubscriptionStatus.Free then
        accountStatusLabel:setText(('%s%s'):format(tr('Free Account'), status))
        if accountStatusIcon then
            accountStatusIcon:setImageSource('/images/game/entergame/nopremium')
        end
    elseif account.subStatus == SubscriptionStatus.Premium then
        if account.premDays == 0 or account.premDays == 65535 then
            accountStatusLabel:setText(('%s%s'):format(tr('Gratis Premium Account'), status))
        else
            accountStatusLabel:setText(('%s%s'):format(tr('Premium Account (%s days left)', account.premDays), status))
        end
        if accountStatusIcon then
            accountStatusIcon:setImageSource('/images/game/entergame/premium')
        end
    end

    if account.premDays > 0 and account.premDays <= 7 then
        accountStatusLabel:setOn(true)
    else
        accountStatusLabel:setOn(false)
    end

    updatePremiumBenefitsVisibility(account)

    CharacterList.rebuildCharactersList()

    autoReconnectButton.onClick = function(widget)
        local autoReconnect = not g_settings.getBoolean('autoReconnect', false)
        autoReconnectButton:setOn(autoReconnect)
        g_settings.set('autoReconnect', autoReconnect)
        local statusText = autoReconnect and 'Auto reconnect: On' or 'Auto reconnect: off'
        if not shouldShowAppearance() then
            statusText = autoReconnect and 'Auto reconnect:\n On' or 'Auto reconnect:\n off'
        end

        autoReconnectButton:setText(statusText)
    end
end

function CharacterList.rebuildCharactersList()
    if not characterList then
        return
    end

    local showAppearance = shouldShowAppearance()
    local showOutfits = showAppearance and getShowOutfits()
    local oddRowColor = showAppearance and '#1e1813' or '#221b15'
    local evenRowColor = showAppearance and '#15110d' or '#100c09'
    local focused = characterList:getFocusedChild()
    local focusName = focused and focused.characterName or g_settings.get('last-used-character')
    local focusWorld = focused and focused.worldName or g_settings.get('last-used-world')
    local pinnedLookup = showAppearance and getPinnedCharacters() or {}

    if showHiddenCheckbox then
        setCheckedWithoutCallback(showHiddenCheckbox, getShowHiddenCharacters())
    end

    if showOutfitsCheckbox then
        setCheckedWithoutCallback(showOutfitsCheckbox, showOutfits)
    end

    local characters = buildCharacters(pinnedLookup)
    local focusLabel
    characterList:destroyChildren()

    local apterisLayout = charactersWindow and charactersWindow.apterisCards
    for i, characterInfo in ipairs(characters) do
        local widget
        if apterisLayout then
            widget = g_ui.createWidget('ApterisCharCard', characterList)
            widget.characterInfo = characterInfo
            widget:getChildById('name'):setText(characterInfo.name or '')
            local info = tr('Level %d', tonumber(characterInfo.level) or 0)
            if characterInfo.vocation and characterInfo.vocation ~= '' then
                info = info .. ' ' .. characterInfo.vocation
            end
            widget:getChildById('info'):setText(info)
            widget:getChildById('world'):setText(string.upper(tostring(characterInfo.worldName or '')))
            widget:getChildById('pvp'):setText(string.upper(getPvpTypeText(characterInfo.pvptype) or ''))
        else
            widget = g_ui.createWidget('CharacterWidget', characterList)
        local rowColor = (i % 2 == 0) and evenRowColor or oddRowColor
        widget.rowColor = rowColor
        widget:setBackgroundColor(rowColor)
        widget.characterInfo = characterInfo
        for key, value in pairs(characterInfo) do
            local subWidget = widget:getChildById(key)
            if subWidget then
                if key == 'outfit' then -- it's an exception
                    subWidget:setOutfit(value)
                elseif key == 'worldName' and showAppearance then
                    subWidget:setText(getCharacterWorldLabel(characterInfo))
                else
                    local text = value
                    if subWidget.baseText and subWidget.baseTranslate then
                        text = tr(subWidget.baseText, text)
                    elseif subWidget.baseText then
                        text = string.format(subWidget.baseText, text)
                    end
                    subWidget:setText(text)
                end
            end
        end

        if showAppearance then
            CharacterList.updateCharactersAppearance(widget, characterInfo, showOutfits)
        end
        end -- classic CharacterWidget

        -- these are used by login
        widget.characterName = characterInfo.name
        widget.worldName = characterInfo.worldName
        widget.worldHost = characterInfo.worldIp
        widget.worldPort = characterInfo.worldPort

        local pinButton = widget:getChildById('pin')
        if pinButton then
            setCheckedWithoutCallback(pinButton, isCharacterPinned(widget.characterName, widget.worldName, pinnedLookup))
        end

        connect(widget, {
            onDoubleClick = function()
                CharacterList.doLogin()
                return true
            end
        })

        if (focusName and focusWorld and focusName == widget.characterName and focusWorld == widget.worldName) or
            (i == 1 and not focusLabel) then
            focusLabel = widget
        end
        widget:updateOnStates()
    end

    if focusLabel then
        characterList:focusChild(focusLabel, KeyboardFocusReason)
        addEvent(function()
            characterList:ensureChildVisible(focusLabel)
        end)
    end
    updateSortButtons()
end

function CharacterList.destroy()
    CharacterList.hide(true)

    if charactersWindow then
        resetUIReferences()
        charactersWindow:destroy()
        charactersWindow = nil
    end
end

function CharacterList.show()
    if loadBox or errorBox or not charactersWindow then
        return
    end
    charactersWindow:show()
    charactersWindow:raise()
    charactersWindow:focus()

    if showHiddenCheckbox then
        setCheckedWithoutCallback(showHiddenCheckbox, getShowHiddenCharacters())
    end
    if showOutfitsCheckbox then
        setCheckedWithoutCallback(showOutfitsCheckbox, getShowOutfits())
    end

    updatePremiumBenefitsVisibility(G.characterAccount)
    updateSortButtons()

    local autoReconnect = g_settings.getBoolean('autoReconnect', false)
    autoReconnectButton:setOn(autoReconnect)
    local reconnectStatus = autoReconnect and 'On' or 'Off'
    if not shouldShowAppearance() then
        autoReconnectButton:setText('Auto reconnect:\n ' .. reconnectStatus)
    else
        autoReconnectButton:setText('Auto reconnect: ' .. reconnectStatus)
    end
end

function CharacterList.hide(showLogin)
    removeAutoReconnectEvent()
    charactersWindow:hide()

    if showLogin and EnterGame and not g_game.isOnline() then
        EnterGame.show()
    end
end

function CharacterList.showAgain()
    if characterList and characterList:hasChildren() then
        CharacterList.show()
        scheduleAutoReconnect()
    end
end

function CharacterList.isVisible()
    if charactersWindow and charactersWindow:isVisible() then
        return true
    end
    return false
end

function CharacterList.doLogin()
    removeAutoReconnectEvent()
    local selected = characterList:getFocusedChild()
    if selected then
        local charInfo = {
            worldHost = selected.worldHost,
            worldPort = selected.worldPort,
            worldName = selected.worldName,
            characterName = selected.characterName
        }
        charactersWindow:hide()
        if loginEvent then
            removeEvent(loginEvent)
            loginEvent = nil
        end
        tryLogin(charInfo)
    else
        displayErrorBox(tr('Error'), tr('You must select a character to login!'))
    end
end

function CharacterList.destroyLoadBox()
    if loadBox then
        loadBox:destroy()
        loadBox = nil
    end
    destroyCreateAccount()
end

function CharacterList.cancelWait()
    if waitingWindow then
        waitingWindow:destroy()
        waitingWindow = nil
    end

    if updateWaitEvent then
        removeEvent(updateWaitEvent)
        updateWaitEvent = nil
    end

    if resendWaitEvent then
        removeEvent(resendWaitEvent)
        resendWaitEvent = nil
    end

    CharacterList.destroyLoadBox()
    CharacterList.showAgain()
end

function CharacterList.updateCharactersAppearance(widget, characterInfo, showOutfits)
    if not shouldShowAppearance() then
        return
    end

    if showOutfits == nil then
        showOutfits = getShowOutfits()
    end

    local creatureDisplay = widget:getChildById('outfitCreatureBox')
    local nameLabel = widget:getChildById('name')
    local mainCharacter = widget:getChildById('mainCharacter')
    local statusDailyReward = widget:getChildById('statusDailyReward')
    local statusHidden = widget:getChildById('statusHidden')

    if creatureDisplay then
        creatureDisplay:setVisible(showOutfits)
        if showOutfits then
            creatureDisplay:setSize('64 64')
            local creature = widget.cachedOutfitCreature
            if not creature then
                creature = Creature.create()
                widget.cachedOutfitCreature = creature
            end
            local outfit = {
                type = characterInfo.outfitid or 0,
                head = characterInfo.headcolor or 0,
                body = characterInfo.torsocolor or 0,
                legs = characterInfo.legscolor or 0,
                feet = characterInfo.detailcolor or 0,
                addons = characterInfo.addonsflags or 0
            }
            creature:setOutfit(outfit)
            creature:setDirection(2)
            creatureDisplay:setCreature(creature)
            creatureDisplay:setPadding(0)
        end
    end

    if nameLabel then
        nameLabel:setMarginLeft(showOutfits and 65 or 5)
    end

    widget:setHeight(showOutfits and 64 or 29)

    if mainCharacter then
        mainCharacter:setImageSource(characterInfo.main and '/images/game/entergame/maincharacter' or '')
    end

    if statusDailyReward then
        local dailyRewardCollected = tonumber(characterInfo.dailyreward) == 0
        statusDailyReward:setImageSource(dailyRewardCollected and '/images/game/entergame/dailyreward_collected' or
            '/images/game/entergame/dailyreward_notcollected')
    end

    if statusHidden then
        statusHidden:setImageSource(characterInfo.hidden and '/images/game/entergame/hidden' or '')
    end
end

function CharacterList.updateCharactersAppearances(showOutfits)
    if not shouldShowAppearance() or not characterList then
        return
    end

    if showOutfits == nil then
        showOutfits = getShowOutfits()
    end

    if showOutfitsCheckbox and showOutfits ~= showOutfitsCheckbox:isChecked() then
        setCheckedWithoutCallback(showOutfitsCheckbox, showOutfits)
    end

    if not(characterList) or #(characterList:getChildren()) == 0 then
        return
    end

    for _, widget in ipairs(characterList:getChildren()) do
        if widget.characterInfo then
            CharacterList.updateCharactersAppearance(widget, widget.characterInfo, showOutfits)
        end
    end
end

function onLogout()
    lastLogout = g_clock.millis()
end

function scheduleAutoReconnect()
    if not g_settings.getBoolean('autoReconnect') or lastLogout + 2000 > g_clock.millis() then
        return
    end

    removeAutoReconnectEvent()
    autoReconnectEvent = scheduleEvent(executeAutoReconnect, 2500)
end

function executeAutoReconnect()
    if not g_settings.getBoolean('autoReconnect') then
        return
    end

    if errorBox then
        errorBox:destroy()
        errorBox = nil
    end
    CharacterList.doLogin()
end
