from lib3d import *; import lib3d
def windows(name,base=(.03,.03,.045),lit=.42,estr=3.0,wu=1.7,wv=1.6,mix=((1,.50,.14),(1,.68,.32),(.35,.62,1.0))):
    def b(k):
        g=k.n('ShaderNodeNewGeometry'); p=k.n('ShaderNodeSeparateXYZ',i={0:g.outputs['Position']}); nz=k.n('ShaderNodeSeparateXYZ',i={0:g.outputs['Normal']}).outputs[2]
        oi=k.n('ShaderNodeObjectInfo').outputs['Random']
        u=k.m('ADD',k.m('DIVIDE',k.m('ADD',p.outputs[0],p.outputs[1]),wu),k.m('MULTIPLY',oi,37.0)); v=k.m('DIVIDE',p.outputs[2],wv)
        fu=k.m('FRACT',u); fv=k.m('FRACT',v)
        side=k.m('LESS_THAN',k.m('ABSOLUTE',nz),.5)
        win=k.m('MULTIPLY',k.m('MULTIPLY',k.m('LESS_THAN',k.m('ABSOLUTE',k.m('SUBTRACT',fu,.5)),k.m('ADD',.26,k.m('MULTIPLY',oi,.2))),k.m('LESS_THAN',k.m('ABSOLUTE',k.m('SUBTRACT',fv,.5)),.3)),side)
        cell=k.n('ShaderNodeCombineXYZ',i={0:k.m('FLOOR',u),1:k.m('FLOOR',v),2:k.m('MULTIPLY',oi,91.0)}).outputs[0]
        wn=k.n('ShaderNodeTexWhiteNoise',noise_dimensions='3D',i={0:cell}); r=wn.outputs[0]
        c2=k.n('ShaderNodeTexWhiteNoise',noise_dimensions='4D',i={'Vector':cell,'W':5.0}).outputs[0]
        on=k.m('MULTIPLY',win,k.m('LESS_THAN',r,k.m('ADD',lit-.2,k.m('MULTIPLY',oi,.4))))
        col=k.ramp(c2,[(0,mix[0]),(.55,mix[1]),(.9,mix[2])],'CONSTANT')
        body=k.ramp(oi,[(0,base),(.5,tuple(x*2.2 for x in base)),(1,(base[0]*3,base[1]*2,base[2]*1.6))])
        return dict(color=k.mix(win,body,(.02,.025,.035)),rough=k.m('SUBTRACT',.7,k.m('MULTIPLY',win,.6)),emit=col,estr=k.m('MULTIPLY',on,k.m('ADD',estr*.3,k.m('MULTIPLY',c2,estr))))
    return mat(name,b)
def tower(x,y,w,d,h,m,roof,rnd):
    box('d',(x,y,h/2),(w,d,h),m)
    if h>45 and rnd.random()<.75:
        box('d',(x,y,h*1.09),(w*.72,d*.72,h*.18),m)
        if rnd.random()<.6: box('d',(x,y,h*1.24),(w*.42,d*.42,h*.14),m); h*=1.31
        else: h*=1.18
        if rnd.random()<.6: cyl('ant',(x,y,h+h*.08),.22,h*.16,roof,n=8); box('sv',(x,y,h*1.16),(.7,.7,.7),lib3d_red())
    else:
        for i in range(3): box('st',(x+rnd.uniform(-.3,.3)*w,y+rnd.uniform(-.3,.3)*d,h+.8),(rnd.uniform(1,3),rnd.uniform(1,3),rnd.uniform(1,3)),roof)
_r=[None]
def lib3d_red():
    try: _r[0].name
    except Exception: _r[0]=mat('majak',emit=(1,.05,.03),color=(1,0,0),estr=12)
    return _r[0]
