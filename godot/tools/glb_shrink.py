"""Shrinks exported .glb files in place: opaque PNG textures become JPEG (quality 88), anything over 1024 px is halved.
Run after the bake_*.mjs exporters: python3 godot/tools/glb_shrink.py godot/models/*.glb"""
import io, json, struct, sys
from PIL import Image


def shrink(path):
    b = open(path, 'rb').read()
    jl = struct.unpack('<I', b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    bin_off = 20 + jl + 8
    binb = b[bin_off:bin_off + struct.unpack('<I', b[20 + jl:24 + jl])[0]]
    views = j['bufferViews']
    new_img = {}
    for im in j.get('images', []):
        v = views[im['bufferView']]
        raw = binb[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
        pic = Image.open(io.BytesIO(raw))
        opaque = pic.mode in ('RGB', 'L') or (pic.mode in ('RGBA', 'LA') and pic.getchannel('A').getextrema()[0] == 255)
        while max(pic.size) > 1024: pic = pic.resize((pic.size[0] // 2, pic.size[1] // 2), Image.LANCZOS)
        out = io.BytesIO()
        if opaque:
            pic.convert('RGB').save(out, 'JPEG', quality=88); im['mimeType'] = 'image/jpeg'
        else:
            pic.save(out, 'PNG', optimize=True)
        if len(out.getvalue()) < len(raw): new_img[im['bufferView']] = out.getvalue()
    # rebuild the binary chunk with every view re-packed (4-byte aligned)
    chunks, off = [], 0
    for i, v in enumerate(views):
        data = new_img.get(i, binb[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']])
        pad = (-off) % 4
        if pad: chunks.append(b'\0' * pad); off += pad
        v['byteOffset'] = off; v['byteLength'] = len(data); v['buffer'] = 0
        chunks.append(data); off += len(data)
    nb = b''.join(chunks); nb += b'\0' * ((-len(nb)) % 4)
    j['buffers'] = [{'byteLength': len(nb)}]
    js = json.dumps(j, separators=(',', ':')).encode(); js += b' ' * ((-len(js)) % 4)
    total = 12 + 8 + len(js) + 8 + len(nb)
    out = struct.pack('<III', 0x46546C67, 2, total) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(nb), 0x004E4942) + nb
    open(path, 'wb').write(out)
    print(path, len(b) // 1024, '->', len(out) // 1024, 'KB')


for p in sys.argv[1:]: shrink(p)
