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
- Neblina: efeito de partícula `apteris-fog` (`data/particles/apteris_fog.otps`),
  no lugar das bolinhas azuis/laranja.

## Testar no cliente

`deploy.ps1` copia os arquivos alterados para `D:\Games\Apteris\otclient` e guarda
os que estavam lá em `_backup_tema_<data>\` (para voltar, copie essa pasta por cima).

`theme_preview.lua` mostra o tema sem entrar no jogo: copie para a pasta do cliente e
acrescente ao `otclientrc.lua`:

```lua
THEME_PREVIEW_MODE = 'widgets' -- ou 'game', 'chars' (lista fictícia) ou 'nexttheme' (próximo fundo)
pcall(dofile, 'theme_preview.lua')
```
