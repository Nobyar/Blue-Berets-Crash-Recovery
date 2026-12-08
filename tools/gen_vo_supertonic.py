# Re-voices the Godot build's radio lines and base-camp chatter with Supertonic 3 (Supertone, via sherpa-onnx): ten studio
# voices recorded from real speakers, which read far less mechanically than the Pocket TTS clones in the pack before (those
# were cloned from references that were themselves synthetic: Kokoro, raised with a WORLD vocoder). Each character keeps one
# Supertonic voice throughout; the delivery tier (calm / tense / shout, gen_vo_pocket.tier()) sets the pace and how hard the
# handset is driven (gen_vo_pocket.chain()). Every clip is checked with Whisper and re-read (other paces) when the words come
# out wrong; the closest take is kept either way and the misses listed at the end. The voices in your head (role mind) keep
# their whispered Pocket clips. Only keys the Godot pack already has are written, so the pack's contents don't change.
# Run from the repo root after `node tools/collect_lines.mjs`:
#   MODELS=/path/to/models python3 tools/gen_vo_supertonic.py [--only lead,a1] [--camp-only] [--limit N] [--keys misses.json]
# $MODELS holds sherpa-onnx-supertonic-3-tts-int8-2026-05-11, kokoro-multi-lang-v1_0 and sherpa-onnx-whisper-small.en
# (https://github.com/k2-fsa/sherpa-onnx/releases, tts-models / asr-models). Needs sherpa-onnx >= 2.0.3, numpy, scipy,
# soundfile, pyworld, librosa, ffmpeg.
import json, os, re, sys, hashlib, subprocess, tempfile, numpy as np, soundfile as sf, librosa, sherpa_onnx
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
args = sys.argv[1:]; sys.argv = sys.argv[:1]
import gen_vo_kokoro as V, gen_vo_pocket as GP

MODELS = os.environ.get('MODELS', os.path.join(HERE, 'models'))
ONLY = set(args[args.index('--only') + 1].split(',')) if '--only' in args else None
LIMIT = int(args[args.index('--limit') + 1]) if '--limit' in args else None
# --keys file.json: only these clips (a JSON list of keys), e.g. the misses a check run listed
KEYS = set(json.load(open(args[args.index('--keys') + 1]))) if '--keys' in args else None
PACK = 'godot/audio/voices.json'; VO = 'godot/audio/vo'
SR = 24000
# Voice per character: (engine, speaker, base pace). Raybon (Dec 8) heard British accents, so every voice was scored for
# the American R (tools/accent_check.py: how far the third formant drops at the end of "car", "four", "her", which
# British English doesn't do). Supertonic's M5 (was Actual) and F5 (was the Oracle) scored as British; M1-M4 and F4 as
# American. Supertonic has only four American men, so Bravo-Three and Salvage read with Kokoro's US voices (am_michael,
# am_liam), plain, without the WORLD processing that made the old Kokoro pack sound robotic.
# Supertonic speakers: 0-4 female F1-F5, 5-9 male M1-M5. Kokoro v1.0 speakers: 11-19 US male (am_*).
VOICE = {'lead': ('st', 8, 0.98), 'weapons': ('st', 6, 0.97), 'a1': ('st', 7, 1.05), 'a2': ('st', 5, 1.06),
         'a3': ('ko', 16, 1.0), 'tech': ('ko', 15, 0.98), 'viewer': ('st', 3, 0.9), 'brief': ('st', 6, 0.92)}
# how each tier is paced (speed multiplier): a shout comes out quicker and clipped
PACE = {'calm': 0.97, 'tense': 1.03, 'shout': 1.12}
TAKES = (1.0, 0.94, 1.07, 0.9, 1.02, 0.97)
NUM = {'0': 'zero', '1': 'one', '2': 'two', '3': 'three', '4': 'four', '5': 'five', '6': 'six', '7': 'seven', '8': 'eight',
       '9': 'nine', '10': 'ten', '11': 'eleven', '12': 'twelve', '20': 'twenty', '50': 'fifty', '100': 'hundred'}
SAME = {'hi': 'high', 'too': 'two', 'to': 'two', 'for': 'four', 'won': 'one', 'ate': 'eight', 'whole': 'hull', 'hole': 'hull', 'sight': 'site', 'ridge': 'ridgeline', 'standoff': 'stand off'}

def engines():
    d = os.path.join(MODELS, 'sherpa-onnx-supertonic-3-tts-int8-2026-05-11') + '/'; W = os.path.join(MODELS, 'sherpa-onnx-whisper-small.en')
    K = os.path.join(MODELS, 'kokoro-multi-lang-v1_0')
    n = int(os.environ.get('THREADS', os.cpu_count() or 2))
    st = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(supertonic=sherpa_onnx.OfflineTtsSupertonicModelConfig(
        duration_predictor=d + 'duration_predictor.int8.onnx', text_encoder=d + 'text_encoder.int8.onnx', vector_estimator=d + 'vector_estimator.int8.onnx',
        vocoder=d + 'vocoder.int8.onnx', tts_json=d + 'tts.json', unicode_indexer=d + 'unicode_indexer.bin', voice_style=d + 'voice.bin'), num_threads=n)))
    tts = {'st': st}
    if any(v[0] == 'ko' for v in VOICE.values()):
        V.K = K
        lex, _ = V.lexicon()   # the US lexicon plus tools/lexicon_extra.txt (psionic, Berets...)
        tts['ko'] = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(
            model=f'{K}/model.onnx', voices=f'{K}/voices.bin', tokens=f'{K}/tokens.txt', data_dir=f'{K}/espeak-ng-data', dict_dir=f'{K}/dict', lexicon=lex), num_threads=n)))
    asr = sherpa_onnx.OfflineRecognizer.from_whisper(encoder=f'{W}/small.en-encoder.int8.onnx', decoder=f'{W}/small.en-decoder.int8.onnx', tokens=f'{W}/small.en-tokens.txt', num_threads=n)
    return tts, asr

def norm_words(h):
    # Whisper writes numbers as digits ("Bravo 2", "5x5", "1500"): back to words, a long one digit by digit as the radio
    # reads them; homophones it can't tell apart ("hi" / "high") count as the same word. Applied to the script too.
    h = h.lower().replace("o'clock", 'oclock').replace('fifteen hundred', 'one five zero zero')
    h = re.sub(r'(\d)x(\d)', r'\1 by \2', h)
    h = re.sub(r'\d+', lambda m: ' ' + (NUM[m.group(0)] if m.group(0) in NUM else ' '.join(NUM.get(c, c) for c in m.group(0))) + ' ', h)
    return ' '.join(SAME.get(w, w) for w in re.findall(r"[a-z']+", h))

def miss(text, h):
    return V.wer(norm_words(text), norm_words(h))

def read(tts, asr, text, voice, speed, check=True):
    best = None; eng, sid = voice
    for k in TAKES:
        a = tts[eng].generate(V.spoken(text), sid=sid, speed=speed * k)
        x = librosa.resample(np.array(a.samples, dtype=np.float64), orig_sr=a.sample_rate, target_sr=SR); x = V.trim(x, SR)
        if not check or len(text.split()) <= 2: return x, 0.0, ''
        h = GP.hear(asr, x, SR); e = miss(text, h)
        if best is None or e < best[1]: best = (x, e, h)
        if e <= 0.08: break
    return best

def write(key, y, sr, kbps):
    p = os.path.join(VO, key + '.mp3')
    with tempfile.TemporaryDirectory() as td:
        w = os.path.join(td, 'a.wav'); sf.write(w, np.asarray(y, dtype=np.float32), sr)
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', w, '-ac', '1', '-ar', str(sr), '-c:a', 'libmp3lame', '-b:a', kbps, p], check=True)
    return hashlib.sha1(open(p, 'rb').read()).hexdigest()[:10]

def camp_lines():
    src = open('src/03y_camp.js', encoding='utf8').read()
    block = src[src.index('const CAMP_LINES'):src.index('];', src.index('const CAMP_LINES'))]
    return [(r, t.replace("\\'", "'")) for r, t in re.findall(r"\['([a-z0-9]+)', '((?:[^'\\]|\\.)*)'\]", block)]

def open_air(x, sr):
    # gen_camp.open_air(): a voice outdoors at a few metres, no radio
    x = V.norm(x, 1.0); y = V.hp(x, sr, 110, 2); y = V.lp(y, sr, 7000, 2); y = V.compress(y, sr, 0.2, 2.5)
    d = int(sr * 0.11); y = np.concatenate([y, np.zeros(d)]); y[d:] += y[:-d] * 0.08
    return V.norm(V.fade(y, sr, 0.01, 0.03), 0.85)

def main():
    pack = json.load(open(PACK)); tts, asr = engines(); misses = []; done = 0
    jobs = []
    if '--camp-only' not in args:
        for L in json.load(open('tools/out/lines_all.json')):
            if L['role'] == 'mind' or L['role'] not in VOICE: continue
            key = L['role'] + '_' + V.vhash(L['text'])
            if key in pack['dur']: jobs.append(('radio', key, L))
    for role, text in camp_lines():
        key = 'camp_' + role + '_' + V.vhash(text)
        if key in pack['dur'] and role in VOICE: jobs.append(('camp', key, {'role': role, 'text': text}))
    jobs = list({j[1]: j for j in jobs}.values())
    if ONLY: jobs = [j for j in jobs if j[2]['role'] in ONLY]
    if KEYS: jobs = [j for j in jobs if j[1] in KEYS]
    if LIMIT: jobs = jobs[:LIMIT]
    for kind, key, L in jobs:
        role, text = L['role'], L['text']; eng, sid, base = VOICE[role]
        tr = 'calm' if kind == 'camp' else GP.tier(L)
        x, e, h = read(tts, asr, text, (eng, sid), base * PACE.get(tr, 1.0))
        if kind == 'camp':
            y = open_air(x, SR); y = librosa.resample(y, orig_sr=SR, target_sr=22050); sr, kb = 22050, '48k'
        else:
            y = V.norm(GP.chain(role, tr)(x, SR), 0.8); y = librosa.resample(y, orig_sr=SR, target_sr=16000); sr, kb = 16000, '40k'
        v = write(key, y, sr, kb)
        pack['dur'][key] = round(len(y) / sr, 3)
        if isinstance(pack.get('files'), dict): pack['files'][key] = f'{key}.mp3?v={v}'
        done += 1
        if e > 0.15: misses.append((round(e, 2), key, text, h))
        if done % 25 == 0:
            print(done, '/', len(jobs), flush=True); json.dump(pack, open(PACK, 'w'), separators=(',', ':'))
    json.dump(pack, open(PACK, 'w'), separators=(',', ':'))
    print('voiced', done, 'clips;', len(misses), 'still off after', len(TAKES), 'takes:')
    for m in misses: print('  ', m)

if __name__ == '__main__': main()
