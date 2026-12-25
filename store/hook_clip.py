import glob, numpy as np
from PIL import Image, ImageDraw, ImageFont
W, H, FPS = 1080, 1920, 24
F = lambda s, w='ExtraBold': ImageFont.truetype(f'/usr/share/fonts/opentype/inter/Inter-{w}.otf', s)
low = sorted(glob.glob('/tmp/kv/klow2/*.png')); fall = sorted(glob.glob('/tmp/kv/kfall/*.png'))
hx = lambda h: np.array([(h >> 16) & 255, (h >> 8) & 255, h & 255], float)
ORANGE, LILAC, DARK, INK, RED, PAPER = hx(0xFF9D5C), hx(0xC3BCCB), hx(0x1F1A22), (43, 18, 6), (224, 38, 58), (255, 246, 214)
mix = lambda a, b, t: tuple(int(x) for x in a + (b - a) * min(1, max(0, t)))
S = 1.45; KW = int(720 * S); KX, KY = (W - KW) // 2, 640
def centre(d, y, text, font, fill, stroke=None):
    for i, line in enumerate(text.split('\n')):
        w = d.textlength(line, font=font)
        d.text(((W - w) / 2, y + i * font.size * 1.12), line, font=font, fill=fill, stroke_width=6 if stroke else 0, stroke_fill=stroke)
n = 0
def put(img):
    global n; img.save(f'f/{n:04d}.jpg', quality=93); n += 1
for i in range(3 * FPS):                      # three seconds on the clock
    t = i / FPS; left = 3 - t
    img = Image.new('RGB', (W, H), mix(ORANGE, LILAC, t / 3)); d = ImageDraw.Draw(img)
    d.rectangle([0, 1560, W, H], fill=mix(hx(0xE8793A), hx(0xA49BB0), t / 3))
    k = Image.open(low[i % len(low)]).resize((KW, KW), Image.LANCZOS)
    # the battery window is see-through: cream behind it and a last red sliver that blinks
    x0, y0, x1, y1 = [int(v * S) for v in (196, 424, 304, 498)]
    d.rectangle([KX + x0, KY + y0, KX + x1, KY + y1], fill=(247, 233, 208))
    if int(t * 4) % 2 == 0: d.rectangle([KX + x0 + 14, KY + y0 + 16, KX + x0 + 30, KY + y1 - 16], fill=(255, 59, 48))
    img.paste(k, (KX, KY), k)
    centre(d, 150, 'THE WHOLE PLANET HAS', F(64), INK)
    pulse = 1 + 0.06 * (1 - (t % 1)) ** 2
    centre(d, 240, f'00:0{int(left)}.{int(left * 100) % 100:02d}', F(int(210 * pulse)), RED, PAPER)
    centre(d, 520, 'TO PRESS ONE BUTTON', F(64), INK)
    put(img)
flash = Image.new('RGB', (W, H), (255, 255, 255)); put(flash)
for i, f in enumerate(fall):                  # nobody pressed
    t = i / FPS
    img = Image.new('RGB', (W, H), mix(LILAC, DARK, t / 1.2)); d = ImageDraw.Draw(img)
    d.rectangle([0, 1560, W, H], fill=mix(hx(0xA49BB0), hx(0x120E14), t / 1.2))
    k = Image.open(f).resize((KW, KW), Image.LANCZOS); img.paste(k, (KX, KY), k)
    centre(d, 240, '00:00.00', F(210), mix(hx(0xE0263A), hx(0x5C1A24), t / 2), None)
    if t > 0.5: centre(d, 150, 'NOBODY PRESSED.', F(72), (246, 238, 242))
    if t > 3.2: centre(d, 520, 'Kevin is dead.\n4,318 people were online.', F(58, 'Bold'), (246, 238, 242))
    put(img)
last = img.copy()
for i in range(int(2.4 * FPS)):               # the next one
    img = Image.new('RGB', (W, H), tuple(int(v) for v in DARK)); d = ImageDraw.Draw(img)
    centre(d, 620, "Don't Let It Die", F(120), (255, 208, 46))
    centre(d, 820, 'One creature for the whole world.\nThe next one is alive right now.', F(54, 'Bold'), (246, 238, 242))
    centre(d, 1080, 'Go press.', F(84), (255, 90, 78))
    put(Image.blend(last, img, min(1, i / 8)))
print(n, 'frames')
