#!/usr/bin/env python3
"""Draws the app icon: a spiral galaxy of neon shapes on a dark warped grid.

    python3 tools/make-icon.py            (needs Pillow; llvm-rc for app.res)

Writes icons/app.png (256), icons/app-512.png, icons/app.ico (16-256) and,
when llvm-rc is installed, icons/app.res (app.ico as icon 101, Dolphin's IDI_ICON1, for the Windows
linker).
"""
import math
import os
import random
import shutil
import subprocess
import tempfile

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE = 1024
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "icons")

COLOURS = [
    (0, 240, 255),   # cyan
    (255, 60, 200),  # magenta
    (120, 255, 80),  # green
    (255, 210, 40),  # yellow
    (255, 110, 40),  # orange
    (150, 110, 255), # violet
]


def rounded_mask(size, radius):
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size - 1, size - 1), radius, fill=255)
    return mask


def background():
    img = Image.new("RGB", (SIZE, SIZE), (6, 6, 22))
    # Radial wash towards the middle.
    wash = Image.new("L", (SIZE, SIZE), 0)
    d = ImageDraw.Draw(wash)
    for r in range(SIZE // 2, 0, -8):
        d.ellipse((SIZE / 2 - r, SIZE / 2 - r, SIZE / 2 + r, SIZE / 2 + r),
                  fill=int(70 * (1 - r / (SIZE / 2)) ** 1.5))
    img = Image.composite(Image.new("RGB", img.size, (40, 20, 90)), img, wash)

    # A grid pulled in towards the centre, like gravity.
    grid = Image.new("RGB", img.size, 0)
    g = ImageDraw.Draw(grid)
    c = SIZE / 2

    def warp(x, y):
        dx, dy = x - c, y - c
        r = math.hypot(dx, dy)
        k = 1 - 0.35 * math.exp(-(r / (SIZE * 0.28)) ** 2)
        return c + dx * k, c + dy * k

    step = SIZE / 12
    for i in range(13):
        a = i * step
        g.line([warp(a, t) for t in range(0, SIZE + 1, 16)], fill=(30, 50, 120), width=3)
        g.line([warp(t, a) for t in range(0, SIZE + 1, 16)], fill=(30, 50, 120), width=3)
    return ImageChops.add(img, grid)


def shape(draw, kind, x, y, s, angle, colour, width):
    if kind == "circle":
        draw.ellipse((x - s, y - s, x + s, y + s), outline=colour, width=width)
        return
    sides = {"triangle": 3, "square": 4, "diamond": 4, "pentagon": 5}[kind]
    offset = angle + (math.pi / 4 if kind == "square" else 0)
    pts = [(x + s * math.cos(offset + 2 * math.pi * i / sides),
            y + s * math.sin(offset + 2 * math.pi * i / sides)) for i in range(sides)]
    if kind == "diamond":
        pts = [(x + s * 0.65 * math.cos(angle + math.pi * i / 2) * (1.0 if i % 2 else 0.6),
                y + s * math.sin(angle + math.pi * i / 2) * (1.0 if i % 2 else 0.6)) for i in range(4)]
    draw.polygon(pts, outline=colour, width=width)


def galaxy():
    rng = random.Random(7)
    layer = Image.new("RGB", (SIZE, SIZE), 0)
    d = ImageDraw.Draw(layer)
    c = SIZE / 2
    kinds = ["diamond", "square", "triangle", "circle", "pentagon"]
    arms = 2
    for arm in range(arms):
        base = arm * 2 * math.pi / arms
        for i in range(16):
            t = i / 15
            r = 70 + t * SIZE * 0.36
            theta = base + t * 3.4 + rng.uniform(-0.06, 0.06)
            x = c + r * math.cos(theta) + rng.uniform(-6, 6)
            y = c + r * math.sin(theta) * 0.92 + rng.uniform(-6, 6)
            s = 22 + 34 * t
            colour = COLOURS[(i + arm * 3) % len(COLOURS)]
            shape(d, kinds[(i + arm) % len(kinds)], x, y, s, theta + rng.uniform(0, 3),
                  colour, 12)
    # Sparks between the arms.
    for _ in range(60):
        r = rng.uniform(40, SIZE * 0.44)
        a = rng.uniform(0, 2 * math.pi)
        x, y = c + r * math.cos(a), c + r * math.sin(a)
        e = rng.uniform(2, 5)
        d.ellipse((x - e, y - e, x + e, y + e), fill=rng.choice(COLOURS))
    return layer


def core():
    layer = Image.new("RGB", (SIZE, SIZE), 0)
    d = ImageDraw.Draw(layer)
    c = SIZE / 2
    for r, col in ((110, (60, 120, 255)), (70, (140, 220, 255)), (38, (255, 255, 255))):
        d.ellipse((c - r, c - r, c + r, c + r), fill=col)
    return layer.filter(ImageFilter.GaussianBlur(28))


def glow(layer, radius, strength):
    blurred = layer.filter(ImageFilter.GaussianBlur(radius))
    return Image.eval(blurred, lambda v: min(255, int(v * strength)))


def main():
    img = background()
    shapes = galaxy()
    img = ImageChops.add(img, glow(shapes, 26, 1.6))
    img = ImageChops.add(img, glow(shapes, 8, 1.3))
    img = ImageChops.add(img, shapes)
    img = ImageChops.add(img, core())

    rgba = img.convert("RGBA")
    rgba.putalpha(rounded_mask(SIZE, SIZE // 6))

    os.makedirs(OUT, exist_ok=True)
    rgba.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "app-512.png"))
    rgba.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, "app.png"))
    rgba.save(os.path.join(OUT, "app.ico"),
              sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

    rc = shutil.which("llvm-rc")
    if rc:
        with tempfile.TemporaryDirectory() as tmp:
            script = os.path.join(tmp, "app.rc")
            with open(script, "w") as f:
                f.write('101 ICON "app.ico"\n')
            shutil.copy(os.path.join(OUT, "app.ico"), tmp)
            subprocess.run([rc, "/FO", os.path.join(OUT, "app.res"), script], check=True, cwd=tmp)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
