"""Ground materials for the Godot build, all procedural (no downloaded art).

Per map: textures/ground/<map>_a.webp and <map>_n.webp, a vertical sheet of five tileable layers imported as a
Texture2DArray:  0 open ground · 1 dunes / drifts · 2 lake bed · 3 track · 4 rock face
  _a: RGB = colour as a ratio to the map's own ground colour (0.5 = unchanged), A = height (for blending and wetness)
  _n: RG = slope of the surface along +u / +v (0.5 = flat)
and the two map-wide pictures the shader lays them out with:
  data/<map>_ground.png   ground colour without the tracks (they were painted per 7.6 m cell, which gave them teeth)
  data/<map>_mask.png     R distance inside a track's edge · G signed distance from its centre line · B lake · A dunes
Run: python3 godot/tools/gen_ground.py [map ...]      needs numpy, scipy, pillow"""
import json, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.spatial import cKDTree

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
N = 1024        # colour layer size; the slope sheet is half that
MAP_K = 0.9 ** 0.5
SMOOTH = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


class Layer:
    """One tile being built: a height field H (0..1-ish) and a colour ratio C (1 = the map's own colour)."""

    def __init__(self, seed):
        self.r = np.random.default_rng(seed)
        self.H = np.zeros((N, N), np.float32)
        self.C = np.ones((N, N, 3), np.float32)

    def noise(self, lo, hi, slope=1.0, aniso=None):
        """Tileable noise with wavelengths from N/lo to N/hi px (cycles per tile), unit variance.
        aniso = (angle, spread): keep only waves travelling within spread of the angle (ripples, grain)."""
        f = np.fft.fftfreq(N) * N
        fx, fy = np.meshgrid(f, f)
        k = np.hypot(fx, fy); k[0, 0] = 1e9
        amp = k ** -slope * SMOOTH(lo * 0.6, lo, k) * (1 - SMOOTH(hi, hi * 1.5, k))
        if aniso:
            a = np.arctan2(fy, fx) - aniso[0]
            a = np.abs((a + np.pi / 2) % np.pi - np.pi / 2)
            amp = amp * np.exp(-(a / aniso[1]) ** 2)
        z = np.fft.fft2(self.r.standard_normal((N, N))) * amp
        o = np.fft.ifft2(z).real
        return (o / o.std()).astype(np.float32)

    def voronoi(self, cells, jitter=1.0, warp=None, rows=0):
        """Distances to the nearest and second nearest seed (in cell units) and the nearest seed's id, tileable."""
        rows = rows or cells     # fewer rows than columns: tall blocks
        g = (np.stack(np.meshgrid(np.arange(cells), np.arange(rows)), -1).reshape(-1, 2) + 0.5
             + (self.r.random((cells * rows, 2)) - 0.5) * jitter)
        pts = np.concatenate([g + np.array([i * cells, j * rows]) for i in (-1, 0, 1) for j in (-1, 0, 1)])
        yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / N
        xx = xx * cells; yy = yy * rows
        if warp is not None: xx = xx + warp[0]; yy = yy + warp[1]
        d, i = cKDTree(pts).query(np.stack([xx.ravel(), yy.ravel()], 1), k=2, workers=-1)
        p0, p1 = pts[i[:, 0]], pts[i[:, 1]]
        q = np.stack([xx.ravel(), yy.ravel()], 1)
        n = p1 - p0
        edge = (((p0 + p1) / 2 - q) * n).sum(1) / np.linalg.norm(n, axis=1)
        return edge.reshape(N, N).astype(np.float32), (i[:, 0] % (cells * rows)).reshape(N, N)

    def put(self, x, y, h, m, col, base=None):
        """Lay a small piece (height patch h over the ground it lands on, coverage m, colour ratio) at x, y."""
        s = h.shape[0]
        iy = (int(y) + np.arange(s) - s // 2) % N; ix = (int(x) + np.arange(s) - s // 2) % N
        ii = np.ix_(iy, ix)
        g = self.H[ii]
        b = float(g.mean()) if base is None else base
        self.H[ii] = g + (b + h - g) * m
        self.C[ii] = self.C[ii] + (col - self.C[ii]) * m[..., None]

    def shadow(self, x, y, rad, k):
        s = int(rad * 2) | 1
        yy, xx = np.mgrid[0:s, 0:s] - s // 2
        m = k * np.clip(1 - np.hypot(xx, yy) / rad, 0, 1) ** 1.2
        ii = np.ix_((int(y) + np.arange(s) - s // 2) % N, (int(x) + np.arange(s) - s // 2) % N)
        self.C[ii] *= (1 - m)[..., None]

    def stones(self, count, r0, r1, cols, relief=0.9, bias=2.5):
        """Rounded, slightly faceted stones half sunk in the ground, small ones far more common."""
        sizes = np.sort(r0 + (r1 - r0) * self.r.random(count) ** bias)
        for rad in sizes:
            x, y = self.r.random(2) * N
            s = (int(rad * 3) | 1) + 2
            yy, xx = (np.mgrid[0:s, 0:s] - s // 2).astype(np.float32)
            a = self.r.random() * np.pi; e = 0.6 + 0.4 * self.r.random()
            u = (xx * np.cos(a) + yy * np.sin(a)) / rad; v = (-xx * np.sin(a) + yy * np.cos(a)) / (rad * e)
            th = np.arctan2(v, u); lob = sum(self.r.normal() * 0.07 * np.cos(k * th + self.r.random() * 6.3) for k in (2, 3, 5))
            q = np.hypot(u, v) * (1 + lob)
            fa = [(np.cos(t), np.sin(t)) for t in self.r.random(3) * 6.28]
            dome = np.sqrt(np.clip(1 - q * q, 0, 1))
            for c, sn in fa: dome = np.minimum(dome, 0.95 - 0.55 * (u * c + v * sn))
            dome = np.clip(dome, 0, 1)
            m = np.clip((1.0 - q) * rad * 0.8, 0, 1)
            if rad > 4: self.shadow(x, y, rad * 1.5, 0.35)
            c = np.array(cols[self.r.integers(len(cols))], np.float32) * (0.8 + 0.4 * self.r.random())
            tex = 1 + 0.12 * (dome - 0.5) + self.r.normal(0, 0.05, (s, s))
            self.put(x, y, dome * rad / 24.0 * relief, m, c * tex[..., None])

    def strokes(self, count, length, width, cols, relief=0.05, curl=0.5, lift=1.0):
        """Blades, needles, straw and twigs: thin curved tapered strokes."""
        L = np.linspace(-1, 1, 24)
        for _ in range(count):
            x, y = self.r.random(2) * N
            l = length * (0.5 + 0.8 * self.r.random()); w = width * (0.7 + 0.6 * self.r.random())
            s = (int(l + w * 2) | 1) + 2
            a = self.r.random() * 6.28; b = self.r.normal() * curl
            yy, xx = (np.mgrid[0:s, 0:s] - s // 2).astype(np.float32)
            u = (xx * np.cos(a) + yy * np.sin(a)) / (l / 2); v = -xx * np.sin(a) + yy * np.cos(a) - b * l * 0.15 * (u * u - 0.4)
            hw = w * 0.5 * np.sqrt(np.clip(1 - np.abs(u) ** 3, 0, 1)) + 1e-3
            m = np.clip((hw - np.abs(v)) + 0.5, 0, 1) * (np.abs(u) < 1)
            c = np.array(cols[self.r.integers(len(cols))], np.float32) * (0.7 + 0.6 * self.r.random())
            sh = 1 - 0.35 * np.clip(np.abs(v) / hw, 0, 1)
            self.put(x, y, relief * lift * (1 - (v / (hw + 0.5)) ** 2 * 0.5).clip(0, 1), m, c * sh[..., None])

    def leaves(self, count, size, cols, relief=0.05):
        """Fallen leaves: pointed ovals with a midrib and veins, lying over each other."""
        for _ in range(count):
            x, y = self.r.random(2) * N
            l = size * (0.5 + 0.9 * self.r.random()); s = (int(l * 1.2) | 1) + 2
            a = self.r.random() * 6.28; asp = 0.32 + 0.25 * self.r.random(); bend = self.r.normal() * 0.25
            yy, xx = (np.mgrid[0:s, 0:s] - s // 2).astype(np.float32)
            u = (xx * np.cos(a) + yy * np.sin(a)) / (l / 2); v = (-xx * np.sin(a) + yy * np.cos(a)) / (l / 2) - bend * (u * u - 0.3)
            prof = asp * np.clip(1 - u * u, 0, 1) ** 0.8 * (1 - 0.35 * u)
            m = np.clip((prof - np.abs(v)) * l * 0.5 + 0.5, 0, 1) * (np.abs(u) < 1)
            c = np.array(cols[self.r.integers(len(cols))], np.float32) * (0.65 + 0.6 * self.r.random())
            rib = np.exp(-(v * l / 2.4) ** 2)
            vein = 0.5 + 0.5 * np.cos((u - np.abs(v) * 1.1) * 22)
            sh = (1 + 0.28 * rib - 0.12 * vein + 0.16 * np.sign(v) * self.r.normal() * 0.6) * (1 - 0.3 * np.clip(np.abs(v) / (prof + 1e-3), 0, 1) ** 3)
            self.shadow(x + 2, y + 2, l * 0.45, 0.16)
            self.put(x, y, relief * (0.6 + 0.8 * np.abs(v) / asp + 0.4 * rib), m, c * sh[..., None])

    def tone(self, t):
        """Multiply the colour by a scalar field or an RGB triple field."""
        self.C *= t[..., None] if t.ndim == 2 else t

    def tint(self, m, col):
        self.C += (self.C * np.array(col, np.float32) - self.C) * np.clip(m, 0, 1)[..., None]

    def done(self, bump, ao=0.35):
        """Colour with crevice darkening, height 0..1, slopes. bump = metres of relief per unit H, over a 3 m tile."""
        occ = self.H - nd.gaussian_filter(self.H, 6, mode='wrap')
        s = occ.std() + 1e-6
        self.C *= (1 + ao * np.clip(occ / s, -2.2, 1.2) * 0.28)[..., None]
        self.C /= self.C.mean((0, 1)).mean()     # keep the map's own brightness; the hue drift is deliberate
        h = self.H; lo, hi = np.percentile(h, [0.5, 99.5]); A = np.clip((h - lo) / (hi - lo + 1e-6), 0, 1)
        h2 = nd.zoom(nd.gaussian_filter(h, 0.7, mode='wrap'), 0.5, order=1, mode='grid-wrap', grid_mode=True)
        px = 3.0 / (N / 2)
        dx = (np.roll(h2, -1, 1) - np.roll(h2, 1, 1)) * bump / (2 * px); dy = (np.roll(h2, -1, 0) - np.roll(h2, 1, 0)) * bump / (2 * px)
        l = np.sqrt(dx * dx + dy * dy + 1)
        return (np.dstack([np.clip(self.C * 0.5, 0, 1), A]), np.dstack([0.5 - 0.5 * dx / l, 0.5 - 0.5 * dy / l, np.full_like(l, 0.5)]))


# ---------------------------------------------------------------- layer recipes
def sand(seed, ripple=0.25, grit=900, pebbles=60, cols=((0.75, 0.62, 0.55), (1.15, 1.1, 1.05), (0.55, 0.45, 0.42), (0.95, 0.75, 0.6)), straw=60):
    L = Layer(seed)
    rp = L.noise(16, 26, 0, (np.pi / 2, 0.32)); rp = np.tanh(rp * 1.1)
    bed = L.noise(2, 12, 1.6)
    L.H += rp * 0.10 * ripple * (0.6 + 0.4 * SMOOTH(-1, 1, bed)) + bed * 0.07 + L.noise(60, 400, 0.6) * 0.02
    L.tone(1 + 0.05 * bed + 0.05 * rp * ripple + 0.07 * L.noise(150, 500, 0.0))
    L.tint(SMOOTH(0.3, 1.6, L.noise(3, 20, 1.2)) * 0.5, (0.86, 0.80, 0.76))
    L.stones(grit, 1.2, 4.5, cols, 0.8)
    L.stones(pebbles, 5, 20, cols, 0.8)
    if straw: L.strokes(straw, 46, 2.2, ((1.25, 1.1, 0.7), (0.7, 0.55, 0.4)), 0.05)
    return L.done(0.085)

def dune(seed, col=(0.86, 0.78, 0.72), waves=(14, 22), amp=1.0, grit=250):
    L = Layer(seed)
    a = L.noise(waves[0], waves[1], 0, (np.pi / 2, 0.22))
    rp = np.tanh(a * 1.3); rp = nd.gaussian_filter1d(rp, 2, axis=0, mode='wrap')
    lee = np.clip(np.roll(rp, 5, 0) - rp, -1, 1)
    L.H += rp * 0.16 * amp + L.noise(2, 8, 1.6) * 0.06 + L.noise(90, 450, 0.4) * 0.012
    L.tone(1 + 0.045 * rp - 0.05 * lee + 0.05 * L.noise(180, 500, 0.0))
    L.tint(SMOOTH(0.1, 0.9, -rp) * 0.35, col)
    if grit: L.stones(grit, 1.0, 3.0, ((0.6, 0.5, 0.45), (1.15, 1.05, 1.0)), 0.6)
    return L.done(0.13)

def cracked(seed, cells=13):
    L = Layer(seed)
    w = (L.noise(2, 9, 1.0) * 0.10 + L.noise(30, 150, 1.0) * 0.012, L.noise(2, 9, 1.0) * 0.10 + L.noise(30, 150, 1.0) * 0.012)
    e, ids = L.voronoi(cells, 0.95, w)
    e2, _ = L.voronoi(cells * 3, 0.95, (w[0] * 2, w[1] * 2))
    rnd = L.r.random(cells * cells).astype(np.float32)[ids]
    gap = SMOOTH(0.006, 0.042, e + L.noise(3, 12, 0.6) * 0.008)
    fine = SMOOTH(0.0, 0.05, e2 + 0.03 * (rnd > 0.55))
    curl = np.exp(-(e / 0.13) ** 2) * 0.22
    L.H += gap * (0.5 + curl + rnd * 0.09) + fine * 0.05 * gap + L.noise(6, 60, 1.3) * 0.02 + L.noise(120, 450, 0.3) * 0.01
    L.tone((0.93 + 0.12 * rnd) * (0.60 + 0.40 * gap) * (0.93 + 0.07 * fine) * (1 + 0.045 * L.noise(100, 450, 0.2)))
    L.tint(SMOOTH(0.4, 1.6, L.noise(2, 12, 1.4)) * 0.6, (1.08, 1.05, 1.0))
    L.stones(120, 1.5, 5, ((0.7, 0.6, 0.5), (1.1, 1.05, 0.95)), 0.5)
    return L.done(0.075)

def track(seed, stones=1500, cols=((0.8, 0.72, 0.66), (1.2, 1.15, 1.1), (0.6, 0.55, 0.5)), big=70, damp=0.0):
    L = Layer(seed)
    bed = L.noise(3, 40, 1.4)
    L.H += bed * 0.08 + L.noise(60, 400, 0.6) * 0.03
    L.tone(1 + 0.07 * bed + 0.08 * L.noise(120, 500, 0.0))
    L.tint(SMOOTH(0.2, 1.5, L.noise(2, 14, 1.3)) * 0.6, (0.82, 0.8, 0.78))
    L.stones(stones, 1.4, 6, cols, 0.8)
    L.stones(big, 7, 17, cols, 0.7)
    if damp: L.tint(SMOOTH(0.2, -1.2, bed) * damp, (0.62, 0.58, 0.55))
    return L.done(0.10)

def snow(seed, sastrugi=0.5, coarse=0):
    L = Layer(seed)
    a = L.noise(4, 11, 0.4, (np.pi / 2 - 0.15, 0.45))
    a = np.where(a > 0, np.abs(a) ** 0.8, -np.abs(a) ** 1.3 * 0.7)
    crust = L.noise(14, 70, 1.3)
    ledge = SMOOTH(0.2, 0.5, a) * sastrugi
    L.H += a * 0.12 * (0.4 + sastrugi) + ledge * 0.10 + crust * 0.012 + L.noise(120, 480, 0.3) * 0.012
    # hollows go blue, crests stay white; loose grains glitter a touch
    L.tint(SMOOTH(0.6, -2.4, a + crust * 0.4) * 0.6, (0.86, 0.92, 0.99))
    L.tone(1 + 0.02 * crust + 0.03 * L.noise(200, 500, 0.0))
    if coarse: L.stones(coarse, 2, 9, ((1.03, 1.03, 1.03), (0.95, 0.98, 1.02)), 0.5)
    return L.done(0.075, 0.12)

def ice(seed, frost=0.4, deep=(0.62, 0.84, 0.98), white=(1.5, 1.28, 1.15)):
    L = Layer(seed)
    cloud = L.noise(2, 14, 1.5)
    L.tint(SMOOTH(-0.6, 1.4, cloud), deep)
    lines = np.zeros((N, N), np.float32)
    for cells, w, k in ((3, 0.006, 1.0), (6, 0.007, 0.7), (13, 0.010, 0.35)):
        e, _ = L.voronoi(cells, 1.0, (L.noise(2, 24, 1.3) * 0.10, L.noise(2, 24, 1.3) * 0.10))
        brk = SMOOTH(-0.7, 0.6, L.noise(2, 9, 1.0))
        lines = np.maximum(lines, np.exp(-(e / (w * cells ** 0.5)) ** 2) * k * brk)
        lines = np.maximum(lines, np.exp(-(e / (w * 7 * cells ** 0.5)) ** 2) * k * 0.28 * brk)     # the fracture plane under the surface
    L.C += lines[..., None] * np.array([0.7, 0.62, 0.55], np.float32) * 0.9
    for _ in range(260):     # trapped bubbles
        x, y = L.r.random(2) * N; rad = 2 + 7 * L.r.random() ** 3; s = int(rad * 2) | 1
        yy, xx = np.mgrid[0:s, 0:s] - s // 2; q = np.hypot(xx, yy) / rad
        L.put(x, y, np.zeros((s, s), np.float32), np.clip(1 - q, 0, 1) * 0.5, np.array([1.5, 1.35, 1.2], np.float32), 0.0)
    fr = SMOOTH(0.3, 1.5, L.noise(3, 60, 1.2)) * frost
    L.C += (np.array(white, np.float32) - L.C) * fr[..., None]
    L.H += fr * 0.35 + L.noise(3, 14, 1.4) * 0.05 + L.noise(40, 200, 0.8) * 0.012 * (1 + fr * 4) - lines * 0.05
    return L.done(0.02, 0.05)

def litter(seed):
    L = Layer(seed)
    b = L.noise(3, 40, 1.4)
    L.H += b * 0.08; L.C[:] = np.array([0.75, 0.56, 0.42]) * (1 + 0.12 * b + 0.1 * L.noise(80, 400, 0.2))[..., None]
    L.strokes(260, 90, 5, ((0.55, 0.42, 0.34), (0.85, 0.62, 0.42)), 0.12, 0.3)
    L.leaves(2600, 44, ((0.95, 0.68, 0.45), (0.78, 0.55, 0.38), (0.58, 0.42, 0.33), (0.70, 0.52, 0.38), (1.1, 0.88, 0.58), (0.62, 0.70, 0.42), (0.85, 0.64, 0.46)), 0.06)
    m = SMOOTH(0.1, 1.0, L.noise(2, 10, 1.3) + 0.35 * L.noise(30, 160, 0.6))
    L.tint(m * 0.6, (0.66, 0.98, 0.52)); L.H += m * 0.05 * (1 + 0.4 * L.noise(80, 300, 0.2))
    L.C *= np.array([0.80, 1.0, 0.86], np.float32)
    L.strokes(1100, 40, 2.4, ((0.55, 0.86, 0.38), (0.78, 1.05, 0.48), (0.45, 0.68, 0.33)), 0.08, 0.9)
    return L.done(0.075, 0.5)

def moss(seed, cols, blades, stones=160, lichen=0.6, snowy=0.0):
    L = Layer(seed)
    b = L.noise(5, 40, 1.2); f = L.noise(60, 330, 0.3)
    L.H += b * 0.10 + f * 0.03
    L.C[:] = (1 + 0.12 * b + 0.13 * f)[..., None]
    L.tint(SMOOTH(0.1, 1.1, L.noise(2, 16, 1.2)), cols[0]); L.tint(SMOOTH(0.2, 1.2, L.noise(3, 20, 1.2)), cols[1])
    L.stones(stones, 3, 22, ((0.85, 0.88, 0.95), (0.65, 0.66, 0.7), (1.05, 1.0, 0.95)), 0.9)
    if lichen: L.C += (np.array([1.35, 1.4, 1.2], np.float32) - L.C) * (SMOOTH(0.9, 1.5, L.noise(24, 90, 0.6)) * lichen)[..., None]
    L.strokes(blades, 44, 2.6, cols[2:], 0.09, 0.9)
    if snowy:
        m = SMOOTH(0.35, -0.55, b + 0.6 * L.noise(3, 14, 1.2) + (L.H - nd.gaussian_filter(L.H, 12, mode='wrap')) * 6) * snowy
        L.C += (np.array([1.9, 1.95, 2.0], np.float32) - L.C) * m[..., None]; L.H += m * 0.12
    return L.done(0.075, 0.45)

def mud(seed):
    L = Layer(seed)
    b = L.noise(3, 26, 1.5)
    L.H += b * 0.12 + L.noise(30, 200, 0.9) * 0.02
    L.C[:] = (1 + 0.10 * b + 0.06 * L.noise(100, 450, 0.1))[..., None]
    L.tint(SMOOTH(0.3, -1.4, b), (0.62, 0.58, 0.52))
    e, _ = L.voronoi(9, 1.0, (L.noise(3, 20, 1) * 0.15, L.noise(3, 20, 1) * 0.15))
    cr = (1 - SMOOTH(0.0, 0.03, e)) * SMOOTH(0.1, 0.9, b)
    L.H -= cr * 0.12; L.tone(1 - 0.35 * cr)
    L.leaves(90, 50, ((0.9, 0.65, 0.4), (0.65, 0.8, 0.4), (0.6, 0.45, 0.35)), 0.05)
    L.stones(260, 1.5, 7, ((0.8, 0.75, 0.7), (1.15, 1.1, 1.0)), 0.6)
    L.strokes(160, 60, 2.6, ((0.6, 0.5, 0.4), (0.85, 0.95, 0.5)), 0.05)
    return L.done(0.09)

def rock(seed, strata=1.0, warm=((1.12, 0.92, 0.8), (0.8, 0.78, 0.8)), streak=0.4, grow=None, crack=1.0):
    """A cliff face, v = up: bedding planes that step in and out, vertical joints, pitting, stains running down."""
    L = Layer(seed)
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / N
    wob = L.noise(2, 9, 1.4) * 0.02 + L.noise(8, 50, 1.2) * 0.005
    v = (yy + wob) % 1.0
    cuts = np.sort(L.r.random(15)); cuts = np.concatenate([[cuts[-1] - 1], cuts, [cuts[0] + 1]])
    k = np.searchsorted(cuts, v) - 1; w = cuts[k + 1] - cuts[k]; t = (v - cuts[k]) / w
    k = k % 15
    out = L.r.random(16)[k]; tone = L.r.random(16)[k]
    ledge = SMOOTH(0, 0.10, t) * SMOOTH(1, 0.72, t)
    e, ids = L.voronoi(9, 1.0, (L.noise(1, 5, 1.0) * 0.16 + L.noise(12, 90, 1.2) * 0.012, L.noise(1, 5, 1.0) * 0.16 + L.noise(12, 90, 1.2) * 0.012), 3)
    e2, _ = L.voronoi(19, 1.0, (L.noise(2, 8, 1.0) * 0.22 + L.noise(25, 120, 1.0) * 0.02, L.noise(2, 8, 1.0) * 0.22 + L.noise(25, 120, 1.0) * 0.02), 9)
    face = L.r.random(27)[ids]
    j = SMOOTH(0.0, 0.05, e + 0.02 * L.noise(4, 40, 0.8) - 0.01); j2 = SMOOTH(0.0, 0.10, e2 + 0.05 * L.noise(4, 40, 0.8) + 0.02)
    rough = L.noise(5, 260, 1.25)
    L.H += strata * (ledge * 0.30 + out * 0.45) + crack * (j * 0.35 + face * 0.42 + j2 * 0.10) + rough * 0.12
    L.C[:] = (0.92 + 0.16 * tone * strata + 0.10 * (face - 0.5) + 0.075 * rough + 0.05 * L.noise(120, 480, 0.1))[..., None]
    L.tint(SMOOTH(0.35, 0.8, tone) * 0.7 * strata, warm[0]); L.tint(SMOOTH(0.4, 0.05, tone) * 0.7 * strata, warm[1])
    L.tone(1 - 0.24 * (1 - j) * crack - 0.09 * (1 - j2) * crack); L.tone(1 - 0.28 * (1 - SMOOTH(0, 0.12, t)) * strata)
    st = nd.gaussian_filter1d(L.noise(12, 120, 0.8, (0.0, 0.5)), 60, axis=0, mode='wrap'); st /= st.std()
    L.tint(SMOOTH(0.6, 1.9, st) * streak, (0.6, 0.55, 0.55))
    if grow:
        up = L.H - np.roll(nd.gaussian_filter(L.H, 5, mode='wrap'), 7, 0)
        m = SMOOTH(0.05, 0.35, up + 0.15 * L.noise(4, 40, 1.0)) * grow[1]
        L.C += (np.array(grow[0], np.float32) - L.C) * m[..., None]
    return L.done(0.42, 0.55)

RECIPES = {
    'desert': lambda: [sand(11), dune(12), cracked(13), track(14), rock(15)],
    'antarctic': lambda: [snow(21, 0.45), snow(22, 1.0), ice(23, 0.35), snow(24, 0.1, 500), rock(25, 0.35, streak=0.2, grow=((2.3, 2.35, 2.5), 0.7))],
    'jungle': lambda: [litter(31), moss(32, ((0.8, 1.0, 0.62), (1.1, 0.92, 0.68), (0.72, 0.98, 0.5), (0.98, 1.18, 0.62), (0.55, 0.78, 0.42)), 3800, 60, 0.0), mud(33),
                       track(34, 900, ((0.7, 0.62, 0.6), (1.25, 1.1, 1.0), (0.95, 0.8, 0.7)), 40, 0.8), rock(35, 0.6, ((1.1, 1.0, 0.9), (0.85, 0.85, 0.85)), 0.7, ((0.55, 0.85, 0.4), 0.6))],
    'tundra': lambda: [moss(41, ((1.12, 0.88, 0.7), (0.74, 0.85, 0.68), (1.2, 1.05, 0.68), (0.95, 0.88, 0.58), (0.75, 0.66, 0.52)), 2300, 190, 0.7), snow(42, 0.35), ice(43, 0.75, (0.66, 0.86, 0.98), (1.24, 1.2, 1.17)),
                       track(44, 2200, ((0.9, 0.92, 0.98), (1.2, 1.2, 1.2), (0.62, 0.62, 0.65)), 150), rock(45, 0.4, ((1.08, 1.0, 0.92), (0.85, 0.88, 0.92)), 0.4, ((1.5, 1.55, 1.3), 0.25))],
}

# ground colours are linear light. The browser game's were bright enough to burn out to white under the noon sun;
# GRADE = (saturation, strength) brings them to what sand, snow and soil actually reflect.
GRADE = {'desert': (1.38, 0.40), 'antarctic': (1.15, 0.47), 'jungle': (0.85, 0.24), 'tundra': (0.95, 0.42)}

def layout(mid):
    NV, CELL = 513, 8.0 * MAP_K
    HALF = 512 * CELL / 2
    raw = open(f'{HERE}/data/{mid}.hgt', 'rb').read(); n = NV * NV
    bio = np.frombuffer(raw[n * 4:n * 5], np.uint8).reshape(NV, NV)
    meta = json.loads(raw[n * 5 + 4:])
    col = np.asarray(Image.open(f'{HERE}/data/{mid}_col.png').convert('RGB')).astype(np.float32) / 255
    # paint out the tracks and the road from the colours round them
    on = nd.binary_dilation(np.isin(bio, (4, 6)), iterations=2)
    idx = nd.distance_transform_edt(on, return_distances=False, return_indices=True)
    fill = col[idx[0], idx[1]]; w = nd.gaussian_filter(on.astype(np.float32), 1.0)[..., None]
    sm = np.dstack([nd.gaussian_filter(fill[..., c], 2.0) for c in range(3)])
    col = col * (1 - np.clip(w * 2, 0, 1)) + sm * np.clip(w * 2, 0, 1)
    sat, k = GRADE[mid]
    lum = col @ np.array([0.3, 0.59, 0.11], np.float32)
    col = (lum[..., None] + (col - lum[..., None]) * sat) * k
    srgb = np.where(col <= 0.0031308, col * 12.92, 1.055 * np.clip(col, 1e-6, 1) ** (1 / 2.4) - 0.055)
    Image.fromarray((np.clip(srgb, 0, 1) * 255 + 0.5).astype(np.uint8)).save(f'{HERE}/data/{mid}_ground.png', optimize=True)

    M = 1024
    yy, xx = (np.mgrid[0:M, 0:M].astype(np.float32) + 0.5) / M * 2 * HALF - HALF
    road = [[-900, -640], [-860, -360], [-640, 20], [-430, 500], [-250, 900], [150, 1150], [800, 1260], [1400, 1230]]
    lines = [([[a * MAP_K, b * MAP_K] for a, b in road], 9.5)] + [([[p[0], p[1]] for p in t], 5.2) for t in meta['trails']]
    best = np.full((M, M), 1e9, np.float32); inside = np.full((M, M), -1e9, np.float32); signed = np.zeros((M, M), np.float32)
    for pts, half in lines:
        # round the corners the way a driver would take them
        P = np.array(pts, np.float64)
        for _ in range(3): P = np.concatenate([P[:1], np.stack([P[:-1] * 0.75 + P[1:] * 0.25, P[:-1] * 0.25 + P[1:] * 0.75], 1).reshape(-1, 2), P[-1:]]) if len(P) < 60 else P
        for a, b in zip(P[:-1], P[1:]):
            R = 34
            i0, i1 = [int(np.clip((f(a[0], b[0]) + s * R + HALF) / (2 * HALF) * M, 0, M)) for f, s in ((min, -1), (max, 1))]
            j0, j1 = [int(np.clip((f(a[1], b[1]) + s * R + HALF) / (2 * HALF) * M, 0, M)) for f, s in ((min, -1), (max, 1))]
            if i1 <= i0 or j1 <= j0: continue
            X, Y = xx[j0:j1, i0:i1], yy[j0:j1, i0:i1]
            ab = b - a; L2 = (ab ** 2).sum() + 1e-9
            t = np.clip(((X - a[0]) * ab[0] + (Y - a[1]) * ab[1]) / L2, 0, 1)
            dx, dy = X - a[0] - ab[0] * t, Y - a[1] - ab[1] * t; d = np.hypot(dx, dy)
            sg = np.sign(ab[0] * dy - ab[1] * dx)
            upd = half - d > inside[j0:j1, i0:i1]
            inside[j0:j1, i0:i1][upd] = (half - d)[upd]; signed[j0:j1, i0:i1][upd] = (d * sg)[upd]
    # rock carries no track (the mesa the camp sits on does): keep them off steep canyon walls and the lake
    up = lambda m, s: np.clip(nd.zoom(nd.gaussian_filter(m.astype(np.float32), s), M / NV, order=1)[:M, :M], 0, 1)
    lake = up(bio == 2, 1.2); alt = up(bio == 3, 2.5)
    inside = inside - 30 * SMOOTH(0.35, 0.75, lake)
    enc = np.dstack([np.clip(inside / 24 + 0.5, 0, 1), np.clip(signed / 24 + 0.5, 0, 1), lake, alt])
    Image.fromarray((enc * 255 + 0.5).astype(np.uint8), 'RGBA').save(f'{HERE}/data/{mid}_mask.png', optimize=True)

def soft_height(a):
    """Height only steers blending: smoothed and cut to 24 levels it packs to a tenth of the size."""
    a = a.copy(); a[..., 3] = np.round(nd.gaussian_filter(a[..., 3], 1.6, mode='wrap') * 23) / 23
    return a

def sheets(mid):
    out = f'{HERE}/textures/ground'; os.makedirs(out, exist_ok=True)
    ls = RECIPES[mid]()
    q8 = lambda a: (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(q8(np.concatenate([soft_height(a) for a, _ in ls])), 'RGBA').save(f'{out}/{mid}_a.webp', quality=80, method=4, exact=True)
    Image.fromarray(q8(np.concatenate([b for _, b in ls])), 'RGB').save(f'{out}/{mid}_n.webp', lossless=True, method=4)

if __name__ == '__main__':
    for mid in sys.argv[1:] or list(RECIPES):
        layout(mid); sheets(mid); print(mid, 'ok')
