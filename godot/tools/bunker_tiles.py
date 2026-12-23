"""The wall, floor and ceiling tiles of the four bunkers (2.7 m to a tile, 1024 px, seamless). The rooms are drawn with
baked light and no lights of their own, so the relief is shaded into the picture as if lit from the ceiling.
Used by build_bunker.py; run it alone to look at them: python3 godot/tools/bunker_tiles.py outdir"""
import sys
import numpy as np
from PIL import Image
import gen_hulls as gh
from gen_hulls import Skin, noise, sm, S
hexc = lambda h: np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], 'f4') / 255
BUNK = {
    'desert': dict(name='SHELTER 3 · MESA RIDGE', wall=('#b6a78b', '#8d7e66'), floor='#77705f', accent='#c8742a', blanket='#6b6a45', style='concrete', step='#857e70', metal='#6b7164', ceil='#9d9482'),
    'antarctic': dict(name='ICECUBE ANNEX · VAULT B', wall=('#dde4e8', '#e8762c'), floor='#525b66', accent='#e8641c', blanket='#b8451f', style='panel', step='#646b72', metal='#8e9aa2', ceil='#cfd6da'),
    'jungle': dict(name='POSTO 9 · ABRIGO', wall=('#8e9b84', '#5f6f58'), floor='#50554a', accent='#d6c53a', blanket='#3f5a3a', style='damp', step='#62665c', metal='#6b7164', ceil='#9d9482'),
    'tundra': dict(name='OBJEKT 7 · UBEZHISHCHE', wall=('#d6d3c0', '#5c7a66'), floor='#786d5f', accent='#b32a22', blanket='#5a6470', style='soviet', step='#7c756a', metal='#5e7166', ceil='#cfcbb8')}
M = S / 2.7   # pixels a metre
Y, X = np.mgrid[0:S, 0:S].astype('f4')

def tone(s, seed, big, fine):
    s.C *= (1 - big + 2 * big * noise(4, seed))[..., None] * (1 - fine + 2 * fine * noise(40, seed + 1, octaves=5))[..., None]
def pits(s, n, lo=2, hi=9, d=0.5):
    for _ in range(n): x, y = s.r.uniform(0, S, 2); s.disc(x, y, lo + (hi - lo) * s.r.random() ** 6, -d, 0.84)
def cracks(s, n, L=500, col=None):
    for _ in range(n):
        x, y = s.r.uniform(0, S, 2); a = s.r.uniform(0, 6.3); P = [(x, y)]
        for _ in range(int(s.r.uniform(0.4, 1) * L / 25)): a += s.r.normal(0, 0.35); x += np.cos(a) * 25; y += np.sin(a) * 25; P.append((x, y))
        s.line(P, 0.9, 0.35, 0.55, col=col)
def drips(s, n, dark, tint, top=0.7):
    """Soft stains running down from a point, fading out."""
    for _ in range(n):
        x, y = s.r.uniform(0, S), s.r.uniform(0, S * top); w = s.r.uniform(8, 46); L = s.r.uniform(200, 900); W, gx, gy = s.win(x - w * 2, y, w * 4, L); t = (gy + L / 2) / L
        wob = np.interp(t[:, 0], np.linspace(0, 1, 9), s.r.normal(0, w * 0.25, 9))[:, None]; k = np.exp(-((gx + wob) / (w * (0.5 + 0.6 * t))) ** 2) * sm(0, 0.04, t) * (1 - t) ** 1.4 * dark * s.r.uniform(0.4, 1)
        s.C[W] *= 1 - k[..., None] * (1 - np.array(tint, 'f4'))
def finish(s, relief):
    """Light the relief from above, scale down, return 1024 px sRGB."""
    H = s.H; d = (np.roll(H, 1, 0) - np.roll(H, -1, 0)) + 0.35 * (np.roll(H, 1, 1) - np.roll(H, -1, 1)); c = s.C * np.clip(1 - relief * d, 0.45, 1.6)[..., None]
    return np.clip(c.reshape(S // 2, 2, S // 2, 2, 3).mean((1, 3)), 0, 1)
def base(seed, col): s = Skin(seed); s.C[:] = hexc(col); return s

def wall(cfg, seed):
    st = cfg['style']; s = base(seed, cfg['wall'][0]); y = Y / S
    if st in ('concrete', 'damp'):
        for i in range(3):   # shuttering panels, each cast a shade different
            for k in range(2):
                a = (slice(i * S // 3, (i + 1) * S // 3), slice(k * S // 2, (k + 1) * S // 2)); s.C[a] *= s.r.uniform(0.95, 1.04); s.H[a] += s.r.uniform(-0.15, 0.15)
        s.H += 0.35 * (noise(64, seed + 9, octaves=4) - 0.5); tone(s, seed, 0.10, 0.09); pits(s, 1300, 1.5, 6, 0.4)
        for q in (S / 3, 2 * S / 3): s.line([(0, q), (S, q)], 2.5, 0.8, 0.62)
        for q in (0, S / 2): s.line([(q, 0), (q, S)], 2.5, 0.8, 0.62)
        for x in (0.12, 0.38, 0.62, 0.88):   # tie-rod holes, plugged
            for v in (1 / 6, 1 / 2, 5 / 6): s.disc(x * S, v * S, 17, -0.9, 0.62); s.disc(x * S, v * S, 9, 0.3, 1.15)
        cracks(s, 5); drips(s, 26, 0.38, (0.55, 0.45, 0.34))
        if st == 'damp':
            g = sm(0.42, 0.75, noise(5, seed + 20) * 0.6 + noise(24, seed + 21) * 0.3 + 0.28 * y ** 2); s.C += (np.array([0.20, 0.27, 0.15], 'f4') - s.C) * (0.62 * g)[..., None]
            p = sm(0.60, 0.63, noise(7, seed + 22, octaves=6)); s.C *= (1 - 0.13 * p)[..., None]; s.H -= 0.8 * p   # paint let go
    elif st == 'panel':
        tone(s, seed, 0.025, 0.02); q = (y > 0.60) & (y < 0.655); s.C[q] = hexc(cfg['wall'][1]) * (0.94 + 0.1 * noise(30, seed + 3)[q])[..., None]
        for x in (0, S / 2): s.line([(x, 0), (x, S)], 5, 1.0, 0.5); s.line([(x + 14, 0), (x + 14, S)], 1.2, -0.5, 1.03); s.line([(x - 14, 0), (x - 14, S)], 1.2, -0.5, 1.03)
        for v in (0.0, 0.93): s.line([(0, v * S), (S, v * S)], 3, 0.8, 0.6)
        for x in (34, S / 2 - 34, S / 2 + 34, S - 34):
            for v in np.arange(0.04, 0.92, 0.085): s.disc(x, v * S, 9, 0.8, 0.9); s.disc(x, v * S, 9, 0, 0.8, ring=True)
        s.H += 0.04 * noise(256, seed + 5, octaves=2); drips(s, 9, 0.16, (0.6, 0.55, 0.5)); s.scratches(26, 0.9)
    else:   # soviet: distemper over gloss dado
        s.H += 0.30 * noise(90, seed + 9, octaves=4); tone(s, seed, 0.05, 0.05); low = sm(0.5585, 0.5615, y); s.C += (hexc(cfg['wall'][1]) * (0.93 + 0.14 * noise(9, seed + 4))[..., None] - s.C) * low[..., None]; s.H += low * 0.4
        q = (y > 0.553) & (y < 0.5615); s.C[q] = hexc('#5a2a22'); n = noise(16, seed + 6, octaves=6); chip = sm(0.70, 0.71, n + 0.10 * sm(0.6, 1, y)) * low; s.C += (np.array([0.70, 0.67, 0.60], 'f4') - s.C) * chip[..., None]; s.H -= 1.2 * chip
        cracks(s, 9, 700); drips(s, 14, 0.26, (0.5, 0.42, 0.3))
    s.C *= (1 - 0.42 * sm(0.93, 1.0, y) ** 1.5 - 0.05 * sm(0.55, 0.95, y))[..., None]   # mop line and scuffs along the floor
    for _ in range(26): x, v = s.r.uniform(0, S), S * s.r.uniform(0.78, 0.97); L = s.r.uniform(20, 120); s.line([(x, v), (x + L * 0.5, v - s.r.uniform(-8, 8)), (x + L, v + s.r.uniform(-14, 14))], 1.5, 0.0, 0.62)
    return finish(s, 0.42)

def floor(cfg, seed):
    st = cfg['style']; s = base(seed, cfg['floor'])
    if st == 'soviet':
        n = 8; q = S / n
        for j in range(n):
            for i in range(n):
                a = (slice(int(j * q), int((j + 1) * q)), slice(int(i * q), int((i + 1) * q))); s.C[a] *= (0.70 if (i + j) % 2 else 1.28) * s.r.uniform(0.93, 1.07); s.H[a] += s.r.uniform(-0.12, 0.12)
        for i in range(n): s.line([(0, i * q), (S, i * q)], 3.5, 0.6, 0.45); s.line([(i * q, 0), (i * q, S)], 3.5, 0.6, 0.45)
        s.C *= (0.93 + 0.14 * noise(70, seed + 3, octaves=4))[..., None]; cracks(s, 5, 300)
    elif st == 'panel':   # studded rubber
        q = S / 26; x, y = (X % q) - q / 2, (Y % q) - q / 2; d = np.hypot(x, y) / q; s.H += 1.5 * sm(0.34, 0.26, d); s.C *= (0.86 + 0.20 * sm(0.34, 0.26, d))[..., None]; s.C *= (0.95 + 0.1 * noise(200, seed, octaves=2))[..., None]
    elif st == 'damp':   # chequer plate
        q = S / 24; u, v = (X + Y) / q, (X - Y) / q; k = (np.floor(u) + np.floor(v)) % 2; a, b = u % 1 - 0.5, v % 1 - 0.5; a, b = np.where(k, a, b), np.where(k, b, a); e = np.hypot(a / 0.42, b / 0.13); s.H += 1.4 * sm(1.1, 0.7, e); s.C *= (0.88 + 0.30 * sm(1.1, 0.7, e))[..., None]
        g = sm(0.5, 0.72, noise(5, seed + 8) * 0.6 + noise(30, seed + 9) * 0.4); s.C += (np.array([0.30, 0.20, 0.12], 'f4') - s.C) * (0.5 * g)[..., None]
    else:
        for i in range(2):
            for k in range(2): s.C[i * S // 2:(i + 1) * S // 2, k * S // 2:(k + 1) * S // 2] *= s.r.uniform(0.94, 1.05)
        s.H += 0.18 * noise(80, seed + 9); pits(s, 500, 1.5, 5, 0.35); cracks(s, 7, 700)
        for v in (0, S / 2): s.line([(0, v), (S, v)], 4, 0.9, 0.5); s.line([(v, 0), (v, S)], 4, 0.9, 0.5)
        for _ in range(60): x, y = s.r.uniform(0, S, 2); r = s.r.uniform(90, 330); a = s.r.uniform(0, 6.3); s.line([(x + r * np.cos(a + t), y + r * np.sin(a + t)) for t in np.linspace(0, 1.1, 14)], 1.2, 0.03, 1.05)
    tone(s, seed + 40, 0.10, 0.06); g = sm(0.55, 0.8, noise(6, seed + 50)); s.C *= (1 - 0.22 * g)[..., None]; s.scratches(70, 1.12)
    for _ in range(14): x, y = s.r.uniform(0, S, 2); s.disc(x, y, s.r.uniform(4, 14), 0, s.r.uniform(0.75, 0.9))
    return finish(s, 0.30)

def ceil(cfg, seed):
    s = base(seed, cfg['ceil']); st = cfg['style']
    if st == 'panel':
        for v in (0, S / 2): s.line([(0, v), (S, v)], 6, 1.2, 0.5); s.line([(v, 0), (v, S)], 6, 1.2, 0.5)
        tone(s, seed, 0.03, 0.02)
    elif st == 'soviet': s.H += 0.25 * noise(100, seed); tone(s, seed, 0.06, 0.05); cracks(s, 8, 900); drips(s, 0, 0, (1, 1, 1))
    else:
        for i in range(9): a = slice(i * S // 9, (i + 1) * S // 9); s.C[a] *= s.r.uniform(0.93, 1.05); s.H[a] += s.r.uniform(-0.35, 0.35); s.line([(0, i * S / 9), (S, i * S / 9)], 1.8, 0.7, 0.6)
        g = noise(8, seed + 3)[:, :1]; s.C *= (0.97 + 0.06 * noise(8, seed + 4))[..., None]; s.H += 0.25 * np.tile(noise(180, seed + 5, octaves=2)[:, :1], (1, S)); pits(s, 500, 2, 7)
    r = sm(0.62, 0.8, noise(4, seed + 60)); ring_ = np.exp(-((noise(4, seed + 60) - 0.62) / 0.012) ** 2); s.C *= (1 - 0.05 * r - 0.06 * ring_)[..., None] * np.array([1, 1, 1], 'f4')   # old leaks, darker at the tide line
    return finish(s, 0.35)

def tiles(m, seed):
    c = BUNK[m]; return {'wall': wall(c, seed), 'floor': floor(c, seed + 100), 'ceil': ceil(c, seed + 200)}
if __name__ == '__main__':
    import os
    os.makedirs(sys.argv[1], exist_ok=True); rows = []
    for m in (sys.argv[2:] or BUNK): t = tiles(m, 3); rows.append(np.concatenate([t[k] for k in ('wall', 'floor', 'ceil')], 1))
    Image.fromarray((np.concatenate(rows, 0) * 255).astype('u1')).resize((1536, 512 * len(rows)), 1).save(sys.argv[1] + '/tiles.png')
