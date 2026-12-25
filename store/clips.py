#!/usr/bin/env python3
"""Short vertical clips for TikTok, Reels and Shorts, built from Kevin's cut-out films, the posters and the stones.
usage: clips.py <dir with keyed frame folders> <posters dir> <stones dir> <out dir> [clip name]"""
import sys, glob, subprocess, pathlib
import numpy as np
from PIL import Image, ImageDraw, ImageFont

W, H, FPS = 1080, 1920, 24
films, posters, stones, out = (pathlib.Path(a) for a in sys.argv[1:5])
only = sys.argv[5] if len(sys.argv) > 5 else None
out.mkdir(parents=True, exist_ok=True)
F = lambda s, w="ExtraBold": ImageFont.truetype(f"/usr/share/fonts/opentype/inter/Inter-{w}.otf", s)
YELLOW, NIGHT, INK, PALE, RED, CORAL = (255, 208, 46), (31, 26, 34), (43, 20, 28), (246, 238, 242), (224, 38, 58), (255, 90, 78)
cache = {}


def frames(name):
    if name not in cache: cache[name] = sorted(glob.glob(str(films / name / "*.png")))
    return cache[name]


def words(d, y, text, size, fill, t=1.0, stroke=None):
    """Centred lines that rise into place over the first quarter second."""
    f = F(size)
    ease = 1 - (1 - min(1, max(0, t / 0.25))) ** 3
    for i, line in enumerate(text.split("\n")):
        w = d.textlength(line, font=f)
        d.text(((W - w) / 2, y + i * size * 1.14 + (1 - ease) * 40), line, font=f, fill=fill + (int(255 * ease),),
               stroke_width=8 if stroke else 0, stroke_fill=(stroke + (int(255 * ease),)) if stroke else None)


class Clip:
    def __init__(self, name):
        self.name, self.n = name, 0
        self.pipe = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
                                      "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "17", "-movflags", "+faststart", str(out / f"{name}.mp4")], stdin=subprocess.PIPE)

    def put(self, img):
        self.pipe.stdin.write(img.convert("RGB").tobytes()); self.n += 1

    def kevin(self, seconds, film, back, lines, start=0, scale=1.45, y=640, floor=None, charge=None, clock=None):
        """Kevin's film on a flat colour. `lines` are (from second, y, text, size, colour); `clock` counts down from that many seconds."""
        fs = frames(film); kw = int(720 * scale)
        for i in range(int(seconds * FPS)):
            t = i / FPS
            img = Image.new("RGBA", (W, H), back + (255,)); d = ImageDraw.Draw(img)
            if floor: d.rectangle([0, 1560, W, H], fill=floor + (255,))
            k = Image.open(fs[(start + i) % len(fs)]).resize((kw, kw), Image.BILINEAR)
            if charge:
                x0, y0, x1, y1 = [int(v * scale) for v in charge]
                d.rectangle([(W - kw) // 2 + x0, y + y0, (W - kw) // 2 + x1, y + y1], fill=(247, 233, 208, 255))
                if int(t * 4) % 2 == 0: d.rectangle([(W - kw) // 2 + x0 + 16, y + y0 + 18, (W - kw) // 2 + x0 + 36, y + y1 - 18], fill=(255, 59, 48, 255))
            img.alpha_composite(k, ((W - kw) // 2, y))
            if clock is not None:
                left = max(0, clock - t)
                words(d, 250, f"00:{int(left):02d}.{int(left * 100) % 100:02d}", int(200 * (1 + 0.05 * (1 - t % 1) ** 2)), RED, 1, (255, 246, 214))
            for at, ly, text, size, fill in lines:
                if t >= at: words(d, ly, text, size, fill, t - at)
            self.put(img)

    def poster(self, seconds, name, lines, zoom=(1.0, 1.08), focus=0.62):
        """A poster with a slow push in. The art sits in the lower part, so the words go on top."""
        art = Image.open(posters / f"{name}.png").convert("RGB")
        art = art.resize((W, round(art.height * W / art.width)), Image.LANCZOS)
        base = Image.new("RGB", (W, H), art.getpixel((W // 2, 4))); base.paste(art, (0, H - art.height))
        n = int(seconds * FPS)
        for i in range(n):
            t = i / FPS; z = zoom[0] + (zoom[1] - zoom[0]) * i / max(1, n - 1)
            w, h = W / z, H / z
            x, y0 = (W - w) / 2, (H - h) * focus
            img = base.resize((W, H), Image.BILINEAR, box=(x, y0, x + w, y0 + h)).convert("RGBA")
            d = ImageDraw.Draw(img)
            for at, ly, text, size, fill in lines:
                if t >= at: words(d, ly, text, size, fill, t - at)
            self.put(img)

    def stone(self, seconds, name, title, line):
        s = Image.open(stones / f"{name}.png").convert("RGBA")
        k = 760 / s.height; s = s.resize((round(s.width * k), 760), Image.LANCZOS)
        for i in range(int(seconds * FPS)):
            t = i / FPS
            img = Image.new("RGBA", (W, H), NIGHT + (255,)); d = ImageDraw.Draw(img)
            d.ellipse([-200, 1250, W + 200, 1700], fill=(42, 35, 48, 255))
            drop = (1 - min(1, t / 0.18)) ** 2 * -160
            img.alpha_composite(s, ((W - s.width) // 2, int(620 + drop)))
            words(d, 300, title, 92, PALE, t)
            if t >= 0.5: words(d, 1470, line, 60, (255, 208, 46), t - 0.5)
            self.put(img)

    def card(self, seconds=2.6, line="One creature for the whole world.\nIt is alive right now."):
        for i in range(int(seconds * FPS)):
            t = i / FPS
            img = Image.new("RGBA", (W, H), NIGHT + (255,)); d = ImageDraw.Draw(img)
            words(d, 640, "Don't Let It Die", 122, YELLOW, t)
            if t >= 0.3: words(d, 850, line, 54, PALE, t - 0.3)
            if t >= 0.8: words(d, 1110, "Go press.", 88, CORAL, t - 0.8)
            self.put(img)

    def done(self):
        self.pipe.stdin.close(); self.pipe.wait(); print(self.name, round(self.n / FPS, 1), "s")


LOW = (196, 424, 304, 498)  # the battery window of the slumped film, in its 720 square


def dead_peek(c):
    c.kevin(7.4, "kdead", NIGHT, [(0, 210, "Kevin is dead.", 110, PALE), (3.6, 380, "He is just checking\nif anyone noticed.", 66, YELLOW)], start=170, y=600, floor=(18, 14, 20))
    c.poster(2.4, "nobody", [(0.2, 230, "Nobody did.", 110, PALE)], zoom=(1.0, 1.08))
    c.card(line="The next one is alive right now.\nBe somebody.")


def three_seconds(c):
    c.kevin(3, "klow2", (255, 157, 92), [(0, 140, "THE WHOLE PLANET HAS", 64, INK), (0, 530, "TO PRESS ONE BUTTON", 64, INK)], floor=(232, 121, 58), charge=LOW, clock=3)
    c.kevin(6.2, "kfall", NIGHT, [(0.4, 160, "NOBODY PRESSED.", 80, PALE), (3.2, 420, "Everyone thought\nsomeone else would.", 62, PALE)], floor=(18, 14, 20))
    c.card()


def this_is_kevin(c):
    c.kevin(2.2, "kcrit", YELLOW, [(0, 240, "This is Kevin.", 110, INK)])
    c.kevin(2.6, "kcrit", YELLOW, [(0, 200, "He dies if nobody\npresses one button.", 78, INK)], start=53)
    c.poster(2.6, "fingers", [(0, 200, "\"Nobody\" means\nthe entire planet.", 84, INK)])
    c.kevin(2.4, "kcrit", YELLOW, [(0, 240, "No pressure.", 110, INK)], start=120)
    c.card()


def somebody_else(c):
    c.poster(2.4, "world", [(0, 190, "8 billion people.", 104, PALE), (0.9, 330, "One Kevin.", 104, YELLOW)])
    c.kevin(3, "kcrit", YELLOW, [(0, 560, "Somebody should press.", 70, INK)], clock=12)
    c.poster(3, "nobody", [(0.2, 210, "Everyone thought\nsomeone else would.", 84, PALE)], zoom=(1.0, 1.1))
    c.card(line="One creature for the whole world.\nBe the one who presses.")


def one_minute(c):
    c.kevin(1.6, "knerv", YELLOW, [(0, 220, "Once a day\nhis battery fails.", 88, INK)])
    c.kevin(4.2, "knerv", YELLOW, [(0, 560, "The whole world gets one minute.", 54, INK)], start=40, clock=60)
    c.poster(2.6, "saved", [(0.2, 220, "Be the one who did.", 96, INK)])
    c.card()


def graveyard(c):
    c.poster(2.4, "yard", [(0, 200, "Every Kevin the world\nforgot gets a grave.", 78, PALE)])
    c.stone(2.2, "cracked", "Mr. Soup", "Lived 1 minute.\nThe socket was right there.")
    c.stone(2.2, "plain", "Brenda", "9,120 presses.\nOne short.")
    c.stone(2.4, "gold", "Dumpling", "Refunds unavailable.\nSo is Dumpling.")
    c.card(line="The current one is still alive.\nFor now.")


for make in (dead_peek, this_is_kevin, somebody_else, one_minute, graveyard):
    if only and make.__name__ != only: continue
    c = Clip(make.__name__.replace("_", "-")); make(c); c.done()
