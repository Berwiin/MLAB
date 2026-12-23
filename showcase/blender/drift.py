import sys,os; from city import *; import lib3d
w,h,spp=int(sys.argv[1]),int(sys.argv[2]),int(sys.argv[3]); out=sys.argv[4]; frames=eval(sys.argv[5]); FPS=20; N=80
sc=reset(w,h,spp,.1); sc.cycles.transparent_max_bounces=64; R=random.Random(5)
sc.frame_start=0; sc.frame_end=N-1; sc.render.use_motion_blur=True; sc.render.motion_blur_shutter=.45
S=(.30,.9,.13)
sky([(0,(1.0,.44,.16)),(.2,(1.0,.36,.24)),(.42,(.52,.22,.42)),(.7,(.13,.13,.36)),(1,(.03,.05,.18))],S,(1.0,.55,.22),1.2,disk=.9990,clouds={'a':.47,'b':.71,'col':(1.0,.42,.30),'op':.75,'sx':.45,'sy':.16})
sun(S,3.6,(1,.60,.32),.02)
lib3d.HAZE=((1.0,.40,.24),620,.6)
RAD=6.4; BETA=math.radians(36)
def road(k):
    g=k.n('ShaderNodeTexCoord').outputs['Object']; s=k.n('ShaderNodeSeparateXYZ',i={0:g})
    a=k.n('ShaderNodeTexNoise',i={'Vector':g,'Scale':60.0,'Detail':4.0}).outputs[0]; b=k.n('ShaderNodeTexNoise',i={'Vector':g,'Scale':.30,'Detail':5.0}).outputs[0]
    n2=k.n('ShaderNodeTexNoise',i={'Vector':g,'Scale':.9,'Detail':3.0}).outputs[0]
    r=k.m('SQRT',k.m('ADD',k.m('POWER',k.m('ABSOLUTE',s.outputs[0]),2.0),k.m('POWER',k.m('ABSOLUTE',s.outputs[1]),2.0)))
    r=k.m('ADD',r,k.m('MULTIPLY',k.m('SUBTRACT',n2,.5),.8)); sk=0.0
    for q,wd,st in((6.75,.16,.95),(7.75,.16,.95),(6.3,.12,.5),(7.2,.2,.75),(7.4,.12,.6)):
        sk=k.m('MAXIMUM',sk,k.m('MULTIPLY',k.m('LESS_THAN',k.m('ABSOLUTE',k.m('SUBTRACT',r,q)),wd),st))
    c=k.mix(a,(.055,.052,.056),(.12,.112,.115)); c=k.mix(sk,c,(.007,.007,.008))
    wet=k.ramp(b,[(.40,(1,1,1)),(.60,(0,0,0))])
    return dict(color=c,rough=k.m('ADD',k.m('MULTIPLY',wet,.30),.30),normal=k.n('ShaderNodeBump',i={'Strength':.35,'Distance':.012,'Height':a}).outputs[0])
obj('zem',[(-500,-60,0),(500,-60,0),(500,700,0),(-500,700,0)],[(0,1,2,3)],mat('asfalt',road))
L=mat('cary',color=(.72,.68,.58),rough=.7)
for i in range(-9,10): box('stani',(i*3.0,17.5,.004),(.13,5.5,.004),L)
box('stani',(0,14.75,.004),(54.1,.13,.004),L)
# kuzely
OR=mat('kuzel',lambda k:dict(color=k.ramp(k.m('FRACT',k.m('MULTIPLY',k.n('ShaderNodeSeparateXYZ',i={0:k.n('ShaderNodeTexCoord').outputs['Object']}).outputs[2],3.2)),[(0,(.95,.16,.02)),(.62,(.9,.88,.8))],'CONSTANT')),rough=.5)
def cone(x,y,s=1):
    c=lathe('ku',[(.17,.03),(.035,.62),(.001,.63)],24,OR); c.location=(x,y,0); c.scale=(s,s,s); box('kp',(x,y,.02),(.42*s,.42*s,.04),OR)
for i in range(5):
    a=2*math.pi*i/5+.3; cone(2.1*math.cos(a),2.1*math.sin(a),1.15)
for i in range(-4,5): cone(i*4.2+.6,13.2+.4*(i%2))
# kontejnery, plot, lampy, mesto
cols=[(.35,.05,.03),(.03,.14,.24),(.42,.26,.03),(.06,.18,.12),(.30,.30,.30)]
for i in range(9):
    x=-34+i*8.2+R.uniform(-.6,.6); lv=R.choice([1,1,2])
    for z in range(lv):
        m=mat('kont%d%d'%(i,z),lambda k,c=R.choice(cols):dict(color=c,normal=k.n('ShaderNodeBump',i={'Strength':.9,'Distance':.06,'Height':k.m('GREATER_THAN',k.m('SINE',k.m('MULTIPLY',k.n('ShaderNodeSeparateXYZ',i={0:k.n('ShaderNodeTexCoord').outputs['Object']}).outputs[0],26.0)),0.0)}).outputs[0]),rough=.5)
        box('kont',(x+z*.5,25,1.3+z*2.62),(6.1,2.44,2.59),m,bevel=.03)
LM=mat('sloup',color=(.05,.05,.05)); LG=mat('lampa',color=(1,1,1),emit=(1,.72,.40),estr=30)
for x in(-21,-7,7,21):
    cyl('s',(x,21.5,4.2),.10,8.4,LM,n=12); box('r',(x,20.8,8.4),(.14,1.7,.12),LM); box('l',(x,20.1,8.32),(.5,.8,.1),LG)
W=windows('okna',lit=.34,estr=1.3,wu=3.2,wv=3.0); RF=mat('strecha',color=(.03,.03,.04))
for i in range(130):
    x=R.uniform(-330,330); y=R.uniform(230,430); hh=R.uniform(16,62)*(1.9 if R.random()<.18 else 1); s=R.uniform(16,30); tower(x,y,s,s,hh,W,RF,R)
car_,wh=car(body=(.86,.86,.84),lights=9)
D=Matrix; 
def ang(t): return 2*math.pi*t-math.pi/2
def key(o,p,f): 
    o.keyframe_insert(p,frame=f)
C_=cam((0,-14,1.5),(0,0,.6),34)
def pose(t):
    a=ang(t); return Vector((RAD*math.cos(a),RAD*math.sin(a),0)), a+math.pi/2+BETA+math.radians(3)*math.sin(2*math.pi*3*t)
for f in range(-1,N+1):
    t=f/N; p,hd=pose(t)
    car_.location=p+Vector((0,0,.012*math.sin(2*math.pi*11*t))); car_.rotation_euler=(math.radians(3.2)+.006*math.sin(2*math.pi*9*t),math.radians(-.8),hd); key(car_,'location',f); key(car_,'rotation_euler',f)
    for ix,st,sp in wh:
        if ix==0: st.rotation_euler=(0,0,-math.radians(30)+math.radians(5)*math.sin(2*math.pi*3*t+1)); key(st,'rotation_euler',f)
        sp.rotation_euler=(0,2*math.pi*(21 if ix==0 else 33)*t,0); key(sp,'rotation_euler',f)
    a=ang(t-.012); tgt=Vector((RAD*math.cos(a)*.80,RAD*math.sin(a)*.62,.62)); cl=Vector((3.2*math.sin(2*math.pi*t),-13.6+.7*math.cos(2*math.pi*t),2.05+.3*math.cos(2*math.pi*t)))
    C_.location=cl; q=(tgt-cl).to_track_quat('-Z','Y').to_euler(); C_.rotation_euler=q; key(C_,'location',f); key(C_,'rotation_euler',f)
# kour
def smoke(k):
    uv=k.n('ShaderNodeTexCoord').outputs['Object']; oi=k.n('ShaderNodeObjectInfo'); s=k.n('ShaderNodeSeparateXYZ',i={0:uv})
    r=k.n('ShaderNodeVectorMath',operation='LENGTH',i={0:uv}).outputs['Value']
    v=k.n('ShaderNodeCombineXYZ',i={0:s.outputs[0],1:s.outputs[1],2:k.m('MULTIPLY',oi.outputs['Random'],60.0)}).outputs[0]
    n=k.n('ShaderNodeTexNoise',i={'Vector':v,'Scale':1.7,'Detail':5.0,'Roughness':.58}).outputs[0]
    d=k.m('SUBTRACT',k.m('ADD',k.m('SUBTRACT',1.0,r),k.m('MULTIPLY',k.m('SUBTRACT',n,.5),1.5)),.12)
    a=k.m('MULTIPLY',k.m('MINIMUM',k.m('MAXIMUM',k.m('MULTIPLY',d,1.6),0.0),1.0),oi.outputs['Alpha'])
    c=k.mix(k.ramp(k.m('ADD',k.m('MULTIPLY',s.outputs[1],.45),k.m('MULTIPLY',n,1.0)),[(.25,(0,0,0)),(.85,(1,1,1))]),(.27,.17,.22),(1.0,.62,.42))
    return dict(color=(0,0,0),emit=c,estr=.72,alpha=a,rough=1)
SM=mat('kour',smoke,haze=False); P=168; LIFE=1.45
for i in range(P):
    t0=i/P; ix=2+(i%2); p,hd=pose(t0); M=Matrix.Rotation(hd,4,'Z'); loc=p+(M@Vector((-1.30,(-1 if i%2==0 else 1)*.72,.12)))
    a=ang(t0); tang=Vector((-math.sin(a),math.cos(a),0)); outw=Vector((math.cos(a),math.sin(a),0))
    o=obj('puf',[(-1,-1,0),(1,-1,0),(1,1,0),(-1,1,0)],[(0,1,2,3)],SM); o.visible_shadow=False
    vel=tang*R.uniform(.6,2.4)+outw*R.uniform(.2,1.7)+Vector((0,0,R.uniform(.25,.65))); sp=R.uniform(-.5,.5); big=R.uniform(.85,1.3); r0=R.uniform(0,6.28)
    for f in range(-1,N+1):
        age=((f/N-t0)%1.0)*N/FPS; u=age/LIFE
        if u<1:
            q=loc+vel*(1-math.exp(-age*1.5))/1.5; s=(.20+1.35*(1-math.exp(-1.7*u)))*big; q.z=max(q.z+age*.10,s*.42); al=.50*min(1,u*14)*(1-u)**1.35
        else: q=Vector((0,-40,-5)); s=.01; al=0
        cl=C_.location
        fc=C_.animation_data
        o.location=q; o.scale=(s,s*.85,s); o.color=(1,1,1,al)
        key(o,'location',f); key(o,'scale',f); key(o,'color',f)
    c=o.constraints.new('COPY_ROTATION'); c.target=C_
def lin():
    for ac in bpy.data.actions:
        for la in ac.layers:
            for st in la.strips:
                for cb in st.channelbags:
                    for fc in cb.fcurves:
                        hold='color' in fc.data_path or True
                        for kp in fc.keyframe_points: kp.interpolation='LINEAR'
lin()
for f in frames:
    fn='%s/%04d.png'%(out,f)
    if os.path.exists(fn): continue
    sc.frame_set(f); render(fn)
