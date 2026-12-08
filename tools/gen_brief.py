# Voices the opening briefing for the Godot build's main menu (godot/scripts/briefing.gd): every paragraph of
# godot/data/briefing.json becomes godot/audio/brief/brief_<vhash>.mp3, and its clip name and length go back into the json.
#   MODELS=/path/to/models python3 tools/gen_brief.py
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
args = sys.argv[1:]; sys.argv = sys.argv[:1]
import numpy as np, librosa
import gen_vo_kokoro as V, gen_vo_pocket as GP, gen_vo_supertonic as S
DATA = 'godot/data/briefing.json'; OUT = 'godot/audio/brief'
VOICE = ('st', 6, 0.9)   # the briefing officer: Supertonic M2 (the deepest of its American men, ~86 Hz), unhurried
# Raybon (Dec 8) wanted the narrator fuller. The old chain was a desk mic in a small concrete room at 24 kHz / 64 kbps:
# high-passed, low-passed at 7.8 kHz, thin. Now: Supertonic's own 44.1 kHz kept, a broadcast voice chain (chest warmth,
# less boxiness, presence and air, parallel compression for density) in a large, soft room, at 128 kbps.
SR, KBPS = 44100, '128k'
from scipy import signal

def biquad(x, sr, kind, f, gain_db, q=0.707):
    # RBJ audio EQ cookbook: 'low' / 'high' shelf or 'peak'
    A = 10 ** (gain_db / 40); w = 2 * np.pi * f / sr; c, s_ = np.cos(w), np.sin(w); al = s_ / (2 * q)
    if kind == 'peak':
        b = [1 + al * A, -2 * c, 1 - al * A]; a = [1 + al / A, -2 * c, 1 - al / A]
    else:
        sq = 2 * np.sqrt(A) * al; sg = 1 if kind == 'low' else -1
        b = [A * ((A + 1) - sg * (A - 1) * c + sq), sg * 2 * A * ((A - 1) - sg * (A + 1) * c), A * ((A + 1) - sg * (A - 1) * c - sq)]
        a = [(A + 1) + sg * (A - 1) * c + sq, -sg * 2 * ((A - 1) + sg * (A + 1) * c), (A + 1) + sg * (A - 1) * c - sq]
    return signal.lfilter(np.array(b) / a[0], np.array(a) / a[0], x)

def process(x, sr):
    x = V.norm(x, 1.0); y = V.hp(x, sr, 45, 2)
    y = biquad(y, sr, 'low', 170, 4.5)          # chest
    y = biquad(y, sr, 'peak', 380, -2.0, 1.1)   # less boxy
    y = biquad(y, sr, 'peak', 3000, 2.0, 0.9)   # presence
    y = biquad(y, sr, 'high', 10000, 2.5)       # air
    y = 0.65 * y + 0.35 * V.compress(y, sr, 0.08, 6.0) * 1.6   # parallel compression: density without squashing
    y = V.compress(V.norm(y, 1.0), sr, 0.3, 2.0)
    # a large, soft room: a few early reflections and a smooth 0.9 s tail, mixed low
    m = int(sr * 0.9); n = np.arange(m); ir = np.zeros(m); ir[0] = 1.0
    for d, g in ((0.013, 0.09), (0.021, 0.07), (0.034, 0.05), (0.047, 0.04)): ir[int(sr * d)] += g
    tail = V.rng.standard_normal(m) * np.exp(-n / (sr * 0.16)) * 0.035; tail[:int(sr * 0.05)] = 0
    ir += V.lp(tail, sr, 4500, 2)
    y = signal.fftconvolve(y, ir)[:len(y) + int(sr * 0.5)]
    y = np.concatenate([np.zeros(int(sr * 0.05)), y])
    return V.norm(V.fade(y, sr, 0.01, 0.15), 0.89)

def main():
    d = json.load(open(DATA)); S.VOICE = {'brief': VOICE}; S.SR = SR   # read() keeps Supertonic's own 44.1 kHz
    tts, asr = S.engines(); os.makedirs(OUT, exist_ok=True)
    for L in d['lines']:
        key = 'brief_' + V.vhash(L['text'])
        x, e, h = S.read(tts, asr, L['text'], VOICE[:2], VOICE[2])
        y = process(x, S.SR)
        if SR != S.SR: y = librosa.resample(y, orig_sr=S.SR, target_sr=SR)
        S.VO = OUT; S.write(key, y, SR, KBPS)
        L['clip'] = key; L['dur'] = round(len(y) / SR, 3)
        print(f'{key} {L["dur"]:5.1f} s  miss {e:.2f}  heard: {h}', flush=True)
    for f in os.listdir(OUT):   # clips of paragraphs that are no longer in the script
        if f.endswith('.mp3') and f[:-4] not in {L['clip'] for L in d['lines']}: os.remove(os.path.join(OUT, f))
    with open(DATA, 'w') as fh: json.dump(d, fh, indent=1)

if __name__ == '__main__': main()
