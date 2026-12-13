-- Barra de menus do layout livre: icones do tema, com submenus para nao encher a barra.
-- Os modulos continuam registrando os botoes deles (game_mainpanel / client_topmenu); aqui
-- eles ficam escondidos e cada icone so chama o botao original pelo id. Botao de modulo
-- que nao estiver na lista aparece sozinho no submenu Options, entao nada fica sem acesso.
--
-- Icone novo: PNG em tools/theme/ferro_brasa/source/menu/<icon>.png e rodar
-- tools/theme/ferro_brasa/build_menu_icons.py.

MenuBar = {}

local ICONS = '/images/ui/menu/'
local POLL = 300
local bar, pollEvent, flyout = nil, nil, nil

local function player() return g_game.getLocalPlayer() end
local function inParty() local p = player() return p and p:isPartyMember() or false end

-- button = id do botao original; action = funcao direta; show = so aparece se for verdade;
-- enabled = entrada cinza quando falso; on = acesa quando verdadeiro; items = submenu;
-- noGlow = estado ligado nao acende o brilho do icone (botoes que sao chave, nao janela)
local MENU = {
  { icon = 'skills', name = 'Skills', key = 'Alt+S', button = 'skillsButton' },
  { icon = 'battle', name = 'Battle List', key = 'Ctrl+B', button = 'battleButton' },
  { icon = 'vip', name = 'VIP List', key = 'Ctrl+P', button = 'vipListButton' },
  { icon = 'party', name = 'Party', items = {
    { icon = 'party', name = 'Party Hunt Analyser', action = function() modules.game_analyser.toggleAnalysers('partyButton') end },
    { name = function() return player():isPartySharedExperienceActive() and tr('Disable Shared Experience') or tr('Enable Shared Experience') end,
      enabled = function() local p = player() return p and p:isPartyLeader() end,
      action = function() g_game.partyShareExperience(not player():isPartySharedExperienceActive()) end },
    { name = 'Leave Party', enabled = inParty, action = function() g_game.partyLeave() end },
  } },
  { icon = 'questlog', name = 'Quest Log', items = {
    { icon = 'questlog', name = 'Quest Log', button = 'questLogButton' },
    { icon = 'trackers', name = 'Quest Log Tracker', action = function() modules.game_questlog.questLogController:toggleMiniWindowsTracker() end,
      button = 'QuestLogTracker' },
  } },
  { icon = 'cyclopedia', name = 'Cyclopedia', items = {
    { icon = 'cyclopedia', name = 'Cyclopedia', button = 'CyclopediaButton' },
    { icon = 'bestiary', name = 'Bestiary', action = function() modules.game_cyclopedia.show('bestiary') end },
    { icon = 'bosstiary', name = 'Bosstiary', button = 'bosstiary' },
    { icon = 'bosstiary', name = 'Boss Slots', button = 'bossSlot' },
    { name = 'Highscores', button = 'highscore' },
    { name = 'Compendium', button = 'compendiumButton' },
  } },
  { icon = 'wheel', name = 'Wheel of Destiny & Spells', items = {
    { icon = 'wheel', name = 'Wheel of Destiny', button = 'wheelButton' },
    { icon = 'spells', name = 'Spell List', button = 'spelllistButton' },
  } },
  { icon = 'prey', name = 'Prey & Tasks', items = {
    { icon = 'prey', name = 'Prey', button = 'preyButton' },
    { name = 'Task Hunt', button = 'taskHuntButton' },
  } },
  { icon = 'analytics', name = 'Analytics', button = 'analyzerButton' },
  { icon = 'trackers', name = 'Trackers', items = {
    { icon = 'analytics', name = 'Improvement Tracker', on = function() return modules.game_improvements.isOpen() end,
      action = function() modules.game_improvements.toggle() end },
    { icon = 'prey', name = 'Kill Tracker', button = 'taskboardTrackerButton' },
    { icon = 'prey', name = 'Prey Tracker', button = 'preyTrackerButton' },
    { icon = 'bestiary', name = 'Bestiary Tracker', button = 'trackerButton' },
    { icon = 'bosstiary', name = 'Bosstiary Tracker', button = 'bosstiarytrackerButton' },
    { name = 'Imbuement Tracker', button = 'imbuementTrackerButton' },
    { icon = 'battle', name = 'Weapon Proficiency', button = 'ProficiencyButton' },
    -- so com o modulo das profissoes carregado
    { icon = 'professions', name = 'Professions', show = function() return modules.game_professions ~= nil and modules.game_professions.toggle ~= nil end,
      on = function() return modules.game_professions.isOpen() end, action = function() modules.game_professions.toggle() end },
    { name = 'Unjustified Points', button = 'unjustifiedPointsButton' },
  } },
  { icon = 'rewardwall', name = 'Reward Wall', button = 'rewardWall' },
  { icon = 'forge', name = 'Exaltation Forge', button = 'ForgeButton' },
  { icon = 'store', name = 'Store', action = function() modules.game_mainpanel.toggleStore() end },
  { icon = 'options', name = 'Options', rest = true, items = {
    { icon = 'options', name = 'Options', action = function() modules.client_options.toggle() end, button = 'optionsButton' },
    { icon = 'hotkeys', name = 'Hotkeys', button = 'hotkeysWindowButton' },
    { name = 'Mute / Unmute Sound', button = 'audioButton', noGlow = true },
    { name = 'Inventory', button = 'inventory', noGlow = true },
    { name = 'Minimap', button = 'miniMap', noGlow = true },
    { name = 'Manage Account', button = 'hotkeysButton', noGlow = true },
    { name = 'Reset Layout', button = 'apterisResetLayout', noGlow = true },
  } },
  { icon = 'logout', name = 'Logout', action = function() modules.game_interface.tryLogout() end, button = 'logoutButton' },
}
-- nao entram no submenu: o quadro de vida do layout livre substitui um, a barra nova o outro
-- (Options > Interface > Control Buttons segue la) e os especiais repetem icones da barra
local IGNORED = { healthMana = true, controButtons = true, optionsMainButton = true, ['Store shop'] = true }

local function topPanels()
  local menu = modules.client_topmenu.getTopMenu()
  local list = {}
  for _, id in ipairs({ 'topLeftTogglesPanel', 'topLeftButtonsPanel' }) do
    local panel = menu and menu:getChildById(id)
    if panel then table.insert(list, panel) end
  end
  return list
end

-- botoes criados depois de entrar no jogo nascem no painel classico
local function sourcePanels()
  local list = topPanels()
  local main = modules.game_mainpanel.optionsController
  if main and main.ui and main.ui.onPanel then table.insert(list, main.ui.onPanel.options) end
  return list
end

local function source(id)
  if not id then return nil end
  for _, panel in ipairs(sourcePanels()) do
    local button = panel:getChildById(id)
    if button and not button:isDestroyed() then return button end
  end
end

local function press(button)
  if button.apterisCallback then button.apterisCallback() end
end

-- esta disponivel? (o modulo criou o botao, ou a acao e direta)
local function available(entry)
  if entry.show and not entry.show() then return false end
  if entry.items then return true end
  return entry.action ~= nil or source(entry.button) ~= nil
end

local function run(entry)
  if entry.action then return entry.action() end
  local button = source(entry.button)
  if button then press(button) end
end

local function isOn(entry)
  if entry.on then return entry.on() end
  local button = source(entry.button)
  return button ~= nil and button:isOn()
end

-- janela aberta: o proprio icone, ou qualquer item do submenu (a flyout aberta nao conta)
local function anyOpen(entry)
  if entry.items then
    for _, item in ipairs(entry.items) do
      local visible = not item.show or item.show()
      if visible and not item.noGlow and (item.button ~= nil or item.on ~= nil) then
        local ok, open = pcall(isOn, item)
        if ok and open then return true end
      end
    end
    return false
  end
  local ok, open = pcall(isOn, entry)
  return ok and open or false
end

local function hasAlert(entry)
  if entry.items then
    for _, item in ipairs(entry.items) do if hasAlert(item) then return true end end
    return false
  end
  local button = source(entry.button)
  local mark = button and button:getChildById('highlight')
  return mark ~= nil and mark:isExplicitlyVisible()
end

local function label(entry)
  if type(entry.name) == 'function' then return entry.name() end
  return tr(entry.name)
end

local function leftovers()
  local known, list = {}, {}
  local function mark(entries)
    for _, entry in ipairs(entries) do
      if entry.button then known[entry.button] = true end
      if entry.items then mark(entry.items) end
    end
  end
  mark(MENU)
  for _, panel in ipairs(sourcePanels()) do
    for _, button in ipairs(panel:getChildren()) do
      local id = button:getId()
      if not known[id] and not IGNORED[id] and button.apterisCallback then
        known[id] = true
        local name = button:getTooltip() or id
        table.insert(list, { name = function() return name end, button = id })
      end
    end
  end
  return list
end

local function openFlyout(icon, entry)
  local menu = g_ui.createWidget('ApterisFlyout')
  menu:setGameMenu(true)
  local function add(item)
    if not available(item) then return end
    local disabled = item.enabled and not item.enabled() or false
    menu:addOption(label(item), function() run(item) end, nil, disabled)
    local row = menu:getChildByIndex(menu:getChildCount())
    row:getChildById('icon'):setImageSource(ICONS .. (item.icon and item.icon .. '_small' or 'bullet'))
    row:getChildById('alert'):setVisible(hasAlert(item))
    row:setOn(isOn(item))
    menu:setWidth(math.max(menu:getWidth(), row:getTextSize().width + 70))
  end
  for _, item in ipairs(entry.items) do add(item) end
  if entry.rest then for _, item in ipairs(leftovers()) do add(item) end end
  if menu:getChildCount() == 0 then menu:destroy() return end

  -- abre para baixo da barra; se nao couber, para cima
  local holder = bar:getParent()
  local height = menu:getChildCount() * 30 + 10
  local x, y = icon:getX(), holder:getY() + holder:getHeight() + 2
  if y + height > rootWidget:getHeight() then y = holder:getY() - height - 2 end
  flyout = menu
  icon:setOn(true)
  menu:display({ x = x, y = math.max(0, y) })
end

local function refresh()
  if not bar or bar:isDestroyed() then return end
  if flyout and flyout:isDestroyed() then flyout = nil end
  for _, icon in ipairs(bar:getChildren()) do
    local entry = icon.entry
    icon:setVisible(available(entry))
    icon:setOn(entry.items == nil and isOn(entry))
    icon:getChildById('glow'):setVisible(anyOpen(entry))
    icon:getChildById('alert'):setVisible(hasAlert(entry))
  end
end

function MenuBar.width()
  local n = 0
  for _, icon in ipairs(bar and bar:getChildren() or {}) do
    if icon:isExplicitlyVisible() then n = n + 1 end
  end
  return n * 44 + 10
end

MenuBar.HEIGHT = 46

function MenuBar.enable(menu)
  MenuBar.disable()
  for _, panel in ipairs(topPanels()) do panel:hide() end
  bar = g_ui.createWidget('ApterisMenuBar', menu)
  for _, entry in ipairs(MENU) do
    local icon = g_ui.createWidget('ApterisMenuIcon', bar)
    icon.entry = entry
    icon:setImageSource(ICONS .. entry.icon)
    icon:setTooltip(tr(entry.name) .. (entry.key and ' (' .. entry.key .. ')' or ''))
    icon:getChildById('arrow'):setVisible(entry.items ~= nil)
    icon.onClick = function()
      if entry.items then openFlyout(icon, entry) else run(entry) end
      refresh()
    end
  end
  refresh()
  pollEvent = cycleEvent(refresh, POLL)
end

function MenuBar.disable()
  removeEvent(pollEvent)
  pollEvent = nil
  if flyout and not flyout:isDestroyed() then flyout:destroy() end
  flyout = nil
  if bar and not bar:isDestroyed() then bar:destroy() end
  bar = nil
  for _, panel in ipairs(topPanels()) do panel:show() end
end
