import sys; from city import *; import lib3d
w,h,spp=int(sys.argv[1]),int(sys.argv[2]),int(sys.argv[3])
reset(w,h,spp,-.15); R=random.Random(11)
S=(.02,1,.075)
sky([(0,(1.0,.40,.16)),(.18,(1.0,.33,.22)),(.36,(.62,.22,.36)),(.6,(.20,.14,.38)),(1,(.03,.05,.2))],S,(1.0,.5,.2),1.3,disk=.99915,clouds={'a':.47,'b':.7,'col':(1.0,.36,.26),'op':.75,'sx':.22,'sy':.10})
sun(S,2.2,(1,.55,.28),.02)
lib3d.HAZE=((1.0,.36,.20),430,.62)
W=windows('okna',lit=.26,estr=1.15); W2=windows('okna2',base=(.045,.03,.03),lit=.30,estr=1.2,wu=2.4,wv=2.0); RF=mat('strecha',color=(.03,.03,.04))
# ulice vede ke slunci
def road(k):
    g=k.n('ShaderNodeTexCoord').outputs['Object']
    b=k.n('ShaderNodeTexNoise',i={'Vector':g,'Scale':.12,'Detail':6.0}).outputs[0]
    a=k.n('ShaderNodeTexNoise',i={'Vector':g,'Scale':14.0,'Detail':4.0}).outputs[0]
    return dict(color=(.025,.025,.03),rough=k.m('ADD',k.m('MULTIPLY',k.ramp(b,[(.4,(0,0,0)),(.62,(1,1,1))]),.38),.09),normal=k.n('ShaderNodeBump',i={'Strength':.10,'Distance':.05,'Height':a}).outputs[0])
obj('ul',[(-500,-60,0),(500,-60,0),(500,1200,0),(-500,1200,0)],[(0,1,2,3)],mat('ulice',road))
L=mat('cary',color=(.8,.78,.7),rough=.5)
for i in range(60):
    for x in(-4.6,4.6): box('c',(x,-20+i*9,.02),(.22,4,.02),L)
for i in range(9): box('z',(-8+i*2,27,.02),(.9,4.5,.02),L)
box('osa1',(-.25,250,.02),(.16,600,.02),mat('zl',color=(.8,.5,.05))); box('osa2',(.25,250,.02),(.16,600,.02),mat('zl2',color=(.8,.5,.05)))
SW=mat('chodnik',color=(.10,.10,.11),rough=.6)
for sx in(-1,1):
    box('ch',(sx*13.2,260,.1),(6,640,.2),SW)
    y=-14
    while y<560:
        d=R.uniform(16,30); hh=R.choice([28,38,48,60,75,95])*R.uniform(.8,1.2)*(1 if y>40 else .8); ww=R.uniform(18,28)
        tower(sx*(16.5+ww/2),y+d/2,ww,d-1.2,hh,R.choice([W,W2]),RF,R); y+=d
    for rr in range(1,5):
        for i in range(16): 
            hh=R.uniform(30,130) if rr>1 else R.uniform(50,110); tower(sx*(52+rr*34+R.uniform(-5,5)),40+i*38,22,24,hh,W,RF,R)
# neony, lampy, semafory, auta
cols=[(1,.05,.35),(.05,.8,1),(1,.35,.03),(.6,.1,1),(.1,1,.45),(1,.8,.1)]
for i in range(26):
    c=R.choice(cols); sx=R.choice([-1,1]); y=6+i*9+R.uniform(-2,2); z=R.uniform(5,17); hh=R.uniform(2.5,7)
    m=mat('neon%d'%i,color=c,emit=c,estr=R.uniform(2,4)); k=mat('ram%d'%i,color=(.02,.02,.02))
    x=sx*(16.4-1.3); box('nr',(x,y,z),(1.9,.22,hh+.4),k)
    for q in range(max(2,int(hh/1.25))): box('n',(x,y-.14,z-hh/2+.62+q*1.25),(1.25,.05,.75 if (q+i)%3 else .35),m)
    for q in range(1): box('vyloha',(sx*16.42,y,1.7),(.1,5,2.4),mat('vyl%d'%i,color=c,emit=(1,.7,.4) if i%2 else c,estr=1.1))
LM=mat('sloup',color=(.05,.05,.05)); LG=mat('lampa',color=(1,1,1),emit=(1,.62,.28),estr=26)
for i in range(16):
    for sx in(-1,1):
        y=14+i*24; cyl('s',(sx*10.8,y,4),.09,8,LM,n=10); box('r',(sx*9.6,y,8),(2.6,.12,.12),LM); box('l',(sx*8.6,y,7.92),(.9,.3,.1),LG)
hl=mat('hl',emit=(1,.88,.65),color=(1,1,1),estr=40); tl=mat('tl',emit=(1,.03,.02),color=(1,0,0),estr=22); CB=[mat('a%d'%i,color=c,rough=.3,coat=1) for i,c in enumerate([(.02,.02,.03),(.3,.02,.02),(.5,.5,.5),(.7,.45,.03)])]; GL=mat('gl',color=(.01,.01,.01),rough=.05)
for i in range(22):
    lane=R.choice([-6.9,-2.4,2.4,6.9]); y=16+i*11+R.uniform(-3,3); m=R.choice(CB); d=-1
    box('a',(lane,y,.62),(1.8,4.3,.62),m,bevel=.14); box('k',(lane,y+.1,1.12),(1.5,2.2,.5),GL,bevel=.16)
    for s in(-1,1):
        box('sv',(lane+s*.62,y-2.16,.66),(.36,.05,.17),hl if lane<0 else tl)
        cyl('ko',(lane+s*.8,y-1.3,.33),.33,.2,GL,axis='z',n=16).rotation_euler=(0,math.pi/2,0)
cam((1.6,-17,3.1),(.2,60,12.2),25)
render(sys.argv[4])
