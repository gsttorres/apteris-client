#!/usr/bin/env python3
"""Gera modules/client_entergame/diorama_map.lua a partir de exports do Remere's
(apteris_selecao.json, formato apteris-selection-v1), um arquivo por andar.

Uso: python diorama_from_export.py saida.lua export_andar7.json export_andar6.json [...]

- Ordem de desenho: andar mais baixo (z maior) primeiro; dentro do andar, linha por linha.
- Tela: cada andar acima sobe 1 tile para cima e para a esquerda, como no cliente.
- Personagem: tile de chao do andar mais alto cercado de lava nos 4 lados (o "+").
"""
import json, sys

LAVA = {21477, 729, 730}

def main(out, files):
    tiles = []
    for f in files:
        s = json.load(open(f, encoding='utf-8'))
        tiles += s['tiles']
    zs = sorted({t['z'] for t in tiles}, reverse=True)
    top = min(zs)
    base = max(zs)
    by = {(t['x'], t['y'], t['z']): t for t in tiles}

    def ground(t):
        return t.get('ground', {}).get('id')

    def is_lava(t):
        return (t.get('ground', {}).get('name') or '').lower() == 'lava' or ground(t) in LAVA

    hero = None
    for (x, y, z), t in by.items():
        if z != top or ground(t) is None or is_lava(t):
            continue
        if all(is_lava(by.get((x + dx, y + dy, z), {})) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            hero = (x, y, z)
    if not hero:
        sys.exit('tile do personagem (cercado de lava) nao encontrado')

    def screen(x, y, z):
        off = z - top  # andar de baixo desce 1 tile por andar
        return x + off, y + off

    pts = [screen(*k) for k in by]
    minx = min(p[0] for p in pts) - 1
    miny = min(p[1] for p in pts) - 1
    maxx = max(p[0] for p in pts) + 1
    maxy = max(p[1] for p in pts) + 1

    lines = []
    for z in zs:
        for (x, y, zz) in sorted((k for k in by if k[2] == z), key=lambda k: (k[1], k[0])):
            t = by[(x, y, zz)]
            stack = ([ground(t)] if ground(t) else []) + [i['id'] for i in t.get('items', [])]
            if not stack and (x, y, zz) != hero:
                continue
            sx, sy = screen(x, y, zz)
            lines.append('        { %d, %d, { %s }, %s, %d, %d, %d },' % (
                sx - minx, sy - miny, ', '.join(map(str, stack)),
                'true' if (x, y, zz) == hero else 'false', x, y, zz))

    with open(out, 'w', encoding='utf-8', newline='\n') as fh:
        fh.write('-- Gerado por diorama_from_export.py a partir do mapa do Apteris (Remere\'s). Nao editar a mao.\n')
        fh.write('-- Origem: andares %s, personagem em %d,%d,%d.\n' % (','.join(map(str, zs)), *hero))
        fh.write('-- { x, y, { pilha: chao, bordas, objetos }, personagem?, mapa x, mapa y, andar }\n')
        fh.write('-- x/y = tela (ja com o deslocamento do andar); mapa x/y/andar = posicao real (padroes dos sprites)\n')
        fh.write('DIORAMA_MAP = {\n    width = %d, height = %d,\n    tiles = {\n' % (maxx - minx + 1, maxy - miny + 1))
        fh.write('\n'.join(lines) + '\n    },\n}\n')
    print('ok', out, len(lines), 'tiles, personagem', hero)

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2:])
