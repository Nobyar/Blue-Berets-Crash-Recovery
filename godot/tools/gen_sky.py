"""Noise the sky shader is drawn from (all procedural): textures/sky_pack.png, 1024 px, tileable.
R smooth value noise, 128 cells across (aurora, Milky Way) · G cumulus body: billows heaped on a broad pattern ·
B fine billows that eat the cloud edges · A cirrus: fibres combed along x.
Run: python3 godot/tools/gen_sky.py      needs numpy, scipy, pillow"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from gen_ground import Layer, N, SMOOTH, HERE

L = Layer(1947)
g = L.r.random((128, 128)).astype(np.float32)
x = np.arange(N) * 128 / N; i = x.astype(int); f = x - i; f = f * f * (3 - 2 * f)
a = g[i] * (1 - f)[:, None] + g[(i + 1) % 128] * f[:, None]
value = a[:, i] * (1 - f) + a[:, (i + 1) % 128] * f

def billow(cells):     # rounded lumps: 1 at a seed, 0 between seeds
    from scipy.spatial import cKDTree
    p = L.r.random((cells * cells, 2)) * cells
    pts = np.concatenate([p + np.array([i, j]) * cells for i in (-1, 0, 1) for j in (-1, 0, 1)])
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) * (cells / N)
    d, _ = cKDTree(pts).query(np.stack([xx.ravel(), yy.ravel()], 1), workers=-1)
    return np.clip(1 - d.reshape(N, N), 0, 1).astype(np.float32)

rank = lambda a: (np.argsort(np.argsort(a.ravel())).reshape(a.shape) / (a.size - 1)).astype(np.float32)   # flat histogram: coverage = threshold
broad = L.noise(3, 9, 0.7) + 0.30 * L.noise(10, 40, 1.0)
lumps = billow(14) * 0.55 + billow(28) * 0.30 + billow(56) * 0.15
body = rank(broad * 0.30 + (lumps - lumps.mean()) / lumps.std() * 0.17)
body = nd.gaussian_filter(body, 1.4, mode='wrap')
fine = nd.gaussian_filter(billow(40) * 0.62 + billow(84) * 0.38, 1.6, mode='wrap')
fine = np.clip((fine - fine.min()) / (np.ptp(fine)), 0, 1)
c = L.noise(6, 200, 1.1, (np.pi / 2, 0.16)) + 0.5 * L.noise(2, 8, 0.8)
warp = L.noise(2, 5, 1.0) * 9
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
c = nd.map_coordinates(c, [yy + warp, xx], order=1, mode='grid-wrap')
out = np.dstack([value, body, fine, rank(c)])
Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA').save(f'{HERE}/textures/sky_pack.png')
