"""HUD weapon pictures: side views of the first-person models (hands left out), shaded in greys on a clear ground, plus
the two grenades. Writes textures/hud_icons.png, 9 cells of 256 x 96 in one column: the seven weapons in slot order, frag, flash.
Run after build_viewmodels.py's needs are installed: python3 godot/tools/gen_hud_icons.py"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import build_viewmodels as bv
bv.add_hand = lambda *a, **k: None
W, H, S = 256, 96, 6
SHADE = {'hole': 0.25, 'rubber': 0.55, 'poly': 0.68, 'lens': 0.4, 'chrome': 1.0, 'steel': 0.92, 'bevel': 1.0, 'dish': 1.0, 'yellow': 0.95, 'brass': 0.9, 'white': 1.0}
sheet = Image.new('RGBA', (W, H * 9))
def fit(im, i):
    bb = im.getbbox(); im = im.crop(bb); k = min((W - 12) / im.width, (H - 12) / im.height)
    im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    sheet.alpha_composite(im, ((W - im.width) // 2, i * H + (H - im.height) // 2))
for i, (k, fn) in enumerate(bv.ALL.items()):
    m = fn(); T = []
    top = k in ('designator', 'rad'); R = np.eye(3)
    if k == 'knife': R = bv.rot(0.85, 0.25, -0.35).T
    if k == 'designator': R = bv.rot(0.35, 0.5, 0)
    if k == 'rad': R = bv.rot(0.9, 0, 0) @ bv.rot(0, 0.5, 0)
    for (node, mat), (v, n, e, f, b) in m.merged().items():
        if mat == 'glass': continue
        v, n = v @ R.T, n @ R.T
        if top: x, y, d, nn = v[:, 0], v[:, 1], v[:, 2], n[:, 2]
        else: x, y, d, nn = -v[:, 2], v[:, 1], v[:, 0], n[:, 0]     # the right side, muzzle to the right
        P = np.stack([x, y], 1); L = SHADE.get(mat, 0.78) * (0.5 + 0.32 * np.clip(nn, 0, 1) + 0.28 * np.clip(n[:, 1], 0, 1)) + 0.10 * e
        for a in f:
            if nn[a].sum() > -0.05: T.append((d[a].mean(), P[a], L[a].mean()))
    A = np.concatenate([t[1] for t in T]); lo, hi = A.min(0), A.max(0); s = min(W * S / (hi[0] - lo[0]), H * S / (hi[1] - lo[1])) * 0.96
    im = Image.new('RGBA', (int((hi[0] - lo[0]) * s) + 4, int((hi[1] - lo[1]) * s) + 4)); dr = ImageDraw.Draw(im)
    for _, q, l in sorted(T, key=lambda t: t[0]):
        g = int(min(1, l) * 255); dr.polygon([(2 + (px - lo[0]) * s, 2 + (hi[1] - py) * s) for px, py in q], fill=(g, g, g, 255))
    fit(im, i)
for i, kind in ((7, 'frag'), (8, 'flash')):
    im = Image.new('RGBA', (600, 600)); d = ImageDraw.Draw(im); c = (225, 225, 225, 255); k = (120, 120, 120, 255)
    if kind == 'frag':
        d.ellipse((150, 200, 450, 540), fill=c)
        for t in range(-2, 3): d.arc((300 - abs(t) * 75 - 1, 200, 300 + abs(t) * 75 + 1, 540), 0, 360, fill=k, width=9)
        for y in (270, 335, 405, 470): d.line((150, y, 450, y), fill=k, width=9)
        mask = Image.new('L', im.size); ImageDraw.Draw(mask).ellipse((150, 200, 450, 540), fill=255); im2 = Image.new('RGBA', im.size); im2.paste(im, (0, 0), mask); im = im2; d = ImageDraw.Draw(im)
        d.rectangle((255, 130, 345, 210), fill=c); d.polygon([(250, 110), (370, 110), (470, 330), (440, 350), (340, 150), (250, 150)], fill=c); d.ellipse((165, 95, 255, 185), outline=c, width=16)
    else:
        d.rounded_rectangle((200, 180, 400, 560), 22, fill=c); d.rectangle((200, 215, 400, 240), fill=k); d.rectangle((200, 500, 400, 525), fill=k)
        for r in range(3):
            for q in range(2): d.ellipse((238 + q * 74, 275 + r * 72, 288 + q * 74, 325 + r * 72), fill=k)
        d.rectangle((255, 110, 345, 185), fill=c); d.polygon([(250, 90), (370, 90), (455, 320), (425, 335), (340, 130), (250, 130)], fill=c); d.ellipse((165, 75, 255, 165), outline=c, width=16)
    fit(im, i)
sheet.save(os.path.join(HERE, '..', 'textures', 'hud_icons.png')); print('ok')
