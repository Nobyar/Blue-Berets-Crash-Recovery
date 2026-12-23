"""Shared tileable surface textures for the built objects (vehicles, camp, buildings, craft fittings): one pair per class,
textures/srf_<class>.png (RGB = albedo detail, multiplied by the model's vertex colour; A = roughness) and
textures/srf_<class>_n.png (normal). scripts/surf.gd makes the materials. Run: python3 godot/tools/gen_surfaces.py [class...]"""
import numpy as np, os, sys
from PIL import Image, ImageDraw, ImageFilter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'textures')
N = 512
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / N

def noise(freq, octaves=4, seed=0, fy=None):
    """Tileable value noise, 0..1. freq cells across, fy cells down (default the same)."""
    r = np.random.default_rng(seed); fy = fy or freq; acc = 0; tot = 0; amp = 1.0
    for o in range(octaves):
        a, b = min(fy * 2 ** o, N), min(freq * 2 ** o, N)
        g = r.random((a, b)).astype(np.float32)
        u = np.arange(N) * a / N; i = u.astype(int); t = (u - i); t = (t * t * (3 - 2 * t))[:, None]; j = (i + 1) % a
        v = np.arange(N) * b / N; k = v.astype(int); s = (v - k); s = (s * s * (3 - 2 * s))[None, :]; l = (k + 1) % b
        acc = acc + amp * ((g[i][:, k] * (1 - s) + g[i][:, l] * s) * (1 - t) + (g[j][:, k] * (1 - s) + g[j][:, l] * s) * t)
        tot += amp; amp *= 0.5
    return acc / tot

def ramp(x, a, b): return np.clip((x - a) / (b - a), 0, 1)

def blur(a, r):
    """Gaussian blur that wraps round the tile's edges."""
    p = int(r * 3) + 1
    q = np.pad(a, p, mode='wrap')
    im = Image.fromarray(np.clip(q * 255, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))
    return np.asarray(im, np.float32)[p:-p, p:-p] / 255

def strokes(n, lo, hi, seed, width=1, ang=None, spread=np.pi):
    """n scratches as a 0..1 mask, wrapped, drawn at twice the size for clean lines."""
    r = np.random.default_rng(seed); S = N * 2; im = Image.new('L', (S, S), 0); d = ImageDraw.Draw(im)
    for _ in range(n):
        x, y = r.random(2) * S; a = (ang if ang is not None else 0) + (r.random() - 0.5) * spread; L = (lo + (hi - lo) * r.random() ** 2) * S
        bend = (r.random() - 0.5) * 0.3; v = int(90 + 165 * r.random()); pts = []
        for k in range(7): pts.append((x, y)); x += np.cos(a) * L / 6; y += np.sin(a) * L / 6; a += bend / 6
        for ox in (-S, 0, S):
            for oy in (-S, 0, S): d.line([(p + ox, q + oy) for p, q in pts], fill=v, width=width)
    return np.asarray(im.resize((N, N), Image.BOX), np.float32) / 255

def save(name, alb, rough, h, strength, mean=None):
    """alb: 0..1 linear grey or RGB (its average is brought to MEAN, which surf.gd divides out), h: height for the normal."""
    if alb.ndim == 2: alb = np.repeat(alb[..., None], 3, -1)
    alb = np.clip(alb * (MEAN / alb.mean()), 0, 1)
    srgb = np.where(alb <= 0.0031308, alb * 12.92, 1.055 * np.power(np.maximum(alb, 1e-6), 1 / 2.4) - 0.055)
    a = np.concatenate([srgb, np.clip(rough, 0, 1)[..., None]], -1)
    Image.fromarray((a * 255 + 0.5).astype(np.uint8), 'RGBA').save(f'{OUT}/srf_{name}.png')
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    l = np.sqrt(dx * dx + dy * dy + 1)
    Image.fromarray(((np.stack([-dx / l, dy / l, 1 / l], -1) * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8), 'RGB').save(f'{OUT}/srf_{name}_n.png')
    print(name, 'albedo mean %.3f  rough %.2f' % (alb.mean(), rough.mean()))

MEAN = 0.42   # linear average of every albedo tile (Surf.MEAN)

def paint():
    # sprayed military paint: faint orange peel, sun-faded blotches, dust film, hairline scratches, chips to bare metal
    peel = noise(90, 2, 1); blot = noise(3, 5, 2); dust = ramp(noise(4, 6, 3), 0.42, 0.72)
    cn = noise(26, 4, 4); area = ramp(noise(5, 3, 5), 0.5, 0.75)
    chip = ramp(cn + area * 0.14, 0.80, 0.82); rim = np.clip(blur(chip, 1.6) * 1.6 - chip, 0, 1)
    scr = strokes(150, 0.01, 0.16, 6); deep = strokes(14, 0.04, 0.22, 7, 2)
    a = 0.40 + 0.10 * (blot - 0.5) + 0.02 * (peel - 0.5) + 0.12 * dust + 0.12 * scr + 0.30 * deep
    a = a * (1 - rim * 0.45) * (1 - chip) + chip * (0.62 + 0.3 * noise(60, 2, 8))
    r = 0.44 + 0.10 * (blot - 0.5) + 0.34 * dust + 0.05 * (peel - 0.5) + 0.12 * scr - 0.12 * chip
    save('paint', a, r, peel * 0.05 + blot * 0.8 - chip * 0.12 - deep * 0.06 - scr * 0.02, 3.2)

def steel():
    # bare / parkerised metal: brushed grain, handling polish, stains and pits
    grain = noise(2, 3, 11, 200) * 0.6 + noise(8, 2, 12, 256) * 0.4; blot = noise(4, 5, 13); pit = ramp(noise(70, 3, 14), 0.72, 0.8)
    scr = strokes(220, 0.01, 0.2, 15); stain = ramp(noise(5, 6, 16), 0.52, 0.75)
    a = 0.42 + 0.12 * (grain - 0.5) + 0.14 * (blot - 0.5) + 0.16 * scr - 0.16 * stain - 0.2 * pit
    r = 0.40 + 0.18 * (grain - 0.5) + 0.22 * (blot - 0.5) + 0.28 * stain - 0.08 * scr + 0.2 * pit
    save('steel', a, r, grain * 0.05 - scr * 0.04 - pit * 0.12 + blot * 0.3, 3.0)

def rubber():
    # tyre / mat rubber: matt, fine grain, dust ground into it, small nicks
    g = noise(120, 2, 21); blot = noise(6, 5, 22); dust = ramp(noise(7, 6, 23), 0.4, 0.8); nick = strokes(120, 0.004, 0.03, 24, 2)
    save('rubber', 0.3 + 0.12 * (g - 0.5) + 0.3 * dust + 0.1 * blot + 0.12 * nick, 0.86 + 0.1 * (g - 0.5) + 0.06 * dust, g * 0.12 + blot * 0.3 - nick * 0.1, 3.0)

def canvas():
    # heavy woven cloth: over-under weave, slubs, creases, faded folds
    k = 64; u, v = xx * k, yy * k; over = ((u.astype(int) + v.astype(int)) % 2).astype(np.float32)
    warp = np.sin(np.pi * (u % 1)) ** 0.7; weft = np.sin(np.pi * (v % 1)) ** 0.7
    w = np.where(over > 0, warp * (0.75 + 0.25 * weft), weft * (0.75 + 0.25 * warp))
    slub = noise(24, 2, 31, 200) * 0.5 + noise(200, 2, 32, 24) * 0.5; crease = np.abs(noise(4, 4, 33) - 0.5) * 2; blot = noise(3, 5, 34)
    cr = 1 - ramp(crease, 0.0, 0.10)
    save('canvas', 0.34 + 0.14 * w + 0.14 * (slub - 0.5) + 0.2 * (blot - 0.5) + 0.07 * cr, 0.9 - 0.06 * w + 0.05 * (blot - 0.5), w * 0.16 + slub * 0.1 + crease * 0.5, 2.6)

def plastic():
    # moulded plastic / vinyl: leather-grain stipple, scuffs
    g = noise(100, 2, 41); g2 = 1 - ramp(np.abs(noise(48, 2, 42) - 0.5) * 2, 0, 0.35); scr = strokes(120, 0.005, 0.1, 43); d = ramp(noise(5, 6, 44), 0.45, 0.8)
    save('plastic', 0.36 + 0.06 * (g - 0.5) - 0.05 * g2 + 0.16 * scr + 0.16 * d, 0.6 + 0.1 * (g - 0.5) + 0.2 * d + 0.08 * scr, g * 0.1 - g2 * 0.12 - scr * 0.03, 3.0)

def concrete():
    # board-formed old concrete: pour lines, tie holes, rain streaks, cracks, spalls
    b = noise(3, 6, 51); g = noise(80, 3, 52); streak = ramp(noise(40, 3, 53, 3), 0.55, 0.85) * ramp(noise(4, 3, 54), 0.4, 0.7)
    c = np.abs(noise(5, 5, 55) - 0.5) * 2; crack = 1 - ramp(c, 0.004, 0.022); crack = crack * ramp(noise(3, 3, 56), 0.48, 0.6)
    spall = ramp(noise(14, 4, 57) + 0.2 * ramp(noise(3, 3, 58), 0.5, 0.8), 0.80, 0.84); lines = np.zeros((N, N), np.float32)
    for k in range(6): lines[k * N // 6:(k * N // 6) + 2] = 1
    holes = np.zeros((N, N), np.float32)
    for cy in (0.25, 0.75):
        for cx in (0.2, 0.7): holes = np.maximum(holes, 1 - ramp(np.hypot(xx - cx, yy - cy), 0.007, 0.011))
    a = 0.42 + 0.18 * (b - 0.5) + 0.10 * (g - 0.5) - 0.13 * streak - 0.2 * crack + 0.06 * spall - 0.06 * lines - 0.25 * holes
    save('concrete', a, 0.88 + 0.08 * (g - 0.5) - 0.05 * streak, g * 0.10 + b * 0.5 - crack * 0.16 - spall * 0.22 - lines * 0.08 - holes * 0.3, 4.0)

def plaster():
    # sun-baked render over block: trowel swirl, stains, hairline cracks, patches fallen off to the block courses
    b = noise(3, 6, 61); tr = noise(18, 3, 62); g = noise(110, 2, 63); c = np.abs(noise(6, 5, 64) - 0.5) * 2; crack = (1 - ramp(c, 0.003, 0.016)) * ramp(noise(3, 3, 65), 0.45, 0.6)
    off = ramp(noise(5, 5, 66), 0.665, 0.68); rim = np.clip(blur(off, 2.0) * 1.8 - off, 0, 1); row = (yy * 12) % 1; col = (xx * 6 + 0.5 * (np.floor(yy * 12) % 2)) % 1
    mortar = np.maximum((np.minimum(row, 1 - row) < 0.05), (np.minimum(col, 1 - col) < 0.025)).astype(np.float32)
    a = 0.44 + 0.2 * (b - 0.5) + 0.06 * (tr - 0.5) + 0.05 * (g - 0.5) - 0.16 * crack - 0.10 * rim; a = a * (1 - off) + off * (0.30 + 0.12 * (g - 0.5) + 0.05 * mortar)
    save('plaster', a, 0.9 + 0.06 * (g - 0.5), g * 0.05 + tr * 0.14 + b * 0.3 - crack * 0.1 - off * (0.16 + 0.10 * mortar), 3.6)

def wood():
    # weathered timber, grain along U: rings, checks, knots, nail stains (boards themselves are modelled)
    w = noise(3, 3, 71) * 0.10; kn = np.zeros((N, N), np.float32); r = np.random.default_rng(72); warp = np.zeros((N, N), np.float32)
    for _ in range(9):
        cx, cy = r.random(2); dx = (xx - cx + 0.5) % 1 - 0.5; dy = (yy - cy + 0.5) % 1 - 0.5; d = np.hypot(dx * 0.45, dy); kn = np.maximum(kn, 1 - ramp(d, 0.008, 0.016)); warp += np.sign(dy) * 0.012 * np.exp(-(d / 0.05) ** 2)
    v = (yy + warp + w * 0.0) % 1; u = np.arange(N); g = noise(4, 4, 73, 128); ln = noise(2, 2, 74, 256); iy = (v * N).astype(int) % N
    g = g[iy, u[None, :]]; ln = ln[iy, u[None, :]]; check = ramp(noise(5, 3, 75, 180)[iy, u[None, :]], 0.74, 0.80); b = noise(3, 5, 76)
    a = 0.42 + 0.30 * (g - 0.5) + 0.16 * (ln - 0.5) + 0.16 * (b - 0.5) - 0.28 * check - 0.22 * kn
    save('wood', a, 0.86 + 0.1 * (b - 0.5), g * 0.22 + ln * 0.08 - check * 0.22 - kn * 0.1, 3.2)

def thatch():
    # straw / palm thatch: overlapping strands running down V
    a = np.zeros((N, N), np.float32) + 0.12; h = np.zeros((N, N), np.float32); r = np.random.default_rng(81)
    im = Image.new('L', (N, N), 40); d = ImageDraw.Draw(im); hm = Image.new('L', (N, N), 0); e = ImageDraw.Draw(hm)
    for k in range(5200):
        x, y = r.random(2) * N; L = 50 + 90 * r.random(); t = (r.random() - 0.5) * 34; c = int(70 + 170 * r.random()); z = int(40 + 215 * k / 5200)
        for ox in (-N, 0, N):
            for oy in (-N, 0, N): d.line((x + ox, y + oy, x + t + ox, y + L + oy), fill=c, width=2); e.line((x + ox, y + oy, x + t + ox, y + L + oy), fill=z, width=2)
    a = np.asarray(im, np.float32) / 255; h = np.asarray(hm, np.float32) / 255
    save('thatch', a ** 1.3 * (0.8 + 0.5 * noise(3, 4, 82)), 0.95 * np.ones((N, N)), h * 0.12 + a * 0.12, 3.0)

def chain():
    # galvanised chain link, 64 mm diamonds: RGB = wire shade, A = coverage (cut-out). A 256 px tile holds 4 x 4 diamonds
    S = 1024; im = Image.new('L', (S, S), 0); d = ImageDraw.Draw(im); sh = Image.new('L', (S, S), 0); e = ImageDraw.Draw(sh); q = S // 4; w = 26
    for k in range(-5, 10):
        for s in (1, -1):
            x0 = k * q; pts = (x0, 0, x0 + s * S, S); d.line(pts, fill=255, width=w); e.line(pts, fill=150 if s > 0 else 205, width=w); e.line((pts[0] - 6, pts[1], pts[2] - 6, pts[3]), fill=235, width=7)
    a = im.resize((256, 256), Image.BOX); c = sh.resize((256, 256), Image.BOX); cov = np.asarray(a, np.float32) / 255; col = np.asarray(c, np.float32) / np.maximum(cov, 0.2)
    col = np.where(cov > 0.05, col, 170); Image.fromarray(np.dstack([np.clip(col, 0, 255)] * 3 + [np.clip(cov * 1.25, 0, 1) * 255]).astype(np.uint8), 'RGBA').save(f'{OUT}/chain_link.png'); print('chain')

ALL = {f.__name__: f for f in (paint, steel, rubber, canvas, plastic, concrete, plaster, wood, thatch, chain)}
for k in (sys.argv[1:] or ALL): ALL[k]()
