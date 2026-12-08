"""DEW-7 sounds (Raybon, Dec 8: "a better deep and bassy sound when the player fires it"):
  audio/amb/dew_0.ogg      the beam's loop while the trigger is held (6 s, seamless)
  audio/amb/dew_on_0.ogg   the shot: a deep falling "vwoom" with a crack of discharge
  audio/amb/dew_off_0.ogg  power-down
Phone speakers roll off under ~150 Hz, so the bass is built from a 41 Hz fundamental with strong harmonics and tape-
style saturation: the ear hears the low note from its harmonics even where the speaker can't move that much air.
python3 tools/gen_dew_sfx.py   (from godot/)"""
import json, os, subprocess, tempfile
import numpy as np, soundfile as sf
from scipy import signal
SR = 44100
rng = np.random.default_rng(11)

def lp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'low', fs=SR, output='sos'), x)
def hp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'high', fs=SR, output='sos'), x)
def bp(x, a, b, o=2): return signal.sosfilt(signal.butter(o, [a, b], 'band', fs=SR, output='sos'), x)
def sat(x, d): return np.tanh(x * d) / np.tanh(d)
def norm(x, p=0.89): return x / (np.abs(x).max() + 1e-9) * p
def saw(ph): return 2.0 * ((ph / (2 * np.pi)) % 1.0) - 1.0

def crackle(n, rate, decay):
    # sparse electric snaps: impulses of band-passed noise with fast decays
    out = np.zeros(n)
    for t0 in np.flatnonzero(rng.random(n) < rate / SR):
        m = min(n - t0, int(SR * decay * rng.uniform(0.5, 1.5)))
        out[t0:t0 + m] += rng.standard_normal(m) * np.exp(-np.arange(m) / (SR * decay * 0.25)) * rng.uniform(0.3, 1.0)
    return bp(out, 1800, 9000)

def loop(T=6.25):
    # rendered 0.25 s long and folded back (crossfade) to 6 s; frequencies repeat a whole number of times in 6 s
    n = int(SR * T); t = np.arange(n) / SR
    # every periodic part repeats a whole number of times in T, so the loop has no seam
    f0 = 41.0 + 1 / 6
    throb = 1.0 + 0.18 * np.sin(2 * np.pi * 7.0 * t)
    sub = (np.sin(2 * np.pi * f0 * t) + 0.8 * np.sin(2 * np.pi * 2 * f0 * t) + 0.6 * np.sin(2 * np.pi * 3 * f0 * t) + 0.4 * np.sin(2 * np.pi * 4 * f0 * t)) * throb
    ph = 2 * np.pi * 55.0 * t + 0.6 * np.sin(2 * np.pi * 0.5 * t)
    growl = lp(saw(ph) + 0.5 * saw(ph * 2.0 + 1.0), 650, 3)
    whine = 0.05 * np.sin(2 * np.pi * 1320.0 * t + 0.8 * np.sin(2 * np.pi * 13.0 * t))
    hum = sat(0.7 * sub + 0.9 * growl, 3.0)
    hiss = bp(rng.standard_normal(n), 2500, 7000) * 0.05 * (1 + 0.5 * np.sin(2 * np.pi * 9.0 * t))
    snaps = crackle(n, 9.0, 0.03) * 0.5
    x = hum + whine + hiss + snaps
    # the noise parts aren't periodic: crossfade the last 0.25 s into the start
    k = int(SR * 0.25); w = np.linspace(0, 1, k)
    x[:k] = x[:k] * w + x[-k:] * (1 - w); x = x[:-k]   # T - 0.25 s long; the periodic parts are adjusted below
    return norm(x, 0.85)

def shot(T=1.7):
    n = int(SR * T); t = np.arange(n) / SR
    f = 34 + 190 * np.exp(-t / 0.09)                      # the falling "vwoom"
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = (np.sin(ph) + 0.6 * np.sin(2 * ph) + 0.35 * saw(ph * 3.0)) * np.exp(-t / 0.55)
    body = sat(lp(body, 900, 2) * 1.4, 2.5)
    crack = hp(rng.standard_normal(n), 1500) * np.exp(-t / 0.012) * 0.9   # the discharge
    zap = np.sin(2 * np.pi * np.cumsum(2400 * np.exp(-t / 0.05) + 300) / SR) * np.exp(-t / 0.08) * 0.25
    tail = crackle(n, 30.0, 0.025) * np.exp(-t / 0.35) * 0.5
    x = body + crack + zap + tail
    x[:int(SR * 0.002)] *= np.linspace(0, 1, int(SR * 0.002))
    return norm(x * np.minimum(1, (T - t) / 0.2), 0.95)

def off(T=1.1):
    n = int(SR * T); t = np.arange(n) / SR
    f = 82 * np.exp(-t / 0.35) + 22
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = sat((np.sin(ph) + 0.5 * saw(ph * 2)) * np.exp(-t / 0.4), 2.0)
    fizz = crackle(n, 25.0, 0.02) * np.exp(-t / 0.25) * 0.4
    return norm(lp(body, 700) + fizz, 0.7) * np.minimum(1, (T - t) / 0.15)

def write(name, x):
    p = f'audio/amb/{name}_0.ogg'
    with tempfile.TemporaryDirectory() as d:
        w = os.path.join(d, 'a.wav'); sf.write(w, x.astype(np.float32), SR)
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', w, '-c:a', 'libvorbis', '-q:a', '5', p], check=True)
    return round(len(x) / SR, 2)

if __name__ == '__main__':
    meta = json.load(open('audio/amb.json'))
    for name, fn in (('dew', loop), ('dew_on', shot), ('dew_off', off)):
        L = write(name, fn())
        meta[name] = {**meta.get(name, {'n': 1, 'k': 1}), 'n': 1, 'len': L}
        print(name, L, 's')
    json.dump(meta, open('audio/amb.json', 'w'), separators=(',', ':'))
