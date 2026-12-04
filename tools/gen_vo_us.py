import json, re, os, subprocess, numpy as np, soundfile as sf
from scipy import signal
import tts_us as tts
rng=np.random.default_rng(7)
ROLE={'brief':('7949',1.14,0.93),'lead':('580',1.06,0.97),'weapons':('8527',1.02,0.95),'a1':('8705',1.12,1.0),'a2':('1264',1.16,1.03),'a3':('303',1.0,1.0),'tech':('ryan',1.1,1.02),'viewer':('7802',0.94,1.0),'mind':('6099',0.8,1.06)}
NUM=['zero','one','two','three','four','five','six','seven','eight','niner']
def vhash(s):
    h=2166136261
    for ch in s:
        h^=ord(ch); h=(h*16777619)&0xFFFFFFFF
    return np.base_repr(h,36).lower()
def spoken(t):
    if t in '0123456789' and len(t)==1: return NUM[int(t)]+'.'
    t=t.replace('—',', ').replace('…','... ').replace('▒','').replace('BRAVO-1','Bravo One').replace('BRAVO-2','Bravo Two').replace('BRAVO-3','Bravo Three')
    t=t.replace('Bravo-Two','Bravo Two').replace('LZ','L Z').replace('FOB','F O B').replace('SALVAGE','Salvage').replace('HAMMER','Hammer').replace('ORACLE','Oracle')
    t=re.sub(r'\b([A-Z]{3,})\b',lambda m:m.group(1).capitalize(),t)
    t=t.strip()
    if t and t[0].islower(): t=t[0].upper()+t[1:]
    if t and t[-1] not in '.!?,': t+='.'
    return t
def bp(x,sr,lo,hi,order=4):
    sos=signal.butter(order,[lo,hi],btype='band',fs=sr,output='sos'); return signal.sosfilt(sos,x)
def compress(x,sr,thr=0.08,ratio=6,att=0.004,rel=0.09):
    env=np.zeros_like(x); a=np.exp(-1/(sr*att)); r=np.exp(-1/(sr*rel)); e=0
    ax=np.abs(x)
    for i,v in enumerate(ax):
        e=a*e+(1-a)*v if v>e else r*e+(1-r)*v; env[i]=e
    g=np.where(env>thr,(env/thr)**(1/ratio-1),1.0); return x*g
def radio(x,sr,lo=380,hi=3200,drive=2.4,noise=0.012,pitch=1.0):
    if pitch!=1.0:
        n=int(len(x)/pitch); x=signal.resample(x,n)      # lower pitch = longer; speed already compensated in synthesis
    x=x/ (np.abs(x).max()+1e-6)
    x=bp(x,sr,lo,hi); x=compress(x,sr); x=np.tanh(x*drive*3)/np.tanh(drive)
    x=bp(x,sr,lo,hi,2)
    pad=int(sr*0.05); x=np.concatenate([np.zeros(pad),x,np.zeros(int(sr*0.07))])
    nz=bp(rng.standard_normal(len(x)),sr,600,3000,2); nz/=np.abs(nz).max()
    crack=(rng.random(len(x))>0.9993)*rng.standard_normal(len(x))*0.5
    x=x/np.abs(x).max()*0.85+nz*noise*3+bp(crack,sr,800,3000,2)*0.15
    f=int(sr*0.008); x[:f]*=np.linspace(0,1,f); x[-f:]*=np.linspace(1,0,f)
    return x/np.abs(x).max()*0.7
def officer(x,sr,pitch=0.93):
    # the briefing officer: an older man, close to the microphone, worn voice. Pitched down, a parallel rasp band, a touch of
    # vocal-fry amplitude ripple, proximity bass, highs rolled off, and a small dead room. No radio chain.
    n=int(len(x)/pitch); x=signal.resample(x,n); x=x/(np.abs(x).max()+1e-6)
    rasp=bp(x,sr,180,1600,2); rasp=np.tanh(rasp*5.0)*0.2
    t=np.arange(len(x))/sr; fry=1-0.14*(0.5+0.5*np.sign(np.sin(2*np.pi*31*t+0.6*np.sin(2*np.pi*3.1*t))))
    env=np.abs(signal.hilbert(x)); envs=signal.sosfilt(signal.butter(2,30,fs=sr,output='sos'),env); voiced=np.clip(envs/ (envs.max()+1e-9)*3,0,1)
    y=x*(1-0.5*voiced*(1-fry))+rasp*voiced
    sos=signal.butter(2,170,btype='low',fs=sr,output='sos'); y=y+0.6*signal.sosfilt(sos,y)
    sos=signal.butter(3,[70,5200],btype='band',fs=sr,output='sos'); y=signal.sosfilt(sos,y)
    y=compress(y,sr,thr=0.12,ratio=4,att=0.006,rel=0.12)
    m=int(sr*0.28); ir=rng.standard_normal(m)*np.exp(-np.arange(m)/(sr*0.05))*0.14; ir[0]=1.0; y=signal.fftconvolve(y,ir)[:len(y)+m]
    pad=int(sr*0.06); y=np.concatenate([np.zeros(pad),y,np.zeros(int(sr*0.12))]); f=int(sr*0.01); y[:f]*=np.linspace(0,1,f); y[-f:]*=np.linspace(1,0,f)
    return y/np.abs(y).max()*0.8
def whisper(x,sr,pitch=1.06):
    n=int(len(x)/pitch); x=signal.resample(x,n); x=x/(np.abs(x).max()+1e-6)
    sos=signal.butter(4,[250,2600],btype='band',fs=sr,output='sos'); x=signal.sosfilt(sos,x)
    ir=rng.standard_normal(int(sr*0.9))*np.exp(-np.linspace(0,6,int(sr*0.9))); ir=signal.sosfilt(signal.butter(2,1800,fs=sr,output='sos'),ir)
    wet=signal.fftconvolve(x,ir)[:len(x)+int(sr*0.6)]; pre=signal.fftconvolve(x[::-1],ir)[:len(x)+int(sr*0.6)][::-1]
    out=np.zeros(len(x)+int(sr*1.2)); o=int(sr*0.6)
    out[o:o+len(x)]+=x*0.9; out[o:o+len(wet)]+=wet/np.abs(wet).max()*0.5; out[:len(pre)]+=pre/np.abs(pre).max()*0.35
    out+=np.roll(out,int(sr*0.013))*0.4
    f=int(sr*0.05); out[:f]*=np.linspace(0,1,f); out[-f:]*=np.linspace(1,0,f)
    return out/np.abs(out).max()*0.55
lines=json.load(open('lines_all.json')); os.makedirs('out/vo_us',exist_ok=True); meta=json.load(open('out/vo_meta_us.json')) if os.path.exists('out/vo_meta_us.json') else {}
for i,L in enumerate(lines):
    role,text=L['role'],L['text']; key=role+'_'+vhash(text); spk,speed,pitch=ROLE[role]
    if os.path.exists(f'out/vo_us/{key}.mp3') and key in meta: continue
    wav=f'out/vo_us/{key}.wav'; mp3=f'out/vo_us/{key}.mp3'
    if text=='▒': x=rng.standard_normal(int(22050*0.2)); sr=22050; y=bp(x,sr,500,3200); y=y/np.abs(y).max()*0.5
    else:
        sp=spoken(text)
        if not re.search(r'[A-Za-z]',sp): continue
        wh=L.get('whisper') or role=='mind'
        x,sr=tts.synth(sp,spk,speed*(0.82 if wh and role!='mind' else 1.0))
        if len(x)<sr*0.1: print('EMPTY',role,text); continue
        if wh: y=whisper(x,sr,pitch if role=='mind' else 1.0)
        elif role=='brief': y=officer(x,sr,pitch)
        elif role=='viewer': y=radio(x,sr,520,2900,1.7,0.016,pitch)
        else: y=radio(x,sr,360,3300,2.4,0.011,pitch)
        if L.get('cat')=='digit': y=y[int(sr*0.03):len(y)-int(sr*0.05)]
    sf.write(wav,y.astype(np.float32),sr)
    subprocess.run(['ffmpeg','-loglevel','error','-y','-i',wav,'-ac','1','-ar','16000','-c:a','libmp3lame','-b:a','32k',mp3],check=True); os.remove(wav)
    meta[key]={'role':role,'text':text,'dur':round(len(y)/sr,2),'whisper':bool(L.get('whisper') or role=='mind'),'cat':L.get('cat','')}
    if i%40==0: print(i,key,meta[key]['dur'],flush=True); json.dump(meta,open('out/vo_meta_us.json','w'),ensure_ascii=False)
json.dump(meta,open('out/vo_meta_us.json','w'),ensure_ascii=False)
tot=sum(os.path.getsize(f'out/vo_us/{k}.mp3') for k in meta); print(len(meta),'clips',round(tot/1e6,2),'MB', round(sum(m['dur'] for m in meta.values())),'s audio')
