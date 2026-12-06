# Renders every line in tools/out/lines_all.json (made by tools/collect_lines.mjs) to tools/out/vo/<role>_<hash>.mp3 with the
# Kokoro v1.0 voices (sherpa-onnx), then runs each role's chain: field radio for the team and the lead, a remote long-haul link
# for Oracle in the tent, a dry close microphone for the briefing officer, and the reversed-reverb whisper for the voices in
# your head. Run from the repo root:
#   python3 tools/gen_vo_kokoro.py [--check] [--only brief,lead] [--force]
# Needs sherpa-onnx, numpy, scipy, soundfile, ffmpeg, and the model in $KOKORO (default tools/models/kokoro-multi-lang-v1_0,
# from https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-multi-lang-v1_0.tar.bz2).
# --check transcribes every new clip with Whisper (small.en, $WHISPER, default tools/models/sherpa-onnx-whisper-small.en) and
# re-renders a line at other speeds when the words do not match the text; whatever still does not match is listed at the end.
import json, re, os, sys, subprocess, numpy as np, soundfile as sf
from scipy import signal
import sherpa_onnx
try: import pyworld
except ImportError: pyworld = None

HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, 'out')
K = os.environ.get('KOKORO', os.path.join(HERE, 'models', 'kokoro-multi-lang-v1_0'))
W = os.environ.get('WHISPER', os.path.join(HERE, 'models', 'sherpa-onnx-whisper-small.en'))
args = sys.argv[1:]; CHECK = '--check' in args; FORCE = '--force' in args
ONLY = set(args[args.index('--only') + 1].split(',')) if '--only' in args else None
rng = np.random.default_rng(7)

# Kokoro v1.0 speaker ids: 3 af_heart, 6 af_nicole, 11 am_adam, 12 am_echo, 13 am_eric, 14 am_fenrir, 15 am_liam, 16 am_michael,
# 17 am_onyx, 18 am_puck, 26 bm_george. (sid, speed)
ROLE = {
  'brief':   (17, 0.90),   # the briefing officer: am_onyx, deep and unhurried
  'lead':    (16, 1.00),   # Actual: am_michael, level and in charge
  'weapons': (14, 0.96),   # Hammer: am_fenrir, heavy
  'a1':      (18, 1.07),   # Bravo-1, the joker: am_puck, quick
  'a2':      (15, 1.04),   # Bravo-2, the nervous one: am_liam, younger
  'a3':      (12, 0.95),   # Bravo-3, the marksman: am_echo, low and clipped
  'tech':    (11, 1.04),   # Salvage: am_adam, the enthusiast
  'viewer':  (3,  0.92),   # Oracle: af_heart, calm, tired
  'mind':    (6,  0.82),   # the voices: af_nicole, breathy
}
# How the team sounds under pressure: Kokoro reads every line level, so each radio voice gets its intonation widened and lifted
# after synthesis (see delivery()). (spread of the pitch movement round the speaker's own centre, lift in semitones, speed factor)
# Stressed but controlled: higher and livelier than a calm read, but never shouting. Roles not listed keep their plain read.
ACT = {
  'lead':    (1.45, 1.0, 1.04),   # Actual: urgent, clipped orders
  'weapons': (1.40, 0.8, 1.04),   # Hammer: heavy, pushing
  'a1':      (1.50, 1.2, 1.03),   # Bravo-1: quick and animated
  'a2':      (1.50, 1.6, 1.05),   # Bravo-2: tight, nervous
  'a3':      (1.35, 0.6, 1.03),   # Bravo-3: low, but keyed up
  'tech':    (1.50, 1.2, 1.04),   # Salvage: excited, rushing
  'viewer':  (1.30, 0.6, 1.02),   # Oracle: strained concentration
}
NUM = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'niner']

def vhash(s):
    h = 2166136261
    for ch in s: h ^= ord(ch); h = (h * 16777619) & 0xFFFFFFFF
    return np.base_repr(h, 36).lower()

def spoken(t):
    if len(t) == 1 and t in '0123456789': return NUM[int(t)] + '.'
    t = t.replace('—', ', ').replace('…', '... ').replace('▒', '')
    for a, b in (('BRAVO-1', 'Bravo One'), ('BRAVO-2', 'Bravo Two'), ('BRAVO-3', 'Bravo Three'), ('Bravo-Two', 'Bravo Two'), ('LZ', 'L Z'), ('FOB', 'F O B'),
                 ('SALVAGE', 'Salvage'), ('HAMMER', 'Hammer'), ('ORACLE', 'Oracle'), ('non-human', 'non human'), ('nineteen forty-seven', 'nineteen forty seven')):
        t = t.replace(a, b)
    t = re.sub(r'\b([A-Z]{3,})\b', lambda m: m.group(1).capitalize(), t)
    t = re.sub(r'\s+', ' ', t).strip()
    if t and t[0].islower(): t = t[0].upper() + t[1:]
    if t and t[-1] not in '.!?,': t += '.'
    return t

def lexicon():
    # the model's US lexicon with our additions and corrections laid over it (psionic, Berets, plurals and past tenses it lacks)
    p = os.path.join(OUT, 'lexicon.txt'); extra = {}
    for l in open(os.path.join(HERE, 'lexicon_extra.txt'), encoding='utf8'):
        w = l.strip().split(' ', 1)
        if len(w) == 2: extra[w[0]] = w[1]
    words = dict(extra)
    with open(p, 'w', encoding='utf8') as f:
        for w, ph in extra.items(): f.write(f'{w} {ph}\n')
        for l in open(os.path.join(K, 'lexicon-us-en.txt'), encoding='utf8'):
            w = l.split(' ', 1)[0]
            if w not in extra: f.write(l); words.setdefault(w, 1)
    return p, words

def bp(x, sr, lo, hi, order=4): return signal.sosfilt(signal.butter(order, [lo, hi], btype='band', fs=sr, output='sos'), x)
def hp(x, sr, f, order=2): return signal.sosfilt(signal.butter(order, f, btype='high', fs=sr, output='sos'), x)
def lp(x, sr, f, order=2): return signal.sosfilt(signal.butter(order, f, btype='low', fs=sr, output='sos'), x)
def peak(x, sr, f, gain_db, q=1.0):
    # RBJ peaking EQ
    A = 10 ** (gain_db / 40); w = 2 * np.pi * f / sr; al = np.sin(w) / (2 * q)
    b = [1 + al * A, -2 * np.cos(w), 1 - al * A]; a = [1 + al / A, -2 * np.cos(w), 1 - al / A]
    return signal.lfilter(np.array(b) / a[0], np.array(a) / a[0], x)
def compress(x, sr, thr=0.15, ratio=4.0, ms=12):
    # RMS-ish envelope from a smoothed rectifier; gentle, no pumping
    env = lp(np.abs(x), sr, 1000 / ms / 2, 1); env = np.maximum(env, 1e-6)
    g = np.where(env > thr, (env / thr) ** (1 / ratio - 1), 1.0); return x * g
def trim(x, sr, thr=0.02, keep=0.03):
    a = np.abs(x) / (np.abs(x).max() + 1e-9); idx = np.where(lp(a, sr, 40, 1) > thr * 0.5)[0]
    if not len(idx): return x
    s = max(0, idx[0] - int(sr * keep)); e = min(len(x), idx[-1] + int(sr * keep * 2)); return x[s:e]
def fade(y, sr, a=0.006, b=0.012):
    fa, fb = int(sr * a), int(sr * b); y[:fa] *= np.linspace(0, 1, fa); y[-fb:] *= np.linspace(1, 0, fb); return y
def norm(y, p): return y / (np.abs(y).max() + 1e-9) * p

def delivery(x, sr, spread, lift, fp=5.0):
    # Re-voices a clip with WORLD so it moves like someone under pressure: the slow pitch contour (the rise and fall across
    # words) is widened round the speaker's centre and lifted a little, while the fast detail is kept so the voice stays its own,
    # and stressed syllables get a touch louder as they go up, the way a tense voice pushes its key words.
    if pyworld is None or spread == 1 and lift == 0: return x
    x = np.ascontiguousarray(x, dtype=np.float64)
    f0, t = pyworld.harvest(x, sr, f0_floor=60, f0_ceil=500, frame_period=fp)
    sp = pyworld.cheaptrick(x, f0, t, sr); ap = pyworld.d4c(x, f0, t, sr)
    v = f0 > 0
    if v.sum() < 8: return x
    lf = np.full(len(f0), np.nan); lf[v] = np.log2(f0[v]); idx = np.arange(len(f0))
    li = np.interp(idx, idx[v], lf[v])                                     # bridge the unvoiced gaps
    sm = signal.filtfilt(*signal.butter(2, 6 / (500 / fp), "low"), li)   # ~6 Hz: the intonation, not the jitter
    c = np.median(li[v]); dev = sm - c
    new = c + lift / 12 + dev * spread + (li - sm)
    f1 = np.where(v, 2 ** new, 0.0)
    g = 10 ** (np.clip(dev * (spread - 1) * 12, -3, 4) / 20)                # up to +4 dB on the peaks
    y = pyworld.synthesize(f1, sp * (g ** 2)[:, None], ap, sr, fp)[:len(x)]
    return norm(y, np.abs(x).max())

def radio(x, sr, lo=300, hi=3400, drive=1.5, hiss=0.006, presence=3.0):
    # a handheld tactical set: telephone band, a presence lift so consonants cut through gunfire, light saturation from the
    # mic preamp, levelled by the AGC, and a faint carrier hiss under the voice. The key-up click and the squelch tail are
    # added by the game when the clip plays.
    x = norm(x, 1.0); x = bp(x, sr, lo, hi, 2); x = peak(x, sr, 1900, presence, 0.9)
    x = compress(x, sr, 0.12, 3.5); x = norm(x, 1.0); x = np.tanh(x * drive) / np.tanh(drive)
    x = bp(x, sr, lo * 0.9, hi * 1.05, 2)
    pad = int(sr * 0.04); x = np.concatenate([np.zeros(pad), x, np.zeros(int(sr * 0.06))])
    nz = bp(rng.standard_normal(len(x)), sr, 500, 3200, 2); nz = norm(nz, 1.0)
    y = norm(x, 0.9) + nz * hiss
    return norm(fade(y, sr), 0.72)

def officer(x, sr):
    # close and dry: a desk microphone in a small concrete room. Proximity warmth, the top end softened, a short early
    # reflection, and gentle levelling. Nothing that breaks the words up.
    x = norm(x, 1.0); y = hp(x, sr, 65, 2); y = peak(y, sr, 140, 3.0, 0.8); y = peak(y, sr, 3200, 1.5, 1.0); y = lp(y, sr, 7800, 2)
    y = compress(y, sr, 0.2, 2.5)
    m = int(sr * 0.18); ir = np.zeros(m); ir[0] = 1.0
    for d, g in ((0.009, 0.16), (0.017, 0.11), (0.031, 0.07)): ir[int(sr * d)] += g
    ir += rng.standard_normal(m) * np.exp(-np.arange(m) / (sr * 0.035)) * 0.03
    y = signal.fftconvolve(y, ir)[:len(y) + m // 2]
    y = np.concatenate([np.zeros(int(sr * 0.05)), y, np.zeros(int(sr * 0.1))])
    return norm(fade(y, sr, 0.01, 0.02), 0.85)

def whisper(x, sr):
    x = norm(x, 1.0); x = bp(x, sr, 250, 3000, 4)
    n = int(sr * 0.9); ir = rng.standard_normal(n) * np.exp(-np.linspace(0, 6, n)); ir = lp(ir, sr, 1800, 2)
    wet = signal.fftconvolve(x, ir)[:len(x) + int(sr * 0.6)]; pre = signal.fftconvolve(x[::-1], ir)[:len(x) + int(sr * 0.6)][::-1]
    out = np.zeros(len(x) + int(sr * 1.2)); o = int(sr * 0.6)
    out[o:o + len(x)] += x * 0.9; out[o:o + len(wet)] += norm(wet, 0.5); out[:len(pre)] += norm(pre, 0.35)
    out += np.roll(out, int(sr * 0.013)) * 0.4
    return norm(fade(out, sr, 0.05, 0.05), 0.55)

CHAIN = {
  'brief': officer, 'mind': whisper,
  'viewer': lambda x, sr: radio(x, sr, 340, 3000, 1.3, 0.011, 2.0),   # Oracle: a longer, noisier link from the tent
  'lead': lambda x, sr: radio(x, sr, 300, 3400, 1.5, 0.005, 3.0),
}
def chain(role): return CHAIN.get(role, lambda x, sr: radio(x, sr, 300, 3400, 1.8, 0.007, 3.5))

def wnorm(s):
    s = s.lower().replace('-', ' ')
    s = re.sub(r"[^a-z0-9' ]", ' ', s)
    rep = {'1947': 'nineteen forty seven', '9': 'niner', 'nine': 'niner', "we'll": 'we will', "it's": 'it is', "don't": 'do not', "that's": 'that is',
           "i'm": 'i am', "you're": 'you are', 'okay': 'ok', 'sionic': 'psionic', 'psyonic': 'psionic', 'cionic': 'psionic', 'bereits': 'berets', 'barets': 'berets'}
    out = []
    for w in s.split():
        w = rep.get(w, w)
        if w.isdigit() and len(w) == 1: w = NUM[int(w)]
        out.extend(w.split())
    return out
def wer(ref, hyp):
    r, h = wnorm(ref), wnorm(hyp)
    if not r: return 0.0
    d = list(range(len(h) + 1))
    for i in range(1, len(r) + 1):
        p, d[0] = d[0], i
        for j in range(1, len(h) + 1):
            p, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, p + (r[i - 1] != h[j - 1]))
    return d[len(h)] / len(r)

def main():
    lex, words = lexicon()
    cfg = sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(
        model=f'{K}/model.onnx', voices=f'{K}/voices.bin', tokens=f'{K}/tokens.txt', data_dir=f'{K}/espeak-ng-data', dict_dir=f'{K}/dict', lexicon=lex),
        num_threads=os.cpu_count() or 2))
    tts = sherpa_onnx.OfflineTts(cfg)
    asr = None
    if CHECK:
        asr = sherpa_onnx.OfflineRecognizer.from_whisper(encoder=f'{W}/small.en-encoder.int8.onnx', decoder=f'{W}/small.en-decoder.int8.onnx', tokens=f'{W}/small.en-tokens.txt', num_threads=os.cpu_count() or 2)
    def hear(y, sr):
        y16 = signal.resample_poly(y, 16000, sr).astype(np.float32); s = asr.create_stream(); s.accept_waveform(16000, y16); asr.decode_stream(s); return s.result.text.strip()

    lines = json.load(open(os.path.join(OUT, 'lines_all.json')))
    os.makedirs(os.path.join(OUT, 'vo'), exist_ok=True); mp = os.path.join(OUT, 'vo_meta.json')
    meta = json.load(open(mp)) if os.path.exists(mp) else {}
    oov = set()
    for L in lines:
        for w in re.findall(r"[A-Za-z][A-Za-z']*", spoken(L['text'])):
            if w.lower() not in words: oov.add(w.lower())
    if oov: print('words not in the lexicon (spoken letter by letter or skipped):', ' '.join(sorted(oov)))
    bad = []
    for i, L in enumerate(lines):
        role, text = L['role'], L['text']; key = role + '_' + vhash(text)
        if ONLY and role not in ONLY: continue
        if not FORCE and key in meta and os.path.exists(os.path.join(OUT, 'vo', key + '.mp3')): continue
        sid, speed = ROLE[role]; sp = spoken(text); wh = role == 'mind' or bool(L.get('whisper'))
        spread, lift, smul = ACT.get(role, (1, 0, 1)) if not wh and L.get('cat') != 'digit' else (1, 0, 1); speed *= smul
        if wh and role != 'mind': speed *= 0.82   # a radio voice dropped to a whisper
        if not re.search(r'[A-Za-z]', sp): continue
        best = None
        for sp_mul in ((1.0, 0.92, 1.08) if CHECK and L.get('cat') != 'digit' else (1.0,)):
            a = tts.generate(sp, sid=sid, speed=speed * sp_mul); sr = a.sample_rate; x = trim(np.array(a.samples, dtype=np.float64), sr)
            if len(x) < sr * 0.1: continue
            x = delivery(x, sr, spread, lift)
            y = whisper(x, sr) if wh else chain(role)(x, sr)
            if L.get('cat') == 'digit': y = y[int(sr * 0.02):len(y) - int(sr * 0.04)]
            e = wer(text, hear(y, sr)) if asr and not wh and L.get('cat') != 'digit' else 0.0
            if best is None or e < best[0]: best = (e, y, sr)
            if e <= 0.12: break
        if best is None: print('EMPTY', key, text); continue
        e, y, sr = best
        if e > 0.12: bad.append((round(e, 2), key, text))
        wav = os.path.join(OUT, 'vo', key + '.wav'); mp3 = os.path.join(OUT, 'vo', key + '.mp3'); sf.write(wav, y.astype(np.float32), sr)
        hi = role == 'brief' or wh; subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', wav, '-ac', '1', '-ar', '22050' if hi else '16000', '-c:a', 'libmp3lame', '-b:a', '40k' if hi else '24k', mp3], check=True); os.remove(wav)
        meta[key] = {'role': role, 'text': text, 'dur': round(len(y) / sr, 2), 'whisper': wh, 'cat': L.get('cat', ''), 'wer': round(e, 2)}
        if i % 25 == 0: print(i, key, meta[key]['dur'], flush=True); json.dump(meta, open(mp, 'w'), ensure_ascii=False)
    keep = {L['role'] + '_' + vhash(L['text']) for L in lines}
    meta = {k: v for k, v in meta.items() if k in keep}
    json.dump(meta, open(mp, 'w'), ensure_ascii=False)
    print(len(meta), 'clips', round(sum(m['dur'] for m in meta.values())), 's audio')
    if bad:
        print(len(bad), 'lines Whisper did not hear cleanly (word error, key, text):')
        for b in sorted(bad, reverse=True): print(' ', *b)

if __name__ == '__main__': main()
