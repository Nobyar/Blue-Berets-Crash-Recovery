import json, base64, subprocess, os, tempfile
old=json.load(open('/home/claude/bb/audio.json'))
roles=('lead_','viewer_','weapons_','a1_','a2_','a3_','tech_','mind_','brief_')
sfx={k:v for k,v in old['clips'].items() if not k.startswith(roles)}
sfxdur={k:v for k,v in old['dur'].items() if not k.startswith(roles)}
meta=json.load(open('out/vo_meta_us.json'))
clips={}; dur={}; tmp=tempfile.mkdtemp()
for k,m in meta.items():
    src=f'out/vo_us/{k}.mp3'; br='32k' if m['role'] in('brief','mind') else '24k'
    out=f'{tmp}/{k}.mp3'; subprocess.run(['ffmpeg','-loglevel','error','-y','-i',src,'-ac','1','-ar','16000','-c:a','libmp3lame','-b:a',br,out],check=True)
    clips[k]=base64.b64encode(open(out,'rb').read()).decode(); dur[k]=m['dur']
pre=[k for k in old['pre'] if k in sfx]
json.dump({'v':2,'loops':old['loops'],'dur':sfxdur,'pre':pre,'clips':sfx},open('/home/claude/bb/audio.json','w'))
json.dump({'v':2,'dur':dur,'clips':clips},open('/home/claude/bb/voices.json','w'))
print('sfx',len(sfx),os.path.getsize('/home/claude/bb/audio.json')/1e6,'MB  voices',len(clips),os.path.getsize('/home/claude/bb/voices.json')/1e6,'MB')
