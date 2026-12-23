"""The one-off places for detail_world.py: gas station, old bunkers and radar, the camp's motor pool and stores, and the
far outbuildings of each map. Every function finds its boxes by size (as 02_world.js and 02x_buildings.js made them),
marks them used and models the real thing in the same spot. Numbers are metres in the found part's own frame."""
import math
import numpy as np
from meshkit import *
GALV = (0.55, 0.56, 0.56); TIMBER = (0.42, 0.35, 0.27); RUST = (0.36, 0.22, 0.14); BLACK = (0.10, 0.10, 0.105); IRON = (0.24, 0.24, 0.245); GLASS = (0.10, 0.125, 0.14); WHITE = (0.80, 0.80, 0.77)
CONC = (0.55, 0.54, 0.50); OLIVE = (0.27, 0.31, 0.21); RED = (0.62, 0.17, 0.12); YELLOW = (0.70, 0.52, 0.13); TYRE = (0.105, 0.105, 0.105)

def col(it): return srgb(np.array(it.mat.get('pbrMetallicRoughness', {}).get('baseColorFactor', (1, 1, 1, 1))[:3]))
def round_(d, h): return lambda i: not i.box and i.tris > 8 and abs(i.size[1] - h) < 0.03 and abs(max(i.size[0], i.size[2]) - d) < 0.05
def bolts(w, M, pts, r=0.018, axis='z', c=IRON):
    for p in pts: w.add(cyl(r, 0.02, 6, axis, 0), 'steel', c, M @ T(*p), split=0)
def ladder(w, M, h, width=0.42, step=0.3, c=GALV):
    """Rungs and stiles in the x/y plane of M, foot at the origin."""
    for sx in (-1, 1): w.add(tube([(sx * width / 2, 0, 0), (sx * width / 2, h, 0)], 0.022, 6), 'steel', c, M, split=2)
    for y in np.arange(step, h - 0.05, step): w.add(tube([(-width / 2, y, 0), (width / 2, y, 0)], 0.014, 5), 'steel', c, M, split=0)
def tyre(w, M, R_=0.51, W_=0.26):
    """Tyre lying flat (axis y) with a rounded tread and an open middle."""
    r = R_ * 0.56; h = W_ / 2; w.add(lathe([(r, -h * 0.7), (R_ * 0.86, -h), (R_ * 0.97, -h * 0.72), (R_, -h * 0.35), (R_, h * 0.35), (R_ * 0.97, h * 0.72), (R_ * 0.86, h), (r, h * 0.7)], 26, 'y', close=True), 'rubber', TYRE, M, split=0)
    for k in range(26): a = k * 360 / 26; w.add(rbox((0.02, W_ * 0.62, 0.05), 0), 'rubber', TYRE, M @ R('y', a) @ T(R_, 0, 0) @ R('x', 16 if k % 2 else -16), split=0)
def drum(w, M, c, r=0.29, h=0.88):
    g = h / 2; p = [(0, -g + 0.02), (r - 0.025, -g + 0.02), (r - 0.02, -g), (r, -g), (r, -g + 0.02), (r - 0.008, -g + 0.03)]
    for y in (-g * 0.33, g * 0.33): p += [(r - 0.008, y - 0.022), (r + 0.007, y - 0.008), (r + 0.007, y + 0.008), (r - 0.008, y + 0.022)]
    p += [(r - 0.008, g - 0.03), (r, g - 0.02), (r, g), (r - 0.02, g), (r - 0.025, g - 0.02), (0, g - 0.02)]
    w.add(lathe(p, 22, 'y'), 'paint', c, M, split=0.6); w.add(cyl(0.035, 0.02, 10), 'steel', GALV, M @ T(r * 0.62, g - 0.012, 0), split=0); w.add(cyl(0.018, 0.02, 8), 'steel', GALV, M @ T(-r * 0.62, g - 0.012, 0), split=0)
def container(w, M, c, size):
    """ISO box: corrugated sides, corner posts and castings, doors with lock rods at the +x end."""
    L, H, D = size
    for sz in (-1, 1):
        n = int(L / 0.28); q = (L - 0.3) / n; pr = []
        for i in range(n): x = -L / 2 + 0.15 + i * q; pr += [(x, -0.015), (x + q * 0.35, -0.015), (x + q * 0.5, 0.02), (x + q * 0.85, 0.02)]
        pr.append((L / 2 - 0.15, -0.015)); w.add(loft([[(x, H / 2 - 0.1, z) for x, z in pr], [(x, -H / 2 + 0.12, z) for x, z in pr]]), 'paint', c, M @ R('y', 0 if sz > 0 else 180) @ T(0, 0, D / 2 - 0.02), split=1.0, angle=25)
        for y, t in ((H / 2 - 0.05, 0.1), (-H / 2 + 0.08, 0.16)): w.add(rbox((L, t, 0.08), 0.01), 'paint', np.array(c) * 0.9, M @ T(0, y, sz * (D / 2 - 0.03)), split=1.2)
        for sx in (-1, 1):
            w.add(rbox((0.15, H, 0.13), 0.012), 'paint', np.array(c) * 0.9, M @ T(sx * (L / 2 - 0.07), 0, sz * (D / 2 - 0.055)), split=0.9)
            for sy in (-1, 1): w.add(rbox((0.19, 0.13, 0.18), 0.012), 'steel', IRON, M @ T(sx * (L / 2 - 0.09), sy * (H / 2 - 0.06), sz * (D / 2 - 0.08)), split=0)
    w.add(rbox((L - 0.1, H - 0.16, D - 0.16), 0), 'paint', np.array(c) * 0.8, M, split=1.2); w.corrugated(M @ T(0, H / 2 - 0.05, 0), L - 0.2, D - 0.1, np.array(c) * 0.95, pitch=0.28, amp=0.016)
    for sz in (-1, 1):
        w.add(rbox((0.05, H - 0.3, D / 2 - 0.16), 0.01), 'paint', c, M @ T(L / 2 - 0.02, 0, sz * (D / 4 - 0.02)), split=0.9)
        for z in (0.24, 0.72):
            w.add(tube([(L / 2 + 0.03, -H / 2 + 0.12, sz * z), (L / 2 + 0.03, H / 2 - 0.1, sz * z)], 0.018, 6), 'steel', GALV, M, split=1.2); w.add(rbox((0.03, 0.05, 0.36), 0.006), 'steel', GALV, M @ T(L / 2 + 0.06, -0.15 + 0.06 * sz, sz * z - 0.12 * sz), split=0)
            for y in (-0.8, -0.2, 0.5, 0.95): w.add(rbox((0.05, 0.05, 0.10), 0), 'steel', IRON, M @ T(L / 2 + 0.02, y, sz * z), split=0)
    w.add(rbox((0.03, H - 0.3, 0.03), 0), 'rubber', BLACK, M @ T(L / 2 + 0.005, 0, 0), split=0)
def tank(w, M, r, h, c, seams=3):
    """Upright steel tank, foot at y = 0: plate seams, domed lid with rim rail, hatch, ladder, valve."""
    w.add(lathe([(0, 0.03), (r, 0.03), (r, h - 0.06), (r + 0.04, h - 0.05), (r + 0.04, h), (r * 0.96, h + 0.02), (r * 0.5, h + r * 0.10), (0, h + r * 0.13)], 40, 'y'), 'paint', c, M, split=0.9, angle=35); w.add(cyl(r + 0.16, 0.16, 32, b=0.03), 'concrete', CONC, M @ T(0, 0.02, 0), split=0.8)
    for k in range(1, seams + 1): w.add(ring(r + 0.004, 0.012, 40, 4), 'paint', np.array(c) * 0.9, M @ T(0, h * k / (seams + 1), 0), split=0)
    for k in range(10): a = k * 36; w.add(rbox((0.016, h / (seams + 1), 0.02), 0), 'paint', np.array(c) * 0.9, M @ R('y', a + 18 * (k % 2)) @ T(r + 0.002, h * ((k % (seams + 1)) + 0.5) / (seams + 1), 0), split=0)
    w.add(cyl(0.26, 0.12, 16), 'steel', IRON, M @ T(r * 0.4, h + r * 0.11 + 0.03, r * 0.2), split=0); ladder(w, M @ R('y', 160) @ T(0, 0.1, r + 0.12), h + 0.35)
    w.add(cyl(0.09, 0.34, 12, 'z'), 'steel', RUST, M @ T(0, 0.42, r + 0.1), split=0); w.add(cyl(0.15, 0.03, 14, 'z'), 'steel', RUST, M @ T(0, 0.42, r + 0.27), split=0); w.add(ring(0.12, 0.012, 16, 5, 'y'), 'steel', RED, M @ T(0, 0.72, r + 0.12), split=0); w.add(tube([(0, 0.45, r + 0.12), (0, 0.72, r + 0.12)], 0.015, 6), 'steel', IRON, M, split=0)
def crate(w, M, s, c, seed):
    """Plank crate s = (x, y, z) centred on M: boards, corner battens, diagonal braces, nail heads, rope handles."""
    r = np.random.default_rng(seed); X, Y, Z = s; b = max(0.05, Y * 0.09); w.add(rbox((X - 0.04, Y - 0.04, Z - 0.04), 0), 'wood', np.array(c) * 0.45, M, split=0)
    n = max(3, int(round(Y / 0.15)))
    for F, L in ((T(0, 0, Z / 2), X), (T(0, 0, -Z / 2) @ R('y', 180), X), (T(X / 2, 0, 0) @ R('y', 90), Z), (T(-X / 2, 0, 0) @ R('y', -90), Z)):
        for i in range(n): w.add(rbox((L - 0.02, Y / n - 0.008, 0.02), 0), 'wood', np.array(c) * r.uniform(0.8, 1.18), M @ F @ T(0, -Y / 2 + (i + 0.5) * Y / n, -0.012), split=0)
        for sx in (-1, 1): w.add(rbox((b, Y, 0.024), 0.004), 'wood', np.array(c) * 0.85, M @ F @ T(sx * (L / 2 - b / 2 + 0.01), 0, 0.01), split=0)
        for sy in (-1, 1): w.add(rbox((L - 2 * b, b, 0.022), 0.004), 'wood', np.array(c) * 0.9, M @ F @ T(0, sy * (Y / 2 - b / 2), 0.01), split=0)
        w.add(rbox((math.hypot(L - 2 * b, Y - 2 * b), b * 0.9, 0.02), 0), 'wood', np.array(c) * 0.88, M @ F @ T(0, 0, 0.008) @ R('z', math.degrees(math.atan2(Y - 2 * b, L - 2 * b))), split=0)
    m = max(3, int(round(Z / 0.16)))
    for i in range(m): w.add(rbox((X + 0.02, 0.022, Z / m - 0.008), 0), 'wood', np.array(c) * r.uniform(0.8, 1.18), M @ T(0, Y / 2, -Z / 2 + (i + 0.5) * Z / m), split=0)
def lattice(w, M, legs, h, y0=0.0, step=2.4, r=0.022, c=GALV):
    """X-braced panels between legs given as [(x0, z0, x1, z1)] foot and head positions."""
    at = lambda i, y: np.array([legs[i][0] + (legs[i][2] - legs[i][0]) * y / h, y, legs[i][1] + (legs[i][3] - legs[i][1]) * y / h]); n = max(1, int(round((h - y0) / step)))
    for i in range(len(legs)):
        j = (i + 1) % len(legs)
        for k in range(n):
            a, b = y0 + (h - y0) * k / n, y0 + (h - y0) * (k + 1) / n
            w.add(tube([at(i, a), at(j, b)], r, 5), 'steel', c, M, split=0); w.add(tube([at(j, a), at(i, b)], r, 5), 'steel', c, M, split=0); w.add(tube([at(i, b), at(j, b)], r, 5), 'steel', c, M, split=0)
def mesh_dish(w, M, R_, f, c, seg=28):
    """Paraboloid opening towards +y of M with its own thickness, ribs, rim, struts and feed."""
    rs = np.linspace(0.05, 1, 7) * R_; pr = [(r, r * r / (4 * f)) for r in rs]
    w.add(lathe(pr[::-1], seg, 'y'), 'paint', c, M, split=0, dirt=0); w.add(lathe([(r, y - 0.035) for r, y in pr], seg, 'y'), 'paint', np.array(c) * 0.85, M, split=0, dirt=0); top = R_ * R_ / (4 * f); w.add(ring(R_, 0.03, seg, 6), 'steel', GALV, M @ T(0, top - 0.015, 0), split=0)
    for k in range(8): a = k * math.pi / 4; w.add(tube([(math.cos(a) * r, r * r / (4 * f) - 0.07, math.sin(a) * r) for r in rs[::2]], 0.02, 4), 'steel', GALV, M, split=0)
    for k in range(3): a = k * math.tau / 3 + 0.5; w.add(tube([(math.cos(a) * R_ * 0.95, top, math.sin(a) * R_ * 0.95), (0, f, 0)], 0.02, 5), 'steel', IRON, M, split=0)
    w.add(cyl(0.05 * R_ + 0.04, 0.16 * R_, 12, r2=0.03 * R_ + 0.03), 'plastic', BLACK, M @ T(0, f, 0), split=0)

# ------------------------------------------------------------------ gas station
def gas(w, items, take, m):
    s = take(lambda i: i.box and i.is_(11, 3.6, 7))[0]; r = take(lambda i: i.box and i.is_(11.6, 0.3, 7.6))[0]; c, rc = col(s), col(r); M = s.frame @ T(0, -1.8, 0); take(lambda i: i.box and (i.is_(2.4, 1.3, 0.1) or i.is_(1.1, 2.2, 0.1)) and np.hypot(*(i.c - s.c)[[0, 2]]) < 8)
    w.add(rbox((11, 3.6, 7), 0.03), 'plaster', c, M @ T(0, 1.8, 0), split=0.8); w.add(rbox((11.05, 0.55, 7.05), 0.01), 'paint', rc, M @ T(0, 0.35, 0), split=0.8); w.add(rbox((11.3, 0.3, 7.3), 0.03), 'concrete', CONC, M @ T(0, 0.02, 0), split=0.8)
    # parapet, tar roof, vents and air conditioner
    for sz in (-1, 1): w.add(rbox((11.6, 0.55, 0.22), 0.02), 'plaster', np.array(c) * 0.95, M @ T(0, 3.78, sz * 3.55), split=0.8); w.add(rbox((11.7, 0.07, 0.32), 0.015), 'paint', rc, M @ T(0, 4.08, sz * 3.55), split=1)
    for sx in (-1, 1): w.add(rbox((0.22, 0.55, 7.0), 0.02), 'plaster', np.array(c) * 0.95, M @ T(sx * 5.55, 3.78, 0), split=0.8); w.add(rbox((0.32, 0.07, 7.4), 0.015), 'paint', rc, M @ T(sx * 5.55, 4.08, 0), split=1)
    w.add(rbox((11, 0.06, 7), 0), 'concrete', (0.26, 0.255, 0.25), M @ T(0, 3.62, 0), split=0.9); w.add(rbox((1.3, 0.8, 1.0), 0.03), 'steel', GALV, M @ T(2.2, 4.05, -1), split=0.5); w.add(cyl(0.36, 0.05, 18), 'steel', IRON, M @ T(2.2, 4.47, -1), split=0)
    for k in range(9): w.add(rbox((1.2, 0.02, 0.03), 0), 'steel', IRON, M @ T(2.2, 3.75 + k * 0.07, -0.49), split=0)
    for x, z in ((-3, 1.5), (-1, -2.2)): w.add(cyl(0.08, 0.6, 10), 'steel', GALV, M @ T(x, 3.95, z), split=0); w.add(cyl(0.14, 0.1, 10, r2=0.05), 'steel', GALV, M @ T(x, 4.3, z), split=0)
    # shop front (towards the pumps, -x): two display windows with awning, glazed door, lamps, ice box, tyres
    F = M @ T(-5.5, 0, 0) @ R('y', -90); fr = np.array(rc) * 0.8
    w.window(F @ T(-1.9, 1.75, 0.0), 2.3, 1.4, fr, bars=(1, 0), cls='paint'); w.window(F @ T(0.75, 1.75, 0.0), 2.0, 1.4, fr, bars=(1, 0), cls='paint'); w.door(F @ T(2.5, 0.16, 0.0), 1.05, 2.15, fr, fr, 'paint', glass=True); w.add(rbox((1.5, 0.15, 0.6), 0.02), 'concrete', CONC, F @ T(2.5, 0.08, 0.3))
    w.corrugated(F @ T(-0.3, 2.78, 0.62) @ R('x', 16), 6.6, 1.25, rc)
    for x in (-3.4, -0.3, 2.8): w.add(tube([(x, 2.2, 0.02), (x, 2.62, 1.12)], 0.018, 6), 'steel', IRON, F, split=0)
    w.add(rbox((1.3, 1.05, 0.6), 0.03), 'paint', WHITE, F @ T(-2.4 - 0.05, 0.55 + 0.02, 0.36) @ S(0.9, 0.85, 0.9), split=0.5); w.add(rbox((1.0, 0.18, 0.02), 0), 'paint', (0.15, 0.32, 0.55), F @ T(-2.45, 0.8, 0.64), split=0)
    for i in range(3): tyre(w, F @ T(3.15 - 6.8 + 0.12, 0.29 + 0 * i, 0.55) @ T(0, i * 0.25, 0) @ R('y', i * 25), 0.36, 0.23)
    # sides and back: steel door, barred window, meter box, conduit, downpipes
    B = M @ T(0, 0, 3.5); w.window(B @ T(-2.5, 2.0, 0), 1.2, 0.8, fr, bars=(4, 1), cls='paint'); w.door(B @ T(2.0, 0.16, 0), 0.95, 2.1, (0.35, 0.40, 0.40), fr, 'paint'); w.add(rbox((0.45, 0.6, 0.16), 0.02), 'steel', GALV, B @ T(3.6, 1.5, 0.08), split=0); w.add(tube([(3.6, 1.8, 0.06), (3.6, 3.7, 0.06)], 0.02, 6), 'steel', GALV, B, split=0)
    B = M @ T(0, 0, -3.5) @ R('y', 180)
    for x in (-3, 0, 3): w.window(B @ T(x, 2.3, 0), 1.0, 0.55, fr, bars=(4, 0), cls='paint')
    for x in (-5.2, 5.2): w.add(tube(bend([(x, 3.6, 0.02), (x, 3.45, 0.14), (x, 0.3, 0.09), (x, 0.15, 0.3)], 0.08), 0.045, 8), 'steel', GALV, B, split=1.2)
    # canopy: fascia, gutter lip, soffit sheets with lamps, steel posts on plinths, drive slab and pump island
    k = take(lambda i: i.box and i.is_(10, 0.5, 8))[0]; b = take(lambda i: i.box and i.is_(10.1, 0.25, 8.1))[0]; C = k.frame @ T(0, -4.4, 0); posts = take(round_(0.28, 4.2)); kc, bc = col(k), col(b)
    for sz in (-1, 1): w.add(rbox((10, 0.5, 0.09), 0.015), 'paint', kc, C @ T(0, 4.4, sz * 3.955), split=0.9); w.add(rbox((10.12, 0.24, 0.11), 0.02), 'paint', bc, C @ T(0, 4.1, sz * 3.99), split=0.9); w.add(rbox((10.1, 0.05, 0.16), 0.012), 'steel', GALV, C @ T(0, 4.66, sz * 3.96), split=1.2)
    for sx in (-1, 1): w.add(rbox((0.09, 0.5, 8), 0.015), 'paint', kc, C @ T(sx * 4.955, 4.4, 0), split=0.9); w.add(rbox((0.11, 0.24, 8.1), 0.02), 'paint', bc, C @ T(sx * 4.99, 4.1, 0), split=0.9); w.add(rbox((0.16, 0.05, 8.1), 0.012), 'steel', GALV, C @ T(sx * 4.96, 4.66, 0), split=1.2)
    w.corrugated(C @ T(0, 4.55, 0), 9.85, 7.85, (0.5, 0.48, 0.45), 'steel', 0.3); w.corrugated(C @ T(0, 4.06, 0), 9.8, 7.8, np.array(kc) * 0.95, 'paint', 0.3, 0.008)
    for x in (-2.6, 2.6):
        for z in (-1.7, 1.7): w.add(rbox((1.25, 0.08, 0.34), 0.015), 'paint', WHITE, C @ T(x, 4.0, z), split=0); [w.add(tube([(x - 0.56, 3.945, z + q), (x + 0.56, 3.945, z + q)], 0.02, 6), 'paint', (0.93, 0.93, 0.9), C, split=0, dirt=0) for q in (-0.09, 0.09)]
    for p in posts:
        P = p.frame @ T(0, -2.1, 0); w.add(rbox((0.2, 4.05, 0.2), 0.02), 'paint', (0.66, 0.66, 0.64), P @ T(0, 2.05, 0), split=0.6); w.add(rbox((0.208, 0.8, 0.208), 0.02), 'paint', bc, P @ T(0, 0.95, 0), split=0.4); w.add(rbox((0.42, 0.05, 0.42), 0.01), 'steel', IRON, P @ T(0, 0.1, 0), split=0); w.add(rbox((0.55, 0.16, 0.55), 0.03), 'concrete', CONC, P @ T(0, 0.0, 0))
        for sx in (-1, 1): w.add(rbox((0.05, 0.4, 0.05), 0), 'steel', IRON, P @ T(sx * 0.22, 3.85, 0) @ R('z', -sx * 45), split=0); bolts(w, P, [(sx * 0.16, 0.13, q) for q in (-0.16, 0.16)], 0.02, 'y')
    w.add(rbox((1.25, 0.22, 5.4), 0.05), 'concrete', CONC, C @ T(0, 0.06, 0), split=0.6)
    for sz in (-1, 1): w.add(tube(bend([(-0.4, 0.1, sz * 2.85), (-0.4, 0.95, sz * 2.85), (0.4, 0.95, sz * 2.85), (0.4, 0.1, sz * 2.85)], 0.15), 0.05, 9), 'paint', YELLOW, C, split=0.4)
    pumps = take(lambda i: i.box and i.is_(0.7, 1.7, 0.5)); take(lambda i: i.box and i.is_(0.72, 0.4, 0.52))
    for p in pumps:
        P = p.frame @ T(0, -0.85 + 0.12, 0); pc = col(p); w.add(rbox((0.66, 0.95, 0.46), 0.03), 'paint', pc, P @ T(0, 0.53, 0), split=0.35); w.add(rbox((0.70, 0.46, 0.50), 0.05), 'paint', (0.88, 0.86, 0.79), P @ T(0, 1.24, 0), split=0.35); w.add(rbox((0.72, 0.14, 0.52), 0.03), 'paint', pc, P @ T(0, 1.55, 0), split=0.4); w.add(rbox((0.74, 0.08, 0.54), 0.01), 'steel', IRON, P @ T(0, 0.04, 0), split=0)
        for sz in (-1, 1):
            Q = P @ R('y', 0 if sz > 0 else 180); w.add(rbox((0.54, 0.28, 0.02), 0.006), 'steel', IRON, Q @ T(0, 1.27, 0.252), split=0); w.add(rbox((0.48, 0.22, 0.01), 0), 'glass', GLASS, Q @ T(0, 1.27, 0.262), split=0, dirt=0)
            for r_ in (1.33, 1.22): [w.add(rbox((0.045, 0.06, 0.006), 0), 'paint', (0.9, 0.88, 0.8), Q @ T(-0.15 + j * 0.06, r_, 0.268), split=0, dirt=0) for j in range(5)]
            w.add(rbox((0.56, 0.62, 0.012), 0.004), 'paint', np.array(pc) * 0.88, Q @ T(0, 0.56, 0.234), split=0); w.add(rbox((0.05, 0.05, 0.012), 0.003), 'steel', GALV, Q @ T(0.2, 0.7, 0.245), split=0)
        for sx in (-1, 1): w.add(rbox((0.04, 0.24, 0.14), 0.01), 'steel', IRON, P @ T(sx * 0.35, 0.95, 0.05), split=0); w.add(tube(bend([(sx * 0.36, 0.45, 0), (sx * 0.52, 0.10, 0.1), (sx * 0.58, 0.16, -0.06), (sx * 0.44, 0.7, 0.0), (sx * 0.40, 1.0, 0.06)], 0.2, 5), 0.018, 6), 'rubber', BLACK, P, split=0); w.add(rbox((0.035, 0.2, 0.06), 0.01), 'steel', GALV, P @ T(sx * 0.39, 1.0, 0.09) @ R('x', 25), split=0); w.add(tube(bend([(sx * 0.39, 1.09, 0.13), (sx * 0.39, 1.13, 0.2), (sx * 0.39, 1.03, 0.27)], 0.03), 0.012, 6), 'steel', GALV, P, split=0)
    # sign: two-post pole with cross frame
    for p in take(round_(0.24, 9)): P = p.frame @ T(0, -4.5, 0); w.add(cyl(0.12, 9.6, 14, r2=0.09), 'steel', RUST, P @ T(0, 4.8, 0), split=1); w.add(rbox((0.9, 0.3, 0.9), 0.05), 'concrete', CONC, P @ T(0, 0.05, 0)); [w.add(rbox((0.02, 0.35, 0.16), 0), 'steel', IRON, P @ R('y', a) @ T(0, 0.35, 0.18) @ R('x', 0), split=0) for a in (0, 90, 180, 270)]
    # plank shack with tin roof
    ws = take(lambda i: i.box and (i.is_(4, 2.4, 0.1) or i.is_(0.1, 2.4, 3))); rf = take(lambda i: i.box and i.is_(4.4, 0.1, 3.4))[0]; h = rf.frame @ T(0, -2.45, 0); wc = col(ws[0]); wc = wc * max(1.0, 0.5 / wc.max())
    w.add(rbox((3.9, 2.3, 2.9), 0), 'wood', np.array(wc) * 0.4, h @ T(0, 1.15, 0), split=0)
    for Q, L in ((T(0, 0, 1.45), 4), (T(0, 0, -1.45) @ R('y', 180), 4), (T(1.95, 0, 0) @ R('y', 90), 3), (T(-1.95, 0, 0) @ R('y', -90), 3)):
        w.boards(h @ Q @ T(0, -0.15, 0), L, 2.55, wc, 0.2, 0.025, vertical=True, gap=0.012, seed=int(L))
    w.corrugated(h @ T(0, 2.5, 0) @ R('x', 3), 4.5, 3.6, (0.45, 0.42, 0.40)); w.door(h @ T(-0.6, 0.0, 1.47), 0.95, 2.0, np.array(wc) * 0.8, np.array(wc) * 0.7); w.window(h @ T(1.1, 1.4, 1.47), 0.7, 0.6, np.array(wc) * 0.7)
    # burnt-out saloon
    b = take(lambda i: i.box and i.is_(4.2, 1.1, 1.8))[0]; take(lambda i: i.box and i.is_(2.2, 0.8, 1.7)); saloon(w, b.frame @ T(0, -0.7, 0))

def saloon(w, M):
    """A 1970s four-door left to rust, down on its rims. x = length (nose +x), ground at y = 0."""
    c = np.array((0.42, 0.27, 0.17)); half = 0.88; g = 0.10
    arch = lambda x: [(x + 0.40 * math.cos(math.radians(a)), g + 0.28 + 0.40 * math.sin(math.radians(a))) for a in np.linspace(200, -20, 11)]
    side = [(-2.08, 0.42), (-2.05, 0.30)] + arch(-1.28)[:] + arch(1.30)[:] + [(2.05, 0.30), (2.08, 0.50), (2.06, 0.80), (1.9, 0.86), (0.72, 0.94), (-1.0, 0.95), (-2.0, 0.90), (-2.10, 0.72)]
    side = [(-2.08, 0.42), (-2.05, 0.30)] + [p for p in arch(-1.28)] + [p for p in arch(1.30)] + side[-8:]
    w.add(plate(side, -half, half, 0.045, axis='z'), 'paint', c, M, split=0.35, angle=38)
    for x in (-1.28, 1.30): w.add(rbox((0.86, 0.64, 1.62), 0), 'steel', (0.06, 0.055, 0.05), M @ T(x, 0.44, 0), split=0)   # wheel wells go dark
    # cabin: pillars and roof with empty windows
    rows = []
    roof = [(-0.92, 1.44), (-0.45, 1.52), (0.0, 1.52), (0.28, 1.47)]
    for x, y in roof: rows.append([(x, y - 0.10 * abs(q) ** 3, q * 0.66) for q in np.linspace(-1, 1, 9)])
    w.add(loft(rows, two_sided=True), 'paint', c * 0.95, M, split=0.4)
    for sz in (-1, 1):
        for a, b, r_ in (((0.86, 0.93, 0.80), (0.28, 1.40, 0.64), 0.035), ((-0.22, 0.94, 0.83), (-0.18, 1.42, 0.65), 0.04), ((-1.35, 0.94, 0.80), (-0.92, 1.38, 0.64), 0.055)): w.add(tube([(p[0], p[1], sz * p[2]) for p in (a, b)], r_, 6), 'paint', c, M, split=0.4)
        for x0, x1 in ((-1.12, -0.22), (-0.18, 0.80)):
            for y in (0.36, 0.90): w.add(rbox((x1 - x0, 0.012, 0.008), 0), 'steel', IRON, M @ T((x0 + x1) / 2, y, sz * (half + 0.002)), split=0)
            for x in (x0, x1): w.add(rbox((0.012, 0.55, 0.008), 0), 'steel', IRON, M @ T(x, 0.63, sz * (half + 0.002)), split=0)
            w.add(rbox((0.14, 0.025, 0.03), 0.006), 'steel', GALV, M @ T(x0 + 0.16, 0.80, sz * (half + 0.015)), split=0)
        w.add(rbox((3.9, 0.035, 0.02), 0.005), 'steel', IRON, M @ T(0, 0.66, sz * (half + 0.005)), split=0.8)
    w.add(rbox((1.6, 0.05, 1.5), 0), 'plastic', (0.08, 0.07, 0.065), M @ T(-0.15, 0.93, 0), split=0)
    for x, h in ((0.12, 0.42), (-0.82, 0.42)):
        for z in ((-0.36, 0.36) if x > 0 else (0,)): w.add(rbox((0.10, h, 0.5 if x > 0 else 1.25), 0.03), 'steel', RUST, M @ T(x - 0.18, 1.02, z) @ R('z', 12), split=0.4); [w.add(ring(0.06, 0.006, 10, 4, 'x'), 'steel', IRON, M @ T(x - 0.10, 1.05, z + q) , split=0) for q in (-0.14, 0, 0.14)]
    w.add(ring(0.18, 0.014, 20, 6, 'x'), 'steel', IRON, M @ T(0.38, 1.06, -0.36) @ R('z', 25), split=0)
    for x, s_ in ((2.12, 1), (-2.14, -1)): w.add(rbox((0.10, 0.13, 1.76), 0.03), 'steel', (0.42, 0.37, 0.32), M @ T(x, 0.44, 0) @ R('x', 1.5 * s_), split=0.5)
    w.add(rbox((0.03, 0.18, 0.92), 0.005), 'steel', IRON, M @ T(2.075, 0.70, 0), split=0); [w.add(rbox((0.012, 0.014, 0.9), 0), 'steel', GALV, M @ T(2.095, 0.63 + q * 0.035, 0), split=0) for q in range(5)]
    for sz in (-1, 1): w.add(cyl(0.10, 0.05, 16, 'x'), 'steel', (0.45, 0.42, 0.38), M @ T(2.08, 0.70, sz * 0.62), split=0); w.add(cyl(0.075, 0.03, 14, 'x'), 'glass', GLASS, M @ T(2.105, 0.70, sz * 0.62), split=0); w.add(rbox((0.03, 0.12, 0.3), 0.008), 'paint', (0.33, 0.07, 0.05), M @ T(-2.11, 0.74, sz * 0.6), split=0)
    for x in (-1.28, 1.30):
        for sz in (-1, 1):
            Q = M @ T(x, 0.21, sz * 0.74) @ R('x', 90 * sz) @ R('y', 40 * x); w.add(lathe([(0.0, 0.04), (0.07, 0.05), (0.09, 0.01), (0.17, -0.01), (0.19, 0.08), (0.205, 0.09), (0.205, -0.09), (0, -0.09)][::-1], 18, 'y'), 'steel', RUST, Q, split=0)
            if x * sz > 0: w.add(lathe([(0.20, -0.09), (0.27, -0.11), (0.30, -0.07), (0.30, 0.07), (0.27, 0.11), (0.20, 0.09)], 22, 'y', close=True), 'rubber', TYRE, M @ T(x, 0.27, sz * 0.74) @ R('x', 90), split=0)

# ------------------------------------------------------------------ old concrete bunkers, radar
def military(w, items, take, m, g):
    boxes = take(lambda i: i.box and i.is_(13, 4, 9)); take(lambda i: i.box and (i.is_(14, 0.6, 10) or i.is_(1.6, 2.4, 0.3)))
    for n, b in enumerate(boxes):
        M = b.frame @ T(0, -2, 0); c = col(b); r = np.random.default_rng(n + 3)
        # battered walls (0.35 m wider at the foot), chamfered corners, thick slab with a drip edge
        def shell(x, z, y0, y1, k=0.35): return [[(sx, y, sz) for sx, sz in rect(x - k * (y - y0) / (y1 - y0), z - k * (y - y0) / (y1 - y0), 0.5)] for y in (y1, y0)]
        def rect(a, b_, q): return [(a, b_ - q), (a, -b_ + q), (a - q, -b_), (-a + q, -b_), (-a, -b_ + q), (-a, b_ - q), (-a + q, b_), (a - q, b_), (a, b_ - q)]
        w.add(loft(shell(6.7, 4.7, 0, 4.0)), 'concrete', c, M, split=0.55, angle=20)
        w.add(plate([(x, z) for x, z in rect(7, 5, 0.55)[:-1]], 3.95, 4.5, 0.09, axis='y'), 'concrete', np.array(c) * 0.97, M, split=0.6, angle=35); w.add(plate([(x, z) for x, z in rect(5.6, 3.7, 0.6)[:-1]], 4.45, 4.95, 0.16, axis='y'), 'concrete', np.array(c) * 1.02, M, split=0.6, angle=35)
        # entrance: deep splayed frame, steel blast door ajar on hinges, lamp, steps down the apron
        D = M @ T(0, 0, 4.5); w.add(rbox((3.0, 0.5, 1.0), 0.06), 'concrete', c, D @ T(0, 3.05, 0.25), split=0.4)
        for sx in (-1, 1): w.add(rbox((0.55, 3.0, 1.0), 0.06), 'concrete', c, D @ T(sx * 1.2, 1.4, 0.25), split=0.4)
        w.add(rbox((1.85, 2.6, 0.1), 0), 'raw:void', (0, 0, 0), D @ T(0, 1.5, 0.16), split=0); w.mats['raw:void'] = {'pbrMetallicRoughness': {'baseColorFactor': [0.004, 0.004, 0.004, 1], 'metallicFactor': 0, 'roughnessFactor': 1}}
        Q = D @ T(-0.9, 0.25, 0.42) @ R('y', -62 - 9 * n); w.add(rbox((1.75, 2.45, 0.12), 0.02), 'steel', (0.36, 0.31, 0.26), Q @ T(0.88, 1.25, 0), split=0.4)
        for y in (0.45, 1.25, 2.05): w.add(rbox((1.6, 0.12, 0.05), 0.01), 'steel', (0.33, 0.28, 0.23), Q @ T(0.88, y, 0.08), split=0); w.add(cyl(0.05, 0.22, 10), 'steel', IRON, Q @ T(0.0, y, 0.02), split=0)
        w.add(ring(0.17, 0.018, 18, 6, 'z'), 'steel', RUST, Q @ T(1.1, 1.3, 0.16), split=0); [w.add(rbox((0.32, 0.02, 0.02), 0), 'steel', RUST, Q @ T(1.1, 1.3, 0.16) @ R('z', a), split=0) for a in (0, 60, 120)]; bolts(w, Q, [(x, y, 0.07) for x in (0.12, 1.64) for y in (0.2, 0.85, 1.65, 2.3)], 0.03)
        w.add(rbox((0.24, 0.16, 0.2), 0.03), 'steel', IRON, D @ T(0, 3.45, 0.2), split=0)
        # firing slits: stepped embrasures, two at the front, two at the back, one each end
        for F, xs in ((T(0, 0, 4.43), (-4.2, 4.2)), (T(0, 0, -4.43) @ R('y', 180), (-3.6, 3.6)), (T(6.43, 0, 0) @ R('y', 90), (0,)), (T(-6.43, 0, 0) @ R('y', -90), (0,))):
            for x in xs:
                P = M @ F @ T(x, 2.55, 0) @ R('x', -4.5); w.add(rbox((1.9, 0.16, 0.34), 0.04), 'concrete', c, P @ T(0, 0.34, 0.08), split=0.5); w.add(rbox((1.9, 0.18, 0.26), 0.04), 'concrete', c, P @ T(0, -0.33, 0.05), split=0.5)
                for sx in (-1, 1): w.add(rbox((0.2, 0.74, 0.28), 0.04), 'concrete', c, P @ T(sx * 0.88, 0, 0.05), split=0.5)
                w.add(rbox((1.58, 0.5, 0.03), 0), 'raw:void', (0, 0, 0), P @ T(0, 0, 0.0), split=0); [w.add(tube([(q, -0.26, 0.05), (q, 0.27, 0.05)], 0.014, 5), 'steel', RUST, P, split=0) for q in (-0.5, -0.17, 0.17, 0.5)]
        # roof: vent cowls, hatch, bent rebar where a corner has gone, streaks of rust under the scuppers
        for x, z in ((-3, 1.2), (2.4, -1.6)): w.add(cyl(0.17, 0.9, 14), 'steel', RUST, M @ T(x, 5.3, z), split=0.5); w.add(lathe([(0, 0.02), (0.30, 0.02), (0.31, 0.06), (0.2, 0.17), (0, 0.21)], 16, 'y'), 'steel', RUST, M @ T(x, 5.72, z), split=0)
        w.add(rbox((0.95, 0.12, 0.95), 0.02), 'steel', RUST, M @ T(0.4, 5.0, 0.6), split=0.4); w.add(tube(bend([(0.3, 5.06, 0.6), (0.3, 5.14, 0.6), (0.52, 5.14, 0.6), (0.52, 5.06, 0.6)], 0.03), 0.014, 5), 'steel', IRON, M, split=0)
        for k in range(5): a = np.array([6.6 + r.uniform(-0.3, 0.3), 4.2 + 0.07 * k, 4.4 + r.uniform(-0.3, 0.3)]); w.add(tube(bend([a, a + (0.35, 0.05, 0.3), a + (0.55 + r.uniform(-0.1, 0.1), 0.35 * r.uniform(-1, 1), 0.45)], 0.2, 4), 0.013, 5), 'steel', RUST, M, split=0)
        for x in (-5, 5): w.add(rbox((0.28, 0.16, 0.4), 0.03), 'concrete', c, M @ T(x, 3.86, 4.75), split=0); w.add(cyl(0.05, 0.3, 8, 'z', 0), 'steel', RUST, M @ T(x, 3.8, 5.0), split=0)
        for k in range(7): p = np.array([r.uniform(-6.5, 6.5), 0, 5.6 + r.uniform(0, 1.2)]); q = (M @ np.append(p, 1))[:3]; s_ = r.uniform(0.15, 0.4); w.add(rbox((s_ * 1.4, s_, s_), s_ * 0.18), 'concrete', np.array(c) * 0.95, T(q[0], float(g(q[0], q[2])) + s_ * 0.25, q[2]) @ R('y', r.uniform(0, 180)) @ R('x', r.uniform(-25, 25)), split=0.3)
    # radar tower
    legs = take(round_(0.32, 12)); pf = take(lambda i: i.box and i.is_(5, 0.3, 5))[0]; M = pf.frame @ T(0, -12, 0); L = [(-2.0, -2.0), (2.0, -2.0), (2.0, 2.0), (-2.0, 2.0)]; L = [(x * 1.12, z * 1.12, x * 0.95, z * 0.95) for x, z in L]; steel = (0.46, 0.47, 0.47)
    for x0, z0, x1, z1 in L: w.add(tube([(x0, -0.4, z0), (x1, 11.9, z1)], 0.11, 8), 'steel', steel, M, split=1.2); w.add(rbox((0.9, 0.7, 0.9), 0.05), 'concrete', CONC, M @ T(x0, -0.05, z0)); w.add(rbox((0.4, 0.04, 0.4), 0.005), 'steel', IRON, M @ T(x0, 0.32, z0), split=0)
    lattice(w, M, L, 11.8, 0.4, 2.3, 0.04, steel)
    w.add(rbox((5, 0.06, 5), 0), 'steel', (0.4, 0.4, 0.39), M @ T(0, 12.12, 0), split=1.0)
    for q in np.linspace(-2.4, 2.4, 7): w.add(rbox((0.09, 0.2, 5), 0.01), 'steel', steel, M @ T(q, 11.98, 0), split=1.5)
    for sz in (-1, 1): w.add(rbox((5.06, 0.26, 0.09), 0.012), 'steel', steel, M @ T(0, 12.0, sz * 2.5), split=1.2); w.add(rbox((0.09, 0.26, 5.06), 0.012), 'steel', steel, M @ T(sz * 2.5, 12.0, 0), split=1.2)
    ring_ = [(-2.45, -2.45), (2.45, -2.45), (2.45, 2.45), (-2.45, 2.45)]
    for y in (12.65, 13.15): w.add(tube([(a, y, b_) for a, b_ in ring_], 0.025, 6, closed=True), 'steel', YELLOW, M, split=1.5)
    for a, b_ in ring_ + [(0, -2.45), (0, 2.45), (-2.45, 0), (2.45, 0)]: w.add(tube([(a, 12.1, b_), (a, 13.15, b_)], 0.025, 6), 'steel', YELLOW, M, split=0)
    ladder(w, M @ T(0.7, 0, 2.32) @ R('x', -1.4), 13.0)
    for y in np.arange(2.6, 12, 0.9): w.add(tube([(0.7 + 0.36 * math.cos(a), y, 2.3 + 0.03 + 0.62 * math.sin(a) - y * 0.02) for a in np.linspace(0, math.pi, 9)], 0.012, 4), 'steel', GALV, M, split=0)
    w.add(rbox((1.5, 2.1, 1.3), 0.03), 'paint', (0.48, 0.50, 0.47), M @ T(-1.4, 13.18, -1.4), split=0.6); w.door(M @ T(-1.4, 12.15, -0.74), 0.7, 1.7, (0.42, 0.44, 0.42), (0.36, 0.38, 0.36), 'steel')

# ------------------------------------------------------------------ camp: motor pool, stores, mast, crates
def camp(w, items, take, m, g):
    fob = next(i for i in items if i.box and i.is_(13.5, 0.14, 8.5)); r = np.random.default_rng(11)
    # motor pool: truss roof on lattice posts, work lamps
    take(lambda i: i is fob or (i.box and i.is_(13.5, 0.06, 0.4))); posts = take(round_(0.2, 4.2)); M = fob.frame @ T(0, -4.25, 0)
    w.corrugated(M @ T(0, 4.42, -2.12) @ R('x', -5), 13.6, 4.4, (0.47, 0.49, 0.46)); w.corrugated(M @ T(0, 4.42, 2.12) @ R('x', 5), 13.6, 4.4, (0.47, 0.49, 0.46)); w.add(rbox((13.6, 0.06, 0.4), 0.02), 'steel', GALV, M @ T(0, 4.64, 0), split=1.5)
    for p in posts:
        P = p.frame @ T(0, -2.1, 0); w.add(rbox((0.14, 4.05, 0.14), 0.012), 'steel', OLIVE, P @ T(0, 2.0, 0), split=0.9); w.add(rbox((0.36, 0.05, 0.36), 0.008), 'steel', IRON, P @ T(0, 0.04, 0), split=0); bolts(w, P, [(a, 0.07, b) for a in (-0.13, 0.13) for b in (-0.13, 0.13)], 0.02, 'y')
    for sz in (-1, 1): w.add(rbox((13.4, 0.2, 0.1), 0.012), 'steel', OLIVE, M @ T(0, 4.1, sz * 3.5), split=1.5); [w.add(rbox((0.07, 0.85, 0.07), 0), 'steel', OLIVE, M @ T(sx * 5.7, 3.75, sz * 3.5) @ R('z', -sx * 45 * -1), split=0) for sx in (-1, 1)]
    for x in np.linspace(-6, 6, 5):
        w.add(tube([(x, 4.1, -3.5), (x, 4.1, 3.5)], 0.035, 6), 'steel', OLIVE, M, split=2); [w.add(tube([(x, 4.1, z), (x, 4.36 - abs(z + 0.45) * 0.05, z + 0.45 * (-1 if i % 2 else 1))], 0.018, 5), 'steel', OLIVE, M, split=0) for i, z in enumerate(np.linspace(-3, 3, 13))]
    for x in (-3, 3): w.add(tube([(x, 4.1, 0), (x, 3.7, 0)], 0.008, 4), 'rubber', BLACK, M, split=0); w.add(cyl(0.22, 0.14, 16, r2=0.06), 'paint', OLIVE, M @ T(x, 3.65, 0), split=0)
    # workbench with vice, tools, tyre pile
    for b in take(lambda i: i.box and i.is_(2.4, 0.9, 0.8)):
        B = b.frame @ T(0, -0.45, 0)
        for i in range(4): w.add(rbox((2.4, 0.05, 0.19), 0.006), 'wood', np.array(TIMBER) * r.uniform(0.85, 1.1), B @ T(0, 0.87, -0.3 + i * 0.2), split=0.8)
        for sx in (-1, 1):
            for sz in (-1, 1): w.add(rbox((0.09, 0.85, 0.09), 0.008), 'wood', TIMBER, B @ T(sx * 1.08, 0.42, sz * 0.32), split=0.5)
        w.add(rbox((2.2, 0.04, 0.7), 0.005), 'wood', np.array(TIMBER) * 0.9, B @ T(0, 0.25, 0), split=0.8); w.add(rbox((2.2, 0.1, 0.04), 0.005), 'wood', TIMBER, B @ T(0, 0.79, 0.36), split=0.8); w.add(rbox((2.4, 0.7, 0.03), 0.005), 'wood', np.array(TIMBER) * 0.95, B @ T(0, 1.24, -0.4), split=0.6)
        for i in range(8): x = -1.0 + i * 0.27; h = r.uniform(0.18, 0.4); w.add(rbox((0.03, h, 0.015), 0.004), 'steel', IRON if i % 2 else RED, B @ T(x, 1.5 - h / 2, -0.37), split=0); w.add(rbox((0.08, 0.05, 0.02), 0.006), 'steel', IRON, B @ T(x, 1.5 - h * (i % 2), -0.365), split=0)
        w.add(rbox((0.12, 0.14, 0.28), 0.015), 'steel', (0.16, 0.24, 0.3), B @ T(0.95, 0.97, 0.18), split=0); w.add(rbox((0.16, 0.09, 0.05), 0.01), 'steel', IRON, B @ T(0.95, 1.05, 0.34), split=0); w.add(tube([(0.95, 0.96, 0.32), (0.95, 0.96, 0.52)], 0.014, 6), 'steel', GALV, B, split=0); w.add(tube([(0.84, 0.96, 0.5), (1.06, 0.96, 0.5)], 0.008, 5), 'steel', GALV, B, split=0)
    for i, b in enumerate(take(lambda i: i.box and i.is_(0.5, 0.35, 0.4))):   # jerrycans and tool boxes
        B = b.frame
        if i % 2: w.add(rbox((0.48, 0.24, 0.24), 0.02), 'paint', RED, B @ T(0, -0.055, 0), split=0.3); w.add(tube(bend([(-0.14, 0.06, 0), (-0.14, 0.13, 0), (0.14, 0.13, 0), (0.14, 0.06, 0)], 0.03), 0.012, 6), 'steel', IRON, B, split=0); w.add(rbox((0.49, 0.02, 0.25), 0), 'steel', IRON, B @ T(0, 0.0, 0), split=0); [w.add(rbox((0.05, 0.06, 0.02), 0), 'steel', GALV, B @ T(q, -0.01, 0.13), split=0) for q in (-0.14, 0.14)]
        else: jerry(w, B @ T(0, -0.175, 0), OLIVE)
    take(lambda i: i.tris == 144 and i.is_(1.02, 0.23, 1.02, tol=0.05) and np.hypot(*(i.c - fob.c)[[0, 2]]) < 14 and [tyre(w, i.frame, 0.51, 0.25)])
    # stores: drums, containers, crates, cable drums
    for i in take(lambda i: round_(0.58, 0.88)(i)): drum(w, i.frame, col(i))
    for i in take(lambda i: i.box and i.is_(6, 2.5, 2.4)): container(w, i.frame, col(i) * max(1.0, 0.33 / col(i).max()), (6, 2.5, 2.4))
    take(lambda i: i.box and i.is_(0.08, 2.3, 0.08))
    for n, i in enumerate(take(lambda i: i.box and abs(i.size[0] * 0.9 / 1.3 - i.size[1]) < 0.02 and abs(i.size[1] - i.size[2]) < 0.02 and 0.4 < i.size[1] < 1.05 and i.mat.get('alphaMode') != 'BLEND')):
        c = col(i)
        if 'wood' in ('wood' if c[0] > c[2] * 1.25 and not i.mat['pbrMetallicRoughness'].get('metallicFactor', 1) > 0.1 else ''): crate(w, i.frame, i.size, (0.50, 0.41, 0.29), n)
        else: hardcase(w, i.frame, i.size, c)
    for i in take(round_(1.2, 0.5)): cable_drum(w, i.frame, r)
    # water tank by the comms post, latrine is a shed
    for i in take(round_(2.4, 2.2)): tank(w, i.frame @ T(0, -1.1, 0), 1.2, 2.15, col(i), 2)
    # comms mast: three legs with bracing in one lattice
    legs = take(round_(0.08, 11));
    if legs:
        c = np.mean([i.c for i in legs], 0); y = legs[0].c[1] - 5.5; P = T(c[0], y, c[2]); q = [(i.c[0] - c[0], i.c[2] - c[2]) for i in legs]
        for a, b in q: w.add(tube([(a, -0.3, b), (a, 11, b)], 0.035, 7), 'steel', GALV, P, split=2)
        lattice(w, P, [(a, b, a, b) for a, b in q], 11, 0.2, 0.9, 0.014); take(lambda i: i.tris <= 24 and max(i.size) < 1.3 and np.hypot(*(i.c - c)[[0, 2]]) < 0.7 and i.c[1] > y + 1); w.add(rbox((1.7, 0.3, 1.6), 0.05), 'concrete', CONC, P @ T(0, 0.02, 0))
        for k, a in enumerate((20, 140, 260)): e = (4.2 * math.cos(math.radians(a)), 4.2 * math.sin(math.radians(a))); gy = float(g(c[0] + e[0], c[2] + e[1])) - y; w.add(tube([(0.4 * math.cos(math.radians(a)), 9.8, 0.4 * math.sin(math.radians(a))), (e[0], gy, e[1])], 0.006, 4), 'steel', GALV, P, split=0); w.add(rbox((0.08, 0.4, 0.08), 0), 'steel', IRON, P @ T(e[0], gy + 0.08, e[1]), split=0)
        for i in take(lambda i: i.tris == 210): N = np.linalg.inv(P) @ i.frame; mesh_dish(w, P @ T(0.55, 6.5, 0) @ R('z', -80), 0.85, 0.5, (0.78, 0.78, 0.76), 26); w.add(tube([(0.2, 6.5, 0), (0.6, 6.5, 0)], 0.03, 6), 'steel', IRON, P, split=0)
        for h_, a in ((10.2, 0), (9.2, 120), (8.2, 240)): w.add(rbox((0.16, 0.9, 0.09), 0.02), 'paint', WHITE, P @ R('y', a) @ T(0.72, h_ - 0.4, 0), split=0); w.add(tube([(0.4, h_ - 0.4, 0), (0.7, h_ - 0.4, 0)], 0.018, 5), 'steel', IRON, P @ R('y', a), split=0)
    # other rods of camp: lamp mast and whip antenna mast get bases and guys
    for d, h in ((0.18, 6), (0.16, 14)):
        for i in take(round_(d, h)):
            P = i.frame @ T(0, -h / 2, 0); n = max(2, int(h / 2)); w.add(cyl(d / 2, h, 12, r2=d / 2 * 0.75), 'steel', IRON if h < 10 else GALV, P @ T(0, h / 2, 0), split=1)
            for k in range(1, n): w.add(cyl(d / 2 + 0.018, 0.09, 12), 'steel', IRON, P @ T(0, h * k / n, 0), split=0)
            for a in (0, 120, 240): e = (1.0 if h < 10 else 3.6); w.add(tube([(0, h * (0.28 if h < 10 else 0.85), 0), (e * math.cos(math.radians(a)), 0.03, e * math.sin(math.radians(a)))], 0.024 if h < 10 else 0.006, 6 if h < 10 else 4), 'steel', IRON if h < 10 else GALV, P, split=0)
    # terminal's trailer wheels
    for i in take(lambda i: i.tris == 64 and i.is_(0.68, 0.24, 0.68)): tyre(w, i.frame, 0.34, 0.24); w.add(lathe([(0, 0.05), (0.06, 0.05), (0.08, 0.02), (0.17, 0.0), (0.19, 0.08), (0.2, 0.08), (0.2, -0.08), (0, -0.08)][::-1], 18, 'y'), 'paint', OLIVE, i.frame, split=0); w.add(lathe([(0, 0.05), (0.06, 0.05), (0.08, 0.02), (0.17, 0.0), (0.19, 0.08), (0.2, 0.08), (0.2, -0.08), (0, -0.08)][::-1], 18, 'y'), 'paint', OLIVE, i.frame @ R('x', 180), split=0)
    for i in take(lambda i: i.box and i.is_(0.55, 0.42, 0.42)):   # generator: louvres, frame, exhaust
        P = i.frame; w.add(rbox((0.5, 0.36, 0.38), 0.03), 'paint', (0.36, 0.38, 0.24), P, split=0.3); [w.add(tube(bend([(sx * 0.27, -0.2, -0.2), (sx * 0.27, 0.2, -0.2), (sx * 0.27, 0.2, 0.2), (sx * 0.27, -0.2, 0.2)], 0.05), 0.014, 6), 'steel', IRON, P, split=0) for sx in (-1, 1)]; [w.add(rbox((0.36, 0.012, 0.02), 0), 'steel', IRON, P @ T(0, -0.1 + k * 0.035, sz * 0.195), split=0) for k in range(6) for sz in (-1, 1)]; w.add(rbox((0.14, 0.1, 0.02), 0.005), 'plastic', BLACK, P @ T(0.15, 0.13, 0.195), split=0)

def jerry(w, M, c):
    """20 l can, foot at the origin."""
    w.add(rbox((0.35, 0.44, 0.165), 0.035), 'paint', c, M @ T(0, 0.23, 0), split=0.3)
    for sz in (-1, 1):
        for a in (52, -52): w.add(rbox((0.36, 0.028, 0.012), 0), 'paint', np.array(c) * 0.9, M @ T(0, 0.22, sz * 0.083) @ R('z', a), split=0)
    for z in (-0.045, 0, 0.045): w.add(tube(bend([(-0.09, 0.44, z), (-0.07, 0.49, z), (0.08, 0.49, z), (0.10, 0.44, z)], 0.02), 0.010, 5), 'paint', c, M, split=0)
    w.add(cyl(0.03, 0.05, 10), 'steel', IRON, M @ T(-0.14, 0.455, 0) @ R('z', 25), split=0)
def hardcase(w, M, s, c):
    X, Y, Z = s; c = np.maximum(c, 0.18); w.add(rbox((X, Y * 0.6, Z), 0.035), 'paint', c, M @ T(0, -Y * 0.2, 0), split=0.35); w.add(rbox((X, Y * 0.38, Z), 0.035), 'paint', c, M @ T(0, Y * 0.31, 0), split=0.35); w.add(rbox((X + 0.02, 0.03, Z + 0.02), 0.006), 'rubber', BLACK, M @ T(0, Y * 0.11, 0), split=0)
    for sz in (-1, 1):
        for x in (-0.36, -0.12, 0.12, 0.36): w.add(rbox((0.045, Y * 0.86, 0.02), 0.006), 'paint', np.array(c) * 0.94, M @ T(x * X, 0, sz * (Z / 2 + 0.004)), split=0)
        for x in (-0.24, 0.24): w.add(rbox((0.09, 0.12, 0.03), 0.008), 'steel', IRON, M @ T(x * X, Y * 0.11, sz * (Z / 2 + 0.015)), split=0)
    for sx in (-1, 1): w.add(tube(bend([(sx * X / 2, -0.03, -0.12), (sx * (X / 2 + 0.06), -0.03, -0.12), (sx * (X / 2 + 0.06), -0.03, 0.12), (sx * X / 2, -0.03, 0.12)], 0.02), 0.012, 6), 'steel', IRON, M, split=0); [w.add(rbox((0.10, 0.10, 0.10), 0.02), 'steel', IRON, M @ T(sx * (X / 2 - 0.035), sy * (Y / 2 - 0.035), sz * (Z / 2 - 0.035)), split=0) for sy in (-1, 1) for sz in (-1, 1)]
def cable_drum(w, M, r):
    """Timber reel: two planked flanges, cable wound between, steel hub."""
    for sy in (-1, 1):
        F = M @ T(0, sy * 0.21, 0)
        for i in range(7):
            x = -0.6 + (i + 0.5) * 1.2 / 7; L = 2 * math.sqrt(max(0.36 - (abs(x) + 0.04) ** 2, 0.02)); w.add(rbox((1.2 / 7 - 0.008, 0.05, L + 0.05), 0.006), 'wood', np.array(TIMBER) * r.uniform(0.85, 1.15), F @ T(x, 0, 0), split=0)
        w.add(rbox((1.05, 0.03, 0.12), 0.005), 'wood', np.array(TIMBER) * 0.9, F @ T(0, sy * 0.035, 0.25), split=0); w.add(rbox((1.05, 0.03, 0.12), 0.005), 'wood', np.array(TIMBER) * 0.9, F @ T(0, sy * 0.035, -0.25), split=0); w.add(cyl(0.08, 0.03, 12), 'steel', IRON, F @ T(0, sy * 0.04, 0), split=0)
        bolts(w, F, [(0.3 * math.cos(a), sy * 0.055, 0.25 * (1 if math.sin(a) > 0 else -1)) for a in (0.5, 2.6, 3.7, 5.7)], 0.018, 'y')
    p = [(0.05, -0.185)]
    for k in range(8): y = -0.16 + k * 0.045; p += [(0.40, y - 0.02), (0.425, y), (0.40, y + 0.02)]
    w.add(lathe(p + [(0.05, 0.185)], 20, 'y'), 'rubber', BLACK, M, split=0)

# ------------------------------------------------------------------ far places
def pole(w, M, h=9.4):
    c = np.array((0.36, 0.29, 0.23)); w.add(cyl(0.15, h + 0.5, 8, r2=0.10, b=0), 'wood', c, M @ T(0, h / 2 - 0.2, 0), split=3); w.add(rbox((0.11, 0.13, 2.6), 0.01), 'wood', c * 1.05, M @ T(0.13, 8.8, 0), split=0)
    for z in (-1.1, 0.0, 1.1): z_ = z if z else 0.28; w.add(cyl(0.018, 0.12, 6, b=0), 'steel', IRON, M @ T(0.13, 8.9, z_), split=0); w.add(lathe([(0, 0.06), (0.045, 0.04), (0.03, 0.0), (0.055, -0.03), (0.03, -0.05)][::-1], 7, 'y'), 'glass', (0.25, 0.38, 0.34), M @ T(0.13, 9.0, z_), split=0, dirt=0)
    for sz in (-1, 1): w.add(rbox((0.012, 0.85, 0.035), 0), 'steel', GALV, M @ T(0.19, 8.45, sz * 0.32) @ R('x', -sz * 48), split=0)
    w.add(cyl(0.02, 0.5, 6, 'x', 0), 'steel', IRON, M @ T(0.05, 8.8, 0), split=0); w.add(rbox((0.012, 0.22, 0.16), 0), 'steel', YELLOW, M @ T(0.145, 1.9, 0), split=0); w.add(tube([(0.0, 8.0, -0.12), (0.0, 0.1, -0.155)], 0.01, 4), 'steel', IRON, M, split=0)
    for k in range(4): w.add(tube([(0, 2.6 + k * 0.45, 0.1 * (1 if k % 2 else -1)), (0, 2.6 + k * 0.45, 0.26 * (1 if k % 2 else -1))], 0.011, 5), 'steel', IRON, M, split=0)

def remote(w, items, take, m, g):
    for i in take(lambda i: i.tris > 200 and i.mat.get('doubleSided') and abs(i.size[0] - i.size[2]) < 0.4 and 0.15 < i.size[1] / i.size[0] < 0.25 and i.size[0] > 2.6):   # big dishes: caps of a sphere, pole up
        a = i.size[0] / 2; up = i.hi[1] if a > 2 else 0.35; mesh_dish(w, i.M @ T(0, up, 0) @ R('x', 180), a, a * a / (4 * i.size[1]), (0.75, 0.75, 0.72), 36); w.add(cyl(a * 0.12, a * 0.16, 16), 'steel', IRON, i.M @ T(0, up - a * 0.06, 0), split=0)   # the small one sits on its mast
    r = np.random.default_rng(23); near = lambda c, d: (lambda i: np.hypot(*(i.c - c)[[0, 2]]) < d)
    for i in take(lambda i: i.tris == 36 and i.is_(0.24, 9.4, 2.6, tol=0.05)): x, z = i.c[0], i.c[2]; base = i.world()[:, 1].min(); pole(w, T(x + 0, base, z) @ T(0, 0, 0))
    wood = lambda: np.array(TIMBER) * r.uniform(0.85, 1.12)
    for i in take(lambda i: i.is_(0.06, 3.2, 0.73, tol=0.03) and i.tris == 32):   # marker flags on canes, cloth curling in the wind
        P = i.frame @ T(0, -1.6, 0); P = T(i.c[0], i.world()[:, 1].min(), i.c[2] - 0.35); w.add(cyl(0.022, 3.2, 7, b=0.004), 'wood', (0.62, 0.52, 0.32), P @ T(0, 1.6, 0), split=1.2); a = r.uniform(0, 6); w.add(loft([[(0.02 + 0.07 * math.sin(a + 5 * t) * t, 3.14 - 0.04 * t - q * (0.42 - 0.06 * t), 0.02 + 0.70 * t) for t in np.linspace(0, 1, 9)] for q in (0, 0.5, 1)], two_sided=True), 'canvas', (0.80, 0.22, 0.10), P, split=0, dirt=0)
    for i in take(lambda i: i.box and i.is_(0.3, 0.2, 0.01)): a = r.uniform(0, 6); w.add(loft([[(0.02 * math.sin(a + 4 * t) * t, 0.1 - 0.2 * q, -0.15 + 0.3 * t) for t in np.linspace(0, 1, 6)] for q in (0, 1)], two_sided=True), 'canvas', col(i), i.frame, split=0, dirt=0)
    for i in take(lambda i: not i.box and 20 <= i.tris <= 28 and i.is_(0.58, i.size[1], 0.57, tol=0.02) and i.size[1] > 3):   # fallen trunks: tapered, knotted, torn ends
        L = i.size[1]; n = 9; rows = []; ph = r.uniform(0, 6, 4)
        for k in range(n): t = k / (n - 1); rad = (0.30 - 0.07 * t) * (1 + 0.05 * math.sin(5 * t * L + ph[0])); rows.append((rad, -L / 2 + L * t, 0.06 * math.sin(3 * t + ph[1]), 0.05 * math.sin(4 * t + ph[2])))
        V = []; F = []; s_ = 14
        for R_, y, ox, oz in rows: V += [(ox + R_ * (1 + 0.06 * math.sin(3 * a + ph[3] + y)) * math.cos(a), y + (0.12 * r.random() if abs(y) > L / 2 - 0.01 else 0) * (1 if y < 0 else -1), oz + R_ * (1 + 0.06 * math.sin(3 * a + ph[3] + y)) * math.sin(a)) for a in np.arange(s_) * math.tau / s_]
        for k in range(n - 1):
            for a in range(s_): p, q = k * s_ + a, k * s_ + (a + 1) % s_; F += [(p, p + s_, q), (q, p + s_, q + s_)]
        V += [(0, -L / 2 + 0.02, 0), (0, L / 2 - 0.02, 0)]; e = len(V) - 2
        for a in range(s_): F += [(e, a, (a + 1) % s_), (e + 1, (n - 1) * s_ + (a + 1) % s_, (n - 1) * s_ + a)]
        w.add((np.array(V), np.array(F)), 'wood', (0.33, 0.27, 0.21), i.frame, split=0, angle=60)
        for k in range(5): y = r.uniform(-L * 0.4, L * 0.4); a = r.uniform(0, 360); w.add(cyl(0.045, r.uniform(0.15, 0.5), 7, 'x', 0.004, 0.025), 'wood', (0.30, 0.25, 0.20), i.frame @ T(0, y, 0) @ R('y', a) @ T(0.33, 0, 0) @ R('z', 25), split=0)
    if m == 'desert':
        # windpump: braced tower, tail vane, stock tank with water
        legs = take(round_(0.16, 9)); c = np.mean([i.c for i in legs], 0); y = float(g(c[0], c[2])); P = T(c[0], y, c[2]); L = [(-1.05, -1.05, -0.16, -0.16), (1.05, -1.05, 0.16, -0.16), (1.05, 1.05, 0.16, 0.16), (-1.05, 1.05, -0.16, 0.16)]
        for a, b, a1, b1 in L: w.add(tube([(a, -0.4, b), (a1, 9.0, b1)], 0.045, 6), 'steel', RUST, P, split=2)
        lattice(w, P, L, 9.0, 0.0, 1.8, 0.018, RUST); ladder(w, P @ T(0, 0, 1.0) @ R('x', -5.7), 8.4, 0.3); w.add(tube([(0, 0, 0), (0, 9, 0)], 0.022, 6), 'steel', IRON, P, split=0)
        i = take(lambda i: i.box and i.is_(0.3, 0.6, 1.4))[0]; P = i.frame; w.add(rbox((0.24, 0.3, 0.7), 0.04), 'steel', RUST, P @ T(0, 0, 0.55), split=0); w.add(tube([(0, 0, 0.4), (0, 0.05, -0.9)], 0.025, 6), 'steel', GALV, P, split=0); w.add(plate([(-0.7, -0.18), (-0.7, 0.24), (-1.75, 0.5), (-1.6, 0.05), (-1.75, -0.4)], -0.008, 0.008, 0.002), 'steel', GALV, P, split=0.4)
        i = take(round_(4.4, 0.9))[0]; P = i.frame @ T(0, -0.45, 0); w.add(lathe([(2.05, 0.2), (2.08, 0.9), (2.14, 0.93), (2.2, 0.9), (2.2, 0.0)][::-1], 40, 'y'), 'steel', RUST, P, split=0.7); w.add(cyl(2.07, 0.04, 40, b=0), 'glass', (0.10, 0.12, 0.09), P @ T(0, 0.62, 0), split=0, dirt=0); [w.add(ring(2.2, 0.02, 40, 5), 'steel', RUST, P @ T(0, q, 0), split=0) for q in (0.3, 0.62)]; w.add(tube(bend([(-2.6, 0.1, 0), (-2.6, 1.15, 0), (-1.8, 1.15, 0), (-1.8, 0.95, 0)], 0.1), 0.03, 7), 'steel', GALV, P, split=0)
        # caravan: rounded shell, windows, door, stripe, hitch, flat tyres
        b = take(lambda i: i.box and i.is_(7.5, 2.6, 2.6))[0]; take(lambda i: i.box and i.is_(7.6, 0.3, 2.7)); M = b.frame @ T(0, -1.5, 0)
        pr = [(-3.75, 0.55)] + arc(-3.0, 2.05, 0.75, 180, 90, 6) + arc(3.05, 2.1, 0.70, 90, 0, 6) + [(3.75, 0.9), (3.55, 0.55)]
        w.add(plate(pr, -1.25, 1.25, 0.07, axis='z'), 'paint', (0.78, 0.76, 0.70), M, split=0.5, angle=40)
        for sz in (-1, 1): w.add(rbox((7.2, 0.24, 0.02), 0.005), 'paint', (0.55, 0.30, 0.16), M @ T(0, 1.12, sz * 1.255), split=0.8); [w.add(rbox((7.3, 0.02, 0.012), 0), 'steel', GALV, M @ T(0, q, sz * 1.255), split=1.5) for q in (0.75, 1.0, 1.25, 2.55)]
        F = M @ T(0, 0, 1.25); fr = (0.55, 0.55, 0.54); w.window(F @ T(-2.2, 1.85, 0), 1.3, 0.65, fr, bars=(1, 0), cls='steel'); w.window(F @ T(2.2, 1.85, 0), 1.3, 0.65, fr, bars=(1, 0), cls='steel'); w.door(F @ T(0.3, 0.62, 0), 0.75, 1.85, (0.72, 0.70, 0.64), fr, 'paint'); w.add(rbox((0.9, 0.06, 0.4), 0.01), 'steel', IRON, F @ T(0.3, 0.33, 0.3), split=0)
        F = M @ T(0, 0, -1.25) @ R('y', 180); [w.window(F @ T(x, 1.85, 0), 1.2, 0.65, fr, bars=(1, 0), cls='steel') for x in (-2.2, 0, 2.2)]; w.window(M @ T(3.75, 1.75, 0) @ R('y', 90), 1.5, 0.6, fr, bars=(1, 0), cls='steel')
        w.add(rbox((6.8, 0.16, 0.1), 0.01), 'steel', IRON, M @ T(0, 0.48, 0.7), split=1.5); w.add(rbox((6.8, 0.16, 0.1), 0.01), 'steel', IRON, M @ T(0, 0.48, -0.7), split=1.5); w.add(rbox((0.9, 0.28, 0.9), 0.03), 'steel', GALV, M @ T(-0.8, 2.92, 0), split=0.4)
        for sz in (-1, 1): w.add(tube([(3.4, 0.48, sz * 0.7), (4.7, 0.45, 0)], 0.045, 6), 'steel', IRON, M, split=0)
        for x in (-0.8, 0.05):
            for sz in (-1, 1): tyre(w, M @ T(x - 0.6, 0.30, sz * 1.08) @ R('x', 90), 0.34, 0.22)
        for x, z in ((-3.2, 0.9), (-3.2, -0.9), (3.0, 0.9), (3.0, -0.9)): w.add(rbox((0.4, 0.4, 0.4), 0.02), 'concrete', CONC, M @ T(x, 0.2, z), split=0)
        w.add(cyl(0.11, 0.05, 12), 'steel', IRON, M @ T(4.72, 0.5, 0), split=0)
    if m == 'jungle':
        for b in take(lambda i: i.box and i.is_(5, 2.2, 4)):   # stilt hut: split-bamboo walls, thatch in shaggy courses, ladder stair
            M = b.frame @ T(0, -3.7, 0); take(lambda i: near(b.c, 5.6)(i) and (i.is_(5.6, 0.12, 4.4) or i.is_(0.24, 2.6, 0.28) or i.is_(0.9, 1.8, 0.06) or i.is_(1.2, 0.06, 0.3) or i.is_(1.41, 1.0, 1.41)))
            bam = lambda: np.array((0.52, 0.44, 0.27)) * r.uniform(0.8, 1.15)
            for x in (-2.2, 0, 2.2):
                for z in (-1.8, 1.8): w.add(tube([(x + r.uniform(-0.05, 0.05), -0.3, z), (x, 1.3, z + r.uniform(-0.05, 0.05)), (x, 5.0 if x else 2.6, z)], 0.11, 8), 'wood', wood() * 0.85, M, split=0.9)
            for z in (-1.8, 0, 1.8): w.add(tube([(-2.9, 2.42, z), (2.9, 2.42, z)], 0.09, 7), 'wood', wood(), M, split=1.2)
            for k in range(22): w.add(rbox((5.8 / 22 - 0.015, 0.05, 4.7), 0), 'wood', wood(), M @ T(-2.9 + (k + 0.5) * 5.8 / 22, 2.6, 0), split=1.5)
            w.add(rbox((4.8, 2.1, 3.8), 0), 'wood', (0.10, 0.085, 0.06), M @ T(0, 3.68, 0), split=0)
            for F, L in ((T(0, 0, 2.0), 5.0), (T(0, 0, -2.0) @ R('y', 180), 5.0), (T(2.5, 0, 0) @ R('y', 90), 4.0), (T(-2.5, 0, 0) @ R('y', -90), 4.0)):
                n = int(L / 0.14)
                for k in range(n):
                    x = -L / 2 + (k + 0.5) * L / n
                    if F[2, 3] > 1.9 and abs(x) < 0.5: continue
                    if abs(abs(x) - 1.55) < 0.34 and F[2, 3] != 0: w.add(cyl(0.07, 0.95, 6, b=0), 'wood', bam(), M @ F @ T(x, 3.1, 0), split=0); w.add(cyl(0.07, 0.32, 6, b=0), 'wood', bam(), M @ F @ T(x, 4.65, 0), split=0)
                    else: w.add(cyl(0.07, 2.2, 6, b=0), 'wood', bam(), M @ F @ T(x, 3.7 + r.uniform(-0.03, 0.03), 0), split=0)
                for y in (2.95, 3.62, 4.5): w.add(tube([(-L / 2, y, 0.08), (L / 2, y, 0.08)], 0.03, 5), 'wood', bam() * 0.8, M @ F, split=0) if not (F[2, 3] > 1.9) else [w.add(tube([(sx * L / 2, y, 0.08), (sx * 0.5, y, 0.08)], 0.03, 5), 'wood', bam() * 0.8, M @ F, split=0) for sx in (-1, 1)]
            # thatch: overlapping courses on four slopes, each with a ragged lower edge
            for a in range(4):
                Q = M @ R('y', a * 90); ex, ez = (3.15, 2.62) if a % 2 == 0 else (2.62, 3.15); hw = ex; rx = 0.55 if a % 2 == 0 else 0.05; C_ = 7
                for k in range(C_):
                    t0, t1 = k / C_, min(1, (k + 1.45) / C_); row = lambda t, dy, rag: [((hw + (rx - hw) * t) * q, 4.62 + 1.95 * t + dy - (r.uniform(0, 0.12) if rag else 0), (ez + (0.05 if a % 2 == 0 else 0.55) * 0 + (0.05 - ez) * t) + (r.uniform(-0.02, 0.05) if rag else 0)) for q in np.linspace(-1, 1, 19)]
                    w.add(loft([row(t1, 0.05, False), row((t0 + t1) / 2, 0.10, False), row(t0, 0.09, True)], two_sided=True), 'thatch', np.array((0.50, 0.42, 0.24)) * r.uniform(0.85, 1.1), Q, split=0, angle=70)
            w.add(tube([(-0.7, 6.62, 0), (0.7, 6.62, 0)], 0.14, 8), 'thatch', (0.42, 0.35, 0.2), M, split=0)
            for sx in (-1, 1): w.add(rbox((0.07, 3.6, 0.14), 0.01), 'wood', wood(), M @ T(sx * 0.62, 1.3, 3.45) @ R('x', -38.5), split=1)
            for k in range(6): w.add(rbox((1.25, 0.06, 0.26), 0.012), 'wood', wood(), M @ T(0, 0.3 + k * 0.42, 4.6 - k * 0.33), split=0)
            w.add(rbox((1.0, 1.9, 0.05), 0), 'raw:void', (0, 0, 0), M @ T(0, 3.55, 1.94), split=0)
        for n, i in enumerate(take(lambda i: i.box and abs(i.size[0] - 1.5) < 0.01 and abs(i.size[2] - 1.1) < 0.01)):   # ruined wall of fitted blocks
            W_, H, D = i.size; P = i.frame @ T(0, -H / 2, 0); y = 0; k = 0
            while y < H - 0.08:
                h = min(r.uniform(0.28, 0.42), H - y); cuts = np.sort(np.r_[-W_ / 2, r.uniform(-0.35, 0.35) + (0.25 if k % 2 else -0.25), W_ / 2])
                for a, b in zip(cuts, cuts[1:]): w.add(rbox((b - a - 0.015, h - 0.012, D * r.uniform(0.9, 1.04)), 0.045), 'concrete', np.array((0.43, 0.44, 0.37)) * r.uniform(0.75, 1.12), P @ T((a + b) / 2, y + h / 2, r.uniform(-0.03, 0.03)) @ R('y', r.uniform(-2, 2)) @ R('z', r.uniform(-1, 1)), split=0.8)
                y += h; k += 1
        for i in take(round_(0.36, 2.2)): w.add(cyl(0.18, 2.2, 14, r2=0.13), 'steel', GALV, i.frame, split=0.6); w.add(rbox((0.9, 0.2, 0.9), 0.04), 'concrete', CONC, i.frame @ T(0, -1.08, 0)); w.add(rbox((0.3, 0.4, 0.3), 0.03), 'steel', IRON, i.frame @ T(0, 1.05, 0), split=0)
    if m == 'tundra':
        lg = take(lambda i: i.tris == 28 and i.is_(0.39, 2.4, 0.38, tol=0.03))   # stacked firewood with sawn ends
        for i in lg: w.add(cyl(0.185, 2.4, 14, r2=0.17, b=0.012), 'wood', wood() * 0.85, i.frame, split=0.9); [w.add(cyl(0.165, 0.012, 14, b=0), 'wood', (0.62, 0.50, 0.34), i.frame @ T(0, s_ * 1.2, 0), split=0) for s_ in (-1, 1)]
        for i in take(lambda i: i.tris == 72 and i.is_(3.94, 4.6, 4.0, tol=0.1)): tank(w, i.frame @ T(0, -2.3, 0), 2.0, 4.65, np.maximum(col(i), 0.3), 4)
        take(lambda i: i.tris == 72 and i.is_(4.04, 0.3, 4.1, tol=0.1))
        for i in take(round_(0.16, 4.4)): w.add(tube([(0, -2.2, 0), (0, 2.2, 0)], 0.075, 10), 'steel', RUST, i.frame, split=1.2); [w.add(cyl(0.13, 0.05, 12), 'steel', RUST, i.frame @ T(0, y, 0), split=0) for y in (-1.4, 0.2, 1.8)]
        for i in take(lambda i: i.box and i.is_(7, 0.08, 0.08)): w.add(tube([(-3.5, 0, 0), (3.5, 0, 0)], 0.05, 9), 'steel', RUST, i.frame, split=1); [w.add(rbox((0.06, 0.9, 0.06), 0), 'steel', IRON, i.frame @ T(x, -0.45, 0), split=0) for x in (-3.2, 0, 3.2)]; [w.add(ring(0.13, 0.014, 14, 5, 'z'), 'steel', RED, i.frame @ T(x, 0.16, 0.04), split=0) for x in (-1.7, 1.7)]
        fl = take(lambda i: i.box and i.is_(3.2, 0.14, 3.2))   # watchtower
        for i in fl:
            M = i.frame @ T(0, -7, 0); take(lambda j: near(i.c, 3)(j) and (j.is_(3.2, 1.2, 0.08) or j.is_(0.08, 1.2, 3.2) or j.is_(3.8, 0.1, 3.8) or j.is_(0.19, 7.0, 0.22, tol=0.04))); L = [(-1.25, -1.25, -1.0, -1.0), (1.25, -1.25, 1.0, -1.0), (1.25, 1.25, 1.0, 1.0), (-1.25, 1.25, -1.0, 1.0)]
            for a, b, a1, b1 in L: w.add(tube([(a, -0.4, b), (a1, 7, b1)], 0.10, 8), 'wood', wood() * 0.85, M, split=1.2)
            for k in range(4):
                a, b = L[k][:2]; a2, b2 = L[(k + 1) % 4][:2]
                for y0, y1 in ((0.3, 3.4), (3.6, 6.8)): f = lambda y: 1 - 0.2 * y / 7; w.add(tube([(a * f(y0), y0, b * f(y0)), (a2 * f(y1), y1, b2 * f(y1))], 0.05, 6), 'wood', wood(), M, split=1.5); w.add(tube([(a2 * f(y0), y0, b2 * f(y0)), (a * f(y1), y1, b * f(y1))], 0.05, 6), 'wood', wood(), M, split=1.5)
            for k in range(16): w.add(rbox((0.19, 0.06, 3.3), 0), 'wood', wood(), M @ T(-1.5 + k * 0.2, 7.03, 0), split=1.6)
            for F in (T(0, 7.1, 1.56), T(0, 7.1, -1.56) @ R('y', 180), T(1.56, 7.1, 0) @ R('y', 90), T(-1.56, 7.1, 0) @ R('y', -90)): w.boards(M @ F @ T(0, 0, -0.04), 3.2, 1.1, wood(), 0.2, 0.035, seed=5); w.add(rbox((3.3, 0.06, 0.14), 0.01), 'wood', wood(), M @ F @ T(0, 1.14, 0), split=1.5)
            for sx in (-1, 1):
                for sz in (-1, 1): w.add(rbox((0.12, 2.2, 0.12), 0.012), 'wood', wood(), M @ T(sx * 1.52, 8.15, sz * 1.52), split=1)
            w.corrugated(M @ T(0, 9.3, 0) @ R('x', 5), 4.0, 4.0, (0.44, 0.44, 0.42)); ladder(w, M @ T(0.4, 0, 1.45) @ R('x', -2.0), 7.1, 0.45, 0.32, TIMBER)
    if m == 'antarctic':
        mods = take(lambda i: i.box and i.is_(8, 3, 5.6)); take(lambda i: i.box and (i.is_(8.2, 0.2, 5.8) or i.is_(1.2, 0.8, 0.04) and i.c[1] > mods[0].c[1] - 1.5 and np.hypot(*(i.c - mods[1].c)[[0, 2]]) < 16)); legs = take(round_(0.36, 3.0)); mods.sort(key=lambda i: i.c[0])
        for n, b in enumerate(mods):
            M = b.frame @ T(0, -1.5, 0); c = col(b); q = 0.7; sec = [(-2.8, q), (-2.8, 3 - q), (-2.8 + q, 3.0), (2.8 - q, 3.0), (2.8, 3 - q), (2.8, q), (2.8 - q, 0), (-2.8 + q, 0)]
            w.add(plate(sec, -3.98, 3.98, 0.05), 'paint', c, M, split=0.7, angle=30)
            for x in np.arange(-3.2, 3.3, 1.6): w.add(plate([(z * 1.008, 1.5 + (y - 1.5) * 1.012) for z, y in sec], x - 0.03, x + 0.03, 0.006), 'paint', np.array(c) * 0.82, M, split=1.0, angle=30)
            for x in (-3.9, 3.9): w.add(plate([(z * 1.02, 1.5 + (y - 1.5) * 1.03) for z, y in sec], x - 0.1, x + 0.1, 0.02), 'paint', (0.82, 0.84, 0.84), M, split=0.8, angle=30)
            for sz in (1, -1):
                F = M @ T(0, 0, sz * 2.8) @ R('y', 0 if sz > 0 else 180)
                for x in ((-2, 0, 2) if n != 0 or sz < 0 else (0, 2)):
                    w.add(rbox((1.45, 1.05, 0.10), 0.09), 'paint', (0.82, 0.84, 0.84), F @ T(x, 1.72, 0.02), split=0.6); w.add(rbox((1.2, 0.8, 0.03), 0.002), 'raw:window_lit' if sz > 0 else 'glass', GLASS, F @ T(x, 1.72, 0.07), split=0, dirt=0); [w.add(rbox((0.03, 0.8, 0.02), 0), 'steel', IRON, F @ T(x + dx, 1.72, 0.09), split=0) for dx in (-0.6, 0, 0.6)]; w.add(rbox((1.23, 0.03, 0.02), 0), 'steel', IRON, F @ T(x, 1.32, 0.09), split=0)
                w.add(tube([(-3.9, 0.42, 0.06), (3.9, 0.42, 0.06)], 0.05, 7), 'steel', GALV, F, split=1.5)
            # roof kit: rail, vents, dome, antennas
            for sz in (-1, 1): w.add(tube([(-3.8, 3.9, sz * 1.9), (3.8, 3.9, sz * 1.9)], 0.022, 6), 'steel', YELLOW, M, split=2); [w.add(tube([(x, 3.0, sz * 1.9), (x, 3.9, sz * 1.9)], 0.022, 6), 'steel', YELLOW, M, split=0) for x in np.linspace(-3.8, 3.8, 5)]
            w.add(rbox((1.4, 0.6, 1.0), 0.04), 'steel', GALV, M @ T(-1.5, 3.3, 0), split=0.5); w.add(cyl(0.09, 1.1, 10), 'steel', IRON, M @ T(1.2, 3.5, -0.8), split=0); w.add(cyl(0.15, 0.12, 10, r2=0.05), 'steel', IRON, M @ T(1.2, 4.1, -0.8), split=0)
            if n == 1: w.add(lathe([(0.55, 0), (0.62, 0.3), (0.5, 0.72), (0.25, 0.92), (0, 0.98)], 20, 'y'), 'paint', WHITE, M @ T(2.4, 3.0, 0.5), split=0)
            if n == 2: w.add(tube([(2.8, 3, -1), (2.8, 7.2, -1)], 0.03, 6), 'steel', GALV, M, split=2); [w.add(tube([(2.8 - L_, y, -1), (2.8 + L_, y, -1)], 0.012, 5), 'steel', GALV, M, split=0) for y, L_ in ((7.0, 0.5), (6.6, 0.7), (6.2, 0.9))]
            for sx in (-1, 1): w.add(rbox((0.24, 0.26, 5.2), 0.02), 'steel', IRON, M @ T(sx * 3.0, -0.12, 0), split=1.2)
        for i in legs: P = i.frame @ T(0, -1.5, 0); w.add(rbox((0.26, 3.0, 0.26), 0.03), 'steel', (0.42, 0.45, 0.47), P @ T(0, 1.4, 0), split=0.7); w.add(cyl(0.09, 1.4, 12), 'steel', GALV, P @ T(0.28, 1.5, 0), split=0); w.add(rbox((1.1, 0.14, 1.1), 0.03), 'steel', IRON, P @ T(0, 0.02, 0), split=0.6)
        for b in mods: M = b.frame @ T(0, -4.5, 0); [w.add(tube([(sx * 3, 0.3, sz * 2.1), (sx * 3, 2.6, -sz * 2.1)], 0.03, 6), 'steel', GALV, M, split=2) for sx in (-1, 1) for sz in (-1, 1)]
        for i in take(lambda i: i.box and i.is_(2, 2.2, 1.2)):   # bellows link between modules
            for k in range(6): w.add(rbox((0.13, 2.25, 1.35), 0.06), 'rubber', (0.30, 0.31, 0.32), i.frame @ T(-0.42 + k * 0.168, 0, 0), split=0.6)
            w.add(rbox((1.0, 2.05, 1.15), 0), 'rubber', BLACK, i.frame, split=0)
        st = take(lambda i: i.box and (i.is_(1.0, 0.06, 0.3) or i.is_(1.1, 1.0, 3.0)))   # grated stair and landing to the first module
        if st:
            land = next(i for i in st if i.is_(1.1, 1.0, 3.0)); tr = sorted([i for i in st if i is not land], key=lambda i: i.c[1]); M = T(land.c[0], tr[0].c[1] - 0.25, mods[0].c[2]); y1 = 3.05; w.add(rbox((1.9, 0.08, 1.5), 0.01), 'steel', IRON, M @ T(0, y1, 3.6), split=0.8)
            w.door(M @ T(0, y1 + 0.05, 2.8), 0.95, 2.05, (0.80, 0.82, 0.82), (0.45, 0.47, 0.48), 'paint', glass=True)
            for k in range(10): w.add(rbox((1.0, 0.04, 0.26), 0.004), 'steel', GALV, M @ T(0, y1 - 0.29 * (k + 1), 4.42 + k * 0.26), split=0)
            for sx in (-1, 1):
                w.add(tube([(sx * 0.53, y1, 4.35), (sx * 0.53, 0.0, 7.05)], 0.045, 6), 'steel', IRON, M, split=1.5); w.add(tube(bend([(sx * 0.53, 1.0, 7.0), (sx * 0.53, y1 + 1.0, 4.35), (sx * 0.9, y1 + 1.0, 4.3), (sx * 0.9, y1 + 1.0, 2.95)], 0.1), 0.022, 6), 'steel', YELLOW, M, split=1.5)
                for z, y in ((7.0, 0.05), (5.65, 1.55), (4.35, y1)): w.add(tube([(sx * 0.53, y, z), (sx * 0.53, y + 1.0, z)], 0.02, 6), 'steel', YELLOW, M, split=0)
                w.add(tube([(sx * 0.85, 0, 4.2), (sx * 0.85, y1, 4.2)], 0.05, 7), 'steel', IRON, M, split=0)
        for i in take(lambda i: i.tris == 440 and i.is_(6.8, 6.8, 6.8, tol=0.1)):   # radome: faceted panels with proud seams
            ico = trimesh.creation.icosphere(2, 3.38); w.add((ico.vertices.copy(), ico.faces.copy()), 'paint', (0.84, 0.86, 0.87), i.frame, split=0, angle=1, dirt=0); e = np.unique(np.sort(trimesh.creation.icosphere(1, 3.40).edges, 1), axis=0); vv = trimesh.creation.icosphere(1, 3.40).vertices
            for a, b in e: mid = (vv[a] + vv[b]) / 2; mid = mid / np.linalg.norm(mid) * 3.40; w.add(tube([vv[a], mid, vv[b]], 0.025, 4, caps=False), 'paint', (0.70, 0.73, 0.75), i.frame, split=0, dirt=0)
        for i in take(lambda i: i.tris == 64 and i.is_(5.2, 3.2, 5.2, tol=0.1)): P = i.frame @ T(0, -1.6, 0); w.add(cyl(2.6, 3.2, 32, r2=2.3, b=0.05), 'paint', (0.76, 0.78, 0.79), P @ T(0, 1.6, 0), split=0.7); [w.add(ring(2.6 - 0.3 * y / 3.2, 0.035, 32, 5), 'steel', GALV, P @ T(0, y, 0), split=0) for y in (0.9, 1.9, 3.1)]; w.door(P @ T(0, 0.1, 2.52) @ R('x', -5.4), 0.95, 2.0, (0.66, 0.22, 0.16), (0.45, 0.47, 0.48), 'paint'); ladder(w, P @ R('y', 90) @ T(0, 0, 2.72) @ R('x', -5.4), 3.6)
        for i in take(lambda i: i.tris == 40 and i.is_(0.76, 14.0, 0.8, tol=0.1)):   # turbine tower and nacelle
            P = i.frame @ T(0, -7, 0); w.add(cyl(0.42, 14, 24, r2=0.24, b=0.01), 'paint', WHITE, P @ T(0, 7, 0), split=0.8); [w.add(ring(0.42 - 0.18 * y / 14 + 0.01, 0.022, 24, 5), 'paint', (0.62, 0.64, 0.64), P @ T(0, y, 0), split=0) for y in (0.15, 4.7, 9.4)]; w.add(rbox((1.8, 0.4, 1.8), 0.08), 'concrete', (0.66, 0.68, 0.69), P @ T(0, 0, 0)); w.door(P @ T(0, 0.3, 0.41), 0.5, 1.5, (0.7, 0.7, 0.68), (0.5, 0.5, 0.5), 'paint')
            pr = [(0, -1.5), (0.30, -1.45), (0.42, -1.1), (0.44, 0.1), (0.36, 0.42), (0, 0.45)]; w.add(lathe(pr, 20, 'z'), 'paint', WHITE, P @ T(0, 14.2, 0.0), split=0.5, dirt=0); w.add(tube([(0, 14.6, -1.0), (0, 15.2, -1.0)], 0.015, 5), 'steel', IRON, P, split=0); w.add(rbox((0.3, 0.03, 0.03), 0), 'steel', IRON, P @ T(0, 15.1, -1.0), split=0)
        for i in take(lambda i: i.tris == 340):   # fuel bladders: pillow with seams, straps, filler
            P = i.M; rows = []
            for u in np.linspace(-1, 1, 15): rows.append([(2.75 * math.copysign(abs(u) ** 0.9, u), 0.62 * (1 - abs(u) ** 5) ** 0.6 * (1 - abs(v) ** 4) ** 0.6 + 0.02 * math.sin(v * 9 + u * 7), 1.05 * v * (1 - 0.06 * u * u)) for v in np.linspace(-1, 1, 13)])
            w.add(xf(loft(rows), R('y', 0)), 'rubber', (0.20, 0.21, 0.19), T(i.c[0], i.c[1] - 0.45, i.c[2]) @ R('y', math.degrees(0.2)) @ S(1, 1.6, 1), split=0, angle=70); Q = T(i.c[0], i.c[1] - 0.45, i.c[2]) @ R('y', math.degrees(0.2)); w.add(cyl(0.12, 0.12, 14), 'steel', IRON, Q @ T(0.9, 1.04, 0), split=0); w.add(tube(bend([(0.9, 1.1, 0), (0.9, 1.25, 0), (1.6, 1.15, 0.7), (1.7, 0.2, 1.25), (2.2, 0.05, 1.7)], 0.3), 0.04, 7), 'rubber', BLACK, Q, split=0)
        cat = take(lambda i: i.box and i.is_(4.6, 1.3, 2.4))   # snowcat: hull, glazed cab, plough, tracks with road wheels
        if cat:
            M = cat[0].frame @ T(0, -0.7, 0); take(lambda i: near(cat[0].c, 4)(i) and (i.is_(2.0, 1.1, 2.2) or i.is_(4.8, 0.5, 0.6))); c = np.array((0.66, 0.30, 0.12))
            w.add(plate([(-2.3, 0.62), (2.1, 0.62), (2.3, 0.85), (2.15, 1.2), (0.95, 1.35), (-2.3, 1.35)], -0.85, 0.85, 0.05, axis='z'), 'paint', c, M, split=0.4, angle=35); w.add(plate([(-0.75, 1.3), (1.0, 1.3), (0.72, 2.28), (-0.7, 2.34)], -0.95, 0.95, 0.07, axis='z'), 'paint', c, M, split=0.4, angle=35)
            for sz in (-1, 1):
                for x, W_ in ((-0.35, 0.55), (0.35, 0.62)): w.add(rbox((W_, 0.58, 0.02), 0.004), 'glass', GLASS, M @ T(x, 1.86, sz * 0.955), split=0, dirt=0); w.add(rbox((W_ + 0.08, 0.66, 0.015), 0.006), 'rubber', BLACK, M @ T(x, 1.86, sz * 0.947), split=0)
                w.add(rbox((0.14, 0.03, 0.03), 0), 'steel', GALV, M @ T(0.1, 1.48, sz * 0.96), split=0)
            w.add(rbox((0.02, 0.62, 1.5), 0.004), 'glass', GLASS, M @ T(0.88, 1.86, 0) @ R('z', 16), split=0, dirt=0); w.add(rbox((0.02, 0.1, 1.55), 0), 'rubber', BLACK, M @ T(0.98, 1.5, 0) @ R('z', 16), split=0); [w.add(cyl(0.09, 0.07, 12, 'x'), 'steel', GALV, M @ T(2.24, 1.02, z), split=0) for z in (-0.6, 0.6)]; w.add(rbox((1.4, 0.12, 1.75), 0.03), 'paint', np.array(c) * 0.9, M @ T(-1.5, 1.42, 0), split=0.5); w.add(tube(bend([(-1.0, 1.4, 0.7), (-1.0, 2.6, 0.7), (-1.15, 2.7, 0.7)], 0.05), 0.05, 8), 'steel', RUST, M, split=0)
            w.add(loft([[(2.75 + 0.25 * math.cos(math.radians(a)) , 0.55 + 0.5 * math.sin(math.radians(a)), z) for z in (-1.35, 0, 1.35)] for a in np.linspace(130, 230, 9)], two_sided=True), 'paint', YELLOW, M, split=0.6); [w.add(tube([(2.0, 0.75, sz * 0.6), (2.55, 0.5, sz * 0.8)], 0.05, 6), 'steel', IRON, M, split=0) for sz in (-1, 1)]
            for sz in (-1, 1):
                K = M @ T(0, 0, sz * 1.1); p = arc(-1.95, 0.40, 0.36, 90, 270, 8) + arc(1.95, 0.40, 0.36, -90, 90, 8); w.add(tube([(x, y, 0) for x, y in p], 0.02, 4, closed=True), 'steel', IRON, K, split=0)
                P_ = np.array(p + p[:1]); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P_, axis=0), axis=1))]
                for q in np.arange(0, d[-1], 0.17): x, y = np.interp(q, d, P_[:, 0]), np.interp(q, d, P_[:, 1]); x2, y2 = np.interp(q + 0.02, d, P_[:, 0]), np.interp(q + 0.02, d, P_[:, 1]); w.add(rbox((0.13, 0.045, 0.6), 0.008), 'rubber', BLACK, K @ T(x, y, 0) @ R('z', math.degrees(math.atan2(y2 - y, x2 - x))), split=0)
                for x in np.linspace(-1.95, 1.95, 6): w.add(cyl(0.30, 0.3, 18, 'z', 0.03), 'rubber', TYRE, K @ T(x, 0.38, 0), split=0); w.add(cyl(0.16, 0.34, 14, 'z', 0.02), 'steel', RUST, K @ T(x, 0.38, 0), split=0)
