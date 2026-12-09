"""Apteris: gera a arte e os sons do minigame e as fontes dos titulos.
Uso (na raiz do cliente): python tools/professions/make_assets.py   (precisa de pillow, numpy e ffmpeg)"""
import subprocess, os, tempfile, wave
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
R = np.random.default_rng(7)
TTF = 'tools/theme/ferro_brasa/fonts/Cinzel[wght].ttf'
IMG, SND, FNT = 'modules/game_professions/images/', 'modules/game_professions/sounds/', 'modules/game_titles/fonts/'

# ---- fontes dos titulos
def lerp(a, b, t): return tuple(int(x + (y - x) * t) for x, y in zip(a, b))
def font(name, px, top, bottom, border, bw, glow=None):
    """Folha de letras <name>; com glow, tambem <name>-glow (so o brilho, mesma medida)."""
    S = 4; gr = 7 if glow else 0; pad = bw + gr; f = ImageFont.truetype(TTF, px * S)
    f.set_variation_by_axes([800])
    asc, desc = f.getmetrics(); H = (asc + desc) // S + 2 * pad
    def has(c):
        try: return bytes([c]).decode('cp1252')
        except UnicodeDecodeError: return None
    W = max(int(f.getlength(has(c))) // S + 1 for c in range(33, 256) if has(c)) + 2 * pad + 2
    sheets = [Image.new('RGBA', (W * 16, H * 14)) for _ in range(2)]
    grad = Image.new('RGBA', (W * S, H * S)); gd = ImageDraw.Draw(grad)
    for y in range(H * S):
        t = min(1, max(0, (y - pad * S - (asc - px * S * .72)) / (px * S * .74)))
        gd.line([(0, y), (W * S, y)], fill=lerp(top, bottom, t) + (255,))
    for c in range(33, 256):
        ch = has(c)
        if not ch or c in (127, 160): continue
        pos = (pad * S - f.getbbox(ch)[0], pad * S); size = grad.size
        m = Image.new('L', size); ImageDraw.Draw(m).text(pos, ch, font=f, fill=255)
        st = Image.new('L', size); ImageDraw.Draw(st).text(pos, ch, font=f, fill=255, stroke_width=bw * S, stroke_fill=255)
        out = Image.new('RGBA', size, border + (0,)); out.putalpha(st)
        if glow: # fio escuro por fora: a borda clara aparece ate em chao claro
            ring = Image.new('L', size); ImageDraw.Draw(ring).text(pos, ch, font=f, fill=255, stroke_width=(bw + 1) * S, stroke_fill=255)
            dark = Image.new('RGBA', size, (24, 12, 4, 0)); dark.putalpha(ring.point(lambda v: int(v * .85))); out = Image.alpha_composite(dark, out)
        g2 = grad.copy(); g2.putalpha(m); out = Image.alpha_composite(out, g2).resize((W, H), Image.LANCZOS)
        out.putalpha(out.getchannel('A').point(lambda v: 0 if v < 8 else v))
        # as duas folhas precisam da mesma largura por letra: a marca quase invisivel fixa a medida
        right = int(f.getlength(ch)) // S + 2 * pad
        out.putpixel((min(W - 1, right), 0), border + (1,))
        x, y = (c - 32) % 16 * W, (c - 32) // 16 * H
        sheets[0].paste(out, (x, y))
        if glow:
            g = ImageChops.add(st.filter(ImageFilter.GaussianBlur(2.2 * S)), st.filter(ImageFilter.GaussianBlur(3.4 * S))).point(lambda v: min(255, int(v * .8)))
            o = Image.new('RGBA', size, glow + (0,)); o.putalpha(g); o = o.resize((W, H), Image.LANCZOS)
            o.putalpha(o.getchannel('A').point(lambda v: 0 if v < 6 else v)); o.paste((0, 0, 0, 0), (min(W, right + 1), 0, W, H)) if right + 1 < W else None
            o.putpixel((min(W - 1, right), 0), glow + (1,))
            sheets[1].paste(o, (x, y))
    for suffix, sheet in zip(('', '-glow'), sheets[:2 if glow else 1]):
        sheet.save(FNT + name + suffix + '.png')
        open(FNT + name + suffix + '.otfont', 'w', newline='\n').write(
            f'Font\n  name: {name}{suffix}\n  texture: {name}{suffix}\n  height: {H}\n  glyph-size: {W} {H}\n  space-width: {px // 3 + 2 * pad}\n  spacing: {-(2 * pad - bw)} 0\n')
    print(name, 'celula', W, H, 'margem', pad)
font('title-god', 20, (236, 160, 30), (128, 52, 4), (255, 255, 255), 2, (255, 255, 255))
font('title-adm', 18, (120, 74, 10), (54, 28, 2), (255, 222, 50), 2, (255, 190, 0))
font('title-gm', 18, (24, 62, 130), (8, 20, 58), (86, 196, 255), 2, (30, 140, 255))
font('title-player', 15, (255, 240, 205), (222, 176, 96), (30, 16, 6), 2)

# ---- minigame
def noise(w, h, scales=((4, 1), (9, .9), (22, .8))):
    out = np.zeros((h, w))
    for s, k in scales:
        n = Image.fromarray((R.random((h // s + 2, w // s + 2)) * 255).astype('uint8')).resize((w, h), Image.BICUBIC)
        out += np.asarray(n) / 255. * k
    out -= out.min(); return out / out.max()
W, H = 440, 48
n = noise(W, H); gy, gx = np.gradient(n)
lum = .34 + n * .22 - (gx + gy) * 4.2 + (R.random((H, W)) - .5) * .05
yy = np.linspace(-1, 1, H)[:, None]; lum = lum * (1 - .45 * yy ** 2)
rgb = np.stack([lum * 172, lum * 160, lum * 148], -1)
rock = Image.fromarray(np.clip(rgb, 0, 255).astype('uint8')).convert('RGBA')
d = ImageDraw.Draw(rock)
for _ in range(9):
    px, py = R.uniform(0, W), R.uniform(2, H - 2); pts = [(px, py)]
    for _ in range(int(R.integers(4, 9))):
        px += R.uniform(4, 13); py += R.uniform(-7, 7); pts.append((px, py))
    d.line([(a + 1, b + 1) for a, b in pts], fill=(78, 72, 66, 255), width=1); d.line(pts, fill=(18, 15, 12, 255), width=1)
for k, c in ((0, (12, 9, 7)), (1, (122, 88, 48)), (2, (30, 22, 14))): d.rectangle([k, k, W - 1 - k, H - 1 - k], outline=c + (255,))
rock.save(IMG + 'rock.png')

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
    d.rectangle([6.3 * S, 8 * S, 8.7 * S, 56 * S], fill=(0, 0, 0, 170)); d.rectangle([6.9 * S, 8 * S, 8.1 * S, 56 * S], fill=(255, 255, 255, 255))
    for o in (0, 1):
        f = (lambda y: y) if not o else (lambda y: 64 - y)
        d.polygon(P((0, f(0)), (15, f(0)), (7.5, f(13))), fill=(20, 12, 6, 255)); d.polygon(P((1.8, f(1.2)), (13.2, f(1.2)), (7.5, f(10.8))), fill=(240, 222, 190, 255)); d.polygon(P((1.8, f(1.2)), (7.5, f(1.2)), (7.5, f(10.8))), fill=(196, 168, 122, 255))
ss(15, 64, marker, 'marker.png')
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
