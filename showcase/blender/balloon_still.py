import sys; from lib3d import *; import lib3d
w,h,spp=int(sys.argv[1]),int(sys.argv[2]),int(sys.argv[3])
reset(w,h,spp,.1); R=random.Random(3)
S=(-.75,.55,.23)
sky([(0,(1.0,.62,.36)),(.22,(1.0,.60,.42)),(.42,(.62,.62,.74)),(.7,(.22,.42,.78)),(1,(.06,.2,.55))],S,(1.0,.62,.3),1.0,clouds={'a':.50,'b':.74,'col':(1.0,.80,.70),'op':.85,'sx':.30,'sy':.22})
sun(S,4.2,(1,.70,.44),.02)
lib3d.HAZE=((1.0,.66,.48),900,.78)
# krajina
def H(x,y):
    v=Vector((x/260,y/260,0)); a=noise.fractal(v,1.0,2.1,6)*46; r=1-abs(noise.noise(Vector((x/420+7,y/420,3))))*2
    base=max(0,(y-420)/900)**1.3*210*(.55+.6*noise.noise(Vector((x/500,2.2,y/900)))+.35*r)
    return a*.55+base+r*18-26
N=230; v=[];f=[]
for j in range(N):
    y=-60+(j/(N-1))**1.8*2300
    for i in range(N):
        x=(i/(N-1)-.5)*(500+y*1.7); v.append((x,y,H(x,y)))
for j in range(N-1):
    for i in range(N-1): f.append((j*N+i,j*N+i+1,(j+1)*N+i+1,(j+1)*N+i))
def ter(k):
    g=k.n('ShaderNodeNewGeometry'); p=g.outputs['Position']; nz=k.n('ShaderNodeSeparateXYZ',i={0:g.outputs['Normal']}).outputs[2]
    a=k.n('ShaderNodeTexNoise',i={'Vector':p,'Scale':.012,'Detail':8.0,'Roughness':.65}).outputs[0]; b=k.n('ShaderNodeTexVoronoi',i={'Vector':p,'Scale':.011}).outputs['Color']
    fld=k.n('ShaderNodeSeparateColor',i={0:b}).outputs[0]
    c=k.ramp(fld,[(0,(.09,.17,.035)),(.3,(.20,.24,.05)),(.5,(.42,.31,.09)),(.7,(.12,.20,.05)),(.9,(.30,.20,.07))],'CONSTANT')
    c=k.mix(k.ramp(a,[(.46,(0,0,0)),(.56,(1,1,1))]),c,(.035,.07,.022))
    return dict(color=k.mix(k.ramp(nz,[(.80,(1,1,1)),(.92,(0,0,0))]),c,(.22,.16,.12)),rough=.9)
obj('ter',v,f,mat('teren',ter),smooth=True)
# stromy
TM=[mat('st%d'%i,color=c,rough=.9) for i,c in enumerate([(.03,.07,.02),(.05,.09,.02),(.14,.09,.02)])]
base=[]
for i,m in enumerate(TM):
    o=lathe('strom',[(.01,0),(.9,.6),(1.0,1.3),(.7,2.3),(.3,3.1),(.01,3.5)],9,m); base.append(o); o.location=(0,-500,0)
for i in range(2600):
    y=20+R.random()**1.6*900; x=R.uniform(-.5,.5)*(300+y*1.4)
    if noise.noise(Vector((x/90,y/90,9)))<.05: continue
    o=bpy.data.objects.new('t',R.choice(base).data); C.scene.collection.objects.link(o); s=R.uniform(1.6,3.4); o.scale=(s*.8,s*.8,s); o.location=(x,y,H(x,y)-.5)
def balloon(loc,s,cols,rot=0,n=24,zig=True):
    r=empty('b'); r.location=loc; r.scale=(s,s,s); r.rotation_euler=(R.uniform(-.03,.03),R.uniform(-.03,.03),rot)
    def sh(k):
        g=k.n('ShaderNodeSeparateXYZ',i={0:k.n('ShaderNodeTexCoord').outputs['Object']}); a=k.m('ADD',k.m('DIVIDE',k.m('ARCTAN2',g.outputs[1],g.outputs[0]),6.28318),.5)
        z=k.m('DIVIDE',g.outputs[2],18.0); t=k.m('MULTIPLY',a,float(n))
        saw=k.m('ABSOLUTE',k.m('SUBTRACT',k.m('FRACT',k.m('MULTIPLY',t,.5)),.5))
        q=k.m('ADD',z,k.m('MULTIPLY',saw,.22 if zig else 0.0)); m=len(cols)
        idx=k.m('FRACT',k.m('MULTIPLY',q,1.35)) if zig else k.m('FRACT',k.m('DIVIDE',k.m('FLOOR',t),float(m)))
        c=k.ramp(idx,[((i+.0)/m,cc) for i,cc in enumerate(cols)],'CONSTANT')
        seam=k.m('LESS_THAN',k.m('ABSOLUTE',k.m('SUBTRACT',k.m('FRACT',t),.5)),.485)
        c=k.mix(seam,(.05,.03,.03),c)
        em=k.m('MULTIPLY',k.m('POWER',k.m('MAXIMUM',k.m('SUBTRACT',1.0,k.m('MULTIPLY',z,1.15)),0.0),2.0),.55)
        return dict(color=c,rough=.55,emit=k.mix(.35,c,(1,.5,.15)),estr=em)
    M=mat('latka',sh)
    pr=[]
    for i in range(41):
        t=i/40
        if t<.5: # kuzel dole
            u=t/.5; rr=1.35+(7.55-1.35)*math.sin(u*math.pi/2)**1.12; z=u*9.2
        else:
            u=(t-.5)/.5; a=u*math.pi/2; rr=7.55*math.cos(a)**.92 if u<1 else .02; z=9.2+7.6*math.sin(a)
        pr.append((max(rr,.02),z))
    lathe('obal',pr,n*8,M,r,bulge=.045,gores=n)
    D=mat('kos',color=(.20,.10,.04),rough=.8); K=mat('lano',color=(.05,.04,.03)); Z=mat('kuze',color=(.05,.02,.01),rough=.4)
    box('kos',(0,0,-4.6),(1.5,1.5,1.15),D,r,.06); box('lem',(0,0,-4.02),(1.62,1.62,.14),Z,r,.05); box('dno',(0,0,-5.15),(1.6,1.6,.12),Z,r,.04)
    lathe('suk',[(1.32,.1),(1.12,-.75)],48,mat('sukne',color=cols[0],rough=.7),r)
    for i in range(12):
        a=2*math.pi*i/12; p=Vector((1.15*math.cos(a),1.15*math.sin(a),-.7)); q=Vector((max(-.72,min(.72,1.1*math.cos(a))),max(-.72,min(.72,1.1*math.sin(a))),-4.0)); d=q-p
        c=cyl('l',(p+q)/2,.022,d.length,K,r,n=6); c.rotation_euler=d.to_track_quat('Z','Y').to_euler()
    box('horak',(0,0,-2.5),(.5,.5,.35),mat('ko',color=(.6,.6,.6),metal=1,rough=.3),r,.05)
    lathe('plamen',[(.02,-2.3),(.22,-1.7),(.20,-.9),(.02,.4)],16,mat('pl',color=(1,.6,.2),emit=(1,.55,.16),estr=28),r)
    P=mat('lide',color=(.12,.05,.05)); 
    for x,yy,c in((-.35,.1,(.5,.06,.05)),(.3,-.25,(.06,.12,.4))):
        box('telo',(x,yy,-3.75),(.42,.28,.62),mat('tr',color=c),r,.12); lathe('hl',[(.01,-3.42),(.13,-3.35),(.16,-3.2),(.12,-3.06),(.01,-3.02)],14,mat('hlava',color=(.55,.32,.2)),r).location=(x,yy,0)
    return r
red=[(.62,.03,.02),(.88,.30,.03),(.92,.66,.08),(.85,.80,.66),(.05,.32,.34),(.03,.10,.24)]
balloon((-3.5,62,41),1.0,red,.3)
balloon((58,190,52),1.0,[(.04,.12,.45),(.85,.8,.7),(.62,.04,.05),(.85,.8,.7)],0,20,False)
balloon((-82,235,38),1.0,[(.85,.55,.05),(.10,.30,.10),(.9,.84,.6)],.6,20)
balloon((26,420,96),1.0,[(.5,.05,.3),(.95,.6,.2),(.2,.05,.3)],0,20)
balloon((-150,520,120),1.0,[(.7,.1,.05),(.9,.85,.75)],0,16,False)
balloon((150,560,70),1.0,[(.05,.4,.45),(.95,.75,.3)],0,16)
cam((0,0,34),(3.5,62,42.0),29)
render(sys.argv[4])
