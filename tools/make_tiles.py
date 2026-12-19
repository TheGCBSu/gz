"""Draws the ground tiles (needs Pillow + numpy): python3 tools/make_tiles.py
Each ground type becomes sprites/tile_<type>.png, a strip of 4 variants, 64x64 each.
Every tile wraps around seamlessly, so any variants can sit next to each other.
The game blends neighbouring terrains with soft edges (see data/maps.json "terrain")."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import random

N = 64
VARIANTS = 4


def hexrgb(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=float)


def periodic_noise(rng, cells, octaves=((4, 1.0), (8, 0.5), (16, 0.25))):
    """Seamless value noise 0..1, N x N."""
    out = np.zeros((N, N))
    total = 0
    for c, amp in octaves:
        g = rng.random((c, c))
        big = np.tile(g, (3, 3))
        im = Image.fromarray((big * 255).astype(np.uint8)).resize((c * 3 * N // c, c * 3 * N // c), Image.BICUBIC)
        a = np.asarray(im, dtype=float) / 255.0
        out += a[N:2 * N, N:2 * N] * amp
        total += amp
    out /= total
    lo, hi = out.min(), out.max()
    return (out - lo) / max(1e-6, hi - lo)


class Tile:
    def __init__(self, c_dark, c_light, rng, contrast=1.0):
        n = periodic_noise(rng, 4)
        n = 0.5 + (n - 0.5) * contrast
        a, b = hexrgb(c_dark), hexrgb(c_light)
        arr = a[None, None, :] * (1 - n[..., None]) + b[None, None, :] * n[..., None]
        self.img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")      # RGB: drawing with alpha then blends
        self.d = ImageDraw.Draw(self.img, "RGBA")

    def wrap(self, fn, x, y):
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                fn(x + ox, y + oy)

    def line(self, x0, y0, x1, y1, col, w=1):
        self.wrap(lambda a, b: self.d.line([a, b, a + (x1 - x0), b + (y1 - y0)], fill=col, width=w), x0, y0)

    def ell(self, x, y, rx, ry, col):
        self.wrap(lambda a, b: self.d.ellipse([a - rx, b - ry, a + rx, b + ry], fill=col), x, y)

    def poly(self, pts, col):
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                self.d.polygon([(px + ox, py + oy) for px, py in pts], fill=col)

    def speckle(self, rng, count, cols, size=1):
        for _ in range(count):
            x, y = rng.integers(0, N, 2)
            c = cols[rng.integers(0, len(cols))]
            self.wrap(lambda a, b: self.d.rectangle([a, b, a + size - 1, b + size - 1], fill=c), x, y)

    def soften(self, r=0.6):
        # blur on a 3x3 tiled copy so edges stay seamless
        big = Image.new("RGB", (N * 3, N * 3))
        for ox in range(3):
            for oy in range(3):
                big.paste(self.img, (ox * N, oy * N))
        big = big.filter(ImageFilter.GaussianBlur(r))
        self.img = big.crop((N, N, 2 * N, 2 * N))
        self.d = ImageDraw.Draw(self.img, "RGBA")


def blades(t, rng, count, cols, length=(3, 6)):
    for _ in range(count):
        x, y = int(rng.integers(0, N)), int(rng.integers(0, N))
        l = int(rng.integers(*length))
        lean = int(rng.integers(-2, 3))
        c = cols[int(rng.integers(0, len(cols)))]
        t.line(x, y, x + lean, y - l, c, 1)
        t.line(x + 1, y, x + 1 + lean // 2, y - l + 1, c, 1)


def grass(seed, dark, light, flowers=False, litter=False):
    rng = np.random.default_rng(seed)
    t = Tile(dark, light, rng, contrast=1.1)
    d, l = hexrgb(dark), hexrgb(light)
    shadow = tuple(int(v) for v in (d * 0.7)) + (150,)
    tip = tuple(int(min(255, v * 1.25)) for v in l) + (190,)
    mid = tuple(int(v) for v in l) + (170,)
    blades(t, rng, 70, [shadow], (2, 5))
    blades(t, rng, 70, [mid, tip], (3, 6))
    if litter:
        t.speckle(rng, 14, [(120, 90, 50, 200), (150, 110, 60, 190), (90, 70, 40, 200)], 2)
    if flowers:
        for _ in range(int(rng.integers(2, 5))):
            x, y = int(rng.integers(4, N - 4)), int(rng.integers(4, N - 4))
            col = [(250, 250, 240, 255), (250, 220, 90, 255), (240, 140, 170, 255)][int(rng.integers(0, 3))]
            for dx, dy in ((0, 0), (2, 1), (-1, 2)):
                t.ell(x + dx, y + dy, 1.2, 1.2, col)
            t.ell(x + 1, y + 1, 0.6, 0.6, (230, 160, 40, 255))
    t.soften(0.45)
    return t.img


def dirt(seed, dark, light, ruts=False):
    rng = np.random.default_rng(seed)
    t = Tile(dark, light, rng, contrast=1.0)
    for _ in range(int(rng.integers(6, 12))):
        x, y = int(rng.integers(0, N)), int(rng.integers(0, N))
        r = float(rng.uniform(1.2, 3.0))
        t.ell(x + 1, y + 1, r, r * 0.8, (20, 14, 8, 110))
        t.ell(x, y, r, r * 0.8, (170, 150, 120, 235))
        t.ell(x - 0.6, y - 0.6, r * 0.5, r * 0.4, (205, 190, 160, 200))
    if ruts:
        y = int(rng.integers(18, 26))
        t.line(0, y, N, y + 2, (40, 28, 16, 70), 2)
        t.line(0, y + 22, N, y + 24, (40, 28, 16, 70), 2)
    t.speckle(rng, 40, [(30, 20, 12, 120), (200, 180, 150, 110)], 1)
    t.soften(0.4)
    return t.img


def stone(seed, dark, light):
    rng = np.random.default_rng(seed)
    t = Tile(dark, light, rng, contrast=1.1)
    for _ in range(int(rng.integers(3, 6))):          # cracks
        x, y = int(rng.integers(0, N)), int(rng.integers(0, N))
        for _s in range(4):
            nx, ny = x + int(rng.integers(-8, 9)), y + int(rng.integers(-8, 9))
            t.line(x, y, nx, ny, (10, 10, 14, 150), 1)
            x, y = nx, ny
    for _ in range(int(rng.integers(5, 9))):          # little stones
        x, y = int(rng.integers(0, N)), int(rng.integers(0, N))
        r = float(rng.uniform(1.5, 3.5))
        t.ell(x + 1, y + 1, r, r * 0.8, (10, 10, 14, 120))
        t.ell(x, y, r, r * 0.8, (118, 120, 126, 255))
        t.ell(x - 0.7, y - 0.7, r * 0.5, r * 0.4, (160, 162, 168, 220))
    t.soften(0.4)
    return t.img


def water(seed):
    rng = np.random.default_rng(seed)
    t = Tile("#1a3a5a", "#2c5a82", rng, contrast=1.1)
    for _ in range(int(rng.integers(5, 9))):
        x, y = int(rng.integers(0, N)), int(rng.integers(0, N))
        w = int(rng.integers(6, 14))
        t.line(x, y, x + w, y, (150, 200, 235, 150), 1)
        t.line(x + 2, y + 1, x + w - 2, y + 1, (120, 175, 215, 90), 1)
    t.soften(0.7)
    return t.img


def asphalt(seed, line=None):
    rng = np.random.default_rng(seed)
    t = Tile("#222427", "#2d2f33", rng, contrast=0.9)
    t.speckle(rng, 160, [(60, 62, 66, 255), (18, 18, 20, 255), (80, 82, 86, 200)], 1)
    for _ in range(int(rng.integers(0, 3))):
        x, y = int(rng.integers(0, N)), int(rng.integers(0, N))
        for _s in range(5):
            nx, ny = x + int(rng.integers(-6, 7)), y + int(rng.integers(-6, 7))
            t.line(x, y, nx, ny, (8, 8, 10, 190), 1)
            x, y = nx, ny
    if line == "v":
        t.d.rectangle([N // 2 - 3, 0, N // 2 + 2, N - 1], fill=(232, 228, 196, 245))
        t.d.rectangle([N // 2 - 3, 0, N // 2 - 2, N - 1], fill=(180, 176, 150, 255))
    if line == "h":
        t.d.rectangle([0, N // 2 - 3, N - 1, N // 2 + 2], fill=(232, 228, 196, 245))
        t.d.rectangle([0, N // 2 - 3, N - 1, N // 2 - 2], fill=(180, 176, 150, 255))
    return t.img


def sidewalk(seed):
    rng = np.random.default_rng(seed)
    t = Tile("#a0a2a6", "#b6b8bb", rng, contrast=0.8)
    t.speckle(rng, 60, [(130, 132, 136, 200), (205, 206, 208, 200)], 1)
    for k in (0, N // 2):                              # slab joints, 2x2 slabs
        t.d.line([(k, 0), (k, N)], fill=(88, 90, 94, 255), width=2)
        t.d.line([(0, k), (N, k)], fill=(88, 90, 94, 255), width=2)
        t.d.line([(k + 2, 0), (k + 2, N)], fill=(214, 215, 217, 120), width=1)
        t.d.line([(0, k + 2), (N, k + 2)], fill=(214, 215, 217, 120), width=1)
    if rng.random() < 0.5:
        x, y = int(rng.integers(8, 50)), int(rng.integers(8, 50))
        t.line(x, y, x + 7, y + 5, (70, 72, 76, 170), 1)
    return t.img


def lot(seed):
    rng = np.random.default_rng(seed)
    t = Tile("#4c4e49", "#5f6258", rng, contrast=1.0)
    t.speckle(rng, 80, [(40, 42, 38, 200), (110, 112, 100, 180)], 1)
    for _ in range(int(rng.integers(2, 5))):                # weeds
        x, y = int(rng.integers(0, N)), int(rng.integers(0, N))
        blades(t, rng, 1, [(70, 100, 50, 230)], (3, 6))
        for k in range(3):
            t.line(x + k, y, x + k - 1 + k, y - 4 - k, (84, 120, 58, 235), 1)
    t.line(int(rng.integers(0, N)), 0, int(rng.integers(0, N)), N, (24, 24, 22, 120), 1)
    t.soften(0.35)
    return t.img


def ruin_floor(seed):
    rng = np.random.default_rng(seed)
    t = Tile("#a4a6a9", "#c0c2c4", rng, contrast=0.7)
    for i in range(2):
        for j in range(2):
            if (i + j) % 2 == 0:
                t.d.rectangle([i * 32, j * 32, i * 32 + 31, j * 32 + 31], fill=(60, 62, 66, 40))
    for k in (0, 32):
        t.d.line([(k, 0), (k, N)], fill=(78, 80, 84, 255), width=2)
        t.d.line([(0, k), (N, k)], fill=(78, 80, 84, 255), width=2)
    for _ in range(int(rng.integers(1, 3))):
        x, y = int(rng.integers(4, N - 4)), int(rng.integers(4, N - 4))
        r = int(rng.integers(5, 11))
        t.ell(x, y, r, r * 0.8, (28, 28, 31, 150))
        t.ell(x, y, r * 0.55, r * 0.45, (14, 14, 16, 170))
    x, y = int(rng.integers(0, N)), int(rng.integers(0, N))
    for _s in range(4):
        nx, ny = x + int(rng.integers(-9, 10)), y + int(rng.integers(-9, 10))
        t.line(x, y, nx, ny, (20, 20, 22, 190), 1)
        x, y = nx, ny
    t.speckle(rng, 30, [(130, 132, 136, 230), (50, 52, 56, 230)], 2)
    return t.img


TILES = {
    "grass": lambda s: grass(100 + s, "#33502a", "#4a7a36", flowers=(s == 3)),
    "forest_grass": lambda s: grass(200 + s, "#1f3d1e", "#35602e", litter=True),
    "dirt": lambda s: dirt(300 + s, "#4a3524", "#6a4c33"),
    "forest_path": lambda s: dirt(400 + s, "#6b5236", "#8c6e48", ruts=(s % 2 == 0)),
    "cave": lambda s: stone(500 + s, "#34363b", "#4a4d53"),
    "water": lambda s: water(600 + s),
    "road": lambda s: asphalt(700 + s),
    "road_line_v": lambda s: asphalt(700 + s, "v"),
    "road_line_h": lambda s: asphalt(700 + s, "h"),
    "sidewalk": lambda s: sidewalk(800 + s),
    "lot": lambda s: lot(900 + s),
    "ruin_floor": lambda s: ruin_floor(1000 + s),
}

for name, fn in TILES.items():
    strip = Image.new("RGBA", (N * VARIANTS, N))
    for v in range(VARIANTS):
        strip.paste(fn(v).convert("RGBA"), (v * N, 0))
    strip.save(f"sprites/tile_{name}.png")
print("ok", len(TILES))
