"""Turns the browser game's plain structures (tools/world_src/world_<map>.glb, written by bake_world.mjs) into the detailed
ones the Godot build shows (models/world_<map>.glb): recognises each building, fence, vehicle and prop by its size and
colour, and models it again in place with tools/meshkit.py. Footprints and heights stay as they were, so the colliders in
data/world_<map>.json still fit. The result is cut into CELL-metre blocks, one mesh each, so far blocks are culled and
thinned (LODs) on their own; the windmill and turbine rotors stay separate nodes.
  python3 godot/tools/detail_world.py [map ...]   (then godot --headless --path godot --import)"""
import json, math, os, struct, sys, re
import numpy as np
from meshkit import *
import build_vehicles as bv
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, '..'); CELL = 48.0
N, NV = 512, 513
GALV = (0.55, 0.56, 0.56); TIMBER = (0.42, 0.35, 0.27); RUST = (0.36, 0.22, 0.14); BLACK = (0.10, 0.10, 0.105); IRON = (0.24, 0.24, 0.245); GLASS = (0.10, 0.125, 0.14); WHITE = (0.80, 0.80, 0.77)

# ------------------------------------------------------------------ the source model
class Item:
    """One mesh of the source: V in its own frame, M its frame in the world, group the frame of the group it hangs in, size and centre of its box."""
    def __init__(s, V, F, UV, M, mat, mi, path, P): s.V, s.F, s.UV, s.M, s.mat, s.mi, s.path, s.group = V, F, UV, M, mat, mi, path, P; s.lo, s.hi = V.min(0), V.max(0); s.size = s.hi - s.lo; s.c = (M @ np.append((s.lo + s.hi) / 2, 1))[:3]; s.used = False
    @property
    def tris(s): return len(s.F)
    @property
    def box(s): return s.tris == 588   # three.js RoundedBoxGeometry
    @property
    def frame(s): return s.M @ T(*((s.lo + s.hi) / 2))
    def world(s): return s.V @ s.M[:3, :3].T + s.M[:3, 3]
    def is_(s, *d, tol=0.02): return all(abs(a - b) <= tol for a, b in zip(s.size, d))

def load(path):
    d = open(path, 'rb').read(); n = struct.unpack('<I', d[12:16])[0]; j = json.loads(d[20:20 + n]); B = d[28 + n:]; items = []; A = j['accessors']; bv_ = j['bufferViews']; cache = {}
    def acc(i):
        if i in cache: return cache[i]
        a = A[i]; v = bv_[a['bufferView']]; ty = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]; dt = np.dtype({5126: '<f4', 5125: '<u4', 5123: '<u2', 5121: 'u1'}[a['componentType']])
        o = v.get('byteOffset', 0) + a.get('byteOffset', 0); st = v.get('byteStride', dt.itemsize * ty)
        r = np.lib.stride_tricks.as_strided(np.frombuffer(B, 'u1', offset=o, count=st * (a['count'] - 1) + dt.itemsize * ty), (a['count'], dt.itemsize * ty), (st, 1)).copy().view(dt).reshape(a['count'], ty); cache[i] = r; return r
    def mat(x):
        if 'matrix' in x: return np.array(x['matrix'], float).reshape(4, 4).T
        a, b, c, w = x.get('rotation', (0, 0, 0, 1)); M = np.eye(4)
        M[:3, :3] = np.array([[1 - 2 * (b * b + c * c), 2 * (a * b - c * w), 2 * (a * c + b * w)], [2 * (a * b + c * w), 1 - 2 * (a * a + c * c), 2 * (b * c - a * w)], [2 * (a * c - b * w), 2 * (b * c + a * w), 1 - 2 * (a * a + b * b)]]) * np.array(x.get('scale', (1, 1, 1))); M[:3, 3] = x.get('translation', (0, 0, 0)); return M
    pivots = {}
    def go(i, P, path):
        x = j['nodes'][i]; M = P @ mat(x); path = path + (i,)
        if x.get('name'): pivots[i] = (x['name'], M)
        if 'mesh' in x:
            for p in j['meshes'][x['mesh']]['primitives']:
                at = p['attributes']; V = acc(at['POSITION']).astype(float); F = acc(p['indices']).reshape(-1, 3).astype(int) if 'indices' in p else np.arange(len(V)).reshape(-1, 3)
                if np.linalg.det(M[:3, :3]) < 0: F = F[:, ::-1]
                items.append(Item(V, F, acc(at['TEXCOORD_0']).astype(float) if 'TEXCOORD_0' in at else None, M, j['materials'][p['material']], p['material'], path, P))
        for c in x.get('children', []): go(c, M, path)
    for r in j['scenes'][0]['nodes']: go(r, np.eye(4), ())
    return j, B, items, pivots

class Ground:
    def __init__(s, m):
        w = json.load(open(f'{ROOT}/data/world_{m}.json')); src = open(f'{ROOT}/scripts/core.gd').read(); k = float(re.search(r'const MAP_K\s*:?=\s*([\d.]+)', src).group(1))
        s.cell = 8.0 * k; s.half = N * s.cell / 2; s.H = np.frombuffer(open(f'{ROOT}/data/{m}.hgt', 'rb').read(), '<f4', NV * NV).reshape(NV, NV).astype(float)
    def __call__(s, x, z):
        fx = np.clip((np.asarray(x, float) + s.half) / s.cell, 0, N - 1e-6); fz = np.clip((np.asarray(z, float) + s.half) / s.cell, 0, N - 1e-6); i, j = fx.astype(int), fz.astype(int); u, v = fx - i, fz - j
        return (s.H[j, i] * (1 - u) + s.H[j, i + 1] * u) * (1 - v) + (s.H[j + 1, i] * (1 - u) + s.H[j + 1, i + 1] * u) * v
    def patch(s, x0, x1, z0, z1):
        a = [int((q + s.half) / s.cell) for q in (x0, x1, z0, z1)]; I, J = np.meshgrid(np.arange(a[0] - 1, a[1] + 3), np.arange(a[2] - 1, a[3] + 3)); V = np.stack([I * s.cell - s.half, s.H[np.clip(J, 0, N), np.clip(I, 0, N)], J * s.cell - s.half], -1); return loft(V)

# ------------------------------------------------------------------ the detailed parts
class World:
    def __init__(s, m): s.m = m; s.g = Ground(m); s.k = Kit(); s.images = {}; s.mats = {}
    def cell(s, p):
        i, j = math.floor(p[0] / CELL), math.floor(p[2] / CELL); n = 'cell_%d_%d' % (i, j); s.k.node(n, ((i + 0.5) * CELL, 0, (j + 0.5) * CELL)); return n
    def add(s, sh, cls, col, M=np.eye(4), node=None, **kw):
        """Add a part given in frame M (world), into the block M stands in (or a named node)."""
        kw['split'] = kw.get('split', 0.5) * 1.7   # occlusion samples: coarser than on the vehicles, these are big
        n = node or s.cell(M[:3, 3]); o = s.k.nodes[n]['o']; s.k.add(sh, cls, col, T(*-o) @ M, n, **kw)

    def corrugated(s, M, w, d, col, cls='paint', pitch=0.26, amp=0.024, thick=0.02, **kw):
        """Corrugated sheet w (x) by d (z), waves across x, lying at y = 0 in M. Ends get a dark lap line."""
        n = max(4, int(round(w / pitch))) * 4; xs = np.linspace(-w / 2, w / 2, n + 1); ys = amp * np.sin(np.arange(n + 1) * math.pi / 2); zs = np.linspace(-d / 2, d / 2, max(2, int(round(d / 1.6)) + 1))
        s.add(loft([[(x, y, z) for x, y in zip(xs, ys)] for z in zs]), cls, col, M, split=0, angle=70, **kw)
        nx, nz = max(2, int(round(w / 1.6)) + 1), len(zs); s.add(loft([[(x, -amp, z) for x in np.linspace(w / 2, -w / 2, nx)] for z in zs]), cls, np.array(col) * 0.8, M, split=0, **kw)   # flat underside
        for z in (-d / 2, d / 2): s.add(rbox((w, thick, 0.03), 0), 'steel', IRON, M @ T(0, -0.02, z), split=1.2)
    def boards(s, M, w, h, col, step=0.19, t=0.03, vertical=False, gap=0.006, seed=0, cls='wood'):
        """Plank wall in the x/y plane of M (its foot at y = 0), face towards +z. Lapped clapboards, or upright boards."""
        r = np.random.default_rng(seed + int(abs(w * 100))); L = w if vertical else h; n = max(1, int(round(L / step))); st = L / n
        for i in range(n):
            c = np.array(col) * (0.86 + 0.28 * r.random()); u = (i + 0.5) * st
            if vertical: s.add(rbox((st - gap, h + r.uniform(-0.03, 0.02), t), 0), cls, c, M @ T(-w / 2 + u, h / 2, t / 2 + r.uniform(0, 0.008)), split=1.6)
            else: s.add(rbox((w, st + 0.02, t), 0), cls, c, M @ T(r.uniform(-0.01, 0.01), u, t / 2 + 0.004) @ R('x', 5), split=1.6)
    def window(s, M, w, h, frame, lit=False, bars=(1, 1), cls='wood', broken=False):
        """Framed window on a wall face (z = 0 of M), centred: casing, sill, sash bars, dark pane set back in the casing."""
        t = 0.075
        for sx in (-1, 1): s.add(rbox((t, h + t, 0.09), 0.008), cls, frame, M @ T(sx * (w / 2 + t / 2 - 0.01), 0, 0.035), split=0)
        s.add(rbox((w + 2 * t, t, 0.09), 0.008), cls, frame, M @ T(0, h / 2 + t / 2 - 0.01, 0.035), split=0); s.add(rbox((w + 2 * t + 0.1, 0.05, 0.15), 0.01), cls, frame, M @ T(0, -h / 2 - 0.02, 0.06), split=0)
        s.add(rbox((w, h, 0.02), 0), 'raw:window_lit' if lit else 'glass', GLASS, M @ T(0, 0, 0.012), split=0, dirt=0)
        for i in range(bars[0]): s.add(rbox((0.03, h, 0.03), 0), cls, frame, M @ T(-w / 2 + (i + 1) * w / (bars[0] + 1), 0, 0.032), split=0)
        for i in range(bars[1]): s.add(rbox((w, 0.03, 0.03), 0), cls, frame, M @ T(0, -h / 2 + (i + 1) * h / (bars[1] + 1), 0.032), split=0)
    def door(s, M, w, h, col, frame, cls='wood', glass=False):
        """Door leaf in its frame, foot at y = 0 of M: rails and panels (or a light), hinges, handle and plate, step."""
        for sx in (-1, 1): s.add(rbox((0.09, h + 0.08, 0.12), 0.008), cls, frame, M @ T(sx * (w / 2 + 0.035), h / 2 + 0.03, 0.035), split=0)
        s.add(rbox((w + 0.2, 0.09, 0.12), 0.008), cls, frame, M @ T(0, h + 0.05, 0.035), split=0); s.add(rbox((w, h, 0.05), 0.004), cls, col, M @ T(0, h / 2, 0.02), split=0)
        for sx in (-1, 1):
            for y0, y1 in ((0.10, 0.42), (0.50, 0.93)):
                if glass and y0 > 0.4: continue
                s.add(rbox((w * 0.36, h * (y1 - y0), 0.02), 0.012), cls, np.array(col) * 0.9, M @ T(sx * w * 0.22, h * (y0 + y1) / 2, 0.048), split=0)
        if glass: s.add(rbox((w * 0.76, h * 0.42, 0.012), 0), 'glass', GLASS, M @ T(0, h * 0.7, 0.048), split=0, dirt=0)
        s.add(rbox((0.045, 0.17, 0.012), 0.004), 'steel', IRON, M @ T(w * 0.42, h * 0.47, 0.052), split=0); s.add(cyl(0.024, 0.05, 10, 'z', 0.008), 'steel', (0.5, 0.42, 0.25), M @ T(w * 0.42, h * 0.49, 0.075), split=0)
        for y in (0.15, 0.5, 0.85): s.add(rbox((0.03, 0.10, 0.03), 0), 'steel', IRON, M @ T(-w * 0.5, h * y, 0.055), split=0)
    def gutter(s, M, w, h, col=GALV):
        s.add(tube([(-w / 2, 0, 0), (w / 2, 0, 0)], 0.05, 7), 'steel', col, M, split=1.5); s.add(tube(bend([(w / 2 - 0.1, -0.02, 0), (w / 2 - 0.1, -0.15, 0), (w / 2 - 0.1, -0.32, -0.16), (w / 2 - 0.1, -h + 0.15, -0.16), (w / 2 - 0.1, -h + 0.05, 0.05)], 0.08), 0.035, 7), 'steel', col, M, split=1.5)
    def siding(s, M, w, h, kind, col, seed=0):
        """One wall face w x h, foot centre at M's origin, outside towards +z."""
        if kind == 'wood': s.boards(M, w, h, col, 0.2, seed=seed)
        elif kind == 'tin':   # ribbed sheet, upright waves
            n = max(3, int(round(w / 0.24))); prof = []
            for i in range(n): x = -w / 2 + i * w / n; q = w / n; prof += [(x, 0.004), (x + q * 0.52, 0.004), (x + q * 0.62, 0.032), (x + q * 0.90, 0.032)]
            prof.append((w / 2, 0.004)); s.add(loft([[(x, y, z) for x, z in prof] for y in np.linspace(h, 0, max(3, int(h / 0.9) + 1))]), 'paint', col, M, split=0, angle=25)
    def building(s, M, w, d, h, wall, wcol, roof, rcol, lit=False, door=0.0, wins=None, back=True, chimney=False, foot=0.3, trim=None, doors=(), seed=0):
        """The browser game's shed(): walls w x d x h standing on y = 0 of M, front towards +z."""
        core = {'wood': 'wood', 'tin': 'paint'}.get(wall, wall); trim = trim if trim is not None else np.array(wcol) * 0.62; tc = 'wood' if wall in ('wood', 'plaster') else 'paint'
        s.add(rbox((w, h, d), 0.02), core, np.array(wcol) * (0.55 if wall == 'wood' else 1.0), M @ T(0, h / 2, 0), split=0.8)
        sides = [(T(0, 0, d / 2), w), (T(0, 0, -d / 2) @ R('y', 180), w), (T(w / 2, 0, 0) @ R('y', 90), d), (T(-w / 2, 0, 0) @ R('y', -90), d)]
        for i, (F, L) in enumerate(sides): s.siding(M @ F, L, h, wall, wcol, seed + i)
        if wall != 'plaster':
            for sx in (-1, 1):
                for sz in (-1, 1): s.add(rbox((0.13, h, 0.13), 0.012), tc, trim, M @ T(sx * (w / 2 + 0.005), h / 2, sz * (d / 2 + 0.005)), split=0.8)
        s.add(rbox((w + 0.16, foot + 0.12, d + 0.16), 0.03), 'concrete', (0.50, 0.48, 0.44), M @ T(0, (foot + 0.12) / 2 - 0.02, 0), split=0.8)
        # openings as the browser game placed them: a window every 3 m, skipping the door
        nw = max(1, int(w // 3)); wy = h * 0.6
        for i in range(nw):
            x = (i - (nw - 1) / 2) * 3
            for F, on in ((sides[0][0], door is None or abs(x - door) >= 1.3), (sides[1][0], back)):
                if on and not any(abs(x - q) < 1.0 for q in doors if F is sides[0][0]): s.window(M @ F @ T(x if F is sides[0][0] else -x, wy, 0.04 if wall != 'plaster' else 0.0), 1.1, 0.9, trim, lit, cls=tc)
        if door is not None:
            s.door(M @ T(door, foot - 0.02 if foot < 0.35 else 0.1, d / 2 + 0.03), 1.0, 2.06, np.array(trim) * 0.8, trim, tc); s.add(rbox((1.35, foot * 0.55, 0.55), 0.02), 'concrete', (0.50, 0.48, 0.44), M @ T(door, foot * 0.55 / 2 + 0.05, d / 2 + 0.38))
            s.add(cyl(0.10, 0.10, 12, r2=0.05), 'steel', IRON, M @ T(door, 2.62, d / 2 + 0.16), split=0); s.add(tube([(door, 2.66, d / 2 + 0.02), (door, 2.7, d / 2 + 0.16)], 0.012, 6), 'steel', IRON, M, split=0)
        # roof
        if roof == 'gable':
            o = 0.38; rise = h * 0.42; run = d / 2 + o; pitch = math.degrees(math.atan2(rise, d / 2)); L = math.hypot(run, run * rise / (d / 2))
            for sx in (-1, 1): s.add(plate([(-d / 2, 0), (d / 2, 0), (0, rise)], sx * w / 2 - 0.03, sx * w / 2 + 0.03, 0.004), core, np.array(wcol) * 0.8, M @ T(0, h, 0), split=0.8)
            for sx in (-1, 1): s.window(M @ T(sx * (w / 2 + 0.03), h + rise * 0.36, 0) @ R('y', sx * 90), 0.5, 0.4, trim, False, (0, 3), tc)
            for sz in (-1, 1):
                Q = M @ T(0, h + rise, 0) @ R('y', 0 if sz > 0 else 180) @ R('x', pitch) @ T(0, 0.06, L / 2)
                if s.m == 'desert' or seed % 2: s.corrugated(Q, w + 2 * o, L, np.array(rcol), 'paint')
                else: s.boards(Q @ R('x', -90) @ T(0, -L / 2, 0), w + 2 * o, L, rcol, 0.24, 0.028, seed=seed + 9)
                for x in np.arange(-w / 2 + 0.2, w / 2, 0.62): s.add(rbox((0.05, 0.10, 0.5), 0), 'wood', trim, Q @ T(x, -0.08, L / 2 - 0.22), split=0)
                s.add(rbox((w + 2 * o, 0.16, 0.03), 0.006), 'wood', trim, Q @ T(0, -0.05, L / 2 + 0.01), split=1.2)
                for sx in (-1, 1): s.add(rbox((0.03, 0.17, L), 0.006), 'wood', trim, Q @ T(sx * (w / 2 + o), -0.05, 0), split=1.2)
            s.add(rbox((w + 2 * o, 0.05, 0.26), 0.015), 'steel', IRON, M @ T(0, h + rise + 0.095, 0), split=1.2)
        else:
            s.add(rbox((w + 0.36, 0.12, d + 0.36), 0.02), 'paint' if wall != 'plaster' else 'plaster', np.array(rcol) * 0.8, M @ T(0, h + 0.04, 0), split=0.8); s.corrugated(M @ T(0, h + 0.13, 0) @ R('x', 1.2), w + 0.42, d + 0.44, rcol)
            for sz in (-1, 1): s.add(rbox((w + 0.44, 0.17, 0.035), 0.006), 'paint', np.array(rcol) * 0.85, M @ T(0, h + 0.07, sz * (d / 2 + 0.21)), split=1.2)
            for sx in (-1, 1): s.add(rbox((0.035, 0.17, d + 0.44), 0.006), 'paint', np.array(rcol) * 0.85, M @ T(sx * (w / 2 + 0.21), h + 0.07, 0), split=1.2)
            if w > 3.5: s.gutter(M @ T(0, h - 0.02, d / 2 + 0.27), w + 0.3, h)
            s.add(cyl(0.09, 0.4, 10), 'steel', GALV, M @ T(w * 0.28, h + 0.3, -d * 0.15), split=0); s.add(cyl(0.15, 0.08, 12, r2=0.05), 'steel', GALV, M @ T(w * 0.28, h + 0.54, -d * 0.15), split=0)
        if chimney:
            s.add(cyl(0.13, 1.5, 12), 'steel', RUST, M @ T(-w / 3, h + 0.95, 0), split=0.5); s.add(cyl(0.21, 0.13, 12, r2=0.04), 'steel', RUST, M @ T(-w / 3, h + 1.78, 0), split=0)
            for a in (0, 120, 240): s.add(rbox((0.01, 0.12, 0.02), 0), 'steel', IRON, M @ T(-w / 3, h + 1.7, 0) @ R('y', a) @ T(0.12, 0, 0), split=0)
    def label(s, it):
        """Sign board: the painted face as it was (readable from both sides), on a framed backing."""
        M = it.frame; w, h = it.size[0], it.size[1]; s.keep(it, 'sign', two=True)
        for sy in (-1, 1): s.add(rbox((w + 0.12, 0.07, 0.10), 0.01), 'steel', IRON, M @ T(0, sy * (h / 2 + 0.02), 0), split=1.2)
        for sx in (-1, 1): s.add(rbox((0.07, h + 0.1, 0.10), 0.01), 'steel', IRON, M @ T(sx * (w / 2 + 0.02), 0, 0), split=1.2)
        s.add(rbox((w, h, 0.03), 0), 'paint', BLACK, M, split=1.2)
        for sx in (-1, 0, 1):   # gooseneck lamps over it
            x = sx * w * 0.32; s.add(tube(bend([(x, h / 2 + 0.03, 0), (x, h / 2 + 0.26, 0.05), (x, h / 2 + 0.24, 0.34)], 0.12), 0.012, 6), 'steel', IRON, M, split=0); s.add(cyl(0.11, 0.09, 12, r2=0.04), 'steel', IRON, M @ T(x, h / 2 + 0.20, 0.35), split=0)
    def keep(s, it, kind, two=False):
        """Carry a part over with its own picture (signs, maps, screens, tent cloth)."""
        t = it.mat.get('pbrMetallicRoughness', {}).get('baseColorTexture') or it.mat.get('emissiveTexture'); uv = it.UV.copy() if it.UV is not None else np.zeros((len(it.V), 2))
        if t:
            e = t.get('extensions', {}).get('KHR_texture_transform', {}); uv = uv * np.array(e.get('scale', (1, 1))) + np.array(e.get('offset', (0, 0)))
        cls = 'tex:%s_%d' % (kind, it.mi); V = it.world(); F = it.F; n = s.cell(it.c); o = s.k.nodes[n]['o']; s.mats[cls] = {k: v for k, v in it.mat.items() if k not in ('name',)}
        if t: s.images[cls] = s.src_image(t['index']); m = json.loads(json.dumps(s.mats[cls])); m['pbrMetallicRoughness'].pop('baseColorTexture', None); s.mats[cls] = m
        if two:
            s.mats[cls]['doubleSided'] = False; c = (s.world_n(V, F) * 0.022); s.k.add((V + c - o, F), cls, (1, 1, 1), None, n, uv=uv); u2 = uv.copy(); u2[:, 0] = uv[:, 0].max() + uv[:, 0].min() - uv[:, 0]; s.k.add((V - c - o, F[:, ::-1]), cls, (1, 1, 1), None, n, uv=u2)
        else: s.k.add((V - o, F), cls, (1, 1, 1), None, n, uv=uv, angle=60)
    @staticmethod
    def world_n(V, F): t = V[F[0]]; n = np.cross(t[1] - t[0], t[2] - t[0]); return n / np.linalg.norm(n)
    def src_image(s, i):
        im = s.j['images'][s.j['textures'][i]['source']]; v = s.j['bufferViews'][im['bufferView']]; p = '/tmp/dw_%s_%d.png' % (s.m, i); open(p, 'wb').write(s.B[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]); return p

# ------------------------------------------------------------------ recognising the source
def colour(it): return srgb(np.array(it.mat.get('pbrMetallicRoughness', {}).get('baseColorFactor', (1, 1, 1, 1))[:3]))
def near(a, b, t=0.03): return np.abs(np.array(a) - np.array(b)).max() < t
def hexc(h): return np.array([(h >> 16) & 255, (h >> 8) & 255, h & 255]) / 255

def generic(w, it, node=None, base=None):
    """No special model: the same shape, chamfered instead of over-rounded, with the surface its colour and shine suggest."""
    pb = it.mat.get('pbrMetallicRoughness', {}); c = colour(it); rough, metal = pb.get('roughnessFactor', 1), pb.get('metallicFactor', 1); tex = pb.get('baseColorTexture', {}).get('index'); em = it.mat.get('emissiveFactor')
    if it.mat.get('alphaMode') == 'BLEND': cls = 'ice' if c[2] > c[0] + 0.05 else 'chain'
    elif em and max(em) > 0: cls = 'raw:glow_%d' % it.mi; w.mats[cls] = {k: v for k, v in it.mat.items() if k != 'name'}
    elif rough < 0.25: cls = 'glass'; c = GLASS
    elif metal >= 0.5: cls = 'steel'
    elif metal > 0.1: cls = 'paint'
    elif tex == 8: cls = 'wood'
    elif tex == 11: cls = 'wood' if c[0] < 0.46 and c[0] > c[2] * 1.2 else 'concrete'
    elif max(c) < 0.16: cls = 'plastic'
    elif c[0] > c[2] * 1.3 and max(c) < 0.62: cls = 'wood'
    else: cls = 'paint'
    if cls == 'ice': cls = 'raw:ice'; w.mats[cls] = {k: v for k, v in it.mat.items() if k != 'name'}
    M = it.frame if it.box else np.eye(4)
    if base is not None: M = base @ M
    F = np.concatenate([it.F, it.F[:, ::-1]]) if it.mat.get('doubleSided') else it.F; sh = rbox(it.size, min(0.03, it.size.min() * 0.3)) if it.box else (it.world(), F); n = node
    if n is None:
        n = w.cell(it.c)
    if it.box: w.add(sh, cls, c, M, n, split=1.0)
    else: w.k.add((sh[0] - w.k.nodes[n]['o'], sh[1]), cls, c, None if base is None else base, n, angle=40, split=1.0)

def run(m):
    w = World(m); w.j, w.B, items, pivots = load(f'{HERE}/world_src/world_{m}.glb'); g = w.g; rng = np.random.default_rng(47)
    W = json.load(open(f'{ROOT}/data/world_{m}.json')); left = lambda: [i for i in items if not i.used]
    def take(f, first=False):
        r = [i for i in items if not i.used and f(i)]
        if first: r = r[:1]
        for i in r: i.used = True
        return r
    kids = {}
    for i in items: kids.setdefault(i.path[-2] if len(i.path) > 1 else None, []).append(i)
    # rotors keep their own turning nodes
    for pi, (name, M) in pivots.items():
        o = M[:3, 3]; w.k.node(name, o)
        for it in items:
            if pi in it.path[:-1]:
                it.used = True
                if name == 'windmill':   # a curved, twisted vane instead of a flat slat, on two hoops
                    L = np.linalg.inv(M) @ it.frame; a = math.degrees(math.atan2(L[1, 3], L[0, 3])); rows = [[(r, 0.02 + 0.02 * math.sin(math.pi * q), (q - 0.5) * (0.16 + 0.17 * (r - 0.35))) for q in np.linspace(0, 1, 5)] for r in (0.35, 0.8, 1.45)]
                    w.k.add(loft(rows, two_sided=True), 'steel', GALV, R('z', a) @ R('x', 32), name, split=0, dirt=0)
                else: rows = None; q = np.linalg.inv(M) @ it.frame; blade(w, q, it.size, name)
        if name == 'windmill':
            for r in (0.62, 1.22): w.k.add(ring(r, 0.012, 32, 5, 'z'), 'steel', IRON, None, name, split=0, dirt=0)
            w.k.add(cyl(0.13, 0.3, 14, 'z'), 'steel', IRON, None, name, split=0, dirt=0)
        else: w.k.add(lathe([(0, -0.45), (0.28, -0.4), (0.33, 0.1), (0.2, 0.42), (0, 0.55)], 20, 'z'), 'paint', WHITE, None, name, split=0, dirt=0)
    # ---- fences: posts, rails and mesh (or timber posts with wire)
    for p in take(lambda i: i.box and i.mat.get('alphaMode') == 'BLEND' and i.size[2] < 0.03 and i.size[0] > 1.5):
        M = p.frame; L, H = p.size[0], p.size[1] / 0.9; y0 = -H / 2
        if H > 1.5:
            n = w.cell(p.c); q = p.size[1] / 0.256; e = L / 0.256; V, F = quad((-L / 2, -p.size[1] / 2, 0), (L / 2, -p.size[1] / 2, 0), (L / 2, p.size[1] / 2, 0), (-L / 2, p.size[1] / 2, 0)); V = xf((V, F), T(*-w.k.nodes[n]['o']) @ M)[0]; w.k.add((V, F), 'tex:chain', (1, 1, 1), None, n, uv=[(0, q), (e, q), (e, 0), (0, 0)])
            for y, r in ((H / 2, 0.021), (-H / 2 + 0.08, 0.008)): w.add(tube([(-L / 2, y, 0), (L / 2, y, 0)], r, 6), 'steel', GALV, M, split=0)
            w.add(cyl(0.032, H + 0.25, 8), 'steel', GALV, M @ T(-L / 2, 0.0, 0), split=0); w.add(cyl(0.04, 0.04, 8, r2=0.02), 'steel', GALV, M @ T(-L / 2, H / 2 + 0.14, 0), split=0)
            w.add(rbox((0.03, 0.03, 0.42), 0), 'steel', GALV, M @ T(-L / 2, H / 2 + 0.22, 0.14) @ R('x', -45), split=0)
            for k in range(3): w.add(tube([(-L / 2, H / 2 + 0.14 + k * 0.11, 0.06 + k * 0.11), (0, H / 2 + 0.10 + k * 0.11, 0.06 + k * 0.11), (L / 2, H / 2 + 0.14 + k * 0.11, 0.06 + k * 0.11)], 0.005, 4), 'steel', RUST, M, split=0)
        else:
            c = np.array(TIMBER) * rng.uniform(0.85, 1.1); w.add(cyl(0.058, H + 0.35, 8, r2=0.05), 'wood', c, M @ T(-L / 2, 0.02, 0) @ R('z', rng.uniform(-3, 3)) @ R('x', rng.uniform(-3, 3)), split=0)
            for y in (0.0, 0.5): w.add(rbox((L + 0.1, 0.10, 0.035), 0.006), 'wood', c * rng.uniform(0.85, 1.1), M @ T(0, y0 + H * (y + 0.47), 0.05) @ R('z', rng.uniform(-0.6, 0.6)), split=0)
            for y in (0.22, 0.72): w.add(tube([(-L / 2, y0 + H * y, 0.05), (0, y0 + H * y - 0.03, 0.05), (L / 2, y0 + H * y, 0.05)], 0.004, 4), 'steel', RUST, M, split=0)
        for r in items:
            if not r.used and r.box and abs(r.c[1] - p.c[1]) < 1.3 and np.hypot(*(r.c - p.c)[[0, 2]]) < L / 2 + 0.1 and (max(r.size[1:]) < 0.065 or (r.size[0] < 0.09 and r.size[2] < 0.09)): r.used = True
    # ---- buildings made by shed(): a group whose first box stands on its floor
    for gid, ch in kids.items():
        if gid is None or not ch: continue
        a = ch[0]
        if a.used or not a.box or min(a.size) < 1.3 or a.size[1] > 3.6 or gid in pivots or len(ch) < 2: continue
        L0 = np.linalg.inv(a.group) @ a.frame
        if abs(L0[0, 3]) > 0.01 or abs(L0[1, 3] - a.size[1] / 2) > 0.02: continue
        M = a.group; W_, H, D = a.size; c = colour(a); tx = a.mat['pbrMetallicRoughness'].get('baseColorTexture', {}).get('index'); wall = 'plaster' if tx == 11 and c[0] > 0.6 else 'wood' if tx == 11 or c[0] > c[2] * 1.25 else 'tin'
        loc = [(q, np.linalg.inv(M) @ q.frame) for q in ch[1:]]; gable = any(q.tris == 12 for q, _ in loc); roofs = [q for q, l in loc if q.box and abs(q.size[1] - 0.16) < 0.02]; rc = colour(roofs[0]) if roofs else c
        lit = any(q.mat.get('emissiveFactor') and q.is_(1.1, 0.9, 0.04) for q, _ in loc); door = next((l[0, 3] for q, l in loc if q.is_(1.0, 2.1, 0.08)), None); back = any(q.is_(1.1, 0.9, 0.04) and l[2, 3] < 0 for q, l in loc)
        extra = [i for i in items if i.box and i.is_(0.95, 2.05, 0.08) and np.hypot(*(i.c - M[:3, 3])[[0, 2]]) < W_ / 2 + 1 and not i.used] if W_ > 20 else []
        ds = [(np.linalg.inv(M) @ q.frame)[0, 3] for q in extra]
        w.building(M, W_, D, H, wall, c if wall != 'wood' else c * max(1.0, 0.50 / c.max()), 'gable' if gable else 'flat', rc if not gable else (RUST if m == 'desert' else np.array(c) * 0.75), lit, door, back=back, chimney=any(q.tris in (32, 40) and q.size[1] > 1 for q, _ in loc), doors=ds, seed=len(w.k.order) + int(W_))
        for q, dx in zip(extra, ds):
            q.used = True; w.door(M @ T(dx, 0.28, D / 2 + 0.03), 0.95, 2.05, (0.30, 0.42, 0.42) if ds.index(dx) != 2 else RUST, np.array(c) * 0.55); w.add(rbox((1.3, 0.14, 0.5), 0.02), 'concrete', (0.5, 0.48, 0.44), M @ T(dx, 0.2, D / 2 + 0.35))
            w.window(M @ T(dx + 1.35, 1.75, D / 2), 1.0, 0.9, np.array(c) * 0.55); w.add(rbox((0.7, 0.42, 0.3), 0.02), 'steel', GALV, M @ T(dx + 1.35, 0.95, D / 2 + 0.12)); [w.add(rbox((0.66, 0.014, 0.02), 0), 'steel', IRON, M @ T(dx + 1.35, 0.8 + k * 0.06, D / 2 + 0.28), split=0) for k in range(6)]
        if ds:   # motel walk: a lean-to porch along the front
            w.corrugated(M @ T(0, H - 0.12, D / 2 + 1.0) @ R('x', 7), W_ + 0.4, 2.0, rc)
            for x in np.linspace(-W_ / 2 + 0.2, W_ / 2 - 0.2, 7): w.add(rbox((0.09, H - 0.15, 0.09), 0.01), 'wood', TIMBER, M @ T(x, (H - 0.25) / 2, D / 2 + 1.85), split=0.9)
            w.add(rbox((W_ + 0.2, 0.14, 0.08), 0.01), 'wood', TIMBER, M @ T(0, H - 0.32, D / 2 + 1.85), split=1.2); w.add(rbox((W_ + 0.3, 0.3, 2.1), 0.02), 'concrete', (0.52, 0.49, 0.45), M @ T(0, 0.17, D / 2 + 1.0), split=0.9)
        # porch of the farm house: deck boards, turned posts, rail, roof, bench
        porch = next((l for q, l in loc if q.box and q.is_(9.4, 0.12, 2.4)), None)
        if porch is not None:
            r = np.random.default_rng(5)
            for i in range(16): w.add(rbox((9.4 / 16 - 0.012, 0.04, 2.45), 0), 'wood', np.array(TIMBER) * r.uniform(0.8, 1.15), M @ T(-4.7 + (i + 0.5) * 9.4 / 16, 0.29, 3.9), split=1.2)
            w.add(rbox((9.4, 0.22, 0.05), 0.006), 'wood', TIMBER, M @ T(0, 0.16, 5.1), split=1.2); w.add(rbox((1.4, 0.14, 0.4), 0.01), 'wood', TIMBER, M @ T(0, 0.10, 5.35))
            for x in (-4.4, -1.5, 1.5, 4.4):
                w.add(rbox((0.12, 2.4, 0.12), 0.012), 'wood', np.array(TIMBER) * 0.9, M @ T(x, 1.5, 5.0), split=0.8); w.add(rbox((0.2, 0.08, 0.2), 0.01), 'wood', TIMBER, M @ T(x, 2.66, 5.0), split=0)
                for s_ in (-1, 1): w.add(rbox((0.06, 0.45, 0.06), 0), 'wood', TIMBER, M @ T(x + s_ * 0.17, 2.5, 5.0) @ R('z', -s_ * 45), split=0)
            for x0, x1 in ((-4.4, -1.5), (1.5, 4.4)):
                for y in (0.55, 1.05): w.add(rbox((x1 - x0, 0.07, 0.05), 0.006), 'wood', TIMBER, M @ T((x0 + x1) / 2, y, 5.0), split=1.0)
                for x in np.arange(x0 + 0.2, x1, 0.22): w.add(rbox((0.03, 0.46, 0.03), 0), 'wood', np.array(TIMBER) * r.uniform(0.8, 1.1), M @ T(x, 0.8, 5.0), split=0)
            w.corrugated(M @ T(0, 2.85, 4.05) @ R('x', 8), 9.8, 2.9, RUST if m == 'desert' else (0.34, 0.33, 0.31)); w.add(rbox((9.6, 0.13, 0.07), 0.008), 'wood', TIMBER, M @ T(0, 2.68, 5.0), split=1.2)
            for i in range(3): w.add(rbox((1.4, 0.035, 0.13), 0.006), 'wood', TIMBER, M @ T(3.0, 0.78, 3.42 + i * 0.15), split=0); w.add(rbox((1.4, 0.10, 0.03), 0.006), 'wood', TIMBER, M @ T(3.0, 0.98 + i * 0.14, 3.30), split=0)
            for x in (2.4, 3.6): w.add(rbox((0.06, 0.5, 0.45), 0.008), 'wood', TIMBER, M @ T(x, 0.54, 3.55), split=0)
        for q in ch:
            if q.mat.get('pbrMetallicRoughness', {}).get('baseColorTexture') and q.tris == 2: w.label(q)
            q.used = True
    gas(w, items, take, m); military(w, items, take, m, g); camp(w, items, take, m, g); remote(w, items, take, m, g)
    # ---- pictures and cloth carried over; everything else re-surfaced
    for it in left():
        t = it.mat.get('pbrMetallicRoughness', {}).get('baseColorTexture'); i = t['index'] if t else None; it.used = True
        if it.mat.get('emissiveTexture'): w.keep(it, 'screen')
        elif i in (0, 5, 6): w.keep(it, 'net' if i == 0 else 'cloth')
        elif i is not None and i not in (7, 8, 11): w.label(it) if it.tris == 2 and it.size[0] > 1.9 else w.keep(it, 'pic')
        else: generic(w, it)
    w.mats['raw:window_lit'] = {'pbrMetallicRoughness': {'baseColorFactor': [0.03, 0.03, 0.03, 1], 'metallicFactor': 0.2, 'roughnessFactor': 0.12}, 'emissiveFactor': [1.0, 0.63, 0.22], 'extensions': {'KHR_materials_emissive_strength': {'emissiveStrength': 0}}}
    dust, dk = {'desert': ((0.80, 0.66, 0.48), 0.5), 'antarctic': ((0.90, 0.93, 0.96), 0.55), 'jungle': ((0.20, 0.22, 0.12), 0.5), 'tundra': ((0.80, 0.83, 0.86), 0.4)}[m]
    boxes = [(np.min([p[0].min(0) for p in n['parts']], 0) + n['o'], np.max([p[0].max(0) for p in n['parts']], 0) + n['o']) for n in w.k.nodes.values() if n['parts']]
    occ = [trimesh.Trimesh(*g.patch(a[0] - 2, b[0] + 2, a[2] - 2, b[2] + 2), process=False) for a, b in boxes]
    w.k.write(f'{ROOT}/models/world_{m}.glb', ground=g, dust=dust, dust_k=dk, dust_h=0.7, ao_dist=0.9, ao_k=0.7, rays=32, thin=0.07, images=w.images, mats=w.mats, occluders=occ)

def blade(w, M, size, node):
    ax = np.argmax(size); rows = []
    for t in np.linspace(0, 1, 9):
        ch = 0.42 * (0.55 + 1.6 * t) if t < 0.22 else 0.40 * (1.05 - 0.75 * (t - 0.22) / 0.78); a = math.radians(24 * (1 - t) ** 2); y = (t - 0.5) * size[1]; pr = [(-0.5, 0), (-0.42, 0.055), (-0.1, 0.085), (0.5, 0.006), (-0.1, -0.05), (-0.42, -0.04), (-0.5, 0)]
        rows.append([(x * ch * math.cos(a) - z * 0.8 * math.sin(a), y, x * ch * math.sin(a) + z * 0.8 * math.cos(a)) for x, z in pr])
    w.k.add(loft(rows, two_sided=True), 'paint', WHITE, M, node, split=0, dirt=0)

from detail_sites import gas, military, camp, remote   # the one-off places

if __name__ == '__main__':
    for m in (sys.argv[1:] or ['desert', 'antarctic', 'jungle', 'tundra']): run(m)
