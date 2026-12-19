"""Draws the four gun pictures as seen from ABOVE (the marine holds them in front of him), facing right:
sprites/pistol.png 22x12, rapid.png 44x14, scatter.png 42x16, sniper.png 64x12. The bullets leave from
the right-hand tip of the picture, so keep the barrel end at the right edge. Run: python3 tools/make_guns.py"""
from PIL import Image, ImageDraw, ImageFilter
S = 8
STEEL = (118, 124, 136, 255); STEEL_L = (166, 172, 184, 255); STEEL_D = (66, 70, 82, 255); BLACK = (36, 38, 46, 255)
WOOD = (134, 90, 54, 255); WOOD_L = (170, 120, 76, 255); WOOD_D = (92, 60, 36, 255); LENS = (80, 170, 220, 255)

def make(name, w, h, draw):
    img = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    def R(x0, y0, x1, y1, fill, out=None):
        d.rectangle([x0 * S, y0 * S, x1 * S - 1, y1 * S - 1], fill=fill, outline=out, width=max(1, S // 6) if out else 0)
    draw(R, d)
    img = img.filter(ImageFilter.GaussianBlur(S * 0.22)).resize((w, h), Image.LANCZOS)
    img.save(f"sprites/{name}.png")

def pistol(R, d):
    R(0, 3, 7, 9, BLACK); R(1, 4, 6, 8, WOOD)                    # grip seen from above, wooden panel
    R(6, 3.5, 21, 8.5, STEEL, BLACK); R(7, 4, 20, 5.2, STEEL_L)  # slide
    R(8, 5.8, 19, 6.2, STEEL_D)                                   # centre rib
    R(20, 4.8, 22, 7.2, STEEL_D)                                  # muzzle
    R(7, 3.2, 8.2, 3.9, BLACK); R(19, 3.2, 20, 3.9, BLACK)        # sights

def rapid(R, d):
    R(0, 4, 9, 10, WOOD_D); R(1, 4.6, 9, 9.4, WOOD)               # stock
    R(9, 3.4, 26, 10.6, STEEL, BLACK); R(10, 4, 25, 5.6, STEEL_L) # receiver with a top rail
    R(15, 10.4, 19, 12.6, STEEL_D)                                # charging handle
    R(26, 4.6, 37, 9.4, STEEL_D, BLACK); R(27, 5.2, 36, 6.2, STEEL)  # handguard
    R(37, 6, 41, 8, BLACK); R(40.4, 4.8, 44, 9.2, STEEL_D)        # barrel and muzzle brake
    R(12, 2.2, 14, 3.6, BLACK)                                     # rear sight

def scatter(R, d):
    R(0, 4, 12, 12, WOOD_D); R(1, 4.8, 12, 11.2, WOOD); R(1, 5, 11, 6.2, WOOD_L)   # stock
    R(12, 4.6, 23, 11.4, STEEL, BLACK); R(13, 5.2, 22, 6.4, STEEL_L)               # receiver
    R(23, 3.4, 33, 12.6, WOOD_D); R(24, 4, 33, 12, WOOD)                           # pump fore-end
    R(23, 6.4, 42, 9.6, STEEL_D, BLACK); R(24, 6.8, 41, 7.6, STEEL)                # barrel
    R(23, 9.6, 41, 11.2, STEEL_D)                                                   # magazine tube
    R(40, 5.6, 42, 10.4, BLACK)                                                     # muzzle

def sniper(R, d):
    R(0, 2.4, 16, 9.6, WOOD_D); R(1, 3.2, 16, 8.8, WOOD); R(1, 3.4, 14, 4.6, WOOD_L)   # stock with cheek piece
    R(16, 3.6, 29, 8.4, STEEL, BLACK); R(17, 4.1, 28, 5.2, STEEL_L)                    # receiver
    R(25, 8.4, 28, 11.6, STEEL_D)                                                       # bolt handle
    R(21, 1.4, 41, 7.2, BLACK); R(22, 2.2, 40, 6.4, STEEL_D); R(22, 2.6, 40, 3.6, STEEL)  # scope tube seen from above
    R(20.4, 1.0, 22.6, 7.6, BLACK); R(38.8, 0.6, 41.6, 8.0, BLACK)                      # scope bells
    R(41.2, 2.0, 42, 6.8, LENS); R(20.2, 2.4, 21, 6.2, LENS)
    R(29, 5, 58, 7, STEEL_D, BLACK); R(30, 5.3, 57, 5.9, STEEL)                         # long barrel
    R(58, 3.6, 64, 8.4, BLACK); R(59, 4.2, 64, 7.8, STEEL_D)                            # muzzle brake

make("pistol", 22, 12, pistol); make("rapid", 44, 14, rapid); make("scatter", 42, 16, scatter); make("sniper", 64, 12, sniper)
print("wrote 4 gun pictures")
