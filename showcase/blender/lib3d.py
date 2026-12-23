import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix, noise
C=bpy.context
def reset(w,h,spp,exposure=0.0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s=C.scene; s.render.engine='CYCLES'; c=s.cycles
    c.device='CPU'; c.samples=spp; c.use_adaptive_sampling=True; c.adaptive_threshold=0.03
    c.use_denoising=True; c.denoiser='OPENIMAGEDENOISE'
    c.max_bounces=6; c.diffuse_bounces=2; c.glossy_bounces=3; c.transparent_max_bounces=24; c.caustics_reflective=False; c.caustics_refractive=False
    s.render.resolution_x=w; s.render.resolution_y=h; s.render.resolution_percentage=100
    s.view_settings.view_transform='AgX'; s.view_settings.look='AgX - Medium High Contrast'; s.view_settings.exposure=exposure
    s.render.image_settings.file_format='PNG'; s.render.use_persistent_data=True
    return s
class NT:
    """malinky pomocnik na uzly"""
    def __init__(s,t): s.t=t
    def n(s,typ,**kw):
        n=s.t.nodes.new(typ)
        ins=kw.pop('i',{})
        for k,v in kw.items(): setattr(n,k,v)
        for k,v in ins.items():
            sock=n.inputs[k]
            if hasattr(v,'is_output') : s.t.links.new(v,sock)
            else: sock.default_value=v
        return n
    def m(s,op,a,b=0.0,c=0.0,clamp=False):
        n=s.n('ShaderNodeMath',operation=op,use_clamp=clamp)
        for k,v in enumerate((a,b,c)):
            if k<len(n.inputs):
                if hasattr(v,'is_output'): s.t.links.new(v,n.inputs[k])
                else: n.inputs[k].default_value=v
        return n.outputs[0]
    def mix(s,f,a,b):
        n=s.n('ShaderNodeMix',data_type='RGBA')
        for idx,v in ((0,f),(6,a),(7,b)):
            if hasattr(v,'is_output'): s.t.links.new(v,n.inputs[idx])
            else: n.inputs[idx].default_value=v if idx==0 else (*v,1) if len(v)==3 else v
        return n.outputs[2]
    def ramp(s,f,stops,interp='LINEAR'):
        n=s.n('ShaderNodeValToRGB'); s.t.links.new(f,n.inputs[0]); r=n.color_ramp; r.interpolation=interp
        while len(r.elements)<len(stops): r.elements.new(0.5)
        for e,(p,c) in zip(r.elements,stops): e.position=p; e.color=(*c,1)
        return n.outputs[0]
HAZE=None  # (barva, vzdalenost)
def mat(name,build=None,color=(.5,.5,.5),rough=.5,metal=0,emit=None,estr=1,coat=0,haze=True,alpha=None,trans=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; t=m.node_tree; t.nodes.clear(); k=NT(t)
    out=k.n('ShaderNodeOutputMaterial')
    p={}
    if build: p=build(k) or {}
    b=k.n('ShaderNodeBsdfPrincipled')
    def put(nm,v):
        if hasattr(v,'is_output'): t.links.new(v,b.inputs[nm])
        else: b.inputs[nm].default_value=(*v,1) if isinstance(v,tuple) and len(v)==3 else v
    put('Base Color',p.get('color',color)); put('Roughness',p.get('rough',rough)); put('Metallic',p.get('metal',metal))
    put('Coat Weight',coat); put('Transmission Weight',trans)
    if coat: put('Coat Roughness',.04)
    if 'normal' in p: put('Normal',p['normal'])
    e=p.get('emit',emit)
    if e is not None: put('Emission Color',e); put('Emission Strength',p.get('estr',estr))
    sh=b.outputs[0]
    if HAZE and haze:
        d=k.n('ShaderNodeCameraData').outputs['View Distance']
        f=k.m('SUBTRACT',1.0,k.m('POWER',2.718,k.m('MULTIPLY',d,-1.0/HAZE[1])))
        em=k.n('ShaderNodeEmission',i={'Color':(*HAZE[0],1),'Strength':HAZE[2] if len(HAZE)>2 else 1})
        mx=k.n('ShaderNodeMixShader'); t.links.new(f,mx.inputs[0]); t.links.new(sh,mx.inputs[1]); t.links.new(em.outputs[0],mx.inputs[2]); sh=mx.outputs[0]
    a=p.get('alpha',alpha)
    if a is not None:
        tr=k.n('ShaderNodeBsdfTransparent'); mx=k.n('ShaderNodeMixShader')
        if hasattr(a,'is_output'): t.links.new(a,mx.inputs[0])
        else: mx.inputs[0].default_value=a
        t.links.new(tr.outputs[0],mx.inputs[1]); t.links.new(sh,mx.inputs[2]); sh=mx.outputs[0]
    t.links.new(sh,out.inputs[0]); return m
def obj(name,verts,faces,m=None,parent=None,smooth=False,bevel=0,seg=3,loc=None):
    me=bpy.data.meshes.new(name); me.from_pydata(verts,[],faces); me.validate()
    bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(me); bm.free()
    o=bpy.data.objects.new(name,me); C.scene.collection.objects.link(o)
    if m: me.materials.append(m)
    if smooth: me.shade_smooth()
    if bevel:
        b=o.modifiers.new('b','BEVEL'); b.width=bevel; b.segments=seg; b.limit_method='ANGLE'; b.angle_limit=.5
        me.shade_smooth(); 
        w=o.modifiers.new('w','WEIGHTED_NORMAL'); w.keep_sharp=False
    if parent: o.parent=parent
    if loc: o.location=loc
    return o
def box(name,c,s,m,parent=None,bevel=0,rot=None):
    x,y,z=[v/2 for v in s]
    v=[(-x,-y,-z),(x,-y,-z),(x,y,-z),(-x,y,-z),(-x,-y,z),(x,-y,z),(x,y,z),(-x,y,z)]
    f=[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    o=obj(name,v,f,m,parent,bevel=bevel,loc=c)
    if rot: o.rotation_euler=rot
    return o
def lathe(name,prof,n,m,parent=None,axis='z',smooth=True,bulge=0,gores=0):
    v=[];f=[]
    for r,z in prof:
        for i in range(n):
            a=2*math.pi*i/n; rr=r*(1+bulge*abs(math.sin(a*gores/2))) if gores else r
            p=(rr*math.cos(a),rr*math.sin(a),z)
            if axis=='y': p=(p[0],p[2],p[1])
            v.append(p)
    for j in range(len(prof)-1):
        for i in range(n):
            f.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
    return obj(name,v,f,m,parent,smooth=smooth)
def cyl(name,c,r,h,m,parent=None,axis='z',n=48):
    prof=[(0.0001,-h/2),(r,-h/2),(r,h/2),(0.0001,h/2)]
    o=lathe(name,prof,n,m,parent,axis,smooth=False); o.location=c; return o
def sky(stops,sun_dir,sun_col,glow=1.0,disk=.9993,strength=1.0,clouds=None):
    w=bpy.data.worlds.new('w'); C.scene.world=w; w.use_nodes=True; t=w.node_tree; t.nodes.clear(); k=NT(t)
    g=k.n('ShaderNodeTexCoord').outputs['Generated']
    sp=k.n('ShaderNodeSeparateXYZ',i={0:g}); z=sp.outputs[2]
    col=k.ramp(k.m('POWER',k.m('MAXIMUM',z,0.0),.5),stops)
    if clouds:
        # ploche pruhy mraku: smer promitnuty na rovinu
        zz=k.m('MAXIMUM',z,.02)
        u=k.m('DIVIDE',sp.outputs[0],zz); v2=k.m('DIVIDE',sp.outputs[1],zz)
        cv=k.n('ShaderNodeCombineXYZ',i={0:k.m('MULTIPLY',u,clouds.get('sx',.35)),1:k.m('MULTIPLY',v2,clouds.get('sy',.35))}).outputs[0]
        nz=k.n('ShaderNodeTexNoise',i={'Vector':cv,'Scale':1.0,'Detail':7.0,'Roughness':.62}).outputs[0]
        c=k.ramp(nz,[(clouds['a'],(0,0,0)),(clouds['b'],(1,1,1))])
        fade=k.m('MULTIPLY',k.m('MINIMUM',k.m('MULTIPLY',z,6.0),1.0),clouds.get('op',.8))
        col=k.mix(k.m('MULTIPLY',c,fade),col,clouds['col'])
    d=Vector(sun_dir).normalized()
    dp=k.n('ShaderNodeVectorMath',operation='DOT_PRODUCT',i={0:g,1:d}).outputs['Value']
    dp=k.m('MAXIMUM',dp,0.0)
    gl=k.m('ADD',k.m('MULTIPLY',k.m('POWER',dp,8.0),.35*glow),k.m('MULTIPLY',k.m('POWER',dp,120.0),.9*glow))
    if disk<1: gl=k.m('ADD',gl,k.m('MULTIPLY',k.m('GREATER_THAN',dp,disk),6.0))
    em=k.n('ShaderNodeVectorMath',operation='SCALE',i={0:(*sun_col,),'Scale':gl}).outputs[0]
    ad=k.n('ShaderNodeVectorMath',operation='ADD',i={0:col,1:em}).outputs[0]
    bg=k.n('ShaderNodeBackground',i={0:ad,1:strength}); o=k.n('ShaderNodeOutputWorld'); t.links.new(bg.outputs[0],o.inputs[0])
def sun(d,energy,col,ang=.02):
    l=bpy.data.lights.new('sun','SUN'); l.energy=energy; l.color=col; l.angle=ang
    o=bpy.data.objects.new('sun',l); C.scene.collection.objects.link(o); o.rotation_euler=Vector(d).to_track_quat('Z','Y').to_euler(); return o
def cam(loc,look,lens=35,fstop=None,focus=None):
    c=bpy.data.cameras.new('c'); c.lens=lens; c.clip_end=5000; o=bpy.data.objects.new('c',c); C.scene.collection.objects.link(o)
    o.location=loc; o.rotation_euler=(Vector(look)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); C.scene.camera=o
    if fstop: c.dof.use_dof=True; c.dof.aperture_fstop=fstop; c.dof.focus_distance=focus or (Vector(look)-Vector(loc)).length
    return o
def render(path):
    C.scene.render.filepath=path; bpy.ops.render.render(write_still=True)
def empty(name,parent=None):
    o=bpy.data.objects.new(name,None); C.scene.collection.objects.link(o); o.parent=parent; return o

# ---------------- auto: hranate kupe z osmdesatych let ----------------
def car(body=(.85,.85,.83),lower=(.015,.015,.017),lights=6.0):
    root=empty('car')
    P=mat('lak',color=body,rough=.28,coat=1.0); K=mat('cerna',color=lower,rough=.45,coat=.3); G=mat('sklo',color=(.012,.016,.02),rough=.03,coat=1.0)
    T=mat('guma',color=(.012,.012,.012),rough=.85); R=mat('disk',color=(.75,.74,.7),rough=.25,metal=1.0); D=mat('tma',color=(.004,.004,.004),rough=.9)
    HL=mat('svetla',color=(1,1,1),emit=(1,.86,.6),estr=lights); TL=mat('zadni',color=(.4,.01,.01),emit=(1,.03,.02),estr=lights*.5); OR=mat('blinkr',color=(.9,.3,.02),emit=(1,.3,.02),estr=lights*.12)
    CH=mat('chrom',color=(.8,.8,.8),rough=.12,metal=1.0); RD=mat('cervena',color=(.6,.02,.02),rough=.4)
    WX=(1.27,-1.23); WR=.315
    prof=[(2.0,.24),(2.10,.33),(2.10,.60),(2.03,.70),(1.2,.80),(.78,.845),(-1.62,.90),(-2.02,.885),(-2.09,.80),(-2.09,.40),(-2.0,.26)]
    W=.80; n=len(prof)
    def yw(x,z): # boky lehce zaoblene, pridi uzsi
        return W-.05*max(0,(abs(x)-1.5)/.6)**2-.05*max(0,(z-.55)/.35)
    v=[(x,-yw(x,z),z) for x,z in prof]+[(x,yw(x,z),z) for x,z in prof]
    f=[tuple(range(n)),tuple(range(2*n-1,n-1,-1))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    b=obj('karoserie',v,f,P,root)
    for wx in WX:
        c=cyl('vyrez',(wx,0,WR),.385,2.2,None,None,'y',40); c.hide_render=True; c.parent=root
        bo=b.modifiers.new('bo','BOOLEAN'); bo.object=c; bo.operation='DIFFERENCE'; bo.solver='EXACT'
    bv=b.modifiers.new('bv','BEVEL'); bv.width=.03; bv.segments=3; bv.limit_method='ANGLE'; bv.angle_limit=.5
    b.data.shade_smooth(); b.modifiers.new('w','WEIGHTED_NORMAL')
    # podbehy: tmave vlozky a lemy
    for wx in WX:
        for sy in(-1,1):
            c=cyl('podbeh',(wx,sy*.56,WR+.02),.383,.40,D,root,'y',40)
            pts=[];fa=[];m2=26
            for i in range(m2+1):
                a=math.radians(-12)+math.radians(204)*i/m2
                for rr,yy in((.375,.795),(.43,.80),(.425,.845),(.375,.85)):
                    pts.append((wx+rr*math.cos(a),sy*yy,WR+rr*math.sin(a)))
            for i in range(m2):
                for q in range(4): fa.append((i*4+q,i*4+(q+1)%4,(i+1)*4+(q+1)%4,(i+1)*4+q))
            obj('lem',pts,fa,P,root,smooth=True)
    # kabina
    cb=[(.86,.83),(.22,1.285),(-.72,1.30),(-1.72,.89)]
    wy=[.70,.555,.555,.69]
    v=[(x,-w,z) for (x,z),w in zip(cb,wy)]+[(x,w,z) for (x,z),w in zip(cb,wy)]
    f=[(0,1,2,3),(7,6,5,4)]+[(i,i+4,(i+1)%4+4,(i+1)%4) for i in range(4)]
    obj('okna',v,f,G,root,bevel=.02)
    e=1.012
    fr=obj('sloupky',[(x-.0,y*e,(z-.85)*1.012+.85) for x,y,z in v],f,P,root)
    wf=fr.modifiers.new('wf','WIREFRAME'); wf.thickness=.075; wf.use_even_offset=True; wf.use_boundary=True
    bv=fr.modifiers.new('bv','BEVEL'); bv.width=.012; bv.segments=2
    box('strecha',(-.25,0,1.298),(.98,1.10,.035),P,root,.015)
    for sy in(-1,1):
        # B sloupek a linka oken
        o=box('bsl',(-.42,sy*.635,1.07),(.07,.03,.47),P,root,.008,rot=(sy*.33,0,0))
        box('dvere1',(.70,sy*.797,.60),(.012,.02,.50),D,root); box('dvere2',(-.50,sy*.797,.60),(.012,.02,.50),D,root)
        box('klika',(-.36,sy*.80,.74),(.13,.02,.03),K,root,.005)
        box('spodek',(.02,sy*.802,.37),(1.70,.025,.20),K,root,.008)
        box('lista',(.02,sy*.806,.545),(1.72,.02,.03),K,root,.005)
        box('prah',(.02,sy*.80,.215),(1.66,.07,.09),K,root,.015)
        box('zrc_n',(.62,sy*.80,.90),(.06,.12,.03),K,root,.005); box('zrcatko',(.61,sy*.89,.94),(.10,.17,.11),K,root,.02)
        box('svetlo',(2.085,sy*.55,.585),(.05,.36,.15),HL,root,.012); box('ram',(2.075,sy*.55,.585),(.05,.41,.195),K,root,.012)
        box('blinkr',(2.12,sy*.60,.40),(.03,.24,.06),OR,root,.008)
        box('zadni',(-2.085,sy*.52,.72),(.04,.46,.15),TL,root,.012)
        box('zr',(-2.075,sy*.52,.72),(.04,.52,.20),K,root,.012)
    box('maska',(2.095,0,.585),(.03,.70,.13),D,root,.005)
    for i in range(4): box('zebro',(2.112,0,.54+i*.03),(.012,.68,.008),CH,root)
    box('naraznik',(2.10,0,.38),(.16,1.60,.17),K,root,.04); box('spoiler',(2.08,0,.24),(.22,1.56,.05),K,root,.015)
    box('naraznikz',(-2.09,0,.42),(.17,1.60,.20),K,root,.04)
    box('znacka',(-2.18,0,.44),(.012,.42,.10),mat('spz',color=(.85,.85,.8)),root,.004)
    box('panelz',(-2.10,0,.72),(.03,.52,.15),K,root,.005)
    box('kridlo',(-1.98,0,1.03),(.26,1.42,.03),K,root,.012,rot=(0,-.12,0))
    for sy in(-1,1): box('noha',(-1.97,sy*.5,.96),(.12,.03,.14),K,root,.005)
    c=cyl('vyfuk',(-2.12,-.45,.27),.045,.24,CH,root,'z',24); c.rotation_euler=(0,math.pi/2,0)
    box('sasi',(0,0,.30),(3.6,1.1,.16),D,root)
    box('vzduch',(1.35,0,.808),(.45,.5,.03),K,root,.01,rot=(0,.10,0))
    # kola
    wheels=[]
    for ix,wx in enumerate(WX):
        for sy in(-1,1):
            st=empty('st',root); st.location=(wx,sy*.70,WR); sp=empty('sp',st)
            lathe('pneu',[(.205,-.095),(.29,-.105),(.312,-.085),(.315,0),(.312,.085),(.29,.105),(.205,.095)],56,T,sp,'y')
            y=sy*.085
            lathe('rafek',[(.212,-.095),(.212,.095)],48,R,sp,'y'); lathe('lem',[(.212,y),(.196,y+sy*.012),(.188,y-sy*.02)],48,R,sp,'y')
            c=cyl('dno',(0,-sy*.02,0),.2,.02,D,sp,'y',32); c=cyl('naboj',(0,sy*.055,0),.05,.05,R,sp,'y',24)
            cyl('stred',(0,sy*.082,0),.026,.01,RD,sp,'y',20)
            for i in range(8):
                a=2*math.pi*i/8; o=box('paprsek',(math.cos(a)*.12,sy*.05,math.sin(a)*.12),(.16,.035,.042),R,sp,.008); o.rotation_euler=(0,-a,0)
            wheels.append((ix,st,sp))
    return root,wheels
