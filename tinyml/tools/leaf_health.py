"""
Leaf colour health check — Python reference of what the ESP32 firmware does.

Runs on the SAME 64x64 RGB image the model sees. Only the centre 48x48 pixels
are used (the leaf is usually in the middle; edges are background). Each pixel
is converted to hue / saturation / value with integer maths and counted as
green, yellow or brown; anything else (sky, soil-grey, white, black, very dark
or very pale pixels) is ignored. The shares of green / yellow / brown among the
counted pixels give a simple status.

The firmware (esp32_firmware/leafdoc/leafdoc.ino, leafHealth()) uses exactly the
same integer rules, so this file is also used to tune the thresholds:

    python tools/leaf_health.py data/campus_leaves/Other_leaf   # prints + contact sheet
"""
import sys
from pathlib import Path

import numpy as np

CROP = 8                 # ignore 8 px on every side -> centre 48x48
MIN_LEAF_SHARE = 15      # % of the centre that must be leaf-coloured, else "unclear"


def tdiv(a, b):
    """Integer division that truncates toward zero, like C (Python's // floors)."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b > 0) else -q


def hsv_int(r, g, b):
    """Integer HSV exactly like the firmware: h in 0..359, s and v in 0..255."""
    mx, mn = max(r, g, b), min(r, g, b)
    v = mx
    d = mx - mn
    s = 0 if mx == 0 else (255 * d) // mx
    if d == 0:
        h = 0
    elif mx == r:
        h = tdiv(60 * (g - b), d)
        if h < 0:
            h += 360
    elif mx == g:
        h = 120 + tdiv(60 * (b - r), d)
    else:
        h = 240 + tdiv(60 * (r - g), d)
    return h, s, v


def pixel_class(r, g, b):
    """0 = ignore, 1 = green, 2 = yellow, 3 = brown."""
    h, s, v = hsv_int(r, g, b)
    if v < 40 or s < 30:          # too dark, or grey / white / washed out
        return 0
    if 75 <= h < 190:
        return 1                  # green (yellow-green up to blue-green); grey-green leaves too
    if s < 50:
        return 0                  # pale non-green: pavement, sand, sky glare
    if 45 <= h < 75:
        return 2 if v >= 70 else 3    # yellow; dark yellow = olive-brown
    if 30 <= h < 45 and v >= 170 and s >= 120:
        return 2                  # bright golden / orange-yellow is yellowing, not dead tissue
    if 18 <= h < 45:
        return 3                  # brown / tan / orange-brown (dried or dead tissue)
    return 0                      # red, pink, purple, blue: pigment, flowers, sky - ignored


def leaf_health(rgb64):
    """rgb64: 64x64x3 uint8. Returns dict(green, yellow, brown, leaf, status)."""
    counts = [0, 0, 0, 0]
    area = 0
    for y in range(CROP, 64 - CROP):
        for x in range(CROP, 64 - CROP):
            r, g, b = (int(c) for c in rgb64[y, x])
            counts[pixel_class(r, g, b)] += 1
            area += 1
    leaf = counts[1] + counts[2] + counts[3]
    leaf_pct = 100 * leaf // area
    if leaf == 0 or leaf_pct < MIN_LEAF_SHARE:
        return dict(green=0, yellow=0, brown=0, leaf=leaf_pct, status="unclear")
    gp, yp, bp = (100 * counts[i] // leaf for i in (1, 2, 3))
    return dict(green=gp, yellow=yp, brown=bp, leaf=leaf_pct, status=status_from(gp, yp, bp))


def status_from(green, yellow, brown):
    if max(yellow, brown) >= 30:
        return "dried" if brown > yellow else "yellowing"   # whichever colour dominates
    if brown + yellow >= 15:
        return "patches"          # some yellow or brown patches
    return "green"                # looks healthy


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
    import train_tiny_model as T
    from PIL import Image, ImageDraw
    folder = Path(sys.argv[1])
    files = sorted(p for p in folder.iterdir() if p.suffix.lower() in T.IMAGE_EXTS)
    tiles = []
    for f in files:
        rgb = T.box_resize(np.array(Image.open(f).convert("RGB")), 64)
        h = leaf_health(rgb)
        print(f"{f.name:28s} leaf {h['leaf']:3d}%  G{h['green']:3d} Y{h['yellow']:3d} B{h['brown']:3d}  -> {h['status']}")
        t = Image.fromarray(rgb).resize((160, 160), Image.NEAREST)
        canvas = Image.new("RGB", (160, 190), "white"); canvas.paste(t, (0, 0))
        ImageDraw.Draw(canvas).text((3, 163), f"{h['status']} G{h['green']} Y{h['yellow']} B{h['brown']}", fill="black")
        tiles.append(canvas)
    if len(sys.argv) > 2:
        W = 8
        sheet = Image.new("RGB", (W * 162, ((len(tiles) + W - 1) // W) * 192), "white")
        for i, t in enumerate(tiles):
            sheet.paste(t, ((i % W) * 162, (i // W) * 192))
        sheet.save(sys.argv[2])
