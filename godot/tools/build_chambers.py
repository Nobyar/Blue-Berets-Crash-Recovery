"""Builds the inner chambers of the four wrecked craft: models/chamber_<species>.glb, one per species, in the frame of
scripts/chamber.gd with the origin on the floor at the middle of the room's front edge (+z into the hull, +y up). The room
sizes are Chamber.ROOM and EGG; the front wall and the passage are built in the game, because the doorway differs from wreck
to wreck. Light is traced here (soft shadows, one bounce) from the glowing parts, as two strengths a point: 0 the steady
light, 1 the one that breathes or gutters. Surfaces: "C_<class>" lit, "glow_a" / "glow_b" lamps of those two lights,
"glow_c" small marks, "glass", "crystal_a" / "crystal_b", "wet". scripts/chamber_kit.gd puts the materials on.
Needs meshkit's packages.   python3 godot/tools/build_chambers.py [species ...]"""
import math, os, sys, time
import numpy as np
import trimesh
import meshkit as mk
from meshkit import T, S, R, rbox, lathe, cyl, tube, bend, ring, plate, xf, lin, Kit, split_long, vnoise
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); TILE = 2.4; TAU = math.tau
rad, cos, sin = math.radians, math.cos, math.sin

def grid(P, uv=None):
    """Skin over an (m, n, 3) block of points."""
    P = np.asarray(P, float); m, n = P.shape[:2]; i = np.arange(m * n).reshape(m, n); a, b, c, d = i[:-1, :-1].ravel(), i[1:, :-1].ravel(), i[:-1, 1:].ravel(), i[1:, 1:].ravel()
    return P.reshape(-1, 3), np.concatenate([np.stack([a, b, c], 1), np.stack([b, d, c], 1)])
def face(sh, c):
    """Turn a whole skin so that it looks towards c."""
    V, F = sh; t = V[F]; n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); return (V, F) if (n * (np.asarray(c, float) - t.mean(1))).sum() > 0 else (V, F[:, ::-1])
def vtube(pts, r, seg=10, flat=1.0, caps=True):
    """Bar along a path whose radius changes on the way."""
    P = np.array(pts, float); r = np.broadcast_to(np.asarray(r, float), len(P)); V, F = tube(P, 1.0, seg, caps=caps); n = len(P) * seg; c = np.repeat(P, seg, 0); V = V.copy(); V[:n] = c + (V[:n] - c) * np.repeat(r, seg)[:, None]; return V, F
def spline(pts, n=24):
    from scipy.interpolate import CubicSpline
    P = np.array(pts, float); t = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; return CubicSpline(t, P)(np.linspace(0, t[-1], n))
def ball(rx, ry=None, rz=None, seg=20, n=10): return xf(lathe([(sin(math.pi * k / n), -cos(math.pi * k / n)) for k in range(n + 1)], seg, 'y'), S(rx, rx if ry is None else ry, rx if rz is None else rz))

class Room:
    def __init__(s, sp, power=1.0): s.sp = sp; s.power = power; s.k = Kit(); s.k.node('room'); s.lamps = []; s.r = np.random.default_rng(5)
    def add(s, sh, cls, col=(1, 1, 1), M=None, angle=50, split=0.4, uv=None): s.k.add(sh, cls, col, M, 'room', angle=angle, split=split, uv=uv)
    def skin(s, P, uv, cls, col, c, angle=35): V, F = face(grid(P), c); s.add((V, F), cls, col, angle=angle, uv=np.asarray(uv, float).reshape(-1, 2) / TILE)
    def lamp(s, g, pts, power, size=0.05, up=None): s.lamps.append((g, np.atleast_2d(np.array(pts, float)), power * s.power, size, up))   # power is shared over the points
    def flat(s, poly, y, cls, col, up=True, step=0.16):
        """A level floor or ceiling over an outline of (x, z)."""
        from shapely.geometry import Polygon, box
        pg = Polygon(poly); x0, z0, x1, z1 = pg.bounds; V = []; F = []; m = 0
        for x in np.arange(x0, x1, step):
            for z in np.arange(z0, z1, step):
                q = pg.intersection(box(x, z, min(x + step, x1), min(z + step, z1)))
                if q.is_empty or q.geom_type != 'Polygon' or q.area < 1e-7: continue
                c = np.array(q.exterior.coords)[:-1]; n = len(c); V.append(np.column_stack([c[:, 0], np.full(n, y), c[:, 1]])); F += [(m, m + i, m + i + 1) for i in range(1, n - 1)]; m += n
        V = np.concatenate(V); F = np.array(F); t = V[F]; nn = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])[:, 1]; bad = (nn > 0) != up; F[bad] = F[bad][:, ::-1]; s.add((V, F), cls, col, uv=V[:, [0, 2]] / TILE)
    # ---- light
    def trace(s):
        def scene(least):   # without things too small to shade a surface whose corners lie this far apart: they only leave blotches
            V, F, A = [], [], []; n = 0
            for v, f, cls, col, *_ in s.k.nodes['room']['parts']:
                if cls.startswith('raw:') or (cls not in ('wall', 'floor') and np.sort(np.ptp(v, axis=0))[1 if least < .3 else 0] < least): continue
                V.append(v); F.append(f + n); n += len(v); A.append(np.full(len(f), float(lin(col).mean()) * 0.75))
            m = trimesh.Trimesh(np.concatenate(V), np.concatenate(F), process=False); return m, trimesh.ray.ray_pyembree.RayMeshIntersector(m), np.concatenate(A)
        s.shell = np.unique(np.round(np.concatenate([v for v, f, cls, *_ in s.k.nodes['room']['parts'] if cls in ('wall', 'floor')]), 3), axis=0); s.sets = [scene(.13), scene(.34)]; s.Es = []
        k = np.arange(48) + .5; ph = np.arccos(np.sqrt(1 - k / 48)); th = np.pi * (1 + 5 ** .5) * k; s.H = np.stack([np.sin(ph) * np.cos(th), np.sin(ph) * np.sin(th), np.cos(ph)], -1)
        for m, ray, A in s.sets: s.ray = ray; s.E = s.direct(m.triangles_center, m.face_normals, 0.5) * A[:, None]; s.E += 0.7 * s.gather(m.triangles_center, m.face_normals)[0] * A[:, None]; s.Es.append(s.E)
    def first(s, O, D):
        t = np.full(len(O), 1e9); fi = np.full(len(O), -1)
        for a in range(0, len(O), 400000):
            loc, ri, ti = s.ray.intersects_location(O[a:a + 400000], D[a:a + 400000], multiple_hits=False)
            if len(ri): t[a + ri] = np.linalg.norm(loc - O[a + ri], axis=1); fi[a + ri] = ti
        return t, fi
    def direct(s, P, N, frac=1.0):
        out = np.zeros((len(P), 2))
        for g, Q, pw, size, up in s.lamps:
            if frac < 1 and len(Q) > 3: Q = Q[::2]
            for q in Q:
                D = q - P; d = np.linalg.norm(D, axis=1); D = D / np.maximum(d, 1e-6)[:, None]; cs = np.clip((D * N).sum(1) * 0.92 + 0.08, 0, 1)
                if up is not None: cs = cs * np.clip(-(D @ np.array(up, float)) * 0.8 + 0.2, 0, 1)
                e = pw / len(Q) * cs / (d * d + size); ok = np.flatnonzero(e > 0.002)
                if not len(ok): continue
                t, _ = s.first(P[ok] + N[ok] * .006, D[ok]); out[ok, g] += e[ok] * (t > d[ok] - size - 0.02)
        return out
    def gather(s, P, N):
        u = np.cross(N, np.where(np.abs(N[:, 1:2]) < .9, [[0, 1., 0]], [[1., 0, 0]])); u /= np.maximum(np.linalg.norm(u, axis=1), 1e-9)[:, None]; w = np.cross(N, u); H = s.H; D = (H[None, :, 0:1] * u[:, None] + H[None, :, 1:2] * w[:, None] + H[None, :, 2:3] * N[:, None]).reshape(-1, 3)
        t, f = s.first(np.repeat(P + N * .006, len(H), 0), D); E = np.where((f >= 0)[:, None], s.E[f], 0.0) if hasattr(s, 'E') else np.zeros((len(D), 2)); return E.reshape(len(P), -1, 2).mean(1), (np.clip(t / .5, 0, 1) ** .5).reshape(len(P), -1).mean(1)
    def light(s, P, N):   # the walls' own corners see only the big things
        from scipy.spatial import cKDTree
        w = cKDTree(s.shell).query(P)[0] < .0015; L = np.zeros((len(P), 2))
        for k, q in ((0, ~w), (1, w)):
            if q.any(): s.ray = s.sets[k][1]; s.E = s.Es[k]; L[q] = s.lit(P[q], N[q])
        return L
    def lit(s, P, N):
        I, op = s.gather(P, N); L = s.direct(P, N) * (.6 + .4 * op[:, None]) + (I * 2.2 + np.array([s.fill, s.fill * .3])) * (.2 + .8 * op[:, None]); return L / (1 + (L / 1.7) ** 4) ** .25
    def write(s, fill=0.05):
        s.fill = fill; t = time.time(); s.trace(); mk.TILE.update(wall=TILE, floor=TILE); s.k.write(f'{ROOT}/models/chamber_{s.sp}.glb', lit={'room': s.light}); print(s.sp, '%.0f s' % (time.time() - t))

# ------------------------------------------------------------------ grey: a round room of seamless pale metal
def grey():
    s = Room('grey', .30); r = s.r; ZC = 1.95 - 0.32; H = 2.4; RW = 1.86; PALE = (.80, .83, .87); MID = (.56, .60, .65); DARK = (.25, .27, .30); ctr = (0, 1.2, ZC)
    at = lambda a, d=0.0, y=0.0: T(0, y, ZC) @ R('y', -a) @ T(d, 0, 0)   # +x outward at angle a (degrees, from +x towards +z)
    def sweep(prof, a0, a1, n, cls, col, c, planar=False):
        pr = np.array(prof, float); a = np.radians(np.linspace(a0, a1, n + 1)); P = np.stack([np.outer(np.cos(a), pr[:, 0]), np.repeat(pr[None, :, 1], n + 1, 0), ZC + np.outer(np.sin(a), pr[:, 0])], -1); L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pr, axis=0), axis=1))]
        P[..., 2] = np.maximum(P[..., 2], 0.0); s.skin(P, P[..., [0, 2]] if planar else np.stack([np.repeat(a[:, None] * RW, len(pr), 1), np.repeat(L[None], n + 1, 0)], -1), cls, col, c)
    a0, a1 = -57.5, 237.5; cove = [(1.62 + .24 * sin(t), .24 - .24 * cos(t)) for t in np.linspace(0, math.pi / 2, 7)]
    body = [(RW, y) for y in np.arange(.46, 1.98, .15)]
    sweep(cove + [(RW, .34), (RW + .055, .345), (RW + .055, .425), (RW, .43)] + body + [(RW, 1.99), (RW + .06, 1.995), (RW + .06, 2.085), (RW, 2.09)] + [(1.62 + .24 * cos(t), 2.14 + .24 * sin(t)) for t in np.linspace(0, math.pi / 2, 7)], a0, a1, 72, 'wall', PALE, ctr)
    sweep([(1.95, 0), (1.62, 0), (1.45, 0), (1.25, 0), (1.05, 0), (.85, 0), (.65, 0), (.45, 0), (.22, 0), (0, 0)], 0, 360, 72, 'floor', MID, (0, 3, ZC), True)
    sweep([(1.95, 2.38), (1.62, 2.38), (1.36, 2.38), (1.34, 2.35), (1.10, 2.35), (.86, 2.35), (.84, 2.31), (.70, 2.31), (.66, 2.28), (.58, 2.28), (.56, 2.315), (.0, 2.315)], 0, 360, 72, 'wall', PALE, (0, 1, ZC), True)
    for d, w in ((.50, .012), (.62, .03), (1.52, .02)):   # rings let into the deck
        s.add(lathe([(d + w, .001), (d + w - .004, .006), (d + .004, .006), (d, .001)], 72, 'y'), 'steel', PALE, T(0, 0, ZC), split=0)
    # light: a ring at the foot of the wall, one round the top, and a lamp in the ceiling
    ringp = lambda d, y, a, b, n: [(cos(t) * d, y, ZC + sin(t) * d) for t in np.radians(np.linspace(a, b, n))]
    for y, g in ((.385, 9), (2.04, 9)): s.add(vtube(ringp(RW + .035, y, a0, a1, 73), .022, 8), 'raw:glow_a', split=0)
    s.lamp(0, ringp(RW - .02, .385, a0 + 8, a1 - 8, 18), 1.7, .06); s.lamp(0, ringp(RW - .02, 2.04, a0 + 8, a1 - 8, 18), 2.4, .06); s.lamp(0, [(cos(t) * .3, 2.27, ZC + sin(t) * .3) for t in np.arange(5) * TAU / 5], 1.9, .06, (0, -1, 0))
    s.add(lathe([(.54, 2.31), (.52, 2.295), (.0, 2.285)], 48, 'y'), 'raw:glow_a', M=T(0, 0, ZC), split=0); s.add(ring(.56, .022, 48, 8), 'steel', MID, T(0, 2.285, ZC), split=0)
    for i in range(6): s.add(rbox((.44, .02, .018), .006), 'steel', DARK, at(i * 60, .30, 2.272), split=0)
    s.add(cyl(.07, .05, 24), 'steel', MID, T(0, 2.268, ZC), split=0)
    for i in range(24): s.add(rbox((.22, .012, .05), .005), 'plastic', DARK, at(i * 15, .97, 2.345), split=0)
    # slim fins up the wall and between them the instruments
    for i, a in enumerate(np.linspace(a0 + 4, a1 - 4, 13)):
        fin = np.array([(0, .44), (-.035, .50), (-.05, .9), (-.05, 1.6), (-.03, 1.93), (0, 1.98)]); s.add(plate([(x, y) for x, y in fin], -.022, .022, .008, axis='z'), 'steel', PALE, at(a, RW), split=.5)
        if i == 12: break
        am = a + (a1 - a0 - 8) / 24; M = at(am, RW)
        if i in (1, 10):   # a console: tilted glass slate in a soft frame
            Q = M @ T(-.03, 1.18, 0) @ R('z', 12); s.add(rbox((.07, .56, .44), .03), 'plastic', DARK, Q); s.add(rbox((.02, .47, .36), .008), 'plastic', (.07, .08, .10), Q @ T(-.035, 0, 0))
            for j in range(9): w = r.uniform(.03, .12); s.add(rbox((.006, .010, w), 0), 'raw:glow_c', M=Q @ T(-.047, .19 - j * .045, -.15 + w / 2 + r.uniform(0, .05)), split=0)
            s.add(xf(ring(.055, .005, 28, 6, 'x'), Q @ T(-.047, .08, .09)), 'raw:glow_c', split=0); s.add(xf(ring(.03, .004, 24, 6, 'x'), Q @ T(-.047, .08, .09)), 'raw:glow_c', split=0); [s.add(cyl(.013, .01, 12, 'x'), 'steel', PALE, Q @ T(-.05, -.12 - .045 * (j // 3), .05 + .045 * (j % 3)), split=0) for j in range(6)]
        elif i % 3 == 0:   # a round port with a dark lens
            Q = M @ T(0, 1.32, 0); s.add(lathe([(.17, 0), (.17, .02), (.15, .045), (.125, .045), (.11, .02), (.11, .0)], 40, 'x'), 'steel', MID, Q @ S(-1, 1, 1), split=0); s.add(lathe([(.11, .005), (.08, .022), (.0, .032)], 32, 'x'), 'raw:lens', M=Q @ S(-1, 1, 1), split=0)
            for j in range(8): s.add(cyl(.008, .012, 8, 'x'), 'steel', PALE, Q @ R('x', j * 45) @ T(-.045, .138, 0), split=0)
        elif i % 3 == 2:   # a column of raised signs
            for j in range(7):
                Q = M @ T(-.004, 1.68 - j * .13, 0); q = r.integers(0, 4)
                if q == 0: s.add(ring(.032, .006, 20, 6, 'x'), 'steel', DARK, Q, split=0)
                elif q == 1: [s.add(rbox((.012, .010, .07), .003), 'steel', DARK, Q @ T(0, .02 * z, 0), split=0) for z in (-1, 0, 1)]
                elif q == 2: s.add(tube([(0, -.03, -.03), (0, .03, 0), (0, -.03, .03)], .006, 6), 'steel', DARK, Q, split=0)
                else: s.add(cyl(.028, .012, 20, 'x'), 'steel', DARK, Q, split=0)
        else:   # a flush bay with rows of slats
            s.add(rbox((.03, .70, .30), .014), 'plastic', MID, M @ T(-.004, 1.25, 0)); [s.add(rbox((.02, .022, .24), .008), 'steel', DARK, M @ T(-.02, .97 + j * .056, 0) @ R('z', 25), split=0) for j in range(11)]
    # four containers on the floor
    drum = [(.0, .0), (.40, .0), (.405, .02), (.39, .05), (.345, .075), (.335, .11), (.335, .25), (.35, .285), (.375, .295), (.385, .315), (.385, .345), (.37, .36), (.325, .362), (.315, .345), (.31, .33), (.0, .33)]
    for i, a in enumerate((20.0, 66.0, 114.0, 160.0)):
        M = at(a, 1.22); s.add(lathe(drum, 40, 'y'), 'steel', MID if i != 1 else (.48, .51, .55), M, split=.3, angle=35)
        for j in range(16): s.add(rbox((.016, .13, .05), .006), 'plastic', DARK, M @ R('y', j * 22.5) @ T(.338, .18, 0), split=0)
        for j in range(6): Q = M @ R('y', j * 60 + 15); s.add(rbox((.05, .075, .07), .012), 'steel', PALE, Q @ T(.375, .325, 0), split=0); s.add(cyl(.010, .075, 10, 'z'), 'steel', DARK, Q @ T(.40, .345, 0), split=0)
        s.add(ring(.352, .008, 40, 6), 'raw:glow_b' if i != 1 else 'raw:glow_c', M=M @ T(0, .268, 0), split=0); p = (M @ (0, .42, 0, 1))[:3]
        for j in range(2): q0 = (M @ (.30, .10, -.12 + .24 * j, 1))[:3]; q1 = (at(a + (-7 if j == 0 else 7), RW - .01, .16) @ (0, 0, 0, 1))[:3]; mid = (q0 + q1) / 2; mid[1] = .035; s.add(vtube(spline([q0, mid, q1], 14), .021, 8), 'rubber', DARK, split=0)
        dome = [(.318, .36), (.33, .375), (.326, .40)] + [(.326 * cos(t), .40 + .235 * sin(t)) for t in np.linspace(.12, math.pi / 2, 12)]; dome[-1] = (0, .635)
        if i != 1:
            s.add(lathe(dome, 44, 'y'), 'raw:glass', M=M, split=0); s.add(lathe([(.31, .372), (.2, .376), (0, .378)], 40, 'y'), 'raw:fluid', M=M, split=0); s.lamp(1, [p + (dx, .0, dz) for dx, dz in ((.18, 0), (-.18, 0), (0, .18), (0, -.18))], .34, .05); s.lamp(1, [p + (0, .28, 0)], .16, .08)
            if i == 2:   # something small and grey, curled up in the mist
                G = (.50, .53, .51); Q = M @ T(0, .435, 0) @ R('y', 40)
                s.add(ball(.115, .062, .075, 24, 12), 'canvas', G, Q @ T(.05, 0, 0), split=0); s.add(ball(.078, .068, .070, 24, 12), 'canvas', G, Q @ T(-.115, .015, .012), split=0); s.add(ball(.040, .036, .036, 16, 8), 'canvas', G, Q @ T(-.155, -.005, .055), split=0)
                for q in (-1, 1): s.add(xf(ball(.020, .011, .008, 14, 8), Q @ T(-.158, .012 + .0 * q, .062 + .026 * q) @ R('z', 20)), 'plastic', (.03, .03, .04), split=0)
                s.add(vtube(spline([(.11, -.01, .04), (.05, .0, .115), (-.03, -.01, .10), (-.09, -.02, .07)], 14), np.linspace(.026, .010, 14), 8), 'canvas', G, Q, split=0); s.add(vtube(spline([(.0, .03, .06), (.0, .03, .115), (-.06, .02, .12), (-.12, -.02, .09)], 14), np.linspace(.016, .007, 14), 8), 'canvas', G, Q, split=0); s.add(vtube(spline([(.05, .0, .07), (.10, .06, .06), (.02, .12, .03), (.05, .19, .0)], 16), .005, 6), 'canvas', (.55, .45, .45), Q, split=0)
            else:
                for j in range(14): q, d = r.uniform(0, TAU), r.uniform(0, .24); s.add(ball(r.uniform(.006, .017), seg=6, n=4), 'raw:glow_b', M=M @ T(cos(q) * d, r.uniform(.39, .52), sin(q) * d), split=0)
        else:   # cracked open: a jagged stump of dome, shards and a spill of the fluid
            n = 40; h = np.interp(np.arange(n), np.arange(0, n + 5, 5), np.r_[(q := r.uniform(.42, .56, 8)), q[:1]]) + r.uniform(-.02, .02, n); rows = []
            for y in (0, .5, 1): yy = .372 + (h - .372) * y; rows.append(np.stack([np.cos(np.arange(n) * TAU / n) * .326 * np.sqrt(np.clip(1 - ((yy - .40).clip(0) / .235) ** 2, 0, 1)), yy, np.sin(np.arange(n) * TAU / n) * .326 * np.sqrt(np.clip(1 - ((yy - .40).clip(0) / .235) ** 2, 0, 1))], -1))
            P = np.array(rows); P = np.concatenate([P, P[:, :1]], 1); s.add(grid(P), 'raw:glass', M=M, split=0)
            for j in range(18):
                q, d = r.uniform(math.pi * .6, math.pi * 1.5), r.uniform(.44, .95); w = r.uniform(.03, .10); tri = np.array([(0, 0), (w, r.uniform(-.02, .02)), (w * r.uniform(.2, .8), w * r.uniform(.5, 1.1))]); s.add(plate(tri, 0, .006, .001, axis='y'), 'raw:glass', M=M @ T(cos(q) * d, .004, sin(q) * d) @ R('y', r.uniform(0, 360)) @ R('x', r.uniform(-8, 8)), split=0)
            t = np.linspace(0, TAU, 49)[:-1]; o = .27 * (1 + .22 * np.sin(t * 3 + 1) + .12 * np.sin(t * 5)); V = np.column_stack([np.r_[0, o * np.cos(t) * 1.5], np.full(49, .005), np.r_[0, o * np.sin(t)]]); F = np.array([(0, 1 + (j + 1) % 48, 1 + j) for j in range(48)]); s.add((V, F), 'raw:wet', M=M @ T(-.62, 0, .05), split=0)
    # the crash: a ceiling leaf hanging open with its cables, and the leaf on the floor against the wall
    M = at(196, 1.12, 2.34); s.add(rbox((.40, .008, .32), .003), 'plastic', (.05, .05, .06), M @ T(0, -.004, 0)); s.add(rbox((.40, .018, .32), .006), 'wall', PALE, M @ T(.20, 0, 0) @ R('z', -68) @ T(-.20, -.012, 0))
    for j in range(5): L = r.uniform(.25, .8); x, z = r.uniform(-.14, .14, 2); e = r.uniform(-.14, .14, 2); s.add(vtube(spline([(x, 0, z), (x * .6 + e[0] * .4, -L * .5, z + e[1] * .3), (x + e[0], -L, z + e[1]), (x + e[0] * 1.6, -L + .06, z + e[1] * 1.7)], 14), .009 if j % 2 else .014, 7), 'rubber', DARK if j % 2 else (.35, .20, .16), M, split=0)
    s.add(rbox((.42, .02, .34), .007), 'wall', PALE, at(214, RW - .16, .21) @ R('z', 66) @ R('x', 8))
    s.write(.035)

# ------------------------------------------------------------------ insectoid: a six-sided cell grown out of resin
def insectoid():
    s = Room('insectoid', .85); r = s.r; RR = 2.9; ZC = RR * .866; H = 3.0; WALL = (.44, .34, .50); RIB = (.36, .30, .38); RESIN = (.42, .34, .35); DARK = (.34, .28, .40); ctr = (0, 1.4, ZC); hexp = [np.array((cos(rad(60 * i)) * RR, ZC + sin(rad(60 * i)) * RR)) for i in range(6)]   # 0 right, 1-2 back, 3 left, 4-5 front
    bump = lambda P, f=1.6, seed=0: (vnoise(P, f, seed) * .65 + vnoise(P, f * 2.3, seed + 1) * .35)
    def wallskin(a, b, y0, y1, amp, inset=.0):
        L = np.linalg.norm(b - a); e = (b - a) / L; n = np.array((-e[1], e[0])); n = n if n @ (np.array((0, ZC)) - a) > 0 else -n; u = np.linspace(0, L, max(3, int(L / .11))); y = np.linspace(y0, y1, max(3, int((y1 - y0) / .12))); U, Y_ = np.meshgrid(u, y); q = a + U[..., None] * e; P = np.stack([q[..., 0], Y_, q[..., 1]], -1); d = inset + amp * bump(P.reshape(-1, 3)).reshape(U.shape); P[..., 0] += n[0] * d; P[..., 2] += n[1] * d
        s.skin(P, np.stack([U, -Y_], -1), 'wall', WALL, ctr, 60); return e, n, L
    # floor and ceiling, softly uneven
    s.flat([tuple(p) for p in hexp], 0.0, 'floor', (.34, .29, .36), True, .22)
    a = np.linspace(0, TAU, 61); rr = np.linspace(0, 1, 16)[:, None]; edge = RR * .866 / np.cos(a % (math.pi / 3) - math.pi / 6); P = np.stack([rr * edge * np.cos(a), np.full((16, 61), H), ZC + rr * edge * np.sin(a)], -1); P[..., 1] -= .05 + .10 * bump(P.reshape(-1, 3), 1.8, 7).reshape(16, 61) * (rr < 1); s.skin(P, P[..., [0, 2]], 'wall', DARK, (0, 0, ZC), 60)
    # the four slanted walls: a comb of rounded cells standing off the skin, some open, some sealed, a few alight
    for w, (i, j) in enumerate(((0, 1), (2, 3), (3, 4), (5, 0))):
        A, B = hexp[i], hexp[j]; e, n, L = wallskin(A, B, 0, H, .06); M = np.eye(4); M[:3, 0] = (e[0], 0, e[1]); M[:3, 1] = (0, 1, 0); M[:3, 2] = (n[0], 0, n[1]); M[:3, 3] = (A[0], 0, A[1])
        if np.linalg.det(M[:3, :3]) < 0: M[:3, 0] *= -1; M[:3, 3] = (B[0], 0, B[1])
        q = .235; t = np.arange(12) * TAU / 12; rh = (.866 / np.cos((t + math.pi / 6) % (math.pi / 3) - math.pi / 6)); rh = rh * .72 + .26
        for row in range(7):
            for c in range(9):
                x = (c + .5 * (row % 2) + .25) * q * 1.78; y = .30 + row * q * 1.54
                if x < .42 or x > L - .42 or y > 2.72 or r.random() < (.06 if 1 < row < 6 else .34): continue
                k = q * r.uniform(.93, 1.02); dep = r.uniform(.05, .105); C = np.array((x, y)); lay = [(1.03, .0), (.99, dep * .8), (.92, dep), (.83, dep * .9), (.76, dep * .45), (.72, .035)]
                P = np.stack([np.stack([C[0] + np.cos(t) * rh * k * f, C[1] + np.sin(t) * rh * k * f, np.full(12, z)], -1) for f, z in lay]); P = np.concatenate([P, P[:, :1]], 1); s.add(face(grid(P), (x, y, 9)), 'plastic', tuple(np.array(RIB) * r.uniform(.8, 1.2)), M, angle=70, split=0)
                z = r.random(); f = np.array([(1, 0), (.8, .3), (.45, .6), (0, .7)]); dm = r.uniform(.03, .075) if z < .62 else -.0; D = np.stack([np.stack([C[0] + np.cos(t) * rh * k * .74 * u, C[1] + np.sin(t) * rh * k * .74 * u, np.full(12, .036 + dm * v)], -1) for u, v in f]); D = np.concatenate([D, D[:, :1]], 1)
                if z < .62: s.add(face(grid(D), (x, y, 9)), 'canvas', tuple(np.array(RESIN) * r.uniform(.7, 1.15)), M, angle=70, split=0)
                elif z < .74:
                    s.add(face(grid(D + (0, 0, .012)), (x, y, 9)), 'raw:glow_a', M=M, angle=70, split=0); g = (M @ (x, y, .16, 1))[:3]; s.lamp(0, [g], .30, .05)
                else: s.add(ball(k * .30, k * .36, .055, 10, 6), 'plastic', DARK, M @ T(x, y, .045), split=0)
    # sinews: up every corner, over the ceiling to a hanging node, and round the foot of the walls
    top = np.array((0, H - .16, ZC))
    for i, p in enumerate(hexp):
        inw = np.array((0 - p[0], ZC - p[1])); inw /= np.linalg.norm(inw); sd = np.array((-inw[1], inw[0])); g = 0.05 if i < 4 else .03
        for m in range(4):
            ph = m * TAU / 4; Y_ = np.linspace(0, 1, 26); pts = []
            for u in Y_:
                if u < .62: y = u / .62 * (H - .28); d = g + .05 * cos(ph + u * 9) + .16 * (1 - u / .62) ** 4; sdv = .07 * sin(ph + u * 9) * (1 + 1.4 * (1 - u / .62) ** 3); pts.append((p[0] + inw[0] * d + sd[0] * sdv, y, p[1] + inw[1] * d + sd[1] * sdv))
                else: v = (u - .62) / .38; d = g + (RR - .1) * v; sdv = .07 * sin(ph + u * 9) * (1 - v); pts.append((p[0] + inw[0] * d + sd[0] * sdv, H - .28 + .14 * math.sqrt(min(1, v * 3)) - .10 * v ** 3, p[1] + inw[1] * d + sd[1] * sdv))
            w_ = np.array([(.055 + .06 * (1 - u) ** 6) * (1 + .12 * sin(u * 40 + ph)) * (1 - .45 * max(0, u - .62) / .38) for u in Y_]); s.add(vtube(pts, w_, 7), 'canvas', RESIN if m % 2 else RIB, split=0)
    s.add(lathe([(0, -.42), (.05, -.41), (.10, -.36), (.135, -.27), (.13, -.18), (.10, -.10), (.17, -.04), (.30, .03), (.42, .12)], 28, 'y'), 'canvas', RESIN, T(*top), angle=70, split=0)
    for i in range(6): Q = T(*top) @ R('y', i * 60 + 30); s.add(ball(.035, .075, .035, 12, 8), 'raw:glow_a', M=Q @ T(.115, -.27, 0), split=0)
    s.lamp(0, [top + (cos(t) * .2, -.30, sin(t) * .2) for t in np.arange(6) * TAU / 6], 3.4, .05)
    for i, j in ((0, 1), (2, 3), (3, 4), (5, 0)):
        A, B = hexp[i], hexp[j]
        for m in range(2):
            u = np.linspace(.06, .94, 22); n = np.array((0, ZC)) - (A + B) / 2; n /= np.linalg.norm(n); pts = [(*(A + (B - A) * v + n * (.09 + .05 * m + .035 * sin(v * 17 + m * 2 + i))),) for v in u]; s.add(vtube([(x, .05 + .04 * sin(v * 13 + m * 3), z) for (x, z), v in zip(pts, u)], .05 + .015 * np.sin(u * 30), 8), 'canvas', RIB, split=0)
        for c in range(3):   # clusters of lit buds at the foot
            v = (c + .5) / 3; o = A + (B - A) * v + n * .17
            for m in range(5): x, z = o + r.uniform(-.10, .10, 2); h = r.uniform(.05, .17); s.add(vtube([(x, 0, z), (x + r.uniform(-.02, .02), h * .6, z), (x + n[0] * .03, h, z + n[1] * .03)], (.010, .007, .006), 5), 'canvas', RESIN, split=0); s.add(ball(.016, .024, .016, 7, 5), 'raw:glow_c', M=T(x + n[0] * .03, h + .012, z + n[1] * .03), split=0)
    # crystals: clusters in four corners and three hanging off the ceiling
    def crystal(M, h, w, cls):
        n = 6; k = r.uniform(.80, 1.15, n); rows = [np.stack([np.cos(np.arange(n) * TAU / n) * w * f * k, np.full(n, y), np.sin(np.arange(n) * TAU / n) * w * f * k], -1) for f, y in ((.72, 0), (1, h * .15), (.93, h * r.uniform(.62, .78)))]; tip = np.tile((r.uniform(-.3, .3) * w, h, r.uniform(-.3, .3) * w), (n, 1)); P = np.array(rows + [tip]); P = np.concatenate([P, P[:, :1]], 1); V, F = grid(P); t = V[F]; F = F[np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1) > 1e-8]
        c = V[F].mean(1); nn = np.cross(V[F][:, 1] - V[F][:, 0], V[F][:, 2] - V[F][:, 0]); bad = (nn * (c * (1, 0, 1))).sum(1) < 0; F[bad] = F[bad][:, ::-1]; s.add((V, F), cls, M=M, angle=8, split=0)
    def cluster(x, z, y, up, cls, core, scale=1.0):
        inw = np.array((0 - x, ZC - z)); inw /= np.linalg.norm(inw) + 1e-6
        s.add(ball(.30 * scale, .12, .30 * scale, 20, 8), 'canvas', RIB, T(x, y, z), split=0)
        for m in range(12):
            big = m < 5; h = (r.uniform(.6, 1.35) if big else r.uniform(.16, .42)) * scale * (1 if up else .62); w = (r.uniform(.055, .115) if big else r.uniform(.022, .05)) * scale; q = r.uniform(0, TAU); d = r.uniform(.02, .20) * scale; tl = r.uniform(4, 30) + (12 if not big else 0)
            crystal(T(x + cos(q) * d, y + (.03 if up else -.03), z + sin(q) * d) @ R('y', -math.degrees(q)) @ R('z', -tl if up else 180 + tl) @ R('y', r.uniform(0, 60)), h, w, cls)
        s.lamp(1 if cls.endswith('_a') else 0, [(x + inw[0] * .1, y + (.45 if up else -.35) * scale, z + inw[1] * .1)], .55 * scale, .25)
    for i, j in ((0, 1), (2, 3), (3, 4), (5, 0)): b = hexp[j]; inw = np.array((-b[0], ZC - b[1])); inw /= np.linalg.norm(inw); cluster(b[0] + inw[0] * .45, b[1] + inw[1] * .45, 0, True, 'raw:crystal_a' if (j - 1) % 2 else 'raw:crystal_b', 1)
    for x, z, k in ((-1.35, 1.75, .8), (1.25, 3.55, .95), (1.0, 1.2, .6)): cluster(x, z, H - .08, False, 'raw:crystal_a', 1, k)
    # the alcove: arched ribs, five energy tubes and the well under the tech
    zb = 2 * ZC; aw, ad, ah = .8, .9, 2.5
    for a_, b_ in (((-aw, zb), (-aw, zb + ad)), ((aw, zb), (aw, zb + ad)), ((-aw, zb + ad), (aw, zb + ad))): wallskin2(s, np.array(a_), np.array(b_), 0, ah, WALL, (0, 1.2, zb))
    s.flat([(-aw, zb), (aw, zb), (aw, zb + ad), (-aw, zb + ad)], 0.0, 'floor', (.34, .29, .36), True, .16); s.flat([(-aw, zb), (aw, zb), (aw, zb + ad), (-aw, zb + ad)], ah, 'wall', DARK, False, .2)
    for q in (-1, 1): wallskin2(s, np.array((q * aw, zb)), np.array((q * RR / 2, zb)), 0, H, WALL, (0, 1.2, 0))
    wallskin2(s, np.array((-aw, zb)), np.array((aw, zb)), ah, H, WALL, (0, 1.2, 0))
    for m, zz in enumerate((-.05, .30, .62)):
        pts = spline([(-aw + .02, 0, zb + zz), (-aw + .03, .9, zb + zz), (-aw + .06, 1.8, zb + zz), (-aw * .55, ah - .10, zb + zz), (0, ah - .02, zb + zz), (aw * .55, ah - .10, zb + zz), (aw - .06, 1.8, zb + zz), (aw - .03, .9, zb + zz), (aw - .02, 0, zb + zz)], 40); u = np.linspace(-1, 1, 40); s.add(vtube(pts, (.085 if m == 0 else .055) * (1 + .15 * np.cos(u * 40)) * (1 + .5 * u ** 6), 10), 'canvas', RESIN if m == 0 else RIB, split=0)
    for k in range(5):
        x = -aw + .18 + k * (aw * 2 - .36) / 4; z = zb + ad - .18 - .12 * abs(k - 2); M = T(x, 0, z); s.add(tube([(x, .16, z), (x, ah - .18, z)], .026, 12), 'raw:glow_b', split=0); s.add(lathe([(.058, .15), (.058, ah - .16)], 20, 'y'), 'raw:glass', M=M, split=0)
        for y, q in ((0, 1), (ah, -1)): s.add(lathe([(.0, .0), (.125, .0), (.12, .05), (.085, .09), (.09, .12), (.075, .16), (.062, .17), (.0, .17)], 24, 'y'), 'steel', DARK, M @ T(0, y, 0) @ S(1, q, 1), split=0)
        for y in np.arange(.34, ah - .3, .30): s.add(ring(.064, .008, 16, 5), 'steel', RIB, M @ T(0, y, 0), split=0)
        s.lamp(1, [(x, y, z) for y in np.linspace(.35, ah - .35, 5)], 1.35, .04)
    M = T(0, 0, zb + ad * .45); s.add(lathe([(0, 0), (.56, 0), (.54, .03), (.46, .055), (.42, .05), (.40, .03), (0, .03)], 6, 'y'), 'steel', DARK, M, angle=20, split=.2); s.add(lathe([(.395, .034), (0, .040)], 6, 'y'), 'raw:glow_b', M=M, split=0); s.lamp(1, [(M @ (cos(t) * .2, .10, sin(t) * .2, 1))[:3] for t in np.arange(4) * TAU / 4], .7, .05, (0, 1, 0))
    s.write(.12)
def wallskin2(s, a, b, y0, y1, col, c):
    L = np.linalg.norm(b - a); u = np.linspace(0, L, max(3, int(L / .14))); y = np.linspace(y0, y1, max(3, int((y1 - y0) / .14))); U, Y_ = np.meshgrid(u, y); q = a + U[..., None] * (b - a) / L; s.skin(np.stack([q[..., 0], Y_, q[..., 1]], -1), np.stack([U + a[0] + a[1], -Y_], -1), 'wall', col, c)

if __name__ == '__main__':
    import chamber_rooms   # the other two
    for sp in (sys.argv[1:] or ['grey', 'insectoid', 'reptilian', 'nordic']): (globals().get(sp) or getattr(chamber_rooms, sp))()
