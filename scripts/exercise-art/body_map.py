"""The muscle map's man and woman, both made from one first drawing in body_map.json: half a body in points from its middle line.
Moves each point in and writes BodyParts+Shapes.swift. `body_map.py --svg FILE` also writes both figures to look at.
They are healthy and active, not bodybuilders (Andrew, 31 Dec 2026), which the first drawing was."""
import json,sys,os
H=os.path.dirname(os.path.abspath(__file__)); D=H+'/../../Compound/Components/DesignSystem/Plates/MuscleMap/'; BASE=json.load(open(H+'/body_map.json'))
def at(t,y):
    for (a,v),(b,w) in zip(t,t[1:]):
        if y<=b: return v+(w-v)*max(0,min(1,(y-a)/(b-a)))
    return t[-1][1]
ARM={'.frontDelts','.sideDelts','.rearDelts','.biceps','.triceps','.forearms'}
MID=[(80,46),(110,51),(140,52),(180,59),(225,64)]; LEG=[(232,22),(256,24),(314,25),(350,25),(400,23),(437,24)]
ABS=[1.5,160,1.5,134,4,129.5,10,129,15,134,15.5,150,15.5,180,15.5,200,10,216,4,225,1.5,220] # one strip a side: rows are a bodybuilder's
# trunk: how wide against the first drawing, by height. arm, leg: how thick. into: how far an arm moves in
MAN=dict(trunk=[(50,.86),(66,.86),(80,.90),(110,.91),(128,.92),(150,.96),(172,1.03),(190,1.03),(206,.95),(226,.92)],arm=[(80,.80),(110,.76),(140,.74),(210,.76),(240,.88)],leg=[(232,.92),(256,.86),(300,.86),(330,.90),(355,.76),(385,.82),(415,.95)],into=[(80,4.5),(110,5.5),(140,6),(180,5),(225,3)],own={},drop=2,head=(14,20))
WOMAN=dict(trunk=[(50,.72),(66,.74),(80,.80),(110,.80),(128,.81),(150,.82),(172,.86),(190,.93),(206,.96),(226,.98)],arm=[(80,.70),(110,.64),(140,.62),(210,.64),(240,.76)],leg=[(232,.96),(256,.88),(300,.84),(330,.84),(355,.70),(385,.75),(415,.86)],into=[(80,9),(110,10.5),(140,11),(180,9),(225,5)],
 own={('front','.chest'):[1.5,95,9,91,18,91,25,100,29,114,27,126,20,132,8.5,131,1.5,125]},drop=3,head=(13,19.3))
def figure(F):
    def move(side,m,p):
        if (side,m) in F['own']: return F['own'][side,m]
        hand=m=='nil' and min(p[::2])>=44 and p[1]>=135 and max(p[1::2])<=245; leg=min(p[1::2])>=210 and not hand and m!='.glutes'; q=[]
        for x,y in zip(p[::2],p[1::2]):
            if m in ARM or hand: c=at(MID,y); x=c-at(F['into'],y)+(x-c)*at(F['arm'],y)
            elif x>1.5:
                if leg and y>=232: # thinner about its own middle, carried in with the hips
                    c=at(LEG,y); x=c*at([(232,at(F['trunk'],226)),(330,.95),(437,.95)],y)+(x-c)*at(F['leg'],y)
                else: x*=at(F['trunk'],y)
            if 64<=y<=100 and x>9: y+=F['drop']*min(1,(x-9)/14)*(1 if y<90 else (100-y)/10) # shoulders that slope
            if side=='front' and m=='.obliques' and F['own'] and y<136: y=138+(y-125)*.3
            q+=[max(x,1.5) if x>1.5 else x,y]
        return [round(v,1) for v in q]
    o={}
    for s in('joints','front','back'):
        L=[]
        for m,p in BASE[s]:
            if m=='.abs':
                if any(k=='.abs' for k,_ in L): continue
                p=[v+(6 if F['own'] and i%2 and v<140 else 0) for i,v in enumerate(ABS)]
            L.append((m,move(s,m,p)))
        o[s]=L
    return o
FIGS=dict(ManParts=figure(MAN),WomanParts=figure(WOMAN))
HAIR=[3,14,9,9.5,15,11,19.5,19,22,31,21.5,45,18,56,16,57,16,46,14,32,9,22] # a ponytail to one side: the figure is one flat color, so behind the head it would not show
n=lambda v:f'{v:g}'; part=lambda m,p:f'BodyPart(muscle: {m}, points: [{", ".join(map(n,p))}])'
def swift():
    o='//\n//  BodyParts+Shapes.swift\n//  Compound\n//\n//  Written by scripts/exercise-art/body_map.py. Change its numbers, not these.\n//\n\nimport SwiftUI\n'
    for name,f in FIGS.items():
        w,h=(MAN if name=='ManParts' else WOMAN)['head']
        o+=f'\nenum {name} {{\n    static let head = CGRect(x: {n(80-w)}, y: {n(32-h)}, width: {n(2*w)}, height: {n(2*h)})\n'
        if name=='WomanParts': o+='    /// The ponytail, on one side only.\n    static let hair = '+part('nil',HAIR)+'\n'
        for k,L in f.items(): o+=f'\n    static let {k} = [\n'+',\n'.join('        '+part(*x) for x in L)+'\n    ]\n'
        o+='}\n'
    return o
def svg():
    def path(p,s,cx):
        q=[(cx+s*x,y) for x,y in zip(p[::2],p[1::2])]; k=len(q); o='M%.1f %.1f'%q[0]
        for i in range(k): a,b,c,e=q[i-1],q[i],q[(i+1)%k],q[(i+2)%k]; o+='C%.1f %.1f %.1f %.1f %.1f %.1f'%(b[0]+(c[0]-a[0])/6,b[1]+(c[1]-a[1])/6,c[0]-(e[0]-b[0])/6,c[1]-(e[1]-b[1])/6,*c)
        return o+'Z'
    out=''; lit={'.chest':'#6D7CFF','.lats':'#6D7CFF','.glutes':'#6D7CFF','.quads':'#6D7CFF','.triceps':'#C2C9FF','.biceps':'#C2C9FF','.hamstrings':'#C2C9FF'}; i=0
    for f,F in((FIGS['ManParts'],MAN),(FIGS['WomanParts'],WOMAN)):
        for side in('front','back'):
            cx=80+160*i; i+=1; L=f[side]; g=''.join(f'<path d="{path(p,s,cx)}"/>' for _,p in f['joints']+L for s in(1,-1))+'<ellipse cx="%g" cy="32" rx="%g" ry="%g"/>'%(cx,*F['head'])+(f'<path d="{path(HAIR,1 if side=="front" else -1,cx)}"/>' if F is WOMAN else '')
            out+=f'<g opacity=".16"><g stroke="#000" stroke-width="5" stroke-linejoin="round">{g}</g></g>'+''.join(f'<path d="{path(p,s,cx)}" fill="{lit.get(m,"#fff")}" fill-opacity="{1 if m in lit else .62}"/>' for m,p in L if m!='nil' for s in(1,-1))
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 446" width="1280" height="892"><rect width="640" height="446" fill="#fff"/>{out}</svg>'
if __name__=='__main__':
    open(D+'BodyParts+Shapes.swift','w').write(swift())
    if '--svg' in sys.argv: open(sys.argv[sys.argv.index('--svg')+1],'w').write(svg())
