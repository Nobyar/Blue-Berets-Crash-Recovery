"""Reptilian skin: tileable, rough overlapping scales (no downloaded art).
Writes godot/textures/rep_scale_a.png (colour variation, light) and rep_scale_n.png (normal map).
Run: python3 godot/tools/gen_scales.py"""
import numpy as np, os
from PIL import Image
OUT = os.path.join(os.path.dirname(__file__), '..', 'textures')
N = 512
COLS, ROWS = 14, 16          # scales across / down one tile (rows staggered by half a scale)
rng = np.random.default_rng(2351)

def tile_noise(n, freq, oct=4, seed=0):
    r = np.random.default_rng(seed); acc = np.zeros((n, n)); amp = 1.0; tot = 0
    for o in range(oct):
        f = freq * 2 ** o
        g = r.random((f, f))
        x = np.arange(n) * f / n; i0 = np.floor(x).astype(int); t = x - i0; t = t * t * (3 - 2 * t)
        i1 = (i0 + 1) % f
        a = g[i0][:, i0] * (1 - t)[None, :] + g[i0][:, i1] * t[None, :]
        b = g[i1][:, i0] * (1 - t)[None, :] + g[i1][:, i1] * t[None, :]
        acc += amp * (a * (1 - t)[:, None] + b * t[:, None]); tot += amp; amp *= 0.5
    return acc / tot

# scale centres: staggered rows, jittered so the pattern reads as grown, not stamped
jit = (rng.random((ROWS, COLS, 2)) - 0.5) * 0.32
tint = rng.random((ROWS, COLS))
size = 0.85 + rng.random((ROWS, COLS)) * 0.3
yy, xx = np.mgrid[0:N, 0:N].astype(float)
gy = yy / N * ROWS; gx = xx / N * COLS
ri = np.floor(gy).astype(int)
d1 = np.full((N, N), 9.0); d2 = np.full((N, N), 9.0)
own_dy = np.zeros((N, N)); own_t = np.zeros((N, N)); own_s = np.ones((N, N))
for di in (-1, 0, 1, 2):
    r = ri + di
    rw = r % ROWS
    off = (rw & 1) * 0.5
    ci = np.floor(gx - off).astype(int)
    for dj in (-1, 0, 1):
        c = ci + dj
        cw = c % COLS
        cy = r + 0.5 + jit[rw, cw, 0]
        cx = c + 0.5 + off + jit[rw, cw, 1]
        dy = gy - cy; dx = gx - cx
        # scales overlap downward: each one's free edge hangs lower, so measure it as an egg longer below its centre
        ey = np.where(dy > 0, dy / 1.25, dy / 0.8)
        d = np.hypot(dx, ey) / size[rw, cw]
        closer = d < d1
        d2 = np.where(closer, d1, np.minimum(d2, d))
        own_dy = np.where(closer, dy, own_dy); own_t = np.where(closer, tint[rw, cw], own_t); own_s = np.where(closer, size[rw, cw], own_s)
        d1 = np.where(closer, d, d1)

edge = np.clip((d2 - d1) * 4.5, 0, 1)                         # 0 in the crevice between scales
dome = np.clip(1 - d1 * 0.95, 0, 1) ** 0.7
shingle = np.clip(0.55 + own_dy * 0.55, 0, 1)                  # rises toward the free lower edge
grit = tile_noise(N, 48, 3, 7)                                 # pitted, weathered surface on every scale
blot = tile_noise(N, 3, 4, 8)
h = dome * 0.55 * shingle + edge ** 0.5 * 0.45 + grit * 0.22
dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 7.0
dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 7.0
l = np.sqrt(dx * dx + dy * dy + 1)
nrm = np.stack([(-dx / l + 1) / 2, (dy / l + 1) / 2, (1 / l + 1) / 2], -1)   # OpenGL-style (green up), as Godot expects
# colour: dark crevices, a lighter worn ridge on each scale, scale-to-scale and patchy shade
a = 0.42 + 0.5 * edge ** 0.6 * (0.55 + 0.45 * dome) + (own_t - 0.5) * 0.22 + (blot - 0.5) * 0.3 + (grit - 0.5) * 0.18
a = np.clip(a, 0.08, 1.0)
warm = (own_t - 0.5) * 0.06
alb = np.stack([a * (1 + warm), a, a * (0.9 - warm)], -1)
Image.fromarray((np.clip(alb, 0, 1) * 255).astype(np.uint8), 'RGB').save(os.path.join(OUT, 'rep_scale_a.png'))
Image.fromarray((np.clip(nrm, 0, 1) * 255).astype(np.uint8), 'RGB').save(os.path.join(OUT, 'rep_scale_n.png'))
print('rep scales ok')
