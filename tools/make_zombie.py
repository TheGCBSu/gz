"""Draws sprites/zombie.png: a top-down zombie facing right (+x), 64x64.
The skin is near-white on purpose: the game multiplies it by the zombie's colour (stat tint or
variant colour), so one picture serves every kind. Replace the file (or ship one in a mod) to
change the look. Run: python3 tools/make_zombie.py"""
from PIL import Image, ImageDraw, ImageFilter
import random, math
S = 8
W = 64 * S
img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
def P(x, y): return (x * S, y * S)
def ell(cx, cy, rx, ry, fill, outline=None, w=0):
    d.ellipse([P(cx - rx, cy - ry), P(cx + rx, cy + ry)], fill=fill, outline=outline, width=int(w * S))
def poly(pts, fill, outline=None):
    d.polygon([P(*p) for p in pts], fill=fill, outline=outline)
SKIN = (238, 240, 230, 255); SKIN_M = (200, 206, 194, 255); SKIN_D = (150, 158, 146, 255)
CLOTH = (104, 96, 92, 255); CLOTH_L = (138, 128, 120, 255); CLOTH_D = (66, 60, 58, 255)
OUT = (24, 26, 22, 255); BLOOD = (150, 40, 36, 255)
random.seed(11)
# arms: shoulder -> elbow -> hand, one slightly lower than the other, torn sleeves
for sgn, reach in ((-1, 0), (1, 2)):
    sh = (26, 32 + sgn * 13); el = (37, 32 + sgn * 15); ha = (50 + reach, 32 + sgn * 8)
    d.line([P(*sh), P(*el), P(*ha)], fill=OUT, width=int(8.4 * S), joint="curve")
    d.line([P(*sh), P(*el)], fill=CLOTH, width=int(6.2 * S))
    d.line([P(*el), P(*ha)], fill=SKIN_M, width=int(5.2 * S))           # bare forearm
    d.line([P(el[0] - 1, el[1]), P(el[0] + 1.2, el[1])], fill=CLOTH_D, width=int(6.4 * S))   # ragged cuff
    ell(ha[0] + 1.5, ha[1], 3.6, 3.2, SKIN, OUT, 0.9)
    for k in (-1.6, -0.5, 0.6, 1.7):                                      # claws
        d.line([P(ha[0] + 3.5, ha[1] + k), P(ha[0] + 7.2, ha[1] + k * 1.7)], fill=OUT, width=int(1.9 * S))
        d.line([P(ha[0] + 3.5, ha[1] + k), P(ha[0] + 6.6, ha[1] + k * 1.7)], fill=SKIN_M, width=int(1.0 * S))
# torso: broad shoulders, hunched, back part dark
poly([(14, 32 - 9), (22, 32 - 16), (31, 32 - 15), (33, 32 + 15), (22, 32 + 16), (14, 32 + 9)], OUT)
ell(23, 32, 11.5, 15.6, OUT)
ell(23, 32, 10.4, 14.5, CLOTH)
ell(19.5, 32, 7.5, 11, CLOTH_D)                                           # shaded back
ell(25.5, 28, 5.5, 7.5, CLOTH_L)                                          # lit shoulder
d.line([P(18, 21), P(22, 23.5), P(20, 26)], fill=CLOTH_D, width=int(1.4 * S))   # tears
d.line([P(17, 38), P(21, 40), P(19, 43)], fill=CLOTH_D, width=int(1.4 * S))
ell(21, 35, 2.2, 1.6, BLOOD); ell(26, 41, 1.5, 1.1, BLOOD)                # old stains
# neck + head (bigger, tilted forward)
ell(30.5, 32, 4.6, 5.4, SKIN_D)
ell(36.5, 32.5, 10.2, 10.2, OUT)
ell(36.5, 32.5, 9.2, 9.2, SKIN)
d.pieslice([P(27.3, 23.3), P(45.7, 41.7)], 105, 255, fill=SKIN_M)          # shading toward the back
# patchy hair on the crown
for i in range(11):
    a = math.radians(115 + i * 12.5)
    ell(36.5 + math.cos(a) * 6.3, 32.5 + math.sin(a) * 6.5, 2.1, 1.7, (74, 66, 56, 255))
ell(33.3, 29.5, 2.4, 1.8, (84, 74, 62, 255)); ell(33, 36.5, 2.1, 1.6, (84, 74, 62, 255))
# face (+x is forward): sunken eye sockets, nose bridge, open jaw
ell(41.7, 28.9, 2.2, 2.4, SKIN_D); ell(41.7, 36.1, 2.2, 2.4, SKIN_D)      # sockets
ell(42.2, 28.9, 1.3, 1.4, (255, 255, 255, 255)); ell(42.2, 36.1, 1.3, 1.4, (255, 255, 255, 255))
ell(42.6, 32.5, 2.0, 1.5, SKIN_M)                                          # nose
d.pieslice([P(41.5, 29.5), P(46.5, 35.5)], -70, 70, fill=(52, 28, 28, 255))   # mouth
for ty in (31.0, 32.5, 34.0):
    d.line([P(44.4, ty), P(45.6, ty)], fill=(235, 235, 225, 255), width=int(0.8 * S))   # teeth
ell(40.2, 38.2, 1.6, 1.2, BLOOD)                                           # blood at the jaw
img = img.filter(ImageFilter.GaussianBlur(S * 0.3)).resize((64, 64), Image.LANCZOS)
img.save("sprites/zombie.png")
print("wrote sprites/zombie.png")
