-- Apteris: minigame das profissões (cliente)
--
-- O cliente só desenha. O servidor manda velocidade, posição e largura do alvo
-- e um id de desafio. O cliente anima o ponteiro e, quando o jogador bate
-- (Espaço ou clique), devolve "hit|prof|id|ms passados". Quem julga é o servidor.
--
-- Servidor -> cliente (opcode 50, campos separados por "|", <prof> = id da profissão):
--   start|<prof>|id|speed|center|width|perfectWidth|hit|hitsNeeded|misses|maxMisses|timeoutMs|barSize
--   result|<prof>|miss/hit/perfect|hits|hitsNeeded|misses|maxMisses|pointer
--   end|<prof>|reason|mensagem
--   prof|<prof>|...       (ver professions.lua)
--   open                  (abre o painel: comando /professions)
--   ping|texto            (teste do canal: responde pong)
-- Cliente -> servidor: hit|<prof>|id|ms, cancel|<prof>|id, list, pong|texto

Minigame = {}

local OPCODE = 50

local window = nil
local bar, zone, perfect, pointer, counter, resultLabel = nil, nil, nil, nil, nil, nil
local animEvent = nil
local hideEvent = nil

local challenge = nil -- desafio em andamento
local frozenAt = nil -- posição congelada depois de bater

local function send(...)
    local protocol = g_game.getProtocolGame()
    if not protocol then
        return
    end
    protocol:sendExtendedOpcode(OPCODE, table.concat({ ... }, '|'))
end

-- Mesma fórmula do servidor (lib/minigame.lua: pointerAt)
local function pointerAt(speed, elapsedMs, size)
    local d = (speed * elapsedMs / 1000) % (2 * size)
    if d > size then
        d = 2 * size - d
    end
    return d
end

local function toPixels(units)
    local width = bar:getWidth() - pointer:getWidth()
    return math.floor(units / challenge.barSize * width)
end

local function stopAnimation()
    if animEvent then
        removeEvent(animEvent)
        animEvent = nil
    end
end

local function updatePointer()
    if not challenge or not window or not window:isVisible() then
        return
    end
    local units = frozenAt
    if not units then
        units = pointerAt(challenge.speed, g_clock.millis() - challenge.startedAt, challenge.barSize)
    end
    pointer:setMarginLeft(toPixels(units))
end

Minigame.send = send

local function setCounter(hits, hitsNeeded, misses, maxMisses)
    counter:setText(tr('Hits %d/%d   Misses in a row %d/%d', hits, hitsNeeded, misses, maxMisses))
end

local function showWindow()
    if hideEvent then
        removeEvent(hideEvent)
        hideEvent = nil
    end
    window:show()
    window:raise()
    window:focus()
end

local function hideWindow()
    stopAnimation()
    challenge = nil
    frozenAt = nil
    if window then
        window:hide()
    end
end

local function onStart(parts)
    challenge = {
        prof = parts[2],
        id = parts[3],
        speed = tonumber(parts[4]) or 800,
        center = tonumber(parts[5]) or 500,
        width = tonumber(parts[6]) or 100,
        perfectWidth = tonumber(parts[7]) or 30,
        hit = tonumber(parts[8]) or 1,
        hitsNeeded = tonumber(parts[9]) or 3,
        misses = tonumber(parts[10]) or 0,
        maxMisses = tonumber(parts[11]) or 3,
        barSize = tonumber(parts[13]) or 1000,
        startedAt = g_clock.millis(),
        sent = false,
    }
    frozenAt = nil
    window:setText(tr(Professions.name(challenge.prof) or 'Profession'))
    showWindow()

    local barPixels = bar:getWidth()
    local zoneWidth = math.max(4, math.floor(challenge.width / challenge.barSize * barPixels))
    local zoneLeft = math.floor((challenge.center - challenge.width / 2) / challenge.barSize * barPixels)
    zone:setWidth(zoneWidth)
    zone:setMarginLeft(zoneLeft)
    perfect:setWidth(math.max(2, math.floor(challenge.perfectWidth / challenge.barSize * barPixels)))

    setCounter(challenge.hit - 1, challenge.hitsNeeded, challenge.misses, challenge.maxMisses)
    resultLabel:setText('')
    pointer:setBackgroundColor('#ffffff')

    stopAnimation()
    animEvent = cycleEvent(updatePointer, 16)
    updatePointer()
end

local RESULT_TEXT = {
    miss = { 'Miss!', '#e05050' },
    hit = { 'Hit!', '#7fd17f' },
    perfect = { 'Perfect!', '#e8c33a' },
}

local function onResult(parts)
    local kind = parts[3]
    local info = RESULT_TEXT[kind] or { kind, '#ffffff' }
    resultLabel:setText(tr(info[1]))
    resultLabel:setColor(info[2])
    pointer:setBackgroundColor(info[2])
    setCounter(tonumber(parts[4]) or 0, tonumber(parts[5]) or 3, tonumber(parts[6]) or 0, tonumber(parts[7]) or 3)
    local serverPointer = tonumber(parts[8])
    if challenge and serverPointer and serverPointer >= 0 then
        frozenAt = serverPointer -- mostra onde o servidor viu o ponteiro
        updatePointer()
    end
end

local function onEnd(parts)
    stopAnimation()
    challenge = nil
    local reason = parts[3]
    local message = parts[4] or ''
    if reason == 'success' then
        resultLabel:setText(tr('Success!'))
        resultLabel:setColor('#e8c33a')
    elseif message ~= '' then
        resultLabel:setText(message)
        resultLabel:setColor('#e05050')
    end
    if window:isVisible() then
        hideEvent = scheduleEvent(function()
            hideEvent = nil
            hideWindow()
        end, 1500)
    end
end

local function onExtendedOpcode(protocol, opcode, buffer)
    local parts = buffer:split('|')
    local kind = parts[1]
    if kind == 'start' then
        onStart(parts)
    elseif kind == 'result' then
        onResult(parts)
    elseif kind == 'end' then
        onEnd(parts)
    elseif kind == 'prof' then
        Professions.onUpdate(parts)
    elseif kind == 'open' then
        show()
    elseif kind == 'ping' then
        send('pong', parts[2] or '')
    end
end

function strike()
    if not challenge or challenge.sent then
        return
    end
    local elapsed = g_clock.millis() - challenge.startedAt
    challenge.sent = true
    frozenAt = pointerAt(challenge.speed, elapsed, challenge.barSize)
    updatePointer()
    send('hit', challenge.prof, challenge.id, elapsed)
end

function cancel()
    if challenge then
        send('cancel', challenge.prof, challenge.id)
    end
    hideWindow()
end

local function onGameEnd()
    hideWindow()
end

function init()
    g_ui.importStyle('minigame')
    window = g_ui.createWidget('ProfessionMinigame', rootWidget)
    window:hide()

    bar = window:getChildById('bar')
    zone = bar:getChildById('zone')
    perfect = zone:getChildById('perfect')
    pointer = bar:getChildById('pointer')
    counter = window:getChildById('counter')
    resultLabel = window:getChildById('result')

    bar.onMousePress = function(widget, mousePos, button)
        if button == MouseLeftButton then
            strike()
            return true
        end
        return false
    end
    g_keyboard.bindKeyDown('Space', strike, window)

    Professions.init()
    ProtocolGame.registerExtendedOpcode(OPCODE, onExtendedOpcode)
    connect(g_game, { onGameEnd = onGameEnd })
end

function terminate()
    disconnect(g_game, { onGameEnd = onGameEnd })
    ProtocolGame.unregisterExtendedOpcode(OPCODE)
    Professions.terminate()
    if window then
        g_keyboard.unbindKeyDown('Space', strike, window)
    end
    hideWindow()
    if window then
        window:destroy()
        window = nil
    end
end
