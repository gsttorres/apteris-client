-- Marcacoes do mapa (descidas, subidas, cordas, portais...) e textos por cima do minimapa.
-- Os pontos vem de marks_data.lua, gerado por tools/minimap/build_minimap.py; os desenhos de
-- tools/minimap/build_icons.py. Sao milhares de pontos: so os que estao a vista viram widget,
-- e os widgets sao reaproveitados. Usado pelo minimapa do jogo e pelo mapa da Cyclopedia.

-- id = posicao na lista = coluna da imagem; minZoom = ate que afastamento aparece
MARKS = {
    { id = 'down', name = 'Way down', minZoom = 0 },
    { id = 'up', name = 'Way up', minZoom = 0 },
    { id = 'rope', name = 'Rope spot', minZoom = 0 },
    { id = 'portal', name = 'Portal', minZoom = -2 },
    { id = 'temple', name = 'Temple', minZoom = -5 },
    { id = 'depot', name = 'Depot', minZoom = -3 },
    { id = 'boat', name = 'Travel', minZoom = -3 },
    { id = 'bank', name = 'Bank', minZoom = -2 },
    { id = 'shop', name = 'Shop', minZoom = 0 },
}
-- quem fica quando duas marcacoes caem no mesmo lugar da tela
local PRIORITY = { 5, 6, 7, 4, 1, 2, 3, 8, 9 }
local SHEET = '/images/game/minimap/marks'
local PLAYER = '/images/game/minimap/player'
local SEA_FLOOR = 7
local CELL = 64
local BIG_ZOOM = 3      -- a partir daqui o icone dobra de tamanho

local rank = {}
for order, kind in ipairs(PRIORITY) do rank[kind] = order end

local floors            -- [andar][celula] = lista de marcas
local views = {}        -- minimapas ligados
local markCycle

local function cellKey(cx, cy) return cx * 4096 + cy end

local function insert(z, mark)
    local floor = floors[z]
    if not floor then floor = {} floors[z] = floor end
    local key = cellKey(math.floor(mark.x / CELL), math.floor(mark.y / CELL))
    local cell = floor[key]
    if not cell then cell = {} floor[key] = cell end
    cell[#cell + 1] = mark
end

local function loadMarks()
    if floors then return end
    floors = {}
    for _, group in ipairs(MINIMAP_MARKS.points) do
        for x, y in group[3]:gmatch('(%d+),(%d+)') do
            insert(group[1], { kind = group[2], x = tonumber(x), y = tonumber(y) })
        end
    end
    for _, m in ipairs(MINIMAP_MARKS.named) do
        insert(m[1], { kind = m[2], x = m[3], y = m[4], name = m[5] })
    end
    MINIMAP_MARKS = nil
end

-- ---------------------------------------------------------------- preferencias (settings.lua)
function isMarkKindVisible(kind)
    return getSetting('icon_' .. MARKS[kind].id)
end

-- as opcoes mudaram
function applyMarks()
    for widget in pairs(views) do
        widget.marksLayer:setOpacity(getSetting('iconOpacity') / 100)
        widget:onViewChange()
    end
end

function setMarkIcon(widget, kind)
    widget:setImageSource(SHEET)
    widget:setImageClip({ x = (kind - 1) * 13, y = 0, width = 13, height = 13 })
end

function markTitle(mark)
    local title = tr(MARKS[mark.kind].name)
    if not mark.name then return title end
    return mark.kind == 5 and (mark.name .. ' ' .. title) or (title .. ': ' .. mark.name)
end

-- -------------------------------------------------------------------- desenho
local function refreshView(widget)
    local layer = widget.marksLayer
    if not layer or layer:isDestroyed() then return end
    local pool = layer.pool
    local used = 0
    widget.shownMarks = {}
    local zoom = widget:getZoom()
    local rect = widget:getRect()
    local camera = widget:getCameraPosition()
    if getSetting('icons') and widget:isVisible() and rect.width > 8 and camera then
        loadMarks()
        local scale = widget:getScale()
        local halfW, halfH = rect.width / scale / 2 + 2, rect.height / scale / 2 + 2
        local x1, x2, y1, y2 = camera.x - halfW, camera.x + halfW, camera.y - halfH, camera.y + halfH
        local floor = floors[camera.z] or {}
        local found = {}
        local show = {}
        for kind, info in ipairs(MARKS) do show[kind] = zoom >= info.minZoom and isMarkKindVisible(kind) end
        for cx = math.floor(x1 / CELL), math.floor(x2 / CELL) do
            for cy = math.floor(y1 / CELL), math.floor(y2 / CELL) do
                for _, m in ipairs(floor[cellKey(cx, cy)] or {}) do
                    if show[m.kind] and m.x >= x1 and m.x <= x2 and m.y >= y1 and m.y <= y2 then
                        found[#found + 1] = m
                    end
                end
            end
        end
        -- com "Show unexplored areas" desligada, icone so onde o jogador ja passou
        if not getSetting('unexplored') and g_minimap.isExplored then
            for i = #found, 1, -1 do
                if not g_minimap.isExplored({ x = found[i].x, y = found[i].y, z = camera.z }) then
                    table.remove(found, i)
                end
            end
        end
        table.sort(found, function(a, b)
            if a.kind ~= b.kind then return rank[a.kind] < rank[b.kind] end
            if a.y ~= b.y then return a.y < b.y end
            return a.x < b.x
        end)
        local small = getSetting('smallIcons')
        local big = zoom >= BIG_ZOOM and not small
        local size = big and 26 or small and 9 or 13
        local gap = size - 2
        local taken = {}
        for _, m in ipairs(found) do
            -- grade presa ao mapa, para a escolha nao mudar enquanto se anda
            local gx, gy = math.floor(m.x * scale / gap), math.floor(m.y * scale / gap)
            local free = true
            for ix = gx - 1, gx + 1 do
                for iy = gy - 1, gy + 1 do
                    local other = taken[ix * 1000000 + iy]
                    if other and math.abs(other.x - m.x) * scale < gap and math.abs(other.y - m.y) * scale < gap then
                        free = false
                    end
                end
            end
            if free and used < 400 then
                taken[gx * 1000000 + gy] = m
                local point = widget:getTilePoint({ x = m.x, y = m.y, z = camera.z })
                used = used + 1
                local icon = pool[used]
                if not icon then
                    icon = g_ui.createWidget('MinimapMark', layer)
                    pool[used] = icon
                end
                if icon.kind ~= m.kind or icon.shownSize ~= size then
                    icon.kind, icon.shownSize = m.kind, size
                    icon:setSize({ width = size, height = size })
                    icon:setImageSource(SHEET)
                    icon:setImageClip({ x = (m.kind - 1) * size, y = big and 13 or small and 39 or 0, width = size, height = size })
                end
                icon:setPosition({ x = point.x - math.floor(size / 2), y = point.y - math.floor(size / 2) })
                icon:setVisible(true)
                widget.shownMarks[used] = { mark = m, x = point.x, y = point.y, reach = size / 2 + 1 }
            end
        end
    end
    for i = used + 1, #pool do pool[i]:setVisible(false) end
end

local function floorText(z)
    if z == SEA_FLOOR then return tr('Ground floor') end
    if z < SEA_FLOOR then return tr('Floor') .. ' +' .. (SEA_FLOOR - z) end
    return tr('Floor') .. ' -' .. (z - SEA_FLOOR)
end

local function chip(widget, right)
    local label = g_ui.createWidget('MinimapChip', widget)
    label:addAnchor(right and AnchorTop or AnchorBottom, 'parent', right and AnchorTop or AnchorBottom)
    label:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    return label
end

-- liga as marcacoes, o andar e as coordenadas num UIMinimap
function attachMarks(widget)
    if views[widget] then return end
    views[widget] = true
    local layer = g_ui.createWidget('MinimapMarksLayer')
    widget:insertChild(1, layer)
    layer:fill('parent')
    layer.pool = {}
    widget.marksLayer = layer
    widget.floorChip = chip(widget, true)
    widget.hoverChip = chip(widget, false)
    widget.hoverChip:hide()

    local pending
    function widget:refreshMarks()
        if pending then return end
        pending = addEvent(function()
            pending = nil
            if not widget:isDestroyed() then refreshView(widget) end
        end)
    end
    function widget:onViewChange()
        local camera = self:getCameraPosition()
        self.floorChip:setText(floorText(camera and camera.z or SEA_FLOOR))
        self.floorChip:setVisible(getSetting('floorName'))
        self:refreshMarks()
    end
    widget.onMouseMove = function(self, mousePos)
        if not self:containsPoint(mousePos) then self.hoverChip:hide() return false end
        local tile = self:getTilePosition(mousePos)
        if not tile then return false end
        local text = getSetting('coordinates') and string.format('%d, %d, %d', tile.x, tile.y, tile.z) or ''
        for _, shown in ipairs(self.shownMarks or {}) do
            if math.abs(shown.x - mousePos.x) <= shown.reach and math.abs(shown.y - mousePos.y) <= shown.reach then
                text = markTitle(shown.mark) .. (text ~= '' and '   ' .. text or '')
                break
            end
        end
        self.hoverChip:setText(text)
        self.hoverChip:setVisible(text ~= '')
        return false
    end
    connect(widget, {
        onHoverChange = function(self, hovered) if not hovered then self.hoverChip:hide() end end,
        onGeometryChange = function(self) self:refreshMarks() end,
        onVisibilityChange = function(self, visible) if visible then self:refreshMarks() end end,
        onDestroy = function(self) views[self] = nil end
    })
    widget:onViewChange()
end

-- --------------------------------------------------------------- seta do jogador
local DIRECTION_COLUMN = { [0] = 0, [1] = 1, [2] = 2, [3] = 3, [4] = 1, [5] = 1, [6] = 3, [7] = 3 }

local function turnArrows()
    local player = g_game.getLocalPlayer()
    if not player or not g_game.isOnline() then return end
    local column = getSetting('arrow') and (DIRECTION_COLUMN[player:getDirection()] or 2) or 0
    local pos = player:getPosition()
    for widget in pairs(views) do
        local cross = widget.cross
        if cross and not cross:isDestroyed() then
            if cross.arrowColumn ~= column then
                cross.arrowColumn = column
                cross:setImageSource(PLAYER)
                cross:setImageClip({ x = column * 17, y = 0, width = 17, height = 17 })
            end
            local camera = widget:getCameraPosition()
            cross:setOpacity(pos and camera and camera.z == pos.z and 1 or 0.45)
        end
    end
end

function startMarks()
    attachMarks(getMiniMapUi())
    markCycle = cycleEvent(turnArrows, 100)
end

function stopMarks()
    removeEvent(markCycle)
    markCycle = nil
end
