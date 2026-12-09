#!/usr/bin/env python3
"""Estilo da tela de login (moldura dourada chanfrada) para o jogo inteiro.

Uso: python tools/theme/ferro_brasa/build_game.py

Rode DEPOIS de build_theme.py, se ele for rodado: este script tem a palavra final sobre janelas,
botoes, campos e barras de rolagem. So gera imagens e fontes; as bordas (image-border) de cada
imagem estao nos estilos de data/styles.

Regras das imagens esticaveis: o cliente REPETE (nao estica) as faixas e o miolo, entao
 - o chanfro inteiro cabe no canto: image-border >= ultimo contorno + c;
 - nao ha degrade no miolo, so dentro da borda.
"""
from PIL import Image, ImageChops, ImageDraw

from build_login import CINZEL, NOTO_BOLD, REPO, UI, diamond, mix, outline, write_font

DARK, BRONZE, HOT, LIGHT = (8, 5, 3), (122, 88, 48), (190, 132, 66), (176, 134, 80)
BODY = (14, 11, 9)
BIG, MINI = 217, 153  # corpo: janelas grandes 85%, mini-janelas 60%


def save(img, name):
    img.save(UI / f"{name}.png", optimize=True)


def shape(w, h, c):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).polygon(outline(w, h, 0, c), fill=255)
    return m


def frame(w, h, fill, rings, c, bands=(), inner=None, light=LIGHT, grain=True, inset=0):
    """moldura: rings = cores de fora para dentro; bands = (y0, y1, cor de cima, cor de baixo)"""
    img = Image.new("RGBA", (w, h), fill)
    d = ImageDraw.Draw(img)
    for y0, y1, a, b in bands:
        for y in range(y0, y1):
            d.line([(0, y), (w, y)], fill=mix(a, b, (y - y0) / max(1, y1 - y0 - 1)))
    if grain:
        g = Image.effect_noise((w, h), 14).point(lambda v: max(0, min(255, v)))
        a = img.getchannel("A")
        img = Image.composite(Image.blend(img, Image.merge("RGBA", (g, g, g, a)), 0.04), img, a.point(lambda v: 255 if v else 0))
        img.putalpha(a)
        d = ImageDraw.Draw(img)
    for k in range(inset):  # sombra para dentro (campos)
        d.polygon(outline(w, h, len(rings) + k, c), outline=mix(fill, (0, 0, 0, 255), 0.6 - k * 0.2))
    for i, col in enumerate(rings):
        d.polygon(outline(w, h, i, c), outline=col + (255,))
    r = next((i for i, col in enumerate(rings) if col != DARK), None)  # 1o anel de bronze: relevo
    if r is not None and light:
        e = len(rings) - 1 - r
        d.line([(c + r, r), (w - 1 - c - r, r)], fill=light + (255,))
        last = max(i for i, col in enumerate(rings) if col != DARK)
        d.line([(c + last, h - 1 - last), (w - 1 - c - last, h - 1 - last)], fill=mix(rings[last], (0, 0, 0), 0.4) + (255,))
    if inner is not None:
        d.polygon(outline(w, h, inner, c - 1), outline=(58, 43, 25, 255))
    img.putalpha(ImageChops.multiply(img.getchannel("A"), shape(w, h, c)))
    return img


def sheet(name, cells):
    w, h = cells[0].size
    out = Image.new("RGBA", (w, h * len(cells)))
    for i, s in enumerate(cells):
        out.paste(s, (0, i * h))
    save(out, name)


def divider(img, y, x0):
    d = ImageDraw.Draw(img)
    d.line([(x0, y), (img.width - 1 - x0, y)], fill=BRONZE + (255,))
    d.line([(x0, y + 1), (img.width - 1 - x0, y + 1)], fill=DARK + (255,))


def title_band(y0, y1, alpha):
    return (y0, y1, (50, 38, 27, alpha), (24, 18, 13, alpha))


def windows():
    body = BODY + (BIG,)
    # janela grande: border 14, border-top 30, titulo em y 4..26
    img = frame(256, 256, body, [DARK, BRONZE, BRONZE, DARK], 8, [title_band(4, 27, BIG + 12)], inner=6)
    divider(img, 27, 4)
    for x in (4, 251):  # o divisor termina em losangos nas laterais
        diamond(ImageDraw.Draw(img), x, 27, 4, (190, 104, 40, 255), LIGHT + (255,))
    save(img, "apteris_window")
    # janela de titulo baixo: border 9, border-top 18
    def popup(c):
        p = frame(256, 256, body, [DARK, BRONZE, BRONZE, DARK], c, [title_band(4, 16, BIG + 12)])
        divider(p, 16, 4)
        return p
    save(popup(5), "apteris_popup")
    save(popup(5), "window")       # caixas de alguns modulos (border >= 9)
    save(popup(1), "window_new")   # nome antigo, usado com border 4 (Store): chanfro cabe em 4 px
    save(frame(256, 239, body, [DARK, BRONZE, BRONZE, DARK], 2), "window_headless")  # border 5
    save(frame(96, 96, body, [DARK, BRONZE, BRONZE, DARK], 6, inner=None), "apteris_frame_big")  # border 10
    # mini-janela: moldura fina. corpo border 7; cabecalho border 7, border-bottom 0
    slim = [DARK, BRONZE, DARK]
    save(frame(256, 240, BODY + (MINI,), slim, 4), "apteris_mini_body")
    head = frame(256, 60, (36, 27, 19, 190), slim, 4, [title_band(3, 22, 190)])
    save(head.crop((0, 0, 256, 22)), "apteris_mini_header")
    # conteineres do layout livre (border 5) e menus/tooltips
    save(frame(64, 64, (21, 16, 12, 176), [DARK, BRONZE], 3), "apteris_hud")
    save(frame(64, 64, (22, 17, 13, 250), [DARK, BRONZE, DARK], 3), "apteris_menu")  # border 6


def plate9(w, h, top, mid, bot, ring, light, c, edge):
    """botao: degrade so nas faixas de `edge` px, miolo liso (serve para qualquer altura)"""
    bands = [(0, edge, top, mid), (edge, h - edge, mid, mid), (h - edge, h, mid, bot)]
    return frame(w, h, mid, [DARK, ring], c, bands, light=light, grain=False)


def buttons():
    O = 255
    idle = ((58, 45, 33, O), (36, 28, 20, O), (20, 15, 11, O), BRONZE, LIGHT)
    hover = ((88, 63, 40, O), (54, 38, 25, O), (32, 22, 14, O), HOT, (240, 200, 136))
    down = ((14, 10, 8, O), (22, 16, 12, O), (38, 29, 20, O), BRONZE, (110, 80, 46))
    on = ((96, 56, 28, O), (58, 32, 16, O), (36, 20, 11, O), HOT, (240, 200, 136))
    ember = ((190, 94, 34, O), (138, 60, 20, O), (92, 36, 12, O), (170, 120, 64), (244, 200, 132))
    ember_d = ((84, 34, 12, O), (110, 46, 15, O), (140, 62, 20, O), (150, 104, 54), (190, 140, 80))
    ember_h = ((222, 118, 46, O), (168, 76, 26, O), (118, 48, 15, O), (214, 160, 88), (255, 226, 164))
    # 43x20: solto, apertado, mouse em cima. border 5
    sheet("buttons", [plate9(43, 20, *s, 3, 5) for s in (idle, down, hover)])
    sheet("buttons-brasa", [plate9(43, 20, *s, 3, 5) for s in (ember, ember_d, ember_h)])
    for name, rgb in (("gold", (150, 116, 36)), ("blue", (30, 70, 112)), ("red", (128, 24, 18))):
        k = lambda f: tuple(min(255, round(v * f)) for v in rgb) + (O,)
        ring, lt = BRONZE, LIGHT
        cells = [plate9(43, 20, k(1.25), k(0.85), k(0.55), ring, lt, 1, 3),
                 plate9(43, 20, k(0.45), k(0.6), k(0.85), ring, None, 1, 3)]
        sheet(f"buttons-{name}", cells)
    # 22x23, border 3
    sheet("button", [plate9(22, 23, *s, 2, 3) for s in (idle, hover, down)])
    sheet("button_rounded", [plate9(22, 23, *s, 2, 3) for s in (idle, hover, down)])
    sheet("tabbutton_rounded", [plate9(22, 23, *s, 2, 3) for s in (idle, hover, on)])
    # abas: border 3, sem borda embaixo. 3 celulas de 18 px + 3 de sobra
    tabs = Image.new("RGBA", (96, 57))
    for i, s in enumerate((idle, hover, on)):
        cell = plate9(96, 30, *s, 3, 5).crop((0, 0, 96, 18 if i < 2 else 21))
        tabs.paste(cell, (0, i * 18))
    save(tabs, "tabbutton_square")
    con = Image.new("RGBA", (96, 36))
    for i, s in enumerate((on, idle)):
        con.paste(plate9(96, 30, *s, 3, 5).crop((0, 0, 96, 18)), (0, i * 18))
    save(con, "console_button")
    sheet("tabbutton_new_shadowed", [plate9(114, 21, *s, 3, 5) for s in (idle, on)])
    for name, s in (("button-9grid-idle", idle), ("button-9grid-pressed", down),
                    ("button-grey-up", idle), ("button-grey-down", down)):
        save(plate9(98, 40, *s, 2, 3), name)
    sheet("button-grey-qt", [plate9(98, 40, *s, 2, 3) for s in (idle, down)])


def arrow(d, cx, cy, way, color, r=3):
    for k in range(r):
        n = r - 1 - k
        for j in range(-n, n + 1):
            x, y = {"down": (cx + j, cy + k - r // 2), "up": (cx + j, cy - k + r // 2),
                    "left": (cx - k + r // 2, cy + j), "right": (cx + k - r // 2, cy + j)}[way]
            d.point((x, y), fill=color + (255,))


CREAM = (240, 215, 168)


def fields():
    dark = (8, 6, 5, 240)
    save(frame(32, 32, dark, [DARK, BRONZE], 2, inset=1, grain=False, light=(104, 76, 42)), "textedit")  # border 4
    for name, c, states in (("combobox_square", 2, 3), ("combobox_new", 1, 3)):
        w = 98 if name == "combobox_square" else 91
        out = Image.new("RGBA", (w, 80))
        for i in range(states):
            ring = HOT if i == 1 else BRONZE
            cell = frame(91, 20, (12, 9, 7, 245), [DARK, ring], c, grain=False)
            d = ImageDraw.Draw(cell)
            d.rectangle([71, 2, 88, 17], fill=(40, 30, 22, 255))
            d.line([(70, 2), (70, 17)], fill=ring + (255,))
            arrow(d, 80, 10, "down", CREAM if i < 2 else (110, 92, 66), 4)
            out.paste(cell, (0, i * 20))
        out.paste(frame(w, 20, (18, 13, 10, 252), [BRONZE], 0, grain=False), (0, 60))
        save(out, name)

    def box(n, on, dim=False):
        b = Image.new("RGBA", (n, n), (10, 7, 5, 245))
        d = ImageDraw.Draw(b)
        d.rectangle([0, 0, n - 1, n - 1], outline=((HOT if on else BRONZE) if not dim else (78, 58, 34)) + (255,))
        if on:
            a, z = 2, n - 3
            m = (n - 1) // 2
            pts = [(a, m), (m, a), (n - 1 - m, a), (z, m), (z, n - 1 - m), (n - 1 - m, z), (m, z), (a, n - 1 - m)]
            d.polygon(pts, fill=(226, 112, 38, 255) if not dim else (110, 70, 40, 255),
                      outline=(255, 206, 130, 255) if not dim else (140, 110, 74, 255))
        return b
    sheet("checkbox", [box(12, False), box(12, True), box(12, True, True)])
    save(box(12, False), "checkbox-unchecked")
    save(box(12, True), "checkbox-checked")
    rings = []
    for i in range(3):  # radio: anel de bronze com miolo de brasa
        big = Image.new("RGBA", (96, 96))
        d = ImageDraw.Draw(big)
        d.ellipse([2, 2, 93, 93], fill=(10, 7, 5, 245), outline=((HOT, HOT, (78, 58, 34))[i] if i else BRONZE) + (255,), width=9)
        if i:
            d.ellipse([27, 27, 68, 68], fill=((226, 112, 38) if i == 1 else (110, 70, 40)) + (255,))
        rings.append(big.resize((12, 12), Image.LANCZOS))
    sheet("checkboxcircle", rings)
    nc = Image.new("RGBA", (14, 40))
    for i, b in enumerate((box(14, False), box(14, True), box(14, True, True))):
        nc.paste(b, (0, i * 13))  # no cliente as celulas sao 14 px de 13 em 13
    nc.paste(box(14, False), (0, 0))
    nc.paste(box(14, True).crop((0, 1, 14, 14)), (0, 14))
    nc.paste(box(14, True, True).crop((0, 1, 14, 14)), (0, 27))
    save(nc, "newcheckbox")


def knob(w, h, way=None, pressed=False):
    fill = (16, 12, 9, 255) if pressed else (46, 35, 25, 255)
    k = frame(w, h, fill, [BRONZE], 1, grain=False, light=None if pressed else LIGHT)
    if way:
        arrow(ImageDraw.Draw(k), w // 2 - (1 if way in ("up", "down") and w % 2 == 0 else 0), h // 2, way, CREAM)
    else:  # cursor: filete claro no meio
        d = ImageDraw.Draw(k)
        if h >= w:
            d.line([(4, h // 2 - 1), (w - 5, h // 2 - 1)], fill=HOT + (255,))
        else:
            d.line([(w // 2 - 1, 4), (w // 2 - 1, h - 5)], fill=HOT + (255,))
    return k


def scrolls():
    track = (8, 6, 5, 200)
    s = Image.new("RGBA", (36, 74))
    for (x, y), way, p in (((0, 0), "up", 0), ((12, 0), "up", 1), ((0, 12), "down", 0), ((12, 12), "down", 1),
                           ((0, 50), "left", 0), ((0, 62), "left", 1), ((12, 50), "right", 0), ((12, 62), "right", 1)):
        s.paste(knob(12, 12, way, p), (x, y))
    s.paste(knob(12, 14), (0, 24))
    s.paste(knob(12, 12), (12, 26))
    s.paste(frame(24, 12, track, [(58, 43, 25)], 0, light=None, grain=False), (0, 38))
    s.paste(frame(12, 74, track, [(58, 43, 25)], 0, light=None, grain=False), (24, 0))
    save(s, "scrollbar")
    v = Image.new("RGBA", (34, 78))
    v.paste(frame(10, 78, track, [(58, 43, 25)], 0, light=None, grain=False), (0, 0))
    for y, way, p in ((0, "up", 0), (12, "up", 1), (24, "down", 0), (36, "down", 1)):
        v.paste(knob(12, 12, way, p), (10, y))
    v.paste(knob(12, 44), (22, 0))
    save(v, "scrollbar_new_vertical")
    h = Image.new("RGBA", (78, 34))
    h.paste(frame(78, 10, track, [(58, 43, 25)], 0, light=None, grain=False), (0, 0))
    for x, way, p in ((42, "left", 0), (30, "left", 1), (66, "right", 0), (54, "right", 1)):
        h.paste(knob(12, 12, way, p), (x, 10))
    h.paste(knob(44, 12), (34, 22))
    save(h, "scrollbar_new_horizontal")


def lines():
    hs = Image.new("RGBA", (32, 2), BRONZE + (200,))
    hs.paste(DARK + (255,), (0, 1, 32, 2))
    save(hs, "separator_horizontal")
    vs = Image.new("RGBA", (2, 32), BRONZE + (200,))
    vs.paste(DARK + (255,), (1, 0, 2, 32))
    save(vs, "separator_vertical")


def fonts():
    write_font("apteris-runic-7", CINZEL, 7, 0, 800)
    write_font("apteris-runic-8", CINZEL, 8, 0, 800)
    write_font("apteris-text-bold-7", NOTO_BOLD, 7, 0)


def mini_buttons():
    """Botoes do cabecalho das mini-janelas (14x14): quadro inteiro em volta do icone.
    Parte do original no git para rodar de novo sem perder o icone."""
    import io, subprocess
    raw = subprocess.run(["git", "show", "5ea6f1c58:data/images/ui/miniwindow_buttons.png"], cwd=REPO,
                         capture_output=True, check=True).stdout
    img = Image.open(io.BytesIO(raw)).convert("RGBA")
    for col in range(10):
        if col == 5:  # ponto sem quadro
            continue
        src = img.crop((col * 14, 0, col * 14 + 14, 14))
        glyph = []
        for y in range(2, 13):
            for x in range(2, 13):
                r, g, b, a = src.getpixel((x, y))
                if a and r + g + b > 260 and r > 120:
                    glyph.append((x, y, (r, g, b)))
        # centra o icone no quadro
        xs, ys = [p[0] for p in glyph], [p[1] for p in glyph]
        dx = 7 - (min(xs) + max(xs) + 1) // 2
        dy = 7 - (min(ys) + max(ys) + 1) // 2
        for row, (fill, ring) in enumerate((((28, 21, 15, 255), BRONZE), ((74, 48, 27, 255), HOT),
                                            ((12, 9, 7, 255), BRONZE))):
            cell = Image.new("RGBA", (14, 14), fill)
            ImageDraw.Draw(cell).rectangle([0, 0, 13, 13], outline=ring + (255,))
            for x, y, rgb in glyph:
                if 1 <= x + dx <= 12 and 1 <= y + dy <= 12:
                    cell.putpixel((x + dx, y + dy), rgb + (255,))
            for c in ((0, 0), (13, 0), (0, 13), (13, 13)):  # cantinho chanfrado
                cell.putpixel(c, (0, 0, 0, 0))
            img.paste(cell, (col * 14, row * 14))
    save(img, "miniwindow_buttons")


def imbuing():
    """Botoes e paineis cinza da imbuicao: so os pixels sem cor viram marrom; icone colorido fica.
    Parte sempre do original no git, para rodar de novo nao escurecer outra vez."""
    import io, subprocess
    base = "modules/game_imbuing/new_design/images/"
    for name in ("basic-button", "intricate-button", "powerfull-button", "pick-item-button",
                 "imbue-scroll-button", "blocked-panel", "blocked-panels"):
        raw = subprocess.run(["git", "show", "76404bff8:" + base + name + ".png"], cwd=REPO,
                             capture_output=True, check=True).stdout
        img = Image.open(io.BytesIO(raw)).convert("RGBA")
        px = img.load()
        for y in range(img.height):
            for x in range(img.width):
                r, g, b, a = px[x, y]
                v = (r + g + b) // 3
                if not a or max(r, g, b) - min(r, g, b) > 14:
                    continue
                if v < (160 if 'blocked' in name else 100):  # fundo
                    k = min(1.2, v / 100)
                    px[x, y] = (int(54 * k), int(40 * k), int(29 * k), a)
                elif v < 140:    # borda
                    px[x, y] = (139, 101, 56, a)
                else:            # texto
                    px[x, y] = (min(255, int(v * 1.12)), v, int(v * .78), a)
        img.save(REPO / (base + name + ".png"))


if __name__ == "__main__":
    fonts()
    windows()
    buttons()
    fields()
    scrolls()
    lines()
    imbuing()
    mini_buttons()
