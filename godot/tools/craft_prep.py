"""Finishes the craft models written by bake_craft.mjs for the Godot build: drops their embedded hull pictures (craft.gd
puts on the hull_* skins from gen_hulls.py instead; the skinned materials are renamed "hull" / "L|..|skin"), and gives the
capsules and hoops, whose pictures were pulled out up to forty times their width, UVs of an even size. The windows and
lamps are 140-260 triangle blobs with visible corners: they are split once along their curve. The hull skins keep their
shape, which the wreck's collision and the hatch search read. Safe to run twice.  python3 godot/tools/craft_prep.py"""
import json, os, struct
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'models')

DETAIL = 9

def even(V, uv):
    """New UVs for a capsule or a hoop (axis z), or None when the old ones are fine."""
    lo, hi = V.min(0), V.max(0); c = (lo + hi) / 2; size = hi - lo; k = int(np.argmax(size)); w = np.delete(size, k)
    if abs(w[0] - w[1]) < 0.15 * w[0] and size[k] > 1.5 * w.max() and uv[:, 0].max() < 5:   # capsule: v by arc length along it
        r = w.mean() / 2; h = size[k] / 2 - r; y = V[:, k] - c[k]; ang = np.arcsin(np.clip((np.abs(y) - h) / r, 0, 1))
        flip = 1 if np.corrcoef(y, uv[:, 1])[0, 1] >= 0 else -1; out = uv.copy()
        out[:, 1] = flip * np.sign(y) * (np.minimum(np.abs(y), h) + r * ang) / (2 * np.pi * r / max(1, round(uv[:, 0].max()))); return out
    sx, sy, sz = size
    if abs(sx - sy) < 0.05 * sx and sz < 0.1 * sx and uv[:, 0].max() <= 1.001 and len(V) > 300: out = uv.copy(); n = max(4, round(sx / sz * 0.2)); out[:, 0] *= n; out[:, 1] *= 0.2; return out   # hoop: about a plate's height round the tube

def rounder(V, N, T, F):
    """Splits each smooth 140-260 triangle blob four ways, the new points bulged onto the curve its normals describe."""
    _, w = np.unique(V.round(4), axis=0, return_inverse=True); w = w.ravel(); g = coo_matrix((np.ones(len(F) * 2), (np.r_[w[F[:, 0]], w[F[:, 1]]], np.r_[w[F[:, 1]], w[F[:, 2]]])), shape=(w.max() + 1,) * 2)
    lab = connected_components(g, directed=False)[1][w[F[:, 0]]]; n = np.bincount(lab); bend = np.zeros(len(n)); first = np.zeros((w.max() + 1, 3)); first[w] = N
    np.maximum.at(bend, np.repeat(lab, 3), np.linalg.norm(N[F.ravel()] - first[w[F.ravel()]], axis=1)); pick = ((n >= 140) & (n <= 260) & (bend < 0.2))[lab]
    if not pick.any(): return None
    A = F[pick]; E = np.concatenate([A[:, [0, 1]], A[:, [1, 2]], A[:, [2, 0]]]); U, inv = np.unique(np.sort(E, 1), axis=0, return_inverse=True); m = inv.reshape(3, -1).T + len(V)
    a, b = V[U[:, 0]], V[U[:, 1]]; na, nb = N[U[:, 0]], N[U[:, 1]]; e = b - a; dot = lambda x, y: (x * y).sum(1, keepdims=True)
    nn = na + nb; nn = nn / np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-6)
    V2 = np.r_[V, (a + b) / 2 - (dot(e, na) * na - dot(e, nb) * nb) / 8]; N2 = np.r_[N, nn]; T2 = np.r_[T, (T[U[:, 0]] + T[U[:, 1]]) / 2]
    G = np.concatenate([np.c_[A[:, 0], m[:, 0], m[:, 2]], np.c_[m[:, 0], A[:, 1], m[:, 1]], np.c_[m[:, 2], m[:, 1], A[:, 2]], m]); return V2, N2, T2, np.r_[F[~pick], G]

for sp in ('grey', 'insectoid', 'reptilian', 'nordic', 'drone'):
    p = f'{D}/craft_{sp}.glb'; d = open(p, 'rb').read(); n = struct.unpack('<I', d[12:16])[0]; j = json.loads(d[20:20 + n]); B = bytearray(d[28 + n:]); A, BV = j['accessors'], j['bufferViews']; new = 0
    skinned = [i for i, m in enumerate(j['materials']) if 'baseColorTexture' in m.get('pbrMetallicRoughness', {})]; done = {}
    def read(i): a = A[i]; v = BV[a['bufferView']]; k = {'VEC2': 2, 'VEC3': 3}[a['type']]; assert v.get('byteStride', 4 * k) == 4 * k; o = v.get('byteOffset', 0) + a.get('byteOffset', 0); return np.frombuffer(bytes(B[o:o + a['count'] * 4 * k]), '<f4').reshape(-1, k), o
    for m in j['meshes']:
        for q in m['primitives']:
            if q['material'] in skinned and q['attributes']['POSITION'] not in done:
                V, _ = read(q['attributes']['POSITION']); uv, o = read(q['attributes']['TEXCOORD_0']); e = even(V, uv); done[q['attributes']['POSITION']] = 1
                if e is not None: B[o:o + uv.nbytes] = e.astype('<f4').tobytes(); new += 1
    def put(x, t, comp, kind, tgt):
        B.extend(b'\0' * (-len(B) % 4)); BV.append({'buffer': 0, 'byteOffset': len(B), 'byteLength': x.size * 4, 'target': tgt}); B.extend(x.astype(t).tobytes()); a = {'bufferView': len(BV) - 1, 'componentType': comp, 'count': len(x) if x.ndim > 1 else x.size, 'type': kind}
        if kind == 'VEC3': a.update(min=x.min(0).tolist(), max=x.max(0).tolist())
        A.append(a); return len(A) - 1
    split = 0
    for m in j['meshes']:
        for q in m['primitives']:
            nm = j['materials'][q['material']]['name']; at = q['attributes']
            if nm == 'hull' or 'skin' in nm or nm.startswith('halo') or q['material'] in skinned: continue
            P = [read(at[k])[0].astype(float) for k in ('POSITION', 'NORMAL', 'TEXCOORD_0')]
            if 'indices' in q:
                a = A[q['indices']]; v = BV[a['bufferView']]; o = v.get('byteOffset', 0) + a.get('byteOffset', 0); ty = {5125: '<u4', 5123: '<u2'}[a['componentType']]
                F = np.frombuffer(bytes(B[o:o + a['count'] * np.dtype(ty).itemsize]), ty).astype(int).reshape(-1, 3)
            else: _, i0, F = np.unique(np.hstack(P).round(5), axis=0, return_index=True, return_inverse=True); P = [x[i0] for x in P]; F = F.reshape(-1, 3)
            r = rounder(*P, F)
            if r: at.update({k: put(x, '<f4', 5126, 'VEC%d' % x.shape[1], 34962) for k, x in zip(('POSITION', 'NORMAL', 'TEXCOORD_0'), r)}); q['indices'] = put(r[3].ravel(), '<u4', 5125, 'SCALAR', 34963); split += len(r[3]) - len(F)
    if sp in ('grey', 'insectoid', 'reptilian'):   # a second set of UVs for the close-up scratches, DETAIL times as fine (the nordic wing's UVs are too stretched)
        for m in j['meshes']:
            for q in m['primitives']:
                if q['material'] in skinned: q['attributes']['TEXCOORD_1'] = put(read(q['attributes']['TEXCOORD_0'])[0] * DETAIL, '<f4', 5126, 'VEC2', 34962)
    for i in skinned:
        m = j['materials'][i]; b = m['pbrMetallicRoughness']; b.pop('baseColorTexture'); b.pop('metallicRoughnessTexture', None); m.pop('normalTexture', None)
        if m['name'].startswith('L|'): m['name'] += '|skin'
    if skinned or split:   # drop the pictures and whatever was replaced, and pack what is left
        used = sorted({x for m in j['meshes'] for q in m['primitives'] for x in [*q['attributes'].values(), q.get('indices')] if x is not None}); ren = {o: k for k, o in enumerate(used)}; A = j['accessors'] = [A[i] for i in used]
        for m in j['meshes']:
            for q in m['primitives']: q['attributes'] = {k: ren[x] for k, x in q['attributes'].items()}; q.update({'indices': ren[q['indices']]} if 'indices' in q else {})
        live = {a['bufferView'] for a in A}; gone = set(range(len(BV))) - live; j.pop('images', None); j.pop('textures', None); j.pop('samplers', None); keep = [i for i in range(len(BV)) if i not in gone]; mp = {o: k for k, o in enumerate(keep)}; out = bytearray(); nb = []
        for i in keep:
            v = dict(BV[i]); o = v.get('byteOffset', 0); out += b'\0' * (-len(out) % 4); v['byteOffset'] = len(out); out += B[o:o + v['byteLength']]; nb.append(v)
        for a in A:
            if 'bufferView' in a: a['bufferView'] = mp[a['bufferView']]
        j['bufferViews'] = nb; B = out; j['extensionsUsed'] = [x for x in j.get('extensionsUsed', []) if x != 'KHR_texture_transform']; j.pop('extensionsUsed') if not j['extensionsUsed'] else 0
    B += b'\0' * (-len(B) % 4); j['buffers'] = [{'byteLength': len(B)}]; t = json.dumps(j, separators=(',', ':')).encode(); t += b' ' * (-len(t) % 4)
    open(p, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(t) + len(B)) + struct.pack('<I4s', len(t), b'JSON') + t + struct.pack('<I4s', len(B), b'BIN\0') + bytes(B)); print(sp, len(d) // 1024, '->', os.path.getsize(p) // 1024, 'KB;', new, 'meshes re-mapped,', split, 'triangles added')
