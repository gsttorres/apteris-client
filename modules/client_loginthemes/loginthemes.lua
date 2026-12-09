-- Fundos selecionaveis da tela de login do Apteris + logo.
--
-- Cada fundo tem um id fixo, uma imagem e o efeito de particulas que roda por cima dele
-- (os efeitos ficam em data/particles/*.otps). Os marcados com unlocked = true ja vem liberados; os outros
-- so aparecem depois de liberados com unlock(id) (por exemplo, quando o servidor avisar
-- que o jogador conquistou o fundo). Fundos liberados e o escolhido ficam salvos nas
-- configuracoes do cliente (g_settings), entao valem de novo na proxima vez.

local SETTING_SELECTED = 'apteris-login-theme'
local SETTING_UNLOCKED = 'apteris-login-themes-unlocked'

local DEFAULT_EFFECT = 'apteris-fog'

local THEMES = {
    -- gust: efeito curto somado por cima a cada 'every' segundos (rajada de vento)
    { id = 'lobos-congelantes', image = '/images/background/apteris/logintheme1', effect = 'apteris-snow',
      gust = { effect = 'apteris-snow-gust', every = 9 }, unlocked = true },
    { id = 'covil-do-dragao', image = '/images/background/apteris/logintheme2', effect = 'apteris-embers', unlocked = true },
    { id = 'hellhound', image = '/images/background/apteris/logintheme3', effect = 'apteris-greenfog', unlocked = true },
}

-- ids antigos (antes de os fundos terem nome pelo conteudo) -> ids atuais
local RENAMED = {
    ['vigilia-na-neve'] = 'lobos-congelantes',
    ['guardiao-das-ruinas'] = 'hellhound',
}

local overlay
local currentId
local currentEffect
local gustEvent

local function stopGusts()
    if gustEvent then
        removeEvent(gustEvent)
        gustEvent = nil
    end
end

local function startGusts(particles, gust)
    stopGusts()
    if not gust then
        return
    end
    gustEvent = cycleEvent(function()
        if particles:isVisible() then
            particles:addEffect(gust.effect)
        end
    end, (gust.every or 9) * 1000)
end

local function findTheme(id)
    for i, theme in ipairs(THEMES) do
        if theme.id == id then
            return theme, i
        end
    end
end

local function savedUnlocks()
    local set = {}
    for id in string.gmatch(g_settings.getString(SETTING_UNLOCKED) or '', '[^,]+') do
        set[RENAMED[id] or id] = true
    end
    return set
end

-- lista dos fundos que o jogador pode escolher, na ordem de THEMES
function getAvailable()
    local extra = savedUnlocks()
    local list = {}
    for _, theme in ipairs(THEMES) do
        if theme.unlocked or extra[theme.id] then
            table.insert(list, theme)
        end
    end
    return list
end

local function apply(theme)
    local background = modules.client_background.getBackground()
    if not background or not theme then
        return
    end
    currentId = theme.id
    background:setImageSource(theme.image)
    -- troca o efeito so quando muda, para nao reiniciar as particulas a toa
    local effect = theme.effect or DEFAULT_EFFECT
    local particles = background:getChildById('particles')
    if particles and effect ~= currentEffect then
        particles:setEffect(effect)
        currentEffect = effect
        startGusts(particles, theme.gust)
    end
    g_settings.set(SETTING_SELECTED, theme.id)
    g_settings.save()
    if overlay then
        local many = #getAvailable() > 1
        overlay:getChildById('prevTheme'):setVisible(many)
        overlay:getChildById('nextTheme'):setVisible(many)
    end
end

local function step(delta)
    local list = getAvailable()
    if #list == 0 then
        return
    end
    local index = 1
    for i, theme in ipairs(list) do
        if theme.id == currentId then
            index = i
            break
        end
    end
    index = ((index - 1 + delta) % #list) + 1
    apply(list[index])
end

function nextTheme()
    step(1)
end

function previousTheme()
    step(-1)
end

function selectTheme(id)
    local theme = findTheme(id)
    if theme then
        apply(theme)
    end
end

-- cadastra um fundo novo (comeca bloqueado se unlocked nao for true); effect e opcional:
-- sem ele o fundo usa a neblina padrao
function register(theme)
    if theme and theme.id and theme.image and not findTheme(theme.id) then
        table.insert(THEMES, theme)
    end
end

-- libera um fundo e guarda nas configuracoes; retorna true se era novo
function unlock(id)
    if not findTheme(id) then
        return false
    end
    local extra = savedUnlocks()
    if extra[id] then
        return false
    end
    extra[id] = true
    local ids = {}
    for k in pairs(extra) do
        table.insert(ids, k)
    end
    table.sort(ids)
    g_settings.set(SETTING_UNLOCKED, table.concat(ids, ','))
    g_settings.save()
    if overlay then
        apply(findTheme(currentId) or getAvailable()[1])
    end
    return true
end

function isUnlocked(id)
    local theme = findTheme(id)
    return theme ~= nil and (theme.unlocked or savedUnlocks()[id] == true)
end

local LOGO_TOP = 56 -- selecao de personagem: o logo fica no alto, abaixo do contador de jogadores
local LOGO_FULL = 206
local logoLimit = LOGO_FULL -- altura maxima do logo na tela atual

local function resizeLogo()
    if not overlay then
        return
    end
    local logo = overlay:getChildById('logo')
    -- logo.png tem 618x206 (3:1): no tamanho maximo e desenhado 1:1, sem reescala
    local width = math.max(279, math.min(618, math.floor(overlay:getWidth() * 0.42)))
    width = math.min(width, logoLimit * 3)
    logo:setSize({ width = width, height = math.floor(width / 3) })
end

-- tela de login: desce o logo conforme a sobra da janela; devolve onde o formulario comeca
function lowerLogo(formHeight)
    if not overlay then
        return
    end
    logoLimit = LOGO_FULL
    resizeLogo()
    local logo = overlay:getChildById('logo')
    local gap = 50
    local free = overlay:getHeight() - logo:getHeight() - gap - formHeight
    local top = math.max(40, math.floor(free * 0.34))
    logo:setMarginTop(top)
    return top + logo:getHeight() + gap
end

-- selecao de personagem: logo no alto, com no maximo maxHeight; devolve onde ele termina
function raiseLogo(maxHeight)
    if not overlay then
        return
    end
    logoLimit = math.max(90, math.min(LOGO_FULL, maxHeight or LOGO_FULL))
    resizeLogo()
    local logo = overlay:getChildById('logo')
    logo:setMarginTop(LOGO_TOP)
    return LOGO_TOP + logo:getHeight()
end

-- contador de jogadores: le o numero na pagina inicial do site (bloco "Server Status"), que o
-- proprio site ja atualiza; sem resposta o contador some em vez de mostrar numero velho
local ONLINE_REFRESH = 60 * 1000
local onlineEvent

local function showOnline(text)
    local widget = overlay and overlay:getChildById('playersOnline')
    if widget then
        widget:setText(text or '')
        widget:setVisible(text ~= nil)
    end
end

local function refreshOnline()
    local site = Services and Services.apterisWebsite
    if not overlay or g_game.isOnline() or not site or site == '' then
        return
    end
    HTTP.get(site, function(page, err)
        if err or type(page) ~= 'string' then
            return showOnline(nil)
        end
        local count = tonumber(page:match('ap%-status__count.-<strong>(%d+)</strong>'))
        if page:find('ap-status__state is-online', 1, true) and count then
            showOnline(count == 1 and tr('1 player online') or tr('%d players online', count))
        elseif page:find('ap-status__state', 1, true) then
            showOnline(tr('Server offline'))
        else
            showOnline(nil)
        end
    end)
end

-- ao voltar do jogo o client_background religa a neblina padrao; aqui volta o efeito do fundo
local function onGameEnd()
    currentEffect = nil
    apply(findTheme(currentId) or getAvailable()[1])
    refreshOnline()
end

function init()
    local background = modules.client_background.getBackground()
    if not background then
        return
    end
    overlay = g_ui.loadUI('loginthemes', background)
    overlay.onGeometryChange = resizeLogo
    resizeLogo()

    local saved = g_settings.getString(SETTING_SELECTED)
    saved = RENAMED[saved] or saved
    local theme = findTheme(saved)
    if not theme or not isUnlocked(theme.id) then
        theme = getAvailable()[1]
    end
    apply(theme)
    connect(g_game, { onGameEnd = onGameEnd })
    refreshOnline()
    onlineEvent = cycleEvent(refreshOnline, ONLINE_REFRESH)
end

function terminate()
    disconnect(g_game, { onGameEnd = onGameEnd })
    stopGusts()
    removeEvent(onlineEvent)
    onlineEvent = nil
    currentEffect = nil
    if overlay then
        overlay:destroy()
        overlay = nil
    end
end
