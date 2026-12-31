"""Equipment, drawn around the lifter: every kit is f(k, J, J0) with J the pose now and J0 the pose at the start of the rep."""
import numpy as np
from rig import *
G=lambda J,s:hand(J,s)[2]
mid=lambda J:(G(J,'R')+G(J,'L'))/2
A=lambda *a:np.array(a,float)
def BAR(half=1.02,plates=((.225,.05),),ax=(1,0,0)): return lambda k,J,J0:k.bar(mid(J),ax,half,plates)
def EZ(half=.62,plates=((.14,.035),)):
    def f(k,J,J0): c=mid(J); k.bar(c,(1,0,0),half,plates)
    return f
def DB(hands='RL',r=.062,L=.15): return lambda k,J,J0:[k.bell(G(J,s),hand(J,s)[0],r,L) for s in hands]
def GOB(off=(0,0,-.02),ax=(0,0,1),r=.075): # one dumbbell held between both hands
    def f(k,J,J0): Rc=J['Rc']; k.bell(mid(J)+Rc@A(*off),Rc@A(*ax),r,.14)
    return f
def PLATE(off=(0,0,0),ax=(0,1,0),r=.17): return lambda k,J,J0:k.plate(mid(J)+J['Rc']@A(*off),J['Rc']@A(*ax),r,.035)
def bench(k,c,half=.60,z=.43,w=.29,axis=1): # flat bench along y (axis 1) or x (axis 0)
    c=A(*c,0); d=A(0,1,0) if axis else A(1,0,0); o=A(1,0,0) if axis else A(0,1,0); k.box(c+A(0,0,z-.035),(w,2*half,.07) if axis else (2*half,w,.07),'pad',bev=.03)
    for s in(1,-1): p=c+d*s*(half-.18); k.rod(p+A(0,0,.03),p+A(0,0,z-.07),.028,'frame'); k.rod(p-o*.24+A(0,0,.025),p+o*.24+A(0,0,.025),.025,'frame')
    k.rod(c-d*(half-.18)+A(0,0,.12),c+d*(half-.18)+A(0,0,.12),.022,'frame')
def BENCH(c=(0,-.35),half=.63,z=.43,w=.29,axis=1): return lambda k,J,J0:bench(k,c,half,z,w,axis)
def UPR(y,z,x=.52): # bar uprights
    def f(k,J,J0):
        for s in(1,-1): k.rod((s*x,y,.03),(s*x,y,z),.028,'frame'); k.rod((s*x,y-.24,.025),(s*x,y+.26,.025),.026,'frame'); k.rod((s*x,y,z-.04),(s*x,y+.07,z-.02),.014,'frame')
        k.rod((-x,y,.25),(x,y,.25),.022,'frame')
    return f
def INC(ang,h=.45,hy=-.10,L_=None,seat=True,legs=True): # adjustable bench, back pad at ang degrees
    def f(k,J,J0):
        L=L_ or (.82 if ang<74 else .60); a=ang*D; d=A(0,-np.cos(a),np.sin(a)); n=A(0,np.sin(a),np.cos(a)); H=A(0,hy,h); k.box(H+d*(L/2+.02)-n*.035,(.28,L,.07),'pad',np.stack([A(1,0,0),d,n],1),.03)
        if seat: k.box((0,hy+.19,h-.035),(.30,.34,.07),'pad',bev=.03)
        if legs:
            k.rod((0,hy+.1,.03),(0,hy+.1,h-.07),.03,'frame'); k.rod((0,hy+.36,.03),(0,hy-.75*max(np.cos(a),.35),.03),.028,'frame'); q=H+d*.5-n*.07; k.rod(q,(0,hy-.62*max(np.cos(a),.35),.04),.022,'frame')
            for y in(hy+.36,hy-.75*max(np.cos(a),.35)): k.rod((-.22,y,.025),(.22,y,.025),.025,'frame')
    return f
def tower(k,p,z,out=(0,1),h=2.12): # one cable column; p = where the cable leaves (x,y), out = which way the column stands behind it
    h=min(h,1.40) if z<.5 else h
    o=U(A(*out,0)); c=A(*p,0)+o*.09; t=np.cross(o,A(0,0,1)); k.rod(c+A(0,0,.02),c+A(0,0,h),.034,'frame'); b=c+o*.20; k.rod(b+A(0,0,.02),b+A(0,0,h),.026,'frame'); k.rod(c+A(0,0,h-.02),b+A(0,0,h-.02),.028,'frame')
    R=np.stack([t,o,A(0,0,1)],1)
    for i in range(9): k.box(c+o*.10+A(0,0,.16+i*.066),(.20,.11,.056),'plate',R,.006)
    k.rod(c-t*.26+o*.05+A(0,0,.025),c+t*.26+o*.05+A(0,0,.025),.028,'frame'); q=A(*p,z); k.rod(q+o*.09,q,.020,'frame'); k.rod(q-t*.018,q+t*.018,.045,'frame')
def wire(k,a,b): k.rod(a,b,.0085,'frame')
def TBAR(p,z,out=(0,1),w=.27,curved=False,h=2.12,tw=True): # cable to a straight bar
    def f(k,J,J0):
        if tw: tower(k,p,z,out,h)
        c=mid(J); k.rod(c-A(w,0,0),c+A(w,0,0),.014)
        if curved: [k.rod(c+A(s*w,0,0),c+A(s*(w+.18),0,-.07),.016) for s in(1,-1)]
        wire(k,c,(*p,z))
    return f
def TROPE(p,z,out=(0,1),d=.13,h=2.12): # cable to a rope: two strands with a stop at the end
    def f(k,J,J0):
        tower(k,p,z,out,h); c=mid(J); q=A(*p,z); j=c+U(q-c)*d; wire(k,j,q); k.ball(j,.017,'metal')
        for s in 'RL': g=G(J,s); e=g+U(g-j)*.055; k.rod(j,e,.011,'plate'); k.ball(e,.021,'plate')
    return f
def THAND(p,z,out=(0,1),hands='R',cross=False,h=2.12,tw=True): # single handles; p is mirrored for the left hand
    def f(k,J,J0):
        for s in hands:
            m=1 if s=='R' or len(hands)==1 else -1; q=(m*p[0],p[1]); 
            if tw: tower(k,q,z,(m*out[0],out[1]),h)
            g=G(J,('L' if s=='R' else 'R') if cross else s); ax=hand(J,('L' if s=='R' else 'R') if cross else s)[0]; k.rod(g-ax*.06,g+ax*.06,.014); wire(k,g,(*q,z))
    return f
def TCUFF(p,z,out,leg='R',h=2.12):
    def f(k,J,J0): tower(k,p,z,out,h); a=J['an'+leg]-U(J['an'+leg]-J['kn'+leg])*.05; d=U(J['an'+leg]-J['kn'+leg]); k.rod(a-d*.03,a+d*.03,.056,'plate',.01); wire(k,a,(*p,z))
    return f
def PAD(size,off,at='C',R='Rc',now=False,m='pad'): # a pad fixed to a part of the body
    def f(k,J,J0): j=J if now else J0; k.box(j[at]+j[R]@A(*off),size,m,j[R],.03)
    return f
def SEAT(size=(.36,.34,.07),dy=.03,dz=-.10,post=True):
    def f(k,J,J0):
        P=J0['P']; k.box((P[0],P[1]+dy,P[2]+dz-size[2]/2),size,'pad',bev=.03)
        if post: k.rod((P[0],P[1]+dy,.03),(P[0],P[1]+dy,P[2]+dz-size[2]),.032,'frame')
    return f
def BASE(y0,y1,x=.0,w=.30): # floor frame
    def f(k,J,J0):
        k.rod((x,y0,.03),(x,y1,.03),.03,'frame'); [k.rod((x-w,y,.025),(x+w,y,.025),.027,'frame') for y in(y0,y1)]
    return f
def STACK(y,x=0,h=1.75,w=.30): # weight stack housing
    def f(k,J,J0):
        for i in range(10): k.box((x,y,.15+i*.066),(w,.12,.056),'plate',bev=.006)
        for s in(1,-1): k.rod((x+s*(w/2+.035),y,.03),(x+s*(w/2+.035),y,h),.024,'frame')
        k.rod((x-w/2-.035,y,h),(x+w/2+.035,y,h),.024,'frame'); k.rod((x-w/2-.10,y,.025),(x+w/2+.10,y,.025),.027,'frame')
    return f
def LEVER(piv,plate=None,stub=.06,rel=True): # an arm from a fixed pivot (right side, mirrored) to each hand, with a grip; plate = share of the way out where plates sit
    def f(k,J,J0,hands='RL'):
        for s in hands:
            m=A(1 if s=='R' else -1,1,1); p=A(*piv)*m; g=G(J,s); ax=hand(J,s)[0]; ax=ax if ax@(A(1,0,0)*m)>=-.2 else -ax; e=g+ax*stub; k.rod(g-ax*.055,g+ax*stub,.015,'plate'); k.rod(e,p,.022,'frame'); k.rod(p-A(.04,0,0),p+A(.04,0,0),.04,'frame')
            if plate: q=p+(e-p)*plate; k.rod(q,q+A(.14,0,0)*m,.022); k.plate(q+A(.085,0,0)*m,(1,0,0),.19,.045)
    return f
def ROLL(part,off,w=.26,r=.05,piv=None,now=True,plate=None): # a roller pad across both legs, off = (forward of the leg, along it)
    def f(k,J,J0):
        j=J if now else J0; a=(j[part+'R']+j[part+'L'])/2; o={'an':'kn','kn':'hp','hp':'P'}[part]; b=(j[o+'R']+j[o+'L'])/2 if o!='P' else j['P']; d=U(a-b); f_=(j['kpR']+j['kpL']); f_=U(f_*A(0,1,1)); f_=U(f_-np.dot(f_,d)*d); c=a+f_*off[0]+d*off[1]; k.rod(c-A(w,0,0),c+A(w,0,0),r,'pad',.02)
        if piv:
            for s in(1,): p=A(*piv); k.rod(c+A(w,0,0),p,.022,'frame'); k.rod(p-A(.05,0,0),p+A(.05,0,0),.045,'frame')
            if plate: q=p+(c+A(w,0,0)-p)*plate; k.plate(q+A(.08,0,0),(1,0,0),.17,.045)
    return f
def BOX(c,size,m='plate',bev=.015): return lambda k,J,J0:k.box(c,size,m,bev=bev)
def ROD(a,b,r=.028,m='frame',mir=False): return lambda k,J,J0:[k.rod(A(*a)*A(s,1,1),A(*b)*A(s,1,1),r,m) for s in((1,-1) if mir else (1,))]
def PUB(z,x=.62,y=0): # pull-up bar on a stand
    def f(k,J,J0):
        g=mid(J0); k.rod((-x,g[1],g[2]),(x,g[1],g[2]),.016)
        for s in(1,-1): k.rod((s*x,g[1],.02),(s*x,g[1],g[2]+.04),.032,'frame'); k.rod((s*x,g[1]-.42,.025),(s*x,g[1]+.42,.025),.03,'frame')
    return f
def PBARS(L=.40,to=0): # two parallel bars on posts
    def f(k,J,J0):
        for s in 'RL': g=G(J0,s); m=1 if s=='R' else -1; k.rod((g[0],g[1]-L,g[2]),(g[0],g[1]+.16,g[2]),.018); x=g[0]+m*.10; k.rod((g[0],g[1]-L,g[2]),(x,g[1]-L,g[2]),.022,'frame'); k.rod((x,g[1]-L,.02),(x,g[1]-L,g[2]+.06),.032,'frame'); k.rod((x,g[1]-L-.35,.025),(x,g[1]-L+.55,.025),.028,'frame')
        k.rod((-abs(G(J0,'R')[0])-.10,G(J0,'R')[1]-L,.45),(abs(G(J0,'R')[0])+.10,G(J0,'R')[1]-L,.45),.024,'frame')
    return f
def SMITH(x=.66,h=2.1): # a bar on two rails
    def f(k,J,J0):
        c=mid(J); 
        if J.get('bar') is not None: c=J['bar']
        y=c[1]; k.rod((-.58,y,c[2]),(.58,y,c[2]),.016)
        for s in(1,-1):
            k.rod((s*x,y+.045,.03),(s*x,y+.045,h),.028,'frame'); k.rod((s*x,y-.45,.025),(s*x,y+.5,.025),.03,'frame'); k.rod((s*.58,y,c[2]),(s*(x+.16),y,c[2]),.024); k.plate((s*(x+.085),y,c[2]),(1,0,0),.20,.045)
        k.rod((-x,y+.045,h),(x,y+.045,h),.028,'frame')
    return f
def BACKBAR(smith=False,plates=((.225,.05),(.225,.05))): # a bar across the upper back
    def f(k,J,J0):
        c=J['C']+J['Rc']@A(0,-.125,.185); c[0]=0
        if smith: J['bar']=c*A(1,0,1)+A(0,(J0['C']+J0['Rc']@A(0,-.125,.185))[1],0) if False else c; SMITH()(k,J,J0)
        else: k.bar(c,half=1.02,plates=plates)
    return f
def FEET(th=.05,w=.36,d=.36,now=False,off=.03,m='plate'): # platform under planted feet
    def f(k,J,J0): j=J if now else J0; a=(j['anR']+j['anL'])/2; k.box((a[0],a[1]+off,(a[2]-.085)/2),(w,d,a[2]-.085),m,bev=.012)
    return f
def FPLATE(gap=.095,size=(.52,.03,.42),along=.05,now=True,rail=None,plates=False): # a foot plate square to the shins, moving with the feet
    def f(k,J,J0):
        j=J if now else J0; a=(j['anR']+j['anL'])/2; t=U((j['tdR']+j['tdL'])*A(0,1,1)); s_=U((a-(j['knR']+j['knL'])/2)*A(0,1,1)); n=U(s_-np.dot(s_,t)*t); c=a+t*along+n*gap; k.box(c,size,'frame',np.stack([A(1,0,0),n,np.cross(A(1,0,0),n)],1),.01)
        if rail:
            for s in(1,-1):
                p=A(s*(size[0]/2+.06),0,0)+c*A(0,1,1); k.rod(A(*rail[0])*A(s,1,1),A(*rail[1])*A(s,1,1),.024,'frame'); k.rod(c+A(s*size[0]/2,0,0),p,.02,'frame')
                if plates: k.plate(p+A(s*.10,.24,.235),(1,0,0),.19,.05); k.rod(p+A(0,.24,.235),p+A(s*.20,.24,.235),.022); k.rod(p,p+A(0,.24,.235),.03,'frame')
    return f
def LAND(piv,past=.32): # a bar pinned at one end, plates at the other
    def f(k,J,J0):
        p=A(*piv); g=mid(J); u=U(g-p); e=g+u*(past+.12); k.rod(p,e,.017); k.ball(p,.045,'frame'); k.rod(p*A(1,1,0)+A(0,0,.01),p,.03,'frame'); k.rod(g+u*(past-.16),e,.025); k.plate(g+u*past,u,.20,.045); k.rod(g-A(.09,0,0),g+A(.09,0,0),.015)
    return f
def BAND(at=.86): # a loop round both thighs
    def f(k,J,J0):
        P_=[J['hp'+s]+(J['kn'+s]-J['hp'+s])*at for s in 'RL']; f_=U((J['kpR']+J['kpL'])*A(0,1,1)); 
        for o in(.066,-.062): k.rod(P_[0]+f_*o+A(.02,0,0),P_[1]+f_*o-A(.02,0,0),.014,'plate')
        for q,s in zip(P_,(1,-1)): k.rod(q+f_*.05+A(s*.055,0,0),q-f_*.05+A(s*.055,0,0),.014,'plate')
    return f
def BALL(r=.30): return lambda k,J,J0:k.ball(((J['elR']+J['elL'])/2*A(0,1,0))+A(0,.10,r),r,'pad')
def WHEEL():
    def f(k,J,J0): c=mid(J); k.rod(c-A(.17,0,0),c+A(.17,0,0),.015); k.rod(c-A(.03,0,0),c+A(.03,0,0),.098,'plate',.012,64); k.rod(c-A(.034,0,0),c+A(.034,0,0),.04,'hub')
    return f
def ARMPADS(dz=-.075,dy=.13,L=.36,post=True): # forearm rests
    def f(k,J,J0):
        for s in 'RL': e=J0['el'+s]; c=e+A(0,dy,dz); k.box(c,(.12,L,.06),'pad',bev=.025)
    return f
