"""Tileable surface detail for the first-person weapons (shaders/viewmodel.gdshader): vm_metal, vm_polymer, vm_glove and
vm_cloth.png. RG = normal, B = slow blotches (tone and gloss), A = marks (scratches on metal, pores or yarn elsewhere).
Run: python3 godot/tools/gen_vm_textures.py"""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'textures')
N = 512
R = np.random.default_rng(51)
yy, xx = np.mgrid[0:N, 0:N] / N
def blur(a, s): return gaussian_filter(a, s, mode='wrap')
def unit(a): a = a - a.min(); return a / max(a.max(), 1e-9)
def noise(s): return unit(blur(R.random((N, N)), s))
def fbm(s): return unit(sum(noise(s / 2 ** i) * 0.55 ** i for i in range(4)))
def save(name, h, amp, blotch, marks):
    dx, dy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * amp, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * amp
    l = np.sqrt(dx * dx + dy * dy + 1)
    a = np.stack([0.5 - dx / l / 2, 0.5 - dy / l / 2, blotch, marks], -1)
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA').save(os.path.join(OUT, name))

def scratches(n, lo, hi, w=0.55):
    a = np.zeros((N, N))
    for _ in range(n):
        x, y, t, L = R.random() * N, R.random() * N, R.normal(0.25, 0.7), R.uniform(lo, hi); b = R.uniform(0.3, 1.0); c = R.normal(0, 0.002)
        s = np.arange(0, L, 0.5); t2 = t + c * s
        px, py = (x + np.cumsum(np.cos(t2)) * 0.5), (y + np.cumsum(np.sin(t2)) * 0.5)
        a[py.astype(int) % N, px.astype(int) % N] = np.maximum(a[py.astype(int) % N, px.astype(int) % N], b * np.sin(np.pi * s / L) ** 0.5)
    return np.clip(blur(a, w) * 1.8, 0, 1)
# bead-blasted, anodised or nitrided metal: a fine even grain, a few hairline scratches
grain = blur(R.random((N, N)), 0.8); grain = unit(grain); sc = scratches(46, 20, 130, 0.45)
save('vm_metal.png', grain * 0.5 + noise(3) * 0.35 - sc * 0.05, 1.1, fbm(38), sc)
# moulded polymer: low rounded pebbles with a soft sheen
pb = unit(np.sin(blur(R.random((N, N)), 2.0) * 160)); pb = blur(pb, 0.9)
save('vm_polymer.png', pb * 0.8 + noise(1.2) * 0.3, 1.7, fbm(44), scratches(60, 15, 70) * 0.7)
# glove: a tight four-way knit with a little pilling
k = 64; row = np.floor(yy * k); st = np.abs(np.sin((xx * k + 0.5 * (row % 2)) * np.pi)) ** 0.7 * np.abs(np.sin(yy * k * np.pi)) ** 0.5
save('vm_glove.png', blur(st, 0.7) * 1.0 + noise(1.5) * 0.35, 1.6, fbm(30), np.clip(1 - st, 0, 1) * 0.8 + noise(0.8) * 0.2)
# ripstop cloth: fine plain weave with a heavier thread every quarter inch, softened by wear
f = 96; w1 = 0.5 + 0.5 * np.sin(xx * 2 * np.pi * f), 0.5 + 0.5 * np.sin(yy * 2 * np.pi * f); chk = (np.floor(xx * f * 2) + np.floor(yy * f * 2)) % 2
weave = np.where(chk > 0, w1[0], w1[1]); g = 12
rip = np.maximum(np.exp(-((((xx * g) % 1) - 0.5) / 0.055) ** 2), np.exp(-((((yy * g) % 1) - 0.5) / 0.055) ** 2))
save('vm_cloth.png', blur(weave, 0.6) * 0.55 + blur(rip, 0.8) * 0.8 + noise(9) * 0.8, 1.2, fbm(26), np.clip(0.35 * weave + 0.65 * noise(0.7) - 0.3 * rip, 0, 1))
print('ok')
