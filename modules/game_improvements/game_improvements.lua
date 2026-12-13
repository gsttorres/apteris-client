-- Improvement Tracker (menu Trackers): todos os bonus ativos do personagem numa janela so.
--
-- Cada grupo e uma lista de linhas; a linha so existe enquanto o bonus esta ativo:
--   { icon = ICON.x ou caminho, name, value, time = segundos, max = segundos da barra cheia,
--     note = texto no lugar da barra, tip = dica, bad = true (vermelho) }
-- Sistema novo (Winged Account, eventos...): modules.game_improvements.setBlock('id', 'Titulo', linhas)
-- mostra um grupo proprio; setBlock('id') tira.

-- coluna em /images/game/improvements (tools/minimap/build_icons.py)
local ICON = { xp = 0, boost = 1, stamina = 2, party = 3, food = 4, crit = 5, life = 6, mana = 7, forge = 8,
    account = 9, damage = 10, defense = 11, loot = 12 }
local PREY = {
    [0] = { icon = ICON.damage, what = 'Damage against this creature' },
    [1] = { icon = ICON.defense, what = 'Less damage from this creature' },
    [2] = { icon = ICON.xp, what = 'Extra experience from this creature' },
    [3] = { icon = ICON.loot, what = 'Chance of extra loot from this creature' },
}
local HOUR = 3600
local PREY_TIME = 2 * HOUR
local IMBUEMENT_TIME = 20 * HOUR
local FOOD_TIME = 20 * 60
local BOOST_TIME = HOUR
local HAPPY_START, HAPPY_TIME = 39 * 60, 3 * HOUR      -- minutos de stamina; segundos do bonus
local REFRESH = 500       -- meio segundo: os segundos da contagem nao pulam
local IMBUEMENT_POLL = 40      -- atualizacoes entre um pedido e outro ao servidor

local window, cycle, shape
local ticks = 0
local prey, imbuements, blocks, offence, forge = {}, {}, {}, {}, {}

local function percent(fraction)
    local v = math.floor(fraction * 1000 + 0.5) / 10
    return (v == math.floor(v) and '%d%%' or '%.1f%%'):format(v)
end

local function timeText(s)
    s = math.floor(s)
    if s >= 24 * HOUR then return ('%dd %02dh %02dm'):format(s / (24 * HOUR), s % (24 * HOUR) / HOUR, s % HOUR / 60) end
    if s >= HOUR then return ('%dh %02dm %02ds'):format(s / HOUR, s % HOUR / 60, s % 60) end
    if s >= 60 then return ('%dm %02ds'):format(s / 60, s % 60) end
    return ('%ds'):format(s)
end

-- Contagem em tempo real: o servidor manda os tempos de vez em quando (stamina em minutos, imbuements a cada
-- poucos segundos...). Entre um envio e outro o cliente desconta o tempo sozinho, segundo a segundo.
-- Linhas com live = true (comida) sempre correm. As outras so correm enquanto o servidor mostra o tempo caindo
-- (ex.: stamina e prey so gastam cacando), e param quando ele para de cair; paused = true nunca corre.
local LIVE_WINDOW = 90
local clocks = {}

local function liveTime(key, row)
    local now = g_clock.millis() / 1000
    local c = clocks[key]
    if not c or c.server ~= row.time then
        local dropped = c and row.time < c.server
        c = { server = row.time, stamp = now, shown = row.time,
            lastDrop = dropped and now or (c and c.lastDrop or -LIVE_WINDOW) }
        clocks[key] = c
    end
    c.seen = now
    local running = not row.paused and (row.live or now - c.lastDrop < LIVE_WINDOW)
    if running then
        c.shown = math.max(0, math.min(c.shown, row.time - (now - c.stamp)))
    end
    return c.shown
end

local function preyRows(...)
    local rows = {}
    for slot = 0, 2 do
        local p = prey[slot]
        if p then
            for _, kind in ipairs({ ... }) do
                if p.kind == kind then
                    table.insert(rows, { icon = PREY[kind].icon, name = p.name, value = '+' .. p.value .. '%',
                        time = p.time, max = PREY_TIME, tip = tr('Prey') .. ': ' .. tr(PREY[kind].what) })
                end
            end
        end
    end
    return rows
end

local function xpRates()
    local skills = modules.game_skills
    return skills and skills.getExpRating and skills.getExpRating() or {}
end

local function xpGroup(player)
    local rate = xpRates()
    local rows = {}
    local boost = rate[ExperienceRate.XP_BOOST] or 0
    if boost > 0 then
        local left = player:getStoreExpBoostTime()
        table.insert(rows, { icon = ICON.boost, name = tr('XP Boost'), value = '+' .. boost .. '%',
            time = left > 0 and left or nil, max = BOOST_TIME, tip = tr('Extra experience from the XP Boost') })
    end
    local stamina = rate[ExperienceRate.STAMINA_MULTIPLIER] or 100
    if stamina > 100 then
        table.insert(rows, { icon = ICON.stamina, name = tr('Happy stamina'), value = '+' .. (stamina - 100) .. '%',
            time = math.max(0, player:getStamina() - HAPPY_START) * 60, max = HAPPY_TIME,
            tip = tr('Extra experience while your stamina is above 39 hours') })
    elseif stamina < 100 then
        table.insert(rows, { icon = ICON.stamina, name = tr('Low stamina'), value = (stamina - 100) .. '%', bad = true,
            note = tr('Rest to recover your stamina') })
    end
    local voucher = rate[ExperienceRate.VOUCHER] or 0
    if voucher > 0 then
        table.insert(rows, { icon = ICON.xp, name = tr('XP Voucher'), value = '+' .. voucher .. '%' })
    end
    local low = rate[ExperienceRate.LOW_LEVEL] or 0
    if low > 0 then
        table.insert(rows, { icon = ICON.xp, name = tr('Low level bonus'), value = '+' .. low .. '%' })
    end
    if player:isPartySharedExperienceActive() then
        table.insert(rows, { icon = ICON.party, name = tr('Shared experience'), value = tr('On') })
    end
    for _, row in ipairs(preyRows(2)) do table.insert(rows, row) end
    return rows
end

local function combatGroup()
    local rows = preyRows(0, 1)
    local function add(icon, name, value, tip)
        if value and value > 0.0001 then
            table.insert(rows, { icon = icon, name = tr(name), value = percent(value), tip = tip and tr(tip) })
        end
    end
    if (offence.crit or 0) > 0.0001 then
        table.insert(rows, { icon = ICON.crit, name = tr('Critical hit'), value = percent(offence.crit),
            note = tr('Extra damage') .. ' +' .. percent(offence.critDamage or 0) })
    end
    add(ICON.damage, 'Onslaught', offence.onslaught, 'Chance to deal 60% more damage')
    add(ICON.life, 'Life leech', offence.life)
    add(ICON.mana, 'Mana leech', offence.mana)
    add(ICON.forge, 'Momentum', forge.momentum, 'Chance to reduce all spell cooldowns by 2 seconds')
    add(ICON.forge, 'Transcendence', forge.transcendence, 'Chance to turn into your vocation avatar')
    add(ICON.forge, 'Amplification', forge.amplification, 'Amplifies the effects of your tiered items')
    return rows
end

local function imbuementGroup()
    -- o mesmo imbuement em duas pecas vira uma linha so, com o tempo da que acaba antes
    local byName, rows = {}, {}
    for _, item in ipairs(imbuements) do
        for _, slot in pairs(item.slots or {}) do
            if slot.duration > 0 then
                local row = byName[slot.name]
                if not row then
                    row = { icon = '/images/game/imbuing/icons/' .. slot.iconId, name = slot.name, time = slot.duration,
                        max = IMBUEMENT_TIME, count = 0, paused = true }
                    byName[slot.name] = row
                    table.insert(rows, row)
                end
                row.count = row.count + 1
                row.time = math.min(row.time, slot.duration)
                if slot.state then row.paused = false end
            end
        end
    end
    for _, row in ipairs(rows) do
        row.value = row.count > 1 and ('x' .. row.count) or ''
        row.tip = row.name .. '\n' .. (row.paused and tr('Paused out of combat') or tr('Running'))
    end
    table.sort(rows, function(a, b) return a.time < b.time end)
    return rows
end

local function regenGroup(player)
    local rows = {}
    local food = player:getRegenerationTime()
    if food > 0 then
        table.insert(rows, { icon = ICON.food, name = tr('Well fed'), value = '', time = food, max = FOOD_TIME, live = true,
            tip = tr('You regenerate hit points and mana while you are fed') })
    end
    return rows
end

local function collect(player)
    local groups = {
        { title = tr('Experience'), rows = xpGroup(player) },
        { title = tr('Combat'), rows = combatGroup() },
        { title = tr('Imbuements'), rows = imbuementGroup() },
        { title = tr('Regeneration'), rows = regenGroup(player) },
        { title = tr('Loot'), rows = preyRows(3) },
    }
    local extra = {}
    for _, block in pairs(blocks) do table.insert(extra, block) end
    table.sort(extra, function(a, b) return a.title < b.title end)
    for i, block in ipairs(extra) do table.insert(groups, i, block) end
    return groups
end

-- -------------------------------------------------------------------- janela
local function buildRow(panel, row)
    local w = g_ui.createWidget('ImprovementRow', panel)
    if type(row.icon) == 'number' then
        w.icon:setSize({ width = 13, height = 13 })
        w.icon:setMarginLeft(8)
        w.name:setMarginLeft(10)
        w.icon:setImageSource('/images/game/improvements')
        w.icon:setImageClip({ x = row.icon * 13, y = 0, width = 13, height = 13 })
    else
        w.icon:setImageSource(row.icon)
        w.icon:setImageClip({ x = 0, y = 0, width = 64, height = 64 })
    end
    w.name:setText(row.name)
    w.value:setColor(row.bad and '#ff8a70' or '#ffd877')
    w.track:setVisible(row.time ~= nil)
    w.time:setVisible(row.time ~= nil)
    w.note:setVisible(row.note ~= nil)
    if not row.time and not row.note then
        w:setHeight(20)
    end
    return w
end

local function updateRow(w, row, key)
    if row.time then row.time = liveTime(key, row) end
    w.value:setText(row.value or '')
    w:setTooltip(row.tip or row.name)
    if row.note then w.note:setText(row.note) end
    if row.time then
        w.time:setText(timeText(row.time))
        local share = math.max(0, math.min(1, row.time / (row.max or row.time)))
        local room = w.track:getWidth() - 2
        w.track.fill:setWidth(math.max(1, math.floor(room * share)))
        local low = row.time < 600
        w.track.fill:setBackgroundColor(low and '#d04a36' or '#e0a83e')
        w.time:setColor(low and '#ff8a70' or '#d9c9ad')
    end
end

local function updateSummary(w)
    local rate = xpRates()
    local base = rate[ExperienceRate.BASE] or 100
    local total = modules.game_skills.getTotalExpRateMultiplier()
    local extra = (rate[ExperienceRate.VOUCHER] or 0) + (rate[ExperienceRate.XP_BOOST] or 0) +
        (rate[ExperienceRate.LOW_LEVEL] or 0)
    local stamina = rate[ExperienceRate.STAMINA_MULTIPLIER] or 100
    w.total:setText(('x%.2f'):format(total))
    local detail = base .. '%'
    if extra > 0 then detail = detail .. ' +' .. extra .. '%' end
    if stamina ~= 100 then detail = detail .. (' x%.1f'):format(stamina / 100) end
    w.detail:setText(detail)
    w:setTooltip(tr('Base rate') .. ': ' .. base .. '%\n' .. tr('Bonuses') .. ': +' .. extra .. '%\n' ..
        tr('Stamina') .. ': x' .. ('%.2f'):format(stamina / 100))
end

local function refresh()
    local player = g_game.getLocalPlayer()
    if not window or not window:isVisible() or not player or not g_game.isOnline() then return end
    ticks = ticks + 1
    if ticks % IMBUEMENT_POLL == 1 then g_game.imbuementDurations(true) end

    local panel = window.contentsPanel
    local groups = collect(player)
    local key = {}
    for _, group in ipairs(groups) do
        for _, row in ipairs(group.rows) do
            table.insert(key, table.concat({ group.title, tostring(row.icon), row.name, row.time and 't' or row.note and 'n' or '-',
                row.bad and 'b' or '' }, '|'))
        end
    end
    key = table.concat(key, ';')
    if key ~= shape then
        shape = key
        panel:destroyChildren()
        g_ui.createWidget('ImprovementSummary', panel):setId('summary')
        local height = 46
        local n = 0
        for _, group in ipairs(groups) do
            if #group.rows > 0 then
                g_ui.createWidget('ImprovementGroup', panel).title:setText(group.title)
                height = height + 23
                for _, row in ipairs(group.rows) do
                    n = n + 1
                    local w = buildRow(panel, row)
                    w:setId('row' .. n)
                    height = height + w:getHeight() + 2
                end
            end
        end
        if n == 0 then
            g_ui.createWidget('ImprovementEmpty', panel)
            height = height + 34
        end
        window.fitHeight = math.min(height + 24 + 10 + 4, rootWidget:getHeight() - 40)
        panel:updateLayout()
        -- a janela cresce com o conteudo: barra de rolagem so se nao couber na tela
        local bar = window:getChildById('miniwindowScrollBar')
        bar:setWidth(height + 38 > window.fitHeight and 12 or 0)
    end
    if not window:isOn() and window:getHeight() ~= window.fitHeight then
        window:setHeight(window.fitHeight)
        window:bindRectToParent()
    end
    updateSummary(panel.summary)
    local n = 0
    for _, group in ipairs(groups) do
        for _, row in ipairs(group.rows) do
            n = n + 1
            local w = panel:getChildById('row' .. n)
            if w then updateRow(w, row, group.title .. '|' .. tostring(row.icon) .. '|' .. row.name) end
        end
    end
end

local function imbuementTrackerOpen()
    local tracker = modules.game_imbuementtracker
    local button = tracker and tracker.imbuementTrackerButton
    return button ~= nil and button:isOn()
end

function isOpen()
    return window ~= nil and window:isExplicitlyVisible()
end

function show()
    if not window then return end
    g_settings.set('apterisImprovementsOpen', true)
    ticks, shape = 0, nil
    modules.game_apterislayout.addMiniWindow(window)
    refresh()
    -- a primeira medida das barras so existe depois que a janela ganha largura
    addEvent(refresh)
end

function hide()
    if not window then return end
    g_settings.set('apterisImprovementsOpen', false)
    window:close()
    if g_game.isOnline() and not imbuementTrackerOpen() then g_game.imbuementDurations(false) end
end

function toggle()
    if isOpen() then hide() else show() end
end

function setBlock(id, title, rows)
    blocks[id] = title and rows and #rows > 0 and { title = title, rows = rows } or nil
    refresh()
end

-- ------------------------------------------------------------------- eventos
function onPreyActive(slot, name, outfit, kind, value, grade, timeLeft)
    prey[slot] = PREY[kind] and { name = (name:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end)),
        kind = kind, value = value, time = timeLeft } or nil
    refresh()
end

function onPreyTimeLeft(slot, timeLeft)
    if not prey[slot] then return end
    prey[slot].time = timeLeft
    if timeLeft == 0 then prey[slot] = nil end
end

function clearPrey(slot)
    prey[slot] = nil
end

function onImbuements(items)
    imbuements = items or {}
    refresh()
end

function onOffence(_, life, mana, crit, critDamage, onslaught)
    offence = { life = life, mana = mana, crit = crit, critDamage = critDamage, onslaught = onslaught }
end

function onForge(_, momentum, transcendence, amplification)
    forge = { momentum = momentum, transcendence = transcendence, amplification = amplification }
end

function onGameStart()
    if not g_settings.getBoolean('apterisImprovementsOpen') then return end
    scheduleEvent(function() if g_game.isOnline() then show() end end, 1500)
end

function onGameEnd()
    prey, imbuements, blocks, offence, forge, clocks = {}, {}, {}, {}, {}, {}
    if window then window:close(true) end
end

local gameEvents = { onGameStart = onGameStart, onGameEnd = onGameEnd, onPreyActive = onPreyActive,
    onPreyTimeLeft = onPreyTimeLeft, onPreyInactive = clearPrey, onPreyLocked = clearPrey, onPreySelection = clearPrey,
    onPreySelectionChangeMonster = clearPrey, onPreyListSelection = clearPrey, onPreyWildcardSelection = clearPrey,
    onUpdateImbuementTracker = onImbuements }
local playerEvents = { onImbuementsChange = onOffence, onForgeBonusesChange = onForge }

function init()
    g_ui.importStyle('game_improvements')
    window = g_ui.createWidget('ImprovementTracker', modules.game_interface.getRightPanel())
    for _, id in ipairs({ 'toggleFilterButton', 'contextMenuButton', 'newWindowButton', 'lockButton' }) do
        local button = window:recursiveGetChildById(id)
        if button then button:hide() end
    end
    window:setContentMinimumHeight(60)
    window:setup()
    window:hide()
    window:getChildById('closeButton').onClick = hide
    connect(g_game, gameEvents)
    connect(LocalPlayer, playerEvents)
    cycle = cycleEvent(refresh, REFRESH)
end

function terminate()
    removeEvent(cycle)
    disconnect(g_game, gameEvents)
    disconnect(LocalPlayer, playerEvents)
    if window then window:destroy() window = nil end
end
