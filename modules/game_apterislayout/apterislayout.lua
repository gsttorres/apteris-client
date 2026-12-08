-- Layout livre do Apteris (visao estendida / tela cheia).
-- O chat e a barra de hotkeys deixam de ser faixas presas no rodape e viram
-- janelas soltas, translucidas e arrastaveis. Posicao e tamanho ficam salvos
-- em settings.otml (no 'ApterisLayout') e sao presos dentro da tela.

local SETTINGS = 'ApterisLayout'
local CHAT_DEFAULT = { width = 560, height = 190 }
local BAR_DEFAULT = { width = 520 }
local CHAT_ALPHA = '#ffffffa0'

local applied = false
local grip = nil
local xpBar = nil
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
  -- centro da area livre do mapa (sem a coluna direita, se estiver aberta)
  local right = gi().getRightPanel()
  local freeWidth = rr.width
  if right and right:isVisible() and right:getWidth() > 0 then
    freeWidth = right:getX() - rr.x
  end
  bar:setPosition({
    x = rr.x + (b.x or math.floor((freeWidth - bar:getWidth()) / 2)),
    y = rr.y + (b.y or 40),
  })
  makeGrip(bar)
  makeXp(bar)
  if not resetButton then
    resetButton = modules.client_topmenu.addTopRightRegularButton('apterisResetLayout',
      tr('Reset layout (chat, hotkeys and windows)'), '/images/topbuttons/buttons', resetLayout)
  end

  -- a linha divisoria do rodape classico nao tem mais o que dividir
  local splitter = root:getChildById('bottomSplitter')
  if splitter then splitter:hide() end

  applied = true
  clampAll()
end

function undo()
  removeEvent(saveEvent)
  if not applied then return end
  applied = false
  if grip then grip:destroy() grip = nil end
  if xpBar then xpBar:destroy() xpBar = nil end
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

local function freeMiniWindows()
  local list = {}
  local root = gi().getRootPanel()
  if not root then return list end
  for _, child in ipairs(root:getChildren()) do
    if child:getClassName() == 'UIMiniWindow' then
      table.insert(list, child)
    end
  end
  return list
end

function resetLayout()
  g_settings.remove(SETTINGS)
  -- janelas soltas voltam para a coluna da direita
  local right = gi().getRightPanel()
  for _, w in ipairs(freeMiniWindows()) do
    w:setParent(right)
    w:saveParent(right)
  end
  if applied then
    undo()
    apply()
  end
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
  connect(LocalPlayer, { onLevelChange = updateXp })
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
  disconnect(LocalPlayer, { onLevelChange = updateXp })
  disconnect(gi().getBottomPanel(), { onGeometryChange = saveLater })
  disconnect(g_window, { onResize = clampAll })
end
