# Gera o diorama da selecao de personagem com as regras de borda do mapa do Tibia
# (mesmo algoritmo de auto-borda do Remere's Map Editor: grounds.xml + borders.xml).
# Saida: modules/client_entergame/diorama_map.lua (lista de pilhas de itens por tile, por andar).
# Uso: python diorama_gen.py <pasta com borders.xml e grounds.xml do RME>
import sys, re, os, random
import xml.etree.ElementTree as ET

RME = sys.argv[1] if len(sys.argv) > 1 else '.'
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'modules', 'client_entergame', 'diorama_map.lua')

EDGE = {'n': 1, 'e': 2, 's': 3, 'w': 4, 'cnw': 5, 'cne': 6, 'csw': 7, 'cse': 8, 'dnw': 9, 'dne': 10, 'dse': 11, 'dsw': 12}
# ---- tabela alinhamento -> tipos de borda (brush_tables.cpp do RME)
TILE = {'TILE_NORTHWEST': 1, 'TILE_NORTH': 2, 'TILE_NORTHEAST': 4, 'TILE_WEST': 8, 'TILE_EAST': 16, 'TILE_SOUTHWEST': 32, 'TILE_SOUTH': 64, 'TILE_SOUTHEAST': 128}
BT = {'BORDER_NONE': 0, 'NORTH_HORIZONTAL': 1, 'EAST_HORIZONTAL': 2, 'SOUTH_HORIZONTAL': 3, 'WEST_HORIZONTAL': 4, 'NORTHWEST_CORNER': 5, 'NORTHEAST_CORNER': 6, 'SOUTHWEST_CORNER': 7, 'SOUTHEAST_CORNER': 8, 'NORTHWEST_DIAGONAL': 9, 'NORTHEAST_DIAGONAL': 10, 'SOUTHEAST_DIAGONAL': 11, 'SOUTHWEST_DIAGONAL': 12}
src = open(os.path.join(RME, 'bt.cpp'), encoding='utf-8').read()
TABLE = [0] * 256
for key, val in re.findall(r'GroundBrush::border_types\[([^\]]*)\][^\n]*\n\s*=\s*([^;]+);', src):
    k = eval(key.replace('|', '|'), {}, TILE) if key.strip() != '0' else 0
    TABLE[k] = eval(val, {}, BT)

def directions(align):
    v = TABLE[align]
    out = []
    for i in range(4):
        d = (v >> (8 * i)) & 0xFF
        if d == 0:
            break
        out.append(d)
    return out

# ---- bordas
BORDERS = {}
for b in ET.parse(os.path.join(RME, 'b2.xml')).getroot().iter('border'):
    tiles = {}
    for bi in b.iter('borderitem'):
        tiles[EDGE[bi.get('edge')]] = int(bi.get('item'))
    BORDERS[int(b.get('id'))] = tiles

# ---- brushes usados (copiados do grounds.xml do RME)
ANY, NONE = -1, 0
class Brush:
    def __init__(self, name, z, items, borders, optional=None):
        self.name, self.z, self.items, self.borders, self.optional = name, z, items, borders, optional
        self.outer = any(o and t != NONE for o, t, _ in borders) or optional is not None
        self.inner = any((not o) and t != NONE for o, t, _ in borders)
        self.zouter = any(o and t == NONE for o, t, _ in borders) or optional is not None
        self.zinner = any((not o) and t == NONE for o, t, _ in borders)
GRASS = Brush('grass', 3200, [4515] * 40 + list(range(4516, 4531)), [(True, ANY, 2), (False, NONE, 1)], 120)
MOUNTAIN = Brush('mountain', 9900, [1128], [(False, NONE, 3), (True, NONE, 51), (True, ANY, 10), (False, ANY, 3)], 29)
MGROUND = Brush('mountain ground', 1, [1127], [(True, ANY, 10)])
# chao de pe de montanha (rock soil), como em volta das montanhas do mapa real; contra o vazio
# leva a mesma beira de montanha da grama
ROCKSOIL = Brush('rock soil', 100, [4394, 4395, 4396, 4397, 4398, 4399, 4400, 4401, 4402, 4403, 4404, 4405, 4406, 4407, 4408, 4409, 4410], [(False, NONE, 1)])

def brush_to(first, second):
    if first:
        if second:
            if first.z < second.z and second.outer:
                if first.inner:
                    for o, t, bid in first.borders:
                        if not o and (t == second or t == ANY):
                            return bid
                for o, t, bid in second.borders:
                    if o and (t == first or t == ANY):
                        return bid
            elif first.inner:
                for o, t, bid in first.borders:
                    if not o and (t == second or t == ANY):
                        return bid
        elif first.zinner:
            for o, t, bid in first.borders:
                if not o and t == NONE:
                    return bid
    elif second and second.zouter:
        for o, t, bid in second.borders:
            if o and t == NONE:
                return bid
    return None

OFFS = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]

def borders_for(floor, x, y, optional):
    me = floor.get((x, y))
    nb = [[False, floor.get((x + dx, y + dy))] for dx, dy in OFFS]
    clusters = []  # [z, borderid, align]
    def push(z, bid, align):
        for c in clusters:
            if c[1] == bid:
                c[2] |= align
                c[0] = max(c[0], z)
                return
        clusters.append([z, bid, align])
    for i in range(8):
        if nb[i][0]:
            continue
        other = nb[i][1]
        if me:
            if other:
                if other is me:
                    continue
                if other.outer or me.inner:
                    td = 0
                    for j in range(i, 8):
                        if not nb[j][0] and nb[j][1] is other:
                            nb[j][0] = True
                            td |= 1 << j
                    if td:
                        if other.optional and optional:
                            clusters.append([0x7FFFFFFF, other.optional, td])
                        bid = brush_to(me, other)
                        if bid:
                            push(other.z, bid, td)
            elif me.zinner:
                td = 0
                for j in range(i, 8):
                    if not nb[j][0] and not nb[j][1]:
                        nb[j][0] = True
                        td |= 1 << j
                if td:
                    bid = brush_to(me, None)
                    if bid:
                        clusters.append([5000, bid, td])
                continue
        elif other and other.zouter:
            td = 0
            for j in range(i, 8):
                if not nb[j][0] and nb[j][1] is other:
                    nb[j][0] = True
                    td |= 1 << j
            if td:
                bid = brush_to(None, other)
                if bid:
                    clusters.append([other.z, bid, td])
                if other.optional and optional:
                    clusters.append([0x7FFFFFFF, other.optional, td])
        nb[i][0] = True
    clusters.sort(key=lambda c: c[0])
    items = []
    while clusters:
        z, bid, align = clusters.pop()
        tiles = BORDERS[bid]
        for d in directions(align):
            if d in tiles:
                items.append(tiles[d])
            else:
                pair = {9: (4, 1), 10: (2, 1), 12: (3, 4), 11: (3, 2)}.get(d)
                if pair:
                    for p in pair:
                        if p in tiles:
                            items.append(tiles[p])
    return items

# ---------------------------------------------------------------------------
# A ilha, como no mapa do Tibia: o topo de grama fica no andar de cima (z=6) e embaixo dele
# ha andares de montanha (z=7, 8). O cliente desenha cada andar de cima deslocado 1 tile para
# cima/esquerda, entao a montanha de z=7 fica nas posicoes (x-1, y-1) do topo para ficar
# exatamente embaixo dele na tela; o miolo da montanha (1128) nunca aparece, so as bordas
# dela (encosta e cascalho) que sobram embaixo e a direita: e isso que da a altura.
# A grama contra o vazio recebe a borda de beira de montanha (4445..4456), como no RME.
SHAPE = [  # losango, como a ilha da referencia
    '......G......',
    '.....GGG.....',
    '....GGGGG....',
    '...GGGGGGG...',
    '..GGGGGGGGG..',
    '.GGGGGGGGGGG.',
    'GGGGGGGGGGGGG',
    '.GGGGGGGGGGG.',
    '..GGGGGGGGG..',
    '...GGGGGGG...',
    '....GGGGG....',
    '.....GGG.....',
    '......G......',
]
CHAR = (6, 6)  # tile do personagem no topo
LEVELS = 2     # andares de montanha embaixo da grama
TOPZ = 6
INVISIBLE = set()
# 1128 (miolo da montanha) e um sprite 2x2 com padroes 4x4 que o UIItem corta (tamanho exato 0);
# no diorama o miolo que aparece usa o chao de rocha da montanha (1127), mesma pedra.
SUBST = {}
# a borda "interna" da montanha no mapa classico usa 1081/1082/1085 (o RME novo usa 4815/4816)
BORDERS[3] = {2: 1081, 3: 1082, 11: 1085, 12: 1082, 10: 1081, 7: 1082, 6: 1081, 8: 1085}
rnd = random.Random(11)
W, H = len(SHAPE[0]), len(SHAPE)
top = {}
for y, line in enumerate(SHAPE):
    for x, c in enumerate(line):
        if c == 'G':
            top[(x, y)] = GRASS
# Cada andar de montanha: C = o que fica embaixo do andar de cima (posicoes - (1,1), coberto
# por ele na tela) mais uma faixa de 1 tile ao sul e ao leste, que fica descoberta e mostra a
# face da montanha (1081/1082/1085) com o cascalho na frente. Dois andares = paredao em degraus.
def under(area):
    # 1128 e um bloco de 1 andar: o topo dele e desenhado 1 tile acima/esquerda da base, ou seja,
    # na mesma posicao de tela do andar de cima. Logo a montanha de z+1 usa as MESMAS coordenadas
    # do topo; a base dos tiles da beira sul/leste fica descoberta e mostra a face (1082/1081/1085).
    return {p: MOUNTAIN for p in area}
def with_foot(area):
    # pe da montanha: tiles ao sul/leste dela ganham chao de rock soil (o cascalho fica em cima)
    out = dict(area)
    for (x, y) in list(area):
        for q in ((x + 1, y), (x, y + 1), (x + 1, y + 1)):
            if q not in area:
                out[q] = ROCKSOIL
    return out
level = top
stack_levels = []
for lv in range(1, LEVELS + 1):
    level = under({p: b for p, b in level.items() if b is not ROCKSOIL})
    stack_levels.append((TOPZ + lv, level))
    level = stack_levels[-1][1]
floors = list(reversed(stack_levels)) + [(TOPZ, top)]

# objetos do topo (alem das bordas): (x, y) -> lista de ids
DECOR = {
    (CHAR[0] - 1, CHAR[1]): [2110],          # braseiros acesos
    (CHAR[0] + 1, CHAR[1]): [2110],
    (5, 2): [3614], (8, 3): [3681], (2, 6): [1840], (9, 8): [3632], (6, 10): [3698],
    (7, 2): [1781], (4, 9): [1780], (10, 6): [3681],
}
PLANTS = [3685, 3686, 3687, 3691, 3693, 3694, 3697]
MOSS = [4569, 4571, 4573, 4574, 4575, 4576, 4578, 4581, 4583]

out = []
for z, floor in floors:
    lift = z - TOPZ  # andares de baixo descem 1 tile por andar na tela
    xs = [p[0] for p in floor]; ys = [p[1] for p in floor]
    for y in range(min(ys) - 1, max(ys) + 2):
        for x in range(min(xs) - 1, max(xs) + 2):
            stack = []
            b = floor.get((x, y))
            if b:
                stack.append(rnd.choice(b.items) if b is not GRASS else (4515 if rnd.random() < 0.6 else rnd.randint(4516, 4530)))
            # cascalho opcional em volta da montanha (o "pe" de pedras da encosta)
            stack += borders_for(floor, x, y, optional=(b is None and floor is not top))
            if floor is top and b:
                if (x, y) == CHAR:
                    stack.append(543)  # selo de pedra
                elif rnd.random() < 0.3:
                    stack.append(rnd.choice(MOSS))
                stack += DECOR.get((x, y), [])
                if (x, y) not in DECOR and (x, y) != CHAR and rnd.random() < 0.08:
                    stack.append(rnd.choice(PLANTS))
            # encosta ao norte/oeste da montanha: no mapa real fica sob o planalto; aqui nao ha
            # planalto ali, entao so desenhamos o pe da montanha que fica ao sul/leste dela
            if floor is not top and not b and not any((x + dx, y + dy) in floor for dx, dy in ((0, -1), (-1, 0), (-1, -1))):
                continue
            # regra do cliente: o tile some se um andar de cima tem chao na mesma posicao da tela
            if any((x + (z - z2), y + (z - z2)) in f2 for z2, f2 in floors if z2 < z):
                continue
            stack = [SUBST.get(i, i) for k, i in enumerate(stack) if (k == 0 or stack[k - 1] != i) and i not in INVISIBLE]
            if stack:
                out.append((lift, x, y, stack, floor is top and (x, y) == CHAR, z))

minx = min(o[1] + o[0] for o in out) - 1
miny = min(o[2] + o[0] for o in out) - 1
maxx = max(o[1] + o[0] for o in out) + 1
maxy = max(o[2] + o[0] for o in out) + 1
with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
    f.write('-- Gerado por tools/theme/ferro_brasa/diorama_gen.py (regras de borda do RME). Nao editar a mao.\n')
    f.write('-- { x, y, { pilha: chao, bordas, objetos }, personagem?, mapa x, mapa y, andar }\n')
    f.write('-- x/y = tela (ja com o deslocamento do andar); mapa x/y/andar = posicao real (padroes dos sprites)\n')
    f.write('DIORAMA_MAP = {\n')
    f.write('    width = %d, height = %d,\n' % (maxx - minx + 1, maxy - miny + 1))
    f.write('    tiles = {\n')
    for lift, x, y, stack, ch, z in out:
        f.write('        { %d, %d, { %s }, %s, %d, %d, %d },\n' % (x + lift - minx, y + lift - miny, ', '.join(map(str, stack)),
                'true' if ch else 'false', 1000 + x, 1000 + y, z))
    f.write('    },\n}\n')
print('ok', len(out), 'tiles', maxx - minx + 1, 'x', maxy - miny + 1, '->', os.path.abspath(OUT))
