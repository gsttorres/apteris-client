-- Barras de hotkeys soltas do layout livre.
-- Cada uma das 9 barras do game_actionbar vira um conteiner proprio, translucido,
-- solto sobre o mapa: alca para arrastar, borda para mostrar mais ou menos espacos,
-- horizontal ou vertical, e menu no botao direito (adicionar, remover, girar,
-- travar). Tudo salvo por personagem em ApterisLayout[personagem].bars.
-- Fora do layout livre as barras voltam para os paineis classicos.

Hotbars = {}

local SLOT = 36
local GRIP = 10 -- largura da alca antiga (so para converter posicoes salvas)
local HEADER = 15
local HANDLE = 8
local MAX_SLOTS = 50
local FRAME_PAD = 2 -- espessura da moldura (/images/ui/apteris_hud): os espacos ficam por dentro
local SHOW_KEYS = {
  'actionBarShowBottom1', 'actionBarShowBottom2', 'actionBarShowBottom3',
  'actionBarShowLeft1', 'actionBarShowLeft2', 'actionBarShowLeft3',
  'actionBarShowRight1', 'actionBarShowRight2', 'actionBarShowRight3',
}

local frames = {}
local homes = {}
local active = false
local origConfigure = nil
local syncing = false

local function ab() return modules.game_actionbar end
local function actionBar(n)
  local m = ab()
  local bar = m and m.actionBars and m.actionBars[n]
  if bar and not bar:isDestroyed() then return bar end
end

local function defaultVertical(n) return n >= 4 end

-- entrada salva da barra n (chaves 'b1'..'b9': o otml nao guarda bem lista com buracos)
local function entry(n)
  local data = Layout.load()
  local bars = data.bars or {}
  return bars['b' .. n] or {}
end

local function storeEntry(n, values)
  local data = Layout.load()
  data.bars = data.bars or {}
  local e = data.bars['b' .. n] or {}
  for k, v in pairs(values) do e[k] = v end
  data.bars['b' .. n] = e
  Layout.store(data)
end

local function isVertical(n)
  local e = entry(n)
  if e.vertical == nil then return defaultVertical(n) end
  return e.vertical and true or false
end

local function slotsOf(n)
  local e = entry(n)
  if e.slots then return math.max(1, math.min(MAX_SLOTS, tonumber(e.slots) or 1)) end
  if n == 1 then return 13 end
  return defaultVertical(n) and 8 or 10
end

-- tamanho do conteiner para k espacos (sobra das setas de rolagem da barra incluida)
local function frameSize(vertical, slots)
  if vertical then
    return { width = 36 + FRAME_PAD * 2, height = HEADER + slots * SLOT + 43 + HANDLE + 2 + FRAME_PAD }
  end
  return { width = slots * SLOT + 42 + HANDLE + 2 + FRAME_PAD * 2, height = HEADER + 38 + FRAME_PAD }
end

local function slotsForLength(vertical, length)
  local overhead = vertical and (HEADER + 43 + HANDLE + 2 + FRAME_PAD) or (42 + HANDLE + 2 + FRAME_PAD * 2)
  return math.max(1, math.min(MAX_SLOTS, math.floor((length - overhead) / SLOT + 0.5)))
end

local function defaultPosition(n, rr, size)
  if n <= 3 then
    local w1 = frameSize(false, slotsOf(1)).width
    return { x = math.floor((rr.width - w1) / 2), y = 82 + (n - 1) * 44 }
  elseif n <= 6 then
    return { x = 8 + (n - 4) * 44, y = math.floor((rr.height - size.height) / 2) }
  end
  return { x = rr.width - 260 - (n - 7) * 44, y = math.floor((rr.height - size.height) / 2) }
end

local function placeFrame(n, frame)
  local rr = Layout.gi().getRootPanel():getRect()
  local e = entry(n)
  local pos
  if e.x then
    pos = { x = e.x, y = e.y }
  elseif n == 1 and Layout.load().bar and Layout.load().bar.x then
    -- layout salvo antes das barras soltas: a barra 1 fica onde estava a faixa antiga
    local old = Layout.load().bar
    pos = { x = old.x - GRIP - 1, y = old.y }
  else
    pos = defaultPosition(n, rr, frame:getSize())
  end
  frame:setPosition({ x = rr.x + pos.x, y = rr.y + pos.y })
  Layout.clamp(frame)
end

local function savePosition(n)
  local frame = frames[n]
  if not frame then return end
  local rr = Layout.gi().getRootPanel():getRect()
  storeEntry(n, { x = frame:getX() - rr.x, y = frame:getY() - rr.y })
end

-- encaixa cabecalho, barra e alca de tamanho conforme a orientacao
local function layoutFrame(n)
  local frame, bar = frames[n], actionBar(n)
  if not (frame and bar) then return end
  local vertical = bar.isVertical and true or false
  frame:setSize(frameSize(vertical, slotsOf(n)))
  local header, handle = frame.header, frame.handle
  for _, w in ipairs({ header, handle, bar }) do w:breakAnchors() end
  header:addAnchor(AnchorTop, 'parent', AnchorTop)
  header:addAnchor(AnchorLeft, 'parent', AnchorLeft)
  header:addAnchor(AnchorRight, 'parent', AnchorRight)
  header:setMarginLeft(-FRAME_PAD)
  header:setMarginRight(-FRAME_PAD)
  if vertical then
    handle:setSize({ width = 34, height = HANDLE })
    handle:addAnchor(AnchorBottom, 'parent', AnchorBottom)
    handle:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
    bar:addAnchor(AnchorTop, header:getId(), AnchorBottom)
    bar:addAnchor(AnchorBottom, handle:getId(), AnchorTop)
    bar:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
  else
    handle:setSize({ width = HANDLE, height = 34 })
    handle:addAnchor(AnchorRight, 'parent', AnchorRight)
    handle:addAnchor(AnchorTop, header:getId(), AnchorBottom)
    bar:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    bar:addAnchor(AnchorRight, handle:getId(), AnchorLeft)
    bar:addAnchor(AnchorTop, header:getId(), AnchorBottom)
  end
  bar:setMargin(0)
  -- o fundo claro da barra classica sairia opaco sobre o conteiner translucido
  bar:setImageColor('#ffffff00')
  local locked = entry(n).locked and true or false
  header:getChildById('lockButton'):setOn(locked)
  handle:setVisible(not locked)
  scheduleEvent(function() if ab() then ab().updateVisibleWidgets() end end, 50)
end

local showMenu -- definida mais abaixo

local function makeFrame(n)
  local root = Layout.gi().getRootPanel()
  local frame = g_ui.createWidget('UIWidget', root)
  frame:setId('apterisHotbar' .. n)
  frame:setImageSource('/images/ui/apteris_hud')
  frame:setImageBorder(5)
  frame:setPadding(FRAME_PAD)
  frame:setPaddingTop(0)
  frame.n = n

  -- cabecalho igual ao das mini-janelas: arrasta por ele; seta abre as opcoes; cadeado trava
  local header = g_ui.createWidget('ApterisHeader', frame)
  header:setId('apterisHotbarHeader' .. n)
  header:setTooltip(tr('Drag to move. Right click for options.'))
  header.onDragEnter = function(self, mousePos)
    if entry(n).locked then return false end
    self.ref = { x = mousePos.x - frame:getX(), y = mousePos.y - frame:getY() }
    return true
  end
  header.onDragMove = function(self, mousePos)
    if not self.ref then return false end
    frame:setPosition({ x = mousePos.x - self.ref.x, y = mousePos.y - self.ref.y })
    Layout.clamp(frame)
    return true
  end
  header.onDragLeave = function(self)
    self.ref = nil
    savePosition(n)
    return true
  end
  header.onMouseRelease = function(self, mousePos, button)
    if button == MouseRightButton then
      showMenu(n, mousePos)
      return true
    end
  end
  local menuButton = header:getChildById('menuButton')
  menuButton:setTooltip(tr('Options'))
  menuButton.onClick = function(self)
    local pos = self:getPosition()
    showMenu(n, { x = pos.x, y = pos.y + self:getHeight() })
  end
  local lockButton = header:getChildById('lockButton')
  lockButton:setTooltip(tr('Lock / unlock'))
  lockButton.onClick = function() Hotbars.setLocked(n, not entry(n).locked) end
  frame.onMouseRelease = header.onMouseRelease
  frame.header = header

  local handle = g_ui.createWidget('ApterisResizeEdge', frame)
  handle:getChildById('corner'):setSize({ width = 8, height = 8 })
  handle:setId('apterisHotbarSize' .. n)
  handle:setTooltip(tr('Drag to show more or fewer slots'))
  handle:setDraggable(true)
  handle.onDragEnter = function(self, mousePos)
    if entry(n).locked then return false end
    self.ref = { x = mousePos.x, y = mousePos.y, w = frame:getWidth(), h = frame:getHeight() }
    return true
  end
  handle.onDragMove = function(self, mousePos)
    if not self.ref then return false end
    local bar = actionBar(n)
    local vertical = bar and bar.isVertical
    local rr = Layout.gi().getRootPanel():getRect()
    local length
    if vertical then
      length = math.min(self.ref.h + mousePos.y - self.ref.y, rr.y + rr.height - frame:getY())
    else
      length = math.min(self.ref.w + mousePos.x - self.ref.x, rr.x + rr.width - frame:getX())
    end
    local slots = slotsForLength(vertical, length)
    if slots ~= slotsOf(n) then
      storeEntry(n, { slots = slots })
      layoutFrame(n)
    end
    return true
  end
  handle.onDragLeave = function(self)
    self.ref = nil
    Layout.clamp(frame)
    savePosition(n)
    return true
  end
  frame.handle = handle

  frames[n] = frame
  return frame
end

-- traz a barra n para o seu conteiner, na orientacao escolhida
local function attach(n)
  local bar = actionBar(n)
  if not bar then return end
  local frame = frames[n] or makeFrame(n)
  if not homes[n] then
    homes[n] = { parent = bar:getParent(), index = bar:getParent() and bar:getParent():getChildIndex(bar) or n }
  end
  local vertical = isVertical(n)
  if (bar.isVertical and true or false) ~= vertical then
    bar = ab().setBarOrientation(n, vertical, frame)
  elseif bar:getParent() ~= frame then
    bar:setParent(frame)
  end
  bar.locked = entry(n).locked and true or false
  layoutFrame(n)
  if not frame.placed then
    placeFrame(n, frame)
    frame.placed = true
  end
  frame:show()
  frame:raise()
end

function Hotbars.sync()
  if not active or syncing then return end
  syncing = true
  for n = 1, 9 do
    local bar = actionBar(n)
    if bar and bar:isExplicitlyVisible() then
      attach(n)
    elseif frames[n] then
      frames[n]:hide()
    end
  end
  syncing = false
end

local function setShown(n, shown)
  local m = ab()
  if not m then return end
  m.configureActionBar(SHOW_KEYS[n], shown)
  local api = m.ApiJson
  if api and api.saveData then pcall(api.saveData) end
end

local function visibleCount()
  local count = 0
  for n = 1, 9 do
    local bar = actionBar(n)
    if bar and bar:isExplicitlyVisible() then count = count + 1 end
  end
  return count
end

local function flip(n)
  storeEntry(n, { vertical = not isVertical(n) })
  attach(n)
  Layout.clamp(frames[n])
  savePosition(n)
end

local function setLocked(n, locked)
  storeEntry(n, { locked = locked })
  local m = ab()
  if m and m.ApiJson then m.ApiJson.setBarLocked(n, locked) end
  local bar = actionBar(n)
  if bar then bar.locked = locked end
  layoutFrame(n)
end
Hotbars.setLocked = setLocked

function Hotbars.reset()
  local data = Layout.load()
  data.bars = nil
  Layout.store(data)
  for n, frame in pairs(frames) do frame.placed = false end
  Hotbars.sync()
end

showMenu = function(n, mousePos)
  local menu = g_ui.createWidget('PopupMenu')
  menu:setGameMenu(true)
  local hidden = nil
  for i = 1, 9 do
    local bar = actionBar(i)
    if bar and not bar:isExplicitlyVisible() then hidden = hidden or i end
  end
  if hidden then
    menu:addOption(tr('Add hotkey bar'), function()
      setShown(hidden, true)
      Hotbars.sync()
    end)
  end
  if visibleCount() > 1 then
    menu:addOption(tr('Remove this bar'), function()
      setShown(n, false)
      Hotbars.sync()
    end)
  end
  menu:addSeparator()
  if isVertical(n) then
    menu:addOption(tr('Make horizontal'), function() flip(n) end)
  else
    menu:addOption(tr('Make vertical'), function() flip(n) end)
  end
  menu:addOption(tr('Show more slots'), function()
    storeEntry(n, { slots = math.min(MAX_SLOTS, slotsOf(n) + 1) })
    layoutFrame(n)
    Layout.clamp(frames[n])
  end)
  if slotsOf(n) > 1 then
    menu:addOption(tr('Show fewer slots'), function()
      storeEntry(n, { slots = slotsOf(n) - 1 })
      layoutFrame(n)
    end)
  end
  if entry(n).locked then
    menu:addOption(tr('Unlock bar'), function() setLocked(n, false) end)
  else
    menu:addOption(tr('Lock bar'), function() setLocked(n, true) end)
  end
  menu:addSeparator()
  menu:addOption(tr('Reset hotkey bars'), function() Hotbars.reset() end)
  menu:display(mousePos)
end

-- reposiciona a partir do salvo (janela do cliente mudou de tamanho)
function Hotbars.clampAll()
  if not active then return end
  for n, frame in pairs(frames) do
    if frame:isVisible() then
      placeFrame(n, frame)
    end
  end
end

function Hotbars.frameRect(n)
  local frame = frames[n]
  if frame and frame:isVisible() then return frame:getRect() end
end

function Hotbars.enable()
  if active then return end
  active = true
  local m = ab()
  if m and not origConfigure then
    origConfigure = m.configureActionBar
    m.configureActionBar = function(...)
      local result = origConfigure(...)
      if active then Hotbars.sync() end
      return result
    end
  end
  Hotbars.sync()
end

function Hotbars.disable()
  if not active then return end
  active = false
  local m = ab()
  if m and origConfigure then
    m.configureActionBar = origConfigure
    origConfigure = nil
  end
  -- as barras voltam para os paineis classicos, na orientacao original
  for n = 1, 9 do
    local bar, home = actionBar(n), homes[n]
    if bar and home and home.parent and not home.parent:isDestroyed() then
      bar:setImageColor('white')
      bar:breakAnchors()
      if (bar.isVertical and true or false) ~= defaultVertical(n) then
        bar = m.setBarOrientation(n, defaultVertical(n), home.parent)
      elseif bar:getParent() ~= home.parent then
        bar:setParent(home.parent)
      end
      if bar then home.parent:moveChildToIndex(bar, math.min(home.index, home.parent:getChildCount())) end
    end
  end
  for n, frame in pairs(frames) do frame:destroy() end
  frames, homes = {}, {}
  if m and m.updateVisibleWidgets then m.updateVisibleWidgets() end
end

Hotbars.flip = flip
Hotbars.setShown = function(n, shown) setShown(n, shown) Hotbars.sync() end
Hotbars.showMenu = function(n, pos) showMenu(n, pos) end
Hotbars.setSlots = function(n, slots) storeEntry(n, { slots = slots }) layoutFrame(n) end
