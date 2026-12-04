import sherpa_onnx, json, numpy as np
D='models/vits-piper-en_GB-vctk-medium/espeak-ng-data'
def load(name):
    d=f'voices_us/voice-en-us-{name}'; cfg=sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(vits=sherpa_onnx.OfflineTtsVitsModelConfig(model=f'{d}/en-us-{name}.onnx',lexicon='',tokens=f'{d}/tokens.txt',data_dir=D,noise_scale=0.6,noise_scale_w=0.75,length_scale=1.0),num_threads=2,provider='cpu'),max_num_sentences=4)
    return sherpa_onnx.OfflineTts(cfg), json.load(open(f'{d}/en-us-{name}.onnx.json')).get('speaker_id_map',{})
LIB,LSPK=load('libritts-high'); RYAN,_=load('ryan-high')
def synth(text, spk, speed=1.0):
    if spk=='ryan': a=RYAN.generate(text, sid=0, speed=speed)
    else: a=LIB.generate(text, sid=LSPK[spk] if spk in LSPK else int(spk), speed=speed)
    return np.array(a.samples,dtype=np.float32), a.sample_rate
