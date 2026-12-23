"""Rebuilds the four start bunkers: models/bunker_<map>.glb from the layout in data/bunker_<map>.json and, for the case
board and the odd things standing round the head-house, the browser game's export in tools/world_src/ (bake_bunker.mjs).
 - the rooms' walls, floors and ceilings: flat panels with a wall/floor/ceiling tile (bunker_tiles.py) and one light map,
   traced from the lamps with soft shadows, one bounce and corner darkening (materials "B_shell_*")
 - everything in the rooms: meshkit parts with the same light in their vertex colours (materials "B_<class>")
 - lamps, screens, signs and the case board: "glow_*", drawn as they are, over LIT_MAX
 - the head-house and blast door: sun-lit "S_<class>" parts like every other building.
Positions, sizes and colliders of what was there stay; new floor-standing things add colliders to the json.
Needs meshkit's packages and Pillow.   python3 godot/tools/build_bunker.py [map ...]"""
import json, math, os, sys
import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import meshkit as mk
from meshkit import T, S, R, rbox, lathe, cyl, tube, bend, ring, loft, quad, join, xf, lin, srgb, Kit, LIT_MAX
import detail_world as dw
from bunker_tiles import BUNK, tiles, hexc
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, '..'); TMP = '/tmp/bunker_build'
H, HW, HD, SW, HWH, AW, AH, ZA, HC = 2.7, 9.5, 3.5, 0.8, 1.05, 3.9, 3.6, 7.1, 12.5   # layout of src/02y_bunker.js
LM = 1024   # light map size
DARK = (0.25, 0.255, 0.26); STEEL = (0.50, 0.51, 0.51); LINEN = (0.85, 0.86, 0.83); WOOD = (0.47, 0.37, 0.26); BRASS = (0.62, 0.50, 0.28)

def solid(sh):
    """A closed loft, turned right side out."""
    V, F = sh; t = (V - V.mean(0))[F]; return (V, F) if np.einsum('ij,ij->i', t[:, 0], np.cross(t[:, 1], t[:, 2])).sum() > 0 else (V, F[:, ::-1])

class Bunker:
    def __init__(s, m):
        s.m = m; s.cfg = BUNK[m]; s.seed = {'desert': 3, 'antarctic': 5, 'jungle': 7, 'tundra': 11}[m]; s.bk = json.load(open(f'{ROOT}/data/bunker_{m}.json')); s.rng = np.random.default_rng(s.seed)
        s.k = Kit(); s.k.node('rooms', (s.bk['x'], s.bk['fy'], s.bk['z'])); s.charts = []; s.pics = []; s.METAL = tuple(float(x) for x in hexc(s.cfg['metal'])); s.CLOTH = tuple(float(x) for x in hexc(s.cfg['blanket'])); s.ACC = tuple(float(x) for x in hexc(s.cfg['accent']))
        s.rise = s.bk['top'] - s.bk['fy']; s.S0, s.S1 = s.bk['s0'], s.bk['s1']; s.cols = []; s.noocc = Kit(); s.noocc.node('rooms')
        sm, am = (s.S1 + HC) / 2, (ZA + HC) / 2
        s.lamps = [((-1.6, H - 0.10, 0), 'x', 1.25, (1, .98, .93)), ((1.6, H - 0.10, 0), 'x', 1.25, (1, .98, .93)), ((-7, H - 0.10, 0), 'x', 1.5, (.9, 1, 1.04)), ((7, H - 0.10, -0.4), 'x', 0.95, (1.06, .9, .7)), ((SW - 0.12, s.cl(sm) - 0.6, sm), 'y', 0.75, (1, .97, .9)),
                   ((0, s.rise + 2.3, s.S1 - 0.1), 'x', 0.55, (.92, .97, 1.06)), ((0, H - 0.10, HD + (ZA - HD) / 2), 'z', 0.95, (1, .97, .9)), ((-1.9, AH - 0.12, am), 'z', 1.45, (.95, 1, 1.03)), ((1.9, AH - 0.12, am), 'z', 1.45, (.95, 1, 1.03))]
    def cl(s, z): return H + (z - HC) / (s.S1 - HC) * (s.rise + 2.45 - H)   # stairwell ceiling
    # ---- the shell: flat charts, each with its place in the light map
    def chart(s, o, u, v, poly, n, mat, tuv): s.charts.append(dict(o=np.array(o, float), u=np.array(u, float), v=np.array(v, float), p=np.array(poly, float), n=np.array(n, float), mat=mat, tuv=tuv, k=1.0))
    def wall(s, ax, az, bx, bz, y0, y1, n):
        L = math.hypot(bx - ax, bz - az); d = ((bx - ax) / L, 0, (bz - az) / L); along = abs(d[0]) > 0.5
        s.chart((ax, 0, az), d, (0, 1, 0), [(0, y0), (L, y0), (L, y1), (0, y1)], (n[0], 0, n[1]), 'wall', lambda P: np.stack([P[:, 0] if along else P[:, 2], s.up(P[:, 1])], -1))
    @staticmethod
    def up(y): y = np.asarray(y, float); return np.where(y > H, 2 * H - y, y)   # above a tile's height the picture is mirrored, so no skirting line up there
    def slab(s, x0, z0, x1, z1, y, up, mat): s.chart((x0, y, z0), (1, 0, 0), (0, 0, 1), [(0, 0), (x1 - x0, 0), (x1 - x0, z1 - z0), (0, z1 - z0)], (0, 1 if up else -1, 0), mat, lambda P: P[:, [0, 2]])
    def shell(s):
        w, S0, S1, rise = s.wall, s.S0, s.S1, s.rise
        s.slab(-HW, -HD, HW, HD, 0, True, 'floor'); s.slab(-HW, -HD, HW, HD, H, False, 'ceil')
        w(-HW, -HD, HW, -HD, 0, H, (0, 1)); w(-HW, -HD, -HW, HD, 0, H, (1, 0)); w(HW, -HD, HW, HD, 0, H, (-1, 0)); w(-HW, HD, -SW, HD, 0, H, (0, -1)); w(SW, HD, HW, HD, 0, H, (0, -1)); w(-SW, HD, SW, HD, 2.15, H, (0, -1))
        for px in (-4.5, 4.5):
            for q in (-1, 1): w(px + q * .1, -HD, px + q * .1, -.6, 0, H, (q, 0)); w(px + q * .1, .6, px + q * .1, HD, 0, H, (q, 0)); w(px + q * .1, -.6, px + q * .1, .6, 2.15, H, (q, 0))
        s.slab(-HWH, HD, HWH, ZA, 0, True, 'floor'); s.slab(-HWH, HD, HWH, ZA, H, False, 'ceil'); w(-SW, HD, SW, HD, 2.15, H, (0, 1)); s.slab(-AW, ZA, AW, HC, 0, True, 'floor'); s.slab(-AW, ZA, AW, HC, AH, False, 'ceil')
        for q in (-1, 1):
            w(q * SW, HD, q * HWH, HD, 0, H, (0, 1)); w(q * HWH, HD, q * HWH, ZA, 0, H, (-q, 0)); w(q * AW, ZA, q * AW, HC, 0, AH, (-q, 0)); w(q * AW, ZA, q * HWH, ZA, 0, AH, (0, 1)); w(q * AW, HC, q * SW, HC, 0, AH, (0, -1))
        w(-HWH, ZA, HWH, ZA, H, AH, (0, 1)); w(-SW, HC, SW, HC, 2.15, AH, (0, -1))
        for x in (-2.15, 2.15):   # columns
            for z in (ZA + 1.45, HC - 1.45):
                a = 0.23
                w(x - a, z - a, x + a, z - a, 0, AH - .34, (0, -1)); w(x - a, z + a, x + a, z + a, 0, AH - .34, (0, 1)); w(x - a, z - a, x - a, z + a, 0, AH - .34, (-1, 0)); w(x + a, z - a, x + a, z + a, 0, AH - .34, (1, 0))
        for z in (ZA + 1.45, HC - 1.45):   # beams
            for q in (-1, 1): w(-AW, z + q * .2, AW, z + q * .2, AH - .34, AH, (0, q))
            s.slab(-AW, z - .2, AW, z + .2, AH - .34, False, 'ceil')
        # the stairwell: walls between the ramp and the sloping ceiling, with the dado following the flight
        Z1 = S1 + 0.4; ramp = lambda z: np.clip((np.asarray(z, float) - S0) / (S1 - S0), 0, 1) * rise
        for q in (-1, 1): s.chart((q * SW, 0, HC), (0, 0, 1), (0, 1, 0), [(0, -.02), (S0 - HC, -.02), (S1 - HC, rise - .3), (Z1 - HC, rise - .02), (Z1 - HC, s.cl(Z1)), (0, s.cl(HC))], (-q, 0, 0), 'wall', lambda P: np.stack([P[:, 2], s.up(np.clip(P[:, 1] - ramp(P[:, 2]), 0, 2 * H))], -1))
        L = math.hypot(Z1 - HC, s.cl(Z1) - H); v = np.array([0, (s.cl(Z1) - H) / L, (Z1 - HC) / L]); s.chart((-SW, H, HC), (1, 0, 0), v, [(0, 0), (2 * SW, 0), (2 * SW, L), (0, L)], (0, -v[2], v[1]), 'ceil', lambda P: P[:, [0, 2]])
        s.nst = max(8, round(rise / 0.19)); s.tr = (S1 - S0) / s.nst; s.rs = rise / s.nst
        for i in range(-1, s.nst):
            z0, z1, y = (HC, S0, 0.001) if i < 0 else (S0 + s.tr * i, S0 + s.tr * (i + 1), s.rs * (i + 1)); s.slab(-SW, z0, SW, z1, y, True, 'step'); s.charts[-1].update(k=1.6, tread=i)
            if i >= 0: s.wall(-SW, z0, SW, z0, y - s.rs, y, (0, -1)); s.charts[-1].update(mat='step', k=1.6, tuv=lambda P, i=i: np.stack([P[:, 0] + i * .37, P[:, 1]], -1))
    # ---- parts
    def add(s, sh, cls, col, M=None, split=0.6, angle=50): s.k.add(sh, cls, col, M, 'rooms', angle=angle, split=split)
    def box(s, cls, col, w, h, d, x, y, z, ry=0, b=0.008, rx=0, split=0.6): s.add(rbox((w, h, d), b), cls, col, T(x, y, z) @ R('y', ry) @ R('x', rx), split)
    def lampbox(s, L, i):
        """A fluorescent batten: tray, end caps, two tubes; the tubes glow."""
        (x, y, z), ax, _, c = L; M = T(x, y + 0.10, z) @ (R('y', 90) if ax == 'z' else np.eye(4)); n = s.noocc; g = 'raw:glow_lamp%d' % i; s.glow[g] = c
        n.add(rbox((1.30, 0.045, 0.24), 0.006), 'steel', (.72, .73, .72), M @ T(0, -.022, 0), 'rooms', split=.4)
        for q in (-1, 1): n.add(rbox((0.05, 0.075, 0.24), 0.006), 'plastic', (.75, .75, .72), M @ T(q * .625, -.06, 0), 'rooms', split=0); n.add(rbox((1.2, 0.03, 0.012), 0), 'steel', (.8, .8, .79), M @ T(0, -.058, q * .114), 'rooms', split=.4); n.add(cyl(0.017, 1.20, 10, 'x', b=0), g, (1, 1, 1), M @ T(0, -.068, q * .052), 'rooms', split=0)
    def pic(s, im, gain, c, r, u):
        """A drawn picture on a wall or screen: im, brightness, centre, half-width and half-height vectors."""
        c, r, u = (np.array(q, float) for q in (c, r, u)); s.pics.append((im, gain, [c - r - u, c + r - u, c + r + u, c - r + u]))
    def locker(s, M, face, num):
        """A steel locker, front on +z: carcass, door with a rolled edge, louvres, handle, number plate, feet."""
        w, h, d = .52, 1.95, .5; a = s.add; a(rbox((w - .006, h - .08, d - .03), .006), 'paint', face, M @ T(0, h / 2 + .04, -.015)); a(rbox((w - .04, .08, d - .08), 0), 'paint', DARK, M @ T(0, .04, -.02)); a(rbox((w - .035, h - .13, .022), .006), 'paint', face, M @ T(0, h / 2 + .04, d / 2 - .012))
        for y0 in (1.58, .32):
            for l in range(5): a(rbox((.27, .007, .016), 0), 'paint', face, M @ T(0, y0 + l * .042, d / 2 + .004) @ R('x', 32), 0); a(rbox((.27, .018, .003), 0), 'plastic', (.03, .03, .03), M @ T(0, y0 - .014 + l * .042, d / 2 - .0005), 0)
        a(rbox((.035, .15, .012), .004), 'steel', STEEL, M @ T(.17, 1.02, d / 2 + .003), 0); a(tube(bend([(.17, .97, d / 2), (.17, .97, d / 2 + .035), (.17, 1.07, d / 2 + .035), (.17, 1.07, d / 2)], .02, 3), .006, 6), 'steel', STEEL, M, 0); a(rbox((.10, .045, .003), 0), 'plastic', (.85, .84, .78), M @ T(0, 1.46, d / 2), 0)
        for y in (.35, 1.02, 1.68): a(cyl(.008, .07, 6, b=0), 'steel', STEEL, M @ T(-w / 2 + .018, y, d / 2), 0)
    def chair(s, M):
        a = s.add; a(cyl(.028, .30, 12), 'steel', STEEL, M @ T(0, .27, 0), 0); a(cyl(.05, .12, 12), 'plastic', DARK, M @ T(0, .13, 0), 0)
        for i in range(5):
            A = M @ R('y', i * 72 + 12); a(rbox((.29, .03, .045), .006), 'plastic', DARK, A @ T(.15, .10, 0) @ R('z', -6), 0); a(cyl(.028, .035, 12, 'z'), 'rubber', DARK, A @ T(.28, .03, 0), 0)
        cush = lambda w, h, d: loft([[(x * w / 2 * (1 - .10 * abs(z) ** 3), h * (1 - .55 * max(abs(x), abs(z)) ** 4), z * d / 2 * (1 - .10 * abs(x) ** 3)) for x in np.linspace(-1, 1, 9)] for z in np.linspace(-1, 1, 9)])
        a(cush(.50, .09, .48), 'canvas', (.24, .25, .27), M @ T(0, .44, 0), 0); a(rbox((.48, .035, .46), .012), 'plastic', DARK, M @ T(0, .435, 0), 0)
        B = M @ T(0, .84, .25) @ R('x', -80 + 180); a(cush(.46, .08, .50), 'canvas', (.24, .25, .27), M @ T(0, .86, .235) @ R('x', -82), 0); a(rbox((.44, .48, .025), .01), 'plastic', DARK, M @ T(0, .86, .252) @ R('x', 8), 0); a(tube(bend([(0, .42, .12), (0, .42, .285), (0, .80, .285)], .06), .018, 8), 'steel', STEEL, M, 0)
        for q in (-1, 1): a(tube(bend([(q * .22, .43, .08), (q * .29, .43, .08), (q * .29, .66, .08)], .04), .013, 6), 'steel', STEEL, M, 0); a(rbox((.055, .03, .27), .012), 'rubber', DARK, M @ T(q * .29, .67, .04), 0)
    def monitor(s, M, im):
        a = s.add; a(rbox((.74, .46, .035), .010), 'plastic', DARK, M @ T(0, .44, 0)); a(rbox((.46, .28, .05), .018), 'plastic', DARK, M @ T(0, .44, -.035), 0); a(rbox((.07, .26, .035), .006), 'plastic', DARK, M @ T(0, .15, -.045), 0); a(cyl(.13, .018, 24), 'plastic', DARK, M @ T(0, .01, -.02) , 0); a(rbox((.008, .008, .004), 0), 'plastic', (.3, .9, .4), M @ T(.33, .222, .018), 0)
        o = M @ np.array([0, .447, .0185, 1]); s.pic(im, 1.5, o[:3], M[:3, 0] * .348, M[:3, 1] * .208)
        a(tube(bend([(0, .30, -.06), (0, .12, -.10), (.1, .02, -.14)], .1), .006, 5), 'rubber', DARK, M, 0)
    def keyboard(s, M):
        a = s.add; a(rbox((.44, .018, .15), .004), 'plastic', DARK, M @ T(0, .01, 0) @ R('x', 4), 0)
        for r in range(5):
            x = -.205
            while x < .20:
                w = .0165 if not (r == 4 and -.10 < x < .02) else .10; a(rbox((w, .008, .0165), 0), 'plastic', (.21, .215, .22), M @ T(x + w / 2, .024 - (r - 2) * .0018, -.052 + r * .0235), 0); x += w + (.0035 if s.rng.random() > .12 else .012)
        a(loft([[(x * .03 * (1 - .2 * z * z), .03 * (1 - x * x * .7) * (1 - z * z * .6), z * .052) for x in np.linspace(-1, 1, 6)] for z in np.linspace(-1, 1, 6)]), 'plastic', DARK, M @ T(.30, .002, .01), 0)
    def mug(s, x, y, z, c): s.add(lathe([(0, 0), (.037, 0), (.040, .004), (.040, .092), (.037, .094), (.035, .09), (.035, .012), (0, .012)], 16, 'y'), 'plastic', c, T(x, y, z), 0); s.add(tube([(.038 + .027 * math.sin(t), .047 + .028 * math.cos(t), 0) for t in np.linspace(.1, math.pi - .1, 8)], .005, 6), 'plastic', c, T(x, y, z) @ R('y', s.rng.uniform(0, 360)), 0)
    def books(s, M, n, h=.29):
        x = 0
        for i in range(n): t = s.rng.uniform(.03, .07); c = [(.13, .16, .22), (.35, .12, .10), (.16, .24, .17), (.55, .52, .44), (.10, .10, .11), s.ACC][s.rng.integers(6)]; q = h * s.rng.uniform(.9, 1); s.add(rbox((t - .003, q, .23), .004), 'plastic', c, M @ T(x + t / 2, q / 2, 0), 0); s.add(rbox((t * .6, .07, .002), 0), 'plastic', (.86, .85, .8), M @ T(x + t / 2, q * .68, .116), 0); x += t
    def paper(s, x, y, z, ry, w=.21, h=.297): s.add(rbox((w, .0015, h), 0), 'plastic', (.86, .85, .80), T(x, y, z) @ R('y', ry), 0)
    def frame(s, x, z, w, axis, depth=.26, h=2.15):
        """Pressed steel door frame round an opening w wide, across the given axis."""
        M = T(x, 0, z) @ (R('y', 90) if axis == 'z' else np.eye(4)); c = s.METAL
        for q in (-1, 1): s.add(rbox((.07, h + .06, depth), .010), 'paint', c, M @ T(q * (w / 2 + .015), h / 2 + .03, 0)); s.add(rbox((.05, h + .09, .015), .004), 'paint', c, M @ T(q * (w / 2 + .055), h / 2 + .045, depth / 2 - .004)); s.add(rbox((.05, h + .09, .015), .004), 'paint', c, M @ T(q * (w / 2 + .055), h / 2 + .045, -depth / 2 + .004))
        s.add(rbox((w + .10, .07, depth), .010), 'paint', c, M @ T(0, h + .035, 0)); s.add(rbox((w - .04, .012, depth), .004), 'steel', STEEL, M @ T(0, .006, 0))
        for y in (.3, 1.1, 1.9): s.add(rbox((.012, .11, .035), .003), 'steel', STEEL, M @ T(-w / 2 + .022, y, .05), 0)
    def pipe(s, pts, r, col, cls='paint', every=1.5, up=None):
        s.add(tube(bend(pts, r * 3), r, 12), cls, col, None, .5)
        P = [np.array(p, float) for p in pts]
        for a, b in zip(P, P[1:]):
            L = np.linalg.norm(b - a); d = (b - a) / L; ax = 'xyz'[int(np.argmax(np.abs(d)))]
            for t in np.arange(every / 2, L, every):
                q = a + d * t; s.add(cyl(r * 1.22, .03, 12, ax), 'steel', STEEL, T(*q), 0)
                if up is not None and ax != 'y': s.add(tube([q + (0, r, 0), (q[0], up, q[2])], .005, 6), 'steel', STEEL, None, 0)
    def conduit(s, pts, boxes=()):
        s.add(tube(bend(pts, .05, 4), .011, 8), 'steel', STEEL, None, .6)
        for (x, y, z), n in boxes: s.add(rbox((.09, .13, .05) if abs(n[2]) > .5 else (.05, .13, .09), .006), 'paint', (.55, .56, .55), T(x, y, z), 0); s.add(rbox((.022, .035, .012) if abs(n[2]) > .5 else (.012, .035, .022), .003), 'plastic', (.9, .9, .86), T(x + n[0] * .03, y, z + n[2] * .03), 0)
    def grille(s, x, y, z, w, d):
        """An air diffuser hung under the ceiling."""
        s.add(rbox((w, .20, d), .008), 'steel', (.60, .61, .61), T(x, y + .10, z)); s.add(rbox((w + .05, .012, d + .05), .004), 'paint', s.METAL, T(x, y, z))
        for i in range(int(d / .05)): s.add(rbox((w - .06, .004, .035), 0), 'paint', s.METAL, T(x, y - .012, z - d / 2 + .04 + i * .05) @ R('x', 38), 0)
    def props(s):
        a, b, M0, ACC = s.add, s.box, s.METAL, s.ACC; rng = s.rng; am = (ZA + HC) / 2
        # ---- doors, skirting, services
        for px in (-4.5, 4.5): s.frame(px, 0, 1.2, 'z')
        s.frame(0, HD, 1.6, 'x', .30); s.frame(0, HC, 1.6, 'x', .30)
        for q in (-1, 1): b('paint', M0, .10, H, .24, q * HWH, H / 2, ZA, b=.015)
        b('paint', M0, HWH * 2 + .1, .12, .24, 0, H, ZA, b=.015)
        sk = lambda x0, z0, x1, z1: b('rubber', DARK, max(abs(x1 - x0), .014), .10, max(abs(z1 - z0), .014), (x0 + x1) / 2, .05, (z0 + z1) / 2, b=0)
        for z, xs in ((-HD + .007, [(-HW, -4.6), (-4.4, 4.4), (4.6, HW)]), (HD - .007, [(-HW, -4.6), (-4.4, -.9), (.9, 4.4), (4.6, HW)])):
            for x0, x1 in xs: sk(x0, z, x1, z)
        for x in (-HW + .007, HW - .007): sk(x, -HD, x, HD)
        for px in (-4.5, 4.5):
            for q in (-1, 1):
                for z0, z1 in ((-HD, -.68), (.68, HD)): sk(px + q * .107, z0, px + q * .107, z1)
        for q in (-1, 1): sk(q * (HWH - .007), HD + .16, q * (HWH - .007), ZA - .13); sk(q * (AW - .007), ZA, q * (AW - .007), HC); sk(q * HWH + q * .06, ZA + .007, q * AW, ZA + .007); sk(q * .9, HC - .007, q * AW, HC - .007)
        s.pipe([(-HW, H - .17, -HD + .22), (HW, H - .17, -HD + .22)], .060, tuple(np.array(M0) * .95), up=H); s.pipe([(-HW, H - .15, -HD + .45), (HW, H - .15, -HD + .45)], .032, (.50, .16, .12), up=H); s.pipe([(HW - .3, H - .14, -HD), (HW - .3, H - .14, HD)], .045, M0, up=H)
        for x in (-6, 0, 6): a(cyl(.018, .05, 10), 'steel', BRASS, T(x, H - .20, -HD + .45), 0); a(cyl(.030, .006, 12), 'steel', BRASS, T(x, H - .235, -HD + .45), 0)   # sprinkler heads
        for x0, x1 in ((-4.35, 4.35),):   # cable tray across the ops room
            for q in (-1, 1): b('steel', STEEL, x1 - x0, .05, .006, 0, H - .13, 1.05 + q * .12, b=0)
            for x in np.arange(x0 + .15, x1, .3): b('steel', STEEL, .025, .006, .24, x, H - .15, 1.05, b=0, split=0)
            for i in range(5): a(tube([(x, H - .135 + .008 * math.sin(x * 2 + i), .97 + i * .036 + .01 * math.sin(x * 1.3 + i * 2)) for x in np.linspace(x0, x1, 18)], .012, 6), 'rubber', [DARK, (.16, .17, .30), DARK, (.42, .20, .10), DARK][i], None, 0)
            for x in np.arange(x0 + .9, x1, 1.5): a(tube([(x, H, .93), (x, H - .15, .93)], .005, 6), 'steel', STEEL, None, 0); a(tube([(x, H, 1.17), (x, H - .15, 1.17)], .005, 6), 'steel', STEEL, None, 0)
        s.grille(2.6, H - .23, 2.6, .9, .5); s.grille(-7, H - .23, 2.6, .9, .5); s.grille(0, H - .16, 4.3, .5, .4)
        s.conduit([(1.12, H - .02, HD - .013), (1.12, 1.32, HD - .013)], [((1.12, 1.30, HD - .025), (0, 0, -1))]); s.conduit([(-4.387, H - .02, .86), (-4.387, 1.32, .86)], [((-4.375, 1.30, .86), (1, 0, 0))]); s.conduit([(4.387, H - .02, .86), (4.387, 1.32, .86)], [((4.375, 1.30, .86), (-1, 0, 0))])
        s.conduit([(HW - .013, H - .02, -1.0), (HW - .013, .45, -1.0)], [((HW - .025, .42, -1.0), (-1, 0, 0))]); s.conduit([(-HW + .013, H - .02, .3), (-HW + .013, 1.12, .3), (-HW + .013, 1.12, 2.2)], [((-HW + .025, 1.12, .75), (1, 0, 0)), ((-HW + .025, 1.12, 2.2), (1, 0, 0))])
        s.conduit([(-HWH + .013, H - .02, 4.2), (-HWH + .013, 1.32, 4.2)], [((-HWH + .025, 1.30, 4.2), (1, 0, 0))])
        for x, z, n in ((1.42, HD - .08, (0, 0, -1)), (-1.2, HC - .08, (0, 0, -1))):   # extinguishers
            a(lathe([(0, 0), (.058, 0), (.062, .01), (.062, .36), (.045, .41), (.02, .43), (.02, .46), (0, .46)], 18, 'y'), 'paint', (.62, .07, .05), T(x, .95, z), 0); a(rbox((.02, .03, .13), .004), 'steel', DARK, T(x, 1.43, z - .03) @ R('x', 12), 0); a(tube(bend([(x + .02, 1.40, z), (x + .09, 1.38, z), (x + .085, 1.05, z - .02)], .05), .010, 6), 'rubber', DARK, None, 0); b('steel', STEEL, .10, .03, .03, x, 1.2, z + .06, b=0); b('plastic', (.85, .84, .8), .075, .11, .003, x, 1.18, z - .0625, b=0)
        # ---- ops room
        b('wood', (.25, .20, .15), 3.66, .05, .05, -1.9, 2.455, -HD + .03, b=.01); b('wood', (.25, .20, .15), 3.66, .05, .05, -1.9, .645, -HD + .03, b=.01)
        for q in (-1, 1): b('wood', (.25, .20, .15), .05, 1.86, .05, -1.9 + q * 1.805, 1.55, -HD + .03, b=.01)
        b('wood', (.25, .20, .15), 3.4, .02, .09, -1.9, .66, -HD + .06, b=.004); dz = -HD + .5   # desk
        b('wood', WOOD, 2.7, .04, .82, 2.25, .77, dz, b=.008); b('plastic', DARK, 2.71, .012, .83, 2.25, .744, dz, b=0); b('paint', M0, 2.5, .34, .02, 2.25, .53, -HD + .13)
        for x in (.98, 3.52):
            for z in (-.33, .33): b('paint', M0, .05, .74, .05, x, .37, dz + z, b=.006); a(cyl(.032, .02, 12), 'rubber', DARK, T(x, .01, dz + z), 0)
            b('paint', M0, .04, .05, .62, x, .12, dz); b('paint', M0, .04, .05, .62, x, .70, dz)
        b('paint', M0, .42, .60, .60, 3.24, .42, dz, b=.006)
        for i in range(3): b('paint', M0, .39, .17, .018, 3.24, .22 + i * .19, dz + .305, b=.005); b('steel', STEEL, .13, .012, .02, 3.24, .27 + i * .19, dz + .325, b=.003, split=0)
        for i in range(3): s.monitor(T(1.4 + i * .86, .79, -HD + .30) @ R('y', (1 - i) * 12.6), s.art['screen%d' % i])
        for i in range(3): s.keyboard(T(1.4 + i * .82, .79, -HD + .70) @ R('y', rng.uniform(-6, 6)))
        s.mug(1.84, .79, -HD + .52, (.80, .78, .72)); s.mug(3.44, .79, -HD + .62, s.CLOTH); s.paper(2.66, .791, -HD + .63, 14); s.paper(2.69, .793, -HD + .65, -5); s.books(T(3.32, .79, -HD + .24), 4, .27)
        b('plastic', (.72, .70, .62), .17, .055, .22, 1.02, .82, -HD + .42, 8, rx=8, b=.012); a(tube(bend([(-.09, .05, -.08), (-.09, .085, -.08), (.09, .085, -.08), (.09, .05, -.08)], .03), .016, 8), 'plastic', (.70, .68, .60), T(1.02, .80, -HD + .42) @ R('y', 98), 0)   # desk phone
        s.chair(T(2.25, 0, -HD + 1.40) @ R('y', 14)); s.chair(T(-.05, 0, 2.25) @ R('y', 118))
        b('paint', M0, 1.90, .045, 1.20, -1.4, .835, 1.3, b=.010)   # map table: lit glass in a steel rim, cross-braced legs
        for q in (-1, 1): b('steel', STEEL, 1.92, .035, .05, -1.4, .862, 1.3 + q * .585, b=.008); b('steel', STEEL, .05, .035, 1.22, -1.4 + q * .935, .862, 1.3, b=.008)
        for x in (-.86, .86):
            for z in (-.5, .5): b('paint', M0, .06, .80, .06, -1.4 + x, .41, 1.3 + z, b=.008); a(cyl(.04, .02, 12), 'rubber', DARK, T(-1.4 + x, .01, 1.3 + z), 0)
            b('paint', M0, .035, .035, 1.0, -1.4 + x, .20, 1.3)
        b('paint', M0, 1.72, .035, .035, -1.4, .20, 1.3); b('plastic', DARK, .5, .14, .35, -1.4, .74, 1.3); a(tube([(-1.4, .67, 1.3), (-1.4, .25, 1.3), (-1.35, .02, 1.45), (-.6, .012, 1.9), (.7, .012, 3.35)], .009, 6), 'rubber', DARK, None, 0)
        for i, c in enumerate(((.75, .12, .08), (.85, .72, .15), (.9, .9, .86))): a(cyl(.005, .15, 6, 'x', b=0), 'plastic', c, T(-.85 + i * .02, .872, .86 + i * .025) @ R('y', 20 + i * 25), 0)
        a(ring(.045, .008, 16, 6), 'steel', BRASS, T(-2.05, .885, 1.62), 0); a(cyl(.045, .02, 18), 'glass_', (.55, .62, .62), T(-2.05, .885, 1.62), 0); s.mug(-.62, .86, 1.72, ACC)
        for i, z in enumerate((2.24, 2.92)):   # radio racks in the corner
            M = T(-4.06, 0, z) @ R('y', 90); a(rbox((.62, 1.92, .58), .008), 'paint', DARK, M @ T(0, .97, 0))
            for q in (-1, 1): a(rbox((.02, 1.80, .02), 0), 'steel', STEEL, M @ T(q * .275, .97, .295), .5)
            y = .16
            while y < 1.80:
                h = [.088, .132, .177, .222][rng.integers(4)]; h = min(h, 1.86 - y); kind = rng.integers(4); f = [(.30, .31, .31), (.20, .23, .21), (.42, .42, .39)][rng.integers(3)]; a(rbox((.52, h - .006, .02), .003), 'paint', f, M @ T(0, y + h / 2, .295), 0)
                if kind == 0:
                    for j in range(8): a(cyl(.009, .02, 8, 'z', b=0), 'plastic', DARK, M @ T(-.21 + j * .06, y + h * .35, .312), 0); a(rbox((.012, .006, .004), 0), 'plastic', [(.2, 1, .3), (1, .6, .1), (.2, 1, .3)][rng.integers(3)], M @ T(-.21 + j * .06, y + h * .72, .306), 0)
                elif kind == 1:
                    for j in range(3): a(cyl(.024, .03, 14, 'z'), 'plastic', DARK, M @ T(-.18 + j * .10, y + h / 2, .318), 0)
                    a(rbox((.14, h * .5, .004), 0), 'plastic', (.10, .28, .20), M @ T(.17, y + h / 2, .306), 0)
                elif kind == 2:
                    for j in range(max(2, int(h / .02))): a(rbox((.42, .006, .006), 0), 'plastic', DARK, M @ T(0, y + .012 + j * .018, .305), 0)
                else:
                    for j in range(12): a(cyl(.008, .012, 6, 'z', b=0), 'steel', BRASS, M @ T(-.22 + j * .04, y + h * .5, .308), 0)
                    for j in range(0, 11, 2): a(tube([(-.22 + j * .04, y + h * .5, .31), (-.20 + j * .04, y + h * .5 - .06, .36), (-.18 + j * .04 + .02, y + h * .5, .31)], .005, 5), 'rubber', [(.7, .15, .1), (.8, .7, .1), DARK][rng.integers(3)], M, 0)
                for q in (-1, 1): a(tube(bend([(q * .235, y + h * .25, .305), (q * .235, y + h * .25, .335), (q * .235, y + h * .75, .335), (q * .235, y + h * .75, .305)], .01, 3), .005, 5), 'steel', STEEL, M, 0) if h > .1 else None
                y += h
            a(tube(bend([(-4.06, 1.92, z), (-4.06, H - .16, z), (-4.06, H - .13, 1.15)], .1), .016, 6), 'rubber', DARK, None, 0)
        s.cols.append((-4.06, 2.58, .31, .67))
        for i, z in enumerate((2.45, 2.95)):   # filing cabinets with a printer on top
            b('paint', M0, .60, 1.30, .47, 4.08, .66, z, b=.006)
            for j in range(4): b('paint', M0, .016, .30, .44, 3.775, .19 + j * .315, z, b=.005); b('steel', STEEL, .025, .014, .11, 3.757, .27 + j * .315, z, b=.003, split=0); b('plastic', (.86, .85, .8), .003, .035, .07, 3.766, .225 + j * .315, z, b=0, split=0)
        s.cols.append((4.08, 2.70, .32, .50)); b('plastic', (.66, .65, .60), .42, .20, .42, 4.10, 1.41, 2.95, b=.02); b('plastic', DARK, .02, .035, .30, 3.885, 1.44, 2.95, b=0); s.paper(3.84, 1.41, 2.95, 90); s.books(T(4.10, 1.31, 2.27) @ R('y', -90), 6)
        M = T(2.65, 1.78, HD - .02); a(cyl(.17, .035, 32, 'z'), 'plastic', DARK, M, 0); s.pic(s.art['clock'], 1.0, (2.65, 1.78, HD - .0385), (-.155, 0, 0), (0, .155, 0)); a(rbox((.30, .20, .16), .01), 'paint', M0, T(-1.35, 2.42, HD - .08)); a(lathe([(.03, 0), (.10, .10), (.105, .10)], 16, 'z'), 'paint', M0, T(-1.35, 2.42, HD - .16) @ R('y', 180), 0)
        for i, (x, y) in enumerate(((3.25, 1.62), (3.50, 1.58), (3.27, 1.26))): s.pic(s.art['note%d' % i], .85, (x, y, HD - .004), (-.105, 0, 0), (0, .148, 0))
        b('steel', DARK, .30, .34, .26, 3.55, .17, 1.75, b=.01)   # waste bin
        # ---- medical bay
        bx, bz = -7.6, -1.9
        for q in (-1, 1):
            a(tube(bend([(bx + q * .44, .02, bz - 1.0), (bx + q * .44, .52, bz - 1.0), (bx + q * .44, .52, bz + 1.0), (bx + q * .44, .02, bz + 1.0)], .06), .019, 8), 'steel', STEEL, None, .5); a(tube(bend([(bx + q * .47, .56, bz - .55), (bx + q * .47, .86, bz - .55), (bx + q * .47, .86, bz + .35), (bx + q * .47, .56, bz + .35)], .08), .012, 8), 'steel', STEEL, None, .5)
            for z in (-.25, .05): a(tube([(bx + q * .47, .56, bz + z), (bx + q * .47, .86, bz + z)], .008, 6), 'steel', STEEL, None, 0)
            for z in (-1, 1): a(cyl(.045, .03, 16, 'x'), 'rubber', DARK, T(bx + q * .44, .045, bz + z), 0)
        for z, h in ((-1.03, 1.16), (1.03, .92)):
            a(tube(bend([(bx - .44, .40, bz + z), (bx - .44, h, bz + z), (bx + .44, h, bz + z), (bx + .44, .40, bz + z)], .08), .017, 8), 'steel', STEEL, None, .5); b('plastic', (.72, .70, .62), .78, h - .72, .018, bx, (h + .60) / 2 - .02, bz + z, b=.006)
        pillow = lambda w, h, d, e=4: loft([[(x * w / 2, h * (1 - abs(x) ** e) ** .5 * (1 - abs(z) ** e) ** .5, z * d / 2) for x in np.linspace(-1, 1, 13)] for z in np.linspace(-1, 1, 11)])
        def bed(x, y, z, l=1.95, w=.88, fold=.33):
            b('canvas', LINEN, w, .14, l, x, y + .07, z, b=.035, split=.3); a(pillow(.56, .11, .36), 'canvas', (.90, .90, .87), T(x, y + .135, z - l / 2 + .24), 0)
            L = l - .62; N = 17; rows = []   # the blanket, with soft folds and a turned-down sheet, hanging over the sides
            for i in range(N):
                t = i / (N - 1); r_ = []
                for u in np.linspace(-1, 1, 25):
                    au = abs(u); hang = max(0, au - .82) / .18; r_.append((x + math.copysign(min(au / .82, 1) * (w / 2 + .012) + hang * .012 * (1 + math.sin(t * 23 + u)), u), y + .172 - hang * .17 + .010 * math.sin(t * 19 + u * 3) * (1 - hang) + .007 * math.sin(u * 14 + t * 6), z - l / 2 + .62 + t * L * (1 + .004 * math.sin(u * 9))))
                rows.append(r_)
            a(loft(rows), 'canvas', s.CLOTH, None, 0); a(loft([[(q[0] * 1 + (q[0] - x) * .004, q[1] + .010 - .006 * k, q[2] - .02 - .16 * (1 - k / 4)) for q in rows[0]] for k in range(5)]), 'canvas', (.88, .88, .85), None, 0)
        bed(bx, .55, bz); s.k.nodes['rooms']['parts'][-3:]
        a(tube([(bx + .75, .10, bz - .7), (bx + .75, 1.92, bz - .7)], .012, 8), 'steel', STEEL, None, .5); a(tube(bend([(bx + .60, 1.95, bz - .7), (bx + .60, 1.90, bz - .7), (bx + .90, 1.90, bz - .7), (bx + .90, 1.95, bz - .7)], .02), .006, 6), 'steel', STEEL, None, 0)
        for i in range(5): a(tube([(bx + .75, .12, bz - .7), (bx + .75 + .24 * math.cos(i * 1.257), .05, bz - .7 + .24 * math.sin(i * 1.257))], .010, 6), 'steel', STEEL, None, 0); a(cyl(.022, .02, 10, 'x'), 'rubber', DARK, T(bx + .75 + .24 * math.cos(i * 1.257), .024, bz - .7 + .24 * math.sin(i * 1.257)), 0)
        a(pillow(.13, .035, .22, 6), 'plastic', (.80, .86, .86), T(bx + .90, 1.76, bz - .7) @ R('x', -90), 0); a(pillow(.13, .035, .22, 6), 'plastic', (.80, .86, .86), T(bx + .90, 1.76, bz - .7) @ R('x', 90), 0); a(tube([(bx + .90, 1.64, bz - .7), (bx + .88, 1.2, bz - .66), (bx + .62, .82, bz - .5), (bx + .42, .74, bz - .3)], .004, 5), 'plastic', (.8, .86, .86), None, 0)
        b('plastic', (.72, .72, .68), .42, .32, .10, bx - .9, 1.5, -HD + .13, b=.012); b('steel', STEEL, .06, .12, .10, bx - .9, 1.5, -HD + .05); s.pic(s.art['ecg'], 1.4, (bx - .92, 1.52, -HD + .1815), (.155, 0, 0), (0, .118, 0))
        for i in range(4): a(cyl(.011, .012, 10, 'z', b=0), 'plastic', DARK, T(bx - .73, 1.60 - i * .05, -HD + .184), 0)
        M = T(-5.4, 0, -HD + .26); a(rbox((1.0, 1.90, .43), .010), 'paint', (.83, .85, .82), M @ T(0, .95, -.01))   # drug cabinet: two doors
        for q in (-1, 1): a(rbox((.485, 1.80, .02), .006), 'paint', (.86, .88, .85), M @ T(q * .247, .96, .212)); a(rbox((.012, .16, .022), .004), 'steel', STEEL, M @ T(q * .035, 1.0, .232), 0)
        s.pic(s.art['cross'], 1.0, (-5.65, 1.45, -HD + .4835), (.15, 0, 0), (0, .15, 0)); s.pic(s.art['drug'], .9, (-5.15, 1.55, -HD + .4835), (.10, 0, 0), (0, .07, 0))
        M = T(-8.95, 0, 1.4); a(rbox((.50, .80, 1.20), .008), 'paint', (.80, .82, .80), M @ T(0, .44, 0)); a(rbox((.56, .035, 1.30), .010), 'steel', (.72, .73, .73), M @ T(.01, .862, 0)); a(rbox((.02, .10, 1.30), .006), 'steel', (.72, .73, .73), M @ T(-.27, .92, 0))
        for j in range(2):
            for i in range(3): a(rbox((.018, .36, .37), .006), 'paint', (.84, .86, .84), M @ T(.252, .25 + j * .385, -.39 + i * .39)); a(rbox((.02, .012, .12), .003), 'steel', STEEL, M @ T(.268, .39 + j * .385, -.39 + i * .39), 0)
        for i in range(4): c = [(.35, .18, .07), (.85, .86, .82), (.20, .35, .42), (.35, .18, .07)][i]; a(lathe([(0, 0), (.030, 0), (.034, .005), (.034, .085), (.016, .105), (.016, .12), (0, .12)], 14, 'y'), 'plastic', c, T(-9.02, .88, 1.0 + i * .17), 0); a(cyl(.019, .02, 12), 'plastic', (.88, .88, .85), T(-9.02, 1.01, 1.0 + i * .17), 0); b('plastic', (.88, .87, .82), .004, .04, .045, -8.986, .93, 1.0 + i * .17, b=0, split=0)
        a(loft([[(math.cos(t) * r, h, math.sin(t) * r * .7) for t in np.linspace(0, -2 * math.pi, 21)] for r, h in ((.0, .002), (.09, .002), (.13, .035), (.135, .035))][::-1]), 'steel', (.75, .76, .76), T(-8.85, .88, 1.72), 0)   # kidney tray
        b('paint', (.62, .10, .07), .30, .16, .22, -8.93, .96, 1.90, 14, b=.015); b('plastic', (.9, .9, .87), .10, .03, .222, -8.93, .96, 1.90, 14, b=0); b('plastic', (.9, .9, .87), .03, .10, .222, -8.93, .96, 1.90, 14, b=0)
        a(lathe([(0, .46), (.17, .46), (.175, .47), (.17, .52), (.15, .535), (0, .54)], 24, 'y'), 'rubber', DARK, T(-6.6, 0, -.3), 0); a(cyl(.02, .46, 10), 'steel', STEEL, T(-6.6, .24, -.3), 0)
        for i in range(5): a(tube([(-6.6, .10, -.3), (-6.6 + .22 * math.cos(i * 1.257), .045, -.3 + .22 * math.sin(i * 1.257))], .012, 6), 'steel', STEEL, None, 0); a(cyl(.024, .025, 10, 'x'), 'rubber', DARK, T(-6.6 + .22 * math.cos(i * 1.257), .026, -.3 + .22 * math.sin(i * 1.257)), 0)
        a(lathe([(0, .02), (.085, .02), (.09, .03), (.09, .93), (.07, 1.01), (.03, 1.05), (.03, 1.09), (0, 1.09)], 20, 'y'), 'paint', (.14, .32, .22), T(-9.15, 0, -1.0), 0); a(cyl(.028, .05, 10), 'steel', BRASS, T(-9.15, 1.11, -1.0), 0); a(cyl(.033, .02, 16, 'x'), 'steel', STEEL, T(-9.10, 1.13, -.95), 0)
        for y in (.35, .85): a(ring(.096, .006, 20, 6), 'steel', STEEL, T(-9.15, y, -1.0), 0)
        a(tube([(-6.75, 2.22, -3.2), (-6.75, 2.22, -.8)], .012, 8), 'steel', STEEL, None, .5)   # curtain on rings
        n = 90; Z = np.linspace(-3.12, -.86, n); f = lambda z, y: .055 * math.sin(z * 24 + .6 * math.sin(z * 5)) * (.55 + .45 * (2.2 - y) / 1.9)
        a(loft([[(-6.75 + f(z, y), y, z) for z in Z] for y in (2.18, 1.7, 1.2, .7, .32)], two_sided=True), 'canvas', (.60, .75, .69), None, 0, 80)
        for z in np.arange(-3.1, -.85, .26): a(ring(.022, .003, 10, 4, 'z'), 'steel', STEEL, T(-6.75, 2.212, z), 0)
        # ---- bunk room
        for bx0 in (8.85, 5.2):
            bz0 = -2.35
            for dx in (-.45, .45):
                for z in (-1, 1): a(tube([(bx0 + dx, .015, bz0 + z), (bx0 + dx, 1.86, bz0 + z)], .022, 10), 'paint', M0, None, .5); a(cyl(.028, .03, 12), 'rubber', DARK, T(bx0 + dx, .015, bz0 + z), 0)
            for y in (.42, 1.32):
                for dx in (-.45, .45): b('paint', M0, .035, .05, 1.98, bx0 + dx, y, bz0, b=.006)
                for z in (-1, 1): b('paint', M0, .90, .05, .035, bx0, y, bz0 + z, b=.006); b('paint', M0, .90, .03, .03, bx0, y + .33, bz0 + z, b=.006)
                for x in np.linspace(-.35, .35, 6): b('steel', STEEL, .03, .004, 1.96, bx0 + x, y + .01, bz0, b=0)
                bed(bx0, y + .015, bz0, 1.93, .84)
            a(tube([(bx0 - .44, 1.62, bz0 - .55), (bx0 - .44, 1.62, bz0 + .45)], .012, 8), 'paint', M0, None, .5)
            for q in (-.20, .20): a(tube([(bx0 + q, .02, bz0 + 1.10), (bx0 + q, 1.62, bz0 + 1.03)], .014, 8), 'paint', M0, None, .5)
            for i in range(5): a(tube([(bx0 - .20, .28 + i * .29, bz0 + 1.088 - i * .0125), (bx0 + .20, .28 + i * .29, bz0 + 1.088 - i * .0125)], .012, 8), 'steel', STEEL, None, 0)
            Mf = T(bx0, 0, bz0 + 1.42); a(rbox((.80, .30, .40), .010), 'paint', tuple(np.array(s.CLOTH) * .9), Mf @ T(0, .16, 0)); a(rbox((.82, .045, .42), .010), 'paint', tuple(np.array(s.CLOTH) * .85), Mf @ T(0, .325, 0))
            for x in (-.25, .25): a(rbox((.035, .07, .012), .003), 'steel', BRASS, Mf @ T(x, .29, .21), 0)
            for x in (-.39, .39):
                for y in (.03, .30): a(rbox((.035, .05, .41), .004), 'steel', BRASS, Mf @ T(x, y, 0), 0)
            for i, dx in enumerate((-.19, -.05)):   # boots by the bed
                Mb = T(bx0 + dx + .12, 0, bz0 + 1.85) @ R('y', 175 + i * 9); a(rbox((.095, .028, .29), .010), 'rubber', DARK, Mb @ T(0, .014, 0), 0); a(solid(loft([[(math.cos(t) * w * .5, y, z0 + math.sin(t) * l * .5) for t in np.linspace(0, -2 * math.pi, 15)] for y, w, l, z0 in ((.028, .094, .285, 0), (.07, .092, .27, -.004), (.11, .084, .17, -.05), (.17, .082, .125, -.075), (.27, .092, .125, -.078), (.28, .080, .11, -.078), (.20, .07, .10, -.078))])), 'plastic', (.24, .20, .17), Mb @ T(0, 0, 0), 0)
        for i in range(4): s.locker(T(5.45 + i * .56, 0, HD - .27) @ R('y', 180), M0, i)
        b('wood', WOOD, .9, .035, .5, 7.05, .52, -2.9, b=.008); b('wood', WOOD, .84, .02, .44, 7.05, .20, -2.9, b=.005)
        for x in (-.4, .4):
            for z in (-.2, .2): b('paint', M0, .035, .50, .035, 7.05 + x, .25, -2.9 + z, b=.005)
        s.books(T(6.72, .5375, -2.93), 5, .24); s.mug(7.30, .5375, -2.80, (.80, .78, .72)); a(cyl(.075, .02, 20), 'paint', DARK, T(7.32, .548, -3.0), 0); a(tube(bend([(7.32, .55, -3.0), (7.32, .85, -3.03), (7.18, .93, -2.92)], .06), .007, 6), 'steel', STEEL, None, 0); a(lathe([(.02, .07), (.075, 0), (.078, 0), (.024, .078), (0, .08)], 18, 'y'), 'paint', ACC, T(7.18, .85, -2.92) @ R('z', 14), 0); b('canvas', s.CLOTH, .40, .20, .26, 7.05, .315, -2.9, 5, b=.08, split=.15)
        a(solid(loft([[(6.9 + .22 * math.cos(t) * r, .19 + .19 * math.sin(t) * r + .01 * math.sin(6 * t + x * 9), 1.35 + x) for t in np.linspace(0, 2 * math.pi, 21)] for x, r in ((-.42, .02), (-.41, .75), (-.36, .98), (-.1, 1.0), (.15, 1.02), (.36, .98), (.41, .75), (.42, .02))])), 'canvas', tuple(np.array(s.CLOTH) * .8), T(0.6, 0, 1.1), 0) ; b('canvas', DARK, .035, .012, .30, 7.5, .395, 2.45, b=.005)   # duffel bag
        # ---- hall: lockers, bench, coats, scraper mat
        for i in range(6): s.locker(T(-AW + .27, 0, ZA + .75 + i * .56) @ R('y', 90), M0, i)
        for i in range(3): z = ZA + 1.02 + i * 1.12; a(lathe([(0, .155), (.05, .150), (.10, .12), (.13, .06), (.135, 0), (.145, -.005), (.14, -.01), (.125, 0)][::-1], 22, 'y'), 'paint', s.CLOTH, T(-AW + .27, 1.965, z) @ S(1, 1, 1.15), 0, 60)   # helmets on top
        for i in range(3): b('wood', WOOD, .125, .035, 2.6, AW - .42 + i * .14, .465, am, b=.008)
        for dz in (-1.1, 0, 1.1):
            a(tube(bend([(AW - .44, .01, am + dz), (AW - .44, .44, am + dz), (AW - .12, .44, am + dz), (AW - .12, .01, am + dz)], .05), .016, 8), 'paint', M0, None, 0)
        a(tube([(AW - .13, 1.78, am - 1.4), (AW - .13, 1.78, am + 1.4)], .016, 8), 'steel', STEEL, None, .5); b('wood', WOOD, .28, .025, 2.9, AW - .14, 1.98, am, b=.006)
        for dz in (-1.35, 0, 1.35): a(tube(bend([(AW, 1.80, am + dz), (AW - .13, 1.80, am + dz)], .03), .010, 6), 'steel', STEEL, None, 0); b('paint', M0, .24, .16, .02, AW - .12, 1.89, am + dz, b=0)
        for i in range(5):   # parkas and waterproofs
            z = am - 1.1 + i * .55; c = [(.27, .28, .30), s.CLOTH, (.34, .35, .28), tuple(np.array(s.CLOTH) * .75), (.28, .29, .33)][i]; rows = []
            for y, w, d in ((1.70, .10, .05), (1.66, .20, .075), (1.60, .245, .085), (1.40, .225, .095), (1.15, .230, .105), (.92, .250, .115), (.90, .240, .10)):
                rows.append([(AW - .15 + math.cos(t) * d * (1 + .10 * math.sin(5 * t + y * 7 + i)), y, z + math.sin(t) * w * (1 + .04 * math.sin(7 * t + y * 5))) for t in np.linspace(0, 2 * math.pi, 29)])
            a(solid(loft(rows)), 'canvas', c, None, 0)
            for q in (-1, 1): a(tube([(AW - .15, 1.60, z + q * .19), (AW - .17, 1.45, z + q * .245), (AW - .175, 1.2, z + q * .255), (AW - .20, 1.02, z + q * .245)], .052, 10), 'canvas', c, None, 0); 
            a(tube([(AW - .17, 1.70, z - .07), (AW - .235, 1.66, z), (AW - .17, 1.70, z + .07)], .030, 8), 'canvas', c, None, 0); a(rbox((.004, .72, .012), 0), 'steel', BRASS, T(AW - .262, 1.28, z), 0); a(tube(bend([(AW - .13, 1.78, z), (AW - .13, 1.72, z)], .01), .005, 5), 'steel', STEEL, None, 0)
        b('rubber', DARK, 1.5, .012, 1.0, 0, .006, HC - .6, b=0)
        for i in range(24): b('steel', STEEL, 1.42, .014, .010, 0, .019, HC - 1.06 + i * .04, b=0, split=0)
        for x in (-.72, .72): b('steel', STEEL, .02, .022, 1.0, x, .013, HC - .6, b=0)
        for q in (-1, 1): s.pipe([(q * (AW - .10), AH - .25, ZA), (q * (AW - .10), AH - .25, HC)], .045, M0)
        s.pipe([(HWH - .13, H - .13, HD), (HWH - .13, H - .13, ZA)], .035, (.50, .16, .12), up=H)
        for x in (-2.15, 2.15):
            for z in (ZA + 1.45, HC - 1.45):
                b('paint', M0, .50, .12, .50, x, .06, z, b=.012)
                for p in (-1, 1):
                    for q in (-1, 1): b('paint', ACC, .035, 1.1, .035, x + p * .222, .67, z + q * .222, b=.008)
        # ---- stairs: nosings, handrails on brackets, a caged bulkhead lamp
        for i in range(s.nst): y, z = s.rs * (i + 1), s.S0 + s.tr * i; b('steel', (.36, .37, .37), 2 * SW - .02, .008, .055, 0, y + .003, z + .026, b=0); b('steel', (.36, .37, .37), 2 * SW - .02, .032, .006, 0, y - .012, z - .002, b=0); b('paint', (.78, .62, .12), 2 * SW - .10, .002, .012, 0, y + .008, z + .012, b=0)
        for q in (-1, 1):
            x = q * (SW - .07); p = lambda z: (x, (z - s.S0) / (s.S1 - s.S0) * s.rise + .95, z); a(tube(bend([(q * SW, .95, s.S0 - .05), (x, .95, s.S0 - .05), p(s.S0 + .1), p(s.S1 - .05), (q * SW, p(s.S1)[1], s.S1)], .05), .021, 10), 'steel', STEEL, None, .5)
            for z in np.linspace(s.S0 + .5, s.S1 - .5, 5): X, y, _ = p(z); a(tube(bend([(X, y - .02, z), (X, y - .08, z), (q * SW, y - .08, z)], .03), .008, 6), 'steel', STEEL, None, 0); a(cyl(.03, .008, 12, 'x', b=0), 'steel', STEEL, T(q * (SW - .004), y - .08, z), 0)
        (x, y, z), _, _, c = s.lamps[4]; n = s.noocc; s.glow['raw:glow_lamp4'] = c; Ml = T(SW, y, z) @ R('y', -90); n.add(cyl(.105, .05, 20, 'z'), 'paint', M0, Ml @ T(0, 0, .025), 'rooms', split=0); n.add(lathe([(.082, 0), (.080, .04), (.055, .075), (0, .088)], 18, 'z'), 'raw:glow_lamp4', (1, 1, 1), Ml @ T(0, 0, .05), 'rooms', split=0)
        for i in range(3): r_ = R('z', i * 60); n.add(tube([(-.095, 0, .05), (-.09, 0, .10), (-.05, 0, .145), (.05, 0, .145), (.09, 0, .10), (.095, 0, .05)], .004, 5), 'steel', STEEL, Ml @ r_, 'rooms', split=0)
        for i, L in enumerate(s.lamps):
            if i not in (4, 5): s.lampbox(L, i)
        # ---- signs and pictures
        s.pic(s.art['board'], 1.25, (-1.9, 1.55, -HD + .046), (1.78, 0, 0), (0, .875, 0)); s.pic(s.art['map'], 1.3, (-1.4, .861, 1.3), (.91, 0, 0), (0, 0, -.56)); s.pic(s.art['name'], 1.0, (2.4, 2.2, -HD + .012), (1.3, 0, 0), (0, .21, 0)); b('paint', DARK, 2.66, .47, .018, 2.4, 2.2, -HD + .002, b=.004)
        for z in (HD, HC): s.pic(s.art['exit'], 1.6, (0, 2.42, z - .061), (-.33, 0, 0), (0, .12, 0)); b('plastic', (.75, .75, .72), .70, .28, .06, 0, 2.42, z - .03, b=.008)
        s.pic(s.art['kit'], 1.0, (-AW + .012, 2.45, am), (0, 0, -.7), (0, .15, 0)); s.pic(s.art['exit'], 1.6, (0, s.rise + 2.38, s.S1 + .45 - .345), (-.22, 0, 0), (0, .075, 0))
    # ---- drawn pictures
    def draw(s, board):
        F = lambda n, b=True: ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf' % ('-Bold' if b else ''), n); Mo = lambda n: ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf', n); c = s.cfg; s.art = {}; r = np.random.default_rng(s.seed + 9)
        def sign(tx, w, h, bg, fg, sz):
            im = Image.new('RGB', (w * 2, h * 2), bg); g = ImageDraw.Draw(im); g.rounded_rectangle((8, 8, w * 2 - 9, h * 2 - 9), 18, outline=fg, width=5); f = F(sz * 2)
            while g.textlength(tx, f) > w * 1.84: sz -= 2; f = F(sz * 2)
            g.text((w, h), tx, fg, f, anchor='mm'); a = np.asarray(im).astype('f4') * (0.90 + 0.12 * r.random((h * 2, w * 2, 1)) ** 3)
            for _ in range(40): x, y = r.integers(0, w * 2 - 12), r.integers(0, h * 2 - 4); a[y:y + r.integers(1, 4), x:x + r.integers(2, 12)] *= .72
            return Image.fromarray(a.clip(0, 255).astype('u1')).resize((w, h), 1)
        s.art['name'] = sign(c['name'], 896, 145, c['accent'], '#f2ede0', 66); s.art['kit'] = sign('KIT CHECK', 512, 110, c['accent'], '#f2ede0', 62); s.art['exit'] = sign('EXIT', 256, 94, '#0c3a1c', '#8dffb0', 62)
        im = Image.new('RGB', (192, 192), '#e9ece6'); g = ImageDraw.Draw(im); g.rectangle((72, 28, 119, 163), '#c8281e'); g.rectangle((28, 72, 163, 119), '#c8281e'); s.art['cross'] = im
        im = Image.new('RGB', (192, 134), '#d8b52c'); g = ImageDraw.Draw(im); g.rectangle((5, 5, 186, 128), outline='#1c1a12', width=5); g.text((96, 50), 'LOCKED', '#1c1a12', F(34), anchor='mm'); g.text((96, 92), 'SEE MEDIC', '#1c1a12', F(20), anchor='mm'); s.art['drug'] = im
        im = Image.new('RGB', (512, 512), '#101214'); g = ImageDraw.Draw(im); g.ellipse((4, 4, 508, 508), '#e8e5da')
        for i in range(60): a = i * math.pi / 30; q = 205 if i % 5 == 0 else 224; g.line([(256 + q * math.sin(a), 256 - q * math.cos(a)), (256 + 238 * math.sin(a), 256 - 238 * math.cos(a))], '#15171a', 9 if i % 5 == 0 else 4)
        for i in range(1, 13): a = i * math.pi / 6; g.text((256 + 170 * math.sin(a), 256 - 170 * math.cos(a)), str(i), '#15171a', F(46), anchor='mm')
        for a, L, w in ((3.52, 110, 16), (1.31, 170, 10)): g.line([(256 - 24 * math.sin(a), 256 + 24 * math.cos(a)), (256 + L * math.sin(a), 256 - L * math.cos(a))], '#15171a', w)
        g.line([(256, 256), (120, 330)], '#b3261c', 4); g.ellipse((244, 244, 268, 268), '#15171a'); s.art['clock'] = im.resize((160, 160), 1)
        for i, (t, L) in enumerate((('DUTY ROSTER', 11), ('SKYWATCH FREQS', 9), ('BLAST DOOR\nTURN WHEEL', 5))):
            im = Image.new('RGB', (176, 248), ('#e9e4d2', '#dfe6e6', '#e8d86a')[i]); g = ImageDraw.Draw(im); g.multiline_text((88, 24), t, '#1c1c1c', F(17), anchor='ma', align='center')
            for l in range(L): y = 78 + l * 15; g.line([(16, y), (16 + r.integers(40, 80), y)], '#55524a', 3); g.line([(106, y), (106 + r.integers(20, 54), y)], '#7a766a', 3)
            g.ellipse((82, 6, 94, 18), '#b3261c'); s.art['note%d' % i] = im
        GR, AM = (80, 255, 190), (255, 208, 96); W, h = 768, 456
        def scr(fn):
            im = Image.new('RGB', (W, h), (4, 15, 12)); g = ImageDraw.Draw(im); fn(g, im); gl = im.filter(ImageFilter.GaussianBlur(7)); a = np.asarray(im).astype('f4') + np.asarray(gl) * .55; a[::3] *= .84; return Image.fromarray(a.clip(0, 255).astype('u1')).resize((W // 2, h // 2), 1)
        def radar(g, im):
            cx, cy = 384, 244
            for i in range(70): t = i / 70; g.pieslice((cx - 196, cy - 196, cx + 196, cy + 196), 20 - i, 21.4 - i, tuple(int(v * .5 * (1 - t) ** 1.6) + 4 for v in GR))
            for q in (66, 131, 196): g.ellipse((cx - q, cy - q, cx + q, cy + q), outline=GR, width=3)
            for a in range(0, 360, 30): g.line([(cx + 186 * math.cos(math.radians(a)), cy + 186 * math.sin(math.radians(a))), (cx + 204 * math.cos(math.radians(a)), cy + 204 * math.sin(math.radians(a)))], GR, 3)
            for i in range(6): x, y = cx + 88 - i * 15, cy - 84 + i * 19; k = 1 - i / 7; g.ellipse((x - 7 * k, y - 7 * k, x + 7 * k, y + 7 * k), tuple(int(v * k) for v in AM))
            g.text((18, 12), 'TRK 0417  UNCORRELATED', GR, Mo(22)); g.text((18, 408), 'RNG 11.4 NM\nALT 24,100', AM, Mo(18)); g.text((750, 428), 'SWEEP 6 RPM', GR, Mo(18), anchor='ra')
        def waves(g, im):
            g.text((18, 12), 'NEUTRINO FLUX · SEISMIC · ELF', GR, Mo(22))
            for x in range(0, W, 48): g.line([(x, 50), (x, h)], (10, 46, 36))
            for y in range(50, h, 34): g.line([(0, y), (W, y)], (10, 46, 36))
            for k in range(3): g.line([(x, 120 + k * 132 + math.sin(x * .023 * (k + 1)) * 26 + r.normal(0, 26 if 450 < x < 510 else 2.2)) for x in range(0, W, 3)], GR, 3)
            g.line([(480, 50), (480, h)], AM, 2)
        def text(g, im):
            for i, t in enumerate(('> SKYWATCH LINK ........ UP', '> ASSETS ON WATCH ...... 3', '> EMITTER CHARGE ....... OK', '> PULSE ARRAY .......... HOT', '> CONTACT INBOUND', '> WX: CLEAR', '> COMSEC ............... GREEN', '> MEDBAY ............... READY', '', '> AWAITING SIX', '', '> _')): g.text((22, 18 + i * 35), t, AM if i == 4 else GR, Mo(25))
        def ecg(g, im):
            y = [230 - (150 if .42 < q < .46 else -60 if .46 < q < .50 else 18 if .2 < q < .3 else 0) for q in ((x % 190) / 190 for x in range(0, W, 3))]; g.line([(x * 3, v) for x, v in enumerate(y)], (112, 255, 154), 5); g.line([(x, 350 + 24 * math.sin(x * .033)) for x in range(0, W, 4)], (90, 200, 255), 4); g.text((740, 14), '72', (112, 255, 154), F(84), anchor='ra'); g.text((18, 405), 'HR   SpO2 98   NIBP 118/76', (112, 255, 154), Mo(26))
        for i, f in enumerate((radar, waves, text)): s.art['screen%d' % i] = scr(f)
        s.art['ecg'] = scr(ecg).resize((256, 152), 1)
        im = Image.new('RGB', (1024, 620), (8, 25, 21)); g = ImageDraw.Draw(im); X, Y_ = np.meshgrid(np.linspace(0, 1, 256), np.linspace(0, .6, 155)); import gen_hulls as gh; n = gh.noise(4, s.seed + 5, 256, 4)[:155]
        for lv in np.linspace(.25, .8, 13):   # contour lines of a made-up valley
            e = np.abs(n - lv); gx, gy = np.gradient(n); k = (e < .55 * np.hypot(gx, gy)); m = Image.fromarray((k * 255).astype('u1')).resize((1024, 620), 1); im.paste((70, 185, 150), (0, 0), m.point(lambda v: int(v * .75)))
        for x in range(0, 1024, 64): g.line([(x, 0), (x, 620)], (24, 66, 54), 2); g.text((x + 4, 602), '%02d' % (x // 64 + 41), (60, 140, 115), Mo(12))
        for y in range(0, 620, 64): g.line([(0, y), (1024, y)], (24, 66, 54), 2)
        P = [(130, 520), (330, 430), (520, 330), (690, 235)]
        for i in range(24): t0, t1 = i / 24, (i + .55) / 24; q = lambda t: tuple(np.interp(t, np.linspace(0, 1, 4), [p[k] for p in P]) for k in (0, 1)); g.line([q(t0), q(t1)], AM, 5)
        g.ellipse((676, 221, 704, 249), (255, 80, 64)); g.ellipse((655, 200, 725, 270), outline=(255, 80, 64), width=3); g.text((735, 205), 'PREDICTED TRACK', AM, Mo(24)); g.rectangle((150, 420, 176, 446), outline=(120, 200, 255), width=4); g.text((186, 418), 'FOB', (120, 200, 255), Mo(24)); s.art['map'] = im.resize((864, 523), 1); s.art['board'] = board.convert('RGB').resize((1024, 512))
    def atlas(s):
        """All pictures in one, each darkened by its own brightness against the brightest."""
        ims = {id(p[0]): p[0] for p in s.pics}; order = sorted(ims.values(), key=lambda i: (-i.height, -i.width)); W = 2048; x = y = rowh = 0; at = {}
        for im in order:
            if x + im.width + 8 > W: x = 0; y += rowh + 8; rowh = 0
            at[id(im)] = (x + 4, y + 4); x += im.width + 8; rowh = max(rowh, im.height)
        Ht = 1024 if y + rowh + 8 <= 1024 else 2048; A = Image.new('RGB', (W, Ht)); gain = {id(p[0]): p[1] for p in s.pics}
        for im in ims.values():
            a = np.asarray(im).astype('f4') / 255; a = srgb(lin(a) * gain[id(im)] / LIT_MAX); q = Image.fromarray((a.clip(0, 1) * 255 + .5).astype('u1')); X, Y_ = at[id(im)]; A.paste(q.resize((im.width + 8, im.height + 8)), (X - 4, Y_ - 4)); A.paste(q, (X, Y_))
        A.save(f'{TMP}/{s.m}_pics.png'); print(s.m, 'picture atlas', A.size)
        for im, g, c in s.pics: X, Y_ = at[id(im)]; u0, u1, v0, v1 = X / W, (X + im.width) / W, Y_ / Ht, (Y_ + im.height) / Ht; s.k.add(quad(*c), 'tex:glow_pics', (1, 1, 1), None, 'rooms', uv=np.array([(u0, v1), (u1, v1), (u1, v0), (u0, v0)]))
    # ---- light
    def light(s):
        V, F, Al = [], [], []; n = 0; C = lambda h: lin(hexc(h)); alb = {'wall': C(s.cfg['wall'][0]) * .8, 'floor': C(s.cfg['floor']) * .8, 'ceil': C(s.cfg['ceil']) * .8, 'step': C(s.cfg['step']) * .8}
        for c in s.charts:
            P, f = s.tri(c); V.append(P); F.append(f + n); n += len(P); Al.append(np.tile(alb[c['mat']], (len(f), 1)))
        for v, f, cls, col, *_ in s.k.nodes['rooms']['parts']:
            if cls.startswith(('tex:', 'raw:')): continue
            V.append(v); F.append(f + n); n += len(v); Al.append(np.tile(lin(col) * .8, (len(f), 1)))
        # the back of the blast door closes the top of the stairs
        v, f = rbox((2.6, 3.2, .1), 0); V.append(v + (0, s.rise + 1.2, s.S1 + .5)); F.append(f + n); Al.append(np.full((len(f), 3), .08))
        s.alb = np.concatenate(Al); s.mesh = trimesh.Trimesh(np.concatenate(V), np.concatenate(F), process=False); s.ray = trimesh.ray.ray_pyembree.RayMeshIntersector(s.mesh); s.fn = s.mesh.face_normals; print(s.m, 'light scene', len(s.alb), 'tris')
        k = np.arange(64) + .5; ph = np.arccos(np.sqrt(1 - k / 64)); th = np.pi * (1 + 5 ** .5) * k; s.Hs = np.stack([np.sin(ph) * np.cos(th), np.sin(ph) * np.sin(th), np.cos(ph)], -1)
    @staticmethod
    def basis(N): u = np.cross(N, np.where(np.abs(N[:, 1:2]) < .9, [[0, 1., 0]], [[1., 0, 0]])); u /= np.linalg.norm(u, axis=1)[:, None]; return u, np.cross(N, u)
    def direct(s, P, N, ns, rng):
        """Lamp light arriving at points: ns shadow rays spread over the length of each lamp."""
        out = np.zeros((len(P), 3))
        for (c, ax, i, col) in s.lamps:
            half = .58 if ax != 'y' else .06; a = {'x': 0, 'z': 2, 'y': 1}[ax]
            if c[1] > s.rise + 2: half = .5
            near = np.flatnonzero(np.linalg.norm(P - c, axis=1) < 9.5)
            for k in range(ns):
                Q = np.tile(np.array(c, float), (len(near), 1)); Q[:, a] += half * (((k + rng.random(len(near))) / ns) * 2 - 1); Q[:, 2 if a == 0 else 0] += rng.uniform(-.06, .06, len(near)) if a != 1 else 0
                D = Q - P[near]; d = np.linalg.norm(D, axis=1); D /= d[:, None]; cs = (D * N[near]).sum(1); em = np.clip(D[:, 1] * 1.0, 0, 1) * .8 + .2 if ax != 'y' else np.clip(D[:, 0], 0, 1) * .6 + .4; ok = np.flatnonzero(cs > 0.001)
                o = P[near[ok]] + N[near[ok]] * .006; tf = s.first(o, D[ok]); vis = tf > d[ok] - .05; j = ok[vis]
                out[near[j]] += (i * 3.4 * em[j] * cs[j] / (d[j] ** 2 + .22) / ns)[:, None] * np.array(col)
        return out
    def first(s, O, D):
        t = np.full(len(O), 1e9)
        for a in range(0, len(O), 400000):
            loc, ri, _ = s.ray.intersects_location(O[a:a + 400000], D[a:a + 400000], multiple_hits=False)
            if len(ri): t[a + ri] = np.linalg.norm(loc - O[a + ri], axis=1)
        return t
    def indirect(s, P, N, nr, rng, reach=.45):
        """One bounce off whatever is in view, and how open the spot is (1 = nothing within reach)."""
        H_ = s.Hs[rng.permutation(64)[:nr]] if nr < 64 else s.Hs; u, w = s.basis(N); D = (H_[None, :, 0:1] * u[:, None] + H_[None, :, 1:2] * w[:, None] + H_[None, :, 2:3] * N[:, None]).reshape(-1, 3); O = np.repeat(P + N * .006, nr, 0); L = np.zeros((len(O), 3)); op = np.ones(len(O))
        for a in range(0, len(O), 400000):
            loc, ri, ti = s.ray.intersects_location(O[a:a + 400000], D[a:a + 400000], multiple_hits=False)
            if not len(ri): continue
            n = s.fn[ti]; n = np.where(((n * D[a + ri]).sum(1) > 0)[:, None], -n, n); L[a + ri] = (s.direct(loc, n, 1, rng) + .10) * s.alb[ti]; op[a + ri] = np.clip(np.linalg.norm(loc - O[a + ri], axis=1) / reach, 0, 1) ** .5
        return L.reshape(-1, nr, 3).mean(1), op.reshape(-1, nr).mean(1)
    @staticmethod
    def tone(L): return L / (1 + (L / 1.45) ** 4) ** .25
    def full(s, D, I, op): return s.tone((D * (.75 + .25 * op[:, None]) + (I * 1.9 + .035) * (.25 + .75 * op[:, None])) * 1.0)
    def at(s, P, N):
        """Light at the corners of the things in the rooms (world positions)."""
        rng = np.random.default_rng(1); P = P - (s.bk['x'], s.bk['fy'], s.bk['z']); I, op = s.indirect(P, N, 32, rng, .30); return s.tone(s.direct(P, N, 6, rng) * 1.5 * (.8 + .2 * op[:, None]) + (I * 3.2 + .10) * (.35 + .65 * op[:, None]))   # a little more fill than the walls get: these are the darker things
    def tri(s, c):
        p = c['p']; P = c['o'] + p[:, :1] * c['u'] + p[:, 1:] * c['v']; f = np.array([(0, i, i + 1) for i in range(1, len(p) - 1)]); n = np.cross(P[1] - P[0], P[2] - P[0]); return P, (f if n @ c['n'] > 0 else f[:, ::-1])
    def lightmap(s):
        """Pack the charts, light every texel, smooth the grain, and put the panels in the model."""
        rng = np.random.default_rng(2); pad = 2
        def pack(t):
            R_ = [(max(3, math.ceil(np.ptp(c['p'][:, 0]) * c['k'] / t)), max(3, math.ceil(np.ptp(c['p'][:, 1]) * c['k'] / t))) for c in s.charts]; R_ = [(w, h, 0) if w >= h else (h, w, 1) for w, h in R_]; o = sorted(range(len(R_)), key=lambda i: -R_[i][1]); x = y = rh = 0; pos = {}
            for i in o:
                w, h = R_[i][0] + 2 * pad, R_[i][1] + 2 * pad
                if w > LM: return None
                if x + w > LM: x = 0; y += rh; rh = 0
                pos[i] = (x + pad, y + pad); x += w; rh = max(rh, h)
                if y + rh > LM: return None
            return pos, R_
        t = .015
        while not pack(t): t *= 1.02
        pos, R_ = pack(t); print(s.m, 'light map: %.1f cm a texel, %d panels' % (t * 100, len(s.charts))); img = np.zeros((LM, LM, 3), 'f4')
        tread = s.tread
        for i, c in enumerate(s.charts):
            w, h, rot = R_[i]; X, Y_ = pos[i]; lo = c['p'].min(0); sz = np.ptp(c['p'], axis=0); gx, gy = np.meshgrid((np.arange(-pad, w + pad) + .5) / w, (np.arange(-pad, h + pad) + .5) / h); a, b = (gy, gx) if rot else (gx, gy); q = np.stack([a.ravel(), b.ravel()], -1).clip(.002, .998) * sz + lo
            if len(c['p']) > 4: q[:, 1] = np.clip(q[:, 1], None, np.interp(q[:, 0], [0, sz[0]], [c['p'][-1][1], c['p'][-2][1]]) - .01); q[:, 1] = np.maximum(q[:, 1], np.interp(q[:, 0], c['p'][:4, 0], c['p'][:4, 1]) + .0)
            P = c['o'] + q[:, :1] * c['u'] + q[:, 1:] * c['v']; N = np.tile(c['n'], (len(P), 1)); D = s.direct(P, N, 4, rng); sh = gx.shape
            st = max(1, round(.16 / t / c['k'])); gi = np.unique(np.r_[np.arange(0, sh[0], st), sh[0] - 1]); gj = np.unique(np.r_[np.arange(0, sh[1], st), sh[1] - 1]); idx = (gi[:, None] * sh[1] + gj[None]).ravel(); I, _ = s.indirect(P[idx], N[idx], 64, rng); I = I.reshape(len(gi), len(gj), 3)   # bounce light on a coarse grid
            from scipy.interpolate import RegularGridInterpolator as RG
            Ii = RG((gi, gj), I)(np.stack(np.mgrid[0:sh[0], 0:sh[1]], -1).reshape(-1, 2)); st2 = max(1, round(.05 / t / c['k'])); gi = np.unique(np.r_[np.arange(0, sh[0], st2), sh[0] - 1]); gj = np.unique(np.r_[np.arange(0, sh[1], st2), sh[1] - 1]); idx = (gi[:, None] * sh[1] + gj[None]).ravel(); op = s.open(P[idx], N[idx], rng).reshape(len(gi), len(gj)); op = RG((gi, gj), op)(np.stack(np.mgrid[0:sh[0], 0:sh[1]], -1).reshape(-1, 2))
            from scipy.ndimage import gaussian_filter
            G = lambda A, k: np.stack([gaussian_filter(A.reshape(*sh, -1)[..., j], k, mode='nearest') for j in range(A.reshape(*sh, -1).shape[-1])], -1).reshape(len(P), -1); L = s.full(G(D, .9), Ii, G(op, .6)[:, 0])
            if 'tread' in c and tread is not None:   # the mud and boot prints of the old flight's picture
                z = P[:, 2]; u_ = ((P[:, 0] + SW) / (2 * SW)).clip(0, .999); v_ = ((z - HC) / (s.S1 - HC)).clip(0, .999); L = L * tread[((1 - v_) * tread.shape[0]).astype(int).clip(0, tread.shape[0] - 1), (u_ * tread.shape[1]).astype(int)]
            img[Y_ - pad:Y_ + h + pad, X - pad:X + w + pad] = L.reshape(*sh, 3)
            P3, f = s.tri(c); r = (c['p'] - lo) / sz; r = r[:, ::-1] if rot else r; lu = np.stack([(X + r[:, 0] * w) / LM, (Y_ + r[:, 1] * h) / LM], -1); tu = np.asarray(c['tuv'](P3), float) / 2.7
            if c['mat'] in ('wall', 'step'): tu[:, 1] = 1 - tu[:, 1]
            if len(c['p']) > 4 or (c['mat'] == 'wall' and P3[:, 1].max() > H > P3[:, 1].min() + .01): P3, f, lu, tu = s.cut(c, P3, f, lu)
            s.k.add((P3, f), 'tex:B_shell_' + c['mat'], (1, 1, 1), None, 'rooms', uv=np.column_stack([tu, lu]))
        print(s.m, 'light map mean %.2f max %.2f' % (img[img > 0].mean(), img.max())); Image.fromarray((srgb(img / LIT_MAX).clip(0, 1) * 255 + .5).astype('u1')).save(f'{TMP}/{s.m}_light.png')
    def open(s, P, N, rng): 
        H_ = s.Hs[::3]; nr = len(H_); u, w = s.basis(N); D = (H_[None, :, 0:1] * u[:, None] + H_[None, :, 1:2] * w[:, None] + H_[None, :, 2:3] * N[:, None]).reshape(-1, 3); return (np.clip(s.first(np.repeat(P + N * .006, nr, 0), D) / .45, 0, 1) ** .5).reshape(-1, nr).mean(1)
    def cut(s, c, P3, f, lu):
        """Panels whose tile coordinates bend (over a tile's height, along the stairs) are cut where they do."""
        t = trimesh.Trimesh(P3, f, process=False); planes = []
        if len(c['p']) > 4: k = s.rise / (s.S1 - s.S0); n = np.array([0, 1, -k]); planes = [((0, 0, s.S0), (0, 0, 1)), ((0, H, s.S0), n / np.linalg.norm(n)), ((0, 0, s.S1), (0, 0, 1))]
        else: planes = [((0, H, 0), (0, 1, 0))]
        V, F = P3, f
        for o, n in planes:
            a = trimesh.intersections.slice_faces_plane(V, F, np.array(n, float), np.array(o, float)); b = trimesh.intersections.slice_faces_plane(V, F, -np.array(n, float), np.array(o, float)); F = np.concatenate([a[1], b[1] + len(a[0])]); V = np.concatenate([a[0], b[0]])
        A = np.column_stack([P3 @ c['u'], P3 @ c['v'], np.ones(len(P3))]); X, *_ = np.linalg.lstsq(A, lu, rcond=None); l2 = np.column_stack([V @ c['u'], V @ c['v'], np.ones(len(V))]) @ X
        tc = V[F].mean(1); V2 = V[F].reshape(-1, 3); m = np.repeat(tc, 3, 0); pull = V2 + (m - V2) * 1e-5; tu = np.asarray(c['tuv'](pull), float) / 2.7; tu[:, 1] = 1 - tu[:, 1]; return V2, np.arange(len(V2)).reshape(-1, 3), l2[F].reshape(-1, 2), tu
    # ---- the head-house on the surface and its blast door (sun-lit)
    def head(s, g):
        k, bk, rise, S1 = s.k, s.bk, s.rise, s.S1; ZB, ZF = HC - .45, S1 + .45; W2 = SW + .42; yb = bk['gmin'] - bk['fy'] - 1.2; yr = rise + 2.55; zm = (ZB + ZF) / 2; k.node('head', (bk['x'], bk['fy'], bk['z'])); CON = (.72, .70, .65) if s.m != 'antarctic' else (.76, .78, .79); ST = (.27, .30, .285)
        a = lambda sh, cls, col, M=None, split=.6: k.add(sh, cls, col, M, 'head', split=split); b = lambda cls, col, w, h, d, x, y, z, bv=.02, split=.6: a(rbox((w, h, d), bv), cls, col, T(x, y, z), split)
        for q in (-1, 1): b('concrete', CON, .34, yr - yb, ZF - ZB, q * (SW + .25), (yr + yb) / 2, zm); b('concrete', CON, W2 - .78, yr - yb, .34, q * (.78 + (W2 - .78) / 2), (yr + yb) / 2, ZF - .17)
        b('concrete', CON, W2 * 2, yr - yb, .34, 0, (yr + yb) / 2, ZB + .17); b('concrete', CON, W2 * 2, yr - rise - 2.2, .34, 0, (yr + rise + 2.2) / 2, ZF - .17); b('concrete', CON, W2 * 2 + .4, .22, ZF - ZB + .7, 0, yr + .11, zm + .15, .03)
        b('rubber', (.16, .165, .16), W2 * 2 + .30, .03, ZF - ZB + .60, 0, yr + .235, zm + .15, .008)
        for q in (-1, 1): b('steel', ST, .05, .10, ZF - ZB + .74, q * (W2 + .21), yr + .22, zm + .15, .008); b('steel', ST, W2 * 2 + .46, .10, .05, 0, yr + .22, zm + .15 + q * (ZF - ZB + .72) / 2, .008)
        for q in (-1, 1): b('steel', ST, .10, 2.24, .20, q * .76, rise + 1.12, ZF - .10, .012); b('steel', ST, .06, 2.30, .02, q * .82, rise + 1.15, ZF + .005, .004)
        b('steel', ST, 1.62, .10, .20, 0, rise + 2.25, ZF - .10, .012); b('steel', ST, 1.72, .06, .02, 0, rise + 2.32, ZF + .005, .004); b('steel', ST, 1.5, .03, .4, 0, rise + .012, ZF - .14, .006)
        ay = float(g(bk['x'], bk['z'] + ZF + .95)) - bk['fy']; b('concrete', CON, 2.7, .30, 1.9, 0, ay - .09, ZF + .95, .03); b('steel', ST, 1.2, .02, .5, 0, ay + .065, ZF + .40, .004)
        for i in range(12): b('steel', (.45, .46, .46), 1.14, .014, .012, 0, ay + .078, ZF + .18 + i * .04, 0, 0)
        for q in (-1, 1):   # drain scuppers and lifting eyes
            for z in (ZB + 1.0, ZF - 1.6): a(tube([(q * W2, yr - .10, z), (q * (W2 + .14), yr - .13, z)], .035, 10), 'steel', ST, None, 0)
            for z in (ZB + .2, ZF - .1): a(ring(.05, .010, 12, 6, 'x'), 'steel', ST, T(q * (W2 - .1), yr + .29, z), 0)
        for z in (ZB + 1.2, ZB + 2.6): a(cyl(.15, .55, 20), 'steel', ST, T(.35, yr + .5, z), 0); a(lathe([(.16, 0), (.27, .02), (.275, .04), (.05, .16), (0, .165)], 20, 'y'), 'steel', ST, T(.35, yr + .80, z), 0); a(lathe([(.21, 0), (.20, .03), (.15, .03)], 20, 'y'), 'steel', ST, T(.35, yr + .25, z), 0)
        a(tube(bend([(W2 + .03, yb + .9, ZB + .4), (W2 + .03, rise + 2.05, ZB + .4), (W2 + .03, rise + 2.05, ZF - .6), (W2 + .03, rise + 1.9, ZF - .6)], .08), .018, 8), 'steel', (.55, .56, .56), None, 0); b('paint', (.42, .44, .42), .11, .22, .17, W2 + .05, rise + 1.86, ZF - .6, .012)
        for z in np.linspace(ZB + 1, ZF - 1, 4): b('steel', (.55, .56, .56), .02, .05, .05, W2 + .02, rise + 2.05, z, .004, 0)
        b('steel', DARK, .24, .10, .06, 0, rise + 2.47, ZF + .03, .010); a(tube(bend([(0, rise + 2.47, ZF + .05), (0, rise + 2.49, ZF + .14), (0, rise + 2.42, ZF + .14)], .04), .012, 6), 'steel', DARK, None, 0); a(lathe([(.03, .03), (.11, -.02), (.115, -.02), (.035, .045), (0, .05)], 18, 'y'), 'paint', (.20, .28, .24), T(0, rise + 2.41, ZF + .14), 0)
        s.mats['raw:bulb'] = {'pbrMetallicRoughness': {'baseColorFactor': [1, .87, .63, 1], 'metallicFactor': 0, 'roughnessFactor': 1}, 'emissiveFactor': [1, .69, .35]}; a(lathe([(0, -.045), (.03, -.035), (.04, 0), (.02, .035), (0, .04)], 14, 'y'), 'raw:bulb', (1, 1, 1), T(0, rise + 2.385, ZF + .14), 0)
        # the leaf, hung on the right jamb
        k.node('door_piv', (.72, rise, ZF - .12), 'head'); p = lambda sh, cls, col, M=None, split=.45: k.add(sh, cls, col, M, 'door_piv', split=split); DM = (.345, .385, .36)
        p(rbox((1.44, 2.14, .07), .012), 'paint', DM, T(-.72, 1.09, 0)); fr = (.29, .32, .30)
        for zz in (-1, 1):
            z = zz * .043
            for x in (-1.40, -.04): p(rbox((.06, 2.10, .03), .006), 'paint', fr, T(x, 1.09, z))
            for y in (.05, .42, 1.09, 1.76, 2.13): p(rbox((1.40, .06, .03), .006), 'paint', fr, T(-.72, y, z))
            for y in np.linspace(.12, 2.06, 14): p(cyl(.010, .010, 8, 'z', b=.002), 'steel', STEEL, T(-1.40, y, zz * .060), 0); p(cyl(.010, .010, 8, 'z', b=.002), 'steel', STEEL, T(-.04, y, zz * .060), 0)
            W = T(-.98, 1.10, zz * .125); p(ring(.15, .013, 32, 8, 'z'), 'steel', STEEL, W, 0); p(cyl(.034, .15, 16, 'z'), 'steel', STEEL, T(-.98, 1.10, zz * .075), 0)
            for i in range(3): p(tube([(-.15, 0, 0), (.15, 0, 0)], .009, 8), 'steel', STEEL, W @ R('z', i * 60), 0)
            p(cyl(.075, .02, 24, 'z'), 'paint', fr, T(-.98, 1.10, zz * .045), 0)
            for y0, y1 in ((1.18, 2.05), (.13, 1.02)): p(tube([(-.98, y0, zz * .062), (-.98, y1, zz * .062)], .012, 8), 'steel', STEEL, None, 0)   # locking bars run from the wheel to top and bottom
            p(tube([(-1.02, 1.10, zz * .062), (-1.42, 1.10, zz * .062)], .012, 8), 'steel', STEEL, None, 0)
            for y in (.20, .90, 1.30, 1.98): p(rbox((.06, .05, .03), .005), 'steel', ST, T(-.98, y, zz * .062), 0)
        for y in (.50, 1.10, 1.70): p(rbox((.14, .20, .03), .006), 'steel', ST, T(-.08, y, .070), 0); p(cyl(.022, .24, 12), 'steel', STEEL, T(0, y, .06), 0)
        for tx, im, w, h, node, c, uv_ in s.boards(): 
            cls = 'tex:' + tx; im.save(f'{TMP}/{s.m}_{tx}.png'); s.images[cls] = f'{TMP}/{s.m}_{tx}.png'; s.mats[cls] = {'pbrMetallicRoughness': {'metallicFactor': 0, 'roughnessFactor': .6}}; c = np.array(c, float); k.add(quad(c + (-w / 2, -h / 2, 0), c + (w / 2, -h / 2, 0), c + (w / 2, h / 2, 0), c + (-w / 2, h / 2, 0)), cls, (1, 1, 1), None, node, uv=np.array([(0, 1), (1, 1), (1, 0), (0, 0.)]))
    def boards(s):
        nm = s.cfg['name']; F = lambda n: ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', n); out = []
        for tx, t, W, h, bg, node, c, w, hh in (('plate', nm, 768, 132, '#1c1f1d', 'head', (0, s.rise + 2.66, s.S1 + .953), 1.16, .20), ('doorname', nm.split(' · ')[0], 384, 80, '#d6d1bf', 'door_piv', (-.60, 1.925, .0365), .66, .137)):
            im = Image.new('RGB', (W, h), bg); g = ImageDraw.Draw(im); n = 70
            while g.textlength(t, F(n)) > W * .92: n -= 2
            g.text((W / 2, h / 2), t, '#ece4cf' if tx == 'plate' else '#22261f', F(n), anchor='mm'); out.append((tx, im, w, hh, node, c, None))
        return out

def run(m):
    os.makedirs(TMP, exist_ok=True); s = Bunker(m); s.glow = {}; s.mats = {}; s.images = {}
    j, B, items, piv = dw.load(f'{HERE}/world_src/bunker_{m}.glb'); w = dw.World(m); w.j, w.B = j, B
    def tex(it): return Image.open(w.src_image(it.mat['pbrMetallicRoughness']['baseColorTexture']['index']))
    board = next(i for i in items if i.is_(3.5, 1.75, 0, tol=.03)); s.draw(tex(board).transpose(Image.FLIP_TOP_BOTTOM))
    flight = min((i for i in items if 'baseColorTexture' in i.mat.get('pbrMetallicRoughness', {}) and i.size[1] < 1e9 and tex(i).size == (256, 1024)), key=lambda i: i.tris, default=None); s.tread = None
    if flight is not None: t = lin(np.asarray(tex(flight).convert('RGB')).astype('f4') / 255); s.tread = np.clip(t / np.percentile(t, 70, axis=(0, 1)), .25, 1.25)
    s.shell(); s.props(); s.light(); s.lightmap(); s.atlas()
    for v in s.noocc.nodes['rooms']['parts']: s.k.nodes['rooms']['parts'].append(v)
    s.head(w.g)
    # what stands round the head-house (sandbags, flags, posts, leaves): as it was, in the shared surfaces
    known = {i for i, (n, _) in piv.items()}; root = {}
    for it in items:
        if len(it.path) == 2 or (len(it.path) == 1): root[it] = 1
    for it in root:
        if min(it.size) < .001 and it.size[0] > 1.4: continue   # the old name plate
        t = it.mat.get('pbrMetallicRoughness', {}).get('baseColorTexture'); al = it.mat.get('alphaMode')
        n = s.k.node('extra', (s.bk['x'], s.bk['fy'], s.bk['z'])); 
        if al in ('MASK', 'BLEND') or (t and it.tris == 2) or it.mat.get('doubleSided'):
            w.k = s.k; w.cell = lambda c: 'extra'; w.images, w.mats = s.images, s.mats; w.keep(it, 'extra')
            if al == 'MASK' or it.mat.get('doubleSided') and it.tris > 8: s.mats['tex:extra_%d' % it.mi].setdefault('pbrMetallicRoughness', {})['baseColorFactor'] = [.17, .35, .115, 1]   # leaves: their old vertex tint
        elif it.box and it.is_(.52, .2, .95): s.k.add(xf(rbox((.50, .20, .92), .085), T(-s.bk['x'], -s.bk['fy'], -s.bk['z']) @ it.frame), 'canvas', (.60, .53, .40), None, 'extra', split=.3)
        else: o = np.array((s.bk['x'], s.bk['fy'], s.bk['z'])); s.k.add((it.world() - o, it.F), 'steel' if it.mat.get('pbrMetallicRoughness', {}).get('metallicFactor', 1) > .3 else 'wood', dw.colour(it), None, 'extra', split=.6)
    im = tiles(m, s.seed)
    for k_, a in im.items(): Image.fromarray((a * 255 + .5).astype('u1')).save(f'{TMP}/{m}_{k_}.jpg', quality=95, subsampling=0)
    import bunker_tiles as bt; st = bt.floor(dict(s.cfg, style='concrete', floor=s.cfg['step']), s.seed + 300); Image.fromarray((st * 255 + .5).astype('u1')).resize((512, 512), 1).save(f'{TMP}/{m}_step.jpg', quality=95, subsampling=0)
    for c in ('wall', 'floor', 'ceil', 'step'): s.images['tex:B_shell_' + c] = f'{TMP}/{m}_{c}.jpg'; s.mats['tex:B_shell_' + c] = {'pbrMetallicRoughness': {'metallicFactor': 0, 'roughnessFactor': 1}}
    s.images['tex:glow_pics'] = f'{TMP}/{m}_pics.png'; s.images['tex:B_light'] = f'{TMP}/{m}_light.png'
    s.k.add(quad((0, -.5, 0), (.01, -.5, 0), (.01, -.49, 0), (0, -.49, 0)), 'tex:B_light', (1, 1, 1), None, 'rooms', uv=np.array([(0, 0), (1, 0), (1, 1), (0, 1.)]))   # carries the light map into the model
    for g, c in s.glow.items(): q = np.array(c) * 2.1 / LIT_MAX / 1.4; s.mats[g] = {'pbrMetallicRoughness': {'baseColorFactor': [*(q / max(1, q.max())).tolist(), 1], 'metallicFactor': 0, 'roughnessFactor': 1}}
    lo = lambda x, z: w.g(x, z)
    s.k.write(f'{ROOT}/models/bunker_{m}.glb', ground=lo, dust={'desert': (.60, .48, .34), 'antarctic': (.80, .84, .88), 'jungle': (.24, .22, .15), 'tundra': (.36, .32, .26)}[m], dust_k=.35, dust_h=.6, images=s.images, mats=s.mats, occluders=[trimesh.Trimesh(*w.g.patch(s.bk['x'] - 20, s.bk['x'] + 20, s.bk['z'], s.bk['z'] + 40), process=False)], thin=.05, lit={'rooms': s.at})
    # colliders of the new floor-standing things: after the old ones, whose numbers the door uses
    d = s.bk; d['cols'] = [c for c in d['cols'] if len(c) == 7] + [[d['x'] + x, d['z'] + z, hw, hd, 0, d['fy'] - 1, d['fy'] + 3, 1] for x, z, hw, hd in s.cols]; json.dump(d, open(f'{ROOT}/data/bunker_{m}.json', 'w'), separators=(',', ':'))

if __name__ == '__main__':
    for m in (sys.argv[1:] or BUNK): run(m)
