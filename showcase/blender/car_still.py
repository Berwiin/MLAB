import sys; from city import *; import lib3d
w,h,spp=int(sys.argv[1]),int(sys.argv[2]),int(sys.argv[3])
reset(w,h,spp,.2)
S=(.55,.75,.16)
sky([(0,(1.0,.42,.20)),(.22,(.95,.35,.30)),(.45,(.42,.22,.42)),(.75,(.10,.12,.32)),(1,(.03,.05,.16))],S,(1.0,.55,.25),1.2,clouds={'a':.48,'b':.72,'col':(1.0,.45,.35),'op':.7,'sx':.5,'sy':.18})
sun(S,3.2,(1,.62,.36),.03)
lib3d.HAZE=((.80,.36,.30),700,.55)
def road(k):
    g=k.n('ShaderNodeTexCoord').outputs['Object']
    a=k.n('ShaderNodeTexNoise',i={'Vector':g,'Scale':90.0,'Detail':4.0}).outputs[0]; b=k.n('ShaderNodeTexNoise',i={'Vector':g,'Scale':.35,'Detail':5.0}).outputs[0]
    wet=k.ramp(b,[(.44,(1,1,1)),(.60,(0,0,0))])
    bp=k.n('ShaderNodeBump',i={'Strength':k.m('MULTIPLY',wet,.35),'Distance':.01,'Height':a}).outputs[0]
    return dict(color=k.mix(a,(.018,.018,.022),(.06,.06,.066)),rough=k.m('ADD',k.m('MULTIPLY',wet,.5),.06),normal=bp)
obj('zem',[(-400,-400,0),(400,-400,0),(400,400,0),(-400,400,0)],[(0,1,2,3)],mat('asfalt',road))
L=mat('cary',color=(.75,.72,.62),rough=.6)
for i in range(-6,14): box('cara',(i*6-8,3.4,.004),(3,.14,.004),L)
box('kraj',(0,-3.6,.004),(300,.12,.004),L)
r,wh=car(lights=9)
r.rotation_euler=(0,0,math.radians(0))
for ix,st,sp in wh:
    if ix==0: st.rotation_euler=(0,0,math.radians(-22))
# svodidla, sloupy, mesto na obzoru
M=mat('kov',color=(.45,.45,.47),rough=.35,metal=1)
for i in range(-20,40): box('sl',(i*3,8,.35),(.08,.12,.7),M)
box('svod',(30,7.93,.62),(180,.05,.26),M,bevel=.02)
R=random.Random(8)
W=windows('okna',lit=.34,estr=1.3,wu=3.2,wv=3.0); RF=mat('strecha',color=(.03,.03,.04))
for i in range(150):
    a=R.uniform(.35,3.0); d=R.uniform(330,620); hh=R.uniform(20,85)*(1.7 if R.random()<.15 else 1); s=R.uniform(18,34)
    tower(d*math.cos(a),d*math.sin(a),s,s,hh,W,RF,R)
cam((5.1,-4.0,.92),(.15,.12,.62),46,3.2,5.6)
render(sys.argv[4])
