#!/usr/bin/env python3
"""Minimapa completo do Apteris: le o mapa do servidor (.otbm) e escreve

  data/minimap/apteris.otmm                o mapa inteiro, todos os andares (o cliente carrega ao entrar)
  modules/game_minimap/marks_data.lua    marcacoes: descidas, subidas, cordas, portais, templos, barcos...

Uso (rodar de novo sempre que o mapa do servidor mudar; leva poucos minutos):

  python tools/minimap/build_minimap.py --appearances <data/things/1525/appearances-*.dat> \
      --npcs D:/Devops/apteris/mapa/otservbr-npc.xml --npcs D:/Devops/apteris/mapa/custom/otservbr-custom-npc.xml \
      D:/Devops/apteris/mapa/otservbr.otbm D:/Devops/apteris/mapa/custom/otservbr-custom.otbm

Cores e caminhada seguem a mesma regra do cliente (src/client/tile.cpp, getMinimapColorByte e isWalkable).
npc_roles.txt diz que NPC e banco, viagem ou loja; os ids abaixo vem do items.xml do servidor
(floorchange, type=ladder/teleport/depot) e de data/global.lua (ropeSpots).
"""
import argparse
import re
import struct
import time
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]


def ids(text):
    out = set()
    for part in text.split():
        a, _, b = part.partition("-")
        out.update(range(int(a), int(b or a) + 1))
    return out


# tipos de marcacao (a ordem tem que ser a mesma de MARKS em modules/game_minimap/marks.lua)
DOWN, UP, ROPE, PORTAL, TEMPLE, DEPOT, BOAT, BANK, SHOP = range(1, 10)

ITEMS = {
    DOWN: ids("""30452-30453 877 7181-7182 7476-7479 8658 8932 293 385 394 594 595 607 609 610 615 868 5731 7515-7518
        7520-7521 7737 7755 12203 17239 19143 19220 20344 21342 21344 28655 43372 6754-6756 12961 20469-20473 20488-20489
        433 482-483 12799 874 7522 8144 1066 15145-15146 8709 294 1067 1080 21971 21972 33709 600-601 604-605 6127-6130
        6917-6924 7729-7736 16696-16703 16785-16792 18642-18649 22157 22748 27628 38831-38832 23364 21034 21973 413-414
        428 437-438 469 566-567 859 4823-4826 5081 8690 14133-14135 16265-16272 20259-20263 20328-20332 49161 485 369-370
        411-412 432 434 476 484 1156 5544 5691 5763 6172-6173 7053 7767-7768 31168 32020 34166 34255 50069-50072
        50082-50085 12236 50121 166-167 435 593 606 608 867 21341"""),
    UP: ids("""24806 1950 1960 1969 2194 2196 6909 7542 13576 13579 13582 13716 14932 15108 16680 16688 18650 23862 25020
        28361 29113 29141 30761 30824 30908 30916 33179 33208 33237 33260 36448 37968 44900 44946 45158 45399 49661 5033
        20496 20755 21564 39923 40263 40279 40432 42395 42632 42969 31907 856 20255 8830 8657 11707 15144 24810 1956 1966
        1975 6915 7548 11365 13341 13559 13561 13564 13722 14938 15114 16686 16694 18656 23858 25016 27629 28357 29109
        29137 30757 30820 30904 30912 33175 33204 33233 33256 36444 37964 39721 44896 44942 45154 45395 49657 49937 5037
        19590 49778 1947 5258 17394 20491 20750 21570 22156 22517 22565 39919 40262 40281 40296 40428 42391 42619 42965
        43130 44271 1977 10206 20224 20253 1958 24812 1954 1964 1973 6913 7546 13585 13588 13591 13720 14936 15112 16684
        16692 18654 23864 25022 28363 29115 29143 30763 30826 30910 30918 33181 33210 33239 33262 34165 36450 37970 44902
        44948 45160 45401 5039 20124 20333-20336 20494 20753 21568 39925 40434 42397 42623 42971 43134 855 7888 20256 8831
        11709 24808 1952 1962 1971 2192 2198 6911 7544 7887 13342 13567 13570 13573 13718 14934 15110 16682 16690 18652
        23860 25018 28359 29111 29139 30759 30822 30906 30914 33177 33206 33235 33258 36446 37966 39722 44898 44943 45156
        45397 49659 5035 19591 5257 5259 17395 20492 20751 21566 22566 22749 39921 40298 40302 40430 42393 42621 42967
        43132 1978 20225 20254 17230 7881
        20474-20475 1948 1968 9116 28656 31262 33770 34243 48493 48494 50122 50123 5542 43374 31129 31130"""),
    ROPE: ids("386 421 7762 12202 12936 14238 17238 23363 21965-21968 12935"),
    PORTAL: ids("""25047-25058 12796 27658 32979 33004-33007 21741 15320 19243 11552-11554 1949 5022-5023 34111 36973 37000
        37001 37065 35502 775 1959 29979 29980 20142-20143 21743 8193 27589-27590 22761 23482-23484 28672-28673 21739 21740
        22106 22747"""),
    DEPOT: ids("3497-3500"),
}
BOATS = ids("1756-1758 1761-1763")
KIND = {i: kind for kind, group in ITEMS.items() for i in group}
# ate quantos sqm duas marcacoes iguais contam como uma so (escada larga, rampa, sala do depot)
MERGE = {DOWN: 2, UP: 2, ROPE: 1, PORTAL: 2, DEPOT: 14, TEMPLE: 0, BOAT: 3, BANK: 3, SHOP: 0}


# ------------------------------------------------------------ appearances.dat
def varint(b, i):
    r = s = 0
    while True:
        c = b[i]
        i += 1
        r |= (c & 127) << s
        if c < 128:
            return r, i
        s += 7


def fields(b):
    i, n = 0, len(b)
    while i < n:
        key, i = varint(b, i)
        kind = key & 7
        if kind == 0:
            v, i = varint(b, i)
        elif kind == 2:
            size, i = varint(b, i)
            v = b[i:i + size]
            i += size
        elif kind == 5:
            v, i = b[i:i + 4], i + 4
        else:
            v, i = b[i:i + 8], i + 8
        yield key >> 3, v


class Item:
    __slots__ = ("ground", "speed", "order", "unpass", "avoid", "color")


def load_items(path):
    out = {}
    for tag, obj in fields(Path(path).read_bytes()):
        if tag != 1:
            continue
        ident, flags = 0, b""
        for t, v in fields(obj):
            if t == 1:
                ident = v
            elif t == 3:
                flags = v
        it = Item()
        it.ground, it.speed, it.order, it.unpass, it.avoid, it.color = False, 100, 5, False, False, 0
        f = dict(fields(flags))
        if 1 in f:
            it.ground, it.order = True, 0
            it.speed = dict(fields(f[1])).get(1, 0)
        elif f.get(2):
            it.order = 1
        elif 3 in f:
            it.order = 2
        elif 4 in f:
            it.order = 3
        it.unpass, it.avoid = bool(f.get(13)), bool(f.get(16))
        if 30 in f:
            it.color = dict(fields(f[30])).get(1, 0)
        out[ident] = it
    return out


# ------------------------------------------------------------------ otbm
NODE = re.compile(rb"([\xfe\xff])((?:[^\xfd-\xff]|\xfd[\s\S])*)")
ESC = re.compile(rb"\xfd([\s\S])")
BLOCK = 64
EMPTY = bytes((0, 255, 10)) * (BLOCK * BLOCK)
SEEN, NOT_PATHABLE, NOT_WALKABLE, FROM_FILE = 1, 2, 4, 16    # iguais a src/client/minimap.h


class Builder:
    def __init__(self, items):
        self.items = items
        self.blocks = {}
        self.marks = []      # (z, tipo, x, y, nome)
        self.tiles = 0
        self.unknown = set()

    def finish_tile(self, x, y, z, things):
        items = self.items
        ground = None
        color, best = 255, -1
        flags = SEEN | FROM_FILE
        for i in things:
            it = items.get(i)
            if it is None:
                self.unknown.add(i)
                continue
            if it.ground:
                ground = it
            if it.unpass:
                flags |= NOT_WALKABLE
            if it.avoid:
                flags |= NOT_PATHABLE
            if it.color and it.order <= 3 and it.order >= best:
                color, best = it.color, it.order
            kind = KIND.get(i)
            if kind:
                self.marks.append((z, kind, x, y, ""))
            elif i in BOATS:
                self.marks.append((z, BOAT, x, y, ""))
        if ground is None:
            flags |= NOT_WALKABLE
        key = (z, x // BLOCK, y // BLOCK)
        block = self.blocks.get(key)
        if block is None:
            block = self.blocks[key] = bytearray(EMPTY)
        o = ((y % BLOCK) * BLOCK + x % BLOCK) * 3
        block[o] = flags
        block[o + 1] = color
        block[o + 2] = min(255, -(-(ground.speed if ground else 100) // 10))
        self.tiles += 1

    def read(self, path):
        data = Path(path).read_bytes()
        stack = []            # (tipo, ...) dos nos abertos
        bx = by = bz = 0
        tile = None
        for m in NODE.finditer(data, 4):
            if m.group(1) == b"\xff":
                if stack:
                    if stack.pop() in (5, 14) and tile:
                        self.finish_tile(*tile)
                        tile = None
                continue
            raw = m.group(2)
            if b"\xfd" in raw:
                raw = ESC.sub(rb"\1", raw)
            kind = raw[0] if raw else 0
            parent = stack[-1] if stack else None
            stack.append(kind)
            if kind == 6:
                # so os itens direto no chao (o que esta dentro de bau nao conta)
                if parent in (5, 14) and tile:
                    tile[3].append(raw[1] | raw[2] << 8)
            elif kind == 5 or kind == 14:
                x, y = bx + raw[1], by + raw[2]
                things = []
                i = 3 if kind == 5 else 7
                while i < len(raw):
                    if raw[i] == 3:
                        i += 5
                    elif raw[i] == 9:
                        things.append(raw[i + 1] | raw[i + 2] << 8)
                        i += 3
                    else:
                        break
                tile = (x, y, bz, things)
            elif kind == 4:
                bx, by, bz = struct.unpack_from("<HHB", raw, 1)
            elif kind == 13:
                size = struct.unpack_from("<H", raw, 5)[0]
                name = raw[7:7 + size].decode("latin1")
                x, y, z = struct.unpack_from("<HHB", raw, 7 + size)
                if x and y:
                    self.marks.append((z, TEMPLE, x, y, name))

    def npcs(self, path, roles):
        for group in ET.parse(path).getroot():
            cx, cy = int(group.get("centerx")), int(group.get("centery"))
            for npc in group:
                name = npc.get("name")
                role = roles.get(name, "")
                kind = BANK if "B" in role else BOAT if "T" in role else SHOP if "S" in role else None
                if kind:
                    self.marks.append((int(npc.get("z")), kind, cx + int(npc.get("x")), cy + int(npc.get("y")), name))

    def merged(self):
        groups = {}
        for z, kind, x, y, name in self.marks:
            groups.setdefault((z, kind), []).append((x, y, name))
        out = []
        for (z, kind), points in groups.items():
            reach = MERGE[kind]
            points = sorted(set(points), key=lambda p: (not p[2], p))
            grid, parent = {}, list(range(len(points)))

            def root(i):
                while parent[i] != i:
                    parent[i] = parent[parent[i]]
                    i = parent[i]
                return i
            cell = max(1, reach)
            for i, (x, y, _) in enumerate(points):
                for gx in range(x // cell - 1, x // cell + 2):
                    for gy in range(y // cell - 1, y // cell + 2):
                        for j in grid.get((gx, gy), ()):
                            if max(abs(points[j][0] - x), abs(points[j][1] - y)) <= reach:
                                a, b = root(i), root(j)
                                parent[max(a, b)] = min(a, b)
                grid.setdefault((x // cell, y // cell), []).append(i)
            sets = {}
            for i in range(len(points)):
                sets.setdefault(root(i), []).append(points[i])
            for members in sets.values():
                named = [p for p in members if p[2]]
                if named and kind in (BOAT, BANK):
                    out.extend((z, kind, p[0], p[1], p[2]) for p in named)
                    continue
                # o ponto do grupo mais perto do centro dele
                mx = sum(p[0] for p in members) / len(members)
                my = sum(p[1] for p in members) / len(members)
                # rampa comprida de montanha: uma marcacao a cada 12 sqm
                chosen = []
                for p in sorted(members, key=lambda p: (p[0] - mx) ** 2 + (p[1] - my) ** 2):
                    if all(max(abs(p[0] - c[0]), abs(p[1] - c[1])) >= (40 if kind == DEPOT else 12) for c in chosen):
                        chosen.append(p)
                out.extend((z, kind, p[0], p[1], p[2]) for p in chosen)
        # barco sem capitao por perto e so enfeite
        out = [m for m in out if m[1] != BOAT or m[4]]
        return sorted(set(out))


def write_otmm(path, blocks):
    head = struct.pack("<IHHI", 0x4D4D544F, 0, 1, 0)
    desc = b"OTMM 1.0"
    head += struct.pack("<H", len(desc)) + desc
    head = head[:4] + struct.pack("<H", len(head)) + head[6:]
    parts = [head]
    for (z, bx, by), tiles in sorted(blocks.items()):
        packed = zlib.compress(bytes(tiles), 9)
        parts.append(struct.pack("<HHBH", bx * BLOCK, by * BLOCK, z, len(packed)))
        parts.append(packed)
    parts.append(struct.pack("<HHB", 65535, 65535, 255))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"".join(parts))


def write_marks(path, marks):
    plain, named = {}, []
    for z, kind, x, y, name in marks:
        if name:
            named.append((z, kind, x, y, name))
        else:
            plain.setdefault((z, kind), []).append("%d,%d" % (x, y))
    lines = ["-- Gerado por tools/minimap/build_minimap.py; nao editar a mao.",
             "-- points: { andar, tipo, 'x,y x,y ...' }; named: { andar, tipo, x, y, nome }",
             "MINIMAP_MARKS = {", "  points = {"]
    for (z, kind), pts in sorted(plain.items()):
        lines.append("    { %d, %d, '%s' }," % (z, kind, " ".join(pts)))
    lines += ["  },", "  named = {"]
    for z, kind, x, y, name in named:
        lines.append('    { %d, %d, %d, %d, "%s" },' % (z, kind, x, y, name.replace('"', '\\"')))
    lines += ["  }", "}", ""]
    path.write_text("\n".join(lines), encoding="utf-8", newline="\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("maps", nargs="+")
    ap.add_argument("--appearances", required=True)
    ap.add_argument("--npcs", action="append", default=[])
    ap.add_argument("--otmm", default=str(REPO / "data/minimap/apteris.otmm"))
    ap.add_argument("--marks", default=str(REPO / "modules/game_minimap/marks_data.lua"))
    args = ap.parse_args()
    start = time.time()
    b = Builder(load_items(args.appearances))
    print("itens", len(b.items))
    for path in args.maps:
        b.read(path)
        print(path, "tiles", b.tiles, "%.0fs" % (time.time() - start), flush=True)
    roles = {}
    for line in (HERE / "npc_roles.txt").read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            name, role = line.rsplit("|", 1)
            roles[name] = roles.get(name, "") + role
    for path in args.npcs:
        b.npcs(path, roles)
    marks = b.merged()
    write_otmm(Path(args.otmm), b.blocks)
    write_marks(Path(args.marks), marks)
    count = {}
    for m in marks:
        count[m[1]] = count.get(m[1], 0) + 1
    print("blocos", len(b.blocks), "marcas", count, "ids sem aparencia", len(b.unknown), "%.0fs" % (time.time() - start))
    print("otmm %.1f MB" % (Path(args.otmm).stat().st_size / 1e6))


if __name__ == "__main__":
    main()
