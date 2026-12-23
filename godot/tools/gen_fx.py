"""Bakes the particle sheets the effects use (no downloaded art). Writes godot/textures/fx_smoke.png and fx_fire.png.
Run: python3 godot/tools/gen_fx.py   (numpy, scipy, Pillow; about a minute)

fx_smoke.png  2 x 2 puffs of billowing smoke, each a real 3D cloud lit from three sides: R = lit from the right,
              G = lit from above, B = lit from the left, A = how much it hides. scripts/pfx.gd mixes the three by where
              the sun is, so one sheet gives solid, shaded smoke at any time of day.
fx_fire.png   4 x 4 frames. R: a flame burning (a small fluid simulation, 16 frames that loop); G: a fireball rolling
              and breaking up (16 frames, once through); B: smoke density of the same fireball."""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'textures')


def noise3(shape, cells, seed):
    """Smooth 3D noise in about -1..1 with `cells` cells across the widest side."""
    r = np.random.default_rng(seed)
    n = max(shape)
    out = r.uniform(-1, 1, [int(np.ceil(s / n * cells)) + 4 for s in shape]).astype(np.float32)
    # separable cubic resampling: far quicker than sampling every voxel on its own
    for d, s in enumerate(shape):
        a = np.arange(s, dtype=np.float32) / n * cells + 1
        i = np.floor(a).astype(int); f = a - i
        w = [((-f + 2) * f - 1) * f / 2, ((3 * f - 5) * f * f + 2) / 2, ((-3 * f + 4) * f + 1) * f / 2, (f - 1) * f * f / 2]
        sh = [1, 1, 1]; sh[d] = -1
        out = sum(np.take(out, i + k - 1, axis=d) * w[k].reshape(sh).astype(np.float32) for k in range(4))
    return out


def billow(shape, cells, octaves, seed):
    """Cauliflower noise: rounded lumps with creases between them, 0..1."""
    acc = 0; amp = 1.0; tot = 0
    for o in range(octaves):
        acc = acc + amp * np.abs(noise3(shape, cells * 2 ** o, seed + o * 17)); tot += amp; amp *= 0.52
    return np.clip(acc / tot * 2.2, 0, 1)


def box(n, depth):
    y, x, z = np.meshgrid(np.linspace(-1, 1, n), np.linspace(-1, 1, n), np.linspace(-1, 1, depth), indexing='ij')
    return np.sqrt(x * x + y * y + z * z).astype(np.float32)


def cloud(n, depth, seed, cells):
    """Density of one puff in an n x n x depth box (y, x, z); z runs away from the viewer."""
    r = box(n, depth)
    lump = 0.16 * noise3((n, n, depth), 2.2, seed + 900)
    b = billow((n, n, depth), cells, 5, seed)
    d = (0.86 + lump - r) - 0.34 * (1 - b)
    return np.clip(d * 2.4, 0, 1) * np.clip((1.0 - r) / 0.15, 0, 1)      # nothing reaches the edge of the cell


def march(d, k):
    """Weight of each voxel as seen from the front."""
    a = 1 - np.exp(-d * k / d.shape[2])
    front = np.cumprod(1 - a, axis=2)
    return a * np.concatenate([np.ones_like(front[:, :, :1]), front[:, :, :-1]], 2)


def shade(d):
    """(right, top, left) light and coverage."""
    w = march(d, 20.0); cover = w.sum(2); n = d.shape[0]
    def lit(axis, rev):
        s = np.flip(np.cumsum(np.flip(d, axis), axis=axis), axis) if rev else np.cumsum(d, axis=axis)
        t = 0.75 * np.exp(-s * 11.0 / n) + 0.25 * np.exp(-s * 2.2 / n)      # the second part: light scattered deeper in
        return (w * t).sum(2) / np.maximum(cover, 1e-4)
    return lit(1, True), lit(0, False), lit(1, False), march(d, 5.0).sum(2) / (1 - np.exp(-5.0 * 0.8))   # cover keeps the cloud's thickness, for pfx.gd to eat into


def bleed(c, a):
    """Carry the colour out past the edge so filtering never pulls in black."""
    m = (a > 0.02).astype(np.float32)
    num = gaussian_filter(c * m, 6); den = gaussian_filter(m, 6)
    fill = np.where(den > 1e-3, num / np.maximum(den, 1e-3), c[a > 0.02].mean())
    return np.where(a > 0.02, c, fill)


def smoke_sheet(cell=384):
    sheet = np.zeros((cell * 2, cell * 2, 4), np.float32)
    for k, cells in enumerate([4.6, 4.2, 5.2, 5.0]):
        r, t, l, a = shade(cloud(cell, 128, 40 + k * 107, cells))
        y, x = divmod(k, 2)
        sheet[y * cell:(y + 1) * cell, x * cell:(x + 1) * cell] = np.stack([bleed(r, a), bleed(t, a), bleed(l, a), a], -1)
    Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA').save(os.path.join(OUT, 'fx_smoke.png'))


def flame_frames(n, frames=16):
    """A small 2D fluid simulation of a flame: hot gas fed in at the bottom, rising, curling and burning out."""
    W, H = 160, 224
    u = np.zeros((H, W), np.float32); v = np.zeros_like(u); T = np.zeros_like(u)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    kx = 1j * np.fft.rfftfreq(W)[None, :] * 2 * np.pi; ky = 1j * np.fft.fftfreq(H)[:, None] * 2 * np.pi
    K2 = (kx ** 2 + ky ** 2).real; K2[0, 0] = 1
    ph = np.random.default_rng(5).uniform(0, 2 * np.pi, 6)
    keep = []; every = 5; warm = 170
    for s in range(warm + every * frames * 2):
        c = [yy - v, xx - u]
        u, v, T = (map_coordinates(q, c, order=1, mode='nearest') for q in (u, v, T))
        src = np.exp(-((xx - W / 2) / 31) ** 2) * np.exp(-((yy - 14) / 7) ** 2)
        fl = 0.72 + 0.13 * sum(np.sin(xx * 0.05 * (i + 1) + s * 0.07 * (i + 1.5) + ph[i]) for i in range(6))
        T = np.maximum(np.maximum(T * 0.993 - 0.0042, 0), src * np.clip(fl, 0, 1.2))
        v = v + 0.085 * T
        w = np.gradient(v, axis=1) - np.gradient(u, axis=0)        # keep the curls alive
        gy, gx = np.gradient(np.abs(w)); m = np.sqrt(gx * gx + gy * gy) + 1e-5
        u = u + 0.2 * gy / m * w; v = v - 0.2 * gx / m * w
        u = u * 0.995 - 0.0016 * (xx - W / 2) * np.exp(-((yy - 30) / 50) ** 2) * T   # drawn in at the root
        U, V = np.fft.rfft2(u), np.fft.rfft2(v)
        p = (kx * U + ky * V) / K2
        u = np.fft.irfft2(U - kx * p, (H, W)).astype(np.float32); v = np.fft.irfft2(V - ky * p, (H, W)).astype(np.float32)
        if s >= warm and (s - warm) % every == 0: keep.append(T.copy())
    out = []
    gy, gx = np.mgrid[0:n, 0:n] / (n - 1)
    edge = np.clip(np.minimum(gx, 1 - gx) / 0.08, 0, 1) * np.clip(gy / 0.1, 0, 1) * np.clip((1 - gy) / 0.05, 0, 1)
    for i in range(frames):
        k = i / frames
        t = (keep[i + frames] * (1 - k) + keep[i] * k)[4:H - 4]   # the last frame runs back into the first
        at = np.meshgrid(np.linspace(t.shape[0] - 1, 0, n), np.linspace(0, W - 1, n), indexing='ij')
        out.append(np.clip(map_coordinates(t, at, order=1) * 1.15, 0, 1) * edge)
    return out


def fireball_frames(n, frames=16):
    """A rolling fireball: a 3D cloud whose lumps drift outward while its fire breaks into pockets and dies."""
    dp = 72; pad = 40; fire = []; dens = []
    r = box(n, dp); big = (n + pad, n + pad, dp + pad)
    lumps = billow(big, 5.5, 5, 300)
    heat = (billow(big, 7, 4, 700) - 0.5) * 1.9 + noise3(big, 4, 750) * 0.3
    for i in range(frames):
        k = i / (frames - 1); o = int(round(k * (pad - 1))); c = pad // 2
        b = lumps[o:o + n, c:c + n, o // 2:o // 2 + dp]
        h = heat[pad - o:pad - o + n, c:c + n, o:o + dp]
        d = np.clip(((0.8 + 0.2 * k ** 0.5) - r - (0.34 + 0.22 * k) * (1 - b)) * 5, 0, 1) * np.clip((1 - r) / 0.12, 0, 1)
        glow = np.clip(0.95 - 0.95 * k + (0.55 + 0.35 * k) * h + 0.35 * (0.6 - r), 0, 1) * np.clip(1.4 - 0.9 * (1 - b), 0, 1)
        w = march(d, 13.0)
        fire.append((w * glow).sum(2)); dens.append(w.sum(2))
    return fire, dens


def fire_sheet(cell=192):
    fl = flame_frames(cell); fb, fd = fireball_frames(cell)
    sheet = np.zeros((cell * 4, cell * 4, 3), np.float32)
    for i in range(16):
        y, x = divmod(i, 4)
        sheet[y * cell:(y + 1) * cell, x * cell:(x + 1) * cell] = np.stack([fl[i], fb[i], fd[i]], -1)
    Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGB').save(os.path.join(OUT, 'fx_fire.png'))


if __name__ == '__main__':
    smoke_sheet()
    fire_sheet()
