"""Compound's own lifter: a posable skeleton with a body grown around it. All shapes are written here; nothing is traced.
Figure faces +y, its right hand is +x, up is +z, metres. pose = dict (see solve)."""
import numpy as np, numba as nb
V=lambda *a:np.array(a,float)
def U(v): n=np.linalg.norm(v); return v/n if n>1e-9 else v
def rotx(a): c,s=np.cos(a),np.sin(a); return np.array([[1,0,0],[0,c,-s],[0,s,c]])
def rotz(a): c,s=np.cos(a),np.sin(a); return np.array([[c,-s,0],[s,c,0],[0,0,1]])
def roty(a): c,s=np.cos(a),np.sin(a); return np.array([[c,0,s],[0,1,0],[-s,0,c]])
D=np.pi/180
UA,FA,TH,SH=.30,.265,.43,.43
# Two figures on one skeleton, so that every pose and every machine fits both. Healthy and active, not bodybuilders (Andrew, 31 Dec 2026). Each number scales the first drawing: where the shoulders and hips
# sit (sx, hx), how far out the parts of the chest, waist and hips lie (cx, wx, px), how thick each part is, how far a limb's muscles stand off its bone (m), and how softly shapes run together (k).
MAN=dict(sx=.172,hx=.088,cx=.90,wx=.90,px=.92,chest=.88,waist=.92,hip=.88,torso=.78,seat=.86,leg=.89,calf=.86,arm=.86,delt=.75,trap=.62,m=.76,k=1.3,hand=.93,neck=.83,face=1.,foot=.96,sleeve=.76,sl=.96,hem=.87,inseam=.225,bust=0,tail=0)
WOMAN=dict(sx=.150,hx=.088,cx=.80,wx=.76,px=.91,chest=.76,waist=.78,hip=.88,torso=.66,seat=.86,leg=.84,calf=.79,arm=.71,delt=.61,trap=.50,m=.71,k=1.3,hand=.84,neck=.70,face=.94,foot=.88,sleeve=.65,sl=.80,hem=.83,inseam=.195,bust=1,tail=1)
FIG=dict(MAN)
def figure(name): FIG.clear(); FIG.update(dict(male=MAN,female=WOMAN)[name])
def ik(a,t,l1,l2,pole):
    d=t-a; L=np.linalg.norm(d); L2=min(L,(l1+l2)*.9995); u=U(d); x=(l1*l1-l2*l2+L2*L2)/(2*L2); h=np.sqrt(max(l1*l1-x*x,0))
    p=U(pole-np.dot(pole,u)*u); return a+u*x+p*h, a+u*L2, p
def solve(q):
    """pelvis (3), tilt: pelvis pitch in degrees (+ leans forward), bend: extra pitch of the chest, yaw; hands/feet: right-side targets
    (left mirrored unless given as handL...), elbow/knee: pole directions, head: extra pitch, shrug, reach (shoulder blades up / forward)."""
    g=q.get; yaw=rotz(g('yaw',0)*D); roll=roty(g('roll',0)*D)
    Rp=yaw@roll@rotx(-g('tilt',0)*D); Rw=yaw@roll@rotx(-(g('tilt',0)+g('bend',0)/2)*D); Rc=yaw@roll@roty(g('side',0)*D)@rotx(-(g('tilt',0)+g('bend',0))*D); Rh=yaw@roll@rotx(-(g('tilt',0)+g('bend',0)+g('head',0))*D)@rotz(g('look',0)*D)
    P=V(*q['pelvis']); W=P+Rw@V(0,0,.16); C=W+Rc@V(0,0,.17); N=W+Rc@V(0,-.012,.375); H=N+Rh@V(0,.028,.155)
    J=dict(P=P,W=W,C=C,N=N,H=H,Rp=Rp,Rw=Rw,Rc=Rc,Rh=Rh)
    S0=C+Rc@V(0,-.012,.142); J['S']=S0; J['miss']=0.
    for s,k in((1,'R'),(-1,'L')):
        m=V(s,1,1); side=lambda n,d=None:(V(*q[n+k]) if n+k in q else V(*q[n])*m if n in q else (None if d is None else V(*d)*m)); sc=lambda n,d:g(n+k,g(n,d))
        sh=C+Rc@(V(FIG['sx'],-.012,.142)*m+V(0,sc('reach',0),sc('shrug',0)))
        po=side('elbow',(.3,-1,-.3)); ua=side('ua'); hand=side('hand'); hs=side('hs')
        if hand is None and hs is not None: hand=S0*V(0,1,1)+V(S0[0],0,0)+hs
        if hand is not None:
            e,w,bp=ik(sh,hand,UA,FA,po); J['miss']=max(J['miss'],np.linalg.norm(w-hand))
        else:
            fa=side('fa',None); fa=ua if fa is None else fa; Q=Rc if g('armrel',0) else np.eye(3); u_=Q@U(ua); f_=Q@U(fa); e=sh+u_*UA; w=e+f_*FA; bp=e-(sh+w)/2; bp=U(bp) if np.linalg.norm(bp)>.03 else U(po-np.dot(po,u_)*u_)
        J['sh'+k],J['el'+k],J['wr'+k],J['ap'+k]=sh,e,w,bp; fd=U(w-e); hd=side('palm'); hd=U(hd) if hd is not None else fd
        if g('armrel',0) and side('palm') is not None: hd=Rc@hd
        J['hd'+k]=hd; gx=side('grip'); sup=sc('sup',None)
        if sup is None: gx=V(1,0,0) if gx is None else gx; pf=side('fingers',(0,1,0))
        else:
            fl=(sh-e)-np.dot(sh-e,fd)*fd; fl=U(fl) if np.linalg.norm(fl)>.06 else U(-bp); fl=U(fl-np.dot(fl,hd)*hd)
            med=U(np.cross(fl,hd)); med=med if med@(Rc@V(-s,0,0)+fl*0)>=0 else -med
            pf=fl*sup if abs(sup)>.5 else med
            if gx is None: gx=np.cross(pf,hd)
        J['gx'+k],J['pf'+k]=gx,pf
        hp=P+Rp@(V(FIG['hx'],0,-.03)*m); th=side('th'); foot=side('foot'); po=side('knee',(.25,1,0))
        if th is not None:
            kn=hp+U(th)*TH; an=kn+U(side('sh_'))*SH; kp=kn-(hp+an)/2; kp=U(kp) if np.linalg.norm(kp)>.03 else U(po-np.dot(po,U(th))*U(th))
        else: kn,an,kp=ik(hp,foot,TH,SH,po); J['miss']=max(J['miss'],np.linalg.norm(an-foot))
        J['hp'+k],J['kn'+k],J['an'+k],J['kp'+k]=hp,kn,an,kp
        J['td'+k]=U(side('toe',(.3,1,-.12))); fl_=sc('flat',None); J['pl'+k]=(float(an[2])<.12 and J['td'+k][2]>-.3 and J['td'+k][1]>.2) if fl_ is None else fl_>.5
        if J['pl'+k]: J['td'+k]=U(J['td'+k]*V(1,1,0))
    return J
def hand(J,k):
    hd=J['hd'+k]; ax=J['gx'+k]; ax=U(ax-np.dot(ax,hd)*hd); pn=np.cross(ax,hd); pn=pn if pn@J['pf'+k]>0 else -pn; return ax,pn,J['wr'+k]+hd*.058
# ---- the body: tapered capsules and ellipsoids, each named for the muscle it is
class Body:
    def __init__(s): s.p=[]; s.names=[]
    g=1.; k=1.
    def cap(s,a,b,r1,r2,n='',k=.02): r1*=s.g; r2*=s.g; s.p.append([0,*a,*b,r1,r2,k*s.k]+[0]*9+[0]); s.names.append(n)
    def ell(s,c,r,R,n='',k=.012): r=(r[0]*s.g,r[1]*s.g,r[2]); s.p.append([1,*c,*r,0,0,k*s.k]+list(np.asarray(R).T.ravel())+[0]); s.names.append(n)   # R columns = axes
def _box(s,c,h,r,R,n='',k=.006): s.p.append([2,*c,*h,r,0,k]+list(np.asarray(R).T.ravel())+[0]); s.names.append(n)
def _cone(s,a,b,r1,r2,n='',k=.02,op=0): s.p.append([3,*a,*b,r1,r2,k]+[0]*9+[op]); s.names.append(n)
def _cut(s,c,n): s.p.append([4,*c,*U(n),0,0,.004]+[0]*9+[2]); s.names.append('')
Body.box,Body.cone,Body.cut=_box,_cone,_cut
def frame(z,y): z=U(z); y=U(y-np.dot(y,z)*z); return np.stack([np.cross(y,z),y,z],1)
def grow(J,st='form'):
    b=Body(); FIG_=FIG.get; toy=st=='toy'; f=1.0; Rc,Rp,Rw,Rh=(J[k] for k in('Rc','Rp','Rw','Rh')); I=np.eye(3)
    L=lambda o,R,*v:o+R@V(*v)
    if toy: return grow_toy(J)
    # head: egg skull, jaw, neck
    H=J['H']; b.ell(L(H,Rh,0,-.012,.030),(.080,.098,.088),Rh,'',.03); b.ell(L(H,Rh,0,.018,-.030),(.062*FIG_('face'),.070*FIG_('face'),.062),Rh,'',.03); b.ell(L(H,Rh,0,.052,-.078),(.038*FIG_('face'),.032*FIG_('face'),.026),Rh,'',.035)
    b.ell(L(H,Rh,0,.090,-.012),(.013,.018,.026),Rh,'',.022)
    for s in(1,-1): b.ell(L(H,Rh,s*.081,-.012,-.008),(.010,.019,.030),Rh,'',.006)
    b.cap(L(J['N'],Rc,0,-.014,-.04),L(H,Rh,0,-.022,-.04),.068*FIG_('neck'),.060*FIG_('neck'),'',.025)
    # torso
    C,W,P=J['C'],J['W'],J['P']; m_=FIG_('m')
    b.ell(L(C,Rc,0,.0,.02),(.150*FIG_('chest'),.096*FIG_('chest'),.190),Rc,'core',.03); b.ell(L(W,Rw,0,.004,.0),(.115*FIG_('waist'),.078*FIG_('waist'),.13),Rw,'core',.04); b.ell(L(P,Rp,0,.0,.02),(.135*FIG_('hip'),.088,.095),Rp,'seat',.04)
    for s in(1,-1):
        b.k=FIG_('k'); S=lambda x,y,z:V(s*x,y,z); Sc,Sw,Sp=(lambda x,y,z,q=FIG_(k_):V(s*x*q,y,z) for k_ in('cx','wx','px'))
        k='R' if s>0 else 'L'; sh=J['sh'+k]; off=(sh-C)-Rc@V(s*FIG_('sx'),-.012,.142)
        b.g=FIG_('torso')
        # chest fans in from the arm
        c1=C+Rc@Sc(.072,.072,.075); arm=sh+(J['el'+k]-sh)*.22; ax=U(arm-c1); fr=frame(ax,Rc@V(0,1,0))
        b.ell(c1+ax*.018+Rc@V(0,0,0),(.066,.042,.094),fr,'chest',.010)
        b.ell(C+Rc@Sc(.07,.074,.035),(.068,.036,.055),Rc,'chest',.014)
        if FIG_('bust'): b.ell(C+Rc@Sc(.074,.078,.042),(.058,.054,.058),Rc@roty(-s*8*D),'chest',.016)
        # abs in rows, obliques
        for i,(z,o,R,w) in enumerate(((-.075,C,Rc,.030),(-.005+.0,W,Rw,.031),(-.062,W,Rw,.031),(.045,P,Rp,.030))):
            b.ell(o+R@S(.033,(.083,.074,.076,.080)[i],z),(w,.018,.030 if i<3 else .05),R,'abs',.007)
        b.ell(W+Rw@Sw(.098,.026,-.005),(.032,.055,.098),Rw@roty(s*8*D),'obliques',.014)
        # back
        lat0=C+Rc@Sc(.088,-.055,.02); d=U((W+Rw@Sw(.045,-.06,-.03))-(sh+(J['el'+k]-sh)*.12)); fr=frame(-d,Rc@V(0,-1,0)); b.ell((lat0+C+Rc@Sc(.105,-.04,.0))/2,(.055,.040,.158),fr,'lats',.013)
        b.ell(C+Rc@Sc(.066,-.078,.09)+off*.5,(.056,.030,.066),Rc@roty(-s*20*D),'upperBack',.012)
        b.ell(C+Rc@Sc(.036,-.080,.135)+off*.4,(.036,.026,.115),Rc@roty(-s*6*D),'traps',.012)
        b.cap(C+Rc@Sc(.03,-.045,.245)+off*.2,sh+Rc@Sc(-.045,-.018,.045-.05*(1-FIG_('trap'))),.036*FIG_('trap'),.026*FIG_('trap'),'traps',.016)
        b.cap(W+Rw@Sw(.033,-.062,-.12),C+Rc@Sc(.036,-.07,-.06),.030,.028,'lowerBack',.012)
        # hips
        hp,kn,an=J['hp'+k],J['kn'+k],J['an'+k]; td=U(kn-hp); sd=U(an-kn); kp=J['kp'+k]; tf=frame(-td,kp); sf=frame(-sd,kp-np.dot(kp,sd)*sd if np.linalg.norm(np.cross(kp,sd))>.2 else Rp@V(0,1,0))
        b.g=FIG_('seat')
        gl=P+Rp@Sp(.074,-.062,-.028); b.ell(gl+td*.014,(.080,.072,.094),frame(-U(td*.5+Rp@V(0,0,-1)),Rp@V(0,-1,0)),'glutes',.014)
        b.ell(P+Rp@Sp(.118,-.012,.028),(.040,.052,.060),Rp@roty(-s*12*D),'abductors',.016)
        b.g=FIG_('leg')
        # thigh: x across, y front (kneecap), z up the leg
        T=lambda x,y,z:hp+tf@V(m_*x*(1 if (tf@V(1,0,0))@(Rp@V(s,0,0))>0 else -1),y*m_,-z)
        b.cap(hp,kn,.066,.044,'',.02)
        b.ell(T(.0,.036,.20),(.042,.036,.185),tf,'quads',.009); b.ell(T(.040,.018,.215),(.037,.046,.175),tf,'quads',.009); b.ell(T(-.034,.026,.315),(.032,.036,.088),tf,'quads',.009)
        b.ell(T(-.036,-.010,.14),(.040,.048,.15),tf,'adductors',.012)
        b.ell(T(.026,-.038,.235),(.034,.037,.165),tf,'hamstrings',.009); b.ell(T(-.022,-.038,.235),(.034,.037,.165),tf,'hamstrings',.009)
        b.ell(kn+kp*.024,(.032,.026,.038),tf,'',.014)
        # calf
        b.g=FIG_('calf')
        Q=lambda x,y,z:kn+sf@V(m_*x*(1 if (sf@V(1,0,0))@(Rp@V(s,0,0))>0 else -1),y*m_,-z)
        b.cap(kn,an,.044,.031,'',.02); b.ell(Q(-.022,-.030,.125),(.032,.035,.108),sf,'calves',.009); b.ell(Q(.022,-.028,.115),(.031,.034,.098),sf,'calves',.009); b.ell(Q(.012,.018,.16),(.027,.026,.135),sf,'',.012)
        # foot
        # arm
        b.g=FIG_('arm')
        el,wr=J['el'+k],J['wr'+k]; ud=U(el-sh); fd=U(wr-el); flex=fd-np.dot(fd,ud)*ud; ap=J['ap'+k]
        bf=U(flex) if np.linalg.norm(flex)>.12 else U(-ap); uf=frame(-ud,bf); A=lambda x,y,z:sh+uf@V(x*m_,y*m_,-z)
        b.cap(sh,el,.044,.034,'',.02)
        b.ell(A(0,.024,.175),(.034,.033+.006*np.linalg.norm(flex),.088),uf,'biceps',.009)
        b.ell(A(.018,-.022,.16),(.030,.034,.112),uf,'triceps',.009); b.ell(A(-.018,-.022,.15),(.030,.034,.115),uf,'triceps',.009)
        # shoulder cap: three heads set by the chest, falling along the arm
        out=Rc@V(s,0,0); fw=Rc@V(0,1,0); o2=U(out-np.dot(out,ud)*ud*.98+Rc@V(0,0,.25)) ; f2=U(fw-np.dot(fw,ud)*ud); 
        if np.linalg.norm(fw-np.dot(fw,ud)*ud)<.35: f2=U(-(Rc@V(0,0,-1)-np.dot(Rc@V(0,0,-1),ud)*ud))
        o2=U(o2-np.dot(o2,f2)*f2-np.dot(o2,ud)*ud)
        gd=b.g; b.g=FIG_('delt')*1.2
        for n,v,r in(('sideDelts',o2,.034),('frontDelts',U(f2+o2*.35),.029),('rearDelts',U(-f2+o2*.35),.029)): b.ell(sh+ud*.050+v*r*FIG_('delt'),(.034 if n!='sideDelts' else .044,.036,.078),frame(-U(ud*1.0+v*-.22),v),n,.008)
        b.g=gd; b.cap(el,wr,.036,.024,'',.02); ff_=frame(-fd,bf-np.dot(bf,fd)*fd if np.linalg.norm(np.cross(bf,fd))>.1 else Rc@V(0,1,.1)); F=lambda x,y,z:el+ff_@V(x*m_,y*m_,-z)
        b.ell(F(.016,.010,.075),(.028,.030,.092),ff_,'forearms',.010); b.ell(F(-.016,-.004,.085),(.026,.030,.092),ff_,'forearms',.010)
        # fist
        b.k=1.
        b.g=1.05
        hd=J['hd'+k]; ax,pn,G=hand(J,k); hf=np.stack([ax,pn,hd],1)
        b.g=FIG_('hand'); b.ell(wr+hd*.030-pn*.016,(.040,.019,.046),hf,'',.012); b.ell(G-pn*.020,(.042,.015,.030),hf,'',.010)
        for i,x in enumerate((-.031,-.0105,.0105,.031)): b.ell(G+ax*x+hd*(.026-.003*(i in(0,3)))-pn*.002,(.0112,.026,.0150),hf,'',.003); b.ell(G+ax*x+pn*.022+hd*.004,(.0110,.0125,.026),hf,'',.003)
        tx=s*np.cross(hd,pn); b.cap(wr+hd*.025+tx*.030+pn*.004,G+tx*.018+pn*.034-hd*.006,.0125,.0110,'',.006)
    return b
def dress(J):
    """The kit: T-shirt, shorts, socks, shoes, hair. Each is its own surface, hung a little off the body, open at neck, sleeves and hems."""
    O={}; FIG_=FIG.get; Rc,Rp,Rw,Rh=(J[k] for k in('Rc','Rp','Rw','Rh')); C,W,P,H,N=(J[k] for k in 'CWPHN'); nude=grow(J); k3=.03
    t=Body(); 
    def over(to,names,gap,k): # cloth hangs off the body itself, so that skin never comes through it
        for p,n in zip(nude.p,nude.names):
            if n in names:
                p=list(p); p[9]=p[9]*k
                for a in((7,8) if p[0]==0 else (4,5,6)): p[a]+=gap
                to.p.append(p); to.names.append('')
    over(t,('core','seat','chest','lats','upperBack','abs','obliques','lowerBack','abductors'),.010,1.35)
    for s in(1,-1):
        S=lambda x,y,z:V(s*x,y,z); Sc,Sw,Sp=(lambda x,y,z,q=FIG_(k_):V(s*x*q,y,z) for k_ in('cx','wx','px')); k='R' if s>0 else 'L'; sh,el=J['sh'+k],J['el'+k]; ud=U(el-sh)
        t.cap(C+Rc@Sc(.055,-.022,.222),sh+Rc@Sc(-.02,-.006,.028),.040*FIG_('sleeve'),.050*FIG_('sleeve'),'',k3); t.ell(sh+ud*.02,(.070*FIG_('sleeve'),.070*FIG_('sleeve'),.070*FIG_('sleeve')),np.eye(3),'',k3)
        t.cone(sh-ud*.01,sh+ud*.185*FIG_('sl'),.070*FIG_('sleeve'),.081*FIG_('sleeve'),'',.03)
        O.setdefault('_s',[]).append((sh,ud))
    for sh,ud in O.pop('_s'): t.cone(sh+ud*(.185*FIG_('sl')-.03),sh+ud*.25,.066*FIG_('sleeve'),.071*FIG_('sleeve'),'',.006,1)
    up=Rp@V(0,0,1); t.cut(P+up*.012,-up); t.cone(N+Rc@V(0,.004,-.045),H+Rh@V(0,-.02,-.02),.074*FIG_('neck'),.080*FIG_('neck'),'',.004,1)
    O['tee']=t
    b=Body(); over(b,('seat','glutes','abductors'),.017,1.3); hem=[]
    for s in(1,-1):
        k='R' if s>0 else 'L'; hp,kn=J['hp'+k],J['kn'+k]; td=U(kn-hp); kp=J['kp'+k]; S=lambda x,y,z:V(s*x,y,z); Sc,Sw,Sp=(lambda x,y,z,q=FIG_(k_):V(s*x*q,y,z) for k_ in('cx','wx','px'))
        q=hp+td*.02+kp*.002
        b.cone(q,q+td*.265,.091*FIG_('hem'),.100*FIG_('hem'),'',.028); hem.append((q,td))
    for q,td in hem: b.cone(q+td*FIG_('inseam'),q+td*.33,.084*FIG_('hem'),.088*FIG_('hem'),'',.006,1)
    b.cut(P+up*.085,up); O['shorts']=b
    h=Body(); h.ell(H+Rh@V(0,-.020,.038),(.087,.103,.092),Rh,'',.02); h.ell(H+Rh@V(0,-.058,-.010),(.072,.058,.066),Rh,'',.02); h.ell(H+Rh@V(0,.040,.098),(.058,.052,.030),Rh@rotx(-14*D),'',.02)
    f=Rh@U(V(0,.80,-.60)); h.cut(H+Rh@V(0,.066,.050),f); 
    if FIG_('tail'): # a high ponytail: it hangs, runs down the neck when the head looks at the floor, and lies out past the crown on a flat bench
        bk,up_,dn=Rh@V(0,-1,0),Rh@V(0,0,1),V(0,0,-1); w=max(bk[2],0.); lie=np.clip((-bk[2]-.86)/.10,0,1); root=H+Rh@V(0,-.108,.070)
        hang=dn+bk*(.50-.38*np.clip(w*2,0,1))-(dn@bk)*bk*np.clip(w*2,0,1)-up_*w*1.1; go=U(U(hang)*(1-lie)+U(up_+V(0,0,-.12))*lie)
        p1=root+U(bk*.8+up_*.5)*.026; p2=p1+U(go+bk*.30*(1-lie)*(1-w))*.095; p3=p2+go*.120; h.cap(root,p1,.027,.028,'',.012); h.cap(p1,p2,.032,.037,'',.016); h.cap(p2,p3,.036,.013,'',.016)
    O['hair']=h
    shoe=Body(); sole=Body(); sock=Body()
    for s in(1,-1):
        k='R' if s>0 else 'L'; an,kn=J['an'+k],J['kn'+k]; sd=U(an-kn); t_=J['td'+k]; u=V(0,0,1) if J['pl'+k] else U(-sd-np.dot(-sd,t_)*t_); ff=np.stack([np.cross(t_,u),t_,u],1); w_=FIG_('foot'); L=lambda x,y,z:an+ff@V(s*x*(1 if ff[:,0]@(Rp@V(1,0,0))>0 else -1),y*w_,z)
        shoe.cap(L(0,-.022,.012),L(0,-.018,-.034),.045*w_,.043*w_,'',.02); shoe.ell(L(0,-.034,-.044),(.041*w_,.044*w_,.040),ff,'',.02); shoe.cap(L(0,.0,-.012),L(.0,.10,-.046),.043*w_,.036*w_,'',.025); shoe.ell(L(.002,.122,-.050),(.047*w_,.066*w_,.034),ff,'',.02)
        for w in(.035,.058,.081): sole.box(L(.0,w,.012-.36*w+.012),(.022,.0055,.004),.003,ff@rotx(-20*D),'',.001)
        O.setdefault('so',[]).append((s,L(0,-.024,-.06),L(.002,.052,-.06),L(.002,.098,-.06),ff,L(0,0,-.085),L(0,0,-.057),u))
        sock.cone(an-sd*.105,an+sd*.0,.0445*w_,.042*w_,'',.01)
    O['shoe'],O['sock']=shoe,sock
    for s_,h1,h2,h3,ff,lo,hi,u in O.pop('so'):
        b=Body(); b.ell(h1,(.044*w_,.066*w_,.10),ff,'',.01); b.ell(h2,(.040*w_,.080*w_,.10),ff,'',.02); b.ell(h3,(.051*w_,.092*w_,.10),ff,'',.01); b.cut(lo,-u); b.cut(hi,u); O[f'sole{s_}']=b
    return O
NHEAD=0
def grow_toy(J):
    """The jointed figure: separate rounded pieces with a gap at every joint, one piece per muscle that a lift can name."""
    b=Body(); Rc,Rp,Rw,Rh=(J[k] for k in('Rc','Rp','Rw','Rh')); C,W,P,H=J['C'],J['W'],J['P'],J['H']; K=.0015
    E=lambda c,r,R,n='':b.ell(c,[x*1.06 for x in r],R,n,K); CP=lambda a_,b_,r1,r2,n='':b.cap(a_,b_,r1*1.12,r2*1.12,n,K)
    E(H+Rh@V(0,0,.022),(.098,.104,.118),Rh); CP(J['N']+Rc@V(0,-.01,.0),J['N']+Rc@V(0,-.008,.012),.050,.050)
    E(C+Rc@V(0,-.004,.05),(.135,.066,.135),Rc); E(W+Rw@V(0,-.004,-.015),(.098,.058,.098),Rw); E(P+Rp@V(0,.004,-.005),(.120,.082,.080),Rp)
    for s in(1,-1):
        S=lambda x,y,z:V(s*x,y,z); k='R' if s>0 else 'L'; sh,el,wr,hp,kn,an=(J[a+k] for a in('sh','el','wr','hp','kn','an'))
        E(C+Rc@S(.076,.058,.070),(.072,.044,.070),Rc@roty(-s*10*D),'chest')
        E(C+Rc@S(.082,-.052,.015),(.066,.040,.100),Rc@roty(s*18*D),'lats'); E(C+Rc@S(.062,-.052,.135),(.060,.036,.048),Rc@roty(-s*12*D),'upperBack')
        CP(C+Rc@S(.045,-.018,.232),C+Rc@S(.115,-.018,.202)+(sh-C-Rc@S(.19,-.012,.142))*.7,.034,.028,'traps')
        for i,z in enumerate((.052,-.012,-.076)): E(W+Rw@S(.036,.056,z),(.034,.028,.030),Rw,'abs')
        E(W+Rw@S(.096,.004,-.015),(.028,.052,.082),Rw,'obliques'); E(W+Rw@S(.036,-.050,-.03),(.033,.028,.092),Rw,'lowerBack')
        E(P+Rp@S(.072,-.064,-.026),(.070,.060,.076),Rp,'glutes'); E(P+Rp@S(.128,-.002,.010),(.026,.046,.050),Rp,'abductors')
        ud=U(el-sh); fd=U(wr-el); td=U(kn-hp); sd=U(an-kn); kp=J['kp'+k]; fl=fd-np.dot(fd,ud)*ud; bf=U(fl) if np.linalg.norm(fl)>.12 else U(-J['ap'+k])
        fw=U(Rc@V(0,1,0)-np.dot(Rc@V(0,1,0),ud)*ud*.9); o=U(np.cross(fw,ud)); o=o if o@(Rc@V(s,0,.3))>0 else -o
        sc=sh+ud*.012; E(sc+o*.012,(.036,.064,.066),np.stack([o,np.cross(-ud,o),-ud],1),'sideDelts'); E(sc+fw*.030,(.046,.036,.056),np.stack([np.cross(fw,-ud),fw,-ud],1),'frontDelts'); E(sc-fw*.030,(.046,.036,.056),np.stack([np.cross(fw,-ud),fw,-ud],1),'rearDelts')
        CP(sh+ud*.105+bf*.021,el-ud*.045+bf*.017,.036,.030,'biceps'); CP(sh+ud*.100-bf*.023,el-ud*.040-bf*.019,.036,.030,'triceps')
        E(el,(.036,)*3,np.eye(3)); CP(el+fd*.062,wr-fd*.030,.044,.034,'forearms'); E(wr+J['hd'+k]*.052,(.052,.052,.054),np.eye(3))
        CP(hp+td*.085+kp*.031,kn-td*.075+kp*.024,.056,.042,'quads'); CP(hp+td*.095-kp*.034,kn-td*.070-kp*.022,.047,.036,'hamstrings'); E(hp+td*.13+Rp@S(-.050,0,0),(.026,.040,.090),frame(-td,kp),'adductors')
        E(kn+kp*.004,(.046,)*3,np.eye(3)); fc=U(kp-np.dot(kp,sd)*sd); CP(kn+sd*.080+fc*.020,an-sd*.055+fc*.004,.032,.028); CP(kn+sd*.095-fc*.027,kn+sd*.21-fc*.022,.044,.034,'calves')
        t=J['td'+k]; up=U(-sd-np.dot(-sd,t)*t); ff=np.stack([np.cross(t,up),t,up],1); E(an+t*.048-up*.040,(.046,.112,.038),ff)
    return b
@nb.njit(fastmath=True,cache=True)
def sd(P,act,x,y,z):
    d=1e3; da=1e3; dn=1e3
    for q in range(P.shape[0]):
        p=P[q]
        if p[0]==0:
            bx,by,bz=p[4]-p[1],p[5]-p[2],p[6]-p[3]; ax,ay,az=x-p[1],y-p[2],z-p[3]; t=(ax*bx+ay*by+az*bz)/(bx*bx+by*by+bz*bz+1e-9); t=min(1.,max(0.,t))
            e=np.sqrt((ax-t*bx)**2+(ay-t*by)**2+(az-t*bz)**2)-(p[7]+(p[8]-p[7])*t)
        elif p[0]==3:
            bx,by,bz=p[4]-p[1],p[5]-p[2],p[6]-p[3]; ax,ay,az=x-p[1],y-p[2],z-p[3]; LL=np.sqrt(bx*bx+by*by+bz*bz); s_=(ax*bx+ay*by+az*bz)/LL; pr=np.sqrt(max(ax*ax+ay*ay+az*az-s_*s_,0.)); t=min(1.,max(0.,s_/LL)); e1=pr-(p[7]+(p[8]-p[7])*t); e2=abs(s_-LL/2)-LL/2
            e=min(max(e1,e2),0.)+np.sqrt(max(e1,0.)**2+max(e2,0.)**2)
        elif p[0]==4: e=(x-p[1])*p[4]+(y-p[2])*p[5]+(z-p[3])*p[6]
        elif p[0]==2:
            ax,ay,az=x-p[1],y-p[2],z-p[3]; u=abs(p[10]*ax+p[11]*ay+p[12]*az)-p[4]+p[7]; v=abs(p[13]*ax+p[14]*ay+p[15]*az)-p[5]+p[7]; w=abs(p[16]*ax+p[17]*ay+p[18]*az)-p[6]+p[7]
            e=min(max(u,max(v,w)),0.)+np.sqrt(max(u,0.)**2+max(v,0.)**2+max(w,0.)**2)-p[7]
        else:
            ax,ay,az=x-p[1],y-p[2],z-p[3]; u=p[10]*ax+p[11]*ay+p[12]*az; v=p[13]*ax+p[14]*ay+p[15]*az; w=p[16]*ax+p[17]*ay+p[18]*az
            k0=np.sqrt((u/p[4])**2+(v/p[5])**2+(w/p[6])**2); k1=np.sqrt((u/p[4]**2)**2+(v/p[5]**2)**2+(w/p[6]**2)**2); e=k0*(k0-1)/(k1+1e-6)
        if p[19]>0:
            if p[19]==1: e=-e
            d=max(d,e); continue
        if act[q]>0: da=min(da,e)
        else: dn=min(dn,e)
        k=p[9]*2.2; hh=max(k-abs(d-e),0.)/k; d=min(d,e)-hh*hh*k*.25
    return d,dn-da
@nb.njit(parallel=True,fastmath=True,cache=True)
def field(P,o,h,n):
    F=np.empty((n[0],n[1],n[2]),np.float32); B=6; act=np.zeros(P.shape[0])
    for bi in nb.prange((n[0]+B-1)//B):
        for bj in range((n[1]+B-1)//B):
            for bl in range((n[2]+B-1)//B):
                c=(B-1)/2; d0,_=sd(P,act,o[0]+(bi*B+c)*h,o[1]+(bj*B+c)*h,o[2]+(bl*B+c)*h); far=abs(d0)>B*h*2.2
                for i in range(bi*B,min(n[0],bi*B+B)):
                    for j in range(bj*B,min(n[1],bj*B+B)):
                        for l in range(bl*B,min(n[2],bl*B+B)):
                            F[i,j,l]=d0 if far else sd(P,act,o[0]+i*h,o[1]+j*h,o[2]+l*h)[0]
    return F
@nb.njit(parallel=True,fastmath=True,cache=True)
def mask(P,act,X):
    m=np.empty(len(X))
    for i in nb.prange(len(X)): m[i]=sd(P,act,X[i,0],X[i,1],X[i,2])[1]
    return m
def mesh(J,first,second=(),st='form',h=.0055,part=None):
    from skimage.measure import marching_cubes; from scipy.ndimage import gaussian_filter
    b=grow(J,st); P=np.array(b.p,float); only=J.get('only'); near=lambda c,k:min(np.linalg.norm(c-J[j+k]) for j in('sh','el','hp','kn','an'))+.6*min(np.linalg.norm(c-J[j+k]) for j in('el','kn')); keep=[not only or near((p[1:4]+(p[4:7] if p[0] in(0,3) else p[1:4]))/2,only)<=near((p[1:4]+(p[4:7] if p[0] in(0,3) else p[1:4]))/2,'L' if only=='R' else 'R')+.004 for p in P]; Q=P if part is None else np.array(part.p,float); pts=np.concatenate([Q[Q[:,0]<4][:,1:4],Q[(Q[:,0]==0)|(Q[:,0]==3)][:,4:7]]); lo=pts.min(0)-.2; n=np.ceil((pts.max(0)+.2-lo)/h).astype(np.int64)
    F=gaussian_filter(field(Q,lo,h,n),.7 if st!='toy' else .35); v,f,_,_=marching_cubes(F,0); X=v*h+lo; on=lambda s:mask(P,np.array([1. if x in s and q else 0. for x,q in zip(b.names,keep)]),X) if s else np.full(len(X),-1.)
    from scipy.sparse import coo_matrix
    e=np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]); A=coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(len(X),)*2).tocsr(); A=A+A.T; dg=np.maximum(np.asarray(A.sum(1)).ravel(),1)
    def soft(m,n):
        m=np.clip(m,-.03,.03)
        for _ in range(n): m=(m+A@m/dg)/2
        return m
    it=(0 if st=='toy' else 14 if part is None else 40); return X,f[:,::-1],soft(on(first),it),soft(on(second),it)
