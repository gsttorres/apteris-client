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
local floatEvent = nil
local resetButton = nil
local saveEvent = nil
local origApply = nil

local function gi() return modules.game_interface end

local function load()
  return g_settings.getNode(SETTINGS) or {}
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
  g_settings.setNode(SETTINGS, {
    spread = true,
    chat = { x = chat:getX() - rr.x, y = chat:getY() - rr.y, width = chat:getWidth(), height = chat:getHeight() },
    bar = { x = bar:getX() - rr.x, y = bar:getY() - rr.y, width = bar:getWidth() },
  })
end

local function saveLater()
  removeEvent(saveEvent)
  saveEvent = scheduleEvent(save, 400)
end

local function clampAll()
  if not applied then return end
  clamp(gi().getBottomPanel())
  clamp(gi().getBottomActionPanel())
  local root = gi().getRootPanel()
  for _, child in ipairs(root:getChildren()) do
    if child:getClassName() == 'UIMiniWindow' then clamp(child) end
  end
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

local function makeXp(bar)
  if xpBar then xpBar:destroy() end
  xpBar = g_ui.createWidget('ProgressBar', bar:getParent())
  xpBar:setId('apterisXpBar')
  xpBar:setOn(true)
  xpBar:setHeight(13)
  xpBar:setPhantom(true)
  xpBar:setBackgroundColor('#b8862f')
  xpBar:addAnchor(AnchorTop, bar:getId(), AnchorBottom)
  xpBar:addAnchor(AnchorLeft, bar:getId(), AnchorLeft)
  xpBar:addAnchor(AnchorRight, bar:getId(), AnchorRight)
  xpBar:setMarginTop(2)
  updateXp()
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

local function makeHealth(bar)
  for _, w in ipairs({ hpBar, mpBar }) do w:destroy() end
  hpBar, mpBar = nil, nil
  local function new(id, color)
    local w = g_ui.createWidget('ProgressBar', bar:getParent())
    w:setId(id)
    w:setOn(true)
    w:setHeight(13)
    w:setPhantom(true)
    w:setBackgroundColor(color)
    w:addAnchor(AnchorTop, 'apterisXpBar', AnchorBottom)
    w:setMarginTop(2)
    return w
  end
  hpBar = new('apterisHealthBar', '#b0302a')
  hpBar:addAnchor(AnchorLeft, bar:getId(), AnchorLeft)
  hpBar:addAnchor(AnchorRight, bar:getId(), AnchorHorizontalCenter)
  hpBar:setMarginRight(1)
  mpBar = new('apterisManaBar', '#2f56b0')
  mpBar:addAnchor(AnchorLeft, bar:getId(), AnchorHorizontalCenter)
  mpBar:addAnchor(AnchorRight, bar:getId(), AnchorRight)
  mpBar:setMarginLeft(1)
  updateHealth()
end

-- ---------------------------------------------------------------------------
-- mini-janelas soltas
local function sidePanels()
  local root = gi().getRootPanel()
  local list = {}
  for _, id in ipairs({ 'gameRightPanel', 'gameRightExtraPanel', 'gameLeftPanel', 'gameLeftExtraPanel' }) do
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

local function float(w, pos)
  local root = gi().getRootPanel()
  local parent = w:getParent()
  if parent ~= root then
    if parent then parent:removeChild(w) end
    root:addChild(w)
    if parent and parent.saveChildren then parent:saveChildren() end
  end
  w.free = true
  w:setPosition(pos or findSpot(w))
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
    y = rr.y + (b.y or 40),
  })
  makeGrip(bar)
  makeXp(bar)
  makeHealth(bar)
  if not resetButton then
    resetButton = modules.client_topmenu.addTopRightRegularButton('apterisResetLayout',
      tr('Reset layout (chat, hotkeys and windows)'), '/images/topbuttons/buttons', resetLayout)
  end

  -- a linha divisoria do rodape classico nao tem mais o que dividir
  local splitter = root:getChildById('bottomSplitter')
  if splitter then splitter:hide() end

  applied = true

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
  for _, panel in ipairs(sidePanels()) do panel:hide() end
  floatEvent = cycleEvent(floatNewWindows, 300)
  clampAll()
end

function undo()
  removeEvent(saveEvent)
  if not applied then return end
  applied = false
  if grip then grip:destroy() grip = nil end
  if xpBar then xpBar:destroy() xpBar = nil end
  if hpBar then hpBar:destroy() hpBar = nil end
  if mpBar then mpBar:destroy() mpBar = nil end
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
  g_settings.remove(SETTINGS)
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
  connect(g_game, { onGameEnd = undo })
  connect(LocalPlayer, { onLevelChange = updateXp, onHealthChange = updateHealth, onManaChange = updateHealth })
  connect(gi().getBottomPanel(), { onGeometryChange = saveLater })
  connect(g_window, { onResize = clampAll })
  if g_game.isOnline() and g_gameConfig.isExtendedViewUI() then
    apply()
  end
end

function terminate()
  undo()
  if origApply then gi().applyExtendedViewLayout = origApply end
  disconnect(g_game, { onGameEnd = undo })
  disconnect(LocalPlayer, { onLevelChange = updateXp, onHealthChange = updateHealth, onManaChange = updateHealth })
  disconnect(gi().getBottomPanel(), { onGeometryChange = saveLater })
  disconnect(g_window, { onResize = clampAll })
end
