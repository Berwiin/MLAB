"""Obrazky pro FlareStore a SideStore: velky popisek a pod nim telefon.
python3 showcase/store.py <snimky z testu layout> <snimky z ukazky demo>"""
import sys
from PIL import Image, ImageDraw, ImageFont
L, D = sys.argv[1], sys.argv[2]
W, H = 1290, 2796
F = '/usr/share/fonts/opentype/inter/'
ACC, PINK, GOLD = '#C6F81F', '#FF5C93', '#F5C542'
LIST = [  # soubor, zdroj, nadpis, cesky, barva
    ('1_camera', f'{L}/readme_0.png', 'CAMERA WITH\nLIVE EFFECTS', 'Foťák s živými efekty', ACC),
    ('2_overlay', f'{L}/readme_2.png', 'LINE UP THE\nNEXT SHOT', 'Overlay fotky pro hyperlapsy', ACC),
    ('3_points', f'{L}/readme_4.png', 'TRACE SHAPES\nWITH DOTS', 'Body a kuličky přímo ve foťáku', ACC),
    ('4_look', f'{L}/readme_1.png', 'FILM LOOKS\nBEFORE YOU SHOOT', 'Vzhled vidíš ještě před vyfocením', PINK),
    ('5_grid', f'{L}/readme_3.png', '13 CAMERA GRIDS\nAND A LEVEL', '13 mřížek a vodováha', ACC),
    ('6_dithr', f'{D}/phone_dithr.png', 'DITHERING\nAND GLITCH', 'Dithering, glitch a pixel art', ACC),
    ('7_infra', f'{D}/phone_infra.png', 'INFRARED\nFILM', 'Infračervený film', PINK),
    ('8_grain', f'{D}/phone_grain.png', 'ANALOG FILM\nAND FRAMES', 'Analogový film, rámečky a textury', ACC),
    ('9_film', f'{D}/phone_film.png', '57 FILM\nEMULATIONS', '57 filmových emulací', GOLD),
]


def mask(s, r):
    m = Image.new('L', (s[0] * 2, s[1] * 2), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, s[0] * 2 - 1, s[1] * 2 - 1), r * 2, fill=255)
    return m.resize(s, Image.LANCZOS)


for name, src, title, cz, color in LIST:
    im = Image.new('RGB', (W, H), '#0B0B0D')
    d = ImageDraw.Draw(im)
    size = 128
    while max(d.textlength(t, ImageFont.truetype(F + 'Inter-Black.otf', size)) for t in title.split('\n')) > W - 130:
        size -= 2
    f = ImageFont.truetype(F + 'Inter-Black.otf', size)
    d.multiline_text((W / 2, 285), title, font=f, fill=color, anchor='mm', align='center', spacing=14)
    d.text((W / 2, 500), cz, font=ImageFont.truetype(F + 'Inter-Medium.otf', 54), fill='#C9C9D0', anchor='mm')
    p = Image.open(src).convert('RGB')
    w = 1000
    p = p.resize((w, round(p.height * w / p.width)), Image.LANCZOS)
    x, y = (W - w) // 2, 612
    im.paste(Image.new('RGB', (w + 28, p.height + 28), '#34363F'), (x - 14, y - 14), mask((w + 28, p.height + 28), 114))
    im.paste(p, (x, y), mask(p.size, 100))
    im.resize((860, 1864), Image.LANCZOS).save(f'docs/source/{name}.jpg', quality=88)
