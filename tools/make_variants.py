"""Draws one top-down 64x64 sprite per special zombie kind (sprites/zombie_<kind>.png), facing right.
Variants are drawn in their final colours (the game does not tint them). Loosely inspired by the
Left 4 Dead specials: tank = hulking brute, sprinter = hoodie runner, exploder = bloated boomer,
toxic = thin and sick, armored = riot police with a shield, demolisher = muscular siege zombie.
Run: python3 tools/make_variants.py"""
from PIL import Image, ImageDraw, ImageFilter
import math, random
S = 8

class Canvas:
    def __init__(self):
        self.img = Image.new("RGBA", (64 * S, 64 * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)
    def P(self, x, y): return (x * S, y * S)
    def ell(self, cx, cy, rx, ry, fill, outline=None, w=0.0):
        self.d.ellipse([self.P(cx - rx, cy - ry), self.P(cx + rx, cy + ry)], fill=fill, outline=outline, width=int(w * S))
    def poly(self, pts, fill, outline=None):
        self.d.polygon([self.P(*p) for p in pts], fill=fill, outline=outline)
    def line(self, pts, fill, w):
        self.d.line([self.P(*p) for p in pts], fill=fill, width=int(w * S), joint="curve")
    def rect(self, x0, y0, x1, y1, fill, outline=None, w=0.0):
        self.d.rectangle([self.P(x0, y0), self.P(x1, y1)], fill=fill, outline=outline, width=int(w * S))
    def pie(self, cx, cy, r, a0, a1, fill):
        self.d.pieslice([self.P(cx - r, cy - r), self.P(cx + r, cy + r)], a0, a1, fill=fill)
    def save(self, name, grow=1.0):
        im = self.img
        if grow != 1.0:                       # draw bigger around the centre (the picture is shown at a fixed size)
            n = int(im.width * grow)
            big = im.resize((n, n), Image.LANCZOS)
            off = (n - im.width) // 2
            im = big.crop((off, off, off + im.width, off + im.height))
        out = im.filter(ImageFilter.GaussianBlur(S * 0.28)).resize((64, 64), Image.LANCZOS)
        out.save(f"sprites/zombie_{name}.png")

OUT = (22, 24, 20, 255)
EYE = (255, 235, 120, 255)

def arm(c, sh, el, ha, sleeve, skin, wsl=6.0, wsk=5.0, claws=True, hand=3.4):
    c.line([sh, el, ha], OUT, max(wsl, wsk) + 2.2)
    c.line([sh, el], sleeve, wsl)
    c.line([el, ha], skin, wsk)
    c.ell(ha[0] + 1.2, ha[1], hand, hand * 0.9, skin, OUT, 0.9)
    if claws:
        for k in (-1.4, 0, 1.4):
            c.line([(ha[0] + hand, ha[1] + k * 0.8), (ha[0] + hand + 3.4, ha[1] + k * 1.5)], OUT, 1.4)

def head(c, cx, cy, r, skin, shade, eyes=EYE, mouth=True):
    c.ell(cx, cy, r + 1.0, r + 1.0, OUT)
    c.ell(cx, cy, r, r, skin)
    c.pie(cx, cy, r, 105, 255, shade)
    c.ell(cx + r * 0.52, cy - r * 0.38, 1.25, 1.35, eyes)
    c.ell(cx + r * 0.52, cy + r * 0.38, 1.25, 1.35, eyes)
    if mouth:
        c.pie(cx + r * 0.55, cy, r * 0.45, -70, 70, (52, 24, 24, 255))

def tank():
    c = Canvas(); SK = (128, 158, 118, 255); SKD = (92, 118, 86, 255); PANT = (70, 64, 60, 255)
    for sgn in (-1, 1):                                     # arms like tree trunks, giant fists
        arm(c, (24, 32 + sgn * 16), (36, 32 + sgn * 19), (49, 32 + sgn * 11), SK, SK, 11.5, 10.5, claws=False, hand=6.0)
        c.ell(34, 32 + sgn * 18, 4.5, 4.0, SKD)             # bulging forearm
    c.ell(20, 32, 14, 20.5, OUT); c.ell(20, 32, 12.8, 19.2, SK)           # huge back and shoulders
    c.ell(16, 32, 8.5, 14, SKD)
    c.line([(13, 22), (19, 26), (15, 32), (20, 38), (14, 43)], (70, 92, 66, 255), 1.4)   # spine ridge
    c.ell(21, 24, 3.2, 2.2, (150, 60, 52, 255)); c.ell(23, 40, 2.6, 1.8, (150, 60, 52, 255))
    head(c, 33, 32, 6.0, (140, 168, 128, 255), SKD, mouth=True)          # small head sunk between the shoulders
    c.save("tank")

def sprinter():
    c = Canvas(); HOOD = (64, 78, 122, 255); HOODL = (92, 108, 160, 255); HOODD = (40, 50, 86, 255); SK = (196, 190, 140, 255)
    for sgn in (-1, 1):                                     # arms flung forward, long hooked claws
        arm(c, (26, 32 + sgn * 8), (38, 32 + sgn * 7), (52, 32 + sgn * 3), HOOD, SK, 4.6, 3.6, hand=2.6)
    c.ell(26, 32, 9.5, 11.5, OUT); c.ell(26, 32, 8.6, 10.6, HOOD)
    c.ell(23, 32, 5.5, 8.5, HOODD); c.ell(28, 29, 3.8, 5, HOODL)
    c.line([(18, 28), (22, 32), (18, 36)], HOODD, 1.4)                   # hoodie fold
    c.ell(34, 32, 7.6, 7.6, OUT); c.ell(34, 32, 6.7, 6.7, HOOD)           # hood over the head
    c.pie(34, 32, 6.7, 105, 255, HOODD)
    c.ell(38.2, 32, 3.8, 4.6, (30, 28, 30, 255))                          # dark face opening
    c.ell(39.2, 30.4, 1.1, 1.2, (255, 90, 70, 255)); c.ell(39.2, 33.6, 1.1, 1.2, (255, 90, 70, 255))
    c.save("sprinter", grow=1.06)

def leader():
    c = Canvas(); CL = (96, 52, 132, 255); CLD = (60, 30, 88, 255); CLL = (140, 90, 176, 255); SK = (228, 218, 226, 255)
    c.poly([(8, 32), (16, 14), (30, 10), (36, 32), (30, 54), (16, 50)], OUT)   # a wide torn cloak that trails behind
    c.poly([(9.5, 32), (17, 16), (29, 12), (34, 32), (29, 52), (17, 48)], CL)
    c.poly([(9.5, 32), (13, 22), (20, 32), (13, 42)], CLD)
    for y in (18, 24, 40, 46):                                           # ragged hem
        c.line([(10 + abs(y - 32) * 0.2, y), (15, y + 2)], CLD, 1.3)
    for sgn in (-1, 1):                                                  # one arm raised, ordering the horde forward
        arm(c, (27, 32 + sgn * 13), (37, 32 + sgn * 14), (49, 32 + sgn * 9), CL, SK, 5.4, 4.2)
    c.ell(30, 32, 6, 9, CLL)
    c.ell(35, 32, 8.8, 8.8, OUT); c.ell(35, 32, 7.8, 7.8, CLD)           # deep hood
    c.ell(37.2, 32, 5.2, 5.8, SK)                                        # pale face
    c.ell(39.6, 30.2, 1.2, 1.3, (255, 215, 80, 255)); c.ell(39.6, 33.8, 1.2, 1.3, (255, 215, 80, 255))
    pts = [(31, 24 - i * 0.8) for i in range(0)]
    for a in (-0.9, -0.3, 0.3, 0.9):                                     # spiked crown over the hood
        c.poly([(33 + math.cos(a + 2.3) * 7.5, 32 + math.sin(a + 2.3) * 7.5),
                (33 + math.cos(a + 2.3) * 11, 32 + math.sin(a + 2.3) * 11),
                (33 + math.cos(a + 2.5) * 7.5, 32 + math.sin(a + 2.5) * 7.5)], (230, 190, 70, 255), OUT)
    c.save("leader")

def demolisher():
    c = Canvas(); SK = (214, 150, 96, 255); SKD = (160, 100, 62, 255); SKL = (236, 180, 126, 255); VEST = (230, 130, 30, 255)
    for sgn in (-1, 1):                                    # big muscular arms with a bicep bulge and a wrecking fist
        arm(c, (24, 32 + sgn * 16), (35, 32 + sgn * 18), (47, 32 + sgn * 10), SK, SK, 9.4, 8.6, claws=False, hand=5.2)
        c.ell(29, 32 + sgn * 17.5, 5.2, 4.4, SKL, OUT, 0.8)           # bicep
        c.ell(47.5, 32 + sgn * 10, 5.0, 4.6, SK, OUT, 0.9)
        c.rect(44.5, 32 + sgn * 10 - 4.5, 47.5, 32 + sgn * 10 + 4.5, (170, 170, 176, 255), OUT, 0.5)  # knuckle bar
    c.ell(21, 32, 12.5, 18, OUT); c.ell(21, 32, 11.4, 16.9, SK)         # barrel torso
    c.ell(17, 32, 7.5, 12.5, SKD); c.ell(24, 26.5, 5, 6.5, SKL)         # lats and shoulder light
    c.line([(15, 24), (22, 28), (17, 32), (23, 36), (16, 40)], SKD, 1.4)   # muscle seams
    c.poly([(12, 26), (20, 19), (24, 21), (16, 28)], VEST, OUT)           # torn orange hi-vis straps
    c.poly([(12, 38), (20, 45), (24, 43), (16, 36)], VEST, OUT)
    head(c, 33.5, 32, 6.6, (226, 170, 116, 255), SKD)
    c.save("demolisher")

def exploder():
    c = Canvas(); SK = (176, 150, 128, 255); BLOAT = (200, 166, 150, 255); BILE = (150, 170, 60, 255); RED = (200, 70, 60, 255)
    for sgn in (-1, 1):                                                  # short stubby arms around the belly
        arm(c, (31, 32 + sgn * 15), (38, 32 + sgn * 14), (45, 32 + sgn * 9), SK, SK, 5.0, 4.6, hand=3.0)
    c.ell(25, 32, 19.5, 20.5, OUT); c.ell(25, 32, 18.3, 19.3, BLOAT)    # huge round belly
    c.ell(21, 33, 13, 14.5, (172, 138, 120, 255))
    c.ell(28, 25, 7.5, 8, (222, 192, 176, 255))
    for x, y, r in ((16, 24, 2.6), (22, 41, 3.0), (30, 36, 2.2), (14, 36, 2.0), (28, 22, 1.8), (19, 30, 1.7)):
        c.ell(x, y, r + 0.6, r + 0.6, OUT); c.ell(x, y, r, r, BILE)       # glowing pustules
    c.line([(12, 30), (18, 34), (14, 40)], RED, 1.2)                      # strained veins
    c.line([(20, 20), (25, 24), (22, 28)], RED, 1.2)
    head(c, 41, 32, 5.6, (190, 160, 140, 255), (150, 124, 108, 255), eyes=(255, 120, 60, 255))
    c.ell(43.6, 33.2, 2.5, 2.9, BILE)                                     # bile around the mouth
    c.save("exploder")

def toxic():
    c = Canvas(); SK = (150, 190, 70, 255); SKD = (100, 140, 50, 255); RAG = (92, 84, 70, 255); GLOW = (190, 255, 90, 255)
    for sgn in (-1, 1):                                                   # long thin arms, hanging low
        arm(c, (26, 32 + sgn * 7.5), (38, 32 + sgn * 11), (51, 32 + sgn * 8), SK, SK, 3.0, 2.8, hand=2.2)
        c.line([(37, 32 + sgn * 11), (39, 32 + sgn * 13.5)], GLOW, 1.3)   # dripping
    c.ell(26, 32, 7.4, 11, OUT); c.ell(26, 32, 6.5, 10, SK)               # narrow, bony torso
    c.ell(23, 32, 4.2, 7.8, SKD)
    for i in range(5):                                                    # ribs and spine
        y = 25.5 + i * 3.2
        c.line([(23.5, y), (28.5, y + 0.6)], (70, 100, 36, 255), 1.0)
    c.line([(18, 26), (18, 38)], (70, 100, 36, 255), 1.4)
    c.ell(20.5, 25, 3.0, 3.0, OUT); c.ell(20.5, 25, 2.2, 2.2, GLOW)       # glowing acid sacs on the back
    c.ell(20.5, 39, 3.0, 3.0, OUT); c.ell(20.5, 39, 2.2, 2.2, GLOW)
    c.poly([(18, 28), (24, 30), (23, 34), (18, 36)], RAG)
    head(c, 34, 32, 5.6, (170, 206, 90, 255), SKD, eyes=(255, 255, 160, 255))
    c.ell(37.3, 34.6, 1.1, 2.3, GLOW)                                     # drool
    c.save("toxic")

def armored():
    c = Canvas(); NAVY = (46, 58, 86, 255); NAVYL = (74, 90, 126, 255); NAVYD = (30, 38, 60, 255); SK = (200, 190, 170, 255)
    for sgn in (-1, 1):                                                   # arms braced behind the shield
        arm(c, (24, 32 + sgn * 11), (36, 32 + sgn * 11), (47, 32 + sgn * 5), NAVY, NAVY, 6.2, 6.0, claws=False, hand=3.2)
    c.ell(24, 32, 11.5, 15.5, OUT); c.ell(24, 32, 10.4, 14.4, NAVY)       # uniform and vest
    c.ell(20, 32, 7, 11, NAVYD); c.ell(27, 27, 4.5, 6, NAVYL)
    c.rect(15, 28, 18, 36, (190, 190, 196, 255), OUT, 0.5)                 # reflective strip on the back
    c.ell(33, 32, 8.4, 8.4, OUT); c.ell(33, 32, 7.5, 7.5, (30, 34, 48, 255))   # helmet
    c.pie(33, 32, 7.5, 100, 260, (22, 26, 38, 255))
    c.poly([(36, 26.5), (41.6, 27.8), (41.6, 36.2), (36, 37.5)], (120, 190, 210, 200), OUT)   # visor
    c.line([(37, 28.4), (40.6, 29), ], (230, 250, 255, 255), 0.8)
    c.rect(44, 12, 54, 52, OUT)                                            # riot shield, big and see-through
    c.rect(45, 13.2, 52.6, 50.8, (150, 205, 225, 255))
    c.rect(45, 13.2, 52.6, 50.8, None, (210, 240, 250, 255), 0.8)
    c.poly([(45, 13.2), (49, 13.2), (45, 24)], (230, 248, 255, 255))
    c.poly([(52.6, 50.8), (48.6, 50.8), (52.6, 40)], (230, 248, 255, 255))
    c.rect(45, 30.4, 52.6, 33.6, (46, 58, 86, 255))                        # POLICE stripe
    c.rect(45, 30.4, 52.6, 31.4, (230, 200, 70, 255))
    for yy in (22, 42):                                                    # cracks
        c.line([(46, yy), (50, yy + 3), (48, yy + 6)], (255, 255, 255, 220), 0.7)
    c.save("armored")

def juggernaut():
    c = Canvas(); ST = (92, 100, 118, 255); STL = (150, 160, 180, 255); STD = (56, 62, 76, 255); RED = (240, 70, 60, 255)
    for sgn in (-1, 1):                                                   # armoured gauntlets and pauldrons
        arm(c, (22, 32 + sgn * 17), (35, 32 + sgn * 20), (48, 32 + sgn * 11), ST, ST, 11.0, 10.0, claws=False, hand=6.0)
        c.ell(48.5, 32 + sgn * 11, 5.6, 5.2, STL, OUT, 1.0)
        c.rect(44, 32 + sgn * 11 - 1.2, 54, 32 + sgn * 11 + 1.2, (190, 70, 60, 255), OUT, 0.4)
        c.ell(23, 32 + sgn * 18, 8.4, 6.4, STL, OUT, 1.0)                    # pauldron
        c.ell(24, 32 + sgn * 18, 5.4, 3.8, ST)
    c.ell(20, 32, 13.2, 19.8, OUT); c.ell(20, 32, 12, 18.6, ST)           # plate armour back
    c.ell(16, 32, 8, 14, STD)
    c.rect(11, 22, 24, 26, STL, OUT, 0.6); c.rect(11, 38, 24, 42, STL, OUT, 0.6)   # plates
    c.line([(12, 32), (26, 32)], STD, 2.0)
    for yy in (22, 42):
        for xx in (13, 22): c.ell(xx, yy + 2, 0.9, 0.9, STD)
    c.ell(32.5, 32, 8.6, 8.6, OUT); c.ell(32.5, 32, 7.7, 7.7, ST)         # closed helmet
    c.pie(32.5, 32, 7.7, 105, 255, STD)
    c.rect(35.5, 29.6, 40, 34.4, (24, 14, 14, 255), OUT, 0.5)              # visor slit
    c.rect(36.4, 31.3, 39.4, 32.7, RED)
    c.line([(28, 32), (36, 32)], STL, 1.4)                                  # crest
    c.save("juggernaut")

if __name__ == "__main__":
    for f in (tank, sprinter, leader, demolisher, exploder, toxic, armored, juggernaut):
        f()
    print("wrote 8 variant sprites")
