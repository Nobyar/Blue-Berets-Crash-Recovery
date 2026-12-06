# Renders every line in tools/out/lines_all.json (made by tools/collect_lines.mjs) with Kyutai's Pocket TTS (sherpa-onnx), then runs
# each role's chain from gen_vo_kokoro.py (field radio, Oracle's long link, the officer's dry desk mic, the whisper). Pocket TTS
# clones a short reference recording, and it copies how that recording is spoken as well as who is speaking: a calm reference gives
# a calm read, a raised one gives a raised read. So each character has up to three references in tools/voices/ (<role>_<tier>.mp3):
#   calm    banter, war stories, base camp, the briefing, Oracle in the tent
#   tense   working the radio on the mission: orders, calls, coordinates, Oracle under strain
#   shout   the fight after the crash: contact, man down, break contact, fire in the hole
# and tier() picks one per line. Run from the repo root:
#   python3 tools/gen_vo_pocket.py [--only brief,lead] [--tier shout] [--cat ops,psi,brief,other] [--force] [--refs]
# --refs rebuilds the references (needs the Kokoro model too, see build_refs()); without it the committed ones are used, so a
# new line sounds like the rest of the cast. Every clip is transcribed with Whisper and re-rendered (up to TAKES times) when the
# words do not match the text; whatever still does not match is listed at the end.
# Needs sherpa-onnx (>= 2.0), numpy, scipy, soundfile, pyworld, ffmpeg, and in $MODELS (default tools/models):
#   sherpa-onnx-pocket-tts-2026-01-26, sherpa-onnx-whisper-small.en, and for --refs kokoro-multi-lang-v1_0
# all from https://github.com/k2-fsa/sherpa-onnx/releases (tts-models / asr-models).
import json, re, os, sys, subprocess, tempfile, numpy as np, soundfile as sf
from scipy import signal
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_vo_kokoro as V
import sherpa_onnx, pyworld

HERE = os.path.dirname(os.path.abspath(__file__)); OUT = V.OUT; REFS = os.path.join(HERE, 'voices')
MODELS = os.environ.get('MODELS', os.path.join(HERE, 'models'))
args = sys.argv[1:]; FORCE = '--force' in args
ONLY = set(args[args.index('--only') + 1].split(',')) if '--only' in args else None
TIER = set(args[args.index('--tier') + 1].split(',')) if '--tier' in args else None
CAT = set(args[args.index('--cat') + 1].split(',')) if '--cat' in args else None
# --shard i/n renders every n-th line only, so n runs (each with THREADS cores and its own VO_META) can share a machine
SHARD = tuple(map(int, args[args.index('--shard') + 1].split('/'))) if '--shard' in args else None
TAKES = int(os.environ.get("TAKES", 5))
# Pocket TTS is unreliable on very short input (a lone digit or word comes out as something else), so digits and the one-word
# coordinate fragments are read by Kokoro, as are the few lines Pocket never gets right in TAKES tries (meta engine 'kokoro')
KOKORO_ONLY = {'Bearing', 'Range', 'meters.', 'High.'}
TEAM = ('lead', 'a1', 'a2', 'a3', 'tech', 'weapons')

# ---- how hard each line is delivered ----
# post-crash lines that carry no '!' in the text but are said under fire or in shock
URGENT = {
  'Charge is on the hatch. Everybody back.', 'Hatch is open. Hold your fire until you see hands.', 'Tango down. I think it is down.',
  'Target down. Do not approach.', 'One down. Scanning.', 'Good hit. It is not moving. …Is it?',
}
# shaken rather than shouting: what they see at the wreck and in the dark. These keep the tense read even when the text has a '!'
SHAKEN = {
  "Hatch is open. There's one still in the seat. It's… part of the seat.", "Oh, God. It's grown into the wall.",
  'Light just came on inside the hull. Nobody touched it. Nobody is in there.', 'Bravo-Two, your feed just dropped. Bravo-Two, respond.',
  'Bravo Two. I am here. Something crossed the lens. Camera is dead.', 'The bag moved. I zipped it myself and the bag just moved.',
  'Lights are dead. All of them. Mine too.', "One in custody. Hood it. Don't look it in the eyes.", 'It is making passes at us. No fire. Stay on it.',
}
# Oracle's lines that come while the craft fights back or the occupants are loose: strained, not calm
VIEWER_TENSE = ('PSI.push', 'PSI.airHint.fail', 'PSI.fall', 'PSI.hostile', 'PSI.under', 'PSI.gone', 'PSI.still', 'PSI.flee', 'PSI.lz',
                'PSI.done', 'SUMMON.near', 'SUMMON.pull')

# which part of the cast a line belongs to: ops = the operators' own radio, psi = Oracle and the tent, brief = the opening
# briefing, other = the spotters' contact calls and the coordinate words and digits everyone strings together, and the voices
# in your head
FRAG = {'Bearing', 'Range', 'meters.', 'Low on the horizon.', 'High.', 'Almost overhead.'}
def cat(L):
    role = L['role']
    if role == 'brief': return 'brief'
    if role == 'viewer': return 'psi'
    if role == 'mind': return 'other'
    if L.get('grp', '').startswith(('SUMMON.spot', 'SUMMON.tok')) or L.get('cat') == 'digit' or L['text'] in FRAG: return 'other'
    return 'ops'

def tier(L):
    role, text, grp = L['role'], L['text'], L.get('grp', '')
    if role == 'mind' or L.get('whisper'): return 'whisper'
    if role == 'brief': return 'calm'
    if role == 'viewer': return 'tense' if grp.startswith(VIEWER_TENSE) or '!' in text else 'calm'
    if grp.startswith('OPLINES.'): return 'calm'
    if text in SHAKEN: return 'tense'
    if '!' in text or text in URGENT: return 'shout'
    return 'tense'

# ---- the cast ----
# Kokoro voice (speaker id, speed) each reference is grown from, so every character keeps the voice the game has had
KOKORO = {'brief': (17, 0.92), 'lead': (16, 1.0), 'weapons': (14, 0.96), 'a1': (18, 1.05), 'a2': (15, 1.04), 'a3': (12, 0.95),
          'tech': (11, 1.03), 'viewer': (3, 0.92), 'mind': (6, 0.85)}
# what the reference says. The first text is read by Kokoro and raised by effort(); Pocket TTS then re-speaks the second
# text from it twice over (each pass from the last), which keeps the voice and the energy but leaves Kokoro's flat, even
# rhythm behind.
SEED = {
  'calm': ("Yeah, I remember that one. We sat in the truck for six hours waiting on the helicopter, and nobody said a word. Funny, the things that stay with you.",
           "Honestly? I like the quiet before we roll out. Coffee's bad, the sand gets in everything, but for an hour nobody's shooting at anybody. I'll take it."),
  'tense': ("Copy that. Moving up on the left side now. Keep your spacing, watch the tree line, and call it the second you see movement. Stay on the net.",
            "Okay, listen. It's coming in low from the east. Nobody fires until I say. Eyes up, keep the trucks moving, and stay off the radio unless you have it."),
  'shout': ("Contact! Contact left! Get down, get down! Move to the rocks, now! Covering fire! Go, go, go!",
            "They're on us! Get down! Get back from the hull, now! Move! Move! I need covering fire on the left! Go!"),
}
SEED_ROLE = {
  ('viewer', 'calm'): ("I can see it. It is far away, and it is very cold there. It does not know we are looking yet. Give me a moment. I need it quiet.",
                       "There is a field, and a long road, and something sitting very still beside it. It is patient. I am tired, but I can hold it a while longer."),
  ('viewer', 'tense'): ("It is closer now. It is angry, and it is looking for us. I can feel it pushing back. Hold on to it. Do not let it go.",
                        "It knows. It is pushing back on all three of us. It is hurting. I can hold it, but not for long. Please, get it down. Hurry."),
  ('brief', 'calm'): ("Good evening. What you are about to hear does not leave this room. Every name in this file has been changed, and every one of you has signed for it.",
                      "For a long time, all we could do was watch them come and go. That is no longer the case. You will be told what you need, and nothing more."),
  ('mind', 'whisper'): ("you should not be here. we can see you. come closer. closer. we have been waiting such a long time for you.",
                        "do not open it. it is listening. it remembers you. it remembers all of you. stay with us, below, where it is quiet."),
}
# how far effort() raises each tier: (semitones up, formant shift, extra presence dB above 500 Hz, pitch-movement spread)
EFFORT = {'calm': (0, 1, 0, 1), 'tense': (2.0, 1.03, 4, 1.15), 'shout': (5.0, 1.08, 9, 1.35), 'whisper': (0, 1, 0, 1)}
EFFORT_ROLE = {('viewer', 'tense'): (1.5, 1.02, 3, 1.15), ('a2', 'shout'): (6.0, 1.09, 9, 1.4), ('a3', 'shout'): (4.0, 1.06, 8, 1.25)}
NEEDS = {r: ('calm', 'tense', 'shout') for r in TEAM} | {'viewer': ('calm', 'tense'), 'brief': ('calm',), 'mind': ('whisper',)}

def effort(x, sr, semis, formant, tilt_db, spread, fp=5.0):
    # a calm read turned into a raised one with WORLD: pitch up and moving more, the vowels opened (formants pushed up, as when
    # a mouth opens wider to shout) and the spectrum flattened towards the top, which is what extra vocal effort does to a voice.
    # Only used on the seed reference; Pocket TTS re-speaks it, so the vocoder's own buzz never reaches a game clip.
    if semis == 0 and formant == 1 and tilt_db == 0: return x
    x = np.ascontiguousarray(x, dtype=np.float64)
    f0, t = pyworld.harvest(x, sr, f0_floor=60, f0_ceil=600, frame_period=fp); sp = pyworld.cheaptrick(x, f0, t, sr); ap = pyworld.d4c(x, f0, t, sr)
    v = f0 > 0; lf = np.log2(np.where(v, f0, 1)); c = np.median(lf[v])
    nf = np.where(v, 2 ** (c + semis / 12 + (lf - c) * spread), 0)
    fr = np.linspace(0, sr / 2, sp.shape[1]); sp2 = np.array([np.interp(np.clip(fr / formant, 0, sr / 2), fr, row) for row in sp])
    sp2 *= (10 ** (tilt_db * np.clip((fr - 500) / 3000, 0, 1) / 10))[None, :]
    y = pyworld.synthesize(nf, sp2, ap, sr, fp); return y / np.abs(y).max() * 0.9

def f0med(y, sr):
    x = np.ascontiguousarray(y, dtype=np.float64); f0, t = pyworld.dio(x, sr, f0_floor=60, f0_ceil=600, frame_period=5); f0 = pyworld.stonemask(x, f0, t, sr)
    return float(np.median(f0[f0 > 0])) if (f0 > 0).sum() > 5 else 0.0
def tilt(y, sr):
    S = np.abs(np.fft.rfft(y)) ** 2; f = np.fft.rfftfreq(len(y), 1 / sr); return float(10 * np.log10(S[(f > 1000) & (f < 4000)].sum() / (S[f < 1000].sum() + 1e-9)))

def load_mp3(p):
    with tempfile.TemporaryDirectory() as td:
        w = os.path.join(td, 'a.wav'); subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', p, '-ac', '1', w], check=True); y, sr = sf.read(w, dtype='float32')
    return y, sr
def save_mp3(p, y, sr, rate=None, kbps='64k'):
    with tempfile.TemporaryDirectory() as td:
        w = os.path.join(td, 'a.wav'); sf.write(w, np.asarray(y, dtype=np.float32), sr)
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', w, '-ac', '1', '-ar', str(rate or sr), '-c:a', 'libmp3lame', '-b:a', kbps, p], check=True)

def engines(kokoro=False):
    P = os.path.join(MODELS, 'sherpa-onnx-pocket-tts-2026-01-26'); W = os.path.join(MODELS, 'sherpa-onnx-whisper-small.en'); n = int(os.environ.get('THREADS', os.cpu_count() or 2))
    pocket = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(pocket=sherpa_onnx.OfflineTtsPocketModelConfig(
        lm_flow=f'{P}/lm_flow.onnx', lm_main=f'{P}/lm_main.onnx', encoder=f'{P}/encoder.onnx', decoder=f'{P}/decoder.onnx', text_conditioner=f'{P}/text_conditioner.onnx',
        vocab_json=f'{P}/vocab.json', token_scores_json=f'{P}/token_scores.json'), num_threads=n)))
    asr = sherpa_onnx.OfflineRecognizer.from_whisper(encoder=f'{W}/small.en-encoder.int8.onnx', decoder=f'{W}/small.en-decoder.int8.onnx', tokens=f'{W}/small.en-tokens.txt', num_threads=n)
    kok = None
    if kokoro:
        K = V.K; lex = V.lexicon()[0]
        kok = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(
            model=f'{K}/model.onnx', voices=f'{K}/voices.bin', tokens=f'{K}/tokens.txt', data_dir=f'{K}/espeak-ng-data', dict_dir=f'{K}/dict', lexicon=lex), num_threads=n)))
    return pocket, asr, kok

def hear(asr, y, sr):
    y16 = signal.resample_poly(y, 16000, sr).astype(np.float32); s = asr.create_stream(); s.set_option('max_tokens_per_second', '20'); s.accept_waveform(16000, y16); asr.decode_stream(s); return s.result.text.strip()
def pocket_text(sp):
    # spellings Pocket TTS says right: it reads "psionic" as sonic/ionic, "psy-onic" as psionic
    return re.sub(r'\b([Pp])sionic', lambda m: m.group(1) + 'sy-onic', sp)
def joined(sp):
    # Pocket TTS renders each sentence on its own and tends to clip the last word of a short one; joining the sentences of a
    # short line with commas keeps it one breath, so the alternate takes try that
    return re.sub(r'([a-z])\. (?=[A-Z])', r'\1, ', sp) if len(sp.split()) <= 14 else sp
def say(pocket, text, ref, rsr, speed=1.0):
    g = sherpa_onnx.GenerationConfig(); g.reference_audio = ref.tolist(); g.reference_sample_rate = rsr; g.speed = speed
    a = pocket.generate(text, g); return np.array(a.samples, dtype=np.float64), a.sample_rate
CARRIER = ('Okay.', 'Over.')
def say_line(pocket, text, ref, rsr):
    # Pocket TTS swallows or garbles the first word it says ("Pulse away" comes out "...away", "Hatch" as "Match") and often
    # clips the last one, so every line is said between a throwaway "Okay." and "Over." and cut at the pauses round them.
    # Returns every plausible cut (each pause in the first and last 1.2 s); the caller keeps the one Whisper hears best.
    y, sr = say(pocket, f'{CARRIER[0]} {text} {CARRIER[1]}', ref, rsr)
    fr = int(sr * 0.01); n = len(y) // fr
    if n < 40: return [], sr
    e = np.array([np.sqrt(np.mean(y[i * fr:(i + 1) * fr] ** 2)) for i in range(n)]); db = 20 * np.log10(e / (e.max() + 1e-9) + 1e-9); quiet = db < max(-28, np.percentile(db, 10) + 8)
    starts, ends = [], []; run = 0
    for i in range(15, min(n - 20, 120)):
        run = run + 1 if quiet[i] else 0
        if run >= 4 and not quiet[i + 1]: starts.append(i - 1)
    run = 0
    for i in range(n - 12, max(n - 120, 20), -1):
        run = run + 1 if quiet[i] else 0
        if run >= 4 and not quiet[i - 1]: ends.append(i + 1)
    # a breathy or run-on read may never fall silent between the carrier and the line: then try the quietest moment instead
    sm = np.convolve(e, np.ones(5) / 5, 'same')
    starts.append(20 + int(np.argmin(sm[20:min(n - 20, 110)]))); ends.append(max(n - 110, 30) + int(np.argmin(sm[max(n - 110, 30):n - 12])))
    starts = list(dict.fromkeys(starts))[:3]; ends = list(dict.fromkeys(ends))[:3]
    return [y[s0 * fr:s1 * fr] for s0 in starts for s1 in ends if s1 - s0 >= 15], sr

def build_refs(only=None):
    pocket, asr, kok = engines(kokoro=True); os.makedirs(REFS, exist_ok=True)
    for role, tiers in NEEDS.items():
        if only and role not in only: continue
        sid, speed = KOKORO[role]
        for tr in tiers:
            seed, grow = SEED_ROLE.get((role, tr), SEED.get(tr, SEED['calm']))
            a = kok.generate(seed, sid=sid, speed=speed * (1.08 if tr == 'shout' else 1)); sr = a.sample_rate
            ref = effort(V.trim(np.array(a.samples, dtype=np.float64), sr), sr, *EFFORT_ROLE.get((role, tr), EFFORT[tr]))
            target = f0med(ref, sr)
            for rnd in range(2):
                best = None
                for _ in range(6):
                    y, ysr = say(pocket, grow, ref, sr); y = V.trim(y, ysr)
                    e = V.wer(grow, hear(asr, y, ysr)); f = f0med(y, ysr)
                    # keep the take that says the words and stays nearest the seed's pitch: Pocket TTS drifts (calm takes wander
                    # up, shouted ones climb into a squeal), so a round that strays more than 15% (a shout: drops 15% or climbs past 35%) is thrown away
                    sc = e * 4 + abs(np.log2(max(f, 1) / max(target, 1))) * 10
                    if best is None or sc < best[0]: best = (sc, y, ysr, e, f)
                dv = np.log2(max(best[4], 1) / target); ok = best[3] <= 0.15 and -0.2 < dv < (0.45 if tr == 'shout' else 0.2)
                print(role, tr, 'round', rnd + 1, 'wer', round(best[3], 2), 'f0', round(best[4]), 'target', round(target), 'tilt', round(tilt(best[1], best[2]), 1), 'kept' if ok else 'dropped', flush=True)
                if ok: ref, sr = best[1], best[2]
            save_mp3(os.path.join(REFS, f'{role}_{tr}.mp3'), ref / np.abs(ref).max() * 0.9, sr)

# ---- the chains: how each tier sounds once it leaves the speaker's mouth ----
def chain(role, tr):
    if role == 'brief': return V.officer
    if tr == 'whisper': return V.whisper
    if role == 'viewer': return lambda x, sr: V.radio(x, sr, 340, 3000, 1.3 if tr == 'calm' else 1.6, 0.011, 2.0)
    # a shouted transmission overdrives the handset's mic preamp: more drive, more presence, the AGC pinned
    d = {'calm': (1.3, 0.005, 2.5), 'tense': (1.8, 0.006, 3.5), 'shout': (3.2, 0.007, 5.0)}[tr]
    return lambda x, sr: V.radio(x, sr, 300, 3400, *d)

def main():
    if '--refs' in args: build_refs(ONLY); return
    pocket, asr, kok = engines(kokoro=True)
    refs = {}
    for f in os.listdir(REFS):
        if f.endswith('.mp3'): refs[f[:-4]] = load_mp3(os.path.join(REFS, f))
    lines = json.load(open(os.path.join(OUT, 'lines_all.json')))
    os.makedirs(os.path.join(OUT, 'vo'), exist_ok=True); mp = os.environ.get('VO_META', os.path.join(OUT, 'vo_meta.json'))   # a second run in parallel keeps its own
    meta = json.load(open(mp)) if os.path.exists(mp) else {}
    bad = []; n = 0
    for L in lines:
        role, text = L['role'], L['text']; key = role + '_' + V.vhash(text); tr = tier(L)
        if ONLY and role not in ONLY: continue
        if TIER and tr not in TIER: continue
        if CAT and cat(L) not in CAT: continue
        if SHARD and int(V.vhash(key), 36) % SHARD[1] != SHARD[0]: continue
        if not FORCE and meta.get(key, {}).get('tier') and os.path.exists(os.path.join(OUT, 'vo', key + '.mp3')): continue
        sp = V.spoken(text); digit = L.get('cat') == 'digit'
        if not re.search(r'[A-Za-z]', sp): continue
        ref, rsr = refs.get(f'{role}_{tr}') or refs[f'{role}_calm']   # Oracle dropping to a whisper: her calm voice, whispered by the chain
        best = None; eng = 'pocket'
        if not digit and text not in KOKORO_ONLY:
            for k in range(TAKES):
                cuts, sr = say_line(pocket, pocket_text(sp if k % 2 == 0 else joined(sp)), ref, rsr)
                for y in cuts:
                    y = V.trim(y, sr)
                    if len(y) < sr * 0.12: continue
                    heard = hear(asr, y, sr); e = V.wer(text, heard)
                    # a take that runs far longer than the words need has repeated or invented something
                    exp = 0.35 + len(sp) * 0.068; long = len(y) / sr > exp * 1.7 + 0.6
                    # and a take whose cut left a bit of the carrier ("...stay on it. Over.") is no good however few words that is
                    hw = V.wnorm(heard); left = bool(hw) and (hw[-1] in ('over', 'ober', 'power') or hw[0] in ('okay', 'ok')) and V.wnorm(text)[-1] != hw[-1]
                    sc = e + (0.5 if long else 0) + (0.6 if left else 0)
                    if best is None or sc < best[0]: best = (sc, y, sr, e, heard)
                    if sc <= 0.08: break
                if best and best[0] <= 0.08: break
        if best is None or best[0] > 0.2:
            # Kokoro: the line's own voice, plainly read, but every word right
            sid, speed = KOKORO[role]
            for m in ((1.0, 0.92, 1.08) if not digit else (1.0,)):
                a = kok.generate(V.spoken(text), sid=sid, speed=speed * m * (1.06 if tr == 'shout' else 1)); y = V.trim(np.array(a.samples, dtype=np.float64), a.sample_rate); sr = a.sample_rate
                if len(y) < sr * 0.1: continue
                heard = hear(asr, y, sr); e = V.wer(text, heard) if not digit else 0.0
                if best is None or e < best[0] or eng == 'pocket': best = (e, y, sr, e, heard); eng = 'kokoro'
                if e <= 0.08: break
        if best is None: print('EMPTY', key, text); continue
        sc, y, sr, e, heard = best
        if sc > 0.12: bad.append((round(sc, 2), key, text, heard))
        y = chain(role, tr)(y, sr)
        if digit: y = y[int(sr * 0.02):len(y) - int(sr * 0.04)]
        hi = role == 'brief' or tr == 'whisper'
        save_mp3(os.path.join(OUT, 'vo', key + '.mp3'), y, sr, 22050 if hi else 16000, '40k' if hi else '24k')
        meta[key] = {'role': role, 'text': text, 'dur': round(len(y) / sr, 2), 'whisper': tr == 'whisper', 'cat': L.get('cat', ''), 'wer': round(e, 2), 'tier': tr, 'cat2': cat(L), 'engine': eng}
        n += 1
        if n % 10 == 0: print(n, key, tr, meta[key]['dur'], flush=True); json.dump(meta, open(mp, 'w'), ensure_ascii=False)
    keep = {L['role'] + '_' + V.vhash(L['text']) for L in lines}
    meta = {k: v for k, v in meta.items() if k in keep}
    json.dump(meta, open(mp, 'w'), ensure_ascii=False)
    print(n, 'rendered;', len(meta), 'clips', round(sum(m['dur'] for m in meta.values())), 's audio')
    if bad:
        print(len(bad), 'lines Whisper did not hear cleanly (score, key, text, heard):')
        for b in sorted(bad, reverse=True): print(' ', *b)

if __name__ == '__main__': main()
