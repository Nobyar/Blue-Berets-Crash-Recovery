"""Packs the loading-screen craft frames (main.gd --loader-sprites) into one sprite sheet per species for web/shell.html.
python3 tools/loader_sheets.py /tmp/ls web/loader   ->  web/loader/ufo_<species>.webp + ufo.json (cell size, frame count)
Every frame of a species is cropped to the same box (the union of what any heading covers), so the craft doesn't jump."""
import sys, os, glob, json
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
CELL_W, COLS = 256, 8
meta = {}
os.makedirs(out, exist_ok=True)
for sp in ['grey', 'insectoid', 'reptilian', 'nordic']:
    fr = [Image.open(p).convert('RGBA') for p in sorted(glob.glob(f'{src}/{sp}_*.png'))]
    box = None
    for im in fr:
        b = im.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox()
        box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    pad = 6
    box = (max(0, box[0] - pad), max(0, box[1] - pad), box[2] + pad, box[3] + pad)
    w, h = box[2] - box[0], box[3] - box[1]
    ch = round(CELL_W * h / w)
    rows = (len(fr) + COLS - 1) // COLS
    sheet = Image.new('RGBA', (CELL_W * COLS, ch * rows), (0, 0, 0, 0))
    for i, im in enumerate(fr):
        sheet.paste(im.crop(box).resize((CELL_W, ch), Image.LANCZOS), ((i % COLS) * CELL_W, (i // COLS) * ch))
    p = f'{out}/ufo_{sp}.webp'
    sheet.save(p, 'WEBP', quality=84, method=6)
    meta[sp] = {'w': CELL_W, 'h': ch, 'n': len(fr), 'cols': COLS}
    print(sp, sheet.size, os.path.getsize(p) // 1024, 'KB')
json.dump(meta, open(f'{out}/ufo.json', 'w'))
