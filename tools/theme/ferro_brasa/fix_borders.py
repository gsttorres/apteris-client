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

# inventario: cada botao de 20x20/12x12 e os slots
for n in 'button-expert-disabled button-expert-down button-expert-up containerslot containerslot_goldenborder'.split():
    FILES['data/images/inventory/' + n] = None
for n in ('button_blessings_gold button_blessings_green button_blessings_grey max_button_small min_button_small '
          'button-expert-small-disabled button-expert-small-down button-expert-small-up').split():
    FILES['data/images/inventory/' + n] = (12, 12)
FILES['data/images/inventory/purse'] = (36, 12)
for n in 'chasemode fightbalanced fightdefensive fightoffensive mount redfistmode safefight whitedovemode whitehandmode yellowhandmode'.split():
    FILES['data/images/game/combatmodes/' + n] = (20, 20)
FILES['data/images/game/combatmodes/onPanel'] = (44, 20)
FILES['data/images/inventory/buttons_general'] = (20, 20)
FILES['data/images/ui/button_topgame'] = (26, 26)
GOLD = {'data/images/inventory/containerslot_goldenborder': (138, 102, 56)}

# molduras grossas: quantos aneis por dentro da borda viram fundo
DEEP = {'modules/game_cyclopedia/images/bestiary/window': 3, 'modules/game_forge/images/conversion-column': 2,
        'modules/game_forge/images/window-upper': 2, 'modules/game_forge/images/conversion-column-header': 2}


def lum(p):
    return (p[0] * 3 + p[1] * 6 + p[2]) / 10


def frame(px, x0, y0, w, h, deep, color=BRONZE):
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
        px[x0 + x, y0 + y] = color + (255,)


for name, cell in FILES.items():
    path = os.path.join(ROOT, name + '.png')
    img = Image.open(path).convert('RGBA')
    w, h = cell or img.size
    px = img.load()
    rows = img.height
    if name.endswith('buttons_general'):
        rows = 100  # dali para baixo sao botoes de 44x20
        for y in range(100, img.height, 20):
            frame(px, 0, y, 44, 20, 1)
    if name.endswith('goldenborder'):
        for y in range(1, h - 1):  # o dourado antigo tinha mais de 1px nos cantos
            for x in (1, w - 2):
                px[x, y] = px[3, 3]
    for y in range(0, rows - h + 1, h):
        for x in range(0, img.width - w + 1, w):
            frame(px, x, y, w, h, DEEP.get(name, 1), GOLD.get(name, BRONZE))
    img.save(path)
    print(name)
