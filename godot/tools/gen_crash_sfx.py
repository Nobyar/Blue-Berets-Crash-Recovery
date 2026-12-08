"""Crash sounds for the first impact (Raybon, Dec 8: "the rush of air from the crash, the booming sound and shellshock"):
  audio/amb/crash_boom_0.ogg   the boom as it reaches the player: crack, a falling sub thump, and a long rolling rumble
  audio/amb/crash_echo_0.ogg   the boom coming back off the hills, a second or so later
  audio/amb/blast_rush_0.ogg   the pressure wave going past: a thump and a roaring rush of air, grit pattering after
  audio/amb/heartbeat_0.ogg    one heavy heartbeat (lub-dub), played while the player is concussed
Built for phone speakers too: the low end carries strong harmonics (saturation) so it is heard, not only felt.
python3 tools/gen_crash_sfx.py   (from godot/)"""
import json, os, subprocess, tempfile
import numpy as np, soundfile as sf
from scipy import signal
SR = 44100
rng = np.random.default_rng(23)
def lp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'low', fs=SR, output='sos'), x)
def hp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'high', fs=SR, output='sos'), x)
def bp(x, a, b, o=2): return signal.sosfilt(signal.butter(o, [a, b], 'band', fs=SR, output='sos'), x)
def sat(x, d): return np.tanh(x * d) / np.tanh(d)
def norm(x, p=0.95): return x / (np.abs(x).max() + 1e-9) * p
def T(s): n = int(SR * s); return n, np.arange(n) / SR
def sweep(f): return np.sin(2 * np.pi * np.cumsum(f) / SR)

def boom():
    n, t = T(7.5)
    crack = hp(rng.standard_normal(n), 900) * np.exp(-t / 0.018) * 0.9
    thump = sweep(26 + 70 * np.exp(-t / 0.12)) * np.exp(-t / 0.9)
    body = lp(rng.standard_normal(n), 320, 3) * np.exp(-t / 1.1) * 3.0
    env = np.interp(t, np.linspace(0, 7.5, 40), rng.uniform(0.4, 1.0, 40))   # the rumble rolls unevenly
    rumble = lp(rng.standard_normal(n), 110, 4) * np.exp(-t / 2.4) * env * 5.0
    x = sat(1.2 * thump + body + rumble, 2.2) + crack
    x[:int(SR * 0.003)] *= np.linspace(0, 1, int(SR * 0.003))
    return norm(x * np.minimum(1, (7.5 - t) / 0.8))

def echo():
    n, t = T(5.0); x = np.zeros(n)
    for at, g, w in ((0.0, 1.0, 0.5), (0.7, 0.6, 0.7), (1.6, 0.45, 0.9), (2.6, 0.3, 1.2)):
        i = int(SR * at); m = n - i; tt = np.arange(m) / SR
        x[i:] += lp(rng.standard_normal(m), 160, 4) * np.exp(-tt / w) * g * np.minimum(1, tt / 0.08)
    return norm(sat(x * 3, 1.5) * np.minimum(1, (5.0 - t) / 0.6), 0.8)

def rush():
    n, t = T(3.2)
    thump = sweep(22 + 40 * np.exp(-t / 0.08)) * np.exp(-t / 0.35)
    swell = np.minimum(1, t / 0.06) * np.exp(-np.maximum(0, t - 0.15) / 0.7)
    noise = rng.standard_normal(n)
    # the roar sweeps up as the front hits, then back down as it goes past
    fc = 300 + 2500 * np.exp(-((t - 0.25) / 0.35) ** 2)
    roar = np.zeros(n); blk = 1024
    for i in range(0, n, blk):
        f = fc[i]; roar[i:i + blk] = bp(noise[max(0, i - 4096):i + blk], f * 0.5, min(f * 1.8, SR / 2 - 100))[-len(roar[i:i + blk]):]
    low = lp(noise, 180, 3) * 3.0
    grit = hp(np.where(rng.random(n) < 60 / SR, rng.uniform(0.2, 1, n), 0.0), 2000) * (t > 0.4) * np.exp(-np.maximum(0, t - 0.4) / 0.9)
    x = sat(1.4 * thump, 2.0) + (roar * 1.3 + low) * swell + grit * 2.0
    return norm(x * np.minimum(1, (3.2 - t) / 0.5), 0.9)

def heartbeat():
    n, t = T(0.9); x = np.zeros(n)
    for at, g in ((0.0, 1.0), (0.28, 0.7)):
        i = int(SR * at); tt = np.arange(n - i) / SR
        x[i:] += sweep(48 + 30 * np.exp(-tt / 0.03))[:n - i] * np.exp(-tt / 0.09) * g
    return norm(sat(lp(x, 400) * 1.5, 2.5), 0.9)

def write(name, x):
    p = f'audio/amb/{name}_0.ogg'
    with tempfile.TemporaryDirectory() as d:
        w = os.path.join(d, 'a.wav'); sf.write(w, x.astype(np.float32), SR)
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', w, '-c:a', 'libvorbis', '-q:a', '5', p], check=True)
    return round(len(x) / SR, 2)

if __name__ == '__main__':
    meta = json.load(open('audio/amb.json'))
    for name, fn in (('crash_boom', boom), ('crash_echo', echo), ('blast_rush', rush), ('heartbeat', heartbeat)):
        meta[name] = {'n': 1, 'k': 1, 'len': write(name, fn())}
        print(name, meta[name]['len'], 's')
    json.dump(meta, open('audio/amb.json', 'w'), separators=(',', ':'))
