"""Apteris: gera a arte e os sons do minigame e as fontes dos titulos.
Uso (na raiz do cliente): python tools/professions/make_assets.py   (precisa de pillow, numpy e ffmpeg)"""
import subprocess, os, tempfile, wave
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
R = np.random.default_rng(7)
TTF = 'tools/theme/ferro_brasa/fonts/Cinzel[wght].ttf'
IMG, SND, FNT = 'modules/game_professions/images/', 'modules/game_professions/sounds/', 'modules/game_titles/fonts/'

# ---- fontes dos titulos: a letra do nome (Verdana Bold, sem suavizar), 2 px maior
VERDANA = 'data/fonts/ttf/verdana-bold.ttf'
PX = 13  # o nome usa 11
def dilate(m, n=1):
    for _ in range(n): m = m.filter(ImageFilter.MaxFilter(3))
    return m
def font(name, fill, border, glow=None):
    """Folha <name>; com glow, tambem <name>-glow (so o brilho, mesma medida)."""
    pad = 6 if glow else 2; f = ImageFont.truetype(VERDANA, PX)
    asc, desc = f.getmetrics(); H = asc + desc + 2 * pad
    def has(c):
        try: return bytes([c]).decode('cp1252')
        except UnicodeDecodeError: return None
    W = max(int(f.getlength(has(c))) for c in range(33, 256) if has(c)) + 2 * pad + 2
    sheets = [Image.new('RGBA', (W * 16, H * 14)) for _ in range(2)]
    for c in range(33, 256):
        ch = has(c)
        if not ch or c in (127, 160): continue
        m = Image.new('L', (W, H)); d = ImageDraw.Draw(m); d.fontmode = '1'
        d.text((pad - f.getbbox(ch)[0], pad), ch, font=f, fill=255)
        edge = dilate(m)
        out = Image.new('RGBA', (W, H))
        if glow: out.paste((14, 8, 4, 235), (0, 0), dilate(edge))  # fio escuro por fora
        out.paste(border + (255,), (0, 0), edge); out.paste(fill + (255,), (0, 0), m)
        # marca quase invisivel: as duas folhas precisam da mesma largura por letra
        right = min(W - 1, m.getbbox()[2] - 1 + pad if m.getbbox() else pad); out.putpixel((right, 0), border + (1,))
        x, y = (c - 32) % 16 * W, (c - 32) // 16 * H; sheets[0].paste(out, (x, y))
        if glow:
            g = edge.filter(ImageFilter.GaussianBlur(2.2)).point(lambda v: min(255, int(v * 1.25))); g = g.point(lambda v: 0 if v < 8 else v)
            g.paste(0, (right + 1, 0, W, H)) if right + 1 < W else None
            o = Image.new('RGBA', (W, H), glow + (0,)); o.putalpha(g); o.putpixel((right, 0), glow + (max(1, g.getpixel((right, 0))),)); sheets[1].paste(o, (x, y))
    for suffix, sheet in zip(('', '-glow'), sheets[:2 if glow else 1]):
        sheet.save(FNT + name + suffix + '.png')
        open(FNT + name + suffix + '.otfont', 'w', newline='\n').write(
            f'Font\n  name: {name}{suffix}\n  texture: {name}{suffix}\n  height: {H}\n  glyph-size: {W} {H}\n  space-width: {4 + 2 * pad}\n  spacing: {-(2 * pad - (3 if glow else 2))} 0\n')
    print(name, W, H)
# Gu (2026-12-13): letra clara com um fio escuro fino, sem brilho nem borda dupla (legivel)
font('title-god', (255, 255, 255), (0, 0, 0))
font('title-adm', (255, 222, 40), (0, 0, 0))
font('title-gm', (110, 200, 255), (0, 0, 0))
font('title-player', (255, 226, 150), (0, 0, 0))
import sys
if '--fonts-only' in sys.argv: sys.exit(0)

# ---- minigame
def noise(w, h, scales=((4, 1), (9, .9), (22, .8))):
    out = np.zeros((h, w))
    for s, k in scales:
        n = Image.fromarray((R.random((h // s + 2, w // s + 2)) * 255).astype('uint8')).resize((w, h), Image.BICUBIC)
        out += np.asarray(n) / 255. * k
    out -= out.min(); return out / out.max()
W, H, K = 440, 56, 3  # K: desenha 3x maior e reduz
w, h = W * K, H * K
pts = []
for gx in range(-1, 24):
    for gy in range(-1, 4):
        pts.append(((gx + .5 + R.uniform(-.46, .46)) * w / 22, (gy + .5 + R.uniform(-.4, .4)) * h / 2.7))
pts = np.array(pts); yy, xx = np.mgrid[0:h, 0:w]
wob = (noise(w, h, ((14, 1), (30, 1))) - .5) * 26  # bordas das lascas meio tortas
d1 = np.full((h, w), 1e9); d2 = d1.copy(); cell = np.zeros((h, w), int)
for n_, (a, b) in enumerate(pts):
    dd = np.hypot(xx - a + wob, yy - b + wob * .6)
    near = dd < d1
    d2 = np.where(near, d1, np.minimum(d2, dd)); cell = np.where(near, n_, cell); d1 = np.where(near, dd, d1)
tone = R.uniform(.13, .30, len(pts)); ang = R.uniform(0, 2 * np.pi, len(pts))
cx, cy = pts[cell][..., 0], pts[cell][..., 1]
lum = tone[cell] + ((xx - cx) * np.cos(ang)[cell] + (yy - cy) * np.sin(ang)[cell]) / (w / 22) * .05
lum += np.clip(((cx - xx) + (cy - yy)) / (w / 22), -1, 1) * .10  # luz de cima, pela esquerda
lum = np.round(lum * 26) / 26                                     # poucos tons: cara de desenho
gap = d2 - d1
lum = np.where((gap < 13) & ((xx - cx) + (yy - cy) < 0), lum + .13, lum)   # quina iluminada
lum = np.where((gap < 13) & ((xx - cx) + (yy - cy) >= 0), lum * .62, lum)  # quina na sombra
lum = np.where(gap < 5, .025, lum)                                         # rachadura
lum += (noise(w, h, ((3, 1), (7, 1))) - .5) * .035
lum *= 1.08 - .5 * (yy / h) ** 2
rgb = np.stack([lum * 250, lum * 238, lum * 236], -1)
# contorno irregular da pedra
def edge(seed):
    q = np.random.default_rng(seed); kx = np.arange(0, w + 60, 46); return np.interp(np.arange(w), kx, q.uniform(1, 5, kx.size)) * K
top, bot = edge(3), h - 1 - edge(5); x_ = np.arange(w)
def inside(m): return (yy >= top[x_] + m) & (yy <= bot[x_] - m) & (xx >= 3 * K + m) & (xx <= w - 1 - 3 * K - m)
rgb[~inside(5)] = (8, 6, 5)
rim = inside(5) & ~inside(10) & (yy < h / 2); rgb[rim] = rgb[rim] * 1.5 + 22
alpha = np.where(inside(0), 255, 0)
rock = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha]).astype('uint8')).resize((W, H), Image.LANCZOS)
rock.save(IMG + 'rock.png')
white = Image.new('RGBA', (W, H), (255, 255, 255, 0)); white.putalpha(rock.getchannel('A')); white.save(IMG + 'flash.png')

def fissure(w, h, base, hot, amp, name):
    im = np.zeros((h, w, 4)); c = w / 2; off = 0
    for yy in range(h):
        off = off * .8 + R.uniform(-1, 1) * amp
        for xx in range(w):
            t = abs(xx + .5 - c) / (w / 2)
            edge = 1 - t ** 3
            v = np.exp(-((xx + .5 - c - off * 3) / (w * .16)) ** 2)
            col = [base[i] + (hot[i] - base[i]) * v for i in range(3)]
            im[yy, xx] = col + [min(255, 255 * edge * (.5 + .5 * v))]
    Image.fromarray(im.astype('uint8')).filter(ImageFilter.GaussianBlur(.7)).save(IMG + name)
fissure(96, 42, (186, 64, 12), (255, 150, 40), 1.6, 'fissure.png')
fissure(32, 42, (255, 176, 50), (255, 248, 200), .9, 'core.png')

def ss(w, h, fn, name):
    S = 4; im = Image.new('RGBA', (w * S, h * S)); fn(ImageDraw.Draw(im), S); im.resize((w, h), Image.LANCZOS).save(IMG + name)
def marker(d, S):
    P = lambda *p: [(a * S, b * S) for a, b in p]
    d.rectangle([6.3 * S, 8 * S, 8.7 * S, 64 * S], fill=(0, 0, 0, 170)); d.rectangle([6.9 * S, 8 * S, 8.1 * S, 64 * S], fill=(255, 255, 255, 255))
    for o in (0, 1):
        f = (lambda y: y) if not o else (lambda y: 72 - y)
        d.polygon(P((0, f(0)), (15, f(0)), (7.5, f(13))), fill=(20, 12, 6, 255)); d.polygon(P((1.8, f(1.2)), (13.2, f(1.2)), (7.5, f(10.8))), fill=(240, 222, 190, 255)); d.polygon(P((1.8, f(1.2)), (7.5, f(1.2)), (7.5, f(10.8))), fill=(196, 168, 122, 255))
ss(15, 72, marker, 'marker.png')
def pip(fill, ring, kind):
    def fn(d, S):
        P = lambda *p: [(a * S, b * S) for a, b in p]
        d.polygon(P((15, 0), (30, 15), (15, 30), (0, 15)), fill=(10, 7, 5, 255)); d.polygon(P((15, 1.5), (28.5, 15), (15, 28.5), (1.5, 15)), fill=ring + (255,)); d.polygon(P((15, 4), (26, 15), (15, 26), (4, 15)), fill=fill + (255,))
        if kind == 'ore':
            for q, c in (([(10, 13), (15, 8), (20, 13), (15, 22)], (255, 196, 70)), ([(15, 8), (20, 13), (15, 14)], (255, 240, 180)), ([(10, 13), (15, 14), (15, 22)], (196, 120, 24))): d.polygon(P(*q), fill=c + (255,))
        if kind == 'stone':
            d.polygon(P((9, 18), (11, 12), (16, 10), (21, 14), (20, 19), (14, 21)), fill=(140, 132, 124, 255)); d.polygon(P((11, 12), (16, 10), (15, 15)), fill=(190, 182, 172, 255))
        if kind == 'miss':
            for q in (((11, 11), (19, 19)), ((19, 11), (11, 19))): d.line(P(*q), fill=(235, 96, 80, 255), width=int(2.4 * S))
        if kind == 'now': d.polygon(P((15, 10), (20, 15), (15, 20), (10, 15)), fill=(255, 168, 60, 255))
    return fn
for k, f, r in (('empty', (24, 18, 13), (74, 56, 36)), ('now', (44, 24, 10), (240, 150, 50)), ('ore', (70, 40, 8), (255, 205, 90)), ('stone', (40, 37, 34), (130, 122, 112)), ('miss', (48, 14, 10), (170, 60, 48))): ss(30, 30, pip(f, r, k), f'pip_{k}.png')

# ---- sons
SR = 44100
def t(sec): return np.arange(int(SR * sec)) / SR
def noise_burst(sec, dec): x = t(sec); return R.uniform(-1, 1, x.size) * np.exp(-x * dec)
def tone(sec, f, dec): x = t(sec); return np.sin(2 * np.pi * f * x) * np.exp(-x * dec)
def put(*tr):
    out = np.zeros(max(int(o * SR) + s.size for o, s, _ in tr))
    for o, s, g in tr: i = int(o * SR); out[i:i + s.size] += s * g
    return out / np.abs(out).max()
clang = [(0, noise_burst(.25, 60), .7), (0, tone(.25, 150, 28), .9), (0, tone(.3, 2350, 26), .35), (0, tone(.3, 3710, 34), .22)]
bell = [(0, tone(.9, 1318, 6), .35), (0, tone(.9, 2637, 8), .18)]
dust = np.convolve(noise_burst(.5, 11), np.ones(24) / 24, 'same') * 3
def sparkle(o): return [(o + .07 * i, tone(.5, f, 9), .4) for i, f in enumerate((1568, 1976, 2637))]
for nm, tr, g in (('hit', clang, .55), ('perfect', clang + bell, .6), ('miss', [(0, tone(.2, 95, 22), 1), (0, dust, .6)], .5), ('ore', clang + sparkle(.1), .6), ('end', sparkle(0) + [(.21, tone(1.2, 3136, 4), .35)], .5)):
    with tempfile.TemporaryDirectory() as td:
        p = os.path.join(td, 'a.wav')
        with wave.open(p, 'wb') as wv: wv.setnchannels(1); wv.setsampwidth(2); wv.setframerate(SR); wv.writeframes((put(*tr) * g * 32767).astype('<i2').tobytes())
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', p, '-c:a', 'libvorbis', '-q:a', '4', SND + nm + '.ogg'], check=True)
