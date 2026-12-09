-- Opcoes do minimapa, guardadas por personagem. Aparecem em tres lugares: no botao Setup e no
-- clique direito do minimapa (as mais usadas) e em Options > Interface > Minimap (todas).
-- Opcao nova: uma linha em OPTIONS e, se ela mexer em algo que ja esta na tela, em applySettings().

OPTIONS = {
    { id = 'icons', name = 'Show map icons', default = true, quick = true },
    -- as de cada tipo de icone (icon_down, icon_up...) entram aqui, vindas de MARKS
    { id = 'flags', name = 'Show my own marks', default = true, quick = true },
    { id = 'unexplored', name = 'Show unexplored areas', default = true, quick = true },
    { id = 'coordinates', name = 'Show coordinates under the mouse', default = true, quick = true },
    { id = 'floorName', name = 'Show the current floor', default = true },
    { id = 'cursorZoom', name = 'Zoom towards the mouse', default = false, quick = true },
    { id = 'follow', name = 'Keep the map centered while walking', default = true, quick = true },
    { id = 'smallIcons', name = 'Small icons', default = false, quick = true },
    { id = 'arrow', name = 'Show which way I am facing', default = true },
    { id = 'iconOpacity', name = 'Icon opacity', default = 100, min = 20, max = 100 },
}

for kind = #MARKS, 1, -1 do
    table.insert(OPTIONS, 2, { id = 'icon_' .. MARKS[kind].id, name = MARKS[kind].name, default = true, kind = kind })
end

local NODE = 'apterisMinimap'
local byId = {}
for _, option in ipairs(OPTIONS) do byId[option.id] = option end

local values, owner = {}, nil
local panel

local function character()
    local name = g_game.getCharacterName()
    return name and name ~= '' and name or nil
end

local function read()
    local name = character()
    if name == owner and owner then return end
    owner, values = name, {}
    local all = name and g_settings.getNode(NODE)
    local mine = all and all[name]
    if type(mine) ~= 'table' then return end
    for id, option in pairs(byId) do
        local v = mine[id]
        if v ~= nil then
            if type(option.default) == 'number' then
                values[id] = tonumber(v)
            else
                values[id] = v == true or v == 'true'
            end
        end
    end
end

function getSetting(id)
    read()
    local v = values[id]
    if v == nil then return byId[id].default end
    return v
end

function applySettings()
    local map = getMiniMapUi()
    if g_minimap.setShowUnexplored then g_minimap.setShowUnexplored(getSetting('unexplored')) end
    for _, flag in pairs(map.flags) do flag:setVisible(getSetting('flags')) end
    local button = rootWidget:recursiveGetChildById('apterisMinimapMarks')
    if button then button:setOn(getSetting('icons')) end
    applyMarks()
    if panel then
        for _, option in ipairs(OPTIONS) do
            local row = panel:recursiveGetChildById(option.id)
            if row and row.setChecked and type(option.default) == 'boolean' then
                row:setChecked(getSetting(option.id))
            elseif row then
                row:getChildById('bar'):setValue(getSetting(option.id))
            end
        end
    end
end

function setSetting(id, value)
    if getSetting(id) == value then return end
    values[id] = value
    if owner then
        local all = g_settings.getNode(NODE) or {}
        all[owner] = values
        g_settings.setNode(NODE, all)
    end
    if id == 'follow' and value then resetMap() end
    applySettings()
end

function toggleMarks()
    setSetting('icons', not getSetting('icons'))
end

function resetSettings()
    for _, option in ipairs(OPTIONS) do
        values[option.id] = option.default
    end
    if owner then
        local all = g_settings.getNode(NODE) or {}
        all[owner] = values
        g_settings.setNode(NODE, all)
    end
    applySettings()
end

function openSettings()
    modules.client_options.openOptionsCategory('Interface', 'Minimap')
end

-- menu rapido; pos = onde abrir; mapPos = ponto do mapa clicado (so no clique direito)
function openMenu(pos, mapPos)
    local map = getMiniMapUi()
    local menu = g_ui.createWidget('PopupMenu')
    menu:setGameMenu(true)
    if mapPos then
        menu:addOption(tr('Create mark'), function() map:createFlagWindow(mapPos) end)
        menu:addSeparator()
    end
    for _, option in ipairs(OPTIONS) do
        if option.quick then
            menu:addCheckBox(tr(option.name), getSetting(option.id), function(_, checked)
                setSetting(option.id, checked)
            end)
        end
    end
    menu:addSeparator()
    menu:addOption(tr('Center on my character'), resetMap)
    menu:addOption(tr('All minimap options...'), openSettings)
    menu:display(pos)
end

function initSettings()
    panel = g_ui.loadUI('settings', modules.client_options.getPanel())
    local list = panel:getChildById('list')
    local boxes = {}
    for _, option in ipairs(OPTIONS) do
        local row
        if type(option.default) == 'boolean' then
            row = g_ui.createWidget('MinimapOptionCheck', list)
            local box = row:getChildById('box')
            box:setId(option.id)
            box:setText(tr(option.name))
            box:setChecked(option.default)
            box.onCheckChange = function(_, checked) setSetting(option.id, checked) end
            if option.kind then
                box:setMarginLeft(44)
                row:getChildById('icon'):setVisible(true)
                setMarkIcon(row:getChildById('icon'), option.kind)
            end
        else
            row = g_ui.createWidget('MinimapOptionScroll', list)
            row:setId(option.id)
            row:getChildById('name'):setText(tr(option.name))
            local bar = row:getChildById('bar')
            bar:setMinimum(option.min)
            bar:setMaximum(option.max)
            bar:setValue(option.default)
            bar.onValueChange = function(_, value) setSetting(option.id, value) end
        end
    end
    local reset = g_ui.createWidget('MinimapOptionReset', list)
    reset:getChildById('button').onClick = resetSettings
    modules.client_options.addButton('Interface', 'Minimap', panel)
end

function stopSettings()
    modules.client_options.removeButton('Interface', 'Minimap')
    if panel then panel:destroy() panel = nil end
end
