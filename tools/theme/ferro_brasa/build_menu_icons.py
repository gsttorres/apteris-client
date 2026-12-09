#!/usr/bin/env python3
"""Icones da barra de menus do layout livre.

Para trocar ou criar um icone: ponha o PNG (quadrado, fundo transparente) em
source/menu/<nome>.png e rode este script. Os nomes usados estao em
modules/game_apterislayout/menubar.lua. Enquanto o PNG de um icone nao existe, sai um
medalhao provisorio com um simbolo (PLACEHOLDERS).

Uso: python build_menu_icons.py [--import PASTA]   (--import copia os PNGs originais, reduzidos)
"""
import os, sys
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, 'source', 'menu')
OUT = os.path.join(HERE, '..', '..', '..', 'data', 'images', 'ui', 'menu')
BAR, CELL = 38, 44     # icone e celula (a sobra e o brilho)
SMALL = 24             # icone dentro do submenu
NAMES = {
    'AnalyticsIcon': 'analytics', 'BattleIcon': 'battle', 'BestiaryIcon': 'bestiary',
    'BosstiaryIcon': 'bosstiary', 'CyclopediaIcon': 'cyclopedia', 'HokeyIcon': 'hotkeys',
    'LogoutIcon': 'logout', 'OptionsIcon': 'options', 'PartyIcon': 'party', 'PreyIcon': 'prey',
    'QuestlogIcon': 'questlog', 'SkillsIcon': 'skills', 'SpellListIcon': 'spells',
    'StoreIcon': 'store', 'VipIcon': 'vip', 'WheelofDestinyIcon': 'wheel',
}


def trim(im):
    """corta a sobra transparente e devolve quadrado"""
    box = im.getchannel('A').point(lambda v: 255 if v > 128 else 0).getbbox()
    im = im.crop(box)
    side = max(im.size)
    out = Image.new('RGBA', (side, side))
    out.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
    return out


def shrink(im, size):
    """reducao unica, com alfa pre-multiplicado para a borda nao clarear"""
    small = im.convert('RGBa').resize((size, size), Image.LANCZOS).convert('RGBA')
    rgb = small.convert('RGB').filter(ImageFilter.UnsharpMask(0.6, 70, 0))
    rgb.putalpha(small.getchannel('A'))
    return rgb


def bright(im, b, s=1.0):
    rgb = ImageEnhance.Color(ImageEnhance.Brightness(im.convert('RGB')).enhance(b)).enhance(s)
    rgb.putalpha(im.getchannel('A'))
    return rgb


def glow(icon, strength):
    a = Image.new('L', (CELL, CELL))
    off = (CELL - BAR) // 2
    a.paste(icon.getchannel('A'), (off, off))
    a = a.filter(ImageFilter.GaussianBlur(2.2)).point(lambda v: min(255, int(v * strength)))
    g = Image.new('RGBA', (CELL, CELL), (255, 128, 36, 0))
    g.putalpha(a)
    return g


def cell(icon, halo=0.0, dy=0):
    out = glow(icon, halo) if halo else Image.new('RGBA', (CELL, CELL))
    layer = Image.new('RGBA', (CELL, CELL))
    layer.paste(icon, ((CELL - BAR) // 2, (CELL - BAR) // 2 + dy))
    return Image.alpha_composite(out, layer)


def export(name, art):
    art = trim(art)
    i = shrink(art, BAR)
    # normal, mouse em cima, apertado, ligado
    frames = [cell(i), cell(bright(i, 1.22, 1.08), 1.0), cell(bright(i, 0.78), 0.45, 1), cell(bright(i, 1.06), 0.7)]
    strip = Image.new('RGBA', (CELL, CELL * len(frames)))
    for n, f in enumerate(frames):
        strip.paste(f, (0, n * CELL))
    strip.save(os.path.join(OUT, name + '.png'))
    shrink(art, SMALL).save(os.path.join(OUT, name + '_small.png'))


# --- provisorios -----------------------------------------------------------
def anvil(d, s):
    p = lambda *q: [(x * s, y * s) for x, y in q]
    d.polygon(p((.24, .40), (.40, .40), (.40, .36), (.78, .36), (.76, .46), (.60, .52), (.58, .60), (.68, .66), (.68, .72),
                (.34, .72), (.34, .66), (.44, .60), (.42, .52), (.30, .48)), fill=255)


def gift(d, s):
    d.rectangle([.30 * s, .50 * s, .70 * s, .72 * s], fill=255)
    d.rectangle([.26 * s, .40 * s, .74 * s, .48 * s], fill=255)
    d.ellipse([.33 * s, .26 * s, .50 * s, .40 * s], outline=255, width=int(.035 * s))
    d.ellipse([.50 * s, .26 * s, .67 * s, .40 * s], outline=255, width=int(.035 * s))
    d.rectangle([.475 * s, .40 * s, .525 * s, .72 * s], fill=0)


def target(d, s):
    w = int(.04 * s)
    d.ellipse([.29 * s, .29 * s, .71 * s, .71 * s], outline=255, width=w)
    d.ellipse([.44 * s, .44 * s, .56 * s, .56 * s], fill=255)
    for a, b, c, e in ((.48, .22, .52, .38), (.48, .62, .52, .78), (.22, .48, .38, .52), (.62, .48, .78, .52)):
        d.rectangle([a * s, b * s, c * s, e * s], fill=255)


def pickaxe(d, s):
    d.line([(.32 * s, .74 * s), (.63 * s, .39 * s)], fill=255, width=int(.075 * s))
    p = lambda *q: [(x * s, y * s) for x, y in q]
    d.polygon(p((.32, .27), (.46, .23), (.60, .27), (.72, .38), (.78, .53), (.77, .67), (.71, .54), (.64, .45),
                (.57, .38), (.46, .31)), fill=255)


PLACEHOLDERS = {'rewardwall': gift, 'forge': anvil, 'trackers': target, 'professions': pickaxe}


def medallion(draw):
    base = trim(Image.open(os.path.join(SRC, 'hotkeys.png')).convert('RGBA')).resize((512, 512), Image.LANCZOS)
    s = 512
    # miolo de pedra: a faixa livre de cima do icone de hotkeys, espelhada
    patch = base.crop((130, 60, 382, 160)).convert('RGB')
    stone = Image.new('RGB', (s, s))
    for r, y in enumerate(range(0, s, 100)):
        row = patch if r % 2 == 0 else patch.transpose(Image.FLIP_TOP_BOTTOM)
        for c, x in enumerate(range(0, s, 252)):
            stone.paste(row if c % 2 == 0 else row.transpose(Image.FLIP_LEFT_RIGHT), (x, y))
    inner = Image.new('L', (s, s))
    ImageDraw.Draw(inner).ellipse([40, 40, s - 40, s - 40], fill=255)
    inner = inner.filter(ImageFilter.GaussianBlur(6))
    base.paste(stone, (0, 0), inner)
    m = Image.new('L', (s, s))
    draw(ImageDraw.Draw(m), s)
    halo = Image.new('RGBA', (s, s), (255, 130, 30, 0))
    halo.putalpha(m.filter(ImageFilter.GaussianBlur(22)).point(lambda v: int(v * .8)))
    base = Image.alpha_composite(base, halo)
    edge = Image.new('RGBA', (s, s), (40, 20, 8, 0))
    edge.putalpha(m.filter(ImageFilter.MaxFilter(13)))
    base = Image.alpha_composite(base, edge)
    grad = Image.new('RGB', (1, s))
    for y in range(s):
        t = max(0, min(1, (y / s - .25) / .5))
        grad.putpixel((0, y), (int(252 - 60 * t), int(206 - 96 * t), int(112 - 72 * t)))
    gold = grad.resize((s, s)).convert('RGBA')
    gold.putalpha(m)
    return Image.alpha_composite(base, gold)


def main():
    os.makedirs(SRC, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    if '--import' in sys.argv:
        folder = sys.argv[sys.argv.index('--import') + 1]
        for f in sorted(os.listdir(folder)):
            stem, ext = os.path.splitext(f)
            if ext.lower() != '.png':
                continue
            if stem not in NAMES:
                print('sem nome no menu:', f)
                continue
            trim(Image.open(os.path.join(folder, f)).convert('RGBA')).convert('RGBa').resize(
                (256, 256), Image.LANCZOS).convert('RGBA').save(os.path.join(SRC, NAMES[stem] + '.png'))
    done = set()
    for f in sorted(os.listdir(SRC)):
        if f.endswith('.png'):
            export(f[:-4], Image.open(os.path.join(SRC, f)).convert('RGBA'))
            done.add(f[:-4])
    for name, draw in PLACEHOLDERS.items():
        if name not in done:
            export(name, medallion(draw))
            print('provisorio:', name)
    print(len(done), 'icones')


main()
