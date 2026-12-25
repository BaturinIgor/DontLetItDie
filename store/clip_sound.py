#!/usr/bin/env python3
"""Lays a synthesised sound track under the clips made by clips.py: clock ticks, a heartbeat, a flat line, thuds.
usage: clip_sound.py <clips dir> <out dir>"""
import sys, subprocess, wave, pathlib
import numpy as np

R = 44100
src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)


def tone(hz, length, decay, gain, end=None):
    t = np.arange(int(length * R)) / R
    f = hz + ((end or hz) - hz) * t / length
    env = np.minimum(1, t / 0.005) * np.exp(-t * decay) * np.minimum(1, (length - t) / 0.02)
    return np.sin(2 * np.pi * np.cumsum(f) / R) * env * gain


SOUNDS = {
    "tick": lambda: tone(1900, 0.05, 60, 0.35) + tone(950, 0.05, 80, 0.2),
    "beat": lambda: np.concatenate([tone(95, 0.16, 22, 0.9, 50), tone(80, 0.22, 18, 0.7, 44)]),
    "thud": lambda: tone(70, 0.4, 9, 1.0, 38) + np.random.default_rng(1).normal(0, 0.08, int(0.4 * R)) * np.exp(-np.arange(int(0.4 * R)) / R * 30),
    "pop": lambda: tone(420, 0.09, 30, 0.4, 700),
    "beep": lambda: tone(988, 0.12, 2, 0.22),
    "flat": lambda: tone(988, 2.6, 0.9, 0.2, 950),
    "alarm": lambda: np.concatenate([tone(880, 0.14, 3, 0.25), tone(660, 0.14, 3, 0.25)]),
    "ding": lambda: np.pad(tone(880, 0.9, 5, 0.25), (0, int(0.1 * R))) + np.pad(tone(1318.5, 0.9, 5, 0.2), (int(0.1 * R), 0)),
    "charge": lambda: tone(300, 0.7, 2, 0.3, 1500),
}
every = lambda kind, start, stop, step: [(round(start + i * step, 3), kind) for i in range(int((stop - start) / step + 0.001))]
TRACKS = {
    "dead-peek": [(0, "flat"), (3.6, "pop"), (4.4, "beat"), (5.5, "beat"), (6.6, "beat"), (7.4, "thud"), (9.8, "ding")],
    "this-is-kevin": every("beat", 0.3, 9.6, 1.05) + [(0, "pop"), (2.2, "pop"), (4.8, "thud"), (7.4, "pop"), (9.8, "ding")],
    "somebody-else": [(0, "pop"), (0.9, "thud")] + every("tick", 2.4, 5.4, 1 / 3) + every("beat", 2.5, 5.3, 0.6) + [(5.4, "beep"), (5.9, "beep"), (6.3, "flat"), (8.4, "ding")],
    "one-minute": every("alarm", 0, 1.5, 0.4) + every("tick", 1.6, 5.8, 0.25) + every("beat", 1.7, 5.7, 0.5) + [(5.8, "charge"), (6.3, "ding"), (8.4, "ding")],
    "graveyard": [(0, "thud"), (2.4, "thud"), (2.9, "beep"), (4.6, "thud"), (5.1, "beep"), (6.8, "thud"), (7.3, "ding"), (9.2, "ding")],
}
for name, events in TRACKS.items():
    clip = src / f"{name}.mp4"
    if not clip.exists(): continue
    length = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(clip)]))
    mix = np.zeros(int(length * R) + R)
    for at, kind in events:
        s = SOUNDS[kind](); i = int(at * R); mix[i:i + len(s)] += s[:len(mix) - i]
    mix = np.clip(mix[:int(length * R)] * 0.8, -1, 1)
    with wave.open(str(out / f"{name}.wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((mix * 32000).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(clip), "-i", str(out / f"{name}.wav"), "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-shortest", str(out / f"{name}.mp4")], check=True)
    (out / f"{name}.wav").unlink()
    print(name, round(length, 1))
