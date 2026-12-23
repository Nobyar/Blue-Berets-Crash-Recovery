"""Wall and floor tiles of the four craft's inner chambers: textures/chm_<species>_<wall|floor>.png (colour, roughness in
alpha) and their _n relief, 1024 px, seamless, 2.4 m to a tile. The insectoid floor is the hull's own skin.
python3 godot/tools/chamber_tiles.py [species_part ...]"""
import math, sys
import numpy as np
import gen_hulls as gh
from gen_hulls import Skin, noise, sm, S, cells
GOLD = np.array((0.80, 0.62, 0.28), 'f4')
Y, X = np.mgrid[0:S, 0:S].astype('f4')

def seams(s, xs, ys, w, h, dark):
    for x in xs: s.line([(x, 0), (x, S)], w, h, dark)
    for y in ys: s.line([(0, y), (S, y)], w, h, dark)

def grey_wall():
    """Satin alloy in tall fitted leaves, etched with fine circuits and rows of pin-holes."""
    s = Skin(61); r = s.r; n = 6
    for i in range(n): a = slice(i * S // n, (i + 1) * S // n); s.C[:, a] *= r.uniform(0.97, 1.03); s.R[:, a] = r.uniform(0.24, 0.34)
    seams(s, [i * S / n for i in range(n)], [0, S * 0.62], 2.2, 0.5, 0.45)
    for i in range(n):
        x0 = (i + 0.5) * S / n; k = i % 3
        if k == 0:
            for j in range(26):
                for q in (-1, 0, 1): s.disc(x0 + q * 26, S * 0.10 + j * 26, 5, -0.35, 0.35)
        elif k == 1:
            for q in range(3):
                x = x0 + (q - 1) * 70; y = r.uniform(0.05, 0.3) * S; p = [(x, y), (x, y + 300), (x + 40, y + 340), (x + 40, y + r.uniform(420, 800))]; s.line(p, 1.8, 0.15, 0.62); s.disc(*p[0], 9, 0, 0.55, ring=True); s.disc(*p[-1], 7, -0.2, 0.5)
        else: s.slot(x0 - 60, S * 0.68, 120, S * 0.24, 40, 0.18, 0.90, 5); [s.slot(x0 - 38, S * 0.71 + j * 44, 76, 14, 7, 0.4, 0.4) for j in range(8)]
    s.H += 0.02 * noise(256, 5, octaves=2); s.scratches(30); s.grime(62, 0.08); s.save('chm_grey_wall', 3.0)

def grey_floor():
    """Dark matt deck of small close hexagons with a pale seam."""
    s = Skin(63); q = S / 16; h = S / 18; x1, y1 = X % q - q / 2, Y % (2 * h) - h; x2, y2 = (X + q / 2) % q - q / 2, (Y + h) % (2 * h) - h
    hx = lambda x, y: np.maximum(np.abs(x), np.abs(x) * 0.5 + np.abs(y) * 0.866); d = np.minimum(hx(x1, y1), hx(x2, y2 )); k = sm(q * 0.475, q * 0.445, d); s.H = 0.55 * k; idc = np.where(hx(x1, y1) < hx(x2, y2), np.floor(X / q) * 7 + np.floor(Y / (2 * h)) * 13, np.floor((X / q + 0.5) % 16) * 5 + np.floor((Y / (2 * h) + 0.5) % 9) * 11 + 3).astype(int) % 97
    t = s.r.uniform(0.86, 1.12, 97).astype('f4')[idc]; s.C[:] = (0.72 * (0.42 + 0.58 * k) * t)[..., None]; s.R = 0.75 - 0.35 * k + 0.1 * (t - 1); s.scratches(80, 1.1); s.grime(64, 0.2); s.save('chm_grey_floor', 3.0)

def insectoid_wall():
    """Stretched living membrane: branching veins over a wet, pored skin."""
    s = Skin(65); r = s.r; w = (noise(5, 66) - 0.5) * 120; i, j = ((Y + w) % S).astype(int), ((X - w) % S).astype(int); d, e, ID, _, _ = cells(7, 67, 0.95, 0.7); d2, e2, _, _, _ = cells(30, 68, 0.95); e, ID, e2 = e[i, j], ID[i, j], e2[i, j]; n = noise(20, 69)
    v = sm(16, 3, e); v2 = sm(6, 1, e2); s.H = 0.8 * v + 0.25 * v2 + 0.20 * n + 0.25 * sm(0, 90, e); t = r.uniform(0.86, 1.1, 49).astype('f4')[ID]
    c = 0.72 * t * (0.62 + 0.5 * n) * (1 - 0.18 * v2); s.C = c[..., None] * np.ones(3, 'f4'); s.C += (np.array((0.95, 0.62, 0.80), 'f4') * 0.85 - s.C) * (0.45 * v)[..., None]; s.R = np.clip(0.42 - 0.22 * v + 0.2 * n, 0.12, 1); s.save('chm_insectoid_wall', 2.6)

def reptilian_wall():
    """Riveted war plate: heavy rectangular sheets, stiffening beads, vents, stencilled chevrons, oil and scorch."""
    s = Skin(71); r = s.r
    for x, y, w, h in gh.rows(r, 4, 480, 900, 0.2):
        s.plate(x, y, w, h, 10, 4, 10, 0.7, r.uniform(0.84, 1.08), r.uniform(0.42, 0.6)); q = r.random()
        for a in np.arange(40, w - 20, 74):
            for b in (30, h - 30): s.disc(x + a, y + b, 9, 0.35, 1.0); s.disc(x + a, y + b, 11, 0, 0.62, ring=True)
        if q < 0.35: [s.line([(x + 80, y + h * f), (x + w - 80, y + h * f)], 9, -0.5, 1.04) for f in (0.35, 0.5, 0.65)]
        elif q < 0.6: [s.slot(x + w * 0.3 + i * 40, y + h * 0.28, 20, h * 0.44, 8, 0.8, 0.18) for i in range(int(w * 0.4 // 40))]
        elif q < 0.75: [s.line([(x + w * 0.5 - 90, y + h * 0.5 + 40 - i * 34), (x + w * 0.5, y + h * 0.5 + 84 - i * 34), (x + w * 0.5 + 90, y + h * 0.5 + 40 - i * 34)], 8, 0.05, 1, col=(0.62, 0.30, 0.10)) for i in range(3)]
    for _ in range(34): a = r.normal(0.6, 0.5); L = r.uniform(60, 300); x, y = r.uniform(0, S, 2); s.line([(x, y), (x + math.cos(a) * L, y + math.sin(a) * L)], r.uniform(1.5, 4), 0.2, 1.12, 0.4)
    s.scratches(140); s.grime(72, 0.34, 0.24); s.save('chm_reptilian_wall', 3.0)

def reptilian_floor():
    """Open bar grating in framed panels over the dark of the bilge."""
    s = Skin(73); q = S / 40; a = np.abs(X % q - q / 2) / q; b = np.abs(Y % (q * 4) - q * 2) / q; bar = np.maximum(sm(0.27, 0.20, a), sm(0.22, 0.15, b)); fr = np.zeros((S, S), 'f4')
    for v in (0, S / 2): dx = np.abs((X - v + S / 2) % S - S / 2); dy = np.abs((Y - v + S / 2) % S - S / 2); fr = np.maximum(fr, np.maximum(sm(46, 42, dx), sm(46, 42, dy)))
    k = np.maximum(bar, fr); s.H = 1.2 * k + 0.3 * fr; s.C[:] = (0.05 + 0.75 * k * (0.88 + 0.2 * noise(9, 74)))[..., None]; s.R = 0.9 - 0.45 * k
    for v in (0, S / 2):
        s.line([(v, 0), (v, S)], 2, 0.6, 0.4); s.line([(0, v), (S, v)], 2, 0.6, 0.4)
        for t in np.arange(24, S, 128): [(s.disc(v + p, t, 9, 0.3, 0.9), s.disc(t, v + p, 9, 0.3, 0.9)) for p in (-24, 24)]
    s.scratches(60); s.grime(75, 0.3); s.save('chm_reptilian_floor', 2.4)

def nordic_wall():
    """Porcelain with a slow pearl flow in it and hairline gold threads."""
    s = Skin(81); n = noise(4, 82, octaves=5); f = np.sin((n * 9 + X / S * math.tau * 2) ) * 0.5 + 0.5; s.C = (0.74 + 0.05 * f)[..., None] * np.array((1, 0.985, 0.955), 'f4'); s.R = 0.16 + 0.12 * f
    for k in range(4):   # threads: long slow waves that close on themselves
        x0 = (k + 0.5) * S / 4; xs = lambda y, p, a: x0 + a * np.sin(y / S * math.tau * p[0] + p[1]); ys = np.linspace(0, S, 90)
        for m in range(3): p = (s.r.integers(1, 3), s.r.uniform(0, 6.3)); s.line(list(zip(xs(ys, p, 60), ys)), 1.5, 0.05, 1, 0.2, col=GOLD)
    s.H += 0.03 * noise(8, 83); s.save('chm_nordic_wall', 2.0)

def nordic_floor():
    """Dark polished stone, clouded and veined, cut in large lozenges with gold let into the joints."""
    s = Skin(85); n = noise(5, 86, octaves=7); m = noise(9, 87, octaves=6); vein = sm(0.035, 0.0, np.abs(n - 0.5)) + 0.6 * sm(0.02, 0.0, np.abs(m - 0.47)); s.C = (0.40 + 0.34 * (noise(3, 88, octaves=6) - 0.4))[..., None] * np.array((1.0, 0.96, 0.90), 'f4'); s.C += (np.array((0.95, 0.88, 0.74), 'f4') - s.C) * (0.42 * np.clip(vein, 0, 1))[..., None]; s.R = 0.10 + 0.12 * m
    for k in range(3):
        for q in range(-3, 6): x = q * S / 3; s.line([(x, 0), (x + S, S)], 3.4, -0.04, 1, 0.2, col=GOLD) if k == 0 else None; s.line([(x + S, 0), (x, S)], 3.4, -0.04, 1, 0.2, col=GOLD) if k == 0 else None
    s.save('chm_nordic_floor', 2.0)

ALL = [grey_wall, grey_floor, insectoid_wall, reptilian_wall, reptilian_floor, nordic_wall, nordic_floor]
if __name__ == '__main__':
    for f in ([globals()[a] for a in sys.argv[1:]] or ALL): f()
