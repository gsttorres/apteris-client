-- Apteris: titulo acima do nome dos personagens.
--
-- O cliente pergunta ao servidor o titulo dos jogadores que ve; quem desenha e o C++
-- (Creature::setTitle). Estilos: god, adm, gm, player. As fontes vem de
-- tools/professions/make_assets.py.
--
-- Opcode 53:  get|id,id,...   ->   titles|id;estilo;texto|...

local OPCODE = 53
local TICK = 200          -- ms: quem esta na tela
local ASK_AGAIN = 2000    -- ms: sem resposta, pergunta de novo
local REFRESH = 10000     -- ms: confere se o titulo mudou

-- down: quanto o titulo desce, para descontar a margem da fonte (o brilho)
local STYLES = {
    god = { font = 'title-god', glow = 'title-god-glow', down = 15 },
    adm = { font = 'title-adm', glow = 'title-adm-glow', down = 14 },
    gm = { font = 'title-gm', glow = 'title-gm-glow', down = 14 },
    player = { font = 'title-player', glow = '', down = 7 },
}

local titles = {}  -- [id] = { style, text }
local asked = {}   -- [id] = quando perguntei
local tickEvent

local function apply(creature, title)
    if creature:getTitle() ~= title.text then
        local style = STYLES[title.style] or STYLES.player
        creature:setTitle(title.text, style.font, style.glow, style.down)
    end
end

local function tick()
    local me = g_game.isOnline() and g_game.getLocalPlayer()
    local pos = me and me:getPosition()
    if not pos then return end

    local now, ask, seen = g_clock.millis(), {}, {}
    for _, creature in ipairs(g_map.getSpectators(pos, false)) do
        if creature:isPlayer() then
            local id = creature:getId()
            local title = titles[id]
            seen[id] = true
            if title then apply(creature, title) end
            if not asked[id] or now - asked[id] >= (title and REFRESH or ASK_AGAIN) and #ask < 60 then
                ask[#ask + 1] = id
                asked[id] = now
            end
        end
    end
    for id in pairs(asked) do
        if not seen[id] then asked[id], titles[id] = nil, nil end
    end
    local protocol = #ask > 0 and g_game.getProtocolGame()
    if protocol then protocol:sendExtendedOpcode(OPCODE, 'get|' .. table.concat(ask, ',')) end
end

local function onOpcode(protocol, opcode, buffer)
    local parts = buffer:split('|')
    if parts[1] ~= 'titles' then return end
    for i = 2, #parts do
        local id, style, text = parts[i]:match('^(%d+);(%a+);(.*)$')
        if id then titles[tonumber(id)] = { style = style, text = text } end
    end
end

local function onGameEnd()
    titles, asked = {}, {}
end

local gameEvents = { onGameEnd = onGameEnd }

function init()
    if not Creature.setTitle then
        g_logger.warning('game_titles: este executavel nao desenha titulos')
        return
    end
    for _, style in pairs(STYLES) do
        g_fonts.importFont('/modules/game_titles/fonts/' .. style.font)
        if style.glow ~= '' then g_fonts.importFont('/modules/game_titles/fonts/' .. style.glow) end
    end
    ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
    connect(g_game, gameEvents)
    tickEvent = cycleEvent(tick, TICK)
end

function terminate()
    if not tickEvent then return end
    removeEvent(tickEvent)
    tickEvent = nil
    disconnect(g_game, gameEvents)
    ProtocolGame.unregisterExtendedOpcode(OPCODE)
end
