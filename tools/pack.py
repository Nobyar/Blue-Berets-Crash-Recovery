# Packs tools/out/vo/*.mp3 (from gen_vo_kokoro.py) into the two files the game loads. Run from the repo root:
#   python3 tools/pack.py
# audio.json keeps the effects and gets the briefing officer's lines, so the opening briefing has its voice as soon as the
# small pack arrives; every other role goes into voices.json, which loads in the background.
import json, base64, os
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out')
ROLES = ('lead_', 'viewer_', 'weapons_', 'a1_', 'a2_', 'a3_', 'tech_', 'mind_', 'brief_')
old = json.load(open('audio.json'))
sfx = {k: v for k, v in old['clips'].items() if not k.startswith(ROLES)}
sfxdur = {k: v for k, v in old['dur'].items() if not k.startswith(ROLES)}
meta = json.load(open(os.path.join(OUT, 'vo_meta.json')))
clips, dur = {}, {}
for k, m in meta.items():
    b = base64.b64encode(open(os.path.join(OUT, 'vo', k + '.mp3'), 'rb').read()).decode()
    if m['role'] == 'brief': sfx[k] = b; sfxdur[k] = m['dur']
    else: clips[k] = b; dur[k] = m['dur']
# base-camp chatter (tools/gen_camp.py) is not in vo_meta: carry it over from the current voices.json
if os.path.exists('voices.json'):
    ov = json.load(open('voices.json'))
    for k, v in ov['clips'].items():
        if k.startswith('camp_'): clips[k] = v; dur[k] = ov['dur'][k]
pre = [k for k in old['pre'] if k in sfx]
json.dump({'v': 2, 'loops': old['loops'], 'dur': sfxdur, 'pre': pre, 'clips': sfx}, open('audio.json', 'w'))
json.dump({'v': 2, 'dur': dur, 'clips': clips}, open('voices.json', 'w'))
print('audio.json', len(sfx), 'clips', round(os.path.getsize('audio.json') / 1e6, 2), 'MB   voices.json', len(clips), 'clips', round(os.path.getsize('voices.json') / 1e6, 2), 'MB')
