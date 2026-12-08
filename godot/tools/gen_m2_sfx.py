"""The M2 .50 cal (Raybon, Dec 8: "bassy, big booms for each round and accurate timing for a large weapon like that"):
  audio/sfx/m2_loop.ogg    40 rounds at the M2's cyclic rate (550 rpm, one every 109.1 ms), each one a little different,
                           a seamless loop: it plays while the trigger is held, so the cadence is exact whatever the
                           frame rate (shots drawn per frame would land on 100/133 ms steps at 30 fps)
  audio/sfx/m2_tail.ogg    the last round's boom rolling away, played as the loop fades on release
  audio/sfx/m2_far_loop.ogg / m2_far_tail.ogg   the same heard from another truck: duller, more slap-back
One round: a supersonic crack, the muzzle blast, a deep falling thump (with harmonics, so phone speakers carry it),
the bolt slamming home a beat later, and an open-air tail.
python3 tools/gen_m2_sfx.py   (from godot/)"""
import os, subprocess, tempfile
import numpy as np, soundfile as sf
from scipy import signal
SR = 44100
RPM = 550.0
GAP = 60.0 / RPM
N_LOOP = 40
rng = np.random.default_rng(50)
def lp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'low', fs=SR, output='sos'), x)
def hp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'high', fs=SR, output='sos'), x)
def bp(x, a, b, o=2): return signal.sosfilt(signal.butter(o, [a, b], 'band', fs=SR, output='sos'), x)
def sat(x, d): return np.tanh(x * d) / np.tanh(d)
def sweep(f): return np.sin(2 * np.pi * np.cumsum(f) / SR)

def round_(far=False, tail_only=False):
    L = 1.2
    n = int(SR * L); t = np.arange(n) / SR
    k = rng.uniform(0.9, 1.1)
    crack = hp(rng.standard_normal(n), 1800) * np.exp(-t / 0.004) * 1.1
    blast = bp(rng.standard_normal(n), 140, 2600) * np.exp(-t / 0.028) * 1.6
    thump = sweep(42 * k + 110 * np.exp(-t / 0.022)) * np.exp(-t / 0.17) * 1.5
    body = lp(rng.standard_normal(n), 420, 3) * np.exp(-t / 0.08) * 2.2
    x = sat(thump + body + blast, 2.4) + crack
    # the bolt slamming home, ~18 ms on: a dull clack and a short ring off the receiver
    i = int(SR * rng.uniform(0.016, 0.021)); m = n - i; tt = np.arange(m) / SR
    x[i:] += bp(rng.standard_normal(m), 1800, 5200) * np.exp(-tt / 0.006) * 0.35
    x[i:] += np.sin(2 * np.pi * rng.uniform(1700, 2100) * tt) * np.exp(-tt / 0.03) * 0.08
    # open-air tail: the report rolling off across the ground
    env = np.interp(t, np.linspace(0, L, 16), rng.uniform(0.6, 1.0, 16))
    tail = lp(rng.standard_normal(n), 260, 3) * np.exp(-t / 0.32) * env * 1.4 * np.minimum(1, t / 0.03)
    x = x + sat(tail, 1.5)
    if tail_only:
        x = sat(tail * 1.3, 1.5) + thump * np.minimum(1, t / 0.02) * 0.25
    if far:
        x = lp(x, 1400, 2) * 1.2
        j = int(SR * 0.21); x[j:] += lp(x[:-j], 500) * 0.35   # slap-back off the terrain
    x[:int(SR * 0.0015)] *= np.linspace(0, 1, int(SR * 0.0015))
    return x * np.minimum(1, (L - t) / 0.3)

def loop(far):
    n = int(round(SR * GAP * N_LOOP))
    x = np.zeros(n)
    for r in range(N_LOOP):
        s = round_(far)
        at = int(round(SR * GAP * r + rng.normal(0, 0.0008) * SR)) % n   # a few tenths of a ms of mechanical play
        idx = (at + np.arange(len(s))) % n   # tails wrap round the end, so the loop is seamless
        np.add.at(x, idx, s * rng.uniform(0.92, 1.0))
    return x

def save(x, name, peak=0.95):
    x = x / (np.abs(x).max() + 1e-9) * peak
    os.makedirs('audio/sfx', exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        w = os.path.join(d, 'a.wav'); sf.write(w, x.astype(np.float32), SR)
        p = f'audio/sfx/{name}.ogg'
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', w, '-c:a', 'libvorbis', '-q:a', '6', p], check=True)
        print(p, f'{len(x) / SR:.2f} s', os.path.getsize(p) // 1024, 'KB')

save(loop(False), 'm2_loop')
save(round_(False, True), 'm2_tail', 0.6)
save(loop(True), 'm2_far_loop')
save(round_(True, True), 'm2_far_tail', 0.6)
