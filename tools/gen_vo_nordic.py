# Voices the Nordic's telepathic scold in the Godot build (mission.gd SCOLD, played with G.radio("mind", ...) when the
# first Nordic steps out of the blown hatch), and Bravo-One's reply to it ("Did everybody hear that? ..."). Until now
# these lines were subtitles only.
#
# The Nordic voice is a real-speaker Supertonic 3 voice nobody else in the game uses (NORDIC_SID), read slowly and evenly,
# then made to sound like it is inside your head rather than in the air: no radio handset, a soft octave-down shadow of
# the same voice under it (the "weight" of something bigger speaking), a faint airy octave-up halo, a slow shimmer
# (chorus) and a long dark hall tail. The plain voice stays on top, so every word is still clear; each finished clip is
# checked with Whisper (after the effects) and re-read at other paces when words come out wrong.
#
# Run from the repo root (needs the models and packages listed in tools/gen_vo_supertonic.py):
#   MODELS=/path/to/models python3 tools/gen_vo_nordic.py [--wav outdir]
# Writes godot/audio/vo/mind_<vhash>.mp3 (+ a1_<vhash>.mp3) and their durations into godot/audio/voices.json.
# --wav outdir also saves the dry read and the finished clip as wav, to compare.
import json, os, re, sys, numpy as np, soundfile as sf, librosa
from scipy import signal
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
args = sys.argv[1:]; sys.argv = sys.argv[:1]
import gen_vo_kokoro as V, gen_vo_pocket as GP, gen_vo_supertonic as S

WAV = args[args.index('--wav') + 1] if '--wav' in args else None
NORDIC_SID = int(os.environ.get('NORDIC_SID', 2))   # Supertonic F3: unused by every other character; accent_check 832 Hz (American; F2 scored 298, British)
NORDIC_PACE = 0.86                                    # slow and even: it is in no hurry
OUT_SR, OUT_KB = 22050, '64k'                         # the reverb tail needs more than the radio's 16 kHz / 40k
REPLY = ('a1', 'Did everybody hear that? In my head. It spoke in my head.')

def scold_lines():
    src = open('godot/scripts/mission.gd', encoding='utf8').read()
    m = re.search(r'^const SCOLD := \[(.*)\]$', src, re.M)
    return re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(1))

def shift(x, sr, semis):
    return librosa.effects.pitch_shift(x.astype(np.float32), sr=sr, n_steps=semis).astype(np.float64)

def chorus(x, sr, depth_ms=6.0, rate=0.23, mix=0.35):
    # a slowly wandering delayed copy: the voice seems to come from no one place
    n = np.arange(len(x)); d = (0.012 + depth_ms / 2000 * (1 + np.sin(2 * np.pi * rate * n / sr))) * sr
    return x * (1 - mix) + np.interp(n - d, n, x, left=0) * mix

def hall(sr, secs=2.6, seed=7):
    # synthetic dark hall: decaying noise, highs dying faster than lows
    r = np.random.default_rng(seed); n = int(sr * secs); t = np.arange(n) / sr
    lo = V.lp(r.standard_normal(n), sr, 1800, 2) * np.exp(-t * 2.6)
    hi = V.hp(r.standard_normal(n), sr, 1800, 2) * np.exp(-t * 6.0) * 0.4
    ir = lo + hi; ir[:int(sr * 0.03)] *= np.linspace(0, 1, int(sr * 0.03)); return ir / np.sqrt((ir ** 2).sum())

def otherworldly(x, sr):
    x = V.norm(V.hp(x, sr, 70, 2), 1.0)
    pad = np.zeros(int(sr * 2.0)); dry = np.concatenate([x, pad])
    under = np.concatenate([V.lp(shift(x, sr, -12), sr, 2500, 2), pad])        # octave-down shadow
    halo = np.concatenate([V.hp(shift(x, sr, 12), sr, 3000, 2), pad])           # airy octave-up halo
    body = chorus(dry, sr) + 0.32 * under + 0.07 * halo
    wet = signal.fftconvolve(body, hall(sr))[:len(body)]
    y = 0.78 * body + 0.55 * V.norm(wet, np.abs(body).max())
    y = V.compress(y, sr, 0.25, 2.0)
    e = np.where(np.abs(y) > 0.004 * np.abs(y).max())[0]; y = y[:e[-1] + 1] if len(e) else y
    return V.norm(V.fade(y, sr, 0.02, 0.4), 0.85)

def take(tts, asr, text, sid, pace, fx):
    best = None
    for k in S.TAKES:
        a = tts['st'].generate(V.spoken(text), sid=sid, speed=pace * k)
        x = librosa.resample(np.array(a.samples, dtype=np.float64), orig_sr=a.sample_rate, target_sr=S.SR); x = V.trim(x, S.SR)
        y = fx(x)
        h = GP.hear(asr, y, S.SR); e = S.miss(text, h)
        if best is None or e < best[2]: best = (x, y, e, h)
        if e <= 0.08: break
    return best

def main():
    pack = json.load(open(S.PACK)); S.VOICE = {k: v for k, v in S.VOICE.items() if v[0] == 'st'}
    tts, asr = S.engines()
    jobs = [('mind', t, NORDIC_SID, NORDIC_PACE, lambda x: otherworldly(x, S.SR)) for t in scold_lines()]
    eng, sid, base = S.VOICE.get(REPLY[0], ('st', 7, 1.05))
    jobs.append((REPLY[0], REPLY[1], sid, base * S.PACE['tense'], lambda x: V.norm(GP.chain(REPLY[0], 'tense')(x, S.SR), 0.8)))
    if WAV: os.makedirs(WAV, exist_ok=True)
    for role, text, sid, pace, fx in jobs:
        key = role + '_' + V.vhash(text)
        x, y, e, h = take(tts, asr, text, sid, pace, fx)
        sr, kb = (OUT_SR, OUT_KB) if role == 'mind' else (16000, '40k')
        y = librosa.resample(y, orig_sr=S.SR, target_sr=sr)
        v = S.write(key, y, sr, kb)
        pack['dur'][key] = round(len(y) / sr, 3); pack['files'][key] = f'{key}.mp3?v={v}'
        if WAV:
            sf.write(os.path.join(WAV, key + '_dry.wav'), x.astype(np.float32), S.SR); sf.write(os.path.join(WAV, key + '.wav'), y.astype(np.float32), sr)
        print(f'{key}  {pack["dur"][key]:.2f}s  miss {e:.2f}  "{text}" -> "{h}"', flush=True)
    json.dump(pack, open(S.PACK, 'w'), separators=(',', ':'))

if __name__ == '__main__': main()
