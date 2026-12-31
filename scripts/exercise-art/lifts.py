import numpy as np
V=lambda *a:np.array(a,float)
def ease(t): return t*t*(3-2*t)
def at(n,t):
    a,b=LIFTS[n]['a'],{**LIFTS[n]['a'],**LIFTS[n]['b']}; q={k:(np.array(a[k],float)*(1-t)+np.array(b[k],float)*t if not np.isscalar(a[k]) else a[k]*(1-t)+b[k]*t) for k in b if k in a}
    for k in q: # limbs given as directions turn at an even speed
        if k.rstrip('RL') in('ua','fa','th','sh_') and k in LIFTS[n]['b']:
            u,w=[np.array(x[k],float)/np.linalg.norm(x[k]) for x in(a,b)]; g=np.arccos(np.clip(u@w,-1,1))
            if g>.02: q[k]=(np.sin((1-t)*g)*u+np.sin(t*g)*w)/np.sin(g)
    for k,h in LIFTS[n].get('arc',{}).items(): q[k]=q[k]+np.array([0,0,h*4*t*(1-t)]) # a stepping foot leaves the floor on the way
    return q
def grip(J,k,d=.058): return J['wr'+k]+J['hd'+k]*d
def k_squat(k,q,J,t):
    c=J['C']+J['Rc']@V(0,-.115,.185); k.bar((0,c[1],c[2]),half=1.02,plates=((.225,.05),(.225,.05)))
def bench(k,y0,y1,z=.43,w=.29): k.box((0,(y0+y1)/2,z-.035),(w,y1-y0,.07),'pad',bev=.03); [ (k.rod((0,y,.03),(0,y,z-.07),.028,'frame'),k.rod((-.24,y,.025),(.24,y,.025),.025,'frame')) for y in(y0+.18,y1-.18)]; k.rod((0,y0+.18,.12),(0,y1-.18,.12),.022,'frame')
def k_bench(k,q,J,t):
    bench(k,-.98,.28); h=(grip(J,'R')+grip(J,'L'))/2; k.bar(h,half=1.02,plates=((.225,.05),))
    for s in(1,-1): k.rod((s*.52,-.98,.03),(s*.52,-.98,1.02),.028,'frame'); k.rod((s*.52,-1.2,.025),(s*.52,-.7,.025),.026,'frame'); k.rod((s*.52,-.97,.98),(s*.52,-.90,1.0),.014,'frame')
    k.rod((-.52,-.98,.25),(.52,-.98,.25),.022,'frame')
def k_pulldown(k,q,J,t):
    k.box((0,.0,.44),(.36,.36,.07),'pad',bev=.03); k.rod((0,0,.02),(0,0,.41),.03,'frame'); k.rod((0,-.2,.03),(0,.78,.03),.032,'frame'); k.rod((0,.72,.03),(0,.72,2.32),.036,'frame'); k.rod((0,.72,2.30),(0,.13,2.30),.034,'frame')
    for s in(1,-1): k.rod((s*.03,.355,.665),(s*.25,.355,.665),.058,'pad',.02)
    k.rod((0,.355,.665),(0,.72,.60),.022,'frame')
    for i in range(9): k.box((0,.82,.20+i*.072),(.27,.12,.062),'hub' if i>8 else 'plate',bev=.008)
    h=(grip(J,'R')+grip(J,'L'))/2+V(0,0,.0); k.rod((-.30,h[1],h[2]),(.30,h[1],h[2]),.014)
    for s in(1,-1): k.rod((s*.295,h[1],h[2]),(s*.50,h[1],h[2]-.075),.016)
    k.rod((0,h[1],h[2]),(0,.13,2.27),.005,'metal'); k.rod((-.025,.13,2.27),(.025,.13,2.27),.055,'frame')
def k_db(ax):
    def f(k,q,J,t):
        for s,n in((1,'R'),(-1,'L')): k.bell(grip(J,n),V(*ax(t))*V(s,1,1))
    return f
def k_rdl(k,q,J,t): h=(grip(J,'R')+grip(J,'L'))/2; k.bar((0,h[1],h[2]),half=1.02,plates=((.225,.05),(.225,.05)))
def k_raise(k,q,J,t):
    h=(grip(J,'R')+grip(J,'L'))/2; k.rod((-.62,h[1],h[2]),(.62,h[1],h[2]),.016)
    for s in(1,-1): k.rod((s*.62,h[1],.02),(s*.62,h[1],h[2]+.04),.032,'frame'); k.rod((s*.62,h[1]-.42,.025),(s*.62,h[1]+.42,.025),.03,'frame')
LIFTS={
 'squat':dict(name='Barbell Squat',first=('quads',),second=('glutes','adductors','hamstrings','lowerBack'),cam=(52,8),look=(0,.0,.86),span=2.2,kit=k_squat,
  a=dict(pelvis=(0,0,.985),tilt=6,bend=2,head=-6,hand=(.34,-.065,1.435),elbow=(.35,-.45,-1),palm=(-.2,-.3,.9),foot=(.19,.0,.085),knee=(.45,1,0),toe=(.42,1,-.15)),
  b=dict(pelvis=(0,-.27,.47),tilt=34,bend=2,head=-26,hand=(.34,.115,.925),elbow=(.35,-.7,-1),palm=(-.2,-.1,.9))),
 'bench':dict(name='Barbell Bench Press',first=('chest',),second=('frontDelts','triceps'),cam=(58,24),look=(0,-.36,.56),span=2.3,kit=k_bench,
  a=dict(pelvis=(0,.12,.53),tilt=-90,bend=6,head=-4,hand=(.33,-.36,1.075),elbow=(1,.45,0),palm=(0,0,1),foot=(.27,.50,.085),knee=(.35,.3,1),toe=(.25,1,-.12)),
  b=dict(hand=(.33,-.28,.70))),
 'pulldown':dict(name='Lat Pulldown',first=('lats',),second=('biceps','upperBack','rearDelts','forearms'),cam=(145,10),look=(0,.18,1.16),span=2.5,kit=k_pulldown,
  a=dict(pelvis=(0,-.02,.57),tilt=-4,bend=0,head=-8,shrug=.045,hand=(.42,.12,1.72),elbow=(1,-.2,-.3),palm=(.05,.0,1),foot=(.17,.40,.085),knee=(.1,1,.6),toe=(.2,1,-.12)),
  b=dict(shrug=-.01,tilt=-13,bend=-4,hand=(.42,.10,1.18),elbow=(.6,-.7,-.8))),
 'lateral':dict(name='Dumbbell Lateral Raise',first=('sideDelts',),second=('frontDelts','traps'),cam=(28,18),look=(0,0,.93),span=2.1,kit=k_db(lambda t:(.0,1,-.12)),
  a=dict(pelvis=(0,0,.985),tilt=4,bend=2,head=-4,hand=(.27,.06,.90),elbow=(.9,-.7,0),palm=(0,.0,-1),grip=(0,1,0),fingers=(-1,0,0),foot=(.13,.0,.085),knee=(.3,1,0),toe=(.3,1,-.15)),
  b=dict(hand=(.725,.13,1.42),elbow=(.1,-1,.25),palm=(1,.15,-.12),fingers=(0,0,-1))),
 'rdl':dict(name='Romanian Deadlift',first=('hamstrings','glutes'),second=('lowerBack','upperBack','forearms'),cam=(118,7),look=(0,.08,.82),span=2.2,kit=k_rdl,
  a=dict(pelvis=(0,0,.98),tilt=2,bend=2,head=-2,hand=(.25,.10,.84),elbow=(.6,-1,0),palm=(0,0,-1),fingers=(0,-1,0),foot=(.13,.0,.085),knee=(.15,1,0),toe=(.22,1,-.15)),
  b=dict(pelvis=(0,-.24,.88),tilt=72,bend=6,head=-22,hand=(.25,.17,.47))),
 'legraise':dict(name='Hanging Leg Raise',first=('abs',),second=('obliques','forearms'),cam=(62,4),look=(0,.12,1.36),span=2.7,kit=k_raise,
  a=dict(pelvis=(0,.0,1.22),tilt=0,bend=0,head=-2,shrug=.06,hand=(.27,-.0,2.20),elbow=(.8,.8,0),palm=(0,0,1),foot=(.07,.03,.37),knee=(.1,1,.1),toe=(.1,.6,-.8)),
  b=dict(pelvis=(0,.12,1.27),tilt=-28,bend=22,foot=(.07,.95,1.36),toe=(.05,.75,.65))),
}
