#!/usr/bin/env python3
"""Icones das marcacoes do minimapa, a seta do jogador e os icones do Improvement Tracker.

Uso: python tools/minimap/build_icons.py
Saida em data/images/game/minimap: marks.png (13x13 por tipo, na ordem de ICONS; depois 26x26 e 9x9)
e player.png (norte, leste, sul, oeste, 17x17 cada).
A ordem tem que ser a mesma de MARKS em modules/game_minimap/marks.lua.
E data/images/game/improvements.png (13x13 cada, ordem de ICON em modules/game_improvements).
"""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "data/images/game/minimap"
INK = (18, 12, 7, 255)
PALETTE = {
    "o": "#ff9a3c", "O": "#ffc27a", "d": "#8a5a30", "g": "#e0a83e", "G": "#ffd877", "w": "#fff4d6",
    "t": "#d8b078", "T": "#a87c46", "p": "#7a4fd0", "P": "#b48cff", "c": "#f7ead0", "C": "#cbb48a",
    "r": "#d04a36", "R": "#ff8a70", "m": "#3f7ae0", "M": "#8ab4ff", "i": "#d9dde2", "I": "#8f98a3",
    "b": "#7a4a22", "B": "#b87536", "s": "#f2ead8", "n": "#4f9ad0", "k": "#c8a878", "v": "#4f9e57", "V": "#86d48a",
}
ICONS = [
    ("down", "....OOo....|....OOo....|....OOo....|....OOo....|.OOOOOOooo.|..OOOOooo..|...OOooo...|....ooo....|dd...o...dd|ddd.....ddd|.ddddddddd."),
    ("up", "g...g......|ggggg..w...|g...g.www..|g...gwwwww.|ggggg..w...|g...g..w...|ggggg..w...|g...g..w...|g...g......|ggggg......|g...g......"),
    ("rope", ".....t.....|.....tT....|......t....|.....tT....|....tT.....|.....tT....|...ttttt...|..tT...tT..|..t.....t..|..tT...tT..|...ttttt..."),
    ("portal", "...ppppp...|..pPPPPPp..|.pPPwwwPPp.|pPPw...wPPp|pPw..w..wPp|pPw.www.wPp|pPw..w..wPp|pPPw...wPPp|.pPPwwwPPp.|..pPPPPPp..|...ppppp..."),
    ("temple", "....ccc....|...c...c...|...c...c...|....c.c....|ccccccccccc|cCCCcccCCCc|....ccc....|....cCc....|....cCc....|....cCc....|....ccc...."),
    ("depot", "...........|.BBBBBBBBB.|BBBBBBBBBBB|BbbbbbbbbbB|bbbbGGGbbbb|BBBBGwGBBBB|BBBBGGGBBBB|BbbbbbbbbbB|BBBBBBBBBBB|bbbbbbbbbbb|..........."),
    ("boat", ".....s.....|.....ss....|...s.sss...|..ss.ssss..|.sss.sssss.|.....s.....|nnnnnnnnnnn|.nnnnnnnnn.|..nnnnnnn..|...........|..........."),
    ("bank", "...ggggg...|..gGGGGGg..|.gGGwwwGGg.|gGGwGGGwGGg|gGGwGGGGGGg|gGGGwwwGGGg|gGGGGGGwGGg|gGGwGGGwGGg|.gGGwwwGGg.|..gGGGGGg..|...ggggg..."),
    ("shop", "....kkk....|...k...k...|...k...k...|.VVVVVVVVV.|.VvvvvvvvV.|.VvvwwwvvV.|.VvwvvvvvV.|.VvvwwwvvV.|.VvvvvvwvV.|.VvvwwwvvV.|.VVVVVVVVV."),
]

IMPROVEMENTS = [
    ("xp", ".....G.....|.....G.....|....GGG....|....GwG....|GGGGGwGGGGG|.GGwwwwwGG.|..GGwwwGG..|..GGwwwGG..|.GGGGwGGGG.|.GGG...GGG.|.GG.....GG."),
    ("boost", ".....G.....|....GGG....|...GGGGG...|..GGG.GGG..|.GGG.G.GGG.|.GG.GGG.GG.|...GGGGG...|..GGG.GGG..|.GGG...GGG.|.GG.....GG.|..........."),
    ("stamina", "......GG...|.....GGG...|....GGG....|...GGG.....|..GGwGGGG..|.GGwwwGGG..|...GGwGG...|....GGG....|...GGG.....|..GGG......|..GG......."),
    ("party", "...........|..gg...gg..|.gGGg.gGGg.|.gGGg.gGGg.|..gg...gg..|.gggg.gggg.|gGGGGgGGGGg|gGGGGgGGGGg|gGGGGgGGGGg|...........|..........."),
    ("food", "......oooo.|....ooOOOo.|...oOOOOOoo|...oOOOOOoo|...oOOOOoo.|...oOOOoo..|..coooo....|.ccc.......|cccc.......|cc.c.......|.c........."),
    ("crit", "i.........i|ii...r...ii|.ii..r..ii.|..ii.r.ii..|...iiRii...|.rrrRwRrrr.|...iiRii...|..ii.r.ii..|.gg..r..gg.|gg...r...gg|b.........b"),
    ("life", "...........|.rrr...rrr.|rRRrr.rrrrr|rRRrrrrrrrr|rrrrrrrrrrr|rrrrrrrrrrr|.rrrrrrrrr.|..rrrrrrr..|...rrrrr...|....rrr....|.....r....."),
    ("mana", ".....m.....|....mmm....|....mMm....|...mMMmm...|...mMmmm...|..mMMmmmm..|..mMmmmmm..|..mMmmmmm..|..mmmmmmm..|...mmmmm...|....mmm...."),
    ("forge", "...........|.....o.....|....oOo....|...........|IiiiiiiiiI.|.IiiiiiiiII|...IiiI....|...IiiI....|..IiiiiI...|.IIIIIIIII.|.IIIIIIIII."),
    ("account", "...........|G....G....G|Gg..GGG..gG|.G.gGGGg.G.|.GGGGwGGGG.|.GGGwwwGGG.|.GGGGwGGGG.|.gGGGGGGGg.|...........|.ggggggggg.|..........."),
    ("damage", ".........ii|........iii|.......iiI.|......iiI..|.....iiI...|....iiI....|.g.iiI.....|.ggiI......|..gg.......|.bbgg......|bb........."),
    ("defense", "ggggggggggg|gGGGGcCCCCg|gGGGGcCCCCg|gGGGGcCCCCg|gcccccccccg|gCCCCcGGGGg|gCCCCcGGGGg|.gCCCcGGGg.|.gCCCcGGGg.|..gCCcGGg..|...ggggg..."),
    ("loot", ".....k.....|...kkkkk...|....kkk....|...BBBBB...|..BBBGBBB..|.BBBGGGBBB.|.BBBGBBBBB.|.BBBGGGBBB.|.BBBBBGBBB.|.BBBGGGBBB.|..BBBBBBB.."),
]


def rgba(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) + (255,)


def glyph(art):
    im = Image.new("RGBA", (13, 13))
    dots = {}
    for y, row in enumerate(art.split("|")):
        assert len(row) == 11, row
        for x, ch in enumerate(row):
            if ch != ".":
                dots[x + 1, y + 1] = PALETTE[ch]
    for (x, y) in dots:
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                im.putpixel((x + dx, y + dy), INK)
    for (x, y), color in dots.items():
        im.putpixel((x, y), rgba(color))
    return im


def main():
    sheet = Image.new("RGBA", (26 * len(ICONS), 48))
    for i, (name, art) in enumerate(ICONS):
        im = glyph(art)
        sheet.paste(im, (i * 13, 0))
        sheet.paste(im.resize((26, 26), Image.NEAREST), (i * 26, 13))
        sheet.paste(im.convert("RGBa").resize((9, 9), Image.LANCZOS).convert("RGBA"), (i * 9, 39))
    sheet.save(OUT / "marks.png")

    extra = Image.new("RGBA", (13 * len(IMPROVEMENTS), 13))
    for i, (name, art) in enumerate(IMPROVEMENTS):
        extra.paste(glyph(art), (i * 13, 0))
    extra.save(OUT.parent / "improvements.png")

    k = 16
    arrow = Image.new("RGBA", (17 * k, 17 * k))
    d = ImageDraw.Draw(arrow)

    def poly(points, color):
        d.polygon([(x * k, y * k) for x, y in points], fill=color)
    poly([(8.5, 0), (15.8, 16.6), (8.5, 13.2), (1.2, 16.6)], INK)
    poly([(8.5, 2.6), (13.4, 13.9), (8.5, 11.5), (3.6, 13.9)], rgba("#e0a83e"))
    poly([(8.5, 2.6), (8.5, 11.5), (3.6, 13.9)], rgba("#fff0c0"))
    strip = Image.new("RGBA", (17 * 4, 17))
    for n in range(4):
        strip.paste(arrow.rotate(-90 * n).resize((17, 17), Image.LANCZOS), (17 * n, 0))
    strip.save(OUT / "player.png")


if __name__ == "__main__":
    main()
