local UI = nil
local virtualFloor = 7
-- Forward declaration — defined later in the file.
local refreshVirtualFloors

function showMap()
    modules.game_minimap.saveWorldMap()
    UI = g_ui.loadUI("map", contentContainer)
    UI:show()
    controllerCyclopedia:registerEvents(LocalPlayer, {
        onPositionChange = Cyclopedia.onUpdateCameraPosition
    }):execute()

    Cyclopedia.loadMap()

    controllerCyclopedia.ui.CharmsBase:setVisible(false)
    controllerCyclopedia.ui.GoldBase:setVisible(true)
    controllerCyclopedia.ui.BestiaryTrackerButton:setVisible(false)
    if g_game.getClientVersion() >= 1410 then
        controllerCyclopedia.ui.CharmsBase1410:setVisible(false)
    end
end

function Cyclopedia.loadMap()
    local minimapWidget = UI.MapBase.minimap

    -- Prime virtualFloor from current player position before any floor-dependent logic
    local player = g_game.getLocalPlayer()
    if player then
        local pos = player:getPosition()
        if pos then
            virtualFloor = pos.z
        end
    end

    modules.game_minimap.loadWorldMap()

    -- Preserve the zoom declared in the OTUI style — load() overwrites it with the
    -- HUD minimap's saved settings zoom, which we don't want for Cyclopedia.
    local initialZoom = minimapWidget:getZoom()
    minimapWidget:load()
    minimapWidget:setZoom(initialZoom)
    modules.game_minimap.attachMarks(minimapWidget)

    -- filtro das marcacoes do mapa (as mesmas do minimapa)
    local kinds = UI.InformationBase.InternalBase.DisplayBase.KindList
    kinds:destroyChildren()
    for kind, info in ipairs(modules.game_minimap.MARKS) do
        local box = g_ui.createWidget('MapKindBox', kinds)
        modules.game_minimap.setMarkIcon(box.icon, kind)
        box:setTooltip(tr(info.name))
        box:setChecked(modules.game_minimap.isMarkKindVisible(kind))
        box.onCheckChange = function(_, checked)
            modules.game_minimap.setSetting('icon_' .. info.id, checked)
        end
    end
    local showKinds = UI.InformationBase.InternalBase.DisplayBase.ShowKinds
    showKinds:setChecked(modules.game_minimap.getSetting('icons'))
    showKinds.onCheckChange = function(_, checked)
        modules.game_minimap.setSetting('icons', checked)
    end

    -- Sync flags from main minimap's live table (avoids stale g_settings on first open).
    local mainMinimap = modules.game_minimap and modules.game_minimap.getMiniMapUi and
                            modules.game_minimap.getMiniMapUi()
    if mainMinimap then
        for _, flag in pairs(mainMinimap.flags) do
            if not minimapWidget:getFlag(flag.pos) then
                minimapWidget:addFlag(flag.pos, flag.icon, flag.description)
            end
        end
    end

    -- Apply initial filter state: hide flags whose filter checkbox is unchecked.
    local markList = UI.InformationBase.InternalBase.DisplayBase.MarkList
    for _, flag in pairs(minimapWidget.flags) do
        local btn = markList:getChildById(tostring(flag.icon))
        flag:setVisible(btn ~= nil and btn:isChecked())
    end

    refreshVirtualFloors()
end

function Cyclopedia.toggleMapFlag(widget, checked)
    local flagType = tonumber(widget:getId())
    if not flagType then
        return
    end
    local minimapWidget = UI.MapBase.minimap
    for _, flag in pairs(minimapWidget.flags) do
        if flag.icon == flagType then
            flag:setVisible(checked)
        end
    end
end

function Cyclopedia.showAllFlags(checked)
    local list = UI.InformationBase.InternalBase.DisplayBase.MarkList
    for i = 0, list:getChildCount() - 1 do
        local btn = list:getChildByIndex(i)
        if btn then
            btn:setChecked(checked)
        end
    end
    local minimapWidget = UI.MapBase.minimap
    for _, flag in pairs(minimapWidget.flags) do
        flag:setVisible(checked)
    end
end

function Cyclopedia.moveMap(widget)
    local distance = 5
    local direction = widget:getId()
    if direction == "n" then
        UI.MapBase.minimap:move(0, distance)
    elseif direction == "ne" then
        UI.MapBase.minimap:move(-distance, distance)
    elseif direction == "e" then
        UI.MapBase.minimap:move(-distance, 0)
    elseif direction == "se" then
        UI.MapBase.minimap:move(-distance, -distance)
    elseif direction == "s" then
        UI.MapBase.minimap:move(0, -distance)
    elseif direction == "sw" then
        UI.MapBase.minimap:move(distance, -distance)
    elseif direction == "w" then
        UI.MapBase.minimap:move(distance, 0)
    elseif direction == "nw" then
        UI.MapBase.minimap:move(distance, distance)
    end
end

function Cyclopedia.floorScrollBar(oldValue, value)
    if value < oldValue then
        UI.MapBase.minimap:floorUp()
    elseif oldValue < value then
        UI.MapBase.minimap:floorDown()
    end

    if value < 0 then
        value = 0
    elseif value > 15 then
        value = 15
    end
end

function ConvertLayer(Value)
    if Value == 150 then
        return 7
    elseif Value == 300 then
        return 15
    elseif Value >= 1 and Value <= 300 then
        return math.floor((Value - 1) / 20)
    else
        return 0
    end
end

refreshVirtualFloors = function()
    local mark = UI.InformationBase.InternalBase.NavigationBase.layersMark
    mark:setMarginTop(((virtualFloor + 1) * 4) - 3)
    UI.InformationBase.InternalBase.NavigationBase.automapLayers:setImageClip((virtualFloor * 14) .. ' 0 14 67')

end

function Cyclopedia.onUpdateCameraPosition()
    local player = g_game.getLocalPlayer()
    if not player then
        return
    end

    local pos = player:getPosition()
    if not pos then
        return
    end

    local minimapWidget = UI.MapBase.minimap
    if not minimapWidget:isDragging() then
        if not fullmapView then
            minimapWidget:setCameraPosition(player:getPosition())
        end

        minimapWidget:setCrossPosition(player:getPosition(), true)
    end

    local prevFloor = virtualFloor
    virtualFloor = pos.z

    if virtualFloor ~= prevFloor then
        refreshVirtualFloors()
    end
end

function Cyclopedia.onClickRoseButton(dir)
    if dir == 'north' then
        UI.MapBase.minimap:move(0, 1)
    elseif dir == 'north-east' then
        UI.MapBase.minimap:move(-1, 1)
    elseif dir == 'east' then
        UI.MapBase.minimap:move(-1, 0)
    elseif dir == 'south-east' then
        UI.MapBase.minimap:move(-1, -1)
    elseif dir == 'south' then
        UI.MapBase.minimap:move(0, -1)
    elseif dir == 'south-west' then
        UI.MapBase.minimap:move(1, -1)
    elseif dir == 'west' then
        UI.MapBase.minimap:move(1, 0)
    elseif dir == 'north-west' then
        UI.MapBase.minimap:move(1, 1)
    end
end

function Cyclopedia.setZoom(zoom)
    if zoom then
        UI.MapBase.minimap:zoomIn()
    else
        UI.MapBase.minimap:zoomOut()
    end
end

function Cyclopedia.downLayer()
    if virtualFloor == 15 then
        return
    end

    UI.MapBase.minimap:floorDown(1)
    virtualFloor = virtualFloor + 1
    refreshVirtualFloors()
end

function Cyclopedia.upLayer()
    if virtualFloor == 0 then
        return
    end

    UI.MapBase.minimap:floorUp(1)
    virtualFloor = virtualFloor - 1
    refreshVirtualFloors()
end
