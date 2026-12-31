"""All 136 exercises: how the lifter stands at the start (a) and at the other end (b) of a rep, the camera, and the equipment. Directions are for the right side; the left mirrors it."""
import json,os
import lifts; from lifts import LIFTS; from kits import *
CAT=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../contracts/catalogue/PrebuiltExercises.json')))['exercises']; MU={'upperTraps':'traps'}
OLD=dict(LIFTS); LIFTS.clear(); IDS=[e['id'].replace('system-','') for e in CAT]
def E(id,cam,base,a,b,*kits):
    e=CAT[IDS.index(id)]; f=lambda p:tuple(MU.get(m,m) for m,v in e['muscle_groups'].items() if (v=='primary')==p and m!='serratus')
    for o in(a,b): # one arm spec at a time: ua/fa beats an inherited hand
        pass
    A_={**base,**a}; st={}
    for q in b:
        if q not in A_:
            if q[:-1] in A_ and q[-1] in 'RL': v=A_[q[:-1]]; A_[q]=(-v[0],v[1],v[2]) if q[-1]=='L' and isinstance(v,tuple) else v
            elif q in('shrug','shrugR','roll'): A_[q]=0
            else: print('NEW KEY',id,q)
    def kit(k,q,J,t):
        if 'J0' not in st: st['J0']=solve(lifts.at(id,0))
        for x in kits: x(k,J,st['J0'])
    LIFTS[id]=dict(name=e['name'],first=f(True),second=tuple(m for m in f(False) if m not in f(True)),cam=cam,kit=kit,a=A_,b=b)
def d(*x,**k):
    o={}
    for y in x: o.update(y)
    o.update(k); return o
# ---- ways to stand, sit and lie
ST=dict(pelvis=(0,0,.972),tilt=3,bend=2,head=-3,foot=(.13,0,.085),knee=(.25,1,0),toe=(.28,1,0))
SPLIT=d(ST,footR=(.12,.20,.085),footL=(-.13,-.22,.10),toeR=(.1,1,0),toeL=(-.2,1,0),pelvis=(0,-.01,.945))
SIT=lambda h=.48,y=0,**k:d(dict(pelvis=(0,y,h+.10),tilt=0,bend=0,head=-2,foot=(.17,y+.43,.085),knee=(.12,1,.6),toe=(.2,1,0)),k)
LIE=dict(pelvis=(0,.12,.53),tilt=-90,bend=6,head=-4,foot=(.27,.50,.085),knee=(.35,.3,1),toe=(.25,1,0))
def REC(ang,h=.45,hy=-.10,**k): a=ang*D; y=hy+(.115-.10*np.cos(a))/np.sin(a); return d(dict(pelvis=(0,y,h+.10),tilt=-(90-ang),bend=0,head=3,foot=(.20,y+.44,.085),knee=(.15,1,.6),toe=(.2,1,0)),k)
HINGE=lambda t=66,y=-.22,z=.90,**k:d(ST,pelvis=(0,y,z),tilt=t,bend=4,head=-24,**k)
KNEEL=dict(pelvis=(0,-.10,.485),tilt=8,bend=4,head=-4,foot=(.11,-.44,.075),knee=(0,1,-.5),toe=(0,-1,-.25),flat=0)
HIP=dict(uaL=(-.55,-.35,-1),faL=(.75,.45,-.55)); CROSS=dict(armrel=1,ua=(.02,.42,-1),fa=(-.85,.25,.50),grip=(0,0,1)); HOLD=dict(armrel=1,ua=(-.02,.34,-1),fa=(-.62,.42,.78),grip=(0,0,1))
DN=(.10,.02,-1)
CURLA=dict(ua=(.06,.02,-1),fa=(.10,.14,-1)); CURLB=dict(ua=(.06,.16,-1),fa=(.04,.62,.85))
# ---- chest
E('barbell-bench-press',(58,24),LIE,dict(hs=(.33,-.01,.53),elbow=(1,.45,0)),dict(hs=(.35,.075,.18)),BENCH(),UPR(-.98,1.02),BAR())
E('barbell-incline-bench-press',(60,16),REC(35),dict(hs=(.33,.02,.53),elbow=(1,.35,-.4)),dict(hs=(.35,.09,.18)),INC(35),UPR(-.92,1.32),BAR())
E('chest-dip',(38,6),dict(pelvis=(0,-.12,1.30),tilt=18,bend=6,head=-14,th=(.04,-.02,-1),sh_=(-.05,-1,-.45),toe=(0,-.5,-1)),dict(hand=(.30,.02,1.21),palm=(0,0,-1),grip=(0,1,0),fingers=(-1,0,0),elbow=(.45,-1,0)),dict(pelvis=(0,-.16,1.04),tilt=34),PBARS())
E('dumbbell-incline-fly',(38,18),REC(35),dict(ua=(.18,.0,1),fa=(-.12,.0,1),sup=0),dict(ua=(1,-.05,.02),fa=(.62,.0,.8)),INC(35),DB())
E('dumbbell-bench-press',(40,26),LIE,dict(hs=(.24,0,.53),elbow=(1,.4,0)),dict(hs=(.42,.05,.16)),BENCH(),DB())
E('dumbbell-fly',(35,28),LIE,dict(ua=(.18,.0,1),fa=(-.12,.0,1),sup=0),dict(ua=(1,.05,-.02),fa=(.62,.0,.8)),BENCH(),DB())
E('45-degree-incline-dumbbell-press',(50,16),REC(45),dict(hs=(.24,.02,.53),elbow=(1,.3,-.5)),dict(hs=(.42,.08,.15)),INC(45),DB())
E('lever-incline-hammer-chest-press',(55,14),REC(68,h=.48),dict(hs=(.34,.24,.10),elbow=(1,-.6,-.6)),dict(hs=(.22,.46,.26)),INC(68,h=.48,legs=False),BASE(-.75,.55),LEVER((.40,-.55,1.62),plate=.35),ROD((.40,-.55,.03),(.40,-.55,1.62),mir=True),ROD((-.40,-.55,1.62),(.40,-.55,1.62)),ROD((-.40,-.55,.03),(.40,-.55,.03)))
E('machine-chest-press',(52,12),REC(84,h=.48),dict(hs=(.34,.22,-.06),elbow=(1,-.6,-.4)),dict(hs=(.24,.53,-.02)),INC(84,h=.48,legs=False),SEAT(),BASE(-.55,.55),STACK(-.55),LEVER((.42,-.10,1.75)),ROD((-.42,-.10,1.75),(.42,-.10,1.75)),ROD((0,-.10,1.75),(0,-.50,1.75)))
E('lever-pec-deck-fly-chest',(25,12),REC(86,h=.48),dict(ua=(1,.12,-.02),fa=(.72,.75,0),grip=(0,0,1),fingers=(-1,1,0)),dict(ua=(.22,1,0),fa=(-.25,1,0)),INC(86,h=.48,legs=False),SEAT(),BASE(-.55,.5),STACK(-.55,h=1.85),LEVER((.19,-.12,1.80),stub=.10),ROD((-.19,-.12,1.80),(.19,-.12,1.80)),ROD((0,-.12,1.80),(0,-.5,1.80)))
E('low-to-high-cable-fly',(20,8),d(SPLIT,tilt=6),dict(ua=(.62,-.05,-.8),fa=(.5,.2,-.8),sup=1),dict(ua=(.05,1,-.02),fa=(-.28,1,.35)),THAND((.80,-.30),.20,(1,0),'RL'))
E('cable-fly',(20,8),d(SPLIT,tilt=10),dict(ua=(1,.05,-.05),fa=(.75,.65,-.02),sup=0),dict(ua=(.15,1,-.2),fa=(-.32,1,-.05)),THAND((.80,-.30),1.42,(1,0),'RL'))
E('smith-machine-bench-press',(55,20),LIE,dict(hs=(.33,.04,.53),elbow=(1,.45,0)),dict(hs=(.35,.04,.18)),BENCH(),SMITH())
# ---- shoulders
E('dumbbell-seated-shoulder-press',(32,8),REC(80),dict(hs=(.40,.06,.12),elbow=(1,.3,-1)),dict(hs=(.24,.03,.54)),INC(80),DB())
E('pin-loaded-machine-shoulder-press',(40,10),REC(84,h=.48),dict(hs=(.36,.12,.12),elbow=(1,.2,-1)),dict(hs=(.28,.08,.53)),INC(84,h=.48,legs=False),SEAT(),BASE(-.6,.5),STACK(-.6),LEVER((.44,-.62,1.25)),ROD((-.44,-.62,1.25),(.44,-.62,1.25)))
E('cable-shoulder-press',(22,8),d(ST,tilt=1),dict(hs=(.36,.08,.10),elbow=(1,.2,-1)),dict(hs=(.24,.03,.54)),THAND((.85,-.10),.18,(1,0),'RL'))
E('seated-smith-machine-shoulder-press',(42,8),REC(82),dict(hs=(.34,.13,.12),elbow=(1,.2,-1)),dict(hs=(.33,.10,.52)),INC(82),SMITH(h=2.2))
E('standing-lateral-raise-cable',(12,8),ST,d(HIP,uaR=(-.02,.30,-1),faR=(-.35,.35,-1),sup=0,gripR=(0,1,0)),dict(uaR=(1,.12,-.03),faR=(1,.25,-.02)),THAND((-.72,.16),.16,(-1,0),'R'))
E('dumbbell-lateral-raise',(28,14),ST,dict(ua=(.18,.05,-1),fa=(.08,.15,-1),grip=(0,1,0),fingers=(-1,0,0)),dict(ua=(1,.12,-.04),fa=(1,.30,-.06),fingers=(0,0,-1)),DB())
E('lean-in-dumbbell-lateral-raise',(12,8),d(ST,roll=-14,pelvis=(-.14,0,.955),footR=(-.10,0,.085),footL=(-.36,0,.085),kneeR=(.1,1,0),kneeL=(-.1,1,0)),dict(handL=(-.70,.06,1.30),gripL=(0,0,1),fingersL=(-1,0,0),elbowL=(0,-.4,-1),uaR=(.10,.05,-1),faR=(.06,.15,-1),gripR=(0,1,0),fingersR=(-1,0,0)),dict(uaR=(1,.12,.10),faR=(1,.25,.08),fingersR=(0,0,-1)),DB('R'),ROD((-.755,.06,.02),(-.755,.06,1.95),.024),ROD((-.755,-.35,.025),(-.755,.45,.025)))
E('cable-y-raise',(18,8),d(ST,tilt=6),dict(ua=(-.12,.42,-1),fa=(-.2,.42,-1),sup=0),dict(ua=(.62,.55,.80),fa=(.58,.5,.95)),THAND((.80,.55),.16,(1,0),'RL',cross=True))
E('incline-dumbbell-y-raise',(140,14),dict(pelvis=(0,-.16,.80),tilt=52,bend=0,head=-14,foot=(.14,-.58,.11),toe=(.1,1,-.35),flat=0,knee=(.1,1,-.2)),dict(ua=(.10,.12,-1),fa=(.05,.15,-1),sup=0),dict(ua=(.62,.75,.62),fa=(.6,.8,.7)),PAD((.28,.07,.72),(0,.165,-.02)),lambda k,J,J0:prone_legs(k,J0),DB())
E('machine-lateral-raise',(20,10),SIT(.48),dict(ua=(.22,.05,-1),fa=(.12,1,-.05),grip=(0,0,1),fingers=(-1,0,0)),dict(ua=(1,.10,-.04),fa=(.18,1,.0)),SEAT(),PAD((.28,.07,.55),(0,-.17,-.02)),BASE(-.5,.45),STACK(-.5,h=1.7),lambda k,J,J0:latpads(k,J,'RL'))
E('single-arm-machine-lateral-raise',(20,10),SIT(.48),dict(ua=(.22,.05,-1),fa=(.12,1,-.05),grip=(0,0,1),fingers=(-1,0,0)),dict(uaR=(1,.10,-.04),faR=(.18,1,.0)),SEAT(),PAD((.28,.07,.55),(0,-.17,-.02)),BASE(-.5,.45),STACK(-.5,h=1.7),lambda k,J,J0:latpads(k,J,'RL'))
# rear shoulder
E('reverse-fly',(150,12),SIT(.48,y=0,tilt=4),dict(ua=(.18,1,-.02),fa=(.05,1,0),grip=(0,0,1),fingers=(-1,0,0)),dict(ua=(1,-.10,-.02),fa=(1,.12,0)),SEAT(),PAD((.28,.07,.55),(0,.17,-.08)),BASE(-.25,.75),STACK(.75,h=1.85),LEVER((.16,.12,1.80),stub=.10),ROD((-.16,.12,1.80),(.16,.12,1.80)),ROD((0,.12,1.80),(0,.75,1.80)))
E('single-arm-reverse-pec-deck',(150,12),SIT(.48,y=0,tilt=4),dict(uaR=(.18,1,-.02),faR=(.05,1,0),grip=(0,0,1),fingers=(-1,0,0),handL=(-.17,.32,.88),elbowL=(-.6,-1,-.5)),dict(uaR=(1,-.10,-.02),faR=(1,.12,0)),SEAT(),PAD((.28,.07,.55),(0,.17,-.08)),BASE(-.25,.75),STACK(.75,h=1.85),lambda k,J,J0:LEVER((.16,.12,1.80),stub=.10)(k,J,J0,'R'),ROD((-.16,.12,1.80),(.16,.12,1.80)),ROD((0,.12,1.80),(0,.75,1.80)))
E('cable-standing-supinated-face-pull',(62,8),d(SPLIT,tilt=-2),dict(ua=(.05,1,.12),fa=(-.05,1,.15),grip=(1,0,0),fingers=(0,0,1)),dict(ua=(1,.05,.10),fa=(-.35,.35,1),fingers=(0,-1,.2)),TROPE((0,1.15),1.85))
E('single-arm-45-degree-cable-rear-delt-fly',(150,10),d(ST,tilt=5),d(HIP,uaR=(-.55,1,-.15),faR=(-.75,1,-.1),sup=0,gripR=(0,0,1)),dict(uaR=(1,-.15,-.55),faR=(1,-.05,-.6)),THAND((-.80,.45),1.55,(-1,0),'R'))
E('reverse-cable-crossover',(155,8),d(ST,tilt=2),dict(ua=(-.18,1,.12),fa=(-.30,1,.15),sup=0,grip=(0,0,1)),dict(ua=(1,-.05,.0),fa=(1,.10,0)),THAND((.85,.40),1.75,(1,0),'RL',cross=True))
E('lying-reverse-dumbbell-fly',(145,24),dict(pelvis=(0,-.38,.66),tilt=68,bend=0,head=-16,foot=(.16,-.86,.13),toe=(.1,1,-.5),flat=0,knee=(.1,.3,-1)),dict(ua=(.08,.05,-1),fa=(-.05,.05,-1),sup=0),dict(ua=(1,.0,.12),fa=(1,.02,-.12)),PAD((.28,.07,.80),(0,.165,-.04)),lambda k,J,J0:prone_legs(k,J0),DB())
# ---- triceps
PD=d(ST,tilt=12,pelvis=(0,-.04,.965)); PA,PB=dict(ua=(.04,.12,-1),fa=(-.02,.9,.42)),dict(ua=(.04,.06,-1),fa=(.0,.22,-1))
E('cable-pushdown-straight-bar',(68,8),PD,d(PA,sup=-1,grip=(1,0,0)),PB,TBAR((0,.52),2.05,w=.24))
E('cable-rope-pushdown',(62,8),PD,d(PA,sup=0),dict(ua=(.04,.06,-1),fa=(.18,.18,-1)),TROPE((0,.52),2.05,d=.20))
OH=d(SPLIT,tilt=16,head=-10)
E('overhead-extension-straight-bar',(65,8),OH,dict(ua=(.04,.45,1),fa=(-.05,-1,.05),grip=(1,0,0),sup=-1),dict(fa=(.0,.62,.80)),TBAR((0,-.95),1.35,(0,-1),w=.24))
E('cable-overhead-triceps-extension',(65,8),OH,dict(ua=(.02,.45,1),fa=(-.10,-1,.05),sup=0),dict(fa=(.02,.62,.80)),TROPE((0,-.95),1.35,(0,-1),d=.18))
E('katana-triceps-extension',(28,8),ST,d(HIP,uaR=(.55,.10,1),faR=(-1,-.25,-.35),sup=0),dict(uaR=(.55,.10,1),faR=(.55,.12,.9)),THAND((-.62,-.45),.90,(-1,-.3),'R'))
E('neutral-grip-cable-triceps-kickback',(75,10),HINGE(48,-.16,.93),dict(handL=(-.17,.16,.66),elbowL=(-1,-.3,.3),uaR=(.05,-.72,-.62),faR=(.0,.30,-1),sup=0),dict(faR=(.03,-.80,-.62)),THAND((.20,.85),.62,(0,1),'R'))
KB=dict(pelvis=(-.10,-.25,.93),tilt=76,bend=2,head=-20,thL=(-.15,.12,-1),sh_L=(0,-1,.02),toeL=(0,-1,-.15),flatL=0,footR=(.12,-.22,.085),kneeR=(.2,1,0),toeR=(.2,1,0),handL=(-.24,.28,.50),palmL=(0,.25,-1),elbowL=(-1,-.3,0),gripL=(1,0,0),fingersL=(0,1,-.2))
E('dumbbell-triceps-kickback',(75,12),KB,dict(uaR=(.05,-1,.05),faR=(.0,.12,-1),sup=0),dict(faR=(.03,-1,.02)),BENCH((-.27,-.05),.62,.45,.28),DB('R'))
E('ez-bar-skull-crusher',(68,18),LIE,dict(ua=(-.02,-.22,1),fa=(-.10,-.05,1),grip=(1,0,0),sup=-1),dict(fa=(-.10,-1,-.18)),BENCH(),EZ())
E('dumbbell-skull-crusher',(62,20),LIE,dict(ua=(.0,-.22,1),fa=(.0,-.05,1),sup=0),dict(fa=(.0,-1,-.18)),BENCH(),DB())
E('bench-dip',(62,10),dict(pelvis=(0,.03,.585),tilt=2,bend=0,head=-2,foot=(.12,.74,.085),toe=(.05,.5,1),flat=0,knee=(0,1,1)),dict(hand=(.23,-.14,.515),palm=(0,.15,-1),grip=(1,0,0),fingers=(0,1,-.4),elbow=(.15,-1,.1)),dict(pelvis=(0,.03,.34),tilt=4),BENCH((0,-.27),.55,.45,.30,0))
# ---- biceps
E('cable-bicep-curl-straight-bar',(65,8),ST,d(CURLA,sup=1,grip=(1,0,0)),CURLB,TBAR((0,.62),.16,w=.26))
E('ez-bar-curl',(48,8),ST,d(CURLA,sup=1,grip=(1,0,0)),CURLB,EZ())
E('dumbbell-curl',(42,8),ST,d(CURLA,ua=(.16,.02,-1),fa=(.20,.14,-1),sup=1,grip=(1,0,0)),d(CURLB,ua=(.16,.12,-1),fa=(.18,.62,.85)),DB())
E('dumbbell-hammer-curl',(48,8),ST,d(CURLA,ua=(.12,.02,-1),fa=(.12,.14,-1),sup=0),d(CURLB,ua=(.12,.12,-1),fa=(.08,.62,.85)),DB())
E('cable-rope-hammer-curl',(65,8),ST,d(CURLA,fa=(.02,.14,-1),sup=0),d(CURLB,fa=(.0,.62,.85)),TROPE((0,.62),.16,d=.20))
PR=SIT(.50,tilt=16,bend=8,head=-4); PRA,PRB=dict(ua=(.0,.80,-.62),fa=(.02,.85,-.52)),dict(fa=(.0,.05,1))
def ppad(k,J,J0):
    e=(J0['elR']+J0['elL'])/2; sh=(J0['shR']+J0['shL'])/2; d_=U(sh-e); n=U(np.cross(d_,A(1,0,0))); n=n if n[2]>0 else -n; k.box(e+d_*.08-n*.085,(.48,.32,.07),'pad',np.stack([A(1,0,0),d_,n],1),.03); q=e-n*.12; k.rod(q,(0,q[1],.03),.03,'frame')
    k.rod((0,-.05,.03),(0,q[1]+.1,.03),.03,'frame'); [k.rod((-.25,y,.025),(.25,y,.025),.026,'frame') for y in(-.05,q[1]+.1)]
E('ez-barbell-preacher-curl',(62,10),PR,d(PRA,sup=1,grip=(1,0,0)),PRB,SEAT(),ppad,EZ())
E('dumbbell-preacher-curl',(52,10),PR,d(PRA,sup=1,grip=(1,0,0)),PRB,SEAT(),ppad,DB())
E('single-arm-bayesian-curl',(62,8),SPLIT,d(HIP,uaR=(.08,-.42,-1),faR=(.08,-.55,-1),supR=1),dict(uaR=(.08,-.28,-1),faR=(.05,.62,.70)),THAND((.22,-.95),.16,(0,-1),'R'))
CC=SIT(.45,tilt=44,bend=14,head=-14,foot=(.34,.34,.085),knee=(.8,1,.6),toe=(.7,1,0))
E('dumbbell-concentration-curl',(28,10),CC,dict(uaR=(.05,.10,-1),faR=(-.05,.10,-1),handL=(-.28,.22,.62),elbowL=(-1,-.3,.5),supR=1),dict(uaR=(.05,.10,-1),faR=(-.28,.55,.72)),BENCH((0,-.02),.55,.45,.30,0),DB('R'))
E('cable-concentration-curl',(22,10),CC,dict(uaR=(.05,.10,-1),faR=(-.02,.22,-1),handL=(-.28,.22,.62),elbowL=(-1,-.3,.5),supR=1),dict(uaR=(.05,.10,-1),faR=(-.28,.55,.72)),BENCH((0,-.02),.55,.45,.30,0),THAND((-.80,.38),.16,(-1,0),'R'))
E('incline-dumbbell-curl',(55,10),REC(56),dict(ua=(.10,-.10,-1),fa=(.12,-.02,-1),sup=1,grip=(1,0,0)),dict(ua=(.10,.0,-1),fa=(.08,.80,.62)),INC(56),DB())
E('seated-high-cable-curl',(10,8),SIT(.48),dict(ua=(1,.12,.05),fa=(1,.15,.12),supR=1,supL=1),dict(fa=(-.72,.10,.72)),BENCH((0,0),.40,.48,.30,0),THAND((.95,.10),1.62,(1,0),'RL'))
# ---- forearms
WR=SIT(.45,tilt=34,bend=10,head=-12,foot=(.15,.42,.085)); WA=dict(ua=(-.06,.42,-.9),fa=(-.04,1,-.12),grip=(1,0,0))
E('dumbbell-wrist-curl',(55,14),WR,d(WA,sup=1,palm=(0,.75,-.70)),dict(palm=(0,.70,.75)),BENCH((0,-.05),.45,.45,.30,0),DB())
E('dumbbell-wrist-extension',(55,14),WR,d(WA,sup=-1,palm=(0,.75,-.70)),dict(palm=(0,.70,.75)),BENCH((0,-.05),.45,.45,.30,0),DB())
E('cable-wrist-curl',(60,14),WR,d(WA,sup=1,palm=(0,.75,-.70)),dict(palm=(0,.70,.75)),BENCH((0,-.05),.45,.45,.30,0),TBAR((0,1.15),.16,w=.22))
E('cable-wrist-extension',(60,14),WR,d(WA,sup=-1,palm=(0,.75,-.70)),dict(palm=(0,.70,.75)),BENCH((0,-.05),.45,.45,.30,0),TBAR((0,1.15),.16,w=.22))
# ---- lats
PDN=SIT(.475,y=-.02,tilt=-4,head=-6,foot=(.17,.40,.085)); 
def pdm(k,J,J0): lifts_k_pulldown(k,J,J0)
def pull(w,b=.10,**k): return dict(hs=(w,.10,.55 if w<.35 else .50),shrug=.045,**d(dict(elbow=(.9,-.35,-.6),palm=(0,.0,1)),k)),dict(hs=(w,.12,b),shrug=-.01,tilt=-13,bend=-4)
def PULLM(kind): # the pulldown station with its handle
    def f(k,J,J0):
        k.box((0,-.02,.44),(.36,.36,.07),'pad',bev=.03); k.rod((0,0,.02),(0,0,.41),.03,'frame'); k.rod((0,-.2,.03),(0,.78,.03),.032,'frame'); k.rod((0,.72,.03),(0,.72,2.22),.036,'frame'); k.rod((0,.72,2.20),(0,.13,2.20),.034,'frame')
        for s in(1,-1): k.rod((s*.03,.335,.675),(s*.25,.335,.675),.055,'pad',.02)
        k.rod((0,.335,.675),(0,.72,.60),.022,'frame')
        for i in range(9): k.box((0,.82,.20+i*.072),(.27,.12,.062),'plate',bev=.008)
        for y in(-.2,.78): k.rod((-.26,y,.025),(.26,y,.025),.027,'frame')
        h=mid(J); p=A(0,.13,2.17); k.rod((-.025,.13,2.17),(.025,.13,2.17),.05,'frame')
        if kind=='wide': k.rod(h-A(.30,0,0),h+A(.30,0,0),.014); [k.rod(h+A(s*.295,0,0),h+A(s*.52,0,-.075),.016) for s in(1,-1)]; wire(k,h,p)
        elif kind=='mid': k.rod(h-A(.36,0,0),h+A(.36,0,0),.014); wire(k,h,p)
        elif kind=='neutral': [k.rod(G(J,s)-A(0,.07,0),G(J,s)+A(0,.07,0),.015) for s in 'RL']; k.rod(G(J,'R')+A(0,0,.0),h+A(0,0,.10),.013); k.rod(G(J,'L'),h+A(0,0,.10),.013); wire(k,h+A(0,0,.10),p)
        elif kind=='one': g=G(J,'R'); k.rod(g-A(.06,0,0),g+A(.06,0,0),.015); wire(k,g,p)
    return f
for id,w,kd,x in(('wide-grip-cable-lat-pulldown',.44,'wide',{}),('overhand-grip-cable-lat-pulldown',.29,'mid',{}),('cable-neutral-grip-lat-pulldown',.17,'neutral',dict(grip=(0,1,0),fingers=(-1,0,0),elbow=(.35,.25,-1)))): a,b=pull(w,.12,**x); E(id,(145,10),PDN,a,b,PULLM(kd))
E('single-arm-cable-lat-pulldown',(140,10),PDN,dict(hsR=(.16,.12,.56),shrugR=.05,elbowR=(.9,-.35,-.6),palmR=(0,0,1),gripR=(0,1,0),fingersR=(-1,0,0),handL=(-.17,.30,.66),elbowL=(-1,-.5,-.2)),dict(hsR=(.24,.06,.08),shrugR=-.01),PULLM('one'))
E('machine-pulldown',(140,10),PDN,dict(hs=(.34,.14,.50),shrug=.04,elbow=(.9,-.35,-.6),palm=(0,0,1)),dict(hs=(.36,.10,.10),shrug=-.01),SEAT(),ROLL('kn',(.10,-.07),now=False),BASE(-.3,.85),STACK(.85,h=2.05),LEVER((.40,.80,1.95),plate=None),ROD((-.40,.80,1.95),(.40,.80,1.95)),ROD((0,.335,.64),(0,.80,.60),.022))
PU=lambda w,**k:dict(d(dict(hand=(w,.0,2.14),palm=(0,0,1),elbow=(.9,-.2,-.6),pelvis=(0,-.02,1.13),tilt=-3,bend=-2,head=-6,shrug=.045,th=(.04,.08,-1),sh_=(-.06,-.75,-.65),toe=(0,-.6,-1)),**k)); PUB_=dict(pelvis=(0,-.10,1.50),tilt=-12,bend=-4,shrug=-.01)
E('wide-grip-pull-up',(150,6),PU(.46),{},d(PUB_,pelvis=(0,-.10,1.42)),PUB(2.2,x=.70))
E('pull-up',(150,6),PU(.30),{},PUB_,PUB(2.2))
E('close-grip-pull-up',(150,6),PU(.13),{},d(PUB_,pelvis=(0,-.14,1.49)),PUB(2.2))
def belt(k,J,J0): c=J['P']+A(0,.09,-.42); k.plate(c,(0,1,0),.17,.04); wire(k,J['P']+J['Rp']@A(.10,.09,.02),c+A(0,0,.10)); wire(k,J['P']+J['Rp']@A(-.10,.09,.02),c+A(0,0,.10))
E('weighted-hammer-grip-pull-up-on-dip',(58,6),PU(.24,grip=(0,1,0),fingers=(-1,0,0)),{},PUB_,PBARS(L=.34),belt)
LP=dict(ua=(.06,1,.62),fa=(.0,1,.50)),dict(ua=(.10,.12,-1),fa=(.02,.32,-1),tilt=12)
E('lat-prayer-straight-bar',(72,8),d(ST,tilt=30,pelvis=(0,-.12,.955),head=-8),d(LP[0],grip=(1,0,0),sup=-1),LP[1],TBAR((0,.78),2.05,w=.26))
E('cable-lat-pullover',(62,8),d(ST,tilt=36,pelvis=(0,-.14,.95),head=-8),d(LP[0],ua=(.06,1,.70),sup=0),d(LP[1],ua=(.14,.06,-1),fa=(.08,.25,-1),tilt=14),TROPE((0,.78),2.05,d=.20))
E('dumbbell-pullover',(68,18),LIE,dict(ua=(-.10,-.05,1),fa=(-.36,-.05,1),grip=(0,1,0),fingers=(-1,0,0)),dict(ua=(-.05,-1,.18),fa=(-.36,-1,.02),grip=(0,0,1)),BENCH(),lambda k,J,J0:k.bell(mid(J)+U(mid(J)-J['S'])*.05,U(mid(J)-J['S']),.075,.13))
E('machine-lat-pullover',(98,10),REC(80,h=.48),dict(ua=(.10,.30,1),fa=(-.22,.05,1),grip=(1,0,0),fingers=(0,1,0)),dict(ua=(.12,.50,-1),fa=(-.22,.75,-.65),fingers=(0,-.3,-1)),INC(80,h=.48,legs=False),SEAT(),BASE(-.6,.5),STACK(-.6),lambda k,J,J0:pullover(k,J))
def pullover(k,J):
    c=mid(J); k.rod(c-A(.20,0,0),c+A(.20,0,0),.017,'plate')
    for s in(1,-1): p=A(s*.36,J['S'][1],J['S'][2]); k.rod(c+A(s*.20,0,0),c+A(s*.36,0,0),.02,'frame'); k.rod(c+A(s*.36,0,0),p,.022,'frame'); k.rod(p-A(.04,0,0),p+A(.04,0,0),.05,'frame'); k.rod(p,(s*.36,-.60,1.0),.024,'frame')
# ---- rows
RW=dict(pelvis=(0,-.10,.42),tilt=10,bend=4,head=-6,foot=(.14,.66,.40),knee=(.15,.3,1),toe=(.06,.32,1),flat=0)
def rowm(k,J,J0): k.box((0,-.12,.29),(.34,.60,.06),'pad',bev=.025); k.rod((0,-.35,.03),(0,-.35,.26),.03,'frame'); k.rod((0,-.4,.03),(0,1.3,.03),.032,'frame'); k.rod((-.25,-.4,.025),(.25,-.4,.025),.027,'frame'); tower(k,(0,1.12),.72,(0,1),1.7)
def rowh(kind):
    def f(k,J,J0):
        c=mid(J); q=A(0,1.12,.72)
        if kind=='v': j=c+A(0,.12,0); [k.rod(G(J,s)-hand(J,s)[0]*.06,G(J,s)+hand(J,s)[0]*.06,.015) for s in 'RL']; [k.rod(G(J,s),j,.012) for s in 'RL']; wire(k,j,q)
        elif kind=='bar': w=abs(G(J,'R')[0])+.10; k.rod(c-A(w,0,0),c+A(w,0,0),.015); wire(k,c,q)
        else: [ (k.rod(G(J,s)-hand(J,s)[0]*.06,G(J,s)+hand(J,s)[0]*.06,.015),wire(k,G(J,s),q)) for s in 'RL']
    return f
E('seated-row',(118,10),RW,dict(ua=(-.05,1,-.45),fa=(-.38,1,-.15),sup=0,reach=.03),dict(tilt=-6,ua=(.12,-.50,-1),fa=(-.38,1,.12),reach=-.02),rowm,rowh('v'))
E('wide-grip-cable-row',(125,12),RW,dict(ua=(.35,1,-.35),fa=(.12,1,-.15),grip=(1,0,0),sup=-1,reach=.03),dict(tilt=-6,ua=(1,-.45,-.55),fa=(.0,1,.0),reach=-.02),rowm,rowh('bar'))
E('dual-handle-elbows-out-cable-row',(125,12),RW,dict(ua=(.10,1,-.35),fa=(-.10,1,-.15),grip=(1,0,0),sup=-1,reach=.03),dict(tilt=-4,ua=(1,-.45,-.35),fa=(-.12,1,-.05),reach=-.02),rowm,rowh('two'))
E('single-arm-row',(72,12),KB,dict(uaR=(.04,.10,-1),faR=(.02,.10,-1),sup=0),dict(uaR=(.10,-1,.10),faR=(.0,.12,-1),shrugR=-.01),BENCH((-.27,-.05),.62,.45,.28),DB('R'))
E('t-bar-row',(62,12),HINGE(48,-.27,.84,foot=(.24,-.05,.085)),dict(hand=(.065,.24,.62),grip=(0,1,0),fingers=(-1,0,0),elbow=(.4,-1,.2)),dict(hand=(.065,.17,.90)),LAND((0,-1.25,.05),.40))
E('deficit-pendlay-row',(58,8),HINGE(78,-.34,.86,foot=(.14,0,.155),flat=1),dict(hand=(.34,.14,.40),palm=(0,0,-1),elbow=(.8,-.7,.4)),dict(hand=(.34,.02,.70)),FEET(.07,.62,.42),BAR())
E('bent-over-barbell-row',(55,8),HINGE(62,-.26,.91),dict(ua=(.18,.05,-1),fa=(.10,.08,-1),grip=(1,0,0),fingers=(0,-1,0)),dict(ua=(.62,-1,-.10),fa=(-.05,.12,-1)),BAR())
E('smith-machine-row',(52,8),HINGE(62,-.26,.91),dict(ua=(.18,.05,-1),fa=(.10,.05,-1),grip=(1,0,0),fingers=(0,-1,0)),dict(ua=(.62,-1,-.10),fa=(-.05,.42,-1)),SMITH())
E('meadows-row',(142,14),d(HINGE(58,-.20,.90),footR=(.16,-.38,.10),footL=(-.10,.10,.085)),dict(handL=(-.16,.16,.60),elbowL=(-1,0,.3),uaR=(.10,.05,-1),faR=(.05,.05,-1),gripR=(1,0,0),fingersR=(0,-1,0)),dict(uaR=(.62,-1,.05),faR=(-.0,.12,-1)),lambda k,J,J0:meadow(k,J))
def meadow(k,J): g=G(J,'R'); p=A(1.75,g[1]+.10,.05); u=U(p-g); k.rod(g-u*.10,g+u*.34,.024); k.rod(g+u*.30,p,.016); k.plate(g+u*.24,u,.20,.045); k.ball(p,.045,'frame'); k.rod((p[0],p[1],0),p,.03,'frame')
def prone_legs(k,J0): # the bench under a face-down lifter
    c=J0['C']+J0['Rc']@A(0,.19,-.02); lo=J0['C']+J0['Rc']@A(0,.20,-.32); k.rod(c,(0,c[1]+.10,.04),.026,'frame'); k.rod(lo,(0,c[1]+.10,.04),.022,'frame'); k.rod((0,lo[1]-.05,.03),(0,c[1]+.25,.03),.028,'frame'); [k.rod((-.23,y,.025),(.23,y,.025),.026,'frame') for y in(lo[1]-.05,c[1]+.25)]
PRN=dict(pelvis=(0,-.24,.76),tilt=52,bend=0,head=-14,foot=(.15,-.66,.12),toe=(.1,1,-.4),flat=0,knee=(.1,1,-.2)); RA,RB=dict(ua=(.06,.05,-1),fa=(.02,.05,-1),sup=0),dict(ua=(.40,-1,-.05),fa=(.02,.10,-1),shrug=-.01)
E('chest-supported-dumbbell-row',(60,12),PRN,RA,RB,PAD((.28,.07,.72),(0,.165,-.04)),lambda k,J,J0:prone_legs(k,J0),DB())
E('helms-row',(58,10),HINGE(56,-.24,.92),RA,d(RB,ua=(.55,-1,-.05)),PAD((.28,.07,.42),(0,.165,.05)),lambda k,J,J0:prone_legs(k,J0),DB())
CS=SIT(.46,tilt=6,head=-4); 
E('chest-supported-machine-row',(128,12),CS,dict(ua=(.12,1,-.35),fa=(.0,1,-.12),sup=0,reach=.03),dict(ua=(.30,-.75,-.80),fa=(.0,1,.05),reach=-.02),SEAT(),PAD((.28,.07,.42),(0,.165,-.02)),BASE(-.25,.95),STACK(.95),LEVER((.34,.62,1.65)),ROD((-.34,.62,1.65),(.34,.62,1.65)),ROD((0,.62,1.65),(0,.95,1.65)),ROD((0,.30,1.02),(0,.95,.95),.024))
E('overhand-grip-plate-loaded-row',(128,12),CS,dict(ua=(.38,1,-.22),fa=(.12,1,-.12),grip=(1,0,0),sup=-1,reach=.03),dict(ua=(.95,-.65,-.45),fa=(.0,1,.0),reach=-.02),SEAT(),PAD((.28,.07,.42),(0,.165,-.02)),BASE(-.25,.90),LEVER((.46,.62,1.70),plate=.30),ROD((-.46,.62,1.70),(.46,.62,1.70)),ROD((.46,.62,1.70),(.46,.80,.03),mir=True),ROD((-.46,.80,.03),(.46,.80,.03)),ROD((0,.30,1.02),(0,.80,.05),.024))
# ---- traps
HANG=dict(ua=(.12,.03,-1),fa=(.08,.08,-1))
E('barbell-shrug',(35,8),ST,d(HANG,grip=(1,0,0),fingers=(0,-1,0),shrug=-.012),dict(shrug=.08),BAR(plates=((.225,.05),(.225,.05))))
E('dumbbell-shrug',(35,8),ST,d(HANG,ua=(.16,.0,-1),grip=(0,1,0),fingers=(-1,0,0),shrug=-.012),dict(shrug=.08),DB(r=.085,L=.17))
E('pause-cable-shrug-in',(25,8),ST,d(HIP,uaR=(.42,.02,-1),faR=(.42,.05,-1),sup=0,gripR=(0,1,0),shrugR=-.015),dict(uaR=(.22,.02,-1),faR=(.22,.05,-1),shrugR=.08),THAND((.85,.02),.16,(1,0),'R'))
E('machine-shrug',(40,10),SIT(.42),d(HANG,ua=(.22,.05,-1),fa=(.10,.05,-1),grip=(0,1,0),fingers=(-1,0,0),shrug=-.012),dict(shrug=.08),SEAT(),PAD((.28,.07,.5),(0,-.17,-.02)),BASE(-.6,.5),STACK(-.6,h=1.5),LEVER((.40,-.60,.62)))
# ---- legs: squat pattern
SQ=dict(pelvis=(0,0,.965),tilt=6,bend=2,head=-6,foot=(.19,.0,.085),knee=(.45,1,0),toe=(.42,1,0)); SQB=dict(pelvis=(0,-.27,.47),tilt=34,bend=2,head=-26)
SQH=dict(hand=(.34,-.065,1.435),elbow=(.35,-.45,-1),palm=(-.2,-.3,.9)),dict(hand=(.34,.115,.925),elbow=(.35,-.7,-1),palm=(-.2,-.1,.9))
def onbar(b,w=.34): # hands on a bar that lies across the back
    P=V(*b['pelvis']); R1=rotx(-(b['tilt']+b.get('bend',2)/2)*D); R2=rotx(-(b['tilt']+b.get('bend',2))*D); c=P+R1@V(0,0,.16)+R2@V(0,0,.17)+R2@V(0,-.125,.185); p=U(V(-.2,-.2,.9)); return dict(hand=tuple(c+V(w,0,0)-p*.058),palm=tuple(p))
def bk(b,**k): return d(b,onbar(b),dict(elbow=(.35,-.6,-1)),k)
E('barbell-squat',(52,8),SQ,bk(SQ),bk(SQB),BACKBAR())
SMQ,SMB=d(SQ,foot=(.19,.10,.085)),dict(pelvis=(0,-.115,.48),tilt=16,bend=2,head=-10)
E('smith-machine-back-squat',(50,8),SMQ,bk(SMQ),bk(SMB),BACKBAR(True))
E('goblet-squat',(35,8),SQ,HOLD,d(SQB,pelvis=(0,-.22,.46),tilt=20,head=-12),GOB())
E('hack-squat',(68,10),dict(pelvis=(0,-.045,1.03),tilt=-38,bend=0,head=14,foot=(.17,.62,.42),knee=(.35,1,.6),toe=(.25,.80,.58),flat=0),dict(armrel=1,ua=(.35,.35,-1),fa=(.12,.30,1),grip=(0,1,0),fingers=(-1,0,0)),dict(pelvis=(0,.17,.76)),PAD((.34,.07,.85),(0,-.165,-.05),now=True),PAD((.10,.16,.07),(.13,0,.245),now=True),PAD((.10,.16,.07),(-.13,0,.245),now=True),FPLATE(now=False,size=(.62,.03,.45)),lambda k,J,J0:sled(k,J,J0,38))
def grips(k,J):
    for s in 'RL': g=G(J,s); ax=hand(J,s)[0]; k.rod(g-ax*.07,g+ax*.07,.016,'plate'); q=J['C']+J['Rc']@A(.13 if s=='R' else -.13,.02,.30); k.rod(g+ax*.0,q,.012,'frame')
def sled(k,J,J0,ang):
    grips(k,J)
    u=J0['Rc']@A(0,0,1); n=J0['Rc']@A(0,1,0); o=J0['C']-n*.24
    for s in(1,-1):
        a=o+u*.50+A(s*.28,0,0); b=o-u*((o[2]-.12)/u[2])+A(s*.28,0,0); k.rod(a,b,.026,'frame'); k.rod(a,(s*.28,a[1]-.05,.03),.026,'frame'); q=J['C']-n*.20+A(s*.28,0,0)-u*.12; k.rod(q,q+A(s*.20,0,0),.022); k.plate(q+A(s*.10,0,0),(1,0,0),.20,.05); k.rod((s*.28,a[1]-.15,.025),(s*.28,.80,.025),.028,'frame')
    k.rod((-.28,.80,.025),(.28,.80,.025),.028,'frame'); a=(J0['anR']+J0['anL'])/2; k.rod((0,a[1]+.10,a[2]-.10),(0,.80,.03),.028,'frame')
E('lever-pendulum-squat',(68,10),dict(pelvis=(0,-.10,1.06),tilt=-22,bend=0,head=8,foot=(.17,.32,.26),knee=(.35,1,.3),toe=(.25,.92,.30),flat=0),dict(armrel=1,ua=(.35,.35,-1),fa=(.12,.30,1),grip=(0,1,0),fingers=(-1,0,0)),dict(pelvis=(0,-.06,.66),tilt=-30),PAD((.34,.07,.85),(0,-.165,-.05),now=True),PAD((.10,.16,.07),(.13,0,.245),now=True),PAD((.10,.16,.07),(-.13,0,.245),now=True),FPLATE(now=False,size=(.62,.03,.45)),lambda k,J,J0:pend(k,J,J0))
def pend(k,J,J0):
    grips(k,J)
    a=(J0['anR']+J0['anL'])/2; k.rod((0,a[1]+.05,a[2]-.11),(0,a[1]+.1,.03),.03,'frame')
    for s in(1,-1):
        p=A(s*.36,-.75,1.95); q=J['C']+J['Rc']@A(s*.17,-.20,.10); r=A(s*.36,q[1],q[2]); k.rod(q,r,.022,'frame'); k.rod(r,p,.026,'frame'); e=p+U(p-r)*.36; k.rod(p,e,.026,'frame'); k.plate(e+A(s*.08,0,0),(1,0,0),.20,.05); k.rod(e,e+A(s*.16,0,0),.02); k.rod(p,(s*.36,-.75,.03),.03,'frame'); k.rod((s*.36,-.95,.025),(s*.36,.55,.025),.028,'frame')
    k.rod((-.36,-.75,1.95),(.36,-.75,1.95),.03,'frame'); k.rod((-.36,.55,.025),(.36,.55,.025),.028,'frame')
E('45-degree-leg-press',(72,12),dict(pelvis=(0,-.22,.42),tilt=-52,bend=4,head=10,foot=(.17,.36,.94),knee=(.35,-.5,1),toe=(.12,-.70,.72),flat=0),dict(hand=(.27,-.10,.42),elbow=(.6,-1,0),palm=(0,.4,-1),grip=(0,1,0),fingers=(-1,0,0)),dict(foot=(.17,.09,.70)),PAD((.34,.07,.75),(0,-.165,-.08)),PAD((.34,.30,.07),(0,.03,-.13),'P','Rp'),FPLATE(size=(.60,.03,.46),along=.03,rail=((.36,-.10,.32),(.36,.75,1.17)),plates=True),ROD((.36,.75,1.17),(.36,.80,.03),mir=True),ROD((.36,-.70,.03),(.36,.80,.03),mir=True),ROD((.36,-.10,.32),(.36,-.20,.03),mir=True),ROD((-.36,-.70,.03),(.36,-.70,.03)),ROD((0,-.62,.60),(0,-.70,.03)),ROD((-.36,-.20,.20),(.36,-.20,.20)))
E('sissy-squat',(68,8),d(ST,tilt=0,foot=(.10,0,.15),toe=(.1,1,-.75),flat=0,pelvis=(0,.04,1.0)),dict(handL=(-.34,.24,1.13),elbowL=(-1,-.3,-1),uaR=(.10,.35,-1),faR=(-.85,.35,.4),gripL=(0,0,1),fingersL=(1,0,0)),dict(pelvis=(0,.02,.62),tilt=-38,bend=0,head=12,foot=(.10,-.08,.17)),lambda k,J,J0:post(k,J))
def post(k,J): g=G(J,'L'); y=g[1]; k.rod((g[0],y,.02),(g[0],y,1.7),.022,'frame'); k.rod((g[0],y-.35,.025),(g[0],y+.45,.025),.028,'frame')
E('reverse-nordic',(72,8),d(KNEEL,tilt=0,pelvis=(0,-.01,.50)),CROSS,dict(pelvis=(0,-.30,.375),tilt=-40,bend=0,head=14),lambda k,J,J0:k.box((0,-.22,.0),(.62,.85,.03),'pad',bev=.01))
# lunge pattern
LG=dict(footR=(.11,.38,.085),footL=(-.11,-.46,.165),toeR=(.06,1,0),toeL=(-.04,1,-.95),flatL=0,kneeR=(.12,1,.2),kneeL=(-.05,1,-.4),pelvis=(0,-.02,.88),tilt=5); LGB=dict(pelvis=(0,-.03,.555),tilt=10); HD=dict(ua=(.10,.0,-1),fa=(.08,.03,-1),grip=(0,1,0),fingers=(-1,0,0))
E('dumbbell-static-lunge',(62,8),LG,HD,LGB,DB())
E('dumbbell-reverse-lunge',(62,8),d(ST,footR=(.11,.38,.085),footL=(-.11,.38,.085),toeR=(.06,1,0),toeL=(-.06,1,0),flatL=1,pelvis=(0,.38,.965)),HD,dict(footL=(-.11,-.46,.165),toeL=(-.04,1,-.95),flatL=0,**LGB),DB())
E('dumbbell-walking-lunge',(50,8),d(ST,footR=(.11,-.46,.085),footL=(-.11,-.46,.085),toeR=(.06,1,0),toeL=(-.06,1,0),flatL=1,pelvis=(0,-.46,.965)),HD,dict(footR=(.11,.38,.085),footL=(-.11,-.46,.165),toeL=(-.04,1,-.95),flatL=0,**LGB),DB())
E('bulgarian-split-squat',(62,8),dict(footR=(.11,.30,.085),footL=(-.10,-.66,.56),toeR=(.06,1,0),toeL=(0,-1,-.25),flatL=0,kneeR=(.12,1,.2),kneeL=(-.05,.6,-1),pelvis=(0,-.02,.90),tilt=10,head=-6),HD,dict(pelvis=(0,-.14,.60),tilt=22),BENCH((0,-.74),.45,.45,.30,0),DB())
SL,SLB=d(LG,bend=2),d(LGB,bend=2)
E('smith-machine-static-lunge',(55,8),SL,bk(SL,pelvis=(0,-.03,.88)),bk(d(SLB,pelvis=(0,-.02,.555),tilt=7)),BACKBAR(True))
E('smith-machine-front-foot-elevated-split-squat',(55,8),d(SL,footR=(.11,.38,.185),flatR=1),bk(SL,pelvis=(0,-.03,.875)),bk(d(SLB,pelvis=(0,-.02,.56),tilt=7)),BACKBAR(True),BOX((.11,.42,.05),(.24,.36,.10)))
E('dumbbell-step-up',(58,8),dict(footR=(.11,.36,.485),footL=(-.11,-.14,.085),toeR=(.06,1,0),toeL=(-.06,1,0),flat=1,kneeR=(.15,1,.4),kneeL=(-.1,1,0),pelvis=(0,-.02,.925),tilt=14,head=-8,bend=0),HD,dict(pelvis=(0,.34,1.365),tilt=4,footL=(-.11,.34,.50)),BOX((0,.42,.20),(.62,.42,.40),'pad',.02),DB())
E('lateral-band-walk',(24,8),dict(pelvis=(0,-.16,.80),tilt=26,bend=2,head=-16,foot=(.21,.0,.085),knee=(.28,1,0),toe=(.12,1,0)),CROSS,dict(pelvis=(.17,-.16,.76),footR=(.50,0,.085),footL=(-.21,0,.085)),BAND())
# ---- hinge
E('barbell-romanian-deadlift',(118,7),d(ST,tilt=3),dict(hand=(.25,.075,.88),palm=(0,0,-1),fingers=(0,-1,0),elbow=(.6,-1,0)),dict(pelvis=(0,-.25,.89),tilt=70,bend=6,head=-22,hand=(.25,.16,.50)),BAR(plates=((.225,.05),(.225,.05))))
E('dumbbell-romanian-deadlift',(118,7),d(ST,tilt=3),dict(hand=(.20,.11,.89),palm=(0,0,-1),fingers=(0,-1,0),elbow=(.6,-1,0)),dict(pelvis=(0,-.25,.89),tilt=70,bend=6,head=-22,hand=(.17,.17,.50)),DB())
E('stiff-leg-deadlift',(110,7),d(ST,tilt=3,knee=(.1,1,0)),dict(hand=(.25,.075,.88),palm=(0,0,-1),fingers=(0,-1,0),elbow=(.6,-1,0)),dict(pelvis=(0,-.18,.935),tilt=88,bend=10,head=-22,hand=(.25,.22,.42)),BAR(plates=((.225,.05),(.225,.05))))
E('barbell-sumo-deadlift',(28,8),dict(pelvis=(0,-.20,.56),tilt=50,bend=4,head=-26,foot=(.42,0,.085),knee=(1,.65,0),toe=(.85,1,0)),dict(hand=(.17,.12,.29),palm=(0,0,-1),fingers=(0,-1,0),elbow=(.6,-1,0)),dict(pelvis=(0,0,.875),tilt=3,bend=2,head=-3,hand=(.17,.08,.78)),BAR())
E('cable-pull-through',(118,8),d(HINGE(72,-.26,.88),foot=(.20,0,.085)),dict(hand=(.035,.02,.52),grip=(0,0,1),fingers=(-1,0,0),elbow=(1,0,.2)),dict(pelvis=(0,.02,.965),tilt=-3,bend=0,head=0,hand=(.035,.12,.92)),TROPE((0,-1.0),.18,(0,-1),d=.16))
E('goblet-roman-chair-hip-hinge',(75,8),dict(pelvis=(0,.14,.98),tilt=118,bend=10,head=-12,foot=(.11,-.44,.38),knee=(.1,.7,-.7),toe=(.12,.72,-.70),flat=0),HOLD,dict(tilt=46,bend=0,head=-4),lambda k,J,J0:roman(k,J0),GOB())
E('45-degree-back-extension',(75,8),dict(pelvis=(0,.14,.98),tilt=118,bend=10,head=-12,foot=(.11,-.44,.38),knee=(.1,.7,-.7),toe=(.12,.72,-.70),flat=0),CROSS,dict(tilt=46,bend=0,head=-4),lambda k,J,J0:roman(k,J0))
def roman(k,J0):
    h=(J0['hpR']+J0['hpL'])/2; a=(J0['anR']+J0['anL'])/2; u=U(h-a); n=U(np.cross(A(1,0,0),u)); n=n if n[2]<0 else -n; c=h+n*.145-u*.06; R=np.stack([A(1,0,0),u,n],1); k.box(c,(.36,.24,.09),'pad',R,.035); p=a-u*.105+n*.04; k.box(p,(.44,.30,.03),'frame',np.stack([A(1,0,0),n,u],1),.01); q=a-n*.075+u*.06; k.rod(q-A(.2,0,0),q+A(.2,0,0),.045,'pad',.02)
    k.rod(c+n*.05,p+n*.06,.028,'frame'); k.rod(c+n*.05,(0,c[1]+.10,.03),.03,'frame'); k.rod(p,(0,p[1]-.02,.03),.03,'frame'); k.rod((0,p[1]-.12,.03),(0,c[1]+.2,.03),.03,'frame'); [k.rod((-.27,y,.025),(.27,y,.025),.027,'frame') for y in(p[1]-.12,c[1]+.2)]; [k.rod(q+A(s*.2,0,0),p+A(s*.2,0,0),.018,'frame') for s in(1,-1)]
E('lever-hip-thrust',(66,12),dict(pelvis=(0,.02,.33),tilt=-48,bend=0,head=24,foot=(.18,.60,.085),knee=(.25,.5,1),toe=(.2,1,0)),dict(ua=(.55,.40,-.55),fa=(-.10,1,.15),grip=(0,1,0),fingers=(-1,0,0)),dict(pelvis=(0,.16,.545),tilt=-88,head=30,ua=(.55,.40,-.35),fa=(-.10,1,.10)),BOX((0,-.42,.42),(.70,.24,.16),'pad',.04),ROD((-.28,-.42,.36),(-.28,-.42,.03)),ROD((.28,-.42,.36),(.28,-.42,.03)),ROD((.52,-.60,.03),(.52,.75,.03),mir=True),ROD((-.52,-.42,.05),(.52,-.42,.05)),lambda k,J,J0:thrust(k,J))
def thrust(k,J):
    c=J['P']+J['Rp']@A(0,.165,-.01); k.rod(c-A(.22,0,0),c+A(.22,0,0),.055,'pad',.02)
    for s in(1,-1): e=c+A(s*.52,0,0); p=A(s*.52,-.50,.42); k.rod(c+A(s*.2,0,0),e,.024,'frame'); k.rod(e,p,.026,'frame'); k.rod(p,(s*.52,-.50,.03),.028,'frame'); k.plate(e+A(s*.09,0,0),(1,0,0),.20,.05); k.rod(e,e+A(s*.18,0,0),.022)
E('glute-kickback',(80,8),dict(pelvis=(0,-.10,.96),tilt=30,bend=2,head=-14,footL=(-.11,-.02,.115),toeL=(-.05,1,0),flatL=1,kneeL=(0,1,0),thR=(.02,.62,-.80),sh_R=(0,-.55,-1),toeR=(.03,1,-.55),flatR=0),dict(hand=(.20,.46,1.16),palm=(0,1,.1),grip=(0,0,1),fingers=(-1,0,0),elbow=(.8,-.3,-1)),dict(thR=(.02,-.55,-.85),sh_R=(0,-.80,-.75),toeR=(.03,.75,-1),tilt=36),BOX((-.11,.02,.015),(.30,.42,.03),'frame',.01),PAD((.28,.07,.34),(0,.165,-.10)),ROD((.20,.52,.85),(.20,.52,1.32),.016,'plate',True),ROD((-.20,.52,1.05),(.20,.52,1.05),.024),STACK(.70,h=1.55),BASE(-.35,.70),lambda k,J,J0:kick(k,J))
def kick(k,J): a=J['anR']; d_=U(a-J['knR']); t=J['tdR']; n=U(d_-np.dot(d_,t)*t); c=a+n*.10+t*.04; k.box(c,(.14,.26,.025),'frame',np.stack([A(1,0,0),t,n],1),.008); p=A(.30,.30,1.02); k.rod(c+A(.07,0,0),c+A(.18,0,0),.02,'frame'); k.rod(c+A(.18,0,0),p,.024,'frame'); k.rod(p-A(.1,0,0),p+A(.03,0,0),.045,'frame')
# ---- leg curls and extensions
E('seated-leg-extension',(60,10),REC(76,h=.55,th=(.05,1,.02),sh_=(0,-.18,-1),toe=(.05,1,0),flat=0),dict(hand=(.25,.02,.60),palm=(0,.2,-1),grip=(0,1,0),fingers=(-1,0,0),elbow=(.5,-1,0)),dict(sh_=(0,1,.05),toe=(.05,.1,1)),INC(76,h=.55,legs=False),SEAT((.36,.44,.07),.08),BASE(-.55,.5),STACK(-.55,h=1.4),ROLL('an',(.085,-.05),piv=(.26,.45,.55)),ROD((.26,.45,.55),(.18,.10,.48),.022))
E('seated-hamstring-curl',(60,10),REC(76,h=.55,th=(.05,1,.02),sh_=(0,1,-.05),toe=(.05,.1,1),flat=0),dict(hand=(.25,.16,.80),palm=(0,.3,-1),grip=(1,0,0),fingers=(0,1,0),elbow=(.7,-1,0)),dict(sh_=(0,-.45,-1),toe=(.05,1,-.3)),INC(76,h=.55,legs=False),SEAT((.36,.40,.07),.06),BASE(-.55,.5),STACK(-.55,h=1.4),ROLL('an',(-.085,-.03),piv=(.26,.45,.55)),ROLL('kn',(.10,-.10),now=False),ROD((.26,.45,.55),(.18,.10,.48),.022),ROD((.26,.35,.74),(.26,.45,.55),.02))
LC=dict(pelvis=(0,.05,.68),tilt=88,bend=0,head=-14,th=(.04,-1,-.04),sh_=(0,-1,-.02),toe=(0,-.35,-1),flat=0)
E('lying-leg-curl',(68,14),LC,dict(ua=(.30,.45,-.75),fa=(-.25,.55,-.55),grip=(1,0,0),fingers=(0,1,0)),dict(sh_=(0,-.05,1),toe=(0,-1,.1)),lambda k,J,J0:prone(k,J0),ROLL('an',(-.085,-.05),piv=(.26,-.38,.62)),STACK(1.0,h=1.2))
def prone(k,J0): k.box((0,.27,.535),(.36,.72,.07),'pad',bev=.03); k.box((0,-.20,.54),(.36,.32,.07),'pad',bev=.03); [k.rod((0,y,.03),(0,y,.50),.03,'frame') for y in(-.2,.45)]; k.rod((0,-.45,.03),(0,1.0,.03),.03,'frame'); [k.rod((-.27,y,.025),(.27,y,.025),.027,'frame') for y in(-.45,)]; k.rod((.26,-.38,.62),(.18,-.2,.52),.022,'frame'); g=mid(J0); k.rod(g-A(.22,0,0),g+A(.22,0,0),.015,'plate'); k.rod(g,(0,.45,.40),.02,'frame')
def nord(z): 
    def f(k,J,J0): k.box((0,-.10,z-.035),(.40,.62,.07),'pad',bev=.03); a=(J0['anR']+J0['anL'])/2; k.rod(a+A(-.22,-.01,.085),a+A(.22,-.01,.085),.045,'pad',.02); [k.rod((s*.22,a[1]-.01,a[2]+.085),(s*.22,a[1]-.01,.03),.022,'frame') for s in(1,-1)]; k.rod((0,-.42,.03),(0,.25,.03),.03,'frame'); [k.rod((-.25,y,.025),(.25,y,.025),.027,'frame') for y in(-.42,.25)]; [k.rod((0,y,.03),(0,y,z-.07),.03,'frame') for y in(-.30,.12)]
    return f
E('nordic-hamstring-curl',(75,8),dict(pelvis=(0,.03,.855),tilt=2,bend=0,head=-2,foot=(.10,-.42,.44),knee=(0,1,-.5),toe=(0,-1,-.2),flat=0),CROSS,dict(pelvis=(0,.38,.685),tilt=66,head=-10),nord(.375))
E('glute-ham-raise',(75,8),dict(pelvis=(0,.42,1.015),tilt=88,bend=0,head=-8,foot=(.10,-.42,1.0),knee=(0,.2,-1),toe=(0,-.15,-1),flat=0),CROSS,dict(pelvis=(0,.10,1.40),tilt=12,bend=0,head=-2),lambda k,J,J0:ghd(k,J0))
def ghd(k,J0): c=A(0,.12,.86); k.rod(c-A(.2,0,0),c+A(.2,0,0),.14,'pad',.04); a=(J0['anR']+J0['anL'])/2; k.box(a+A(0,-.11,-.03),(.42,.03,.34),'frame',bev=.01); [k.rod(a+A(-.2,.06,o),a+A(.2,.06,o),.042,'pad',.02) for o in(.09,-.09)]; k.rod((0,.12,.74),(0,.12,.03),.034,'frame'); k.rod((0,a[1]-.12,1.0),(0,a[1]-.12,.03),.034,'frame'); k.rod((0,a[1]-.12,.60),(0,.12,.60),.026,'frame'); k.rod((0,a[1]-.25,.03),(0,.35,.03),.03,'frame'); [k.rod((-.3,y,.025),(.3,y,.025),.028,'frame') for y in(a[1]-.25,.35)]
# ---- inner and outer thigh
AD=REC(78,h=.48,sh_=(0,.12,-1),toe=(.2,1,0),flat=0); HN=dict(hand=(.25,.02,.56),palm=(0,.2,-1),grip=(0,1,0),fingers=(-1,0,0),elbow=(.5,-1,0))
def latpads(k,J,hands):
    for s in 'RL':
        m=1 if s=='R' else -1; sh=J['sh'+s]; e=J['el'+s]; u=U(e-sh); o=U(np.cross(u,A(0,1,0)))*1; o=o if (o@A(m,0,1))>0 else -o; c=sh+u*.24+o*.085; k.box(c,(.20,.13,.07),'pad',np.stack([u,A(0,1,0),np.cross(u,A(0,1,0))],1),.02); q=sh+A(m*.04,-.20,.0); b=c+A(0,-.09,0)+o*.03; k.rod(c+o*.03,b,.02,'frame'); k.rod(b,q+o*.115,.022,'frame'); k.rod(q+o*.115,q,.022,'frame'); k.rod(q+A(0,.05,0),q-A(0,.05,0),.04,'frame'); k.rod(q,A(m*.16,-.5,q[2]),.024,'frame'); g=G(J,s); ax=hand(J,s)[0]; k.rod(g-ax*.06,g+ax*.06,.015,'plate')
def knees(side):
    def f(k,J,J0):
        for s,m in(('R',1),('L',-1)): c=J['kn'+s]*1; h=J['hp'+s]; d_=U((c-h)*A(1,1,0)); n=A(d_[1],-d_[0],0)*m; n=n*side; p=c-d_*.07+n*.085; k.box(p,(.05,.22,.16),'pad',np.stack([A(d_[1],-d_[0],0),d_,A(0,0,1)],1),.02); q=A(m*.12,.0,.30); k.rod(p+n*.03,A(p[0]+n[0]*.03,p[1],.30),.02,'frame'); k.rod(A(p[0]+n[0]*.03,p[1],.30),q,.024,'frame')
    return f
E('seated-machine-hip-adduction',(18,14),AD,d(HN,th=(.72,.75,.02)),dict(th=(.14,1,.02)),INC(78,h=.48,legs=False),SEAT(),BASE(-.55,.35),STACK(-.55,h=1.4),knees(-1))
E('seated-machine-hip-abduction',(42,16),AD,d(HN,th=(.12,1,.02)),dict(th=(.72,.75,.02)),INC(78,h=.48,legs=False),SEAT(),BASE(-.55,.35),STACK(-.55,h=1.4),knees(1))
CH=d(ST,footL=(-.10,0,.085),toeR=(.05,1,0),flatR=0,kneeR=(0,1,0))
E('cable-hip-abduction',(155,8),CH,dict(thR=(-.22,.14,-1),sh_R=(-.22,.05,-1),handL=(-.63,.12,1.20),gripL=(0,0,1),fingersL=(1,0,0),elbowL=(-.3,-1,-1),uaR=(.55,-.35,-1),faR=(-.75,.45,-.55)),dict(thR=(.60,.02,-1),sh_R=(.60,-.04,-1),roll=-6),TCUFF((-.56,.10),.16,(-1,0)))
E('cable-hip-adduction',(10,8),d(CH,pelvis=(0,0,.972)),dict(thR=(.55,.05,-1),sh_R=(.55,.0,-1),uaR=(.70,.25,-.75),faR=(.95,.25,.10),gripR=(0,0,1),fingersR=(0,1,0),uaL=(-.55,-.35,-1),faL=(.75,.45,-.55)),dict(thR=(-.28,.22,-1),sh_R=(-.28,.10,-1)),TCUFF((.95,.10),.16,(1,0)),ROD((.62,.16,.03),(.62,.16,1.6),.02))
E('copenhagen-hip-adduction',(8,12),dict(roll=-84,pelvis=(.10,0,.36),tilt=0,bend=0,head=0,footR=(.98,.0,.56),kneeR=(0,1,.1),toeR=(.1,1,0),footL=(.94,.05,.12),kneeL=(0,1,0),toeL=(.1,1,0),flat=0),dict(uaL=(-.05,.02,-1),faL=(.12,1,-.02),gripL=(1,0,0),fingersL=(0,0,-1),uaR=(1,.25,.25),faR=(.55,.25,-.75),gripR=(0,1,0),fingersR=(0,0,-1)),dict(pelvis=(.10,0,.47),footL=(.95,.05,.42),roll=-92),BENCH((1.02,.0),.42,.45,.30,1))
# ---- calves
E('calf-press-leg-press',(72,10),dict(pelvis=(0,-.18,.50),tilt=-30,bend=0,head=8,foot=(.12,.635,.70),knee=(.05,.2,1),toe=(.05,-.12,1),flat=0),dict(hand=(.26,-.02,.52),palm=(0,.3,-1),grip=(0,1,0),fingers=(-1,0,0),elbow=(.5,-1,0)),dict(toe=(.05,.55,.9)),PAD((.34,.07,.72),(0,-.165,-.05)),SEAT((.36,.40,.07),.02),lambda k,J,J0:cplate(k,J),BASE(-.55,1.05),STACK(1.05,h=1.3),ROD((0,-.45,.75),(0,-.5,.03)))
def cplate(k,J): b=(J['anR']+J['anL'])/2+U((J['tdR']+J['tdL'])*A(0,1,1))*.13; t=U((J['tdR']+J['tdL'])*A(0,1,1)); n=A(0,1,0); c=b+n*.105+A(0,0,.02); k.box(c,(.46,.03,.40),'frame',bev=.01); k.rod(c-A(0,0,.15),(0,1.0,c[2]-.15),.03,'frame')
E('seated-plate-loaded-machine-calf-raise',(58,10),SIT(.46,foot=(.13,.36,.125),toe=(.08,1,.22),flat=0),dict(hand=(.13,.30,.72),palm=(0,.6,-.6),grip=(1,0,0),fingers=(0,1,-.4),elbow=(1,-.6,-.2)),dict(foot=(.13,.38,.215),toe=(.08,1,-.55),hand=(.13,.32,.81)),SEAT(),BOX((0,.50,.045),(.46,.13,.09)),lambda k,J,J0:calfpad(k,J),BASE(-.15,.95))
def calfpad(k,J): c=(J['knR']+J['knL'])/2+A(0,-.05,.105); k.rod(c-A(.24,0,0),c+A(.24,0,0),.05,'pad',.02); e=A(0,.90,c[2]*1.0+.02); k.rod(c+A(0,.03,.04),e,.024,'frame'); p=A(0,.60,.40); k.rod(p,(0,.60,.03),.03,'frame'); k.rod(p,A(0,.60,c[2]+.03),.024,'frame'); k.plate(e+A(.09,0,0),(1,0,0),.18,.05); k.plate(e-A(.09,0,0),(1,0,0),.18,.05); k.rod(e-A(.16,0,0),e+A(.16,0,0),.022); g=mid(J); k.rod(g-A(.18,0,0),g+A(.18,0,0),.015,'plate'); k.rod(g,A(0,.42,c[2]+.03),.016,'frame')
CA,CB=dict(foot=(.11,-.04,.165),toe=(.08,1,.28),flat=0),dict(foot=(.11,-.02,.265),toe=(.08,1,-.60),flat=0)
E('standing-calf-raise',(50,8),d(ST,CA,pelvis=(0,-.02,1.045),knee=(0,1,0)),dict(ua=(.55,.40,-.45),fa=(-.30,.60,1),grip=(0,1,0),fingers=(-1,0,0)),d(CB,pelvis=(0,-.02,1.145)),BOX((0,.10,.055),(.50,.15,.11)),lambda k,J,J0:shpads(k,J),STACK(.75,h=1.95),BASE(-.25,.75))
def shpads(k,J):
    for s in(1,-1): c=J['sh'+('R' if s>0 else 'L')]+A(-s*.045,.02,.105); k.box(c,(.12,.26,.07),'pad',bev=.03); k.rod(c+A(0,.10,.02),(s*.16,.70,c[2]+.02),.024,'frame'); k.rod(c+A(0,.12,0),c+A(0,.24,-.06),.015,'plate')
    k.rod((-.16,.70,c[2]+.02),(.16,.70,c[2]+.02),.026,'frame')
E('donkey-calf-raise',(72,8),dict(pelvis=(0,-.16,1.02),tilt=82,bend=4,head=-18,foot=(.11,-.08,.165),toe=(.08,1,.28),flat=0,knee=(0,1,0)),dict(uaR=(.05,.55,-1),faR=(-.05,1,.02),uaL=(-.05,.55,-1),faL=(.05,1,.02),grip=(1,0,0),fingers=(0,0,-1)),dict(d(CB,foot=(.11,-.06,.265)),pelvis=(0,-.16,1.12),tilt=95),BOX((0,.06,.055),(.50,.15,.11)),lambda k,J,J0:donkey(k,J,J0),BASE(-.75,.95))
def donkey(k,J,J0):
    e=(J0['elR']+J0['elL'])/2; k.box(e+A(0,.12,-.075),(.46,.34,.06),'pad',bev=.025); k.rod((0,e[1]+.15,e[2]-.1),(0,.95,.03),.03,'frame'); c=J['P']+J['Rp']@A(0,-.18,.02); k.box(c,(.32,.09,.20),'pad',J['Rp'],.03); p=A(0,-.75,1.30)
    for s in(1,-1): q=A(s*.30,p[1],p[2]); k.rod(c+A(s*.14,0,.02),q,.024,'frame'); k.rod(q,(s*.30,-.75,.03),.028,'frame')
    k.rod((-.30,-.75,1.30),(.30,-.75,1.30),.026,'frame'); k.rod((-.30,-.75,.03),(.30,-.75,.03),.026,'frame'); m=(c+p)/2; [ (k.plate(m+A(s*.32,0,0),(1,0,0),.18,.05)) for s in(1,-1)]; k.rod(m-A(.38,0,0),m+A(.38,0,0),.02)
# ---- abs
E('hanging-leg-raise',(62,4),d(PU(.27),th=(.02,.10,-1),sh_=(0,-.05,-1),toe=(.05,.35,-1),pelvis=(0,-.01,1.135)),{},dict(pelvis=(0,.12,1.18),tilt=-28,bend=22,th=(.02,1,.10),sh_=(0,1,.12),toe=(.05,.8,.5)),PUB(2.2))
CPT=dict(pelvis=(0,.0,1.06),tilt=0,bend=0,head=-4,ua=(.12,.04,-1),fa=(.02,1,.05),grip=(0,0,1),fingers=(-1,0,0)); 
def capt(k,J,J0):
    k.box((0,-.165,J0['C'][2]-.05),(.30,.07,.62),'pad',bev=.03); ARMPADS()(k,J,J0)
    for s in(1,-1): e=J0['el'+('R' if s>0 else 'L')]; x=s*.36; k.rod((x,-.24,.03),(x,-.24,1.55),.032,'frame'); k.rod((x,-.24,e[2]-.12),(x,e[1]+.30,e[2]-.12),.024,'frame'); k.rod((x,-.45,.025),(x,.50,.025),.028,'frame'); k.rod((e[0],e[1]+.24,e[2]-.10),(e[0],e[1]+.24,e[2]+.10),.015,'plate'); k.rod((x,e[1]+.1,e[2]-.12),(e[0],e[1]+.1,e[2]-.10),.02,'frame')
    k.rod((-.36,-.24,1.45),(.36,-.24,1.45),.028,'frame'); k.rod((-.36,-.24,.45),(.36,-.24,.45),.028,'frame')
E('captains-chair-knee-raise',(48,8),CPT,dict(th=(.05,.08,-1),sh_=(0,-.10,-1),toe=(.05,.5,-1)),dict(th=(.05,1,.42),sh_=(0,.05,-1),toe=(.05,1,-.4),bend=14,tilt=-8,pelvis=(0,.02,1.075)),capt)
E('roman-chair-leg-raise',(48,8),CPT,dict(th=(.05,.08,-1),sh_=(0,-.02,-1),toe=(.05,.5,-1)),dict(th=(.05,1,.10),sh_=(0,1,.14),toe=(.05,.6,.8),bend=14,tilt=-8,pelvis=(0,.02,1.075)),capt)
E('kneeling-cable-crunch',(68,8),KNEEL,dict(tilt=18,bend=8,armrel=1,ua=(.18,1,.40),fa=(-.32,-.10,1),sup=0),dict(pelvis=(0,-.17,.47),tilt=40,bend=46,head=12),TROPE((0,.86),2.0,d=.20),lambda k,J,J0:k.box((0,-.20,.0),(.6,.7,.03),'pad',bev=.01))
E('machine-crunch-with-overhead-handles',(62,10),SIT(.48,tilt=-4,foot=(.15,.36,.085)),dict(armrel=1,ua=(.22,.55,1),fa=(-.15,-.45,.9),grip=(1,0,0),fingers=(0,1,0)),dict(tilt=10,bend=50,head=12),SEAT(),PAD((.28,.07,.42),(0,-.17,.02),now=True),ROLL('an',(.085,-.06),now=False),BASE(-.6,.5),STACK(-.6,h=1.7),lambda k,J,J0:crunchlev(k,J))
def crunchlev(k,J):
    p=A(0,-.26,.98)
    for s in 'RL': g=G(J,s); m=1 if s=='R' else -1; k.rod(g-A(.07,0,0),g+A(.07,0,0),.015,'plate'); q=J['C']+J['Rc']@A(m*.16,-.24,.30); k.rod(g+A(m*.07,0,0),q,.02,'frame'); k.rod(q,p+A(m*.16,0,0),.022,'frame')
    k.rod(p-A(.2,0,0),p+A(.2,0,0),.04,'frame'); k.rod(p,(0,-.55,.98),.026,'frame')
FLR=dict(pelvis=(0,0,.125),tilt=-90,bend=2,head=8,foot=(.14,.56,.085),knee=(.1,.3,1),toe=(.1,1,0))
MAT=lambda y=-.25,L=1.9:(lambda k,J,J0:k.box((0,y,.0),(.66,L,.024),'pad',bev=.008))
E('weighted-crunch',(66,12),FLR,HOLD,dict(bend=48,head=14),MAT(-.10,1.55),PLATE((0,.05,0)))
E('weighted-decline-crunch',(70,10),dict(pelvis=(0,.12,.60),tilt=-112,bend=4,head=8,foot=(.12,.62,.48),knee=(.1,.4,1),toe=(.05,.85,.3),flat=0),HOLD,dict(bend=62,tilt=-108,head=12),lambda k,J,J0:decline(k,J0),PLATE((0,.05,0)))
def decline(k,J0):
    u=J0['Rp']@A(0,0,1); n=J0['Rp']@A(0,1,0); c=J0['P']-n*.155+u*.28; k.box(c,(.30,.98,.07),'pad',np.stack([A(1,0,0),u,n],1),.03); a=(J0['anR']+J0['anL'])/2; q=a+A(0,-.02,.085); k.rod(q-A(.2,0,0),q+A(.2,0,0),.045,'pad',.02); kn=(J0['knR']+J0['knL'])/2+A(0,-.03,-.10); k.rod(kn-A(.2,0,0),kn+A(.2,0,0),.05,'pad',.02); b=c-u*.45; k.rod(b,kn,.026,'frame'); k.rod(kn,(0,kn[1]+.15,.03),.03,'frame'); k.rod((0,kn[1]+.08,.30),q,.022,'frame'); e=c+u*.42; k.rod(e,(0,e[1],.03),.028,'frame'); k.rod((0,e[1]-.05,.03),(0,kn[1]+.2,.03),.028,'frame'); [k.rod((-.25,y,.025),(.25,y,.025),.027,'frame') for y in(e[1]-.05,kn[1]+.2)]
RO=dict(foot=(.10,-.52,.075),toe=(0,-1,-.3),flat=0,knee=(0,1,-.6))
E('ab-wheel-rollout',(72,10),d(RO,pelvis=(0,-.13,.49),tilt=70,bend=20,head=-6),dict(hand=(.11,.38,.16),palm=(0,.25,-1),elbow=(.6,-.2,.5)),dict(pelvis=(0,.27,.31),tilt=84,bend=4,head=-6,hand=(.11,1.24,.16),palm=(0,.9,-.3)),WHEEL(),MAT(-.35,.7))
E('swiss-ball-rollout',(72,10),d(RO,pelvis=(0,-.06,.49),tilt=48,bend=6,head=-6),dict(ua=(-.02,.35,-1),fa=(-.10,1,.05),grip=(0,0,1),fingers=(-1,0,0)),dict(pelvis=(0,.20,.40),tilt=62,bend=2,ua=(-.02,1,-.45),fa=(-.10,1,-.15)),BALL(),MAT(-.35,.7))
E('long-lever-plank',(72,12),dict(pelvis=(0,-.05,.27),tilt=90,bend=0,head=-14,foot=(.10,-.90,.135),toe=(0,.35,-1),flat=0,knee=(0,.1,-1)),dict(ua=(.02,1,-.95),fa=(-.36,1,.03),grip=(0,0,1),fingers=(-1,0,0)),dict(pelvis=(0,-.05,.285),bend=3),MAT(0,2.2))
E('modified-candlestick',(72,12),d(LIE,pelvis=(0,.12,.53),tilt=-90,bend=2),dict(th=(.02,1,.12),sh_=(0,1,.10),toe=(0,.8,.7),ua=(.12,-.75,.62),fa=(-.10,-.60,-.95),grip=(1,0,0),fingers=(0,1,0)),dict(pelvis=(0,-.07,.90),tilt=-146,bend=0,head=50,th=(.02,.05,1),sh_=(0,.02,1),toe=(0,.25,1)),BENCH((0,-.30),.63))
ONE='standing-lateral-raise-cable lean-in-dumbbell-lateral-raise single-arm-machine-lateral-raise single-arm-reverse-pec-deck single-arm-45-degree-cable-rear-delt-fly katana-triceps-extension neutral-grip-cable-triceps-kickback dumbbell-triceps-kickback single-arm-bayesian-curl dumbbell-concentration-curl cable-concentration-curl single-arm-cable-lat-pulldown single-arm-row meadows-row pause-cable-shrug-in glute-kickback cable-hip-abduction'.split()
for i in ONE: LIFTS[i]['only']='R'
LIFTS['dumbbell-reverse-lunge']['arc']={'footL':.10}; LIFTS['dumbbell-walking-lunge']['arc']={'footR':.10}; LIFTS['dumbbell-step-up']['arc']={'footL':.20}; LIFTS['lateral-band-walk']['arc']={'footR':.05}
MISSING=[i for i in IDS if i not in LIFTS]
if __name__=='__main__':
    print(len(LIFTS),MISSING)
    for i in LIFTS:
        try:
            m=[solve(lifts.at(i,t))['miss'] for t in(0,1)]
            if max(m)>.012: print(i,np.round(m,3))
        except Exception as e: print('ERR',i,repr(e))
