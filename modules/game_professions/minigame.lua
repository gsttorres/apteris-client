-- Apteris: minigame das profissões (cliente)
--
-- O cliente só desenha. O servidor manda velocidade, posição e largura do alvo
-- e um id de desafio. O cliente anima o ponteiro e, quando o jogador bate
-- (Espaço ou clique), devolve "hit|prof|id|ms passados". Quem julga é o servidor.
--
-- Servidor -> cliente (opcode 50, campos separados por "|", <prof> = id da profissão):
--   start|<prof>|id|speed|center|width|perfectWidth|round|rounds|timeoutMs|barSize|chance|resultados ate agora
--   round|<prof>|round|miss/hit/perfect|ore/stone/miss|pointer
--   end|<prof>|reason|mensagem
--   prof|<prof>|...       (ver professions.lua)
--   open                  (abre o painel: comando /professions)
--   ping|texto            (teste do canal: responde pong)
-- Cliente -> servidor: hit|<prof>|id|ms, cancel|<prof>|id, list, pong|texto

Minigame = {}

local OPCODE = 50

local window = nil
local bar, zone, perfect, pointer, flash, resultLabel
local ROUNDS = 3 -- losangos na janela
local IMAGES = '/modules/game_professions/images/'
local SOUNDS = '/modules/game_professions/sounds/'
local animEvent = nil
local hideEvent = nil
local shakeEvent = nil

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

-- O centro do ponteiro anda por toda a largura da barra, como o alvo
local function toPixels(units)
    return math.floor(units / challenge.barSize * bar:getWidth() - pointer:getWidth() / 2 + 0.5)
end

local function playSound(name)
    local channel = g_sounds and g_sounds.getChannel(SoundChannels.Effect)
    if channel then
        channel:play(SOUNDS .. name .. '.ogg', 0, 0.8)
    end
end

-- A barra treme e clareia: a batida na pedra
local function shake(strength, color)
    if shakeEvent then removeEvent(shakeEvent) end
    local step = 0
    flash:setBackgroundColor(color)
    local function frame()
        step = step + 1
        local k = math.max(0, 1 - step / 10)
        flash:setOpacity(0.55 * k * k)
        bar:setMarginLeft(math.floor((step % 2 == 0 and 1 or -1) * strength * k + 0.5))
        shakeEvent = k > 0 and scheduleEvent(frame, 28) or nil
    end
    frame()
end

local function setPips(results, current)
    for i = 1, ROUNDS do
        local kind = results[i] or (i == current and 'now') or 'empty'
        window.pips:getChildById('pip' .. i):setImageSource(IMAGES .. 'pip_' .. kind)
    end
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

local function showWindow()
    if hideEvent then
        removeEvent(hideEvent)
        hideEvent = nil
    end
    -- abaixo do centro, para o personagem e o veio aparecerem
    window:setMarginTop(math.max(0, math.min(230, (rootWidget:getHeight() - window:getHeight()) / 2 - 20)))
    window:show()
    window:raise()
    window:focus()
end

local function hideWindow()
    stopAnimation()
    if shakeEvent then
        removeEvent(shakeEvent)
        shakeEvent = nil
        bar:setMarginLeft(0)
        flash:setOpacity(0)
    end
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
        round = tonumber(parts[8]) or 1,
        rounds = tonumber(parts[9]) or ROUNDS,
        barSize = tonumber(parts[11]) or 1000,
        results = (parts[13] or ''):split(','),
        startedAt = g_clock.millis(),
        sent = false,
    }
    frozenAt = nil
    window:setText(tr(Professions.name(challenge.prof) or 'Profession'))
    showWindow()

    local barPixels = bar:getWidth()
    local function place(widget, units)
        local width = math.max(4, math.floor(units / challenge.barSize * barPixels + 0.5))
        widget:setWidth(width)
        widget:setMarginLeft(math.floor(challenge.center / challenge.barSize * barPixels - width / 2 + 0.5))
        widget:setOpacity(1)
    end
    place(zone, challenge.width)
    place(perfect, challenge.perfectWidth)

    window:getChildById('round'):setText(tr('Strike %d of %d', challenge.round, challenge.rounds))
    window:getChildById('chance'):setText(tr('Ore chance: %d%%', tonumber(parts[12]) or 0))
    setPips(challenge.results, challenge.round)
    resultLabel:setText('')
    pointer:setImageColor('#ffffff')

    stopAnimation()
    animEvent = cycleEvent(updatePointer, 16)
    updatePointer()
end

local OUTCOME = {
    ore = { 'Ore found!', '#ffd877', 'ore' },
    stone = { 'Only stone', '#c9c2b8', 'hit' },
    miss = { 'Missed the crack', '#e86a5a', 'miss' },
}

local function onRound(parts)
    local round, quality, outcome = tonumber(parts[3]) or 1, parts[4], parts[5]
    local info = OUTCOME[outcome] or OUTCOME.miss
    local text = tr(info[1])
    if quality == 'perfect' then
        text = tr('Perfect!') .. ' ' .. text
    end
    resultLabel:setText(text)
    resultLabel:setColor(info[2])
    pointer:setImageColor(info[2])
    if outcome == 'miss' then
        shake(3, '#a02818')
    else
        shake(quality == 'perfect' and 9 or 6, outcome == 'ore' and '#ffc850' or '#ffffff')
        zone:setOpacity(0.45)
    end
    playSound(quality == 'perfect' and outcome == 'stone' and 'perfect' or info[3])
    if challenge then
        challenge.results[round] = outcome
        setPips(challenge.results)
        local serverPointer = tonumber(parts[6])
        if serverPointer and serverPointer >= 0 then
            frozenAt = serverPointer -- mostra onde o servidor viu o ponteiro
            updatePointer()
        end
    end
end

local function onEnd(parts)
    local results = challenge and challenge.results or {}
    stopAnimation()
    challenge = nil
    local reason = parts[3]
    if not window:isVisible() then
        return
    end
    if reason == 'success' then
        local found = 0
        for _, result in ipairs(results) do
            if result == 'ore' then found = found + 1 end
        end
        -- deixa ver a ultima batida antes do resumo
        hideEvent = scheduleEvent(function()
            resultLabel:setText(found > 0 and tr('%d of %d strikes found ore', found, #results) or tr('No ore this time'))
            resultLabel:setColor(found > 0 and '#ffd877' or '#c9c2b8')
            if found > 0 then playSound('end') end
            hideEvent = scheduleEvent(function()
                hideEvent = nil
                hideWindow()
            end, 2200)
        end, 1000)
        return
    end
    resultLabel:setText(parts[4] or '')
    resultLabel:setColor('#e86a5a')
    hideEvent = scheduleEvent(function()
        hideEvent = nil
        hideWindow()
    end, 1800)
end

local function onExtendedOpcode(protocol, opcode, buffer)
    local parts = buffer:split('|')
    local kind = parts[1]
    if kind == 'start' then
        onStart(parts)
    elseif kind == 'round' then
        onRound(parts)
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
    perfect = bar:getChildById('perfect')
    flash = bar:getChildById('flash')
    pointer = bar:getChildById('pointer')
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
