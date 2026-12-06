# Renders the base-camp chatter in src/03y_camp.js (CAMP_LINES) with the team's Kokoro voices, dry: people talking a few metres
# away in the open, not over the radio, so no radio chain. Writes the clips into voices.json as camp_<role>_<hash> (the game
# adds distance, panning and air loss when it plays them). Run from the repo root after the voice models are in place:
#   python3 tools/gen_camp.py
# tools/pack.py keeps camp_ clips when it rebuilds voices.json. Same requirements as tools/gen_vo_kokoro.py.
import json, re, os, sys, base64, subprocess, tempfile, numpy as np, soundfile as sf
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_vo_kokoro as V
import sherpa_onnx

src = open('src/03y_camp.js', encoding='utf8').read()
block = src[src.index('const CAMP_LINES'):src.index('];', src.index('const CAMP_LINES'))]
lines = [(r, t.replace("\\'", "'")) for r, t in re.findall(r"\['([a-z0-9]+)', '((?:[^'\\]|\\.)*)'\]", block)]
K = V.K; os.makedirs(V.OUT, exist_ok=True); lex = V.lexicon()
if isinstance(lex, tuple): lex = lex[0]
tts = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(
    model=f'{K}/model.onnx', voices=f'{K}/voices.bin', tokens=f'{K}/tokens.txt', data_dir=f'{K}/espeak-ng-data', dict_dir=f'{K}/dict', lexicon=lex), num_threads=4)))

def open_air(x, sr):
    # a voice outdoors at a few metres: no proximity boom, top softened a little, levelled, a faint late slap off the vehicles
    x = V.norm(x, 1.0); y = V.hp(x, sr, 110, 2); y = V.lp(y, sr, 7000, 2); y = V.compress(y, sr, 0.2, 2.5)
    d = int(sr * 0.11); y = np.concatenate([y, np.zeros(d)]); y[d:] += y[:-d] * 0.08
    return V.norm(V.fade(y, sr, 0.01, 0.03), 0.85)

vj = json.load(open('voices.json')); new = 0
for role, text in lines:
    key = 'camp_' + role + '_' + V.vhash(text)
    if key in vj['clips'] and '--force' not in sys.argv: continue
    sid, speed = V.ROLE[role]
    a = tts.generate(V.spoken(text), sid=sid, speed=speed * 0.97); sr = a.sample_rate
    # the radio voices' tense delivery (V.ACT), eased off a little: they are talking face to face between jobs, still on edge
    spread, lift, _ = V.ACT.get(role, (1, 0, 1))
    y = open_air(V.delivery(V.trim(np.array(a.samples, dtype=np.float64), sr), sr, 1 + (spread - 1) * 0.6, lift * 0.5), sr)
    with tempfile.TemporaryDirectory() as td:
        w, m = os.path.join(td, 'a.wav'), os.path.join(td, 'a.mp3'); sf.write(w, y, sr)
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', w, '-ac', '1', '-ar', '22050', '-c:a', 'libmp3lame', '-b:a', '32k', m], check=True)
        vj['clips'][key] = base64.b64encode(open(m, 'rb').read()).decode(); vj['dur'][key] = round(len(y) / sr, 3)
    new += 1; print(key, round(len(y) / sr, 2), 's', text)
keep = {'camp_' + r + '_' + V.vhash(t) for r, t in lines}
for k in [k for k in vj['clips'] if k.startswith('camp_') and k not in keep]: del vj['clips'][k]; vj['dur'].pop(k, None)
json.dump(vj, open('voices.json', 'w'))
print(new, 'new camp clips;', len(keep), 'in pack; voices.json', round(os.path.getsize('voices.json') / 1e6, 2), 'MB')
