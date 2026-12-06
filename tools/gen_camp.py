# Renders the base-camp chatter in src/03y_camp.js (CAMP_LINES) with the team's voices (Pocket TTS from each character's calm
# reference in tools/voices/, see tools/gen_vo_pocket.py), dry: people talking a few metres
# away in the open, not over the radio, so no radio chain. Writes the clips into voices.json as camp_<role>_<hash> (the game
# adds distance, panning and air loss when it plays them). Run from the repo root after the voice models are in place:
#   python3 tools/gen_camp.py
# tools/pack.py keeps camp_ clips when it rebuilds voices.json. Same requirements as tools/gen_vo_pocket.py.
import json, re, os, sys, base64, subprocess, tempfile, numpy as np, soundfile as sf
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_vo_kokoro as V, gen_vo_pocket as G

src = open('src/03y_camp.js', encoding='utf8').read()
block = src[src.index('const CAMP_LINES'):src.index('];', src.index('const CAMP_LINES'))]
lines = [(r, t.replace("\\'", "'")) for r, t in re.findall(r"\['([a-z0-9]+)', '((?:[^'\\]|\\.)*)'\]", block)]
pocket, asr, _ = G.engines()
refs = {r: G.load_mp3(os.path.join(G.REFS, r + '_calm.mp3')) for r in {r for r, _ in lines}}

def open_air(x, sr):
    # a voice outdoors at a few metres: no proximity boom, top softened a little, levelled, a faint late slap off the vehicles
    x = V.norm(x, 1.0); y = V.hp(x, sr, 110, 2); y = V.lp(y, sr, 7000, 2); y = V.compress(y, sr, 0.2, 2.5)
    d = int(sr * 0.11); y = np.concatenate([y, np.zeros(d)]); y[d:] += y[:-d] * 0.08
    return V.norm(V.fade(y, sr, 0.01, 0.03), 0.85)

vj = json.load(open('voices.json')); new = 0
for role, text in lines:
    key = 'camp_' + role + '_' + V.vhash(text)
    if key in vj['clips'] and '--force' not in sys.argv: continue
    # face to face between jobs: the calm reference, best of a few takes by Whisper
    best = None
    for _ in range(G.TAKES):
        x, sr = G.say(pocket, V.spoken(text), *refs[role]); x = V.trim(x, sr); e = V.wer(text, G.hear(asr, x, sr))
        if best is None or e < best[0]: best = (e, x)
        if e <= 0.08: break
    y = open_air(best[1], sr)
    with tempfile.TemporaryDirectory() as td:
        w, m = os.path.join(td, 'a.wav'), os.path.join(td, 'a.mp3'); sf.write(w, y, sr)
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', w, '-ac', '1', '-ar', '22050', '-c:a', 'libmp3lame', '-b:a', '32k', m], check=True)
        vj['clips'][key] = base64.b64encode(open(m, 'rb').read()).decode(); vj['dur'][key] = round(len(y) / sr, 3)
    new += 1; print(key, round(len(y) / sr, 2), 's', text)
keep = {'camp_' + r + '_' + V.vhash(t) for r, t in lines}
for k in [k for k in vj['clips'] if k.startswith('camp_') and k not in keep]: del vj['clips'][k]; vj['dur'].pop(k, None)
json.dump(vj, open('voices.json', 'w'))
print(new, 'new camp clips;', len(keep), 'in pack; voices.json', round(os.path.getsize('voices.json') / 1e6, 2), 'MB')
