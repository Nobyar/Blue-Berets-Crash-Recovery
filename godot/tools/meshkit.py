"""A small offline modelling kit for the Godot build's hard-surface models (tools/build_vehicles.py and friends).
Parts are added with a surface class and a colour; on writing, every node becomes one mesh with one surface per class:
vertices carry position, smoothed normals, tangents, box-projected UVs in metres (so the shared srf_* tiles from
gen_surfaces.py sit at a true scale) and, in the vertex colour, the paint colour x ambient occlusion x grime.
Materials are only named ("S_<class>"); scripts/surf.gd supplies the real ones. Colours are given as sRGB 0..1.
Needs: pip install numpy trimesh embreex shapely mapbox_earcut"""
import json, math, struct
import numpy as np
import trimesh
from shapely.geometry import Polygon

TILE = {'paint': 1.2, 'steel': 0.7, 'rubber': 0.5, 'canvas': 0.32, 'plastic': 0.4, 'concrete': 3.0, 'plaster': 2.6, 'wood': 1.1, 'thatch': 0.9, 'glass': 1.0}   # metres a texture tile covers

LIT_MAX = 1.6   # brightest baked lamp light a vertex colour or light map can hold (scripts/bunker.gd multiplies it back)
CLOTH = np.array([2.33, 8.2]) / 0.32   # tent cloth: weave tiles per unit of its own picture

# ------------------------------------------------------------------ transforms
def T(x=0, y=0, z=0): M = np.eye(4); M[:3, 3] = x, y, z; return M
def S(x, y=None, z=None): return np.diag([x, x if y is None else y, x if z is None else z, 1.0])
def R(axis, deg):
    a = math.radians(deg); c, s = math.cos(a), math.sin(a); M = np.eye(4)
    i, j = {'x': (1, 2), 'y': (2, 0), 'z': (0, 1)}[axis]
    M[i, i] = c; M[j, j] = c; M[i, j] = -s; M[j, i] = s
    return M

# ------------------------------------------------------------------ shapes: each returns (V, F)
def rbox(size, b=0.01, lo=None):
    """Box with chamfered edges. size (x, y, z), centred; or give lo/hi corners as rbox(hi, b, lo)."""
    c = np.zeros(3)
    if lo is not None: hi = np.array(size, float); lo = np.array(lo, float); c = (hi + lo) / 2; size = hi - lo
    h = np.array(size, float) / 2; b = min(b, h.min() * 0.95)
    if b <= 0.0045:   # too fine to see: a plain box (12 triangles instead of 44)
        V = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]) * h + c
        Q = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        return outward(V, np.array([t for a, b_, c_, d in Q for t in ((a, b_, c_), (a, c_, d))]), c)
    V = []; idx = {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                for ax in range(3):
                    p = h * (sx, sy, sz); q = np.array((sx, sy, sz)) * b
                    q[ax] = 0; idx[(sx, sy, sz, ax)] = len(V); V.append(p - q)
    F = []
    def quad(a, b_, c_, d): F.append((a, b_, c_)); F.append((a, c_, d))
    for ax in range(3):
        u, v = (ax + 1) % 3, (ax + 2) % 3
        for s in (-1, 1):
            k = []
            for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                t = [0, 0, 0]; t[ax] = s; t[u] = su; t[v] = sv; k.append(idx[(*t, ax)])
            quad(*(k if s > 0 else k[::-1]))
        for su in (-1, 1):   # chamfer along axis ax between faces u and v
            for sv in (-1, 1):
                t0 = [0, 0, 0]; t0[ax] = -1; t0[u] = su; t0[v] = sv; t1 = list(t0); t1[ax] = 1
                k = [idx[(*t0, u)], idx[(*t0, v)], idx[(*t1, v)], idx[(*t1, u)]]
                quad(*(k if su * sv < 0 else k[::-1]))
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                k = [idx[(sx, sy, sz, a)] for a in range(3)]; F.append(tuple(k if sx * sy * sz > 0 else k[::-1]))
    V = np.array(V) + c; F = np.array(F)
    return outward(V, F, c)

def outward(V, F, c):
    t = V[F]; n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); bad = (n * (t.mean(1) - c)).sum(1) < 0
    F = F.copy(); F[bad] = F[bad][:, ::-1]; return V, F

def lathe(prof, seg=24, axis='x', close=False):
    """Revolve [(radius, along)] about an axis; walk the profile so its outside is on the left going forward."""
    P = np.array(prof, float); n = len(P); a = np.arange(seg) * 2 * math.pi / seg
    V = np.stack([np.outer(np.cos(a), P[:, 0]), np.repeat(P[None, :, 1], seg, 0), np.outer(np.sin(a), P[:, 0])], -1).reshape(-1, 3)
    F = []
    for i in range(seg):
        for k in range(n if close else n - 1):
            p, q = i * n + k, i * n + (k + 1) % n; r, s = ((i + 1) % seg) * n + k, ((i + 1) % seg) * n + (k + 1) % n
            if P[k, 0] > 1e-6: F.append((p, q, r))
            if P[(k + 1) % n, 0] > 1e-6: F.append((r, q, s))
    M = {'y': np.eye(3), 'x': np.array([[0, 1, 0], [-1, 0, 0], [0, 0, 1.0]]), 'z': np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0.0]])}[axis]
    return V @ M.T, np.array(F)

def cyl(r, h, seg=16, axis='y', b=None, r2=None):
    """Capped cylinder (r at the low end, r2 at the high end), chamfered rims."""
    r2 = r if r2 is None else r2; b = min(r, r2, h) * 0.15 if b is None else b; g = h / 2
    if b <= 0: return lathe([(0, -g), (r, -g), (r2, g), (0, g)], seg, axis)
    return lathe([(0, -g), (r - b, -g), (r, -g + b), (r2, g - b), (r2 - b, g), (0, g)], seg, axis)

def tube(pts, r, seg=8, closed=False, caps=True):
    """Round bar along a path."""
    P = np.array(pts, float); n = len(P); V = []; prev = None
    for i in range(n):
        d = (P[(i + 1) % n] - P[i - 1]) if closed else (P[min(i + 1, n - 1)] - P[max(i - 1, 0)])
        d = d / np.linalg.norm(d)
        if prev is None: u = np.cross(d, (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0))
        else: u = prev - d * prev.dot(d)
        u /= np.linalg.norm(u); prev = u; w = np.cross(d, u); a = np.arange(seg) * 2 * math.pi / seg
        V.append(P[i] + r * (np.outer(np.cos(a), u) + np.outer(np.sin(a), w)))
    F = []
    for i in range(n if closed else n - 1):
        for k in range(seg):
            a, b = i * seg + k, i * seg + (k + 1) % seg; c, d = ((i + 1) % n) * seg + k, ((i + 1) % n) * seg + (k + 1) % seg
            F += [(a, b, c), (c, b, d)]
    V = np.concatenate(V)
    if caps and not closed:
        m = len(V); V = np.concatenate([V, P[:1], P[-1:]])
        for k in range(seg): F += [(m, (k + 1) % seg, k), (m + 1, (n - 1) * seg + k, (n - 1) * seg + (k + 1) % seg)]
    return V, np.array(F)

def bend(pts, r, n=5):
    """Round the corners of a path (for tube)."""
    P = [np.array(p, float) for p in pts]; out = [P[0]]
    for a, b, c in zip(P, P[1:], P[2:]):
        u = a - b; v = c - b; lu, lv = np.linalg.norm(u), np.linalg.norm(v); k = min(r, lu * 0.45, lv * 0.45)
        p, q = b + u / lu * k, b + v / lv * k
        for t in np.linspace(0, 1, n): out.append((1 - t) ** 2 * p + 2 * t * (1 - t) * b + t * t * q)
    return out + [P[-1]]

def ring(r, t, seg=24, sides=8, axis='y'):
    a = np.arange(seg) * 2 * math.pi / seg; o = np.zeros(seg)
    p = {'y': (np.cos(a) * r, o, np.sin(a) * r), 'x': (o, np.cos(a) * r, np.sin(a) * r), 'z': (np.cos(a) * r, np.sin(a) * r, o)}[axis]
    return tube(np.stack(p, -1), t, sides, closed=True)

def plate(poly, x0, x1, b=0.008, holes=(), axis='x'):
    """Extrude a 2D outline between x0 and x1 with chamfered outer edges. For axis x the outline is (z, y); for y it is
    (x, z); for z it is (x, y)."""
    def ccw(q): q = np.array(q, float); return q if Polygon(q).exterior.is_ccw else q[::-1]
    def inset(q, d):
        e = np.roll(q, -1, 0) - q; e /= np.maximum(np.linalg.norm(e, axis=1), 1e-9)[:, None]; n = np.stack([-e[:, 1], e[:, 0]], -1)
        m = n + np.roll(n, 1, 0); m /= np.maximum((m * m).sum(1) / 2, 0.35)[:, None]; return q + m * d
    loops = [ccw(poly)] + [ccw(h)[::-1] for h in holes]; ins = [inset(q, b) for q in loops]
    v2, f2 = trimesh.creation.triangulate_polygon(Polygon(ins[0], ins[1:]), engine='earcut')
    V = []; F = []; m = 0
    def emit(v, f):
        nonlocal m; V.append(v); F.append(np.array(f) + m); m += len(v)
    lift = lambda p, x: np.column_stack([np.full(len(p), x), p[:, 1], p[:, 0]])
    a = f2; t = v2[a]; e, g = t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]; cr = e[:, 0] * g[:, 1] - e[:, 1] * g[:, 0]; a = np.where((cr > 0)[:, None], a, a[:, ::-1])
    emit(lift(v2, x1), a[:, ::-1]); emit(lift(v2, x0), a)
    for q, i in zip(loops, ins):
        n = len(q); k = np.arange(n); j = (k + 1) % n
        rows = [lift(i, x0), lift(q, x0 + b), lift(q, x1 - b), lift(i, x1)]
        f = []
        for r in range(3): f += [np.stack([r * n + k, (r + 1) * n + k, r * n + j], 1), np.stack([r * n + j, (r + 1) * n + k, (r + 1) * n + j], 1)]
        emit(np.concatenate(rows), np.concatenate(f))
    V = np.concatenate(V); F = np.concatenate(F)
    if axis == 'y': V = np.column_stack([V[:, 2], V[:, 0], V[:, 1]])
    if axis == 'z': V = np.column_stack([V[:, 2], V[:, 1], V[:, 0]]); F = F[:, ::-1]
    # face it outwards: a closed shell has positive volume
    t = V[F]
    if np.einsum('ij,ij->i', t[:, 0], np.cross(t[:, 1], t[:, 2])).sum() < 0: F = F[:, ::-1]
    return V, F

def loft(rows, close=False, two_sided=False):
    """Skin through rows of points (all the same length). Faces up when rows run along +z with points along +x."""
    P = np.array(rows, float); m, n = P.shape[:2]; F = []
    for i in range(m if close else m - 1):
        for k in range(n - 1):
            a, b = i * n + k, i * n + k + 1; c, d = ((i + 1) % m) * n + k, ((i + 1) % m) * n + k + 1; F += [(a, c, b), (b, c, d)]
    V = P.reshape(-1, 3); F = np.array(F)
    if two_sided: F = np.concatenate([F, F[:, ::-1] + len(V)]); V = np.concatenate([V, V])
    return V, F

def quad(a, b, c, d): return np.array([a, b, c, d], float), np.array([(0, 1, 2), (0, 2, 3)])
def join(*sh):
    V = []; F = []; m = 0
    for v, f in sh: V.append(v); F.append(np.array(f) + m); m += len(v)
    return np.concatenate(V), np.concatenate(F)
def xf(sh, *Ms):
    V, F = sh; M = np.eye(4)
    for m in Ms: M = M @ m
    V = V @ M[:3, :3].T + M[:3, 3]
    return V, (F[:, ::-1] if np.linalg.det(M[:3, :3]) < 0 else F)
def arc(cx, cy, r, a0, a1, n=12): return [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for a in np.linspace(a0, a1, n)]

# ------------------------------------------------------------------ finishing
def lin(c): c = np.asarray(c, float); return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
def srgb(c): c = np.clip(np.asarray(c, float), 0, 1); return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - 0.055)

def split_long(V, F, size):
    """Halve edges longer than size (so ambient occlusion has somewhere to sit on big flat panels)."""
    for _ in range(4):
        E = np.sort(F[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), 1); L = np.linalg.norm(V[E[:, 0]] - V[E[:, 1]], axis=1)
        if not (L > size).any(): break
        u, inv = np.unique(E, axis=0, return_inverse=True); inv = inv.reshape(-1); long = np.linalg.norm(V[u[:, 0]] - V[u[:, 1]], axis=1) > size
        mid = np.full(len(u), -1); mid[long] = len(V) + np.arange(long.sum()); V = np.concatenate([V, (V[u[long, 0]] + V[u[long, 1]]) / 2])
        out = []
        for (a, b, c), (ab, bc, ca) in zip(F, mid[inv].reshape(-1, 3)):
            k = int(ab >= 0) + int(bc >= 0) + int(ca >= 0)
            if k == 0: out.append((a, b, c)); continue
            if k == 3: out += [(a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca)]; continue
            while not (ab >= 0 and (k == 1 or bc >= 0)): a, b, c, ab, bc, ca = b, c, a, bc, ca, ab
            if k == 1: out += [(a, ab, c), (ab, b, c)]
            else: out += [(ab, b, bc), (a, ab, bc), (a, bc, c)]
        F = np.array(out)
    return V, F

def corner_normals(V, F, angle):
    """Area-weighted normals per face corner, smoothed across edges flatter than angle."""
    key = np.round(V, 5); _, w = np.unique(key, axis=0, return_inverse=True); W = w.reshape(-1)[F]
    t = V[F]; fn = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); L = np.linalg.norm(fn, axis=1); un = fn / np.maximum(L, 1e-12)[:, None]
    ordr = np.argsort(W.reshape(-1), kind='stable'); fv = W.reshape(-1)[ordr]; ff = ordr // 3; N = np.zeros((len(F) * 3, 3)); ca = math.cos(math.radians(angle))
    st = np.flatnonzero(np.r_[True, fv[1:] != fv[:-1]]); en = np.r_[st[1:], len(fv)]
    for a, b in zip(st, en):
        fs = ff[a:b]; U = un[fs]; ok = (U @ U.T) > ca; N[ordr[a:b]] = ok @ fn[fs]
    l = np.linalg.norm(N, axis=1); bad = l < 1e-12; N[bad] = np.repeat(un, 3, 0)[bad]; l[bad] = 1
    return (N / np.maximum(l, 1e-12)[:, None]).reshape(-1, 3, 3)

def vnoise(P, f, seed=0):
    Q = P * f + 1000.0; i = np.floor(Q).astype(np.int64); t = Q - i; t = t * t * (3 - 2 * t); o = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                h = ((i[:, 0] + dx) * 374761393 + (i[:, 1] + dy) * 668265263 + (i[:, 2] + dz) * 2147483647 + seed * 1274126177) & 0xffffffff
                h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff; h = (h ^ (h >> 16)) & 0xffffffff
                o = o + (h / 0xffffffff) * (t[:, 0] if dx else 1 - t[:, 0]) * (t[:, 1] if dy else 1 - t[:, 1]) * (t[:, 2] if dz else 1 - t[:, 2])
    return o

class Kit:
    def __init__(s): s.nodes = {}; s.order = []; s.tex = {}
    def node(s, name, origin=(0, 0, 0), parent=None):
        if name not in s.nodes: s.nodes[name] = {'o': np.array(origin, float), 'parent': parent, 'parts': [], 'share': None}; s.order.append(name)
        return s.nodes[name]
    def share(s, name, src, origin, parent=None): s.node(name, origin, parent)['share'] = src
    def add(s, sh, cls, col=(1, 1, 1), M=None, node='main', angle=50, dirt=1.0, split=0.45, uv=None):
        """cls: a surface class, or 'tex:<name>' / 'raw:<name>' for a surface with its own UVs or no finishing."""
        grain = None
        if cls == 'wood':   # the grain runs along the piece's longest side
            e = np.asarray(sh[0]).max(0) - np.asarray(sh[0]).min(0); g = np.zeros(3); g[int(np.argmax(e))] = 1; grain = g if M is None else M[:3, :3] @ g
        if M is not None: sh = xf(sh, M)
        V, F = np.asarray(sh[0], float), np.asarray(sh[1])
        if uv is None and split: V, F = split_long(V, F, split)
        if uv is None: t = V[F]; F = F[np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1) > 1e-10]   # no slivers
        s.node(node)['parts'].append((V, F, cls, np.array(col, float), angle, dirt, uv, grain))
    def world(s, name):
        o = np.zeros(3); n = name
        while n: o = o + s.nodes[n]['o']; n = s.nodes[n]['parent']
        return o

    def write(s, path, ground=None, dust=(0.52, 0.45, 0.36), dust_k=0.35, dust_h=0.9, ao_dist=0.55, ao_k=0.85, rays=48, images=None, mats=None, occluders=(), thin=0.0, lit=None):
        """ground: height of the ground plane under the model (occludes and throws dust up to dust_h above it), or a
        function (x, z) -> heights, with the ground's own mesh among the occluders. thin: strips and rods slimmer than this cast no
        occlusion (on big coarse walls they would only leave blotches at the nearest corner)."""
        # lit: {node: (P, N) -> linear rgb light}: that node is drawn unlit, with this light in its vertex colours over LIT_MAX (classes "B_<class>");
        # a light function that gives two numbers a point has them written as the second UV set beside the plain paint (classes "C_<class>")
        lit = lit or {}
        # everything, in place, as the occluder
        occ = list(occluders)
        for n in s.order:
            src = s.nodes[s.nodes[n]['share'] or n]; o = s.world(n)
            for V, F, cls, *_ in src['parts']:
                if not cls.startswith(('tex:', 'raw:')) and np.sort(np.ptp(V, axis=0))[1] >= thin: occ.append(trimesh.Trimesh(V + o, F, process=False))
        if ground is not None and not callable(ground): occ.append(trimesh.Trimesh(np.array([[-40, ground, -40], [40, ground, -40], [40, ground, 40], [-40, ground, 40.0]]), [[0, 2, 1], [0, 3, 2]], process=False))
        scene = trimesh.util.concatenate(occ); inter = trimesh.ray.ray_pyembree.RayMeshIntersector(scene) if trimesh.ray.has_embree else scene.ray
        k = np.arange(rays) + 0.5; ph = np.arccos(np.sqrt(1 - k / rays)); th = np.pi * (1 + 5 ** 0.5) * k
        H = np.stack([np.sin(ph) * np.cos(th), np.sin(ph) * np.sin(th), np.cos(ph)], -1)   # cosine-weighted
        def ao(P, N):
            u = np.cross(N, np.where(np.abs(N[:, 1:2]) < 0.9, [[0, 1.0, 0]], [[1.0, 0, 0]])); u /= np.linalg.norm(u, axis=1)[:, None]; w = np.cross(N, u)
            D = (H[None, :, 0:1] * u[:, None] + H[None, :, 1:2] * w[:, None] + H[None, :, 2:3] * N[:, None]).reshape(-1, 3)
            O = np.repeat(P + N * 0.004, rays, 0); loc, ri, _ = inter.intersects_location(O, D, multiple_hits=False)
            hit = np.zeros(len(O)); d = np.linalg.norm(loc - O[ri], axis=1); hit[ri] = np.clip(1 - d / ao_dist, 0, 1) ** 0.7
            return 1 - hit.reshape(-1, rays).mean(1)
        G = {'asset': {'version': '2.0', 'generator': 'meshkit'}, 'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [{'name': 'root', 'children': []}], 'meshes': [], 'extensionsUsed': ['KHR_mesh_quantization'], 'accessors': [], 'bufferViews': [], 'buffers': [], 'materials': []}
        buf = bytearray(); mat_i = {}; tex_i = {}; ids = {}; mesh_of = {}; tris = 0; surf = 0; per = {}
        def view(b, target=None):
            while len(buf) % 4: buf.append(0)
            v = {'buffer': 0, 'byteOffset': len(buf), 'byteLength': len(b)}
            if target: v['target'] = target
            buf.extend(b); G['bufferViews'].append(v); return len(G['bufferViews']) - 1
        def q16(a): return np.round(np.clip(np.column_stack([a, np.zeros((len(a), 4 - a.shape[1]))]), -1, 1) * 32767).astype('<i2')   # directions: 8 bytes each
        def acc(a, ct, ty, target, mm=False, norm=False):
            if ct == 5122: a = q16(a); norm = True
            d = {'bufferView': view(a.tobytes(), target), 'componentType': ct, 'count': len(a), 'type': ty}
            if mm: d['min'] = a.min(0).tolist(); d['max'] = a.max(0).tolist()
            if norm: d['normalized'] = True
            if ct == 5122: G['bufferViews'][-1]['byteStride'] = 8
            G['accessors'].append(d); return len(G['accessors']) - 1
        for i, n in enumerate(s.order): ids[n] = i + 1
        for n in s.order:
            nd = s.nodes[n]; e = {'name': n, 'translation': [float(x) for x in nd['o']]}; kids = [ids[m] for m in s.order if s.nodes[m]['parent'] == n]
            if kids: e['children'] = kids
            if nd['parent'] is None: G['nodes'][0]['children'].append(ids[n])
            src = nd['share'] or n
            if src not in mesh_of and s.nodes[src]['parts']:
                by = {}; o = s.world(src); lamp = lit.get(src)
                for V, F, cls, col, angle, dirt, uv, grain in s.nodes[src]['parts']:
                    if uv is not None and (lamp is None or cls.startswith(('tex:', 'raw:'))):
                        t = V[F].reshape(-1, 3); fn = np.cross(V[F][:, 1] - V[F][:, 0], V[F][:, 2] - V[F][:, 0]); fn /= np.linalg.norm(fn, axis=1)[:, None]
                        by.setdefault(cls, []).append((t, np.repeat(fn, 3, 0), np.asarray(uv, float)[F].reshape(len(t), -1), np.tile(col, (len(t), 1)), None)); continue
                    N = corner_normals(V, F, angle); P = V[F]; t = P.reshape(-1, 3); nn = N.reshape(-1, 3)
                    fn = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); ax = np.abs(fn).argmax(1); sg = np.sign(fn[np.arange(len(fn)), ax]); sg[sg == 0] = 1
                    ax3 = np.repeat(ax, 3); sg3 = np.repeat(sg, 3); tile = TILE.get(cls, 1.0)
                    # box projection: U axis per face direction, V up (or along z on tops)
                    ua = np.array([[0, 0, -1.0], [1, 0, 0], [1, 0, 0]])[ax3]; ua = ua * np.where(ax3 == 1, 1, sg3)[:, None]; va = np.array([[0, -1.0, 0], [0, 0, 1], [0, -1, 0]])[ax3]
                    if grain is not None:
                        un = np.repeat(fn / np.maximum(np.linalg.norm(fn, axis=1), 1e-12)[:, None], 3, 0); d = grain / np.linalg.norm(grain); pr = d - un * (un @ d)[:, None]; l = np.linalg.norm(pr, axis=1); ok = l > 0.3
                        ua = np.where(ok[:, None], pr / np.maximum(l, 1e-9)[:, None], ua); va = np.where(ok[:, None], np.cross(ua, un), va)
                    off = np.array([0.37, 0.71]) * (len(by.get(cls, [])) % 7); W = t + o
                    q = np.stack([(W * ua).sum(1), (W * va).sum(1)], -1) / tile + off
                    if uv is not None:   # a lit part with its own UVs: the tangent runs the way u grows
                        q = np.asarray(uv, float)[F].reshape(-1, 2); e1, e2 = P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]; k_ = q.reshape(-1, 3, 2); d1, d2 = k_[:, 1] - k_[:, 0], k_[:, 2] - k_[:, 0]; dt = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]; dt = np.where(np.abs(dt) < 1e-12, 1e-12, dt)[:, None]
                        ua = np.repeat((e1 * d2[:, 1:] - e2 * d1[:, 1:]) / dt, 3, 0); va = np.repeat((e2 * d1[:, :1] - e1 * d2[:, :1]) / dt, 3, 0)
                    tan = ua - nn * (ua * nn).sum(1)[:, None]; tan /= np.maximum(np.linalg.norm(tan, axis=1), 1e-9)[:, None]
                    hand = np.where((np.cross(nn, tan) * -va).sum(1) > 0, 1.0, -1.0)
                    if cls.startswith('raw:'): by.setdefault(cls, []).append((t, nn, q, np.tile(col, (len(t), 1)), None)); continue
                    key = np.concatenate([np.round(W, 4), np.round(nn, 2)], 1); u, ix, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.reshape(-1)
                    if lamp is not None:
                        l = lamp(W[ix], nn[ix])[inv]
                        if l.shape[1] == 2:   # strengths of two lamp colours, kept apart from the paint (scripts/chamber_kit.gd)
                            by.setdefault('C_' + cls, []).append((t, nn, np.column_stack([q, l]), srgb(lin(col) * (0.94 + 0.12 * vnoise(W, 1.7))[:, None]), np.column_stack([tan, hand]))); continue
                        c = lin(col) * l / LIT_MAX * (0.94 + 0.12 * vnoise(W, 1.7))[:, None]; by.setdefault('B_' + cls, []).append((t, nn, q, srgb(c), np.column_stack([tan, hand]))); continue
                    A = ao(W[ix], nn[ix])[inv]; c = np.tile(lin(col), (len(t), 1)); c = c * (1 - ao_k * (1 - A))[:, None] * (0.92 + 0.16 * vnoise(W, 1.7))[:, None]
                    if ground is not None and dirt > 0:
                        h = np.clip(1 - (W[:, 1] - (ground(W[:, 0], W[:, 2]) if callable(ground) else ground)) / dust_h, 0, 1); up = np.clip(nn[:, 1], 0, 1)
                        k_ = np.clip((h ** 1.3 * 0.9 + up * 0.22) * (0.35 + 1.0 * vnoise(W, 3.1, 5)), 0, 1) * dust_k * dirt
                        c = c * (1 - k_)[:, None] + lin(dust) * (0.35 + 0.65 * A)[:, None] * k_[:, None]
                    by.setdefault(cls, []).append((t, nn, q, srgb(c), np.column_stack([tan, hand])))
                prims = []
                for cls, L in by.items():
                    P, N, Q, C = (np.concatenate([x[k_] for x in L]) for k_ in range(4)); TG = None if L[0][4] is None else np.concatenate([x[4] for x in L])
                    key = np.concatenate([np.round(P, 4), np.round(N, 2), np.round(Q, 3)], 1)
                    if TG is not None: key = np.concatenate([key, TG[:, 3:]], 1)
                    u, ix, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.reshape(-1); f = inv.reshape(-1, 3)
                    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
                    at = {'POSITION': acc(P[ix].astype('<f4'), 5126, 'VEC3', 34962, True), 'NORMAL': acc(N[ix], 5122, 'VEC3', 34962), 'TEXCOORD_0': acc(Q[ix][:, :2].astype('<f4'), 5126, 'VEC2', 34962)}
                    if TG is not None and not cls.startswith('B_'): at['TANGENT'] = acc(TG[ix], 5122, 'VEC4', 34962)
                    if not cls.startswith(('tex:', 'raw:')): at['COLOR_0'] = acc(np.column_stack([np.clip(C[ix] * 255 + 0.5, 0, 255), np.full(len(ix), 255)]).astype('u1'), 5121, 'VEC4', 34962, norm=True)
                    if Q.shape[1] == 4: at['TEXCOORD_1'] = acc(Q[ix][:, 2:].astype('<f4'), 5126, 'VEC2', 34962)
                    if cls.startswith('tex:cloth'): at['TEXCOORD_1'] = acc((Q[ix] * CLOTH).astype('<f4'), 5126, 'VEC2', 34962)   # weave detail
                    if cls not in mat_i:
                        mat_i[cls] = len(G['materials']); m = {'name': cls.split(':', 1)[1] if ':' in cls else cls if cls.startswith(('B_', 'C_')) else 'S_' + cls}
                        m.update((mats or {}).get(cls, {}))
                        im = (images or {}).get(cls)
                        if im:
                            if im not in tex_i:   # one copy of each picture, however many materials show it
                                d = open(im, 'rb').read(); tex_i[im] = len(G.setdefault('textures', [])); G.setdefault('images', []).append({'bufferView': view(d), 'mimeType': 'image/jpeg' if d[:2] == b'\xff\xd8' else 'image/png'}); G['textures'].append({'source': len(G['images']) - 1})
                            m.setdefault('pbrMetallicRoughness', {'metallicFactor': 0, 'roughnessFactor': 0.7})['baseColorTexture'] = {'index': tex_i[im]}
                            if 'emissiveTexture' in m: m['emissiveTexture'] = {'index': tex_i[im]}   # a lit screen shows its picture
                        G['materials'].append(m)
                    prims.append({'attributes': at, 'indices': acc(f.reshape(-1).astype('<u4'), 5125, 'SCALAR', 34963), 'material': mat_i[cls]}); tris += len(f); surf += 1; per[cls] = per.get(cls, 0) + len(f)
                mesh_of[src] = len(G['meshes']); G['meshes'].append({'name': src, 'primitives': prims})
            if src in mesh_of: e['mesh'] = mesh_of[src]
            G['nodes'].append(e)
        while len(buf) % 4: buf.append(0)
        G['buffers'] = [{'byteLength': len(buf)}]; j = json.dumps(G, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
        open(path, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(j) + len(buf)) + struct.pack('<I4s', len(j), b'JSON') + j + struct.pack('<I4s', len(buf), b'BIN\0') + bytes(buf))
        print('%s: %d tris in unique meshes, %d surfaces, %d KB %s' % (path.split('/')[-1], tris, surf, len(buf) // 1024, per))
