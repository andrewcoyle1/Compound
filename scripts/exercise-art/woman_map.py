"""The muscle map's woman, made from its man. Reads the man's shapes in BodyParts.swift, moves each point, and writes BodyParts+Woman.swift.
Run it again after changing a shape of the man's. `woman_map.py --svg FILE` also writes both figures to look at."""
import re,sys,os
D=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../Compound/Components/DesignSystem/Plates/MuscleMap/'); src=open(D+'BodyParts.swift').read()
def lines(name): b=src[src.index(f'static let {name} = ['):]; return [(m,[float(x) for x in p.split(',')]) for m,p in re.findall(r'muscle: (nil|\.\w+), points: \[([^\]]*)\]',b[:b.index('\n    ]')])]
def at(t,y):
    for (a,v),(b,w) in zip(t,t[1:]):
        if y<=b: return v+(w-v)*max(0,(y-a)/(b-a))
    return t[-1][1]
# how wide the trunk and legs are against the man's, by height; and for the arms, how far their middle moves in
TRUNK=[(50,.80),(66,.82),(80,.85),(110,.85),(128,.84),(150,.79),(172,.80),(190,.90),(206,.99),(226,1.07),(250,1.05),(290,1.0),(314,.96),(350,.93),(376,.92),(400,.92),(437,.92)]
MID=[(80,50),(110,53),(140,52),(180,59),(225,64)]; IN=[(80,8),(110,8.5),(140,8.5),(180,6.5),(225,2)]; THIN=.84
ARM={'.frontDelts','.sideDelts','.rearDelts','.biceps','.triceps','.forearms'}
OWN={('front','.chest'):[1.5,94,10,89,20,89,27,99,31.5,114,29.5,126,21,133,9,132,1.5,125]} # fuller and lower
def move(side,m,p,arm):
    if (side,m) in OWN: return OWN[side,m]
    q=[]
    for x,y in zip(p[::2],p[1::2]):
        if arm: c=at(MID,y); x=c-at(IN,y)+(x-c)*THIN
        elif x>1.5: x*=at(TRUNK,y)
        if side=='front' and m in('.abs','.obliques') and y<136: y=136+(y-129)*.25 if m=='.abs' else 138+(y-125)*.3
        q+=[x,y]
    return [round(v,1) for v in q]
hand=lambda p:min(p[::2])>=44 and p[1]>=135 and max(p[1::2])<=245
P={s:[(m,move(s,m,p,m in ARM or (m=='nil' and hand(p)))) for m,p in lines(s+'Parts')] for s in('front','back')}; J=[(m,move('j',m,p,hand(p))) for m,p in lines('joints')]
HAIR=[3,14,10,9.5,16,11,20.5,19,23,31,22.5,45,19,57,17,58,17,46,14.5,32,9,22] # a ponytail to one side: the figure is one flat color, so behind the head it would not show
if __name__=='__main__':
    n=lambda v:f'{v:g}'; part=lambda m,p:f'        BodyPart(muscle: {m}, points: [{", ".join(map(n,p))}])'; arr=lambda name,L:f'    static let {name} = [\n'+',\n'.join(part(*x) for x in L)+'\n    ]\n'
    open(D+'BodyParts+Woman.swift','w').write('//\n//  BodyParts+Woman.swift\n//  Compound\n//\n//  Written by scripts/exercise-art/woman_map.py from the man\'s shapes. Change those, or the script.\n//\n\nimport SwiftUI\n\nenum WomanParts {\n    /// The ponytail, on one side only.\n'+'    static let hair = '+part('nil',HAIR).strip()+'\n\n'+arr('joints',J)+'\n'+arr('front',P['front'])+'\n'+arr('back',P['back'])+'}\n')
    if '--svg' in sys.argv:
        def path(p,s,cx):
            q=[(cx+s*x,y) for x,y in zip(p[::2],p[1::2])]; k=len(q); o='M%.1f %.1f'%q[0]
            for i in range(k): a,b,c,e=q[i-1],q[i],q[(i+1)%k],q[(i+2)%k]; o+='C%.1f %.1f %.1f %.1f %.1f %.1f'%(b[0]+(c[0]-a[0])/6,b[1]+(c[1]-a[1])/6,c[0]-(e[0]-b[0])/6,c[1]-(e[1]-b[1])/6,*c)
            return o+'Z'
        out=''; man={s:lines(s+'Parts') for s in('front','back')}; lit={'.chest':'#6D7CFF','.lats':'#6D7CFF','.glutes':'#6D7CFF','.quads':'#6D7CFF','.triceps':'#C2C9FF','.biceps':'#C2C9FF','.hamstrings':'#C2C9FF'}
        for i,(L,jo,w) in enumerate(((P['front'],J,1),(P['back'],J,1),(man['front'],lines('joints'),0),(man['back'],lines('joints'),0))):
            cx=80+160*i; g=''.join(f'<path d="{path(p,s,cx)}"/>' for _,p in jo+L for s in(1,-1))+f'<ellipse cx="{cx}" cy="32" rx="{13.2 if w else 14.5}" ry="{19.5 if w else 20.5}"/>'+(f'<path d="{path(HAIR,1 if i%2==0 else -1,cx)}"/>' if w else '')
            out+=f'<g opacity=".16"><g stroke="#000" stroke-width="5" stroke-linejoin="round">{g}</g></g>'+''.join(f'<path d="{path(p,s,cx)}" fill="{lit.get(m,"#fff")}" fill-opacity="{1 if m in lit else .62}"/>' for m,p in L if m!='nil' for s in(1,-1))
        open(sys.argv[sys.argv.index('--svg')+1],'w').write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 446" width="1280" height="892"><rect width="640" height="446" fill="#fff"/>{out}</svg>')
