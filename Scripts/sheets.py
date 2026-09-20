#!/usr/bin/env python3
"""Build contact sheets from Screenshots/round-N/shots into Screenshots/round-N/sheets."""
import sys, pathlib, collections
from PIL import Image, ImageDraw
rnd = sys.argv[1]
src = pathlib.Path(f"Screenshots/round-{rnd}/shots"); out = pathlib.Path(f"Screenshots/round-{rnd}/sheets")
out.mkdir(exist_ok=True)
groups = collections.OrderedDict()
for f in sorted(src.glob("*.png")):
    parts = f.stem.split("-")
    key = "-".join(parts[:2]) if len(parts) > 1 else f.stem
    groups.setdefault(key, []).append(f)
W, H = 300, 652
for key, files in groups.items():
    cols = min(6, len(files)); rows = (len(files) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (W + 10) + 10, rows * (H + 30) + 10), "white")
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(files):
        im = Image.open(f).convert("RGB").resize((W, H), Image.LANCZOS)
        x = 10 + (i % cols) * (W + 10); y = 10 + (i // cols) * (H + 30)
        sheet.paste(im, (x, y)); d.text((x, y + H + 4), f.stem, fill="black")
    sheet.save(out / f"{key}.png")
    print(key, len(files))
