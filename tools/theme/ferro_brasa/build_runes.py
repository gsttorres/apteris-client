"""Runas das classes do bestiario e fundo das linhas da lista.

Uso: python tools/theme/ferro_brasa/build_runes.py
Saida: modules/game_cyclopedia/images/bestiary/class_runes.png (uma coluna por classe, na ordem de
RUNES; linha 0 apagada, linha 1 acesa) e class_row.png (normal, mouse em cima, escolhida).
Cada desenho tem 15x15: com 8 colunas e espelhado; com 15 vale como esta.
A ordem das colunas tem que ser a mesma de RUNE_COLUMN em tab/bestiary/bestiary.lua.
"""
import math
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "modules/game_cyclopedia/images/bestiary"
N, PAD, CELL = 15, 5, 25

ART = {
"All": ".......# .......# ......## ...##.## ..#...## ..#..### ....#### ######## ....#### ..#..### ..#...## ...##.## ......## .......# .......#",
"Amphibic": "..###... .#####.. .#.##... .#..#### .####### ######## ######## ###..... #.###### .####### ..###### ....####",
"Aquatic": "......####..... ....########... ...####..####.. ..###......##.. ..##....#..##.. .###....####... .##.....##..... .###........... .####.........# ############### .#############. ............... ##..####..####. .####..####..## ...............",
"Bird": "...........#### .........###### .......#######. ......#####.##. .....####.####. ....####.####.. ...####.#####.. ...###.#####... ..###.#####.... ..##.#####..... ..#.####....... ...###......... ..##........... .##............ ##.............",
"Construct": "......## ......## ..##.### ..###### ...##### ..####.. ######.. #####... ######.. ..####.. ...##### ..###### ..##.### ......## ......##",
"Demon": "#....... ##...... ##...... ###..### .####### .####### ..###### ..#..### ..##..## ..###### ...##### ...##.#. ....#### .....### ......##",
"Dragon": "......#. ......## #....### ##....## ####..## ######## ######## ##.##### #..#.### .....### ......## .....##. .......# .......#",
"Elemental": ".......#....... ......##....... ......###...... .....####..#... .....#####.##.. .#..######.##.. .##.#########.. .############.. .######.#####.. #####.#..#####. ####..#...####. ####.......###. .###......####. .####.....###.. ...###...###...",
"Fey": ".##...#. ####..#. #####..# ######.# ######.# .#####.# .#####.# ..####.# ....##.# ..####.# .####..# .####..# .###.... ..#.....",
"Giant": "..##.###.###.#. .###.###.###.## .###.###.###.## .###.###.###.## .###.###.###.## .##............ .####.######### .######..###### ..#####.####### ..############# ...###########. ...###########. ....#########.. ....#########..",
"Human": "....#### ..###### .####### .####### ######## ######## ##.....# ###...## ######.. ######.. .#####.. .#####.. ..####.. ...###.. ....##..",
"Humanoid": ".####### .####### ######## ######## ##....## ##.....# ######## #######. ######## .####### .##..... .##..... ..##.#.# ..###### ....####",
"Magical": ".......# .......# ......## ......## .....### ######## .####.## ..###... ...####. ...###.# ..###### ..####.. ..##.... .##.....",
"Mammal": "....##.. ....###. ....###. .##.###. ###..#.. ###..... ###..### .#..#### ...##### ..###### ..###### ..###### ..###.## ...#....",
"Plant": ".......# ......## .....##. ....###. ...####. ..#####. ..###.#. .######. .####.#. .######. ..#####. ...####. .....##. .......# .......#",
"Reptile": "......## ....#### ..####.. .###.... ###..##. ##..###. #..####. ##..###. ###..##. .###.... ..####.. ....#### ......##",
"Slime": ".......#....... ......###...... ......###...... .....#####..... ....#######.... ....#######.... ...#########... ..###########.. ..#.#########.. .##.##########. .##.##########. .##..#########. .###.#########. ..###########.. ....#######....",
"Undead": "...##### ..###### .####### .####### .####### .#...### .#...### .##..##. .####### ..####.# ...##### ....#### ....#.#. ....#.#.",
"Vermin": "....#... .....#.. ......## #....### .#..#### ..#.#### ........ ###.###. ...####. ...####. .######. #..####. #..####. ....###. .....##.",
}
# ordem das colunas
RUNES = ["All", "Amphibic", "Aquatic", "Bird", "Construct", "Demon", "Dragon", "Elemental", "Extra Dimensional",
         "Fey", "Giant", "Human", "Humanoid", "Lycanthrope", "Magical", "Mammal", "Plant", "Reptile", "Slime",
         "Undead", "Vermin"]


def from_text(text):
    rows = text.split()
    m = Image.new("L", (N, N), 0)
    top = (N - len(rows)) // 2
    for y, row in enumerate(rows):
        assert len(row) in (8, 15), row
        if len(row) == 8:
            row += row[6::-1]
        for x, c in enumerate(row):
            if c == "#":
                m.putpixel((x, top + y), 255)
    return m


def vortex():
    m = Image.new("L", (N * 8, N * 8), 0)
    d = ImageDraw.Draw(m)
    for k in range(400):
        t = k / 399
        a, r, w = t * math.pi * 4.3, 4 + t * 48, 4 + t * 4
        x, y = 60 + math.cos(a) * r, 60 + math.sin(a) * r
        d.ellipse([x - w, y - w, x + w, y + w], fill=255)
    return m.resize((N, N), Image.BOX).point(lambda v: 255 if v > 125 else 0)


def moon():
    m = Image.new("L", (N * 8, N * 8), 0)
    d = ImageDraw.Draw(m)
    d.ellipse([4, 2, 118, 118], fill=255)
    d.ellipse([38, -6, 134, 90], fill=0)
    m = m.resize((N, N), Image.BOX).point(lambda v: 255 if v > 125 else 0)
    for x, y in ((10, 3), (10, 4), (10, 5), (9, 4), (11, 4)):
        m.putpixel((x, y), 255)
    return m


def glyph(name):
    if name == "Extra Dimensional":
        return vortex()
    if name == "Lycanthrope":
        return moon()
    return from_text(ART[name])


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def rune(mask, lit):
    full = Image.new("L", (CELL, CELL), 0)
    full.paste(mask, (PAD, PAD))
    out = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))

    edge = Image.new("L", (CELL, CELL), 0)  # o brilho morre antes da borda da celula
    ed = ImageDraw.Draw(edge)
    for k in range(5):
        ed.rectangle([k, k, CELL - 1 - k, CELL - 1 - k], fill=(40, 110, 180, 230, 255)[k])

    def layer(color, alpha):
        alpha = ImageChops.multiply(alpha, edge)
        img = Image.new("RGBA", (CELL, CELL), color + (0,))
        img.putalpha(alpha)
        out.alpha_composite(img)
    # brilho: largo e fraco por fora, curto e forte colado no desenho
    layer((226, 92, 24), full.filter(ImageFilter.GaussianBlur(3)).point(lambda v: min(255, int(v * (1.5 if lit else 0.75)))))
    layer((255, 140, 50), full.filter(ImageFilter.GaussianBlur(1.1)).point(lambda v: min(255, int(v * (1.0 if lit else 0.4)))))
    top, bottom = ((255, 246, 206), (255, 168, 72)) if lit else ((240, 206, 140), (206, 122, 54))
    px = out.load()
    for y in range(N):
        for x in range(N):
            if mask.getpixel((x, y)):
                c = mix(top, bottom, y / (N - 1))
                if y + 1 >= N or not mask.getpixel((x, y + 1)):
                    c = mix(c, (110, 44, 12), 0.28)  # sombra na base de cada traco
                px[PAD + x, PAD + y] = c + (255,)
    return out


def row_art():
    w, h = 96, 28
    img = Image.new("RGBA", (w, h * 3))
    for i, (top, bottom, edge, glow) in enumerate((
            ((36, 28, 21), (23, 18, 14), (84, 62, 36), 34),
            ((58, 42, 28), (36, 26, 18), (122, 88, 48), 70),
            ((104, 56, 22), (54, 28, 13), (206, 122, 54), 150))):
        cell = Image.new("RGBA", (w, h))
        d = ImageDraw.Draw(cell)
        for y in range(h):
            d.line([(0, y), (w, y)], fill=mix(top, bottom, y / (h - 1)) + (255,))
        g = Image.new("L", (w, h), 0)
        ImageDraw.Draw(g).ellipse([5, 5, 25, 23], fill=glow)
        g = g.filter(ImageFilter.GaussianBlur(5))
        ember = Image.new("RGBA", (w, h), (232, 104, 30, 0))
        ember.putalpha(g)
        cell.alpha_composite(ember)
        d = ImageDraw.Draw(cell)
        d.line([(0, 0), (w, 0)], fill=mix(top, (255, 220, 160), 0.14) + (255,))
        d.line([(0, h - 2), (w, h - 2)], fill=edge + (255,))
        d.line([(0, h - 1), (w, h - 1)], fill=(8, 6, 4, 255))
        if i == 2:
            d.rectangle([0, 0, 2, h - 3], fill=(240, 138, 50, 255))
            d.line([(0, 0), (w, 0)], fill=edge + (255,))
        img.paste(cell, (0, i * h))
    img.save(OUT / "class_row.png")


if __name__ == "__main__":
    sheet = Image.new("RGBA", (CELL * len(RUNES), CELL * 2))
    for i, name in enumerate(RUNES):
        for lit in (0, 1):
            sheet.paste(rune(glyph(name), lit), (i * CELL, lit * CELL))
    sheet.save(OUT / "class_runes.png")
    row_art()
    print(sheet.size)
