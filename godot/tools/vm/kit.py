"""Mesh kit for the first-person weapons: bevelled primitives, a baked occlusion / edge-wear pass and a small .glb
writer. Every vertex carries a colour: R = ambient occlusion, G = edge (1 on bevels, where the finish wears), B = a
region mix the shader uses (on gloves: 0 knit back, 0.5 leather palm, 1 hard knuckle). Used by build_viewmodels.py."""
import json, struct
import numpy as np

def rot(rx=0.0, ry=0.0, rz=0.0):
    """three.js / Godot XYZ-order Euler used in the original models: Rx * Ry * Rz."""
    cx, sx, cy, sy, cz, sz = np.cos(rx), np.sin(rx), np.cos(ry), np.sin(ry), np.cos(rz), np.sin(rz)
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]); Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return X @ Y @ Z

class Geo:
    """Triangles with their own normals and edge values (vertices are not shared across hard edges)."""
    def __init__(s): s.v, s.n, s.e, s.f, s.k = [], [], [], [], 0
    def add(s, v, n, f, e=0.0):
        v = np.asarray(v, float); n = np.asarray(n, float); f = np.asarray(f, int)
        s.v.append(v); s.n.append(n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9))
        s.e.append(np.broadcast_to(np.asarray(e, float), (len(v),)).copy()); s.f.append(f + s.k); s.k += len(v)
    def arrays(s): return np.concatenate(s.v), np.concatenate(s.n), np.concatenate(s.e), np.concatenate(s.f)

def _fix(v, n, f):
    """Wind every triangle to face the way its normals point."""
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    g = np.cross(b - a, c - a); m = n[f].sum(1)
    bad = (g * m).sum(1) < 0; f = f.copy(); f[bad] = f[bad][:, [0, 2, 1]]
    return f

def box(w, h, d, r=0.002, cell=0.03):
    """A box with one bevel ring: the flats stay flat, the bevel is smooth-shaded. Long flats are cut into cells so the
    baked occlusion has somewhere to live."""
    g = Geo(); H = np.array([w, h, d]) / 2; r = min(r, H.min() * 0.9); I = H - r
    for ax in range(3):
        u, t = (ax + 1) % 3, (ax + 2) % 3
        for sg in (1, -1):
            nu, nt = max(1, int(np.ceil(2 * I[u] / cell))), max(1, int(np.ceil(2 * I[t] / cell)))
            gu, gt = np.meshgrid(np.linspace(-I[u], I[u], nu + 1), np.linspace(-I[t], I[t], nt + 1), indexing='ij')
            v = np.zeros((gu.size, 3)); v[:, ax] = sg * H[ax]; v[:, u] = gu.ravel(); v[:, t] = gt.ravel()
            n = np.zeros_like(v); n[:, ax] = sg
            q = [(i * (nt + 1) + j) for i in range(nu) for j in range(nt)]
            f = [t3 for a in q for t3 in ((a, a + 1, a + nt + 1), (a + 1, a + nt + 2, a + nt + 1))]
            g.add(v, n, _fix(v, n, np.array(f)))
    # 12 edges
    for ax in range(3):
        u, t = (ax + 1) % 3, (ax + 2) % 3
        na = max(1, int(np.ceil(2 * I[ax] / cell)))
        for su in (1, -1):
            for st in (1, -1):
                v, n = [], []
                for a in np.linspace(-I[ax], I[ax], na + 1):
                    p = np.zeros(3); p[ax] = a; p[u] = su * H[u]; p[t] = st * I[t]; m = np.zeros(3); m[u] = su; v.append(p); n.append(m)
                    p = np.zeros(3); p[ax] = a; p[u] = su * I[u]; p[t] = st * H[t]; m = np.zeros(3); m[t] = st; v.append(p); n.append(m)
                v, n = np.array(v), np.array(n)
                f = np.array([x for i in range(na) for x in ((2 * i, 2 * i + 1, 2 * i + 2), (2 * i + 1, 2 * i + 3, 2 * i + 2))])
                g.add(v, n, _fix(v, n, f), 1.0)
    for sx in (1, -1):
        for sy in (1, -1):
            for sz in (1, -1):
                S = np.array([sx, sy, sz]); v = np.array([S * [H[0], I[1], I[2]], S * [I[0], H[1], I[2]], S * [I[0], I[1], H[2]]])
                n = np.array([[sx, 0, 0], [0, sy, 0], [0, 0, sz]], float)
                g.add(v, n, _fix(v, n, np.array([[0, 1, 2]])), 1.0)
    return g

def lathe(prof, seg=20, edge=(), scale=(1, 1), smooth=35.0, arc=None):
    """Revolve [(z, r), ...] about Z. Corners sharper than `smooth` degrees are split; segment indices in `edge` get the
    worn-edge value."""
    g = Geo(); P = np.array(prof, float); D = np.diff(P, axis=0)
    # outward normal of each profile segment in (z, r)
    N = np.stack([-D[:, 1], D[:, 0]], 1); L = np.linalg.norm(N, axis=1, keepdims=True); N = N / np.maximum(L, 1e-9)
    if arc is None: th = np.linspace(0, 2 * np.pi, seg + 1)
    else: th = np.linspace(arc[0], arc[1], seg + 1)
    c, s = np.cos(th), np.sin(th)
    for i in range(len(D)):
        if L[i] < 1e-7: continue
        n0, n1 = N[i].copy(), N[i].copy()
        if i > 0 and L[i - 1] > 1e-7 and N[i] @ N[i - 1] > np.cos(np.radians(smooth)): n0 = N[i] + N[i - 1]
        if i < len(D) - 1 and L[i + 1] > 1e-7 and N[i] @ N[i + 1] > np.cos(np.radians(smooth)): n1 = N[i] + N[i + 1]
        cuts = max(1, int(np.ceil(L[i][0] / 0.04)))
        rows_v, rows_n = [], []
        for k in range(cuts + 1):
            t = k / cuts; z, r = P[i] * (1 - t) + P[i + 1] * t; m = n0 * (1 - t) + n1 * t
            rows_v.append(np.stack([c * r * scale[0], s * r * scale[1], np.full_like(c, z)], 1))
            rows_n.append(np.stack([c * m[1] / scale[0], s * m[1] / scale[1], np.full_like(c, m[0])], 1))
        v, n = np.concatenate(rows_v), np.concatenate(rows_n); w = seg + 1
        f = np.array([x for k in range(cuts) for j in range(seg) for x in ((k * w + j, k * w + j + 1, k * w + w + j), (k * w + j + 1, k * w + w + j + 1, k * w + w + j))])
        a, b, d = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
        f = f[np.linalg.norm(np.cross(b - a, d - a), axis=1) > 1e-12]
        if len(f): g.add(v, n, f, 1.0 if i in edge else 0.0)
    return g

def cyl(r0, r1, length, seg=20, ch=0.0008):
    """Closed cylinder along Z centred on the origin, r0 at +Z (the rear), chamfered rims."""
    a, b = -length / 2, length / 2; ch = min(ch, length * 0.4, r0 * 0.5, r1 * 0.5)
    return lathe([(b, 0), (b, r0 - ch), (b - ch, r0), (a + ch, r1), (a, r1 - ch), (a, 0)][::-1], seg, edge=(1, 3))

def ring(R, r, seg=24, sub=8):
    """Torus about Z."""
    t = np.linspace(0, 2 * np.pi, sub + 1)
    return lathe([(np.sin(a) * r, R + np.cos(a) * r) for a in t][::-1] if False else [(-np.sin(a) * r, R - np.cos(a) * r) for a in t], seg, smooth=80)

def tube(r_out, r_in, length, seg=24, ch=0.0006):
    """Open pipe along Z."""
    a, b = -length / 2, length / 2
    return lathe([(a, r_in), (a, r_out - ch), (a + ch, r_out), (b - ch, r_out), (b, r_out - ch), (b, r_in), (a, r_in)], seg, edge=(1, 3))

def extrude(pts, width, r=0.0015, hole=None):
    """A side profile [(z, y), ...] extruded across X (width), with bevelled rims."""
    from shapely.geometry import Polygon
    import mapbox_earcut as ec
    P = np.array(pts, float)
    if Polygon(P).exterior.is_ccw is False: P = P[::-1]
    m = len(P); g = Geo(); hw = width / 2
    d = np.roll(P, -1, 0) - P; ln = np.linalg.norm(d, axis=1, keepdims=True); d = d / np.maximum(ln, 1e-9)
    en = np.stack([d[:, 1], -d[:, 0]], 1)                      # outward normal of edge i (i -> i+1), ccw
    pn = np.roll(en, 1, 0); mt = en + pn; mt /= np.maximum(np.linalg.norm(mt, axis=1, keepdims=True), 1e-9)
    k = r / np.clip((mt * en).sum(1, keepdims=True), 0.45, 1); Q = P - mt * k   # inset outline
    tri = ec.triangulate_float64(Q, np.array([m], dtype=np.uint32)).reshape(-1, 3)
    for sg in (1, -1):
        v = np.column_stack([np.full(m, sg * hw), Q[:, 1], Q[:, 0]]); n = np.tile([sg, 0, 0], (m, 1)).astype(float)
        g.add(v, n, _fix(v, n, tri.astype(int)))
    for i in range(m):
        j = (i + 1) % m
        sm0 = en[i] @ pn[i] > 0.8; sm1 = en[j] @ en[i] > 0.8
        n0 = mt[i] if sm0 else en[i]; n1 = mt[j] if sm1 else en[i]
        N0, N1 = np.array([0, n0[1], n0[0]]), np.array([0, n1[1], n1[0]])
        cuts = max(1, int(np.ceil(ln[i][0] / 0.04)))
        vs, ns = [], []
        for c in range(cuts + 1):
            t = c / cuts; p = P[i] * (1 - t) + P[j] * t; nn = N0 * (1 - t) + N1 * t
            for x in (hw - r, -hw + r): vs.append([x, p[1], p[0]]); ns.append(nn)
        v, n = np.array(vs), np.array(ns)
        f = np.array([x for c in range(cuts) for x in ((2 * c, 2 * c + 1, 2 * c + 2), (2 * c + 1, 2 * c + 3, 2 * c + 2))])
        g.add(v, n, _fix(v, n, f))
        for sg in (1, -1):
            v = np.array([[sg * (hw - r), P[i][1], P[i][0]], [sg * (hw - r), P[j][1], P[j][0]], [sg * hw, Q[i][1], Q[i][0]], [sg * hw, Q[j][1], Q[j][0]]])
            sN = np.array([sg, 0, 0.0]); n = np.array([N0, N1, sN, sN], float)
            g.add(v, n, _fix(v, n, np.array([[0, 1, 2], [1, 3, 2]])), 1.0)
    return g

def sweep(path, radii, seg=10, caps=True, squash=1.0):
    """A round tube along a polyline (cables, slings, levers)."""
    P = np.array(path, float); R = np.broadcast_to(np.asarray(radii, float), (len(P),)); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
    up = np.array([0, 1, 0.0]) if abs(T[0][1]) < 0.9 else np.array([1.0, 0, 0]); g = Geo(); th = np.linspace(0, 2 * np.pi, seg + 1); V, N = [], []
    for i in range(len(P)):
        a = np.cross(T[i], up); a /= np.linalg.norm(a); up = np.cross(a, T[i])
        n = np.outer(np.cos(th), a) + np.outer(np.sin(th), up) * squash; V.append(P[i] + n * R[i]); N.append(np.outer(np.cos(th), a) * squash + np.outer(np.sin(th), up))
    v, n = np.concatenate(V), np.concatenate(N); w = seg + 1
    f = np.array([x for i in range(len(P) - 1) for j in range(seg) for x in ((i * w + j, i * w + j + 1, i * w + w + j), (i * w + j + 1, i * w + w + j + 1, i * w + w + j))])
    g.add(v, n, _fix(v, n, f))
    if caps:
        for i, s in ((0, -1), (len(P) - 1, 1)):
            v = np.vstack([P[i] + T[i] * s * R[i] * 0.35, V[i]]); n = np.vstack([T[i] * s, N[i] * 0.5 + T[i] * s])
            f = np.array([(0, j + 1, j + 2) for j in range(seg)]); g.add(v, n, _fix(v, n, f))
    return g

class Model:
    """Parts keyed by (node, material). A node is a moving part ("mag", "slide", "hand_l"...) or "body"; its origin is
    the pivot given in `pivot`, so the game can move it."""
    def __init__(s): s.p = {}; s.pivot = {}; s.mats = {}; s.children = {}
    def put(s, geo, mat, at=(0, 0, 0), r=None, node='body', region=0.0, mirror=False):
        v, n, e, f = geo.arrays(); M = r if r is not None else np.eye(3)
        if mirror: v = v * [-1, 1, 1]; n = n * [-1, 1, 1]; f = f[:, [0, 2, 1]]
        s.p.setdefault((node, mat), []).append((v @ M.T + np.asarray(at, float), n @ M.T, e, f, np.broadcast_to(np.asarray(region, float), (len(v),)).copy()))
    def merged(s):
        out = {}
        for k, L in s.p.items():
            o = 0; F = []
            for v, n, e, f, b in L: F.append(f + o); o += len(v)
            out[k] = [np.concatenate([x[0] for x in L]), np.concatenate([x[1] for x in L]), np.concatenate([x[2] for x in L]), np.concatenate(F), np.concatenate([x[4] for x in L])]
        return out

def bake_ao(parts, rays=96, reach=0.07, skip=('lens', 'glow', 'dot', 'screen')):
    """Occlusion of every vertex by the whole weapon and hands (embree), so gaps, slots and the grip read as depth."""
    import trimesh
    V, F, o = [], [], 0
    for (node, mat), (v, n, e, f, b) in parts.items():
        if mat in skip: continue
        V.append(v); F.append(f + o); o += len(v)
    tm = trimesh.Trimesh(np.concatenate(V), np.concatenate(F), process=False)
    inter = trimesh.ray.ray_pyembree.RayMeshIntersector(tm)
    i = np.arange(rays) + 0.5; ph = np.pi * (1 + 5 ** 0.5) * i; z = np.sqrt(1 - i / rays * 0.98); rr = np.sqrt(1 - z * z)
    D = np.stack([rr * np.cos(ph), rr * np.sin(ph), z], 1)     # cosine-weighted hemisphere
    for key, L in parts.items():
        v, n = L[0], L[1]; a = np.where(np.abs(n[:, :1]) < 0.8, [[1.0, 0, 0]], [[0, 1.0, 0]]); t = np.cross(n, a); t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9); bt = np.cross(n, t)
        occ = np.zeros(len(v))
        for d in D:
            dr = t * d[0] + bt * d[1] + n * d[2]
            loc, ri, ti = inter.intersects_location(v + n * 0.0006, dr, multiple_hits=False)
            if len(ri) == 0: continue
            dist = np.linalg.norm(loc - (v + n * 0.0006)[ri], axis=1)
            front = (tm.face_normals[ti] * dr[ri]).sum(1) < 0   # a back face: the vertex is buried in another part, not occluded
            np.add.at(occ, ri, np.where(front, np.clip(1 - dist / reach, 0, 1), 0.35))
        L.append(np.clip(1 - occ / rays * 1.15, 0.05, 1))
    return parts

def write_glb(path, parts, pivot, extra=None):
    blob = bytearray(); views, acc, meshes, nodes, mats = [], [], [], [], []; mi = {}
    def view(a, target):
        while len(blob) % 4: blob.append(0)
        o = len(blob); blob.extend(a.tobytes()); views.append({'buffer': 0, 'byteOffset': o, 'byteLength': a.nbytes, 'target': target}); return len(views) - 1
    byn = {}
    for (node, mat), L in parts.items(): byn.setdefault(node, []).append((mat, L))
    tris = 0
    for node, Ls in byn.items():
        pr = []; pv = np.asarray(pivot.get(node, (0, 0, 0)), float)
        for mat, (v, n, e, f, b, ao) in Ls:
            if mat not in mi: mi[mat] = len(mats); mats.append({'name': mat, 'pbrMetallicRoughness': {'baseColorFactor': [0.5, 0.5, 0.5, 1], 'metallicFactor': 0, 'roughnessFactor': 0.8}})
            q = np.round(np.column_stack([(v - pv) * 1e6, n * 200, e * 50, b * 50]), 0).astype(np.int64)      # weld identical vertices
            _, first, inv = np.unique(q, axis=0, return_index=True, return_inverse=True); inv = inv.reshape(-1)
            ff = inv[f]; ff = ff[(ff[:, 0] != ff[:, 1]) & (ff[:, 1] != ff[:, 2]) & (ff[:, 0] != ff[:, 2])]
            P = (v - pv)[first].astype('<f4'); N = n[first].astype('<f4')
            C = (np.column_stack([ao, e, b, np.ones(len(v))])[first] * 255 + 0.5).astype(np.uint8)
            I = ff.astype('<u2' if len(P) < 65535 else '<u4').reshape(-1); tris += len(ff)
            acc.append({'bufferView': view(P, 34962), 'componentType': 5126, 'count': len(P), 'type': 'VEC3', 'min': P.min(0).tolist(), 'max': P.max(0).tolist()})
            acc.append({'bufferView': view(N, 34962), 'componentType': 5126, 'count': len(N), 'type': 'VEC3'})
            acc.append({'bufferView': view(C, 34962), 'componentType': 5121, 'normalized': True, 'count': len(C), 'type': 'VEC4'})
            acc.append({'bufferView': view(I, 34963), 'componentType': 5123 if I.dtype == np.dtype('<u2') else 5125, 'count': len(I), 'type': 'SCALAR'})
            k = len(acc); pr.append({'attributes': {'POSITION': k - 4, 'NORMAL': k - 3, 'COLOR_0': k - 2}, 'indices': k - 1, 'material': mi[mat]})
        meshes.append({'name': node, 'primitives': pr}); nodes.append({'name': node, 'mesh': len(meshes) - 1, 'translation': pv.tolist()})
    root = {'name': 'vm', 'children': list(range(len(nodes)))}; nodes.append(root)
    while len(blob) % 4: blob.append(0)
    j = {'asset': {'version': '2.0', 'generator': 'build_viewmodels.py'}, 'scene': 0, 'scenes': [{'nodes': [len(nodes) - 1]}], 'nodes': nodes, 'meshes': meshes, 'materials': mats, 'accessors': acc, 'bufferViews': views, 'buffers': [{'byteLength': len(blob)}]}
    js = json.dumps(j, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4)
    with open(path, 'wb') as fh:
        fh.write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(blob))); fh.write(struct.pack('<II', len(js), 0x4E4F534A)); fh.write(js); fh.write(struct.pack('<II', len(blob), 0x004E4942)); fh.write(blob)
    return tris, sum(len(m['primitives']) for m in meshes)
