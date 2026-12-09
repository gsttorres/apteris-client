-- Apteris: card de detalhes do item ao passar o mouse.
--
-- O cliente mostra na hora o que ja sabe (icone, quantidade, lugar, id) e pede o resto
-- (nome, peso, atributos, descricao) ao servidor, pelo opcode estendido 51:
--   cliente -> servidor:  pedido|itemId|c|<container>|<slot>   item numa bolsa aberta
--                         pedido|itemId|s|<slot>               item equipado
--                         pedido|itemId|t|<quantidade>         so o tipo (hotkey, troca)
--   servidor -> cliente:  pedido \n nome \n preco do NPC|media do market \n descricao (pode ter varias linhas)
-- Sem resposta (servidor sem o script), o card fica so com o que o cliente sabe.

local OPCODE = 51
local DELAY = 300
local FRESH_MS = 8000 -- a mesma resposta vale por este tempo
local MAX_WAITING = 64

local card = nil
local showEvent = nil
local watchEvent = nil
local target = nil -- UIItem sob o mouse
local shownKey = nil
local requestId = 0
local waiting = {} -- [pedido] = chave
local waitingCount = 0
local cache = {} -- [chave] = { at, name, text, npc, market }
local names = {} -- [itemId] = nome, para o titulo aparecer sem esperar

local LABELS = { atk = 'Attack', def = 'Defense', arm = 'Armor', vol = 'Volume', range = 'Range',
                 ['hit%'] = 'Hit chance', classification = 'Classification', tier = 'Tier' }

local function trim(s)
    return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

-- onde o item esta, do jeito que o servidor entende
local function locate(widget, item)
    local pos = item:getPosition()
    if not widget:isVirtual() and pos and pos.x == 65535 then
        if pos.y >= 64 then
            return 'c|' .. (pos.y - 64) .. '|' .. pos.z
        elseif pos.y <= 11 then
            return 's|' .. pos.y
        end
    end
    return 't|' .. math.max(1, item:getCount())
end

-- so estes itens ganham card: inventario, bolsas, troca e barra de hotkeys. As outras telas
-- (Store, Cyclopedia, Market...) ja mostram os detalhes nelas mesmas.
local function wants(widget)
    if not g_game.isOnline() or widget:getClassName() ~= 'UIItem' then
        return false
    end
    local item = widget:getItem()
    if not item or item:getId() < 100 then
        return false
    end
    if widget.itemCardInfo or widget.itemCardPlace then
        return true
    end
    local pos = item:getPosition()
    return not widget:isVirtual() and pos ~= nil and pos.x == 65535 and pos.y > 0
end

local function kindOf(item)
    local parts = {}
    local market = item:getMarketData()
    local category = market and market.category and MarketCategoryStrings[market.category]
    if category and market.category ~= 0 and market.category ~= 9 and market.name and #market.name > 0 then
        table.insert(parts, tr(category))
    elseif item:isContainer() then
        table.insert(parts, tr('Container'))
    else
        table.insert(parts, tr('Item'))
    end
    table.insert(parts, item:isStackable() and tr('Stackable') or tr('Not stackable'))
    return table.concat(parts, ' - ')
end

local function nameOf(item)
    local id = item:getId()
    if names[id] then
        return names[id]
    end
    local market = item:getMarketData()
    local name = market and market.name
    if not name or #name == 0 then
        -- getName so existe nas builds com editor; sem ele o titulo vira 'Item <id>'
        local thing = g_things.getThingType(id, ThingCategoryItem)
        name = item.getName and item:getName() or thing and thing.getName and thing:getName()
    end
    if name and #name > 0 then
        return name
    end
end

local function title(name)
    return (name:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end

-- separa "Atk:24, Def:20 +1, protection fire +5%" nas virgulas fora de parenteses
local function splitTop(text)
    local list, depth, start = {}, 0, 1
    for i = 1, #text do
        local ch = text:sub(i, i)
        if ch == '(' then
            depth = depth + 1
        elseif ch == ')' then
            depth = depth - 1
        elseif ch == ',' and depth == 0 then
            table.insert(list, trim(text:sub(start, i - 1)))
            start = i + 1
        end
    end
    table.insert(list, trim(text:sub(start)))
    return list
end

-- texto do "look" do servidor -> linhas de atributo e de descricao
local function parse(text)
    local rows, lines, weight = {}, {}, nil
    local first, rest = text:match('^([^\n]*)\n?(.*)$')
    local open = first:find('%(')
    if open then
        local inner = first:sub(open):match('^(%b())')
        if inner then
            for _, part in ipairs(splitTop((inner:sub(2, -2):gsub(' Tier:', ', Tier:')))) do
                local key, value = part:match('^([^:]+):%s*(.+)$')
                if key then
                    local known = LABELS[key:lower()]
                    table.insert(rows, { known and tr(known) or key, value })
                elseif #part > 0 then
                    table.insert(rows, { part:sub(1, 1):upper() .. part:sub(2) })
                end
            end
            rest = first:sub(open + #inner):gsub('^%s*%.?%s*', '') .. '\n' .. rest
        end
    else
        -- "a torch that ... . It weighs" na mesma linha: o que vem depois do ponto e descricao
        local after = first:match('%.%s+(.+)$')
        if after then
            rest = after .. '\n' .. rest
        end
    end
    for line in (rest .. '\n'):gmatch('(.-)\n') do
        line = trim(line)
        local w = line:match('[Ii]t weighs ([%d%.,]+) oz') or line:match('[Tt]hey weigh ([%d%.,]+) oz')
        if w then
            weight = w .. ' oz'
            line = trim(line:gsub('[Ii]t weighs [%d%.,]+ oz%.?', ''):gsub('[Tt]hey weigh [%d%.,]+ oz%.?', ''))
        end
        local class, tier = line:match('^Classification: (%d+) Tier: (%d+)%.?$')
        if class then
            table.insert(rows, { tr('Classification'), class })
            table.insert(rows, { tr('Tier'), tier })
        elseif #line > 0 then
            table.insert(lines, line)
        end
    end
    return rows, lines, weight
end

local function addRow(key, value)
    local row = g_ui.createWidget('ItemCardRow', card:getChildById('body'))
    row:getChildById('key'):setText(key)
    local label = row:getChildById('value')
    label:setText(value)
    -- valor comprido desce para uma linha propria, em vez de passar por cima do nome
    local space = card:getWidth() - card:getPaddingLeft() - card:getPaddingRight()
    if row:getChildById('key'):getTextSize().width + label:getTextSize().width + 8 > space then
        label:destroy()
        local line = g_ui.createWidget('ItemCardLine', card:getChildById('body'))
        line:setText(value)
        line:setColor('#efe3cf')
    end
end

local function addLine(text, color)
    local line = g_ui.createWidget('ItemCardLine', card:getChildById('body'))
    line:setText(text)
    if color then
        line:setColor(color)
    end
end

local function addRule()
    local body = card:getChildById('body')
    local last = body:getLastChild()
    if not last or last:getStyleName() ~= 'ItemCardRule' then -- nunca duas linhas seguidas
        g_ui.createWidget('ItemCardRule', body)
    end
end

local function place()
    local mouse, screen = g_window.getMousePosition(), rootWidget:getSize()
    local w, h = card:getWidth(), card:getHeight()
    local x, y = mouse.x + 16, mouse.y + 16
    if x + w > screen.width - 4 then
        x = mouse.x - w - 10
    end
    if y + h > screen.height - 4 then
        y = screen.height - h - 4
    end
    card:setPosition({ x = math.max(4, x), y = math.max(4, y) })
end

local function keyOf(widget, item)
    local where = locate(widget, item)
    return table.concat({ item:getId(), item:getCountOrSubType(), item:getTier(), where }, ':')
end

local function gold(value)
    return comma_value(value or 0) .. ' gp'
end

local function fill(widget, item)
    local key = keyOf(widget, item)
    shownKey = key
    local data = cache[key]
    local id, count = item:getId(), item:getCount()
    local info = widget.itemCardInfo

    local head = card:getChildById('head')
    local icon = head:getChildById('icon')
    icon:setItemId(id)
    icon:setItemCount(count)
    local label = head:getChildById('name')
    label:setText(title(data and data.name or nameOf(item) or tr('Item') .. ' ' .. id))
    for _, font in ipairs({ 'apteris-runic-8', 'apteris-runic-7', 'apteris-text-bold-7' }) do
        label:setFont(font)
        if label:getTextSize().width <= card:getWidth() - 64 then
            break
        end
    end
    head:getChildById('kind'):setText(kindOf(item))

    local body = card:getChildById('body')
    body:destroyChildren()
    addRule()
    local rows, lines, weight = {}, {}, nil
    if data then
        rows, lines, weight = parse(data.text)
    end
    if info then
        addRow(tr('Amount'), tostring(info.amount))
        addRow(tr('Hotkey'), info.hotkey)
        if info.extra then
            addLine(info.extra, '#efe3cf')
        end
    elseif item:isStackable() or count > 1 then
        addRow(tr('Quantity'), tostring(count))
    end
    if weight then
        addRow(tr('Weight'), weight)
    end
    if not data and item:getTier() > 0 then
        addRow(tr('Tier'), tostring(item:getTier()))
    end
    if #rows > 0 then
        addRule()
        for _, row in ipairs(rows) do
            if row[2] then
                addRow(row[1], row[2])
            else
                addLine(row[1], '#efe3cf')
            end
        end
    end
    if #lines > 0 then
        addRule()
        for _, line in ipairs(lines) do
            addLine(line)
        end
    end
    addRule()
    addRow(tr('NPC sell price'), gold(data and data.npc))
    addRow(tr('Market average'), gold(data and data.market))
    addRule()
    local hint = tr('Shift + click to look')
    if info then
        hint = info.action
    elseif widget.itemCardPlace then
        hint = tr('Click to inspect')
    end
    addLine(hint, '#8c7a61')
    -- a altura so fica certa depois do layout; reposiciona em seguida
    addEvent(function()
        if card and card:isVisible() then
            place()
        end
    end)
end

local function request(widget, item)
    local key = keyOf(widget, item)
    local known = cache[key]
    if known and g_clock.millis() - known.at < FRESH_MS then
        return
    end
    local protocol = g_game.getProtocolGame()
    if not protocol or waitingCount >= MAX_WAITING then
        return
    end
    for _, waitingKey in pairs(waiting) do
        if waitingKey == key then
            return
        end
    end
    requestId = requestId % 60000 + 1
    waiting[requestId] = key
    waitingCount = waitingCount + 1
    local mine = requestId
    scheduleEvent(function()
        if waiting[mine] then
            waiting[mine] = nil
            waitingCount = waitingCount - 1
        end
    end, 2000)
    local where = locate(widget, item)
    protocol:sendExtendedOpcode(OPCODE, requestId .. '|' .. item:getId() .. '|' .. where)
end

local function hide()
    removeEvent(showEvent)
    showEvent = nil
    if watchEvent then
        removeEvent(watchEvent)
        watchEvent = nil
    end
    target, shownKey = nil, nil
    if card then
        card:hide()
    end
end

-- acompanha o mouse e some quando o item sai de baixo dele, muda de lugar ou e arrastado
local function watch()
    local w = target
    if not w or w:isDestroyed() or not w:isVisible() or not wants(w) or g_mouse.isPressed() or g_ui.getDraggingWidget()
        or not w:containsPoint(g_window.getMousePosition()) then
        hide()
        return
    end
    local item = w:getItem()
    if keyOf(w, item) ~= shownKey then
        fill(w, item)
        request(w, item)
    end
    place()
end

local function show()
    showEvent = nil
    local w = target
    if not w or w:isDestroyed() or not w:isVisible() or not wants(w) or g_mouse.isPressed() or g_ui.getDraggingWidget() then
        hide()
        return
    end
    local item = w:getItem()
    fill(w, item)
    request(w, item)
    card:show()
    card:raise()
    place()
    watchEvent = cycleEvent(watch, 30)
end

local function onItemHover(widget, hovered)
    if hovered then
        hide()
        if wants(widget) then
            target = widget
            showEvent = scheduleEvent(show, DELAY)
        end
    elseif widget == target then
        hide()
    end
end

local function onItemDestroy(widget)
    if widget == target then
        hide()
    end
end

local function onReply(protocol, opcode, buffer)
    local id, name, npc, market, text = buffer:match('^(%d+)\n([^\n]*)\n(%d+)|(%d+)\n(.*)$')
    local key = id and waiting[tonumber(id)]
    if not key then
        return
    end
    waiting[tonumber(id)] = nil
    waitingCount = waitingCount - 1
    if #name == 0 then
        return
    end
    cache[key] = { at = g_clock.millis(), name = name, text = text, npc = tonumber(npc), market = tonumber(market) }
    names[tonumber(key:match('^%d+'))] = name
    if target and not target:isDestroyed() and key == shownKey and target:getItem() then
        fill(target, target:getItem())
    end
end

local function onGameEnd()
    hide()
    cache, waiting, waitingCount = {}, {}, 0
end

function init()
    g_ui.importStyle('game_itemcard')
    card = g_ui.createWidget('ItemCard', rootWidget)
    card:hide()
    connect(UIItem, { onHoverChange = onItemHover, onDestroy = onItemDestroy })
    connect(g_game, { onGameEnd = onGameEnd })
    ProtocolGame.registerExtendedOpcode(OPCODE, onReply)
end

function terminate()
    hide()
    ProtocolGame.unregisterExtendedOpcode(OPCODE)
    disconnect(UIItem, { onHoverChange = onItemHover, onDestroy = onItemDestroy })
    disconnect(g_game, { onGameEnd = onGameEnd })
    if card then
        card:destroy()
        card = nil
    end
end
