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

from PIL import Image, ImageDraw, ImageFont

# Commit com a arte original (cinza) do cliente. Nao trocar por nome de branch:
# depois do merge a branch ja teria o tema aplicado.
BASE_REF = "5af813f23"

HERE = Path(__file__).resolve().parent
REPO = Path(subprocess.check_output(["git", "rev-parse", "--show-toplevel"], cwd=HERE, text=True).strip())

# ---------------------------------------------------------------- paleta
FUNDO = "#15110d"
PAINEL = "#1e1813"
INTERNA = "#100c09"
BORDA = "#8a6a3f"
FILETE = "#c9a063"
BRASA = "#e07a2e"
TEXTO = "#efe3cf"
TEXTO2 = "#b9a88d"
TITULO = "#f2d9a8"
VERDE = "#5b8f4e"


def hx(c: str) -> tuple[int, int, int]:
    c = c.lstrip("#")
    return int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16)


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
    (110, BORDA),
    (126, "#a2804c"),
    (150, FILETE),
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
    ImageDraw.Draw(te).rectangle((0, 0, 31, 31), outline=hx("#5a4529") + (255,))
    ImageDraw.Draw(te).line([(1, 31), (30, 31)], fill=hx(BORDA) + (255,))
    save(te, "data/images/ui/textedit.png")
    print("  janelas, mini-janelas e botoes redesenhados")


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
    elif prop in ("background-color", "selection-background-color","border-color", "border-color-top", "border-color-bottom",
                  "border-color-left", "border-color-right"):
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
        if m and "#" in m.group(4):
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
     "TextList < UIScrollArea\n  layout: verticalBox\n  border-width: 1\n  border-color: #4a3a26\n  background-color: " + INTERNA),
    ("data/styles/10-listboxes.otui",
     "HorizontalList < UIScrollArea\n  layout: horizontalBox\n  border-width: 1\n  border-color: #272727\n  background-color: #636363",
     "HorizontalList < UIScrollArea\n  layout: horizontalBox\n  border-width: 1\n  border-color: #4a3a26\n  background-color: " + INTERNA),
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
]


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
        for old, new in patches.pop(rel, []):
            if old not in t:
                sys.exit(f"ERRO: ajuste nao encontrado em {rel}:\n{old[:80]}...")
            t = t.replace(old, new, 1)
        t = recolor_otui(t)
        if crlf:
            t = t.replace("\n", "\r\n")
        texts[rel] = t
        if t != raw:
            changed += 1
    # ajustes em arquivos .lua (cores fixas no codigo): so o ajuste, sem troca automatica
    for rel in [r for r in patches if r.endswith(".lua")]:
        raw = git_bytes(rel).decode("utf-8", errors="surrogateescape")
        crlf = "\r\n" in raw
        t = raw.replace("\r\n", "\n")
        for old, new in patches.pop(rel):
            if old not in t:
                sys.exit(f"ERRO: ajuste nao encontrado em {rel}:\n{old[:80]}...")
            t = t.replace(old, new, 1)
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
    subprocess.check_call(["git", "checkout", BASE_REF, "--", *IMAGE_DIRS, *IMAGE_FILES, *OTUI_DIRS], cwd=REPO)
    for n, _, _ in FONTS:
        for ext in (".png", ".otfont"):
            (REPO / "data/fonts/otfont" / f"{n}{ext}").unlink(missing_ok=True)
    (REPO / "data/images/ui/buttons-brasa.png").unlink(missing_ok=True)
    print("arquivos restaurados para", BASE_REF)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--only", choices=["images", "fonts", "otui"])
    ap.add_argument("--restore", action="store_true")
    a = ap.parse_args()
    if a.restore:
        return restore()
    if a.only in (None, "images"):
        print("imagens...")
        build_images()
    if a.only in (None, "fonts"):
        print("fontes...")
        build_fonts()
    if a.only in (None, "otui"):
        print("otui...")
        build_otui()


if __name__ == "__main__":
    main()
