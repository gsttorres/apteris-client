# Tema "Ferro e Brasa"

Tema visual do cliente Apteris: janelas escuras e quentes, borda fina de bronze,
filete claro sob a barra de título, botões escuros com borda de bronze (botão
principal em brasa), barras de progresso em brasa e títulos em Cinzel.

## Paleta

| uso | cor |
|---|---|
| fundo | `#15110d` |
| painel | `#1e1813` |
| área interna | `#100c09` |
| borda | `#8a6a3f` |
| filete claro | `#c9a063` |
| destaque brasa | `#e07a2e` |
| texto | `#efe3cf` |
| texto secundário | `#b9a88d` |
| títulos | `#f2d9a8` |
| barra secundária | `#5b8f4e` |

## Como gerar de novo

```
python tools/theme/ferro_brasa/build_theme.py              # tudo
python tools/theme/ferro_brasa/build_theme.py --only otui  # só cores dos .otui
python tools/theme/ferro_brasa/build_theme.py --restore    # volta ao visual cinza original
```

O script lê sempre a arte original do commit `5af813f23` (via `git show`), então
rodar várias vezes dá o mesmo resultado. Precisa de Python 3.10+ e Pillow.

- Imagens: mapa de gradiente por luminância (cinza → paleta). Pixels coloridos
  ficam como estão. Janelas, mini-janelas, botões, abas e campos de texto
  recebem retoques desenhados (borda, filete, cantos).
- Fontes: `data/fonts/otfont/cinzel-bold-12px` e `cinzel-bold-14px`, geradas de
  `fonts/Cinzel[wght].ttf` (SIL Open Font License, ver `fonts/OFL.txt`).
- `.otui` (data/styles e modules): cores cinza de texto e fundo trocadas pela
  paleta; ajustes pontuais na lista `PATCHES`/`EXTRA_PATCHES` do script.
- Estilo novo `ButtonBrasa` (botão principal), usado no "Entrar" do login e no
  "Ok" da lista de personagens.

- Bordas: decisão "borda, não sombra". Molduras com chanfro (`FRAMES` no script),
  linhas de campo e contornos `border-color*` dos `.otui` viram bronze `#8a6a3f`.
- Barras de vida/mana do painel direito: trilho escuro com borda de bronze.
- Barra de atalhos: fundo transparente, mostra o mesmo fundo do painel.

## Tela de login

- Módulo novo `modules/client_loginthemes`: logo do Apteris no topo e setas nas
  laterais para trocar o fundo. A escolha fica salva (`apteris-login-theme` nas
  configurações do cliente).
- Fundos em `data/images/background/apteris/logintheme1..3.png`. Para cadastrar mais,
  acrescente na lista `THEMES` de `loginthemes.lua` com `unlocked = false`; o jogo
  libera com `modules.client_loginthemes.unlock('<id>')` (fica salvo em
  `apteris-login-themes-unlocked`). Falta só o servidor mandar esse aviso.
- Logo: gerado de `source/logoapteris.png` (fundo preto vira transparente).
- Cada fundo tem o seu efeito de partícula, trocado junto com o fundo pelas setas
  (campo `effect` em `THEMES`; sem ele vale a neblina padrão `apteris-fog`):

  | id | fundo | efeito |
  |----|-------|--------|
  | `lobos-congelantes` | logintheme1 | `apteris-snow` (neve em diagonal) + rajada `apteris-snow-gust` a cada 9 s (campo `gust`) |
  | `covil-do-dragao` | logintheme2 | `apteris-embers` (faíscas e brasas subindo) |
  | `hellhound` | logintheme3 | `apteris-greenfog` (névoa verde rolando devagar) |

  Os ids antigos `vigilia-na-neve` e `guardiao-das-ruinas` continuam valendo para quem
  já tinha escolhido um fundo (tabela `RENAMED`).
- Efeitos gerados pelo script em `data/particles/apteris_*.otps`, com a textura
  `apteris_dot.png` (ponto macio) e `apteris_fog.png` (nuvem). Notas do motor:
  - o widget usa `reference-pos: 0 0`, então as posições contam do canto de cima à esquerda;
  - no movimento (velocidade/aceleração) 90° é para cima; na posição de nascimento 90° é para baixo;
  - sem `acceleration` o cliente aplica 32–64 em direção aleatória, por isso todo efeito zera;
  - `composition-mode: addition` deixa as partículas azuladas; use `normal`.
- Painel de baixo da tela de login (dica, Event Schedule, Boosted Creature/Boss) fica
  escondido.

## Visual do login no jogo todo: `build_game.py`

`python tools/theme/ferro_brasa/build_game.py` gera so as imagens e fontes; nao mexe em `.otui`.

| Imagem (`data/images/ui`) | Uso | Borda 9-slice |
|---|---|---|
| `apteris_window` | MainWindow/Window | 14, topo 32 |
| `apteris_popup` | NewWindow, avisos, janelas baixas | 9, topo 18 |
| `apteris_mini_body` + `apteris_mini_header` | MiniWindow (fundo 60%) | 7 |
| `apteris_hud` | status, menu, hotkeys, minimapa, chat | 5 |
| `apteris_menu` | menu de contexto e tooltip | 6 |
| `buttons`, `textedit`, `combobox_*`, `checkbox*`, `scrollbar*` | controles | 4 a 5 |

- O 9-slice deste cliente REPETE as faixas: o chanfro inteiro precisa caber na borda e o meio nao
  pode ter degrade.
- Titulos (`UIWindow`, `&titleBand: 'big'` ou `'small'`) e botoes (`&runicText: true`) escolhem sozinhos a
  maior fonte runica que cabe. Titulo de MiniWindow: label `miniwindowTitle`.
- Texto corrido fica em Verdana; a runica e so para titulo e botao.

- Cabecalho de MiniWindow: 22 px, botoes de 14 px, linha em y 22. Conteudo preso em `miniwindowHeader` ou
  `miniwindowTopBar` acompanha sozinho; margem fixa a partir de `parent.top` precisa passar de 23.
- `UIResizeBorder`: o minimo sempre vence o maximo, e altura salva menor que o minimo e corrigida ao abrir.
- Card do item: `modules/game_itemcard` (opcode 51; no servidor, `docker/apteris/scripts/items`).

## Testar no cliente

`deploy.ps1` copia os arquivos alterados para `D:\Games\Apteris\otclient` e guarda
os que estavam lá em `_backup_tema_<data>\` (para voltar, copie essa pasta por cima).

`theme_preview.lua` mostra o tema sem entrar no jogo: copie para a pasta do cliente e
acrescente ao `otclientrc.lua`:

```lua
THEME_PREVIEW_MODE = 'widgets' -- ou 'game', 'chars' (lista fictícia) ou 'nexttheme' (próximo fundo)
pcall(dofile, 'theme_preview.lua')
```

## Layout em tela cheia (etapa 1)

- `data/setup.otml`: `extended-view-ui: true` liga a visao estendida do cliente: o mapa
  ocupa a janela inteira e a interface flutua por cima.
- Todas as janelas e mini-janelas (`window*`, `popupwindow`, `miniwindow*`) recebem o miolo
  translucido do login (titulo 80%, corpo 60%) pela funcao `translucent()`.
- Minimapa, inventario e vida/mana perdem a moldura preta de 2 px da visao estendida.
- Qualquer mini-janela pode ser arrastada para fora da coluna direita e solta sobre o mapa;
  a posicao fica salva por personagem (`CharMiniWindows` em `settings.otml`).

## Layout em tela cheia (etapa 2): `modules/game_apterislayout`

Modulo proprio, carregado pelo `interface.otmod` (patch do script). So age na visao estendida:

- **Chat**: deixa de ser a faixa de lado a lado; vira janela solta (560x190) no canto inferior
  esquerdo, fundo translucido, arrastavel e redimensionavel pelas bordas do proprio cliente.
- **Hotkeys**: a barra de acoes sai do rodape e fica solta no topo, centralizada na area livre do
  mapa; arrasta pela alca a esquerda. Embaixo dela, barra de XP com nivel e %.
- Posicao e tamanho de chat e barra ficam em `settings.otml` (`ApterisLayout`). Ao mudar o tamanho
  da janela do cliente, chat, barra e mini-janelas soltas sao presos dentro da tela.
- Botao no menu do topo "Reset layout": apaga o `ApterisLayout`, devolve as mini-janelas soltas para
  a coluna da direita e recoloca chat e barra nas posicoes padrao.
- Ao sair da visao estendida (ou do jogo), tudo volta para o rodape classico.

## Layout em tela cheia (etapa 3): sem colunas

- As colunas laterais ficam escondidas. Layout padrao (primeiro login e "Reset layout"): minimapa em
  cima a esquerda, inventario em cima a direita, bolsas a esquerda do inventario e as demais
  mini-janelas empilhadas abaixo, na direita, no primeiro espaco livre.
- Janela que o jogo abrir depois (bolsa, battle, etc.) e tirada da coluna escondida e solta no
  primeiro espaco livre da direita (verificacao a cada 300 ms).
- Vida e mana compactas (vermelho/azul, com numeros) embaixo da barra de XP. A barra larga do topo
  (`StatsBar`) fica em `hide` enquanto o layout livre esta ativo; a escolha anterior do jogador fica
  em `apteris_statsbar_prev` e volta no layout classico. O quadro de vida/mana do inventario some.

## Layout livre: mapa e posicoes (lote 2, itens 2 e 3)

- **Faixas azuis no mapa**: o servidor so manda tiles de uma area fixa (17x13 visiveis). Esticado
  numa tela larga o mapa mostrava ~21 tiles de largura e as pontas ficavam sem tile (cor de fundo).
  `fitMap()` escolhe o zoom para a area visivel caber nos 17x13, com tile quase quadrado, e limita
  o zoom-out a esse valor. Recalcula quando o tamanho do mapa muda.
- **Layout por personagem**: `ApterisLayout[<personagem>]` guarda chat, barra, `spread` e
  `windows[id]` (posicao de cada janela solta). Personagem novo recebe o padrao espalhado.
- **Janela do cliente encolhe e volta**: o clamp parte sempre da posicao salva, nao da atual; ao
  maximizar de novo cada janela volta para onde estava. Mudancas de tamanho feitas pelo clamp nao
  sao salvas como escolha do jogador.
- **Status (item 6)**: vida, mana, XP e icones de condicao num conteiner proprio
  (`apterisStatusPanel`), solto e arrastavel por qualquer ponto; posicao em `ApterisLayout[...].status`.
  A barra de hotkeys e independente (alca propria). Os icones de condicao vem de `ConditionIcons`
  (imagens em `/game_healthcircle/images/conditions`).
- **Menus (item 5)**: a faixa do topo (`topMenu` do client_topmenu) deixa de ser faixa: o mapa
  sobe ate o topo da janela e o `topMenu` vira um conteiner solto (largura = icones), translucido,
  com alca a esquerda; padrao no canto inferior direito; posicao em `ApterisLayout[...].menu`.
  Ping/fps do topo ficam escondidos nesse modo (o ping sobre o mapa continua nas opcoes).
- **Ping/FPS**: no conteiner de status, a direita dos icones (cor muda com ping alto).
- **Minimapa avancado (item 1)**: no layout livre a janela do minimapa e redimensionavel pela alca do
  canto inferior direito (min 176x116, padrao 300x220; tamanho em `ApterisLayout[...].minimapSize`).
  Botao **HD** liga o mapa de satelite do proprio cliente (mesmos dados da Cyclopedia,
  `g_satelliteMap`, em `data/things/<versao>`) na superficie e o minimapa estatico no subsolo;
  andares sao carregados sob demanda. Botao **Center** recentra no personagem.
- **Barras de hotkeys (item 7)** — `modules/game_apterislayout/hotbars.lua`: no layout livre cada uma
  das 9 barras do `game_actionbar` vira um conteiner solto e translucido (`apterisHotbar<n>`):
  alca na ponta para arrastar, alca na outra ponta para mostrar mais/menos espacos (1 a 50),
  horizontal ou vertical, e menu no botao direito da alca (adicionar barra, remover, girar,
  mais/menos espacos, travar, restaurar). Salvo por personagem em `ApterisLayout[...].bars.b<n>`
  (`x`, `y`, `slots`, `vertical`, `locked`); a visibilidade continua no ApiJson do actionbar,
  entao as opcoes do cliente e o menu ficam em sincronia. Fora do layout livre as barras
  voltam para os paineis classicos na orientacao original.
  No `game_actionbar`: `barButtonStyle(n)` (estilo do botao segue a orientacao da barra) e
  `setBarOrientation(n, vertical, parent)` (recria a barra mantendo as acoes).
  Isto tambem resolve "adicionar uma hotbar e ela nao aparece" (as barras novas iam para
  paineis laterais escondidos).

## Padrao de janelas (item 4) — para todo sistema novo

Varredura feita abrindo no jogo, no layout livre, 26 janelas: os 9 analyzers, o painel de
analyzers, forge (dust/fusao/transferencia), prey, cyclopedia, store, wheel, imbuement tracker,
unjustified points, quest log, market, opcoes, outfit, skills, battle, VIP e lista de feiticos.
Mineracao, stash, imbuing e trade so abrem quando o servidor manda; usam os mesmos estilos base.

O que estava quebrado e foi corrigido:
- **Analyzers (XP Analyser etc.) e outras mini-janelas nao abriam**: elas entram nas colunas
  laterais, que ficam escondidas no layout livre; o ciclo que solta as janelas testava
  `isVisible()` (falso com o pai escondido). Agora testa `isExplicitlyVisible()`.
- **Nova hotbar nao aparecia**: resolvido pelas barras soltas (item 7).
- **Janela nova caia por cima do inventario** quando nao havia espaco livre: a busca de lugar
  usa no maximo 260 px de altura e, sem lugar, abre em cascata perto do centro.
- **Leitura nas janelas grandes** (opcoes, quest log, cyclopedia): texto direto no fundo
  translucido brigava com o mapa. Janelas modais agora tem corpo e titulo a 85%;
  mini-janelas continuam a 60% (titulo 80%).

Regras para o que vier depois:
1. **Use os estilos base, sem imagem propria**: `MainWindow`/`Window`/`NewWindow` para janelas
   modais (abrem no centro, ja translucidas a 85%), `MiniWindow` para paineis que ficam na tela
   (translucidas a 60%, arrastaveis, viram janela solta no layout livre). Nao ponha
   `image-source` nem `background-color` opaco no corpo; listas e caixas internas podem usar
   os frames do tema (`1pixel_down_frame` etc.).
2. **Mini-janela abre por `modules.game_apterislayout.addMiniWindow(janela)`**: no layout livre
   ela nasce solta num lugar vago (e a posicao fica salva por personagem); no classico vai para
   a coluna com espaco, como antes. Se usar o caminho antigo
   (`findContentPanelAvailable` + `addChild`), ainda funciona: o ciclo de 300 ms solta a janela.
3. **Nao ancore nada nas colunas laterais nem no rodape** (`gameRightPanel`, `bottomSplitter`...):
   no layout livre elas ficam escondidas. Para saber o modo: `modules.game_apterislayout.isFreeLayout()`.
4. **Textos em ingles, sempre com `tr('...')`**: o jogo e todo em ingles (`APTERIS_FIXED_LOCALE = 'en'` em `modules/client_locales/locales.lua`). A traducao em `data/locales/pt.lua` (cp1252) e opcional e so vale se o idioma fixo for desligado. Mensagens do servidor (scripts em `docker/apteris/scripts`) tambem em ingles.
5. Testar abrindo a janela logado no layout livre (tela cheia) e no classico.

## Lote 3 (ajustes do layout livre)

- **Janelas minimizadas**: reabrir uma janela pelo menu (ou pela hotkey) restaura o tamanho; antes um duplo-clique na barra de título durante o arrasto a deixava minimizada e parecia que "não abria" (hook `onOpen` em `track`).
- **Status**: barras de 16px com texto centralizado (`text-offset 0 0`), "Nível N — %" e "Ping | fps" sem cortes.
- **Minimapa**: HD e Centro ficam na coluna da direita, embaixo da rosa dos ventos.
- **Restaurar layout**: botão com ícone (`data/images/topbuttons/apteris_reset_layout.png`, gerado em `build_icons()`), primeiro da fileira, tooltip "Restaurar layout".
- **Zoom do mapa** (`ZOOM_LEVELS`, opção `apterisMapZoom` em Opções > Interface > HUD, e Ctrl+= / Ctrl+-):
  1. Muito perto e 2. Perto: preenchem a tela, no máximo 17 colunas (o que o servidor manda);
  3. Normal 15x11 (padrão) e 4. Longe 17x13: proporção clássica, centralizada, laterais com o fundo do tema.
  Mais longe que 17x13 depende do servidor (Map::maxClientViewportX/Y).
- **Arcos de vida/mana** (`game_healthcircle`): centro no sprite do personagem e distância proporcional ao tile, em qualquer zoom. Não usar `getTileRect` durante a entrada no jogo: derrubava o cliente.
- **Opções**: "Mostrar barras de status customizáveis" liga/desliga o contêiner de status (no clássico, a barra do topo). "Mostrar barras de status" (quadro da coluna lateral) some das Opções no layout livre. Ligar/desligar botões em Control Buttons ajusta a largura do contêiner de menus.

## Área visível 21x15 (servidor + cliente)

- Servidor (notebook, `~/apteris`, branch `apteris-viewport-21x15`): `MAP_MAX_CLIENT_VIEW_PORT_X/Y = 10/7` em `src/map/map_const.hpp`. O executável é compilado a partir do commit upstream da imagem em uso (`0dfb444c8`) com `docker/apteris/Dockerfile.viewport`, gerando a imagem `apteris/canary:viewport-21x15`, ativada por `CANARY_IMAGE` em `docker/.env`.
- Cliente: `viewport: 10 7` em `data/setup.otml` (alcance do mapa) e o 5º zoom "Mais longe (21x15)".
- **Cliente e servidor precisam mudar juntos**: um cliente com `8 6` num servidor `10 7` (ou o contrário) desenha o mapa quebrado.
- Voltar atrás: `CANARY_IMAGE=apteris/canary:backup-20261208` (ou restaurar `docker/.env.bak-20261208`), `docker compose -p otbr -f docker-compose.yml -f docker-compose.override.yml up -d --no-deps server`, e no cliente `viewport: 8 6`.
