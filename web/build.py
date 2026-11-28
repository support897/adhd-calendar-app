"""Builds web/dist from web/src. Run: python3 web/build.py
Join order matters: later files override earlier ones (mockup v8 order), then
web-only layers: pace-sync.js (data + auth), pace-web.js (responsive shell)."""
import os,shutil
here=os.path.dirname(os.path.abspath(__file__)); S=here+'/src'; D=here+'/dist'
shutil.rmtree(D,ignore_errors=True); os.makedirs(D+'/assets')
for f in os.listdir(here+'/assets'): shutil.copy(here+'/assets/'+f,D+'/assets/'+f)
css=open(S+'/a.css').read().replace('FONT1','assets/BricolageGrotesque.ttf').replace('FONT2','assets/Manrope.ttf')
for extra in ['web.css']:
    p=S+'/'+extra
    if os.path.exists(p): css+='\n'+open(p).read()
order='skip b c d e f g h i j k'.split()
js=''.join(open(f'{S}/{n}.js').read()+'\n' for n in order)
for extra in ['pace-sync','pace-web']:
    p=f'{S}/{extra}.js'
    if os.path.exists(p): js+=open(p).read()+'\n'
shell=open(here+'/shell.html').read()
html=shell.replace('/*CSS*/',css).replace('/*JS*/',js)
open(D+'/index.html','w').write(html)
for f in ['firebase-config.js','firebase.js']: shutil.copy(S+'/'+f,D+'/'+f)
shutil.copy(here+'/manifest.webmanifest',D+'/manifest.webmanifest') if os.path.exists(here+'/manifest.webmanifest') else None
print('built',len(html))
