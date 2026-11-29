"""Builds web/dist from web/src. Run: python3 web/build.py
Join order matters: later files override earlier ones (mockup v8 order), then
web-only layers: pace-sync.js (data + auth), pace-web.js (responsive shell)."""
import json,os,shutil
here=os.path.dirname(os.path.abspath(__file__)); S=here+'/src'; D=here+'/dist'
shutil.rmtree(D,ignore_errors=True); os.makedirs(D+'/assets')
for f in os.listdir(here+'/assets'): shutil.copy(here+'/assets/'+f,D+'/assets/'+f)
css=open(S+'/a.css').read().replace('FONT1','assets/BricolageGrotesque.ttf').replace('FONT2','assets/Manrope.ttf')
for extra in ['web.css']:
    p=S+'/'+extra
    if os.path.exists(p): css+='\n'+open(p).read()
order='skip b c d e f g h i j k'.split()
js=''.join(open(f'{S}/{n}.js').read()+'\n' for n in order)
# Reuse the proven natural-language parser from the older web app.
legacy_logic=os.path.join(os.path.dirname(here),'logic.js')
if os.path.exists(legacy_logic): js+=open(legacy_logic).read()+'\n'
for extra in ['pace-sync','pace-cal','pace-add','pace-web']:
    p=f'{S}/{extra}.js'
    if os.path.exists(p): js+=open(p).read()+'\n'
legacy_fit="function fit(){const p=$('#phone');if(innerWidth<=500){p.style.zoom=1;return}p.style.zoom=Math.min(1.15,(innerHeight-16)/872,(innerWidth-40)/415)}"
js=js.replace(legacy_fit,'').replace("addEventListener('resize',fit);",'').replace('(mockup)','')
shell=open(here+'/shell.html').read()
html=shell.replace('/*CSS*/',css).replace('/*JS*/',js)
open(D+'/index.html','w').write(html)
for f in ['firebase-config.js','firebase.js']: shutil.copy(S+'/'+f,D+'/'+f)
shutil.copy(here+'/manifest.webmanifest',D+'/manifest.webmanifest')
vercel={
    'cleanUrls':True,
    'headers':[{'source':'/assets/(.*)','headers':[{'key':'Cache-Control','value':'public, max-age=31536000, immutable'}]}],
    'rewrites':[{'source':'/(.*)','destination':'/index.html'}],
}
with open(D+'/vercel.json','w') as f: json.dump(vercel,f,indent=2); f.write('\n')
print('built',len(html))
