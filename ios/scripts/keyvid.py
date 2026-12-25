"""Cuts a Kevin clip out of its flat teal background: square crop, soft colour key, a see-through battery window,
and a cross-faded seam so the clip loops. The battery moves with his body, so
its window is followed from frame to frame. A seed of 0 0 leaves the battery as drawn.
Usage: keyvid.py frames_dir out_dir x0 seedx seedy [loop_frames]"""
import sys, os, glob
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
src, out, x0, sx, sy = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])
k = int(sys.argv[6]) if len(sys.argv) > 6 else 0
os.makedirs(out, exist_ok=True)
files = sorted(glob.glob(src + '/*.png'))
seed = [sx, sy]
def cut(f):
    sx, sy = seed
    a = np.asarray(Image.open(f).convert('RGB'))[:, x0:x0 + 720].astype(np.int16)
    bg = np.median(a[:40, :40].reshape(-1, 3), 0)
    d = np.abs(a - bg).sum(2)
    al = np.clip((d - 36) / 60.0, 0, 1)
    al = np.where(ndi.binary_opening(al > 0.5, iterations=2) | (al < 0.5), al, 0)  # drop specks of noise
    aa = np.maximum(al, 0.05)[..., None]
    rgb = np.clip((a - (1 - aa) * bg) / aa, 0, 255)
    # the battery window: the cream area around the seed, closed in by the black outline
    light = a.sum(2) > 520
    hole = np.zeros(al.shape, bool)
    if not (sx or sy): return np.dstack([rgb, al * 255]).astype(np.uint8), hole
    lab, _ = ndi.label(light[sy - 70:sy + 70, sx - 120:sx + 120])
    L = lab[70, 120]
    if L:
        hole[sy - 70:sy + 70, sx - 120:sx + 120] = lab == L
        if hole.sum() > 14000: hole[:] = False   # leaked out of the battery
        else: ys, xs = np.where(hole); seed[0], seed[1] = int(xs.mean()), int(ys.mean())
    al = np.where(ndi.binary_dilation(hole, iterations=1), 0, al)
    return np.dstack([rgb, al * 255]).astype(np.uint8), hole
frames = [cut(f) for f in files]
boxes = [np.where(h) for _, h in frames if h.any()]
print('frames', len(frames), 'holes', len(boxes))
if boxes: print('window x', min(b[1].min() for b in boxes), max(b[1].max() for b in boxes), 'y', min(b[0].min() for b in boxes), max(b[0].max() for b in boxes))
imgs = [f for f, _ in frames]
if k:
    L = len(imgs) - k
    res = []
    for j in range(L):
        if j < k:
            t = j / k
            res.append((imgs[L + j].astype(np.float32) * (1 - t) + imgs[j].astype(np.float32) * t).astype(np.uint8))
        else: res.append(imgs[j])
    imgs = res
for i, im in enumerate(imgs): Image.fromarray(im).save(f'{out}/{i:03d}.png', compress_level=1)
print('written', len(imgs))
