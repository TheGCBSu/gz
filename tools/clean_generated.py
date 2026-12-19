"""Clean a generated bust: white bg -> transparent, crop, 128px, face left, build recolour mask.
usage: clean_generated.py in.png out_base   (writes out_base.png and out_base_mask.png)"""
import sys
from PIL import Image
import numpy as np
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGBA")
a = np.array(im).astype(int)
near_white = a[..., :3].min(axis=2) > 232
lab, n = ndimage.label(near_white)
edge = set(lab[0]) | set(lab[-1]) | set(lab[:, 0]) | set(lab[:, -1])
edge.discard(0)
bg = np.isin(lab, list(edge))
a[..., 3] = np.where(bg, 0, 255)
a[:4, :, 3] = 0; a[-4:, :, 3] = 0; a[:, :4, 3] = 0; a[:, -4:, 3] = 0
im = Image.fromarray(a.astype("uint8"), "RGBA")
im = im.crop(im.getbbox())
s = 124 / max(im.size)
im = im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), Image.NEAREST)
canvas = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
canvas.paste(im, ((128 - im.width) // 2, 128 - im.height - 2), im)
canvas = canvas.transpose(Image.FLIP_LEFT_RIGHT)  # portrait faces left
p = np.array(canvas).astype(float)
r, g, b, al = p[..., 0], p[..., 1], p[..., 2], p[..., 3]
mask = (al > 0) & (g > r + 12) & (g > b + 8)
mask = ndimage.binary_opening(mask, iterations=1)
luma = 0.3 * r + 0.59 * g + 0.11 * b
lum = luma / max(1, luma[mask].mean()) * 0.8
for c in range(3):
    p[..., c] = np.where(mask, np.clip(lum * 255, 0, 255), p[..., c])
Image.fromarray(p.astype("uint8"), "RGBA").save(out + ".png")
Image.fromarray((mask * 255).astype("uint8"), "L").save(out + "_mask.png")
print(out, int(mask.sum()), "mask px")
