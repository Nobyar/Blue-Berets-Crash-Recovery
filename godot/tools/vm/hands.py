"""Gloved hands and sleeves for the first-person weapons. A glove is sculpted as one signed-distance field (round-cone
finger bones melted into a palm, with moulded knuckles, padded finger backs, a cuff and strap), meshed with marching
cubes and thinned; the sleeve is a swept tube with cloth folds. Each hand is posed by its joints, so every weapon gets
fingers that close on its own grip."""
import numpy as np
from kit import Geo, sweep, lathe

def V(*a): return np.array(a, float)
def unit(v): return v / max(np.linalg.norm(v), 1e-9)
def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)

def cone(P, a, b, ra, rb):
    """Capsule whose radius runs from ra at a to rb at b."""
    ab = b - a; t = np.clip((P - a) @ ab / max(ab @ ab, 1e-12), 0, 1)
    return np.linalg.norm(P - a - t[..., None] * ab, axis=-1) - (ra + (rb - ra) * t)

def ellip(P, c, ax, r):
    q = (P - c) @ np.array(ax).T; r = np.array(r); k0 = np.linalg.norm(q / r, axis=-1); k1 = np.linalg.norm(q / (r * r), axis=-1)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-9)

FR = [(0.0098, 0.0092, 0.0084, 0.0074), (0.0102, 0.0096, 0.0088, 0.0077), (0.0098, 0.0092, 0.0084, 0.0074), (0.0088, 0.0083, 0.0076, 0.0067)]

class Hand:
    """fingers: 4 x [MCP, PIP, DIP, TIP] (index first); thumb: [CMC, MCP, IP, TIP]; wrist, elbow: points; back: the way
    the back of the hand faces."""
    def __init__(s, fingers, thumb, wrist, elbow, back):
        s.F = [[np.asarray(p, float) for p in f] for f in fingers]; s.T = [np.asarray(p, float) for p in thumb]
        s.W = np.asarray(wrist, float); s.E = np.asarray(elbow, float); s.B = unit(np.asarray(back, float))
        s.fd = unit(s.E - s.W)
    def sdf(s, P, parts=False):
        W, B = s.W, s.B
        kn = [f[0] for f in s.F]; mid = sum(kn) / 4
        # palm: metacarpals from the wrist to each knuckle, melted together, filled on the palm side
        d = cone(P, W, W + (mid - W) * 0.35, 0.021, 0.021)
        side = unit(kn[3] - kn[0])
        for i, k in enumerate(kn):
            a = W + side * (i - 1.5) * 0.0085 + (mid - W) * 0.12
            d = smin(d, cone(P, a, k, 0.0125, 0.0108), 0.013)
        d = smin(d, cone(P, W + (mid - W) * 0.25 - B * 0.009, mid - (mid - W) * 0.12 - B * 0.006, 0.014, 0.0105), 0.012)
        # thumb and its ball
        T = s.T; th = cone(P, T[0], T[1], 0.0155, 0.0118); th = smin(th, cone(P, T[1], T[2], 0.0112, 0.0100), 0.004); th = smin(th, cone(P, T[2], T[3], 0.0100, 0.0082), 0.003)
        d = smin(d, th, 0.010)
        fing = np.full(P.shape[:-1], 1.0); hard = np.full(P.shape[:-1], 1.0)
        for i, f in enumerate(s.F):
            r = FR[i]; fd = cone(P, f[0], f[1], r[0], r[1]); fd = smin(fd, cone(P, f[1], f[2], r[1], r[2]), 0.0025); fd = smin(fd, cone(P, f[2], f[3], r[2], r[3]), 0.0025)
            # a padded back on the first two bones
            n = unit(np.cross(np.cross(f[1] - f[0], B), f[1] - f[0])); o = f[1] - f[0]
            pad = cone(P, f[0] + o * 0.34 + n * r[0] * 0.42, f[0] + o * 0.78 + n * r[0] * 0.42, r[0] * 0.74, r[0] * 0.70)
            fd = np.minimum(fd, pad)
            fing = smin(fing, fd, 0.0016)
            ax = [unit(o), unit(np.cross(n, o)), n]
            hard = np.minimum(hard, ellip(P, f[0] + n * r[0] * 0.55, ax, (0.0120, 0.0094, 0.0092)))
        d = smin(d, fing, 0.0065)
        # knuckle guard: a moulded bar bridging the four domes
        gb = unit(np.cross(np.cross(side, B), side))
        for i in range(3):
            hard = smin(hard, cone(P, kn[i] + gb * 0.0100, kn[i + 1] + gb * 0.0100, 0.0056, 0.0056), 0.004)
        # cuff: knit band past the wrist with a strap round it
        c0, c1 = W + s.fd * 0.004, W + s.fd * 0.036
        cuff = cone(P, c0, c1, 0.0255, 0.0290); d = smin(d, cuff, 0.012)
        t = (P - W) @ s.fd; rad = np.linalg.norm(P - W - t[..., None] * s.fd, axis=-1)
        strap = np.maximum(rad - (0.0272 + 0.10 * np.clip(t, 0, 0.05)), np.abs(t - 0.016) - 0.0085)
        strap = np.maximum(strap, 0.0)+ np.minimum(np.maximum(rad - (0.0272 + 0.10 * np.clip(t, 0, 0.05)), np.abs(t - 0.016) - 0.0085), 0) - 0.0008
        tab = ellip(P, W + s.fd * 0.016 + B * 0.0285, [s.fd, unit(np.cross(B, s.fd)), B], (0.010, 0.016, 0.004))
        hard = np.minimum(hard, np.minimum(strap, tab))
        # stitched seam round the base of the cuff
        d = d + 0.0009 * np.exp(-((t - 0.030) / 0.0012) ** 2)
        if parts: return d, hard
        return np.minimum(d, hard)

    def glove(s, vox=0.00125, faces=5200):
        from skimage.measure import marching_cubes
        import fast_simplification as fs
        pts = np.array([p for f in s.F for p in f] + s.T + [s.W, s.W + s.fd * 0.04])
        lo, hi = pts.min(0) - 0.035, pts.max(0) + 0.035
        ax = [np.arange(a, b, vox) for a, b in zip(lo, hi)]
        G = np.stack(np.meshgrid(*ax, indexing='ij'), -1).astype(np.float32); F = np.empty(G.shape[:3], np.float32)
        for i in range(0, len(G), 16): F[i:i + 16] = s.sdf(G[i:i + 16])
        # open end at the cuff: stays closed (hidden inside the sleeve)
        v, f, _, _ = marching_cubes(F, 0.0, spacing=(vox,) * 3); v = v + lo
        if len(f) > faces: v, f = fs.simplify(v.astype(np.float32), f.astype(np.int32), 1 - faces / len(f), agg=3)
        v = v.astype(float); h = 0.0007
        n = np.stack([s.sdf(v + np.eye(3)[k] * h) - s.sdf(v - np.eye(3)[k] * h) for k in range(3)], 1)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        d, hard = s.sdf(v, parts=True)
        B = np.full(len(v), 0.0); B[(n @ s.B) < -0.15] = 0.5
        # fingers curl, so their palm side is judged against the inside of the curl
        for fg in s.F:
            c = (fg[0] + fg[3]) / 2; near = np.min([cone(v, fg[k], fg[k + 1], 0.012, 0.011) for k in range(3)], 0) < 0.0
            B[near & (((c - v) * n).sum(1) > 0.0035)] = 0.5
        B[hard < d + 0.0002] = 1.0
        E = np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]); E = np.vstack([E, E[:, ::-1]])      # soften the region borders
        cnt = np.maximum(np.bincount(E[:, 0], minlength=len(v)), 1)
        for _ in range(4): B = 0.4 * B + 0.6 * np.bincount(E[:, 0], B[E[:, 1]], minlength=len(v)) / cnt
        g = Geo(); g.add(v, n, f)
        a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]; fl = (np.cross(b - a, c - a) * n[f].sum(1)).sum(1) < 0
        g.f[0][fl] = g.f[0][fl][:, [0, 2, 1]]
        g.region = B
        return g

    def sleeve(s, reach=1.35, seed=1, seg=30, rows=46):
        """Jacket sleeve from the cuff to past the elbow, off the bottom of the screen."""
        rng = np.random.default_rng(seed); L = np.linalg.norm(s.E - s.W) * reach; a = s.fd
        up = unit(s.B - a * (s.B @ a)); rt = np.cross(a, up); th = np.linspace(0, 2 * np.pi, seg + 1); T = np.linspace(0, 1, rows)
        ph = rng.random(6) * 6.28
        def rad(t, th):
            x = t * L
            r = 0.0325 + 0.013 * np.minimum(1, x / 0.16) + 0.006 * t
            r = r + 0.0016 * np.exp(-((x - 0.006) / 0.005) ** 2) - 0.0012 * np.exp(-((x - 0.0145) / 0.0022) ** 2)    # rolled hem and its stitch line
            k = np.clip((x - 0.018) / 0.04, 0, 1)
            r = r + k * (0.0026 * np.sin(x * 118 + 1.6 * np.sin(th + ph[0]) + ph[1]) * (0.55 + 0.45 * np.sin(th * 1 + ph[2]))
                         + 0.0015 * np.sin(x * 205 - 2.2 * np.sin(th * 1 + ph[3]) + ph[4]) * (0.5 + 0.5 * np.cos(th * 2 + ph[5])))
            return r
        TT, TH = np.meshgrid(T, th, indexing='ij')
        def pos(t, h): r = rad(t, h); return s.W + s.fd * 0.022 + a * (t * L)[..., None] + (up * np.cos(h)[..., None] + rt * np.sin(h)[..., None]) * r[..., None]
        v = pos(TT, TH); e = 1e-3
        du = pos(TT + e, TH) - pos(TT - e, TH); dv = pos(TT, TH + e) - pos(TT, TH - e); n = np.cross(dv, du); c = s.W + s.fd * 0.022 + a * (TT * L)[..., None]
        n *= np.sign(((v - c) * n).sum(-1))[..., None]
        w = seg + 1; f = np.array([x for i in range(rows - 1) for j in range(seg) for x in ((i * w + j, i * w + j + 1, i * w + w + j), (i * w + j + 1, i * w + w + j + 1, i * w + w + j))])
        v, n = v.reshape(-1, 3), n.reshape(-1, 3); g = Geo()
        from kit import _fix
        g.add(v, n, _fix(v, n, f))
        # turned-in hem so the opening has thickness
        r0 = rad(np.zeros(w), th); ring_o = v[:w]; inn = s.W + s.fd * 0.026 + (np.outer(np.cos(th), up) + np.outer(np.sin(th), rt)) * (r0 - 0.004)[:, None]
        hv = np.vstack([ring_o, inn]); hn = np.vstack([n[:w] * 0.4 - a, np.tile(-a, (w, 1))]); hf = np.array([x for j in range(seg) for x in ((j, j + 1, w + j), (j + 1, w + j + 1, w + j))])
        g.add(hv, hn, _fix(hv, hn, hf))
        return g

def arc_finger(O, A, U, hw, hh, s, ths, r):
    """Finger joints wrapped round a rounded-rectangular grip. O: a point on the grip's axis, A: the axis, U: angle 0,
    hw / hh: half sizes along U and along A x U; s: distance along the axis; ths: joint angles in degrees."""
    A, U = unit(A), unit(U - A * (U @ A)); W = np.cross(A, U); out = []
    for t in np.radians(ths):
        c, q = np.cos(t), np.sin(t); p = 3.2; k = (abs(c / (hw + r)) ** p + abs(q / (hh + r)) ** p) ** (-1 / p)     # superellipse
        out.append(O + A * s + (U * c + W * q) * k)
    return out
