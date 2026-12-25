#!/usr/bin/env python3
"""Joins the exported screenshots of each iPhone into a few overview pictures: screens/<size>/*.png -> sheets/<size>-<n>.jpg"""
import json, pathlib
from PIL import Image, ImageDraw

out = pathlib.Path("sheets")
out.mkdir(exist_ok=True)
for folder in sorted(p for p in pathlib.Path("screens").iterdir() if (p / "manifest.json").exists()):
    shots = {}
    for test in json.loads((folder / "manifest.json").read_text()):
        for a in test["attachments"]:
            if a["exportedFileName"].endswith(".png"):
                shots[a["suggestedHumanReadableName"].rsplit("_", 2)[0]] = folder / a["exportedFileName"]
    names = sorted(shots)
    if folder.name == "large":
        # Full-size copies of the large phone, for the App Store page.
        (out / "full").mkdir(exist_ok=True)
        for n in names:
            Image.open(shots[n]).convert("RGB").save(out / "full" / f"{n}.jpg", quality=90)
    for page in range(0, len(names), 8):
        part = names[page:page + 8]
        pics = []
        for n in part:
            im = Image.open(shots[n]).convert("RGB")
            pics.append(im.resize((400, round(im.height * 400 / im.width))))
        h = max(p.height for p in pics) + 24
        sheet = Image.new("RGB", (408 * 4, h * ((len(pics) + 3) // 4)), "white")
        draw = ImageDraw.Draw(sheet)
        for i, (n, p) in enumerate(zip(part, pics)):
            x, y = 408 * (i % 4), h * (i // 4)
            draw.text((x + 6, y + 6), n, fill="black")
            sheet.paste(p, (x, y + 24))
        sheet.save(out / f"{folder.name}-{page // 8 + 1}.jpg", quality=82)
