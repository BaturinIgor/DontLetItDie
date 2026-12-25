#!/usr/bin/env python3
"""Builds the App Store screenshots (1290x2796) from the posters and the real screens.
usage: shots.py <posters dir> <full screens dir> <out dir>"""
import sys, pathlib
from PIL import Image, ImageDraw, ImageFont

W, H = 1290, 2796
posters, screens, out = (pathlib.Path(a) for a in sys.argv[1:4])
out.mkdir(parents=True, exist_ok=True)
FONT = "/usr/share/fonts/truetype/inter/InterDisplay-Black.ttf"
YELLOW, NIGHT, INK, PALE = (255, 208, 46), (31, 26, 34), (43, 20, 28), (246, 238, 242)


def font(size):
    try: return ImageFont.truetype(FONT, size)
    except OSError: return ImageFont.truetype(next(pathlib.Path("/usr/share/fonts").rglob("*Inter*Black*.*tf")).as_posix(), size)


def headline(im, text, fill, top=150, size=118):
    d = ImageDraw.Draw(im)
    while True:
        f = font(size)
        lines, line = [], ""
        for word in text.split():
            if "|" in word or d.textlength((line + " " + word).strip(), font=f) > W - 180:
                if line: lines.append(line)
                line = word.replace("|", "")
            else: line = (line + " " + word).strip()
        lines.append(line)
        if len(lines) <= 3 or size < 80: break
        size -= 8
    y = top
    for l in lines:
        d.text(((W - d.textlength(l, font=f)) / 2, y), l, font=f, fill=fill)
        y += round(size * 1.12)
    return y


def poster(name, text, fill):
    art = Image.open(posters / f"{name}.png").convert("RGB")
    art = art.resize((W, round(art.height * W / art.width)), Image.LANCZOS)
    im = Image.new("RGB", (W, H), art.getpixel((W // 2, 4)))
    im.paste(art, (0, H - art.height))
    headline(im, text, fill)
    return im


def phone(name, text, back, fill):
    im = Image.new("RGB", (W, H), back)
    y = headline(im, text, fill)
    shot = Image.open(screens / f"{name}.jpg").convert("RGB")
    w = 980
    shot = shot.resize((w, round(shot.height * w / shot.width)), Image.LANCZOS)
    r, edge = 120, 22
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, *shot.size), r, fill=255)
    x, top = (W - w) // 2, max(y + 90, 620)
    ImageDraw.Draw(im).rounded_rectangle((x - edge, top - edge, x + w + edge, top + shot.height + edge), r + edge, fill=(20, 18, 20))
    im.paste(shot, (x, top), mask)
    return im


PLAN = [
    ("poster", "fingers", "The whole world keeps one creature alive", INK),
    ("phone", "alive", "One press a day. That is your whole job.", YELLOW, INK),
    ("poster", "nobody", "If nobody presses in time, it dies. For everyone.", PALE),
    ("phone", "dead", "Bring it back. Or tell the world who let it happen.", NIGHT, PALE),
    ("phone", "sheet-yard", "Every one of them gets a grave", NIGHT, PALE),
    ("poster", "world", "Somewhere, someone just saved it. Your turn tomorrow.", PALE),
]
for i, (kind, name, text, *colors) in enumerate(PLAN, 1):
    if kind == "phone" and not (screens / f"{name}.jpg").exists(): continue
    im = poster(name, text, *colors) if kind == "poster" else phone(name, text, *colors)
    im.save(out / f"{i}-{name}.png")
    print(i, name)
