"""Close-up surface detail for every person and creature: twelve tileable 512 px layers packed in one texture array
(no downloaded art), read by shaders/people.gdshader. Per layer: R, G = the slope of the surface (height change per metre along
u and v, 0.5 = flat, full scale = +/- SLOPE), B = shade (0.5 = the part's own colour), A = gloss change (0.5 = as is).
Writes godot/textures/people_detail.png, a 4 x 3 sheet imported as a Texture2DArray.
Run: python3 godot/tools/gen_people_tex.py [preview.png]"""
import numpy as np, os, sys
from PIL import Image
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'textures')
N = 512
SLOPE = 1.5
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / N

def noise(freq, octv=4, seed=0, fy=None):
    """Tileable value noise 0..1; fy = a different frequency down the tile."""
    r = np.random.default_rng(seed); acc = np.zeros((N, N), np.float32); amp = 1.0; tot = 0.0
    for o in range(octv):
        fu = freq * 2 ** o; fv = (fy or freq) * 2 ** o
        g = r.random((fv, fu), dtype=np.float32)
        def ax(f):
            x = np.arange(N) * f / N; i = np.floor(x).astype(int); t = x - i
            return i, (i + 1) % f, (t * t * (3 - 2 * t)).astype(np.float32)
        i0, i1, tx = ax(fu); j0, j1, ty = ax(fv)
        a = g[j0][:, i0] * (1 - tx) + g[j0][:, i1] * tx
        b = g[j1][:, i0] * (1 - tx) + g[j1][:, i1] * tx
        acc += amp * (a * (1 - ty)[:, None] + b * ty[:, None]); tot += amp; amp *= 0.5
    return acc / tot

def blur(h, px):
    f = np.fft.rfft2(h); ky = np.fft.fftfreq(N)[:, None]; kx = np.fft.rfftfreq(N)[None]
    return np.fft.irfft2(f * np.exp(-2 * (np.pi * px) ** 2 * (kx * kx + ky * ky)), (N, N)).astype(np.float32)

def cells(n, seed, jitter=0.45, sy=1.0):
    """Tileable Voronoi of about n x n cells: distance to nearest and second nearest centre (cell units), cell id value."""
    r = np.random.default_rng(seed); ny = max(2, int(n / sy))
    p = 0.5 + (r.random((ny, n, 2)) - 0.5) * 2 * jitter; val = r.random((ny, n))
    gx = xx * n; gy = yy * ny; ix = np.floor(gx).astype(int); iy = np.floor(gy).astype(int)
    d1 = np.full((N, N), 9.0); d2 = d1.copy(); v = np.zeros((N, N))
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            cx = ix + di; cy = iy + dj
            q = p[cy % ny, cx % n]
            d = np.hypot(gx - cx - q[..., 0], gy - cy - q[..., 1])
            m = d < d1
            d2 = np.where(m, d1, np.minimum(d2, d)); v = np.where(m, val[cy % ny, cx % n], v); d1 = np.where(m, d, d1)
    return d1.astype(np.float32), d2.astype(np.float32), v.astype(np.float32)

def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def layer(h, tile, shade, gloss):
    """h = height in metres over a tile `tile` metres wide."""
    k = N / tile / 2
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    gx -= gx.mean(); gy -= gy.mean()
    out = np.stack([0.5 + gx / SLOPE / 2, 0.5 + gy / SLOPE / 2, shade, gloss], -1)
    return (np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)

L = []
# 0 PLAIN: moulded polymer / painted plastic: a fine stipple, a few scuffs. 0.20 m
g = noise(128, 2, 1); sc = ss(0.72, 0.8, noise(10, 4, 2, 60))
L.append(layer(g * 0.0003, 0.20, 0.5 + (noise(5, 4, 3) - 0.5) * 0.12 + sc * 0.10, 0.5 + sc * 0.15 + (noise(20, 3, 4) - 0.5) * 0.15))
# 1 RIPSTOP uniform cloth: a grid of thicker threads every 6 mm, creases, and a dark broken camouflage. 0.42 m
grid = np.maximum(np.cos(2 * np.pi * xx * 64) ** 16, np.cos(2 * np.pi * yy * 64) ** 16)
tw = noise(256, 1, 5)
cr = np.abs(noise(5, 4, 6) - 0.5); crease = 1 - ss(0.0, 0.07, cr)
puck = noise(14, 3, 7)
camo_a = ss(0.52, 0.55, blur(noise(5, 4, 8, 9), 1.5)); camo_b = ss(0.57, 0.60, blur(noise(7, 4, 9, 13), 1.2)); camo_c = ss(0.62, 0.64, blur(noise(9, 4, 10, 20), 1.0))
sh = 0.49 + camo_a * 0.075 - camo_b * 0.10 + camo_c * 0.06 + grid * 0.03 + (tw - 0.5) * 0.10 - crease * 0.04 + (puck - 0.5) * 0.06
L.append(layer(grid * 0.00035 + tw * 0.00025 + puck * 0.006 - crease * 0.0014, 0.42, sh, 0.46 + grid * 0.05))
# 2 CORDURA: coarse basket weave of the pouches and pack. 0.16 m
wu = np.sin(2 * np.pi * xx * 80); wv = np.sin(2 * np.pi * yy * 80)
over = (np.sign(np.sin(np.pi * xx * 80) * np.sin(np.pi * yy * 80)) + 1) / 2
wv_h = over * np.abs(np.sin(np.pi * xx * 80)) + (1 - over) * np.abs(np.sin(np.pi * yy * 80))
wear = ss(0.55, 0.8, noise(6, 4, 11))
L.append(layer(wv_h * 0.0005 + noise(8, 3, 12) * 0.004, 0.16, 0.42 + wv_h * 0.14 + wear * 0.08 + (noise(64, 2, 13) - 0.5) * 0.1, 0.45 + wv_h * 0.1))
# 3 WEBBING: ribbed nylon tape, a stitch line now and then. 0.10 m
rib = np.abs(np.sin(np.pi * yy * 40)); fine = np.abs(np.sin(np.pi * (xx * 60 + yy * 20)))
st = (np.abs(((yy * 4) % 1) - 0.5) < 0.03) & (((xx * 24) % 1) < 0.62)
L.append(layer(rib * 0.0005 + fine * 0.00018 + blur(st.astype(np.float32), 0.8) * 0.0005, 0.10, 0.42 + rib * 0.12 + fine * 0.05 + st * 0.18, 0.48 + rib * 0.08))
# 4 SKIN: pores, fine crossing lines, blotchy tone. 0.09 m
d1, d2, v = cells(70, 21); pores = 1 - ss(0.0, 0.32, d1)
e1, e2, _ = cells(34, 22); lines = 1 - ss(0.0, 0.14, e2 - e1)
blot = noise(6, 4, 23)
L.append(layer(-pores * 0.00022 - lines * 0.00016 + noise(30, 3, 24) * 0.0005, 0.09, 0.5 + (blot - 0.5) * 0.18 - pores * 0.07 - lines * 0.03, 0.5 + (noise(20, 3, 25) - 0.5) * 0.35 - pores * 0.12))
# 5 METAL: brushed, worn to bright on scuffs, scratches. 0.25 m
br = noise(8, 4, 31, 160); scr = np.zeros((N, N), np.float32); r = np.random.default_rng(32)
for _ in range(90):
    x, y, a, ln = r.random() * N, r.random() * N, r.normal(0.5, 0.5), r.integers(20, 130)
    t = np.arange(ln); scr[((y + np.sin(a) * t).astype(int)) % N, ((x + np.cos(a) * t).astype(int)) % N] = r.uniform(0.3, 1)
wm = ss(0.6, 0.78, noise(7, 5, 33))
L.append(layer(br * 0.0003 - scr * 0.0002, 0.25, 0.46 + scr * 0.25 + wm * 0.12 + (br - 0.5) * 0.1, 0.45 + wm * 0.25 + scr * 0.2 + (br - 0.5) * 0.2))
# 6 LEATHER: pebbled grain with creases, for boots and gloves. 0.12 m
d1, d2, v = cells(48, 41); gr = ss(0.02, 0.3, d2 - d1); cr = 1 - ss(0, 0.05, np.abs(noise(6, 4, 42) - 0.5))
L.append(layer(gr * 0.0005 - cr * 0.0009, 0.12, 0.42 + gr * 0.1 - cr * 0.1 + (noise(5, 4, 43) - 0.5) * 0.25, 0.46 + gr * 0.08 + (noise(9, 3, 44) - 0.5) * 0.2))
# 7 SCALES: rough overlapping reptile scales, keeled, each pitted and tinted a little differently. 0.34 m
rng = np.random.default_rng(2351); COLS, ROWS = 14, 16
jit = (rng.random((ROWS, COLS, 2)) - 0.5) * 0.32; tint = rng.random((ROWS, COLS)); size = 0.85 + rng.random((ROWS, COLS)) * 0.3
gy = yy * ROWS; gx = xx * COLS; ri = np.floor(gy).astype(int)
d1 = np.full((N, N), 9.0); d2 = d1.copy(); ody = np.zeros((N, N)); odx = ody.copy(); ot = ody.copy()
for di in (-1, 0, 1, 2):
    rr = ri + di; rw = rr % ROWS; off = (rw & 1) * 0.5; ci = np.floor(gx - off).astype(int)
    for dj in (-1, 0, 1):
        c = ci + dj; cw = c % COLS
        dy = gy - (rr + 0.5 + jit[rw, cw, 0]); dx = gx - (c + 0.5 + off + jit[rw, cw, 1])
        d = np.hypot(dx, np.where(dy > 0, dy / 1.25, dy / 0.8)) / size[rw, cw]; m = d < d1
        d2 = np.where(m, d1, np.minimum(d2, d)); ody = np.where(m, dy, ody); odx = np.where(m, dx, odx); ot = np.where(m, tint[rw, cw], ot); d1 = np.where(m, d, d1)
edge = np.clip((d2 - d1) * 4.5, 0, 1); dome = np.clip(1 - d1 * 0.95, 0, 1) ** 0.7; shin = np.clip(0.55 + ody * 0.55, 0, 1)
keel = np.exp(-(odx / 0.09) ** 2) * np.clip(dome * 1.4, 0, 1); grit = noise(48, 3, 7); lines = noise(60, 2, 52, 20)
L.append(layer((dome * 0.55 * shin + edge ** 0.5 * 0.45 + keel * 0.18) * 0.0075 + grit * 0.0012 + lines * 0.0006, 0.34,
    0.18 + 0.34 * edge ** 0.6 * (0.6 + 0.4 * dome) + keel * 0.06 + (ot - 0.5) * 0.13 + (noise(3, 4, 8) - 0.5) * 0.2 + (grit - 0.5) * 0.08, 0.35 + dome * 0.25 + keel * 0.12 - (grit - 0.5) * 0.3))
# 8 PLATES: broad smooth belly scutes, cracked and lined. 0.40 m
row = (yy * 8) % 1; pl = ss(0.0, 0.12, row) * (1 - ss(0.86, 1.0, row)); d1, d2, v = cells(16, 61, 0.35); ck = 1 - ss(0.0, 0.05, d2 - d1)
L.append(layer(pl * 0.004 - ck * 0.0009 + noise(24, 3, 62, 90) * 0.0011, 0.40, 0.26 + pl * 0.24 - ck * 0.08 + (noise(5, 4, 63) - 0.5) * 0.2, 0.42 + pl * 0.15))
# 9 HIDE: grey skin: soft folds, fine wrinkles, mottling and faint veins. 0.30 m
wr = 1 - ss(0, 0.045, np.abs(noise(9, 4, 71, 16) - 0.5)); vn = 1 - ss(0, 0.018, np.abs(blur(noise(3, 3, 72), 2) - 0.5)); d1, d2, v = cells(60, 73); pb = ss(0.02, 0.35, d2 - d1)
mt = noise(5, 5, 74)
L.append(layer(-wr * 0.0011 + pb * 0.00035 + blur(vn, 2) * 0.0016 + noise(16, 3, 75) * 0.002, 0.30, 0.5 + (mt - 0.5) * 0.34 - wr * 0.06 - vn * 0.05 + (pb - 0.5) * 0.05, 0.5 + (noise(12, 3, 76) - 0.5) * 0.35 - wr * 0.1))
# 10 CHITIN: hard shell: pinprick pits in rows, growth lines, small tubercles, mottled sheen. 0.22 m
d1, d2, v = cells(44, 81, 0.3); pit = 1 - ss(0.08, 0.24, d1); gl = noise(4, 3, 82, 40); tb = 1 - ss(0.0, 0.3, cells(11, 83, 0.45)[0])
L.append(layer(-pit * 0.0006 + gl * 0.0016 + tb * 0.0016, 0.22, 0.48 + (noise(4, 5, 84) - 0.5) * 0.4 - pit * 0.12 + tb * 0.12 + (gl - 0.5) * 0.12, 0.5 + (noise(7, 4, 85) - 0.5) * 0.3 - pit * 0.25))
# 11 STRAND: hair and silk: threads running down v. 0.12 m
s1 = noise(120, 2, 91, 3); s2 = noise(28, 2, 92, 2)
L.append(layer(s1 * 0.0009 + s2 * 0.0022, 0.12, 0.34 + s1 * 0.2 + s2 * 0.14, 0.42 + s1 * 0.2))

W = np.zeros((N * 3, N * 4, 4), np.uint8)
for i, l in enumerate(L):
    # shades average to the part's own colour, whatever the pattern
    b = l[..., 2].astype(np.float32); l[..., 2] = np.clip(b + 127.5 - b.mean(), 0, 255).astype(np.uint8)
    W[i // 4 * N:(i // 4 + 1) * N, i % 4 * N:(i % 4 + 1) * N] = l
Image.fromarray(W, 'RGBA').save(os.path.join(OUT, 'people_detail.png'))
if len(sys.argv) > 1:
    lit = (0.35 + 0.65 * np.clip(0.75 - (W[..., 0] / 127.5 - 1) * SLOPE * 0.6 - (W[..., 1] / 127.5 - 1) * SLOPE * 0.6, 0, 1.6)) * W[..., 2]
    Image.fromarray(np.clip(lit * 1.2, 0, 255).astype(np.uint8)).save(sys.argv[1])
print('people detail', W.shape, os.path.getsize(os.path.join(OUT, 'people_detail.png')) // 1024, 'KB')
