#!/usr/bin/env python3
"""Gera o tema "Ferro e Brasa" do cliente Apteris (OTClient).

Tudo e gerado a partir dos arquivos ORIGINAIS guardados no git (commit BASE_REF),
entao o script pode ser rodado quantas vezes for preciso: o resultado e sempre o mesmo.

    python tools/theme/ferro_brasa/build_theme.py            # gera tudo
    python tools/theme/ferro_brasa/build_theme.py --only images|fonts|otui
    python tools/theme/ferro_brasa/build_theme.py --restore  # volta os arquivos tocados ao original

Requer: Python 3.10+, Pillow, git no PATH. Rodar de qualquer pasta do repo.

O que faz:
  1. Imagens de UI (data/images/ui/**, actionbar, etc.): mapa de gradiente por
     luminancia, do cinza para a paleta quente. Pixels coloridos (icones verdes,
     vermelhos...) ficam como estao. Geometria e 9-slice nao mudam.
  2. Retoques desenhados por cima: cantos arredondados e filete claro sob a
     barra de titulo das janelas; botoes, abas e botao "brasa" redesenhados.
  3. Fontes bitmap Cinzel (.otfont + .png) para titulos de janela.
  4. .otui (data/styles e modules): cores cinza de texto e fundo trocadas pela
     paleta, mais alguns ajustes pontuais (fonte e cor dos titulos, barra de
     progresso em brasa, botao principal em brasa).
"""
from __future__ import annotations

import argparse
import io
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

# Commit com a arte original (cinza) do cliente. Nao trocar por nome de branch:
# depois do merge a branch ja teria o tema aplicado.
BASE_REF = "5af813f23"

HERE = Path(__file__).resolve().parent
REPO = Path(subprocess.check_output(["git", "rev-parse", "--show-toplevel"], cwd=HERE, text=True).strip())

# ---------------------------------------------------------------- paleta
FUNDO = "#15110d"
PAINEL = "#1e1813"
INTERNA = "#100c09"
# bronze e filete da paleta original; nas bordas vao com metade da opacidade sobre o fundo
BORDA_BASE = "#8a6a3f"
FILETE_BASE = "#c9a063"
BRASA = "#e07a2e"
TEXTO = "#efe3cf"
TEXTO2 = "#b9a88d"
TITULO = "#f2d9a8"
VERDE = "#5b8f4e"


def hx(c: str) -> tuple[int, int, int]:
    c = c.lstrip("#")
    return int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16)


def mix(a: str, b: str, t: float) -> str:
    """Cor a com opacidade t sobre a cor b."""
    ca, cb = hx(a), hx(b)
    return "#%02x%02x%02x" % tuple(round(x * t + y * (1 - t)) for x, y in zip(ca, cb))


# bordas douradas com metade da opacidade (pedido do Gu): mais escuras e discretas
BORDA = mix(BORDA_BASE, FUNDO, 0.5)
FILETE = mix(FILETE_BASE, FUNDO, 0.5)


# luminancia original (0-255) -> cor do tema. Os cinzas do OTClient ficam assim:
# ~30-50 sombras/area interna, ~60-80 corpo das janelas, ~110-125 chanfro claro.
RAMP = [
    (0, "#060504"),
    (28, INTERNA),
    (46, FUNDO),
    (62, "#1b1511"),
    (74, PAINEL),
    (86, "#2a2119"),
    (98, "#5a4529"),
    (110, BORDA_BASE),
    (126, "#a2804c"),
    (150, FILETE_BASE),
    (200, "#e3cfa9"),
    (230, TEXTO),
    (255, "#fff8ec"),
]


def _build_lut(ramp) -> list[tuple[int, int, int]]:
    lut = []
    pts = [(v, hx(c)) for v, c in ramp]
    for l in range(256):
        for (v0, c0), (v1, c1) in zip(pts, pts[1:]):
            if v0 <= l <= v1:
                t = (l - v0) / (v1 - v0) if v1 > v0 else 0
                lut.append(tuple(round(a + (b - a) * t) for a, b in zip(c0, c1)))
                break
    return lut


LUT = _build_lut(RAMP)

# fundos definidos nos .otui (listas, faixas, realces): ficam sempre escuros,
# o bronze aparece so nas bordas das imagens.
BG_RAMP = [
    (0, "#060504"),
    (25, INTERNA),
    (45, FUNDO),
    (65, PAINEL),
    (90, "#2a2119"),
    (120, "#3d3022"),
    (160, "#55422b"),
    (210, "#7a5f3a"),
    (255, "#a08050"),
]
BG_LUT = _build_lut(BG_RAMP)


def map_grey(rgb: tuple[int, int, int]) -> tuple[int, int, int]:
    r, g, b = rgb
    return LUT[min(255, int(0.3 * r + 0.59 * g + 0.11 * b + 0.5))]


# ---------------------------------------------------------------- git helpers
def git_bytes(rel: str) -> bytes:
    return subprocess.check_output(["git", "show", f"{BASE_REF}:{rel}"], cwd=REPO)


def git_list(prefix: str) -> list[str]:
    out = subprocess.check_output(["git", "ls-tree", "-r", "--name-only", BASE_REF, prefix], cwd=REPO, text=True)
    return [l for l in out.splitlines() if l]


def orig_image(rel: str) -> Image.Image:
    return Image.open(io.BytesIO(git_bytes(rel))).convert("RGBA")


def save(img: Image.Image, rel: str) -> None:
    p = REPO / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    img.save(p, optimize=True)


# ---------------------------------------------------------------- 1. imagens
IMAGE_DIRS = [
    "data/images/ui",
    "data/images/game/actionbar",
    "data/images/game/combatmodes",
    "data/images/game/console",
    "data/images/inventory",
    "data/images/options",
    "data/images/optionstab",
    "data/images/topbuttons",
    "data/images/automap",
]
IMAGE_FILES = ["data/images/game/entergame/sort-button.png"]
# arte que nao deve ser recolorida (molduras de raridade, testes, previa de outfit)
IMAGE_SKIP = re.compile(r"(rarity_|/test/|/outfits/|getCoins|tibiaCoin|getpremium|miniStoreIcon|icon-premium|icon-nopremium)")

SAT_KEEP = 34  # acima disso o pixel e "colorido" e fica intacto
SAT_FULL = 14  # abaixo disso e cinza puro e e mapeado 100%


def recolor(img: Image.Image) -> Image.Image:
    px = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            sat = max(r, g, b) - min(r, g, b)
            if sat >= SAT_KEEP:
                continue
            nr, ng, nb = map_grey((r, g, b))
            if sat > SAT_FULL:
                t = (sat - SAT_FULL) / (SAT_KEEP - SAT_FULL)
                nr, ng, nb = (round(n + (o - n) * t) for n, o in zip((nr, ng, nb), (r, g, b)))
            px[x, y] = (nr, ng, nb, a)
    return img


def round_corners(img: Image.Image, top=True, bottom=True, box=None) -> None:
    """Arredonda levemente (2 px) os cantos de um retangulo dentro da imagem."""
    px = img.load()
    x0, y0, x1, y1 = box or (0, 0, img.width - 1, img.height - 1)
    corners = []
    if top:
        corners += [(x0, y0, 1, 1), (x1, y0, -1, 1)]
    if bottom:
        corners += [(x0, y1, 1, -1), (x1, y1, -1, -1)]
    for cx, cy, dx, dy in corners:
        px[cx, cy] = (0, 0, 0, 0)
        for ox, oy in ((dx, 0), (0, dy)):
            r, g, b, a = px[cx + ox, cy + oy]
            px[cx + ox, cy + oy] = (r, g, b, a // 2)
        # o pixel diagonal vira a borda de bronze, para fechar a curva
        r, g, b, a = px[cx + dx, cy + dy]
        br = hx(BORDA)
        px[cx + dx, cy + dy] = (*br, max(a, 200))


def title_row(img: Image.Image, lo=8, hi=32) -> int:
    """Linha escura que separa a barra de titulo do corpo (detectada na arte original)."""
    w = img.width
    cols = [w // 3, w // 2, 2 * w // 3]
    best, best_l = None, 999
    for y in range(lo, min(hi, img.height - 1)):
        l = sum(sum(img.getpixel((x, y))[:3]) for x in cols)
        nxt = sum(sum(img.getpixel((x, y + 1))[:3]) for x in cols)
        if l < best_l and nxt > l + 60:
            best, best_l = y, l
    return best


def window_frame(rel: str, filete=True, top=True, bottom=True) -> None:
    src = orig_image(rel)
    row = title_row(src) if filete else None
    img = recolor(src.copy())
    px = img.load()
    w, h = img.size
    if row is not None:
        fr = hx(FILETE)
        for x in range(2, w - 2):
            px[x, row] = (*fr, 255)
            px[x, row + 1] = (*hx(INTERNA), 255)
    # borda externa fina: 1 px bronze, 1 px escuro (em vez do chanfro de 2 px)
    br, dk = hx(BORDA), hx(INTERNA)
    for x in range(w):
        if top:
            px[x, 0] = (*br, 255)
            px[x, 1] = (*dk, 255)
        if bottom:
            px[x, h - 1] = (*br, 255)
    for y in range(h):
        px[0, y] = (*br, 255)
        px[w - 1, y] = (*br, 255)
        if px[1, y][3]:
            px[1, y] = (*dk, 255)
    round_corners(img, top=top, bottom=bottom)
    save(img, rel)


def vgrad(draw: ImageDraw.ImageDraw, box, c0, c1):
    x0, y0, x1, y1 = box
    c0, c1 = hx(c0), hx(c1)
    n = max(1, y1 - y0)
    for i, y in enumerate(range(y0, y1 + 1)):
        t = i / n
        draw.line([(x0, y), (x1, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(c0, c1)) + (255,))


def draw_button(w: int, h: int, state: str, radius=True) -> Image.Image:
    """state: idle | hover | pressed | on | brasa | brasa_pressed"""
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    styles = {
        "idle": ("#2c231a", "#1a1410", BORDA, "#3d3022"),
        "hover": ("#382c20", "#211a14", FILETE, "#4a3a28"),
        "pressed": ("#120e0b", "#1e1813", BORDA, None),
        "on": ("#2a1d12", "#1a120c", BRASA, "#5a3518"),
        "brasa": ("#c9692b", "#8a3f14", "#e07a2e", "#e89452"),
        "brasa_pressed": ("#7a3611", "#a9521b", "#e07a2e", None),
    }
    top, bot, border, hl = styles[state]
    vgrad(d, (1, 1, w - 2, h - 2), top, bot)
    d.rectangle((0, 0, w - 1, h - 1), outline=hx(border) + (255,))
    if hl:
        d.line([(1, 1), (w - 2, 1)], fill=hx(hl) + (255,))
    if radius:
        px = img.load()
        for cx, cy in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
            px[cx, cy] = (0, 0, 0, 0)
    return img


def stack(states, w, h, radius=True) -> Image.Image:
    out = Image.new("RGBA", (w, h * len(states)), (0, 0, 0, 0))
    for i, s in enumerate(states):
        out.paste(draw_button(w, h, s, radius), (0, i * h))
    return out


def build_images() -> None:
    files = [f for d in IMAGE_DIRS for f in git_list(d)] + IMAGE_FILES
    files = [f for f in files if f.lower().endswith(".png") and not IMAGE_SKIP.search(f)]
    for rel in files:
        save(recolor(orig_image(rel)), rel)
    print(f"  recoloridas: {len(files)} imagens")

    # janelas grandes e mini-janelas: borda fina de bronze + filete + cantos
    for rel in ["window", "window_new", "window-high", "popupwindow", "miniwindow"]:
        window_frame(f"data/images/ui/{rel}.png")
    window_frame("data/images/ui/miniwindow_header.png", filete=False, bottom=False)
    window_frame("data/images/ui/miniwindow_body.png", filete=False, top=False)
    window_frame("data/images/ui/window_headless.png", filete=False)

    # botoes: 43x20 (idle, pressed) e 22x23 (idle, hover/pressed, on)
    save(stack(["idle", "pressed"], 43, 20), "data/images/ui/buttons.png")
    save(stack(["brasa", "brasa_pressed"], 43, 20), "data/images/ui/buttons-brasa.png")
    save(stack(["idle", "hover", "pressed"], 22, 23), "data/images/ui/button.png")
    save(stack(["idle", "hover", "pressed"], 22, 23), "data/images/ui/button_rounded.png")
    save(stack(["idle", "hover", "on"], 22, 23), "data/images/ui/tabbutton_rounded.png")
    te = Image.new("RGBA", (32, 32), hx(INTERNA) + (255,))
    ImageDraw.Draw(te).rectangle((0, 0, 31, 31), outline=hx(BORDA) + (255,))
    save(te, "data/images/ui/textedit.png")
    print("  janelas, mini-janelas e botoes redesenhados")
    build_borders()
    build_login_assets()
    build_side_and_login_windows()
    build_icons()


# ---------------------------------------------------------------- 1b. janelas que ainda tinham arte cinza
# Pastas de imagens proprias dos modulos (Reward Wall, Store, Forge, Imbuing, Wheel,
# Proficiency, Blessing, Cyclopedia, analisadores...). So recolore arquivos que ainda
# estao iguais ao original: o que ja foi ajustado a mao fica como esta.
EXTRA_DIRS = [
    "modules/game_rewardwall/images",
    "modules/game_store/images",
    "modules/game_forge/images",
    "modules/game_imbuing/images",
    "modules/game_proficiency/images",
    "modules/game_blessing/images",
    "modules/game_cyclopedia/images",
    "data/images/game/analyzer",
    "data/images/game/imbuing",
    "data/images/game/wheel",
    "data/images/game/cyclopedia",
]
EXTRA_FILES = [
    "data/images/ui/outfits/minipanel.png",
    "data/images/game/prey/balanceBg.png",
    "data/images/game/prey/prey_biginactive.png",
    "data/images/game/topbar/proficiency-bg.png",
]


def veil(size=(32, 32)) -> Image.Image:
    """Veu de "indisponivel": uniforme e translucido (o xadrez meio opaco deixava o icone quase preto)."""
    return Image.new("RGBA", size, (34, 28, 22, 120))


def blocked(img: Image.Image) -> Image.Image:
    """Estado bloqueado: dessatura e deixa translucido, mantendo o desenho visivel."""
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            l = 0.3 * r + 0.59 * g + 0.11 * b
            px[x, y] = (int(l * 0.88 + r * 0.12), int(l * 0.86 + g * 0.12), int(l * 0.8 + b * 0.1), int(a * 0.68))
    return img


def build_extra() -> None:
    files = [f for d in EXTRA_DIRS for f in git_list(d)] + EXTRA_FILES
    files = [f for f in files if f.lower().endswith(".png")]
    done = 0
    for rel in files:
        cur = REPO / rel
        if not cur.exists() or cur.read_bytes() != git_bytes(rel):
            continue
        save(recolor(orig_image(rel)), rel)
        done += 1
    # veus de indisponivel
    save(veil(), "data/images/ui/ditherpattern.png")
    save(veil((66, 66)), "modules/game_rewardwall/images/ditherpattern.png")
    # prey bloqueado a partir das imagens normais
    pre = "data/images/game/prey/"
    save(blocked(orig_image(pre + "prey_reroll.png").crop((1, 0, 59, 45))), pre + "prey_reroll_blocked.png")
    save(blocked(orig_image(pre + "prey_select.png")), pre + "prey_select_blocked.png")
    save(blocked(orig_image(pre + "prey_choose.png").crop((1, 0, 45, 35))), pre + "prey_choose_blocked.png")
    print(f"  janelas com arte cinza recoloridas: {done} imagens")


def build_icons() -> None:
    """Icones proprios no estilo dos botoes do topo (claro com contorno escuro, 16x16)."""
    from PIL import ImageDraw
    S = 64
    claro, escuro = (255, 248, 236, 255), (6, 5, 4, 255)

    def reset_layout(draw, color, extra):
        # seta circular (restaurar), legivel em 16 px
        draw.arc((10 - extra // 2, 10 - extra // 2, 54 + extra // 2, 54 + extra // 2), 210, 500, fill=color, width=9 + extra)
        draw.polygon([(2 - extra, 18 - extra), (30 + extra, 22), (10, 44 + extra)], fill=color)
        draw.ellipse((27 - extra // 2, 27 - extra // 2, 37 + extra // 2, 37 + extra // 2), fill=color)

    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    reset_layout(d, escuro, 6)
    reset_layout(d, claro, 0)
    save(img.resize((16, 16), Image.LANCZOS), "data/images/topbuttons/apteris_reset_layout.png")
    print("  icone: restaurar layout")


def build_side_and_login_windows() -> None:
    # paineis laterais sem moldura propria: as mini-janelas ja trazem a delas, e dois paineis
    # encostados nao fazem linha dupla. Opaco, para o cliente nao deixar lixo de imagem.
    save(Image.new("RGBA", (16, 16), hx(PAINEL) + (255,)), "data/images/ui/apteris_side_panel.png")

    # janela da tela de login: a mesma moldura da janela comum, com o miolo translucido
    # (barra de titulo ~80%, corpo ~60%), para o fundo e o efeito aparecerem por tras.
    # O jogo inteiro segue a mesma estetica: todas as janelas e mini-janelas ficam assim.
    save(translucent("data/images/ui/window.png"), "data/images/ui/apteris_window_login.png")
    # janelas grandes (opcoes, cyclopedia, quest log...) escrevem texto direto no fundo:
    # corpo a 85% para o mapa passando por tras nao atrapalhar a leitura
    modal = {"title_alpha": 0.85, "body_alpha": 0.85}
    for rel, kw in [("window", modal), ("window_new", modal), ("window-high", modal), ("popupwindow", modal),
                    ("miniwindow", {}), ("miniwindow_header", {"title_only": True}),
                    ("miniwindow_body", {"body_only": True}), ("window_headless", {"body_only": True})]:
        path = f"data/images/ui/{rel}.png"
        save(translucent(path, **kw), path)
    print("  painel lateral sem moldura, janelas e mini-janelas translucidas")


def translucent(rel: str, title_only=False, body_only=False, title_alpha=0.8, body_alpha=0.6) -> Image.Image:
    """Janela ja desenhada pelo tema com o miolo translucido: titulo 80%, corpo 60%
    (as janelas grandes, com texto direto no fundo, usam um corpo mais firme).
    Contorno de 1 px e o filete continuam firmes."""
    img = Image.open(REPO / rel).convert("RGBA")
    row = None if (title_only or body_only) else title_row(orig_image(rel))
    px = img.load()
    w, h = img.size
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            r, g, b, a = px[x, y]
            if not a or x == 1 or x == w - 2:
                continue
            if row is not None and y in (row, row + 1):
                continue
            if (not body_only and y == 1) or (not title_only and y == h - 2):
                continue
            title = title_only or (row is not None and y < row)
            px[x, y] = (r, g, b, round(a * (title_alpha if title else body_alpha)))
    return img


# ---------------------------------------------------------------- 2b. bordas completas
# Decisao: borda, nao sombra. Molduras com chanfro (claro de um lado, escuro do outro)
# viram 1 px de bronze em volta + o resto da espessura no tom do miolo.
# (arquivo, espessura do chanfro original, altura de cada estado numa folha de estados ou None)
FRAMES = [
    ("1pixel-down-frame", 1, None), ("1pixel_down_frame", 1, None),
    ("2pixel-up-frame-borderimage", 2, None), ("2pixel_up_frame_borderimage", 2, None),
    ("2pixel_up_frame_borderimage_dark", 2, None), ("2pixel_up_frame_borderimage_dark_reversed", 2, None),
    ("t2pixel-up-frame-borderimage", 2, None), ("t2pixel-up-frame-borderimage_2", 2, None),
    ("3pixel-frame-borderimage", 3, None), ("3pixel_frame_borderimage", 3, None),
    ("widget-borderimage", 3, None), ("widget_border", 2, None),
    ("panel_flat", 1, None), ("panel_lightflat", 1, None), ("menubox", 1, None),
    ("panel_side", 1, None), ("panel_top", 2, None),
    ("combobox_square", 1, 20), ("combobox_new", 1, 20), ("combobox_rounded", 1, 23),
]
# linhas soltas usadas para montar molduras de campos (TextQtEdit): todas em bronze
LINES = ["vertical_line_dark", "vertical_line_bright", "horizontal_line_dark", "horizontal_line_bright"]


def flat_frame(img: Image.Image, k: int, box) -> None:
    px = img.load()
    x0, y0, x1, y1 = box
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    fill = px[cx, cy]
    for r in range(k):
        col = hx(BORDA) if r == 0 else fill[:3]
        for x in range(x0 + r, x1 - r + 1):
            for y in (y0 + r, y1 - r):
                if px[x, y][3]:
                    px[x, y] = (*col, 255)
        for y in range(y0 + r, y1 - r + 1):
            for x in (x0 + r, x1 - r):
                if px[x, y][3]:
                    px[x, y] = (*col, 255)


def build_borders() -> None:
    for name, k, cell in FRAMES:
        rel = f"data/images/ui/{name}.png"
        img = Image.open(REPO / rel).convert("RGBA")
        w, h = img.size
        boxes = [(0, y, w - 1, y + cell - 1) for y in range(0, h - cell + 1, cell)] if cell else [(0, 0, w - 1, h - 1)]
        for box in boxes:
            flat_frame(img, k, box)
        save(img, rel)
    for name in LINES:
        rel = f"data/images/ui/{name}.png"
        img = Image.open(REPO / rel).convert("RGBA")
        img.paste(Image.new("RGBA", img.size, hx(BORDA) + (255,)), (0, 0), img)
        save(img, rel)

    # trilho das barras de vida e mana: miolo escuro + borda de bronze (sem a caixa azulada)
    tr = Image.new("RGBA", (94, 11), (0, 0, 0, 0))
    d = ImageDraw.Draw(tr)
    d.rectangle((0, 0, 93, 10), fill=hx(INTERNA) + (255,), outline=hx(BORDA) + (255,))
    p = tr.load()
    for c in ((0, 0), (93, 0), (0, 10), (93, 10)):
        p[c] = (0, 0, 0, 0)
    save(tr, "data/images/healthmana/hitpoints_manapoints_bar_border.png")

    # fundo da barra de atalhos: OPACO, na cor do painel (fica igual ao redor). Transparente
    # nao serve: o cliente nao repinta o que esta atras e sobra lixo de imagem ao abrir/fechar
    # paineis (pedacos do mapa, restos de tooltip).
    for name in ["actionbar_background-light", "actionbar_background"]:
        rel = f"data/images/ui/actionbar/{name}.png"
        w, h = Image.open(REPO / rel).size
        save(Image.new("RGBA", (w, h), hx(PAINEL) + (255,)), rel)
    print(f"  bordas completas: {len(FRAMES)} molduras, {len(LINES)} linhas, barras de vida/mana, barra de atalhos")


# ---------------------------------------------------------------- 2c. tela de login
LOGIN_SRC = HERE / "source"
LOGIN_OUT = "data/images/background/apteris"


def build_login_assets() -> None:
    # logo: arte em fundo preto -> preto vira transparencia, recorta e reduz
    logo = Image.open(LOGIN_SRC / "logoapteris.png").convert("RGB")
    r, g, b = logo.split()
    brightest = ImageChops.lighter(ImageChops.lighter(r, g), b)
    alpha = Image.eval(brightest, lambda v: 0 if v < 12 else min(255, (v - 12) * 5))
    logo = logo.convert("RGBA")
    logo.putalpha(alpha)
    logo = logo.crop(alpha.getbbox())
    logo.thumbnail((900, 900), Image.LANCZOS)
    save(logo, f"{LOGIN_OUT}/logo.png")

    # setas laterais (3 estados empilhados: normal, passando o mouse, clicando)
    w, h = 40, 72
    sheet = Image.new("RGBA", (w, h * 3), (0, 0, 0, 0))
    for i, (fill, line) in enumerate([("#15110dc0", BORDA), ("#1e1813e0", FILETE), ("#100c09f0", BRASA)]):
        cell = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(cell)
        fc = hx(fill[:7]) + (int(fill[7:], 16),)
        d.rounded_rectangle((0, 0, w - 1, h - 1), radius=4, fill=fc, outline=hx(line) + (255,))
        pts = [(26, 18), (13, 36), (26, 54)]
        d.line(pts, fill=hx(line) + (255,), width=4, joint="curve")
        sheet.paste(cell, (0, i * h))
    save(sheet, f"{LOGIN_OUT}/arrow-left.png")
    save(sheet.transpose(Image.FLIP_LEFT_RIGHT), f"{LOGIN_OUT}/arrow-right.png")

    # textura da neblina: nuvem macia, branca (a cor vem do efeito de particula)
    import random
    rnd = random.Random(7)
    fw, fh = 256, 128
    fog = Image.new("L", (fw, fh), 0)
    d = ImageDraw.Draw(fog)
    for _ in range(60):
        cx, cy = rnd.gauss(fw / 2, fw / 6), rnd.gauss(fh / 2, fh / 7)
        rx, ry = rnd.uniform(18, 48), rnd.uniform(12, 30)
        d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=min(255, fog.getpixel((int(max(0, min(fw - 1, cx))), int(max(0, min(fh - 1, cy))))) + 40))
    from PIL import ImageFilter
    fog = fog.filter(ImageFilter.GaussianBlur(14))
    # ruido de baixa frequencia para a nuvem nao ficar lisa demais
    noise = Image.new("L", (16, 8))
    noise.putdata([rnd.randint(90, 255) for _ in range(16 * 8)])
    noise = noise.resize((fw, fh), Image.BICUBIC).filter(ImageFilter.GaussianBlur(6))
    fog = ImageChops.multiply(fog, noise)
    fog = Image.eval(fog, lambda v: min(255, int(v * 1.6)))
    # some nas bordas para nao aparecer o retangulo
    mask = Image.new("L", (fw, fh), 0)
    ImageDraw.Draw(mask).ellipse((10, 8, fw - 10, fh - 8), fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(16))
    fog = ImageChops.multiply(fog, mask)
    tex = Image.new("RGBA", (fw, fh), (255, 255, 255, 0))
    tex.putalpha(fog)
    save(tex, "data/particles/apteris_fog.png")
    (REPO / "data/particles/apteris_fog.otps").write_text(FOG_OTPS, encoding="utf-8")

    # ponto macio branco (faisca, floco de neve, risco de vento); a cor vem do efeito
    ds = 32
    dot = Image.new("L", (ds, ds), 0)
    for y in range(ds):
        for x in range(ds):
            r = (((x + 0.5 - ds / 2) ** 2 + (y + 0.5 - ds / 2) ** 2) ** 0.5) / (ds / 2)
            dot.putpixel((x, y), int(255 * max(0.0, 1 - r) ** 1.8))
    dtex = Image.new("RGBA", (ds, ds), (255, 255, 255, 0))
    dtex.putalpha(dot)
    save(dtex, "data/particles/apteris_dot.png")
    for name, text in EFFECT_FILES.items():
        (REPO / f"data/particles/{name}.otps").write_text(text, encoding="utf-8")
    print("  tela de login: logo, setas, neblina, faiscas, neve, nevoa verde")


# Neblina: nuvens grandes e quase transparentes, atravessando a tela devagar da esquerda
# para a direita. Cada emissor cobre uma faixa da tela; ao iniciar ja nascem espalhadas.
FOG_OTPS = """Particle
  name: apteris_fog_big
  min-duration: 55
  max-duration: 80
  min-position-radius: 0
  max-position-radius: 2200
  min-position-angle: -4
  max-position-angle: 4
  min-velocity: 10
  max-velocity: 22
  min-velocity-angle: -3
  max-velocity-angle: 3
  acceleration: 0
  colors: #d9cdb800 #d9cdb842 #cfc2ab38 #d9cdb800
  colors-stops: 0 0.2 0.8 1
  size: 760 380
  random-size-multiplier: 0.7 1.3
  texture: /particles/apteris_fog
  composition-mode: normal

Particle
  name: apteris_fog_low
  min-duration: 40
  max-duration: 60
  min-position-radius: 0
  max-position-radius: 2200
  min-position-angle: -3
  max-position-angle: 3
  min-velocity: 18
  max-velocity: 34
  min-velocity-angle: -2
  max-velocity-angle: 2
  acceleration: 0
  colors: #c8bba400 #c8bba44c #c8bba400
  colors-stops: 0 0.5 1
  size: 900 300
  random-size-multiplier: 0.8 1.2
  texture: /particles/apteris_fog
  composition-mode: normal

Effect
  name: apteris-fog
  description: Neblina suave da tela de login do Apteris

  System
    position: 0 0

    Emitter
      position: -500 150
      burst-rate: 0.35
      burst-count: 1
      particle-type: apteris_fog_big

    Emitter
      position: -500 450
      burst-rate: 0.35
      burst-count: 1
      particle-type: apteris_fog_big

    Emitter
      position: -500 800
      burst-rate: 0.35
      burst-count: 1
      particle-type: apteris_fog_big

    Emitter
      position: -600 1150
      burst-rate: 0.3
      burst-count: 1
      particle-type: apteris_fog_big

    Emitter
      position: -600 650
      burst-rate: 0.25
      burst-count: 1
      particle-type: apteris_fog_low

    Emitter
      position: -600 1000
      burst-rate: 0.3
      burst-count: 1
      particle-type: apteris_fog_low
"""


# Efeitos proprios de cada fundo de login (loginthemes.lua liga o efeito junto com o fundo).
# Angulos em graus. Velocidade e aceleracao: 0 = direita, 90 = cima, 270 = baixo (o cliente inverte o y
# do movimento). Posicao de nascimento no emissor: 0 = direita, 90 = baixo (y da tela).
def _particle(name: str, **f: str) -> str:
    lines = [f"Particle\n  name: {name}"]
    lines += [f"  {k.replace('_', '-')}: {v}" for k, v in f.items()]
    return "\n".join(lines) + "\n"


def _effect(name: str, desc: str, emitters: list[tuple[str, str, float, int]]) -> str:
    out = f"Effect\n  name: {name}\n  description: {desc}\n\n  System\n    position: 0 0\n"
    for ptype, pos, rate, count in emitters:
        out += (f"\n    Emitter\n      position: {pos}\n      burst-rate: {rate}\n"
                f"      burst-count: {count}\n      particle-type: {ptype}\n")
    return out


# faiscas e brasas subindo (fundo do dragao). Composicao normal: o modo "addition" deste
# cliente deixa as particulas azuladas.
EMBERS_OTPS = "\n".join([
    _particle("apteris_ember", min_duration="4", max_duration="8",
              min_position_radius="0", max_position_radius="2100", position_angle="0",
              min_velocity="45", max_velocity="110", min_velocity_angle="70", max_velocity_angle="110",
              min_acceleration="4", max_acceleration="16", min_acceleration_angle="60", max_acceleration_angle="120",
              colors="#ffd88000 #ffe08cff #ffb040f0 #f06a24c0 #80200000", colors_stops="0 0.05 0.45 0.8 1",
              size="11 11", random_size_multiplier="0.5 1.5",
              texture="/particles/apteris_dot", composition_mode="normal"),
    _particle("apteris_ember_glow", min_duration="5", max_duration="9",
              min_position_radius="0", max_position_radius="2100", position_angle="0",
              min_velocity="25", max_velocity="60", min_velocity_angle="75", max_velocity_angle="105",
              colors="#ff9a3c00 #ff9a3c70 #e0602040 #80200000", colors_stops="0 0.15 0.7 1",
              size="22 22", random_size_multiplier="0.7 1.4",
              texture="/particles/apteris_dot", composition_mode="normal"),
    _effect("apteris-embers", "Faiscas e brasas subindo (fundo do dragao)", [
        ("apteris_ember", "-100 200", 8, 1),
        ("apteris_ember", "-100 350", 8, 1),
        ("apteris_ember", "-100 500", 8, 1),
        ("apteris_ember", "-100 650", 8, 1),
        ("apteris_ember", "-100 800", 8, 1),
        ("apteris_ember", "-100 950", 8, 1),
        ("apteris_ember", "-100 1100", 8, 1),
        ("apteris_ember_glow", "-100 300", 1.5, 1),
        ("apteris_ember_glow", "-100 550", 1.5, 1),
        ("apteris_ember_glow", "-100 800", 1.5, 1),
        ("apteris_ember_glow", "-100 1050", 1.5, 1),
    ]),
])

# neve caindo em diagonal com vento (fundo dos lobos), e a rajada que passa de tempos em tempos
SNOW_OTPS = "\n".join([
    _particle("apteris_snow", min_duration="10", max_duration="16",
              min_position_radius="0", max_position_radius="2700", position_angle="0",
              min_velocity="60", max_velocity="120", min_velocity_angle="282", max_velocity_angle="302", acceleration="0",
              colors="#ffffff00 #f8faffff #eef3faf0 #ffffff00", colors_stops="0 0.06 0.85 1",
              size="10 10", random_size_multiplier="0.45 1.3",
              texture="/particles/apteris_dot", composition_mode="normal"),
    _particle("apteris_snow_side", min_duration="10", max_duration="16",
              min_position_radius="0", max_position_radius="1300", position_angle="90",
              min_velocity="60", max_velocity="120", min_velocity_angle="315", max_velocity_angle="340", acceleration="0",
              colors="#ffffff00 #f8faffff #eef3faf0 #ffffff00", colors_stops="0 0.06 0.85 1",
              size="10 10", random_size_multiplier="0.45 1.3",
              texture="/particles/apteris_dot", composition_mode="normal"),
    # rajada: muitos flocos rapidos de uma vez, quase na horizontal
    _particle("apteris_snow_gust", min_duration="3", max_duration="5",
              min_position_radius="0", max_position_radius="1300", position_angle="90",
              min_velocity="380", max_velocity="560", min_velocity_angle="338", max_velocity_angle="354", acceleration="0",
              colors="#ffffff00 #f6f9ffe0 #ffffff00", colors_stops="0 0.15 1",
              size="9 8", random_size_multiplier="0.6 1.3",
              texture="/particles/apteris_dot", composition_mode="normal"),
    _particle("apteris_snow_gust_top", min_duration="3", max_duration="5",
              min_position_radius="0", max_position_radius="1400", position_angle="0",
              min_velocity="380", max_velocity="560", min_velocity_angle="330", max_velocity_angle="345", acceleration="0",
              colors="#ffffff00 #f6f9ffe0 #ffffff00", colors_stops="0 0.15 1",
              size="9 8", random_size_multiplier="0.6 1.3",
              texture="/particles/apteris_dot", composition_mode="normal"),
    # riscos de vento junto com a rajada
    _particle("apteris_wind", min_duration="2.5", max_duration="3.5",
              min_position_radius="0", max_position_radius="1300", position_angle="90",
              min_velocity="650", max_velocity="850", min_velocity_angle="347", max_velocity_angle="351", acceleration="0",
              colors="#ffffff00 #ffffff66 #ffffff00", colors_stops="0 0.4 1",
              size="220 5", random_size_multiplier="0.6 1.3",
              texture="/particles/apteris_dot", composition_mode="normal"),
    _effect("apteris-snow", "Neve com vento (fundo dos lobos)", [
        ("apteris_snow", "-900 -40", 45, 1),
        ("apteris_snow_side", "-40 -40", 14, 1),
    ]),
    # rajada: efeito curto que loginthemes.lua soma por cima da neve de tempos em tempos
    # (emissores com duracao de ~2 s; depois o efeito acaba sozinho)
    """Effect
  name: apteris-snow-gust
  description: Rajada de vento com neve (fundo dos lobos)

  System
    position: 0 0

    Emitter
      position: -30 -60
      duration: 2
      burst-rate: 90
      burst-count: 1
      particle-type: apteris_snow_gust

    Emitter
      position: -400 -40
      duration: 2
      burst-rate: 55
      burst-count: 1
      particle-type: apteris_snow_gust_top

    Emitter
      position: -200 -40
      duration: 1.8
      burst-rate: 12
      burst-count: 1
      particle-type: apteris_wind
""",
])

# nevoa verde densa rolando devagar, mais forte embaixo (fundo do Hellhound)
GREENFOG_OTPS = "\n".join([
    _particle("apteris_greenfog_big", min_duration="50", max_duration="75",
              min_position_radius="0", max_position_radius="2300", min_position_angle="-4", max_position_angle="4",
              min_velocity="8", max_velocity="18", min_velocity_angle="-3", max_velocity_angle="3", acceleration="0",
              colors="#4f9a3e00 #5fae4a4c #4a8a3a44 #4f9a3e00", colors_stops="0 0.2 0.8 1",
              size="780 360", random_size_multiplier="0.7 1.3",
              texture="/particles/apteris_fog", composition_mode="normal"),
    _particle("apteris_greenfog_back", min_duration="50", max_duration="75",
              min_position_radius="0", max_position_radius="2300", min_position_angle="176", max_position_angle="184",
              min_velocity="6", max_velocity="14", min_velocity_angle="177", max_velocity_angle="183", acceleration="0",
              colors="#3f8a3400 #4c9c3e50 #3f8a3400", colors_stops="0 0.5 1",
              size="900 320", random_size_multiplier="0.8 1.2",
              texture="/particles/apteris_fog", composition_mode="normal"),
    _effect("apteris-greenfog", "Nevoa verde rolando devagar (fundo do Hellhound)", [
        ("apteris_greenfog_big", "-500 520", 0.3, 1),
        ("apteris_greenfog_big", "-500 820", 0.4, 1),
        ("apteris_greenfog_big", "-600 1100", 0.45, 1),
        ("apteris_greenfog_back", "2400 950", 0.35, 1),
        ("apteris_greenfog_back", "2400 680", 0.25, 1),
    ]),
])

EFFECT_FILES = {"apteris_embers": EMBERS_OTPS, "apteris_snow": SNOW_OTPS, "apteris_greenfog": GREENFOG_OTPS}


# ---------------------------------------------------------------- 3. fontes
FONT_TTF = HERE / "fonts" / "Cinzel[wght].ttf"
# (nome, tamanho em px, peso da fonte variavel)
FONTS = [("cinzel-bold-12px", 12, 700), ("cinzel-bold-14px", 14, 700)]


def build_font(name: str, size: int, weight: int) -> None:
    font = ImageFont.truetype(str(FONT_TTF), size)
    try:
        font.set_variation_by_axes([weight])
    except Exception:
        pass
    chars = [bytes([c]).decode("cp1252", errors="replace") for c in range(32, 256)]
    asc, desc = font.getmetrics()
    cell_h = asc + desc + 1
    cell_w = max(font.getbbox(ch)[2] for ch in chars if ch != "�") + 2
    cols = 16
    rows = (len(chars) + cols - 1) // cols
    img = Image.new("RGBA", (cell_w * cols, cell_h * rows), (255, 255, 255, 0))
    for i, ch in enumerate(chars):
        if ch in ("�", " ") or not ch.isprintable():
            continue
        glyph = Image.new("L", (cell_w, cell_h), 0)
        ImageDraw.Draw(glyph).text((0, 0), ch, font=font, fill=255)
        # endurece um pouco o antialias: fica mais nitido em tamanho pequeno
        glyph = glyph.point(lambda v: 0 if v < 40 else min(255, int(v * 1.25)))
        cx, cy = (i % cols) * cell_w, (i // cols) * cell_h
        white = Image.new("RGBA", (cell_w, cell_h), (255, 255, 255, 0))
        white.putalpha(glyph)
        img.alpha_composite(white, (cx, cy))
    out = REPO / "data/fonts/otfont"
    img.save(out / f"{name}.png", optimize=True)
    space = max(3, size // 3)
    (out / f"{name}.otfont").write_text(
        "Font\n"
        f"  name: {name}\n"
        f"  texture: {name}\n"
        f"  height: {cell_h}\n"
        f"  glyph-size: {cell_w} {cell_h}\n"
        f"  space-width: {space}\n"
        "  spacing: 1 0\n",
        encoding="utf-8",
    )
    print(f"  fonte {name}: celula {cell_w}x{cell_h}")


def build_fonts() -> None:
    for n, s, wgt in FONTS:
        build_font(n, s, wgt)


# ---------------------------------------------------------------- 4. otui
OTUI_DIRS = ["data/styles", "modules"]
HEX = re.compile(r"#([0-9a-fA-F]{6})([0-9a-fA-F]{2})?\b")
PROP = re.compile(r"^(\s*)([&\w.-]+)(\s*:\s*)(.*)$")
GREY_TOL = 12


def text_color(l: int) -> str:
    if l >= 200:
        return TEXTO
    if l >= 170:
        return "#d9c9ad"
    if l >= 130:
        return TEXTO2
    if l >= 95:
        return "#8c7a61"
    if l >= 60:
        return "#5e5040"
    return "#3a3027"


def swap_hex(m: re.Match, prop: str) -> str:
    rgb = hx(m.group(1))
    if max(rgb) - min(rgb) > GREY_TOL:
        return m.group(0)
    l = int(0.3 * rgb[0] + 0.59 * rgb[1] + 0.11 * rgb[2])
    if prop.startswith("&"):  # variaveis de 0-vars.otui
        prop = "background-color" if "textlist" in prop else "color"
    if prop in ("color", "text-color", "placeholder-color"):
        if l < 8:  # preto puro continua preto (sombras, contornos)
            return m.group(0)
        new = text_color(l)
    elif prop.startswith("border-color"):
        # borda, nao sombra: todo contorno cinza/preto vira bronze (os claros, filete)
        new = FILETE if l >= 150 else BORDA
        return new + (m.group(2) or "")
    elif prop in ("background-color", "selection-background-color"):
        if l < 8:
            return m.group(0)
        new = "#%02x%02x%02x" % BG_LUT[l]
    else:  # image-color, icon-color... sao multiplicadores: nao mexe
        return m.group(0)
    return new + (m.group(2) or "")


LUA_CALL = re.compile(r"(set(?:Background|Border|Image|Icon)?Color)\((['\"])(#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?)\2\)")
LUA_PROP = {"setColor": "color", "setBackgroundColor": "background-color", "setBorderColor": "border-color"}


def _lua_call(m: re.Match) -> str:
    prop = LUA_PROP.get(m.group(1))
    if not prop:
        return m.group(0)
    new = HEX.sub(lambda mm: swap_hex(mm, prop), m.group(3))
    return f"{m.group(1)}({m.group(2)}{new}{m.group(2)})"


def recolor_otui(text: str) -> str:
    out = []
    for line in text.splitlines(keepends=True):
        # trechos de Lua dentro do .otui (self:setBackgroundColor("#565656") etc.)
        line = LUA_CALL.sub(_lua_call, line)
        m = PROP.match(line.rstrip("\r\n"))
        if m and m.group(2).lower().startswith("border-color") and m.group(4).strip().lower() in ("black", "gray", "grey"):
            nl = line[len(line.rstrip("\r\n")):]
            line = m.group(1) + m.group(2) + m.group(3) + BORDA + nl
        elif m and "#" in m.group(4):
            prop = m.group(2).lower()
            val = HEX.sub(lambda mm: swap_hex(mm, prop), m.group(4))
            nl = line[len(line.rstrip("\r\n")):]
            line = m.group(1) + m.group(2) + m.group(3) + val + nl
        out.append(line)
    return "".join(out)


# ajustes pontuais: (arquivo, texto ORIGINAL, texto novo), aplicados antes da troca automatica de cores.
PATCHES = [
    # titulos das janelas em Cinzel, cor de titulo
    ("data/styles/10-windows.otui",
     "Window < UIWindow\n  font: verdana-11px-antialised\n  size: 200 200\n  opacity: 1\n  color: #dfdfdf\n  text-offset: 0 6",
     "Window < UIWindow\n  font: cinzel-bold-14px\n  size: 200 200\n  opacity: 1\n  color: " + TITULO + "\n  text-offset: 0 5"),
    ("data/styles/10-windows.otui",
     "NewWindow < UIWindow\n  font: Verdana Bold-11px\n  size: 200 200\n  color: #909090",
     "NewWindow < UIWindow\n  font: cinzel-bold-12px\n  size: 200 200\n  color: " + TITULO),
    # botao principal em brasa
    ("data/styles/10-buttons.otui",
     "TabButton < UIButton",
     "ButtonBrasa < Button\n  color: #fff4e6\n  image-source: /images/ui/buttons-brasa\n\n"
     "  $disabled:\n    color: #fff4e688\n\n"
     "TabButton < UIButton"),
    # barra de progresso padrao em brasa
    ("data/styles/10-progressbars.otui",
     "ProgressBar < UIProgressBar\n  height: 16\n  background-color: red",
     "ProgressBar < UIProgressBar\n  height: 16\n  background-color: " + BRASA),
    # mini-janela: filete claro sob a barra de titulo
    ("data/styles/30-miniwindow.otui",
     "    id: miniwindowHeaderBorder\n    anchors.top: miniwindowHeaderBevel.bottom\n    anchors.right: parent.right\n    anchors.left: parent.left\n    height: 1\n    margin-left: 3\n    margin-right: 3\n    background-color: #2a2a2a",
     "    id: miniwindowHeaderBorder\n    anchors.top: miniwindowHeaderBevel.bottom\n    anchors.right: parent.right\n    anchors.left: parent.left\n    height: 1\n    margin-left: 3\n    margin-right: 3\n    background-color: " + FILETE + "c0"),
]
PATCHES += [
    # listas: area interna escura com borda de bronze escuro
    ("data/styles/10-listboxes.otui",
     "TextList < UIScrollArea\n  layout: verticalBox\n  border-width: 1\n  border-color: #272727\n  background-color: #636363",
     "TextList < UIScrollArea\n  layout: verticalBox\n  border-width: 1\n  border-color: " + BORDA + "\n  background-color: " + INTERNA),
    ("data/styles/10-listboxes.otui",
     "HorizontalList < UIScrollArea\n  layout: horizontalBox\n  border-width: 1\n  border-color: #272727\n  background-color: #636363",
     "HorizontalList < UIScrollArea\n  layout: horizontalBox\n  border-width: 1\n  border-color: " + BORDA + "\n  background-color: " + INTERNA),
    ("data/styles/0-vars.otui", "&var-textlist-selected: #585858", "&var-textlist-selected: #4a3a26"),
]
EXTRA_PATCHES: list[tuple[str, str, str]] = [
    # etapa 3: tela de login e lista de personagens -> botao principal em brasa
    ("modules/client_entergame/entergame.otui",
     "  QtButton\n    !text: tr('Login')",
     "  ButtonBrasa\n    !text: tr('Login')"),
    ("modules/client_entergame/characterlist.otui",
     "  Button\n    id: buttonOk",
     "  ButtonBrasa\n    id: buttonOk"),
    ("modules/client_entergame/characterlist.otui",
     'self:setColor("#c0c0c0")',
     'self:setColor("' + TITULO + '")'),
    # personagem selecionado: realce de bronze
    ("modules/client_entergame/characterlist.otui",
     'self:setBackgroundColor("#696767")\n          self:setBorderWidth(1)\n          self:setBorderColor("#696767")',
     'self:setBackgroundColor("#4a3a26")\n          self:setBorderWidth(1)\n          self:setBorderColor("' + BORDA + '")'),
    # fundo da lista de personagens
    ("modules/client_entergame/characterlist.otui",
     'self:setBackgroundColor("#565656")',
     'self:setBackgroundColor("' + INTERNA + '")'),
    # linhas alternadas da lista de personagens (definidas no Lua)
    ("modules/client_entergame/characterlist.lua",
     "local oddRowColor = showAppearance and '#484848' or '#565656'",
     "local oddRowColor = showAppearance and '" + PAINEL + "' or '#221b15'"),
    ("modules/client_entergame/characterlist.lua",
     "local evenRowColor = showAppearance and '#414141' or '#4f4f4f'",
     "local evenRowColor = showAppearance and '" + FUNDO + "' or '" + INTERNA + "'"),
    # tela de login: neblina no lugar das particulas azuis/laranja, sem alternar efeitos
    # reference-pos 0 0: posicoes dos efeitos contadas do canto de cima a esquerda (o padrao e o centro)
    ("modules/client_background/background.otui", "    effect: background-effect",
     "    reference-pos: 0 0\n    effect: apteris-fog"),
    ("modules/client_background/background.otui", "  image-smooth: false", "  image-smooth: true"),
    ("modules/client_background/background.lua",
     "particlesWidget:setEffect('background-effect')", "particlesWidget:setEffect('apteris-fog')"),
    ("modules/client_background/background.lua",
     "particlesWidget:setEffect('background2-effect')", "particlesWidget:setEffect('apteris-fog')"),
    ("modules/client_background/background.lua",
     "        bgEffectEvent = scheduleEvent(switchEffect, timeLoopBackgroundEffect)",
     "        -- Apteris: a neblina roda continua; trocar o efeito reiniciaria as nuvens\n"
     "        -- bgEffectEvent = scheduleEvent(switchEffect, timeLoopBackgroundEffect)"),
    # some o letreiro "OTClient Redemption": o logo do Apteris fica no topo
    ("modules/client_bottommenu/bottommenu.otui",
     "    text: OTClient Redemption\n",
     "    text: OTClient Redemption\n    visible: false\n"),
    # tela de login limpa: o painel de baixo (dica, Event Schedule, Boosted Creature/Boss)
    # nasce escondido e continua escondido quando a tela de login volta
    ("modules/client_bottommenu/bottommenu.otui",
     "  id: bottomMenu\n  size: 1020 116\n",
     "  id: bottomMenu\n  size: 1020 116\n  visible: false\n"),
    ("modules/client_bottommenu/bottommenu.lua",
     "function show()\n    bottomMenu:show()\n    bottomMenu:raise()\n    bottomMenu:focus()\nend",
     "function show()\n    -- Apteris: painel de baixo fica escondido na tela de login\n    bottomMenu:hide()\nend"),
    # paineis laterais sem moldura (sem linha dupla com as mini-janelas e entre colunas)
    ("modules/game_interface/gameinterface.otui",
     "GameSidePanel < UIMiniWindowContainer\n  image-source: /images/ui/2pixel_up_frame_borderimage\n  image-border: 4\n",
     "GameSidePanel < UIMiniWindowContainer\n  image-source: /images/ui/apteris_side_panel\n  image-border: 0\n"),
    # tela de login translucida: janela de login, lista de personagens e caixas "Connecting"
    ("modules/client_entergame/entergame.otui",
     "EnterGameWindow < MainWindow\n",
     "EnterGameWindow < MainWindow\n  image-source: /images/ui/apteris_window_login\n"),
    ("modules/client_entergame/characterlist.otui",
     "MainWindow\n  id: charactersWindow\n",
     "MainWindow\n  id: charactersWindow\n  image-source: /images/ui/apteris_window_login\n"),
    ("modules/client_entergame/entergame.lua",
     "ALL:    loadBox = displayCancelBox(tr('Connecting'), tr('Your character list is being loaded. Please wait.'))\n",
     "    loadBox = displayCancelBox(tr('Connecting'), tr('Your character list is being loaded. Please wait.'))\n"
     "    loadBox:setImageSource('/images/ui/apteris_window_login')\n"),
    ("modules/client_entergame/entergame.lua",
     "        loadBox = displayCancelBox(tr('Please wait'), tr('Connecting to login server...'))\n",
     "        loadBox = displayCancelBox(tr('Please wait'), tr('Connecting to login server...'))\n"
     "        loadBox:setImageSource('/images/ui/apteris_window_login')\n"),
    ("modules/client_entergame/characterlist.lua",
     "    loadBox = displayCancelBox(tr('Please wait'), tr('Connecting to game server...'))\n",
     "    loadBox = displayCancelBox(tr('Please wait'), tr('Connecting to game server...'))\n"
     "    loadBox:setImageSource('/images/ui/apteris_window_login')\n"),
    # jogo em tela cheia: o mapa ocupa a janela toda e as janelas flutuam por cima
    ("data/setup.otml", "    extended-view-ui: false\n", "    extended-view-ui: true\n"),
    # chat e hotkeys soltos sobre o mapa (modulo game_apterislayout)
    ("modules/game_interface/interface.otmod", "    - game_mining\n", "    - game_mining\n    - game_apterislayout\n"),
    ("modules/game_minimap/minimap.lua", "ALL:setBorderColor('black')", "setBorderColor('alpha')"),
    ("modules/game_inventory/inventory.lua", "ALL:setBorderColor('black')", "setBorderColor('alpha')"),
    ("modules/game_healthinfo/healthinfo.lua", "ALL:setBorderColor('black')", "setBorderColor('alpha')"),
    # modulo novo com os fundos de login selecionaveis e o logo
    ("modules/client/client.otmod", "    - client_background\n", "    - client_background\n    - client_loginthemes\n"),
]


def apply_patches(rel: str, t: str, items: list[tuple[str, str]]) -> str:
    # texto antigo comecando com "ALL:" troca todas as ocorrencias; senao so a primeira
    for old, new in items:
        every = old.startswith("ALL:")
        old = old[4:] if every else old
        if old not in t:
            sys.exit(f"ERRO: ajuste nao encontrado em {rel}:\n{old[:80]}...")
        t = t.replace(old, new) if every else t.replace(old, new, 1)
    return t


def build_otui() -> None:
    files = [f for d in OTUI_DIRS for f in git_list(d) if f.endswith(".otui")]
    changed = 0
    texts: dict[str, str] = {}
    patches: dict[str, list[tuple[str, str]]] = {}
    for rel, old, new in PATCHES + EXTRA_PATCHES:
        patches.setdefault(rel, []).append((old, new))
    for rel in files:
        raw = git_bytes(rel).decode("utf-8", errors="surrogateescape")
        crlf = "\r\n" in raw
        t = raw.replace("\r\n", "\n")
        t = apply_patches(rel, t, patches.pop(rel, []))
        t = recolor_otui(t)
        if crlf:
            t = t.replace("\n", "\r\n")
        texts[rel] = t
        if t != raw:
            changed += 1
    # ajustes em .lua/.otmod (cores fixas no codigo, carga de modulos): so o ajuste, sem troca automatica
    for rel in [r for r in patches if not r.endswith(".otui")]:
        raw = git_bytes(rel).decode("utf-8", errors="surrogateescape")
        crlf = "\r\n" in raw
        t = raw.replace("\r\n", "\n")
        t = apply_patches(rel, t, patches.pop(rel))
        texts[rel] = t.replace("\n", "\r\n") if crlf else t
    if patches:
        sys.exit(f"ERRO: arquivos dos ajustes nao encontrados: {list(patches)}")
    for rel, t in texts.items():
        p = REPO / rel
        cur = p.read_bytes().decode("utf-8", errors="surrogateescape") if p.exists() else None
        if cur != t:
            p.write_bytes(t.encode("utf-8", errors="surrogateescape"))
    print(f"  otui: {changed} arquivos com cores trocadas, {len(PATCHES) + len(EXTRA_PATCHES)} ajustes")


def restore() -> None:
    subprocess.check_call(["git", "checkout", BASE_REF, "--", *IMAGE_DIRS, *IMAGE_FILES, *OTUI_DIRS,
                           "data/images/healthmana"], cwd=REPO)
    # (modules/client/client.otmod volta ao original, entao client_loginthemes deixa de carregar)
    for rel in ["data/particles/apteris_fog.png", "data/particles/apteris_fog.otps",
                "data/particles/apteris_dot.png", *[f"data/particles/{n}.otps" for n in EFFECT_FILES],
                f"{LOGIN_OUT}/logo.png", f"{LOGIN_OUT}/arrow-left.png", f"{LOGIN_OUT}/arrow-right.png"]:
        (REPO / rel).unlink(missing_ok=True)
    for n, _, _ in FONTS:
        for ext in (".png", ".otfont"):
            (REPO / "data/fonts/otfont" / f"{n}{ext}").unlink(missing_ok=True)
    (REPO / "data/images/ui/buttons-brasa.png").unlink(missing_ok=True)
    for n in ("apteris_side_panel", "apteris_window_login"):
        (REPO / f"data/images/ui/{n}.png").unlink(missing_ok=True)
    print("arquivos restaurados para", BASE_REF)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--only", choices=["images", "fonts", "otui", "extra"])
    ap.add_argument("--restore", action="store_true")
    a = ap.parse_args()
    if a.restore:
        return restore()
    if a.only in (None, "images"):
        print("imagens...")
        build_images()
    if a.only in (None, "images", "extra"):
        print("janelas com arte cinza...")
        build_extra()
    if a.only in (None, "fonts"):
        print("fontes...")
        build_fonts()
    if a.only in (None, "otui"):
        print("otui...")
        build_otui()


if __name__ == "__main__":
    main()
