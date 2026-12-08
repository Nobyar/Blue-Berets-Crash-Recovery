# Scores TTS voices for an American accent by the R after a vowel. American English keeps it ("car", "four", "her"),
# which pulls the third formant down to ~1.7-2.1 kHz at the end of the word; British English drops it, so F3 stays
# ~2.4 kHz or higher. Score = median end-of-word F3 of matched words without an R ("cat", "foe", "huh") minus that of
# the R words, in Hz. Kokoro's own US voices score 600-670 and its British bm_george 120; under ~300 reads as British.
# Usage (from the repo root; $MODELS as for gen_vo_supertonic.py):
#   python3 tools/accent_check.py st 0,1,2,3,4,5,6,7,8,9      # Supertonic 3 speakers
#   python3 tools/accent_check.py ko 11,15,16                  # Kokoro v1.0 speakers
# Needs praat-parselmouth.
import os, sys, numpy as np, parselmouth, sherpa_onnx as s
MODELS = os.environ.get('MODELS', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'models'))
R = ["The car.", "Four.", "Her.", "Over there.", "The door.", "Near.", "Your fire.", "Sir."]
C = ["The cat.", "Foe.", "Huh.", "Over that.", "The dough.", "Knee.", "Your file.", "Sit."]

def end_f3(a, sr):
    snd = parselmouth.Sound(np.asarray(a, dtype=np.float64), sr)
    pitch = snd.to_pitch(); fm = snd.to_formant_burg(maximum_formant=5000)
    ts = [t for t in pitch.xs() if pitch.get_value_at_time(t) == pitch.get_value_at_time(t)]   # voiced frames
    if len(ts) < 5: return None
    t0, t1 = ts[0], ts[-1]
    v = [fm.get_value_at_time(3, t) for t in ts if t > t1 - 0.35 * (t1 - t0)]
    v = [x for x in v if x == x]
    return float(np.percentile(v, 25)) if v else None

def score(tts, sid, lower=False):
    med = {}
    for name, words in (('r', R), ('c', C)):
        vals = [end_f3(g.samples, g.sample_rate) for g in (tts.generate(w.lower() if lower else w, sid=sid, speed=1.0) for w in words)]
        med[name] = float(np.median([x for x in vals if x]))
    return med['c'] - med['r'], med

if __name__ == '__main__':
    eng, sids = sys.argv[1], [int(x) for x in sys.argv[2].split(',')]
    if eng == 'ko':
        K = os.path.join(MODELS, 'kokoro-multi-lang-v1_0')
        m = s.OfflineTtsModelConfig(kokoro=s.OfflineTtsKokoroModelConfig(model=f'{K}/model.onnx', voices=f'{K}/voices.bin', tokens=f'{K}/tokens.txt',
            data_dir=f'{K}/espeak-ng-data', dict_dir=f'{K}/dict', lexicon=f'{K}/lexicon-us-en.txt'), num_threads=4)
    else:
        d = os.path.join(MODELS, 'sherpa-onnx-supertonic-3-tts-int8-2026-05-11') + '/'
        m = s.OfflineTtsModelConfig(supertonic=s.OfflineTtsSupertonicModelConfig(duration_predictor=d + 'duration_predictor.int8.onnx',
            text_encoder=d + 'text_encoder.int8.onnx', vector_estimator=d + 'vector_estimator.int8.onnx', vocoder=d + 'vocoder.int8.onnx',
            tts_json=d + 'tts.json', unicode_indexer=d + 'unicode_indexer.bin', voice_style=d + 'voice.bin'), num_threads=4)
    tts = s.OfflineTts(s.OfflineTtsConfig(model=m))
    for sid in sids:
        sc, med = score(tts, sid, lower=eng == 'ko')
        print(f'{eng} speaker {sid}: American-R score {sc:5.0f} Hz ({"American" if sc >= 300 else "British"})  end-F3 without R {med["c"]:.0f}, with R {med["r"]:.0f}', flush=True)
