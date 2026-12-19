"""Bake a small fan of backlit water, sharing the regular sprite compositor."""
import numpy as np
from sprites import cut,G
from scene import BUILD
def frame(i):
    y,x=np.indices((2*G,2*G)); x=x-G; y=(2*G-24)-y
    body=np.zeros_like(x,bool)
    # Fragments leave the rim with separate horizontal speeds and
    # ballistic arcs. Near and far sides break up at different times.
    t=(i+.6)/6.2
    for n,(vx,apex,life) in enumerate([(-25,12,.76),(22,19,.92),(-18,23,1.0),(26,9,.67),
                                        (12,27,1.04),(-30,17,.93),(30,13,.85),(-9,18,.87)]):
        a=t/life
        if a>1:continue
        h=4.6*apex*a*(1-a)
        px=int(np.rint(np.sign(vx)*8+vx*t))
        py=int(round(h+2+(n%3)))
        length=1+int(6*abs(1-2*a)*(1-t))
        for j in range(-length,length+1):
            dx=px+int(round(j*(.42 if vx>0 else -.42)))
            dy=py+j*(1 if a<.5 else -1)
            body|=(np.abs(x-dx)+np.abs(y-dy)<=int(abs(j)<=1 and t<.82))
    if i<3:
        # Low scalloped crown spreads out from the point of impact.
        u=np.abs(x); reach=10+4*i
        h=np.rint(2+.32*u+2*np.sin(u*1.2)**2)
        body|=(u<reach)&(u>=4+i*3)&(y>=h-2+i//2)&(y<=h)
    mask=body.copy()
    for ax in (0,1):
        for delta in (-1,1):mask|=np.roll(body,delta,ax)
    return mask,body
def install(banks):
    cursor=[0xc20]*3; result=bytearray()
    for i in range(6):
        head,src=cut(*frame(i)); b=min(range(3),key=lambda j:cursor[j]);p=cursor[b];cursor[b]+=len(src)
        assert cursor[b]<=0xe40,(i,len(src),cursor)
        raw=banks[5+b];assert not any(raw[p:cursor[b]])
        banks[5+b]=raw[:p]+src+raw[cursor[b]:]
        result+=bytes([p&255,p>>8,0xe5+b,0])+head
    print("spray bytes by bank",[v-0xc20 for v in cursor])
    (BUILD/'spray.dir').write_bytes(result)
if __name__=='__main__':
    print([len(cut(*frame(i))[1]) for i in range(6)])
    install({i:bytes(65536) for i in range(5,8)})
