"""The muscle map's man and woman. Each body is an outline drawn here, 7.5 heads tall. The muscles are one set of shapes for both: a point is a
place across a part of the body (0 its inner edge, 1 its outer edge) and a height, so they fit whichever outline they are laid on, and are then
cut apart by an even gap. Writes BodyParts+Shapes.swift; `body_map.py --svg FILE` writes a picture to look at instead. Needs shapely and numpy."""
import sys,os,textwrap
import numpy as np
from shapely.geometry import Polygon,box
from shapely.ops import unary_union
D=os.path.dirname(os.path.abspath(__file__))+'/../../Compound/Components/DesignSystem/Plates/MuscleMap/'
def curve(p,n=8):
    p=np.array(p,float); o=[]
    for i in range(len(p)):
        a,b,c,d=p[i-1],p[i],p[(i+1)%len(p)],p[(i+2)%len(p)]
        for t in np.arange(n)/n: o.append(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return Polygon(o).buffer(0)
line=lambda q:(lambda y:float(np.interp(y,[v for _,v in q],[u for u,_ in q])))
# right half, from the middle line; heights shared: chin 67, shoulder 88, waist 172, crotch 234, knee 326, sole 437
MAN=dict(
 head=[(0,10),(11,12),(18,20),(20,33),(19,46),(15,57),(9,65),(0,67.5)],ear=[(19,34),(22.5,33),(22.5,41),(19,46)],
 neck=[(-2,56),(11,56),(11,70),(14,77),(25,83),(40,88),(40,112),(-2,112)],
 out=[(40,88),(40,112),(38.5,126),(36.5,142),(34.5,158),(33.5,172),(34.5,186),(37,200),(39,214),(41,228),(42,242),(41.5,260),(39.5,280),(36.5,300),(33.2,315),(32,326),(33,338),(35,353),(34.5,368),(31,386),(27,402),(25.5,414)],
 inn=[(0,234),(1.5,238),(3,252),(5,270),(8,290),(11.5,308),(13.5,322),(13,334),(11.5,348),(11.5,364),(13.5,382),(15.5,400),(16,414)],
 ao=[(40,87),(48.5,91),(54.5,100),(57,112),(57.5,128),(57.5,142),(57.5,156),(59,170),(62,182),(63.5,194),(63,206),(61,218),(60,228)],
 ai=[(35,98),(38,112),(40,128),(40.5,142),(41.5,158),(44,174),(45,188),(47,202),(49.5,216),(52,228)],
 hand=[(60,225),(63,234),(64.5,246),(63.5,258),(60.5,267),(57.2,267.5),(55.3,261),(54.2,254),(52.8,252.5),(51,254.5),(48.8,252),(48.6,243),(50,234),(52,225)],bust=0,
 hair=[(0,8.5),(12,10.5),(19.5,19),(21,32),(18,33),(16,25),(9,22),(0,21.5)],hairback=[(0,8.5),(12,10.5),(19.5,19),(21,33),(19,46),(13,54),(0,56)])
WOMAN=dict(
 head=[(0,11),(10.5,13),(17,21),(18.5,33),(17.5,45),(13.5,56),(8,64.5),(0,67)],ear=None,
 neck=[(-2,56),(8.5,56),(8.5,71),(11,78),(21,85),(35,90),(35,112),(-2,112)],
 out=[(35,90),(34.5,112),(33,126),(31,142),(28,157),(27,170),(29,184),(34,199),(38.5,213),(41,227),(41.5,241),(40.5,258),(37.5,279),(33.5,300),(30,315),(29,326),(29.5,338),(30.5,353),(30,367),(27.5,386),(24,402),(22.5,414)],
 inn=[(0,234),(1.5,239),(2.5,252),(4.5,270),(7.5,290),(11,308),(13,322),(12.5,334),(11,348),(11,364),(13,382),(14.5,400),(15,414)],
 ao=[(35,89),(42.5,93),(47.5,101),(49.5,113),(49.8,128),(49.8,142),(50.2,156),(52,170),(55,182),(57,194),(57.2,206),(56.5,218),(56.5,228)],
 ai=[(31,99),(33.5,112),(35,128),(35.7,142),(37,158),(39.5,174),(41.5,188),(44,202),(47,216),(49.8,228)],
 hand=[(56.5,225),(59.2,234),(60.7,246),(60,258),(57.5,266.5),(54.6,267),(53,260.5),(51.9,253.5),(50.6,252),(49,253.8),(47,251.5),(47,243),(48,234),(49.8,225)],bust=1,
 hair=[(0,7.5),(12,9.3),(20.5,18.5),(23,33),(24.3,48),(25.3,60),(23.5,66),(18,67.5),(14.8,63),(16,52),(16.8,42),(15.2,31),(9.5,24.5),(0,23)],hairback=[(0,7.5),(12,9.3),(20.5,18.5),(23,33),(24.3,48),(25.3,60),(23.5,66),(12,69.5),(0,70)])
FOOT=lambda x,f:[(x[0],408),(x[0]+.8,418),(x[0]+4*f,427),(x[0]+7*f,434),(x[0]+4.5*f,438),(x[0]-3,438.5),(x[1]+1,437.5),(x[1]-1,430),(x[1]-.5,418),(x[1],408)]
HEEL=lambda x:[(x[0],408),(x[0]+.6,418),(x[0]+3,427),(x[0]+3.5,434),(x[0],437.5),(x[1]+1,437.5),(x[1]-1.5,432),(x[1]-1,418),(x[1],408)]
# (muscle, frame, points). Frames: t trunk, s trunk and arm together, a arm, l leg, x plain. The first to claim a place keeps it.
FOREARM=[('.forearms','a',[(.52,166),(.9,168),(1.2,176),(1.2,205),(1.1,224),(.62,224),(.56,204),(.42,184)]),('.forearms','a',[(-.2,178),(.3,176),(.46,196),(.52,224),(-.1,224),(-.2,200)])]
SIDE=('.sideDelts','s',[(.78,84),(1.2,84),(1.2,112),(1.05,126),(.93,131),(.84,124),(.86,106),(.83,94)])
FRONT=[('.neck','x',[(0,69),(6,69),(8,76),(7,83),(3,88),(0,89)]),('.upperTraps','x',[(9,66),(14,75),(26,81),(38,86),(26,89),(12,88)]),
 ('.frontDelts','s',[(.58,88),(.72,85),(.80,92),(.82,106),(.80,122),(.75,119),(.69,106)]),SIDE,
 ('.chest','t',[(-.1,92),(.35,91),(.72,92),(.92,103),(1.0,118),(.86,130),(.55,137),(.2,136),(-.1,133)]),
 ('.biceps','a',[(-.2,122),(.4,121),(.9,132),(1.2,136),(1.2,156),(.9,166),(.45,171),(-.2,169)]),*FOREARM,
 ('.abs','t',[(-.1,140),(.40,140),(.47,150),(.47,156.5),(-.1,156.5)]),('.abs','t',[(-.1,157),(.47,157),(.48,174),(-.1,174)]),('.abs','t',[(-.1,174.5),(.48,174.5),(.47,195),(.34,214),(.14,230),(-.1,232)]),
 ('.obliques','t',[(.50,143),(.80,135),(1.1,130),(1.1,186),(1.02,199),(.76,208),(.50,199),(.52,170)]),
 ('.adductors','l',[(-.1,236),(.12,232),(.56,211),(.56,226),(.42,248),(.28,264),(.05,276),(-.2,262)]),
 ('.quads','l',[(.90,212),(1.2,224),(1.2,285),(1.05,309),(.78,312),(.70,288),(.71,256),(.80,232)]),('.quads','l',[(.62,210),(.88,211),(.80,234),(.71,258),(.70,288),(.72,311),(.50,309),(.38,286),(.40,256),(.55,232)]),('.quads','l',[(.40,272),(.40,290),(.50,312),(.40,321),(.1,321),(-.2,306),(-.12,292),(.16,278)]),
 ('.tibialis','l',[(.40,337),(.70,337),(.76,358),(.68,388),(.62,410),(.40,410),(.44,382),(.40,358)]),
 ('.calves','l',[(-.1,338),(.32,339),(.36,362),(.38,396),(.1,396),(-.2,362)]),('.calves','l',[(.78,338),(1.2,342),(1.2,372),(1.0,398),(.72,400),(.82,370)])]
BACK=[('.upperTraps','x',[(-3,60),(8.5,62),(12,75),(24,81.5),(38,87),(31,95),(19,104),(11,124),(4,150),(-3,156)]),
 ('.rearDelts','s',[(.58,90),(.72,85),(.80,92),(.82,105),(.80,119),(.74,114),(.65,103)]),SIDE,
 ('.upperBack','t',[(.44,102),(.68,96),(.86,108),(1.0,120),(1.0,128),(.66,133),(.30,131),(.26,124)]),
 ('.lats','t',[(.18,132),(.60,135),(1.1,128),(1.1,166),(.98,178),(.56,193),(.36,178),(.10,154)]),
 ('.triceps','a',[(-.2,122),(.36,118),(.50,140),(.48,162),(.2,170),(-.2,168)]),('.triceps','a',[(.40,117),(.8,126),(1.2,132),(1.2,160),(.85,168),(.50,167),(.52,140)]),*FOREARM,
 ('.lowerBack','t',[(-.1,152),(.12,164),(.34,186),(.54,197),(.42,207),(.12,214),(-.1,216)]),
 ('.abductors','t',[(.60,205),(.86,194),(1.1,198),(1.1,224),(.92,223),(.76,213)]),
 ('.glutes','l',[(-.1,218),(.28,209),(.62,211),(.88,224),(1.02,240),(.90,254),(.50,260),(.14,258),(-.1,250)]),
 ('.hamstrings','l',[(-.1,262),(.46,264),(.50,290),(.42,320),(.1,320),(-.1,296)]),('.hamstrings','l',[(.50,264),(.92,257),(1.1,248),(1.1,290),(.96,318),(.60,318),(.54,290)]),
 ('.calves','l',[(-.2,333),(.48,331),(.49,362),(.46,386),(.1,380),(-.2,362)]),('.calves','l',[(.50,331),(1.2,335),(1.2,364),(.9,381),(.52,387),(.52,362)])]
GAP=.9
def body(F,front):
    o,i,ao,ai=(line(F[k]) for k in('out','inn','ao','ai'))
    trunk=Polygon([(-2,100)]+[p for p in F['out']]+F['inn'][::-1]+[(-2,234)]).buffer(0); trunk=curve([(-3,100)]+F['out']+F['inn'][::-1]+[(-3,232)],6)
    arm=curve(F['ao']+F['ai'][::-1],6); ank=(F['out'][-1][0],F['inn'][-1][0]); foot=curve(FOOT(ank,1.) if front else HEEL(ank))
    head=unary_union([curve([(-x,y) for x,y in F['head'][::-1] if x]+F['head'])]+([curve(F['ear'])] if F['ear'] else []))
    parts=[head,curve(F['neck']),trunk,arm,curve(F['hand']),foot]; sil=unary_union(parts).buffer(1.2).buffer(-1.2).intersection(box(0,0,80,446)); hr=F['hair' if front else 'hairback']; hair=curve([(-3,hr[0][1])]+hr+[(-3,hr[-1][1])]).intersection(box(0,0,80,446)); sil=sil.difference(hair).buffer(-.15).buffer(.15)
    if sil.geom_type!='Polygon': sil=max(sil.geoms,key=lambda g:g.area)
    inner=unary_union(parts[1:5]).buffer(1.5).buffer(-1.5-1.5).difference(hair.buffer(1.5))
    at=dict(t=lambda u,y:u*o(y),s=lambda u,y:u*ao(max(y,100)),a=lambda u,y:ai(y)+u*(ao(y)-ai(y)),l=lambda u,y:i(y)+u*(o(y)-i(y)),x=lambda u,y:u*(F['neck'][1][0]/11 if u<14 else F['ao'][0][0]/40))
    out=[]; used=[]
    for m,f,p in(FRONT if front else BACK):
        if F['bust'] and m=='.chest': p=[(-.1,95),(.32,94),(.70,96),(.92,106),(.97,120),(.88,133),(.60,140),(.25,139),(-.1,134)]
        if F['bust'] and m=='.abs' and p[0][1]==140: p=[(u,max(y,143)) for u,y in p]
        if F['bust'] and m=='.obliques': p=[(u,y+(5 if y<146 else 0)) for u,y in p]
        s=curve([(at[f](u,y),y) for u,y in p]).intersection(inner).intersection(box(GAP,0,80,446))
        if F['bust'] and m=='.forearms': s=s.intersection(box(0,0,80,217)) # her wrist is too thin for a muscle
        if used: s=s.difference(unary_union(used).buffer(2*GAP))
        s=s.buffer(-1.1).buffer(1.1)
        if s.geom_type!='Polygon': s=max(s.geoms,key=lambda g:g.area)
        if s.is_empty: continue
        used.append(s); out.append((m,ring(s)))
    return dict(sil=ring(sil,.10),hair=ring(hair,.10),muscles=out)
def ring(s,tol=.12):
    s=s.simplify(tol); return [(round(x,1),round(y,1)) for x,y in list(s.exterior.coords)[:-1]]
FIGS={n:{s:body(F,s=='front') for s in('front','back')} for n,F in(('ManParts',MAN),('WomanParts',WOMAN))}
def svg():
    d=lambda p,cx,s:'M'+'L'.join(f'{cx+s*x:.1f} {y:.1f}' for x,y in p)+'Z'; hot='.chest .lats .glutes .quads'.split(); soft='.triceps .biceps .hamstrings .sideDelts'.split(); o=''; k=0
    for n in FIGS:
        for side in('front','back'):
            b=FIGS[n][side]; cx=80+160*k; k+=1
            o+=''.join(f'<path d="{d(b[q],cx,1)}{d(b[q],cx,-1)}" fill="#000" fill-opacity="{a}"/>' for q,a in(('sil',.16),('hair',.36)))
            o+=''.join(f'<path d="{d(p,cx,s)}" fill="{"#6D7CFF" if m in hot else "#C2C9FF" if m in soft else "#fff"}" fill-opacity="{1 if m in hot+soft else .62}"/>' for m,p in b['muscles'] for s in(1,-1))
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 446" width="1280" height="892"><rect width="640" height="446" fill="#fff"/>{o}</svg>'
def half(p):
    """An outline that starts and ends on the middle line, so that the app can go down one side and up the other."""
    k=[j for j,(x,_) in enumerate(p) if x<=.05]; a,b=min(k,key=lambda j:p[j][1]),max(k,key=lambda j:p[j][1]); p=p[a:]+p[:a]; b=(b-a)%len(p); one,two=p[:b+1],[p[0]]+p[:b-1:-1]
    return max((one,two),key=lambda q:sum(x for x,_ in q))
def swift():
    num=lambda v:f'{v+0:.1f}'.removesuffix('.0'); pts=lambda p,t:'[\n'+textwrap.fill(', '.join(num(v) for xy in p for v in xy),140,initial_indent=t+'    ',subsequent_indent=t+'    ')+'\n'+t+']'; T=' '*4
    o=['//','//  BodyParts+Shapes.swift','//  Compound','//','//  Written by scripts/exercise-art/body_map.py. Change its numbers, not these.','//','','import SwiftUI']
    for n,sides in FIGS.items():
        o+=['',f'enum {n} {{']
        for side,b in sides.items():
            t=side.capitalize()
            o+=[f'    static let {side}Outline: [CGFloat] = {pts(half(b["sil"]),T)}',f'    static let {side}Hair: [CGFloat] = {pts(half(b["hair"]),T)}',f'    static let {side}: [BodyPart] = [']+[f'        BodyPart(muscle: {m}, points: {pts(q,2*T)}),' for m,q in b['muscles']]; o[-1]=o[-1][:-1]; o+=['    ]','']
        o[-1]='}'
    open(D+'BodyParts+Shapes.swift','w').write('\n'.join(o)+'\n')
if __name__=='__main__':
    if '--svg' in sys.argv: open(sys.argv[sys.argv.index('--svg')+1],'w').write(svg())
    else: swift()
