-- Layout livre do Apteris (visao estendida / tela cheia).
-- O chat e a barra de hotkeys deixam de ser faixas presas no rodape e viram
-- janelas soltas, translucidas e arrastaveis. Posicao e tamanho ficam salvos
-- em settings.otml (no 'ApterisLayout') e sao presos dentro da tela.
-- Sem colunas laterais: toda mini-janela fica solta sobre o mapa. Padrao:
-- minimapa em cima a esquerda, inventario em cima a direita, bolsas ao lado
-- dele e as demais empilhadas abaixo, na direita. Vida e mana ficam compactas
-- junto da barra de hotkeys/XP, no lugar da barra larga do topo.

local SETTINGS = 'ApterisLayout'
local CHAT_DEFAULT = { width = 560, height = 190 }
local BAR_DEFAULT = { width = 520 }
local CHAT_ALPHA = '#ffffffa0'

local applied = false
local grip = nil
local xpBar = nil
local hpBar = nil
local mpBar = nil
local statusPanel = nil
local menuGrip = nil
local topMenu = nil -- definida mais abaixo
local floatEvent = nil
local resetButton = nil
local saveEvent = nil
local origApply = nil
local savedPosition = nil -- definida mais abaixo
local noSaveUntil = 0

local function gi() return modules.game_interface end

-- o layout e por personagem: personagem novo nasce no padrao espalhado
local function charKey()
  local name = g_game.getCharacterName()
  return (name and #name > 0) and name or '_'
end

local function load()
  local all = g_settings.getNode(SETTINGS) or {}
  return all[charKey()] or {}
end

local function store(data)
  local all = g_settings.getNode(SETTINGS) or {}
  if all.chat or all.bar or all.spread then all = {} end -- formato antigo (global)
  all[charKey()] = data
  g_settings.setNode(SETTINGS, all)
end

local function clamp(widget)
  local parent = widget:getParent()
  if not parent then return end
  local pr = parent:getRect()
  local r = widget:getRect()
  local w = math.min(r.width, pr.width)
  local h = math.min(r.height, pr.height)
  local x = math.max(pr.x, math.min(r.x, pr.x + pr.width - w))
  local y = math.max(pr.y, math.min(r.y, pr.y + pr.height - h))
  if x ~= r.x or y ~= r.y then
    widget:setPosition({ x = x, y = y })
  end
end

local function save()
  if not applied then return end
  local root = gi().getRootPanel()
  local chat = gi().getBottomPanel()
  local bar = gi().getBottomActionPanel()
  local rr = root:getRect()
  local data = load()
  data.spread = true
  data.chat = { x = chat:getX() - rr.x, y = chat:getY() - rr.y, width = chat:getWidth(), height = chat:getHeight() }
  data.bar = { x = bar:getX() - rr.x, y = bar:getY() - rr.y, width = bar:getWidth() }
  if statusPanel then data.status = { x = statusPanel:getX() - rr.x, y = statusPanel:getY() - rr.y } end
  local menu = menuGrip and topMenu()
  if menu then data.menu = { x = menu:getX(), y = menu:getY() } end
  store(data)
end

local function saveLater()
  -- mudanca de tamanho causada pelo proprio cliente (janela menor) nao e escolha do jogador
  if g_clock.millis() < noSaveUntil then return end
  removeEvent(saveEvent)
  saveEvent = scheduleEvent(save, 400)
end

-- Prende tudo dentro da tela partindo da posicao que o jogador escolheu (a salva),
-- e nao da posicao atual: se a janela do cliente encolhe e depois volta a crescer,
-- cada janela volta para onde estava em vez de ficar amontoada no canto.
local function clampAll()
  if not applied then return end
  noSaveUntil = g_clock.millis() + 1000
  removeEvent(saveEvent)
  local root = gi().getRootPanel()
  local rr = root:getRect()
  local saved = load()
  local chat, bar = gi().getBottomPanel(), gi().getBottomActionPanel()
  if saved.chat and saved.chat.x then chat:setPosition({ x = rr.x + saved.chat.x, y = rr.y + saved.chat.y }) end
  if saved.bar and saved.bar.x then bar:setPosition({ x = rr.x + saved.bar.x, y = rr.y + saved.bar.y }) end
  clamp(chat)
  clamp(bar)
  local menu = menuGrip and topMenu()
  if menu then
    if saved.menu and saved.menu.x then menu:setPosition({ x = saved.menu.x, y = saved.menu.y }) end
    clamp(menu)
  end
  if statusPanel then
    if saved.status and saved.status.x then statusPanel:setPosition({ x = rr.x + saved.status.x, y = rr.y + saved.status.y }) end
    clamp(statusPanel)
  end
  for _, child in ipairs(root:getChildren()) do
    if child:getClassName() == 'UIMiniWindow' then
      local pos = savedPosition and savedPosition(child)
      if pos then child:setPosition(pos) end
      clamp(child)
    end
  end
end

-- o tamanho novo do painel raiz so existe depois do proximo layout
local clampEvent = nil
local function clampLater()
  removeEvent(clampEvent)
  clampEvent = scheduleEvent(clampAll, 120)
end

local function makeGrip(bar)
  if grip then grip:destroy() end
  grip = g_ui.createWidget('UIWidget', bar:getParent())
  grip:setId('apterisBarGrip')
  grip:setWidth(10)
  grip:addAnchor(AnchorTop, bar:getId(), AnchorTop)
  grip:addAnchor(AnchorBottom, bar:getId(), AnchorBottom)
  grip:addAnchor(AnchorRight, bar:getId(), AnchorLeft)
  grip:setMarginRight(1)
  grip:setImageSource('/images/ui/actionbar/background-dark')
  grip:setBorderWidth(1)
  grip:setBorderColor('#45372599')
  grip:setTooltip(tr('Drag to move'))
  grip:setDraggable(true)
  grip.onDragEnter = function(self, mousePos)
    self.ref = { x = mousePos.x - bar:getX(), y = mousePos.y - bar:getY() }
    return true
  end
  grip.onDragMove = function(self, mousePos)
    bar:setPosition({ x = mousePos.x - self.ref.x, y = mousePos.y - self.ref.y })
    clamp(bar)
    return true
  end
  grip.onDragLeave = function()
    save()
    return true
  end
end

local function updateXp(player, level, percent)
  if not xpBar then return end
  player = player or g_game.getLocalPlayer()
  if not player then return end
  level = level or player:getLevel()
  percent = percent or player:getLevelPercent()
  xpBar:setPercent(percent)
  xpBar:setText(tr('Level') .. ' ' .. level .. '  -  ' .. percent .. '%')
end

local function updateHealth(player)
  player = player or g_game.getLocalPlayer()
  if not (player and hpBar and mpBar) then return end
  local hp, maxHp = player:getHealth(), math.max(1, player:getMaxHealth())
  local mp, maxMp = player:getMana(), math.max(1, player:getMaxMana())
  hpBar:setPercent(math.floor(hp * 100 / maxHp))
  hpBar:setText(hp .. ' / ' .. maxHp)
  mpBar:setPercent(math.floor(mp * 100 / maxMp))
  mpBar:setText(mp .. ' / ' .. maxMp)
end

local lastPing = nil
local function updateNet(ping)
  if ping then lastPing = ping end
  if not (statusPanel and statusPanel.net) then return end
  local text = 'Ping ' .. ((lastPing and lastPing >= 0) and (lastPing .. ' ms') or '??')
  text = text .. '  |  ' .. g_app.getFps() .. ' fps'
  statusPanel.net:setText(text)
  local color = '#a89878'
  if lastPing and lastPing >= 500 then color = '#e05040' elseif lastPing and lastPing >= 250 then color = '#e0c040' end
  statusPanel.net:setColor(color)
end

local function updateStates(player, states)
  if not (statusPanel and statusPanel.icons) then return end
  player = player or g_game.getLocalPlayer()
  if not player then return end
  states = states or player:getStates() or 0
  local icons = statusPanel.icons
  icons:destroyChildren()
  for _, cond in ipairs(ConditionIcons or {}) do
    if cond.state and player:hasState(cond.state, states) then
      local icon = g_ui.createWidget('UIWidget', icons)
      icon:setSize({ width = 11, height = 11 })
      if cond.path then
        -- os icones ficam no modulo game_healthcircle (caminho relativo a ele)
        icon:setImageSource(cond.path:sub(1, 1) == '/' and cond.path or '/game_healthcircle/' .. cond.path)
      else
        icon:setImageSource('/images/game/states/player-state-flags')
        icon:setImageClip(((cond.clip or 1) - 1) * 9 .. ' 0 9 9')
      end
      icon:setTooltip(cond.tooltipBar or cond.name)
    end
  end
end

-- Vida, mana, XP e condicoes num conteiner so, solto e arrastavel.
-- A barra de hotkeys fica independente dele.
local STATUS_WIDTH = 360
local function makeStatus(rr, saved)
  if statusPanel then statusPanel:destroy() end
  local root = gi().getRootPanel()
  local p = g_ui.createWidget('UIWidget', root)
  statusPanel = p
  p:setId('apterisStatusPanel')
  p:setSize({ width = STATUS_WIDTH, height = 6 + 14 + 2 + 14 + 2 + 12 + 2 + 11 + 6 })
  p:setBackgroundColor('#15100cb0')
  p:setBorderWidth(1)
  p:setBorderColor('#5a4630')
  p:setDraggable(true)
  p:setTooltip(tr('Drag to move'))
  local function bar(id, color, height, top)
    local w = g_ui.createWidget('ProgressBar', p)
    w:setId(id)
    w:setOn(true)
    w:setHeight(height)
    w:setPhantom(true)
    w:setBackgroundColor(color)
    w:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    w:addAnchor(AnchorRight, 'parent', AnchorRight)
    w:addAnchor(AnchorTop, 'parent', AnchorTop)
    w:setMarginLeft(6)
    w:setMarginRight(6)
    w:setMarginTop(top)
    return w
  end
  hpBar = bar('apterisHealthBar', '#b0302a', 14, 6)
  mpBar = bar('apterisManaBar', '#2f56b0', 14, 22)
  xpBar = bar('apterisXpBar', '#b8862f', 12, 38)
  local icons = g_ui.createWidget('UIWidget', p)
  icons:setId('apterisStatusIcons')
  icons:setPhantom(true)
  icons:setHeight(11)
  icons:addAnchor(AnchorLeft, 'parent', AnchorLeft)
  icons:addAnchor(AnchorRight, 'parent', AnchorRight)
  icons:addAnchor(AnchorTop, 'parent', AnchorTop)
  icons:setMarginLeft(6)
  icons:setMarginTop(52)
  local layout = UIHorizontalLayout.create(icons)
  layout:setSpacing(2)
  icons:setLayout(layout)
  p.icons = icons
  -- ping e fps, discretos, na mesma linha dos icones (a direita)
  local net = g_ui.createWidget('UILabel', p)
  net:setId('apterisPingLabel')
  net:setPhantom(true)
  net:setFont('verdana-11px-rounded')
  net:setColor('#a89878')
  net:setTextAlign(AlignRight)
  net:setHeight(11)
  net:setWidth(140)
  net:addAnchor(AnchorRight, 'parent', AnchorRight)
  net:addAnchor(AnchorTop, 'parent', AnchorTop)
  net:setMarginRight(6)
  net:setMarginTop(51)
  p.net = net

  p.onDragEnter = function(self, mousePos)
    self.ref = { x = mousePos.x - self:getX(), y = mousePos.y - self:getY() }
    return true
  end
  p.onDragMove = function(self, mousePos)
    self:setPosition({ x = mousePos.x - self.ref.x, y = mousePos.y - self.ref.y })
    clamp(self)
    return true
  end
  p.onDragLeave = function()
    save()
    return true
  end

  local st = saved.status
  if st and st.x then
    p:setPosition({ x = rr.x + st.x, y = rr.y + st.y })
  elseif saved.bar and saved.bar.x then
    -- layout salvo antes do conteiner existir: fica logo abaixo das hotkeys
    local bar = gi().getBottomActionPanel()
    p:setPosition({ x = bar:getX() + math.floor((bar:getWidth() - STATUS_WIDTH) / 2), y = bar:getY() + bar:getHeight() + 6 })
  else
    p:setPosition({ x = rr.x + math.floor((rr.width - STATUS_WIDTH) / 2), y = rr.y + 8 })
  end
  clamp(p)
  updateHealth()
  updateXp()
  updateStates()
  updateNet()
end

-- ---------------------------------------------------------------------------
-- menus: a faixa fina do topo vira um conteiner solto e arrastavel com os icones
topMenu = function()
  return modules.client_topmenu and modules.client_topmenu.getTopMenu()
end

local function fitMenu()
  local menu = topMenu()
  if not (menu and menuGrip) then return end
  local width = menuGrip:getWidth() + 8
  for _, id in ipairs({ 'topLeftTogglesPanel', 'topLeftButtonsPanel' }) do
    local panel = menu:getChildById(id)
    if panel and panel:isVisible() then width = width + panel:getWidth() + 2 end
  end
  menu:setWidth(width)
  clamp(menu)
end

local function makeMenu(saved)
  local menu = topMenu()
  if not menu then return end
  -- o mapa sobe e ocupa a faixa que era do menu
  local root = gi().getRootPanel()
  root:addAnchor(AnchorTop, 'parent', AnchorTop)
  menu:breakAnchors()
  menu:show()
  menu:setImageColor('#ffffffb8')
  menu:setBorderWidth(1)
  menu:setBorderColor('#5a4630')
  menu:raise()
  -- ping/fps do topo ficariam por cima dos icones (o ping no mapa continua nas opcoes)
  for _, id in ipairs({ 'pingLabel', 'fpsLabel' }) do
    local label = menu:getChildById(id)
    if label then
      label.apterisWasVisible = label:isVisible()
      label:hide()
    end
  end
  if menuGrip then menuGrip:destroy() end
  menuGrip = g_ui.createWidget('UIWidget', menu)
  menuGrip:setId('apterisMenuGrip')
  menuGrip:setWidth(10)
  menuGrip:addAnchor(AnchorTop, 'parent', AnchorTop)
  menuGrip:addAnchor(AnchorBottom, 'parent', AnchorBottom)
  menuGrip:addAnchor(AnchorLeft, 'parent', AnchorLeft)
  menuGrip:setMargin(3)
  menuGrip:setImageSource('/images/ui/actionbar/background-dark')
  menuGrip:setBorderWidth(1)
  menuGrip:setBorderColor('#45372599')
  menuGrip:setTooltip(tr('Drag to move'))
  menuGrip:setDraggable(true)
  menuGrip.onDragEnter = function(self, mousePos)
    self.ref = { x = mousePos.x - menu:getX(), y = mousePos.y - menu:getY() }
    return true
  end
  menuGrip.onDragMove = function(self, mousePos)
    menu:setPosition({ x = mousePos.x - self.ref.x, y = mousePos.y - self.ref.y })
    clamp(menu)
    return true
  end
  menuGrip.onDragLeave = function()
    save()
    return true
  end
  fitMenu()
  local m = saved.menu
  local wr = rootWidget:getRect()
  if m and m.x then
    menu:setPosition({ x = m.x, y = m.y })
  else
    menu:setPosition({ x = wr.width - menu:getWidth() - 8, y = wr.height - menu:getHeight() - 8 })
  end
  clamp(menu)
  scheduleEvent(fitMenu, 200)
end

local function undoMenu()
  local menu = topMenu()
  if menuGrip then menuGrip:destroy() menuGrip = nil end
  if not menu then return end
  menu:setImageColor('white')
  menu:setBorderWidth(0)
  for _, id in ipairs({ 'pingLabel', 'fpsLabel' }) do
    local label = menu:getChildById(id)
    if label and label.apterisWasVisible then label:show() end
  end
  -- as ancoras voltam pelo client_topmenu.extendedView(false), chamado ao sair da visao estendida
end

-- ---------------------------------------------------------------------------
-- minimapa avancado: janela redimensionavel pelo canto e modo HD (satelite)
local MINIMAP_MIN = { width = 176, height = 116 }
local MINIMAP_DEFAULT = { width = 300, height = 220 }
local minimapGrip, hdButton, centerButton = nil, nil, nil
local hdFloors = {}
local SEA_FLOOR = 7

local function minimapParts()
  local win = gi().getRootPanel():recursiveGetChildById('mainmappanel')
  local border = win and win:getChildById('minimapBorder')
  local map = border and border:getChildById('minimap')
  return win, border, map
end

local function hdLoadFloors(z)
  local dir = string.format('/data/things/%d', g_game.getClientVersion())
  local top = (z <= SEA_FLOOR) and SEA_FLOOR or z
  for f = z, top do
    if not hdFloors[f] then
      pcall(function() g_satelliteMap.loadFloors(dir, f, f) end)
      hdFloors[f] = true
    end
  end
end

-- HD: o mapa "de satelite" do proprio cliente (o mesmo da Cyclopedia) na superficie;
-- no subsolo usa o minimapa estatico, mais nitido que o explorado.
local function applyHd()
  local _, _, map = minimapParts()
  if not map then return end
  local on = load().minimapHd and true or false
  if hdButton then hdButton:setOn(on) end
  local player = g_game.getLocalPlayer()
  local z = player and player:getPosition() and player:getPosition().z or SEA_FLOOR
  if on then
    hdLoadFloors(z)
    map:setUseStaticMinimap(true)
    local surface = z <= SEA_FLOOR and g_satelliteMap and g_satelliteMap.hasChunksForView(z)
    map:setSatelliteMode(surface and true or false)
  else
    map:setSatelliteMode(false)
    map:setUseStaticMinimap(false)
  end
end

local function onPlayerMove(player, newPos, oldPos)
  if newPos and oldPos and newPos.z ~= oldPos.z and load().minimapHd then applyHd() end
end

local function sizeMinimap(width, height)
  local win = minimapParts()
  if not win then return end
  win:setWidth(math.max(MINIMAP_MIN.width, width))
  win:setHeight(math.max(MINIMAP_MIN.height, height))
end

local function makeMinimap(saved)
  local win, border, map = minimapParts()
  if not (win and border and map) then return end
  border.apterisAnchors = true
  border:breakAnchors()
  border:addAnchor(AnchorTop, 'parent', AnchorTop)
  border:addAnchor(AnchorLeft, 'parent', AnchorLeft)
  border:addAnchor(AnchorBottom, 'parent', AnchorBottom)
  border:addAnchor(AnchorRight, 'layersPanel', AnchorLeft)
  border:setMarginTop(5)
  border:setMarginLeft(8)
  border:setMarginBottom(6)
  border:setMarginRight(28)
  local size = saved.minimapSize or MINIMAP_DEFAULT
  sizeMinimap(size.width, size.height)

  if minimapGrip then minimapGrip:destroy() end
  minimapGrip = g_ui.createWidget('UIWidget', win)
  minimapGrip:setId('apterisMinimapResize')
  minimapGrip:setSize({ width = 12, height = 12 })
  minimapGrip:addAnchor(AnchorRight, 'parent', AnchorRight)
  minimapGrip:addAnchor(AnchorBottom, 'parent', AnchorBottom)
  minimapGrip:setImageSource('/images/ui/actionbar/background-dark')
  minimapGrip:setBorderWidth(1)
  minimapGrip:setBorderColor('#8a6a3f')
  minimapGrip:setTooltip(tr('Drag to resize'))
  minimapGrip:setDraggable(true)
  minimapGrip.onDragEnter = function(self, mousePos)
    self.ref = { x = mousePos.x, y = mousePos.y, w = win:getWidth(), h = win:getHeight() }
    return true
  end
  minimapGrip.onDragMove = function(self, mousePos)
    local rr = gi().getRootPanel():getRect()
    local w = math.min(self.ref.w + mousePos.x - self.ref.x, rr.x + rr.width - win:getX())
    local h = math.min(self.ref.h + mousePos.y - self.ref.y, rr.y + rr.height - win:getY())
    sizeMinimap(w, h)
    return true
  end
  minimapGrip.onDragLeave = function()
    local data = load()
    data.minimapSize = { width = win:getWidth(), height = win:getHeight() }
    store(data)
    return true
  end

  if hdButton then hdButton:destroy() end
  hdButton = g_ui.createWidget('Button', win)
  hdButton:setId('apterisMinimapHd')
  hdButton:setText('HD')
  hdButton:setSize({ width = 26, height = 16 })
  hdButton:addAnchor(AnchorTop, 'minimapBorder', AnchorTop)
  hdButton:addAnchor(AnchorLeft, 'minimapBorder', AnchorLeft)
  hdButton:setMargin(3)
  hdButton:setTooltip(tr('HD view (satellite map on the surface)'))
  hdButton.onClick = function()
    local data = load()
    data.minimapHd = not data.minimapHd
    store(data)
    applyHd()
  end
  if centerButton then centerButton:destroy() end
  centerButton = g_ui.createWidget('Button', win)
  centerButton:setId('apterisMinimapCenter')
  centerButton:setText(tr('Center'))
  centerButton:setSize({ width = 48, height = 16 })
  centerButton:addAnchor(AnchorTop, 'minimapBorder', AnchorTop)
  centerButton:addAnchor(AnchorLeft, 'apterisMinimapHd', AnchorRight)
  centerButton:setMarginTop(3)
  centerButton:setMarginLeft(2)
  centerButton.onClick = function() modules.game_minimap.resetMap() end
  applyHd()
end

local function undoMinimap()
  if minimapGrip then minimapGrip:destroy() minimapGrip = nil end
  if hdButton then hdButton:destroy() hdButton = nil end
  if centerButton then centerButton:destroy() centerButton = nil end
  local win, border, map = minimapParts()
  if map then
    map:setSatelliteMode(false)
    map:setUseStaticMinimap(false)
  end
  if border and border.apterisAnchors then
    border.apterisAnchors = nil
    border:breakAnchors()
    border:addAnchor(AnchorTop, 'parent', AnchorTop)
    border:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    border:setSize({ width = 115, height = 111 })
    border:setMarginTop(5)
    border:setMarginLeft(8)
  end
  if win then win:setHeight(116) end
end

-- ---------------------------------------------------------------------------
-- mini-janelas soltas
local function sidePanels()
  local root = gi().getRootPanel()
  local list = {}
  for _, id in ipairs({ 'gameMainRightPanel', 'gameRightPanel', 'gameRightExtraPanel', 'gameLeftPanel', 'gameLeftExtraPanel' }) do
    local p = root:getChildById(id)
    if p then table.insert(list, p) end
  end
  return list
end

local function freeMiniWindows()
  local list = {}
  local root = gi().getRootPanel()
  if not root then return list end
  for _, child in ipairs(root:getChildren()) do
    if child:getClassName() == 'UIMiniWindow' and child:isVisible() then
      table.insert(list, child)
    end
  end
  return list
end

local function overlaps(a, b)
  return a.x < b.x + b.width and b.x < a.x + a.width and a.y < b.y + b.height and b.y < a.y + a.height
end

-- primeiro lugar livre, de cima para baixo, em colunas a partir da direita
local function findSpot(w, ignore)
  local rr = gi().getRootPanel():getRect()
  local occupied = {}
  for _, o in ipairs(freeMiniWindows()) do
    if o ~= w and o ~= ignore then table.insert(occupied, o:getRect()) end
  end
  table.insert(occupied, gi().getBottomPanel():getRect())
  local width, height = w:getWidth(), math.min(w:getHeight(), rr.height - 16)
  local x = rr.x + rr.width - width - 8
  while x > rr.x + rr.width / 2 do
    local y = rr.y + 8
    while y + height <= rr.y + rr.height - 8 do
      local r = { x = x, y = y, width = width, height = height }
      local hit = nil
      for _, o in ipairs(occupied) do
        if overlaps(r, o) then hit = o break end
      end
      if not hit then return { x = x, y = y } end
      y = hit.y + hit.height + 4
    end
    x = x - width - 6
  end
  return { x = rr.x + rr.width - width - 8, y = rr.y + 8 }
end

-- posicao solta que o jogador ja tinha dado a esta janela (CharMiniWindows)
-- posicao escolhida para cada janela solta, guardada aqui (algumas janelas, como
-- minimapa e inventario, nao gravam a propria posicao no CharMiniWindows)
local function remember(w)
  local rr = gi().getRootPanel():getRect()
  local data = load()
  data.windows = data.windows or {}
  data.windows[w:getId()] = { x = w:getX() - rr.x, y = w:getY() - rr.y }
  store(data)
end

local function track(w)
  if w.apterisTracked then return end
  w.apterisTracked = true
  connect(w, { onDragLeave = function(self)
    if applied and self:getParent() == gi().getRootPanel() then remember(self) end
  end })
end

savedPosition = function(w)
  local mine = load().windows
  local p = mine and mine[w:getId()]
  if p then
    local rr = gi().getRootPanel():getRect()
    return { x = rr.x + p.x, y = rr.y + p.y }
  end
  local all = g_settings.getNode('CharMiniWindows')
  local mine = all and all[g_game.getCharacterName()]
  local cfg = mine and mine[w:getId()]
  if cfg and cfg.parentId == 'gameRootPanel' and cfg.position then
    return topoint(cfg.position)
  end
end

local function float(w, pos)
  local root = gi().getRootPanel()
  local parent = w:getParent()
  if parent ~= root then
    if parent then parent:removeChild(w) end
    root:addChild(w)
    if parent and parent.saveChildren then parent:saveChildren() end
  end
  w.free = true
  track(w)
  local saved = not pos and savedPosition(w)
  w:setPosition(pos or saved or findSpot(w))
  if not saved then remember(w) end
  clamp(w)
  w:saveParent(root)
end

-- tira das colunas (escondidas) toda janela que abrir ali: bolsas, battle etc.
local function floatNewWindows()
  if not applied then return end
  for _, panel in ipairs(sidePanels()) do
    for _, w in ipairs(panel:getChildren()) do
      if w:getClassName() == 'UIMiniWindow' and w:isVisible() then
        float(w)
      end
    end
  end
end

local function spread()
  local root = gi().getRootPanel()
  local rr = root:getRect()
  local minimap = root:recursiveGetChildById('mainmappanel')
  local inventory = root:recursiveGetChildById('maininventorypanel')
  if minimap then float(minimap, { x = rr.x + 8, y = rr.y + 8 }) end
  if inventory then float(inventory, { x = rr.x + rr.width - inventory:getWidth() - 8, y = rr.y + 8 }) end
  -- bolsas a esquerda do inventario, as demais empilhadas na direita
  local containers, others = {}, {}
  for _, panel in ipairs(sidePanels()) do
    for _, w in ipairs(panel:getChildren()) do
      if w:getClassName() == 'UIMiniWindow' and w:isVisible() then
        if w:getId():find('^container') then table.insert(containers, w) else table.insert(others, w) end
      end
    end
  end
  local x = inventory and inventory:getX() - 6 or rr.x + rr.width - 8
  for _, w in ipairs(containers) do
    x = x - w:getWidth()
    float(w, { x = x, y = rr.y + 8 })
    x = x - 6
  end
  for _, w in ipairs(others) do float(w) end
end

-- ---------------------------------------------------------------------------
-- mapa sem faixas vazias
-- O servidor so manda os tiles de uma area fixa em volta do jogador (17x13 visiveis,
-- Map::maxClientViewportX/Y = 8/6 no Canary). Esticado na tela larga, o mapa mostrava
-- 21 tiles de largura e as colunas das pontas ficavam sem nada (a cor de fundo, azul).
-- Aqui o zoom e escolhido para a area visivel caber no que o servidor manda,
-- mantendo os tiles quadrados, e o zoom-out fica limitado a esse valor.
local MAX_TILES_W, MAX_TILES_H = 17, 13

local function fitMap()
  if not applied then return end
  local map = gi().getMapPanel()
  if not map then return end
  local r = map:getPaddingRect()
  if r.width <= 0 or r.height <= 0 then return end
  local ratio = r.width / r.height
  local best, bestErr = nil, nil
  for z = 5, MAX_TILES_H do
    local h = (z % 2 == 0) and z + 1 or z
    local w = math.floor(z * ratio)
    if w % 2 == 0 then w = w + 1 end
    if w <= MAX_TILES_W and h <= MAX_TILES_H then
      local err = math.abs((r.width / w) / (r.height / h) - 1)
      -- prefere o maior zoom (mais mapa) entre os que deixam o tile quase quadrado
      if not best or (err <= 0.08 and (bestErr > 0.08 or z > best)) or (bestErr > 0.08 and err < bestErr) then
        best, bestErr = z, err
      end
    end
  end
  best = best or 9
  map:setMaxZoomOut(best)
  if map:getZoom() > best or map:getZoom() < best - 6 then
    map:setZoom(best)
  end
end

function apply()
  if applied or not g_game.isOnline() then return end
  local root = gi().getRootPanel()
  local chat = gi().getBottomPanel()
  local bar = gi().getBottomActionPanel()
  if not (root and chat and bar) then return end
  local rr = root:getRect()
  local saved = load()

  -- chat: janela solta no canto inferior esquerdo, sem a faixa de lado a lado
  local c = saved.chat or {}
  chat:breakAnchors()
  chat:setSize({ width = c.width or CHAT_DEFAULT.width, height = c.height or CHAT_DEFAULT.height })
  chat:setPosition({
    x = rr.x + (c.x or 8),
    y = rr.y + (c.y or (rr.height - chat:getHeight() - 8)),
  })
  chat:setImageColor(CHAT_ALPHA)
  chat:setDraggable(true)
  local dragButton = chat:recursiveGetChildById('extendedViewDraggable')
  if dragButton then dragButton:setChecked(false) end

  -- hotkeys: barra solta no topo, centralizada, com uma alca a esquerda para arrastar
  local b = saved.bar or {}
  bar:breakAnchors()
  bar:setWidth(b.width or BAR_DEFAULT.width)
  -- centro do mapa (as colunas laterais somem neste layout)
  local freeWidth = rr.width
  bar:setPosition({
    x = rr.x + (b.x or math.floor((freeWidth - bar:getWidth()) / 2)),
    y = rr.y + (b.y or 82),
  })
  makeGrip(bar)
  makeStatus(rr, saved)
  if not resetButton then
    resetButton = modules.client_topmenu.addTopRightRegularButton('apterisResetLayout',
      tr('Reset layout (chat, hotkeys and windows)'), '/images/topbuttons/buttons', resetLayout)
  end

  makeMenu(saved)
  makeMinimap(saved)

  -- a linha divisoria do rodape classico nao tem mais o que dividir
  local splitter = root:getChildById('bottomSplitter')
  if splitter then splitter:hide() end

  applied = true
  fitMap()

  -- vida e mana agora ficam junto das hotkeys: some a barra larga do topo e o quadro do inventario
  local StatsBar = gi().StatsBar
  if StatsBar then
    -- guarda a escolha do jogador para devolver no layout classico
    local current = g_settings.getString('statsbar_dimension')
    if current ~= '' and current ~= 'hide' then g_settings.set('apteris_statsbar_prev', current) end
    StatsBar.updateStatsBarOption('hide')
  end
  local health = root:recursiveGetChildById('mainhealthmanapanel')
  if health then health:hide() end

  if not saved.spread then
    spread()
    save()
  end
  floatNewWindows()
  for _, w in ipairs(freeMiniWindows()) do track(w) end
  for _, panel in ipairs(sidePanels()) do panel:hide() end
  floatEvent = cycleEvent(function()
    floatNewWindows()
    if g_clock.millis() % 1000 < 300 then updateNet() end
  end, 300)
  clampAll()
end

function undo()
  removeEvent(saveEvent)
  if not applied then return end
  applied = false
  if grip then grip:destroy() grip = nil end
  if statusPanel then statusPanel:destroy() statusPanel = nil end
  undoMenu()
  undoMinimap()
  xpBar, hpBar, mpBar = nil, nil, nil
  removeEvent(floatEvent)
  floatEvent = nil
  for _, panel in ipairs(sidePanels()) do panel:show() end
  local health = gi().getRootPanel():recursiveGetChildById('mainhealthmanapanel')
  if health then health:show() end
  if gi().StatsBar then
    local prev = g_settings.getString('apteris_statsbar_prev')
    gi().StatsBar.updateStatsBarOption(prev ~= '' and prev or 'compact')
  end
  if resetButton then resetButton:destroy() resetButton = nil end
  local bar = gi().getBottomActionPanel()
  bar:breakAnchors()
  bar:addAnchor(AnchorLeft, 'bottomSplitter', AnchorLeft)
  bar:addAnchor(AnchorRight, 'bottomSplitter', AnchorRight)
  bar:addAnchor(AnchorTop, 'gameBottomStatsBarPanel', AnchorBottom)
  local chat = gi().getBottomPanel()
  chat:setImageColor('white')
  local splitter = gi().getRootPanel():getChildById('bottomSplitter')
  if splitter then splitter:show() end
end

function resetLayout()
  store(nil)
  if not applied then return end
  -- tudo volta para a coluna e e espalhado de novo no padrao
  undo()
  local right = gi().getRightPanel()
  local root = gi().getRootPanel()
  for _, child in ipairs(root:getChildren()) do
    if child:getClassName() == 'UIMiniWindow' and child:isVisible() then
      root:removeChild(child)
      right:addChild(child)
    end
  end
  apply()
end

function init()
  origApply = gi().applyExtendedViewLayout
  gi().applyExtendedViewLayout = function(extendedView)
    if not extendedView then undo() end
    origApply(extendedView)
    if extendedView then
      -- depois do addEvent do console (que trava o arraste do chat)
      scheduleEvent(apply, 150)
    end
  end
  connect(g_game, { onGameEnd = undo, onPingBack = updateNet })
  connect(LocalPlayer, { onLevelChange = updateXp, onHealthChange = updateHealth, onManaChange = updateHealth, onStatesChange = updateStates, onPositionChange = onPlayerMove })
  connect(gi().getBottomPanel(), { onGeometryChange = saveLater })
  connect(g_window, { onResize = clampLater })
  connect(gi().getRootPanel(), { onGeometryChange = clampLater })
  connect(gi().getMapPanel(), { onGeometryChange = fitMap })
  if g_game.isOnline() and g_gameConfig.isExtendedViewUI() then
    apply()
  end
end

function terminate()
  undo()
  if origApply then gi().applyExtendedViewLayout = origApply end
  disconnect(g_game, { onGameEnd = undo, onPingBack = updateNet })
  disconnect(LocalPlayer, { onLevelChange = updateXp, onHealthChange = updateHealth, onManaChange = updateHealth, onStatesChange = updateStates, onPositionChange = onPlayerMove })
  disconnect(gi().getBottomPanel(), { onGeometryChange = saveLater })
  disconnect(g_window, { onResize = clampLater })
  disconnect(gi().getRootPanel(), { onGeometryChange = clampLater })
  disconnect(gi().getMapPanel(), { onGeometryChange = fitMap })
end
