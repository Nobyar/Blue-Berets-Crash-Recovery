# Voices the opening briefing for the Godot build's main menu (godot/scripts/briefing.gd): every paragraph of
# godot/data/briefing.json becomes godot/audio/brief/brief_<vhash>.mp3, and its clip name and length go back into the json.
#   MODELS=/path/to/models python3 tools/gen_brief.py
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
args = sys.argv[1:]; sys.argv = sys.argv[:1]
import numpy as np, librosa
import gen_vo_kokoro as V, gen_vo_pocket as GP, gen_vo_supertonic as S
DATA = 'godot/data/briefing.json'; OUT = 'godot/audio/brief'
VOICE = ('st', 6, 0.92)   # the briefing officer: Supertonic M2, unhurried
SR, KBPS = 24000, '64k'

def process(x, sr):
    return V.officer(x, sr)

def main():
    d = json.load(open(DATA)); S.VOICE = {'brief': VOICE}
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
