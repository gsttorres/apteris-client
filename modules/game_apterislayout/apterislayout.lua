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
local CHAT_ALPHA = '#ffffffa0'

local applied = false
local applyEvent = nil
local healthBox = nil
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

-- usado por hotbars.lua (outro script do mesmo modulo)
Layout = { gi = gi, load = load, store = store, clamp = clamp }

local function save()
  if not applied then return end
  local root = gi().getRootPanel()
  local chat = gi().getBottomPanel()
  local rr = root:getRect()
  local data = load()
  data.spread = true
  data.chat = { x = chat:getX() - rr.x, y = chat:getY() - rr.y, width = chat:getWidth(), height = chat:getHeight() }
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
-- o cabecalho deixou o menu 15 px mais alto: se ele passou a cobrir o quadro de status
-- (vida/mana), o quadro desce o necessario
function avoidMenuOverlap()
  local menu = menuGrip and topMenu()
  if not (menu and statusPanel) then return end
  local mr, sr = menu:getRect(), statusPanel:getRect()
  local overlapX = mr.x < sr.x + sr.width and sr.x < mr.x + mr.width
  if overlapX and mr.y <= sr.y and mr.y + mr.height > sr.y then
    statusPanel:setY(mr.y + mr.height + 2)
    clamp(statusPanel)
  end
end

local function clampAll()
  if not applied then return end
  noSaveUntil = g_clock.millis() + 1000
  removeEvent(saveEvent)
  local root = gi().getRootPanel()
  local rr = root:getRect()
  local saved = load()
  local chat = gi().getBottomPanel()
  if saved.chat and saved.chat.x then chat:setPosition({ x = rr.x + saved.chat.x, y = rr.y + saved.chat.y }) end
  clamp(chat)
  Hotbars.clampAll()
  local menu = menuGrip and topMenu()
  if menu then
    if saved.menu and saved.menu.x then menu:setPosition({ x = saved.menu.x, y = saved.menu.y }) end
    clamp(menu)
  end
  if statusPanel then
    if saved.status and saved.status.x then statusPanel:setPosition({ x = rr.x + saved.status.x, y = rr.y + saved.status.y }) end
    clamp(statusPanel)
    avoidMenuOverlap()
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

local function updateXp(player, level, percent)
  if not xpBar then return end
  player = player or g_game.getLocalPlayer()
  if not player then return end
  level = level or player:getLevel()
  -- o valor que vem no evento e cru (200 = 2%); getLevelPercent() ja converte
  percent = player:getLevelPercent()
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
  p:setSize({ width = STATUS_WIDTH, height = 80 })
  p:setImageSource('/images/ui/apteris_hud')
  p:setImageBorder(5)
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
    -- o estilo empurra o texto 2 px para baixo (text-offset 0 2). Um setTextOffset solto e
    -- desfeito quando o estilo e reaplicado (troca de estado), por isso vai no proprio estilo.
    -- -1: o espaco de descendente da fonte fica embaixo, assim os numeros ficam no meio da barra
    w:mergeStyle({ ['text-offset'] = '0 -1' })
    w:setTextOffset({ x = 0, y = -1 })
    w:setTextAlign(AlignCenter)
    return w
  end
  hpBar = bar('apterisHealthBar', '#b0302a', 16, 5)
  mpBar = bar('apterisManaBar', '#2f56b0', 16, 23)
  xpBar = bar('apterisXpBar', '#b8862f', 15, 41)
  local icons = g_ui.createWidget('UIWidget', p)
  icons:setId('apterisStatusIcons')
  icons:setPhantom(true)
  icons:setHeight(13)
  icons:addAnchor(AnchorLeft, 'parent', AnchorLeft)
  icons:addAnchor(AnchorRight, 'parent', AnchorRight)
  icons:addAnchor(AnchorTop, 'parent', AnchorTop)
  icons:setMarginLeft(6)
  icons:setMarginRight(150)
  icons:setMarginTop(61)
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
  net:setTextAlign(AlignRightCenter)
  net:setHeight(16)
  net:setWidth(150)
  net:addAnchor(AnchorRight, 'parent', AnchorRight)
  net:addAnchor(AnchorTop, 'parent', AnchorTop)
  net:setMarginRight(6)
  net:setMarginTop(59)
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
  elseif saved.bar and saved.bar.x and Hotbars.frameRect(1) then
    -- layout salvo antes do conteiner existir: fica logo abaixo das hotkeys
    local bar = Hotbars.frameRect(1)
    p:setPosition({ x = bar.x + math.floor((bar.width - STATUS_WIDTH) / 2), y = bar.y + bar.height + 6 })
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
  local width = MenuBar.width()
  if width == menu:getWidth() then return end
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
  menu:setImageSource('/images/ui/apteris_hud')
  menu:setImageBorder(5)
  menu:raise()
  -- ping/fps do topo ficariam por cima dos icones (o ping no mapa continua nas opcoes)
  for _, id in ipairs({ 'pingLabel', 'fpsLabel' }) do
    local label = menu:getChildById(id)
    if label then
      label.apterisWasVisible = label:isVisible()
      label:hide()
    end
  end
  -- cabecalho igual ao das mini-janelas: arrasta por ele; o cadeado trava a posicao
  if menuGrip then menuGrip:destroy() end
  if not menu.apterisHeight then menu.apterisHeight = menu:getHeight() end
  menu:setHeight(MenuBar.HEIGHT + 15)
  menu:setPaddingTop(15)
  menuGrip = g_ui.createWidget('ApterisHeader', menu)
  menuGrip:setId('apterisMenuGrip')
  menuGrip:addAnchor(AnchorTop, 'parent', AnchorTop)
  menuGrip:addAnchor(AnchorLeft, 'parent', AnchorLeft)
  menuGrip:addAnchor(AnchorRight, 'parent', AnchorRight)
  menuGrip:setMarginTop(-15)
  menuGrip:setTooltip(tr('Drag to move'))
  menuGrip:getChildById('menuButton'):hide()
  local lockButton = menuGrip:getChildById('lockButton')
  lockButton:addAnchor(AnchorRight, 'parent', AnchorRight)
  lockButton:setMarginRight(2)
  lockButton:setOn(saved.menuLocked and true or false)
  lockButton:setTooltip(tr('Lock / unlock'))
  lockButton.onClick = function(self)
    local data = load()
    data.menuLocked = not data.menuLocked
    store(data)
    self:setOn(data.menuLocked)
  end
  menuGrip.onDragEnter = function(self, mousePos)
    if load().menuLocked then return false end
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
  MenuBar.enable(menu)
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
  avoidMenuOverlap()
end

local function undoMenu()
  local menu = topMenu()
  if menuGrip then menuGrip:destroy() menuGrip = nil end
  if not menu then return end
  MenuBar.disable()
  menu:setPaddingTop(0)
  if menu.apterisHeight then menu:setHeight(menu.apterisHeight) menu.apterisHeight = nil end
  menu:setImageSource('/images/ui/top_bar_login')
  menu:setImageBorder(5)
  for _, id in ipairs({ 'pingLabel', 'fpsLabel' }) do
    local label = menu:getChildById(id)
    if label and label.apterisWasVisible then label:show() end
  end
  -- as ancoras voltam pelo client_topmenu.extendedView(false), chamado ao sair da visao estendida
end

-- ---------------------------------------------------------------------------
-- minimapa: janela redimensionavel pelo canto, botoes Center, Icons (marcacoes) e Setup
local MINIMAP_MIN = { width = 176, height = 180 }
local MINIMAP_DEFAULT = { width = 300, height = 220 }
local MINIMAP_GRIP_ROOM = 16
local minimapGrip, centerButton, marksButton, setupButton = nil, nil, nil, nil

local function minimapParts()
  local win = gi().getRootPanel():recursiveGetChildById('mainmappanel')
  local border = win and win:getChildById('minimapBorder')
  local map = border and border:getChildById('minimap')
  return win, border, map
end

local function sizeMinimap(width, height)
  local win = minimapParts()
  if not win then return end
  win:setWidth(math.max(MINIMAP_MIN.width, width))
  win:setHeight(math.max(MINIMAP_MIN.height, height))
end

-- o minimapa nasce numa coluna lateral (que impoe a largura dela) e so depois fica solto;
-- reaplica o tamanho salvo quando ele ja esta solto e ninguem esta arrastando a alca
local function keepMinimapSize()
  local win = minimapParts()
  if not (win and minimapGrip) or minimapGrip.ref then return end
  if win:getParent() ~= gi().getRootPanel() then return end
  local size = load().minimapSize
  if not size then return end
  local w, h = math.max(MINIMAP_MIN.width, size.width), math.max(MINIMAP_MIN.height, size.height)
  if win:getWidth() ~= w or win:getHeight() ~= h then
    sizeMinimap(size.width, size.height)
    clamp(win)
  end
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
  -- botoes de zoom/mapa e andares sobem 16 px: o canto inferior direito fica livre
  -- para a alca de redimensionar caber inteira dentro da moldura
  local layers = win:getChildById('layersPanel')
  local fullMap = win:getChildById('fullMap')
  if layers then layers:setMarginBottom(MINIMAP_GRIP_ROOM) end
  if fullMap and layers then
    fullMap:breakAnchors()
    fullMap:addAnchor(AnchorRight, 'layersPanel', AnchorLeft)
    fullMap:addAnchor(AnchorBottom, 'layersPanel', AnchorBottom)
    fullMap:setMarginRight(4)
  end
  local size = saved.minimapSize or MINIMAP_DEFAULT
  sizeMinimap(size.width, size.height)

  if minimapGrip then minimapGrip:destroy() end
  -- canto de redimensionar discreto (so acende ao passar o mouse), como a borda das mini-janelas
  minimapGrip = g_ui.createWidget('ApterisResizeEdge', win)
  minimapGrip:setId('apterisMinimapResize')
  minimapGrip:setSize({ width = 14, height = 14 })
  minimapGrip:addAnchor(AnchorRight, 'parent', AnchorRight)
  minimapGrip:addAnchor(AnchorBottom, 'parent', AnchorBottom)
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
  minimapGrip.onDragLeave = function(self)
    self.ref = nil
    local data = load()
    data.minimapSize = { width = win:getWidth(), height = win:getHeight() }
    store(data)
    return true
  end

  if centerButton then centerButton:destroy() end
  centerButton = g_ui.createWidget('Button', win)
  centerButton:setId('apterisMinimapCenter')
  centerButton:setText(tr('Center'))
  centerButton:setSize({ width = 43, height = 17 })
  centerButton:setFont('verdana-10px-rounded')
  -- na coluna vazia a direita do mapa, abaixo da rosa dos ventos
  centerButton:addAnchor(AnchorTop, 'rosePanel', AnchorBottom)
  centerButton:addAnchor(AnchorHorizontalCenter, 'rosePanel', AnchorHorizontalCenter)
  centerButton:setMarginTop(4)
  centerButton:setTooltip(tr('Center the map on your character'))
  centerButton.onClick = function() modules.game_minimap.resetMap() end

  local minimap = modules.game_minimap
  if marksButton then marksButton:destroy() end
  marksButton = g_ui.createWidget('Button', win)
  marksButton:setId('apterisMinimapMarks')
  marksButton:setText(tr('Icons'))
  marksButton:setSize({ width = 43, height = 17 })
  marksButton:setFont('verdana-10px-rounded')
  marksButton:addAnchor(AnchorTop, 'apterisMinimapCenter', AnchorBottom)
  marksButton:addAnchor(AnchorHorizontalCenter, 'rosePanel', AnchorHorizontalCenter)
  marksButton:setMarginTop(3)
  marksButton:setTooltip(tr('Show or hide the map icons'))
  marksButton:setOn(minimap.getSetting('icons'))
  marksButton.onClick = function() minimap.toggleMarks() end

  if setupButton then setupButton:destroy() end
  setupButton = g_ui.createWidget('Button', win)
  setupButton:setId('apterisMinimapSetup')
  setupButton:setText(tr('Setup'))
  setupButton:setSize({ width = 43, height = 17 })
  setupButton:setFont('verdana-10px-rounded')
  setupButton:addAnchor(AnchorTop, 'apterisMinimapMarks', AnchorBottom)
  setupButton:addAnchor(AnchorHorizontalCenter, 'rosePanel', AnchorHorizontalCenter)
  setupButton:setMarginTop(3)
  setupButton:setTooltip(tr('Minimap options'))
  setupButton.onClick = function(self)
    minimap.openMenu({ x = self:getX(), y = self:getY() + self:getHeight() })
  end
end

local function undoMinimap()
  if minimapGrip then minimapGrip:destroy() minimapGrip = nil end
  if marksButton then marksButton:destroy() marksButton = nil end
  if setupButton then setupButton:destroy() setupButton = nil end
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
  if win then
    local layers = win:getChildById('layersPanel')
    local fullMap = win:getChildById('fullMap')
    if layers then layers:setMarginBottom(0) end
    if fullMap then
      fullMap:breakAnchors()
      fullMap:addAnchor(AnchorRight, 'layersPanel', AnchorLeft)
      fullMap:addAnchor(AnchorBottom, 'minimapBorder', AnchorBottom)
      fullMap:setMarginRight(4)
    end
    win:setHeight(116)
  end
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
  -- ao abrir, a janela ainda pode estar com a altura do painel de onde veio
  local width, height = w:getWidth(), math.min(w:getHeight(), 260, rr.height - 16)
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
  -- tela cheia: em cascata perto do centro, em vez de por cima do inventario
  local shift = (#occupied * 24) % 240
  return { x = rr.x + math.floor((rr.width - width) / 2) + shift, y = rr.y + math.floor(rr.height / 4) + shift }
end

-- posicao solta que o jogador ja tinha dado a esta janela (CharMiniWindows)
-- posicao escolhida para cada janela solta, guardada aqui (algumas janelas, como
-- minimapa e inventario, nao gravam a propria posicao no CharMiniWindows)
-- bolsas usam a chave do tipo de item (containers.lua), estavel entre logins
local function windowKey(w)
  return w.apterisKey or w:getId()
end

local lastBag = nil -- ultima bolsa aberta ou arrastada: a proxima abre perto dela

local function remember(w)
  local rr = gi().getRootPanel():getRect()
  local data = load()
  data.windows = data.windows or {}
  data.windows[windowKey(w)] = { x = w:getX() - rr.x, y = w:getY() - rr.y }
  store(data)
  if w.apterisKey then lastBag = w end
end

-- primeiro lugar livre colado na ultima bolsa: esquerda, embaixo, direita, em cima;
-- depois segue na mesma linha para a esquerda e para baixo
local function findSpotNear(w, anchor)
  if not anchor or anchor:isDestroyed() or not anchor:isVisible() or anchor:getParent() ~= gi().getRootPanel() then
    return nil
  end
  local rr = gi().getRootPanel():getRect()
  local occupied = {}
  for _, o in ipairs(freeMiniWindows()) do
    if o ~= w then table.insert(occupied, o:getRect()) end
  end
  table.insert(occupied, gi().getBottomPanel():getRect())
  local a = anchor:getRect()
  local width, height = w:getWidth(), math.min(w:getHeight(), 260, rr.height - 16)
  local function free(x, y)
    if x < rr.x + 4 or y < rr.y + 4 or x + width > rr.x + rr.width - 4 or y + height > rr.y + rr.height - 4 then
      return false
    end
    local r = { x = x, y = y, width = width, height = height }
    for _, o in ipairs(occupied) do
      if overlaps(r, o) then return false end
    end
    return true
  end
  local candidates = {
    { a.x - width - 6, a.y }, { a.x, a.y + a.height + 4 }, { a.x + a.width + 6, a.y }, { a.x, a.y - height - 4 },
  }
  for step = 2, 6 do
    table.insert(candidates, { a.x - (width + 6) * step, a.y })
    table.insert(candidates, { a.x - (width + 6) * (step - 1), a.y + a.height + 4 })
  end
  for _, c in ipairs(candidates) do
    if free(c[1], c[2]) then return { x = c[1], y = c[2] } end
  end
end

local function track(w)
  if w.apterisTracked then return end
  w.apterisTracked = true
  connect(w, { onDragLeave = function(self)
    if applied and self:getParent() == gi().getRootPanel() then remember(self) end
  end, onOpen = function(self)
    -- reabrir pelo menu traz a janela inteira: um duplo clique no titulo durante o arraste
    -- minimiza, e a janela voltava so com a barra de titulo, parecendo quebrada
    if applied and self:isOn() and self:getChildById('contentsPanel') then
      self:maximize()
    end
  end })
end

savedPosition = function(w)
  local mine = load().windows
  local p = mine and mine[windowKey(w)]
  if p then
    local rr = gi().getRootPanel():getRect()
    return { x = rr.x + p.x, y = rr.y + p.y }
  end
  -- bolsas: o id 'containerN' do CharMiniWindows aponta para outra bolsa no proximo login
  if w.apterisKey then return nil end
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
  -- nas colunas a largura e a da coluna; solta, a janela volta a largura dela
  if w.floatWidth then w:setWidth(w.floatWidth) end
  track(w)
  local saved = not pos and savedPosition(w)
  local spot = pos or saved or (w.apterisKey and findSpotNear(w, lastBag)) or findSpot(w)
  w:setPosition(spot)
  clamp(w)
  if not saved then remember(w) end
  if w.apterisKey then lastBag = w end
  w:saveParent(root)
end

-- API para sistemas novos (README, "Padrao de janelas"): abre uma mini-janela no lugar
-- certo do layout atual. No layout livre ela ja nasce solta, sem esperar o ciclo abaixo.
function isFreeLayout()
  return applied
end

function addMiniWindow(w)
  if not w then return end
  if applied then
    w:open()
    float(w)
  else
    local panel = gi().findContentPanelAvailable(w, w:getMinimumHeight())
    if panel and w:getParent() ~= panel then
      if w:getParent() then w:getParent():removeChild(w) end
      panel:addChild(w)
    end
    w:open()
  end
end

-- tira das colunas (escondidas) toda janela que abrir ali: bolsas, battle etc.
-- paineis que nunca ficam soltos: os botoes de controle (Cyclopedia, Logout...) sao usados pela
-- barra de menus mesmo escondidos; soltos, ficavam por cima do inventario e roubavam os cliques
local NEVER_FLOAT = { mainoptionspanel = true, mainhealthmanapanel = true }

local function keepFixedDocked()
  local root = gi().getRootPanel()
  local mainRight = root:getChildById('gameMainRightPanel')
  if not mainRight then return end
  for _, w in ipairs(root:getChildren()) do
    if NEVER_FLOAT[w:getId()] then
      w.free = nil
      root:removeChild(w)
      mainRight:addChild(w)
      if w.saveParent then w:saveParent(mainRight) end
    end
  end
end

local function floatNewWindows()
  if not applied then return end
  keepFixedDocked()
  -- janela que o proprio cliente ja abriu direto na tela (UIMiniWindow:setup com a posicao velha
  -- do CharMiniWindows, ex.: bolsas): passa pelo float para usar a posicao salva e ser acompanhada
  local root = gi().getRootPanel()
  for _, w in ipairs(root:getChildren()) do
    if w:getClassName() == 'UIMiniWindow' and w:isExplicitlyVisible() and not w.free
        and not NEVER_FLOAT[w:getId()] then
      float(w)
    end
  end
  for _, panel in ipairs(sidePanels()) do
    for _, w in ipairs(panel:getChildren()) do
      if w:getClassName() == 'UIMiniWindow' and w:isExplicitlyVisible() and not NEVER_FLOAT[w:getId()] then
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
  if inventory then float(inventory, { x = rr.x + rr.width - (inventory.floatWidth or inventory:getWidth()) - 8, y = rr.y + 8 }) end
  -- bolsas a esquerda do inventario, as demais empilhadas na direita
  local containers, others = {}, {}
  for _, panel in ipairs(sidePanels()) do
    for _, w in ipairs(panel:getChildren()) do
      if w:getClassName() == 'UIMiniWindow' and w:isExplicitlyVisible() and not NEVER_FLOAT[w:getId()] then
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
-- O servidor so manda os tiles de uma area fixa em volta do jogador (21x15 visiveis no
-- Apteris: MAP_MAX_CLIENT_VIEW_PORT_X/Y = 10/7, casando com 'viewport: 10 7' em data/setup.otml). Esticado na tela larga, o mapa mostrava
-- 21 tiles de largura e as colunas das pontas ficavam sem nada (a cor de fundo, azul).
-- Aqui o zoom e escolhido para a area visivel caber no que o servidor manda,
-- mantendo os tiles quadrados, e o zoom-out fica limitado a esse valor.
local MAX_TILES_W, MAX_TILES_H = 21, 15

-- Niveis de zoom (o jogador escolhe: Ctrl+= / Ctrl+- ou o controle nas Opcoes).
-- Todos cobrem a tela inteira com tiles quadrados: o nivel diz quantas colunas
-- aparecem; as linhas saem da proporcao da tela e o que sobra em cima/embaixo
-- (ou nas laterais, em tela alta) fica cortado. Nunca ha faixas pretas.
ZOOM_LEVELS = {
  { cols = 11, name = 'Very close' },
  { cols = 13, name = 'Close' },
  { cols = 15, name = 'Normal' },
  { cols = 17, name = 'Far' },
  { cols = 21, name = 'Farthest' },
}
local ZOOM_DEFAULT = 3
local mapState = nil

-- opcao global do cliente (Opcoes > Interface > HUD), como as outras opcoes de visual
function getMapZoom()
  local opts = modules.client_options
  local level = opts and opts.getOption and tonumber(opts.getOption('apterisMapZoom')) or ZOOM_DEFAULT
  return math.max(1, math.min(#ZOOM_LEVELS, level or ZOOM_DEFAULT))
end

-- Graficos do mapa "HD (xBR)" (Opcoes > Graphics, valor 3): filtro de pixel art que
-- arredonda as escadinhas das bordas e mantem as texturas nitidas (xbr.frag). Vale para
-- o mapa e para o minimapa explorado (subsolo).
local XBR_MODE = 3
local XBR_NAME = 'Apteris xBR'
local xbrCreated, xbrOn = false, false

function applyMapGraphics(mode)
  local map = gi() and gi().getMapPanel()
  if not map then return end
  if mode == nil then
    local opts = modules.client_options
    mode = opts and opts.getOption and opts.getOption('antialiasingMode')
  end
  local minimap = modules.game_minimap and modules.game_minimap.getMiniMapUi and modules.game_minimap.getMiniMapUi()
  if mode ~= XBR_MODE then
    if xbrOn then
      map:setShader('Default', 0, 0)
      if minimap then minimap:setShader('') end
      xbrOn = false
    end
    return
  end
  -- so quando liga: trocar o modo recria a textura do mapa (setSmooth) e, chamado a cada
  -- volta do ciclo, fazia a tela piscar
  if xbrOn then return end
  map:setAntiAliasingMode(0)
  if not xbrCreated then
    g_shaders.createFragmentShader(XBR_NAME, '/game_apterislayout/xbr.frag', false)
    g_shaders.setupMapShader(XBR_NAME)
    xbrCreated = true
  end
  xbrOn = true
  -- o filtro e criado na proxima volta do dispatcher
  scheduleEvent(function()
    local m = gi().getMapPanel()
    if not (m and xbrOn) then return end
    m:setShader(XBR_NAME, 0, 0)
    local mm = modules.game_minimap and modules.game_minimap.getMiniMapUi and modules.game_minimap.getMiniMapUi()
    if mm then mm:setShader(XBR_NAME) end
  end, 100)
end

local function odd(n) n = math.ceil(n) if n % 2 == 0 then n = n + 1 end return n end

local function fitMap()
  if not applied then return end
  local map = gi().getMapPanel()
  if not map then return end
  -- tamanho do proprio painel (sem o recuo negativo que este calculo aplica)
  local W, H = map:getWidth(), map:getHeight()
  if W <= 2 or H <= 2 then return end
  local level = ZOOM_LEVELS[getMapZoom()]
  local cols = level.cols
  local rows = odd(cols * H / W)
  if rows > MAX_TILES_H then
    -- tela alta: limita as linhas ao alcance do servidor e corta nas laterais
    rows = MAX_TILES_H
    cols = math.min(MAX_TILES_W, math.max(cols, odd(rows * W / H)))
  end
  -- area do mapa com a proporcao exata cols x rows, cobrindo o painel inteiro;
  -- o excesso vira recuo negativo e fica fora da tela (cortado)
  local tile = math.max((W - 2) / cols, (H - 2) / rows)
  local padX = math.floor((W - 2 - cols * tile) / 2)
  local padY = math.floor((H - 2 - rows * tile) / 2)
  map:setPaddingLeft(padX)
  map:setPaddingRight(padX)
  map:setPaddingTop(padY)
  map:setPaddingBottom(padY)
  map:setKeepAspectRatio(true)
  map:setVisibleDimension({ width = cols, height = rows })
  map:setMaxZoomOut(rows)
  map:setZoom(rows)
  if modules.game_healthcircle and modules.game_healthcircle.whenMapResizeChange then
    scheduleEvent(function() pcall(modules.game_healthcircle.whenMapResizeChange) end, 50)
  end
end

local function unpadMap(map)
  map:setPaddingLeft(0)
  map:setPaddingRight(0)
  map:setPaddingTop(0)
  map:setPaddingBottom(0)
end

function setMapZoom(level)
  level = math.max(1, math.min(#ZOOM_LEVELS, tonumber(level) or ZOOM_DEFAULT))
  local opts = modules.client_options
  if opts and opts.setOption and opts.getOption('apterisMapZoom') ~= level then
    opts.setOption('apterisMapZoom', level) -- a acao da opcao chama onMapZoomOption
  else
    fitMap()
  end
end

-- chamada pela opcao 'apterisMapZoom' (client_options/data_options.lua)
function onMapZoomOption(level)
  fitMap()
end

local function zoomStep(delta)
  setMapZoom(getMapZoom() + delta)
end
local function zoomCloser() zoomStep(-1) end
local function zoomFarther() zoomStep(1) end

local function takeZoomKeys()
  local map = gi().getMapPanel()
  mapState = {
    keep = map:isKeepAspectRatioEnabled(), dim = map:getVisibleDimension(),
    zoom = map:getZoom(), maxOut = map:getMaxZoomOut(),
  }
  local root = gi().getRootPanel()
  g_keyboard.unbindKeyPress('Ctrl+=', nil, root)
  g_keyboard.unbindKeyPress('Ctrl+-', nil, root)
  g_keyboard.bindKeyPress('Ctrl+=', zoomCloser, root)
  g_keyboard.bindKeyPress('Ctrl+-', zoomFarther, root)
end

local function giveZoomKeys()
  local root, map = gi().getRootPanel(), gi().getMapPanel()
  g_keyboard.unbindKeyPress('Ctrl+=', zoomCloser, root)
  g_keyboard.unbindKeyPress('Ctrl+-', zoomFarther, root)
  g_keyboard.bindKeyPress('Ctrl+=', function() map:zoomIn() end, root)
  g_keyboard.bindKeyPress('Ctrl+-', function() map:zoomOut() end, root)
  unpadMap(map)
  if mapState then
    map:setKeepAspectRatio(mapState.keep)
    map:setMaxZoomOut(mapState.maxOut)
    map:setVisibleDimension(mapState.dim)
    map:setZoom(mapState.zoom)
    mapState = nil
  end
end

-- ---------------------------------------------------------------------------
-- opcoes do cliente ligadas ao layout (Opcoes > Interface > HUD)
function option(key, default)
  local opts = modules.client_options
  local value = opts and opts.getOption and opts.getOption(key)
  if value == nil then return default end
  return value
end

-- layout classico: a "barra de status customizavel" e a barra larga do topo
function classicStatsBar(visible)
  local StatsBar = gi() and gi().StatsBar
  if not StatsBar then return end
  if visible then
    local prev = g_settings.getString('apteris_statsbar_prev')
    pcall(StatsBar.updateStatsBarOption, prev ~= '' and prev or 'compact')
  else
    local current = g_settings.getString('statsbar_dimension')
    if current ~= '' and current ~= 'hide' then g_settings.set('apteris_statsbar_prev', current) end
    pcall(StatsBar.updateStatsBarOption, 'hide')
  end
end

function setStatusBarsVisible(visible)
  if applied then
    if statusPanel then statusPanel:setVisible(visible and true or false) end
  elseif g_game.isOnline() then
    classicStatsBar(visible)
  end
end

-- "Mostrar barras de status" e o quadro de vida/mana da coluna lateral, que nao existe no
-- layout livre (la quem mostra vida/mana e o conteiner de status): a opcao some das Opcoes.
function sidebarOptionRow(visible)
  local row = g_ui.getRootWidget():recursiveGetChildById('showSidebarStatusBars')
  if row and row:getParent() then row:getParent():setVisible(visible) end
end

function setSidebarStatusVisible(visible)
  if not g_game.isOnline() or applied then return end
  local health = gi().getRootPanel():recursiveGetChildById('mainhealthmanapanel')
  if health then health:setVisible(visible and true or false) end
end

-- A caixinha "Show health" do cliente original (botao de coracao) repete vida/mana, que o
-- conteiner de status ja mostra: no layout livre ela e o botao ficam sempre escondidos.
-- No classico nada muda (o undo devolve o botao).
function hideHealthBox()
  if not applied then return end
  if not healthBox or healthBox:isDestroyed() then
    healthBox = gi().getRootPanel():recursiveGetChildById('mainhealthmanapanel')
  end
  if healthBox and healthBox:isVisible() then healthBox:hide() end
  local button = g_ui.getRootWidget():recursiveGetChildById('healthMana')
  if button and button:isVisible() then
    button:setOn(false)
    button:hide()
  end
end

function actionPanels()
  local list = {}
  for _, panel in ipairs({ gi().getBottomActionPanel(), gi().getLeftActionPanel(), gi().getRightActionPanel() }) do
    if panel then table.insert(list, panel) end
  end
  return list
end

function apply()
  if applied or not g_game.isOnline() then return end
  local root = gi().getRootPanel()
  local chat = gi().getBottomPanel()
  if not (root and chat) then return end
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

  -- hotkeys: cada barra vira um conteiner solto (hotbars.lua); os paineis classicos ficam vazios
  for _, panel in ipairs(actionPanels()) do
    panel.apterisWasVisible = panel:isVisible()
    panel:hide()
  end
  Hotbars.enable()
  makeStatus(rr, saved)
  if not resetButton then
    -- icone do tamanho dos outros (o botao "regular" do topo escreve a descricao como texto)
    resetButton = modules.client_topmenu.addTopRightToggleButton('apterisResetLayout',
      tr('Reset layout (chat, hotkeys and windows)'), '/images/topbuttons/apteris_reset_layout', function()
        if resetButton then resetButton:setOn(false) end
        resetLayout()
      end, true)
  end

  makeMenu(saved)
  makeMinimap(saved)

  -- uma vez so: liga os graficos HD (xBR) (Opcoes > Graphics), ja que o mapa e ampliado
  if not g_settings.getBoolean('apterisXbrDefault') then
    g_settings.set('apterisHdDefault', true)
    g_settings.set('apterisXbrDefault', true)
    local opts = modules.client_options
    if opts and opts.setOption then opts.setOption('antialiasingMode', XBR_MODE) end
  end
  -- o game_shaders poe o filtro 'Default' no mapa ao entrar no jogo: aplica depois dele
  scheduleEvent(function() xbrOn = false applyMapGraphics() end, 1500)

  -- a linha divisoria do rodape classico nao tem mais o que dividir
  local splitter = root:getChildById('bottomSplitter')
  if splitter then splitter:hide() end

  applied = true
  takeZoomKeys()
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
  hideHealthBox()
  if statusPanel then statusPanel:setVisible(option('showCustomStatusBars', true) and true or false) end
  sidebarOptionRow(false)

  if not saved.spread then
    spread()
    save()
  end
  floatNewWindows()
  for _, w in ipairs(freeMiniWindows()) do track(w) end
  for _, panel in ipairs(sidePanels()) do panel:hide() end
  floatEvent = cycleEvent(function()
    floatNewWindows()
    if g_clock.millis() % 1000 < 300 then
      updateNet()
      -- botoes do topo ligados/desligados nas Opcoes (Control Buttons): o conteiner acompanha
      hideHealthBox()
      -- o cadeado das barras de baixo do layout classico ficaria solto no canto: cada barra
      -- solta ja tem o seu no cabecalho
      local lockPanel = gi().getBottomLockPanel and gi().getBottomLockPanel()
      if lockPanel and lockPanel:isVisible() then lockPanel:hide() end
      keepMinimapSize()
      if menuGrip then fitMenu() end
      applyMapGraphics()
    end
  end, 300)
  clampAll()
end

function undo()
  xbrOn = false
  removeEvent(saveEvent)
  removeEvent(applyEvent)
  applyEvent = nil
  if not applied then return end
  applied = false
  giveZoomKeys()
  Hotbars.disable()
  for _, panel in ipairs(actionPanels()) do
    if panel.apterisWasVisible ~= false then panel:show() end
    panel.apterisWasVisible = nil
  end
  if statusPanel then statusPanel:destroy() statusPanel = nil end
  undoMenu()
  undoMinimap()
  local lockPanel = gi().getBottomLockPanel and gi().getBottomLockPanel()
  if lockPanel then lockPanel:setVisible(lockPanel:getHeight() > 0) end
  xpBar, hpBar, mpBar = nil, nil, nil
  removeEvent(floatEvent)
  floatEvent = nil
  for _, panel in ipairs(sidePanels()) do panel:show() end
  local health = gi().getRootPanel():recursiveGetChildById('mainhealthmanapanel')
  if health then health:setVisible(option('showSidebarStatusBars', true) and true or false) end
  classicStatsBar(option('showCustomStatusBars', true))
  sidebarOptionRow(true)
  if resetButton then resetButton:destroy() resetButton = nil end
  local healthButton = g_ui.getRootWidget():recursiveGetChildById('healthMana')
  if healthButton and not healthButton:isDestroyed() then healthButton:show() end
  healthBox = nil
  local chat = gi().getBottomPanel()
  chat:setImageColor('white')
  local splitter = gi().getRootPanel():getChildById('bottomSplitter')
  if splitter then splitter:show() end
end

-- devolve as mini-janelas soltas para a coluna da direita e grava isso no CharMiniWindows
-- (senao o cliente as recoloca soltas no proximo login, ou o "Restaurar" as poe no lugar antigo)
local FIXED_PANELS = { mainmappanel = true, maininventorypanel = true, mainhealthmanapanel = true, mainoptionspanel = true }
local function dockWindows()
  local right = gi().getRightPanel()
  local root = gi().getRootPanel()
  local mainRight = root:recursiveGetChildById('gameMainRightPanel')
  for _, child in ipairs(root:getChildren()) do
    if child:getClassName() == 'UIMiniWindow' then
      local id = child:getId()
      local target = nil
      if FIXED_PANELS[id] then
        target = mainRight -- paineis fixos da coluna (vida/mana, botoes) voltam para o lugar deles
      elseif child.free or child:getChildById('closeButton') then
        target = right
      end
      if target then
        child.free = nil
        root:removeChild(child)
        target:addChild(child)
        if child.saveParent then child:saveParent(target) end
      end
    end
  end
end

function resetLayout()
  store(nil)
  if not applied then return end
  -- tudo volta para a coluna e e espalhado de novo no padrao
  undo()
  dockWindows()
  apply()
end

local function freeViewMode()
  return gi().currentViewMode == 2
end

function init()
  g_ui.importStyle('apterislayout')
  g_ui.importStyle('menubar')
  origApply = gi().applyExtendedViewLayout
  gi().applyExtendedViewLayout = function(extendedView)
    removeEvent(applyEvent)
    applyEvent = nil
    if not extendedView and applied then
      undo()
      dockWindows()
    end
    -- ao trocar de modo as colunas mudam de altura e o container fecha as janelas que
    -- "nao cabem"; guardamos as abertas para reabri-las soltas depois
    local opened = {}
    if extendedView and not applied then
      for _, panel in ipairs(sidePanels()) do
        for _, child in ipairs(panel:getChildren()) do
          -- so janelas de verdade (com botao fechar); paineis fixos como vida/mana e botoes ficam de fora
          if child:getClassName() == 'UIMiniWindow' and child:isExplicitlyVisible() and child:getChildById('closeButton') then table.insert(opened, child) end
        end
      end
    end
    origApply(extendedView)
    if extendedView then
      -- depois do addEvent do console (que trava o arraste do chat)
      applyEvent = scheduleEvent(function()
        applyEvent = nil
        if not freeViewMode() then return end
        apply()
        for _, w in ipairs(opened) do
          if not w:isDestroyed() and not w:isExplicitlyVisible() then addMiniWindow(w) end
        end
      end, 150)
    end
  end
  connect(g_game, { onGameEnd = undo, onPingBack = updateNet })
  connect(LocalPlayer, { onLevelChange = updateXp, onHealthChange = updateHealth, onManaChange = updateHealth, onStatesChange = updateStates })
  connect(gi().getBottomPanel(), { onGeometryChange = saveLater })
  connect(g_window, { onResize = clampLater })
  connect(gi().getRootPanel(), { onGeometryChange = clampLater })
  connect(gi().getMapPanel(), { onGeometryChange = fitMap })
  if g_game.isOnline() and freeViewMode() then
    apply()
  end
end

function terminate()
  undo()
  if origApply then gi().applyExtendedViewLayout = origApply end
  disconnect(g_game, { onGameEnd = undo, onPingBack = updateNet })
  disconnect(LocalPlayer, { onLevelChange = updateXp, onHealthChange = updateHealth, onManaChange = updateHealth, onStatesChange = updateStates })
  disconnect(gi().getBottomPanel(), { onGeometryChange = saveLater })
  disconnect(g_window, { onResize = clampLater })
  disconnect(gi().getRootPanel(), { onGeometryChange = clampLater })
  disconnect(gi().getMapPanel(), { onGeometryChange = fitMap })
end
