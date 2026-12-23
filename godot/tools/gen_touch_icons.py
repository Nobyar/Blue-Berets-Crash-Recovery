"""Pictures for the touch buttons: white line drawings on a clear ground, and the round glass button itself (at rest and
pressed). Writes textures/touch_icons.png, a 4 x 4 sheet of 128 px cells in the order of CELLS.
Run: python3 godot/tools/gen_touch_icons.py (needs pillow and numpy)"""
import math, os
import numpy as np
from PIL import Image, ImageDraw
C, S = 128, 6
CELLS = ['disc', 'disc_on', 'fire', 'ads', 'jump', 'reload', 'interact', 'ping', 'more', 'map', 'crouch', 'light', 'nv', 'pulse', 'menu', 'stick']
F = (255, 255, 255, 255)


def disc(on):
    y, x = np.mgrid[0:C, 0:C] - (C - 1) / 2
    r = np.hypot(x, y) / (C / 2 - 2)
    aa = np.clip((1 - r) * (C / 2 - 2) + 0.5, 0, 1)
    rim = np.exp(-((r - 0.965) / 0.022) ** 2)
    inner = np.clip((r - 0.55) / 0.42, 0, 1) ** 2.4                # brighter towards the edge, as glass
    top = np.clip(-y / (C / 2), 0, 1) * np.clip((r - 0.7) / 0.25, 0, 1) * 0.25
    if on:
        a = 0.62 + 0.2 * inner + rim * 0.2; g = np.full_like(r, 0.96)
    else:
        a = 0.40 + 0.10 * inner + rim * 0.42 + top * 0.5; g = 0.06 + 0.10 * inner + rim * 0.85 + top
    im = np.zeros((C, C, 4)); im[..., :3] = np.clip(g, 0, 1)[..., None] * np.array([1.0, 1.0, 0.98]); im[..., 3] = np.clip(a, 0, 1) * aa
    return Image.fromarray((im * 255).astype('uint8'), 'RGBA')


class Pen:
    """Draws in a 100 x 100 box, y down."""
    def __init__(self):
        self.im = Image.new('RGBA', (C * S, C * S)); self.d = ImageDraw.Draw(self.im); self.k = C * S / 100

    def line(self, pts, w=7, closed=False):
        p = [(x * self.k, y * self.k) for x, y in pts]
        if closed: p = p + [p[0], p[1]]
        self.d.line(p, F, round(w * self.k), joint='curve')
        r = w * self.k / 2
        for q in p: self.d.ellipse((q[0] - r, q[1] - r, q[0] + r, q[1] + r), F)

    def arc(self, c, r, a0, a1, w=7):
        n = max(8, int(abs(a1 - a0) / 4))
        self.line([(c[0] + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), c[1] + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)], w)

    def ring(self, c, r, w=7): self.arc(c, r, 0, 360, w)
    def dot(self, c, r, f=F): k = self.k; self.d.ellipse(((c[0] - r) * k, (c[1] - r) * k, (c[0] + r) * k, (c[1] + r) * k), f)
    def poly(self, pts, f=F): self.d.polygon([(x * self.k, y * self.k) for x, y in pts], f)
    def rect(self, x0, y0, x1, y1, r=0, f=F): k = self.k; self.d.rounded_rectangle((x0 * k, y0 * k, x1 * k, y1 * k), r * k, f)


def fire(p):      # three rounds
    for i, x in enumerate((26, 50, 74)):
        y = 8 if i == 1 else 0
        p.rect(x - 8, 50 - y, x + 8, 78 - y, 2); p.poly([(x - 8, 46 - y), (x + 8, 46 - y), (x + 5, 30 - y), (x, 21 - y), (x - 5, 30 - y)]); p.rect(x - 9, 81 - y, x + 9, 86 - y, 1)
def ads(p):
    p.ring((50, 50), 30, 6); p.dot((50, 50), 4.5)
    for a, b in (((50, 10), (50, 34)), ((50, 66), (50, 90)), ((10, 50), (34, 50)), ((66, 50), (90, 50))): p.line([a, b], 6)
def jump(p):
    p.line([(24, 50), (50, 24), (76, 50)], 10); p.line([(24, 76), (50, 50), (76, 76)], 10)
def reload(p):
    p.arc((50, 50), 32, -60, 215, 8); p.poly([(50 + 32 * math.cos(math.radians(-60)) - 20, 13), (50 + 32 * math.cos(math.radians(-60)) + 6, 8), (50 + 32 * math.cos(math.radians(-60)) - 1, 36)])
    p.poly([(42, 36), (58, 36), (56, 64), (40, 64)])
def interact(p):  # a hand reaching
    for x, y in ((37, 24), (49, 18), (61, 23), (72, 34)): p.line([(x, y), (x, 58)], 9.5)
    p.line([(22, 50), (36, 68)], 9.5); p.poly([(33, 50), (76.5, 50), (76, 68), (66, 88), (44, 88), (30, 68)])
def ping(p):      # an eye with a wave over it
    p.line([(12, 58), (30, 42), (50, 37), (70, 42), (88, 58), (70, 74), (50, 79), (30, 74)], 6.5, True); p.dot((50, 58), 10.5)
    p.arc((50, 44), 30, 222, 318, 5); 
def more(p):
    for x in (30, 50, 70):
        for y in (30, 50, 70): p.dot((x, y), 6.5)
def map_(p):
    p.line([(14, 28), (38, 18), (62, 28), (86, 18), (86, 72), (62, 82), (38, 72), (14, 82)], 6, True); p.line([(38, 18), (38, 72)], 5); p.line([(62, 28), (62, 82)], 5)
def crouch(p):
    p.dot((58, 20), 10); p.line([(52, 38), (40, 60), (64, 62), (60, 86)], 11); p.line([(40, 60), (30, 86), (20, 86)], 9); p.line([(52, 40), (74, 50)], 8)
def light(p):
    p.poly([(12, 42), (46, 42), (58, 30), (58, 70), (46, 58), (12, 58)]); p.rect(61, 28, 68, 72, 2)
    for y0, y1 in ((36, 26), (50, 50), (64, 74)): p.line([(76, y0), (91, y1)], 5)
def nv(p):
    p.ring((30, 56), 17, 7); p.ring((70, 56), 17, 7); p.dot((30, 56), 7); p.dot((70, 56), 7); p.line([(46, 50), (54, 50)], 7); p.line([(28, 34), (50, 22), (72, 34)], 6)
def pulse(p):
    p.dot((50, 50), 8)
    for r, w in ((21, 6), (35, 5)): p.arc((50, 50), r, -52, 52, w); p.arc((50, 50), r, 128, 232, w)
def menu(p):
    for y in (30, 50, 70): p.line([(22, y), (78, y)], 8)


def stick():      # the thumb rest: a soft white disc
    y, x = np.mgrid[0:C, 0:C] - (C - 1) / 2; r = np.hypot(x, y) / (C / 2 - 2)
    a = np.clip((1 - r) * (C / 2 - 2) + 0.5, 0, 1) * (0.45 + 0.35 * np.clip(-y / C + 0.3, 0, 1) + 0.25 * np.exp(-((r - 0.95) / 0.03) ** 2))
    im = np.ones((C, C, 4)); im[..., 3] = np.clip(a, 0, 1); return Image.fromarray((im * 255).astype('uint8'), 'RGBA')


sheet = Image.new('RGBA', (C * 4, C * 4))
for i, n in enumerate(CELLS):
    if n.startswith('disc'): im = disc(n == 'disc_on')
    elif n == 'stick': im = stick()
    else:
        p = Pen(); globals()['map_' if n == 'map' else n](p); a = np.asarray(p.im.resize((C, C), Image.LANCZOS)).copy(); a[..., :3] = 255; im = Image.fromarray(a, 'RGBA')
    sheet.paste(im, ((i % 4) * C, i // 4 * C))
sheet.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'textures', 'touch_icons.png'))
