#!/usr/bin/env python3
"""Second and third batch of vertical clips: short jokes that loop, each one idea, picture and sound in one pass.
usage: clips2.py <dir with keyed frame folders> <app icon> <out dir> <clip name> [still times...]
With still times it writes PNG stills instead of the film."""
import sys, glob, subprocess, wave, pathlib, functools
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

W, H, FPS, R = 1080, 1920, 24, 44100
films, icon, out, name = pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3]), sys.argv[4]
stills = [float(a) for a in sys.argv[5:]]
out.mkdir(parents=True, exist_ok=True)
YELLOW, SAND, NIGHT, FLOOR, INK, PALE, RED, GREEN, WHITE = (255, 208, 46), (242, 173, 20), (31, 26, 34), (18, 14, 20), (43, 20, 28), (246, 238, 242), (224, 38, 58), (52, 199, 89), (255, 255, 255)


@functools.lru_cache(None)
def font(size, weight="ExtraBold"): return ImageFont.truetype(f"/usr/share/fonts/opentype/inter/Inter-{weight}.otf", size)


@functools.lru_cache(None)
def listing(film): return sorted(glob.glob(str(films / film / "*.png")))


@functools.lru_cache(64)
def kevin(film, i, width, charge):
    """One frame of him with the battery filled: his battery is a hole in the picture, so the charge is painted behind it."""
    im = Image.open(listing(film)[i % len(listing(film))]).convert("RGBA")
    px = np.array(im); a = px[..., 3]
    bits, n = ndimage.label(a > 0)  # crumbs left by the cut-out around his head
    if n > 1:
        size = np.bincount(bits.ravel()); size[0] = 0
        a[(size < size.max() * 0.02)[bits]] = 0; im = Image.fromarray(px)
    lab, _ = ndimage.label(a < 90)
    best = None
    for k, s in enumerate(ndimage.find_objects(lab), 1):
        h, w = s[0].stop - s[0].start, s[1].stop - s[1].start
        if 25 < h < 120 and 40 < w < 170 and s[0].start > 200 and (lab[s] == k).mean() > 0.55:
            if best is None or h * w > best[0]: best = (h * w, k, s)
    under = Image.new("RGBA", im.size, (0, 0, 0, 0))
    if best:
        _, k, s = best
        hole = ndimage.binary_dilation(lab == k, iterations=3)
        x0, x1 = s[1].start, s[1].stop
        px = np.zeros((*a.shape, 4), np.uint8)
        px[hole] = (247, 233, 208, 255)
        full = hole.copy(); full[:, int(x0 + (x1 - x0) * charge):] = False
        px[full] = ((RED if charge < 0.3 else GREEN) + (255,))
        under = Image.fromarray(px)
    under.alpha_composite(im)
    return under.resize((width, width), Image.LANCZOS)


def ease(t, over=0.22): return 1 - (1 - min(1, max(0, t / over))) ** 3


def say(img, y, text, size, fill, t=9.0, x=W // 2, anchor="m"):
    """Lines that rise into place."""
    if t < 0: return
    e = ease(t); lay = Image.new("RGBA", (W, int(size * 1.16 * (text.count("\n") + 1)) + 60), (0, 0, 0, 0)); d = ImageDraw.Draw(lay)
    for i, line in enumerate(text.split("\n")):
        d.text((x, 10 + i * size * 1.14), line, font=font(size), fill=fill + (int(255 * e),), anchor=anchor + "a")
    img.alpha_composite(lay, (0, int(y + (1 - e) * 36)))


def stage(back, floor=None, line=1400):
    img = Image.new("RGBA", (W, H), back + (255,))
    if floor: ImageDraw.Draw(img).ellipse([-500, line, W + 500, line + 1400], fill=floor + (255,))
    return img


def put(img, film, i, width, x, y, charge=0.8): img.alpha_composite(kevin(film, int(i), width, round(charge, 2)), (int(x - width / 2), int(y)))


def bubble(img, y, text, t, size=56, right=True):
    """A chat message that pops in."""
    if t < 0: return
    e = 0.7 + 0.3 * ease(t, 0.16); f = font(size, "SemiBold")
    w = int(f.getlength(text)) + 90; h = size + 66
    lay = Image.new("RGBA", (w + 24, h), (0, 0, 0, 0)); d = ImageDraw.Draw(lay)
    col = (10, 124, 255) if right else (233, 233, 238)
    d.rounded_rectangle([0, 0, w, h - 1], h // 2, fill=col + (255,))
    if right: d.polygon([(w - 46, h - 1), (w + 20, h - 1), (w - 8, h - 46)], fill=col + (255,))
    d.text((w // 2, h // 2), text, font=f, fill=(WHITE if right else INK) + (255,), anchor="mm")
    lay = lay.resize((int(lay.width * e), int(lay.height * e)), Image.LANCZOS)
    img.alpha_composite(lay, (W - 130 - lay.width, int(y + h - lay.height)) if right else (90, int(y + h - lay.height)))


@functools.lru_cache(None)
def app_icon(size):
    im = Image.open(icon).convert("RGBA").resize((size, size), Image.LANCZOS); m = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], int(size * 4 * 0.225), fill=255)
    im.putalpha(m.resize((size, size), Image.LANCZOS)); return im


def tag(t, line):
    """The end card: which app this is."""
    img = stage(NIGHT); s = int(330 * (0.85 + 0.15 * ease(t)))
    img.alpha_composite(app_icon(s), ((W - s) // 2, 520 + (330 - s) // 2))
    say(img, 930, "Don't Let It Die", 112, YELLOW, t); say(img, 1090, line, 56, PALE, t - 0.25); say(img, 1290, "Free on the App Store", 52, (255, 120, 104), t - 0.5)
    return img


# Each clip: seconds of the joke, the end line, a painter of the frame at t, and the sounds.

def dont_scroll(t):
    left = max(0, 8 - t)
    if t < 8:
        img = stage(YELLOW, SAND)
        put(img, "knerv", 40 + t * 24, 1080, W / 2, 610, 0.05 + 0.75 * left / 8)
        if t < 3.4: say(img, 230, "If you scroll away,\nhe dies.", 104, INK, 9 if t < 0.05 else t + 0.15)
        elif t < 6: say(img, 230, "He can see\nyour thumb.", 104, INK, t - 3.4)
        else: say(img, 230, "Do not.", 150, RED, t - 6)
        say(img, 500, f"{int(np.ceil(left))}", 190, RED)
        return img
    img = stage(YELLOW, SAND); put(img, "ksaved", 118 + (t - 8) * 24, 1080, W / 2, 610, 1.0)
    say(img, 230, "OK. You may go.", 104, INK, t - 8); say(img, 390, "Somebody else has him now.\nProbably.", 60, INK, t - 9.2)
    return img


MOODS = [("Kevin on Monday", 0), ("Kevin on Friday", 60), ("Kevin on vacation", 10), ("Kevin in love", 70), ("Kevin winning\nthe lottery", 20)]


def moods(t):
    img = stage(YELLOW, SAND); k = int(t / 1.35)
    if k < 5:
        put(img, "kfine", MOODS[k][1] + (t - k * 1.35) * 24, 1000, W / 2, 610, 0.5); say(img, 250, MOODS[k][0], 104, INK, 9 if t < 0.05 else (t - k * 1.35) + 0.12); return img
    u = t - 6.75; put(img, "ksaved", 112 + u * 24, 1060, W / 2, 570, 1.0)
    say(img, 250, "Kevin when a stranger\npresses the button", 82, INK, u); say(img, 480, "That was the happy one.", 66, RED, u - 2.3)
    return img


SORRY = [(0.0, "sorry i was asleep"), (1.5, "i was in a meeting"), (3.0, "thought someone else did it"), (4.6, "my phone was at 1%")]


def excuses(t):
    img = stage(NIGHT, FLOOR, 1470); put(img, "kcrit", 60 + t * 24, 1000, W / 2 - 40, 760, max(0.06, 0.26 - t * 0.03))
    if t < 6.6:
        for i, (at, text) in enumerate(SORRY): bubble(img, 230 + i * 150, text, t - at + (0.3 if i == 0 else 0))
    else: say(img, 330, "So was he.", 150, PALE, t - 6.6)
    return img


def one_percent(t):
    img = stage(YELLOW); d = ImageDraw.Draw(img); d.rectangle([0, 960, W, H], fill=NIGHT + (255,))
    dx = 7 * np.sin(t * 47)
    put(img, "knerv", 95 + (t * 24) % 170, 700, W / 2 + dx, 275, 0.08); put(img, "kcrit", t * 24, 660, W / 2, 1165, 0.08)
    say(img, 190, "You at 1%", 100, INK); say(img, 1000, "Kevin at 1%", 100, PALE)
    say(img, 1125, "Tuesday.", 80, YELLOW, t - 2.6)
    return img


JOB = [(1.0, "1 button. Once a day."), (2.3, "Pay: nothing."), (3.6, "Experience: a thumb."), (4.9, "If nobody shows up,\nhe dies.")]


def job(t):
    img = stage(YELLOW, SAND, 1500); late = t >= 7.2
    put(img, "kyawn" if late else "kfine", 20 + (t - 7.2) * 24 if late else t * 24, 1050 if late else 820, W / 2, 690 if late else 860, 0.45)
    say(img, 210, "NOW HIRING", 138, RED)
    if t < 7.2:
        for i, (at, text) in enumerate(JOB): say(img, 400 + i * 104, text, 70, INK, t - at)
    else: say(img, 420, "This is your boss.", 96, INK, t - 7.2)
    return img


def yawn(t):
    img = stage(NIGHT, FLOOR)
    if t < 2.4: f = t * 6
    else: f = min(167, 14 + (t - 2.4) * 22)
    put(img, "kyawn", f, 1120, W / 2, 590, 0.4)
    if t < 2.4: say(img, 230, "You will yawn\nin 5 seconds.", 112, PALE, 9 if t < 0.05 else t + 0.12)
    elif t < 7: say(img, 230, "Do not look\nat his mouth.", 104, PALE, t - 2.4)
    else: say(img, 230, "Did you?", 150, YELLOW, t - 7); say(img, 430, "He does this all day.", 66, PALE, t - 7.8)
    return img


# Third batch: every clip speaks to the viewer in its first frame, as dont-scroll did (57% stayed, against 17% for new-year).

def do_nothing(t):
    left = max(0, 8 - t)
    if t < 8:
        img = stage(YELLOW, SAND, 1470)
        put(img, "kfall", min(66, t * 8.2), 1250, W / 2, 620, 0.04 + 0.7 * left / 8)
        if t < 3.2: say(img, 210, "Do nothing\nfor 8 seconds.", 112, INK)
        elif t < 5.8: say(img, 210, "Good. That is what\neveryone else does.", 94, INK, t - 3.2)
        else: say(img, 210, "Keep doing\nnothing.", 112, INK, t - 5.8)
        say(img, 480, f"{int(np.ceil(left))}", 190, RED)
        return img
    u = t - 8; img = stage(NIGHT, FLOOR, 1470); put(img, "kfall", min(149, 66 + u * 46), 1250, W / 2, 620, 0.0)
    say(img, 230, "Perfect.", 170, YELLOW, u - 0.2); say(img, 450, "You killed him.", 104, PALE, u - 1.5)
    return img


def pause(t):
    left = max(0, 7 - t)
    if t < 7:
        img = stage(YELLOW, SAND); put(img, "knerv", 160 + t * 24, 1080, W / 2, 610, 0.03 + 0.5 * left / 7)
        if t < 4: say(img, 210, "Pause this video.\nOr he dies.", 108, INK)
        else: say(img, 210, "You are still\nwatching.", 108, INK, t - 4)
        say(img, 480, f"{int(np.ceil(left))}", 190, RED)
        return img
    u = t - 7; img = stage(NIGHT, FLOOR); put(img, "kdead", 20 + u * 24, 1180, W / 2, 560, 0.0)
    say(img, 230, "You had one button.", 92, PALE, u); say(img, 400, "He is still looking at you.", 66, YELLOW, u - 1.7)
    return img


READ = [(0.0, "Keep reading.\nIt keeps him awake."), (2.0, "If you stop,\nhe falls asleep."), (3.8, "So this sentence\nis for him."), (5.4, "This one too."), (6.6, "You are doing great."), (7.9, "He is so tired."), (9.1, "There is\nno more text.")]


def keep_reading(t):
    img = stage(NIGHT, FLOOR); k = max(i for i, (at, _) in enumerate(READ) if t >= at)
    # While there is text he stands; then his eyes close and he goes.
    if t < 9.1: put(img, "klow2", t * 15, 1180, W / 2 + 90, 620, 0.5 - t * 0.04)
    elif t < 10.9: put(img, "kfall", 84 + (t - 9.1) * 12, 1180, W / 2, 620, 0.08)
    else: put(img, "kfall", min(149, 106 + (t - 10.9) * 40), 1180, W / 2, 620, 0.0)
    if t < 10.9: say(img, 250, READ[k][1], 92, PALE, 9 if k == 0 else t - READ[k][0])
    else: say(img, 250, "Why did you stop?", 100, YELLOW, t - 10.9)
    return img


def staring(t):
    img = stage(YELLOW, SAND); on = 1.6 <= t < 8.2
    if t < 8.2: put(img, "kfine", 76 + 12 * abs((t + 1) % 2 - 1), 1560, W / 2, 560, 0.6)  # the part of the film where he does not blink
    else: put(img, "kfine", min(38, 26 + (t - 8.2) * 15) if t < 9.4 else 38 + (t - 9.4) * 24, 1560, W / 2, 560, 0.6)
    if t < 1.6: say(img, 210, "Staring contest.\nYou against Kevin.", 98, INK)
    elif on:
        say(img, 210, "Do not blink." if t < 5 else "Your eyes are dry.", 112, INK, t - (1.6 if t < 5 else 5)); say(img, 370, f"{t - 1.6:.1f}", 150, RED)
    elif t < 9.4: say(img, 210, "...", 150, INK, t - 8.2)
    else: say(img, 210, "He blinked. You win.", 98, INK, t - 9.4); say(img, 370, "He has never won anything.", 68, RED, t - 10.9)
    return img


def behind_you(t):
    img = stage(NIGHT, FLOOR)
    f = (34 if t < 2.2 else 30 + (t - 2.2) * 5) if t < 4.2 else 100 + (t - 4.2) * 9 if t < 6.2 else 190 + (t - 6.2) * 5 if t < 8.6 else 325 + (t - 8.6) * 9
    put(img, "knerv", f, 1180, W / 2, 590, 0.5)
    if t < 2.2: say(img, 230, "Do not turn around.\nKevin is checking.", 94, PALE)
    elif t < 4.2: say(img, 230, "Right side: clear.", 112, PALE, t - 2.2)
    elif t < 6.2: say(img, 230, "Left side: clear.", 112, PALE, t - 4.2)
    elif t < 8.6: say(img, 230, "Oh.", 200, RED, t - 6.2)
    else: say(img, 230, "It is your homework.", 94, YELLOW, t - 8.6)
    return img


def sound_on(t):
    img = stage(NIGHT, FLOOR, 1470); slow = t > 5.2
    put(img, "kcrit", 60 + t * (12 if slow else 24), 1150, W / 2 - 40, 640, max(0.05, 0.3 - t * 0.03))
    if t < 2.6: say(img, 230, "Turn your sound on.\nListen to him.", 94, PALE)
    elif t < 5.2: say(img, 230, "That is his heart.", 110, PALE, t - 2.6)
    elif t < 8: say(img, 230, "It is getting slower.", 102, PALE, t - 5.2)
    elif t < 9.6: pass
    else: say(img, 230, "Just kidding.\nHe runs on a battery.", 88, YELLOW, t - 9.6)
    return img


def tone(hz, length, decay, gain, end=None):
    t = np.arange(int(length * R)) / R; f = hz + ((end or hz) - hz) * t / length
    return np.sin(2 * np.pi * np.cumsum(f) / R) * np.minimum(1, t / 0.005) * np.exp(-t * decay) * np.minimum(1, (length - t) / 0.02) * gain


SOUNDS = {
    "tick": lambda: tone(1900, 0.05, 60, 0.35) + tone(950, 0.05, 80, 0.2), "beat": lambda: np.concatenate([tone(95, 0.16, 22, 0.9, 50), tone(80, 0.22, 18, 0.7, 44)]),
    "thud": lambda: tone(70, 0.4, 9, 1.0, 38), "pop": lambda: tone(420, 0.09, 30, 0.4, 700), "sent": lambda: tone(520, 0.12, 18, 0.4, 1040),
    "alarm": lambda: np.concatenate([tone(880, 0.14, 3, 0.2), tone(660, 0.14, 3, 0.2)]), "charge": lambda: tone(300, 0.7, 2, 0.3, 1500),
    "ding": lambda: np.pad(tone(880, 0.9, 5, 0.25), (0, int(0.1 * R))) + np.pad(tone(1318.5, 0.9, 5, 0.2), (int(0.1 * R), 0)),
}
every = lambda kind, a, b, step: [(a + i * step, kind) for i in range(int((b - a) / step + 0.001))]
CLIPS = {
    "dont-scroll": (dont_scroll, 11.2, "He is alive right now.\nKeep it that way.", [(0, "thud"), (3.4, "pop"), (6, "thud"), (8, "charge"), (9.2, "pop")] + every("tick", 1, 8, 1) + every("beat", 5.5, 8, 0.55)),
    "moods": (moods, 11.2, "One Kevin for the whole world.\nPress to keep him alive.", [(i * 1.35, "pop") for i in range(5)] + [(6.75, "charge"), (9.05, "pop")]),
    "excuses": (excuses, 8.8, "One Kevin for the whole world.\nNo excuses.", [(max(0, a), "sent") for a, _ in SORRY] + every("beat", 0.7, 6.3, 1.1) + [(6.6, "thud")]),
    "one-percent": (one_percent, 5.6, "One Kevin for the whole world.\nHe lives on your presses.", every("alarm", 0, 2.4, 0.42) + [(2.6, "thud")] + every("beat", 3.2, 5.4, 1.0)),
    "job": (job, 9.8, "One Kevin for the whole world.\nYour shift starts now.", [(0, "thud")] + [(a, "pop") for a, _ in JOB] + [(7.2, "ding")]),
    "yawn": (yawn, 10.0, "One Kevin for the whole world.\nKeep him awake.", [(0, "thud"), (2.4, "pop"), (7, "ding"), (7.8, "pop")] + every("tick", 0.8, 2.4, 0.8)),
    "do-nothing": (do_nothing, 11.4, "One Kevin for the whole world.\nDo something.", [(0, "thud"), (3.2, "pop"), (5.8, "pop")] + every("tick", 1, 8, 1) + [(8.9, "thud"), (9.5, "pop")]),
    "pause": (pause, 10.8, "One Kevin for the whole world.\nHere is a better button.", [(0, "thud"), (4, "pop")] + every("tick", 1, 7, 1) + every("beat", 4.5, 7, 0.6) + [(7, "thud"), (8.7, "pop")]),
    "keep-reading": (keep_reading, 13.2, "One Kevin for the whole world.\nKeep him awake.", [(a, "pop") for a, _ in READ] + [(11.6, "thud")]),
    "staring": (staring, 13.0, "One Kevin for the whole world.\nKeep an eye on him.", [(0, "thud"), (1.6, "ding"), (5, "pop"), (9.4, "charge"), (10.9, "pop")] + every("tick", 2.6, 8.2, 1)),
    "behind-you": (behind_you, 10.8, "One Kevin for the whole world.\nWatch his back too.", [(0, "thud"), (2.2, "pop"), (4.2, "pop"), (6.2, "thud"), (8.6, "ding")] + every("beat", 0.9, 6, 1.0) + every("beat", 6.9, 8.4, 0.5)),
    "sound-on": (sound_on, 12.0, "One Kevin for the whole world.\nKeep him charged.", every("beat", 0.2, 5.2, 0.8) + [(6.0, "beat"), (7.4, "beat"), (9.6, "ding")]),
}
END = 2.4
draw, joke, line, events = CLIPS[name]
paint = lambda t: draw(t) if t < joke else tag(t - joke, line)
if stills:
    for t in stills: paint(t).convert("RGB").save(out / f"{name}-{t}.png")
    sys.exit()
total = joke + END; mix = np.zeros(int((total + 3) * R))
for at, kind in events + [(joke, "ding")]:
    s = SOUNDS[kind](); i = int(at * R); mix[i:i + len(s)] += s
wav = out / f"{name}.wav"
with wave.open(str(wav), "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((np.clip(mix[:int(total * R)] * 0.8, -1, 1) * 32000).astype(np.int16).tobytes())
pipe = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-i", str(wav), "-c:v", "libx264", "-preset", "medium",
                         "-pix_fmt", "yuv420p", "-crf", "17", "-c:a", "aac", "-b:a", "160k", "-shortest", "-movflags", "+faststart", str(out / f"{name}.mp4")], stdin=subprocess.PIPE)
for i in range(round(total * FPS)): pipe.stdin.write(paint(i / FPS).convert("RGB").tobytes())
pipe.stdin.close(); pipe.wait(); wav.unlink(); print(name, round(total, 1), "s")
