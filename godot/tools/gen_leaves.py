#!/usr/bin/env python3
"""Draws the leaf atlas the plants are cut from: textures/leaf_atlas.png (colour + cut-out, 2048x1024) and
textures/leaf_n.png (1024x512: red/green = which way the leaf surface tilts, blue = how much light shines through).

Same eight cells in the same places as the sheet the browser game bakes (4 across, 2 down), because the plant meshes'
texture coordinates point into them: broadleaf spray, conifer branch, shrub twigs, palm frond / grass, spiky fan,
banana leaf, bark. Colours are near grey: each plant's own colour multiplies them.

    python3 tools/gen_leaves.py            (about 20 s)
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "textures")
R = 1024          # working size of a cell; saved at half that
PAD = 10          # clear border inside a cell so neighbours never bleed in


def noise(rng, n, cells, wrap=False):
    """Smooth value noise, -1..1."""
    g = rng.uniform(-1, 1, (cells, cells))
    return ndi.zoom(g, n / cells, order=3, mode="grid-wrap" if wrap else "nearest", grid_mode=True)[:n, :n]


class Cell:
    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.rgb = np.full((R, R, 3), 0.8)
        self.a = np.zeros((R, R))
        self.n = np.zeros((R, R, 2))
        self.t = np.zeros((R, R))
        self.mottle = noise(self.rng, R, 60) * 0.6 + noise(self.rng, R, 180) * 0.4

    def leaf(self, x, y, ang, length, width, bend=0.0, shape="oval", tone=0.85, veins=9, slant=0.6, fold=0.5,
             tip=0.25, thin=0.9, shade=0.35, rib=0.05):
        """One leaf or blade. x,y: its base (cell units, y down); ang: degrees up from the right; bend: sideways sag."""
        L, W = length * R, width * R
        ca, sa = np.cos(np.radians(ang)), -np.sin(np.radians(ang))
        ux = np.linspace(0, 1, 12)
        px = x * R + ca * ux * L - sa * bend * L * ux ** 2
        py = y * R + sa * ux * L + ca * bend * L * ux ** 2
        m = W + 12
        x0, x1 = int(max(px.min() - m, 0)), int(min(px.max() + m, R))
        y0, y1 = int(max(py.min() - m, 0)), int(min(py.max() + m, R))
        if x1 - x0 < 2 or y1 - y0 < 2:
            return
        gy, gx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
        dx, dy = gx - x * R, gy - y * R
        lx = dx * ca + dy * sa
        ly = -dx * sa + dy * ca
        u = lx / L
        uc = np.clip(u, 0, 1)
        # a bent leaf leans away from its straight axis, so its width is measured square to the curve
        slope = 2 * bend * uc
        ly = (ly - bend * L * uc ** 2) / np.sqrt(1 + slope ** 2)
        if shape == "oval":
            prof = np.sin(np.pi * uc ** 0.8) ** 0.75 * (1 - 0.25 * uc)
        elif shape == "blade":
            prof = (1 - uc ** 2.2) * (0.55 + 0.45 * np.clip(uc * 5, 0, 1))
        elif shape == "needle":
            prof = np.clip((1 - uc) * 6, 0, 1) * np.clip(uc * 8 + 0.3, 0, 1)
        elif shape == "twig":
            prof = 1 - 0.55 * uc
        else:  # banana
            prof = np.sin(np.pi * uc ** 0.85) ** 0.6
        w = np.maximum(W * prof, 0.01)
        v = ly / w
        edge = np.clip((1 - np.abs(v)) * w + 0.5, 0, 1) * ((u > 0) & (u < 1))
        if edge.max() <= 0:
            return
        box = (slice(y0, y1), slice(x0, x1))
        # soft shade on whatever lies under this leaf
        if shade > 0 and shape != "needle":
            s = max(2.0, W * 0.35)
            sh = ndi.shift(ndi.gaussian_filter(edge, s), (s * 1.6, s * 0.7), order=0)
            self.rgb[box] *= 1 - shade * np.clip(sh, 0, 1)[..., None]
        av = np.abs(np.clip(v, -1, 1))
        side = np.tanh(v * 6)
        c = tone * (1 + 0.10 * fold * side + 0.05 * self.mottle[box])
        nl = side * fold * 0.45 + np.clip(v, -1, 1) * 0.35      # tilt across the leaf
        if veins:
            ph = uc * veins - av * slant * veins * W / L * 1.4
            line = np.exp(-((ph - np.round(ph)) / 0.10) ** 2) * (av < 0.93)
            puff = np.sin((ph - np.floor(ph)) * 2 * np.pi)
            c = c * (1 + 0.07 * puff * (1 - av) + 0.09 * line)
            nl = nl + 0.12 * puff * side
        if rib:
            mid = np.exp(-(v * w / max(W * rib * 1.6, 1.3)) ** 2)
            c = c * (1 + 0.16 * mid)
        c = c * (0.72 + 0.28 * np.clip(uc * 3.5, 0, 1))          # darker where it leaves the stem
        c = c * (1 - 0.13 * np.clip((av - 0.8) * 5, 0, 1))
        col = np.repeat(c[..., None], 3, 2)
        dry = np.clip((uc - 0.72) * 3.2 + 0.35 * self.mottle[box] + (av - 0.8) * 1.2, 0, 1)[..., None] * tip
        col = col * (1 - dry) + col * np.array([1.12, 0.96, 0.66]) * dry
        th = thin * (1 - 0.6 * (np.abs(v) < rib * 2)) if shape != "twig" else 0.0 * av
        if shape == "twig":
            col = np.repeat((tone * (1 - 0.35 * np.clip(v, -1, 1)) * (1 + 0.12 * self.mottle[box]))[..., None], 3, 2) * np.array([1.0, 0.86, 0.72])
            nl = np.clip(v, -1, 1) * 0.8
        # across-leaf direction in the cell, leaning with the curve
        tx, ty = -sa - ca * slope, ca - sa * slope
        q = 1 / np.sqrt(tx ** 2 + ty ** 2)
        nn = np.stack([nl * tx * q, nl * ty * q], -1)
        e = edge[..., None]
        self.rgb[box] = self.rgb[box] * (1 - e) + col * e
        self.n[box] = self.n[box] * (1 - e) + nn * e
        self.t[box] = self.t[box] * (1 - edge) + th * edge
        self.a[box] = np.maximum(self.a[box], edge)


def along(x, y, ang, length, bend, u):
    """Point and heading at share u of a bent stem."""
    ca, sa = np.cos(np.radians(ang)), -np.sin(np.radians(ang))
    b = bend * length * u * u
    return x + ca * u * length - sa * b, y + sa * u * length + ca * b, ang - np.degrees(np.arctan(2 * bend * u))


def broadleaf(c):
    r = c.rng
    stems = [(118, 0.72, 0.10), (62, 0.72, -0.10), (90, 0.74, 0.0), (143, 0.52, 0.12), (37, 0.52, -0.12)]
    for ang, L, b in stems:
        c.leaf(0.5, 0.97, ang, L, 0.009, b, "twig", 0.5)
    todo = []
    for ang, L, b in stems:
        for k in range(8):
            u = 0.26 + 0.74 * k / 7
            x, y, h = along(0.5, 0.97, ang, L, b, u)
            for s in ((-1, 1) if k < 7 else (0,)):
                todo.append((x, y, h + s * r.uniform(38, 66), r.uniform(0.15, 0.21) * (1.12 - 0.3 * u), s * r.uniform(-0.25, 0.05)))
    r.shuffle(todo)
    for x, y, h, L, b in todo:
        c.leaf(x, y, h, L, L * r.uniform(0.20, 0.26), b, "oval", r.uniform(0.70, 0.98), 8, 0.7, r.uniform(0.3, 0.8), 0.22)


def conifer(c):
    r = c.rng
    c.leaf(0.5, 0.985, 90, 0.95, 0.012, 0, "twig", 0.45)
    twigs = []
    for k in range(17):
        y = 0.90 - 0.83 * k / 17
        reach = 0.44 * (1 - k / 17) ** 0.8 + 0.05
        for s in (-1, 1):
            twigs.append((0.5, y + r.uniform(-0.012, 0.012), 90 - s * r.uniform(62, 74), reach * r.uniform(0.88, 1.05), -s * r.uniform(-0.05, 0.16)))
    for x, y, a, L, b in twigs:
        c.leaf(x, y, a, L, 0.005, b, "twig", 0.5)
        n = int(L * 95)
        for i in range(n):
            u = (i + r.uniform(0, 1)) / n
            px, py, h = along(x, y, a, L, b, u)
            for s in (-1, 1):
                l = r.uniform(0.042, 0.058) * (1.1 - 0.35 * u)
                c.leaf(px, py, h + s * r.uniform(28, 52), l, 0.0042, 0, "needle", r.uniform(0.62, 1.0), 0, 0, 0.3, 0.12, 0.55, 0, 0)
    for i in range(70):
        py = r.uniform(0.06, 0.95)
        c.leaf(0.5, py, 90 + r.choice([-1, 1]) * r.uniform(20, 50), 0.05, 0.0042, 0, "needle", r.uniform(0.62, 0.95), 0, 0, 0.3, 0.1, 0.5, 0, 0)


def shrub(c):
    r = c.rng
    for ang in np.linspace(24, 156, 12) + r.uniform(-4, 4, 12):
        L = min(r.uniform(0.62, 0.9), 0.43 / max(abs(np.cos(np.radians(ang))), 0.01))
        b = r.uniform(-0.12, 0.12)
        c.leaf(0.5, 0.975, ang, L, 0.0052, b, "twig", 0.5)
        stems = [(0.5, 0.975, ang, L, b)]
        for q in (0.42, 0.62):
            x, y, h = along(0.5, 0.975, ang, L, b, q + r.uniform(-0.06, 0.06))
            stems.append((x, y, h + r.choice([-1, 1]) * r.uniform(22, 38), L * 0.34, 0.05))
        for x, y, a, l, bb in stems:
            c.leaf(x, y, a, l, 0.0036, bb, "twig", 0.5)
            n = max(5, int(l * 26))
            for i in range(n):
                u = 0.16 + 0.84 * (i + 0.5) / n
                px, py, h = along(x, y, a, l, bb, u)
                for s in (-1, 1):
                    k = r.uniform(0.040, 0.062)
                    c.leaf(px, py, h + s * r.uniform(30, 65), k, k * 0.24, 0, "oval", r.uniform(0.66, 1.0), 0, 0, 0.5, 0.3, 0.8, 0.25)


def palm(c):
    r = c.rng
    n = 46
    for i in list(range(n)):
        u = i / (n - 1)
        y = 0.965 - 0.88 * u
        L = 0.40 * np.sin(np.pi * (0.10 + 0.84 * u)) ** 0.7 * min(1.0, 2.6 * (1 - u) + 0.12) + 0.02
        for s in (-1, 1):
            a = 90 - s * (72 - 44 * u + r.uniform(-4, 4))
            c.leaf(0.5, y, a, L * r.uniform(0.92, 1.04), 0.0115, s * r.uniform(0.02, 0.16), "blade", r.uniform(0.68, 0.98), 0, 0, 0.7, 0.35, 0.8, 0.3, 0.12)
    c.leaf(0.5, 0.985, 90, 0.96, 0.010, 0, "twig", 0.72)


def grass(c):
    r = c.rng
    k = 46
    order = r.permutation(k)
    for i in order:
        f = (i + 0.5) / k * 2 - 1
        a = 90 - f * 33 + r.uniform(-5, 5)
        L = r.uniform(0.55, 0.93) * (1 - 0.18 * abs(f))
        L *= 1 - 0.22 * max(0.0, abs(f) - 0.45)
        c.leaf(0.5 + f * 0.035 + r.uniform(-0.012, 0.012), 1.01, a, L, r.uniform(0.0115, 0.0175), f * r.uniform(0.02, 0.24), "blade",
               r.uniform(0.62, 1.0), 0, 0, 0.8, r.uniform(0.2, 0.7), 0.85, 0.22, 0.10)
    for i in range(7):                       # seed heads
        f = r.uniform(-0.8, 0.8)
        a, L, b = 90 - f * 26, r.uniform(0.72, 0.9), f * 0.2
        x = 0.5 + f * 0.03
        c.leaf(x, 1.0, a, L, 0.0034, b, "twig", 0.75)
        for j in range(16):
            px, py, h = along(x, 1.0, a, L, b, 0.76 + 0.24 * j / 16)
            c.leaf(px, py, h + r.choice([-1, 1]) * r.uniform(12, 30), 0.032, 0.0042, 0, "oval", r.uniform(0.75, 1), 0, 0, 0.4, 0.6, 0.6, 0)


def fan(c):
    r = c.rng
    k = 44
    for i in r.permutation(k):
        a = 2 + 176 * (i + 0.5) / k + r.uniform(-2, 2)
        L = (0.52 + 0.36 * np.sin(np.radians(a)) ** 2) * r.uniform(0.82, 1.03)
        c.leaf(0.5, 0.985, a, min(L, 0.47 / max(abs(np.cos(np.radians(a))), 0.01)), r.uniform(0.0085, 0.0125), r.uniform(-0.04, 0.04), "blade",
               r.uniform(0.62, 0.98), 0, 0, 0.9, 0.35, 0.45, 0.3, 0.12)


def banana(c):
    r = c.rng
    c.leaf(0.5, 0.88, 90, 0.83, 0.185, 0, "banana", 0.86, 26, 0.35, 0.55, 0.35, 0.95, 0, 0.03)
    # wind tears between the side veins
    gy, gx = np.mgrid[0:R, 0:R] / R
    for i in range(11):
        s = r.choice([-1, 1]); y = r.uniform(0.2, 0.75); d = r.uniform(0.25, 0.8)
        across = s * (gx - 0.5) / 0.185
        cut = np.abs(gy - (y - 0.055 * across)) < 0.0055 * np.clip((across - (1 - d)) / d, 0, 1)
        c.a[cut & (across > 0)] = 0
    c.leaf(0.5, 0.995, 90, 0.90, 0.0125, 0, "twig", 0.92)


def bark(c):
    r = c.rng
    gy, gx = np.mgrid[0:R, 0:R] / R
    warp = noise(r, R, 5, True) * 0.03 + noise(r, R, 14, True) * 0.016 + noise(r, R, 44, True) * 0.007
    # plates: stretched cells with deep joints between them, tiling both ways
    pts = np.stack([(np.arange(15)[:, None] + r.uniform(0.1, 0.9, (15, 4))) / 15, (np.arange(4)[None] + r.uniform(0, 1, (15, 4))) / 4], -1).reshape(-1, 2)
    f1 = np.full((R, R), 9.0); f2 = f1.copy(); idx = np.zeros((R, R), int)
    for i, (px, py) in enumerate(pts):
        dx = (gx + warp - px + 0.5) % 1 - 0.5
        dy = (gy + warp * 0.5 - py + 0.5) % 1 - 0.5
        d = np.sqrt((dx * 15) ** 2 + (dy * 2.6) ** 2)
        near = d < f1
        f2 = np.where(near, f1, np.minimum(f2, d)); idx = np.where(near, i, idx); f1 = np.where(near, d, f1)
    crack = np.clip((f2 - f1) / 0.45 + 0.10 * warp / 0.03, 0, 1)
    fib = ndi.gaussian_filter(r.normal(size=(R, R)), (26, 1.6), mode="wrap"); fib /= fib.std()
    fine = ndi.gaussian_filter(r.normal(size=(R, R)), (5, 1.0), mode="wrap"); fine /= fine.std()
    h = np.sqrt(crack) * 0.8 + 0.11 * fib + 0.05 * fine
    tone = r.uniform(0.80, 1.0, len(pts))[idx]
    v = (0.36 + 0.60 * np.sqrt(crack)) * tone * (1 + 0.12 * fib + 0.08 * fine)
    c.rgb[:] = v[..., None] * np.array([1.0, 0.96, 0.91])
    c.a[:] = 1
    hb = ndi.gaussian_filter(h, 1.2, mode="wrap")
    c.n[..., 0] = np.clip(-(np.roll(hb, -1, 1) - np.roll(hb, 1, 1)) * 9, -0.8, 0.8)
    c.n[..., 1] = np.clip(-(np.roll(hb, -1, 0) - np.roll(hb, 1, 0)) * 9, -0.8, 0.8)


def half(a):
    return (a[::2, ::2] + a[1::2, ::2] + a[::2, 1::2] + a[1::2, 1::2]) / 4


def finish(c, solid):
    if not solid:
        c.a[:PAD] = 0; c.a[:, :PAD] = 0; c.a[:, -PAD:] = 0
        # carry leaf colour out past the cut edge, so distant (blurred) copies don't pick up a pale rim
        i = ndi.distance_transform_edt(c.a < 0.5, return_distances=False, return_indices=True)
        for k in (c.rgb, c.n, c.t):
            k[:] = np.where((c.a < 0.5)[..., None] if k.ndim == 3 else c.a < 0.5, k[i[0], i[1]], k)
    rgb, a, n, t = half(c.rgb), half(c.a), half(half(c.n)), half(half(c.t))
    col = np.dstack([rgb, a])
    nrm = np.dstack([n[..., 0] * 0.5 + 0.5, n[..., 1] * 0.5 + 0.5, t])
    return [(np.clip(x, 0, 1) * 255 + 0.5).astype(np.uint8) for x in (col, nrm)]


if __name__ == "__main__":
    A = np.zeros((R, R * 2, 4), np.uint8); N = np.zeros((R // 2, R, 3), np.uint8)
    for i, f in enumerate([broadleaf, conifer, shrub, palm, grass, fan, banana, bark]):
        c = Cell(100 + i); f(c)
        a, n = finish(c, f is bark)
        y, x = divmod(i, 4)
        s = R // 2
        A[y * s:y * s + s, x * s:x * s + s] = a
        N[y * s // 2:y * s // 2 + s // 2, x * s // 2:x * s // 2 + s // 2] = n
        print("%-10s covers %.0f%%  tone %.2f" % (f.__name__, (a[..., 3] > 76).mean() * 100, a[..., 1][a[..., 3] > 76].mean() / 255))
    Image.fromarray(A).save(os.path.join(OUT, "leaf_atlas.png"))
    Image.fromarray(N).save(os.path.join(OUT, "leaf_n.png"))
