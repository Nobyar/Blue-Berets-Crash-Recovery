# Builds the GitHub Pages site in docs/ from src/ and the two audio packs. Run from the repo root: python3 build.py
#   docs/index.html      page, styles and a small loader (no game code inline)
#   docs/js/<file>.js    one script per src/0*.js, loaded in order into one shared scope
#   docs/audio/*.mp3|wav one plain audio file per clip, unpacked from audio.json / voices.json
#   docs/audio/sfx.json, docs/audio/voices.json   small manifests: clip -> file, durations, preload list
#   docs/img/            self-hosted imagery (main-menu globe textures)
# Cache-busting: every URL the page loads carries ?v=<content hash>, so a new build never mixes with cached old files; only
# index.html itself has a fixed URL, and a normal reload (or hard refresh) revalidates it.
import glob, os, json, base64, hashlib, shutil
H = lambda b: hashlib.sha1(b).hexdigest()[:10]

# fresh output folders, so files from an older build never linger
for d in ('docs/js', 'docs/audio'): shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
for f in ('docs/audio.json', 'docs/voices.json'):  # the old one-blob packs
    if os.path.exists(f): os.remove(f)

# ---- audio: unpack every base64 clip into its own file ----
assets, nclips, abytes = {}, 0, 0
for src, name, keep in (('audio.json', 'sfx', ('v', 'loops', 'pre', 'dur')), ('voices.json', 'voices', ('v', 'dur'))):
    if not os.path.exists(src): continue
    j = json.load(open(src)); files = {}
    for k, b64 in j['clips'].items():
        b = base64.b64decode(b64); ext = 'wav' if b[:4] == b'RIFF' else 'mp3'
        open(f'docs/audio/{k}.{ext}', 'wb').write(b); files[k] = f'{k}.{ext}?v={H(b)}'; nclips += 1; abytes += len(b)
    m = json.dumps({**{x: j[x] for x in keep if x in j}, 'files': files}, separators=(',', ':')).encode()
    open(f'docs/audio/{name}.json', 'wb').write(m); assets['vo' if name == 'voices' else 'sfx'] = f'audio/{name}.json?v={H(m)}'

# ---- game code: one plain script per src file, strict mode as before (it used to be one inline module) ----
scripts, jsbytes = [], 0
for f in sorted(glob.glob('src/0*.js')):
    b = ('"use strict";\n' + open(f).read() + '\n').encode(); n = os.path.basename(f)
    open('docs/js/' + n, 'wb').write(b); scripts.append(f'js/{n}?v={H(b)}'); jsbytes += len(b)

t = open('src/index.tpl.html').read()
html = (t.replace('__THREE__', 'https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.min.js')
         .replace('__ADDONS__', 'https://cdn.jsdelivr.net/npm/three@0.160.0/examples/jsm/')
         .replace('__ASSETS__', json.dumps(assets)).replace('__SCRIPTS__', json.dumps(scripts)))
open('docs/index.html', 'w').write(html)

if os.path.isdir('img'):
    shutil.copytree('img', 'docs/img', dirs_exist_ok=True)
print(f'index.html {len(html.encode())} bytes, {len(scripts)} scripts {jsbytes} bytes, {nclips} audio files {abytes} bytes')
