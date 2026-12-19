"""Draws the obstacle and block sprites (needs Pillow + numpy): python3 tools/make_blocks.py
Writes 64x64 PNGs to sprites/: block_<id>.png for the blocks you build: *_wall solid, plain = barricade (see-through), *_gate,
nat_rock_0..2, nat_stalagmite_0..2, nat_pit_0..2, nat_scrap_0..2 and nat_wall_0..2
(walls are grey so the game can tint them). Replace any of them with your own art."""
import math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 64
K = 4            # supersampling
B = S * K


def canvas():
    return Image.new("RGBA", (B, B), (0, 0, 0, 0))


def finish(img, name):
    img.resize((S, S), Image.LANCZOS).save("sprites/%s.png" % name)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def grain(img, amount, rng, mask=None):
    """Speckle over the opaque part of an image."""
    a = np.asarray(img).astype(float)
    noise = rng.normal(0, amount, (B, B, 1))
    small = rng.normal(0, amount * 0.8, (B // 8, B // 8, 1))
    small = np.kron(small, np.ones((8, 8, 1)))
    a[..., :3] = np.clip(a[..., :3] + noise + small, 0, 255)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def blob(rng, cx, cy, r, n=14, jag=0.18):
    pts = []
    for i in range(n):
        ang = math.tau * i / n
        rr = r * (1 + rng.uniform(-jag, jag))
        pts.append((cx + math.cos(ang) * rr, cy + math.sin(ang) * rr * 0.92))
    return pts


def shadow(img, pts, off=(10, 14), alpha=90, blur=10):
    sh = Image.new("RGBA", (B, B), (0, 0, 0, 0))
    ImageDraw.Draw(sh).polygon([(x + off[0], y + off[1]) for x, y in pts], fill=(0, 0, 0, alpha))
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    img.alpha_composite(sh)


# ----------------------------------------------------------------- rocks
def rock(i):
    rng = random.Random(100 + i)
    nrng = np.random.default_rng(100 + i)
    img = canvas()
    base = [(120, 124, 130), (110, 112, 118), (128, 124, 118)][i]
    pts = blob(rng, B / 2, B / 2 + 6, B * 0.40, 12, 0.14)
    shadow(img, pts)
    d = ImageDraw.Draw(img, "RGBA")
    d.polygon(pts, fill=mix(base, (0, 0, 0), 0.35))
    top = [(B / 2 + (x - B / 2) * 0.88 - 4, B / 2 + (y - B / 2) * 0.88 - 8) for x, y in pts]
    d.polygon(top, fill=base)
    hi = [(B / 2 + (x - B / 2) * 0.5 - 18, B / 2 + (y - B / 2) * 0.5 - 22) for x, y in pts]
    d.polygon(hi, fill=mix(base, (255, 255, 255), 0.22))
    for _ in range(4):                       # facet cracks
        x, y = rng.uniform(B * .3, B * .7), rng.uniform(B * .3, B * .7)
        d.line([(x, y), (x + rng.uniform(-40, 40), y + rng.uniform(-30, 40))], fill=(30, 30, 34, 160), width=3)
    d.line(pts + [pts[0]], fill=(25, 25, 28, 255), width=5)
    finish(grain(img, 9, nrng), "nat_rock_%d" % i)


def stalagmite(i):
    rng = random.Random(200 + i)
    nrng = np.random.default_rng(200 + i)
    img = canvas()
    base = [(142, 134, 120), (128, 126, 126), (150, 138, 118)][i]
    n = 2 + (i % 2)
    spikes = []
    for k in range(n):
        bx = B / 2 + (k - (n - 1) / 2) * 56 + rng.uniform(-10, 10)
        by = B * 0.86 - rng.uniform(0, 14)
        h = B * (0.5 + rng.uniform(0, 0.2)) + (30 if k == n // 2 else 0)
        w = 38 + rng.uniform(0, 12)
        spikes.append((bx, by, h, w))
    allpts = []
    for bx, by, h, w in spikes:
        allpts += [(bx - w, by), (bx + w, by), (bx, by - h)]
    shadow(img, [(B * .15, B * .8), (B * .85, B * .8), (B * .85, B * .95), (B * .15, B * .95)], (6, 4), 80, 12)
    d = ImageDraw.Draw(img, "RGBA")
    for bx, by, h, w in sorted(spikes, key=lambda s: s[2]):
        tip = (bx + rng.uniform(-4, 4), by - h)
        d.polygon([(bx - w, by), (bx + w, by), tip], fill=mix(base, (0, 0, 0), 0.30))
        d.polygon([(bx - w * 0.25, by), (bx + w, by), tip], fill=base)
        d.polygon([(bx + w * 0.35, by), (bx + w, by), tip], fill=mix(base, (0, 0, 0), 0.18))
        d.line([(bx - w * 0.55, by - h * 0.25), (bx - w * 0.15, by - h * 0.7)], fill=mix(base, (255, 255, 255), 0.4) + (200,), width=4)
        for r in range(3):                      # growth rings
            y = by - h * (0.2 + 0.2 * r)
            ww = w * (1 - (0.2 + 0.2 * r))
            d.line([(bx - ww, y), (bx + ww, y + 6)], fill=(40, 36, 32, 90), width=3)
        d.polygon([(bx - w, by), (bx + w, by), tip], outline=(28, 26, 24, 255))
        d.line([(bx - w, by), tip, (bx + w, by)], fill=(28, 26, 24, 255), width=4)
    d.ellipse((B * .2, B * .82, B * .8, B * .95), fill=(60, 56, 52, 120))
    finish(grain(img, 8, nrng), "nat_stalagmite_%d" % i)


def pit(i):
    rng = random.Random(300 + i)
    nrng = np.random.default_rng(300 + i)
    img = canvas()
    rim = blob(rng, B / 2, B / 2, B * 0.47, 16, 0.12)
    d = ImageDraw.Draw(img, "RGBA")
    d.polygon(rim, fill=(88, 82, 78, 255))                       # worn lip
    lip2 = [(B / 2 + (x - B / 2) * 0.9, B / 2 + (y - B / 2) * 0.9) for x, y in rim]
    d.polygon(lip2, fill=(46, 43, 42, 255))
    hole = [(B / 2 + (x - B / 2) * 0.78 + 3, B / 2 + (y - B / 2) * 0.78 + 5) for x, y in rim]
    d.polygon(hole, fill=(8, 8, 10, 255))
    deep = [(B / 2 + (x - B / 2) * 0.5 + 6, B / 2 + (y - B / 2) * 0.5 + 9) for x, y in rim]
    d.polygon(deep, fill=(0, 0, 0, 255))
    d.line(rim + [rim[0]], fill=(130, 124, 116, 255), width=3)
    for _ in range(5):                                            # chips on the lip
        a = rng.uniform(0, math.tau)
        x, y = B / 2 + math.cos(a) * B * .44, B / 2 + math.sin(a) * B * .42
        d.ellipse((x - 5, y - 4, x + 6, y + 5), fill=(112, 106, 100, 255))
    img = img.filter(ImageFilter.GaussianBlur(1.2))
    finish(grain(img, 5, nrng), "nat_pit_%d" % i)


def scrap(i):
    rng = random.Random(400 + i)
    nrng = np.random.default_rng(400 + i)
    img = canvas()
    d = ImageDraw.Draw(img, "RGBA")
    palette = [(140, 96, 62), (110, 112, 116), (150, 80, 56), (92, 98, 90)]
    pieces = []
    for k in range(6):
        cx, cy = rng.uniform(B * .25, B * .75), rng.uniform(B * .3, B * .75)
        w, h = rng.uniform(50, 104), rng.uniform(26, 56)
        a = rng.uniform(0, math.pi)
        pts = [(cx + math.cos(a) * dx - math.sin(a) * dy, cy + math.sin(a) * dx + math.cos(a) * dy)
               for dx, dy in ((-w / 2, -h / 2), (w / 2, -h / 2 + rng.uniform(-8, 8)), (w / 2, h / 2), (-w / 2, h / 2 + rng.uniform(-8, 8)))]
        pieces.append((pts, rng.choice(palette)))
    for pts, c in pieces:
        shadow(img, pts, (6, 9), 80, 6)
    d = ImageDraw.Draw(img, "RGBA")
    for pts, c in pieces:
        d.polygon(pts, fill=c)
        d.polygon(pts, outline=(30, 28, 28, 255))
        d.line(pts + [pts[0]], fill=(30, 28, 28, 255), width=3)
        d.line([pts[0], pts[1]], fill=mix(c, (255, 255, 255), 0.35) + (255,), width=3)
        if rng.random() < 0.5:
            x, y = (pts[0][0] + pts[2][0]) / 2, (pts[0][1] + pts[2][1]) / 2
            d.ellipse((x - 6, y - 6, x + 6, y + 6), fill=(40, 30, 24, 255))     # rivet / hole
        if rng.random() < 0.6:                                                     # rust streak
            x, y = pts[3]
            d.line([(x + 10, y), (x + 20, y - 40)], fill=(120, 60, 30, 120), width=6)
    finish(grain(img, 10, nrng), "nat_scrap_%d" % i)


def wall(i):
    """Grey ruined concrete, so the game can tint it white/grey/black."""
    rng = random.Random(500 + i)
    nrng = np.random.default_rng(500 + i)
    img = canvas()
    d = ImageDraw.Draw(img, "RGBA")
    base = (200, 200, 200)
    shadow(img, [(8, 8), (B - 8, 8), (B - 8, B - 8), (8, B - 8)], (10, 14), 90, 8)
    d = ImageDraw.Draw(img, "RGBA")
    d.rectangle((6, 6, B - 6, B - 6), fill=base)
    d.rectangle((6, 6, B - 6, 34), fill=mix(base, (255, 255, 255), 0.35))     # lit top edge
    # concrete panels
    d.line([(6, B * .5), (B - 6, B * .5)], fill=(90, 90, 90, 200), width=3)
    d.line([(B * (.35 + .3 * (i % 2)), 6), (B * (.35 + .3 * (i % 2)), B * .5)], fill=(90, 90, 90, 200), width=3)
    d.line([(B * (.65 - .3 * (i % 2)), B * .5), (B * (.65 - .3 * (i % 2)), B - 6)], fill=(90, 90, 90, 200), width=3)
    for _ in range(3):                                     # bullet pocks and cracks
        x, y = rng.uniform(40, B - 40), rng.uniform(40, B - 40)
        d.ellipse((x - 8, y - 8, x + 8, y + 8), fill=(70, 70, 70, 190))
        d.line([(x, y), (x + rng.uniform(-50, 50), y + rng.uniform(-50, 50))], fill=(60, 60, 60, 170), width=3)
    # rebar
    for _ in range(2):
        x = rng.uniform(30, B - 30)
        d.line([(x, 6), (x + rng.uniform(-6, 6), -2)], fill=(120, 70, 40, 255), width=5)
    d.rectangle((6, 6, B - 6, B - 6), outline=(25, 25, 28, 255), width=5)
    finish(grain(img, 9, nrng), "nat_wall_%d" % i)


# ------------------------------------------------------- player blocks
def block_body(kind, col, gate=False):
    rng = random.Random(hash(kind) & 0xffff)
    nrng = np.random.default_rng(hash(kind) & 0xffff)
    img = canvas()
    d = ImageDraw.Draw(img, "RGBA")
    c = hexc(col)
    d.rectangle((0, 0, B - 1, B - 1), fill=c)
    if kind == "wood":
        for y in range(0, B, 64):                       # planks
            shade = rng.uniform(-18, 18)
            d.rectangle((0, y, B, y + 62), fill=tuple(int(max(0, min(255, v + shade))) for v in c))
            d.line([(0, y), (B, y)], fill=(40, 24, 10, 255), width=5)
            for _ in range(5):                           # grain
                x = rng.uniform(10, B - 80)
                d.line([(x, y + rng.uniform(10, 50)), (x + rng.uniform(40, 90), y + rng.uniform(10, 50))], fill=(80, 50, 24, 110), width=2)
            for nx in (22, B - 22):
                d.ellipse((nx - 4, y + 28, nx + 4, y + 36), fill=(50, 40, 34, 255))
        d.rectangle((0, 0, B - 1, B - 1), outline=(36, 22, 10, 255), width=8)
    elif kind == "stone":
        d.rectangle((0, 0, B - 1, B - 1), fill=mix(c, (0, 0, 0), .5))      # mortar
        rows = 4
        for r in range(rows):
            y = r * B // rows
            off = (B // 4) if r % 2 else 0
            for x in range(-off, B, B // 2):
                shade = rng.uniform(-14, 14)
                d.rectangle((x + 3, y + 3, x + B // 2 - 3, y + B // rows - 3), fill=tuple(int(max(0, min(255, v + shade))) for v in c))
                d.line([(x + 6, y + 6), (x + B // 2 - 6, y + 6)], fill=mix(c, (255, 255, 255), .3) + (255,), width=3)
        d.rectangle((0, 0, B - 1, B - 1), outline=(36, 38, 42, 255), width=7)
    else:  # metal
        d.rectangle((0, 0, B - 1, B - 1), fill=c)
        d.rectangle((14, 14, B - 15, B - 15), fill=mix(c, (255, 255, 255), .12), outline=mix(c, (0, 0, 0), .5) + (255,), width=4)
        d.line([(14, 14), (B - 15, B - 15)], fill=mix(c, (255, 255, 255), .25) + (90,), width=5)
        for cx, cy in ((26, 26), (B - 27, 26), (26, B - 27), (B - 27, B - 27)):
            d.ellipse((cx - 8, cy - 8, cx + 8, cy + 8), fill=mix(c, (0, 0, 0), .45) + (255,))
            d.ellipse((cx - 4, cy - 5, cx + 2, cy + 1), fill=(255, 255, 255, 120))
        d.rectangle((0, 0, B - 1, B - 1), outline=(24, 32, 44, 255), width=7)
    img = grain(img, 7, nrng)
    if gate:
        # a gate: open frame with bars, you can see through it
        g = canvas()
        gd = ImageDraw.Draw(g, "RGBA")
        gd.rectangle((0, 0, B - 1, B - 1), fill=(*c, 70))
        for x in range(36, B - 20, 56):
            gd.rectangle((x, 8, x + 22, B - 8), fill=(*c, 255), outline=(20, 20, 20, 255), width=3)
        gd.rectangle((0, 0, B - 1, 26), fill=(*c, 255), outline=(20, 20, 20, 255), width=3)
        gd.rectangle((0, B - 27, B - 1, B - 1), fill=(*c, 255), outline=(20, 20, 20, 255), width=3)
        gd.rectangle((0, 0, B - 1, B - 1), outline=(20, 20, 20, 255), width=6)
        img = grain(g, 6, nrng)
    return img


def barricade(kind, col):
    """See-through: a frame with crossed beams, gaps show the ground."""
    nrng = np.random.default_rng(hash("bar" + kind) & 0xffff)
    solid = block_body(kind, col)
    mask = Image.new("L", (B, B), 0)
    d = ImageDraw.Draw(mask)
    t = 34 if kind != "metal" else 26
    d.rectangle((0, 0, B - 1, t), fill=255)
    d.rectangle((0, B - 1 - t, B - 1, B - 1), fill=255)
    d.rectangle((0, 0, t, B - 1), fill=255)
    d.rectangle((B - 1 - t, 0, B - 1, B - 1), fill=255)
    w = t - 4
    d.line([(0, 0), (B, B)], fill=255, width=w)
    d.line([(0, B), (B, 0)], fill=255, width=w)
    img = canvas()
    img.paste(solid, (0, 0), mask)
    dr = ImageDraw.Draw(img, "RGBA")
    c = hexc(col)
    edge = mix(c, (0, 0, 0), .65) + (255,)
    # outline the beams by drawing the mask edge
    outline = mask.filter(ImageFilter.MaxFilter(9))
    edge_img = Image.new("RGBA", (B, B), edge)
    ring = Image.composite(edge_img, Image.new("RGBA", (B, B), (0, 0, 0, 0)), Image.eval(outline, lambda v: v))
    base = canvas()
    base.alpha_composite(ring)
    base.paste(solid, (0, 0), mask)
    # a faint shadow so the gaps do not look empty
    gap = Image.new("RGBA", (B, B), (0, 0, 0, 40))
    out = canvas()
    out.alpha_composite(gap)
    out.alpha_composite(base)
    return out


if __name__ == "__main__":
    for i in range(3):
        rock(i)
        stalagmite(i)
        pit(i)
        scrap(i)
        wall(i)
    for kind, col in (("wood", "#9e6b38"), ("stone", "#8c9199"), ("metal", "#5a80a6")):
        finish(block_body(kind, col), "block_%s_wall" % kind)
        finish(barricade(kind, col), "block_" + kind)
    for kind, col in (("wood", "#c28d55"), ("stone", "#b0b6bf"), ("metal", "#86a8cc")):
        finish(block_body(kind, col, True), "block_%s_gate" % kind)
    print("ok")


def pickaxe():
    img = canvas()
    d = ImageDraw.Draw(img, "RGBA")
    # handle
    d.line([(B * .2, B * .86), (B * .78, B * .26)], fill=(40, 26, 12, 255), width=36)
    d.line([(B * .2, B * .86), (B * .78, B * .26)], fill=(150, 98, 52, 255), width=24)
    d.line([(B * .22, B * .83), (B * .74, B * .3)], fill=(190, 136, 82, 255), width=6)
    # curved head
    pts = []
    for i in range(0, 21):
        a = math.radians(200 + i * 7.5)
        pts.append((B * .55 + math.cos(a) * B * .42, B * .5 + math.sin(a) * B * .42))
    inner = []
    for i in range(20, -1, -1):
        a = math.radians(200 + i * 7.5)
        inner.append((B * .55 + math.cos(a) * B * .30, B * .5 + math.sin(a) * B * .30))
    d.polygon(pts + inner, fill=(190, 196, 204, 255))
    d.line(pts, fill=(30, 32, 36, 255), width=7)
    d.line(inner, fill=(30, 32, 36, 255), width=6)
    d.line(pts[0:8], fill=(255, 255, 255, 190), width=5)
    finish(img, "icon_pickaxe")


pickaxe()
