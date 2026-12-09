-- Apteris: painel de profissoes (nivel e barra de exp de cada uma).
--
-- O servidor manda uma mensagem "prof" por profissao quando o cliente pede ("list") e
-- sempre que o nivel ou a exp mudam. Profissao nova no servidor aparece aqui sozinha.
-- Para abrir pelo menu: modules.game_professions.toggle() / isOpen().

Professions = {}

local order = {}   -- ids na ordem em que chegaram
local byId = {}    -- [id] = { name, level, maxLevel, exp, nextExp, icon }
local window, shape

local function comma(n)
    local s = tostring(math.floor(n))
    repeat
        local done
        s, done = s:gsub('^(%d+)(%d%d%d)', '%1,%2')
    until done == 0
    return s
end

local function refresh()
    if not window or not window:isVisible() then return end
    local panel = window.contentsPanel
    local key = table.concat(order, ';')
    if key ~= shape then
        shape = key
        panel:destroyChildren()
        for _, id in ipairs(order) do
            g_ui.createWidget('ProfessionRow', panel):setId('prof_' .. id)
        end
        if #order == 0 then g_ui.createWidget('ProfessionEmpty', panel) end
        window:setHeight(24 + 10 + math.max(1, #order) * 50 + 4)
        panel:updateLayout()
    end
    for _, id in ipairs(order) do
        local w, p = panel:getChildById('prof_' .. id), byId[id]
        local maxed = p.level >= p.maxLevel
        w.icon:setItemId(p.icon)
        w.name:setText(tr(p.name))
        w.level:setText(p.level)
        w.exp:setText(maxed and tr('Max level') or (comma(p.exp) .. ' / ' .. comma(p.nextExp)))
        local share = maxed and 1 or p.nextExp > 0 and math.min(1, p.exp / p.nextExp) or 0
        w.track.fill:setWidth(math.max(1, math.floor((w.track:getWidth() - 2) * share)))
        w:setTooltip(tr(p.name) .. '\n' .. tr('Level') .. ': ' .. p.level .. ' / ' .. p.maxLevel ..
            (maxed and '' or '\n' .. tr('Next level') .. ': ' .. comma(p.nextExp - p.exp) .. ' exp'))
    end
end

function Professions.name(id)
    return byId[id] and byId[id].name
end

-- prof|<id>|name|level|maxLevel|exp|expToNext|iconItemId
function Professions.onUpdate(parts)
    local id = parts[2]
    if not id then return end
    if not byId[id] then table.insert(order, id) end
    byId[id] = { name = parts[3] or id, level = tonumber(parts[4]) or 1, maxLevel = tonumber(parts[5]) or 100,
        exp = tonumber(parts[6]) or 0, nextExp = tonumber(parts[7]) or 0, icon = tonumber(parts[8]) or 0 }
    refresh()
end

function isOpen()
    return window ~= nil and window:isExplicitlyVisible()
end

function show()
    if not window then return end
    g_settings.set('apterisProfessionsOpen', true)
    shape = nil
    Minigame.send('list')
    modules.game_apterislayout.addMiniWindow(window)
    refresh()
    -- a primeira medida da barra so existe depois que a janela ganha largura
    addEvent(refresh)
end

function hide()
    if not window then return end
    g_settings.set('apterisProfessionsOpen', false)
    window:close()
end

function toggle()
    if isOpen() then hide() else show() end
end

local function onGameStart()
    scheduleEvent(function()
        if not g_game.isOnline() then return end
        Minigame.send('list')
        if g_settings.getBoolean('apterisProfessionsOpen') then show() end
    end, 1500)
end

local function onGameEnd()
    order, byId = {}, {}
    if window then window:close(true) end
end

local gameEvents = { onGameStart = onGameStart, onGameEnd = onGameEnd }

function Professions.init()
    g_ui.importStyle('professions')
    window = g_ui.createWidget('ProfessionsWindow', modules.game_interface.getRightPanel())
    for _, id in ipairs({ 'toggleFilterButton', 'contextMenuButton', 'newWindowButton', 'lockButton' }) do
        local button = window:recursiveGetChildById(id)
        if button then button:hide() end
    end
    window:setContentMinimumHeight(50)
    window:setup()
    window:hide()
    window:getChildById('closeButton').onClick = hide
    connect(g_game, gameEvents)
end

function Professions.terminate()
    disconnect(g_game, gameEvents)
    if window then window:destroy() window = nil end
end
