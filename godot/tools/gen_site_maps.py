"""Satellite views of the four sites for the DEPLOYING screen: NASA Blue Marble (textures/earth_day.jpg) as seen from
straight above each site, darkened to sit behind text. Writes textures/site_<map>.jpg, 1024 x 576.
Run: python3 godot/tools/gen_site_maps.py (needs pillow, numpy, scipy)"""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates
HERE = os.path.dirname(os.path.abspath(__file__)); TEX = os.path.join(HERE, '..', 'textures')
SITES = {'desert': (-115.8, 37.2), 'antarctic': (62, -80.5), 'jungle': (-63.2, -3.8), 'tundra': (101.5, 61.5)}   # MAPS in core.gd
W, H, SPAN = 1024, 576, 0.42
src = np.asarray(Image.open(os.path.join(TEX, 'earth_day.jpg')).convert('RGB'))
y, x = np.mgrid[0:H, 0:W]
x = (x - W / 2 + 0.5) / (W / 2) * SPAN; y = -(y - H / 2 + 0.5) / (W / 2) * SPAN
z = np.sqrt(np.clip(1 - x * x - y * y, 0, 1))
for k, (lon, lat) in SITES.items():
    p, l = np.radians(lat), np.radians(lon)
    la = np.arcsin(np.clip(z * np.sin(p) + y * np.cos(p), -1, 1)); lo = l + np.arctan2(x, z * np.cos(p) - y * np.sin(p))
    c = [(np.pi / 2 - la) / np.pi * src.shape[0] - 0.5, ((lo + np.pi) / (2 * np.pi) % 1) * src.shape[1] - 0.5]
    im = np.stack([map_coordinates(src[..., i], c, order=3, mode='nearest', output=np.float32) for i in range(3)], -1).clip(0, 255) / 255
    g = im.mean(-1, keepdims=True); im = im * 0.55 + g * 0.45
    if k in ('antarctic', 'tundra'): im = im * 0.72
    im = im * np.array([0.42, 0.56, 0.56]) + np.array([0.008, 0.016, 0.02])
    Image.fromarray((im.clip(0, 1) * 255).astype('uint8')).save(os.path.join(TEX, 'site_%s.jpg' % k), quality=88)
