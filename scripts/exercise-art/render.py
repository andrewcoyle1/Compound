"""Final pictures. For each exercise and theme: 13 frames of 480 px in one strip, and both ends at 900 px. usage: render.py WORKER OF [female]; resumes."""
import os,sys,math
import scene,rig; from cat136 import IDS; from PIL import Image
WHO=sys.argv[3] if len(sys.argv)>3 else 'male'; rig.figure(WHO); D='' if WHO=='male' else '-woman'
O=scene.B+'/final'+D; W=scene.B+'/frames'+D; [os.makedirs(p,exist_ok=True) for p in(W,O+'/rep',O+'/still')]
SOFT=dict(light='#3A4186',dark='#B9C0FF'); os.environ['HOT']='#6D7CFF'; w,n=int(sys.argv[1]),int(sys.argv[2])
for l in IDS[w::n]:
    if all(os.path.exists(f'{O}/rep/{l}-{t}.webp') for t in SOFT): continue
    fr={t:[] for t in SOFT}
    for i in range(13):
        end=i in(0,12); scene.MC.clear(); os.environ['MH']='.0045' if end else '.0055'
        for th,so in SOFT.items():
            os.environ['SOFT']=so; p=f'{W}/{l}-{th}-{i:02d}.png'
            if not os.path.exists(p): scene.render(dict(lift=l,t=(1-math.cos(i/12*math.pi))/2,style='form',theme=th,size=900 if end else 480,spp=16,out=p))
            im=Image.open(p).convert('RGBA')
            if end: im.save(f'{O}/still/{l}-{th}-{"start" if i==0 else "end"}.webp',quality=88,method=6); im=im.resize((480,480),Image.LANCZOS)
            fr[th].append(im)
    for th in SOFT:
        S=Image.new('RGBA',(480*13,480)); [S.paste(x,(480*i,0)) for i,x in enumerate(fr[th])]; S.save(f'{O}/rep/{l}-{th}.webp',quality=82,method=6)
    print('LIFT',l,flush=True)
