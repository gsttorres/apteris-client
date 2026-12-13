"""Apteris: etiquetas das abas de contas do login (mesmas camadas de borda do formulario).
Uso (na raiz do cliente): python tools/theme/ferro_brasa/build_account_tabs.py
Gera data/images/ui/apteris_login_tab.png: 3 estados empilhados (normal, hover, ativa)."""
from PIL import Image, ImageDraw, ImageFilter

W, H, C = 36, 26, 7  # largura, altura, tamanho do corte triangular nos cantos de cima
DARK, FILL, LINE = (8, 5, 3, 255), (20, 17, 16, 215), (50, 37, 22, 255)
STATES = [
    ((122, 88, 48, 255), FILL),                 # normal: bronze do formulario
    ((160, 118, 64, 255), (30, 25, 21, 230)),   # hover
    ((201, 160, 99, 255), (42, 33, 25, 242)),   # ativa: bronze claro
]

P = 4  # margem em volta: a erosao precisa de fundo vazio nas bordas da imagem

def shape():
    m = Image.new('L', (W + 2 * P, H + 2 * P), 0)
    ImageDraw.Draw(m).polygon([(P + C, P), (P + W - 1 - C, P), (P + W - 1, P + C), (P + W - 1, P + H - 1),
                               (P, P + H - 1), (P, P + C)], fill=255)
    return m

def erode(m, n):
    for _ in range(n):
        m = m.filter(ImageFilter.MinFilter(3))
    return m

def tab(bronze, fill):
    m0 = shape(); m1, m3, m4, m6, m7 = erode(m0, 1), erode(m0, 3), erode(m0, 4), erode(m0, 6), erode(m0, 7)
    out = Image.new('RGBA', m0.size)
    out.paste(DARK, (0, 0), m0)
    out.paste(bronze, (0, 0), m1)
    out.paste(DARK, (0, 0), m3)
    out.paste(fill, (0, 0), m4)
    line = Image.new('L', m0.size); line.paste(m6); line.paste(0, (0, 0), m7)
    out.paste(LINE, (0, 0), line)
    return out.crop((P, P, P + W, P + H))

sheet = Image.new('RGBA', (W, H * len(STATES)))
for i, (b, f) in enumerate(STATES):
    sheet.paste(tab(b, f), (0, i * H))
sheet.save('data/images/ui/apteris_login_tab.png')
print('ok', sheet.size)
