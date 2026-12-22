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

ALL = {f.__name__: f for f in (paint, steel, rubber, canvas, plastic)}
for k in (sys.argv[1:] or ALL): ALL[k]()
