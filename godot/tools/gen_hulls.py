"""Hull skins for the four craft: textures/hull_<species>.png (colour, roughness in alpha) and hull_<species>_n.png
(relief), 1024 px and seamless, plus the fine close-up tiles hulldet_<metal|chitin>{,_n}.png that craft.gd lays over
them, 1 m to a tile, so the skin still has something to show at arm's length. Everything is drawn from distance fields at
twice the size and scaled down. python3 godot/tools/gen_hulls.py [species ...]"""
import math, os, sys
import numpy as np
from PIL import Image
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'textures'); S = 2048
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

def noise(f, seed, s=S, octaves=4):
    """Seamless value noise in 0..1, f cells across."""
    r = np.random.default_rng(seed); o = np.zeros((s, s), 'f4'); amp = 1; tot = 0
    for k in range(octaves):
        n = f * 2 ** k
        if n > s // 2: break
        g = r.random((n, n), 'f4'); x = np.arange(s) * n / s; i = x.astype(int); t = (x - i).astype('f4'); t = t * t * (3 - 2 * t); j = (i + 1) % n
        a = g[i][:, i] * (1 - t) + g[i][:, j] * t; b = g[j][:, i] * (1 - t) + g[j][:, j] * t; o += amp * (a * (1 - t[:, None]) + b * t[:, None]); tot += amp; amp *= 0.5
    return o / tot

class Skin:
    def __init__(s, seed): s.H = np.zeros((S, S), 'f4'); s.C = np.ones((S, S, 3), 'f4') * 0.72; s.R = np.full((S, S), 0.45, 'f4'); s.r = np.random.default_rng(seed)
    def win(s, x0, y0, w, h, pad=0):
        """Index grid of a window that wraps round the tile, with local coordinates from its centre."""
        X = np.arange(int(x0) - pad, int(x0 + w) + pad); Y = np.arange(int(y0) - pad, int(y0 + h) + pad); return np.ix_(Y % S, X % S), (X - x0 - w / 2)[None].astype('f4'), (Y - y0 - h / 2)[:, None].astype('f4')
    @staticmethod
    def rrect(x, y, hw, hh, r): qx, qy = np.abs(x) - hw + r, np.abs(y) - hh + r; return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r   # < 0 inside
    def slot(s, x0, y0, w, h, r, depth, dark, edge=3):
        W, x, y = s.win(x0, y0, w, h, 6); d = s.rrect(x, y, w / 2, h / 2, r); k = sm(edge, -edge, d); s.H[W] -= depth * k; s.C[W] *= (1 - (1 - dark) * k)[..., None]; s.R[W] += (0.85 - s.R[W]) * k * (1 - dark)
    def disc(s, cx, cy, r, h, dark=1.0, ring=False):
        p = int(r + 6); W, x, y = s.win(cx - p, cy - p, 2 * p, 2 * p); d = np.hypot(x, y) - r; k = sm(2.5, -2.5, np.abs(d) - 2) if ring else sm(2.5, -2.5, d); s.H[W] += h * k; s.C[W] *= (1 - (1 - dark) * k)[..., None]
    def line(s, pts, w, h, dark, rough=None, col=None):
        """Engraved (or raised) line through points."""
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            x0, x1, y0, y1 = min(ax, bx) - w - 4, max(ax, bx) + w + 4, min(ay, by) - w - 4, max(ay, by) + w + 4; X = np.arange(int(x0), int(x1) + 1); Y = np.arange(int(y0), int(y1) + 1); W = np.ix_(Y % S, X % S); x, y = X[None] - ax, Y[:, None] - ay; dx, dy = bx - ax, by - ay; L = dx * dx + dy * dy + 1e-6; t = np.clip((x * dx + y * dy) / L, 0, 1); d = np.hypot(x - t * dx, y - t * dy); k = sm(w + 1.5, w - 1.5, d).astype('f4')
            s.H[W] = np.minimum(s.H[W], s.H[W] - h * k) if h > 0 else s.H[W] - h * k
            if col is not None: s.C[W] += (np.array(col, 'f4') - s.C[W]) * k[..., None]
            else: s.C[W] *= (1 - (1 - dark) * k)[..., None]
            if rough is not None: s.R[W] += (rough - s.R[W]) * k
    def plate(s, x0, y0, w, h, r, gap, bevel, lift, tone, rough, tint=(0, 0, 0)):
        W, x, y = s.win(x0, y0, w, h); d = s.rrect(x, y, w / 2 - gap, h / 2 - gap, r); k = sm(1.5, -bevel, d); s.H[W] = k * lift + 0.02 * (d < -bevel); m = sm(1.5, -1.5, d)[..., None]; e = sm(-bevel - 5, -2, d) * (d < 0)   # worn bright edge
        s.C[W] = (0.72 * tone * (1 + np.array(tint, 'f4')) * (1 + 0.10 * e[..., None])) * m + 0.26 * (1 - m); s.R[W] = rough * m[..., 0] + 0.9 * (1 - m[..., 0])
    def scratches(s, n, k=1.08):
        for _ in range(n): a = s.r.uniform(0, math.tau); L = s.r.uniform(30, 300); x, y = s.r.uniform(0, S, 2); s.line([(x, y), (x + math.cos(a) * L, y + math.sin(a) * L)], 0.8, 0.02, k, 0.7)
    def grime(s, seed, amt, streak=0.0):
        n = noise(6, seed); f = noise(48, seed + 1); g = sm(0.45, 0.8, n) * (0.5 + 0.5 * f); s.C *= (1 - amt * g)[..., None]; s.R = np.clip(s.R + 0.22 * g + 0.06 * (f - 0.5), 0.08, 1)
        if streak:
            t = noise(128, seed + 2, octaves=1)[0]; q = noise(5, seed + 3); s.C *= (1 - streak * sm(0.6, 0.95, np.tile(t, (S, 1))) * sm(0.4, 0.75, q))[..., None]
        s.C *= (0.97 + 0.06 * noise(256, seed + 4, octaves=2))[..., None]
    def save(s, name, relief):
        T = S // 2; down = lambda a: a.reshape(T, 2, T, 2, -1).mean((1, 3)); H = s.H
        dx = (np.roll(H, -1, 1) - np.roll(H, 1, 1)) * relief; dy = (np.roll(H, -1, 0) - np.roll(H, 1, 0)) * relief; N = np.stack([-dx, dy, np.ones_like(H)], -1); N = down(N); N /= np.linalg.norm(N, axis=-1, keepdims=True)
        a = np.concatenate([np.clip(down(s.C), 0, 1), np.clip(down(s.R[..., None]), 0, 1)], -1); Image.fromarray((a * 255 + 0.5).astype('u1')).save(f'{OUT}/{name}.png'); Image.fromarray(((N * 0.5 + 0.5) * 255 + 0.5).astype('u1')).save(f'{OUT}/{name}_n.png'); print(name, a.mean((0, 1)).round(3))

def rows(r, n, lo, hi, jitter=0.0):
    """Cut the tile into n courses, each cut into plates lo..hi long, every course shifted against the last."""
    e = np.cumsum(r.uniform(1 - jitter, 1 + jitter, n)); e = np.r_[0, e / e[-1]] * S; out = []
    for a, b in zip(e, e[1:]):
        x = [0.0]
        while x[-1] < S - lo * 1.5: x.append(x[-1] + r.uniform(lo, hi))
        x = np.array(x) * S / (x[-1] + r.uniform(lo, hi)); off = r.uniform(0, S)
        for c, d in zip(x, np.r_[x[1:], S]): out.append((round(c + off), round(a), round(d - c), round(b - a)))
    return out

def grey():
    """Close-fitted alloy: long rounded plates in shifted courses, hairline seams, etched circuits, slim cooling slots."""
    s = Skin(5); r = s.r
    for x, y, w, h in rows(r, 6, 520, 1300, 0.3):
        t = r.uniform(0.93, 1.05); c = r.uniform(-0.010, 0.010); s.plate(x, y, w, h, 22, 3.0, 9, 0.5, t, r.uniform(0.26, 0.42), (c, 0, -c)); q = r.random()
        if q < 0.30 and w > 380:   # a recessed service bay with slim slots
            ww, hh = w * r.uniform(0.35, 0.55), h * 0.56; xx, yy = x + w * 0.12, y + h * 0.22; s.slot(xx, yy, ww, hh, 18, 0.22, 0.93, 4); n = int(ww // 34)
            for i in range(n): s.slot(xx + 16 + i * (ww - 24) / n, yy + 16, 13, hh - 32, 6.5, 0.45, 0.30)
        elif q < 0.62:   # etched traces running along the plate with nodes
            for k in range(r.integers(2, 5)):
                yy = y + h * r.uniform(0.2, 0.8); xx = x + w * r.uniform(0.06, 0.3); L = w * r.uniform(0.3, 0.6); d = r.choice((-1, 1)) * h * 0.12; p = [(xx, yy), (xx + L * 0.4, yy), (xx + L * 0.4 + abs(d), yy + d), (xx + L, yy + d)]; s.line(p, 1.6, 0.12, 0.72); s.disc(*p[0], 7, -0.12, 0.7); s.disc(*p[-1], 9, 0.0, 0.62, ring=True)
        elif q < 0.74: rr = min(h * 0.30, 90); cx, cy = x + w * r.uniform(0.3, 0.7), y + h / 2; s.disc(cx, cy, rr, 0.10, 1.03); s.disc(cx, cy, rr, -0.25, 0.45, ring=True); s.disc(cx, cy, rr * 0.55, -0.15, 0.7, ring=True); [s.disc(cx + rr * 0.78 * math.cos(a), cy + rr * 0.78 * math.sin(a), 5, -0.2, 0.5) for a in np.arange(6) * math.tau / 6]
        if r.random() < 0.5:
            for cx in (x + 24, x + w - 24):
                for cy in (y + 24, y + h - 24): s.disc(cx, cy, 5.5, -0.16, 0.62)
    s.scratches(70); s.grime(31, 0.16, 0.10); s.save('hull_grey', 3.2)

def reptilian():
    """War plate: thick overlapping hexagonal armour with cut corners, bolts, weld beads, gouges and scorch."""
    s = Skin(9); r = s.r; nx, ny = 5, 8; pw, ph = S / nx, S / ny; Y, X = np.mgrid[0:S, 0:S].astype('f4'); best = np.full((S, S), 1e9, 'f4'); tone = np.zeros((S, S), 'f4'); ro = np.zeros((S, S), 'f4'); cx_, cy_ = [], []
    for j in range(ny):
        for i in range(nx):
            cx, cy = (i + 0.5 + 0.5 * (j % 2)) * pw, (j + 0.5) * ph; x = (X - cx + S / 2) % S - S / 2; y = (Y - cy + S / 2) % S - S / 2; ax, ay = np.abs(x), np.abs(y)
            d = np.maximum(ax * 0.866 + ay * 0.90 - pw * 0.52, np.maximum(ax - pw * 0.5, ay - ph * 0.62)); m = d < best; best = np.where(m, d, best); tone[m] = r.uniform(0.88, 1.08); ro[m] = r.uniform(0.38, 0.56); cx_.append(cx); cy_.append(cy)
    lo = best.min(); srt = np.full((S, S), 1e9, 'f4')   # distance to the seam: gap between the nearest plate and the next
    d2 = np.full((S, S), 1e9, 'f4'); d1 = np.full((S, S), 1e9, 'f4')
    for cx, cy in zip(cx_, cy_):
        x = (X - cx + S / 2) % S - S / 2; y = (Y - cy + S / 2) % S - S / 2; ax, ay = np.abs(x), np.abs(y); d = np.maximum(ax * 0.866 + ay * 0.90 - pw * 0.52, np.maximum(ax - pw * 0.5, ay - ph * 0.62)); d2 = np.minimum(d2, np.maximum(d1, d)); d1 = np.minimum(d1, d)
    e = d2 - d1; k = sm(2, 6, e); s.H = 0.7 * sm(4, 30, e) + 0.10 * sm(44, 48, e); s.C = (0.27 + (0.72 * tone * (1 + 0.12 * sm(30, 12, e) * sm(6, 12, e)) - 0.27) * k)[..., None] * np.ones(3, 'f4'); s.R = 0.9 + (ro - 0.9) * k
    for cx, cy in zip(cx_, cy_):
        for a, b in ((-0.30, 0), (0.30, 0), (-0.13, -0.36), (0.13, -0.36), (-0.13, 0.36), (0.13, 0.36)): x, y = cx + a * pw, cy + b * ph; s.disc(x, y, 13, 0.10, 0.92); s.disc(x, y, 13, -0.14, 0.6, ring=True); s.disc(x, y, 6, -0.16, 0.6)
        q = r.random()
        if q < 0.22: [s.slot(cx - 74 + i * 30, cy - 44, 17, 88, 5, 0.5, 0.22) for i in range(5)]
        elif q < 0.42: [s.line([(cx - 70, cy + 22 - i * 22), (cx, cy + 46 - i * 22), (cx + 70, cy + 22 - i * 22)], 4.5, 0.16, 0.66) for i in range(3)]   # clan chevrons
    for _ in range(26):   # gouges with bright torn lips
        a = r.normal(0.5, 0.35); L = r.uniform(60, 260); x, y = r.uniform(0, S, 2); p = [(x + math.cos(a) * L * t + r.uniform(-3, 3), y + math.sin(a) * L * t + r.uniform(-3, 3)) for t in (0, 0.35, 0.7, 1)]; s.line(p, r.uniform(2, 5), 0.25, 1.0, 0.5); s.line([(u + 4, v - 4) for u, v in p], 1.2, -0.06, 1.18, 0.35)
    for _ in range(9): x, y = r.uniform(0, S, 2); rr = r.uniform(60, 150); W, u, v = s.win(x - rr, y - rr, 2 * rr, 2 * rr); g = sm(rr, 0, np.hypot(u, v) * (0.8 + 0.5 * noise(16, 77)[W])); s.C[W] *= (1 - 0.5 * g)[..., None]; s.R[W] += 0.3 * g
    s.scratches(160); s.grime(41, 0.24, 0.16); s.save('hull_reptilian', 3.0)

def cells(n, seed, power=0.9, sy=1.0):
    """Seamless cellular pattern on a jittered n x n grid: nearest distance, seam distance, cell number, vector to its centre."""
    r = np.random.default_rng(seed); cs = S / n; P = (np.stack(np.meshgrid(np.arange(n), np.arange(n)), -1) + 0.5 + (r.random((n, n, 2)) - 0.5) * power) * cs; Y, X = np.mgrid[0:S, 0:S].astype('f4'); gi, gj = (X / cs).astype(int), (Y / cs).astype(int); d1 = np.full((S, S), 1e9, 'f4'); ID = np.zeros((S, S), int); VX = np.zeros((S, S), 'f4'); VY = np.zeros((S, S), 'f4'); cand = []
    for b in (-2, -1, 0, 1, 2):
        for a in (-2, -1, 0, 1, 2):
            i, j = gi + a, gj + b; q = P[j % n, i % n]; x = X - q[..., 0] - ((i - i % n) * cs); y = (Y - q[..., 1] - ((j - j % n) * cs)) * sy; d = np.hypot(x, y).astype('f4'); m = d < d1; ID[m] = ((j % n) * n + i % n)[m]; VX[m] = x[m]; VY[m] = y[m]; d1 = np.minimum(d1, d); cand.append((x.astype('f4'), y.astype('f4')))
    e = np.full((S, S), 1e9, 'f4')   # true distance to the border between the two nearest cells
    for x, y in cand: nx, ny = x - VX, y - VY; L = np.hypot(nx, ny); e = np.minimum(e, np.where(L > 1, ((x + VX) * nx + (y + VY) * ny) / 2 / np.maximum(L, 1), 1e9))
    return d1, e, ID, VX, VY

def nordic():
    """Porcelain and gold: broad flowing shells with soft edges, fine inlay following every seam, engraved sun rings."""
    s = Skin(21); r = s.r; wx = np.round((noise(3, 5, octaves=1) - 0.5) * 150).astype(int); wy = np.round((noise(3, 6, octaves=1) - 0.5) * 150).astype(int); d, e, ID, VX, VY = cells(5, 3, 0.75, 1.25); Y, X = np.mgrid[0:S, 0:S]; W = ((Y + wy) % S, (X + wx) % S); e, ID, d = e[W], ID[W], d[W]
    t = r.uniform(0.985, 1.045, 25).astype('f4')[ID]; s.H = 0.55 * sm(0, 34, e); s.C = (0.76 * t * (0.62 + 0.38 * sm(1, 5, e)))[..., None] * np.array((1.0, 0.995, 0.98), 'f4'); s.R = 0.22 + 0.5 * sm(5, 1, e) + 0.10 * r.random(25).astype('f4')[ID]
    g = sm(24, 21, np.abs(e - 40) + 18) ; g = sm(4.5, 2.5, np.abs(e - 42)); s.C += (np.array((0.86, 0.66, 0.27), 'f4') - s.C) * g[..., None]; s.R += (0.24 - s.R) * g; s.H += 0.07 * g; g = sm(2.4, 0.8, np.abs(e - 56)); s.C *= (1 - 0.22 * g)[..., None]; s.H -= 0.08 * g
    for k in range(25):   # an engraved emblem at the heart of some shells
        if r.random() > 0.45: continue
        m = ID == k; rr = r.uniform(48, 78); ring = sm(2.6, 0.8, np.abs(d - rr)) + sm(2.0, 0.6, np.abs(d - rr * 0.62)); a = np.arctan2(VY, VX)[W]; ray = sm(0.10, 0.03, np.abs(((a * 12 / math.tau) % 1) - 0.5) * (d / rr)) * (d > rr * 1.12) * (d < rr * 1.38); q = np.clip((ring + ray) * m, 0, 1); s.C += (np.array((0.80, 0.62, 0.28), 'f4') - s.C) * (q * 0.85)[..., None]; s.H -= 0.08 * q
    s.grime(51, 0.07, 0.05); s.save('hull_nordic', 2.6)

def insectoid():
    """Living armour: domed scales with growth rings, a keel, pores and wet veins running between them."""
    s = Skin(33); r = s.r; d, e, ID, VX, VY = cells(11, 8, 0.85, 1.35); d2, e2, _, _, _ = cells(64, 9, 0.9); rnd = r.random(121).astype('f4'); n = noise(24, 12); t = 0.80 + 0.34 * rnd[ID]
    dome = 1 - np.clip(d / 135, 0, 1) ** 2; rings = np.sin(e * 0.30 + n * 5) * sm(46, 12, e); keel = sm(9, 0, np.abs(VX + 10 * np.sin(VY * 0.05))) * sm(6, 40, e); pores = sm(8, 4, d2) * (rnd[(ID * 7) % 121] > 0.35) * sm(10, 26, e)
    s.H = 0.75 * sm(0, 26, e) + 0.55 * dome + 0.045 * rings + 0.14 * keel - 0.16 * pores; v = sm(7, 2, e); c = 0.70 * t * (0.45 + 0.55 * sm(0, 22, e)) * (1 + 0.07 * rings + 0.16 * keel) * (1 - 0.4 * pores) * (0.82 + 0.36 * n)
    s.C = c[..., None] * (1 + (rnd[(ID * 3) % 121] - 0.5)[..., None] * np.array((0.35, 0.05, 0.30), 'f4')); s.C += (np.array((0.62, 0.80, 0.34), 'f4') * 0.8 - s.C) * (v * 0.35)[..., None]; s.R = np.clip(0.30 + 0.25 * n + 0.30 * pores - 0.14 * v + 0.12 * (1 - dome), 0.1, 1)
    s.save('hull_insectoid', 2.4)

def details():
    global S
    S = 1024   # saved at 512
    s = Skin(3); n = noise(256, 1, S, 2); st = np.repeat(noise(256, 2, S, 2)[:, :1], S, 1) * 0.6 + noise(32, 3, S) * 0.4; s.C[:] = (0.72 * (0.93 + 0.08 * n + 0.07 * st))[..., None]; s.R[:] = 0.5; s.H = 0.05 * n + 0.10 * st; s.C /= 0.72 * 1.0
    r = s.r; s.C *= 0.80
    for _ in range(70): x, y = r.uniform(0, S, 2); s.disc(x, y, r.uniform(1.5, 4), -0.12, 0.80)
    for _ in range(46): a = r.uniform(0, math.tau); L = r.uniform(30, 260); x, y = r.uniform(0, S, 2); s.line([(x, y), (x + math.cos(a) * L, y + math.sin(a) * L)], r.uniform(0.6, 1.4), 0.08, r.choice((0.86, 1.12)))
    s.save('hulldet_metal', 5.0)
    s = Skin(4); d, e, ID, VX, VY = cells(26, 5, 0.9); n = noise(64, 7, S); s.H = 0.35 * sm(0, 9, e) + 0.12 * n; s.C[:] = (0.80 * (0.72 + 0.28 * sm(0, 7, e)) * (0.88 + 0.24 * n))[..., None]; s.save('hulldet_chitin', 4.0)

if __name__ == '__main__':
    for f in ([globals()[a] for a in sys.argv[1:]] or [grey, reptilian, nordic, insectoid, details]): f()
