#!/usr/bin/env python3
"""Fontes e arte da tela de login / selecao de personagem do Apteris.

Uso: python tools/theme/ferro_brasa/build_login.py

Fontes (data/fonts/otfont):
  apteris-runic-N  titulos e botoes: Cinzel (OFL, fonts/OFL.txt) modificada, com losangos
                   "gravados" no O/Q e nas barras do A/E/F/H. So maiusculas.
  apteris-text-N   texto corrido e campos: Noto Sans (OFL, lida do Windows).
Nas runicas N e a altura da maiuscula em px (inteira, para o topo e a base cairem em pixel cheio) e a
celula tem a mesma folga em cima e embaixo: text-align: center centraliza sem text-offset.

Arte (data/images/ui): campos e botoes no tamanho exato em que aparecem (1:1, sem reescala).
"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
FONTS = REPO / "data/fonts/otfont"
UI = REPO / "data/images/ui"
CINZEL = HERE / "fonts" / "Cinzel[wght].ttf"
NOTO = Path("C:/Windows/Fonts/NotoSans-Regular.ttf")
NOTO_BOLD = Path("C:/Windows/Fonts/NotoSans-Bold.ttf")
SS = 8  # sobreamostragem


# ------------------------------------------------------------------ fontes
def open_font(path, size, weight=None):
    f = ImageFont.truetype(str(path), size)
    if weight:
        f.set_variation_by_axes([weight])
    return f


def cap_box(f):
    return f.getbbox("H", anchor="ls")  # (l, topo negativo, r, base)


def font_for_cap(path, cap_px, weight=None):
    """maior corpo cuja maiuscula tem cap_px de altura"""
    size = cap_px
    while -cap_box(open_font(path, size, weight))[1] < cap_px:
        size += 1
    return open_font(path, size, weight)


def engrave(d, ch, f, ox, base, cap):
    """losangos: no miolo do O/Q e nas barras do A/E/F/H"""
    l, t, r, b = f.getbbox(ch, anchor="ls")
    cx = ox + (l + r) / 2
    if ch in "OQ":
        y, rx, ry = base - cap * 0.5, cap * 0.13, cap * 0.2
    elif ch == "H":
        y, rx, ry = base - cap * 0.52, cap * 0.16, cap * 0.2
    elif ch in "EF":
        cx, y, rx, ry = ox + l + (r - l) * 0.58, base - cap * 0.52, cap * 0.13, cap * 0.2
    elif ch == "A":
        y, rx, ry = base - cap * 0.3, cap * 0.14, cap * 0.18
    else:
        return
    d.polygon([(cx - rx, y), (cx, y - ry), (cx + rx, y), (cx, y + ry)], fill=255)


def write_font(name, path, cap, spacing, weight=None, runic=False, dots=False):
    f = font_for_cap(path, cap * SS, weight)
    real_cap = -cap_box(f)[1]
    asc, desc = f.getmetrics()
    chars = [bytes([c]).decode("cp1252", errors="replace") for c in range(32, 256)]
    # folga igual acima e abaixo da maiuscula (cabe acento e descendente)
    pad = -(-max(desc, asc - real_cap) // SS)
    pad = min(pad, int(cap * 0.62) + 1)
    cell_h = cap + pad * 2
    cell_w = -(-int(max(f.getlength(c) for c in chars)) // SS) + 4
    cols = 16
    sheet = Image.new("RGBA", (cell_w * cols, cell_h * 14), (255, 255, 255, 0))
    base = (pad + cap) * SS
    for i, ch in enumerate(chars):
        if ch in "\ufffd " or not ch.isprintable():
            continue
        big = Image.new("L", (cell_w * SS, cell_h * SS), 0)
        d = ImageDraw.Draw(big)
        if dots and ch == "*":  # senha escondida: bolinha no meio da linha, nao asterisco no alto
            ch = "\u2022"
        l = f.getbbox(ch, anchor="ls")[0]
        ox = max(0, -l)
        d.text((ox, base), ch, font=f, fill=255, anchor="ls")
        if runic:
            engrave(d, ch, f, ox, base, real_cap)
        g = big.resize((cell_w, cell_h), Image.BOX)
        g = g.point(lambda v: min(255, round(v * 1.12)) if v > 6 else 0)
        adv = max(1, round((ox + f.getlength(ch)) / SS))
        # largura do glifo no cliente = ultima coluna com alfa > 0: marca o avanco real
        if adv <= cell_w and not any(g.getpixel((x, y)) for x in range(adv - 1, cell_w) for y in range(cell_h)):
            g.putpixel((adv - 1, cell_h - 1), 1)
        cell = Image.new("RGBA", (cell_w, cell_h), (255, 255, 255, 0))
        cell.putalpha(g)
        sheet.paste(cell, ((i % cols) * cell_w, (i // cols) * cell_h))
    sheet.save(FONTS / f"{name}.png", optimize=True)
    space = round(f.getlength(" ") / SS) + spacing
    (FONTS / f"{name}.otfont").write_text(
        f"Font\n  name: {name}\n  texture: {name}\n  height: {cell_h}\n"
        f"  glyph-size: {cell_w} {cell_h}\n  space-width: {space}\n  spacing: {spacing} 0\n",
        encoding="utf-8", newline="\n")
    print("fonte", name, cell_w, cell_h)


def build_fonts():
    for cap, sp in ((11, 2), (13, 2), (15, 2), (18, 3)):
        write_font(f"apteris-runic-{cap}", CINZEL, cap, sp, 800, True)
    write_font("apteris-text-9", NOTO, 9, 0)
    write_font("apteris-text-bold-9", NOTO_BOLD, 9, 0)
    write_font("apteris-text-12", NOTO, 12, 1, dots=True)


# -------------------------------------------------------------------- arte
def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def outline(w, h, i, c):
    """contorno chanfrado a i px da borda"""
    r, b = w - 1 - i, h - 1 - i
    return [(i + c, i), (r - c, i), (r, i + c), (r, b - c), (r - c, b), (i + c, b), (i, b - c), (i, i + c)]


def diamond(d, cx, cy, r, fill, edge):
    d.polygon([(cx - r, cy), (cx, cy - r), (cx + r, cy), (cx, cy + r)], fill=fill, outline=edge)


def plate(w, h, top, bottom, frame, light, gem=None, inset=False):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).polygon(outline(w, h, 0, 8), fill=255)
    fill = Image.new("RGBA", (w, h))
    fd = ImageDraw.Draw(fill)
    for y in range(h):
        fd.line([(0, y), (w, y)], fill=mix(top, bottom, y / (h - 1)))
    # grao discreto de metal
    noise = Image.effect_noise((w, h), 16).point(lambda v: max(0, min(255, v)))
    tint = Image.merge("RGBA", (noise, noise, noise, Image.new("L", (w, h), 14)))
    fill.alpha_composite(tint)
    fill.putalpha(ImageChops.multiply(fill.getchannel("A"), mask))
    img.paste(fill, (0, 0))
    d = ImageDraw.Draw(img)
    for i, col in ((0, (8, 5, 3)), (1, frame), (2, frame), (3, (12, 8, 5))):
        d.polygon(outline(w, h, i, 8), outline=col + (255,))
    # filete claro em cima da moldura, escuro embaixo (relevo)
    d.line([(10, 1), (w - 11, 1)], fill=light + (255,))
    d.line([(10, h - 3), (w - 11, h - 3)], fill=mix(frame, (0, 0, 0), 0.45) + (255,))
    if inset:
        sh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        sd = ImageDraw.Draw(sh)
        for k in range(8):
            sd.polygon(outline(w, h, 4 + k, 8), outline=(0, 0, 0, 150 - k * 18))
        img.alpha_composite(sh)
        d = ImageDraw.Draw(img)
    else:
        d.polygon(outline(w, h, 6, 7), outline=mix(bottom, frame, 0.35) + (255,))
    if gem:
        cy = (h - 1) // 2
        for cx in (16, w - 17):
            diamond(d, cx, cy, 5, gem + (255,), light + (255,))
    img.putalpha(ImageChops.multiply(img.getchannel("A"), mask))
    return img


def strip(name, states):
    w, h = states[0].size
    out = Image.new("RGBA", (w, h * len(states)), (0, 0, 0, 0))
    for i, s in enumerate(states):
        out.paste(s, (0, i * h))
    out.save(UI / name, optimize=True)
    print("arte", name, out.size)


def build_art():
    UI.mkdir(parents=True, exist_ok=True)
    bronze, hot, light = (122, 88, 48), (190, 132, 66), (214, 174, 112)
    strip("apteris_login_field.png", [
        plate(400, 52, (8, 6, 5, 240), (20, 15, 11, 240), bronze, (160, 120, 70), inset=True),
        plate(400, 52, (12, 8, 6, 248), (28, 20, 13, 248), hot, (236, 190, 120), inset=True)])
    strip("apteris_login_menu.png", [
        plate(340, 58, (46, 36, 27, 246), (20, 15, 11, 246), bronze, light, (92, 44, 18)),
        plate(340, 58, (74, 52, 33, 252), (34, 22, 14, 252), hot, (240, 200, 136), (226, 112, 38)),
        plate(340, 58, (16, 12, 9, 252), (34, 26, 18, 252), bronze, (130, 98, 58), (150, 70, 26))])
    strip("apteris_login_enter.png", [
        plate(400, 62, (176, 84, 28, 255), (92, 36, 12, 255), (150, 106, 56), (240, 196, 128), (64, 24, 8)),
        plate(400, 62, (214, 110, 40, 255), (122, 50, 16, 255), (204, 150, 80), (255, 226, 164), (255, 190, 96)),
        plate(400, 62, (84, 34, 12, 255), (140, 62, 20, 255), (130, 90, 46), (170, 124, 70), (64, 24, 8))])
    # fundo translucido do formulario e do painel de noticias
    for name, w, h in (("form", 464, 350), ("news", 300, 190)):
        strip(f"apteris_login_{name}.png", [plate(w, h, (12, 9, 8, 200), (12, 9, 8, 200), bronze, (160, 120, 70))])
    # olho do campo de senha: 26x20, riscado (senha escondida) e aberto
    eyes = []
    for shown in (False, True):
        k = SS
        e = Image.new("L", (26 * k, 20 * k), 0)
        d = ImageDraw.Draw(e)
        box = Image.new("L", e.size, 0)
        ImageDraw.Draw(box).ellipse([1 * k, 2 * k, 25 * k, 26 * k], fill=255)
        low = Image.new("L", e.size, 0)
        ImageDraw.Draw(low).ellipse([1 * k, -6 * k, 25 * k, 18 * k], fill=255)
        lens = ImageChops.multiply(box, low)
        inner = lens.resize((21 * k, 14 * k), Image.LANCZOS)
        e.paste(lens, (0, 0))
        hole = Image.new("L", e.size, 0)
        hole.paste(inner, ((26 * k - inner.width) // 2, (20 * k - inner.height) // 2))
        e = ImageChops.subtract(e, hole)
        d = ImageDraw.Draw(e)
        d.ellipse([9.5 * k, 6.5 * k, 16.5 * k, 13.5 * k], fill=255)
        if not shown:
            d.line([(5 * k, 18.5 * k), (21 * k, 1.5 * k)], fill=0, width=int(4.4 * k))
            d.line([(5 * k, 18.5 * k), (21 * k, 1.5 * k)], fill=255, width=int(1.8 * k))
        icon = Image.new("RGBA", (26, 20), ((240, 215, 168) if shown else (168, 140, 98)) + (255,))
        icon.putalpha(e.resize((26, 20), Image.BOX))
        eyes.append(icon)
    strip("apteris_login_eye.png", eyes)
    # caixa "Remember me": 20x20, desmarcada e marcada
    boxes = []
    for on in (False, True):
        b = Image.new("RGBA", (20, 20), (10, 7, 5, 240))
        d = ImageDraw.Draw(b)
        d.rectangle([0, 0, 19, 19], outline=(8, 5, 3, 255))
        d.rectangle([1, 1, 18, 18], outline=hot + (255,) if on else bronze + (255,))
        if on:
            d.polygon([(4, 9), (9, 4), (10, 4), (15, 9), (15, 10), (10, 15), (9, 15), (4, 10)],
                      fill=(226, 112, 38, 255), outline=(255, 206, 130, 255))
        boxes.append(b)
    strip("apteris_login_check.png", boxes)


if __name__ == "__main__":
    build_fonts()
    build_art()
