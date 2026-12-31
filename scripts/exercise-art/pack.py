"""Puts finished pictures into the app: usage pack.py [female], which replaces what the app has. Stills are HEIC, because an asset catalog takes no AVIF; a rep is an AVIF of 13 frames. The first frame of a rep is the still, and it is the end that says most."""
import sys,os,json,re; from multiprocessing import Pool; from PIL import Image; import imagequant,pillow_heif
H=os.path.dirname(os.path.abspath(__file__)); R=H+'/../..'; D='-woman' if 'female' in sys.argv else ''; O=H+'/build/final'+D; F=H+'/build/frames'+D; C=json.load(open(R+'/contracts/catalogue/PrebuiltExercises.json'))['exercises']
END=set('''barbell-romanian-deadlift dumbbell-romanian-deadlift stiff-leg-deadlift barbell-squat smith-machine-back-squat goblet-squat hack-squat lever-pendulum-squat 45-degree-leg-press dumbbell-static-lunge dumbbell-reverse-lunge dumbbell-walking-lunge smith-machine-static-lunge smith-machine-front-foot-elevated-split-squat bulgarian-split-squat sissy-squat reverse-nordic nordic-hamstring-curl seated-leg-extension lying-leg-curl seated-hamstring-curl ab-wheel-rollout swiss-ball-rollout hanging-leg-raise captains-chair-knee-raise roman-chair-leg-raise weighted-crunch weighted-decline-crunch modified-candlestick standing-lateral-raise-cable dumbbell-lateral-raise lean-in-dumbbell-lateral-raise machine-lateral-raise single-arm-machine-lateral-raise cable-y-raise incline-dumbbell-y-raise reverse-fly single-arm-reverse-pec-deck single-arm-45-degree-cable-rear-delt-fly reverse-cable-crossover lying-reverse-dumbbell-fly dumbbell-fly dumbbell-incline-fly dumbbell-curl ez-bar-curl dumbbell-hammer-curl cable-bicep-curl-straight-bar cable-rope-hammer-curl incline-dumbbell-curl seated-high-cable-curl dumbbell-concentration-curl cable-concentration-curl dumbbell-triceps-kickback neutral-grip-cable-triceps-kickback katana-triceps-extension ez-bar-skull-crusher dumbbell-skull-crusher bench-dip dumbbell-pullover glute-kickback cable-hip-abduction lever-hip-thrust seated-machine-hip-abduction single-arm-row cable-standing-supinated-face-pull pull-up wide-grip-pull-up close-grip-pull-up lateral-band-walk 45-degree-back-extension copenhagen-hip-adduction standing-calf-raise donkey-calf-raise seated-plate-loaded-machine-calf-raise calf-press-leg-press dumbbell-wrist-curl dumbbell-wrist-extension cable-wrist-curl cable-wrist-extension'''.split())
ids=[e['id'][7:] for e in C]; assert END<=set(ids),END-set(ids)
name=lambda e:(e.get('image_url') or ''.join(w[0].upper()+w[1:] for w in e['id'][7:].split('-')))+D
def png(im,p): imagequant.quantize_pil_image(im,dithering_level=.6,max_colors=256,min_quality=0,max_quality=96).save(p,optimize=True)
def cat(d,files):
    im=[]
    for f,s,dark in files:
        x=dict(filename=f,idiom='universal')
        if dark: x['appearances']=[dict(appearance='luminosity',value='dark')]
        if s: x['scale']=s
        im.append(x)
    json.dump(dict(images=im,info=dict(author='xcode',version=1)),open(d+'/Contents.json','w'),indent=2,separators=(',',' : ')); open(d+'/Contents.json','a').write('\n')
A=R+'/Compound/SupportingFiles/Assets.xcassets/Exercises/'; Wd=R+'/WorkoutSessionActivity/Assets.xcassets/Exercises/'; M=R+'/Compound/SupportingFiles/ExerciseMoves/'; os.makedirs(M,exist_ok=True)
def pack(e):
    i,N=e['id'][7:],name(e); order=list(range(13))[::-1] if i in END else list(range(13)); fa,fw=[],[]
    if not all(os.path.exists(f'{F}/{i}-{t}-{k:02d}.png') for t in('light','dark') for k in range(13)): return 0
    for d in(A,Wd):
        d=d+N+'.imageset'; os.makedirs(d,exist_ok=True); [os.remove(d+'/'+f) for f in os.listdir(d)]
    for t in('light','dark'):
        im=Image.open(f'{F}/{i}-{t}-{order[0]:02d}.png').convert('RGBA'); f=f'{N}-{t}.heic'; pillow_heif.from_pillow(im.resize((786,786),Image.LANCZOS)).save(f'{A}{N}.imageset/{f}',quality=60); fa.append((f,None,t=='dark'))
        bb=im.getbbox(); s=max(bb[2]-bb[0],bb[3]-bb[1]); q=Image.new('RGBA',(s,s)); q.paste(im.crop(bb),((s-bb[2]+bb[0])//2,(s-bb[3]+bb[1])//2))
        for k in(1,2,3): f=f'{N}-{t}@{k}x.png'; png(q.resize((32*k,32*k),Image.LANCZOS),f'{Wd}{N}.imageset/{f}'); fw.append((f,f'{k}x',t=='dark'))
        S=[Image.open(f'{F}/{i}-{t}-{k:02d}.png').convert('RGBA').resize((480,480),Image.LANCZOS) for k in order]
        S[0].save(f'{M}{N}-{t}.avif',save_all=True,append_images=S[1:],quality=60,speed=4,duration=100,max_threads=1)
    cat(f'{A}{N}.imageset',fa); cat(f'{Wd}{N}.imageset',fw); return 1
if __name__=='__main__':
    with Pool() as p: print(sum(p.imap_unordered(pack,C)),'packed')
