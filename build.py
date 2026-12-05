import glob
js="\n".join(open(f).read() for f in sorted(glob.glob('src/0*.js')))
t=open('src/index.tpl.html').read()
open('docs/index.html','w').write(t.replace('__THREE__','https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.min.js').replace('__ADDONS__','https://cdn.jsdelivr.net/npm/three@0.160.0/examples/jsm/').replace('__JS__',js))
print(len(js),'bytes js')

import shutil, os
for f in ('audio.json','voices.json'):
    if os.path.exists(f): shutil.copy(f,'docs/'+f)
# self-hosted imagery (main-menu globe textures)
if os.path.isdir('img'):
    shutil.copytree('img','docs/img',dirs_exist_ok=True)
