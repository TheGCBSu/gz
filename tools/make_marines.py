"""Draws the marine sprites (needs Pillow): python3 tools/make_marines.py
For each of male/female it writes into sprites/:
  marine_<g>.png               top-down body, 64x64, facing right (arms are drawn by the game's poses)
  marine_<g>_portrait.png      bust, 128x128, facing left
plus *_mask.png: white = armour (tinted with the uniform colour), grey = trim (lighter tint), black = not tinted.
The game recolours them at runtime from data/marines.json, so adding a colour needs no new art."""
from PIL import Image, ImageDraw, ImageFilter, ImageOps
import math

S = 4  # supersample


def shade(v):
    v = max(0, min(255, int(v)))
    return (v, v, v, 255)


class Canvas:
    def __init__(self, size):
        self.n = size * S
        self.img = Image.new("RGBA", (self.n, self.n), (0, 0, 0, 0))
        self.mask = Image.new("L", (self.n, self.n), 0)
        self.d = ImageDraw.Draw(self.img)
        self.m = ImageDraw.Draw(self.mask)

    def poly(self, pts, lum=180, mask=255, outline=True):
        pts = [(x * S, y * S) for x, y in pts]
        self.d.polygon(pts, fill=shade(lum))
        self.m.polygon(pts, fill=mask)
        if outline:
            self.d.line(pts + [pts[0]], fill=(15, 16, 20, 255), width=int(1.4 * S), joint="curve")
            self.m.line(pts + [pts[0]], fill=0, width=int(1.4 * S), joint="curve")

    def ellipse(self, box, lum=180, mask=255, color=None, outline=True):
        b = [v * S for v in box]
        self.d.ellipse(b, fill=color or shade(lum), outline=(15, 16, 20, 255) if outline else None, width=int(1.4 * S))
        self.m.ellipse(b, fill=mask if color is None else 0, outline=0 if outline else None, width=int(1.4 * S))

    def rrect(self, box, r, lum=180, mask=255, color=None):
        b = [v * S for v in box]
        self.d.rounded_rectangle(b, r * S, fill=color or shade(lum), outline=(15, 16, 20, 255), width=int(1.4 * S))
        self.m.rounded_rectangle(b, r * S, fill=mask if color is None else 0, outline=0, width=int(1.4 * S))

    def line(self, p, q, lum=110, mask=None, w=1.2, color=None):
        self.d.line([p[0] * S, p[1] * S, q[0] * S, q[1] * S], fill=color or shade(lum), width=int(w * S))
        if mask is not None:
            self.m.line([p[0] * S, p[1] * S, q[0] * S, q[1] * S], fill=mask, width=int(w * S))

    def done(self, size, flip=False):
        a = self.img.resize((size, size), Image.LANCZOS)
        m = self.mask.resize((size, size), Image.LANCZOS)
        if flip:
            a, m = ImageOps.mirror(a), ImageOps.mirror(m)
        return a, m


def body(female):
    c = Canvas(64)
    cy = 32
    sh_w = 12.5 if female else 15     # half width across the shoulders
    # backpack / rear plate
    c.rrect((12, cy - (8 if female else 10), 25, cy + (8 if female else 10)), 3, lum=95, mask=0, color=shade(70))
    # torso plate
    ty = 11.5 if female else 13.5
    c.rrect((20, cy - ty, 42, cy + ty), 5, lum=170)
    for k in (-1, 1):                 # side panels
        c.line((23, cy + k * (ty - 4)), (39, cy + k * (ty - 4)), lum=105, mask=0, w=1.0)
    # pauldrons: three stacked plates each side
    for k in (-1, 1):
        px, py = 30, cy + k * (sh_w - 2)
        c.rrect((px - 10.5, py - 6.5, px + 10.5, py + 6.5), 4.5, lum=190)
        c.rrect((px - 8, py - 4.6, px + 7, py + 4.6), 3.5, lum=225)
        c.line((px - 3, py - 4.4), (px - 3, py + 4.4), lum=120, mask=0, w=0.9)
        c.line((px + 2, py - 4.4), (px + 2, py + 4.4), lum=120, mask=0, w=0.9)
    # chest rig: ammo pouches and a buckle, so the torso reads as gear and not a plain plate
    for k in (-1, 1):
        c.rrect((27.5, cy + k * 6.2 - 2.6, 33, cy + k * 6.2 + 2.6), 1.2, lum=0, mask=0, color=shade(85))
        c.line((28.5, cy + k * 6.2), (32, cy + k * 6.2), lum=140, mask=0, w=0.6)
    c.rrect((24, cy - 1.6, 27.4, cy + 1.6), 0.8, lum=0, mask=0, color=shade(225))
    # backpack straps over the shoulders
    for k in (-1, 1):
        c.line((22, cy + k * (ty - 1.5)), (37, cy + k * (sh_w - 6)), lum=70, mask=0, w=1.6)
    # rivets on the pauldrons
    for k in (-1, 1):
        for dx in (-5, 1.5, 6.5):
            c.d.ellipse([(30 + dx - 0.7) * S, (cy + k * (sh_w - 2) - 0.7) * S, (30 + dx + 0.7) * S, (cy + k * (sh_w - 2) + 0.7) * S], fill=shade(245))
    # helmet
    hr = 9.6 if female else 10.8
    hx = 34
    if female:
        # ponytail swept behind the helmet, tied with a trim band
        c.poly([(hx - 8, cy - 3), (hx - 17, cy - 2), (hx - 24, cy + 3), (hx - 17, cy + 5), (hx - 9, cy + 3)], lum=0, mask=0)
        c.d.polygon([((hx - 8) * S, (cy - 3) * S), ((hx - 17) * S, (cy - 2) * S), ((hx - 24) * S, (cy + 3) * S), ((hx - 17) * S, (cy + 5) * S), ((hx - 9) * S, (cy + 3) * S)], fill=(92, 58, 38, 255))
        c.ellipse((hx - 14, cy - 3.2, hx - 10.8, cy + 0.2), lum=230, mask=128)
    c.ellipse((hx - hr, cy - hr, hx + hr, cy + hr), lum=200)
    c.ellipse((hx - hr * 0.7, cy - hr * 0.78, hx + hr * 0.2, cy - hr * 0.1), lum=235, outline=False)   # top light
    # camo net bands across the helmet (not tinted): breaks up the plain dome
    for off in (-5.5, -1.5, 2.5):
        c.line((hx + off - 2.2, cy - hr * 0.78 + abs(off) * 0.15), (hx + off + 2.2, cy + hr * 0.78 - abs(off) * 0.15), lum=150, mask=0, w=0.9)
    # crest fin down the middle
    c.rrect((hx - hr * 0.8, cy - 1.5, hx + hr * 0.55, cy + 1.5), 1.4, lum=225, mask=128)
    # visor at the front
    c.poly([(hx + hr * 0.25, cy - hr * 0.62), (hx + hr * 0.98, cy - hr * 0.34), (hx + hr * 0.98, cy + hr * 0.34), (hx + hr * 0.25, cy + hr * 0.62)], lum=0, mask=0, outline=True)
    c.d.polygon([((hx + hr * 0.3) * S, (cy - hr * 0.5) * S), ((hx + hr * 0.9) * S, (cy - hr * 0.28) * S), ((hx + hr * 0.9) * S, (cy + hr * 0.28) * S), ((hx + hr * 0.3) * S, (cy + hr * 0.5) * S)], fill=(40, 120, 150, 255))
    c.line((hx + hr * 0.45, cy - hr * 0.32), (hx + hr * 0.8, cy - hr * 0.18), color=(190, 240, 255, 255), w=1.0)
    return c.done(64)


def portrait(female):
    c = Canvas(128)
    skin = (232, 184, 148, 255)
    skin_dark = (196, 142, 110, 255)
    # shoulders and chest (drawn facing right, mirrored at the end)
    c.poly([(8, 128), (14, 104), (34, 92), (70, 88), (104, 94), (122, 108), (126, 128)], lum=165)
    c.line((70, 90), (70, 128), lum=95, mask=0, w=1.2)
    c.ellipse((6, 92, 52, 132), lum=210)            # near pauldron
    c.ellipse((14, 98, 44, 126), lum=170)
    c.ellipse((22, 104, 36, 118), lum=235, mask=128)
    # neck + collar
    c.rrect((52, 74, 84, 98), 4, lum=0, mask=0, color=skin_dark)
    c.poly([(46, 90), (90, 90), (86, 100), (50, 100)], lum=120, mask=255)
    # hair (female): ponytail behind
    jaw = 24 if female else 28
    if female:
        c.d.polygon([(46 * S, 36 * S), (22 * S, 44 * S), (10 * S, 70 * S), (22 * S, 92 * S), (34 * S, 76 * S), (44 * S, 58 * S)], fill=(92, 58, 38, 255), outline=(15, 16, 20, 255))
        c.ellipse((28, 52, 38, 62), lum=235, mask=128)
    # face
    cx, cyy = 72, 56
    c.ellipse((cx - jaw, cyy - 30, cx + jaw, cyy + 32), lum=0, mask=0, color=skin)
    c.poly([(cx + jaw - 2, cyy + 6), (cx + jaw + 5, cyy + 14), (cx + jaw - 2, cyy + 17)], lum=0, mask=0, outline=False)  # nose
    c.d.polygon([((cx + jaw - 2) * S, (cyy + 6) * S), ((cx + jaw + 5) * S, (cyy + 14) * S), ((cx + jaw - 2) * S, (cyy + 17) * S)], fill=skin_dark)
    c.line((cx + 4, cyy + 24), (cx + jaw - 8, cyy + 24), color=(150, 82, 74, 255), w=1.6)      # mouth
    if female:
        c.line((cx + 5, cyy + 22.5), (cx + jaw - 9, cyy + 22.5), color=(190, 100, 100, 255), w=0.9)
    # helmet dome + brim
    c.poly([(cx - jaw - 6, cyy + 2), (cx - jaw - 8, cyy - 24), (cx - 8, cyy - 40), (cx + 24, cyy - 36), (cx + jaw + 4, cyy - 18), (cx + jaw + 4, cyy - 6), (cx - jaw - 2, cyy - 6)], lum=205)
    c.poly([(cx - jaw + 2, cyy - 36), (cx - 4, cyy - 42), (cx + 14, cyy - 36), (cx - 2, cyy - 32)], lum=240, mask=128, outline=False)
    c.rrect((cx - 16, cyy - 41, cx + 16, cyy - 34), 3, lum=232, mask=128)           # crest fin
    # visor glass
    c.rrect((cx - 6, cyy - 20, cx + jaw + 3, cyy - 3), 6, lum=0, mask=0, color=(30, 96, 124, 255))
    c.rrect((cx - 3, cyy - 18, cx + jaw, cyy - 7), 4, lum=0, mask=0, color=(52, 140, 172, 255))
    c.line((cx + 2, cyy - 16), (cx + 16, cyy - 12), color=(200, 245, 255, 255), w=2.0)
    # cheek guard / ear piece
    c.ellipse((cx - jaw - 8, cyy - 6, cx - jaw + 14, cyy + 22), lum=185)
    c.ellipse((cx - jaw - 3, cyy - 1, cx - jaw + 8, cyy + 10), lum=235, mask=128)
    return c.done(128, flip=True)


def save(name, pair):
    img, mask = pair
    img.save(f"sprites/{name}.png")
    mask.save(f"sprites/{name}_mask.png")


for g, fem in (("male", False), ("female", True)):
    save(f"marine_{g}", body(fem))
    save(f"marine_{g}_portrait", portrait(fem))
print("ok")
