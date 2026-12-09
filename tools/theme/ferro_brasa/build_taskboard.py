"""Arte do Task Board no tema: painel de desbloqueio (bronze e brasa) e faixas dos nomes em couro."""
import os
import random
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..')

# painel de destaque: duas fileiras de 98x40 (normal, apertado)
rnd = random.Random(7)
img = Image.new('RGBA', (98, 80))
px = img.load()
for state, (base, ring) in enumerate([((34, 24, 17), (150, 78, 30)), ((52, 32, 18), (214, 120, 44))]):
    for y in range(40):
        for x in range(98):
            d = min(x, y, 97 - x, 39 - y)
            if d == 0:
                c = (8, 5, 3)
            elif d == 1:
                c = (122, 88, 48)
            elif d == 2:
                c = (12, 8, 5)
            elif d == 3:
                c = ring
            else:
                n = rnd.randint(-2, 2)
                c = tuple(v + n for v in base)
            px[x, y + state * 40] = c + (255,)
img.save(os.path.join(ROOT, 'data/images/ui/button-ember-qt.png'))

# faixas: so a pedra cinza muda (escudos, em x 22-58, ficam como estao)
RAMP = [(0, (8, 5, 3)), (60, (36, 24, 15)), (110, (70, 46, 27)), (170, (150, 108, 60)), (255, (232, 196, 132))]


def ramp(v):
    for (a, ca), (b, cb) in zip(RAMP, RAMP[1:]):
        if v <= b:
            t = (v - a) / (b - a)
            return tuple(round(p + (q - p) * t) for p, q in zip(ca, cb))


SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'source', 'taskboard')
for name in ('normal', 'silver', 'gold'):
    f = 'backdrop_tasksystem_%s_task.png' % name
    out = os.path.join(ROOT, 'modules/game_taskboard/assets/images', f)
    src = os.path.join(SRC, f)
    if not os.path.exists(src):
        os.makedirs(SRC, exist_ok=True)
        Image.open(out).save(src)
    im = Image.open(src).convert('RGBA')
    p = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = p[x, y]
            if a == 0 or (name != 'normal' and 22 <= x <= 58 and max(r, g, b) - min(r, g, b) > 45):
                continue
            if name != 'normal' and 24 <= x <= 56 and not (14 <= y <= 35 and abs(r - g) < 25 and r < 135 and r >= b) :
                continue
            p[x, y] = ramp((r * 3 + g * 6 + b) / 10) + (a,)
    im.save(out)
