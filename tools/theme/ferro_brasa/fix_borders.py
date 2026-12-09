"""Campos e quadros com borda so de dois lados (relevo antigo) ganham borda inteira de bronze.
Roda quantas vezes quiser: o resultado e sempre o mesmo."""
import os
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..')
BRONZE = (104, 76, 42)

# caminho -> (largura, altura) de cada celula, ou None para a imagem inteira
FILES = {f: None for f in '''
data/images/ui/infoPanel data/images/ui/item data/images/ui/item66 data/images/ui/progress
data/images/ui/outfits/minipanel data/images/ui/back-icons data/images/ui/containerslot
data/images/ui/undefined_item
modules/game_cyclopedia/images/panel_flat
modules/game_cyclopedia/images/bestiary/bestiaryContainer
modules/game_cyclopedia/images/bestiary/panel_texture2
modules/game_cyclopedia/images/bestiary/undefined_item
modules/game_cyclopedia/images/bestiary/undiscoveredSlot
modules/game_cyclopedia/images/bestiary/window
modules/game_forge/images/balanceBg modules/game_forge/images/cardBg
modules/game_forge/images/conversion-column-header modules/game_forge/images/conversion-column
modules/game_forge/images/info-bg modules/game_forge/images/window-upper
modules/game_imbuing/images/imbui-timer-bg modules/game_imbuing/images/imbue_empty
modules/game_proficiency/images/bonus-select-bg modules/game_proficiency/images/full-bonus-select-bg
modules/game_proficiency/images/star-progress-bg
modules/game_rewardwall/images/container-bonus-inactive
modules/game_blessing/images/blessingContainer
'''.split()}
for i in range(1, 9):
    FILES['modules/game_blessing/images/%d' % i] = None
    FILES['modules/game_blessing/images/%d_on' % i] = None
FILES['modules/game_rewardwall/images/rewardButton'] = (66, 20)

# molduras grossas: quantos aneis por dentro da borda viram fundo
DEEP = {'modules/game_cyclopedia/images/bestiary/window': 3, 'modules/game_forge/images/conversion-column': 2,
        'modules/game_forge/images/window-upper': 2, 'modules/game_forge/images/conversion-column-header': 2}


def lum(p):
    return (p[0] * 3 + p[1] * 6 + p[2]) / 10


def frame(px, x0, y0, w, h, deep):
    def ring(d):
        for x in range(d, w - d):
            yield x, d
            yield x, h - 1 - d
        for y in range(d, h - d):
            yield d, y
            yield w - 1 - d, y
    for d in range(1, deep + 1):
        for x, y in list(ring(d)):
            if deep == 1:
                break
            sx, sy = min(max(x, deep + 2), w - 3 - deep), min(max(y, deep + 2), h - 3 - deep)
            px[x0 + x, y0 + y] = px[x0 + sx, y0 + sy]
    for x, y in ring(0):
        px[x0 + x, y0 + y] = BRONZE + (255,)


for name, cell in FILES.items():
    path = os.path.join(ROOT, name + '.png')
    img = Image.open(path).convert('RGBA')
    w, h = cell or img.size
    px = img.load()
    for y in range(0, img.height - h + 1, h):
        for x in range(0, img.width - w + 1, w):
            frame(px, x, y, w, h, DEEP.get(name, 1))
    img.save(path)
    print(name)
