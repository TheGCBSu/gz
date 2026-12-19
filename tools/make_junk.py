"""Draws sprites/block_junk.png (the Junk Fence: mismatched planks between two posts). Run: python3 tools/make_junk.py"""
import random
from PIL import Image, ImageDraw, ImageFilter
K, S = 4, 64
B = S * K
im = Image.new("RGBA", (B, B), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
OUT = (26, 22, 18, 255)
random.seed(5)
def plank(x0, y0, x1, y1, col, ang=0):
    pts = [(x0, y0 + ang), (x1, y0 - ang), (x1, y1 - ang), (x0, y1 + ang)]
    d.polygon([(x * K, y * K) for x, y in pts], fill=col, outline=OUT)
    d.line([(pts[0][0] * K, pts[0][1] * K), (pts[1][0] * K, pts[1][1] * K)], fill=tuple(min(255, c + 35) for c in col[:3]) + (255,), width=int(1.6 * K))
    d.line([(pts[0][0] * K, pts[0][1] * K + int(2 * K)), (pts[1][0] * K, pts[1][1] * K + int(2 * K))], fill=tuple(max(0, c - 30) for c in col[:3]) + (255,), width=int(1 * K))
cols = [(132, 104, 70, 255), (104, 86, 66, 255), (150, 120, 82, 255), (92, 78, 64, 255)]
for i, y in enumerate((8, 22, 36, 50)):
    plank(5 + random.uniform(0, 3), y, 59 - random.uniform(0, 4), y + 9.5, cols[i % 4], random.uniform(-1.2, 1.2))
for x in (13, 50):
    d.rectangle([(x - 2.5) * K, 4 * K, (x + 2.5) * K, 60 * K], fill=(70, 58, 46, 255), outline=OUT, width=int(1.2 * K))
for x in (13, 50):
    for y in (13, 27, 41, 55):
        d.ellipse([(x - 1) * K, (y - 1) * K, (x + 1) * K, (y + 1) * K], fill=(190, 190, 196, 255))
d.line([(5 * K, 30 * K), (31 * K, 36 * K), (59 * K, 28 * K)], fill=(150, 150, 158, 255), width=int(1.0 * K))
im.filter(ImageFilter.GaussianBlur(0.6)).resize((S, S), Image.LANCZOS).save("sprites/block_junk.png")
