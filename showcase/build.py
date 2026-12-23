"""Slozi docs/img z vystupu workflow "Ukazky do README".
pouziti: python3 build.py slozka_engine slozka_aplikace slozka_s_pismem   (vetve check-showcase a check-demo, balicek @fontsource-variable/saira)
potrebuje: pillow fonttools brotli"""
import sys, os, glob, math, re
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
ENG, APP, FONT = sys.argv[1:4]; ONLY = sys.argv[4:]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'docs', 'img'); os.makedirs(OUT, exist_ok=True)
AC, NAVY, TX = '#ffb21e', '#161b26', '#c5d2e0'; TOOL = {'DITHR': '#C6F81F', 'GRAIN': '#D4FF3A', 'INFRA': '#FF5C93', 'FILM': '#F5C84B'}
def F(size, w=700, c={}):
    p = '/tmp/saira%d.ttf' % w
    if not os.path.exists(p):
        f = instantiateVariableFont(TTFont(glob.glob(FONT + '/saira-latin-wght-normal.woff2')[0]), {'wght': w}); f.flavor = None; f.save(p)
    return c.setdefault((size, w), ImageFont.truetype(p, size))
def L(n, d=None): return Image.open('%s/%s.png' % (d or ENG, n)).convert('RGB')
def want(n): return not ONLY or n in ONLY
def done(n): print('%-16s %6d KB' % (n, os.path.getsize('%s/%s' % (OUT, n)) >> 10))
def tag(im, tool, text, s=1.0, at=None):
    d = ImageDraw.Draw(im, 'RGBA'); f1, f2 = F(int(22 * s)), F(int(18 * s), 500); p = int(12 * s); h = int(38 * s)
    x, y = at or (int(16 * s), im.height - h - int(16 * s)); w1 = d.textlength(tool, f1) + 2 * p if tool else 0; w2 = d.textlength(text, f2) + 2 * p if text else 0
    if tool: d.rectangle((x, y, x + w1, y + h), fill=TOOL.get(tool, '#ffffff')); d.text((x + p, y + h / 2), tool, '#101010', f1, 'lm')
    if text: d.rectangle((x + w1, y, x + w1 + w2, y + h), fill=(12, 13, 18, 225)); d.text((x + w1 + p, y + h / 2), text, 'white', f2, 'lm')
def webp(n, fr, dur, q=72): fr[0].save('%s/%s' % (OUT, n), save_all=True, append_images=fr[1:], duration=dur, loop=0, quality=q, method=4, minimize_size=False, kmin=9, kmax=40); done(n)
def round_(im, r):
    m = Image.new('L', (im.width * 2, im.height * 2), 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, im.width * 2 - 1, im.height * 2 - 1), r * 2, 255)
    o = im.convert('RGBA'); o.putalpha(m.resize(im.size, Image.LANCZOS)); return o

# drift: kazda chvile jiny nastroj, prechod prejede obrazem
if want('hero'):
    seq = [('', 'Original', None), ('DITHR', 'Acidic, Bayer 4x4', 'acid'), ('GRAIN', 'VNTG 03, dust, film gate', 'grain'), ('DITHR', 'Neon noir', 'noir'), ('GRAIN', 'MONO 02, contact sheet', 'mono'),
           ('DITHR', 'VHS tape', 'vhs'), ('FILM', 'Teal and orange, halation', 'film'), ('DITHR', 'Game Boy', 'gameboy')]
    N = len(glob.glob(ENG + '/drift_acid_*.png')); total = N * 2; step = total / len(seq); W = 3; fr = []
    def pic(k, i):
        n = seq[k % len(seq)]
        im = Image.open('drift/%04d.png' % (i % N + 1)).convert('RGB') if n[2] is None else L('drift_%s_%03d' % (n[2], i % N))
        im = im.resize((720, 405), Image.LANCZOS); tag(im, n[0], n[1], .82); return im
    for i in range(total):
        k = int(i / step); t = i - k * step; a = pic(k, i)
        if t > step - W:
            u = (t - step + W) / W; u = u * u * (3 - 2 * u); b = pic(k + 1, i); x = int(u * 760); m = Image.new('L', a.size, 0)
            ImageDraw.Draw(m).polygon([(0, 0), (x, 0), (x - 40, 405), (0, 405)], fill=255); a.paste(b, (0, 0), m); ImageDraw.Draw(a).line([(x, 0), (x - 40, 405)], fill='white', width=4)
        fr.append(a)
    webp('hero.webp', fr, 100, 62)

def grid(n, items, cols, w, h, gap=12, q=90, s=1.0):
    rows = math.ceil(len(items) / cols); im = Image.new('RGB', (cols * w + (cols - 1) * gap, rows * h + (rows - 1) * gap), '#0d1117')
    for i, (src, tool, text) in enumerate(items):
        p = L(src); k = max(w / p.width, h / p.height); p = p.resize((math.ceil(p.width * k), math.ceil(p.height * k)), Image.LANCZOS if k < 1 else Image.NEAREST)
        p = p.crop(((p.width - w) // 2, (p.height - h) // 2, (p.width - w) // 2 + w, (p.height - h) // 2 + h)); tag(p, tool, text, s); im.paste(p, (i % cols * (w + gap), i // cols * (h + gap)))
    im.save('%s/%s' % (OUT, n), quality=q); done(n)
if want('tools'):
    D = 'DITHR'
    grid('dithr.jpg', [('dithr_city', '', 'Neon noir, Atkinson'), ('dithr_car', '', 'Vaporwave, Bayer 4x4'), ('dithr_balloon', '', 'Pico 8, Floyd Steinberg'), ('dithr_mac', '', 'Macintosh'), ('dithr_blueprint', '', 'Blueprint'), ('dithr_sunset', '', 'Hexagons')], 2, 800, 533, 14, 86, 1.15)
    grid('grain.jpg', [('grain_car', '', 'VNTG 03, light leak, film gate'), ('grain_city', '', 'FLM 03, halation, negative'), ('grain_mono', '', 'MONO 02, contact sheet'), ('grain_balloon', '', 'TRND 03, instant photo')], 2, 800, 533, 14, 88, 1.15)
    grid('infra.jpg', [('infra_a', '', 'Infra 01 Carmine'), ('infra_b', '', 'Infra 06 Gold'), ('infra_c', '', 'Infra 07 Violet')], 3, 620, 413, 14, 90, 1.0)
    grid('film.jpg', [('film_city', '', 'Teal and orange'), ('film_car', '', 'Slide 50, date stamp'), ('film_balloon', '', 'Golden hour'), ('film_bw', '', 'B&W 400')], 2, 800, 533, 14, 90, 1.15)
if want('lists'):
    names = dict(re.findall(r'(pal|alg)_(\d+)', '') or [])
    P = ['Mono', 'Acidic', 'Game Boy', 'CGA 1', 'Sunset', 'Cyberpunk', 'Ocean', 'Lava', 'Pastel', 'Blueprint', 'Rose gold', 'Matcha']; A = ['Floyd Steinberg', 'Atkinson', 'Bayer 4x4', 'Blue noise', 'Halftone dot', 'Hex dots', 'Line screen', 'Concentric rings', 'Spiral', 'Crosshatch', 'Wave modulation', 'Knuth']
    order = lambda k: [l.strip() for l in open(ENG + '/order.txt') if l.startswith(k)]
    grid('palettes.png', [(n, '', t) for n, t in zip(order('pal_'), P)], 4, 420, 280, 10, s=.92); grid('algorithms.png', [(n, '', t) for n, t in zip(order('alg_'), A)], 4, 420, 280, 10, s=.92)
if want('rotate'):
    fr = []
    for i in range(36):
        im = Image.new('RGB', (912, 300), '#0d1117')
        for j, n in enumerate(('slices', 'sort')): im.paste(L('rot_%s_%02d' % (n, i)).resize((450, 300), Image.LANCZOS), (j * 462, 0))
        d = ImageDraw.Draw(im, 'RGBA'); a = math.radians(i * 10); c = (456, 150); big = Image.new('RGBA', (400, 400), (0, 0, 0, 0)); b = ImageDraw.Draw(big)
        b.ellipse((20, 20, 380, 380), fill=(22, 27, 38, 235), outline=(255, 178, 30, 255), width=10); u = (math.cos(a), math.sin(a)); tip = (200 + 120 * u[0], 200 + 120 * u[1])
        b.line((200 - 105 * u[0], 200 - 105 * u[1], *tip), fill=(255, 178, 30, 255), width=22)
        for s in (2.5, -2.5): b.line((*tip, tip[0] + 62 * math.cos(a + s), tip[1] + 62 * math.sin(a + s)), fill=(255, 178, 30, 255), width=22)
        big = big.resize((96, 96), Image.LANCZOS); im.paste(big, (c[0] - 48, c[1] - 48), big); tag(im, '', 'Strip shift', .75, (12, 260)); tag(im, '', 'Pixel sort', .75, (474, 260)); fr.append(im)
    webp('rotate.webp', fr, 90, 66)
if want('melt'):
    webp('melt.webp', [L('melt_%02d' % i).resize((600, 400), Image.NEAREST) for i in range(24)], 90, 66)
# prochazka aplikaci
def walk(n, width, q):
    fr, du = [], []
    for f in sorted(glob.glob('%s/%s_*.png' % (APP, n))):
        h = int(f[:-4].split('_')[-1]); im = Image.open(f).convert('RGB'); im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)
        if fr and ImageChops.difference(fr[-1], im).getbbox() is None: du[-1] += 75 * h
        else: fr.append(im); du.append(75 * h)
    webp(n + '.webp', fr, du, q)
if want('edit'): walk('edit', 1080, 64)
if want('video'): walk('video', 1080, 60)
if want('desk'):
    for n in ('dithr', 'grain', 'infra', 'film'):
        im = L('desk_' + n, APP); im = im.resize((1400, round(im.height * 1400 / im.width)), Image.LANCZOS); im = round_(im, 14); im.save('%s/desk-%s.png' % (OUT, n)); done('desk-%s.png' % n)
if want('phones'):
    P = ['home', 'dithr', 'grain', 'infra', 'film']; w, h, g = 336, 722, 34; im = Image.new('RGBA', (5 * w + 4 * g + 24, h + 24), (0, 0, 0, 0))
    for i, n in enumerate(P):
        s = round_(L('phone_' + n, APP).resize((w - 20, h - 20), Image.LANCZOS), 34); x = 12 + i * (w + g); b = round_(Image.new('RGB', (w, h), '#2b2f38'), 44); c = round_(Image.new('RGB', (w - 6, h - 6), '#07080a'), 41)
        im.alpha_composite(b, (x, 12)); im.alpha_composite(c, (x + 3, 15)); im.alpha_composite(s, (x + 10, 22))
    im.save(OUT + '/phones.png', optimize=False); done('phones.png')
