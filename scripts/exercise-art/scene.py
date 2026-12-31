"""python scene.py '<json jobs>' : renders jobs [{lift,t,style,theme,size,out}] with Blender's Cycles on the CPU."""
import sys,json,time,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); B=os.path.join(os.path.dirname(os.path.abspath(__file__)),'build')
import numpy as np, bpy, bmesh
from mathutils import Vector,Matrix
from rig import *
from lifts import LIFTS,at
try: import cat136
except ImportError: pass
HEX=lambda h:tuple(((c/12.92) if c<=.04045 else ((c+.055)/1.055)**2.4) for c in (int(h[i:i+2],16)/255 for i in(1,3,5)))+(1,)
ORANGE='#FF8A1F'; MC={} # the last body, kept so that the dark picture reuses the light one's shape
def mat(name,col,rough=.5,metal=0,coat=0,sss=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=HEX(col); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal; b.inputs['Coat Weight'].default_value=coat; b.inputs['Coat Roughness'].default_value=.15
    return m
def bodymat(col,hot,soft,rough,coat=0):
    m=mat('body',col,rough,0,coat); t=m.node_tree; b=t.nodes['Principled BSDF']; N=t.nodes.new; last=None
    base=N('ShaderNodeRGB'); base.outputs[0].default_value=HEX(col); last=base.outputs[0]
    for at_,c in(('m2',soft),('m1',hot)):
        a=N('ShaderNodeAttribute'); a.attribute_name=at_; r=N('ShaderNodeMapRange'); r.inputs[1].default_value=-.0016; r.inputs[2].default_value=.0016; t.links.new(a.outputs['Fac'],r.inputs[0])
        mx=N('ShaderNodeMix'); mx.data_type='RGBA'; t.links.new(r.outputs[0],mx.inputs[0]); t.links.new(last,mx.inputs[6]); mx.inputs[7].default_value=HEX(c); last=mx.outputs[2]
    t.links.new(last,b.inputs['Base Color']); return m
def flat(name,col,bg,cam,dark,cut=1,rim=.03,mus=None):
    """Ink and paper: one flat color, a paper cut where the light lands, and a paper hairline at every edge so limbs part from each other."""
    m=bpy.data.materials.new(name); m.use_nodes=True; t=m.node_tree; t.nodes.clear(); N=t.nodes.new; Lk=t.links.new; out=N('ShaderNodeOutputMaterial'); e=N('ShaderNodeEmission'); Lk(e.outputs[0],out.inputs[0])
    az,el=cam; d=np.array([np.sin(az*D)*np.cos(el*D),np.cos(az*D)*np.cos(el*D),np.sin(el*D)]); r=np.cross([0,0,1.],d); r/=np.linalg.norm(r); u=np.cross(d,r); l=U(-r*.50+u*.50+d*.72) if not dark else U(-r*.50+u*.50+d*.72)
    g=N('ShaderNodeNewGeometry'); dt=N('ShaderNodeVectorMath'); dt.operation='DOT_PRODUCT'; Lk(g.outputs['Normal'],dt.inputs[0]); dt.inputs[1].default_value=tuple(l)
    fc=N('ShaderNodeVectorMath'); fc.operation='DOT_PRODUCT'; Lk(g.outputs['Normal'],fc.inputs[0]); Lk(g.outputs['Incoming'],fc.inputs[1])
    def step(src,a,b): q=N('ShaderNodeMapRange'); q.inputs[1].default_value=a; q.inputs[2].default_value=b; Lk(src,q.inputs[0]); return q.outputs[0]
    def mix(f,a,b): 
        x=N('ShaderNodeMix'); x.data_type='RGBA'; Lk(f,x.inputs[0]); 
        for i,c in((6,a),(7,b)):
            if isinstance(c,str): x.inputs[i].default_value=HEX(c)
            else: Lk(c,x.inputs[i])
        return x.outputs[2]
    c=N('ShaderNodeRGB'); c.outputs[0].default_value=HEX(col); c=c.outputs[0]
    if cut: c=mix(step(dt.outputs['Value'],.925,.935),c,bg if not dark else '#A9A9B4')
    if mus:
        for n,h in(('m2',mus[1]),('m1',mus[0])): a=N('ShaderNodeAttribute'); a.attribute_name=n; c=mix(step(a.outputs['Fac'],-.0016,.0016),c,h)
    if rim: c=mix(step(fc.outputs['Value'],rim+.12,rim+.08),c,bg)
    Lk(c,e.inputs[0]); return m
class Kit:
    def __init__(s,M): s.M=M
    def add(s,o,m,smooth=True,bev=0):
        o.data.materials.append(s.M[m]); 
        if smooth: o.data.polygons.foreach_set('use_smooth',[True]*len(o.data.polygons))
        if bev: b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=4; b.limit_method='ANGLE'
        w=o.modifiers.new('w','WEIGHTED_NORMAL') if bev else None
        return o
    def rod(s,a,b,r,m='metal',bev=0,seg=48):
        a,b=Vector(a),Vector(b); d=b-a; bpy.ops.mesh.primitive_cylinder_add(radius=r,depth=d.length,vertices=seg,location=(a+b)/2); o=bpy.context.object; o.rotation_euler=d.to_track_quat('Z','Y').to_euler(); return s.add(o,m,True,bev or r*.12)
    def box(s,c,size,m='pad',R=None,bev=.012):
        bpy.ops.mesh.primitive_cube_add(size=1,location=c); o=bpy.context.object; o.scale=size; 
        if R is not None:
            R=np.array(R,float); R[:,0]*=np.sign(np.linalg.det(R)); o.rotation_euler=Matrix(np.asarray(R).tolist()).to_euler()
        bpy.context.view_layer.update(); bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); return s.add(o,m,True,bev)
    def ball(s,c,r,m): bpy.ops.mesh.primitive_uv_sphere_add(radius=r,location=c,segments=48,ring_count=24); return s.add(bpy.context.object,m)
    def plate(s,c,ax,r=.225,t=.045,m='plate',holes=True): # a grip plate like the one in the icon: two hand holes, orange middle
        c=np.array(c,float); ax=U(np.array(ax,float)); o=s.rod(c-ax*t/2,c+ax*t/2,r,m,.012,96)
        for sg in(1,-1):
            s.rod(c+sg*ax*(t/2-.004),c+sg*ax*(t/2+.004),r*.36,'hub',.003,64)
            if holes and r>.12:
                up=np.array([0,0,1.]); up=U(up-np.dot(up,ax)*ax)
                for q in(1,-1):
                    side=np.cross(ax,up); p=c+q*up*r*.68+sg*ax*(t/2+.0005); s.rod(p-side*r*.2,p+side*r*.2,r*.085,'hole',.004)
        return o
    def bar(s,c,ax=(1,0,0),half=1.0,plates=((.225,.045),)):
        c=np.array(c,float); ax=U(np.array(ax,float)); s.rod(c-ax*half*.66,c+ax*half*.66,.014)
        for q in(1,-1):
            s.rod(c+q*ax*half*.64,c+q*ax*half*.92,.024); x=half*.64+.03
            s.rod(c+q*ax*(half*.64-.012),c+q*ax*(half*.64+.006),.034)
            for r,t in plates: s.plate(c+q*ax*(x+t/2),ax,r,t); x+=t+.006
    def bell(s,c,ax,r=.062,L=.15):
        c=np.array(c,float); ax=U(np.array(ax,float)); s.rod(c-ax*L*.6,c+ax*L*.6,.015)
        for q in(1,-1): s.rod(c+q*ax*L*.42,c+q*ax*L*1.02,r,'plate',.012,64); s.rod(c+q*ax*L*1.0,c+q*ax*L*1.05,r*.45,'hub',.002)
def fit(lift,st):
    st='toy' if st=='toy' else 'form'
    import os
    p=f'{B}/fit/{lift}-{st}{"-f" if FIG["tail"] else ""}.json'
    if os.path.exists(p): return json.load(open(p))
    L=LIFTS[lift]; az,elv=L['cam']; d=np.array([np.sin(az*D)*np.cos(elv*D),np.cos(az*D)*np.cos(elv*D),np.sin(elv*D)]); r=np.cross([0,0,1.],d); r/=np.linalg.norm(r); u=np.cross(d,r); lo,hi=np.full(2,9.),np.full(2,-9.)
    for t in(0,.5,1):
        bpy.ops.wm.read_factory_settings(use_empty=True); q=at(lift,t); J=solve(q); v,*_=mesh(J,(),(),st,.02); pts=[v]
        if st=='form': pts+=[mesh(J,(),(),st,.012,p)[0] for n,p in dress(J).items() if n in('shoe','hair','tee')]
        L['kit'](Kit({k:None for k in('metal','plate','hub','hole','pad','frame')}),q,J,t); bpy.context.view_layer.update()
        for o in bpy.context.scene.objects: pts.append(np.array([list(o.matrix_world@Vector(c)) for c in o.bound_box]))
        p2=np.concatenate(pts); z=(9-(p2-np.array(L.get('look',(0,0,.9))))@d)/9; x=np.stack([(p2-np.array(L.get('look',(0,0,.9))))@r/z,(p2-np.array(L.get('look',(0,0,.9))))@u/z],1); lo=np.minimum(lo,x.min(0)); hi=np.maximum(hi,x.max(0))
    m=(lo+hi)/2; out=[(np.array(L.get('look',(0,0,.9)))+m[0]*r+m[1]*u).tolist(),float((hi-lo).max()*1.05)]; os.makedirs(B+'/fit',exist_ok=True); json.dump(out,open(p,'w')); return out
def build(lift,t,st,theme):
    look,span=fit(lift,st)
    bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; dark=theme=='dark'
    if st=='form':
        hot=os.environ.get('HOT','#FF8A1F'); s1=s2=os.environ.get('SOFT','#84491B' if not dark else '#FFC08A')
        sk,te,sh_,ha,so,sl,sc_=('#8B8B97','#1E1E22','#0C0C0E','#0C0C0E','#1E1E22','#D6D6DE','#D6D6DE') if not dark else ('#8B8B97','#F0F0F4','#BDBDC8','#56565F','#F0F0F4','#8E8E99','#F0F0F4')
        M=dict(body=bodymat(sk,hot,s2 if not dark else s2,.7),tee=bodymat(te,hot,s1 if not dark else s2,.85),shorts=bodymat(sh_,hot,s1 if not dark else s2,.85),hair=mat('hair',ha,.6),shoe=mat('shoe',so,.55),sole=mat('sole',sl,.6),sock=mat('sock',sc_,.9),metal=mat('metal','#B9B9C2',.28,.9),plate=mat('plate','#17171A' if not dark else '#5A5A63',.5),hub=mat('hub','#C9C9D1' if not dark else '#B9B9C2',.4),hole=mat('hole','#C9C9D1' if not dark else '#1C1C1E',.6),pad=mat('pad','#A9A9B4' if not dark else '#3C3C43',.6),frame=mat('frame','#8E8E99' if not dark else '#5F5F69',.4))
    elif st=='toy':
        M=dict(body=bodymat('#A8A49D' if not dark else '#F1EEE9',ORANGE,'#F0B37A' if not dark else '#F7BE85',.6,.1),metal=mat('metal','#8E8E99',.35,.6),plate=mat('plate','#17171A' if not dark else '#5A5A63',.5),hub=mat('hub',ORANGE,.4),hole=mat('hole','#C9C9D1' if not dark else '#1C1C1E',.6),pad=mat('pad','#2C2C31' if not dark else '#4A4A52',.6),frame=mat('frame','#55555E' if not dark else '#6A6A75',.45))
    else:
        ink,bg=('#000000','#FFFFFF') if not dark else ('#FFFFFF','#1C1C1E'); gr='#B4B4BE' if not dark else '#6A6A75'
        F=lambda n,c,**k:flat(n,c,bg,LIFTS[lift]['cam'],dark,**k); M=dict(body=F('body',ink,mus=(ORANGE,'#FFC58F' if not dark else '#C97A35')),metal=F('metal',ink,cut=0,rim=0),plate=F('plate',ink,cut=0,rim=.0),hub=F('hub',bg,cut=0,rim=0),hole=F('hole',bg,cut=0,rim=0),pad=F('pad',gr,cut=0),frame=F('frame',gr,cut=0))
    q=at(lift,t); J=solve(q); L=LIFTS[lift]; J['only']=L.get('only')
    def put(name,part=None,h=.0055):
        mk='sole' if name[:4]=='sole' else name
        h=float(os.environ.get('MH',h)) if h==.0045 else h; ck=(lift,round(t,5),name,h); v,f,m1,m2=MC.get(ck) or mesh(J,L['first'],L.get('second',()),st,h,part); MC.setdefault(ck,(v,f,m1,m2)); me=bpy.data.meshes.new(name); me.vertices.add(len(v)); me.vertices.foreach_set('co',v.ravel()); me.loops.add(len(f)*3); me.loops.foreach_set('vertex_index',f.ravel().astype(np.int32)); me.polygons.add(len(f)); me.polygons.foreach_set('loop_start',np.arange(0,len(f)*3,3,dtype=np.int32)); me.update(calc_edges=True)
        for n,a in(('m1',m1),('m2',m2)): me.attributes.new(n,'FLOAT','POINT').data.foreach_set('value',a.astype(np.float32))
        me.polygons.foreach_set('use_smooth',[True]*len(f)); o=bpy.data.objects.new(name,me); sc.collection.objects.link(o); me.materials.append(M[mk])
    DR=bool(os.environ.get('DRAFT')); put('body',None,.0045 if not DR else .008)
    if st=='form':
        for n,p in dress(J).items(): put(n,p,(.0045 if n[:4]!='sole' else .003) if not DR else (.008 if n in('tee','shorts') else .006))
    k=Kit(M); L['kit'](k,q,J,t)
    # camera: fits both ends of the lift, so it never moves
    cam=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',cam); sc.collection.objects.link(co); sc.camera=co; az,elv=L['cam']; c=np.array(look,float); d=np.array([np.sin(az*D)*np.cos(elv*D),np.cos(az*D)*np.cos(elv*D),np.sin(elv*D)]); co.location=c+d*9; co.rotation_euler=Vector(-d).to_track_quat('-Z','Y').to_euler(); cam.lens=36*9/span; cam.sensor_width=36
    right=np.cross([0,0,1.],d); right/=np.linalg.norm(right); up=np.cross(d,right)
    def area(p,e,s,col=(1,1,1)): l=bpy.data.lights.new('l','AREA'); l.energy=e; l.size=s; l.color=col; o=bpy.data.objects.new('l',l); sc.collection.objects.link(o); o.location=c+p; o.rotation_euler=Vector(-p).to_track_quat('-Z','Y').to_euler()
    g=1.3 if not dark else .62
    area(d*2.2-right*2.6+up*2.6,190*g,1.6); area(-d*2.2+right*2.4+up*1.8,260*g,1.2); area(d*2+right*3-up*.2,45*g,2.5); area(-d*2.4-right*2.6+up*.6,120*g,1.0)
    w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(1,1,1,1); w.node_tree.nodes['Background'].inputs[1].default_value=.55 if not dark else .3
    return sc
def render(j):
    t0=time.time(); sc=build(j['lift'],j.get('t',1),j['style'],j.get('theme','light')); r=sc.render; r.engine='CYCLES'; sc.cycles.samples=j.get('spp',24); sc.cycles.use_denoising=j['style']!='cut'; sc.cycles.max_bounces=4; r.film_transparent=True; r.resolution_x=r.resolution_y=j.get('size',512); r.image_settings.file_format='PNG'; r.image_settings.color_mode='RGBA'; sc.view_settings.view_transform='Standard'; r.filepath=j['out']; bpy.ops.render.render(write_still=True); print('done',j['out'],round(time.time()-t0,1),flush=True)
if __name__=='__main__':
    import os
    for j in (json.load(open(os.environ['JOBS'])) if sys.argv[1][0]=='@' else json.loads(sys.argv[1])):
        if not os.path.exists(j['out']): render(j)
