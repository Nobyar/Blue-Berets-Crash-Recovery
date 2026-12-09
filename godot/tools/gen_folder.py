"""The cover of a red classified file folder for the main-menu desk (scripts/menu_room.gd): pressboard red with a
little grain, a white label on the tab edge, a black-bordered CLASSIFIED stamp and a TOP SECRET band.
Writes godot/textures/folder_red.png. Run: python3 godot/tools/gen_folder.py"""
import numpy as np, os
from PIL import Image, ImageDraw, ImageFont
OUT = os.path.join(os.path.dirname(__file__), '..', 'textures', 'folder_red.png')
W, H = 480, 620                       # 0.235 m x 0.305 m folder, ~2 px per mm
BOLD = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
MONO = '/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf'
rng = np.random.default_rng(7)

# pressboard: deep red with fibre grain and slightly darker, worn edges
base = np.array([150, 22, 26], float)
grain = rng.normal(0, 1, (H, W)) * 6 + np.repeat(rng.normal(0, 1, (H, 1)) * 4, W, 1)
yy, xx = np.mgrid[0:H, 0:W]
edge = np.minimum(np.minimum(xx, W - 1 - xx), np.minimum(yy, H - 1 - yy))
wear = np.clip(1 - edge / 18.0, 0, 1) * 22
img = np.clip(base[None, None, :] + grain[..., None] - wear[..., None] * np.array([1.0, 0.3, 0.3]), 0, 255).astype(np.uint8)
im = Image.fromarray(img, 'RGB')
d = ImageDraw.Draw(im)

# file label near the top
d.rectangle([40, 34, 300, 92], fill=(232, 228, 214), outline=(70, 60, 55), width=2)
fm = ImageFont.truetype(MONO, 20)
d.text((52, 40), 'SKYWATCH / SPS', font=fm, fill=(30, 30, 34))
d.text((52, 64), 'FILE 77-0412', font=fm, fill=(30, 30, 34))

# TOP SECRET band across the middle
d.rectangle([0, 250, W, 300], fill=(20, 20, 22))
fb = ImageFont.truetype(BOLD, 34)
t = 'TOP SECRET'
w = d.textlength(t, font=fb)
d.text(((W - w) / 2, 255), t, font=fb, fill=(240, 236, 226))

# the CLASSIFIED stamp, slightly rotated, a little faded
st = Image.new('RGBA', (400, 110), (0, 0, 0, 0))
sd = ImageDraw.Draw(st)
sd.rectangle([4, 4, 395, 105], outline=(245, 240, 230, 235), width=7)
fs = ImageFont.truetype(BOLD, 58)
w = sd.textlength('CLASSIFIED', font=fs)
sd.text(((400 - w) / 2, 18), 'CLASSIFIED', font=fs, fill=(245, 240, 230, 235))
a = np.array(st)
a[..., 3] = (a[..., 3] * np.clip(rng.normal(0.85, 0.18, a.shape[:2]), 0, 1)).astype(np.uint8)
st = Image.fromarray(a).rotate(-8, expand=True, resample=Image.BICUBIC)
im.paste(st, ((W - st.width) // 2, 390), st)

# small handling line at the foot
fh = ImageFont.truetype(MONO, 16)
t = 'EYES ONLY - DO NOT REMOVE FROM OPS'
w = d.textlength(t, font=fh)
d.text(((W - w) / 2, H - 46), t, font=fh, fill=(235, 215, 205))

im.save(OUT, optimize=True)
print('wrote', OUT, im.size)
