"""Bake the original Raml streetscape materials from measured panel proportions.

Only needed when changing this artwork. Requires Pillow, NumPy and a font
with Arabic presentation forms (set RAML_FONT to override the Windows font).
"""
import math
import os
import random
import unicodedata
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parents[2] / "assets/models/world/raml/urban"


def arabic_run(words):
    # These short signs are plain Arabic with no combining marks or mixed runs.
    forms = {}
    for num in range(0xFE70, 0xFF00):
        item = unicodedata.decomposition(chr(num)).split()
        if len(item) == 2:
            forms.setdefault(chr(int(item[1], 16)), {})[item[0]] = chr(num)
    result = []
    for i, letter in enumerate(words):
        left = forms.get(words[i-1:i], {})
        right = forms.get(words[i+1:i+2], {})
        current = forms.get(letter, {})
        after = '<initial>' in left and '<final>' in current
        before = '<final>' in right and '<initial>' in current
        form = ('<isolated>', '<final>', '<initial>', '<medial>')[after + 2*before]
        result.append(current.get(form, letter))
    return ''.join(reversed(result))


def letters(d, bounds, words, color):
    font = os.environ.get('RAML_FONT', 'tahomabd.ttf')
    text = arabic_run(words)
    x, y, w, h = bounds
    for pt in range(h, 5, -2):
        f = ImageFont.truetype(font, pt, layout_engine=ImageFont.Layout.BASIC)
        a, b, r, t = f.getbbox(text)
        if r-a < w and t-b < h:
            break
    d.text((x + (w-r-a)/2, y + (h-t-b)/2), text, fill=color, font=f)


def harbour():
    """Interpret the diagram's coastal motifs as a ceramic panorama."""
    ink, foam, sun, stone = '#2b4054', '#eee6c8', '#efbf52', '#d8b685'
    sea, teal, terra = '#2c7095', '#3e949a', '#b35837'
    im = Image.new('RGB', (2048, 344), '#86c0c1')
    g = ImageDraw.Draw(im)
    rng = random.Random(3)
    for x in range(0, 2049, 5):
        y = 118 + 32 * math.sin(x/57) + 12 * math.sin(x/17)
        g.line((x, y, x, 210), '#f2d18d', 5)
    for r, col in ((129, foam), (116, '#db8635'), (109, sun)):
        g.ellipse((1024-r, 162-r, 1024+r, 162+r), col)
    for x in range(55, 2000, 56):
        w, y = rng.randint(46, 78), rng.randint(130, 180)
        g.rectangle((x, y, x+w, 219), rng.choice([stone, foam, '#e69b61']), ink, 3)
        for xp in range(x+9, x+w-6, 14):
            for yp in range(y+7, 194, 21):
                g.rectangle((xp, yp, xp+6, yp+13), rng.choice([teal, ink, terra]))
    # Fort, watchtower and their shaded stone faces.
    for x, y, w in [(187, 128, 278), (202, 91, 60), (391, 91, 60),
                    (291, 57, 66), (1508, 119, 238), (1746, 86, 65)]:
        g.rectangle((x, y, x+w, 213), stone, ink, 4)
        g.rectangle((x+w*.7, y, x+w-4, 211), '#926142')
        for xx in range(x, x+w-5, 17):
            g.rectangle((xx, y-9, xx+9, y+2), stone, ink, 2)
        for xx in range(x+10, x+w-10, 22):
            g.rounded_rectangle((xx, y+23, xx+7, y+46), 4, ink)
    # Pharos and a pair of tiled domes.
    for y, w, h in [(128, 49, 84), (79, 32, 52), (49, 18, 33)]:
        g.polygon([(1024-w,y+h),(1024-w+8,y),(1016+w,y),(1024+w,y+h)], foam, ink, 4)
        g.polygon([(1030,y+h),(1030,y),(1016+w,y),(1024+w,y+h)], stone)
        g.rectangle((1020-w, y-6, 1028+w, y+4), terra, ink, 3)
        g.rounded_rectangle((1012, y+10, 1021, y+h-7), 4, ink)
    g.ellipse((1013, 26, 1035, 44), terra)
    for x in (1572, 1684):
        g.pieslice((x-55, 67, x+55, 177),180,360,teal,ink,4)
        g.line((x, 45, x, 68), ink, 4)
    for x in [95, 495, 864, 1225, 1465, 1945]:
        y = rng.randint(60, 114)
        g.line((x+12, 219, x, y), ink, 10)
        g.line((x+15, 219, x+3, y), terra, 4)
        for dx, dy in ((-72, 24), (-61, -22), (-35, -36), (50, -35), (66, 24), (69, -12)):
            g.polygon([(x, y), (x+dx*.55, y+dy-17), (x+dx, y+dy), (x+dx*.6, y+dy+2)],
                      '#265e57' if dy>0 else '#427e67', ink, 2)
    for k in range(7):
        g.polygon([(x, 206+18*k+10*math.sin(x/35+k/2)) for x in range(0, 2053, 4)]
                  + [(2052, 344), (0, 344)], [sea, teal, ink, sea, teal, sea, ink][k])
    for _ in range(133):
        x, y = rng.randint(0, 2030), rng.randint(217, 306)
        g.line((x, y, x+26, y-2), foam, 2)
    for x, y, w in [(652,260,131), (1330,239,94), (1838,270,62)]:
        g.polygon([(x-w,y), (x+w,y), (x+w*.6,y+22), (x-w*.8,y+22)], terra, ink, 5)
        g.line((x,y-174*w/130,x,y), ink, 6)
        g.polygon([(x-8,y-13), (x-8,y-w*1.24), (x-w*.9,y-13)], foam, ink, 4)
        g.polygon([(x+8,y-13), (x+8,y-w), (x+w*.86,y-13)], sun, ink, 4)
    for y in (0,316):
        g.rectangle((0,y,2048,y+28), ink)
        for x in range(0,2048,32):
            g.polygon([(x,y+14),(x+16,y+3),(x+32,y+14),(x+16,y+25)],sun)
            g.ellipse((x+10,y+9,x+21,y+19),terra)
    # One flat colour per small individually offset tessera, with recessed grout.
    grid = np.random.default_rng(39)
    tiles = np.array(im.resize((512,86), Image.Resampling.BOX), dtype=np.float32)
    tiles += grid.normal(0,9,(86,512,1))
    y, x = np.indices((688,4096), dtype=np.int32)
    x += (2*np.sin(y/22)).astype(np.int32) + 4*((y//8)%2)
    y += (2*np.sin(x/67)).astype(np.int32)
    pixels = tiles[(y//8)%86,(x//8)%512]
    gap = (x%8==0)|(y%8==0)
    pixels[gap] = pixels[gap]*.36 + 62
    pixels[(x%8==1)|(y%8==1)] += 16
    Image.fromarray(np.uint8(np.clip(pixels,0,255))).save(OUT/'harbour.jpg',quality=94)
    normal = np.empty_like(pixels)
    normal[:,:,:] = (128,128,255)
    normal[x%8==1,0] = 84
    normal[x%8==7,0] = 172
    normal[y%8==1,1] = 172
    normal[y%8==7,1] = 84
    Image.fromarray(normal.astype('uint8')).save(OUT/'harbour_normal.png')


def shops():
    rng = random.Random(317)
    for index,(words,bg,fg) in enumerate([
        ('سنترال محطة الرمل','#eee7d7','#886332'),
        ('مكتبة الرمل','#ad402b','#fff4dd'), ('زهور','#bf853d','#fff4dd'),
        ('اتصالات','#477537','#fff4dd'), ('خدمات','#f2efea','#682f75'),
        ('أخبار اليوم','#246183','#fff4dd'), ('الإسكندرية','#1b5d50','#fff4dd')]):
        sign = Image.new('RGB',(1024,184),bg)
        d = ImageDraw.Draw(sign)
        d.rectangle((10,10,1013,173),outline=fg,width=3)
        letters(d,(36,21,952,142),words,fg)
        sign.save(OUT/f'sign{index}.png')
    for index in range(3):
        im = Image.new('RGB',(512,512),'#222324')
        d = ImageDraw.Draw(im)
        palette = ['#526060','#9e4e39','#9d8c67','#e9d6b6','#79634a',
                   '#294456','#366768','#d3aa63','#d7ddda','#e4bc91']
        for y in range(9,495,82):
            x = 10
            while x < 484:
                w, h = rng.randint(18,57), rng.randint(39,74)
                d.rectangle((x,y+75-h,x+w,y+74),rng.choice(palette))
                for j in range(4):
                    dx = rng.randint(1,6)
                    d.line((x+dx,y+80-h+4*j,x+w-4,y+80-h+4*j),rng.choice(palette),2)
                d.rectangle((x+3,y+98-h,x+w-4,y+69),rng.choice(palette))
                x += w+3
            d.rectangle((0,y+76,511,y+81),'#89674f')
            d.line((0,y+76,511,y+76),'#ddd2bd',2)
        im.save(OUT/f'books{index}.png')
    grille = Image.new('RGBA',(384,128),(0,0,0,0))
    d = ImageDraw.Draw(grille)
    iron = '#343533'
    for x in range(0,385,24):
        d.line((x,0,x,127),iron,4)
        d.ellipse((x,14,x+24,38),outline=iron,width=3)
        d.ellipse((x,86,x+24,110),outline=iron,width=3)
        d.polygon([(x,63),(x+12,38),(x+24,63),(x+12,86)],outline=iron,width=3)
    for y in [5,14,110,122]:
        d.line((0,y,384,y),iron,5)
    grille.save(OUT/'grille.png')


def windows():
    for index in range(4):
        wood = ['#344b49','#4a5141','#574537','#535b5b'][index]
        im = Image.new('RGB',(224,392),'#33302b')
        d = ImageDraw.Draw(im)
        for x in (8, 112):
            d.rectangle((x,8,x+103,384),'#64594a','#937f68',4)
            for y in (16,142,262):
                d.rectangle((x+6,y,x+97,y+110),'#354043','#211e17',3)
                d.polygon([(x+10,y+6),(x+94,y+6),(x+10,y+76)],'#475351')
                d.line((x+52,y,x+52,y+110),'#9e8974',5)
            if index == 0 or index==2 and x==112 or index==1 and x==8:
                d.rectangle((x,8,x+103,384),wood,'#252e2b',4)
                for y in range(19,372,10):
                    d.rectangle((x+9,y,x+94,y+6),'#263332')
                    d.line((x+10,y+1,x+94,y+1),'#8f8978',1)
                d.rectangle((x+5,196,x+98,209),wood)
        im.save(OUT/f'window{index}.png')


if __name__ == '__main__':
    OUT.mkdir(parents=True,exist_ok=True)
    shops()
    windows()
    harbour()
