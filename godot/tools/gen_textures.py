"""Procedural, tileable detail textures for the Godot build (no downloaded art).
Writes godot/textures/*.png. Run: python3 godot/tools/gen_textures.py"""
import numpy as np, os
from PIL import Image
OUT = os.path.join(os.path.dirname(__file__), '..', 'textures')
rng = np.random.default_rng(1947)

def tile_noise(n, freq, oct=5, seed=0):
    r = np.random.default_rng(seed); acc = np.zeros((n, n)); amp = 1.0; tot = 0
    for o in range(oct):
        f = freq * 2 ** o
        g = r.random((f, f))
        # bicubic-ish upsample with wrap
        x = np.arange(n) * f / n; i0 = np.floor(x).astype(int); t = x - i0; t = t * t * (3 - 2 * t)
        i1 = (i0 + 1) % f
        a = g[i0][:, i0] * (1 - t)[None, :] + g[i0][:, i1] * t[None, :]
        b = g[i1][:, i0] * (1 - t)[None, :] + g[i1][:, i1] * t[None, :]
        acc += amp * (a * (1 - t)[:, None] + b * t[:, None]); tot += amp; amp *= 0.5
    return acc / tot

def worley(n, cells, seed=0):
    r = np.random.default_rng(seed); pts = r.random((cells, cells, 2))
    yy, xx = np.mgrid[0:n, 0:n] / n * cells
    ci, cj = np.floor(yy).astype(int), np.floor(xx).astype(int)
    d1 = np.full((n, n), 9.0); d2 = np.full((n, n), 9.0)
    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            pi, pj = (ci + di) % cells, (cj + dj) % cells
            py = ci + di + pts[pi, pj, 0]; px = cj + dj + pts[pi, pj, 1]
            d = np.hypot(yy - py, xx - px)
            d2 = np.where(d < d1, d1, np.minimum(d2, d)); d1 = np.minimum(d1, d)
    return d1, d2

def normal_from_height(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    nz = np.ones_like(h); l = np.sqrt(dx * dx + dy * dy + 1)
    return np.stack([(-dx / l + 1) / 2, (-dy / l + 1) / 2, (nz / l + 1) / 2], -1)

def save(a, name, mode='RGB'):
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), mode).save(os.path.join(OUT, name))

n = 512
# ground detail pack: R fine grain, G medium blotches, B pebbles/cracks, A sand ripples
grain = tile_noise(n, 64, 3, 1)
blotch = tile_noise(n, 4, 5, 2)
d1, d2 = worley(n, 24, 3); pebble = np.clip(1 - d1 * 2.2, 0, 1) ** 1.5
yy, xx = np.mgrid[0:n, 0:n] / n
warp = tile_noise(n, 3, 3, 4)
ripple = 0.5 + 0.5 * np.sin((yy * 10 + warp * 2.0) * 2 * np.pi + np.sin(xx * 2 * np.pi * 2) * 0.8)
save(np.stack([grain, blotch, pebble, ripple], -1), 'ground_pack.png', 'RGBA')
hgt = grain * 0.35 + pebble * 0.5 + blotch * 0.3
save(normal_from_height(hgt, 6.0), 'ground_n.png')
# rock: layered cracks and strata
r1, r2 = worley(n, 10, 5); cracks = np.clip((r2 - r1) * 4, 0, 1)
rn = tile_noise(n, 8, 6, 6)
rock = rn * 0.6 + cracks * 0.4 + 0.1 * np.sin((yy * 18 + rn * 3) * 2 * np.pi)
save(normal_from_height(rock, 10.0), 'rock_n.png')
save(np.stack([rock, rn, cracks], -1), 'rock_pack.png')
# fabric weave for tents and kit
w = (0.5 + 0.25 * np.sin(xx * 2 * np.pi * 128) + 0.25 * np.sin(yy * 2 * np.pi * 128)) * 0.5 + tile_noise(n, 32, 3, 7) * 0.5
save(normal_from_height(w, 3.0), 'fabric_n.png')
# brushed / worn metal
m = tile_noise(n, 2, 3, 8) * 0.3 + np.repeat(np.random.default_rng(9).random((n, 1)), n, 1) * 0.15 + tile_noise(n, 96, 2, 10) * 0.2
save(np.stack([m, m, m], -1), 'metal_rough.png')
save(normal_from_height(m, 2.0), 'metal_n.png')
# grass blade card: a few blades with alpha
g = np.zeros((256, 256, 4))
r = np.random.default_rng(11)
for b in range(22):
    x0 = r.uniform(30, 226); lean = r.uniform(-50, 50); w0 = r.uniform(3, 7); hgt = r.uniform(140, 250); shade = r.uniform(0.55, 1.0)
    for y in range(int(hgt)):
        t = y / hgt; x = x0 + lean * t * t; ww = w0 * (1 - t) + 0.4
        xi = np.arange(int(x - ww - 1), int(x + ww + 2))
        xi = xi[(xi >= 0) & (xi < 256)]
        a = np.clip(ww - np.abs(xi - x), 0, 1)
        yy_ = 255 - y
        g[yy_, xi, 3] = np.maximum(g[yy_, xi, 3], a)
        g[yy_, xi, 0:3] = np.array([shade * (0.6 + 0.4 * t)] * 3)
save(g, 'grass_card.png', 'RGBA')
print('ok')
# greyscale rock albedo (tinted per use by the material colour)
ra = 0.55 + 0.45 * (rock - rock.mean()) / (rock.std() * 3 + 1e-6) * 0.5 - cracks * 0.25
save(np.stack([ra, ra, ra], -1), 'rock_a.png')
print('rock_a ok')
# shrub card: a dome of small leaves and twigs with alpha (sagebrush / scrub)
S = 256
sh = np.zeros((S, S, 4))
r = np.random.default_rng(21)
yy, xx = np.mgrid[0:S, 0:S]
for k in range(1400):
    # leaves inside a dome silhouette
    a = r.uniform(0, np.pi); rad = np.sqrt(r.uniform(0, 1))
    cx = S / 2 + np.cos(a) * rad * S * 0.47; cy = S - np.sin(a) * rad * S * 0.9
    if cy > S - 4: continue
    lr = r.uniform(2.0, 4.5); shade = r.uniform(0.55, 1.0) * (0.75 + 0.25 * (1 - cy / S))
    x0, x1 = int(max(cx - lr - 1, 0)), int(min(cx + lr + 2, S)); y0, y1 = int(max(cy - lr - 1, 0)), int(min(cy + lr + 2, S))
    sub = ((xx[y0:y1, x0:x1] - cx) ** 2 / (lr * lr) + (yy[y0:y1, x0:x1] - cy) ** 2 / (lr * lr * 0.45)) < 1
    sh[y0:y1, x0:x1, 0:3][sub] = shade
    sh[y0:y1, x0:x1, 3][sub] = 1
for k in range(40):  # twigs
    x = S / 2 + r.uniform(-20, 20); y = S - 1.0; ang = r.uniform(-1.2, 1.2) - np.pi / 2
    for st in range(int(r.uniform(60, 200))):
        x += np.cos(ang) * 0.8; y += np.sin(ang) * 0.8; ang += r.uniform(-0.08, 0.08)
        if 0 <= int(x) < S and 0 <= int(y) < S:
            sh[int(y), int(x), 0:3] = 0.3; sh[int(y), int(x), 3] = 1
save(sh, 'shrub_card.png', 'RGBA')
print('shrub ok')
